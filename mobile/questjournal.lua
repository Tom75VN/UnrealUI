-- unrealUI :: mobile/questjournal.lua
--
-- Mobile client: UnrealQuest's fullscreen quest journal, for a session
-- without UnrealQuest. That addon draws this same journal itself when it is
-- loaded, so this file stays idle whenever the UnrealQuest global exists.
--
-- Ported from UnrealQuest's Quest/MobileJournal.lua, same layout, art and
-- touch rules; its helpers are mobile/questjournalclient.lua. Kept: All / Zone
-- tabs, search, the list by quest-log header, the quest page (objectives,
-- description, rewards with tooltips, category art) and the "..." menu (Link
-- in Chat, Share, Abandon). Left out, they need UnrealQuest's data: Follow
-- Quest, Show on Map, the followed-quest mark and gear advice.
--
-- It takes over the stock Quest Log as UnrealQuest does: concealed inside its
-- own OnShow, hidden on the next tick, the journal shown in its place.
--
-- Taps are the Buttons' own clicks (a still tap fires OnClick,
-- mobile.touch_drag_no_mouse_events). A drag fires nothing: it is read from
-- the cursor on the journal's own ticker while it is open. The list and the
-- quest page are clipped and scrolled by finger with a glide
-- (mobile/scroll.lua); the zone art stays put and fades as the page moves.

if not UnrealUIMobile then return end

local QJ = UnrealUIMobile.questJournal
if not QJ or not QJ.Client then return end
local Client = QJ.Client
local MobileJournal = {}
QJ.journal = MobileJournal

local NAME = "UnrealUIQuestJournal"
-- Closed: the stock Quest Log is looked for this often. Open: every tick
-- (touch reading), the layout at most every REFRESH_INTERVAL unless a tap or
-- a model change asks sooner.
local CLOSED_INTERVAL = 0.15
local REFRESH_INTERVAL = 0.25
-- Seconds after activation the closed journal is built, and how long its
-- texture loader stays up after that.
local PREBUILD_DELAY = 2
local PREWARM_SECONDS = 2
-- The quest page's description and rewards are read again this often.
local DETAIL_READ_INTERVAL = 2
-- Touch reading, the values of UnrealQuest's journal and map drawer.
local TOUCH_GAP = 0.2
-- Design units an arrow tap moves the quest page, and scrolled off the top
-- over which the zone art fades out.
local DETAIL_STEP = 64
local ZONE_ART_SCROLL_FADE = 150
-- Cursor travel (screen pixels) from where a reward tooltip opened that
-- counts as the next touch and closes it.
local TIP_SLOP = 12
-- How long Abandon waits for its confirming second tap.
local CONFIRM_TIME = 4
-- Items listed per reward group, laid out this many to a row with this
-- design-unit gap between the columns.
local MAX_REWARDS = 6
local REWARD_COLUMNS = 2
local REWARD_COLUMN_GAP = 24
local TABS = { "all", "zone" }
local BLOCK_KINDS = { "title", "status", "objective", "heading", "text", "reward", "money" }

MobileJournal.active = false
MobileJournal.built = false
MobileJournal.buildFailed = false
MobileJournal.shown = false
MobileJournal.tab = "all"
MobileJournal.searching = false
MobileJournal.searchText = ""
MobileJournal.selectedKey = nil
MobileJournal.revealKey = nil
-- Folded quest-log headers, by header text, for the session.
MobileJournal.collapsed = {}
MobileJournal.menuOpen = false
MobileJournal.confirmUntil = nil
MobileJournal.dirty = false
MobileJournal.signature = nil
MobileJournal.taps = 0
-- The reward tooltip a tap opened: { owner, key, touch, x, y }, or nil.
MobileJournal.rewardTip = nil
MobileJournal.opens = 0
MobileJournal.takeovers = 0

-- Strings: mobile/questjournallocale.lua; a format argument is filled here.
local function L(key, a, b)
    local text = UnrealUIMobile.L(key)
    if a ~= nil then
        local ok, value = pcall(string.format, text, a, b)
        if ok then
            text = value
        end
    end
    return text
end

local function Trim(text)
    if type(text) ~= "string" then
        return nil
    end
    return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

-- UnrealQuest's FoldName: ASCII letters and digits lowered, every non-ASCII
-- byte kept (string.lower is not UTF-8 safe here), the rest dropped.
local function NameKey(text)
    if type(text) ~= "string" then
        return nil
    end
    local key = string.gsub(text, "[^0-9A-Za-z\128-\255]", "")
    key = string.gsub(key, "[A-Z]", function(letter) return string.char(string.byte(letter) + 32) end)
    if key == "" then
        return nil
    end
    return key
end

local function Spec()
    return Client.MOBILE_JOURNAL
end

local function Color(name)
    return Client.MOBILE_JOURNAL.COLOR[name]
end

-- Design units to UIParent units.
local function S(value)
    return value * (MobileJournal.s or 1)
end

local function QuestTitle(quest)
    return quest.title or "?"
end

local function LevelTitle(quest)
    if type(quest.level) == "number" and quest.level > 0 then
        return "[" .. quest.level .. "] " .. QuestTitle(quest)
    end
    return QuestTitle(quest)
end

-- Without UnrealQuest's followed quest, the row's target mark shows a quest
-- on the client's watch list (the stock Track), read at the model's index.
local function IsFollowed(quest)
    return quest and Client.IsQuestLogEntryWatched(quest.index) or false
end

-- The quest's log row when the model's index still points at it (the index
-- can be one poll stale after an accept or a turn-in), else nil.
local function LiveIndex(quest)
    local index = quest and quest.index
    if type(index) ~= "number" then
        return nil
    end
    local title = Client.GetQuestLogEntry(index)
    if title and NameKey(title) == quest.titleKey then
        return index
    end
    return nil
end

local function Paint(object, color)
    if object and color then
        Client.SetMapDrawerColor(object, color)
    end
end

local function Show(object, shown)
    if shown then
        Client.ShowObject(object)
    else
        Client.HideObject(object)
    end
end

-- TOPLEFT of `object` at design (x, y) from the screen's top-left; a size
-- given in design units.
local function At(object, x, y, width, height, owner)
    if not object then
        return
    end
    owner = owner or MobileJournal.root
    Client.PlaceMapDrawerObject(object, "TOPLEFT", owner, "TOPLEFT", S(x), -S(y))
    if width or height then
        Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
    end
end

-- `object`'s `point` on `relative`'s `relativePoint`, design offsets.
local function Pin(object, point, relative, relativePoint, x, y)
    if object and relative then
        Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
    end
end

-- `object` over the whole of `target`.
local function Cover(object, target)
    if object and target then
        Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
        Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
    end
end

local function Label(owner, template)
    return Client.AddMobileJournalLabel(owner, template)
end

-- One line of `text` at `size` within `limit` design units; returns the
-- drawn width in design units.
local function Fit(label, text, size, limit, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local width = Client.FitMobileJournalLabel(label, text, S(limit))
    Paint(label, color)
    return width / (MobileJournal.s or 1)
end

-- Wrapped `text` at `size` and `width`; returns its height in design units.
local function Wrap(label, text, size, width, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local height = Client.WrapMobileJournalLabel(label, text, S(width))
    Paint(label, color)
    return height / (MobileJournal.s or 1)
end

-- Taps ---------------------------------------------------------------------------

local function OnTap(button)
    MobileJournal:OnTap(button)
end

-- "kind:index" of a reward row's item, nil for none (defined with the tooltip).
local RewardKey

local function Button(name, parent)
    return Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
end

function MobileJournal:OnTap(button)
    local action = button and button.uuiAction
    if not action or not self.shown then
        return
    end
    local subject = button.uuiSubject
    self.taps = self.taps + 1
    local now = Client.Now() or 0
    -- The tap's landing becomes the current touch first (the driver may not
    -- have read it yet), so a tooltip this tap opens belongs to it.
    self:StepTouch(now)
    -- Any tap closes an open reward tooltip; a tap on its own row only that.
    local open = self.rewardTip
    if open then
        self:HideRewardTooltip("tap " .. action)
    end
    if action == "tipdismiss" then
        return
    end
    if action == "reward" then
        if self.detailPage:TapBlocked() then
            return
        end
        if not open or open.owner ~= button or open.key ~= RewardKey(subject) then
            self:ShowRewardTooltip(button, subject)
        end
        return
    end
    if action ~= "abandon" then
        self.confirmUntil = nil
    end
    if action == "close" then
        self:Close()
        return
    elseif action == "tab" then
        self.tab = subject
        self.questList:Reset()
    elseif action == "search" then
        self:SetSearching(not self.searching)
    elseif action == "fold" then
        if self.questList:TapBlocked() then
            return
        end
        self.collapsed[subject] = not self.collapsed[subject] or nil
    elseif action == "select" then
        if self.questList:TapBlocked() then
            return
        end
        if subject and subject.titleKey ~= self.selectedKey then
            self.selectedKey = subject.titleKey
            self.detailPage:Reset()
        end
        self.menuOpen = false
    elseif action == "dismiss" then
        self.menuOpen = false
    elseif action == "more" then
        self.menuOpen = not self.menuOpen
    elseif action == "scroll" then
        self:StepScroll(subject)
    else
        self:RunQuestAction(action, self:GetSelectedQuest(), now)
        if not self.shown then
            return
        end
    end
    self.dirty = true
    self:Refresh()
end

-- Reward tooltip -----------------------------------------------------------------

RewardKey = function(block)
    if not block or not block.itemKind or not block.itemIndex then
        return nil
    end
    return block.itemKind .. ":" .. block.itemIndex
end

-- The item's tooltip above its row (ANCHOR_TOPLEFT: the row spans the page,
-- the default ANCHOR_RIGHT would put it off the screen's right edge), with the
-- worn item beside it (compare.lua); the desktop log's price is not on mobile.
function MobileJournal:ShowRewardTooltip(button, block)
    local key = RewardKey(block)
    local index = LiveIndex(self:GetSelectedQuest())
    if not key or not index then
        return false
    end
    if not Client.ShowQuestLogItemTooltip(button, index, block.itemKind, block.itemIndex, "ANCHOR_TOPLEFT") then
        return false
    end
    local compare = UnrealUIMobile.compare and UnrealUIMobile.compare.panel
    if compare then
        local link, tooltip, lines = Client.RewardItem(index, block.itemKind, block.itemIndex)
        compare.Show(tooltip, link, lines)
    end
    local x, y = Client.GetCursorPixels()
    self.rewardTip = { owner = button, key = key, touch = self.touch, x = x, y = y }
    if self.tipCatcher then
        Client.ShowObject(self.tipCatcher)
    end
    return true
end

-- Whether the next touch has come since the tooltip opened: the cursor left
-- the opening tap's spot (a tap elsewhere or a drag; the cursor follows the
-- finger, mobile.touch_drag_no_mouse_events), or the driver read a new touch.
function MobileJournal:IsRewardTipTouched()
    local open = self.rewardTip
    if not open then
        return false
    end
    if self.touch ~= open.touch then
        return true
    end
    local x, y = Client.GetCursorPixels()
    if not x or not open.x then
        return false
    end
    return math.abs(x - open.x) > TIP_SLOP or math.abs(y - open.y) > TIP_SLOP
