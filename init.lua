-- Noita Haptics: milestone 1 (connect to Intiface, motor test, panic stop).
--
-- Panel: [Test] and [Stop] buttons in the bottom-right corner.
-- Keys:  Home = motor test (one long buzz on the "steady" motor, then two short
--               buzzes on the "hits" motor)
--        End  = panic: stop everything and mute until Home is pressed again

local MOD_ID = "noita_haptics"
local MOD_PATH = "mods/" .. MOD_ID .. "/"

local function setting(name, default)
  local v = ModSettingGet(MOD_ID .. "." .. name)
  if v == nil then return default end
  return v
end

-- Key codes (SDL scancodes). Prefer the game's own names when available.
pcall(dofile_once, "data/scripts/debug/keycodes.lua")
local KEY_TEST = Key_HOME or 74
local KEY_PANIC = Key_END or 77

local haptics_state = {
  client = nil,
  engine = nil,
  failed = false,
  muted = false,
  paused = false,
  settings_checked = -1,
  max_intensity = 0.6,
  swap = false,
  stop_on_pause = true,
  show_panel = true,
  gains = {},
  rise = 0,
  fall = 0,
  idle = 0,
  combine = false,
  hp_share = 1,
  hp_checked = -1,
}
local S = haptics_state
local smoother = nil

local function log(msg)
  print(msg)
  GamePrint(msg)
end

local function now()
  return GameGetRealWorldTimeSinceStarted()
end

local function setup()
  local ok_ffi = pcall(require, "ffi")
  if not ok_ffi then
    log("Haptics: needs unsafe mods. Set Mods > Unsafe mods to Allowed and restart.")
    S.failed = true
    return
  end

  local json = dofile_once(MOD_PATH .. "files/json.lua")
  local pollnet_ffi = dofile_once(MOD_PATH .. "files/pollnet_ffi.lua")
  local buttplug = dofile_once(MOD_PATH .. "files/buttplug.lua")
  local haptics = dofile_once(MOD_PATH .. "files/haptics.lua")
  smoother = dofile_once(MOD_PATH .. "files/smoother.lua")
  S.smooth_steady, S.smooth_hits = smoother.new(), smoother.new()
  S.ui_watch = dofile_once(MOD_PATH .. "files/ui_watch.lua").new()
  S.world_watch = dofile_once(MOD_PATH .. "files/world_watch.lua")
  S.watch = S.world_watch.new()

  local ok, net = pcall(pollnet_ffi.load, MOD_PATH .. "bin/pollnet.dll")
  if not ok then
    log("Haptics: could not load bin/pollnet.dll: " .. tostring(net))
    S.failed = true
    return
  end
  print("Haptics: pollnet " .. net.version .. (net.pinned and " (pinned)" or " (not pinned)"))

  S.engine = haptics.new()
  S.client = buttplug.new({
    json = json,
    socket = net.new_socket(),
    url = setting("server_url", "ws://127.0.0.1:12345"),
    client_name = "Noita Haptics",
    log = log,
  })
end

local function read_settings(t)
  if t - S.settings_checked < 1 then return end
  S.settings_checked = t
  S.max_intensity = tonumber(setting("max_intensity", 0.6)) or 0.6
  S.swap = setting("swap_motors", false) and true or false
  S.stop_on_pause = setting("stop_on_pause", true) and true or false
  S.show_panel = setting("show_panel", true) and true or false
  S.client:set_rate(tonumber(setting("update_rate", 10)) or 10)
  for _, effect in ipairs({ "shots", "explosions", "kicks", "damage", "heartbeat", "electric", "death" }) do
    local g = tonumber(setting("gain_" .. effect, 1)) or 1
    S.gains[effect] = g
    S.engine:set_gain(effect, g)
  end
  S.rise = tonumber(setting("smooth_rise", 0)) or 0
  S.fall = tonumber(setting("smooth_fall", 0)) or 0
  S.engine:set_hold_extra(S.rise)
  S.idle = tonumber(setting("idle_level", 0)) or 0
  S.combine = setting("combine_motors", false) and true or false
  S.after_death = setting("after_death", false) and true or false
  S.debug = setting("debug_log", false) and true or false
  local ui_on = setting("ui_feedback", false) and true or false
  S.engine:set_gain("ui", ui_on and (tonumber(setting("ui_intensity", 0.3)) or 0.3) or 0)
end

local function panic()
  S.muted = true
  S.engine:clear()
  S.client:stop_all()
  GamePrint("Haptics: stopped. Press Home to resume.")
end

