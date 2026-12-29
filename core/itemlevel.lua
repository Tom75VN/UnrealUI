-- unrealUI :: core/itemlevel.lua
--
-- Item levels: one item's, and the average of a unit's worn gear. Both clients.
--
-- The client gives none: GetItemInfo's fourth return is the required level and
-- GetAverageItemLevel does not exist (knowledge.json /
-- items.getiteminfo_fourth_return_is_required_level). The numbers come from
-- Database/item_level.lua (VMaNGOS 1.12, tools/make_item_levels.py); an item
-- missing there (custom gear) has no level and is left out of the average.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end
local U = UnrealUI

local L = {
  -- Head to ranged without the shirt (4): 17 slots. The tabard (19) and the
  -- ammo (0) never count.
  SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 },
  MAIN_HAND = 16,
  OFF_HAND = 17,
  TWO_HAND = 1000, -- added to a two-handed weapon's level in the database
  GOLD = { 1.00, 0.82, 0.00 },
  items = type(UnrealUIItemLevelDB) == "table" and UnrealUIItemLevelDB or {},
}
U.itemLevel = L
UnrealUIItemLevelDB = nil

-- An empty slot answers with a link to item 0
-- (inventory.empty_slot_link_returns_item_zero).
function L.ItemID(link)
  local id = link
  if type(link) == "string" then
    local _, _, found = string.find(link, "item:(%d+)")
    id = tonumber(found)
  end
  if type(id) ~= "number" or id <= 0 then return nil end
  return id
end

-- The item's level and whether it takes both hands; nil when unknown.
function L.Get(link)
  local id = L.ItemID(link)
  local level = id and L.items[id]
  if not level then return nil end
  if level >= L.TWO_HAND then return level - L.TWO_HAND, true end
  return level, false
end

-- The tooltip line of an item, or nil.
function L.Line(link)
  local level = L.Get(link)
  return level and U.L("ITEMLEVEL_LINE", level) or nil
end

-- Whether a tooltip text is that line.
function L.IsLine(text)
  if type(text) ~= "string" then return false end
  local _, _, level = string.find(text, "(%d+)")
  return level ~= nil and text == U.L("ITEMLEVEL_LINE", tonumber(level))
end

-- The average over the 17 slots, rounded down as Retail shows it, or nil with
-- no known gear worn. `read(unit, slot)` returns a slot's item link. An empty
-- slot counts 0; a two-handed weapon with a free off hand counts for both.
function L.Average(read, unit)
  local total, count, known = 0, 0, 0
  local mainLevel, offEmpty
  local i
  for i = 1, table.getn(L.SLOTS) do
    local slot = L.SLOTS[i]
    local link = read(unit, slot)
    if L.ItemID(link) then
      local level, twoHand = L.Get(link)
      if level then
        total, count, known = total + level, count + 1, known + 1
        if slot == L.MAIN_HAND and twoHand then mainLevel = level end
      end
    else
      count = count + 1
      if slot == L.OFF_HAND then offEmpty = true end
    end
  end
  if known == 0 then return nil end
  if mainLevel and offEmpty then total = total + mainLevel end
  return math.floor(total / count)
end

function L.ReadLink(unit, slot)
  local ok, link = pcall(GetInventoryItemLink, unit, slot)
  return ok and link or nil
end

function L.Unit(unit)
  return L.Average(L.ReadLink, unit)
end

-- "  iLvl 62" in gold, to follow a level line; "" when unknown.
function L.Suffix(unit)
  local level = L.Unit(unit)
  return level and "  |cffffd100" .. U.L("ITEMLEVEL_SHORT", level) .. "|r" or ""
end

-- The item's level in a gear slot's corner (desktop; M.itemLevel). It sits on
-- its own child frame, above the slot's quality glow.
function L.PaintSlot(button, link)
  if not button then return end
  local level = L.Get(link)
  local layer = button.uuiItemLevel
  if not level then
    if layer then pcall(layer.Hide, layer) end
    return
  end
  local token = U.media.itemLevel
  if not layer then
    local ok, frame = pcall(CreateFrame, "Frame", nil, button)
    if not ok or not frame then return end
    pcall(frame.EnableMouse, frame, false)
    pcall(frame.SetAllPoints, frame, button)
    local levelOk, base = pcall(button.GetFrameLevel, button)
    if levelOk and tonumber(base) then
      pcall(frame.SetFrameLevel, frame, base + token.raise)
    end
    frame.uuiText = U.CreateLabel(frame, {
      size = token.size, flags = "OUTLINE", inherits = "NumberFontNormal",
      color = token.color,
    })
    if frame.uuiText then
      frame.uuiText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", token.x, token.y)
    end
    button.uuiItemLevel, layer = frame, frame
  end
  if layer.uuiText and layer.uuiLevel ~= level then
    layer.uuiLevel = level
    pcall(layer.uuiText.SetText, layer.uuiText, tostring(level))
  end
  pcall(layer.Show, layer)
end