end

function MobileJournal:HideRewardTooltip(reason)
    local open = self.rewardTip
    if not open then
        return
    end
    self.rewardTip = nil
    if self.tipCatcher then
        Client.HideObject(self.tipCatcher)
    end
    local compare = UnrealUIMobile.compare and UnrealUIMobile.compare.panel
    if compare then
        compare.Hide()
    end
    -- No owner check: the tooltip is ours while rewardTip is set.
    local before, afterHide, final = Client.HideQuestLogItemTooltip()
    self.rewardTipCloses = (self.rewardTipCloses or 0) + 1
end

function MobileJournal:RunQuestAction(action, quest, now)
    if not quest then
        return
    end
    if action == "track" then
        -- The stock Quest Log's Track button: the client's own watch list,
        -- drawn by its quest watch panel.
        local index = LiveIndex(quest)
        if index then
            Client.ToggleQuestLogWatch(index)
        end
        self.menuOpen = false
    elseif action == "link" then
        -- The journal covers the chat input, so it closes first.
        self:Close()
        Client.InsertChatText("[" .. (quest.title or QuestTitle(quest)) .. "]")
    elseif action == "share" then
        local index = LiveIndex(quest)
        if index then
            Client.ShareQuestLogEntry(index)
        end
        self.menuOpen = false
    elseif action == "abandon" then
        if not self.confirmUntil or now >= self.confirmUntil then
            self.confirmUntil = now + CONFIRM_TIME
            return
        end
        self.confirmUntil = nil
        self.menuOpen = false
        local index = LiveIndex(quest)
        if index and Client.AbandonQuestLogEntry(index) then
            self.selectedKey = nil
            self.detailPage:Reset()
            self.detailCache = nil
        end
    end
end

-- Search ---------------------------------------------------------------------------

function MobileJournal:SetSearching(searching)
    self.searching = searching and true or false
    self.searchText = ""
    self.questList:Reset()
    if not self.searching and self.searchBox then
        Client.ResetMobileJournalSearch(self.searchBox)
    end
end

-- Building -------------------------------------------------------------------------

-- The Modern WoW MinimalScrollBar: track (BORDER, under the thumb), thumb
-- body (ARTWORK) under its bottom cap (OVERLAY, which fades in over the
-- body), and two stepper Buttons named `area` .. "Up"/"Down" that step the
-- `area` scroll by one.
function MobileJournal:BuildScrollbar(owner, area)
    local art = Client.AddMobileJournalArt
    local bar = {
        trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
        track = art(owner, "BORDER", "Scroll_TrackMiddle"),
        trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
        thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
        thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
        thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
    }
    local steps = { "Up", "Down" }
    local index = 1
    while steps[index] do
        local step = steps[index]
        local button = Button(area .. "Scroll" .. step, owner)
        if button then
            -- The controller never focuses a scrollbar (windowpad.lua).
            button.uuiPadSkip = true
            button.uuiAction = "scroll"
            button.uuiSubject = area .. step
            button.art = art(button, "ARTWORK", "Scroll_" .. step)
            Pin(button.art, "CENTER", button, "CENTER", 0, 0)
        end
        bar[string.lower(step)] = button
        index = index + 1
    end
    return bar
end

-- A stepper tap: glides one row or step up or down.
function MobileJournal:StepScroll(subject)
    local list = subject == "listUp" or subject == "listDown"
    local up = subject == "listUp" or subject == "detailUp"
    local spec = Spec()
    local step = list and (spec.ROW_HEIGHT + spec.ROW_GAP) or DETAIL_STEP
    local view = list and self.questList or self.detailPage
    view:Glide(up and -step or step)
end

-- A Button whose face is one journal piece over its whole size.
function MobileJournal:IconButton(name, parent, piece, action)
    local button = Button(name, parent)
    if button then
        button.uuiAction = action
        button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece)
        Cover(button.art, button)
    end
    return button
end

-- A Button on a three-slice face with a centred label.
function MobileJournal:FacedButton(name, parent, family, action)
    local button = Button(name, parent)
    if button then
        button.uuiAction = action
        button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
        button.label = Label(button, "GameFontNormal")
    end
    return button
end

