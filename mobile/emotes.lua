-- unrealUI :: mobile/emotes.lua
--
-- Mobile client: the client's Emotes panel redrawn in the journal style
-- (user request and mockup, 2026-12-05): header with search and close, a
-- category column, Combat / Social / Actions tabs, a paged emote grid.
--
-- The client keeps opening and closing it: our screen is a child of
-- EmoteMenuFrame above the native widgets, so it follows that frame. Closing
-- runs the client's EmotePanel_Close. Native tree and data (unrealUI diag
-- dump, emulator 2026-12-05): EmoteMenuFrame (FULLSCREEN_DIALOG, level 1)
-- with EmoteMenuFrameTab1-3 / Card<n> / PrevPage / NextPage / Close;
-- QuickEmoteFrame (its own UIParent child) is the favourites bar, replaced
-- here by the Favorites category. Globals: EMOTEPANEL_TABS (key, tokens),
-- EMOTEPANEL_FAVORITES, EMOTEPANEL_GLOW_GROUPS, EMOTE<n>_TOKEN / _CMD1,
-- EmotePanel_GetLabel, EmotePanel_GetIcon, DoEmote.
--
-- "Customize HUD" in the footer works as the Quick Menu's: a tap on an emote
-- puts its button on the HUD or takes it off (quickhud.lua; user request
-- 2026-12-16). Those on the HUD keep their "ON" after Done.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end
local Client = QJ.Client

local EM = {}
M.emotes = EM

local NAME = "UnrealUIMobileEmotes"
local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\"

EM.ART = {
  ring = TEXTURES .. "Mobile\\spellbook-header-emblem",
  icons = TEXTURES .. "Mobile\\mobile-emote-icons",
  pill = TEXTURES .. "Mobile\\quick-drawer-toggle-on",
}

-- Cells of the icon sheet (tools/make_mobile_emote_icons.py), 8 by 2.
EM.ICONS = {
  all = 0, favorites = 1, greetings = 2, positive = 3, social = 4,
  actions = 5, combat = 6, other = 7, emblem = 8,
}

-- Header ring (spellbook.lua SB.EMBLEM) and the glyph inside it.
EM.EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, iconSize = 66 }

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
EM.SPEC = {
  SEARCH_WIDTH = 460, SEARCH_HEIGHT = 56, SEARCH_GAP = 24,
  SIDE_WIDTH = 270, SIDE_GAP = 8, SIDE_ICON = 46, SIDE_ICON_X = 22, SIDE_TEXT_X = 88,
  SIDE_SIZE = 30,
  TAB_HEIGHT = 70, TAB_GAP = 14, TAB_ICON = 42, TAB_ICON_GAP = 14, TAB_SIZE = 31,
  PANEL_GAP = 10, GRID_PAD = 20, FOOTER = 100,
  COLUMNS = 6, ROWS = 3, ICON = 118, ICON_TOP = 14, LABEL_GAP = 18, LABEL_SIZE = 26,
  STAR = 44, PILL_WIDTH = 70, PILL_HEIGHT = 38, PILL_SIZE = 22,
  PAGE_BUTTON = 70, PAGE_LABEL = 170, PAGE_SIZE = 32,
  EDIT_WIDTH = 320, EDIT_HEIGHT = 66, EDIT_SIZE = 28, HINT_SIZE = 23, EMPTY_SIZE = 30,
}

EM.CATEGORIES = { "all", "favorites", "greetings", "positive", "social", "actions", "combat", "other" }
EM.TABS = { "combat", "social", "actions" }

-- Lists of our own; the client has groups for the three tabs only.
EM.LISTS = {
  greetings = { "HELLO", "GREET", "WAVE", "WELCOME", "BYE", "SALUTE", "BOW", "CURTSEY",
    "INTRODUCE", "HAIL" },
  positive = { "CHEER", "APPLAUD", "CONGRATULATE", "THANK", "SMILE", "LAUGH", "GRIN", "HAPPY",
    "VICTORY", "PRAISE", "COMMEND", "AGREE", "NOD", "GOLFCLAP", "HUG", "LOVE" },
}

-- The client makes some labels out of a run-together command; keyed by that
-- label, so a translated one is left alone.
EM.PRETTY = {
  Attacktarget = "Attack Target", Followme = "Follow Me", Healme = "Heal Me",
  Helpme = "Help Me", Openfire = "Open Fire", Golfclap = "Golf Clap",
  Laydown = "Lay Down", Nosepick = "Nose Pick",
}

