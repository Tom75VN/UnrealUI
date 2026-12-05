-- unrealUI :: modules/questlogfallback.lua
--
-- UnrealQuest's Quest Log presentation, for a session without UnrealQuest.
--
-- With UnrealQuest loaded, that addon decorates this addon's Quest Log from its
-- own polls (Quest/QuestLogLevels.lua, Quest/QuestLogButtons.lua,
-- Data/JournalArtResolver.lua and Compatibility/ClientAPI.lua there). This file
-- ports the parts of that which are design rather than UnrealQuest features, so
-- the window looks the same with or without it:
--
--   * "[level] title" on every quest row, with the grey party count in front
--     and the client's own GroupMates count hidden;
--   * on uUI's two-pane surface (both named panels exist): the difficulty
--     colour on each row, 18-high rows trimmed to the page, the title, tag,
--     hover and selection insets, the compact list panel, the green "Level N"
--     line under the quest title and the objective progress colours;
--   * the header -> category art answer for modules/questlogdesign.lua, from
--     core/questlogartnames.lua instead of UnrealQuest's database.
--
-- Not ported, because each needs UnrealQuest's data or state: the Show /
-- Track / Follow buttons, the followed-quest plaque and map-colour dot,
-- unlimited tracking, language flags, translation, XP and reputation rows, the
-- gear advisor, and art chosen from a quest's own record.
--
-- Ownership is decided once at OnEnable (PLAYER_LOGIN, every addon loaded):
-- the UnrealQuest global means that addon draws all of this and this file does
-- nothing at all, so two addons never write the same widgets.
--
-- Local budget: everything hangs off `fb` (rules/unreal-ui.md).

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media
local FB = U.RegisterModule("questlogfallback")

local fb = {
  owned = false,
  busy = false,
  MAX_ROWS = 30,
  ROW_HEIGHT = 18,
  -- The same numbers as UnrealQuest's ClientAPI QUEST_LOG_* constants.
  ROW_RIGHT_INSET = 4,
  TITLE_OFFSET_X = -1,
  TAG_OFFSET_X = -6,
  TAG_OFFSET_Y = -3,
  LIST_PANEL_TAIL = 26,
  DETAIL_OFFSET_X = 35,
  SCROLLBAR_MARGIN = 4,
  PARTY_COUNT_COLOR = "|cff888888",
  TITLE_REGIONS = { "NormalText", "HighlightText", "DisabledText" },
  -- #109a14 complete / level, #a26003 partly done, #606060 not started.
  GREEN = { 16 / 255, 154 / 255, 20 / 255 },
  ORANGE = { 162 / 255, 96 / 255, 3 / 255 },
  GREY = { 96 / 255, 96 / 255, 96 / 255 },
  -- Last text written per row, so a pass that finds its own text writes nothing.
  rendered = {},
}

local function G(name)
  return U.G(name)
end

local function IsShown(object)
  if not object or not object.IsShown then return false end
  local ok, shown = pcall(object.IsShown, object)
  return ok and shown and true or false
end

-- Whether this file draws UnrealQuest's presentation in this session.
function U.QuestLogFallbackOwned()
  return fb.owned
end

-- True when either UnrealQuest or this file gives the list its taller rows,
-- which is what modules/questlogdesign.lua grows the list viewport for.
function U.QuestLogTallRows()
  return fb.owned or G("UnrealQuest") ~= nil
end

function fb.Modern()
  return G("UnrealUIQuestLogListPanel") ~= nil and
         G("UnrealUIQuestLogDetailPanel") ~= nil
end

-- ---------------------------------------------------------------------------
-- Text and colour helpers (Quest/QuestLogLevels.lua)
-- ---------------------------------------------------------------------------

-- Same fold as UnrealQuest's UQ.FoldName, so core/questlogartnames.lua keys
-- match: ASCII alphanumerics and every non-ASCII byte, ASCII lowered.
function fb.Fold(text)
  if type(text) ~= "string" then return nil end
  local key = string.gsub(text, "[^0-9A-Za-z\128-\255]", "")
  if key == "" then return nil end
  -- ASCII only: string.lower follows the C locale and could touch UTF-8 bytes.
  return (string.gsub(key, "[A-Z]", function(letter)
    return string.char(string.byte(letter) + 32)
  end))
