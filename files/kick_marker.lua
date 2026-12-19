-- Runs once when the kick marker appears at the kick point. Checks whether the
-- kick connected with anything and reports it to init.lua through a global:
-- 2 = a creature, 1 = an item or prop, nothing if the kick hit only air.

local marker = GetUpdatedEntityID()
local x, y = EntityGetTransform(marker)
local players = EntityGetWithTag("player_unit") or {}
local player = players[1]

local function is_player_part(id)
  if id == marker or id == player then return true end
  local root = EntityGetRootEntity(id)
  return root == player
end

local best = 0
for _, id in ipairs(EntityGetInRadius(x, y, 14) or {}) do
  if not is_player_part(id) then
    if EntityGetFirstComponent(id, "DamageModelComponent") then
      best = 2
    elseif best < 1 and (EntityGetFirstComponent(id, "PhysicsBodyComponent")
        or EntityGetFirstComponent(id, "ItemComponent")
        or EntityGetFirstComponent(id, "VelocityComponent")) then
      best = 1
    end
  end
end

-- Rocks, boulders and loose debris are physics bodies whose entity centre can
-- be far from the kick point (or that have no entity at all), so also ask the
-- physics world what is right at the foot.
if best < 1 and PhysicsBodyIDQueryBodies then
  local ok, bodies = pcall(PhysicsBodyIDQueryBodies, x - 6, y - 6, x + 6, y + 6)
  if ok and bodies and #bodies > 0 then best = 1 end
end

if best > 0 then
  local prev = tonumber(GlobalsGetValue("spells_to_pleasure_kick", "0")) or 0
  if best > prev then GlobalsSetValue("spells_to_pleasure_kick", tostring(best)) end
end

EntityKill(marker)
