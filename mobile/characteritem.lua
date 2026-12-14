-- unrealUI :: mobile/characteritem.lua
--
-- Mobile client: the worn item's action panel of the Character window
-- (user request 2026-12-09). A tap on a worn item of the player's own paper
-- doll showed only its tooltip, so it could not be taken off. The tooltip now
-- comes with a panel on the Quick View side, as the bag's item panel
-- (bagsdetail.lua): icon, name and four actions.
--   Unequip     lifts the item and puts it in the first free slot of the
--               carried bags; a full bag says so.
--   Swap        lists the carried items that fit this slot (best quality
--               first, none above the player's level); a tap on one wears it
--               and sends the worn item to that bag slot.
--   Move hand   a worn one-handed weapon that fits both hands goes to the other
--               hand (hands.lua); a weapon there trades places.
--   Enchant     only with Enchanting learned and a slot that takes an enchant:
--               the Enchanting window opens listing that slot's enchants
--               (craft.lua CR.hint), and each one created goes on this item.
--   Add to bar  the bag's "Add to action bar" (barpicker.lua): the window
--               closes, the player taps the HUD slot, the window opens again.
--   Link        the item link into the chat box.
-- A second tap on the slot, another tab, Close or the item leaving its slot
-- closes it. An inspected player's items keep the tooltip alone.
--
-- Also the Enchanting window's item choice (craft.lua CR:PickTarget): StartLink
-- opens the Character window (tap a worn item) or the bags (tap a carried one)
-- under a banner with Cancel, then hands the item back; EnchantItem opens the
-- Enchanting window on an item from the worn panel or the bag's item panel.
--
-- Not yet verified on mobile: the enchant words match the English recipe names
-- only (other languages open the whole list), PickupInventoryItem into PickupContainerSlot
-- (the pair trade.lua and bagscore.lua use), PlaceAction with a worn item on
-- the cursor, the "EQUIP_BIND" popup of a bind-on-equip swap, and the HUD
-- being in view for Add to bar. The swap list does not know weapon or armor
-- proficiency: the client refuses an item the class cannot use.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local CI = {
  M = UnrealUIMobile,
  CH = UnrealUIMobile.character,
  -- Design units of the bag window (bw.k), as characterpick.lua's banner.
  width = 420, pad = 24, icon = 84, gap = 16, buttonHeight = 58, rowGap = 12,
  edge = 14, shade = 0.72, nameSize = 24, titleSize = 22, thumb = 40, level = 50,
  period = 0.25,
  maxRows = 5,
  bindPopup = "EQUIP_BIND",
  settleFor = 8,              -- seconds a bind-on-equip answer may take
  rows = {},
  glows = {},
  dim = 0.35,                 -- alpha of a worn item that takes no enchant
  bannerWidth = 820, bannerHeight = 100, cancelWidth = 200,
  -- Inventory slot ids (GetInventorySlotInfo) an INVTYPE_* token fits.
  FITS = {
    INVTYPE_AMMO = { 0 }, INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
  },
}
if not CI.CH then return end
CI.M.characterItems = CI
CI.CH.items = CI

local function Bags()
  local bw = CI.M.bags
  if not bw then return nil end
  if not bw.built and not pcall(bw.Build) then return nil end
  return bw.k and bw or nil
end

local function Notice(key, r, g, b)
  local frame = CI.M.G("UIErrorsFrame")
  if frame then pcall(frame.AddMessage, frame, CI.M.L(key), r, g, b, 1) end
end

local function PlainName(link)
  local text = string.gsub(link or "", "|H.-|h%[(.-)%]|h", "%1")
  return (string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""))
end

function CI.Link(slot)
  local data = slot and slot.uuiData
  if not data or not data.texture then return nil end
  local ok, link = CI.M.CallGlobal("GetInventoryItemLink", "player", data.id)
  return ok and type(link) == "string" and link ~= "" and link or nil