-- Key edge detection. InputIsKeyJustDown is a "debugish" call, so also
-- track InputIsKeyDown ourselves and accept either.
local keys_was_down = {}
local function key_pressed(code)
  local just = false
  if InputIsKeyJustDown then just = InputIsKeyJustDown(code) and true or false end
  local down = false
  if InputIsKeyDown then down = InputIsKeyDown(code) and true or false end
  local edge = down and not keys_was_down[code]
  keys_was_down[code] = down
  return just or edge
end

-- Small on-screen panel with Test and Stop buttons and a status line.
-- Only drawn while the world updates (not in menus).
local gui = nil
local in_world_update = false
local function draw_panel()
  if not in_world_update or not S.show_panel or not GuiCreate then return false, false end
  if not gui then gui = GuiCreate() end
  GuiStartFrame(gui)
  local w, h = GuiGetScreenDimensions(gui)
  local x, y = w - 190, h - 14
  local status
  if not S.client:is_ready() then
    status = "no Intiface"
  else
    local n = S.client:device_count()
    status = n == 0 and "no toy" or (n .. " toy" .. (n == 1 and "" or "s"))
  end
  if S.muted then status = status .. ", muted" end
  if S.zap and S.zap > 0 then status = status .. string.format(", zap %d%%", S.zap * 100) end
  GuiText(gui, x, y, "Haptics: " .. status)
  local test = GuiButton(gui, 7301, x + 125, y, "[Test]")
  local stop = GuiButton(gui, 7302, x + 158, y, "[Stop]")
  return test and true or false, stop and true or false
end

-- Game events -----------------------------------------------------------

-- With "Log events" on, every event goes to logger.txt for troubleshooting.
local function debug_log(fmt, ...)
  if S.debug then print("Haptics event: " .. string.format(fmt, ...)) end
end

local function player_entity()
  local players = EntityGetWithTag("player_unit")
  return players and players[1]
end

-- Kicks: the game spawns every entity listed in the KickComponent's
-- kick_entities at the kick point. Our marker checks what the kick hit.
-- Some perks rewrite that list, so this is re-checked every second.
local KICK_MARKER = MOD_PATH .. "files/kick_marker.xml"
local function ensure_kick_hook(player)
  for _, kc in ipairs(EntityGetComponent(player, "KickComponent") or {}) do
    local list = tostring(ComponentGetValue2(kc, "kick_entities") or "")
    if not list:find(KICK_MARKER, 1, true) then
      ComponentSetValue2(kc, "kick_entities", list == "" and KICK_MARKER or (list .. "," .. KICK_MARKER))
    end
  end
end

-- Hook scripts run in their own Lua states and report through globals.
local function take_global(name)
  local v = tonumber(GlobalsGetValue(name, "0")) or 0
  if v ~= 0 then GlobalsSetValue(name, "0") end
  return v
end

local function read_game_events(t)
  local shots = take_global("noita_haptics_shot_count")
  local shot_power = take_global("noita_haptics_shot_power")
  local hit = take_global("noita_haptics_hit")
  local explosive = take_global("noita_haptics_hit_explosion") > 0
  local kick = take_global("noita_haptics_kick")

  if S.muted then return end
  if shots > 0 then
    S.engine:shot(t, shot_power, shots)
    S.last_hook_shot = t
    debug_log("shot x%d power %.2f (hook)", shots, shot_power)
  end
  if hit > 0 then
    S.engine:hit(t, hit, explosive)
    debug_log("hit %.0f%% of max hp%s", hit * 100, explosive and " (explosion)" or "")
  end
  if kick > 0 then
    S.engine:kick(t, kick)
    debug_log("kick connected (%s)", kick >= 2 and "creature" or "item/prop/body")
  end

  if t - S.hp_checked >= 0.25 then
    S.hp_checked = t
    S.hp_share = 1
    local player = player_entity()
    local dm = player and EntityGetFirstComponent(player, "DamageModelComponent")
    if dm then
      local hp = ComponentGetValue2(dm, "hp") or 0
      local max_hp = ComponentGetValue2(dm, "max_hp") or 0
      if max_hp > 0 then S.hp_share = hp / max_hp end
    end
  end
  S.engine:heartbeat(t, S.hp_share, 0.25)

  local player = player_entity()
  if player and t - (S.kick_hook_checked or -1) >= 1 then
    S.kick_hook_checked = t
    ensure_kick_hook(player)
  end
  local own_count, own_power = 0, 0
  for _, ev in ipairs(S.watch:update(t, player)) do
    if ev.type == "explosion" then
      S.engine:explosion(t, ev.shake, ev.radius, ev.distance)
      debug_log("explosion shake %.1f radius %d at %d px", ev.shake, ev.radius or 0, ev.distance)
    elseif ev.type == "shot_shake" then
      S.engine:shot_shake(t, ev.shake, ev.distance)
      debug_log("screen-shaking shot by another, shake %.1f at %d px", ev.shake, ev.distance)
    elseif ev.type == "own_shot" then
      own_count = own_count + 1
      if ev.power > own_power then own_power = ev.power end
    end
  end
  -- Backup for shots the shot hook did not report (seen as new projectiles
  -- from Minä on screen). Skipped when the hook just reported a shot.
  if own_count > 0 and t - (S.last_hook_shot or -1) > 0.2 then
    S.engine:shot(t, own_power, own_count)
    debug_log("shot x%d power %.2f (seen on screen, hook was silent)", own_count, own_power)
  end
  S.zap = ((S.gains.electric or 1) > 0) and S.world_watch.electric_charge(player) or nil
  S.engine:set_electric_charge(S.zap)