function MobileJournal:Build()
    local root = Client.CreateMobileJournal(NAME)
    if not root then
        return false
    end
    self.root = root
    local art = Client.AddMobileJournalArt

    self.fill = art(root, "BACKGROUND", "List_Tile")
    Cover(self.fill, root)
    self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
    self.header = art(root, "ARTWORK", "Header_Background")
    self.emblem = art(root, "OVERLAY", "Header_Emblem")
    self.title = Label(root, "GameFontNormalLarge")
    self.count = Label(root, "GameFontHighlight")
    self.close = self:IconButton("Close", root, "Close", "close")
    -- Its B glyph is questlogpad.lua's.
    if self.close then self.close.uuiPadOwnGlyph = true end

    local left = Client.CreateMobileJournalPanel(NAME .. "List", root, 1)
    local right = Client.CreateMobileJournalPanel(NAME .. "Quest", root, 1)
    if not left or not right then
        return false
    end
    self.left, self.right = left, right
    self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
    self.tabs = {}
    local index = 1
    while TABS[index] do
        local key = TABS[index]
        local tab = self:FacedButton("Tab" .. key, left, "Tab_Normal", "tab")
        if tab then
            tab.uuiSubject = key
            self.tabs[key] = tab
        end
        index = index + 1
    end
    self.searchButton = self:IconButton("Search", left, "Search", "search")
    self.searchHolder = Client.CreateMobileJournalPanel(NAME .. "SearchField", left, 1)
    if self.searchHolder then
        self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
        self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
        self.searchHint = Label(self.searchHolder, "GameFontHighlight")
        self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, NAME .. "SearchBox")
    end
    self.listArea = Client.CreateMobileJournalPanel(NAME .. "ListArea", left, 0)
    self.listBar = self:BuildScrollbar(left, "list")
    local function Scale()
        return MobileJournal.s or 1
    end
    local function Over()
        return not MobileJournal.menuOpen
    end
    self.questList = UnrealUIMobile.scroll.NewList({
        owner = left,
        scale = Scale,
        over = Over,
        create = function(kind, n, body)
            return MobileJournal:CreateRow(kind, n, body)
        end,
        draw = function(row, item)
            MobileJournal:DrawRow(row, item)
        end,
        moved = function()
            MobileJournal:DrawListBar()
        end,
    })
    self.emptyList = Label(left, "GameFontHighlight")

    self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")
    local content = Client.CreateMobileJournalPanel(NAME .. "Page", right, 1)
    if not content then
        return false
    end
    self.content = content
    self.contentFrame = Client.BuildMobileJournalFrame(content, "BORDER", "Content_Tile")
    self.zoneArt = art(content, "ARTWORK", nil)
    Client.SetMobileJournalZoneArt(self.zoneArt, nil)
    self.zoneArtFade = art(content, "OVERLAY", "Art_Fade")
    Client.HideObject(self.zoneArtFade)
    self.detailArea = Client.CreateMobileJournalPanel(NAME .. "PageArea", content, 0)
    -- The page's blocks sit in the clip, a level above the page, so the zone
    -- art's fade never dims them.
    self.detailPage = UnrealUIMobile.scroll.NewList({
        owner = content,
        scale = Scale,
        over = Over,
        moved = function()
            MobileJournal:DrawPageScroll()
        end,
    })
    -- The page's scrollbar sits a level above the page, as the blocks do, so
    -- the zone art (the page's own ARTWORK) runs under it.
    self.detailBarPanel = Client.CreateMobileJournalPanel(NAME .. "PageBar", content, 1)
    Cover(self.detailBarPanel, content)
    self.detailBar = self:BuildScrollbar(self.detailBarPanel or content, "detail")
    self.blocks = {}
    self.emptyDetail = Label(content, "GameFontHighlight")

    -- The stock log's Track on UnrealQuest's gold button, Link in Chat on its
    -- dark one; no Follow Quest or Show on Map, they need UnrealQuest's data.
    self.track = self:FacedButton("Track", right, "Button_Gold", "track")
    if self.track then
        Client.ClearMobileJournalLabelShadow(self.track.label)
    end
    self.link = self:FacedButton("Link", right, "Button_Dark", "link")
    self.more = self:IconButton("More", right, "More", "more")

    -- The "..." menu, over everything, and a catcher under it that closes
    -- it on a tap anywhere else.
    self.catcher = Client.CreateMapDrawerButton(NAME .. "MenuCatcher", root, nil, OnTap)
    -- Over everything while a reward tooltip is open: the next tap anywhere
    -- lands here and only closes the tooltip.
    self.tipCatcher = Client.CreateMapDrawerButton(NAME .. "TipCatcher", root, nil, OnTap)
    if self.tipCatcher then
        self.tipCatcher.uuiAction = "tipdismiss"
        -- The pad has nothing to focus under a reward tooltip; B closes it.
        self.tipCatcher.uuiPadModal = self.tipCatcher
        Client.RaiseMobileJournalObject(self.tipCatcher, root, 50)
        Cover(self.tipCatcher, root)
        Client.HideObject(self.tipCatcher)
    end
    self.menu = Client.CreateMobileJournalPanel(NAME .. "Menu", root, 40)
    if self.catcher then
        self.catcher.uuiAction = "dismiss"
        Client.RaiseMobileJournalObject(self.catcher, root, 30)
        Cover(self.catcher, root)
        Client.HideObject(self.catcher)
    end
    if self.menu then
        self.menuFrame = Client.BuildMobileJournalFrame(self.menu, "BORDER", "Content_Tile")
        self.menuPointer = art(self.menu, "ARTWORK", "Menu_Pointer")
        self.menu.uuiPadModal = self.catcher
        Client.HideObject(self.menu)
    end
    self.menuItems = {}
    return true
end

-- Static layout: everything that only moves with the screen's scale.
function MobileJournal:Layout()
    local spec = Spec()
    local W, H = self.W, self.H
    local unit = S(spec.FRAME_UNIT)
    local root = self.root
    Client.LayMobileJournalFrame(self.outer, root, unit)
    At(self.header, 0, 0, W, spec.HEADER_HEIGHT)
    local emblem = spec.PIECES.Header_Emblem
    At(self.emblem, spec.EMBLEM_X, spec.EMBLEM_Y, emblem[1], emblem[2])
    Pin(self.title, "LEFT", root, "TOPLEFT", spec.TITLE_X, -spec.HEADER_HEIGHT / 2)
    local closeX = W - spec.CLOSE_RIGHT - spec.CLOSE_WIDTH
    At(self.close, closeX, spec.CLOSE_TOP, spec.CLOSE_WIDTH, spec.CLOSE_HEIGHT)
    Pin(self.count, "RIGHT", root, "TOPLEFT", closeX - spec.COUNT_GAP, -spec.HEADER_HEIGHT / 2)

    local panelHeight = H - spec.PANEL_TOP - spec.PANEL_BOTTOM
    At(self.left, spec.MARGIN, spec.PANEL_TOP, spec.LEFT_WIDTH, panelHeight)
    Client.LayMobileJournalFrame(self.leftFrame, self.left, unit)

    -- Three equal tabs, then the search button at the panel's right.
    local tabsLeft = spec.MARGIN + spec.TAB_LEFT
    local searchX = spec.MARGIN + spec.LEFT_WIDTH - spec.SEARCH_RIGHT - spec.SEARCH_WIDTH
    local tabsWidth = searchX - spec.TAB_GAP - tabsLeft
    local tabCount = table.getn(TABS)
    local tabWidth = (tabsWidth - spec.TAB_GAP * (tabCount - 1)) / tabCount
    self.tabWidth = tabWidth
    local index = 1
    while TABS[index] do
        local tab = self.tabs[TABS[index]]
        if tab then
            At(tab, tabsLeft + (index - 1) * (tabWidth + spec.TAB_GAP), spec.TAB_TOP, tabWidth, spec.TAB_HEIGHT)
            Client.PlaceMobileJournalSlices(tab.slices, tab, S(spec.TAB_HEIGHT))
            Pin(tab.label, "CENTER", tab, "CENTER", 0, 2)
        end
        index = index + 1
    end
    At(self.searchButton, searchX, spec.TAB_TOP - 1, spec.SEARCH_WIDTH, spec.SEARCH_HEIGHT)
    if self.searchHolder then
        -- SearchBoxTemplate's bed, centred in the tab band, its magnifier
        -- inside at the left.
        At(self.searchHolder, tabsLeft, spec.TAB_TOP + (spec.TAB_HEIGHT - spec.FIELD_HEIGHT) / 2,
            tabsWidth, spec.FIELD_HEIGHT)
        Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, S(spec.FIELD_HEIGHT))
        Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", spec.FIELD_GLASS_X, 0)
        Client.SetObjectSize(self.searchGlass, S(spec.FIELD_GLASS), S(spec.FIELD_GLASS))
        Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", spec.FIELD_TEXT_X + 2, 0)
        if self.searchBox then
            -- The box starts where a centred line does and runs to the bed's
            -- bottom, so a tap under the line still lands on it.
            local top = Client.GetMobileJournalSearchTop(spec.FIELD_HEIGHT, spec.SEARCH_TEXT_SIZE)
            Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", spec.FIELD_TEXT_X, 0)
            Client.SetObjectSize(self.searchBox, S(tabsWidth - spec.FIELD_TEXT_X - 24),
                S(spec.FIELD_HEIGHT - top))
            Client.SizeMobileJournalSearchBox(self.searchBox, S(spec.SEARCH_TEXT_SIZE))
        end
    end
    local listX = spec.MARGIN + spec.LIST_LEFT
    self.listWidth = spec.LEFT_WIDTH - spec.LIST_LEFT - spec.LIST_RIGHT
    At(self.listArea, listX, spec.LIST_TOP, self.listWidth, spec.LIST_BOTTOM - spec.LIST_TOP)
    -- A selected row grows past its place at either end.
    self.questList:Lay(listX, spec.LIST_TOP - spec.ROW_SELECTED_GROW, self.listWidth,
        spec.LIST_BOTTOM - spec.LIST_TOP + spec.ROW_SELECTED_GROW * 2, root)
    Pin(self.emptyList, "TOP", self.listArea, "TOP", 0, -40)

    local rightX = spec.MARGIN + spec.LEFT_WIDTH + spec.GUTTER
    local rightWidth = W - rightX - spec.MARGIN
    self.rightX = rightX
    At(self.right, rightX, spec.PANEL_TOP, rightWidth, panelHeight)
    Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)
    At(self.content, rightX + spec.CONTENT_INSET, spec.PANEL_TOP + spec.CONTENT_INSET,
        rightWidth - spec.CONTENT_INSET * 2, H - spec.PANEL_TOP - spec.CONTENT_INSET - spec.CONTENT_BOTTOM)
    Client.LayMobileJournalFrame(self.contentFrame, self.content, unit)
    -- The zone art strip across the page top; its height follows the page
    -- (DrawDetail: down to the first box under the title).
    self.zoneArtX = rightX + spec.CONTENT_INSET + spec.ZONE_ART_INSET
    self.zoneArtTop = spec.PANEL_TOP + spec.CONTENT_INSET + spec.ZONE_ART_INSET
    self.zoneArtWidth = W - spec.MARGIN - spec.CONTENT_INSET - spec.ZONE_ART_RIGHT - self.zoneArtX
    self.pageLeft = rightX + spec.CONTENT_X
    self.pageWidth = W - spec.MARGIN - spec.CONTENT_RIGHT - self.pageLeft
    At(self.detailArea, self.pageLeft, spec.DETAIL_TOP, self.pageWidth, spec.DETAIL_BOTTOM - spec.DETAIL_TOP)
    self.detailPage:Lay(self.pageLeft, spec.DETAIL_TOP, self.pageWidth,
        spec.DETAIL_BOTTOM - spec.DETAIL_TOP, root)
    Pin(self.emptyDetail, "CENTER", self.detailArea, "CENTER", 0, 0)

    -- Track and Link in Chat in UnrealQuest's Follow Quest and Show on Map
    -- places, then the round "..." at the page's bottom right.
    local moreX = W - spec.MARGIN - spec.MORE_RIGHT - spec.MORE_SIZE
    local buttonsLeft = rightX + spec.BUTTON_LEFT
    local room = moreX - spec.BUTTON_GAP - buttonsLeft - spec.BUTTON_GAP
    local trackWidth = math.floor(room * spec.TRACK_SHARE)
    self.trackWidth, self.linkWidth, self.moreX = trackWidth, room - trackWidth, moreX
    At(self.track, buttonsLeft, spec.BUTTON_TOP, trackWidth, spec.BUTTON_HEIGHT)
    At(self.link, buttonsLeft + trackWidth + spec.BUTTON_GAP, spec.BUTTON_TOP, room - trackWidth, spec.BUTTON_HEIGHT)
    local buttons = { self.track, self.link }
    index = 1
    while index <= 2 do
        local button = buttons[index]
        if button then
            Client.PlaceMobileJournalSlices(button.slices, button, S(spec.BUTTON_HEIGHT))
            Pin(button.label, "CENTER", button, "CENTER", 0, 2)
        end
        index = index + 1
    end
    At(self.more, moreX, spec.BUTTON_TOP, spec.MORE_SIZE, spec.MORE_SIZE)
end

-- Re-lays the static frame when the screen's scale changed (or at the first
-- open); true when it did.
function MobileJournal:UpdateScale()
    local s, W, H = Client.GetMobileJournalScale()
    if not s then
        s, W, H = self.s or 1, self.W or 1672, self.H or Spec().DESIGN_HEIGHT
    end
    if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
            and math.abs(H - (self.H or 0)) < 0.5 then
        return false
    end
    self.s, self.W, self.H = s, W, H
    self:Layout()
    self.signature = nil
    return true
end

-- Model ----------------------------------------------------------------------------

local function Lower(text)
    return string.lower(type(text) == "string" and text or "")
end

-- The section a quest is listed under: its quest-log header.
local function SectionKey(quest)
    return type(quest.zone) == "string" and quest.zone or ""
end

-- The list: one section per quest-log header, in the log's order, each with its
-- quests (complete ones first, otherwise in the log's order) unless folded (a
-- search unfolds everything). Also returns the quests that passed the tab and
-- the search, in list order, and the log's quest count.
function MobileJournal:BuildEntries()
    local quests = QJ.Model.GetOrderedQuests()
    local test = nil
    if self.tab == "zone" then
        test = QJ.Model.GetCurrentZoneTest()
    end
    local needle = self.searching and Lower(Trim(self.searchText) or "") or ""
    local sections, order, shown = {}, {}, {}
    local index = 1
    while quests[index] do
        local quest = quests[index]
        local keep = true
        if test then
            keep = test(quest) and true or false
        end
        if keep and needle ~= "" then
            keep = string.find(Lower(QuestTitle(quest)), needle, 1, true) ~= nil
                or string.find(Lower(quest.zone), needle, 1, true) ~= nil
        end
        if keep then
            local zone = SectionKey(quest)
            local section = sections[zone]
            if not section then
                section = { zone = zone, quests = {}, done = 0 }
                sections[zone] = section
                table.insert(order, section)
            end
            if quest.isComplete == 1 then
                section.done = section.done + 1
                table.insert(section.quests, section.done, quest)
            else
                table.insert(section.quests, quest)
            end
        end
        index = index + 1
    end
    local entries = {}
    index = 1
    while order[index] do
        local section = order[index]
        local count = table.getn(section.quests)
        if count > 0 then
            local folded = self.collapsed[section.zone] and needle == "" or false
            table.insert(entries, {
                kind = "section", zone = section.zone, count = count, folded = folded,
            })
            local questIndex = 1
            while section.quests[questIndex] do
                local quest = section.quests[questIndex]
                if not folded then
                    table.insert(entries, { kind = "quest", quest = quest })
                end
                table.insert(shown, quest)
                questIndex = questIndex + 1
            end
        end
        index = index + 1
    end
    return entries, shown, table.getn(quests)
