-- unrealUI :: mobile/questjournalclient.lua
--
-- Mobile client: the drawing and quest-log helpers of the fullscreen quest
-- journal (mobile/questjournal.lua), for a session without UnrealQuest.
--
-- Ported from UnrealQuest's Compatibility/ClientAPI.lua ("Mobile quest
-- journal" and the quest-log reads it uses), so the journal looks the same
-- with or without that addon: same design units, same art (copied to
-- media/Textures/Mobile/ui, ATTRIBUTION.md there), same fonts and
-- touch rules. Comments there carry the client evidence behind each choice;
-- the short ones here name it.
--
-- Everything hangs off one table (QJ.Client) rather than file locals.

if not UnrealUIMobile then return end

local QJ = UnrealUIMobile.questJournal or {}
UnrealUIMobile.questJournal = QJ
local Client = {}
QJ.Client = Client

local MEDIA = "Interface\\AddOns\\unrealUI\\media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Globals and guarded calls ----------------------------------------------------

local function Resolve(name)
  local value = getglobal(name)
  return type(value) == "function" and value or nil
end

local function ResolveObject(name)
  return getglobal(name)
end

local function Call0(name)
  local fn = Resolve(name)
  if not fn then return false end
  return pcall(fn)
end

local function Call1(name, a)
  local fn = Resolve(name)
  if not fn then return false end
  return pcall(fn, a)
end

local function Read(object, method)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, value = pcall(fn, object)
  if ok then return value end
  return nil
end

function Client.Now()
  local ok, value = Call0("GetTime")
  if ok and type(value) == "number" then return value end
  return nil
end

function Client.ShowObject(object)
  if not object or type(object.Show) ~= "function" then return false end
  return pcall(object.Show, object) and true or false
end

function Client.HideObject(object)
  if not object or type(object.Hide) ~= "function" then return false end
  return pcall(object.Hide, object) and true or false
end

function Client.SetObjectSize(object, width, height)
  if not object then return false end
  if type(width) == "number" and type(object.SetWidth) == "function" then
    pcall(object.SetWidth, object, width)
  end
  if type(height) == "number" and type(object.SetHeight) == "function" then
    pcall(object.SetHeight, object, height)
  end
  return true
end

function Client.IsObjectVisible(object)
  local visible = Read(object, "IsVisible")
  return visible and true or false
end

function Client.IsMobile()
  return UnrealUIMobile ~= nil
end

-- Quest log --------------------------------------------------------------------

-- Puts the selection back exactly as found, including "nothing selected":
-- unqualified quest-log reads elsewhere answer for the selected row.
local function RestoreSelection(previousOk, previous)
  if not previousOk or type(previous) ~= "number" then return end
  Call1("SelectQuestLogEntry", previous > 0 and previous or 0)
end

function Client.GetQuestLogSelection()
  local ok, value = Call0("GetQuestLogSelection")
  if ok and type(value) == "number" and value > 0 then return value end
  return nil
end

function Client.SelectQuestLogEntry(index)
  if type(index) ~= "number" then return false end
  return Call1("SelectQuestLogEntry", index) and true or false
end

-- title, level, questTag, isHeader, isCollapsed, isComplete
function Client.GetQuestLogEntry(index)
  local fn = Resolve("GetQuestLogTitle")
  if not fn then return nil end
  local ok, title, level, questTag, isHeader, isCollapsed, isComplete = pcall(fn, index)
  if not ok or type(title) ~= "string" then return nil end
  return title, level, questTag, isHeader, isCollapsed, isComplete
end

-- The quest's objectives, each { text, finished }, by the documented
-- questIndex arguments (as the stock QuestWatch reads them): no selection.
function Client.GetQuestLogObjectives(questIndex)
  local list = {}
  local count = Resolve("GetNumQuestLeaderBoards")
  local board = Resolve("GetQuestLogLeaderBoard")
  if not count or not board or type(questIndex) ~= "number" then return list end
  local ok, total = pcall(count, questIndex)
  local index = 1
  while ok and type(total) == "number" and index <= total do
    local read, text, kind, finished = pcall(board, index, questIndex)
    if read and type(text) == "string" then
      table.insert(list, { text = text, finished = finished and true or false })
    end
    index = index + 1
  end
  return list
end

-- GetQuestLogQuestText: the description, then the objectives summary.
function Client.GetQuestLogTexts(questIndex)
  local fn = Resolve("GetQuestLogQuestText")
  if not fn or type(questIndex) ~= "number" then return nil, nil end
  local previousOk, previous = Call0("GetQuestLogSelection")
  Call1("SelectQuestLogEntry", questIndex)
  local ok, description, objectives = pcall(fn)
  RestoreSelection(previousOk, previous)
  if not ok then return nil, nil end
  if type(description) ~= "string" or description == "" then description = nil end
  if type(objectives) ~= "string" or objectives == "" then objectives = nil end
  return description, objectives
end

-- { money, rewards = {...}, choices = {...} }, each item { name, texture,
-- count, quality, kind, index }; an uncached item (no name) is left out.
function Client.GetQuestLogRewardList(questIndex)
  local result = { money = 0, rewards = {}, choices = {} }
  if type(questIndex) ~= "number" then return result end
  local previousOk, previous = Call0("GetQuestLogSelection")
  Call1("SelectQuestLogEntry", questIndex)
  local function Count(name)
    local ok, value = Call0(name)
    return ok and type(value) == "number" and value > 0 and value or 0
  end
  local function Fill(apiName, total, into, kind)
    local fn = Resolve(apiName)
    local index = 1
    while fn and index <= total do
      local ok, name, texture, count, quality = pcall(fn, index)
      if ok and type(name) == "string" and name ~= "" then
        table.insert(into, {
          name = name,
          texture = type(texture) == "string" and texture or nil,
          count = type(count) == "number" and count or 1,
          quality = type(quality) == "number" and quality or nil,
          kind = kind,
          index = index,
        })
      end
      index = index + 1
    end
  end
  Fill("GetQuestLogRewardInfo", Count("GetNumQuestLogRewards"), result.rewards, "reward")
  Fill("GetQuestLogChoiceInfo", Count("GetNumQuestLogChoices"), result.choices, "choice")
  result.money = Count("GetQuestLogRewardMoney")
  RestoreSelection(previousOk, previous)
  return result
end

function Client.IsQuestLogEntryPushable(questIndex)
  if type(questIndex) ~= "number" or not Resolve("GetQuestLogPushable") then return false end
  local previousOk, previous = Call0("GetQuestLogSelection")
  Call1("SelectQuestLogEntry", questIndex)
  local ok, pushable = Call0("GetQuestLogPushable")
  RestoreSelection(previousOk, previous)
  return ok and pushable and pushable ~= 0 and true or false
end

function Client.ShareQuestLogEntry(questIndex)
  if type(questIndex) ~= "number" or not Resolve("QuestLogPushQuest") then return false end
  local previousOk, previous = Call0("GetQuestLogSelection")
  Call1("SelectQuestLogEntry", questIndex)
  local ok = Call0("QuestLogPushQuest")
  RestoreSelection(previousOk, previous)
  return ok and true or false
end