end

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
function CI.Build(bw)
  if CI.panel then return true end
  local root, k = CI.CH.root, bw.k
  if not root then return false end
  -- Darkens Quick View behind the panel; a tap on it closes the panel.
  local veil = CreateFrame("Button", nil, root)
  veil:SetFrameLevel(root:GetFrameLevel() + CI.level - 2)
  veil:EnableMouse(true)
  veil:Hide()
  veil:SetScript("OnClick", function() CI.CH:HideTooltip() end)
  local dark = bw.Texture(veil, "ARTWORK", "Interface\\BUTTONS\\WHITE8X8")
  dark:SetVertexColor(0, 0, 0)
  dark:SetAlpha(CI.shade)
  dark:SetAllPoints(veil)
  CI.veil = veil

  local panel = CreateFrame("Frame", "UnrealUIMobileCharacterItem", root)
  panel:SetFrameLevel(root:GetFrameLevel() + CI.level)
  panel:SetWidth(CI.width * k)
  panel:EnableMouse(true)
  panel:Hide()
  bw.Frame(panel, bw.smallUnit)
  CI.panel = panel
  panel.uuiPadModal = function() CI.CH:HideTooltip() end

  local face = bw.Texture(panel, "BORDER", bw.art .. "ItemSlot", CI.icon)
  face:SetPoint("TOPLEFT", panel, "TOPLEFT", CI.pad * k, -CI.pad * k)
  CI.art = panel:CreateTexture(nil, "ARTWORK")
  CI.art:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  CI.art:SetPoint("TOPLEFT", face, "TOPLEFT", 5 * k, -5 * k)
  CI.art:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -5 * k, 5 * k)
  CI.name = bw.Text(panel, CI.nameSize, bw.light)
  CI.name:SetPoint("LEFT", face, "RIGHT", CI.gap * k, 0)
  CI.room = (CI.width - CI.pad * 2 - CI.icon - CI.gap - 40) * k
  bw.CloseButton(panel, 42, function() CI.CH:HideTooltip() end)

  local inner = CI.width - CI.pad * 2
  local M = CI.M
  local function Action(label, icon, onClick)
    return bw.Button(panel, inner, CI.buttonHeight, label, icon, onClick)
  end
  CI.unequip = Action(M.L("MOBILE_CHARACTER_UNEQUIP"), "Use", CI.Unequip)
  CI.swap = Action(M.L("MOBILE_CHARACTER_SWAP"), "Sort", CI.OpenSwap)
  CI.swap.onOff = function() Notice("MOBILE_CHARACTER_SWAP_NONE", 1, 0.82, 0) end
  CI.hand = Action(M.L("MOBILE_CHARACTER_HAND_MOVE_OFF"), "Move", CI.MoveHand)
  CI.enchant = Action(M.L("MOBILE_CHARACTER_ENCHANT"), "Star", CI.Enchant)
  CI.toBar = Action(M.L("BAGS_DETAIL_ADD_TO_BAR"), "ActionBar", CI.AddToBar)
  CI.link = Action(M.L("BAGS_DETAIL_LINK"), "Link", CI.Chat)
  CI.back = Action(M.L("MOBILE_CHARACTER_BACK"), nil, CI.CloseSwap)
  CI.title = bw.Text(panel, CI.titleSize, bw.gold)
  CI.more = bw.Text(panel, CI.titleSize, bw.dim)

  panel:SetScript("OnUpdate", CI.Watch)
  CI.bw = bw
  return true
end

-- The swap list's row `n`: a button with the candidate's icon at its left.
function CI.Row(n)
  local row = CI.rows[n]
  if row then return row end
  local bw, k = CI.bw, CI.bw.k
  row = bw.Button(CI.panel, CI.width - CI.pad * 2, CI.buttonHeight, "", nil,
                  function(b) CI.Equip(b.cand) end, 24)
  row.thumb = row:CreateTexture(nil, "OVERLAY")
  row.thumb:SetWidth(CI.thumb * k)
  row.thumb:SetHeight(CI.thumb * k)
  row.thumb:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.thumb:SetPoint("LEFT", row, "LEFT", 14 * k, 0)
  local paint = row.Paint
  function row.Paint()
    paint()
    local c = row.tint
    if c and row.on then row.label:SetTextColor(c[1], c[2], c[3]) end
  end
  CI.rows[n] = row
  return row
end

