-- unrealUI :: mobile/hands.lua
--
-- Mobile client: main hand / off hand choice for one-handed weapons (user
-- request 2026-12-09). Only INVTYPE_WEAPON fits both hands, and only a player
-- who dual wields may use the off hand.
--   Bags    "Equip" on such a weapon asks "Main hand / Off hand / Cancel"
--           (UseContainerItem picks the hand itself), then wears it there:
--           the cursor pair of characteritem.lua CI.Place, so a bind-on-equip
--           question and a refusal are handled as for a swap.
--   Worn    the Character window's item panel (characteritem.lua) gets
--           "Move to off hand" / "Move to main hand" for a worn one-hander;
--           with a weapon in the other hand the two trade places.
--
-- Dual wield is read from the spellbook (the Dual Wield icon, as
-- bags.lua bw.KnowsPickLock reads Pick Lock), or from a weapon worn in the off
-- hand. Not yet verified on mobile: that icon name, and a refused off-hand
-- drop (a two-hander worn) leaving the item on the cursor for CI.Land.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local HD = {
  M = UnrealUIMobile,
  MAIN = 16, OFF = 17,
  dualIcon = "ability_dualwield",
  -- Design units of the bag window (bw.k), as characteritem.lua's panel.
  width = 440, pad = 24, buttonHeight = 58, rowGap = 12, titleSize = 24, nameSize = 22,
  shade = 0.72, level = 200, -- the least level (HD.Choose)
}
HD.M.hands = HD

local function Bags()
  local bw = HD.M.bags
  if not bw then return nil end
  if not bw.built and not pcall(bw.Build) then return nil end
  return bw.k and bw or nil
end

local function PlainName(link)
  local text = string.gsub(link or "", "|H.-|h%[(.-)%]|h", "%1")
  return (string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""))
end

-- ---------------------------------------------------------------------------
-- Reading the item and the player
-- ---------------------------------------------------------------------------

