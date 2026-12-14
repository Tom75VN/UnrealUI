-- unrealUI :: modules/roguepoison.lua
--
-- Rogue poison code shared by both clients:
--   * which bag items are poisons, and putting one on a weapon (desktop
--     modules/rogue.lua Shift-clicks, mobile/bagsdetail.lua buttons);
--   * charge counts over the client's own weapon enchant icons. Desktop
--     modules/buffframe.lua drives them with its anchor and visibility; on
--     mobile, where that module is off, they drive themselves against UIParent.
--
-- The native buttons are only read: each count sits on an unrealUI frame placed
-- from the button's rect, never parented or anchored to it.

if not UnrealUI then return end
local U = UnrealUI
local M = U.media

local charges = {
  -- Resolved by exact stock name each pass; no native child is retained.
  BUTTONS = { "TempEnchant1", "TempEnchant2" },
  SIZE = 30,  -- stock buff icon side, until the button's rect is read
  overlays = {},
}

function charges.IsRogue()
  if charges.isRogue == nil then
    local ok, _, token = pcall(UnitClass, "player")
    if ok and type(token) == "string" then charges.isRogue = token == "ROGUE" end
  end
  return charges.isRogue or false
end

U.IsRogue = charges.IsRogue

-- ---------------------------------------------------------------------------
-- Poison items
-- ---------------------------------------------------------------------------
local poison = {
  subTypes = {
    Poison = true,
    Poisons = true,
    ["毒药"] = true,
    ["毒藥"] = true,
    ["Яд"] = true,
    ["Яды"] = true,
  },
  consumableTypes = {
    Consumable = true,
    ["消耗品"] = true,
    ["Расходуемые"] = true,
    Consommable = true,
  },
  -- Standard Rogue poisons use one of these item/spell icons. This is a
  -- fallback for clients that report their subtype as Item Enhancement rather
  -- than Poison; the Consumable class check keeps similarly named equipment
  -- and abilities out of the path.
  textures = {
    ability_poisons = true,
    ability_poisonsting = true,
    spell_nature_nullifydisease = true,
    ability_rogue_dualweild = true,
    inv_misc_herb_16 = true,
  },
}

-- Official client documentation records the tuple as name, link, quality,
-- minLevel, type, subType, stackCount, equipLoc, texture.
function poison.Info(item)
  local ok, _, _, _, _, itemType, itemSubType, _, _, texture =
    pcall(GetItemInfo, item)
  if not ok then return nil end
  return itemType, itemSubType, texture
end

function U.IsPoisonItem(bag, slot)
  local linkOk, link = pcall(GetContainerItemLink, bag, slot)
  if not linkOk or not link then return false end

  local itemType, itemSubType, texture = poison.Info(link)
  if not itemType then
    -- By item number, as mobile/bagsdetail.lua reads it.
    local _, _, id = string.find(link, "item:(%d+)")
    if id then itemType, itemSubType, texture = poison.Info(tonumber(id)) end
  end
  if poison.subTypes[itemSubType] then return true end
  if not poison.consumableTypes[itemType] then return false end

  if type(texture) ~= "string" then
    local textureOk, containerTexture = pcall(GetContainerItemInfo, bag, slot)
    if textureOk then texture = containerTexture end
  end
  if type(texture) ~= "string" then return false end

  local lower = string.lower(texture)
  local token
  for token in pairs(poison.textures) do
    if string.find(lower, token, 1, true) then return true end
  end
  return false
end

-- `inventorySlot`: 16 main hand, 17 off hand.
function U.ApplyPoison(bag, slot, inventorySlot)
  local useOk = pcall(UseContainerItem, bag, slot)
  if not useOk then return end

  -- Do not pick the weapon up if using the item failed to produce an item-
  -- targeting spell cursor (cooldown, combat restriction, unusable item, ...).
  local isTargeting = U.G("SpellIsTargeting")
  if type(isTargeting) == "function" then
    local targetOk, targeting = pcall(isTargeting)
    if targetOk and not targeting then return end
  end

  pcall(PickupInventoryItem, inventorySlot)
end

-- ---------------------------------------------------------------------------
-- Charge counts
-- ---------------------------------------------------------------------------

function charges.Hide(index)
  local overlay = charges.overlays[index]
  if overlay then overlay:Hide() end
end

function charges.Overlay(index, parent)
  local overlay = charges.overlays[index]
  if overlay then return overlay end

  overlay = CreateFrame("Frame", nil, parent)
  overlay:SetWidth(charges.SIZE)
  overlay:SetHeight(charges.SIZE)
  overlay.label = U.CreateLabel(overlay, {
    size = M.fontSize.small,
    color = M.color.text,
    inherits = "GameFontNormalSmall",
  })
  if overlay.label then
    overlay.label:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -1, 1)
  end
  overlay:Hide()
  charges.overlays[index] = overlay
  return overlay
end

