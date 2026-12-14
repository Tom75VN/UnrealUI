-- unrealUI :: mobile/characterpages.lua
--
-- Mobile client: the Reputation, Skills and Honor pages of the fullscreen
-- Character window (mobile/character.lua), in its content frame (user
-- request 2026-12-03), so those tabs no longer open the client's own window.
--
--   Reputation, Skills: one framed list (the Stats page's Content_Tile panel)
--     of the client's own rows, clipped and scrolled by finger with a glide
--     (mobile/scroll.lua): its Section header with the fold mark (a tap folds
--     it in the client's list too), striped rows with the Stats page's label
--     colour, a bar at the right, and the journal's MinimalScrollBar.
--     A tap on a faction tracks it (green name) for the HUD's reputation bar
--     (mobile/xpbar.lua); another tap stops (SetWatchedFactionIndex,
--     DOCUMENTED_NOT_RUNTIME_VERIFIED).
--   Honor: the Stats page's three columns of sections; the rank's badge sits
--     at the Rank title's right.
--
-- Bars are the desktop Reputation page's art (M.modernWow.reputation.bar:
-- its 99x15 frame, cut here into two 6-texel caps and a stretched middle so
-- the rounded ends keep their shape, over a black bed and the tinted fill).
-- Reputation takes Vanilla's FACTION_BAR_COLORS by standing.
--
-- Client calls, DOCUMENTED_NOT_RUNTIME_VERIFIED on mobile (documentation.json
-- Faction / Skill / Honor): GetNumFactions, GetFactionInfo,
-- Expand/CollapseFactionHeader, GetNumSkillLines, GetSkillLineInfo (as
-- mobile/professions.lua reads it), Expand/CollapseSkillHeader, UnitPVPRank,
-- GetPVPRankInfo (given "player": its side key is wrong when omitted),
-- GetPVPRankProgress, GetPVP{Session,Yesterday,ThisWeek,LastWeek,Lifetime}Stats.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local CH = UnrealUIMobile.character
if not CH or not CH.PAGES then return end

local P = {
  ART = {
    frame = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\ui\\character\\reputation-bar-frame",
    fill = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\ui\\character\\reputation-bar-fill",
    badge = "Interface\\PvPRankBadges\\PvPRank",
  },
  -- Design units (mobile/character.lua CH.SPEC), from the content's top-left.
  SPEC = {
    PANEL_X = 22, PANEL_TOP = 22,
    PAD_X = 26, PAD_TOP = 26, PAD_BOTTOM = 26, SCROLL_GAP = 20, SCROLL_RIGHT = 18,
    HEADER = 60, ROW = 56, GAP = 8,
    HEADER_ICON = 42, HEADER_ICON_X = 18, HEADER_TEXT_X = 77, HEADER_SIZE = 29,
    ROW_TEXT_X = 22, ROW_SIZE = 28,
    BAR_WIDTH = 470, BAR_HEIGHT = 34, BAR_RIGHT = 18, BAR_SIZE = 22,
    EMPTY_SIZE = 30,
  },
  -- The bar frame in its 128x32 file: 99x15 texels from (1, 1), 6-texel
  -- caps; the bed and fill stop 2 texels inside it.
  FRAME = { left = 1, right = 100, top = 1, bottom = 16, width = 128, height = 32, cap = 6, inset = 2 },
  -- Vanilla FACTION_BAR_COLORS (core/media.lua M.modernWow.reputation.bar.colors).
  STANDING_COLOR = {
    { 0.80, 0.30, 0.22 }, { 0.80, 0.30, 0.22 }, { 0.75, 0.27, 0.00 },
    { 0.90, 0.70, 0.00 }, { 0.00, 0.60, 0.10 }, { 0.00, 0.60, 0.10 },
    { 0.00, 0.60, 0.10 }, { 0.00, 0.60, 0.10 },
  },
  SKILL_COLOR = { 0.22, 0.44, 0.86 },
  List = {},
  EVENTS = { "UPDATE_FACTION", "SKILL_LINES_CHANGED", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED" },
}
CH.characterPages = P

-- Helpers -----------------------------------------------------------------------------

-- 1, true: set; nil, 0, false: not (the client mixes 1/nil and 1/0).
function P.Flag(value)
  return value ~= nil and value ~= 0 and value ~= false
end

function P.Count(value)
  return tostring(math.floor(tonumber(value) or 0))
end

function P.StandingLabel(standing)
  local label = getglobal("FACTION_STANDING_LABEL" .. standing)
  if type(label) == "string" and label ~= "" then return label end
  return CH.L("STANDING_" .. standing)
end

function P.RankName(rank, unit)
  rank = tonumber(rank) or 0
  if rank <= 0 then return nil end
  local ok, name, number = CH.Call("GetPVPRankInfo", rank, unit or "player")
  if not ok or type(name) ~= "string" or name == "" then return nil end
  return name, tonumber(number)
end

-- Data --------------------------------------------------------------------------------

-- Rows: { kind = "header", index, name, collapsed } or { kind = "entry",
-- nth (place under its header), name, color, share (nil: no bar), text,
-- barColor }.
function P.ReadFactions()
  local list = {}
  local ok, count = CH.Call("GetNumFactions")
  count = ok and tonumber(count) or 0
  local nth = 0
  local i
  for i = 1, count do
    local okRow, name, _, standing, low, high, value, atWar, _, header, collapsed, watched =
      CH.Call("GetFactionInfo", i)
    if okRow and type(name) == "string" and name ~= "" then
      if P.Flag(header) then
        nth = 0
        table.insert(list, { kind = "header", index = i, name = name, collapsed = P.Flag(collapsed) })
      else
        nth = nth + 1
        standing = tonumber(standing) or 4
        if standing < 1 or standing > 8 then standing = 4 end
        low, high, value = tonumber(low) or 0, tonumber(high) or 0, tonumber(value) or 0
        local span = high - low
        local share = 1
        local text = P.StandingLabel(standing)
        if span > 0 then
          share = (value - low) / span
          text = text .. "   " .. P.Count(value - low) .. " / " .. P.Count(span)
        end
        watched = P.Flag(watched)
        table.insert(list, {
          kind = "entry", nth = nth, name = name, share = share, text = text,
          barColor = P.STANDING_COLOR[standing],
          color = watched and CH.COLOR.up or P.Flag(atWar) and CH.COLOR.down or nil,
          faction = i, watched = watched,
        })
      end
    end
  end
  return list
end

function P.ToggleFaction(index, collapsed)
  CH.Call(collapsed and "ExpandFactionHeader" or "CollapseFactionHeader", index)
end

-- A line that gains no ranks (skillMaxRank 1: armour, some weapons) has no bar.
function P.ReadSkills()
  local list = {}
  local ok, count = CH.Call("GetNumSkillLines")
  count = ok and tonumber(count) or 0
  local nth = 0
  local i
  for i = 1, count do
    local okRow, name, header, expanded, rank, _, modifier, maxRank = CH.Call("GetSkillLineInfo", i)
    if okRow and type(name) == "string" and name ~= "" then
      if P.Flag(header) then
        nth = 0
        table.insert(list, { kind = "header", index = i, name = name, collapsed = not P.Flag(expanded) })
      else
        nth = nth + 1
        rank, modifier, maxRank = tonumber(rank) or 0, tonumber(modifier) or 0, tonumber(maxRank) or 0
        local entry = { kind = "entry", nth = nth, name = name }
        if maxRank > 1 then
          local text = P.Count(rank)
          if modifier > 0 then
            text = text .. " (+" .. P.Count(modifier) .. ")"
          elseif modifier < 0 then
            text = text .. " (" .. P.Count(modifier) .. ")"
          end
          entry.share = rank / maxRank
          entry.text = text .. " / " .. P.Count(maxRank)
          entry.barColor = P.SKILL_COLOR
        end
        table.insert(list, entry)
      end
    end
  end
  return list
end

function P.ToggleSkill(index, collapsed)
  CH.Call(collapsed and "ExpandSkillHeader" or "CollapseSkillHeader", index)
end

-- One honor period's rows; dk false, honor or standing nil: no such row.
function P.Kills(hk, dk, honor, standing)
  local L = CH.L
  local rows = { { label = L("HONOR_HK"), value = P.Count(hk) } }
  if dk ~= false then table.insert(rows, { label = L("HONOR_DK"), value = P.Count(dk) }) end
  if honor ~= nil then table.insert(rows, { label = L("HONOR_POINTS"), value = P.Count(honor) }) end
  if standing ~= nil then
    table.insert(rows, { label = L("HONOR_STANDING"), value = standing > 0 and P.Count(standing) or "-" })
  end
  return rows
end

-- Honor: column by column, as CH:DrawColumns takes them.
function P.HonorSections()
  local L = CH.L
  local _, rank = CH.Call("UnitPVPRank", "player")
  local rankName, rankNumber = P.RankName(rank)
  local rankRows = { { label = L("HONOR_RANK"), value = rankName or L("HONOR_NO_RANK") } }
  if rankName then
    local okProgress, progress = CH.Call("GetPVPRankProgress")
    if okProgress and tonumber(progress) then
      table.insert(rankRows, { label = L("HONOR_PROGRESS"),
        value = math.floor(math.max(0, math.min(1, progress)) * 100) .. "%" })
    end
  end
  local _, lifeHK, lifeDK, highest = CH.Call("GetPVPLifetimeStats")
  table.insert(rankRows, { label = L("HONOR_HIGHEST"), value = P.RankName(highest) or L("HONOR_NO_RANK") })

  local _, todayHK, todayDK = CH.Call("GetPVPSessionStats")
  local _, yesterdayHK, yesterdayDK, yesterdayHonor = CH.Call("GetPVPYesterdayStats")
  local _, weekHK, weekHonor = CH.Call("GetPVPThisWeekStats")
  local _, lastHK, lastDK, lastHonor, lastStanding = CH.Call("GetPVPLastWeekStats")
  lastStanding = tonumber(lastStanding) or 0

  local Kills = P.Kills
  return {
    { { title = L("SECTION_RANK"), rows = rankRows,
        icon = rankNumber and rankNumber > 0 and P.ART.badge .. string.format("%02d", rankNumber) or nil },
      { title = L("SECTION_LIFETIME"), rows = Kills(lifeHK, lifeDK) } },
    { { title = L("SECTION_TODAY"), rows = Kills(todayHK, todayDK) },
      { title = L("SECTION_YESTERDAY"), rows = Kills(yesterdayHK, yesterdayDK, yesterdayHonor) } },
    { { title = L("SECTION_THIS_WEEK"), rows = Kills(weekHK, false, weekHonor) },
      { title = L("SECTION_LAST_WEEK"), rows = Kills(lastHK, lastDK, lastHonor, lastStanding) } },
  }
end

-- Bar ---------------------------------------------------------------------------------

function P.BuildBar(owner)
  local f = P.FRAME
  local bar = {
    bed = CH.Texture(owner, "BORDER", CH.WHITE),
    fill = CH.Texture(owner, "ARTWORK", P.ART.fill),
    left = CH.Texture(owner, "OVERLAY", P.ART.frame),
    middle = CH.Texture(owner, "OVERLAY", P.ART.frame),
    right = CH.Texture(owner, "OVERLAY", P.ART.frame),
    text = CH.Label(owner),
  }
  CH.Client.SetMapDrawerColor(bar.bed, { 0, 0, 0, 1 })
  local top, bottom = f.top / f.height, f.bottom / f.height
  local cuts = {
    { bar.left, f.left, f.left + f.cap },
    { bar.middle, f.left + f.cap, f.right - f.cap },
    { bar.right, f.right - f.cap, f.right },
  }
  local n
  for n = 1, 3 do
    local texture = cuts[n][1]
    if texture then
      pcall(texture.SetTexCoord, texture, cuts[n][2] / f.width, cuts[n][3] / f.width, top, bottom)
    end
  end
  if bar.text then pcall(bar.text.SetJustifyH, bar.text, "CENTER") end
  return bar
end

-- `entry.share` of the bar filled in `entry.barColor`, `entry.text` on it;
-- no share hides the bar. Its size is a list row's unless given.
function P.DrawBar(bar, owner, x, y, entry, width, height)
  local s, f = P.SPEC, P.FRAME
  local shown = entry.share ~= nil
  local parts = { bar.bed, bar.fill, bar.left, bar.middle, bar.right, bar.text }
  local n
  for n = 1, table.getn(parts) do
    if parts[n] then CH.Show(parts[n], shown) end
  end
  if not shown then return end
  width, height = width or s.BAR_WIDTH, height or s.BAR_HEIGHT
  local k = height / (f.bottom - f.top)
  local cap = f.cap * k
  CH.At(bar.left, x, y, cap, height, owner)
  CH.At(bar.middle, x + cap, y, width - cap * 2, height, owner)
  CH.At(bar.right, x + width - cap, y, cap, height, owner)
  local inset = f.inset * k
  local innerWidth, innerHeight = width - inset * 2, height - inset * 2
  CH.At(bar.bed, x + inset, y + inset, innerWidth, innerHeight, owner)
  local share = math.max(0, math.min(1, entry.share))
  if share > 0 and bar.fill then
    CH.At(bar.fill, x + inset, y + inset, innerWidth * share, innerHeight, owner)
    pcall(bar.fill.SetTexCoord, bar.fill, 0, share, 0, 1)
    CH.Client.SetMapDrawerColor(bar.fill, entry.barColor or P.SKILL_COLOR)
  end
  if bar.fill then CH.Show(bar.fill, share > 0) end
  CH.Fit(bar.text, entry.text or "", s.BAR_SIZE, width - 24, CH.COLOR.value)
  CH.Pin(bar.text, "CENTER", owner, "TOPLEFT", x + width / 2, -(y + height / 2))
end

-- List page ---------------------------------------------------------------------------

function P.NewList(key, name, read, toggle, emptyKey)
  local page = { key = key, name = name, Read = read, Toggle = toggle, emptyKey = emptyKey }
  local method, fn
  for method, fn in pairs(P.List) do page[method] = fn end
  CH.PAGES[key] = page
  return page
end

function P.List:Build(ch, content)
  local Client = ch.Client
  local panel = Client.CreateMobileJournalPanel(CH.NAME .. self.name, content, 1)
  if not panel then return false end
  self.panel = panel
  self.frame = Client.BuildMobileJournalFrame(panel, "BORDER", "Content_Tile")
  local page = self
  self.list = UnrealUIMobile.scroll.NewList({
    owner = panel,
    scale = function() return CH.S(1) end,
    create = function(kind, n, body) return page:Row(kind, n, body) end,
    draw = function(row, item)
      if item.kind == "header" then
        page:DrawHeader(ch, row, item.entry, item.top)
      else
        page:DrawEntry(ch, row, item.entry, item.top)
      end
    end,
    moved = function() page:DrawBar(ch) end,
  })
  self.bar = self:BuildScrollbar(panel)
  self.empty = CH.Label(panel, "GameFontNormal")
  if self.empty then pcall(self.empty.SetJustifyH, self.empty, "CENTER") end
  Client.HideObject(panel)
  return true
end

-- The quest journal's MinimalScrollBar (mobile/questjournal.lua
-- BuildScrollbar): track, thumb, and two steppers.
function P.List:BuildScrollbar(owner)
  local art = CH.Client.AddMobileJournalArt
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
    local button = CH.Button(self.name .. "Scroll" .. steps[n], owner)
    if button then
      -- The controller never focuses a scrollbar (windowpad.lua).
      button.uuiPadSkip = true
      button.uuiAction = "page"
      button.uuiSubject = { kind = "scroll", step = n == 1 and -1 or 1 }
      button.art = art(button, "ARTWORK", "Scroll_" .. steps[n])
      CH.Pin(button.art, "CENTER", button, "CENTER", 0, 0)
    end
    bar[string.lower(steps[n])] = button
  end
  return bar
end

function P.List:Layout(ch, width, height)
  local s, journal = P.SPEC, ch.Client.MOBILE_JOURNAL
  self.width = width - s.PANEL_X * 2
  self.height = height - s.PANEL_TOP * 2
  CH.At(self.panel, s.PANEL_X, s.PANEL_TOP, self.width, self.height, ch.content)
  ch.Client.LayMobileJournalFrame(self.frame, self.panel, CH.S(journal.FRAME_UNIT))
  self.scrollX = self.width - s.SCROLL_RIGHT - journal.SCROLL_WIDTH
  self.listWidth = self.scrollX - s.SCROLL_GAP - s.PAD_X
  self.list:Lay(s.PAD_X, s.PAD_TOP, self.listWidth, self.height - s.PAD_TOP - s.PAD_BOTTOM)
end

function P.List:Show(ch, shown)
  CH.Show(self.panel, shown)
end

function P.List:Step()
  self.list:Step()
end

function P.List.EntryHeight(entry)
  return entry.kind == "header" and P.SPEC.HEADER or P.SPEC.ROW
end

function P.List:Row(kind, n, body)
  local row = CH.Button(self.name .. kind .. n, body)
  if not row then return nil end
  local Client = CH.Client
  if kind == "header" then
    row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Section")
    row.icon = Client.AddMobileJournalArt(row, "ARTWORK", "Fold_Minus")
    row.label = CH.Label(row, "GameFontNormal")
    row.uuiAction = "page"
  else
    row.stripe = CH.Texture(row, "BACKGROUND", CH.WHITE)
    Client.SetMapDrawerColor(row.stripe, CH.COLOR.stripe)
    CH.Cover(row.stripe, row)
    row.label = CH.Label(row)
    row.bar = P.BuildBar(row)
    row.uuiAction = "page"
  end
  return row
end

function P.List:DrawHeader(ch, row, entry, top)
  local s = P.SPEC
  local Client = ch.Client
  CH.At(row, 0, top, self.listWidth, s.HEADER, self.list.body)
  Client.PlaceMobileJournalSlices(row.slices, row, CH.S(s.HEADER))
  CH.Pin(row.icon, "LEFT", row, "LEFT", s.HEADER_ICON_X, 0)
  Client.SetObjectSize(row.icon, CH.S(s.HEADER_ICON), CH.S(s.HEADER_ICON))
  Client.SetMobileJournalArt(row.icon, entry.collapsed and "Fold_Plus" or "Fold_Minus")
  CH.Fit(row.label, string.upper(entry.name), s.HEADER_SIZE, self.listWidth - s.HEADER_TEXT_X - 16,
    Client.MOBILE_JOURNAL.COLOR.section)
  CH.Pin(row.label, "LEFT", row, "LEFT", s.HEADER_TEXT_X, 0)
  row.uuiSubject = { kind = "fold", index = entry.index, collapsed = entry.collapsed }
end

function P.List:DrawEntry(ch, row, entry, top)
  local s = P.SPEC
  local width = self.listWidth
  CH.At(row, 0, top, width, s.ROW, self.list.body)
  CH.Show(row.stripe, math.mod(entry.nth or 1, 2) == 1)
  local barX = width - s.BAR_RIGHT - s.BAR_WIDTH
  local right = entry.share ~= nil and barX or width
  CH.Fit(row.label, entry.name, s.ROW_SIZE, right - s.ROW_TEXT_X - 20, entry.color or CH.COLOR.label)
  CH.Pin(row.label, "LEFT", row, "LEFT", s.ROW_TEXT_X, 0)
  P.DrawBar(row.bar, row, barX, (s.ROW - s.BAR_HEIGHT) / 2, entry)
  row.uuiSubject = entry.faction and
    { kind = "watch", index = entry.faction, watched = entry.watched } or nil
end

function P.List:Draw(ch)
  local s = P.SPEC
  local entries = self.Read()
  local items = {}
  local top = 0
  local total = table.getn(entries)
  local n
  for n = 1, total do
    local entry = entries[n]
    local height = P.List.EntryHeight(entry)
    items[n] = { kind = entry.kind, top = top, height = height, entry = entry }
    top = top + height + s.GAP
  end
  self.list:Set(items)

  if self.empty then
    CH.Show(self.empty, total == 0)
    if total == 0 then
      CH.Fit(self.empty, CH.L(self.emptyKey), s.EMPTY_SIZE, self.listWidth - 40,
        ch.Client.MOBILE_JOURNAL.COLOR.muted)
      CH.Pin(self.empty, "CENTER", self.panel, "TOPLEFT", s.PAD_X + self.listWidth / 2, -(self.height / 2))
    end
  end
  self:DrawBar(ch)
end

-- The scrollbar at the list's pixel offset.
function P.List:DrawBar(ch)
  local s, list = P.SPEC, self.list
  self:DrawScrollbar(ch, self.scrollX, s.PAD_TOP, self.height - s.PAD_BOTTOM, list.offset + 1,
    list.max + 1, list.view, list.content)
end

-- mobile/questjournal.lua DrawScrollbar: steppers at the ends (dimmed when
-- they cannot move), the track between, the thumb only when the list
-- overflows.
function P.List:DrawScrollbar(ch, x, top, bottom, scroll, max, shownCount, total)
  local J = ch.Client.MOBILE_JOURNAL
  local bar = self.bar
  local width = J.SCROLL_WIDTH
  local centre = x + width / 2
  local hit = J.SCROLL_ARROW_HIT
  local arrowHeight = J.SCROLL_ARROW_HEIGHT
  local arrows = { { bar.up, top, scroll > 1 }, { bar.down, bottom - arrowHeight, scroll < max } }
  local n
  for n = 1, 2 do
    local button = arrows[n][1]
    if button then
      CH.At(button, centre - hit / 2, arrows[n][2] + arrowHeight / 2 - hit / 2, hit, hit, self.panel)
      ch.Client.SetObjectSize(button.art, CH.S(J.SCROLL_ARROW_WIDTH), CH.S(arrowHeight))
      ch.Client.SetMapDrawerColor(button.art, { 1, 1, 1, arrows[n][3] and 1 or J.SCROLL_ARROW_DIM })
      ch.Client.ShowObject(button)
    end
  end
  local trackTop = top + arrowHeight + J.SCROLL_ARROW_GAP
  local trackBottom = bottom - arrowHeight - J.SCROLL_ARROW_GAP
  local trackLength = trackBottom - trackTop
  local cap = J.SCROLL_CAP
  CH.At(bar.trackTop, x, trackTop, width, cap, self.panel)
  CH.At(bar.track, x, trackTop + cap, width, trackLength - cap * 2, self.panel)
  CH.At(bar.trackBottom, x, trackBottom - cap, width, cap, self.panel)
  local thumb = { bar.thumbTop, bar.thumb, bar.thumbBottom }
  local overflow = max > 1 and total > 0
  for n = 1, 3 do
    if thumb[n] then CH.Show(thumb[n], overflow) end
  end
  if not overflow then return end
  local length = math.min(math.max(trackLength * shownCount / total, J.SCROLL_THUMB_MIN), trackLength)
  local thumbTop = trackTop + (trackLength - length) * (scroll - 1) / (max - 1)
  local bottomCap = J.SCROLL_THUMB_BOTTOM
  CH.At(bar.thumbTop, x, thumbTop, width, J.SCROLL_THUMB_TOP, self.panel)
  -- The body runs under the bottom cap's faded rows.
  CH.At(bar.thumb, x, thumbTop + J.SCROLL_THUMB_TOP, width,
    length - J.SCROLL_THUMB_TOP - bottomCap + J.SCROLL_THUMB_FADE, self.panel)
  CH.At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap, self.panel)
