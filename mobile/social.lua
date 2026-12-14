-- unrealUI :: mobile/social.lua
--
-- Mobile client: a fullscreen Social window in the quest journal's frame, as
-- the Character window (mobile/character.lua), opened by the micro bar's
-- Social button (quickmicrobar.lua) and by ToggleFriendsFrame.
--
--   Header: portrait in the journal's emblem ring, title, the tab's count
--           ("3 of 12 online"), Close at the right.
--   Left:   tabs Friends, Ignored, Who, Guild (in a guild), Raid (in a raid).
--   Content: one framed list with column titles, clipped rows scrolled by
--           finger with a glide (mobile/scroll.lua), the journal's
--           MinimalScrollBar. A tap selects a row; the action row under the
--           list acts on it. A tap on a column title sorts the list by it, a
--           second tap reverses; the choice is kept per tab for the session.
--
-- Raid stays the client's own page: its tab opens FriendsFrame there. Any
-- other time the client shows FriendsFrame (a /who answer, a key binding) it
-- is hidden and this window opens on the matching tab instead.
--
-- Typed names (Add Friend, Ignore Player, Who search) go through the client's
-- StaticPopup edit box, lifted above this FULLSCREEN_DIALOG window while
-- shown: an addon EditBox gets no on-screen keyboard on the emulator
-- (mobile.editbox_onscreen_keyboard, INCONCLUSIVE). That the phone keyboard
-- opens for the popup's own edit box is not verified.
--
-- Client calls, DOCUMENTED_NOT_RUNTIME_VERIFIED on mobile (documentation.json
-- Friend / Ignore / Who / Guild): GetNumFriends, GetFriendInfo, ShowFriends,
-- AddFriend, RemoveFriend, GetNumIgnores, GetIgnoreName (documented 0-based:
-- 0..n is read and names are de-duplicated), AddIgnore, DelIgnore, SetWhoToUI,
-- SendWho, GetNumWhoResults, GetWhoInfo, GuildRoster, GetNumGuildMembers,
-- GetGuildRosterInfo, GetGuildRosterMOTD, Get/SetGuildRosterShowOffline,
-- InviteByName. Return orders are Vanilla's. ChatFrame_SendTell is the
-- desktop party whisper's call (modules/unitframes.lua).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end

local SO = {
  Client = QJ.Client,
  NAME = "UnrealUIMobileSocial",
  WHITE = "Interface\\Buttons\\WHITE8X8",
  MOBILE = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
  REFRESH_INTERVAL = 0.25,
  CLOSED_INTERVAL = 0.25,
  GUILD_REQUEST_GAP = 15,
  built = false,
  buildFailed = false,
  shown = false,
  tab = "friends",
  dirty = false,
  opens = 0,
  errors = 0,
  selected = {},
  sort = {}, -- per tab: { column, descending }; none: the client's own order
}
M.social = SO

SO.ART = {
  emblem = SO.MOBILE .. "spellbook-header-emblem",
  diamond = SO.MOBILE .. "quick-drawer-diamond",
  divider = SO.MOBILE .. "quick-drawer-divider",
  dot = SO.MOBILE .. "CameraTouch_Dot",
}

-- Header emblem (mobile/character.lua CH.EMBLEM).
SO.EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, portrait = 92 }

-- Design units (Client.MOBILE_JOURNAL: 941-high screen); header and tabs are
-- the Character window's.
SO.SPEC = {
  NAME_X = 160, NAME_Y = 32, NAME_SIZE = 42,
  SUB_Y = 72, SUB_SIZE = 28, DIAMOND = 26, DIAMOND_GAP = 8,
  TAB_X = 30, TAB_WIDTH = 262, TAB_TOP = 134, TAB_HEIGHT = 72, TAB_GAP = 20,
  TAB_TEXT_X = 30, TAB_SIZE = 31,
  CONTENT_GAP = 18,
  PANEL_X = 22, PANEL_TOP = 22,
  PAD_X = 26, PAD_TOP = 18, PAD_BOTTOM = 24, SCROLL_GAP = 20, SCROLL_RIGHT = 18,
  HEAD = 46, HEAD_SIZE = 24, RULE = 20, RULE_GAP = 8,
  NOTE = 48, NOTE_SIZE = 25,
  SORT_WIDTH = 22, SORT_HEIGHT = 14, SORT_GAP = 8,
  ROW = 62, GAP = 6, ROW_SIZE = 28, DOT = 20, DOT_X = 18, TEXT_X = 54, COLUMN_PAD = 16,
  BUTTON_HEIGHT = 80, BUTTON_GAP = 18, BUTTON_MAX = 340, BUTTON_SIZE = 30, BAR_BOTTOM = 22,
  EMPTY_SIZE = 30,
}

SO.COLOR = {
  gold = { 0.98, 0.78, 0.36 },
  name = { 0.96, 0.94, 0.88 },
  label = { 0.95, 0.80, 0.50 },
  offline = { 0.55, 0.53, 0.50 },
  online = { 0.40, 0.95, 0.35 },
  away = { 1, 0.78, 0.25 },
  stripe = { 1, 1, 1, 0.045 },
  selected = { 1, 0.82, 0.40, 0.16 },
}

-- Tabs: key, columns (title key, start as a share of the text width), the
-- empty-list text, the action row. `native` opens the client's page.
SO.TABS = {
  { key = "friends",
    columns = { { "NAME", 0 }, { "LEVEL_CLASS", 0.34 }, { "ZONE", 0.64 } },
    actions = { "ADD_FRIEND", "WHISPER", "INVITE", "REMOVE" } },
  { key = "ignore", columns = { { "NAME", 0 } }, actions = { "IGNORE_ADD", "UNIGNORE" } },
  { key = "who",
    columns = { { "NAME", 0 }, { "LEVEL_CLASS", 0.25 }, { "GUILD", 0.50 }, { "ZONE", 0.73 } },
    actions = { "REFRESH", "SEARCH", "WHISPER", "INVITE", "ADD_FRIEND" } },
  { key = "guild", needsGuild = true,
    columns = { { "NAME", 0 }, { "LEVEL_CLASS", 0.25 }, { "RANK", 0.50 }, { "ZONE", 0.73 } },
    actions = { "WHISPER", "INVITE", "OFFLINE" } },
  { key = "raid", needsRaid = true, native = 4 },
}
-- FriendsFrame.selectedTab -> this window's tab.
SO.NATIVE_TAB = { [1] = "friends", [2] = "who", [3] = "guild" }
-- Actions that need a selected row, and those that also need it online.
SO.NEEDS_ROW = { WHISPER = true, INVITE = true, REMOVE = true, UNIGNORE = true }
SO.NEEDS_ONLINE = { WHISPER = true, INVITE = true }
SO.MAX_BUTTONS = 5