-- SetAbandonQuest + AbandonQuest; the journal's own two-tap confirmation
-- stands in for the stock popup.
function Client.AbandonQuestLogEntry(questIndex)
  if type(questIndex) ~= "number" or not Resolve("SetAbandonQuest")
      or not Resolve("AbandonQuest") then
    return false
  end
  local previousOk, previous = Call0("GetQuestLogSelection")
  Call1("SelectQuestLogEntry", questIndex)
  local setOk = Call0("SetAbandonQuest")
  local ok = setOk and Call0("AbandonQuest")
  RestoreSelection(previousOk, previous)
  return ok and true or false
end

-- Watch list (the stock Track button). AddQuestWatch / RemoveQuestWatch /
-- IsQuestWatched round-trip on the raw log index on desktop
-- (questlog.addquestwatch_confirmed_working); the list is lost on reload
-- (questlog.isquestwatched_resets_to_zero_across_reload). QuestIsWatched reads
-- the watch-list IDs instead of the row flag: either counts.
function Client.IsQuestLogEntryWatched(questIndex)
  if type(questIndex) ~= "number" then return false end
  local ok, watched = Call1("IsQuestWatched", questIndex)
  if ok and watched and watched ~= 0 then return true end
  ok, watched = Call1("QuestIsWatched", questIndex)
  return ok and watched and watched ~= 0 and true or false
end

local function TrackError(text)
  local frame = ResolveObject("UIErrorsFrame")
  if type(text) == "string" and frame and type(frame.AddMessage) == "function" then
    pcall(frame.AddMessage, frame, text, 1, 0.1, 0.1, 1)
  end
end