EM.HELP_TINT = { 0.35, 1, 0.35 }
EM.WHITE = { 1, 1, 1 }
EM.SYNC_INTERVAL = 0.25

EM.built = false
-- Every opening starts here (user request, 2026-12-05).
EM.DEFAULT_CATEGORY = "favorites"

EM.category = EM.DEFAULT_CATEGORY
EM.page = 1
EM.search = ""
EM.editing = false
EM.pinning = false -- "Customize HUD"
EM.errors = 0
EM.sideButtons = {}
EM.tabButtons = {}
EM.cards = {}

-- Helpers -------------------------------------------------------------------------

local function G(name)
  return getglobal(name)
end

local function Read(object, method)
  local fn = object and object[method]
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, object)
  if ok then return value end
  return nil
end

local function Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

local function Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

local function S(value)
  return value * (EM.s or 1)
end

local function At(object, x, y, width, height)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", EM.root, "TOPLEFT", S(x), -S(y))
  if width or height then
    Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
  end
end

local function Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
  end
end

-- One line within `limit` design units; returns the drawn width.
local function Fit(label, text, size, limit, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local width = Client.FitMobileJournalLabel(label, text, S(limit))
  Paint(label, color)
  return width / (EM.s or 1)
end

local function Show(object, shown)
  if not object then return end
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

local function Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

local function Glyph(owner, layer, name)
  local texture = Texture(owner, layer, EM.ART.icons)
  local cell = EM.ICONS[name]
  if texture and cell then
    local row = cell >= 8 and 1 or 0
    local column = cell - row * 8
    pcall(texture.SetTexCoord, texture, column / 8, (column + 1) / 8, row / 2, (row + 1) / 2)
  end
  return texture
end

local function OnTap(button)
  local ok, message = pcall(EM.OnTap, EM, button)
  EM:Guard(ok, message)
end

local function Button(name, parent, action, subject)
  local button = Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
  if button then
    button.uuiAction = action
    button.uuiSubject = subject
  end
  return button
end

local function Faced(name, parent, family, action, subject)
  local button = Button(name, parent, action, subject)
  if button then
    button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = Client.AddMobileJournalLabel(button, "GameFontNormal")
  end
  return button
end

-- The values of a client list in its own order.
local function Ordered(list)
  local keys, out = {}, {}
  if type(list) ~= "table" then return out end
  local key, value
  for key, value in pairs(list) do
    if tonumber(key) then table.insert(keys, key) end
  end
  table.sort(keys, function(a, b) return tonumber(a) < tonumber(b) end)
  local n
  for n = 1, table.getn(keys) do table.insert(out, list[keys[n]]) end
  return out
end

-- Data ----------------------------------------------------------------------------

local function ClientValue(name, token)
  local fn = G(name)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, token)
  if ok and type(value) == "string" and value ~= "" then return value end
  return nil
end

-- The emote's picture; false as a second value while the client has none.
function EM.Icon(token)
  local icon = ClientValue("EmotePanel_GetIcon", token)
  if icon then return icon, true end
  return "Interface\\Icons\\Ability_Warrior_BattleShout", false
end

local function Entry(token, command)
  local label = ClientValue("EmotePanel_GetLabel", token)
  if not label then
    label = string.upper(string.sub(token, 1, 1)) .. string.lower(string.sub(token, 2))
  end
  label = EM.PRETTY[label] or label
  return {
    token = token, label = label,
    icon = EM.Icon(token),
    find = string.lower(label .. " " .. (command or "") .. " " .. token),
  }
end