end

-- The row's indent, its leading colour escape and the rest. A party count an
-- earlier pass wrote is dropped, so the one rebuilt is always current.
function fb.SplitLeadIn(text)
  local indent, rest = "", text
  local _, _, foundIndent, afterIndent = string.find(rest, "^(%s+)(.*)$")
  if foundIndent then indent, rest = foundIndent, afterIndent end
  local _, _, afterCount = string.find(rest, "^|c%x%x%x%x%x%x%x%x%[%d+%]|r%s*(.*)$")
  if afterCount then rest = afterCount end
  local escape = ""
  local _, _, foundEscape, afterEscape = string.find(rest, "^(|c%x%x%x%x%x%x%x%x)(.*)$")
  if foundEscape then escape, rest = foundEscape, afterEscape end
  return indent, escape, rest
end

-- Removes "[24] ", "[24+] " prefixes already present; bounded.
function fb.StripLevelPrefix(text)
  local cleaned, rounds = text, 0
  while rounds < 3 do
    local stripped = string.gsub(cleaned, "^%s*%[%d[^%]]*%]%s*", "", 1)
    if stripped == cleaned then break end
    cleaned = stripped
    rounds = rounds + 1
  end
  return cleaned
end

-- "24", or "24+" for an elite, dungeon or raid quest. UnrealQuest reads that
-- from its database; the client's own quest tag says the same thing here.
function fb.FormatLevel(level, tag)
  local text = tostring(level)
  if type(tag) == "string" and tag ~= "" and tag ~= (G("PVP") or "PvP") then
    text = text .. "+"
  end
  return text
end

-- The standard difficulty bands, derived locally: GetDifficultyColor is
-- absent on this client (knowledge.json core.getdifficultycolor_missing).
function fb.LevelColor(level)
  local okLevel, player = pcall(G("UnitLevel"), "player")
  player = okLevel and tonumber(player) or nil
  if type(level) ~= "number" or not player then return 1, 1, 1 end
  local difference = level - player
  if difference >= 5 then return 1, 0.1, 0.1 end
  if difference >= 3 then return 1, 0.5, 0.25 end
  if difference >= -2 then return 1, 1, 0 end
  local range = 5
  local greenRange = G("GetQuestGreenRange")
  if type(greenRange) == "function" then
    local ok, value = pcall(greenRange)
    if ok and tonumber(value) and value > 0 then range = value end
  end
  if level > player - range then return 0.25, 0.75, 0.25 end
  return 0.5, 0.5, 0.5
end

-- How many other party members are on quest `index`; nil when none or solo.
function fb.PartyCount(index)
  local getMembers, onQuest = G("GetNumPartyMembers"), G("IsUnitOnQuest")
  if type(getMembers) ~= "function" or type(onQuest) ~= "function" then return nil end
  local ok, members = pcall(getMembers)
  if not ok or not tonumber(members) or members <= 0 then return nil end
  local count, member = 0, 1
  while member <= members do
    local called, yes = pcall(onQuest, index, "party" .. member)
    if called and yes then count = count + 1 end
    member = member + 1
  end
  return count > 0 and count or nil
end

function fb.InGroup()
  local function Count(name)
    local fn = G(name)
    if type(fn) ~= "function" then return 0 end
    local ok, value = pcall(fn)
    return ok and tonumber(value) or 0
  end
  return Count("GetNumPartyMembers") > 0 or Count("GetNumRaidMembers") > 0
end

function fb.RowText(row)
  local ok, label = pcall(row.GetFontString, row)
  local target = ok and label or row
  local textOk, text = pcall(target.GetText, target)
  return textOk and type(text) == "string" and text or nil, target
end

-- ---------------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------------