-- Lays the panel out for its mode and sizes it.
function CI.Layout()
  local bw, panel = CI.bw, CI.panel
  local k = bw.k
  local y = CI.pad + CI.icon + CI.gap
  local function Put(button)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", CI.pad * k, -y * k)
    button:Show()
    y = y + CI.buttonHeight + CI.rowGap
  end
  local function Text(label)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", CI.pad * k, -y * k)
    label:Show()
  end
  local actions = { CI.unequip, CI.swap, CI.toBar, CI.link }
  if CI.enchantEntry then table.insert(actions, 3, CI.enchant) end
  if CI.handTo then table.insert(actions, 3, CI.hand) end
  local i
  CI.enchant:Hide()
  CI.hand:Hide()
  if CI.mode == "swap" then
    for i = 1, table.getn(actions) do actions[i]:Hide() end
    CI.title:SetText(CI.M.L("MOBILE_CHARACTER_SWAP_TITLE"))
    Text(CI.title)
    y = y + 34
    local shown = math.min(table.getn(CI.cands), CI.maxRows)
    for i = 1, shown do
      local c = CI.cands[i]
      local row = CI.Row(i)
      row.cand = c
      row.tint = CI.CH.QualityColor(c.quality)
      row.thumb:SetTexture(c.texture)
      row.SetText(c.name)
      row.Paint()
      Put(row)
    end
    for i = shown + 1, table.getn(CI.rows) do CI.rows[i]:Hide() end
    local extra = table.getn(CI.cands) - shown
    if extra > 0 then
      CI.more:SetText(string.format(CI.M.L("MOBILE_CHARACTER_SWAP_MORE"), extra))
      Text(CI.more)
      y = y + 30
    else
      CI.more:Hide()
    end
    Put(CI.back)
  else
    CI.title:Hide()
    CI.more:Hide()
    CI.back:Hide()
    for i = 1, table.getn(CI.rows) do CI.rows[i]:Hide() end
    for i = 1, table.getn(actions) do Put(actions[i]) end
  end
  panel:SetHeight((y - CI.rowGap + CI.pad) * k)
  -- The mode moved the tooltip's place.
  local tooltip = getglobal("GameTooltip")
  if tooltip and CI.CH.tooltipSlot == CI.slot and CI.slot then
    pcall(CI.PlaceTooltip, tooltip)
  end
end

-- Shows the panel for a worn slot of the player's own paper doll; returns the
-- panel (the tooltip anchors to it), or nil when the slot gets none.
function CI.Open(slot)
  CI.Close()
  local link = CI.Link(slot)
  if not link or not CI.CH.Mine() then return nil end
  local bw = Bags()
  if not bw or not CI.Build(bw) then return nil end
  local panel, k = CI.panel, bw.k
  panel:ClearAllPoints()
  local anchor = CI.CH.quick or CI.CH.root
  panel:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -CI.edge * k, -CI.edge * k)
  CI.veil:ClearAllPoints()
  CI.veil:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
  CI.veil:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  CI.slot, CI.shownLink, CI.nextRead = slot, link, nil
  CI.mode = "actions"
  CI.art:SetTexture(slot.uuiData.texture)
  local color = CI.CH.QualityColor(slot.uuiData.quality)
  bw.Color(CI.name, color and { color[1], color[2], color[3] } or bw.light)
  bw.FitText(CI.name, PlainName(link), CI.room)
  CI.cands = CI.Candidates(slot.uuiData.id)
  CI.enchantPart = CI.PartFor(link)
  CI.enchantEntry = CI.enchantPart and CI.EnchantEntry() or nil
  -- A worn one-handed weapon that fits the other hand too (hands.lua).
  local hands = CI.M.hands
  CI.handTo = hands and hands.MoveTarget(slot.uuiData.id) or nil
  if CI.handTo then CI.hand.SetText(hands.MoveLabel(slot.uuiData.id)) end
  CI.hand.SetOn(true)
  CI.enchant.SetOn(true)
  CI.unequip.SetOn(true)
  CI.swap.SetOn(table.getn(CI.cands) > 0)
  CI.toBar.SetOn(CI.M.barPicker and true or false)
  CI.link.SetOn(true)
  CI.Layout()
  CI.veil:Show()
  panel:Show()
  return panel