-- The INVTYPE_* token of an item link (GetItemInfo's eighth result), and its
-- quality (third), or nil while the item is unknown to the client.
function HD.EquipLoc(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  if not id then return nil end
  local known, _, _, quality, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(id))
  if not known then return nil end
  return equipLoc, tonumber(quality)
end

function HD.Worn(id)
  local ok, link = HD.M.CallGlobal("GetInventoryItemLink", "player", id)
  return ok and type(link) == "string" and link ~= "" and link or nil
end

-- Whether the player may wear a weapon in the off hand.
function HD.CanDualWield()
  if HD.dual then return true end
  local M = HD.M
  local loc = HD.EquipLoc(HD.Worn(HD.OFF))
  if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then
    HD.dual = true
    return true
  end
  local book = M.G("BOOKTYPE_SPELL") or "spell"
  local slot
  for slot = 1, 300 do
    local nameOk, name = M.CallGlobal("GetSpellName", slot, book)
    if not nameOk or not name then return false end
    local iconOk, icon = M.CallGlobal("GetSpellTexture", slot, book)
    if iconOk and type(icon) == "string" and
       string.find(string.lower(icon), HD.dualIcon, 1, true) then
      HD.dual = true
      return true
    end
  end
  return false
end

-- A weapon that fits both hands for this player.
function HD.Hands(link)
  return HD.EquipLoc(link) == "INVTYPE_WEAPON" and HD.CanDualWield()
end

-- ---------------------------------------------------------------------------
-- Moving a worn weapon to the other hand
-- ---------------------------------------------------------------------------

-- The hand slot (16 or 17) the worn weapon of hand `id` can move to, or nil.
-- The weapon in the other hand, if any, must fit this hand too.
function HD.MoveTarget(id)
  if id ~= HD.MAIN and id ~= HD.OFF then return nil end
  local to = id == HD.MAIN and HD.OFF or HD.MAIN
  if HD.EquipLoc(HD.Worn(id)) ~= "INVTYPE_WEAPON" then return nil end
  local other = HD.Worn(to)
  if other and HD.EquipLoc(other) ~= "INVTYPE_WEAPON" then return nil end
  if to == HD.OFF and not HD.CanDualWield() then return nil end
  return to
end

function HD.MoveLabel(id)
  return HD.M.L(id == HD.MAIN and "MOBILE_CHARACTER_HAND_MOVE_OFF" or "MOBILE_CHARACTER_HAND_MOVE_MAIN")
end

-- Lifts the weapon of hand `id` and drops it on the other hand; a weapon
-- there comes up on the cursor and goes back to `id`. A refusal leaves the
-- first weapon on the cursor, which goes back too.
function HD.Move(id)
  local M = HD.M
  local to = HD.MoveTarget(id)
  if not to or M.CursorHasItem() then return false end
  M.CallGlobal("PickupInventoryItem", id)
  if not M.CursorHasItem() then return false end
  M.CallGlobal("PickupInventoryItem", to)
  if M.CursorHasItem() then M.CallGlobal("PickupInventoryItem", id) end
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  return true
end

-- ---------------------------------------------------------------------------
-- The question
-- ---------------------------------------------------------------------------
function HD.Build(bw)
  if HD.panel then return true end
  local k = bw.k
  -- The bag window's own strata (TOOLTIP): a lower one leaves the question
  -- under the Inventory (user screenshot 2026-12-28). Levels: HD.Choose.
  local veil = CreateFrame("Button", nil, UIParent)
  veil:SetFrameStrata(bw.STRATA)
  veil:SetFrameLevel(HD.level)
  veil:SetAllPoints(UIParent)
  veil:EnableMouse(true)
  veil:Hide()
  veil:SetScript("OnClick", function() HD.Hide() end)
  local dark = bw.Texture(veil, "ARTWORK", "Interface\\BUTTONS\\WHITE8X8")
  dark:SetVertexColor(0, 0, 0)
  dark:SetAlpha(HD.shade)
  dark:SetAllPoints(veil)
  HD.veil = veil

  local panel = CreateFrame("Frame", "UnrealUIMobileHands", UIParent)
  panel:SetFrameStrata(bw.STRATA)
  panel:SetFrameLevel(HD.level + 2)
  panel:SetWidth(HD.width * k)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  panel:EnableMouse(true)
  panel:Hide()
  bw.Frame(panel, bw.smallUnit)
  HD.panel = panel
  panel.uuiPadModal = function() HD.Hide() end

  local M, inner = HD.M, HD.width - HD.pad * 2
  local y = HD.pad
  HD.title = bw.Text(panel, HD.titleSize, bw.gold)
  HD.title:SetPoint("TOPLEFT", panel, "TOPLEFT", HD.pad * k, -y * k)
  HD.title:SetText(M.L("MOBILE_CHARACTER_HAND_TITLE"))
  y = y + 38
  HD.name = bw.Text(panel, HD.nameSize, bw.light)
  HD.name:SetPoint("TOPLEFT", panel, "TOPLEFT", HD.pad * k, -y * k)
  HD.room = inner * k
  y = y + 40
  local function Put(label, icon, onClick)
    local b = bw.Button(panel, inner, HD.buttonHeight, label, icon, onClick)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", HD.pad * k, -y * k)
    y = y + HD.buttonHeight + HD.rowGap
    return b
  end
  HD.main = Put(M.L("MOBILE_CHARACTER_HAND_MAIN"), "Use", function() HD.Pick(HD.MAIN) end)
  HD.off = Put(M.L("MOBILE_CHARACTER_HAND_OFF"), "Use", function() HD.Pick(HD.OFF) end)
  HD.cancel = Put(M.L("COMMON_CANCEL"), nil, function() HD.Hide() end)
  panel:SetHeight((y - HD.rowGap + HD.pad) * k)
  return true
end

-- Asks for the hand of the weapon `link`; onPick(slotId) gets 16 or 17.
function HD.Choose(link, onPick)
  local bw = Bags()
  if not bw or not HD.Build(bw) then return false end
  HD.onPick = onPick
  local _, quality = HD.EquipLoc(link)
  local color = HD.M.character and HD.M.character.QualityColor(quality)
  bw.Color(HD.name, color and { color[1], color[2], color[3] } or bw.light)
  bw.FitText(HD.name, PlainName(link), HD.room)
  HD.veil:Show()
  HD.panel:Show()
  -- Over whatever level the bag's slots and panels have reached (dressup.lua).
  if bw.detail then bw.detail.Restrata(HD.panel, 1) end
  local level = math.max(HD.level, bw.TopLevel(bw.frame, 1) + 10)
  HD.veil:SetFrameLevel(level)
  bw.SetLevel(level + 2, HD.panel, HD.main)
  return true
end

function HD.Hide()
  HD.onPick = nil
  if HD.panel then HD.panel:Hide() end
  if HD.veil then HD.veil:Hide() end
end

function HD.Pick(slot)
  local onPick = HD.onPick
  HD.Hide()
  if onPick then pcall(onPick, slot) end
end

-- ---------------------------------------------------------------------------
-- Equipping from the bags
-- ---------------------------------------------------------------------------

-- Bag item panel's Equip (bagsdetail.lua dt.Use): true when the question took
-- over, false to let UseContainerItem equip it as before.
function HD.Offer(bag, slot, link)
  local M = HD.M
  if not (link and M.characterItems and M.characterItems.Place and HD.Hands(link)) then return false end
  return HD.Choose(link, function(hand) HD.EquipFromBag(bag, slot, link, hand) end)
end

function HD.EquipFromBag(bag, slot, link, hand)
  local M, CI, bw = HD.M, HD.M.characterItems, Bags()
  if not (bw and CI and CI.Place) then return end
  -- The slot may have changed while the question was open.
  if M.ContainerSlotLink(bag, slot) ~= link then return end
  if not bw.CanHandleBags() or bw.moving or bw.dragged or bw.Targeting() then return end
  local _, _, locked = M.ContainerSlotInfo(bag, slot)
  if locked and locked ~= 0 then return end
  CI.Place({ bag = bag, slot = slot, link = link }, hand)
end
