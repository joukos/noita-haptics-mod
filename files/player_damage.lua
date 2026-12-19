-- Runs in the player's LuaComponent when the player takes damage.
-- Passes the hit size (share of max HP) to init.lua through game globals.

function damage_received(damage, message, entity_thats_responsible, is_fatal, projectile_thats_responsible)
  if not damage or damage <= 0 then return end -- healing
  local share = 0.1
  pcall(function()
    local player = GetUpdatedEntityID()
    local dm = EntityGetFirstComponent(player, "DamageModelComponent")
    if dm then
      local max_hp = ComponentGetValue2(dm, "max_hp") or 0
      if max_hp > 0 then share = damage / max_hp end
    end
  end)
  local best = tonumber(GlobalsGetValue("spells_to_pleasure_hit", "0")) or 0
  if share > best then GlobalsSetValue("spells_to_pleasure_hit", tostring(share)) end
  if type(message) == "string" and message:lower():find("explo") then
    GlobalsSetValue("spells_to_pleasure_hit_explosion", "1")
  end
end