-- The stock Quest Log's own Track button. The Android client lays its Quest
-- Log out itself with Abandon / Share / Track footer buttons
-- (mobile.questlog_native_layout); their names are not recorded, so the
-- Vanilla name is tried, then a Button under QuestLogFrame named or labelled
-- Track / Untrack (the client's TRACK_QUEST strings).
local TRACK_NAMES = { "QuestLogFrameTrackButton", "QuestLogTrackButton", "QuestFrameTrackButton" }
local TRACK_LABELS = { "TRACK_QUEST", "UNTRACK_QUEST", "TRACK_QUEST_ABBREV", "UNTRACK_QUEST_ABBREV" }

local function IsTrackButton(object)
  if not object or type(object.GetObjectType) ~= "function" then return false end
  local okType, kind = pcall(object.GetObjectType, object)
  if not okType or kind ~= "Button" then return false end
  local name = Read(object, "GetName")
  if type(name) == "string" and string.find(name, "Track") then return true end
  local text = Read(object, "GetText")
  if type(text) ~= "string" or text == "" then return false end
  local index = 1
  while TRACK_LABELS[index] do
    if getglobal(TRACK_LABELS[index]) == text then return true end
    index = index + 1
  end
  return text == "Track" or text == "Untrack" or text == "Track Quest" or text == "Untrack Quest"
end

local function FindTrackChild(frame, depth)
  if not frame or depth > 4 or type(frame.GetChildren) ~= "function" then return nil end
  local children = { pcall(frame.GetChildren, frame) }
  if not children[1] then return nil end
  local index = 2
  while children[index] do
    if IsTrackButton(children[index]) then return children[index] end
    index = index + 1
  end
  index = 2
  while children[index] do
    local found = FindTrackChild(children[index], depth + 1)
    if found then return found end
    index = index + 1
  end
  return nil
end

function Client.FindNativeTrackButton()
  local cached = Client.nativeTrackButton
  if cached then return cached end
  local index = 1
  while TRACK_NAMES[index] do
    local object = ResolveObject(TRACK_NAMES[index])
    if object and type(object) == "table" then
      Client.nativeTrackButton = object
      return object
    end
    index = index + 1
  end
  local found = FindTrackChild(ResolveObject("QuestLogFrame"), 1)
  Client.nativeTrackButton = found
  return found
end

-- Presses the stock Track button on `questIndex`: that quest selected, the
-- stock window shown concealed (alpha 0) so the button acts as on screen; the
-- journal's next tick hides it again (MobileJournal:Tick). False when there
-- is no such button or the press failed.
function Client.ClickNativeTrack(questIndex)
  local button = Client.FindNativeTrackButton()
  if not button then return false, "no button" end
  Call1("SelectQuestLogEntry", questIndex)
  local frame = ResolveObject("QuestLogFrame")
  if frame and not Client.IsNativeQuestLogShown() then
    Client.SetNativeQuestLogConcealed(true)
    pcall(frame.Show, frame)
  end
  -- The stock window redraws its footer for the new selection.
  Call0("QuestLog_Update")
  if type(button.Click) == "function" and pcall(button.Click, button) then
    return true, "click"
  end
  local okScript, script = pcall(button.GetScript, button, "OnClick")
  if okScript and type(script) == "function" then
    local previous = this
    this = button
    local ok = pcall(script, button, "LeftButton")
    this = previous
    if ok then return true, "script" end
  end
  return false, "press failed"
end

-- The watch-list API path, as the Vanilla Track button: untrack, else refuse
-- a quest without objectives or a full watch list (its own messages), else
-- track; then the watch panel redraws (QuestWatch_Update shows it).
local function ToggleWatchByApi(questIndex)
  local outcome
  if Client.IsQuestLogEntryWatched(questIndex) then
    Call1("RemoveQuestWatch", questIndex)
    outcome = "removed"
  else
    local countOk, objectives = Call1("GetNumQuestLeaderBoards", questIndex)
    local watchOk, watches = Call0("GetNumQuestWatches")
    local limit = getglobal("MAX_WATCHABLE_QUESTS")
    if countOk and objectives == 0 then
      TrackError(getglobal("QUEST_WATCH_NO_OBJECTIVES"))
      return "noObjectives"
    end
    if watchOk and type(watches) == "number" and type(limit) == "number" and watches >= limit then
      local text = getglobal("QUEST_WATCH_TOO_MANY")
      if type(text) == "string" then
        local formatted, value = pcall(string.format, text, limit)
        if formatted then text = value end
      end
      TrackError(text)
      return "tooMany"
    end
    Call1("AddQuestWatch", questIndex)
    outcome = "added"
  end
  Call0("QuestWatch_Update")
  return outcome
end

-- The journal's Track: the client's own button when it has one, so the
-- result is exactly the stock log's; the API path otherwise. Returns a
-- report { path, how, before, after } (kept in UnrealUIMobileDB for /dump).
function Client.ToggleQuestLogWatch(questIndex)
  if type(questIndex) ~= "number" then return nil end
  local report = { index = questIndex, before = Client.IsQuestLogEntryWatched(questIndex) }
  local pressed, how = Client.ClickNativeTrack(questIndex)
  if pressed then
    report.path = "native"
  else
    report.path = "api"
    report.outcome = ToggleWatchByApi(questIndex)
  end
  report.how = how
  report.button = Read(Client.nativeTrackButton, "GetName")
  report.after = Client.IsQuestLogEntryWatched(questIndex)
  local okCount, count = Call0("GetNumQuestWatches")
  report.watches = okCount and count or nil
  if type(UnrealUIMobileDB) == "table" then UnrealUIMobileDB.questJournalTrack = report end
  return report
end

function Client.GetPartyMemberCount()
  local ok, members = Call0("GetNumPartyMembers")
  if ok and type(members) == "number" and members > 0 then return members end
  return 0
end

function Client.GetQuestLogCapacity()
  local value = getglobal("MAX_QUESTS")
  if type(value) == "number" and value > 0 then return value end
  return nil
end

function Client.GetItemQualityRGB(quality)
  if type(quality) ~= "number" or quality < 1 then return 1, 1, 1 end
  local ok, red, green, blue = Call1("GetItemQualityColor", quality)
  if ok and type(red) == "number" and type(green) == "number" and type(blue) == "number" then
    return red, green, blue
  end
  return 1, 1, 1
end

-- The standard difficulty bands: GetDifficultyColor is absent on this client
-- (knowledge.json core.getdifficultycolor_missing).
function Client.GetQuestLevelColor(questLevel)
  local ok, playerLevel = Call1("UnitLevel", "player")
  if type(questLevel) ~= "number" or not ok or type(playerLevel) ~= "number" then
    return 1, 1, 1
  end
  local difference = questLevel - playerLevel
  if difference >= 5 then return 1, 0.1, 0.1 end
  if difference >= 3 then return 1, 0.5, 0.25 end
  if difference >= -2 then return 1, 1, 0 end
  local rangeOk, greenRange = Call0("GetQuestGreenRange")
  if not rangeOk or type(greenRange) ~= "number" or greenRange <= 0 then greenRange = 5 end
  if questLevel > playerLevel - greenRange then return 0.25, 0.75, 0.25 end
  return 0.5, 0.5, 0.5
end

Client.COINS = {
  { copper = 10000, texture = MEDIA .. "icons\\coin-gold" },
  { copper = 100, texture = MEDIA .. "icons\\coin-silver" },
  { copper = 1, texture = MEDIA .. "icons\\coin-copper" },
}

function Client.GetMobileJournalCoins(copper)
  local parts = {}
  if type(copper) ~= "number" or copper <= 0 then return parts end
  local index = 1
  while Client.COINS[index] do
    local coin = Client.COINS[index]
    local amount = math.floor(copper / coin.copper)
    copper = copper - amount * coin.copper
    if amount > 0 then table.insert(parts, { amount = amount, texture = coin.texture }) end
    index = index + 1
  end
  return parts
end

-- Chat input (ChatFrameEditBox; not probed on Android) ------------------------

function Client.HasChatInput()
  local box = ResolveObject("ChatFrameEditBox")
  return box and type(box.Insert) == "function" and true or false
end

function Client.InsertChatText(text)
  local box = ResolveObject("ChatFrameEditBox")
  if not box or type(box.Insert) ~= "function" or type(text) ~= "string" then return false end
  Client.ShowObject(box)
  local ok = pcall(box.Insert, box, text)
  if type(box.SetFocus) == "function" then pcall(box.SetFocus, box) end
  return ok and true or false
end

-- Reward tooltip ---------------------------------------------------------------

function Client.ShowQuestLogItemTooltip(owner, logIndex, kind, index, anchor)
  local tooltip = ResolveObject("GameTooltip")
  if not owner or not tooltip or type(logIndex) ~= "number"
      or type(tooltip.SetOwner) ~= "function"
      or type(tooltip.SetQuestLogItem) ~= "function" then
    return false
  end
  local previous = Client.GetQuestLogSelection() or 0
  Client.SelectQuestLogEntry(logIndex)
  pcall(tooltip.SetOwner, tooltip, owner, type(anchor) == "string" and anchor or "ANCHOR_RIGHT")
  pcall(tooltip.SetQuestLogItem, tooltip, kind, index)
  Client.SelectQuestLogEntry(previous)
  if type(tooltip.Show) == "function" then pcall(tooltip.Show, tooltip) end
  return true
end

-- The reward item's link, and GameTooltip's own line texts as just filled.
function Client.RewardItem(logIndex, kind, index)
  local getter = ResolveObject("GetQuestLogItemLink")
  if type(getter) ~= "function" or type(logIndex) ~= "number" then return nil end
  local previous = Client.GetQuestLogSelection() or 0
  Client.SelectQuestLogEntry(logIndex)
  local ok, link = pcall(getter, kind, index)
  Client.SelectQuestLogEntry(previous)
  if not ok or type(link) ~= "string" then return nil end
  local tooltip = ResolveObject("GameTooltip")
  local counted, count = pcall(tooltip.NumLines, tooltip)
  local lines = {}
  local i
  for i = 1, counted and tonumber(count) or 0 do
    local text = UnrealUIMobile.TooltipRegionText(ResolveObject("GameTooltipTextLeft" .. i))
    if text then
      table.insert(lines, { text = text, right = UnrealUIMobile.GearTypeText(
        UnrealUIMobile.TooltipRegionText(ResolveObject("GameTooltipTextRight" .. i))) })
    end
  end
  return link, tooltip, lines
end

function Client.ReadGameTooltipState(owner)
  local tooltip = ResolveObject("GameTooltip")
  if not tooltip then return nil, nil end
  local shown, owned = nil, nil
  if type(tooltip.IsShown) == "function" then
    local ok, value = pcall(tooltip.IsShown, tooltip)
    if ok then shown = value and true or false end
  end
  if owner and type(tooltip.IsOwned) == "function" then
    local ok, value = pcall(tooltip.IsOwned, tooltip, owner)
    if ok then owned = value and true or false end
  end
  return shown, owned
end

-- On Android a plain Hide left it on screen (UnrealQuest user report
-- 2026-11-30), so the documented reset follows when it still reads shown.
function Client.HideQuestLogItemTooltip()
  local tooltip = ResolveObject("GameTooltip")
  if not tooltip or type(tooltip.Hide) ~= "function" then return nil, nil, nil end
  local before = Client.ReadGameTooltipState()
  pcall(tooltip.Hide, tooltip)
  local afterHide = Client.ReadGameTooltipState()
  if afterHide ~= false then
    if type(tooltip.ClearLines) == "function" then pcall(tooltip.ClearLines, tooltip) end
    local parent = ResolveObject("UIParent")
    if parent and type(tooltip.SetOwner) == "function" then
      pcall(tooltip.SetOwner, tooltip, parent, "ANCHOR_NONE")
    end
    pcall(tooltip.Hide, tooltip)
  end
  return before, afterHide, Client.ReadGameTooltipState()
end

-- Touch ------------------------------------------------------------------------

function Client.GetCursorPixels()
  local read = Resolve("GetCursorPosition")
  if not read then return nil end
  local ok, x, y = pcall(read)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end

-- Cursor pixels inside a shown, unscaled frame's rectangle
-- (frames.ui_scale_frame_anchor_space_ratio).
function Client.IsCursorOnObject(frame, x, y)
  if not frame or type(x) ~= "number" or type(y) ~= "number"
      or Client.IsObjectVisible(frame) ~= true then
    return false
  end
  local scale = Read(frame, "GetEffectiveScale")
  local left, right = Read(frame, "GetLeft"), Read(frame, "GetRight")
  local top, bottom = Read(frame, "GetTop"), Read(frame, "GetBottom")
  if type(scale) ~= "number" or type(left) ~= "number" or type(right) ~= "number"
      or type(top) ~= "number" or type(bottom) ~= "number" then
    return false
  end
  return x >= left * scale and x <= right * scale and y >= bottom * scale and y <= top * scale
end

function Client.GetObjectEffectiveScale(frame)
  local scale = Read(frame, "GetEffectiveScale")
  if type(scale) ~= "number" or scale <= 0 then return nil end
  return scale
end

-- A mouse-enabled Button; taps are its clicks (mobile.touch_drag_no_mouse_events).
function Client.CreateMapDrawerButton(name, parent, level, onClick)
  if not parent then return nil end
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  if type(level) == "number" then pcall(button.SetFrameLevel, button, level) end
  pcall(button.EnableMouse, button, true)
  if type(button.RegisterForClicks) == "function" then
    pcall(button.RegisterForClicks, button, "LeftButtonUp")
  end
  if type(onClick) == "function" then
    pcall(button.SetScript, button, "OnClick", function() onClick(button) end)
  end
  -- A "...Close" button is a window's X: the pad's B glyph (padclose.lua).
  local padClose = UnrealUIMobile.padClose
  if padClose and type(name) == "string" and string.sub(name, -5) == "Close" then
    padClose.Add(button)
  end
  return button
end

-- Vertex colour: a texture's own SetAlpha darkens here
-- (rendering.texture_setalpha_darkens_not_translucent).
function Client.SetMapDrawerColor(object, color)
  if not object or type(color) ~= "table" then return false end
  local setter = object.SetVertexColor or object.SetTextColor
  if type(setter) ~= "function" then return false end
  return pcall(setter, object, color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1)
end

function Client.PlaceMapDrawerObject(object, point, relative, relativePoint, x, y, keep)
  if not object or type(object.SetPoint) ~= "function" or not relative then return false end
  if not keep and type(object.ClearAllPoints) == "function" then pcall(object.ClearAllPoints, object) end
  return pcall(object.SetPoint, object, point, relative, relativePoint or point, x or 0, y or 0)
end

-- Journal geometry and art --------------------------------------------------------
--
-- Design units of a 941-high screen times one scale, applied to every size and
-- offset rather than through SetScale, so every frame stays an unscaled
-- UIParent descendant that IsCursorOnObject can hit-test
-- (frames.scaled_frame_edge_coordinates_mixed_space). No ScrollFrame
-- (map.worldmap_zoom_scaled_canvas_unclipped): whole rows from a scroll index.
Client.MOBILE_JOURNAL = {
  DESIGN_HEIGHT = 941,
  MIN_DESIGN_WIDTH = 1500,
  ZONE_ART = MEDIA .. "Textures\\Mobile\\questjournal\\art\\",
  ZONE_ART_BOX = { 512, 128, 512, 128 },
  FALLBACK_FONT = "Fonts\\FRIZQT__.TTF",
  SLICES = {
    Tab_Normal = { 32, 32, 59, 32, 32, 64 },
    Tab_Selected = { 32, 32, 59, 32, 32, 64 },
    Section = { 19, 24, 67, 32, 32, 128 },
    Row_Normal = { 32, 32, 76, 32, 32, 128 },
    Row_Selected = { 32, 32, 80, 32, 32, 128 },
    Objective = { 22, 28, 82, 32, 32, 128 },
    Button_Gold = { 64, 64, 96, 64, 64, 128 },
    Button_Dark = { 64, 64, 96, 64, 64, 128 },
    Status_Green = { 20, 26, 57, 32, 32, 64 },
    Field = { 16, 16, 40, 16, 16, 40 },
  },
  MODERN_ART = MEDIA .. "Textures\\",
  MODERN = {
    Scroll_Up = { "modern-wow\\ui\\minimal-scrollbar-proportional", 1, 18, 1, 12, 64, 64 },
    Scroll_Down = { "modern-wow\\ui\\minimal-scrollbar-proportional", 20, 37, 1, 12, 64, 64 },
    Scroll_TrackTop = { "modern-wow\\ui\\minimal-scrollbar-proportional", 39, 47, 14, 22, 64, 64 },
    Scroll_TrackBottom = { "modern-wow\\ui\\minimal-scrollbar-proportional", 49, 57, 1, 9, 64, 64 },
    Scroll_TrackMiddle = { "modern-wow\\ui\\minimal-scrollbar-vertical", 1, 9, 0, 1, 64, 1024 },
    Scroll_ThumbTop = { "modern-wow\\ui\\minimal-scrollbar-proportional", 39, 47, 1, 9, 64, 64 },
    Scroll_ThumbBottom = { "modern-wow\\ui\\minimal-scrollbar-proportional", 40, 48, 27, 63, 64, 64 },
    Scroll_ThumbMiddle = { "modern-wow\\ui\\minimal-scrollbar-vertical", 31, 39, 1, 716, 64, 1024 },
    Field_L = { "forever-wow\\settings\\search", 227, 243, 43, 83, 256, 128 },
    Field_M = { "forever-wow\\settings\\search", 1, 225, 43, 83, 256, 128 },
    Field_R = { "forever-wow\\settings\\search", 1, 17, 85, 125, 256, 128 },
    Field_Glass = { "forever-wow\\settings\\search", 19, 43, 85, 109, 256, 128 },
  },
  -- The close button is the red X cell of modern-wow's 128RedButton sheet
  -- (mobile/uiart.lua), a section's fold mark the tracker's plus/minus glyph.
  SHARED = {
    Close = UnrealUIMobile.uiArt.CLOSE, -- mobile/uiart.lua
    Fold_Plus = { MEDIA .. "Textures\\modern-wow\\buttons\\plus-minus-button", 2, 22, 0, 22, 64, 64 },
    Fold_Minus = { MEDIA .. "Textures\\modern-wow\\buttons\\plus-minus-button", 2, 22, 24, 46, 64, 64 },
  },
  PIECES = {
    Art_Fade = { 16, 62, 16, 64 },
    Content_Tile = { 128, 64, 128, 64 },
    Description_Divider = { 512, 16, 512, 16 },
    Header_Background = { 2048, 94, 2048, 128 },
    Header_Count_Arrow = { 32, 39, 32, 64 },
    Header_Emblem = { 141, 112, 256, 128 },
    List_Tile = { 256, 128, 256, 128 },
    Menu_Abandon = { 64, 64, 64, 64 },
    Menu_Pointer = { 64, 64, 64, 64 },
    Menu_Share = { 64, 64, 64, 64 },
    More = { 95, 96, 128, 128 },
    More_Active = { 95, 96, 128, 128 },
    Objective_Target = { 58, 60, 64, 64 },
    Search = { 68, 59, 128, 64 },
    Status_Green_Check = { 53, 46, 64, 64 },
  },
  FRAME_UNIT = 0.5,
  HEADER_HEIGHT = 100,
  EMBLEM_X = 4, EMBLEM_Y = -4,
  TITLE_X = 160, TITLE_SIZE = 46,
  CLOSE_WIDTH = 84, CLOSE_HEIGHT = 79, CLOSE_RIGHT = 24, CLOSE_TOP = 12,
  COUNT_SIZE = 32, COUNT_GAP = 16,
  MARGIN = 12, PANEL_TOP = 112, PANEL_BOTTOM = 23, LEFT_WIDTH = 643, GUTTER = 10,
  TAB_TOP = 138, TAB_HEIGHT = 56, TAB_LEFT = 26, TAB_GAP = 17, TAB_SIZE = 30,
  SEARCH_WIDTH = 66, SEARCH_HEIGHT = 57, SEARCH_RIGHT = 19, SEARCH_TEXT_SIZE = 28,
  LIST_LEFT = 18, LIST_RIGHT = 35, LIST_TOP = 224, LIST_BOTTOM = 905,
  SCROLL_WIDTH = 16, SCROLL_RIGHT = 9, LIST_SCROLL_TOP = 212, LIST_SCROLL_BOTTOM = 890,
  SCROLL_ARROW_WIDTH = 34, SCROLL_ARROW_HEIGHT = 22, SCROLL_ARROW_GAP = 16,
  SCROLL_ARROW_HIT = 48, SCROLL_ARROW_DIM = 0.35,
  SCROLL_CAP = 16, SCROLL_THUMB_TOP = 16, SCROLL_THUMB_BOTTOM = 72,
  SCROLL_THUMB_FADE = 56, SCROLL_THUMB_MIN = 88,
  FIELD_HEIGHT = 46, FIELD_GLASS = 22, FIELD_GLASS_X = 18, FIELD_TEXT_X = 50,
  SECTION_HEIGHT = 60, ROW_HEIGHT = 74, ROW_SELECTED_GROW = 3, ROW_GAP = 11,
  SECTION_ICON = 42, SECTION_ICON_X = 18, SECTION_TEXT_X = 77, SECTION_SIZE = 29,
  ROW_TEXT_X = 56, ROW_SIZE = 30,
  ROW_CHECK = 30, FAILED_RIGHT = 24, FAILED_SIZE = 22,
  FOLLOW_ICON = 30, FOLLOW_GAP = 10,
  BUTTON_HEIGHT = 90, BUTTON_LEFT = 32, BUTTON_GAP = 23, TRACK_SHARE = 0.54, TRACK_SIZE = 38,
  MAP_SIZE = 34,
  CONTENT_INSET = 3, CONTENT_BOTTOM = 163,
  CONTENT_X = 35, CONTENT_RIGHT = 50, DETAIL_TOP = 140, DETAIL_BOTTOM = 762,
  DETAIL_SCROLL_RIGHT = 12, DETAIL_SCROLL_TOP = 140, DETAIL_SCROLL_BOTTOM = 755,
  -- Zone art up to the page frame's gold line: its top line 11-13 texels
  -- down, its right line 26-27 of 32 across (frameborder.lua, FRAME_UNIT).
  ZONE_ART_INSET = 7, ZONE_ART_RIGHT = 3, ZONE_ART_GAP = -2,
  ZONE_ART_FADE = 48,
  DETAIL_TITLE_SIZE = 56,
  PILL_HEIGHT = 50, PILL_CHECK = 40, PILL_CHECK_X = 14, PILL_TEXT_X = 78, PILL_PAD = 22,
  PILL_SIZE = 28, INFO_SIZE = 26, INFO_GAP = 18,
  OBJECTIVE_HEIGHT = 76, OBJECTIVE_ICON = 46, OBJECTIVE_ICON_X = 30,
  OBJECTIVE_TEXT_X = 107, OBJECTIVE_SIZE = 30, OBJECTIVE_PAD = 26,
  HEADING_SIZE = 38, HEADING_DIVIDER_GAP = 16, HEADING_DIVIDER_HEIGHT = 12,
  BODY_SIZE = 30, BLOCK_GAP = 16, PARAGRAPH_GAP = 18,
  REWARD_ICON = 44, REWARD_ROW = 54, REWARD_SIZE = 27, REWARD_TEXT_X = 58,
  BUTTON_TOP = 800, MORE_SIZE = 90, MORE_RIGHT = 25,
  MENU_WIDTH = 400, MENU_MAX_WIDTH = 620, MENU_ITEM = 76, MENU_PAD = 14, MENU_GAP = 2,
  MENU_SIZE = 32, MENU_ICON = 64, MENU_ICON_LEFT = 19, MENU_TEXT_X = 106, MENU_TEXT_PAD = 20,
  MENU_RULE_INSET = 10, MENU_RULE_HEIGHT = 2,
  MENU_POINTER = 64, MENU_POINTER_OVERLAP = 19,
  MENU_LIFT = 14,
  EMPTY_SIZE = 30,
  COLOR = {
    cream = { 0.96, 0.92, 0.84 },
    heading = { 0.95, 0.74, 0.36 },
    tabSelected = { 1, 0.9, 0.62 },
    tab = { 0.86, 0.82, 0.74 },
    section = { 0.92, 0.88, 0.80 },
    muted = { 0.66, 0.62, 0.54 },
    done = { 0.45, 0.85, 0.40 },
    failed = { 0.95, 0.32, 0.25 },
    dark = { 0.20, 0.12, 0.04 },
    danger = { 1, 0.45, 0.35 },
    rule = { 0.45, 0.34, 0.19 },
  },
}

-- UIParent units per design unit, and the screen in design units.
function Client.GetMobileJournalScale()
  local spec = Client.MOBILE_JOURNAL
  local parent = ResolveObject("UIParent")
  local width, height
  local left, right = Read(parent, "GetLeft"), Read(parent, "GetRight")
  local top, bottom = Read(parent, "GetTop"), Read(parent, "GetBottom")
  if type(left) == "number" and type(right) == "number" and type(top) == "number"
      and type(bottom) == "number" and right > left and top > bottom then
    width, height = right - left, top - bottom
  else
    width, height = Read(parent, "GetWidth"), Read(parent, "GetHeight")
  end
  if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then
    return nil
  end
  local scale = height / spec.DESIGN_HEIGHT
  if width / scale < spec.MIN_DESIGN_WIDTH then scale = width / spec.MIN_DESIGN_WIDTH end
  return scale, width / scale, height / scale
end

-- The fullscreen root at FULLSCREEN_DIALOG: at HIGH the client's own HUD
-- buttons drew over it (UnrealQuest user screenshot 2026-11-29).
function Client.CreateMobileJournal(name)
  local parent = ResolveObject("UIParent")
  if not parent or type(name) ~= "string" then return nil end
  local ok, frame = pcall(CreateFrame, "Frame", name, parent)
  if not ok or not frame then return nil end
  pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG")
  if type(frame.SetToplevel) == "function" then pcall(frame.SetToplevel, frame, true) end
  pcall(frame.EnableMouse, frame, true)
  pcall(frame.SetAllPoints, frame, parent)
  pcall(frame.Hide, frame)
  -- The full screen chat hides these by name (mobile/chat.lua).
  UnrealUIMobile.windowNames = UnrealUIMobile.windowNames or {}
  UnrealUIMobile.windowNames[name] = true
  return frame
end

function Client.CreateMobileJournalPanel(name, parent, raise)
  if not parent then return nil end
  local ok, frame = pcall(CreateFrame, "Frame", name, parent)
  if not ok or not frame then return nil end
  if type(raise) == "number" then
    local levelOk, level = pcall(parent.GetFrameLevel, parent)
    if levelOk and type(level) == "number" then pcall(frame.SetFrameLevel, frame, level + raise) end
  end
  return frame
end

function Client.GetMobileJournalCoords(piece)
  local spec = Client.MOBILE_JOURNAL
  local cell = spec.MODERN[piece] or spec.SHARED[piece]
  if cell then
    return { cell[2] / cell[6], cell[3] / cell[6], cell[4] / cell[7], cell[5] / cell[7] }
  end
  local box = spec.PIECES[piece]
  if box then return { 0, box[1] / box[3], 0, box[2] / box[4] } end
  local family, part
  local _, _, head, tail = string.find(piece, "^(.*)_([^_]*)$")
  if head then family, part = head, tail end
  local slice = family and spec.SLICES[family]
  if not slice then return { 0, 1, 0, 1 } end
  local bottom = slice[3] / slice[6]
  if part == "L" then return { 0, slice[1] / slice[4], 0, bottom } end
  if part == "R" then return { 0, slice[2] / slice[5], 0, bottom } end
  return { 0, 1, 0, bottom }
end

function Client.AddMobileJournalArt(owner, layer, piece)
  if not owner or type(owner.CreateTexture) ~= "function" then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  Client.SetMobileJournalArt(texture, piece)
  return texture
end

function Client.SetMobileJournalArt(texture, piece)
  if not texture or type(texture.SetTexture) ~= "function" or type(piece) ~= "string" then
    return false
  end
  if texture.uuiJournalPiece ~= piece then
    local spec = Client.MOBILE_JOURNAL
    local cell, shared = spec.MODERN[piece], spec.SHARED[piece]
    local path = UnrealUIMobile.uiArt.Path(piece) -- mobile/uiart.lua
    if cell then
      path = spec.MODERN_ART .. cell[1]
    elseif shared then
      path = shared[1]
    end
    pcall(texture.SetTexture, texture, path)
    local coords = Client.GetMobileJournalCoords(piece)
    pcall(texture.SetTexCoord, texture, coords[1], coords[2], coords[3], coords[4])
    texture.uuiJournalPiece = piece
  end
  return true
end

-- Category art cropped to `width` x `height` rather than stretched: a box
-- narrower than the art drops its (faded) left, a wider one top and bottom.
function Client.SetMobileJournalZoneArt(texture, slug, width, height)
  if not texture or type(texture.SetTexture) ~= "function" then return false end
  if type(slug) ~= "string" or slug == "" then return Client.HideObject(texture) end
  local spec = Client.MOBILE_JOURNAL
  local box = spec.ZONE_ART_BOX
  local left, top, bottom = 0, 0, 1
  if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
    local aspect = box[1] / box[2]
    local ratio = width / height
    if ratio < aspect then
      left = 1 - ratio / aspect
    else
      top = (1 - aspect / ratio) / 2
      bottom = 1 - top
    end
  end
  local shape = slug .. ":" .. left .. ":" .. top
  if texture.uuiJournalPiece ~= shape then
    if texture.uuiJournalSlug ~= slug then
      pcall(texture.SetTexture, texture, spec.ZONE_ART .. slug)
      texture.uuiJournalSlug = slug
    end
    pcall(texture.SetTexCoord, texture, left * box[1] / box[3], box[1] / box[3],
          top * box[2] / box[4], bottom * box[2] / box[4])
    texture.uuiJournalPiece = shape
  end
  return Client.ShowObject(texture)
end

function Client.SetMobileJournalIcon(texture, path, whole)
  if not texture or type(texture.SetTexture) ~= "function" then return false end
  if type(path) ~= "string" or path == "" then return Client.HideObject(texture) end
  if texture.uuiJournalPiece ~= path then
    pcall(texture.SetTexture, texture, path)
    local trim = whole and 0 or 0.07
    pcall(texture.SetTexCoord, texture, trim, 1 - trim, trim, 1 - trim)
    texture.uuiJournalPiece = path
  end
  return Client.ShowObject(texture)
end

function Client.AddMobileJournalRule(owner, color)
  local texture = Client.AddMobileJournalArt(owner, "ARTWORK", nil)
  if texture then
    pcall(texture.SetTexture, texture, WHITE)
    Client.SetMapDrawerColor(texture, color)
  end
  return texture
end

function Client.RaiseMobileJournal(frame)
  if not frame or type(frame.Raise) ~= "function" then return false end
  return pcall(frame.Raise, frame) and true or false
end

function Client.RaiseMobileJournalObject(object, parent, raise)
  if not object or not parent then return false end
  local ok, level = pcall(parent.GetFrameLevel, parent)
  if not ok or type(level) ~= "number" then return false end
  return pcall(object.SetFrameLevel, object, level + raise) and true or false
end

function Client.BuildMobileJournalSlices(owner, layer, family)
  return {
    L = Client.AddMobileJournalArt(owner, layer, family .. "_L"),
    M = Client.AddMobileJournalArt(owner, layer, family .. "_M"),
    R = Client.AddMobileJournalArt(owner, layer, family .. "_R"),
    family = family,
  }
end

function Client.SetMobileJournalSlicesFamily(slices, family)
  if not slices or slices.family == family then return false end
  Client.SetMobileJournalArt(slices.L, family .. "_L")
  Client.SetMobileJournalArt(slices.M, family .. "_M")
  Client.SetMobileJournalArt(slices.R, family .. "_R")
  slices.family = family
  return true
end

-- The ends keep the art's aspect at `unitHeight`; the middle stretches.
function Client.PlaceMobileJournalSlices(slices, target, unitHeight)
  local spec = slices and Client.MOBILE_JOURNAL.SLICES[slices.family]
  if not spec or not target or type(unitHeight) ~= "number" or unitHeight <= 0 then return false end
  local ratio = unitHeight / spec[3]
  local function Pin(texture, side, width)
    if not texture then return end
    pcall(texture.ClearAllPoints, texture)
    pcall(texture.SetPoint, texture, "TOP" .. side, target, "TOP" .. side, 0, 0)
    pcall(texture.SetPoint, texture, "BOTTOM" .. side, target, "BOTTOM" .. side, 0, 0)
    Client.SetObjectSize(texture, width)
  end
  Pin(slices.L, "LEFT", spec[1] * ratio)
  Pin(slices.R, "RIGHT", spec[2] * ratio)
  local middle = slices.M
  if middle and slices.L and slices.R then
    pcall(middle.ClearAllPoints, middle)
    pcall(middle.SetPoint, middle, "TOPLEFT", slices.L, "TOPRIGHT", 0, 0)
    pcall(middle.SetPoint, middle, "BOTTOMRIGHT", slices.R, "BOTTOMLEFT", 0, 0)
  end
  return true
end

-- The panels' bronze frame border (mobile/frameborder.lua, the one art set
-- of every mobile frame border) and an optional fill tile.
function Client.BuildMobileJournalFrame(owner, layer, fill)
  local parts = UnrealUIMobile.frameBorder.Build(owner, layer)
  if fill then parts.fill = Client.AddMobileJournalArt(owner, "BACKGROUND", fill) end
  return parts