SO.POPUP = {
  addFriend = "UNREALUI_MOBILE_SOCIAL_ADD_FRIEND",
  ignore = "UNREALUI_MOBILE_SOCIAL_IGNORE",
  who = "UNREALUI_MOBILE_SOCIAL_WHO",
  remove = "UNREALUI_MOBILE_SOCIAL_REMOVE",
}

-- Helpers -------------------------------------------------------------------------

function SO.L(key, a, b)
  local text = M.L("MOBILE_SOCIAL_" .. key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a, b)
    if ok then text = value end
  end
  return text
end

-- Omitted arguments stay omitted: a trailing nil is not the same call here
-- (api.client_globals_explicit_trailing_nil: GetFriendInfo(1, nil) reads
-- "Unknown", GetFriendInfo(1) the friend's name; emulator 2026-12-08).
function SO.Call(name, a, b)
  local fn = getglobal(name)
  if type(fn) ~= "function" then return false end
  if a == nil then return pcall(fn) end
  if b == nil then return pcall(fn, a) end
  return pcall(fn, a, b)
end

-- 1, true: set; nil, 0, false: not (the client mixes 1/nil and 1/0).
function SO.Flag(value)
  return value ~= nil and value ~= 0 and value ~= false
end

function SO.Text(value)
  return type(value) == "string" and value ~= "" and value or nil
end

function SO.S(value)
  return value * (SO.s or 1)
end

function SO.At(object, x, y, width, height, owner)
  if not object then return end
  SO.Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or SO.root, "TOPLEFT", SO.S(x), -SO.S(y))
  if width or height then
    SO.Client.SetObjectSize(object, width and SO.S(width) or nil, height and SO.S(height) or nil)
  end
end

function SO.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    SO.Client.PlaceMapDrawerObject(object, point, relative, relativePoint, SO.S(x or 0), SO.S(y or 0))
  end
end

function SO.Cover(object, target)
  if not object or not target then return end
  SO.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
  SO.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
end

function SO.Label(owner, template)
  return SO.Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

function SO.Fit(label, text, size, limit, color)
  if not label then return 0 end
  SO.Client.SizeMobileJournalLabel(label, SO.S(size))
  local width = SO.Client.FitMobileJournalLabel(label, text, SO.S(math.max(limit, 10)))
  if color then SO.Client.SetMapDrawerColor(label, color) end
  return width / (SO.s or 1)
end

function SO.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function SO.Show(object, shown)
  if shown then SO.Client.ShowObject(object) else SO.Client.HideObject(object) end
end

function SO.Button(name, parent)
  return SO.Client.CreateMapDrawerButton(SO.NAME .. name, parent, nil, function(button)
    SO:OnTap(button)
  end)
end