-- The anchor an object had before this file first moved it, read once:
-- GetPoint returns this client's inverted Y and a relative frame name
-- (knowledge.json frames.getpoint_relative_name_y_inverted).
function fb.NativeAnchor(object, row)
  if not object or type(object.GetPoint) ~= "function" then return nil end
  if not object.uuiFallbackPoint then
    local ok, point, relative, relativePoint, x, invertedY = pcall(object.GetPoint, object, 1)
    if not ok or not point then return nil end
    if type(relative) == "string" then relative = G(relative) or row end
    object.uuiFallbackPoint = { point, relative or row, relativePoint or point,
                                x or 0, -(invertedY or 0) }
  end
  return object.uuiFallbackPoint
end

function fb.Offset(object, row, x, y, field)
  local anchor = fb.NativeAnchor(object, row)
  if not anchor then return end
  local key = x .. ":" .. y
  if object[field] == key then return end
  if pcall(function()
       object:ClearAllPoints()
       object:SetPoint(anchor[1], anchor[2], anchor[3], anchor[4] + x, anchor[5] + y)
     end) then
    object[field] = key
  end
end

function fb.RowHeight(row, modern)
  if row.uuiFallbackHeight == nil then
    local ok, height = pcall(row.GetHeight, row)
    if not ok or not tonumber(height) then return end
    row.uuiFallbackHeight = height
  end
  local height = modern and fb.ROW_HEIGHT or row.uuiFallbackHeight
  local ok, current = pcall(row.GetHeight, row)
  if ok and current == height then return end
  pcall(row.SetHeight, row, height)
end

-- Difficulty colour on the row's three title states. The colour found before
-- the first tint is kept, so a row that stops being a coloured quest row gets
-- it back. Written every pass: the host repaints these on each list update.
function fb.RowColor(row, r, g, b)
  local name = row:GetName()
  if not name then return end
  local i
  for i = 1, table.getn(fb.TITLE_REGIONS) do
    local region = G(name .. fb.TITLE_REGIONS[i])
    if region and region.SetTextColor then
      if region.uuiFallbackColor == nil then
        local ok, cr, cg, cb, ca = pcall(region.GetTextColor, region)
        if ok and tonumber(cr) then region.uuiFallbackColor = { cr, cg, cb, ca or 1 } end
      end
      if r then
        pcall(region.SetTextColor, region, r, g, b)
        region.uuiFallbackTinted = true
      elseif region.uuiFallbackTinted and region.uuiFallbackColor then
        local c = region.uuiFallbackColor
        pcall(region.SetTextColor, region, c[1], c[2], c[3], c[4])
        region.uuiFallbackTinted = nil
      end
    end
  end
end

-- The client's own "[1]" party count sits in the row's left gutter; the count
-- is written into the row text instead (probe questloggrouptag, UnrealQuest).
function fb.PartyTag(row, hidden)
  local tag = G(row:GetName() .. "GroupMates")
  if not tag then return end
  if hidden then
    local ok, text = pcall(tag.GetText, tag)
    if ok and type(text) == "string" and string.find(text, "^%s*%[%d+%]%s*$") then
      tag.uuiFallbackHidden = true
      pcall(tag.Hide, tag)
    end
  elseif tag.uuiFallbackHidden then
    tag.uuiFallbackHidden = nil
    pcall(tag.Show, tag)
  end
end

function fb.RowInsets(row, isQuest)
  local name = row:GetName()
  -- Completion tag: six left and three down on every row.
  fb.Offset(G(name .. "Tag"), row, fb.TAG_OFFSET_X, fb.TAG_OFFSET_Y, "uuiFallbackTagKey")
  -- Title one pixel left on quest rows; headers keep the native x.
  local x = isQuest and fb.TITLE_OFFSET_X or 0
  local i
  for i = 1, table.getn(fb.TITLE_REGIONS) do
    fb.Offset(G(name .. fb.TITLE_REGIONS[i]), row, x, 0, "uuiFallbackTitleKey")
  end
  -- Hover highlight stops four pixels short of the row's right edge.
  local ok, highlight = pcall(row.GetHighlightTexture, row)
  if ok and highlight and row.uuiFallbackHighlight ~= highlight then
    if pcall(function()
         highlight:ClearAllPoints()
         highlight:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
         highlight:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -fb.ROW_RIGHT_INSET, 0)
       end) then
      row.uuiFallbackHighlight = highlight
    end
  end
end