end

function Client.LayMobileJournalFrame(parts, target, unit)
  if not parts or not target or type(unit) ~= "number" then return false end
  local border = UnrealUIMobile.frameBorder
  if parts.fill then
    local inset = border.FILL_INSET * unit
    pcall(parts.fill.ClearAllPoints, parts.fill)
    pcall(parts.fill.SetPoint, parts.fill, "TOPLEFT", target, "TOPLEFT", inset, -inset)
    pcall(parts.fill.SetPoint, parts.fill, "BOTTOMRIGHT", target, "BOTTOMRIGHT", -inset, inset)
  end
  return border.Lay(parts, target, unit)
end

-- Labels -----------------------------------------------------------------------

function Client.AddMobileJournalLabel(owner, template)
  if not owner or type(owner.CreateFontString) ~= "function" then return nil end
  local ok, label = pcall(owner.CreateFontString, owner, nil, "OVERLAY", template or "GameFontHighlight")
  if not ok or not label then ok, label = pcall(owner.CreateFontString, owner, nil, "OVERLAY") end
  if not ok or not label then return nil end
  pcall(label.SetJustifyH, label, "LEFT")
  pcall(label.SetShadowOffset, label, 1, -1)
  return label
end

-- The template's own face at `height`: FontString:SetFont first, then a named
-- Font of its own (fonts.setfont_silent_failure).
function Client.SizeMobileJournalLabel(label, height)
  if not label or type(height) ~= "number" or height <= 0 then return false end
  height = math.floor(height + 0.5)
  if height < 6 then height = 6 end
  if label.uuiFaceHeight == height then return true end
  local path = label.uuiFacePath
  if not path then
    path = Client.MOBILE_JOURNAL.FALLBACK_FONT
    local ok, readPath = pcall(label.GetFont, label)
    if ok and type(readPath) == "string" and string.find(string.lower(readPath), "^fonts[\\/]") then
      path = readPath
    end
    label.uuiFacePath = path
  end
  if type(label.SetFont) == "function" and not label.uuiNoShadow then
    local ok, accepted = pcall(label.SetFont, label, path, height)
    if ok and accepted ~= false then
      label.uuiFaceHeight = height
      return true
    end
  end
  if type(CreateFont) ~= "function" or type(label.SetFontObject) ~= "function" then return false end
  local font = label.uuiJournalFont
  if not font then
    local spec = Client.MOBILE_JOURNAL
    spec.fontCount = (spec.fontCount or 0) + 1
    local ok, created = pcall(CreateFont, "UnrealUIQuestJournalFont" .. spec.fontCount)
    if not ok or not created then return false end
    font = created
    label.uuiJournalFont = font
  end
  if not pcall(font.SetFont, font, path, height) then return false end
  if label.uuiNoShadow then
    pcall(font.SetShadowOffset, font, 0, 0)
    -- A fresh Font draws uncoloured text black (chat.private_font_default_colour_black).
    pcall(font.SetTextColor, font, 1, 1, 1)
  end
  if not pcall(label.SetFontObject, label, font) then return false end
  label.uuiFaceHeight = height
  return true
