-- Runs in the player's LuaComponent (its own Lua state), once per projectile
-- the player fires. Passes a strength to init.lua through game globals.

function shot(projectile_entity_id)
  local power = 0.3
  local ok = pcall(function()
    local comp = EntityGetFirstComponentIncludingDisabled(projectile_entity_id, "ProjectileComponent")
    if not comp then return end
    -- damage is in units of 25 HP
    local damage = ComponentGetValue2(comp, "damage") or 0
    power = power + math.min(0.4, damage * 0.4)
    local radius = ComponentObjectGetValue2(comp, "config_explosion", "explosion_radius") or 0
    if radius > 0 then power = power + math.min(0.3, radius / 60) end
    -- how hard the game itself shakes the screen when this is fired
    local kick = ComponentGetValue2(comp, "camera_shake_when_shot") or 0
    power = power + math.min(0.4, kick / 20)
  end)
  if not ok then power = 0.3 end
  if power > 1 then power = 1 end

  local count = tonumber(GlobalsGetValue("noita_haptics_shot_count", "0")) or 0
  local best = tonumber(GlobalsGetValue("noita_haptics_shot_power", "0")) or 0
  GlobalsSetValue("noita_haptics_shot_count", tostring(count + 1))
  if power > best then GlobalsSetValue("noita_haptics_shot_power", tostring(power)) end
end