-- Every emote with a command, then each category's list of them.
function EM:Load()
  local known, rest = {}, {}
  local n
  for n = 1, 400 do
    local token, command = G("EMOTE" .. n .. "_TOKEN"), G("EMOTE" .. n .. "_CMD1")
    if type(token) == "string" and type(command) == "string" and token ~= "UNUSED"
        and not known[token] then
      known[token] = Entry(token, command)
    end
  end

  local lists = { all = {}, other = {} }
  local grouped, listed = {}, {}
  local function Add(category, tokens)
    local out, i = {}, nil
    for i = 1, table.getn(tokens) do
      local token = tokens[i]
      if type(token) == "string" then
        if not known[token] then known[token] = Entry(token) end
        table.insert(out, known[token])
        grouped[token] = true
      end
    end
    lists[category] = out
  end

  local tabs = Ordered(G("EMOTEPANEL_TABS"))
  for n = 1, table.getn(tabs) do
    local tab = tabs[n]
    if type(tab) == "table" and type(tab.key) == "string" then
      Add(string.lower(tab.key), Ordered(tab.tokens))
    end
  end
  for n = 1, table.getn(EM.TABS) do
    local list = lists[EM.TABS[n]] or {}
    lists[EM.TABS[n]] = list
    local i
    for i = 1, table.getn(list) do
      if not listed[list[i].token] then
        listed[list[i].token] = true
        table.insert(lists.all, list[i])
      end
    end
  end
  local name, tokens
  for name, tokens in pairs(EM.LISTS) do
    local present, i = {}, nil
    for i = 1, table.getn(tokens) do
      if known[tokens[i]] then table.insert(present, tokens[i]) end
    end
    Add(name, present)
  end

  local token, entry
  for token, entry in pairs(known) do
    if not listed[token] then table.insert(rest, entry) end
  end
  table.sort(rest, function(a, b) return a.label < b.label end)
  for n = 1, table.getn(rest) do
    table.insert(lists.all, rest[n])
    if not grouped[rest[n].token] then table.insert(lists.other, rest[n]) end
  end
  self.known, self.lists = known, lists
end

-- The player's favourite tokens, saved; first taken from the client's bar.
function EM:Favorites()
  local U = UnrealUI
  local config
  if U and U.db and type(U.ModuleConfig) == "function" then
    local ok, value = pcall(U.ModuleConfig, "mobileemotes")
    if ok and type(value) == "table" then config = value end
  end
  if config and type(config.favorites) == "table" then return config.favorites end
  if not config and self.favorites then return self.favorites end
  local native = G("EMOTEPANEL_FAVORITES")
  local list = Ordered(native)
  if config and type(native) == "table" then config.favorites = list end
  self.favorites = list
  return list
end

function EM:FavoriteIndex(token)
  local list = self:Favorites()
  local n
  for n = 1, table.getn(list) do
    if list[n] == token then return n end
  end
  return nil
end

function EM:ToggleFavorite(token)
  local list = self:Favorites()
  local index = self:FavoriteIndex(token)
  if index then table.remove(list, index) else table.insert(list, token) end
end

-- What the grid lists: a search looks through every emote.
function EM:Items()
  if not self.lists then return {} end
  local out, n = {}, nil
  if self.search ~= "" then
    local needle = string.lower(self.search)
    local all = self.lists.all
    for n = 1, table.getn(all) do
      if string.find(all[n].find, needle, 1, true) then table.insert(out, all[n]) end
    end
    return out
  end
  if self.category == "favorites" and not self.editing then
    local list = self:Favorites()
    for n = 1, table.getn(list) do
      if self.known[list[n]] then table.insert(out, self.known[list[n]]) end
    end
    return out
  end
  -- Editing from Favorites offers every emote.
  if self.category == "favorites" then return self.lists.all end
  return self.lists[self.category] or out
end

-- The HUD buttons (quickhud.lua); nil where the Quick Menu's HUD is not loaded.
local function Hud()
  local qa = M.quickActions
  local hud = qa and qa.hud
  return hud and hud.ToggleEmote and hud or nil
end

-- Building ------------------------------------------------------------------------

function EM:Build()
  if self.built or self.failed then return self.built end
  local native, book = G("EmoteMenuFrame"), M.spellbook
  if not native or not book then return false end
  local ok, message = pcall(self.BuildScreen, self, native)
  if not ok or not self.root then
    self.failed = true
    self.lastError = tostring(message)
    if self.root then Client.HideObject(self.root) end
    return false
  end
  self.built = true
  if Read(native, "IsShown") then self:OnShow() end
  return true
end