end

-- Only a private stock-path Font is verified to drop the shadow
-- (chat.native_private_font_removes_shadow).
function Client.ClearMobileJournalLabelShadow(label)
  if not label then return false end
  label.uuiNoShadow = true
  label.uuiFaceHeight = nil
  pcall(label.SetShadowOffset, label, 0, 0)
  if not pcall(label.SetShadowColor, label, 0, 0, 0, 0) then
    pcall(label.SetShadowColor, label, 0, 0, 0)
  end
  return true
end

function Client.TrimMobileJournalText(text, last)
  local index = last
  while index > 1 do
    local byte = string.byte(text, index)
    if not byte or byte < 128 or byte >= 192 then break end
    index = index - 1
  end
  return string.sub(text, 1, index - 1)
end

-- One line within `limit`, cut with "..."; the label is narrowed to the drawn
-- text (GetStringWidth clamps to SetWidth,
-- widgets.fontstring_stringwidth_clamped_by_setwidth). Returns the width.
function Client.FitMobileJournalLabel(label, text, limit)
  if not label or type(label.SetText) ~= "function" then return 0 end
  text = type(text) == "string" and text or ""
  if type(label.SetWordWrap) == "function" then pcall(label.SetWordWrap, label, false) end
  limit = type(limit) == "number" and limit > 0 and limit or 100
  Client.SetObjectSize(label, limit * 4)
  local function Measure(value)
    pcall(label.SetText, label, value)
    local width = Read(label, "GetStringWidth")
    return type(width) == "number" and width or 0
  end
  local fit = limit * 0.94
  local width = Measure(text)
  if width > fit then
    local shown, guard = text, 0
    while string.len(shown) > 0 and width > fit and guard < 200 do
      shown = Client.TrimMobileJournalText(shown, string.len(shown))
      width = Measure(shown .. "...")
      guard = guard + 1
    end
    text = shown .. "..."
    width = Measure(text)
  end
  local drawn = math.ceil(width) + 4
  if drawn > limit then drawn = limit end
  Client.SetObjectSize(label, drawn)
  return drawn