end

-- True when the tap changed something to redraw.
function P.List:OnTap(ch, subject)
  if type(subject) ~= "table" then return false end
  if subject.kind == "scroll" then
    self.list:Glide(subject.step * (P.SPEC.ROW + P.SPEC.GAP))
    return false
  elseif subject.kind == "fold" and subject.index then
    if self.list:TapBlocked() then return false end
    self.Toggle(subject.index, subject.collapsed)
    return true
  elseif subject.kind == "watch" then
    if self.list:TapBlocked() then return false end
    CH.Call("SetWatchedFactionIndex", subject.watched and 0 or subject.index)
    local xp = UnrealUIMobile.xpBar
    if xp then pcall(xp.Apply) end
    return true
  end
  return false
end

P.NewList("reputation", "Reputation", P.ReadFactions, P.ToggleFaction, "REPUTATION_EMPTY")
P.NewList("skills", "Skills", P.ReadSkills, P.ToggleSkill, "SKILLS_EMPTY")

-- Honor page --------------------------------------------------------------------------

P.Honor = { key = "honor" }
CH.PAGES.honor = P.Honor

function P.Honor:Build(ch, content)
  local panel = ch.Client.CreateMobileJournalPanel(CH.NAME .. "Honor", content, 1)
  if not panel then return false end
  self.panel = panel
  self.columns = ch:BuildColumns(panel, "HonorColumn")
  ch.Client.HideObject(panel)
  return true
end

function P.Honor:Layout(ch, width, height)
  CH.At(self.panel, 0, 0, width, height, ch.content)
  self.columnWidth = ch:LayoutColumns(self.columns, self.panel, width, height)
end

function P.Honor:Show(ch, shown)
  CH.Show(self.panel, shown)
end

function P.Honor:Draw(ch)
  local read = P.HonorSections
  if not CH.Mine() and CH.inspect then read = CH.inspect.HonorSections end
  ch:DrawColumns(self.columns, read(), self.columnWidth)
end

function P.Honor:OnTap()
  return false
end

-- Redraw on the client's own changes while the window is open
-- (mobile/character.lua's ticker: only while shown, arg1 nil passes).
do
  local n
  for n = 1, table.getn(P.EVENTS) do pcall(CH.ticker.RegisterEvent, CH.ticker, P.EVENTS[n]) end
end