end

-- Where the item's tooltip lies (character.lua CH:ShowSlotTooltip): under the
-- panel, over the darkened Quick View, so it covers neither the paper doll nor
-- the panel; left of the panel, top to top, while the swap list makes the
-- panel too tall to leave room below.
function CI.PlaceTooltip(tooltip)
  local panel, k = CI.panel, CI.bw and CI.bw.k or 1
  if not panel then return end
  tooltip:ClearAllPoints()
  -- Under the panel only when the whole tooltip fits above the screen's lower
  -- edge (screen units: the two frames may differ in scale); a long one goes
  -- left of the panel, from its top down.
  local fits = false
  local bottom, panelScale = panel:GetBottom(), panel:GetEffectiveScale()
  local height, tipScale = tooltip:GetHeight(), tooltip:GetEffectiveScale()
  if bottom and panelScale and height and tipScale then
    fits = bottom * panelScale - 10 * k * panelScale >= height * tipScale
  end
  if CI.mode == "swap" or not fits then
    tooltip:SetPoint("TOPRIGHT", panel, "TOPLEFT", -10 * k, 0)
  else
    tooltip:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -10 * k)
  end
end

function CI.Close()
  CI.slot, CI.shownLink = nil, nil
  if CI.panel then CI.panel:Hide() end
  if CI.veil then CI.veil:Hide() end
end

-- The item left its slot (swapped, taken off elsewhere): the panel goes.
function CI.Watch()
  local now = GetTime()
  if CI.nextRead and now < CI.nextRead then return end
  CI.nextRead = now + CI.period
  if not CI.slot or not CI.CH.shown or CI.Link(CI.slot) ~= CI.shownLink then
    CI.CH:HideTooltip()
  end
end

-- ---------------------------------------------------------------------------
-- Enchant
-- ---------------------------------------------------------------------------

-- The recipe-name word for the enchants an item takes ("Enchant Bracer - ..."
-- in English), or nil: read from the item's INVTYPE_* token.
CI.PARTS = {
  INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_FEET = "Boots",
  INVTYPE_WRIST = "Bracer", INVTYPE_HAND = "Gloves", INVTYPE_CLOAK = "Cloak",
  INVTYPE_SHIELD = "Shield", INVTYPE_2HWEAPON = "2H Weapon", INVTYPE_WEAPON = "Weapon",
  INVTYPE_WEAPONMAINHAND = "Weapon", INVTYPE_WEAPONOFFHAND = "Weapon",
}

function CI.PartFor(link)
  local _, _, itemId = string.find(link or "", "item:(%d+)")
  if not itemId then return nil end
  local known, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(itemId))
  return known and CI.PARTS[equipLoc or ""] or nil
end

-- The player's Enchanting, with the spell that opens its window, or nil.
function CI.EnchantEntry()
  local CR = CI.M.craft
  return CR and CR.EnchantEntry and CR.EnchantEntry() or nil
end

-- Opens the Enchanting window on `target` ({ kind = "worn", slot } or
-- { kind = "bag", bag, slot, link }, craft.lua CR.target), listing the enchants
-- of its slot; craft.lua applies each one created to the item. The Character
-- window closes: it would lie over the new one.
function CI.EnchantItem(target, link)
  local M, CR = CI.M, CI.M.craft
  local entry, part = CI.EnchantEntry(), CI.PartFor(link)
  if not (entry and part and CR and CR.CastProfession) then return end
  if M.CursorHasItem() then return end
  -- Only the English recipe names are known.
  local search = GetLocale and GetLocale() == "enUS" and ("Enchant " .. part) or ""
  CR.hint = { target = target, search = search, at = GetTime() }
  if CI.CH.shown then CI.CH:Close() end
  CR.CastProfession(entry)
end

-- The worn item's Enchant button.
function CI.Enchant()
  local slot = CI.slot
  if not (CI.enchantEntry and slot) then return end
  local link = CI.Link(slot)
  if link ~= CI.shownLink or CI.bw.Targeting() then return end
  CI.EnchantItem({ kind = "worn", slot = slot.uuiData.id }, link)