end

function Client.WrapMobileJournalLabel(label, text, width)
  if not label or type(label.SetText) ~= "function" then return 0 end
  if type(label.SetWordWrap) == "function" then pcall(label.SetWordWrap, label, true) end
  Client.SetObjectSize(label, width)
  pcall(label.SetText, label, type(text) == "string" and text or "")
  local height = Read(label, "GetHeight")
  return type(height) == "number" and height or 0
end

-- Search field: a scriptless EditBox, the one shape measured safe
-- (widgets.editbox_minimal_search.v1; a scripted one crashed,
-- widgets.editbox_focus_crash). Its text is polled.
function Client.CreateMobileJournalSearchBox(parent, name)
  if not parent or type(name) ~= "string" then return nil end
  local ok, box = pcall(CreateFrame, "EditBox", name, parent)
  if not ok or not box then return nil end
  pcall(box.SetAutoFocus, box, false)
  pcall(box.SetJustifyH, box, "LEFT")
  pcall(box.SetTextColor, box, 0.96, 0.92, 0.84)
  pcall(box.SetText, box, "")
  local template = ResolveObject("GameFontHighlight")
  if template then pcall(box.SetFontObject, box, template) end
  -- `parent` is the field's drawn bed: the pad glow wraps it (padglow.lua).
  box.uuiPadArt = parent
  return box
