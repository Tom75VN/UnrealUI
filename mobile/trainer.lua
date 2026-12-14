-- unrealUI :: mobile/trainer.lua
--
-- Mobile client: a fullscreen class / profession trainer in the Spellbook's
-- design (user request 2026-12-04, screenshot of the client's own trainer).
-- Left: the three service filters, Collapse All, search and a scrolled
-- two-column skill grid under collapsible skill-line headers. Right: the
-- selected skill's card, its requirements and cost, and Train.
--
-- Drawn with the quest journal's helpers and art (QJ.Client) and the
-- Spellbook's framed icon and scrollbar layout (mobile/spellbook.lua).
--
-- The client's ClassTrainerFrame stays shown but at alpha 0 and off screen, as
-- the merchant's (merchant.lua mc.Conceal): hiding it would end the
-- interaction. Closing here calls CloseTrainer; TRAINER_CLOSED closes this.
--
-- CollapseTrainerSkillLine removes no rows (client documentation), so folding
-- is this window's own. The Training API is documented for this client, and
-- that the mobile trainer is ClassTrainerFrame is inferred; not yet
-- runtime-verified on mobile.

if not UnrealUIMobile then return end

local U = UnrealUI
local M = UnrealUIMobile
local QJ = M.questJournal
local SB = M.spellbook
if not QJ or not QJ.Client or not SB then return end
local Client = QJ.Client

local TR = {}
M.trainer = TR

local NAME = "UnrealUIMobileTrainer"
local REFRESH_INTERVAL = 0.25
local BUY_WAIT = 1

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
TR.SPEC = {
  LEFT_SHARE = 0.55,
  TAB_TOP = 132, TAB_HEIGHT = 62, TAB_INSET = 20, TAB_GAP = 14, TAB_SIZE = 28,
  FILTER_TOP = 222, FILTER_HEIGHT = 52, FILTER_WIDTH = 250, FILTER_GAP = 16, FILTER_INSET = 28,
  FILTER_SIZE = 25,
  SECTION_X = 8, FILTER_BAND_TOP = 202, FILTER_BAND_HEIGHT = 92,
  LIST_BAND_TOP = 310, LIST_BAND_BOTTOM = 8, BAND_FADE = 160,
  GRID_TOP = 330, GRID_LEFT = 28, GRID_RIGHT = 68, GRID_BOTTOM = 26,
  COLUMNS = 2, TILE_HEIGHT = 96, TILE_GAP_X = 16, TILE_GAP_Y = 12,
  HEADER_HEIGHT = 62, HEADER_ICON = 34, HEADER_ICON_X = 18, HEADER_TEXT_X = 66, HEADER_SIZE = 29,
  TILE_ICON_PAD = 9, TILE_TEXT_GAP = 14, TILE_NAME_SIZE = 27, TILE_SUB_SIZE = 23,
  SCROLL_RIGHT = 26,
  CARD_TOP = 132, CARD_INSET = 18,
  ICON = 112, ICON_X = 30, ICON_Y = 30, NAME_SIZE = 44, RANK_SIZE = 28,
  BODY_SIZE = 28, BODY_MIN_SIZE = 20,
  -- Description view: gap to the card's end, slack under the last line, and
  -- the thumb right of it while it scrolls.
  BODY_BOTTOM = 8, BODY_PAD = 4, BODY_THUMB = 5, BODY_THUMB_GAP = 8, BODY_THUMB_MIN = 24,
  DETAIL_RULE = 9, DETAIL_RULE_GAP = 12,
  NEED_GAP = 16, NEED_HEIGHT = 262, NEED_X = 26, NEED_TITLE_Y = 20, NEED_TITLE_SIZE = 34,
  NEED_RULE_Y = 68, NEED_ROW_Y = 102, NEED_ROW = 40, NEED_ROWS = 3, NEED_SIZE = 27,
  NEED_CHECK = 30, NEED_TEXT_X = 40, COST_Y = 232, COST_SIZE = 30,
  COIN = 30, COIN_GAP = 14, MONEY_SIZE = 30, MONEY_GAP = 30,
  ACTION_HEIGHT = 86, ACTION_BOTTOM = 20, ACTION_SIZE = 36, ACTION_RULE_GAP = 28,
  EMBLEM_PORTRAIT = 92,
  GREETING_SIZE = 27, GREETING_GAP = 28,
  EMPTY_SIZE = 30,
}

-- The client's service types, in tab order.
TR.TYPES = { "available", "unavailable", "used" }

TR.built = false
TR.buildFailed = false
TR.shown = false
TR.selected = nil     -- name and rank of the picked skill
TR.collapsed = {}     -- skill-line name -> true
TR.searchText = ""
TR.dirty = false
TR.opens = 0
TR.buys = 0

-- Helpers -------------------------------------------------------------------------

local function L(key, a)
  local text = M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a)
    if ok then text = value end
  end
  return text
end

local function Global(name)
  return getglobal(name)
end