-- The selected-row artwork fills QuestLogHighlightFrame; four pixels narrower.
function fb.FocusInset()
  local frame = G("QuestLogHighlightFrame")
  if not frame then return end
  local ok, width = pcall(frame.GetWidth, frame)
  if not ok or not tonumber(width) or width <= fb.ROW_RIGHT_INSET then return end
  if not frame.uuiFallbackWidth then frame.uuiFallbackWidth = width end
  local target = frame.uuiFallbackWidth - fb.ROW_RIGHT_INSET
  if width ~= target then pcall(frame.SetWidth, frame, target) end
end

-- "[count] [level] title" on one row. The quest is the scrolled index, taken
-- only when the row really carries that quest's title.
function fb.Decorate(row, index, grouped)
  local text, target = fb.RowText(row)
  if not text then return nil end
  local ok, title, level, tag, isHeader = pcall(G("GetQuestLogTitle"), index)
  if not ok or type(title) ~= "string" or title == "" or isHeader then return nil end
  if type(level) ~= "number" or level <= 0 then return nil end

  local indent, escape, rest = fb.SplitLeadIn(text)
  local bare = fb.StripLevelPrefix(rest)
  local startAt, endAt = string.find(bare, title, 1, true)
  local previous = fb.rendered[row]
  local own = previous and previous.index == index and previous.text == text
  if not startAt and not own then return nil end
  local suffix = own and previous.suffix or string.sub(bare, endAt + 1)

  local count = ""
  if grouped then
    local party = fb.PartyCount(index)
    if party then count = fb.PARTY_COUNT_COLOR .. "[" .. party .. "]|r " end
  end
  local decorated = indent .. count .. escape .. "[" .. fb.FormatLevel(level, tag) ..
                    "] " .. title .. suffix
  if decorated ~= text then
    if not pcall(target.SetText, target, decorated) then return level end
  end
  fb.rendered[row] = { index = index, text = decorated, suffix = suffix }
  return level
end

-- Trims the shown rows to the list page on the flat surface; the Dragonflight
-- design has its own pass (U.ModernWowQuestLogFitRows). Same measured walk as
-- UnrealQuest's Client.FitQuestLogRowsToList: only ever lowers the count.
function fb.FitRows()
  if type(U.ModernWowQuestLogActive) == "function" and U.ModernWowQuestLogActive() then
    U.ModernWowQuestLogFitRows()
    return
  end
  local scroll = G("QuestLogListScrollFrame")
  local okPane, paneBottom = pcall(scroll.GetBottom, scroll)
  if not okPane or not tonumber(paneBottom) then return end
  local footers = { "QuestLogFrameAbandonButton", "QuestFramePushQuestButton",
                    "QuestFrameExitButton" }
  local i
  for i = 1, table.getn(footers) do
    local footer = G(footers[i])
    if IsShown(footer) then
      local okTop, top = pcall(footer.GetTop, footer)
      if okTop and tonumber(top) and top + 3 > paneBottom then paneBottom = top + 3 end
    end
  end

  local fitting, overflow = 0, nil
  for i = 1, fb.MAX_ROWS do
    local row = G("QuestLogTitle" .. i)
    if not row or not IsShown(row) then break end
    local okRow, bottom = pcall(row.GetBottom, row)
    if not okRow or not tonumber(bottom) then return end
    if bottom < paneBottom - 0.5 then overflow = i break end
    fitting = i
  end
  if not overflow or fitting < 6 then return end
  for i = overflow, fb.MAX_ROWS do
    local row = G("QuestLogTitle" .. i)
    if row then pcall(row.Hide, row) end
  end
  QUESTS_DISPLAYED = fitting
  local update = G("QuestLog_Update")
  if type(update) == "function" then pcall(update) end
end

