-- Scripted screen shakes: earthquakes when the Holy Mountain collapses, meteor
-- and other rains, boss attacks, the Sun... The game's scripts shake the
-- screen with GameScreenshake(strength, x, y), and those scripts run in their
-- own Lua states, so init.lua cannot see the call.
--
-- At load time init.lua puts one line in front of each vanilla script that
-- calls it. The line wraps GameScreenshake in that script's state: it notes the
-- strongest shake (lessened with distance from the camera) in a game global,
-- then calls the game's own function with exactly the same arguments.
-- The line goes on the script's first line, so error line numbers stay right.

local M = {}

M.GLOBAL = "spells_to_pleasure_quake"

-- Shake strength halves at this distance from the camera (pixels).
M.REACH = 300

M.WRAPPER = table.concat({
  "if not __spells_to_pleasure_shake and GameScreenshake then",
  " __spells_to_pleasure_shake = GameScreenshake;",
  " GameScreenshake = function(...)",
  "  pcall(function(s, x, y)",
  "   s = tonumber(s) or 0",
  "   local d = 0",
  "   if x and y then local cx, cy = GameGetCameraPos(); d = math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) end",
  "   local v = s / (1 + (d / " .. M.REACH .. ") ^ 2)",
  "   if v > (tonumber(GlobalsGetValue('" .. M.GLOBAL .. "', '0')) or 0) then",
  "    GlobalsSetValue('" .. M.GLOBAL .. "', tostring(v)) end",
  "  end, ...)",
  "  return __spells_to_pleasure_shake(...)",
  " end",
  "end; ",
}, " ")

-- Every vanilla script that calls GameScreenshake (Noita 2024 data).
M.FILES = {
  "data/entities/animals/boss_centipede/boss_centipede_update.lua",
  "data/entities/animals/boss_limbs/boss_limbs_update.lua",
  "data/entities/animals/ending_placeholder/boss_limbs/boss_limbs_update.lua",
  "data/scripts/animals/necromancer_shop_death.lua",
  "data/scripts/animals/spawn_worms.lua",
  "data/scripts/biomes/desert.lua",
  "data/scripts/biomes/lake_statue.lua",
  "data/scripts/buildings/altar_collapse.lua",
  "data/scripts/buildings/endcrystal.lua",
  "data/scripts/buildings/funroom_check.lua",
  "data/scripts/buildings/spawn_chests.lua",
  "data/scripts/buildings/spawn_fish_rain.lua",
  "data/scripts/buildings/spawn_mimic_potion_rain.lua",
  "data/scripts/buildings/spawn_utility_boxes.lua",
  "data/scripts/buildings/sun/spot_4.lua",
  "data/scripts/buildings/sun/sun_collision.lua",
  "data/scripts/buildings/temple_check_for_leaks.lua",
  "data/scripts/buildings/workshop_collapse.lua",
  "data/scripts/items/orb_boss_scream.lua",
  "data/scripts/items/stonestone.lua",
  "data/scripts/magic/beam_from_sky.lua",
  "data/scripts/magic/greed_curse/spawn_meteors.lua",
  "data/scripts/magic/greed_curse/spawn_meteors_simple.lua",
  "data/scripts/projectiles/destruction.lua",
  "data/scripts/projectiles/mass_polymorph.lua",
  "data/scripts/projectiles/meteor_rain.lua",
  "data/scripts/projectiles/rain_gold.lua",
  "data/scripts/projectiles/worm_rain.lua",
  "data/scripts/streaming_integration/scripts/fireworks.lua",
  "data/scripts/streaming_integration/scripts/rain_barrel.lua",
  "data/scripts/streaming_integration/scripts/rain_blackhole.lua",
  "data/scripts/streaming_integration/scripts/rain_bomb.lua",
  "data/scripts/streaming_integration/scripts/rain_gold.lua",
  "data/scripts/streaming_integration/scripts/rain_hiisi.lua",
  "data/scripts/streaming_integration/scripts/rain_potion.lua",
  "data/scripts/streaming_integration/scripts/rain_worm.lua",
}

-- Put the wrapper in front of every listed script. Only valid while mods load
-- (init.lua's top level). Returns how many scripts were hooked.
function M.install()
  if not (ModTextFileGetContent and ModTextFileSetContent) then return 0 end
  local n = 0
  for _, file in ipairs(M.FILES) do
    local ok, content = pcall(ModTextFileGetContent, file)
    if ok and type(content) == "string" and content ~= ""
       and not content:find("__spells_to_pleasure_shake", 1, true) then
      if pcall(ModTextFileSetContent, file, M.WRAPPER .. content) then n = n + 1 end
    end
  end
  return n
end

return M