-- The client function's results, nothing when it is missing or fails.
local function Read(name, a, b)
  local fn = Global(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3, r4
  if b ~= nil then
    ok, r1, r2, r3, r4 = pcall(fn, a, b)
  elseif a ~= nil then
    ok, r1, r2, r3, r4 = pcall(fn, a)
  else
    ok, r1, r2, r3, r4 = pcall(fn)
  end
  if ok then return r1, r2, r3, r4 end
  return nil
end

local function Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

local function S(value)
  return value * (TR.s or 1)
end

local function Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

local function Show(object, shown)
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s (the root's) top-left.
local function At(object, x, y, width, height, owner)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or TR.root, "TOPLEFT", S(x), -S(y))
  if width or height then
    Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
  end
end

local function Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
  end
end

local function Cover(object, target)
  if object and target then
    Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
    Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
  end
end

local function Label(owner, template)
  return Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

local function Fit(label, text, size, limit, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local width = Client.FitMobileJournalLabel(label, text, S(limit))
  Paint(label, color)
  return width / (TR.s or 1)
end

local function Wrap(label, text, size, width, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local height = Client.WrapMobileJournalLabel(label, text, S(width))
  Paint(label, color)
  return height / (TR.s or 1)
end

local function Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

local function OnTap(button)
  TR:OnTap(button)
end

local function Button(name, parent)
  return Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
end

local function Lower(text)
  return string.lower(type(text) == "string" and text or "")
end

-- Data -----------------------------------------------------------------------------

function TR.Money()
  return tonumber((Read("GetMoney"))) or 0
end

function TR.PlayerLevel()
  return tonumber((Read("UnitLevel", "player"))) or 0
end

function TR.TypeShown(kind)
  local value = Read("GetTrainerServiceTypeFilter", kind)
  return value ~= nil and value ~= false and value ~= 0
end

-- The client forgets the filters between visits, so the player's picks are
-- saved (kind -> shown) and put back before the list is read.
function TR.SavedTypes()
  return U.ModuleConfig("mobileTrainer")
end

function TR.ApplySavedTypes()
  local saved = TR.SavedTypes()
  local i
  for i = 1, table.getn(TR.TYPES) do
    local kind = TR.TYPES[i]
    local shown = saved[kind]
    if shown ~= nil and shown ~= TR.TypeShown(kind) then
      Read("SetTrainerServiceTypeFilter", kind, shown and 1 or 0)
    end
  end
end

-- The client's filtered list as skill lines, each with its services. Indices
-- hold only until the list next changes, so they are read again each refresh.
function TR.ReadLines()
  local lines = {}
  local line
  local count = tonumber((Read("GetNumTrainerServices"))) or 0
  local index
  for index = 1, count do
    local name, rank, kind = Read("GetTrainerServiceInfo", index)
    if kind == "header" then
      line = { name = type(name) == "string" and name or "", services = {} }
      table.insert(lines, line)
    elseif type(name) == "string" and name ~= "" then
      if not line then
        line = { name = "", services = {} }
        table.insert(lines, line)
      end
      rank = type(rank) == "string" and rank or ""
      table.insert(line.services, { index = index, name = name, rank = rank, kind = kind,
        key = name .. "\001" .. rank })
    end
  end
  return lines
end

-- Level, skill and previous-rank requirements, each with whether it is met.
function TR.Requirements(service)
  local list = {}
  if service.kind == "used" then return list end
  local id = service.index
  local level = tonumber((Read("GetTrainerServiceLevelReq", id))) or 1
  if level > 1 then
    table.insert(list, { text = L("MOBILE_TRAINER_LEVEL", level), met = TR.PlayerLevel() >= level })
  end
  local skill, rank, has = Read("GetTrainerServiceSkillReq", id)
  if type(skill) == "string" and skill ~= "" then
    table.insert(list, { text = skill .. " (" .. (tonumber(rank) or 0) .. ")",
      met = has and has ~= 0 and true or false })
  end
  if (tonumber((Read("GetTrainerServiceNumAbilityReq", id))) or 0) > 0 then
    local ability, known = Read("GetTrainerServiceAbilityReq", id, 1)
    if type(ability) == "string" and ability ~= "" then
      -- 0 is true in Lua: compared, not tested.
      table.insert(list, { text = ability, met = known == 1 or known == true })
    end
  end
  return list
end

function TR.Cost(service)
  return tonumber((Read("GetTrainerServiceCost", service.index))) or 0
end

-- Building ---------------------------------------------------------------------------

function TR:IconButton(name, parent, piece, action)
  local button = Button(name, parent)
  if button then
    button.uuiAction = action
    button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece)
    Cover(button.art, button)
  end
  return button
end

function TR:FacedButton(name, parent, family, action)
  local button = Button(name, parent)
  if button then
    button.uuiAction = action
    button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = Label(button, "GameFontNormal")
  end
  return button
end

function TR:BuildScrollbar(owner)
  local art = Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  bar.up = self:IconButton("ScrollUp", owner, "Scroll_Up", "prev")
  bar.down = self:IconButton("ScrollDown", owner, "Scroll_Down", "next")
  -- The controller never focuses a scrollbar (windowpad.lua).
  if bar.up then bar.up.uuiPadSkip = true end
  if bar.down then bar.down.uuiPadSkip = true end
  return bar
end

function TR:BuildCoins(owner)
  local set = {}
  local n
  for n = 1, 3 do
    set[n] = { label = Label(owner), icon = Texture(owner, "ARTWORK") }
  end
  return set
end

function TR:Build()
  local root = Client.CreateMobileJournal(NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  Cover(self.fill, root)
  self.header = art(root, "ARTWORK", "Header_Background")
  -- The Spellbook's emblem ring with the trainer's portrait on a frame above.
  local e = SB.EMBLEM
  self.emblem = Texture(root, "OVERLAY", SB.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local face = Client.CreateMobileJournalPanel(NAME .. "Emblem", root, 2)
  if face then
    self.face = face
    self.faceDisc = Texture(face, "BACKGROUND", SB.ART.disc)
    self.portrait = Texture(face, "ARTWORK")
  end
  self.title = Label(root, "GameFontNormalLarge")
  self.greeting = Label(root)
  self.purse = self:BuildCoins(root)
  self.close = self:IconButton("Close", root, "Close", "close")

  local left = Client.CreateMobileJournalPanel(NAME .. "List", root, 1)
  local right = Client.CreateMobileJournalPanel(NAME .. "Detail", root, 1)
  if not left or not right then return false end
  self.left, self.right = left, right
  self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
  self.filterBand = Client.CreateMobileJournalPanel(NAME .. "FilterBand", left, 0)
  self.filterBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.listBand = Client.CreateMobileJournalPanel(NAME .. "ListBand", left, 0)
  self.listBandFrame = Client.BuildMobileJournalFrame(left, "ARTWORK")
  self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")

  self.tabButtons = {}
  local n
  for n = 1, table.getn(TR.TYPES) do
    local tab = self:FacedButton("Tab" .. n, left, "Tab_Normal", "type")
    if tab then tab.uuiSubject = TR.TYPES[n] end
    self.tabButtons[n] = tab
  end

  self.foldButton = self:FacedButton("Fold", left, "Tab_Normal", "foldall")
  self.searchHolder = Client.CreateMobileJournalPanel(NAME .. "SearchField", left, 1)
  if self.searchHolder then
    self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
    self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
    self.searchHint = Label(self.searchHolder)
    self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, NAME .. "SearchBox")
  end

  self.list = UnrealUIMobile.scroll.NewList({
    owner = left,
    scale = function() return TR.s or 1 end,
    create = function(kind, n, body)
      if kind == "header" then return TR:CreateHeader(n, body) end
      return TR:CreateTile(n, body)
    end,
    draw = function(row, item)
      if item.kind == "header" then TR:DrawHeaderRow(row, item) else TR:DrawTile(row, item) end
    end,
    moved = function() TR:DrawScrollbar() end,
  })
  self.emptyList = Label(left)
  self.bar = self:BuildScrollbar(left)

  -- Skill card.
  local card = Client.CreateMobileJournalPanel(NAME .. "Card", right, 1)
  if not card then return false end
  self.card = card
  self.cardFrame = Client.BuildMobileJournalFrame(card, "BORDER", "Content_Tile")
  local cardText = Client.CreateMobileJournalPanel(NAME .. "CardText", card, 1)
  self.cardText = cardText or card
  Cover(self.cardText, card)
  self.detailIcon = SB:FramedIcon(self.cardText)
  self.detailName = Label(self.cardText, "GameFontNormalLarge")
  self.detailRank = Label(self.cardText)
  -- The card's divider, fading out at both ends (two mirrored halves).
  self.detailRule = art(self.cardText, "ARTWORK", "Description_Divider")
  self.detailRuleRight = art(self.cardText, "ARTWORK", "Description_Divider")
  if self.detailRule then pcall(self.detailRule.SetTexCoord, self.detailRule, 1, 0.5, 0, 1) end
  if self.detailRuleRight then pcall(self.detailRuleRight.SetTexCoord, self.detailRuleRight, 0.5, 1, 0, 1) end
  -- The description is clipped to the card and finger scrolls (scroll.lua).
  self.bodyPage = UnrealUIMobile.scroll.NewList({
    owner = self.cardText,
    scale = function() return TR.s or 1 end,
    moved = function() TR:DrawBodyThumb() end,
  })
  self.detailBody = Label(self.bodyPage.body)
  self.bodyThumb = Texture(self.cardText, "OVERLAY", "Interface\\Buttons\\WHITE8X8")
  Paint(self.bodyThumb, { 0.75, 0.6, 0.3, 0.7 })
  self.emptyDetail = Label(self.cardText)

  -- Requirements and cost.
  local need = Client.CreateMobileJournalPanel(NAME .. "Need", right, 1)
  if not need then return false end
  self.need = need
  self.needFrame = Client.BuildMobileJournalFrame(need, "BORDER", "Content_Tile")
  self.needTitle = Label(need, "GameFontNormalLarge")
  self.needRule = art(need, "ARTWORK", "Description_Divider")
  self.needRows = {}
  for n = 1, TR.SPEC.NEED_ROWS do
    self.needRows[n] = { check = art(need, "ARTWORK", "Status_Green_Check"), label = Label(need) }
  end
  self.noNeed = Label(need)
  self.costText = Label(need)
  self.costFree = Label(need)
  self.costCoins = self:BuildCoins(need)

  self.actionRule = art(right, "ARTWORK", "Description_Divider")
  self.actionRuleRight = art(right, "ARTWORK", "Description_Divider")
  if self.actionRule then pcall(self.actionRule.SetTexCoord, self.actionRule, 1, 0.5, 0, 1) end
  if self.actionRuleRight then pcall(self.actionRuleRight.SetTexCoord, self.actionRuleRight, 0.5, 1, 0, 1) end
  self.trainButton = self:FacedButton("Train", right, "Button_Gold", "train")
  if self.trainButton then Client.ClearMobileJournalLabelShadow(self.trainButton.label) end
  return true
end

-- Layout -----------------------------------------------------------------------------

function TR:LayoutLeft(spec, journal)
  local W, H = self.W, self.H
  local unit = S(journal.FRAME_UNIT)
  local panelHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  local leftWidth = math.floor((W - journal.MARGIN * 2 - journal.GUTTER) * spec.LEFT_SHARE)
  self.leftWidth = leftWidth
  At(self.left, journal.MARGIN, journal.PANEL_TOP, leftWidth, panelHeight)
  Client.LayMobileJournalFrame(self.leftFrame, self.left, unit)
  local bandX, bandWidth = journal.MARGIN + spec.SECTION_X, leftWidth - spec.SECTION_X * 2
  At(self.filterBand, bandX, spec.FILTER_BAND_TOP, bandWidth, spec.FILTER_BAND_HEIGHT)
  Client.LayMobileJournalFrame(self.filterBandFrame, self.filterBand, unit)
  local listBottom = H - journal.PANEL_BOTTOM - spec.LIST_BAND_BOTTOM
  At(self.listBand, bandX, spec.LIST_BAND_TOP, bandWidth, listBottom - spec.LIST_BAND_TOP)
  Client.LayMobileJournalFrame(self.listBandFrame, self.listBand, unit)
  SB:FadeBand(self.listBandFrame, S(spec.BAND_FADE))

  -- Collapse All, then the search field to the panel's right.
  local x = journal.MARGIN + spec.FILTER_INSET
  if self.foldButton then
    At(self.foldButton, x, spec.FILTER_TOP, spec.FILTER_WIDTH, spec.FILTER_HEIGHT)
    Client.PlaceMobileJournalSlices(self.foldButton.slices, self.foldButton, S(spec.FILTER_HEIGHT))
    Pin(self.foldButton.label, "CENTER", self.foldButton, "CENTER", 0, 1)
  end
  x = x + spec.FILTER_WIDTH + spec.FILTER_GAP
  local searchWidth = journal.MARGIN + leftWidth - spec.FILTER_INSET - x
  self.searchWidth = searchWidth
  if self.searchHolder then
    local field = journal.FIELD_HEIGHT
    At(self.searchHolder, x, spec.FILTER_TOP + (spec.FILTER_HEIGHT - field) / 2, searchWidth, field)
    Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, S(field))
    Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", journal.FIELD_GLASS_X, 0)
    Client.SetObjectSize(self.searchGlass, S(journal.FIELD_GLASS), S(journal.FIELD_GLASS))
    Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
    if self.searchBox then
      local top = Client.GetMobileJournalSearchTop(field, journal.SEARCH_TEXT_SIZE)
      Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
      Client.SetObjectSize(self.searchBox, S(searchWidth - journal.FIELD_TEXT_X - 16), S(field - top))
      Client.SizeMobileJournalSearchBox(self.searchBox, S(journal.SEARCH_TEXT_SIZE))
    end
  end

  local gridLeft = journal.MARGIN + spec.GRID_LEFT
  local gridWidth = leftWidth - spec.GRID_LEFT - spec.GRID_RIGHT
  local gridBottom = H - journal.PANEL_BOTTOM - spec.GRID_BOTTOM
  self.gridWidth = gridWidth
  self.tileWidth = (gridWidth - spec.TILE_GAP_X * (spec.COLUMNS - 1)) / spec.COLUMNS
  -- Rows made before this layout are laid again as they are drawn.
  self.rowLayout = (self.rowLayout or 0) + 1
  self.list:Lay(gridLeft, spec.GRID_TOP, gridWidth, gridBottom - spec.GRID_TOP, self.root)
  Pin(self.emptyList, "TOP", self.left, "TOP", 0, -(spec.GRID_TOP - journal.PANEL_TOP + 40))
  self.gridTop, self.gridBottom = spec.GRID_TOP, gridBottom
  self.scrollX = journal.MARGIN + leftWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
end

function TR:LayoutRight(spec, journal)
  local W, H = self.W, self.H
  local unit = S(journal.FRAME_UNIT)
  local rightX = journal.MARGIN + self.leftWidth + journal.GUTTER
  local rightWidth = W - rightX - journal.MARGIN
  At(self.right, rightX, journal.PANEL_TOP, rightWidth, H - journal.PANEL_TOP - journal.PANEL_BOTTOM)
  Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)

  local innerX = rightX + spec.CARD_INSET
  local innerWidth = rightWidth - spec.CARD_INSET * 2
  self.innerWidth = innerWidth

  local buttonTop = H - journal.PANEL_BOTTOM - spec.ACTION_BOTTOM - spec.ACTION_HEIGHT
  local ruleCentre = buttonTop - spec.ACTION_RULE_GAP
  local needTop = ruleCentre - spec.NEED_GAP / 2 - spec.NEED_HEIGHT
  self.cardHeight = needTop - spec.NEED_GAP - spec.CARD_TOP

  At(self.card, innerX, spec.CARD_TOP, innerWidth, self.cardHeight)
  Client.LayMobileJournalFrame(self.cardFrame, self.card, unit)
  SB:FadeBand(self.cardFrame, S(spec.BAND_FADE))
  SB:PlaceFramedIcon(self.detailIcon, self.cardText, spec.ICON_X, spec.ICON_Y, spec.ICON, self.s)
  local textX = spec.ICON_X + spec.ICON + 30
  self.detailTextX = textX
  At(self.detailName, textX, spec.ICON_Y + 8, nil, nil, self.cardText)
  At(self.detailRank, textX, spec.ICON_Y + 68, nil, nil, self.cardText)
  Pin(self.emptyDetail, "CENTER", self.card, "CENTER", 0, 0)

  At(self.need, innerX, needTop, innerWidth, spec.NEED_HEIGHT)
  Client.LayMobileJournalFrame(self.needFrame, self.need, unit)
  SB:FadeBand(self.needFrame, S(spec.BAND_FADE))
  At(self.needTitle, spec.NEED_X, spec.NEED_TITLE_Y, nil, nil, self.need)
  At(self.needRule, spec.NEED_X, spec.NEED_RULE_Y, innerWidth - spec.NEED_X * 2, spec.DETAIL_RULE, self.need)
  local n
  for n = 1, spec.NEED_ROWS do
    local row = self.needRows[n]
    local centre = spec.NEED_ROW_Y + (n - 1) * spec.NEED_ROW
    Pin(row.check, "CENTER", self.need, "TOPLEFT", spec.NEED_X + spec.NEED_CHECK / 2, -centre)
    Client.SetObjectSize(row.check, S(spec.NEED_CHECK), S(spec.NEED_CHECK * 46 / 53))
    Pin(row.label, "LEFT", self.need, "TOPLEFT", spec.NEED_X + spec.NEED_TEXT_X, -centre)
  end
  Pin(self.noNeed, "LEFT", self.need, "TOPLEFT", spec.NEED_X, -spec.NEED_ROW_Y)
  Pin(self.costText, "LEFT", self.need, "TOPLEFT", spec.NEED_X, -spec.COST_Y)

  At(self.actionRule, innerX, ruleCentre - spec.DETAIL_RULE / 2, innerWidth / 2, spec.DETAIL_RULE)
  At(self.actionRuleRight, innerX + innerWidth / 2, ruleCentre - spec.DETAIL_RULE / 2,
    innerWidth / 2, spec.DETAIL_RULE)
  At(self.trainButton, innerX, buttonTop, innerWidth, spec.ACTION_HEIGHT)
  if self.trainButton then
    Client.PlaceMobileJournalSlices(self.trainButton.slices, self.trainButton, S(spec.ACTION_HEIGHT))
    Pin(self.trainButton.label, "CENTER", self.trainButton, "CENTER", 0, 2)
  end
end

function TR:Layout()
  local spec, journal = TR.SPEC, Client.MOBILE_JOURNAL
  At(self.header, 0, 0, self.W, journal.HEADER_HEIGHT)
  local e = SB.EMBLEM
  At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  local size = spec.EMBLEM_PORTRAIT
  At(self.face, journal.EMBLEM_X + e.centre[1] - size / 2, journal.EMBLEM_Y + e.centre[2] - size / 2, size, size)
  Cover(self.faceDisc, self.face)
  Cover(self.portrait, self.face)
  At(self.close, self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)
  self:LayoutLeft(spec, journal)
  self:LayoutRight(spec, journal)
end

function TR:UpdateScale()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or Client.MOBILE_JOURNAL.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 then
    return false
  end
  self.s, self.W, self.H = s, W, H
  self:Layout()
  return true
end

-- Drawing ----------------------------------------------------------------------------

-- Coins centred on `y`, from design `x` of `owner`: rightwards, or ending at
-- `x` when `fromRight`. A nil amount hides them.
function TR:DrawCoins(set, copper, owner, x, y, color, fromRight)
  local spec = TR.SPEC
  local parts = copper and Client.GetMobileJournalCoins(copper) or {}
  if copper == 0 then parts = { { amount = 0, texture = Client.COINS[3].texture } } end
  local widths, total = {}, 0
  local n
  for n = 1, 3 do
    local coin, part = set[n], parts[n]
    Show(coin.label, part ~= nil)
    Show(coin.icon, part ~= nil)
    if part then
      widths[n] = Fit(coin.label, tostring(part.amount), spec.MONEY_SIZE, 160, color)
      total = total + widths[n] + spec.COIN + (n > 1 and spec.COIN_GAP or 0)
    end
  end
  local at = fromRight and x - total or x
  for n = 1, table.getn(parts) do
    local coin = set[n]
    Pin(coin.label, "LEFT", owner, "TOPLEFT", at, -y)
    at = at + widths[n]
    Client.SetMobileJournalIcon(coin.icon, parts[n].texture, true)
    Pin(coin.icon, "LEFT", owner, "TOPLEFT", at, -y)
    Client.SetObjectSize(coin.icon, S(spec.COIN), S(spec.COIN))
    at = at + spec.COIN + spec.COIN_GAP
  end
  return total
end

function TR:DrawHeader()
  local spec, journal = TR.SPEC, Client.MOBILE_JOURNAL
  local middle = journal.HEADER_HEIGHT / 2
  local right = self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - spec.MONEY_GAP
  local purse = self:DrawCoins(self.purse, TR.Money(), self.root, right, middle, Color("cream"), true)
  local limit = right - purse - spec.MONEY_GAP - journal.TITLE_X
  local name = Read("UnitName", "npc")
  if type(name) ~= "string" or name == "" then name = L("MOBILE_TRAINER_TITLE") end
  local width = Fit(self.title, name, journal.TITLE_SIZE, limit, Color("cream"))
  Pin(self.title, "LEFT", self.root, "TOPLEFT", journal.TITLE_X, -middle)
  local greeting = Read("GetTrainerGreetingText")
  greeting = type(greeting) == "string" and string.gsub(greeting, "%s+", " ") or ""
  local room = limit - width - spec.GREETING_GAP
  local shown = greeting ~= "" and room > 160
  if shown then
    Fit(self.greeting, greeting, spec.GREETING_SIZE, room, Color("muted"))
    Pin(self.greeting, "LEFT", self.root, "TOPLEFT", journal.TITLE_X + width + spec.GREETING_GAP, -middle - 3)
  end
  Show(self.greeting, shown)
end

function TR:DrawFilters(lines)
  local spec, journal = TR.SPEC, Client.MOBILE_JOURNAL
  local count = table.getn(TR.TYPES)
  local left = journal.MARGIN + spec.TAB_INSET
  local width = (self.leftWidth - spec.TAB_INSET * 2 - spec.TAB_GAP * (count - 1)) / count
  local n
  for n = 1, count do
    local tab = self.tabButtons[n]
    if tab then
      local kind = TR.TYPES[n]
      local on = TR.TypeShown(kind)
      At(tab, left + (n - 1) * (width + spec.TAB_GAP), spec.TAB_TOP, width, spec.TAB_HEIGHT)
      Client.SetMobileJournalSlicesFamily(tab.slices, on and "Tab_Selected" or "Tab_Normal")
      Client.PlaceMobileJournalSlices(tab.slices, tab, S(spec.TAB_HEIGHT))
      Fit(tab.label, L("MOBILE_TRAINER_" .. string.upper(kind)), spec.TAB_SIZE, width - 24,
        on and Color("tabSelected") or Color("muted"))
      Pin(tab.label, "CENTER", tab, "CENTER", 0, 2)
    end
  end
  if self.foldButton then
    self.allFolded = table.getn(lines) > 0
    for n = 1, table.getn(lines) do
      if not self.collapsed[lines[n].name] then self.allFolded = false end
    end
    Fit(self.foldButton.label, L(self.allFolded and "MOBILE_TRAINER_EXPAND" or "MOBILE_TRAINER_COLLAPSE"),
      spec.FILTER_SIZE, spec.FILTER_WIDTH - 24, Color("tab"))
  end
  if self.searchHint then
    Fit(self.searchHint, L("MOBILE_TRAINER_SEARCH_HINT"), journal.SEARCH_TEXT_SIZE,
      self.searchWidth - 80, Color("muted"))
    Show(self.searchHint, self.searchText == "")
  end
end

function TR:DrawScrollbar()
  SB.LayScrollbar(self.bar, self.list, self.root, self.s or 1, self.scrollX, self.gridTop, self.gridBottom)
end

-- Headers span the grid, skills fill two columns under them. A search lists
-- matches from every skill line, folded or not.
function TR:DrawGrid(lines)
  local spec = TR.SPEC
  local query = Lower(self.searchText)
  local items = {}
  local top = 0
  local l, n
  for l = 1, table.getn(lines) do
    local line = lines[l]
    local matches = {}
    for n = 1, table.getn(line.services) do
      local service = line.services[n]
      if query == "" or string.find(Lower(service.name), query, 1, true) then
        table.insert(matches, service)
      end
    end
    local total = table.getn(matches)
    if total > 0 then
      local folded = query == "" and self.collapsed[line.name] and true or false
      if line.name ~= "" then
        table.insert(items, { kind = "header", top = top, height = spec.HEADER_HEIGHT,
          name = line.name, count = total, folded = folded })
        top = top + spec.HEADER_HEIGHT + spec.TILE_GAP_Y
      else
        folded = false
      end
      if not folded then
        for n = 1, total do
          local column = (n - 1) % spec.COLUMNS
          table.insert(items, { kind = "tile", top = top, height = spec.TILE_HEIGHT,
            column = column, service = matches[n] })
          if column == spec.COLUMNS - 1 or n == total then
            top = top + spec.TILE_HEIGHT + spec.TILE_GAP_Y
          end
        end
      end
    end
  end
  self.list:Set(items)
  if table.getn(items) == 0 then
    Wrap(self.emptyList, L("MOBILE_TRAINER_EMPTY"), spec.EMPTY_SIZE, self.leftWidth - 80, Color("muted"))
    Client.ShowObject(self.emptyList)
  else
    Client.HideObject(self.emptyList)
  end
  self:DrawScrollbar()
end

function TR:CreateHeader(n, body)
  local row = Button("Header" .. n, body)
  if not row then return nil end
  row.uuiAction = "fold"
  row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Section")
  row.mark = Client.AddMobileJournalArt(row, "ARTWORK", "Fold_Minus")
  row.name = Label(row, "GameFontNormalLarge")
  row.count = Label(row)
  return row
end

function TR:DrawHeaderRow(row, item)
  local spec = TR.SPEC
  At(row, 0, item.top, self.gridWidth, spec.HEADER_HEIGHT, self.list.body)
  Client.PlaceMobileJournalSlices(row.slices, row, S(spec.HEADER_HEIGHT))
  Client.SetMobileJournalArt(row.mark, item.folded and "Fold_Plus" or "Fold_Minus")
  Pin(row.mark, "LEFT", row, "LEFT", spec.HEADER_ICON_X, 0)
  Client.SetObjectSize(row.mark, S(spec.HEADER_ICON), S(spec.HEADER_ICON))
  Fit(row.name, item.name, spec.HEADER_SIZE, self.gridWidth - spec.HEADER_TEXT_X - 110, Color("heading"))
  Pin(row.name, "LEFT", row, "LEFT", spec.HEADER_TEXT_X, 1)
  Fit(row.count, tostring(item.count), spec.HEADER_SIZE, 90, Color("muted"))
  Pin(row.count, "RIGHT", row, "RIGHT", -24, 1)
  row.uuiSubject = item.name
end

function TR:CreateTile(n, body)
  local tile = Button("Tile" .. n, body)
  if not tile then return nil end
  tile.uuiAction = "skill"
  tile.slices = Client.BuildMobileJournalSlices(tile, "BORDER", "Row_Normal")
  tile.framed = SB:FramedIcon(tile)
  tile.name = Label(tile)
  tile.rank = Label(tile)
  tile.level = Label(tile)
  return tile
end

function TR:LayTile(tile)
  local spec = TR.SPEC
  Client.SetObjectSize(tile, S(self.tileWidth), S(spec.TILE_HEIGHT))
  local icon = spec.TILE_HEIGHT - spec.TILE_ICON_PAD * 2
  SB:PlaceFramedIcon(tile.framed, tile, spec.TILE_ICON_PAD + 2, spec.TILE_ICON_PAD, icon, self.s)
  tile.textX = spec.TILE_ICON_PAD + 2 + icon + spec.TILE_TEXT_GAP
  Pin(tile.name, "BOTTOMLEFT", tile, "LEFT", tile.textX, 1)
  Pin(tile.rank, "TOPLEFT", tile, "LEFT", tile.textX, -4)
  Pin(tile.level, "TOPRIGHT", tile, "RIGHT", -16, -4)
  tile.laid = self.rowLayout
end

-- Learnable skills read bright, locked ones dim with their level in red,
-- learned ones say so in green.
function TR:DrawTile(tile, item)
  local spec = TR.SPEC
  local service = item.service
  if tile.laid ~= self.rowLayout then self:LayTile(tile) end
  At(tile, item.column * (self.tileWidth + spec.TILE_GAP_X), item.top, nil, nil, self.list.body)
  local selected = self.selected == service.key
  Client.SetMobileJournalSlicesFamily(tile.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(tile.slices, tile, S(spec.TILE_HEIGHT))
  Client.SetMobileJournalIcon(tile.framed.icon, Read("GetTrainerServiceIcon", service.index))
  Paint(tile.framed.icon, service.kind == "available" and { 1, 1, 1 } or { 0.55, 0.55, 0.55 })
  local limit = self.tileWidth - tile.textX - 14

  local note, noteColor = "", Color("muted")
  if service.kind == "used" then
    note, noteColor = L("MOBILE_TRAINER_USED"), Color("done")
  else
    local level = tonumber((Read("GetTrainerServiceLevelReq", service.index))) or 1
    if level > 1 then
      note = L("MOBILE_TRAINER_LEVEL", level)
      if TR.PlayerLevel() < level then noteColor = Color("failed") end
    end
  end
  local noteWidth = Fit(tile.level, note, spec.TILE_SUB_SIZE, limit * 0.65, noteColor)
  Show(tile.level, note ~= "")

  local nameColor = Color("muted")
  if selected then
    nameColor = Color("tabSelected")
  elseif service.kind == "available" then
    nameColor = Color("cream")
  end
  Fit(tile.name, service.name, spec.TILE_NAME_SIZE, limit, nameColor)
  local rankRoom = limit - (note ~= "" and noteWidth + 10 or 0)
  Fit(tile.rank, service.rank, spec.TILE_SUB_SIZE, rankRoom, Color("muted"))
  Show(tile.rank, service.rank ~= "" and rankRoom > 40)
  tile.uuiSubject = service
end

-- None while the whole description fits.
function TR:DrawBodyThumb()
  local page, thumb = self.bodyPage, self.bodyThumb
  if not page or not thumb then return end
  Show(thumb, page.max > 0)
  if page.max <= 0 then return end
  local spec = TR.SPEC
  local length = math.max(spec.BODY_THUMB_MIN, page.view * page.view / page.content)
  At(thumb, self.bodyThumbX, self.bodyTop + (page.view - length) * page.offset / page.max,
    spec.BODY_THUMB, length, self.cardText)
end

function TR:DrawCard(service)
  local spec = TR.SPEC
  local framed = self.detailIcon
  local parts = { framed.icon, framed.border, self.detailName, self.detailRank, self.detailRule,
    self.detailRuleRight, self.detailBody }
  local n
  for n = 1, table.getn(parts) do Show(parts[n], service ~= nil) end
  if not service then
    Client.HideObject(self.bodyPage.frame)
    Client.HideObject(self.bodyThumb)
    Fit(self.emptyDetail, L("MOBILE_TRAINER_NO_SELECTION"), spec.EMPTY_SIZE, self.innerWidth - 40, Color("muted"))
    Client.ShowObject(self.emptyDetail)
    return
  end
  Client.HideObject(self.emptyDetail)
  Client.SetMobileJournalIcon(framed.icon, Read("GetTrainerServiceIcon", service.index))
  local limit = self.innerWidth - self.detailTextX - 30
  Fit(self.detailName, service.name, spec.NAME_SIZE, limit, Color("heading"))
  Fit(self.detailRank, service.rank, spec.RANK_SIZE, limit, Color("muted"))
  Show(self.detailRank, service.rank ~= "")

  local width = self.innerWidth - spec.ICON_X * 2
  local ruleTop = spec.ICON_Y + spec.ICON + spec.DETAIL_RULE_GAP
  local top = ruleTop + spec.DETAIL_RULE + spec.DETAIL_RULE_GAP
  At(self.detailRule, spec.ICON_X, ruleTop, width / 2, spec.DETAIL_RULE, self.cardText)
  At(self.detailRuleRight, spec.ICON_X + width / 2, ruleTop, width / 2, spec.DETAIL_RULE, self.cardText)
  local text = Read("GetTrainerServiceDescription", service.index)
  text = type(text) == "string" and text or ""
  local size = spec.BODY_SIZE
  local room = self.cardHeight - top - spec.BODY_BOTTOM
  self.bodyTop, self.bodyThumbX = top, spec.ICON_X + width + spec.BODY_THUMB_GAP
  self.bodyPage:Lay(spec.ICON_X, top, width, room)
  At(self.detailBody, 0, 0, nil, nil, self.bodyPage.body)
  local height = Wrap(self.detailBody, text, size, width, Color("cream"))
  while height > room and size > spec.BODY_MIN_SIZE do
    size = size - 2
    height = Wrap(self.detailBody, text, size, width, Color("cream"))
  end
  Show(self.detailBody, text ~= "")
  Show(self.detailRule, text ~= "")
  Show(self.detailRuleRight, text ~= "")
  Show(self.bodyPage.frame, text ~= "")
  -- Another service starts at the top; a redraw of the same one keeps its place.
  local key = service.name .. ":" .. service.rank
  if key ~= self.bodyKey then
    self.bodyKey = key
    self.bodyPage:Reset()
  end
  self.bodyPage:Set({}, 1, text ~= "" and height + spec.BODY_PAD or 0)
  self:DrawBodyThumb()
end

-- The requirements, the cost and what Train would do.
function TR:DrawNeed(service)
  local spec = TR.SPEC
  local width = self.innerWidth - spec.NEED_X * 2
  Fit(self.needTitle, L("MOBILE_TRAINER_REQUIREMENTS"), spec.NEED_TITLE_SIZE, width, Color("heading"))
  local needs = service and TR.Requirements(service) or {}
  local n
  for n = 1, spec.NEED_ROWS do
    local row, need = self.needRows[n], needs[n]
    Show(row.check, need ~= nil and need.met)
    Show(row.label, need ~= nil)
    if need then
      Fit(row.label, need.text, spec.NEED_SIZE, width - spec.NEED_TEXT_X,
        need.met and Color("cream") or Color("failed"))
    end
  end
  local known = service and service.kind == "used"
  local none = service ~= nil and table.getn(needs) == 0
  if none then
    Fit(self.noNeed, L(known and "MOBILE_TRAINER_KNOWN" or "MOBILE_TRAINER_NO_REQUIREMENTS"),
      spec.NEED_SIZE, width, known and Color("done") or Color("muted"))
  end
  Show(self.noNeed, none)

  local cost = service and not known and TR.Cost(service) or nil
  local poor = cost ~= nil and cost > TR.Money()
  Show(self.costText, cost ~= nil)
  Show(self.costFree, cost == 0)
  local x = spec.NEED_X
  if cost then
    x = x + Fit(self.costText, L("MOBILE_TRAINER_COST"), spec.COST_SIZE, 200, Color("heading")) + 16
  end
  if cost == 0 then
    Fit(self.costFree, L("MOBILE_TRAINER_FREE"), spec.COST_SIZE, 200, Color("cream"))
    Pin(self.costFree, "LEFT", self.need, "TOPLEFT", x, -spec.COST_Y)
  end
  self:DrawCoins(self.costCoins, cost and cost > 0 and cost or nil, self.need, x, spec.COST_Y,
    poor and Color("failed") or Color("cream"))

  local button = self.trainButton
  if not button then return end
  local key = "MOBILE_TRAINER_TRAIN"
  if known then
    key = "MOBILE_TRAINER_KNOWN"
  elseif service and service.kind == "unavailable" then
    key = "MOBILE_TRAINER_LOCKED"
  elseif poor then
    key = "MOBILE_TRAINER_POOR"
  end
  local can = TR.CanTrain(service)
  -- A disabled gold button keeps the dark text; only the face dims (user request).
  Fit(button.label, L(key), spec.ACTION_SIZE, self.innerWidth - 80, Color("dark"))
  local tint = can and { 1, 1, 1 } or { 0.55, 0.55, 0.55 }
  Paint(button.slices.L, tint)
  Paint(button.slices.M, tint)
  Paint(button.slices.R, tint)
end

function TR.CanTrain(service)
  return service ~= nil and service.kind == "available" and TR.Cost(service) <= TR.Money()
end

-- The picked skill in the current list; the first learnable one (else the
-- first) when it is gone, as after training it with learned skills hidden.
function TR:Resolve(lines)
  local first, learnable
  local l, n
  for l = 1, table.getn(lines) do
    local services = lines[l].services
    for n = 1, table.getn(services) do
      local service = services[n]
      if service.key == self.selected then return service end
      first = first or service
      if not learnable and service.kind == "available" then learnable = service end
    end
  end
  local pick = learnable or first
  self.selected = pick and pick.key or nil
  if pick then Read("SelectTrainerService", pick.index) end
  return pick
end

function TR:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  TR.ApplySavedTypes()
  local lines = TR.ReadLines()
  self.lines = lines
  self.service = self:Resolve(lines)
  self:DrawHeader()
  self:DrawFilters(lines)
  self:DrawGrid(lines)
  self:DrawCard(self.service)
  self:DrawNeed(self.service)
end

-- Actions ----------------------------------------------------------------------------

-- The list is read again first: a stale index could teach another skill. One
-- request at a time, until the list answers or BUY_WAIT passes.
function TR:Train()
  local now = Client.Now() or 0
  if self.boughtAt and now - self.boughtAt < BUY_WAIT then return end
  local service = self:Resolve(TR.ReadLines())
  if not self.service or not service or service.key ~= self.service.key then return end
  if not TR.CanTrain(service) then return end
  self.boughtAt = now
  self.buys = self.buys + 1
  Read("SelectTrainerService", service.index)
  Read("BuyTrainerService", service.index)
end

function TR:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  local subject = button.uuiSubject
  if action == "close" then
    self:Close()
    Read("CloseTrainer")
    return
  elseif action == "type" then
    -- 1 / 0 as the stock filter menu passes them.
    local shown = not TR.TypeShown(subject)
    TR.SavedTypes()[subject] = shown
    Read("SetTrainerServiceTypeFilter", subject, shown and 1 or 0)
    self.list:Reset()
  elseif action == "foldall" then
    local fold = not self.allFolded
    local n
    for n = 1, table.getn(self.lines or {}) do
      self.collapsed[self.lines[n].name] = fold or nil
    end
    self.list:Reset()
  elseif action == "fold" then
    if self.list:TapBlocked() or self.searchText ~= "" then return end
    self.collapsed[subject] = not self.collapsed[subject] or nil
  elseif action == "prev" or action == "next" then
    local step = TR.SPEC.TILE_HEIGHT + TR.SPEC.TILE_GAP_Y
    self.list:Glide(action == "prev" and -step or step)
    return
  elseif action == "skill" then
    if self.list:TapBlocked() then return end
    self.selected = subject.key
    Read("SelectTrainerService", subject.index)
  elseif action == "train" then
    self:Train()
  end
  self:Refresh()
end

-- The client's window ------------------------------------------------------------------

-- Asked again each tick: the client may load and lay out its window after
-- TRAINER_SHOW.
function TR.Conceal(concealed)
  local frame = Global("ClassTrainerFrame")
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not TR.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      TR.nativeAlpha = ok and tonumber(alpha) or 1
    end
    pcall(frame.SetAlpha, frame, 0)
    frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
    if not TR.nativePoints then TR.nativePoints = M.merchant.ReadPoints(frame) end
    local ok, left = pcall(frame.GetLeft, frame)
    if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
  else
    frame.uuiScreenGuardOff = nil
    if TR.nativeAlpha then
      pcall(frame.SetAlpha, frame, TR.nativeAlpha)
      TR.nativeAlpha = nil
    end
    local points = TR.nativePoints
    TR.nativePoints = nil
    if not points or table.getn(points) == 0 then return end
    pcall(frame.ClearAllPoints, frame)
    local i
    for i = 1, table.getn(points) do
      local p = points[i]
      pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
    end
  end
end

-- Open and close ---------------------------------------------------------------------

function TR:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.failure = not ok and tostring(built) or nil
    if self.root then Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function TR:Open()
  if not self:EnsureBuilt() then return false end
  if not self.shown then
    self.opens = self.opens + 1
    self.shown = true
    self.selected, self.boughtAt = nil, nil
    self.collapsed = {}
    self.list:Reset()
    self.list.scroller:Stop()
    Client.ShowObject(self.root)
    Client.RaiseMobileJournal(self.root)
  end
  TR.Conceal(true)
  if self.portrait and not (type(SetPortraitTexture) == "function" and
      pcall(SetPortraitTexture, self.portrait, "npc")) then
    pcall(self.portrait.SetTexture, self.portrait, "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\interact-trainer")
  end
  local ok, err = pcall(self.Refresh, self)
  if not ok then
    self.errors = (self.errors or 0) + 1
    self.failure = tostring(err)
    return false
  end
  return true
end

function TR:Close()
  if not self.shown then return end
  self.shown = false
  if self.searchBox then Client.ResetMobileJournalSearch(self.searchBox) end
  self.searchText = ""
  Client.HideObject(self.root)
end

function TR:Tick()
  if self.searchBox then
    local text = Client.GetMobileJournalSearchText(self.searchBox)
    if text ~= self.searchText then
      self.searchText = text
      self.list:Reset()
      self.dirty = true
    end
  end
  local now = Client.Now() or 0
  if self.dirty or now - (self.refreshedAt or 0) >= 1 then
    self:Refresh()
  end
end

TR.ticker = CreateFrame("Frame")
TR.ticker:RegisterEvent("TRAINER_SHOW")
TR.ticker:RegisterEvent("TRAINER_UPDATE")
TR.ticker:RegisterEvent("TRAINER_CLOSED")
TR.ticker:RegisterEvent("PLAYER_MONEY")
TR.ticker:SetScript("OnEvent", function(_, name)
  name = name or event
  if name == "TRAINER_CLOSED" then
    TR:Close()
    TR.Conceal(false)
  elseif name == "TRAINER_SHOW" then
    local ok, opened = pcall(TR.Open, TR)
    if not ok or not opened then
      -- The client's own window takes over: the trainer stays open.
      pcall(TR.Close, TR)
      TR.Conceal(false)
      M.Print("trainer: " .. tostring(not ok and opened or TR.failure))
    end
  elseif TR.shown then
    if name == "TRAINER_UPDATE" then TR.boughtAt = nil end
    TR.dirty = true
  end
end)
TR.ticker:SetScript("OnUpdate", function()
  if not TR.shown then return end
  TR.Conceal(true)
  if not pcall(TR.list.Step, TR.list) then TR.errors = (TR.errors or 0) + 1 end
  if TR.bodyPage and not pcall(TR.bodyPage.Step, TR.bodyPage) then TR.errors = (TR.errors or 0) + 1 end
  local now = Client.Now() or 0
  if now - (TR.ticker.last or 0) < REFRESH_INTERVAL then return end
  TR.ticker.last = now
  if not pcall(TR.Tick, TR) then TR.errors = (TR.errors or 0) + 1 end
end)