-- uUI's flat list panel keeps only as much tail as the scroll bar needs and
-- the details pane takes the width reclaimed (Client.SetModernQuestLogPanelLayout).
function fb.PanelLayout()
  local listPanel = G("UnrealUIQuestLogListPanel")
  if not listPanel or listPanel.uuiFallbackCompact then return end
  local listScroll, detail = G("QuestLogListScrollFrame"), G("QuestLogDetailScrollFrame")
  local child, bar = G("QuestLogDetailScrollChildFrame"), G("QuestLogListScrollFrameScrollBar")
  if not listScroll or not detail then return end
  local okW, detailWidth = pcall(detail.GetWidth, detail)
  if not okW or not tonumber(detailWidth) or detailWidth <= 0 then return end

  local tail = fb.SCROLLBAR_MARGIN
  if bar then
    local ok, scrollLeft, scrollWidth, barLeft, barWidth = pcall(function()
      return listScroll:GetLeft(), listScroll:GetWidth(), bar:GetLeft(), bar:GetWidth()
    end)
    if ok and tonumber(scrollLeft) and tonumber(scrollWidth) and tonumber(barLeft) and
       tonumber(barWidth) and scrollWidth > 0 and barWidth > 0 then
      tail = (barLeft + barWidth) - (scrollLeft + scrollWidth) + fb.SCROLLBAR_MARGIN
      if tail < fb.SCROLLBAR_MARGIN then tail = fb.SCROLLBAR_MARGIN end
      if tail > fb.LIST_PANEL_TAIL then tail = fb.LIST_PANEL_TAIL end
    else
      tail = fb.LIST_PANEL_TAIL
    end
  end
  local reclaimed = fb.LIST_PANEL_TAIL - tail
  if pcall(function()
       listPanel:ClearAllPoints()
       listPanel:SetPoint("TOPLEFT", listScroll, "TOPLEFT", -5, 5)
       listPanel:SetPoint("BOTTOMRIGHT", listScroll, "BOTTOMRIGHT", tail, -5)
       detail:ClearAllPoints()
       detail:SetPoint("TOPLEFT", listScroll, "TOPRIGHT", fb.DETAIL_OFFSET_X - reclaimed, 0)
       detail:SetWidth(detailWidth + reclaimed)
     end) then
    if child then
      local okC, childWidth = pcall(child.GetWidth, child)
      if okC and tonumber(childWidth) and childWidth > 0 then
        pcall(child.SetWidth, child, childWidth + reclaimed)
      end
    end
    listPanel.uuiFallbackCompact = true
  end
end

-- ---------------------------------------------------------------------------
-- Details page
-- ---------------------------------------------------------------------------

function fb.Selection()
  local fn = G("GetQuestLogSelection")
  if type(fn) ~= "function" then return nil end
  local ok, index = pcall(fn)
  index = ok and tonumber(index) or nil
  if not index or index < 1 then return nil end
  local okT, title, level, tag, isHeader = pcall(G("GetQuestLogTitle"), index)
  if not okT or type(title) ~= "string" or isHeader then return nil end
  return index, title, level, tag
end

-- The green "Level N" line inside the quest title's grown height. The title
-- grows once per session: growing is not idempotent.
function fb.LevelLabel(level, tag)
  local dock, title = G("QuestLogDetailScrollChildFrame"), G("QuestLogQuestTitle")
  if not dock or not title then return end
  local label = fb.label
  if not label then
    local ok, created = pcall(dock.CreateFontString, dock, "UnrealUIQuestLogLevel",
                              "OVERLAY", "GameFontNormalSmall")
    if not ok or not created then return end
    pcall(created.SetTextColor, created, fb.GREEN[1], fb.GREEN[2], fb.GREEN[3])
    pcall(created.SetShadowOffset, created, 0, 0)
    fb.label = created
    label = created
  end
  if not title.uuiFallbackLevelGrown then
    local ok, height = pcall(title.GetHeight, title)
    if not ok or not tonumber(height) then return end
    pcall(title.SetHeight, title, height + 24)
    pcall(title.SetJustifyV, title, "TOP")
    title.uuiFallbackLevelGrown = true
  end
  -- Placed once: re-anchoring inside the scroll child every poll flashes the
  -- page (rendering.scroll_child_regions_flash_unscrolled_on_poll).
  if label.uuiAnchor ~= title then
    pcall(function()
      label:ClearAllPoints()
      label:SetPoint("TOPLEFT", title, "TOPLEFT", 1, -26)
    end)
    label.uuiAnchor = title
  end
  local text = level and U.L("QUESTLOG_LEVEL", fb.FormatLevel(level, tag)) or ""
  if label.uuiText ~= text then
    pcall(label.SetText, label, text)
    label.uuiText = text
  end
  if level then pcall(label.Show, label) else pcall(label.Hide, label) end
