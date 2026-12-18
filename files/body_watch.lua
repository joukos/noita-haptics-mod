-- Watches Minä's own body each frame, with the game's own values:
--
--  * Landing: CharacterDataComponent.is_on_ground turning on. The fall is
--    measured from the highest point since leaving the ground, and her
--    downward speed (mVelocity) just before touching down.
--  * Liquids: DamageModelComponent.mLiquidCount (how many cells around her
--    are liquid), mAirAreWeInWater (head under: the drowning check) and
--    mLiquidMaterialWeAreIn (which liquid; the game notes it "may not be the
--    most accurate").
--
-- update() returns events and keeps `liquid` up to date:
--   { type = "land", fall = px, speed = px/s, in_liquid = bool }
--   { type = "splash", speed = px/s, material = name }
--   { type = "telekinesis", action = "grab" | "throw" | "drop", size = 0..1 }
--   self.liquid = nil, or { depth = 0..1, submerged = bool, material = name }
--
-- Telekinetic Kick perk: the perk gives her a TelekinesisComponent whose
-- mBodyID is the physics body she is holding (0 = none). It turning non-zero
-- is a grab; turning back to 0 is a throw if she just pressed kick
-- (ControlsComponent.mButtonFrameKick), otherwise the object slipped away.

local M = {}
local Watch = {}
Watch.__index = Watch

-- Small hops and steps don't count as landings.
M.MIN_FALL = 14          -- px
M.MIN_SPEED = 120        -- px/s
-- mLiquidCount at which she counts as fully in it.
M.FULL_LIQUID = 12

function M.new()
  return setmetatable({ on_ground = nil, top_y = nil, vy = 0, liquid_count = 0, liquid = nil }, Watch)
end

local function get2(comp, field)
  if not comp then return nil end
  local ok, a, b = pcall(ComponentGetValue2, comp, field)
  if ok then return a, b end
end

local function material_name(id)
  id = tonumber(id)
  if not id or id < 0 or not CellFactory_GetName then return nil end
  local ok, name = pcall(CellFactory_GetName, id)
  if ok and type(name) == "string" and name ~= "" then return name end
end

function Watch:reset()
  self.on_ground, self.top_y, self.vy, self.liquid_count, self.liquid = nil, nil, 0, 0, nil
  self.tk_body, self.tk_size, self.tk_comp, self.tk_wait, self.tk_state = nil, nil, nil, nil, nil
end

-- Object size for the telekinesis effects, 0..1 (about 40 px across = 1).
local function tk_size(tk)
  local extent = tonumber(get2(tk, "mStartBodyMaxExtent")) or 0
  if extent <= 0 then return 0.4 end
  return math.max(0, math.min(1, extent / 40))
end

-- The perk may put its TelekinesisComponent on Minä or on a child entity
-- (the component reads kick input from its root entity), so look in both.
-- The search runs about once a second until found; then the found
-- component is reused while it still answers.
local function find_telekinesis(player)
  local function on(e)
    if EntityGetFirstComponentIncludingDisabled then
      return EntityGetFirstComponentIncludingDisabled(e, "TelekinesisComponent")
    end
    return EntityGetFirstComponent(e, "TelekinesisComponent")
  end
  local tk = on(player)
  if tk then return tk end
  for _, child in ipairs((EntityGetAllChildren and EntityGetAllChildren(player)) or {}) do
    tk = on(child)
    if tk then return tk end
  end
end

-- What the telekinesis component holds: state (0 = nothing, 1 = holding)
-- and body (the held physics body, 0 = none). ComponentGetValue2 can't read
-- the 64-bit mBodyID, so it's read with the older ComponentGetValue, which
-- gives text. Both nil when the component is gone.
local function read_telekinesis(tk)
  local state = tonumber(get2(tk, "mState"))
  local body
  if ComponentGetValue then
    local ok, text = pcall(ComponentGetValue, tk, "mBodyID")
    if ok then body = tonumber(text) end
    if state == nil then
      ok, text = pcall(ComponentGetValue, tk, "mState")
      if ok then state = tonumber(text) end
    end
  end
  return state, body
end

function Watch:telekinesis(player, events)
  local state, body
  if self.tk_comp then
    state, body = read_telekinesis(self.tk_comp)
    if self.tk_player ~= player or (state == nil and body == nil) then self.tk_comp = nil end
  end
  if not self.tk_comp then
    self.tk_wait = (self.tk_wait or 0) - 1
    if self.tk_wait > 0 then self.tk_body = nil return end
    self.tk_wait = 60
    self.tk_comp, self.tk_player = find_telekinesis(player), player
    if not self.tk_comp then self.tk_body = nil return end
    state, body = read_telekinesis(self.tk_comp)
    if self.tk_comp ~= self.tk_reported then
      self.tk_reported = self.tk_comp
      events[#events + 1] = { type = "telekinesis", action = "found", state = state, body = body }
    end
  end
  local tk = self.tk_comp
  -- The held body tells best; the state is the fallback.
  local held
  if body ~= nil then held = body ~= 0 else held = (state or 0) ~= 0 end
  if state ~= self.tk_state then
    events[#events + 1] = { type = "telekinesis", action = "state", state = state, body = body }
    self.tk_state = state
  end
  if held and not self.tk_body then
    self.tk_size = tk_size(tk)
    events[#events + 1] = { type = "telekinesis", action = "grab", size = self.tk_size }
  elseif not held and self.tk_body then
    local action = "drop"
    local controls = EntityGetFirstComponent(player, "ControlsComponent")
    local kick_frame = tonumber(get2(controls, "mButtonFrameKick"))
    local frame = GameGetFrameNum and GameGetFrameNum()
    if kick_frame and frame and frame - kick_frame <= 10 then action = "throw" end
    events[#events + 1] = { type = "telekinesis", action = action, size = self.tk_size or 0.4 }
  end
  self.tk_body = held or nil
end

function Watch:update(player)
  local events = {}
  if not player then self:reset() return events end
  local cd = EntityGetFirstComponent(player, "CharacterDataComponent")
  local dm = EntityGetFirstComponent(player, "DamageModelComponent")
  local _, y = EntityGetTransform(player)
  y = tonumber(y) or 0

  -- liquids
  local count = tonumber(get2(dm, "mLiquidCount")) or 0
  local submerged = get2(dm, "mAirAreWeInWater") and true or false
  local material = nil
  if count > 0 then material = material_name(get2(dm, "mLiquidMaterialWeAreIn")) end
  if count > 0 and self.liquid_count == 0 and self.vy >= M.MIN_SPEED then
    events[#events + 1] = { type = "splash", speed = self.vy, material = material }
  end
  self.liquid_count = count
  if count > 0 or submerged then
    self.liquid = {
      depth = submerged and 1 or math.min(1, count / M.FULL_LIQUID),
      submerged = submerged,
      material = material,
    }
  else
    self.liquid = nil
  end

  -- landing
  local on_ground = get2(cd, "is_on_ground") and true or false
  local _, vy = get2(cd, "mVelocity")
  vy = tonumber(vy) or 0
  -- a jump of hundreds of pixels in one frame is a teleport, not a fall
  if self.last_y and math.abs(y - self.last_y) > 200 then self.top_y = y end
  self.last_y = y
  if self.on_ground == false then
    if not self.top_y or y < self.top_y then self.top_y = y end
    if on_ground then
      local fall = y - (self.top_y or y)
      local speed = math.max(self.vy, vy)
      if fall >= M.MIN_FALL or speed >= M.MIN_SPEED * 2 then
        events[#events + 1] = { type = "land", fall = fall, speed = speed, in_liquid = count > 0 }
      end
    end
  end
  if on_ground then self.top_y = nil else
    if self.on_ground ~= false then self.top_y = y end
  end
  self.on_ground = on_ground
  self.vy = vy
  self:telekinesis(player, events)
  return events
end

return M