function EM:BuildScreen(native)
  local root = CreateFrame("Frame", NAME, native)
  local art = Client.AddMobileJournalArt
  pcall(root.SetAllPoints, root, UIParent)
  pcall(root.SetFrameStrata, root, "FULLSCREEN_DIALOG")
  pcall(root.SetFrameLevel, root, (Read(native, "GetFrameLevel") or 1) + 20)
  pcall(root.EnableMouse, root, true)

  self.fill = art(root, "BACKGROUND", "List_Tile")
  self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
  self.header = art(root, "ARTWORK", "Header_Background")
  local e = EM.EMBLEM
  self.ring = Texture(root, "OVERLAY", EM.ART.ring)
  if self.ring then
    pcall(self.ring.SetTexCoord, self.ring, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local holder = Client.CreateMobileJournalPanel(NAME .. "Emblem", root, 2)
  self.emblem = holder and Glyph(holder, "OVERLAY", "emblem")
  self.title = Client.AddMobileJournalLabel(root, "GameFontNormalLarge")
  self.root = root

  self.close = Button("Close", root, "close")
  if self.close then
    self.close.art = art(self.close, "ARTWORK", "Close")
    if self.close.art then pcall(self.close.art.SetAllPoints, self.close.art, self.close) end
  end

  self.searchHolder = Client.CreateMobileJournalPanel(NAME .. "SearchField", root, 1)
  self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
  self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
  self.searchHint = Client.AddMobileJournalLabel(self.searchHolder, "GameFontHighlight")
  self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, NAME .. "SearchBox")

  local n
  for n = 1, table.getn(EM.CATEGORIES) do
    local key = EM.CATEGORIES[n]
    local button = Faced("Category" .. n, root, "Row_Normal", "category", key)
    button.icon = Glyph(button, "ARTWORK", key)
    self.sideButtons[n] = button
  end
  for n = 1, table.getn(EM.TABS) do
    local key = EM.TABS[n]
    local button = Faced("Tab" .. n, root, "Tab_Normal", "category", key)
    button.icon = Glyph(button, "ARTWORK", key)
    self.tabButtons[n] = button
  end

  self.panel = Client.CreateMobileJournalPanel(NAME .. "Panel", root, 1)
  self.panelFrame = Client.BuildMobileJournalFrame(self.panel, "BORDER", "Content_Tile")

  for n = 1, EM.SPEC.COLUMNS * EM.SPEC.ROWS do
    local card = Button("Card" .. n, self.panel, "emote")
    card.framed = M.spellbook:FramedIcon(card)
    card.label = Client.AddMobileJournalLabel(card, "GameFontNormal")
    local mark = Client.CreateMobileJournalPanel(NAME .. "Mark" .. n, card, 3)
    card.star = mark and Glyph(mark, "OVERLAY", "favorites")
    card.mark = mark
    -- "ON": on the HUD, the Quick Menu's pill.
    card.pill = mark and Texture(mark, "ARTWORK", EM.ART.pill)
    card.pillText = mark and Client.AddMobileJournalLabel(mark, "GameFontNormal")
    if card.pillText then Client.ClearMobileJournalLabelShadow(card.pillText) end
    self.cards[n] = card
  end

  self.empty = Client.AddMobileJournalLabel(self.panel, "GameFontHighlight")
  self.prev = Faced("Prev", self.panel, "Button_Dark", "prev")
  self.next = Faced("Next", self.panel, "Button_Dark", "next")
  self.pageText = Client.AddMobileJournalLabel(self.panel, "GameFontHighlight")
  self.edit = Faced("Edit", self.panel, "Button_Dark", "edit")
  self.pin = Faced("Pin", self.panel, "Button_Dark", "pin")
  -- Gold while on: a label of its own, without the shadow.
  local toggles, i = { self.edit, self.pin }, nil
  for i = 1, 2 do
    toggles[i].goldLabel = Client.AddMobileJournalLabel(toggles[i], "GameFontNormal")
    Client.ClearMobileJournalLabelShadow(toggles[i].goldLabel)
  end
  self.hint = Client.AddMobileJournalLabel(self.panel, "GameFontHighlight")

  pcall(root.SetScript, root, "OnShow", function() EM:Guard(pcall(EM.OnShow, EM)) end)
  pcall(root.SetScript, root, "OnHide", function() EM:Guard(pcall(EM.OnHide, EM)) end)
  pcall(root.SetScript, root, "OnUpdate", function() EM:Guard(pcall(EM.OnUpdate, EM)) end)
end

-- Layout --------------------------------------------------------------------------