end

local function Contains(list, quest)
    local index = 1
    while list[index] do
        if list[index] == quest then
            return true
        end
        index = index + 1
    end
    return false
end

-- The quest on the right page: the player's choice while the list shows it,
-- else the first one listed.
function MobileJournal:ResolveSelection(shown)
    local quest = self.selectedKey and QJ.Model.GetQuest(self.selectedKey)
    if not quest or not Contains(shown, quest) then
        quest = shown[1]
        local key = quest and quest.titleKey or nil
        if key ~= self.selectedKey then
            self.selectedKey = key
            self.detailPage:Reset()
        end
    end
    return quest
end

function MobileJournal:GetSelectedQuest()
    return self.selectedKey and QJ.Model.GetQuest(self.selectedKey) or nil
end

-- Brings a quest asked for by Open into the list: back to All without a
-- search when the current view hides it, its header unfolded, and the list
-- scrolled so its row (and its header when possible) shows.
function MobileJournal:RevealPending(shown)
    local quest = self.revealKey and QJ.Model.GetQuest(self.revealKey)
    self.revealKey = nil
    if not quest then
        return nil
    end
    if not Contains(shown, quest) then
        self.tab = "all"
        if self.searching then
            self:SetSearching(false)
        end
    end
    self.collapsed[SectionKey(quest)] = nil
    local entries, revealed, total = self:BuildEntries()
    self.selectedKey = quest.titleKey
    self.revealQuest = quest
    return entries, revealed, total
end

-- The page's description and rewards, read on its own row's selection, again
-- after DETAIL_READ_INTERVAL. A stale row index keeps the last read.
function MobileJournal:ReadDetail(quest, now)
    local cache = self.detailCache
    if cache and cache.key == quest.titleKey and cache.complete == quest.isComplete
            and now - cache.at < DETAIL_READ_INTERVAL then
        return cache
    end
    local index = LiveIndex(quest)
    if not index then
        if cache and cache.key == quest.titleKey then
            return cache
        end
        cache = { key = quest.titleKey, at = now, rewards = { money = 0, rewards = {}, choices = {} } }
        self.detailCache = cache
        return cache
    end
    local description, summary = Client.GetQuestLogTexts(index)
    cache = {
        key = quest.titleKey,
        complete = quest.isComplete,
        at = now,
        description = description,
        summary = summary,
        rewards = Client.GetQuestLogRewardList(index),
    }
    self.detailCache = cache
    return cache
end

-- Paragraphs of a quest text: "$B" codes and line breaks split it, blank
-- lines dropped.
local function Paragraphs(text, into)
    if type(text) ~= "string" then
        return
    end
    text = string.gsub(text, "%$[Bb]", "\n")
    text = string.gsub(text, "\r", "")
    local start = 1
    local length = string.len(text)
    while start <= length do
        local stop = string.find(text, "\n", start, true)
        local piece = string.sub(text, start, (stop or length + 1) - 1)
        piece = Trim(piece)
        if piece and piece ~= "" then
            table.insert(into, piece)
        end
        if not stop then
            break
        end
        start = stop + 1
    end
end

local function AddBlock(blocks, kind, block)
    block.kind = kind
    table.insert(blocks, block)
    return block
end

-- The right page as a stack of blocks, each with the gap above it.
function MobileJournal:BuildBlocks(quest, detail)
    local spec = Spec()
    local blocks = {}
    AddBlock(blocks, "title", { text = QuestTitle(quest), gap = 0 })

    local parts = {}
    if type(quest.level) == "number" and quest.level > 0 then
        table.insert(parts, L("MOBILE_JOURNAL_LEVEL", quest.level))
    end
    if type(quest.zone) == "string" and quest.zone ~= "" then
        table.insert(parts, quest.zone)
    end
    local info = table.concat(parts, "  -  ")
    local status = { gap = 12, complete = quest.isComplete == 1, info = info }
    if quest.isComplete == -1 then
        status.info = L("MOBILE_JOURNAL_FAILED") .. (info ~= "" and "  -  " .. info or "")
        status.failed = true
    end
    if status.complete or status.info ~= "" then
        AddBlock(blocks, "status", status)
    end

    local objectives = quest.objectives or {}
    local any = false
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        if type(objective.text) == "string" and objective.text ~= "" then
            AddBlock(blocks, "objective", {
                text = objective.text,
                done = objective.finished and true or false,
                gap = any and 10 or 22,
            })
            any = true
        end
        index = index + 1
    end
    -- Without counted objectives the summary sentence is the one box.
    local summaryUsed = false
    if not any and detail and detail.summary then
        AddBlock(blocks, "objective", { text = detail.summary, done = quest.isComplete == 1, gap = 22 })
        summaryUsed = true
    end

    local paragraphs = {}
    Paragraphs(detail and detail.description, paragraphs)
    if not summaryUsed then
        Paragraphs(detail and detail.summary, paragraphs)
    end
    if table.getn(paragraphs) > 0 then
        AddBlock(blocks, "heading", { text = L("MOBILE_JOURNAL_DESCRIPTION"), gap = 22 })
        index = 1
        while paragraphs[index] do
            AddBlock(blocks, "text", { text = paragraphs[index], gap = index == 1 and 8 or spec.PARAGRAPH_GAP })
            index = index + 1
        end
    end

    local rewards = detail and detail.rewards
    local choices = rewards and rewards.choices or {}
    local items = rewards and rewards.rewards or {}
    local money = rewards and rewards.money or 0
    if table.getn(choices) > 0 or table.getn(items) > 0 or money > 0 then
        AddBlock(blocks, "heading", { text = L("MOBILE_JOURNAL_REWARDS"), gap = 26 })
        -- Two items to a row, left to right (user request).
        local function Group(list, caption, guaranteed)
            AddBlock(blocks, "text", { text = caption, gap = 8, size = spec.INFO_SIZE, color = "muted" })
            local item = 1
            local row = nil
            while list[item] and item <= MAX_REWARDS do
                local entry = list[item]
                if not row or table.getn(row.items) == REWARD_COLUMNS then
                    row = { items = {}, gap = item == 1 and 8 or 4 }
                    AddBlock(blocks, "reward", row)
                end
                table.insert(row.items, {
                    name = entry.name, texture = entry.texture, count = entry.count,
                    quality = entry.quality, itemKind = entry.kind, itemIndex = entry.index,
                })
                item = item + 1
            end
        end
        if table.getn(choices) > 0 then
            Group(choices, L("MOBILE_JOURNAL_CHOOSE"), false)
        end
        if table.getn(items) > 0 then
            Group(items, L("MOBILE_JOURNAL_RECEIVE"), true)
        elseif money > 0 and table.getn(choices) == 0 then
            AddBlock(blocks, "text", { text = L("MOBILE_JOURNAL_RECEIVE"), gap = 8, size = spec.INFO_SIZE, color = "muted" })
        end
        if money > 0 then
            AddBlock(blocks, "money", { copper = money, gap = 8 })
        end
    end
    return blocks
end

-- Drawing: list ---------------------------------------------------------------------

function MobileJournal:EntryHeight(entry)
    local spec = Spec()
    return entry.kind == "section" and spec.SECTION_HEIGHT or spec.ROW_HEIGHT
end

function MobileJournal:CreateRow(kind, index, body)
    local row = Client.CreateMapDrawerButton(NAME .. "Row" .. kind .. index, body, nil, OnTap)
    if not row then
        return nil
    end
    if kind == "section" then
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Section")
        row.icon = Client.AddMobileJournalArt(row, "ARTWORK", "Fold_Minus")
        row.label = Label(row, "GameFontNormal")
        row.uuiAction = "fold"
    else
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
        row.label = Label(row, "GameFontNormal")
        row.follow = Client.AddMobileJournalArt(row, "ARTWORK", "Objective_Target")
        row.check = Client.AddMobileJournalArt(row, "ARTWORK", "Status_Green_Check")
        row.failed = Label(row, "GameFontHighlight")
        row.uuiAction = "select"
    end
    return row
end

function MobileJournal:DrawSection(row, entry, top)
    local spec = Spec()
    local width = self.listWidth
    At(row, 0, top, width, spec.SECTION_HEIGHT, self.questList.body)
    Client.PlaceMobileJournalSlices(row.slices, row, S(spec.SECTION_HEIGHT))
    Pin(row.icon, "LEFT", row, "LEFT", spec.SECTION_ICON_X, 0)
    Client.SetObjectSize(row.icon, S(spec.SECTION_ICON), S(spec.SECTION_ICON))
    Client.SetMobileJournalArt(row.icon, entry.folded and "Fold_Plus" or "Fold_Minus")
    local text
    if entry.zone ~= "" then
        text = string.upper(entry.zone)
    else
        text = L("MOBILE_JOURNAL_OTHER")
    end
    if entry.folded then
        text = text .. "  (" .. entry.count .. ")"
    end
    Fit(row.label, text, spec.SECTION_SIZE, width - spec.SECTION_TEXT_X - 16, Color("section"))
    Pin(row.label, "LEFT", row, "LEFT", spec.SECTION_TEXT_X, 0)
    row.uuiSubject = entry.zone
    Client.ShowObject(row)
end