end

-- ---------------------------------------------------------------------------
-- Choosing an item to enchant (the Enchanting window's two pick buttons)
-- ---------------------------------------------------------------------------

function CI.MakeBanner(parent, strata, level)
  local bw = CI.bw
  local k = bw.k
  local banner = CreateFrame("Frame", nil, parent)
  if strata then banner:SetFrameStrata(strata) end
  banner:SetFrameLevel(level)
  banner:SetWidth(CI.bannerWidth * k)
  banner:SetHeight(CI.bannerHeight * k)
  banner:SetPoint("TOP", UIParent, "TOP", 0, -24 * k)
  banner:EnableMouse(true)
  banner:Hide()
  bw.Frame(banner, bw.smallUnit)
  banner.cancel = bw.Button(banner, CI.cancelWidth, CI.buttonHeight, CI.M.L("COMMON_CANCEL"), nil,
                            function() CI.EndLink(nil, nil) end)
  banner.cancel:SetPoint("RIGHT", banner, "RIGHT", -CI.pad * k, 0)
  banner.text = bw.Text(banner, CI.nameSize, bw.gold)
  banner.text:SetPoint("LEFT", banner, "LEFT", CI.pad * k, 0)
  banner.room = (CI.bannerWidth - CI.pad * 3 - CI.cancelWidth) * k
  return banner
end

function CI.PaintBanner(text)
  local banner = CI.picking and CI.picking.banner
  if banner then CI.bw.FitText(banner.text, text, banner.room) end
end

-- Whether the worn item in `slot` takes an enchant.
function CI.Takes(slot)
  local link = slot and slot.uuiData and slot.uuiData.texture and CI.Link(slot)
  return link and CI.PartFor(link) and true or false
end

-- Glow on the worn items that take an enchant, the rest dimmed (as
-- characterpick.lua does for a waiting spell).
function CI.PaintLink()
  local slots = CI.CH.slots or {}
  local lit, n = 0
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot then
      local takes = CI.Takes(slot)
      pcall(slot.SetAlpha, slot, takes and 1 or CI.dim)
      if takes and CI.M.padGlow then
        lit = lit + 1
        local glow = CI.glows[lit]
        if not glow then
          glow = CI.M.padGlow.New(CI.CH.root)
          CI.glows[lit] = glow
        end
        glow:Attach(slot, 2)
      end
    end
  end
  for n = lit + 1, table.getn(CI.glows) do CI.glows[n]:Hide() end
end

function CI.UnpaintLink()
  local slots = CI.CH.slots or {}
  local n
  for n = 1, table.getn(slots) do
    if slots[n] then pcall(slots[n].SetAlpha, slots[n], 1) end
  end
  for n = 1, table.getn(CI.glows) do CI.glows[n]:Hide() end
end

-- `kind`: "worn" (the Character window, tap a slot) or "bag" (the bags, tap an
-- item). onPick(target, part) once an enchantable item is tapped; onCancel()
-- for Cancel, the window's Close or the window closed meanwhile.
function CI.StartLink(kind, onPick, onCancel)
  local bw = Bags()
  CI.EndLink(nil, nil, true)
  if not bw or not CI.Build(bw) then
    pcall(onCancel)
    return
  end
  local p = { kind = kind, onPick = onPick, onCancel = onCancel }
  CI.picking = p
  if kind == "worn" then
    if not CI.CH:Open() then
      CI.picking = nil
      pcall(onCancel)
      return
    end
    CI.bannerWorn = CI.bannerWorn or CI.MakeBanner(CI.CH.root, nil, CI.CH.root:GetFrameLevel() + CI.level)
    p.banner = CI.bannerWorn
    CI.PaintLink()
  else
    if not (bw.frame and bw.frame:IsShown()) then
      p.openedBag = true
      pcall(bw.Open)
    end
    CI.bannerBag = CI.bannerBag or CI.MakeBanner(UIParent, "FULLSCREEN_DIALOG", 100)
    p.banner = CI.bannerBag
    bw.linking = CI.OnBagTap
  end
  p.flashUntil = nil
  CI.PaintBanner(CI.M.L("MOBILE_CRAFT_TARGET"))
  p.banner:Show()
  CI.linkTicker:Show()
end

-- Ends the choice; `target` (with its `part`) goes to onPick, nil to onCancel.
function CI.EndLink(target, part, silent)
  local p = CI.picking
  if not p then return end
  CI.picking = nil
  CI.linkTicker:Hide()
  if p.banner then p.banner:Hide() end
  if p.kind == "worn" then
    CI.UnpaintLink()
    if CI.CH.shown then CI.CH:Close() end
  else
    CI.bw.linking = nil
    if p.openedBag then CI.bw.Close() end
  end
  if silent then return end
  if target then pcall(p.onPick, target, part) else pcall(p.onCancel) end
end

-- "This item cannot be enchanted." on the banner for a moment.
function CI.Flash()
  local p = CI.picking
  if not p then return end
  p.flashUntil = GetTime() + 3
  CI.PaintBanner(CI.M.L("MOBILE_CHARACTER_LINK_NO"))
end

-- From character.lua CH:OnTap while choosing: true when it took the tap.
function CI.OnTap(action, button)
  local p = CI.picking
  if not (p and p.kind == "worn") then return false end
  if action == "close" then
    CI.EndLink(nil, nil)
  elseif action == "slot" and button and button.uuiData then
    local link = CI.Link(button)
    local part = link and CI.PartFor(link)
    if part then
      CI.EndLink({ kind = "worn", slot = button.uuiData.id }, part)
    else
      CI.Flash()
    end
  end
  return true
end

-- From bags.lua bw.Tap while choosing.
function CI.OnBagTap(entry)
  local M, bw = CI.M, CI.bw
  if entry.kind or not entry.slot or entry.bag < 0 or bw.InBank(entry.bag) then return end
  local link = M.ContainerSlotLink(entry.bag, entry.slot)
  local part = link and CI.PartFor(link)
  if part then
    CI.EndLink({ kind = "bag", bag = entry.bag, slot = entry.slot, link = link }, part)
  else
    CI.Flash()
  end
end

CI.linkTicker = CreateFrame("Frame")
CI.linkTicker:Hide()
CI.linkTicker:SetScript("OnUpdate", function()
  local p = CI.picking
  if not p then
    CI.linkTicker:Hide()
    return
  end
  local now = GetTime()
  if CI.nextLink and now < CI.nextLink then return end
  CI.nextLink = now + CI.period
  -- Closed under the choice (the micro bar, Escape, the bag button).
  local closed
  if p.kind == "worn" then
    closed = not CI.CH.shown
  else
    closed = not (CI.bw.frame and CI.bw.frame:IsShown())
  end
  if closed then
    CI.EndLink(nil, nil)
    return
  end
  if p.flashUntil and now >= p.flashUntil then
    p.flashUntil = nil
    CI.PaintBanner(CI.M.L("MOBILE_CRAFT_TARGET"))
  end
  if p.kind == "worn" then CI.PaintLink() end
end)

-- A move or a pick must not start over another one, or over a held item.
function CI.Free()
  local bw = CI.bw
  return bw and CI.slot and CI.CH.Mine() and CI.Link(CI.slot) == CI.shownLink and
         bw.CanHandleBags() and not bw.moving and not bw.dragged and not bw.Targeting()
end

-- ---------------------------------------------------------------------------
-- Swap
-- ---------------------------------------------------------------------------

-- The carried items that fit worn slot `id`: { bag, slot, link, name, quality,
-- texture }, best quality first, one row per link.
function CI.Candidates(id)
  local M, bw = CI.M, CI.bw
  local list, seen = {}, {}
  local ok, level = M.CallGlobal("UnitLevel", "player")
  level = ok and tonumber(level) or 1
  local b, slot, n
  for b = 1, table.getn(bw.bagIds) do
    local bag = bw.bagIds[b]
    if M.IsGeneralContainer(bag) or bag == 0 then
      for slot = 1, M.ContainerSlotCount(bag) do
        local link = M.ContainerSlotLink(bag, slot)
        local _, _, itemId = string.find(link or "", "item:(%d+)")
        if itemId and not seen[link] then
          local known, name, _, quality, minLevel, _, _, _, equipLoc =
            pcall(GetItemInfo, tonumber(itemId))
          local fits = known and CI.FITS[equipLoc or ""]
          if fits and (tonumber(minLevel) or 0) <= level then
            for n = 1, table.getn(fits) do
              if fits[n] == id then
                seen[link] = true
                local texture = M.ContainerSlotInfo(bag, slot)
                table.insert(list, { bag = bag, slot = slot, link = link, name = name or PlainName(link),
                                     quality = tonumber(quality) or 1, texture = texture,
                                     minLevel = tonumber(minLevel) or 0 })
                break
              end
            end
          end
        end
      end
    end
  end
  table.sort(list, function(a, c)
    if a.quality ~= c.quality then return a.quality > c.quality end
    if a.minLevel ~= c.minLevel then return a.minLevel > c.minLevel end
    return a.name < c.name
  end)
  return list
end

function CI.OpenSwap()
  if not CI.slot or table.getn(CI.cands) == 0 then return end
  -- Read again: the bags may have changed since the panel opened.
  CI.cands = CI.Candidates(CI.slot.uuiData.id)
  if table.getn(CI.cands) == 0 then
    Notice("MOBILE_CHARACTER_SWAP_NONE", 1, 0.82, 0)
    CI.swap.SetOn(false)
    return
  end
  CI.mode = "swap"
  CI.Layout()
end

function CI.CloseSwap()
  CI.mode = "actions"
  CI.Layout()
end

-- Wears the carried item `c`; the worn one takes its place in the bag.
function CI.Equip(c)
  local M = CI.M
  if not c or not CI.Free() then return end
  if M.ContainerSlotLink(c.bag, c.slot) ~= c.link then return end
  local _, _, locked = M.ContainerSlotInfo(c.bag, c.slot)
  if locked and locked ~= 0 then return end
  local id = CI.slot.uuiData.id
  CI.CH:HideTooltip()
  CI.Place(c, id)
end

-- Puts the carried item `c` ({ bag, slot }) on worn slot `id` (also called by
-- hands.lua for the hand a bag weapon goes to); the caller has checked it.
function CI.Place(c, id)
  local M = CI.M
  CI.bw = CI.bw or Bags()
  local bw = CI.bw
  if not bw then return end
  M.PickupContainerSlot(c.bag, c.slot)
  if not M.CursorHasItem() then return end
  M.CallGlobal("PickupInventoryItem", id)
  -- A bind-on-equip item asks first: the answer decides where the cursor's
  -- item goes (CI.Settle).
  local asked, popup = M.CallGlobal("StaticPopup_Visible", CI.bindPopup)
  if asked and popup then
    CI.pending = { bag = c.bag, slot = c.slot, at = GetTime() }
    CI.settler:Show()
    return
  end
  CI.Land(c.bag, c.slot)
  CI.CH.dirty = true
  pcall(bw.Refresh)
end

-- What the cursor holds after a swap goes to the bag slot the new item came
-- from, else the first free one; a refusal leaves everything where it was.
function CI.Land(bag, slot)
  local M, bw = CI.M, CI.bw
  if M.CursorHasItem() then M.PickupContainerSlot(bag, slot) end
  if M.CursorHasItem() then
    local free = bw.FreeSlots(bw.bagIds)[1]
    if free then M.PickupContainerSlot(free.bag, free.slot) end
  end
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
end

CI.settler = CreateFrame("Frame")
CI.settler:Hide()
CI.settler:SetScript("OnUpdate", function()
  local pending = CI.pending
  if not pending then
    CI.settler:Hide()
    return
  end
  local asked, popup = CI.M.CallGlobal("StaticPopup_Visible", CI.bindPopup)
  if asked and popup and GetTime() - pending.at < CI.settleFor then return end
  CI.pending = nil
  CI.settler:Hide()
  CI.Land(pending.bag, pending.slot)
  CI.CH.dirty = true
  if CI.bw then pcall(CI.bw.Refresh) end
end)

-- ---------------------------------------------------------------------------
-- Other actions
-- ---------------------------------------------------------------------------
function CI.Unequip()
  local M, slot, bw = CI.M, CI.slot, CI.bw
  if not CI.Free() then return end
  local data = slot.uuiData
  local free = bw.FreeSlots(bw.bagIds)[1]
  if not free then
    bw.Alert(M.L("BANK_BAGS_FULL"))
    return
  end
  CI.CH:HideTooltip()
  M.CallGlobal("PickupInventoryItem", data.id)
  -- Refused (the client keeps some slots fixed): nothing was lifted.
  if not M.CursorHasItem() then return end
  M.PickupContainerSlot(free.bag, free.slot)
  -- A refused drop leaves the item held: back where it was.
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  CI.CH.dirty = true
  pcall(bw.Refresh)
end

-- The worn weapon goes to the other hand (hands.lua); a weapon there trades places.
function CI.MoveHand()
  local hands, slot = CI.M.hands, CI.slot
  if not (hands and slot and CI.handTo and CI.Free()) then return end
  local id = slot.uuiData.id
  CI.CH:HideTooltip()
  hands.Move(id)
  CI.CH.dirty = true
  pcall(CI.bw.Refresh)
end

-- The window fades and the player taps the HUD slot (barpicker.lua).
function CI.AddToBar()
  CI.SlotToBar(CI.slot)
end

-- The controller's Y on a worn slot or in its panel (padassign.lua).
function CI.PadSubject(frame)
  local slot = frame
  if CI.slot and CI.panel and CI.M.dialogPad.Under(frame, CI.panel) then slot = CI.slot end
  if not CI.CH.shown or not CI.CH.Mine() or not CI.Link(slot) then return nil end
  return function() CI.SlotToBar(slot) end
end

function CI.SlotToBar(slot)
  local M = CI.M
  local link = CI.Link(slot)
  if not link or not M.barPicker or M.CursorHasItem() then return end
  local id, texture = slot.uuiData.id, slot.uuiData.texture
  local CH = CI.CH
  CH:HideTooltip()
  -- The controller's screen lies over every window: this one stays open.
  if M.padAssign and M.padAssign.Wanted() then
    M.padAssign.Start({ texture = texture, link = link,
      onPick = function(action) CI.PlaceOnBar(id, link, action) end })
    return
  end
  -- Closed, not faded: the window is a top-level frame that rises over the
  -- picker's banner and takes its taps (Cancel did nothing). It opens again
  -- when the picker ends, picked or cancelled.
  CH:Close()
  local started = M.barPicker.Start({
    texture = texture, link = link,
    onPick = function(action) CI.PlaceOnBar(id, link, action) end,
    onStop = function() CH:Open() end,
  })
  if not started then
    CH:Open()
    Notice("BAGS_DETAIL_BAR_HIDDEN", 1, 0.1, 0.1)
  end
end

-- PlaceAction leaves the item worn; ClearCursor drops a swapped-out action and
-- returns the item (as bagsdetail.lua dt.PlaceOnBar does for a carried one).
function CI.PlaceOnBar(id, link, action)
  local M = CI.M
  local ok, worn = M.CallGlobal("GetInventoryItemLink", "player", id)
  if not ok or worn ~= link or M.CursorHasItem() then return end
  M.CallGlobal("PickupInventoryItem", id)
  if not M.CursorHasItem() then return end
  M.CallGlobal("PlaceAction", action)
  M.CallGlobal("ClearCursor")
  local has
  ok, has = M.CallGlobal("HasAction", action)
  if ok and has then Notice("BAGS_DETAIL_ADDED_TO_BAR", 1, 0.82, 0) end
end

function CI.Chat()
  local M, link = CI.M, CI.Link(CI.slot)
  if not link then return end
  local edit = M.G("ChatFrameEditBox")
  local shown = false
  if edit then
    local ok, visible = pcall(edit.IsVisible, edit)
    shown = ok and visible and true or false
  end
  if shown and pcall(edit.Insert, edit, link) then return end
  if M.CallGlobal("ChatFrame_OpenChat", link) then return end
  M.Print(M.L("BAGS_DETAIL_LINK_NO_CHAT"))
end
