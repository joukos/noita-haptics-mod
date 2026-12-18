-- Watches inventory and UI actions and reports them as events:
--   "open" / "close"   inventory opened or closed
--   "grab" / "drop"    left mouse pressed / released while the inventory is open
--   "move"             an item or spell changed slot, wand or inventory
--   "switch"           the held item changed (outside the inventory)
-- Runs in init.lua's state, also while the inventory pauses the game.

local M = {}
local Watch = {}
Watch.__index = Watch

local MOUSE_LEFT = 1

function M.new()
  return setmetatable({ open = false, signature = nil, held = nil, mouse_was_down = false }, Watch)
end

local function slot_of(item)
  local ic = EntityGetFirstComponentIncludingDisabled(item, "ItemComponent")
  if not ic then return "-" end
  local ok, x, y = pcall(ComponentGetValue2, ic, "inventory_slot")
  if not ok then return "?" end
  return tostring(x) .. "," .. tostring(y)
end

-- A string that changes whenever anything in the inventory moves.
local function inventory_signature(player)
  local parts = {}
  local function add(item)
    parts[#parts + 1] = item .. "@" .. tostring(EntityGetParent(item)) .. ":" .. slot_of(item)
  end
  for _, item in ipairs(GameGetAllInventoryItems(player) or {}) do
    add(item)
    -- spells inside wands
    for _, child in ipairs(EntityGetAllChildren(item) or {}) do
      if EntityGetFirstComponentIncludingDisabled(child, "ItemComponent") then add(child) end
    end
  end
  table.sort(parts)
  return table.concat(parts, ";")
end

local function mouse_edges(self)
  local down = false
  if InputIsMouseButtonDown then down = InputIsMouseButtonDown(MOUSE_LEFT) and true or false end
  local just_down = InputIsMouseButtonJustDown and InputIsMouseButtonJustDown(MOUSE_LEFT) or false
  local just_up = InputIsMouseButtonJustUp and InputIsMouseButtonJustUp(MOUSE_LEFT) or false
  local pressed = just_down or (down and not self.mouse_was_down)
  local released = just_up or (not down and self.mouse_was_down)
  self.mouse_was_down = down or (just_down and not just_up)
  return pressed, released
end

function Watch:update(player)
  local events = {}
  if not player then return events end
  local open = GameIsInventoryOpen() and true or false

  if open ~= self.open then
    events[#events + 1] = open and "open" or "close"
    self.open = open
    self.signature = open and inventory_signature(player) or nil
  end

  local pressed, released = mouse_edges(self)
  if open then
    if pressed then events[#events + 1] = "grab" end
    if released then events[#events + 1] = "drop" end
    local sig = inventory_signature(player)
    if self.signature and sig ~= self.signature then events[#events + 1] = "move" end
    self.signature = sig
  else
    local inv = EntityGetFirstComponentIncludingDisabled(player, "Inventory2Component")
    local ok, held = pcall(ComponentGetValue2, inv, "mActiveItem")
    held = ok and held or nil
    if self.held ~= nil and held ~= self.held then events[#events + 1] = "switch" end
    self.held = held
  end
  return events
end

return M