function MobileJournal:DrawQuestRow(row, entry, top, selected)
    local spec = Spec()
    local quest = entry.quest
    local width = self.listWidth
    local grow = selected and spec.ROW_SELECTED_GROW or 0
    local height = spec.ROW_HEIGHT + grow * 2
    At(row, 0, top - grow, width, height, self.questList.body)
    Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
    Client.PlaceMobileJournalSlices(row.slices, row, S(height))

    -- A complete quest is ticked in the gutter left of its name.
    if quest.isComplete == 1 then
        local glyph = spec.PIECES.Status_Green_Check
        Pin(row.check, "CENTER", row, "LEFT", spec.ROW_TEXT_X / 2 + 2, 0)
        Client.SetObjectSize(row.check, S(spec.ROW_CHECK * glyph[1] / glyph[2]), S(spec.ROW_CHECK))
        Client.ShowObject(row.check)
    else
        Client.HideObject(row.check)
    end
    -- From the right: the Failed word, then the followed mark.
    local right = 16
    if quest.isComplete == -1 then
        local textWidth = Fit(row.failed, L("MOBILE_JOURNAL_FAILED"), spec.FAILED_SIZE, 220,
            Color("failed"))
        Pin(row.failed, "RIGHT", row, "RIGHT", -spec.FAILED_RIGHT, 0)
        Client.ShowObject(row.failed)
        right = spec.FAILED_RIGHT + textWidth + spec.FOLLOW_GAP
    else
        Client.HideObject(row.failed)
    end
    if IsFollowed(quest) then
        Pin(row.follow, "RIGHT", row, "RIGHT", -right, 0)
        Client.SetObjectSize(row.follow, S(spec.FOLLOW_ICON), S(spec.FOLLOW_ICON))
        Client.ShowObject(row.follow)
        right = right + spec.FOLLOW_ICON + spec.FOLLOW_GAP
    else
        Client.HideObject(row.follow)
    end
    local red, green, blue = Client.GetQuestLevelColor(quest.level)
    Fit(row.label, LevelTitle(quest), spec.ROW_SIZE, width - spec.ROW_TEXT_X - right, { red, green, blue })
    Pin(row.label, "LEFT", row, "LEFT", spec.ROW_TEXT_X, 0)
    row.uuiSubject = quest
    Client.ShowObject(row)
end

-- `shownCount` of `total` (units of height) shown from position `scroll` (of
-- `max`), in the bar `x`..+SCROLL_WIDTH, `top`..`bottom`: the steppers at the
-- ends (dimmed when they cannot move), the track between them always, the
-- thumb only when the list overflows.
function MobileJournal:DrawScrollbar(bar, x, top, bottom, scroll, max, shownCount, total)
    local spec = Spec()
    local width = spec.SCROLL_WIDTH
    local centre = x + width / 2
    local hit = spec.SCROLL_ARROW_HIT
    local arrowHeight = spec.SCROLL_ARROW_HEIGHT
    local arrows = { { bar.up, top, scroll > 1 }, { bar.down, bottom - arrowHeight, scroll < max } }
    local index = 1
    while arrows[index] do
        local button = arrows[index][1]
        if button then
            At(button, centre - hit / 2, arrows[index][2] + arrowHeight / 2 - hit / 2, hit, hit)
            Client.SetObjectSize(button.art, S(spec.SCROLL_ARROW_WIDTH), S(arrowHeight))
            Paint(button.art, { 1, 1, 1, arrows[index][3] and 1 or spec.SCROLL_ARROW_DIM })
            Client.ShowObject(button)
        end
        index = index + 1
    end
    local trackTop = top + arrowHeight + spec.SCROLL_ARROW_GAP
    local trackBottom = bottom - arrowHeight - spec.SCROLL_ARROW_GAP
    local trackLength = trackBottom - trackTop
    local cap = spec.SCROLL_CAP
    At(bar.trackTop, x, trackTop, width, cap)
    At(bar.track, x, trackTop + cap, width, trackLength - cap * 2)
    At(bar.trackBottom, x, trackBottom - cap, width, cap)
    local thumbParts = { bar.thumbTop, bar.thumb, bar.thumbBottom }
    if max <= 1 or total <= 0 then
        index = 1
        while index <= 3 do
            Client.HideObject(thumbParts[index])
            index = index + 1
        end
        return
    end
    local length = trackLength * shownCount / total
    if length < spec.SCROLL_THUMB_MIN then
        length = spec.SCROLL_THUMB_MIN
    end
    if length > trackLength then
        length = trackLength
    end
    local thumbTop = trackTop + (trackLength - length) * (scroll - 1) / (max - 1)
    local bottomCap = spec.SCROLL_THUMB_BOTTOM
    At(bar.thumbTop, x, thumbTop, width, spec.SCROLL_THUMB_TOP)
    -- The body runs under the bottom cap's faded rows.
    At(bar.thumb, x, thumbTop + spec.SCROLL_THUMB_TOP, width,
        length - spec.SCROLL_THUMB_TOP - bottomCap + spec.SCROLL_THUMB_FADE)
    At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap)
    index = 1
    while index <= 3 do
        Client.ShowObject(thumbParts[index])
        index = index + 1
    end
end

function MobileJournal:DrawList(entries, selected, total)
    local spec = Spec()
    local grow = spec.ROW_SELECTED_GROW
    local items = {}
    local top = 0
    local reveal = nil
    local index = 1
    while entries[index] do
        local entry = entries[index]
        local height = self:EntryHeight(entry)
        items[index] = { kind = entry.kind, top = top, height = height + grow * 2, entry = entry,
            selected = entry.quest ~= nil and entry.quest == selected }
        if entry.quest and entry.quest == self.revealQuest then
            reveal = index
        end
        top = top + height + spec.ROW_GAP
        index = index + 1
    end
    self.questList:Set(items)
    if reveal then
        -- Its row, and the one above it when possible.
        local first = items[reveal > 1 and reveal - 1 or 1]
        self.questList:Reveal(first.top, items[reveal].top + items[reveal].height - first.top)
    end
    self.revealQuest = nil
    if table.getn(entries) == 0 then
        local text = total == 0 and L("MOBILE_JOURNAL_EMPTY_LOG") or L("MOBILE_JOURNAL_EMPTY")
        Wrap(self.emptyList, text, spec.EMPTY_SIZE, self.listWidth - 40, Color("muted"))
        Client.ShowObject(self.emptyList)
    else
        Client.HideObject(self.emptyList)
    end
    self:DrawListBar()
end

function MobileJournal:DrawRow(row, item)
    local top = item.top + Spec().ROW_SELECTED_GROW
    if item.kind == "section" then
        self:DrawSection(row, item.entry, top)
    else
        self:DrawQuestRow(row, item.entry, top, item.selected)
    end
end

-- The list's scrollbar at its pixel offset.
function MobileJournal:DrawListBar()
    local spec, list = Spec(), self.questList
    self:DrawScrollbar(self.listBar, spec.MARGIN + spec.LEFT_WIDTH - spec.SCROLL_RIGHT - spec.SCROLL_WIDTH,
        spec.LIST_SCROLL_TOP, spec.LIST_SCROLL_BOTTOM, list.offset + 1, list.max + 1,
        list.view, list.content)
end

-- Drawing: header and tabs ------------------------------------------------------------

function MobileJournal:DrawHeader(total)
    local spec = Spec()
    Fit(self.title, L("MOBILE_JOURNAL_TITLE"), spec.TITLE_SIZE, 640, Color("cream"))
    local capacity = Client.GetQuestLogCapacity()
    local text = capacity and L("MOBILE_JOURNAL_COUNT", total, capacity)
        or L("MOBILE_JOURNAL_COUNT_ONLY", total)
    Fit(self.count, text, spec.COUNT_SIZE, 520, Color("cream"))
end

local function TabLabel(key)
    if key == "zone" then
        return L("MOBILE_JOURNAL_TAB_ZONE")
    end
    return L("MOBILE_JOURNAL_TAB_ALL")
end

function MobileJournal:DrawTabs()
    local spec = Spec()
    local index = 1
    while TABS[index] do
        local key = TABS[index]
        local tab = self.tabs[key]
        if tab then
            if self.searching then
                Client.HideObject(tab)
            else
                local selected = self.tab == key
                Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
                Fit(tab.label, TabLabel(key), spec.TAB_SIZE, self.tabWidth - 24,
                    selected and Color("tabSelected") or Color("tab"))
                Client.ShowObject(tab)
            end
        end
        index = index + 1
    end
    if self.searchHolder then
        if self.searching then
            Fit(self.searchHint, L("MOBILE_JOURNAL_SEARCH_HINT"), spec.SEARCH_TEXT_SIZE, 400, Color("muted"))
            Show(self.searchHint, self.searchText == "")
            Client.ShowObject(self.searchHolder)
        else
            Client.HideObject(self.searchHolder)
        end
    end
    if self.searchButton then
        Paint(self.searchButton.art, self.searching and Color("tabSelected") or { 1, 1, 1 })
    end
end

-- Drawing: quest page ----------------------------------------------------------------