end

function Client.SizeMobileJournalSearchBox(box, height)
  if not box or type(CreateFont) ~= "function" or type(box.SetFontObject) ~= "function" then
    return false
  end
  height = math.floor(height + 0.5)
  if box.uuiFaceHeight == height then return true end
  local path = Client.MOBILE_JOURNAL.FALLBACK_FONT
  local template = ResolveObject("GameFontHighlight")
  if template and type(template.GetFont) == "function" then
    local readOk, readPath = pcall(template.GetFont, template)
    if readOk and type(readPath) == "string" and string.find(string.lower(readPath), "^fonts[\\/]") then
      path = readPath
    end
  end
  local font = box.uuiJournalFont
  if not font then
    local ok, created = pcall(CreateFont, "UnrealUIQuestJournalSearchFont")
    if not ok or not created then return false end
    font = created
    box.uuiJournalFont = font
  end
  if not pcall(font.SetFont, font, path, height) then return false end
  pcall(font.SetJustifyH, font, "LEFT")
  pcall(font.SetJustifyV, font, "TOP")
  pcall(box.SetFontObject, box, font)
  -- The font object brings its own justification (centred both ways, user
  -- screenshot 2026-12-04), so it is set again after it. The line then sits
  -- at the top of the box, MIDDLE asked or not (second screenshot), so
  -- callers lower the box (Client.GetMobileJournalSearchTop).
  pcall(box.SetJustifyH, box, "LEFT")
  pcall(box.SetJustifyV, box, "TOP")
  pcall(box.SetTextColor, box, 0.96, 0.92, 0.84)
  box.uuiFaceHeight = height
  return true