function EM:Layout()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then return end
  self.s, self.W, self.H = s, W, H
  local J, spec, root = Client.MOBILE_JOURNAL, EM.SPEC, self.root
  local unit = S(J.FRAME_UNIT)

  Client.PlaceMapDrawerObject(self.fill, "TOPLEFT", root, "TOPLEFT", 0, 0)
  Client.PlaceMapDrawerObject(self.fill, "BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0, true)
  Client.LayMobileJournalFrame(self.outer, root, unit)
  At(self.header, 0, 0, W, J.HEADER_HEIGHT)
  local e = EM.EMBLEM
  At(self.ring, J.EMBLEM_X, J.EMBLEM_Y, e.box[1], e.box[2])
  At(self.emblem, J.EMBLEM_X + e.centre[1] - e.iconSize / 2,
    J.EMBLEM_Y + e.centre[2] - e.iconSize / 2, e.iconSize, e.iconSize)
  Pin(self.title, "LEFT", root, "TOPLEFT", J.TITLE_X, -J.HEADER_HEIGHT / 2)
  Client.SizeMobileJournalLabel(self.title, S(J.TITLE_SIZE))
  Client.FitMobileJournalLabel(self.title, M.L("MOBILE_EMOTES_TITLE"), S(640))
  Paint(self.title, Color("heading"))
  local closeX = W - J.CLOSE_RIGHT - J.CLOSE_WIDTH
  At(self.close, closeX, J.CLOSE_TOP, J.CLOSE_WIDTH, J.CLOSE_HEIGHT)

  -- Search field left of the close button.
  local field = spec.SEARCH_HEIGHT
  At(self.searchHolder, closeX - spec.SEARCH_GAP - spec.SEARCH_WIDTH, (J.HEADER_HEIGHT - field) / 2,
    spec.SEARCH_WIDTH, field)
  Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, S(field))
  Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", J.FIELD_GLASS_X, 0)
  Client.SetObjectSize(self.searchGlass, S(J.FIELD_GLASS), S(J.FIELD_GLASS))
  Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", J.FIELD_TEXT_X + 2, 0)
  if self.searchBox then
    local top = Client.GetMobileJournalSearchTop(field, J.SEARCH_TEXT_SIZE)
    Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", J.FIELD_TEXT_X, 0)
    Client.SetObjectSize(self.searchBox, S(spec.SEARCH_WIDTH - J.FIELD_TEXT_X - 16), S(field - top))
    Client.SizeMobileJournalSearchBox(self.searchBox, S(J.SEARCH_TEXT_SIZE))
  end

  -- Category column.
  local top, bottom = J.PANEL_TOP, H - J.PANEL_BOTTOM
  local count = table.getn(self.sideButtons)
  local height = (bottom - top - spec.SIDE_GAP * (count - 1)) / count
  local n
  for n = 1, count do
    local button = self.sideButtons[n]
    At(button, J.MARGIN, top + (n - 1) * (height + spec.SIDE_GAP), spec.SIDE_WIDTH, height)
    Client.PlaceMobileJournalSlices(button.slices, button, S(height))
    Pin(button.icon, "LEFT", button, "LEFT", spec.SIDE_ICON_X, 0)
    Client.SetObjectSize(button.icon, S(spec.SIDE_ICON), S(spec.SIDE_ICON))
    Pin(button.label, "LEFT", button, "LEFT", spec.SIDE_TEXT_X, 0)
  end

  -- Tabs over the grid's panel.
  local left = J.MARGIN + spec.SIDE_WIDTH + spec.PANEL_GAP
  local width = W - J.MARGIN - left
  count = table.getn(self.tabButtons)
  local tab = (width - spec.TAB_GAP * (count - 1)) / count
  self.tabWidth = tab
  for n = 1, count do
    local button = self.tabButtons[n]
    At(button, left + (n - 1) * (tab + spec.TAB_GAP), top, tab, spec.TAB_HEIGHT)
    Client.PlaceMobileJournalSlices(button.slices, button, S(spec.TAB_HEIGHT))
  end

  local panelTop = top + spec.TAB_HEIGHT + spec.PANEL_GAP
  local panelHeight = bottom - panelTop
  At(self.panel, left, panelTop, width, panelHeight)
  Client.LayMobileJournalFrame(self.panelFrame, self.panel, unit)

  local cellWidth = (width - spec.GRID_PAD * 2) / spec.COLUMNS
  local cellHeight = (panelHeight - spec.GRID_PAD - spec.FOOTER) / spec.ROWS
  self.cellWidth = cellWidth
  for n = 1, table.getn(self.cards) do
    local card = self.cards[n]
    local row = math.floor((n - 1) / spec.COLUMNS)
    local column = n - 1 - row * spec.COLUMNS
    Pin(card, "TOPLEFT", self.panel, "TOPLEFT", spec.GRID_PAD + column * cellWidth,
      -(spec.GRID_PAD + row * cellHeight))
    Client.SetObjectSize(card, S(cellWidth - 8), S(cellHeight - 6))
    local x = (cellWidth - 8 - spec.ICON) / 2
    M.spellbook:PlaceFramedIcon(card.framed, card, x, spec.ICON_TOP, spec.ICON, self.s)
    Pin(card.label, "TOP", card, "TOP", 0, -(spec.ICON_TOP + spec.ICON + spec.LABEL_GAP))
    Pin(card.star, "CENTER", card, "TOPLEFT", x + 6, -(spec.ICON_TOP + 8))
    Client.SetObjectSize(card.star, S(spec.STAR), S(spec.STAR))
    Pin(card.pill, "CENTER", card, "TOPLEFT", x + spec.ICON - 14, -(spec.ICON_TOP + 8))
    Client.SetObjectSize(card.pill, S(spec.PILL_WIDTH), S(spec.PILL_HEIGHT))
    Pin(card.pillText, "CENTER", card.pill, "CENTER", 0, 0)
  end

  Pin(self.empty, "CENTER", self.panel, "CENTER", 0, 20)

  -- Footer: favourites editing left, pages centred, the HUD right.
  local middle = spec.FOOTER / 2
  local arrow = spec.PAGE_BUTTON
  local reach = spec.PAGE_LABEL / 2 + arrow / 2
  Pin(self.pageText, "CENTER", self.panel, "BOTTOM", 0, middle)
  local pages = { self.prev, self.next }
  for n = 1, 2 do
    local button = pages[n]
    Pin(button, "CENTER", self.panel, "BOTTOM", n == 1 and -reach or reach, middle)
    Client.SetObjectSize(button, S(arrow), S(arrow))
    Client.PlaceMobileJournalSlices(button.slices, button, S(arrow))
    Pin(button.label, "CENTER", button, "CENTER", 0, 0)
  end
  Pin(self.edit, "LEFT", self.panel, "BOTTOMLEFT", spec.GRID_PAD, middle)
  Pin(self.pin, "RIGHT", self.panel, "BOTTOMRIGHT", -spec.GRID_PAD, middle)
  local toggles = { self.edit, self.pin }
  for n = 1, 2 do
    local button = toggles[n]
    Client.SetObjectSize(button, S(spec.EDIT_WIDTH), S(spec.EDIT_HEIGHT))
    Client.PlaceMobileJournalSlices(button.slices, button, S(spec.EDIT_HEIGHT))
    Pin(button.label, "CENTER", button, "CENTER", 0, 0)
    Pin(button.goldLabel, "CENTER", button, "CENTER", 0, 0)
  end