end

local function tick()
  if S.failed then return end
  if not S.client then setup() if S.failed then return end end

  local t = now()
  read_settings(t)

  local want_test, want_panic = draw_panel()
  if key_pressed(KEY_PANIC) then want_panic = true end
  if key_pressed(KEY_TEST) then want_test = true end

  if want_panic then panic() end
  if want_test then
    S.muted = false
    if S.client:is_ready() and S.client:device_count() > 0 then
      GamePrint("Haptics: motor test")
      S.engine:motor_test(t)
    else
      GamePrint("Haptics: no device yet. Is Intiface Central running with its server started?")
    end
  end

  if in_world_update and not S.paused and (not S.dead or S.after_death) then read_game_events(t) end

  -- UI actions (also while the inventory pauses the game)
  local player_for_ui = player_entity()
  for _, what in ipairs(S.ui_watch:update(player_for_ui)) do
    if not S.muted then S.engine:ui(t, what) end
  end

  -- While the inventory pauses the game, only UI clicks come through.
  local ui_only = S.paused and S.inventory_pause and S.stop_on_pause
  local silent = S.muted or (S.paused and S.stop_on_pause and not ui_only)
  -- The death wave plays out even if the game pauses for the game-over screen.
  local paused_filter = nil
  if ui_only then paused_filter = { ui = true, death = true }
  elseif silent and not S.muted and S.dying_until and t < S.dying_until then
    silent = false
    paused_filter = { death = true }
  end
  local levels = S.engine:levels(t, paused_filter)
  local steady, hits = levels.ambient, levels.impulse
  if in_world_update and not S.paused and S.idle > steady then steady = S.idle end
  if S.combine then
    local both = math.max(steady, hits)
    steady, hits = both, both
  end

  -- Smoothing: glide up over `rise` seconds, fade down over `fall` seconds.
  local dt = t - (S.last_tick or t)
  S.last_tick = t
  if silent then
    -- muting and pausing are immediate, never smoothed
    S.smooth_steady.value, S.smooth_hits.value = 0, 0
  end
  steady = smoother.step(S.smooth_steady, silent and 0 or steady, dt, S.rise, S.fall)
  hits = smoother.step(S.smooth_hits, silent and 0 or hits, dt, S.rise, S.fall)

  local cap = silent and 0 or S.max_intensity
  steady, hits = steady * cap, hits * cap
  if S.swap then steady, hits = hits, steady end
  S.client:set_level(1, steady)
  S.client:set_level(2, hits)

  S.client:update(t)
end

local function safe_tick()
  local ok, err = pcall(tick)
  if not ok then
    S.failed = true
    log("Haptics: stopped after an error: " .. tostring(err))
    if S.client then pcall(function() S.client:close() end) end
  end
end

function OnWorldPostUpdate()
  in_world_update = true
  safe_tick()
  in_world_update = false
end

function OnPausePreUpdate()
  safe_tick()
end

function OnPausedChanged(is_paused, is_inventory_pause)
  S.paused = is_paused
  S.inventory_pause = is_inventory_pause and true or false
end

local HOOK_TAG = "noita_haptics_hook"

function OnPlayerSpawned(player)
  S.dead = false
  S.dying_until = nil
  -- The player entity is saved with the run, so only add hooks once.
  local existing = EntityGetComponentIncludingDisabled(player, "LuaComponent", HOOK_TAG)
  if existing and #existing > 0 then return end
  EntityAddComponent2(player, "LuaComponent", {
    _tags = HOOK_TAG,
    script_shot = MOD_PATH .. "files/player_shot.lua",
    execute_every_n_frame = -1,
  })
  EntityAddComponent2(player, "LuaComponent", {
    _tags = HOOK_TAG,
    script_damage_received = MOD_PATH .. "files/player_damage.lua",
    execute_every_n_frame = -1,
  })
end

function OnPlayerDied(player_entity)
  if not S.engine then return end
  S.engine:clear()
  S.dead = true
  if S.muted then
    if S.client then S.client:stop_all() end
    return
  end
  local t = now()
  S.engine:death(t)
  S.dying_until = t + 6
end
