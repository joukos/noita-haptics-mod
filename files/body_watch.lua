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
--   self.liquid = nil, or { depth = 0..1, submerged = bool, material = name }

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
  return events
end

return M