end

-- Drawing -------------------------------------------------------------------------

local function SetFamily(button, family, height)
  if Client.SetMobileJournalSlicesFamily(button.slices, family) then
    Client.PlaceMobileJournalSlices(button.slices, button, S(height))
  end
end

function EM:DrawNavigation()
  local spec = EM.SPEC
  local searching = self.search ~= ""
  local n
  for n = 1, table.getn(self.sideButtons) do
    local button = self.sideButtons[n]
    local selected = not searching and button.uuiSubject == self.category
    SetFamily(button, selected and "Row_Selected" or "Row_Normal",
      Read(button, "GetHeight") / (self.s or 1))
    Fit(button.label, M.L("MOBILE_EMOTES_" .. string.upper(button.uuiSubject)), spec.SIDE_SIZE,
      spec.SIDE_WIDTH - spec.SIDE_TEXT_X - 14, Color(selected and "tabSelected" or "cream"))
  end
  for n = 1, table.getn(self.tabButtons) do
    local button = self.tabButtons[n]
    local selected = not searching and button.uuiSubject == self.category
    SetFamily(button, selected and "Tab_Selected" or "Tab_Normal", spec.TAB_HEIGHT)
    local width = Fit(button.label, M.L("MOBILE_EMOTES_" .. string.upper(button.uuiSubject)),
      spec.TAB_SIZE, self.tabWidth - spec.TAB_ICON - spec.TAB_ICON_GAP - 40,
      Color(selected and "tabSelected" or "tab"))
    -- Icon and text centred together.
    local start = (self.tabWidth - spec.TAB_ICON - spec.TAB_ICON_GAP - width) / 2
    Pin(button.icon, "LEFT", button, "LEFT", start, 0)
    Client.SetObjectSize(button.icon, S(spec.TAB_ICON), S(spec.TAB_ICON))
    Pin(button.label, "LEFT", button, "LEFT", start + spec.TAB_ICON + spec.TAB_ICON_GAP, 0)
  end
end