end

-- How far under its bed's top a search box starts, so that its line is
-- centred in the bed: a capital's middle is drawn 0.39 of the text size under
-- the box's top (measured on that screenshot). The box runs to the bed's
-- bottom, so a tap under the line still lands on it. Design units.
function Client.GetMobileJournalSearchTop(field, textSize)
  return field / 2 - textSize * 0.39
end

function Client.GetMobileJournalSearchText(box)
  local text = Read(box, "GetText")
  return type(text) == "string" and text or ""
end

function Client.ResetMobileJournalSearch(box)
  if not box then return false end
  pcall(box.SetText, box, "")
  pcall(box.ClearFocus, box)
  return true
end

-- The stock Quest Log, for the takeover --------------------------------------------

function Client.IsNativeQuestLogShown()
  local frame = ResolveObject("QuestLogFrame")
  return Read(frame, "IsShown") and true or false
end

function Client.HideNativeQuestLog()
  local frame = ResolveObject("QuestLogFrame")
  if not frame then return false end
  if Resolve("HideUIPanel") then
    local ok = Call1("HideUIPanel", frame)
    if ok and not Client.IsNativeQuestLogShown() then return true end
  end
  return Client.HideObject(frame)
end

-- Runs `handler` inside QuestLogFrame's own OnShow, after the stock one, so
-- the journal is up before that window's first frame. An accelerator: the
-- closed poll stays (OnShow does not re-fire for a log left open across a
-- reload, questlog.onshow_does_not_refire_across_reload_while_open).
function Client.AddQuestLogShowHandler(handler)
  local frame = ResolveObject("QuestLogFrame")
  if not frame or type(handler) ~= "function" or frame.uuiJournalShowHooked then return false end
  local okGet, previous = pcall(frame.GetScript, frame, "OnShow")
  if not okGet then return false end
  local okSet = pcall(frame.SetScript, frame, "OnShow", function()
    if type(previous) == "function" then previous() end
    pcall(handler)
  end)
  frame.uuiJournalShowHooked = okSet and true or nil
  return okSet
end

-- Invisible for the tick between its show and HideNativeQuestLog: hiding it
-- inside its own OnShow would re-enter ShowUIPanel.
function Client.SetNativeQuestLogConcealed(concealed)
  local frame = ResolveObject("QuestLogFrame")
  if not frame or type(frame.SetAlpha) ~= "function" then return false end
  if concealed then
    if not frame.uuiJournalAlpha then frame.uuiJournalAlpha = Read(frame, "GetAlpha") or 1 end
    return pcall(frame.SetAlpha, frame, 0) and true or false
  end
  local alpha = frame.uuiJournalAlpha
  if not alpha then return true end
  frame.uuiJournalAlpha = nil
  return pcall(frame.SetAlpha, frame, alpha) and true or false
end

-- Draws each texture once on one nearly transparent pixel so its file is
-- loaded before the journal opens. Hide the returned frame once drawn.
function Client.PrewarmTextures(paths)
  local parent = ResolveObject("UIParent")
  if not parent or type(paths) ~= "table" then return nil end
  local ok, frame = pcall(CreateFrame, "Frame", nil, parent)
  if not ok or not frame then return nil end
  Client.SetObjectSize(frame, 1, 1)
  pcall(frame.SetPoint, frame, "BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
  pcall(frame.EnableMouse, frame, false)
  local index = 1
  while paths[index] do
    local created, texture = pcall(frame.CreateTexture, frame, nil, "BACKGROUND")
    if created and texture then
      pcall(texture.SetTexture, texture, paths[index])
      pcall(texture.SetVertexColor, texture, 1, 1, 1, 0.01)
      pcall(texture.SetAllPoints, texture, frame)
    end
    index = index + 1
  end
  Client.ShowObject(frame)
  return frame
end

function Client.GetMobileJournalTextures(slug)
  local spec = Client.MOBILE_JOURNAL
  local paths = {}
  local pieces = { "Header_Background", "Section_M", "List_Tile" }
  local index = 1
  while pieces[index] do
    paths[index] = UnrealUIMobile.uiArt.Path(pieces[index])
    index = index + 1
  end
  if type(slug) == "string" and slug ~= "" then paths[index] = spec.ZONE_ART .. slug end
  return paths
end

-- Quest model ------------------------------------------------------------------------
--
-- The journal's stand-in for UnrealQuest's QuestState: the quest log in log
-- order, each quest { index, title, titleKey, level, zone (its header),
-- isComplete (1 done, -1 failed), objectives }. A quest keeps its table across
-- reads (by titleKey), as the journal compares quests by identity. Read again
-- when a quest-log event marked it dirty, or after READ_INTERVAL.

local Model = { dirty = true, quests = {}, byKey = {}, readAt = nil }
QJ.Model = Model
Model.READ_INTERVAL = 2

local function FoldKey(text)
  if type(text) ~= "string" then return nil end
  local key = string.gsub(text, "[^0-9A-Za-z\128-\255]", "")
  key = string.gsub(key, "[A-Z]", function(letter) return string.char(string.byte(letter) + 32) end)
  if key == "" then return nil end
  return key
end
Model.FoldKey = FoldKey

function Model.Read()
  local ok, total = Call0("GetNumQuestLogEntries")
  if not ok or type(total) ~= "number" then total = 0 end
  local quests, byKey = {}, {}
  local zone, collapsed = nil, false
  local index = 1
  while index <= total do
    local title, level, questTag, isHeader, isCollapsed, isComplete = Client.GetQuestLogEntry(index)
    if title then
      if isHeader then
        zone = title
        if isCollapsed then collapsed = true end
      else
        local key = FoldKey(title)
        if key and not byKey[key] then
          local quest = Model.byKey[key] or {}
          quest.index = index
          quest.title = title
          quest.titleKey = key
          quest.level = type(level) == "number" and level or nil
          quest.questTag = questTag
          quest.zone = zone
          quest.isComplete = isComplete
          quest.objectives = Client.GetQuestLogObjectives(index)
          byKey[key] = quest
          table.insert(quests, quest)
        end
      end
    end
    index = index + 1
  end
  Model.quests, Model.byKey = quests, byKey
  Model.dirty = false
  Model.readAt = Client.Now() or 0
  -- A folded header hides its quests from the log; the journal folds its own.
  if collapsed then Call1("ExpandQuestHeader", 0) end
  return quests
end

function Model.GetOrderedQuests()
  local now = Client.Now() or 0
  if Model.dirty or not Model.readAt or now - Model.readAt >= Model.READ_INTERVAL then
    Model.Read()
  end
  return Model.quests
end

-- From the last read: a lookup never reads again mid-pass.
function Model.GetQuest(key)
  return key and Model.byKey[key] or nil
end

-- The Zone tab: quests under the header naming the player's zone.
function Model.GetCurrentZoneTest()
  local names = {}
  local readers = { "GetRealZoneText", "GetZoneText" }
  local index = 1
  while readers[index] do
    local ok, value = Call0(readers[index])
    local key = ok and FoldKey(value)
    if key then names[key] = true end
    index = index + 1
  end
  return function(quest)
    local key = FoldKey(quest.zone)
    return key and names[key] and true or false
  end
end