end

-- Objective lines: green done, orange started (a counter above zero), grey
-- otherwise. Applied after the host's own ink pass.
function fb.ObjectiveColors(index)
  local count = 0
  if index then
    local ok, value = pcall(G("GetNumQuestLeaderBoards"), index)
    count = ok and tonumber(value) or 0
  end
  local i
  for i = 1, 10 do
    local line = G("QuestLogObjective" .. i)
    if line and line.SetTextColor then
      local color = fb.GREY
      if i <= count then
        local ok, text, _, finished = pcall(G("GetQuestLogLeaderBoard"), i, index)
        local have
        if ok and type(text) == "string" then
          local _, _, value = string.find(text, "(%d+)%s*/%s*%d+")
          have = tonumber(value)
        end
        if ok and finished then
          color = fb.GREEN
        elseif have and have > 0 then
          color = fb.ORANGE
        end
      end
      pcall(line.SetTextColor, line, color[1], color[2], color[3])
    end
  end
end

-- The category art key for the selected quest's header (zone, dungeon, raid,
-- class or profession), for modules/questlogdesign.lua.
function U.QuestLogFallbackArtSlug()
  if not fb.owned then return nil end
  local index = fb.Selection()
  local names = M.modernWow.questLog.artByHeader
  if not index or type(names) ~= "table" then return nil end
  local getTitle = G("GetQuestLogTitle")
  local i = index - 1
  while i >= 1 do
    local ok, title, _, _, isHeader = pcall(getTitle, i)
    if not ok then return nil end
    if isHeader then
      local key = fb.Fold(title)
      return key and names[key] or nil
    end
    i = i - 1
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- The pass
-- ---------------------------------------------------------------------------

function fb.Pass()
  local modern = fb.Modern()
  if modern then fb.PanelLayout() end
  fb.FocusInset()

  local offset = 0
  local offsetFn, list = G("FauxScrollFrame_GetOffset"), G("QuestLogListScrollFrame")
  if type(offsetFn) == "function" and list then
    local ok, value = pcall(offsetFn, list)
    if ok and tonumber(value) then offset = value end
  end
  local grouped = fb.InGroup()
  local i
  for i = 1, fb.MAX_ROWS do
    local row = G("QuestLogTitle" .. i)
    if row then
      if modern or row.uuiFallbackHeight ~= nil then fb.RowHeight(row, modern) end
      local level = IsShown(row) and fb.Decorate(row, i + offset, grouped) or nil
      if modern and level then
        fb.RowColor(row, fb.LevelColor(level))
      else
        fb.RowColor(row)
      end
      fb.PartyTag(row, grouped)
      fb.RowInsets(row, level ~= nil)
    end
  end
  if modern then fb.FitRows() end

  if modern then
    local index, _, level, tag = fb.Selection()
    fb.ObjectiveColors(index)
    fb.LevelLabel(index and level, tag)
  end
end

function fb.Refresh()
  if not fb.owned or fb.busy then return end
  local log = G("QuestLogFrame")
  if not IsShown(log) or U.IsWindowDragging(log) then return end
  -- busy also stops the QuestLog_Update a row fit re-runs from re-entering.
  fb.busy = true
  local ok, err = pcall(fb.Pass)
  fb.busy = false
  if not ok then U.Debug("questlogfallback: " .. tostring(err)) end
end

function FB:OnEnable()
  -- PLAYER_LOGIN: every addon has loaded, so the global settles this.
  fb.owned = G("UnrealQuest") == nil
  if not fb.owned then return end
  -- After modules/questlog.lua's own hooks (registered in its OnEnable,
  -- earlier in module order), so the colours land on top of its font pass.
  U.PostHookGlobal("QuestLog_Update", fb.Refresh)
  U.PostHookGlobal("QuestLog_UpdateQuestDetails", fb.Refresh)
  U.RegisterUpdate("questlog.fallback", 0.2, fb.Refresh)
end
