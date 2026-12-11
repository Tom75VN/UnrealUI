-- unrealUI :: mobile/transmog.lua
--
-- Mobile client: the client's Transmogrify window redrawn in the journal style
-- (user request 2026-12-11): slots and preview on the left, appearances on the
-- right, cost and Close in the header.
--
-- The client keeps the window and all its logic (emulator frame dump
-- 2026-12-11, Interface/FrameXMLMobile/TransmogFrame.lua). Our page is a child
-- of TransmogFrame that covers it. Two kinds of widget:
--   lifted above the page and moved into it: the slot buttons, the appearance
--     cards with their 3D models, the preview model and its turn buttons, the
--     search box, page arrows, the money and coin help;
--   redrawn: header, panels, tabs, buttons and texts; a tap runs the native
--     button's Click, and texts and enabled states are read from it.
-- The client lays the window out again on every update, so its layout and
-- update globals are wrapped and ours runs right after.
--
-- Helpers come from mobile/macro.lua (M.macro), slot art from
-- mobile/character.lua (M.character).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local MC, CH = M.macro, M.character
local QJ = M.questJournal
if not MC or not CH or not QJ or not QJ.Client then return end
local Client = QJ.Client

local TX = {
  NAME = "UnrealUIMobileTransmog",
  SYNC = 0.2,
  STRATA = "FULLSCREEN_DIALOG",
  -- Frame levels: the page, then what is lifted over it.
  LEVEL = { page = 20, swipe = 30, native = 40 },
  -- Design units (Client.MOBILE_JOURNAL: 941-high screen).
  SPEC = {
    LEFT_WIDTH = 560, PAD = 18,
    SLOT = 76, SLOT_STEP = 90, SLOT_TOP = 20, SLOT_ICON_INSET = 4,
    NAME_Y = 662, NAME_SIZE = 32,
    BUTTON_HEIGHT = 84, BUTTON_SIZE = 32,
    TOP_HEIGHT = 62, TAB_WIDTH = 180, TAB_GAP = 14, TAB_SIZE = 28,
    HEADING_SIZE = 32, MESSAGE_X = 470, SEARCH_WIDTH = 340, COUNT_WIDTH = 130, COUNT_SIZE = 24,
    OUTFIT_WIDTH = 200, OUTFIT_SIZE = 28,
    GRID_TOP = 96, CARD_GAP = 12, COLUMNS = 3, ROWS = 2,
    WELL_WIDTH = 200, WELL_PAD = 10, CARD_ICON = 56,
    ARROW = 76, PAGE_WIDTH = 130, APPLY_WIDTH = 300, REVERT_WIDTH = 260,
    STATUS_SIZE = 32, COST_SIZE = 30, MESSAGE_SIZE = 28, COIN = 48,
  },
  SLOTS = {
    { "Head", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" },
    { "Hands", "Waist", "Legs", "Feet", "MainHand", "SecondaryHand", "Ranged" },
  },
  costColor = {},
  errors = 0,
}
M.transmog = TX

-- Helpers ------------------------------------------------------------------------

function TX.Guard(fn, a)
  local ok, message = pcall(fn, a)
  if ok then return end
  TX.errors = TX.errors + 1
  TX.lastError = tostring(message)
  if type(UnrealUIDiagDB) == "table" then
    UnrealUIDiagDB.mobileTransmog = { errors = TX.errors, lastError = TX.lastError }
  end
end

function TX.Shown(object)
  local shown = MC.Read(object, "IsShown")
  return shown and shown ~= 0 and true or false
end

-- Moves a client widget to `x`, `y` of `holder` and lifts it over our page.
-- Show or hide, only on a change.
function TX.Show(object, shown)
  shown = shown and true or false
  if object.uuiShown == shown then return end
  object.uuiShown = shown
  MC.Show(object, shown)
end

function TX.Lift(object, holder, level, x, y, width, height)
  if not object then return end
  pcall(object.SetFrameStrata, object, TX.STRATA)
  pcall(object.SetFrameLevel, object, level)
  if holder then MC.At(object, holder, x, y, width, height) end
end

function TX.Level(object, level)
  if object then pcall(object.SetFrameLevel, object, level) end
end

-- A label of ours, written only when its text or colour changes.
function TX.Say(label, text, size, limit, color)
  if not label then return end
  text = text or ""
  local r, g, b = color[1], color[2], color[3]
  if label.uuiSaid == text and label.uuiR == r and label.uuiG == g and label.uuiB == b then return end
  label.uuiSaid, label.uuiR, label.uuiG, label.uuiB = text, r, g, b
  MC.Fit(label, text, size, limit, color)
end

-- The text a client FontString shows, or "".
function TX.Text(name)
  local native = MC.G(name)
  if not native or not TX.Shown(native) then return "" end
  local text = MC.Read(native, "GetText")
  return type(text) == "string" and text or ""
end

-- Our button as the client's `name` stands: shown, label, enabled.
function TX.Mirror(button, family, size, selected)
  local native = MC.G(button.uuiNative)
  local shown = native and TX.Shown(native)
  TX.Show(button, shown)
  if not shown then return end
  local text = MC.Read(native, "GetText") or ""
  local enabled = MC.Read(native, "IsEnabled")
  local off = not enabled or enabled == 0
  if button.uuiFamily == family and button.uuiText == text and button.uuiWasOff == off then return end
  button.uuiFamily, button.uuiText, button.uuiWasOff = family, text, off
  local color = nil
  if selected ~= nil then color = MC.Color(selected and "tabSelected" or "tab") end
  MC.DrawFaced(button, family, text, size, off, color)
end

function TX.Tap(button)
  if button.uuiOff then return end
  MC.Native(button.uuiNative)
  TX.dirty = true
end

function TX.Mirrored(name, parent, family, native)
  local button = MC.Faced("Transmog" .. name, parent, family, TX.Tap)
  button.uuiNative = native
  TX.Level(button, TX.LEVEL.native)
  return button
end

-- Lifted widgets -----------------------------------------------------------------

-- The client's frame pieces (MUI_ regions) give way to the Character window's
-- slot art; they are shown again by every slot update.
function TX.HideMobileArt(owner)
  local regions = { owner:GetRegions() }
  local n
  for n = 1, table.getn(regions) do
    local region = regions[n]
    local name = MC.Read(region, "GetName")
    if name and string.find(name, "MUI_", 1, true) then region:Hide() end
  end
end

function TX.DressSlot(slot)
  slot.uuiFace = MC.Texture(slot, "BACKGROUND", CH.ART.slotFill)
  slot.uuiFace:SetAllPoints(slot)
  slot.uuiRim = MC.Texture(slot, "OVERLAY", CH.ART.rim)
  slot.uuiRim:SetAllPoints(slot)
end

function TX.DrawSlot(slot, name)
  if not slot.uuiFace then TX.DressSlot(slot) end
  TX.HideMobileArt(slot)
  local icon = MC.G(name .. "IconTexture")
  if icon then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  local id = slot:GetID()
  local ok, quality = pcall(GetInventoryItemQuality, "player", id)
  local tint = ok and CH.QualityColor(quality) or nil
  slot.uuiRim:SetTexture(tint and CH.ART.rimQuality or CH.ART.rim)
  Client.SetMapDrawerColor(slot.uuiRim, tint or { 1, 1, 1 })
  local frame = MC.G("TransmogFrame")
  MC.Mark(slot, slot, frame.view ~= "outfits" and frame.selectedSlot == id)
end

function TX.DrawSlots()
  local column, row
  for column = 1, 2 do
    for row = 1, table.getn(TX.SLOTS[column]) do
      local name = "TransmogSlot" .. TX.SLOTS[column][row]
      local slot = MC.G(name)
      if slot then TX.DrawSlot(slot, name) end
    end
  end
end

function TX.PlaceSlots()
  local spec, level = TX.SPEC, TX.LEVEL.native
  local x = { spec.PAD, spec.LEFT_WIDTH - spec.PAD - spec.SLOT }
  local column, row
  for column = 1, 2 do
    for row = 1, table.getn(TX.SLOTS[column]) do
      local name = "TransmogSlot" .. TX.SLOTS[column][row]
      local slot = MC.G(name)
      if slot then
        TX.Lift(slot, TX.left, level, x[column], spec.SLOT_TOP + (row - 1) * spec.SLOT_STEP,
          spec.SLOT, spec.SLOT)
        local icon = MC.G(name .. "IconTexture")
        if icon then
          local inset = spec.SLOT_ICON_INSET
          MC.At(icon, slot, inset, inset, spec.SLOT - inset * 2, spec.SLOT - inset * 2)
        end
      end
    end
  end
end

function TX.PlacePreview()
  local spec, level = TX.SPEC, TX.LEVEL.native
  local x = spec.PAD + spec.SLOT + 12
  local width = spec.LEFT_WIDTH - x * 2
  local height = TX.previewHeight
  local well = MC.G("TransmogFrameModelWell")
  TX.Lift(well, TX.left, level, x, spec.SLOT_TOP, width, height)
  -- Its dark backing would hide the race scene behind the model.
  local back = MC.G("TransmogFrameModelWellBg")
  if back then back:Hide() end
  local frame = MC.G("TransmogFrame")
  TX.Level(frame.model, level + 1)
  TX.Lift(MC.G("TransmogFrameModelDrag"), TX.left, level + 4, x, spec.SLOT_TOP, width, height)
  local turn = 56
  TX.Lift(MC.G("TransmogFrameRotateLeftButton"), TX.left, level + 5, x,
    spec.SLOT_TOP + height - turn, turn, turn)
  TX.Lift(MC.G("TransmogFrameRotateRightButton"), TX.left, level + 5, x + width - turn,
    spec.SLOT_TOP + height - turn, turn, turn)
end

function TX.PlaceCard(card, name, x, y)
  local spec, level = TX.SPEC, TX.LEVEL.native
  local width, height = TX.cardWidth, TX.cardHeight
  if not card.uuiFace then
    card.uuiFace = Client.BuildMobileJournalFrame(card, "BORDER", "List_Tile")
  end
  TX.Lift(card, TX.right, level, x, y, width, height)
  Client.LayMobileJournalFrame(card.uuiFace, card, MC.S(Client.MOBILE_JOURNAL.FRAME_UNIT))
  local backing, modelBack = MC.G(name .. "Backing"), MC.G(name .. "ModelBg")
  if backing then backing:Hide() end
  if modelBack then modelBack:Hide() end
  local pad = spec.WELL_PAD
  local well = MC.G(name .. "ModelWell")
  TX.Lift(well, card, level + 1, pad, pad, spec.WELL_WIDTH, height - pad * 2)
  TX.Level(card.model, level + 2)
  local textX = pad + spec.WELL_WIDTH + 8
  local textWidth = width - textX - pad
  local icon = MC.G(name .. "IconTexture")
  if icon then
    MC.At(icon, card, textX + (textWidth - spec.CARD_ICON) / 2, pad + 12, spec.CARD_ICON,
      spec.CARD_ICON)
  end
  local label = MC.G(name .. "Name")
  if label then
    MC.At(label, card, textX, pad + spec.CARD_ICON + 28, textWidth,
      height - spec.CARD_ICON - 56)
  end
  local rim = MC.G(name .. "Rim")
  if rim then
    pcall(rim.ClearAllPoints, rim)
    pcall(rim.SetAllPoints, rim, card)
    TX.Level(rim, level + 5)
  end
end

function TX.PlaceCards()
  if not TX.cardWidth then return end
  local spec = TX.SPEC
  local n
  for n = 1, spec.COLUMNS * spec.ROWS do
    local name = "TransmogCard" .. n
    local card = MC.G(name)
    if card then
      local row = math.floor((n - 1) / spec.COLUMNS)
      local column = n - 1 - row * spec.COLUMNS
      TX.PlaceCard(card, name, spec.PAD + column * (TX.cardWidth + spec.CARD_GAP),
        spec.GRID_TOP + row * (TX.cardHeight + spec.CARD_GAP))
    end
  end
  TX.Lift(MC.G("TransmogFrameGridSwipe"), TX.right, TX.LEVEL.swipe, spec.PAD, spec.GRID_TOP,
    TX.rightWidth - spec.PAD * 2, TX.cardHeight * spec.ROWS + spec.CARD_GAP)
end

function TX.PlaceControls()
  if not TX.footerY then return end
  local spec, level = TX.SPEC, TX.LEVEL.native
  local y = TX.footerY + (spec.BUTTON_HEIGHT - spec.ARROW) / 2
  TX.Lift(MC.G("TransmogFramePrevPageButton"), TX.right, level, spec.PAD, y, spec.ARROW, spec.ARROW)
  TX.Lift(MC.G("TransmogFrameNextPageButton"), TX.right, level,
    spec.PAD + spec.ARROW + spec.PAGE_WIDTH, y, spec.ARROW, spec.ARROW)

  local box = MC.G("TransmogFrameSearchBox")
  if box then
    TX.Lift(box, TX.right, level, TX.searchX + 14, spec.PAD + 4, spec.SEARCH_WIDTH - 28,
      spec.TOP_HEIGHT - 8)
    local back, line = MC.G("TransmogFrameSearchBoxBg"), MC.G("TransmogFrameSearchBoxLine")
    if back then back:Hide() end
    if line then line:Hide() end
    local clear = MC.G("TransmogFrameSearchBoxClearButton")
    if clear then
      TX.Lift(clear, box, level + 2, spec.SEARCH_WIDTH - 28 - spec.TOP_HEIGHT + 8, 0,
        spec.TOP_HEIGHT - 8, spec.TOP_HEIGHT - 8)
    end
  end
end

-- Cost: the client's money frame, then its coin help, left of our cost text.
function TX.PlaceCost()
  if not TX.costRight then return end
  local level = TX.LEVEL.native
  local money = MC.G("TransmogFrameCostMoneyFrame")
  if money then
    TX.Lift(money, nil, level)
    MC.Pin(money, "RIGHT", TX.cost, "LEFT", -12, 0)
  end
  local help = MC.G("TransmogFrameCoinsInfoButton")
  if help then
    TX.Lift(help, nil, level)
    local size = 52
    pcall(help.SetWidth, help, MC.S(size))
    pcall(help.SetHeight, help, MC.S(size))
    local beside = money and TX.Shown(money) and money or TX.cost
    MC.Pin(help, "RIGHT", beside, "LEFT", -12, 0)
  end
end

-- Texts and buttons --------------------------------------------------------------

function TX.DrawHeader()
  local spec = TX.SPEC
  local coinText = TX.Text("TransmogFrameCostCoinsText")
  local items = TX.Text("TransmogFrameCostItemText")
  local label = TX.Text("TransmogFrameCostLabel")
  if coinText ~= TX.coinText or items ~= TX.itemText or label ~= TX.labelText then
    TX.coinText, TX.itemText, TX.labelText = coinText, items, label
    local text = coinText
    if items ~= "" then text = text ~= "" and (text .. "  " .. items) or items end
    if label ~= "" and text ~= "" then text = label .. " " .. text end
    TX.costText = text
  end
  local native = MC.G("TransmogFrameCostCoinsText")
  local color = TX.costColor
  local cream = MC.Color("cream")
  local r, g, b = cream[1], cream[2], cream[3]
  if native and native.GetTextColor then
    local nr, ng, nb = native:GetTextColor()
    if nr then r, g, b = nr, ng, nb end
  end
  color[1], color[2], color[3] = r, g, b
  TX.Say(TX.cost, TX.costText, spec.COST_SIZE, 560, color)
  local coins = MC.G("TransmogFrameCostCoinsIcon")
  local shown = coins and TX.Shown(coins)
  TX.Show(TX.coin, shown)
  local texture = shown and coins:GetTexture() or nil
  if texture and texture ~= TX.coinPath then
    TX.coinPath = texture
    TX.coin:SetTexture(texture)
  end
  TX.Say(TX.message, TX.Text("TransmogFrameMessageText"), spec.MESSAGE_SIZE, 520, MC.Color("heading"))
end

function TX.Draw()
  if not TX.built or not TX.footerY then return end
  local spec = TX.SPEC
  local frame = MC.G("TransmogFrame")
  local outfits = frame.view == "outfits"
  TX.DrawHeader()

  TX.Say(TX.look, TX.Text("TransmogFrameAppearanceName"), spec.NAME_SIZE,
    spec.LEFT_WIDTH - spec.PAD * 2, MC.Color("cream"))
  -- The client marks Undress as its main button while the model is undressed.
  local undress = MC.G("TransmogFrameUndressButton")
  TX.Mirror(TX.undress, undress and undress.mobilePrimary and "Button_Gold" or "Button_Dark",
    spec.BUTTON_SIZE)
  TX.Mirror(TX.reset, "Button_Dark", spec.BUTTON_SIZE)

  TX.Mirror(TX.itemsTab, outfits and "Tab_Normal" or "Tab_Selected", spec.TAB_SIZE, not outfits)
  TX.Mirror(TX.outfitsTab, outfits and "Tab_Selected" or "Tab_Normal", spec.TAB_SIZE, outfits)
  TX.Say(TX.slotName, outfits and "" or TX.Text("TransmogFrameSlotName"), spec.HEADING_SIZE,
    TX.searchX - TX.headingX - 12, MC.Color("heading"))
  local box = MC.G("TransmogFrameSearchBox")
  local searching = box and TX.Shown(box)
  TX.Show(TX.field, searching)
  TX.Say(TX.count, TX.Text("TransmogFrameCountText"), spec.COUNT_SIZE, spec.COUNT_WIDTH,
    MC.Color("muted"))
  TX.Mirror(TX.newOutfit, "Button_Gold", spec.OUTFIT_SIZE)
  TX.Mirror(TX.saveOutfit, "Button_Dark", spec.OUTFIT_SIZE)
  TX.Mirror(TX.deleteOutfit, "Button_Dark", spec.OUTFIT_SIZE)

  local status = TX.Text("TransmogFrameStatusText")
  if TX.status.uuiSaid ~= status then
    TX.status.uuiSaid = status
    Client.SizeMobileJournalLabel(TX.status, MC.S(spec.STATUS_SIZE))
    TX.status:SetWidth(MC.S(TX.rightWidth - 140))
    TX.status:SetText(status)
    Client.SetMapDrawerColor(TX.status, MC.Color("muted"))
  end
  TX.Say(TX.page, TX.Text("TransmogFramePageText"), spec.COUNT_SIZE, spec.PAGE_WIDTH,
    MC.Color("cream"))
  TX.Mirror(TX.revert, "Button_Dark", spec.BUTTON_SIZE)
  TX.Mirror(TX.apply, "Button_Gold", spec.BUTTON_SIZE)
end

-- Layout --------------------------------------------------------------------------

function TX.Layout()
  if not TX.built or not MC.Scale() then return end
  local J, spec, root = Client.MOBILE_JOURNAL, TX.SPEC, TX.screen.root
  local unit = MC.S(J.FRAME_UNIT)
  MC.LayPage(TX.screen, MC.G("TRANSMOGRIFY") or "Transmogrify")
  pcall(SetPortraitTexture, TX.screen.emblem, "player")

  local top = J.PANEL_TOP
  local height = MC.H - J.PANEL_BOTTOM - top
  local rightX = J.MARGIN + spec.LEFT_WIDTH + J.GUTTER
  local width = MC.W - J.MARGIN - rightX
  TX.rightWidth = width
  MC.At(TX.left, root, J.MARGIN, top, spec.LEFT_WIDTH, height)
  MC.At(TX.right, root, rightX, top, width, height)
  Client.LayMobileJournalFrame(TX.leftFrame, TX.left, unit)
  Client.LayMobileJournalFrame(TX.rightFrame, TX.right, unit)

  -- Header, right to left: Close, coin, cost.
  local closeX = MC.W - J.CLOSE_RIGHT - J.CLOSE_WIDTH
  local coinX = closeX - 20 - spec.COIN
  MC.At(TX.coin, root, coinX, (J.HEADER_HEIGHT - spec.COIN) / 2, spec.COIN, spec.COIN)
  MC.Pin(TX.cost, "RIGHT", root, "TOPLEFT", coinX - 12, -J.HEADER_HEIGHT / 2)
  TX.costRight = coinX
  MC.Pin(TX.message, "LEFT", root, "TOPLEFT", spec.MESSAGE_X, -J.HEADER_HEIGHT / 2)

  -- Left: the preview between the slot columns, its name, Undress and Reset.
  local buttonY = height - spec.PAD - spec.BUTTON_HEIGHT
  TX.previewHeight = spec.SLOT_STEP * 6 + spec.SLOT
  local race = nil
  local ok, _, token = pcall(UnitRace, "player")
  if ok and token then race = CH.RACE_ART[token] end
  MC.Show(TX.scene, race ~= nil)
  if race then
    TX.scene:SetTexture(CH.ART.raceBackground .. race)
    local side = spec.LEFT_WIDTH - (spec.PAD + spec.SLOT) * 2 + 80
    MC.At(TX.scene, TX.left, (spec.LEFT_WIDTH - side) / 2,
      spec.SLOT_TOP + TX.previewHeight * 0.76 - side * 0.87, side, side)
  end
  MC.Pin(TX.look, "CENTER", TX.left, "TOPLEFT", spec.LEFT_WIDTH / 2, -spec.NAME_Y)
  local half = (spec.LEFT_WIDTH - spec.PAD * 3) / 2
  MC.LayFaced(TX.undress, TX.left, spec.PAD, buttonY, half, spec.BUTTON_HEIGHT)
  MC.LayFaced(TX.reset, TX.left, spec.PAD * 2 + half, buttonY, half, spec.BUTTON_HEIGHT)

  -- Right, top row: tabs, the slot's name, search or the outfit buttons.
  MC.LayFaced(TX.itemsTab, TX.right, spec.PAD, spec.PAD, spec.TAB_WIDTH, spec.TOP_HEIGHT)
  MC.LayFaced(TX.outfitsTab, TX.right, spec.PAD + spec.TAB_WIDTH + spec.TAB_GAP, spec.PAD,
    spec.TAB_WIDTH, spec.TOP_HEIGHT)
  TX.headingX = spec.PAD + (spec.TAB_WIDTH + spec.TAB_GAP) * 2 + 8
  MC.Pin(TX.slotName, "LEFT", TX.right, "TOPLEFT", TX.headingX,
    -(spec.PAD + spec.TOP_HEIGHT / 2))
  TX.searchX = width - spec.PAD - spec.COUNT_WIDTH - spec.SEARCH_WIDTH
  MC.At(TX.field, TX.right, TX.searchX, spec.PAD, spec.SEARCH_WIDTH, spec.TOP_HEIGHT)
  Client.PlaceMobileJournalSlices(TX.fieldSlices, TX.field, MC.S(spec.TOP_HEIGHT))
  MC.Pin(TX.count, "RIGHT", TX.right, "TOPLEFT", width - spec.PAD - 6,
    -(spec.PAD + spec.TOP_HEIGHT / 2))
  local outfit = { TX.deleteOutfit, TX.saveOutfit, TX.newOutfit }
  local n
  for n = 1, 3 do
    MC.LayFaced(outfit[n], TX.right, width - spec.PAD - n * spec.OUTFIT_WIDTH - (n - 1) * 10,
      spec.PAD, spec.OUTFIT_WIDTH, spec.TOP_HEIGHT)
  end

  -- Right, grid and footer.
  TX.footerY = buttonY
  TX.cardWidth = (width - spec.PAD * 2 - spec.CARD_GAP * (spec.COLUMNS - 1)) / spec.COLUMNS
  TX.cardHeight = (buttonY - 14 - spec.GRID_TOP - spec.CARD_GAP * (spec.ROWS - 1)) / spec.ROWS
  MC.Pin(TX.status, "CENTER", TX.right, "TOPLEFT", width / 2,
    -(spec.GRID_TOP + (buttonY - spec.GRID_TOP) / 2))
  MC.Pin(TX.page, "CENTER", TX.right, "TOPLEFT", spec.PAD + spec.ARROW + spec.PAGE_WIDTH / 2,
    -(buttonY + spec.BUTTON_HEIGHT / 2))
  local applyX = width - spec.PAD - spec.APPLY_WIDTH
  MC.LayFaced(TX.apply, TX.right, applyX, buttonY, spec.APPLY_WIDTH, spec.BUTTON_HEIGHT)
  MC.LayFaced(TX.revert, TX.right, applyX - 18 - spec.REVERT_WIDTH, buttonY, spec.REVERT_WIDTH,
    spec.BUTTON_HEIGHT)
  -- The faces were rebuilt: draw their labels again.
  local buttons = { TX.undress, TX.reset, TX.itemsTab, TX.outfitsTab, TX.newOutfit,
    TX.saveOutfit, TX.deleteOutfit, TX.apply, TX.revert }
  for n = 1, table.getn(buttons) do buttons[n].uuiFamily = nil end
end

-- All of it again, after the client laid its window out.
function TX.Place()
  if not TX.built then return end
  if not TX.footerY or not TX.Shown(TX.screen.root) then TX.Layout() end
  TX.PlaceSlots()
  TX.PlacePreview()
  TX.PlaceCards()
  TX.PlaceControls()
  TX.PlaceCost()
  TX.DrawSlots()
  TX.dirty = true
end

-- Start --------------------------------------------------------------------------

function TX.Build()
  local native = MC.G("TransmogFrame")
  if not native then return end
  local screen = MC.Page("Transmog", native, TX.STRATA, function()
    MC.Native("TransmogFrameCloseButton")
  end)
  TX.screen = screen
  local root = screen.root
  TX.Level(root, TX.LEVEL.page)
  TX.left = Client.CreateMobileJournalPanel(TX.NAME .. "Left", root, 1)
  TX.right = Client.CreateMobileJournalPanel(TX.NAME .. "Right", root, 1)
  TX.leftFrame = Client.BuildMobileJournalFrame(TX.left, "BORDER", "Content_Tile")
  TX.rightFrame = Client.BuildMobileJournalFrame(TX.right, "BORDER", "Content_Tile")
  TX.scene = MC.Texture(TX.left, "ARTWORK")

  TX.cost = Client.AddMobileJournalLabel(root, "GameFontNormal")
  TX.coin = MC.Texture(root, "OVERLAY")
  TX.message = Client.AddMobileJournalLabel(root, "GameFontNormal")
  TX.look = Client.AddMobileJournalLabel(TX.left, "GameFontNormal")
  TX.slotName = Client.AddMobileJournalLabel(TX.right, "GameFontNormalLarge")
  TX.count = Client.AddMobileJournalLabel(TX.right, "GameFontHighlight")
  TX.status = Client.AddMobileJournalLabel(TX.right, "GameFontHighlight")
  TX.page = Client.AddMobileJournalLabel(TX.right, "GameFontHighlight")
  TX.field = Client.CreateMobileJournalPanel(TX.NAME .. "Field", TX.right, 1)
  TX.fieldSlices = Client.BuildMobileJournalSlices(TX.field, "BORDER", "Field")

  TX.undress = TX.Mirrored("Undress", TX.left, "Button_Dark", "TransmogFrameUndressButton")
  TX.reset = TX.Mirrored("Reset", TX.left, "Button_Dark", "TransmogFrameResetButton")
  TX.itemsTab = TX.Mirrored("Items", TX.right, "Tab_Normal", "TransmogFrameItemsTab")
  TX.outfitsTab = TX.Mirrored("Outfits", TX.right, "Tab_Normal", "TransmogFrameOutfitsTab")
  TX.newOutfit = TX.Mirrored("New", TX.right, "Button_Gold", "TransmogFrameNewOutfitButton")
  TX.saveOutfit = TX.Mirrored("Save", TX.right, "Button_Dark", "TransmogFrameSaveOutfitButton")
  TX.deleteOutfit = TX.Mirrored("Delete", TX.right, "Button_Dark",
    "TransmogFrameDeleteOutfitButton")
  TX.revert = TX.Mirrored("Revert", TX.right, "Button_Dark", "TransmogFrameRevertButton")
  TX.apply = TX.Mirrored("Apply", TX.right, "Button_Gold", "TransmogFrameApplyButton")

  root:SetScript("OnUpdate", function() TX.Guard(TX.OnUpdate) end)
  TX.built = true
end

function TX.OnUpdate()
  local now = GetTime()
  if not TX.dirty and now - (TX.drawnAt or 0) < TX.SYNC then return end
  TX.dirty = false
  TX.drawnAt = now
  TX.Draw()
end

function TX.OnLayout()
  if not TX.built then
    if TX.failed then return end
    local ok, message = pcall(TX.Build)
    if not ok or not TX.built then
      TX.failed = true
      if TX.screen then TX.screen.root:Hide() end
      error(message or "no TransmogFrame")
    end
  end
  TX.footerY = nil
  TX.Place()
  if not TX.footerY then return end
  TX.Draw()
end

function TX.OnGrid()
  if not TX.built then return end
  TX.PlaceCards()
  TX.PlaceControls()
  TX.dirty = true
end

function TX.OnCost()
  if not TX.built then return end
  TX.PlaceCost()
  TX.dirty = true
end

function TX.OnSlots()
  if not TX.built then return end
  TX.DrawSlots()
  TX.dirty = true
end

function TX.OnText()
  TX.dirty = true
end

-- Runs `after` behind the client global `name`; the window calls these by name.
function TX.Wrap(name, after)
  local original = getglobal(name)
  if type(original) ~= "function" then return end
  setglobal(name, function(...)
    local a, b = original(...)
    TX.Guard(after)
    return a, b
  end)
end

TX.Wrap("TransmogFrame_ApplyDesignLayout", TX.OnLayout)
TX.Wrap("TransmogFrame_UpdateGrid", TX.OnGrid)
TX.Wrap("TransmogFrame_UpdateCost", TX.OnCost)
TX.Wrap("TransmogFrame_UpdateSlots", TX.OnSlots)
TX.Wrap("TransmogFrame_UpdateFooter", TX.OnText)
TX.Wrap("TransmogFrame_UpdatePreviewButtons", TX.OnText)
TX.Wrap("TransmogFrame_UpdateAppearanceName", TX.OnText)
TX.Wrap("TransmogFrame_ShowMessage", TX.OnText)