function EM:DrawCard(card, item)
  local framed = card.framed
  card.uuiSubject = item.token
  Client.SetMobileJournalIcon(framed.icon, item.icon)
  local glow = G("EMOTEPANEL_GLOW_GROUPS")
  local tint = (type(glow) == "table" and glow[item.token] == "help") and EM.HELP_TINT or EM.WHITE
  local name, piece
  for name, piece in pairs(framed.pieces) do Paint(piece, tint) end
  Fit(card.label, item.label, EM.SPEC.LABEL_SIZE, self.cellWidth - 12, Color("heading"))
  local star = self.editing and self:FavoriteIndex(item.token) ~= nil
  local hud = Hud()
  local pinned = hud and hud.IsEmoteOn(item.token) or false
  Show(card.star, star)
  Show(card.pill, pinned)
  Show(card.pillText, pinned)
  if pinned then Fit(card.pillText, M.L("ON"), EM.SPEC.PILL_SIZE, EM.SPEC.PILL_WIDTH - 12, Color("dark")) end
  Show(card.mark, star or pinned)
  Client.ShowObject(card)
end

-- A footer toggle: gold with "Done" while on; the other mode's is hidden.
function EM:DrawToggle(button, on, hidden, key)
  local spec = EM.SPEC
  Show(button, not hidden)
  if hidden then return end
  SetFamily(button, on and "Button_Gold" or "Button_Dark", spec.EDIT_HEIGHT)
  Show(button.label, not on)
  Show(button.goldLabel, on)
  Fit(on and button.goldLabel or button.label, M.L(on and "MOBILE_EMOTES_DONE" or key),
    spec.EDIT_SIZE, spec.EDIT_WIDTH - 40, Color(on and "dark" or "cream"))
end

function EM:Draw()
  local spec = EM.SPEC
  local items = self:Items()
  local size = table.getn(self.cards)
  local pages = math.ceil(table.getn(items) / size)
  if pages < 1 then pages = 1 end
  if self.page > pages then self.page = pages end
  if self.page < 1 then self.page = 1 end
  self.pages = pages
  self:DrawNavigation()

  local first = (self.page - 1) * size
  local n
  for n = 1, size do
    local item = items[first + n]
    if item then self:DrawCard(self.cards[n], item) else Client.HideObject(self.cards[n]) end
  end

  local none = table.getn(items) == 0
  Show(self.empty, none)
  if none then
    local key = (self.search == "" and self.category == "favorites")
      and "MOBILE_EMOTES_NO_FAVORITES" or "MOBILE_EMOTES_EMPTY"
    Fit(self.empty, M.L(key), spec.EMPTY_SIZE, 900, Color("muted"))
  end

  Fit(self.pageText, self.page .. " / " .. pages, spec.PAGE_SIZE, spec.PAGE_LABEL - 20, Color("cream"))
  Fit(self.prev.label, "<", spec.PAGE_SIZE + 8, 50, Color(self.page > 1 and "heading" or "muted"))
  Fit(self.next.label, ">", spec.PAGE_SIZE + 8, 50, Color(self.page < pages and "heading" or "muted"))

  self:DrawToggle(self.edit, self.editing, self.pinning, "MOBILE_EMOTES_EDIT")
  self:DrawToggle(self.pin, self.pinning, self.editing or not Hud(), "CUSTOMIZE_HUD")
  Show(self.hint, self.editing or self.pinning)
  if self.editing or self.pinning then
    -- On the side the hidden toggle leaves free.
    local side = self.pinning and "LEFT" or "RIGHT"
    Pin(self.hint, side, self.panel, "BOTTOM" .. side,
      self.pinning and spec.GRID_PAD or -spec.GRID_PAD, spec.FOOTER / 2)
    local panel = self.W - Client.MOBILE_JOURNAL.MARGIN * 2 - spec.SIDE_WIDTH - spec.PANEL_GAP
    Fit(self.hint, M.L(self.pinning and "MOBILE_EMOTES_HUD_HINT" or "MOBILE_EMOTES_EDIT_HINT"),
      spec.HINT_SIZE, panel / 2 - spec.PAGE_LABEL / 2 - spec.PAGE_BUTTON - spec.GRID_PAD * 2,
      Color("muted"))
  end
  Show(self.searchHint, self.search == "")
  if self.search == "" then
    Fit(self.searchHint, M.L("MOBILE_EMOTES_SEARCH_HINT"), Client.MOBILE_JOURNAL.SEARCH_TEXT_SIZE,
      spec.SEARCH_WIDTH - Client.MOBILE_JOURNAL.FIELD_TEXT_X - 20, Color("muted"))
  end