function SO.Visible(object)
  if type(object) == "string" then object = getglobal(object) end
  if not object or type(object.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(object.IsVisible, object)
  return ok and visible and true or false
end

function SO.TabInfo(key)
  local n
  for n = 1, table.getn(SO.TABS) do
    if SO.TABS[n].key == key then return SO.TABS[n] end
  end
  return SO.TABS[1]
end

-- Class colour from the localized class name: the class token is the name
-- upper-cased without spaces for enUS; other locales stay uncoloured unless
-- the client has LOCALIZED_CLASS_NAMES_MALE.
function SO.ClassColor(class)
  local colors = getglobal("RAID_CLASS_COLORS")
  if type(colors) ~= "table" or not SO.Text(class) then return nil end
  local token = string.upper(string.gsub(class, " ", ""))
  local names = getglobal("LOCALIZED_CLASS_NAMES_MALE")
  if not colors[token] and type(names) == "table" then
    local key, value
    for key, value in pairs(names) do
      if value == class then token = key end
    end
  end
  local color = colors[token]
  if type(color) ~= "table" then return nil end
  return { color.r or 1, color.g or 1, color.b or 1 }
end

function SO.LevelClass(level, class)
  level = tonumber(level) or 0
  if level <= 0 then return SO.Text(class) or "" end
  return SO.L("LEVEL_CLASS", level, SO.Text(class) or "")
end

-- Data ------------------------------------------------------------------------------
--
-- Rows: { name, online, status (dot colour, nil: no dot), cells = { { text,
-- colour } ... } in the tab's column order, sort = { value ... } in the same
-- order (nil: nothing to compare, listed last) }.

function SO.SortText(text)
  return SO.Text(text) and string.lower(text) or nil
end

-- "Level / Class" sorts by level, then class; an unknown level counts as 0.
function SO.SortLevel(level, class)
  level = math.max(tonumber(level) or 0, 0)
  local name = SO.SortText(class)
  if level == 0 and not name then return nil end
  return string.format("%03d %s", level, name or "")
end

-- Sorted here rather than by SortWho / SortGuildRoster: one behaviour for
-- every tab, friends and ignores included, and the client's list is untouched.
-- Rows without a value stay last both ways; ties go by name.
function SO.SortRows(rows, sort)
  if not sort then return end
  local column, descending = sort.column, sort.descending
  local n
  for n = 1, table.getn(rows) do rows[n].order = n end
  table.sort(rows, function(a, b)
    local x, y = a.sort[column], b.sort[column]
    if x ~= y then
      if x == nil then return false end
      if y == nil then return true end
      if descending then return y < x end
      return x < y
    end
    local first, second = string.lower(a.name), string.lower(b.name)
    if first ~= second then return first < second end
    return a.order < b.order
  end)
end

function SO.ReadFriends()
  local rows, online = {}, 0
  local ok, count = SO.Call("GetNumFriends")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local okRow, name, level, class, area, connected, status = SO.Call("GetFriendInfo", i)
    name = okRow and SO.Text(name)
    if name then
      local isOnline = SO.Flag(connected)
      if isOnline then online = online + 1 end
      local label = name
      local away = SO.Text(status)
      if isOnline and away then label = label .. " " .. away end
      table.insert(rows, {
        name = name, online = isOnline,
        status = isOnline and (away and SO.COLOR.away or SO.COLOR.online) or SO.COLOR.offline,
        cells = {
          { label, isOnline and SO.COLOR.name or SO.COLOR.offline },
          { isOnline and SO.LevelClass(level, class) or "", SO.ClassColor(class) },
          { isOnline and (SO.Text(area) or "") or SO.L("OFFLINE"), SO.COLOR.offline },
        },
        sort = {
          SO.SortText(name),
          isOnline and SO.SortLevel(level, class) or nil,
          isOnline and SO.SortText(area) or nil,
        },
      })
    end
  end
  return rows, SO.L("ONLINE_COUNT", online, table.getn(rows))
end

function SO.ReadIgnores()
  local rows, seen = {}, {}
  local ok, count = SO.Call("GetNumIgnores")
  count = ok and tonumber(count) or 0
  local i
  for i = 0, count do
    if table.getn(rows) >= count then break end
    local okRow, name = SO.Call("GetIgnoreName", i)
    name = okRow and SO.Text(name)
    if name and not seen[name] then
      seen[name] = true
      table.insert(rows, { name = name, online = true, cells = { { name, SO.COLOR.name } },
        sort = { SO.SortText(name) } })
    end
  end
  return rows, SO.L("IGNORED_COUNT", table.getn(rows))
end

function SO.ReadWho()
  local rows = {}
  local ok, count, total = SO.Call("GetNumWhoResults")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local okRow, name, guild, level, race, class, zone = SO.Call("GetWhoInfo", i)
    name = okRow and SO.Text(name)
    if name then
      table.insert(rows, {
        name = name, online = true, status = SO.COLOR.online,
        cells = {
          { name, SO.COLOR.name },
          { SO.LevelClass(level, class), SO.ClassColor(class) },
          { SO.Text(guild) and ("<" .. guild .. ">") or "", SO.COLOR.label },
          { SO.Text(zone) or "", SO.COLOR.offline },
        },
        sort = { SO.SortText(name), SO.SortLevel(level, class), SO.SortText(guild), SO.SortText(zone) },
      })
    end
  end
  local shown = table.getn(rows)
  total = math.max(tonumber(total) or shown, shown)
  -- As the client's own Who page: the rows sent are named when fewer than found.
  if total > shown then return rows, SO.L("WHO_COUNT_SHOWN", total, shown) end
  return rows, SO.L("WHO_COUNT", total)
end

function SO.ShowOffline()
  local ok, value = SO.Call("GetGuildRosterShowOffline")
  return ok and SO.Flag(value)
end

function SO.ReadGuild()
  local rows, online = {}, 0
  local ok, count = SO.Call("GetNumGuildMembers")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local okRow, name, rank, rankIndex, level, class, zone, _, _, connected, status =
      SO.Call("GetGuildRosterInfo", i)
    name = okRow and SO.Text(name)
    if name then
      local isOnline = SO.Flag(connected)
      if isOnline then online = online + 1 end
      local away = SO.Text(status)
      table.insert(rows, {
        name = name, online = isOnline,
        status = isOnline and (away and SO.COLOR.away or SO.COLOR.online) or SO.COLOR.offline,
        cells = {
          { name, isOnline and SO.COLOR.name or SO.COLOR.offline },
          { SO.LevelClass(level, class), isOnline and SO.ClassColor(class) or SO.COLOR.offline },
          { SO.Text(rank) or "", SO.COLOR.label },
          { isOnline and (SO.Text(zone) or "") or SO.L("OFFLINE"), SO.COLOR.offline },
        },
        -- Rank by its index (0: guild master), not by its title.
        sort = {
          SO.SortText(name),
          SO.SortLevel(level, class),
          tonumber(rankIndex),
          isOnline and SO.SortText(zone) or nil,
        },
      })
    end
  end
  local okAll, all = SO.Call("GetNumGuildMembers", true)
  local total = okAll and tonumber(all) or table.getn(rows)
  local _, guildName = SO.Call("GetGuildInfo", "player")
  local count = SO.L("ONLINE_COUNT", online, math.max(total, table.getn(rows)))
  local _, motd = SO.Call("GetGuildRosterMOTD")
  local note = SO.Text(motd) and SO.L("MOTD", motd) or nil
  return rows, SO.Text(guildName) and (guildName .. "  -  " .. count) or count, note
end

SO.READ = { friends = SO.ReadFriends, ignore = SO.ReadIgnores, who = SO.ReadWho, guild = SO.ReadGuild }

function SO.InGuild()
  local ok, value = SO.Call("IsInGuild")
  return ok and SO.Flag(value)
end

function SO.InRaid()
  local ok, value = SO.Call("GetNumRaidMembers")
  return ok and (tonumber(value) or 0) > 0
end

function SO.TabAvailable(info)
  if info.needsGuild and not SO.InGuild() then return false end
  if info.needsRaid and not SO.InRaid() then return false end
  return true
end

-- Build ------------------------------------------------------------------------------

function SO:FacedButton(name, parent, family, action)
  local button = SO.Button(name, parent)
  if button then
    button.uuiAction = action
    button.slices = self.Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = SO.Label(button, "GameFontNormal")
    if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
  end
  return button
end

function SO:Build()
  local Client = self.Client
  local root = Client.CreateMobileJournal(SO.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddMobileJournalArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  SO.Cover(self.fill, root)
  self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
  self.header = art(root, "ARTWORK", "Header_Background")

  local e = SO.EMBLEM
  self.emblem = SO.Texture(root, "OVERLAY", SO.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local portraitHolder = Client.CreateMobileJournalPanel(SO.NAME .. "Portrait", root, 2)
  self.portrait = SO.Texture(portraitHolder or root, "ARTWORK")
  self.title = SO.Label(root, "GameFontNormalLarge")
  self.diamond = SO.Texture(root, "OVERLAY", SO.ART.diamond)
  self.subtitle = SO.Label(root)
  self.close = SO.Button("Close", root)
  if self.close then
    self.close.uuiAction = "close"
    self.close.art = art(self.close, "ARTWORK", "Close")
    SO.Cover(self.close.art, self.close)
  end

  self.tabs = {}
  local n
  for n = 1, table.getn(SO.TABS) do
    local tab = self:FacedButton("Tab" .. n, root, "Tab_Normal", "tab")
    if tab then
      tab.uuiSubject = SO.TABS[n]
      if tab.label then pcall(tab.label.SetJustifyH, tab.label, "LEFT") end
    end
    self.tabs[n] = tab
  end

  local content = Client.CreateMobileJournalPanel(SO.NAME .. "Content", root, 1)
  if not content then return false end
  self.content = content
  self.contentFrame = Client.BuildMobileJournalFrame(content, "BORDER", "List_Tile")

  local panel = Client.CreateMobileJournalPanel(SO.NAME .. "List", content, 1)
  if not panel then return false end
  self.panel = panel
  self.panelFrame = Client.BuildMobileJournalFrame(panel, "BORDER", "Content_Tile")
  self.list = M.scroll.NewList({
    owner = panel,
    scale = function() return SO.s or 1 end,
    create = function(_, n, body) return SO:Row(n, body) end,
    draw = function(row, item) SO:DrawRow(row, item) end,
    moved = function() SO:DrawBar() end,
  })
  self.heads, self.headButtons = {}, {}
  for n = 1, 4 do
    self.heads[n] = SO.Label(panel)
    self.headButtons[n] = SO.Button("Head" .. n, panel)
    if self.headButtons[n] then
      self.headButtons[n].uuiAction = "sort"
      self.headButtons[n].uuiSubject = n
    end
  end
  self.sortUp = Client.AddMobileJournalArt(panel, "ARTWORK", "Scroll_Up")
  self.sortDown = Client.AddMobileJournalArt(panel, "ARTWORK", "Scroll_Down")
  self.rule = SO.Texture(panel, "ARTWORK", SO.ART.divider)
  self.note = SO.Label(panel)
  self.empty = SO.Label(panel, "GameFontNormal")
  if self.empty then pcall(self.empty.SetJustifyH, self.empty, "CENTER") end
  self.bar = self:BuildScrollbar(panel)

  self.actions = {}
  for n = 1, SO.MAX_BUTTONS do
    self.actions[n] = self:FacedButton("Action" .. n, content, "Button_Dark", "action")
  end
  return true
end

-- The quest journal's MinimalScrollBar (mobile/characterpages.lua).
function SO:BuildScrollbar(owner)
  local art = self.Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  local steps = { "Up", "Down" }
  local n
  for n = 1, 2 do
    local button = SO.Button("Scroll" .. steps[n], owner)
    if button then
      -- The controller never focuses a scrollbar (windowpad.lua).
      button.uuiPadSkip = true
      button.uuiAction = "scroll"
      button.uuiSubject = n == 1 and -1 or 1
      button.art = art(button, "ARTWORK", "Scroll_" .. steps[n])
      SO.Pin(button.art, "CENTER", button, "CENTER", 0, 0)
    end
    bar[string.lower(steps[n])] = button
  end
  return bar
end

function SO:Row(n, body)
  local row = SO.Button("Row" .. n, body)
  if not row then return nil end
  row.uuiAction = "row"
  row.stripe = SO.Texture(row, "BACKGROUND", SO.WHITE)
  self.Client.SetMapDrawerColor(row.stripe, SO.COLOR.stripe)
  SO.Cover(row.stripe, row)
  row.slices = self.Client.BuildMobileJournalSlices(row, "BORDER", "Row_Selected")
  row.dot = SO.Texture(row, "ARTWORK", SO.ART.dot)
  row.cells = {}
  local c
  for c = 1, 4 do row.cells[c] = SO.Label(row) end
  return row
end

-- Layout -----------------------------------------------------------------------------

function SO:Layout()
  local spec, journal = SO.SPEC, self.Client.MOBILE_JOURNAL
  local W, H = self.W, self.H
  local root = self.root
  local unit = SO.S(journal.FRAME_UNIT)
  self.Client.LayMobileJournalFrame(self.outer, root, unit)

  SO.At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = SO.EMBLEM
  SO.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  SO.At(self.portrait, journal.EMBLEM_X + e.centre[1] - e.portrait / 2,
    journal.EMBLEM_Y + e.centre[2] - e.portrait / 2, e.portrait, e.portrait)
  SO.Pin(self.title, "LEFT", root, "TOPLEFT", spec.NAME_X, -spec.NAME_Y)
  SO.At(self.diamond, spec.NAME_X, spec.SUB_Y - spec.DIAMOND / 2, spec.DIAMOND, spec.DIAMOND)
  SO.Pin(self.subtitle, "LEFT", root, "TOPLEFT", spec.NAME_X + spec.DIAMOND + spec.DIAMOND_GAP, -spec.SUB_Y)
  SO.At(self.close, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)

  local contentX = spec.TAB_X + spec.TAB_WIDTH + spec.CONTENT_GAP
  local contentWidth = W - journal.MARGIN - contentX
  local contentHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  self.contentWidth, self.contentHeight = contentWidth, contentHeight
  SO.At(self.content, contentX, journal.PANEL_TOP, contentWidth, contentHeight)
  self.Client.LayMobileJournalFrame(self.contentFrame, self.content, unit)

  self.width = contentWidth - spec.PANEL_X * 2
  self.height = contentHeight - spec.PANEL_TOP - spec.BAR_BOTTOM - spec.BUTTON_HEIGHT - spec.BUTTON_GAP
  SO.At(self.panel, spec.PANEL_X, spec.PANEL_TOP, self.width, self.height, self.content)
  self.Client.LayMobileJournalFrame(self.panelFrame, self.panel, unit)
  self.scrollX = self.width - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
  self.listWidth = self.scrollX - spec.SCROLL_GAP - spec.PAD_X
  self.buttonTop = contentHeight - spec.BAR_BOTTOM - spec.BUTTON_HEIGHT
end

function SO:UpdateScale()
  local s, W, H = self.Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or self.Client.MOBILE_JOURNAL.DESIGN_HEIGHT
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

function SO:DrawHeader(subtitle)
  local spec, color = SO.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  if self.portrait then SO.Call("SetPortraitTexture", self.portrait, "player") end
  SO.Fit(self.title, SO.L("TITLE"), spec.NAME_SIZE, 620, SO.COLOR.gold)
  SO.Fit(self.subtitle, subtitle or "", spec.SUB_SIZE, self.W - spec.NAME_X - 360, color.cream)
end

function SO:DrawTabs()
  local spec, color = SO.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local shownIndex = 0
  local n
  for n = 1, table.getn(self.tabs) do
    local tab, info = self.tabs[n], SO.TABS[n]
    if tab then
      local available = SO.TabAvailable(info)
      if available then
        shownIndex = shownIndex + 1
        SO.At(tab, spec.TAB_X, spec.TAB_TOP + (shownIndex - 1) * (spec.TAB_HEIGHT + spec.TAB_GAP),
          spec.TAB_WIDTH, spec.TAB_HEIGHT)
        local selected = self.tab == info.key
        self.Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
        self.Client.PlaceMobileJournalSlices(tab.slices, tab, SO.S(spec.TAB_HEIGHT))
        SO.Fit(tab.label, SO.L("TAB_" .. string.upper(info.key)), spec.TAB_SIZE,
          spec.TAB_WIDTH - spec.TAB_TEXT_X * 2, selected and color.tabSelected or color.tab)
        SO.Pin(tab.label, "LEFT", tab, "LEFT", spec.TAB_TEXT_X, 2)
      end
      SO.Show(tab, available)
    end
  end
end

-- Column x (design units, from a row's left) of column `c`.
function SO:ColumnX(info, c)
  local spec = SO.SPEC
  local textWidth = self.listWidth - spec.TEXT_X - spec.COLUMN_PAD
  return spec.TEXT_X + info.columns[c][2] * textWidth
end

function SO:ColumnWidth(info, c)
  local spec = SO.SPEC
  local nextX = info.columns[c + 1] and self:ColumnX(info, c + 1) or (self.listWidth - spec.COLUMN_PAD)
  return nextX - self:ColumnX(info, c) - spec.COLUMN_PAD
end

-- Column titles, the sorted one gold with an arrow (up: ascending). Each
-- title's tap area spans its column, from the panel's top down to the rule.
function SO:DrawHeads(info)
  local spec, color = SO.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local panel = self.panel
  local sort = self.sort[info.key]
  SO.Show(self.sortUp, false)
  SO.Show(self.sortDown, false)
  local c
  for c = 1, table.getn(self.heads) do
    local head, button = self.heads[c], self.headButtons[c]
    local column = info.columns[c]
    SO.Show(head, column ~= nil)
    SO.Show(button, column ~= nil)
    if column then
      local sorted = sort and sort.column == c
      local x = spec.PAD_X + self:ColumnX(info, c)
      local limit = self:ColumnWidth(info, c) - (sorted and spec.SORT_WIDTH + spec.SORT_GAP or 0)
      local width = SO.Fit(head, string.upper(SO.L("COL_" .. column[1])), spec.HEAD_SIZE, limit,
        sorted and SO.COLOR.gold or color.muted)
      SO.Pin(head, "LEFT", panel, "TOPLEFT", x, -(spec.PAD_TOP + spec.HEAD / 2))
      if sorted then
        local arrow = sort.descending and self.sortDown or self.sortUp
        SO.At(arrow, x + width + spec.SORT_GAP, spec.PAD_TOP + (spec.HEAD - spec.SORT_HEIGHT) / 2,
          spec.SORT_WIDTH, spec.SORT_HEIGHT, panel)
        SO.Show(arrow, true)
      end
      local left = c == 1 and spec.PAD_X or x - spec.COLUMN_PAD / 2
      local right = info.columns[c + 1]
        and spec.PAD_X + self:ColumnX(info, c + 1) - spec.COLUMN_PAD / 2
        or spec.PAD_X + self.listWidth
      SO.At(button, left, 0, right - left, spec.PAD_TOP + spec.HEAD + spec.RULE / 2, panel)
    end
  end
end

function SO:DrawList(info, rows, note)
  local spec, color = SO.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local panel = self.panel

  self:DrawHeads(info)
  SO.At(self.rule, spec.PAD_X - 10, spec.PAD_TOP + spec.HEAD, self.listWidth + 20, spec.RULE, panel)
  local rowsTop = spec.PAD_TOP + spec.HEAD + spec.RULE + spec.RULE_GAP

  SO.Show(self.note, note ~= nil)
  if note then
    SO.Fit(self.note, note, spec.NOTE_SIZE, self.listWidth - spec.DOT_X * 2, SO.COLOR.label)
    SO.Pin(self.note, "LEFT", panel, "TOPLEFT", spec.PAD_X + spec.DOT_X, -(rowsTop + spec.NOTE / 2))
    rowsTop = rowsTop + spec.NOTE
  end

  local bottom = self.height - spec.PAD_BOTTOM
  local total = table.getn(rows)
  local selected = self.selected[self.tab]
  local items = {}
  local n
  for n = 1, total do
    items[n] = { kind = "row", top = (n - 1) * (spec.ROW + spec.GAP), height = spec.ROW,
      info = info, entry = rows[n], selected = rows[n].name == selected }
  end
  self.list:Lay(spec.PAD_X, rowsTop, self.listWidth, bottom - rowsTop)
  self.list:Set(items, info.key)

  SO.Show(self.empty, total == 0)
  if total == 0 then
    SO.Fit(self.empty, SO.L(string.upper(info.key) .. "_EMPTY"), spec.EMPTY_SIZE, self.listWidth - 40, color.muted)
    SO.Pin(self.empty, "CENTER", panel, "TOPLEFT", spec.PAD_X + self.listWidth / 2, -((rowsTop + bottom) / 2))
  end
  self:DrawBar()
end

-- The scrollbar at the list's pixel offset.
function SO:DrawBar()
  local spec, list = SO.SPEC, self.list
  self:DrawScrollbar(spec.PAD_TOP, self.height - spec.PAD_BOTTOM, list.offset + 1, list.view, list.content)
end

function SO:DrawRow(row, item)
  local spec = SO.SPEC
  local width = self.listWidth
  local info, entry, selected = item.info, item.entry, item.selected
  SO.At(row, 0, item.top, width, spec.ROW, self.list.body)
  row.uuiSubject = entry
  SO.Show(row.stripe, not selected and math.mod(row.uuiIndex, 2) == 1)
  local s = row.slices
  if s then
    self.Client.PlaceMobileJournalSlices(s, row, SO.S(spec.ROW))
    SO.Show(s.L, selected)
    SO.Show(s.M, selected)
    SO.Show(s.R, selected)
  end
  SO.Show(row.dot, entry.status ~= nil)
  if entry.status then
    SO.At(row.dot, spec.DOT_X, (spec.ROW - spec.DOT) / 2, spec.DOT, spec.DOT, row)
    self.Client.SetMapDrawerColor(row.dot, entry.status)
  end
  local c
  for c = 1, table.getn(row.cells) do
    local label = row.cells[c]
    local cell = info.columns[c] and entry.cells[c]
    SO.Show(label, cell ~= nil)
    if cell then
      SO.Fit(label, cell[1] or "", spec.ROW_SIZE, self:ColumnWidth(info, c), cell[2] or SO.COLOR.name)
      SO.Pin(label, "LEFT", row, "LEFT", self:ColumnX(info, c), 0)
    end
  end
end

-- mobile/characterpages.lua DrawScrollbar: steppers at the ends (dimmed when
-- they cannot move), the track between, the thumb only when the list overflows.
function SO:DrawScrollbar(top, bottom, scroll, shownCount, total)
  local J = self.Client.MOBILE_JOURNAL
  local bar, panel = self.bar, self.panel
  local x, width = self.scrollX, J.SCROLL_WIDTH
  local centre = x + width / 2
  local hit, arrowHeight = J.SCROLL_ARROW_HIT, J.SCROLL_ARROW_HEIGHT
  local max = self.list.max + 1
  local arrows = { { bar.up, top, scroll > 1 }, { bar.down, bottom - arrowHeight, scroll < max } }
  local n
  for n = 1, 2 do
    local button = arrows[n][1]
    if button then
      SO.At(button, centre - hit / 2, arrows[n][2] + arrowHeight / 2 - hit / 2, hit, hit, panel)
      self.Client.SetObjectSize(button.art, SO.S(J.SCROLL_ARROW_WIDTH), SO.S(arrowHeight))
      self.Client.SetMapDrawerColor(button.art, { 1, 1, 1, arrows[n][3] and 1 or J.SCROLL_ARROW_DIM })
      self.Client.ShowObject(button)
    end
  end
  local trackTop = top + arrowHeight + J.SCROLL_ARROW_GAP
  local trackBottom = bottom - arrowHeight - J.SCROLL_ARROW_GAP
  local trackLength = trackBottom - trackTop
  local cap = J.SCROLL_CAP
  SO.At(bar.trackTop, x, trackTop, width, cap, panel)
  SO.At(bar.track, x, trackTop + cap, width, trackLength - cap * 2, panel)
  SO.At(bar.trackBottom, x, trackBottom - cap, width, cap, panel)
  local thumb = { bar.thumbTop, bar.thumb, bar.thumbBottom }
  local overflow = max > 1 and total > 0
  for n = 1, 3 do
    if thumb[n] then SO.Show(thumb[n], overflow) end
  end
  if not overflow then return end
  local length = math.min(math.max(trackLength * shownCount / total, J.SCROLL_THUMB_MIN), trackLength)
  local thumbTop = trackTop + (trackLength - length) * (scroll - 1) / (max - 1)
  local bottomCap = J.SCROLL_THUMB_BOTTOM
  SO.At(bar.thumbTop, x, thumbTop, width, J.SCROLL_THUMB_TOP, panel)
  SO.At(bar.thumb, x, thumbTop + J.SCROLL_THUMB_TOP, width,
    length - J.SCROLL_THUMB_TOP - bottomCap + J.SCROLL_THUMB_FADE, panel)
  SO.At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap, panel)
end

function SO:SelectedRow(rows)
  local name = self.selected[self.tab]
  if not name then return nil end
  local n
  for n = 1, table.getn(rows) do
    if rows[n].name == name then return rows[n] end
  end
  self.selected[self.tab] = nil
  return nil
end

function SO.ActionEnabled(action, row)
  if SO.NEEDS_ROW[action] and not row then return false end
  if SO.NEEDS_ONLINE[action] and row and not row.online then return false end
  return true
end

function SO:DrawActions(info, rows)
  local spec, color = SO.SPEC, self.Client.MOBILE_JOURNAL.COLOR
  local list = info.actions or {}
  local count = table.getn(list)
  local row = self:SelectedRow(rows)
  local width = math.min(spec.BUTTON_MAX,
    (self.contentWidth - spec.PANEL_X * 2 - spec.BUTTON_GAP * math.max(count - 1, 0)) / math.max(count, 1))
  local total = count * width + math.max(count - 1, 0) * spec.BUTTON_GAP
  local x = (self.contentWidth - total) / 2
  local n
  for n = 1, SO.MAX_BUTTONS do
    local button = self.actions[n]
    local action = list[n]
    if button then
      SO.Show(button, action ~= nil)
      if action then
        SO.At(button, x + (n - 1) * (width + spec.BUTTON_GAP), self.buttonTop, width, spec.BUTTON_HEIGHT, self.content)
        self.Client.PlaceMobileJournalSlices(button.slices, button, SO.S(spec.BUTTON_HEIGHT))
        local enabled = SO.ActionEnabled(action, row)
        button.uuiSubject = action
        button.uuiEnabled = enabled
        local text = action == "OFFLINE" and SO.L(SO.ShowOffline() and "SHOW_OFFLINE" or "HIDE_OFFLINE")
          or SO.L(action)
        SO.Fit(button.label, text, spec.BUTTON_SIZE, width - 36, enabled and color.tabSelected or color.muted)
        SO.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
        self.Client.SetMapDrawerColor(button.slices.M, { 1, 1, 1, enabled and 1 or 0.55 })
        self.Client.SetMapDrawerColor(button.slices.L, { 1, 1, 1, enabled and 1 or 0.55 })
        self.Client.SetMapDrawerColor(button.slices.R, { 1, 1, 1, enabled and 1 or 0.55 })
      end
    end
  end
end

function SO:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = self.Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  local info = SO.TabInfo(self.tab)
  if not SO.TabAvailable(info) or info.native then
    self.tab = "friends"
    info = SO.TabInfo(self.tab)
  end
  local read = SO.READ[info.key]
  local rows, subtitle, note = {}, nil, nil
  if read then
    local ok, a, b, c = pcall(read)
    if ok then
      rows, subtitle, note = a or {}, b, c
    else
      self.errors = self.errors + 1
    end
  end
  if not pcall(SO.SortRows, rows, self.sort[info.key]) then self.errors = self.errors + 1 end
  self.rowsShown = rows
  self:DrawHeader(subtitle)
  self:DrawTabs()
  self:DrawList(info, rows, note)
  self:DrawActions(info, rows)
end

-- Popups -----------------------------------------------------------------------------

function SO.PopupFrame(which)
  local count = tonumber(getglobal("STATICPOPUP_NUMDIALOGS")) or 4
  local n
  for n = 1, count do
    local frame = getglobal("StaticPopup" .. n)
    local ok, shown = pcall(function() return frame and SO.Visible(frame) and frame.which end)
    if ok and shown == which then return frame, n end
  end
  return nil
end

function SO.PopupText(which)
  local _, n = SO.PopupFrame(which)
  local box = n and getglobal("StaticPopup" .. n .. "EditBox")
  if not box or type(box.GetText) ~= "function" then return nil end
  local ok, text = pcall(box.GetText, box)
  if not ok or type(text) ~= "string" then return nil end
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text
end

function SO.PopupAccept(which)
  local text = SO.PopupText(which)
  if which == SO.POPUP.who then
    SO.Search(text or "")
    return
  end
  if not text or text == "" then return end
  if which == SO.POPUP.addFriend then
    SO.Call("AddFriend", text)
  elseif which == SO.POPUP.ignore then
    SO.Call("AddIgnore", text)
  end
  SO.dirty = true
end

function SO.DefinePopups()
  local dialogs = getglobal("StaticPopupDialogs")
  if type(dialogs) ~= "table" then return false end
  local accept = SO.L("ACCEPT")
  local cancel = SO.L("CANCEL")
  local prompts = {
    { SO.POPUP.addFriend, "ADD_FRIEND_PROMPT" },
    { SO.POPUP.ignore, "IGNORE_PROMPT" },
    { SO.POPUP.who, "WHO_PROMPT" },
  }
  local n
  for n = 1, table.getn(prompts) do
    local which = prompts[n][1]
    dialogs[which] = {
      text = SO.L(prompts[n][2]), button1 = accept, button2 = cancel,
      hasEditBox = 1, maxLetters = 64,
      OnAccept = function() SO.PopupAccept(which) end,
      EditBoxOnEnterPressed = function()
        SO.PopupAccept(which)
        local frame = SO.PopupFrame(which)
        if frame then pcall(frame.Hide, frame) end
      end,
      EditBoxOnEscapePressed = function()
        local frame = SO.PopupFrame(which)
        if frame then pcall(frame.Hide, frame) end
      end,
      timeout = 0, whileDead = 1, hideOnEscape = 1,
    }
  end
  dialogs[SO.POPUP.remove] = {
    text = SO.L("REMOVE_CONFIRM"), button1 = accept, button2 = cancel,
    OnAccept = function()
      if SO.removeName then SO.Call("RemoveFriend", SO.removeName) end
      SO.removeName = nil
      SO.dirty = true
    end,
    OnCancel = function() SO.removeName = nil end,
    timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
  }
  return true
end

-- The popup is shown at its own DIALOG strata, under this window: it is
-- lifted while shown and put back once hidden (SO.ReleasePopup).
function SO:Popup(which, arg)
  if not self.popupsDefined then self.popupsDefined = SO.DefinePopups() end
  if not self.popupsDefined then return end
  SO.Call("StaticPopup_Hide", which)
  SO.Call("StaticPopup_Show", which, arg)
  local frame = SO.PopupFrame(which)
  if not frame then return end
  local previous = self.lifted
  if previous and previous.frame == frame then return end
  if previous then
    pcall(previous.frame.SetFrameStrata, previous.frame, previous.strata)
    self.lifted = nil
  end
  local ok, strata = pcall(frame.GetFrameStrata, frame)
  self.lifted = { frame = frame, strata = ok and strata or "DIALOG" }
  pcall(frame.SetFrameStrata, frame, "TOOLTIP")
  pcall(frame.Raise, frame)
end

function SO:ReleasePopup()
  local lifted = self.lifted
  if not lifted or SO.Visible(lifted.frame) then return end
  pcall(lifted.frame.SetFrameStrata, lifted.frame, lifted.strata)
  self.lifted = nil
end

-- Actions ----------------------------------------------------------------------------

-- /who answers go to the UI list (WHO_LIST_UPDATE), not the chat.
function SO.Search(text)
  SO.query = text or ""
  SO.Call("SetWhoToUI", 1)
  SO.Call("SendWho", SO.query)
  if SO.list then SO.list:Reset("who") end
  SO.selected.who = nil
  SO.dirty = true
end

function SO:Whisper(name)
  self:Close()
  local ok = SO.Call("ChatFrame_SendTell", name)
  if not ok then SO.Call("ChatFrame_OpenChat", "/w " .. name .. " ") end
end

function SO:RunAction(action)
  local row = self:SelectedRow(self.rowsShown or {})
  if not SO.ActionEnabled(action, row) then return end
  local name = row and row.name
  if action == "ADD_FRIEND" then
    if self.tab == "who" and name then
      SO.Call("AddFriend", name)
    else
      self:Popup(SO.POPUP.addFriend)
    end
  elseif action == "IGNORE_ADD" then
    self:Popup(SO.POPUP.ignore)
  elseif action == "REFRESH" then
    SO.Search(SO.query) -- the last search again; none yet: everyone
  elseif action == "SEARCH" then
    self:Popup(SO.POPUP.who)
  elseif action == "WHISPER" then
    self:Whisper(name)
    return
  elseif action == "INVITE" then
    SO.Call("InviteByName", name)
  elseif action == "REMOVE" then
    SO.removeName = name
    self:Popup(SO.POPUP.remove, name)
  elseif action == "UNIGNORE" then
    SO.Call("DelIgnore", name)
    self.selected.ignore = nil
  elseif action == "OFFLINE" then
    SO.Call("SetGuildRosterShowOffline", not SO.ShowOffline())
    self:RequestGuild(true)
  end
  self.dirty = true
end

-- The roster is asked of the server on the Guild tab, at most every
-- GUILD_REQUEST_GAP seconds unless forced.
function SO:RequestGuild(force)
  if not SO.InGuild() then return end
  local now = self.Client.Now() or 0
  if not force and self.guildAskedAt and now - self.guildAskedAt < SO.GUILD_REQUEST_GAP then return end
  self.guildAskedAt = now
  SO.Call("GuildRoster")
end

function SO:SelectTab(info)
  if info.native then
    self:OpenNative(info.native)
    return
  end
  self.tab = info.key
  if info.key == "friends" then SO.Call("ShowFriends") end
  if info.key == "guild" then self:RequestGuild() end
end

function SO:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  local subject = button.uuiSubject
  if action == "close" then
    self:Close()
    return
  elseif action == "tab" and subject then
    self:SelectTab(subject)
    if not self.shown then return end
  elseif action == "row" and subject then
    if self.list:TapBlocked() then return end
    if self.selected[self.tab] == subject.name then
      self.selected[self.tab] = nil
    else
      self.selected[self.tab] = subject.name
    end
  elseif action == "sort" and subject then
    local sort = self.sort[self.tab]
    if sort and sort.column == subject then
      sort.descending = not sort.descending
    else
      self.sort[self.tab] = { column = subject, descending = false }
    end
    self.list:Reset(self.tab) -- a new order is read from its top
  elseif action == "scroll" then
    self.list:Glide((subject or 0) * (SO.SPEC.ROW + SO.SPEC.GAP))
    return
  elseif action == "action" and subject then
    if not button.uuiEnabled then return end
    self:RunAction(subject)
    if not self.shown then return end
  end
  self.dirty = true
  self:Refresh()
end

-- Native window ------------------------------------------------------------------------

-- The client's toggle, before this file wrapped it.
function SO.NativeToggle(tab)
  local toggle = SO.originalToggle or getglobal("ToggleFriendsFrame")
  if type(toggle) == "function" then pcall(toggle, tab) end
end

-- Raid: the client's own page; FriendsFrame is left alone while it shows.
function SO:OpenNative(tab)
  self:Close()
  self.nativeAllowed = true
  SO.NativeToggle(tab)
end

function SO.NativeTab(frame)
  local ok, tab = pcall(function() return frame.selectedTab end)
  return ok and tonumber(tab) or nil
end

-- FriendsFrame shown by the client (a /who answer, a binding): hidden, and
-- this window opens on its tab. Raid and the native page opened on purpose
-- stay. Polled, no hook on the client's frame.
function SO:WatchNative()
  local frame = getglobal("FriendsFrame")
  if not SO.Visible(frame) then
    self.nativeAllowed = false
    return
  end
  if self.nativeAllowed then return end
  local tab = SO.NativeTab(frame)
  if tab == 4 then
    self.nativeAllowed = true
    return
  end
  SO.Call("HideUIPanel", frame)
  if SO.Visible(frame) then pcall(frame.Hide, frame) end
  if not self.shown then self:Open(SO.NATIVE_TAB[tab or 1]) end
end

-- Open and close ---------------------------------------------------------------------

function SO:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.buildError = not ok and tostring(built) or nil
    if self.root then self.Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function SO:Open(tab)
  if not self:EnsureBuilt() then return false end
  self.opens = self.opens + 1
  if tab then self.tab = tab end
  if not self.shown then
    self.shown = true
    self.Client.ShowObject(self.root)
    self.Client.RaiseMobileJournal(self.root)
    self.s = nil
    self.list.scroller:Stop()
  end
  self:SelectTab(SO.TabInfo(self.tab))
  local ok = pcall(self.Refresh, self)
  if not ok then self.errors = self.errors + 1 end
  return true
end

function SO:Close()
  if not self.shown then return end
  self.shown = false
  self.list.scroller:Stop()
  self.Client.HideObject(self.root)
end

-- True when the fullscreen window handled it; false leaves the native one.
function SO.Toggle(tab)
  if SO.shown and (not tab or tab == SO.tab) then
    SO:Close()
    return true
  end
  return SO:Open(tab)
end

-- ToggleFriendsFrame opens this window too; its Raid tab (4) stays native.
function SO.HookToggle()
  local original = getglobal("ToggleFriendsFrame")
  if type(original) ~= "function" or SO.originalToggle then return end
  SO.originalToggle = original
  local wrapped = function(a, b, c)
    local tab = tonumber(a)
    if tab ~= 4 and SO.Toggle(tab and SO.NATIVE_TAB[tab] or nil) then return end
    if tab == 4 then SO.nativeAllowed = true end
    return original(a, b, c)
  end
  if type(setglobal) == "function" then
    setglobal("ToggleFriendsFrame", wrapped)
  elseif _G then
    _G.ToggleFriendsFrame = wrapped
  end
end

SO.ticker = CreateFrame("Frame")
SO.EVENTS = {
  "PLAYER_LOGIN", "FRIENDLIST_UPDATE", "IGNORELIST_UPDATE", "WHO_LIST_UPDATE",
  "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED",
}
do
  local n
  for n = 1, table.getn(SO.EVENTS) do pcall(SO.ticker.RegisterEvent, SO.ticker, SO.EVENTS[n]) end
end
-- Handler arguments differ by client (emberveil-lua-api.md): the event is the
-- second argument or the `event` global.
SO.ticker:SetScript("OnEvent", function(_, name)
  if (name or event) == "PLAYER_LOGIN" then
    pcall(SO.HookToggle)
    return
  end
  SO.dirty = true
end)
SO.ticker:SetScript("OnUpdate", function()
  local now = SO.Client.Now() or 0
  if SO.shown and SO.built and not pcall(SO.list.Step, SO.list) then SO.errors = SO.errors + 1 end
  local gap = SO.shown and SO.REFRESH_INTERVAL or SO.CLOSED_INTERVAL
  if now - (SO.ticker.last or 0) < gap then return end
  SO.ticker.last = now
  if not pcall(SO.WatchNative, SO) then SO.errors = SO.errors + 1 end
  if SO.lifted then pcall(SO.ReleasePopup, SO) end
  if SO.shown and (SO.dirty or now - (SO.refreshedAt or 0) >= 1) then
    if not pcall(SO.Refresh, SO) then SO.errors = SO.errors + 1 end
  end
end)

function SO:GetReport()
  return {
    built = self.built and true or false,
    buildFailed = self.buildFailed and true or false,
    buildError = self.buildError,
    shown = self.shown and true or false,
    tab = self.tab, opens = self.opens, errors = self.errors,
    hooked = SO.originalToggle and true or false,
  }
end