-- left, bottom, width, height in `parent` units, or nil. The two scales differ
-- only if the client or a skin scales the enchant container.
function charges.Rect(frame, parent)
  local okLeft, left = pcall(frame.GetLeft, frame)
  local okBottom, bottom = pcall(frame.GetBottom, frame)
  local okWidth, width = pcall(frame.GetWidth, frame)
  local okHeight, height = pcall(frame.GetHeight, frame)
  left = okLeft and tonumber(left) or nil
  bottom = okBottom and tonumber(bottom) or nil
  width = okWidth and tonumber(width) or nil
  height = okHeight and tonumber(height) or nil
  if not left or not bottom or not width or not height then return nil end
  if width <= 0 or height <= 0 then return nil end

  local okOwn, own = pcall(frame.GetEffectiveScale, frame)
  local okBase, base = pcall(parent.GetEffectiveScale, parent)
  own = okOwn and tonumber(own) or nil
  base = okBase and tonumber(base) or nil
  local ratio = (own and base and own > 0 and base > 0) and own / base or 1
  return left * ratio, bottom * ratio, width * ratio, height * ratio
end

-- The hand an enchant icon stands for. The client stamps the inventory slot on
-- the button and the order is not fixed (stock 1.12 puts the off hand first);
-- a button with no slot is read in that stock order.
function charges.Slot(index, button, hasOff)
  local ok, id = pcall(button.GetID, button)
  id = ok and tonumber(id) or nil
  if id == 16 or id == 17 then return id end
  return (index == 1 and hasOff) and 17 or 16
end

function charges.Place(index, parent, mainCount, offCount, hasOff)
  local button = U.G(charges.BUTTONS[index])
  local count = mainCount
  if button and charges.Slot(index, button, hasOff) == 17 then count = offCount end
  local shown = false
  if count and count >= 1 and button then
    local ok, value = pcall(button.IsShown, button)
    shown = ok and value and value ~= 0
  end
  if not shown then return charges.Hide(index) end

  local left, bottom, width, height = charges.Rect(button, parent)
  local okLeft, parentLeft = pcall(parent.GetLeft, parent)
  local okBottom, parentBottom = pcall(parent.GetBottom, parent)
  parentLeft = okLeft and tonumber(parentLeft) or nil
  parentBottom = okBottom and tonumber(parentBottom) or nil
  if not left or not parentLeft or not parentBottom then
    return charges.Hide(index)
  end

  local overlay = charges.Overlay(index, parent)
  local x, y = left - parentLeft, bottom - parentBottom
  if overlay.uuiX ~= x or overlay.uuiY ~= y or
     overlay.uuiWidth ~= width or overlay.uuiHeight ~= height then
    overlay:ClearAllPoints()
    overlay:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    overlay:SetWidth(width)
    overlay:SetHeight(height)
    overlay.uuiX, overlay.uuiY = x, y
    overlay.uuiWidth, overlay.uuiHeight = width, height
  end

  -- Mobile has no anchor to inherit from: take the button's own strata, so a
  -- window covering the icon covers the count.
  local okStrata, strata = pcall(button.GetFrameStrata, button)
  if U.mobile and okStrata and type(strata) == "string" and
     overlay.uuiStrata ~= strata then
    pcall(overlay.SetFrameStrata, overlay, strata)
    overlay.uuiStrata, overlay.uuiLevel = strata, nil
  end
  local okLevel, level = pcall(button.GetFrameLevel, button)
  level = okLevel and tonumber(level) or nil
  if level and overlay.uuiLevel ~= level then
    pcall(overlay.SetFrameLevel, overlay, level + 5)
    overlay.uuiLevel = level
  end

  local text = tostring(math.floor(count))
  if overlay.uuiText ~= text then
    overlay.uuiText = text
    if overlay.label then overlay.label:SetText(text) end
  end
  if overlay.label then overlay:Show() end
end

-- `parent` carries the overlays; `shown` is whether the icons are on screen.
function U.UpdatePoisonCharges(parent, shown)
  local get = U.G("GetWeaponEnchantInfo")
  local ok, main, mainCharges, off, offCharges, _
  if shown and parent and type(get) == "function" and charges.IsRogue() then
    ok, main, _, mainCharges, off, _, offCharges = pcall(get)
  end
  if not ok then
    charges.Hide(1)
    charges.Hide(2)
    return
  end
  local mainCount = main and tonumber(mainCharges) or nil
  local offCount = off and tonumber(offCharges) or nil
  local hasOff = off and off ~= 0
  charges.Place(1, parent, mainCount, offCount, hasOff)
  charges.Place(2, parent, mainCount, offCount, hasOff)
end

if not U.mobile then return end

local P = U.RegisterModule("roguepoison")

function charges.Refresh()
  U.UpdatePoisonCharges(UIParent, true)
end

function charges.OnPlayerEvent(event, unit)
  if unit == nil or unit == "player" then charges.Refresh() end
end

function P:OnEnable()
  U.RegisterEvent("PLAYER_ENTERING_WORLD", charges.Refresh)
  U.RegisterEvent("PLAYER_AURAS_CHANGED", charges.Refresh)
  U.RegisterEvent("UNIT_INVENTORY_CHANGED", charges.OnPlayerEvent)
  -- The guarantee; also follows mobile\minimap.lua moving the buff row.
  U.RegisterUpdate("roguepoison.charges", 0.5, charges.Refresh)
end