end

-- Native widgets under our screen: nothing of them may show or take a tap.
function EM:HideNative()
  local native = G("EmoteMenuFrame")
  if not native then return end
  local lists = {}
  if type(native.GetChildren) == "function" then table.insert(lists, { native:GetChildren() }) end
  if type(native.GetRegions) == "function" then table.insert(lists, { native:GetRegions() }) end
  local i, n
  for i = 1, table.getn(lists) do
    for n = 1, table.getn(lists[i]) do
      local object = lists[i][n]
      local name = Read(object, "GetName")
      if type(name) == "string" and string.find(name, "^EmoteMenuFrame")
          and Read(object, "IsShown") then
        pcall(object.Hide, object)
      end
    end
  end
  local quick = G("QuickEmoteFrame")
  if quick and Read(quick, "IsShown") then pcall(quick.Hide, quick) end
end

-- Actions -------------------------------------------------------------------------

function EM:ResetSearch()
  if self.searchBox then Client.ResetMobileJournalSearch(self.searchBox) end
  self.search = ""
end

function EM:OnTap(button)
  local action, subject = button.uuiAction, button.uuiSubject
  if action == "close" then
    self:Close()
    return
  end
  if action == "category" then
    self:ResetSearch()
    self.category, self.page = subject, 1
  elseif action == "prev" then
    self.page = self.page - 1
  elseif action == "next" then
    self.page = self.page + 1
  elseif action == "edit" then
    self.editing = not self.editing
    if self.category == "favorites" then self.page = 1 end
  elseif action == "pin" then
    self.pinning = not self.pinning
  elseif action == "emote" and subject then
    if self.pinning then
      local hud = Hud()
      if hud then hud.ToggleEmote(subject) end
    elseif self.editing then
      self:ToggleFavorite(subject)
    else
      self:Close()
      if type(DoEmote) == "function" then pcall(DoEmote, subject) end
      return
    end
  end
  self:Draw()
end

-- The client's own close, then a plain hide if the panel is still up.
function EM:Close()
  self:ResetSearch()
  local close = G("EmotePanel_Close")
  if type(close) == "function" then pcall(close) end
  local native = G("EmoteMenuFrame")
  if native and Read(native, "IsShown") then pcall(native.Hide, native) end
end

function EM:OnShow()
  self.editing = false
  self.pinning = false
  self.category = EM.DEFAULT_CATEGORY
  self.page = 1
  self:ResetSearch()
  self:Load()
  self:Layout()
  self:HideNative()
  self.syncedAt = Client.Now() or 0
  self:Draw()
end

function EM:OnHide()
  self.editing = false
  self.pinning = false
  self:ResetSearch()
end

function EM:OnUpdate()
  if not self.lists then self:OnShow() end
  if self.searchBox then
    local text = Client.GetMobileJournalSearchText(self.searchBox)
    if text ~= self.search then
      self.search, self.page = text, 1
      self:Draw()
    end
  end
  local now = Client.Now() or 0
  if now - (self.syncedAt or 0) < EM.SYNC_INTERVAL then return end
  self.syncedAt = now
  self:HideNative()
end

function EM:Guard(ok, message)
  if ok then return end
  self.errors = self.errors + 1
  self.lastError = tostring(message)
  if type(UnrealUIDiagDB) == "table" then UnrealUIDiagDB.mobileEmotes = self:GetReport() end
end

function EM:GetReport()
  return {
    built = self.built and true or false, failed = self.failed and true or false,
    errors = self.errors, lastError = self.lastError,
    emotes = self.lists and table.getn(self.lists.all) or 0,
  }
end

-- EmoteMenuFrame is waited for, never given up on.
EM.loader = CreateFrame("Frame")
EM.loader:RegisterEvent("PLAYER_ENTERING_WORLD")
EM.loader:SetScript("OnEvent", function()
  EM.ready = true
end)
EM.loader:SetScript("OnUpdate", function()
  if not EM.ready then return end
  local now = Client.Now() or 0
  if now - (EM.triedAt or 0) < 1 then return end
  EM.triedAt = now
  if EM:Build() or EM.failed then
    EM.loader:SetScript("OnUpdate", nil)
    EM.loader:UnregisterAllEvents()
    if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
    UnrealUIDiagDB.mobileEmotes = EM:GetReport()
  end
end)