-- A pooled page widget of `kind`: { anchor, parts... } on the content panel.
function MobileJournal:GetBlock(kind, index)
    local pool = self.blocks[kind]
    if not pool then
        pool = {}
        self.blocks[kind] = pool
    end
    if pool[index] then
        return pool[index]
    end
    local page = self.detailPage.body
    local art = Client.AddMobileJournalArt
    local name = NAME .. "Block" .. kind .. index
    local widget = { kind = kind }
    if kind == "title" or kind == "text" then
        widget.label = Label(page, kind == "title" and "GameFontNormalLarge" or "GameFontHighlight")
        widget.parts = { widget.label }
    elseif kind == "heading" then
        widget.label = Label(page, "GameFontNormal")
        widget.divider = art(page, "ARTWORK", "Description_Divider")
        widget.parts = { widget.label, widget.divider }
    elseif kind == "status" then
        widget.pill = Client.CreateMobileJournalPanel(name .. "Pill", page, 1)
        if widget.pill then
            widget.slices = Client.BuildMobileJournalSlices(widget.pill, "BORDER", "Status_Green")
            widget.check = art(widget.pill, "ARTWORK", "Status_Green_Check")
            widget.label = Label(widget.pill, "GameFontHighlight")
        end
        widget.info = Label(page, "GameFontHighlight")
        widget.parts = { widget.pill, widget.info }
    else
        widget.holder = Client.CreateMobileJournalPanel(name, page, 1)
        if widget.holder then
            if kind == "objective" then
                widget.slices = Client.BuildMobileJournalSlices(widget.holder, "BORDER", "Objective")
                widget.icon = art(widget.holder, "ARTWORK", "Objective_Target")
                widget.label = Label(widget.holder, "GameFontHighlight")
            elseif kind == "reward" then
                -- One cell per column; a whole cell is the tap target of
                -- its item's tooltip.
                widget.cells = {}
                local column = 1
                while column <= REWARD_COLUMNS do
                    local cell = { holder = Client.CreateMobileJournalPanel(
                        name .. "Cell" .. column, widget.holder, 1) }
                    if cell.holder then
                        cell.icon = art(cell.holder, "ARTWORK", "Content_Tile")
                        cell.label = Label(cell.holder, "GameFontHighlight")
                        cell.tap = Button("Block" .. kind .. index .. "Tap" .. column, cell.holder)
                        if cell.tap then
                            cell.tap.uuiAction = "reward"
                            Cover(cell.tap, cell.holder)
                        end
                    end
                    widget.cells[column] = cell
                    column = column + 1
                end
            else
                widget.coins = {}
                local coin = 1
                while coin <= 3 do
                    widget.coins[coin] = {
                        label = Label(widget.holder, "GameFontHighlight"),
                        icon = art(widget.holder, "ARTWORK", "Content_Tile"),
                    }
                    coin = coin + 1
                end
            end
        end
        widget.parts = { widget.holder }
    end
    pool[index] = widget
    return widget
end

local function ShowParts(widget, shown)
    local parts = widget.parts or {}
    local index = 1
    while index <= 2 do
        if parts[index] then
            Show(parts[index], shown)
        end
        index = index + 1
    end
end

-- Sets the block's content; returns its height in design units.
function MobileJournal:FillBlock(widget, block, width)
    local spec = Spec()
    local kind = block.kind
    if kind == "title" then
        local height = Wrap(widget.label, block.text, spec.DETAIL_TITLE_SIZE, width, Color("cream"))
        return height > spec.DETAIL_TITLE_SIZE and height or spec.DETAIL_TITLE_SIZE
    elseif kind == "text" then
        local size = block.size or spec.BODY_SIZE
        local height = Wrap(widget.label, block.text, size, width, Color(block.color or "cream"))
        return height > size and height or size
    elseif kind == "heading" then
        block.textWidth = Fit(widget.label, block.text, spec.HEADING_SIZE, width * 0.7, Color("heading"))
        return spec.HEADING_SIZE + 8
    elseif kind == "status" then
        block.pillWidth = 0
        if block.complete and widget.pill then
            local textWidth = Fit(widget.label, L("MOBILE_JOURNAL_READY"), spec.PILL_SIZE, 520, Color("cream"))
            block.pillWidth = spec.PILL_TEXT_X + textWidth + spec.PILL_PAD
        end
        local infoRoom = width - (block.pillWidth > 0 and block.pillWidth + spec.INFO_GAP or 0)
        Fit(widget.info, block.info, spec.INFO_SIZE, infoRoom,
            block.failed and Color("failed") or Color("muted"))
        return spec.PILL_HEIGHT
    elseif kind == "objective" then
        local textWidth = width - spec.OBJECTIVE_TEXT_X - spec.OBJECTIVE_PAD
        local height = Wrap(widget.label, block.text, spec.OBJECTIVE_SIZE, textWidth,
            block.done and Color("done") or Color("cream"))
        height = height + 30
        return height > spec.OBJECTIVE_HEIGHT and height or spec.OBJECTIVE_HEIGHT
    elseif kind == "reward" then
        block.columnWidth = (width - (REWARD_COLUMNS - 1) * REWARD_COLUMN_GAP) / REWARD_COLUMNS
        local column = 1
        while widget.cells and widget.cells[column] do
            local cell = widget.cells[column]
            local item = block.items[column]
            if item and cell.holder then
                local text = item.name
                if type(item.count) == "number" and item.count > 1 then
                    text = text .. "  x" .. item.count
                end
                local red, green, blue = Client.GetItemQualityRGB(item.quality)
                Fit(cell.label, text, spec.REWARD_SIZE, block.columnWidth - spec.REWARD_TEXT_X,
                    { red, green, blue })
                Client.SetMobileJournalIcon(cell.icon, item.texture)
            end
            if cell.tap then
                cell.tap.uuiSubject = item
            end
            column = column + 1
        end
        return spec.REWARD_ROW
    elseif kind == "money" then
        local parts = Client.GetMobileJournalCoins(block.copper)
        local x = 0
        local index = 1
        while widget.coins and widget.coins[index] do
            local coin = widget.coins[index]
            local part = parts[index]
            if part then
                local textWidth = Fit(coin.label, tostring(part.amount), spec.REWARD_SIZE, 200, Color("cream"))
                Pin(coin.label, "LEFT", widget.holder, "LEFT", x, 0)
                x = x + textWidth + 4
                Client.SetMobileJournalIcon(coin.icon, part.texture, true)
                Pin(coin.icon, "LEFT", widget.holder, "LEFT", x, 0)
                Client.SetObjectSize(coin.icon, S(spec.REWARD_SIZE), S(spec.REWARD_SIZE))
                Client.ShowObject(coin.label)
                x = x + spec.REWARD_SIZE + 16
            else
                Client.HideObject(coin.label)
                Client.HideObject(coin.icon)
            end
            index = index + 1
        end
        return spec.REWARD_ROW - 10
    end
    return 0
end

function MobileJournal:PlaceBlock(widget, block, left, top, height, width)
    local spec = Spec()
    local kind = block.kind
    local body = self.detailPage.body
    if kind == "title" or kind == "text" then
        At(widget.label, left, top, nil, nil, body)
    elseif kind == "heading" then
        Pin(widget.label, "LEFT", body, "TOPLEFT", left, -(top + height / 2))
        local dividerX = left + block.textWidth + spec.HEADING_DIVIDER_GAP
        At(widget.divider, dividerX, top + (height - spec.HEADING_DIVIDER_HEIGHT) / 2,
            left + width - dividerX, spec.HEADING_DIVIDER_HEIGHT, body)
    elseif kind == "status" then
        if block.pillWidth > 0 then
            At(widget.pill, left, top, block.pillWidth, spec.PILL_HEIGHT, body)
            Client.PlaceMobileJournalSlices(widget.slices, widget.pill, S(spec.PILL_HEIGHT))
            Pin(widget.check, "LEFT", widget.pill, "LEFT", spec.PILL_CHECK_X, 0)
            local glyph = spec.PIECES.Status_Green_Check
            Client.SetObjectSize(widget.check, S(spec.PILL_CHECK * glyph[1] / glyph[2]), S(spec.PILL_CHECK))
            Pin(widget.label, "LEFT", widget.pill, "LEFT", spec.PILL_TEXT_X, 1)
        end
        local infoX = left + (block.pillWidth > 0 and block.pillWidth + spec.INFO_GAP or 0)
        Pin(widget.info, "LEFT", body, "TOPLEFT", infoX, -(top + spec.PILL_HEIGHT / 2))
        ShowParts(widget, true)
        Show(widget.pill, block.pillWidth > 0)
        Show(widget.info, block.info ~= "")
        return
    elseif kind == "objective" then
        At(widget.holder, left, top, width, height, body)
        Client.PlaceMobileJournalSlices(widget.slices, widget.holder, S(spec.OBJECTIVE_HEIGHT))
        local glyph = spec.PIECES.Objective_Target
        Pin(widget.icon, "CENTER", widget.holder, "LEFT", spec.OBJECTIVE_ICON_X + spec.OBJECTIVE_ICON / 2, 0)
        Client.SetObjectSize(widget.icon, S(spec.OBJECTIVE_ICON * glyph[1] / glyph[2]), S(spec.OBJECTIVE_ICON))
        Pin(widget.label, "LEFT", widget.holder, "LEFT", spec.OBJECTIVE_TEXT_X, 0)
    elseif kind == "reward" then
        At(widget.holder, left, top, width, height, body)
        local column = 1
        while widget.cells and widget.cells[column] do
            local cell = widget.cells[column]
            local item = block.items[column]
            if cell.holder then
                Pin(cell.holder, "TOPLEFT", widget.holder, "TOPLEFT",
                    (column - 1) * (block.columnWidth + REWARD_COLUMN_GAP), 0)
                Client.SetObjectSize(cell.holder, S(block.columnWidth), S(height))
                Pin(cell.icon, "LEFT", cell.holder, "LEFT", 0, 0)
                Client.SetObjectSize(cell.icon, S(spec.REWARD_ICON), S(spec.REWARD_ICON))
                Pin(cell.label, "LEFT", cell.holder, "LEFT", spec.REWARD_TEXT_X, 0)
                Show(cell.holder, item ~= nil)
            end
            column = column + 1
        end
    elseif kind == "money" then
        At(widget.holder, left, top, width, height, body)
    end
    ShowParts(widget, true)
end

-- The header art for a quest page: its quest-log header's class, profession or
-- zone art, by folded name in any locale (mobile/questjournalart.lua). Sub-area
-- headers have none: UnrealQuest's map fallback is not reproduced.
function MobileJournal:ZoneArtFor(quest)
    local names = UnrealUIMobile.questJournalArt
    local key = quest and NameKey(quest.zone)
    return names and key and names[key] or nil
end

function MobileJournal:DrawDetail(quest, detail)
    local spec = Spec()
    local used = {}
    local blocks = quest and self:BuildBlocks(quest, detail) or {}
    local width = self.pageWidth
    local index = 1
    while blocks[index] do
        local block = blocks[index]
        used[block.kind] = (used[block.kind] or 0) + 1
        block.widget = self:GetBlock(block.kind, used[block.kind])
        block.height = block.widget and self:FillBlock(block.widget, block, width) or 0
        index = index + 1
    end
    -- Retire the pooled widgets this page does not use.
    local kindIndex = 1
    while BLOCK_KINDS[kindIndex] do
        local kind = BLOCK_KINDS[kindIndex]
        local pool = self.blocks[kind] or {}
        local poolIndex = (used[kind] or 0) + 1
        while pool[poolIndex] do
            ShowParts(pool[poolIndex], false)
            poolIndex = poolIndex + 1
        end
        kindIndex = kindIndex + 1
    end

    local top = 0
    local artBottom = nil
    local rewards = {}
    index = 1
    while blocks[index] do
        local block = blocks[index]
        local widget = block.widget
        if widget then
            top = top + (index > 1 and block.gap or 0)
            if not artBottom and block.kind ~= "title" and block.kind ~= "status" then
                artBottom = spec.DETAIL_TOP + top - spec.ZONE_ART_GAP
            end
            self:PlaceBlock(widget, block, 0, top, block.height, width)
            if block.kind == "reward" then
                table.insert(rewards, { widget = widget, top = top, height = block.height })
            end
            top = top + block.height
        end
        index = index + 1
    end
    self.rewardRows = rewards
    -- The art ends just above the first box under the title and level line
    -- (or under the last block when there is none), cropped to that box.
    local artHeight = (artBottom or math.min(spec.DETAIL_TOP + top, spec.DETAIL_BOTTOM)) - self.zoneArtTop
    local artSlug = artHeight > 0 and self:ZoneArtFor(quest) or nil
    if artSlug then
        At(self.zoneArt, self.zoneArtX, self.zoneArtTop, self.zoneArtWidth, artHeight)
        local fade = spec.ZONE_ART_FADE < artHeight and spec.ZONE_ART_FADE or artHeight
        At(self.zoneArtFade, self.zoneArtX, self.zoneArtTop + artHeight - fade, self.zoneArtWidth, fade)
        Client.ShowObject(self.zoneArtFade)
    else
        Client.HideObject(self.zoneArtFade)
    end
    Client.SetMobileJournalZoneArt(self.zoneArt, artSlug, self.zoneArtWidth, artHeight)
    if quest then
        Client.HideObject(self.emptyDetail)
    else
        Fit(self.emptyDetail, L("MOBILE_JOURNAL_NO_SELECTION"), spec.EMPTY_SIZE, width, Color("muted"))
        Client.ShowObject(self.emptyDetail)
    end
    self.detailPage:Set({}, 1, top)
    self:DrawPageScroll()
    self:DrawButtons(quest)
end

-- Everything that follows the page's offset.
function MobileJournal:DrawPageScroll()
    local spec, page = Spec(), self.detailPage
    self:DrawScrollbar(self.detailBar, self.W - spec.MARGIN - spec.DETAIL_SCROLL_RIGHT - spec.SCROLL_WIDTH,
        spec.DETAIL_SCROLL_TOP, spec.DETAIL_SCROLL_BOTTOM, page.offset + 1, page.max + 1,
        page.view, page.content)
    local alpha = math.max(0, 1 - page.offset / ZONE_ART_SCROLL_FADE)
    Paint(self.zoneArt, { 1, 1, 1, alpha })
    Paint(self.zoneArtFade, { 1, 1, 1, alpha })
    -- A reward scrolled out of the page takes no tap from what lies there.
    local rewards = self.rewardRows or {}
    local index = 1
    while rewards[index] do
        local reward = rewards[index]
        local centre = reward.top + reward.height / 2
        local inView = centre >= page.offset and centre <= page.offset + page.view
        local column = 1
        while reward.widget.cells and reward.widget.cells[column] do
            local tap = reward.widget.cells[column].tap
            if tap then
                tap:EnableMouse(inView)
            end
            column = column + 1
        end
        index = index + 1
    end
end

function MobileJournal:DrawButtons(quest)
    local spec = Spec()
    Show(self.more, quest ~= nil)
    Show(self.track, quest ~= nil)
    if self.track and quest then
        Fit(self.track.label, IsFollowed(quest) and L("MOBILE_JOURNAL_UNTRACK") or L("MOBILE_JOURNAL_TRACK"),
            spec.TRACK_SIZE, self.trackWidth - 60, Color("dark"))
    end
    local canLink = quest ~= nil and Client.HasChatInput()
    Show(self.link, canLink)
    if self.link and canLink then
        Fit(self.link.label, L("MOBILE_JOURNAL_LINK_CHAT"), spec.MAP_SIZE, self.linkWidth - 60, Color("cream"))
    end
end

-- Drawing: "..." menu ------------------------------------------------------------------

function MobileJournal:MenuItems(quest, now)
    local items = {}
    local index = LiveIndex(quest)
    if index and Client.GetPartyMemberCount() > 0 and Client.IsQuestLogEntryPushable(index) then
        table.insert(items, { action = "share", text = L("MOBILE_JOURNAL_SHARE") })
    end
    if index then
        local confirming = self.confirmUntil and now < self.confirmUntil
        table.insert(items, { action = "abandon",
            text = confirming and L("MOBILE_JOURNAL_ABANDON_CONFIRM") or L("MOBILE_JOURNAL_ABANDON"),
            color = "danger" })
    end
    return items
end

-- One "..." menu row: an icon, a left-aligned label and the rule above it.
function MobileJournal:MenuRow(index)
    local item = Button("MenuItem" .. index, self.menu)
    if item then
        item.icon = Client.AddMobileJournalArt(item, "ARTWORK", "Menu_Share")
        item.label = Label(item, "GameFontNormal")
        item.rule = Client.AddMobileJournalRule(item, Color("rule"))
    end
    return item
end

function MobileJournal:DrawMenu(quest, now)
    local spec = Spec()
    local items = (self.menuOpen and quest) and self:MenuItems(quest, now) or {}
    local count = table.getn(items)
    if count == 0 or not self.menu then
        self.menuOpen = false
        if self.more and self.more.art then
            Client.SetMobileJournalArt(self.more.art, "More")
        end
        Client.HideObject(self.menuPointer)
        Client.HideObject(self.menu)
        Client.HideObject(self.catcher)
        return
    end
    -- The rows first: the longest text sets the menu's width.
    local textRoom = spec.MENU_MAX_WIDTH - spec.MENU_PAD * 2 - spec.MENU_TEXT_X - spec.MENU_TEXT_PAD
    local widest = 0
    local index = 1
    while index <= count do
        local item = self.menuItems[index]
        if not item then
            item = self:MenuRow(index)
            self.menuItems[index] = item
        end
        if item then
            local entry = items[index]
            item.uuiAction = entry.action
            local textWidth = Fit(item.label, entry.text, spec.MENU_SIZE, textRoom,
                Color(entry.color or "cream"))
            if textWidth > widest then
                widest = textWidth
            end
        end
        index = index + 1
    end
    local width = widest + spec.MENU_PAD * 2 + spec.MENU_TEXT_X + spec.MENU_TEXT_PAD
    if width < spec.MENU_WIDTH then
        width = spec.MENU_WIDTH
    end
    local height = spec.MENU_PAD * 2 + count * spec.MENU_ITEM + (count - 1) * spec.MENU_GAP
    local x = self.moreX + spec.MORE_SIZE - width
    local y = spec.BUTTON_TOP - spec.MENU_LIFT - height
    if self.more and self.more.art then
        Client.SetMobileJournalArt(self.more.art, "More_Active")
    end
    At(self.menu, x, y, width, height)
    Client.LayMobileJournalFrame(self.menuFrame, self.menu, S(spec.FRAME_UNIT))
    if self.menuPointer then
        Client.SetObjectSize(self.menuPointer, S(spec.MENU_POINTER), S(spec.MENU_POINTER))
        Pin(self.menuPointer, "TOPLEFT", self.menu, "BOTTOMLEFT",
            width - spec.MORE_SIZE / 2 - spec.MENU_POINTER / 2, spec.MENU_POINTER_OVERLAP)
        Client.ShowObject(self.menuPointer)
    end
    index = 1
    while index <= count do
        local item = self.menuItems[index]
        if item then
            local rowWidth = width - spec.MENU_PAD * 2
            At(item, x + spec.MENU_PAD, y + spec.MENU_PAD + (index - 1) * (spec.MENU_ITEM + spec.MENU_GAP),
                rowWidth, spec.MENU_ITEM)
            Client.SetMobileJournalArt(item.icon,
                items[index].action == "abandon" and "Menu_Abandon" or "Menu_Share")
            Client.SetObjectSize(item.icon, S(spec.MENU_ICON), S(spec.MENU_ICON))
            Pin(item.icon, "LEFT", item, "LEFT", spec.MENU_ICON_LEFT, 0)
            Pin(item.label, "LEFT", item, "LEFT", spec.MENU_TEXT_X, 0)
            if item.rule then
                Pin(item.rule, "CENTER", item, "TOP", 0, spec.MENU_GAP / 2)
                Client.SetObjectSize(item.rule, S(rowWidth - spec.MENU_RULE_INSET * 2),
                    S(spec.MENU_RULE_HEIGHT))
                Show(item.rule, index > 1)
            end
            Client.ShowObject(item)
        end
        index = index + 1
    end
    while self.menuItems[index] do
        Client.HideObject(self.menuItems[index])
        index = index + 1
    end
    Client.ShowObject(self.catcher)
    Client.ShowObject(self.menu)
end

-- Refresh --------------------------------------------------------------------------

-- Everything the drawing depends on, so an unchanged journal is not laid out
-- again.
function MobileJournal:Signature(entries, quest, detail, total, now)
    local parts = {
        self.tab, tostring(self.searching), self.searchText,
        tostring(self.menuOpen), tostring(self.confirmUntil and now < self.confirmUntil),
        tostring(self.s), tostring(self.W), total, tostring(Client.GetPartyMemberCount()),
    }
    local index = 1
    while entries[index] do
        local entry = entries[index]
        if entry.kind == "section" then
            table.insert(parts, "s:" .. entry.zone .. ":" .. tostring(entry.folded) .. ":" .. entry.count)
        else
            local row = entry.quest
            table.insert(parts, "q:" .. tostring(row.titleKey) .. ":" .. LevelTitle(row) .. ":"
                .. tostring(row.isComplete) .. ":" .. tostring(IsFollowed(row)))
        end
        index = index + 1
    end
    if quest then
        table.insert(parts, "sel:" .. tostring(quest.titleKey) .. ":" .. tostring(IsFollowed(quest)))
        local objectives = quest.objectives or {}
        index = 1
        while objectives[index] do
            table.insert(parts, tostring(objectives[index].text) .. tostring(objectives[index].finished))
            index = index + 1
        end
        if detail then
            table.insert(parts, tostring(detail.description) .. "|" .. tostring(detail.summary))
            local rewards = detail.rewards or {}
            table.insert(parts, tostring(rewards.money) .. ":" .. table.getn(rewards.rewards or {})
                .. ":" .. table.getn(rewards.choices or {}))
        end
    end
    return table.concat(parts, "\031")
end

function MobileJournal:Refresh()
    if not self.shown or not self.root then
        return
    end
    local now = Client.Now() or 0
    self.refreshedAt = now
    self.dirty = false
    self:UpdateScale()
    local entries, shown, total = self:BuildEntries()
    if self.revealKey then
        local revealedEntries, revealedShown, revealedTotal = self:RevealPending(shown)
        if revealedEntries then
            entries, shown, total = revealedEntries, revealedShown, revealedTotal
        end
    end
    local quest = self:ResolveSelection(shown)
    local detail = quest and self:ReadDetail(quest, now) or nil
    local signature = self:Signature(entries, quest, detail, total, now)
    -- A wrapped label's height may only settle a frame after its text is
    -- set (widgets.fontstring_stringwidth_clamped_by_setwidth): every change
    -- is laid out once more on the next pass, as the mobile tracker does.
    local settle = self.settlePending and signature == self.signature
    self.settlePending = signature ~= self.signature
    if signature == self.signature and not settle then
        return
    end
    self.signature = signature
    self:DrawHeader(total)
    self:DrawTabs()
    self:DrawList(entries, quest, total)
    self:DrawDetail(quest, detail)
    self:DrawMenu(quest, now)
end

-- Touch ----------------------------------------------------------------------------

-- A cursor move after TOUCH_GAP starts a new touch (the reward tooltip closes
-- on one); scrolling is mobile/scroll.lua's.
function MobileJournal:StepTouch(now)
    local x, y = Client.GetCursorPixels()
    if not x or (x == self.cursorX and y == self.cursorY) then
        return
    end
    local first = self.cursorX == nil
    local idle = now - (self.movedAt or 0) > TOUCH_GAP
    self.cursorX, self.cursorY, self.movedAt = x, y, now
    if not first and idle then
        self.touch = {}
    end
end

-- Open and close -------------------------------------------------------------------

function MobileJournal:IsEnabled()
    return self.active and true or false
end

function MobileJournal:EnsureBuilt()
    if self.built then
        return true
    end
    if self.buildFailed then
        return false
    end
    if not self:Build() then
        self.buildFailed = true
        return false
    end
    self.built = true
    self:UpdateScale()
    return true
end

-- The journal's own ticker: every frame while open, CLOSED_INTERVAL while
-- closed (the stock Quest Log poll), plus the one-off prebuild.
local function Schedule(interval)
    MobileJournal.interval = interval
end

-- Opens the journal on `quest` (or where it was). False when the journal is
-- off or cannot be built: the stock Quest Log then stays.
function MobileJournal:Open(quest, origin)
    if not self:IsEnabled() or not self:EnsureBuilt() then
        return false
    end
    if quest and quest.titleKey then
        if quest.titleKey ~= self.selectedKey then
            self.detailPage:Reset()
        end
        self.selectedKey = quest.titleKey
        self.revealKey = quest.titleKey
    end
    self.opens = self.opens + 1
    self.lastOrigin = origin
    if not self.shown then
        self.shown = true
        self.menuOpen = false
        self.confirmUntil = nil
        self.cursorX, self.cursorY, self.touch = nil, nil, nil
        self.questList.scroller:Stop()
        self.detailPage.scroller:Stop()
        self.detailCache = nil
        Client.ShowObject(self.root)
        Client.RaiseMobileJournal(self.root)
        Schedule(0)
    end
    self.signature = nil
    self:Refresh()
    return true
end

function MobileJournal:Close()
    if not self.shown then
        return
    end
    self:HideRewardTooltip("journal closed")
    self.shown = false
    self.menuOpen = false
    self.confirmUntil = nil
    self.touch = nil
    if self.searching then
        self:SetSearching(false)
    end
    Client.HideObject(self.root)
    Schedule(CLOSED_INTERVAL)
end

function MobileJournal:Toggle(quest, origin)
    if self.shown then
        self:Close()
        return true
    end
    return self:Open(quest, origin)
end

-- Builds the closed journal once and loads its textures for PREWARM_SECONDS.
function MobileJournal:Prebuild(now)
    if self.prewarmed or not self:IsEnabled() or not self:EnsureBuilt() then
        return
    end
    self.prewarmed = true
    local selection = Client.GetQuestLogSelection()
    local quest = selection and self:QuestAtIndex(selection)
    self.loader = Client.PrewarmTextures(Client.GetMobileJournalTextures(
        quest and self:ZoneArtFor(quest)))
    self.loaderUntil = now + PREWARM_SECONDS
end

-- Inside the stock window's own OnShow: the journal is up before that window's
-- first frame, and the next Tick hides it outside the client's show.
function MobileJournal:OnNativeLogShown()
    if not self:IsEnabled() or not self:EnsureBuilt() then
        Client.SetNativeQuestLogConcealed(false)
        return
    end
    Client.SetNativeQuestLogConcealed(true)
    local selection = Client.GetQuestLogSelection()
    self.takeoverOpened = self:Open(selection and self:QuestAtIndex(selection) or nil, "native")
end

-- The quest at a stock Quest Log row, from the model.
function MobileJournal:QuestAtIndex(index)
    local quests = QJ.Model.GetOrderedQuests()
    local position = 1
    while quests[position] do
        if quests[position].index == index then
            return quests[position]
        end
        position = position + 1
    end
    return nil
end

function MobileJournal:Tick()
    if not self:IsEnabled() then
        Client.SetNativeQuestLogConcealed(false)
        if self.shown then
            self:Close()
        end
        return
    end
    -- The stock Quest Log, however the client opened it, gives way to the
    -- journal, on the quest it had selected.
    if Client.IsNativeQuestLogShown() and self:EnsureBuilt() then
        local selection = Client.GetQuestLogSelection()
        Client.HideNativeQuestLog()
        self.takeovers = self.takeovers + 1
        if not self.takeoverOpened then
            self:Open(selection and self:QuestAtIndex(selection) or nil, "native")
        end
    end
    self.takeoverOpened = nil
    Client.SetNativeQuestLogConcealed(false)
    if not self.shown then
        return
    end
    local now = Client.Now() or 0
    self:StepTouch(now)
    self.questList:Step()
    self.detailPage:Step()
    -- A new touch anywhere (a tap off the buttons or a drag) closes the
    -- reward tooltip; taps on buttons close it in OnTap.
    if self:IsRewardTipTouched() then
        self:HideRewardTooltip("touch")
    end
    if self.searching and self.searchBox then
        local text = Client.GetMobileJournalSearchText(self.searchBox)
        if text ~= self.searchText then
            self.searchText = text
            self.questList:Reset()
            self.dirty = true
        end
    end
    if self.confirmUntil and now >= self.confirmUntil then
        self.confirmUntil = nil
        self.dirty = true
    end
    if self.dirty or now - (self.refreshedAt or 0) >= REFRESH_INTERVAL then
        self:Refresh()
    end
end

-- The ticker, the stock Quest Log takeover and the model's change events.
function MobileJournal:Activate()
    if self.active then
        return true
    end
    self.active = true
    Schedule(CLOSED_INTERVAL)
    Client.AddQuestLogShowHandler(function()
        MobileJournal:OnNativeLogShown()
    end)
    self.prebuildAt = (Client.Now() or 0) + PREBUILD_DELAY
    self.ticker.elapsed = 0
    self.ticker:SetScript("OnUpdate", function()
        MobileJournal:OnUpdate()
    end)
    self.ticker:RegisterEvent("QUEST_LOG_UPDATE")
    self.ticker:RegisterEvent("QUEST_WATCH_UPDATE")
    self.ticker:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
    self.ticker:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self.ticker:RegisterEvent("ZONE_CHANGED")
    return true
end

function MobileJournal:OnUpdate()
    local now = Client.Now() or 0
    local ticker = self.ticker
    -- Set in a loading event of a reload, where GetTime() reads 0
    -- (knowledge.json / api.gettime_zero_at_entering_world): it starts now.
    if self.prebuildAt and self.prebuildAt <= PREBUILD_DELAY then
        self.prebuildAt = now + PREBUILD_DELAY
    end
    if self.prebuildAt and now >= self.prebuildAt then
        self.prebuildAt = nil
        self:Prebuild(now)
    end
    if self.loader and now >= (self.loaderUntil or 0) then
        Client.HideObject(self.loader)
        self.loader = nil
    end
    if now - (ticker.last or 0) < (self.interval or CLOSED_INTERVAL) then
        return
    end
    ticker.last = now
    local ok = pcall(self.Tick, self)
    if not ok then
        self.errors = (self.errors or 0) + 1
    end
end

function MobileJournal:GetReport()
    return {
        active = self.active and true or false,
        enabled = self:IsEnabled() and true or false,
        built = self.built and true or false,
        shown = self.shown and true or false,
        tab = self.tab,
        searching = self.searching and true or false,
        selected = self.selectedKey,
        listScroll = self.questList and self.questList.offset,
        detailScroll = self.detailPage and self.detailPage.offset,
        opens = self.opens,
        takeovers = self.takeovers,
        taps = self.taps,
        rewardTip = self.rewardTip and self.rewardTip.key or nil,
        rewardTipCloses = self.rewardTipCloses or 0,
        lastOrigin = self.lastOrigin,
        errors = self.errors or 0,
    }
end

-- Idle when UnrealQuest is loaded: its own journal handles the Quest Log.
MobileJournal.ticker = CreateFrame("Frame")
MobileJournal.ticker:RegisterEvent("PLAYER_LOGIN")
MobileJournal.ticker:SetScript("OnEvent", function()
    if event == "PLAYER_LOGIN" then
        if getglobal("UnrealQuest") == nil then
            MobileJournal:Activate()
        end
        return
    end
    QJ.Model.dirty = true
    if MobileJournal.shown then
        MobileJournal.dirty = true
    end
end)
