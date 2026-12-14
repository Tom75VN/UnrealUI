-- unrealUI :: mobile/questlogpad.lua
--
-- Mobile client: the fullscreen Quest Log with a controller (user request
-- 2026-12-14: "fully compatible with gamepad, with glyph shortcut"), both
-- UnrealQuest's journal and our own (questjournal.lua). windowpad.lua keeps the
-- glow, A and the rest; this file adds what a list beside a page needs:
--
-- - the focus opens on the chosen quest, and the page follows the focus;
-- - D-pad up / down step the list's entries, scrolling it (our move by entry,
--   not by frame: rows are pooled and cut off ones take no focus);
-- - A on a quest or D-pad right goes to the page's rewards, D-pad left or B
--   comes back; on the page, up / down with nothing that way scroll the text;
-- - follow, map and "..." are never focused: each has its own button;
-- - X follow (our journal: track), Y show on map (ours: link in chat),
--   Back the "..." menu, L3 search, LB / RB the All / Zone tabs, the right
--   stick scrolls the text, B steps out, then closes; each drawn as a glyph
--   on what it does.
--
-- Positions are the journal's design units (journal.s). NOT_TESTED on our own
-- journal unless the reference says otherwise.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI or not UnrealUIMobile.windowPad
    or not UnrealUIMobile.questJournal then return end

local QP = {
  M = UnrealUIMobile,
  U = UnrealUI,
  WP = UnrealUIMobile.windowPad,
  -- Glyph cell; right stick: seconds between text steps at full push.
  glyph = 66, stickEvery = 0.18,
  -- Two reports of one B (the pad event and the client's Escape).
  backGap = 0.15, jumpWait = 0.15,
  marks = {},
}
QP.M.questPad = QP

-- The journal on screen ---------------------------------------------------------

function QP.Journal()
  local WP = QP.WP
  if WP.popup then return nil end
  local data = QP.M.settingsData
  local journal = data and data.UqModule and data.UqModule("MobileJournal")
  if journal and journal.shown and WP.Shown(journal.root) then return journal end
  journal = QP.M.questJournal.journal
  if journal and journal.shown and WP.Shown(journal.root) then return journal end
  return nil
end

-- UnrealQuest's journal and ours name a button's action and subject differently.
function QP.Action(frame)
  if not frame then return nil end
  return frame.unrealQuestAction or frame.uuiAction, frame.unrealQuestSubject or frame.uuiSubject
end

function QP.Active()
  return QP.WP.Bar() ~= nil and QP.Journal() ~= nil
end

function QP.Under(frame, root)
  return frame ~= nil and root ~= nil and QP.WP.DP.Under(frame, root) or false
end

-- The list ----------------------------------------------------------------------

function QP.Count(journal)
  if journal.listEntries then return table.getn(journal.listEntries) end
  local list = journal.questList
  return list and table.getn(list.items) or 0
end

function QP.Entry(journal, index)
  if journal.listEntries then return journal.listEntries[index] end
  local item = journal.questList and journal.questList.items[index]
  return item and item.entry
end

function QP.Key(entry)
  if not entry then return nil end
  if entry.kind == "section" then return "s:" .. entry.zone end
  return "q:" .. tostring(entry.quest.titleKey)
end

-- The key of a list row, nil for anything else.
function QP.RowKey(frame)
  local action, subject = QP.Action(frame)
  if action == "fold" then return "s:" .. tostring(subject) end
  if action == "select" and subject then return "q:" .. tostring(subject.titleKey) end
  return nil
end

function QP.IndexOf(journal, key)
  local n
  for n = 1, QP.Count(journal) do
    if QP.Key(QP.Entry(journal, n)) == key then return n end
  end
  return nil
end

-- The shown row of `key`: rows are pooled, so it is looked up each time.
function QP.Find(pool, key)
  local _, row
  for _, row in pairs(pool) do
    if QP.WP.Shown(row) and QP.RowKey(row) == key then return row end
  end
  return nil
end

function QP.Row(journal, key)
  if journal.rows then
    return QP.Find(journal.rows.quest, key) or QP.Find(journal.rows.section, key)
  end
  return journal.questList and QP.Find(journal.questList.used, key)
end

-- A finger's glide or drag ends; the pointer the client warps to a row is no
-- finger (UnrealQuest's journal reads drags from it).
function QP.Calm(journal)
  if journal.listEntries then
    journal.touch, journal.listVelocity, journal.listDraggedAt, journal.listCaughtAt = nil, 0, nil, nil
  end
end

function QP.Redraw(journal)
  journal.dirty = true
  journal:Refresh()
end

-- Scrolls the list so entry `index` is whole in view, with its header when
-- that is the entry above.
function QP.Ensure(journal, index)
  local above = index > 1 and QP.Entry(journal, index - 1)
  local first = above and above.kind == "section" and index - 1 or index
  if not journal.listEntries then
    local list = journal.questList
    local item, head = list.items[index], list.items[first]
    if not item or not head then return end
    list.scroller:Stop()
    list:Reveal(head.top, item.top + item.height - head.top)
    return
  end
  local spec = QP.M.questJournal.Client.MOBILE_JOURNAL
  local top, headTop, height = spec.ROW_SELECTED_GROW, 0, 0
  local n
  for n = 1, index do
    height = journal:EntryHeight(journal.listEntries[n])
    if n == first then headTop = top end
    if n < index then top = top + height + spec.ROW_GAP end
  end
  local offset = journal.listScroll - 1
  local view = spec.LIST_BOTTOM - spec.LIST_TOP
  local grow = spec.ROW_SELECTED_GROW
  if headTop - grow < offset then
    journal:MoveList(headTop - grow + 1)
  elseif top + height + grow > offset + view then
    journal:MoveList(top + height + grow - view + 1)
  end
end

function QP.Select(journal, quest)
  if not quest or quest.titleKey == journal.selectedKey then return false end
  journal.selectedKey = quest.titleKey
  journal.menuOpen, journal.confirmUntil = false, nil
  if journal.listEntries then journal.detailScroll = 1 else journal.detailPage:Reset() end
  return true
end

-- The focus onto list entry `index`; its row, or nil.
function QP.Go(journal, index)
  local entry = QP.Entry(journal, index)
  if not entry then return nil end
  local key = QP.Key(entry)
  QP.Calm(journal)
  QP.Ensure(journal, index)
  if entry.kind ~= "section" then QP.Select(journal, entry.quest) end
  QP.Redraw(journal)
  QP.key, QP.last = key, key
  QP.WP.Scan()
  local row = QP.Row(journal, key)
  if row then QP.seen, QP.WP.focus = row, row end
  return row
end

-- Onto `key`, else the chosen quest, else the first entry.
function QP.Land(journal, key)
  local index = key and QP.IndexOf(journal, key)
  if not index and journal.selectedKey then
    index = QP.IndexOf(journal, "q:" .. journal.selectedKey)
  end
  if QP.Count(journal) == 0 then
    QP.key = nil
    return nil
  end
  return QP.Go(journal, index or 1)
end

-- Focus (windowpad.lua WP.Focus) ------------------------------------------------

function QP.Keep(frame)
  QP.seen = frame
  return frame
end

-- A list row may not be measured yet: the focus stays on it all the same.
function QP.Holds(frame)
  return QP.key ~= nil and frame == QP.seen and QP.Active() and QP.WP.Shown(frame)
end

-- Someone else moved the focus (a generic D-pad move, the client's cursor).
function QP.Adopt(journal, focus)
  local key = QP.RowKey(focus)
  QP.key = key
  if not key then return focus end
  QP.last = key
  local index = QP.IndexOf(journal, key)
  local entry = index and QP.Entry(journal, index)
  if entry and entry.kind ~= "section" and entry.quest.titleKey ~= journal.selectedKey then
    return QP.Go(journal, index) or focus
  end
  return focus
end

function QP.Focus(focus)
  local WP = QP.WP
  local journal = QP.Journal()
  if not journal then
    QP.journal = nil
    return focus
  end
  if journal.menuOpen then
    QP.menu = QP.menu or focus
    return focus
  end
  if journal.rewardTip then return focus end
  if QP.journal ~= journal or QP.opened ~= journal.opens then
    QP.journal, QP.opened = journal, journal.opens
    QP.menu, QP.jump, QP.jumpAt, QP.key, QP.seen, QP.last = nil, nil, nil, nil, nil, nil
    return QP.Keep(QP.Land(journal) or focus)
  end
  if QP.menu then
    -- The "..." menu closed: back to where it was opened from.
    local before = QP.menu
    QP.menu = nil
    if not QP.key and WP.Shown(before) then return QP.Keep(before) end
    focus = QP.seen
  end
  if focus ~= QP.seen and focus and WP.IndexOf(focus) then
    return QP.Keep(QP.Adopt(journal, focus))
  end
  if QP.key then
    local row = QP.Row(journal, QP.key)
    if row then return QP.Keep(row) end
    return QP.Keep(QP.Land(journal, QP.key) or focus)
  end
  if not focus or not WP.IndexOf(focus) then return QP.Keep(QP.Land(journal, QP.last) or focus) end
  return QP.Keep(focus)
end

-- Input --------------------------------------------------------------------------

-- Follow / Track, Show on Map / Link and "..." take no focus (user request
-- 2026-12-14): X, Y and Back press them. From WP.Scan, before its walk.
function QP.Skip()
  local journal = QP.Journal()
  if not journal then return end
  if journal.track then journal.track.uuiPadSkip = true end
  if journal.map then journal.map.uuiPadSkip = true end
  if journal.link then journal.link.uuiPadSkip = true end
  if journal.more then journal.more.uuiPadSkip = true end
end

-- Onto the page's first reward in view; false with none.
function QP.Page()
  local WP = QP.WP
  local items = WP.Scan()
  local n
  for n = 1, table.getn(items) do
    if QP.Action(items[n].frame) == "reward" then
      QP.Put(items[n].frame)
      return true
    end
  end
  return false
end

function QP.Put(frame)
  if not frame then return end
  QP.key, QP.WP.focus, QP.seen = nil, frame, frame
end

function QP.Tap(journal, button)
  if not button or not QP.WP.Shown(button) then return end
  journal:OnTap(button)
  QP.WP.scanned = 0
end

function QP.ScrollStep(journal, way)
  journal:StepScroll(way > 0 and "detailDown" or "detailUp")
  if journal.listEntries then QP.Redraw(journal) end
end

function QP.Move(journal, dir)
  local WP = QP.WP
  local focus = WP.Focus(true)
  local key = QP.RowKey(focus)
  local vertical = dir == "DU" or dir == "DD"
  if key then
    if vertical then
      local index = QP.IndexOf(journal, key)
      if not index then return true end
      local to = index + (dir == "DD" and 1 or -1)
      if to < 1 then
        QP.Put(journal.searching and journal.searchBox or journal.tabs[journal.tab])
      elseif to <= QP.Count(journal) then
        QP.Go(journal, to)
      end
    elseif dir == "DR" then
      QP.Page()
    end
    return true
  end
  -- The header's tabs and buttons: windowpad.lua's own walk.
  if not QP.Under(focus, journal.right) then return false end
  local from = WP.IndexOf(focus)
  local to = from and WP.Next(from, dir, nil, nil, journal.right)
  if to then
    QP.Put(WP.items[to].frame)
  elseif dir == "DL" then
    QP.Land(journal, QP.last)
  elseif vertical then
    QP.ScrollStep(journal, dir == "DD" and 1 or -1)
  end
  return true
end

-- LB / RB: the other of All and Zone.
function QP.Tab(journal)
  if journal.searching then return end
  local tab = journal.tabs[journal.tab == "all" and "zone" or "all"]
  if not tab then return end
  QP.Tap(journal, tab)
  QP.WP.Scan()
  QP.key = nil
  if not QP.Land(journal) then QP.Put(tab) end
end

function QP.Search(journal)
  QP.Tap(journal, journal.searchButton)
  QP.WP.Scan()
  if journal.searching and journal.searchBox then
    QP.Put(journal.searchBox)
    QP.WP.Type(journal.searchBox)
  else
    QP.Land(journal, QP.last)
  end
end

-- B: one level out.
function QP.Back(journal)
  local WP = QP.WP
  local now = GetTime()
  if now - (QP.backAt or -1) < QP.backGap then return end
  QP.backAt = now
  -- Also reached through the client's Escape, which QP.Handle never sees.
  WP.padAt = now
  if journal.rewardTip then
    journal:HideRewardTooltip("back")
  elseif journal.menuOpen then
    journal.menuOpen, journal.confirmUntil = false, nil
    QP.Redraw(journal)
  elseif journal.searching then
    QP.Tap(journal, journal.searchButton)
    WP.Scan()
    QP.Land(journal, QP.last)
  elseif QP.Under(WP.focus, journal.right) then
    QP.Land(journal, QP.last)
  else
    journal:Close()
  end
  WP.scanned = 0
end

-- The client's Escape (its cursor's B), from WP.InnerClose.
function QP.Escape()
  local bar = QP.WP.Bar()
  if not bar or not bar.active then return false end
  if GetTime() - (QP.backAt or -1) < QP.backGap then return true end
  local journal = QP.Journal()
  if not journal then return false end
  QP.Back(journal)
  return true
end

-- A press from WP.Handle; false leaves it to windowpad.lua.
function QP.Handle(id)
  local journal = QP.Journal()
  if not journal then return false end
  local WP = QP.WP
  -- The client's cursor jumps when the rows under it change: only a move long
  -- after a press is the left stick's (WP.Follow).
  WP.padAt = GetTime()
  local focus = WP.Focus(true)
  if journal.rewardTip then
    if id == "A" or id == "B" then
      journal:HideRewardTooltip("back")
      WP.scanned = 0
    end
    return true
  end
  local dpad = id == "DU" or id == "DD" or id == "DL" or id == "DR"
  if journal.menuOpen then
    if id == "A" or dpad then return false end
    if id == "B" or id == "BACK" then QP.Back(journal) end
    return true
  end
  if id == "B" then
    QP.Back(journal)
  elseif id == "A" then
    local action, subject = QP.Action(focus)
    if action == "fold" then
      QP.Calm(journal)
      journal.collapsed[subject] = not journal.collapsed[subject] or nil
      QP.Redraw(journal)
      QP.Land(journal, "s:" .. subject)
    elseif action == "select" then
      -- On release: the client's own A may still be on this row.
      QP.jump = true
    else
      return false
    end
  elseif id == "X" then
    QP.Tap(journal, journal.track)
  elseif id == "Y" then
    QP.Tap(journal, journal.map or journal.link)
  elseif id == "BACK" then
    if journal.more and WP.Shown(journal.more) then
      QP.menu = focus
      QP.Tap(journal, journal.more)
      WP.focus = nil
    end
  elseif id == "LS" then
    QP.Search(journal)
  elseif id == "LB" or id == "RB" then
    QP.Tab(journal)
  elseif id == "LT" or id == "RT" then
    QP.ScrollStep(journal, id == "RT" and 1 or -1)
  elseif dpad then
    return QP.Move(journal, id)
  end
  return true
end

function QP.Release(id)
  if id == "A" and QP.jump then
    QP.jump, QP.jumpAt = nil, GetTime() + QP.jumpWait
  end
end

-- The client's cursor is on a row of ours: its A clicks it.
function QP.ClientPress(id, node)
  if not QP.Journal() then return end
  -- Its click may redraw the rows (a tab, a section): see QP.Handle.
  QP.WP.padAt = GetTime()
  if id == "A" and QP.Action(node) == "select" then QP.jump = true end
end

-- The move to the page waits until the client's A is surely over, or its
-- click would land on a reward.
function QP.Jump()
  if not QP.jumpAt or GetTime() < QP.jumpAt then return end
  QP.jumpAt = nil
  if QP.Page() then QP.WP.Sync() end
end

-- The right stick scrolls the quest's text; y is down.
function QP.Stick(y)
  local journal = QP.Journal()
  if not journal or journal.menuOpen or journal.rewardTip or not y then return false end
  local WP = QP.WP
  local push = (math.abs(y) - WP.stickDead) / (WP.stickFull - WP.stickDead)
  local now = GetTime()
  if push <= 0 then
    QP.stepAt = nil
  elseif not QP.stepAt or now >= QP.stepAt or now < QP.stepAt - 1 then
    QP.ScrollStep(journal, y > 0 and 1 or -1)
    QP.stepAt = now + QP.stickEvery / math.min(push, 1)
  end
  return true
end

-- Glyphs -------------------------------------------------------------------------

function QP.Scrollable(journal)
  if journal.listEntries then return (journal.detailMax or 1) > 1 end
  local page = journal.detailPage
  return page and page.max > 0 or false
end

-- One glyph at `point` of `target`, `x` / `y` design units off; hidden when
-- `target` is, or `off`.
function QP.Mark(id, art, target, point, x, y, s, off)
  local mark = QP.marks[id]
  if not mark then
    mark = { tex = QP.holder:CreateTexture(nil, "OVERLAY") }
    QP.marks[id] = mark
  end
  if off or not target or not QP.WP.Shown(target) then
    if mark.shown then
      mark.shown = false
      mark.tex:Hide()
    end
    return
  end
  local bar = QP.M.gamepadBar
  if mark.family ~= bar.family or not mark.cropped then
    mark.family, mark.cropped = bar.family, true
    bar.Glyph(mark.tex, art)
  end
  if mark.target ~= target or mark.s ~= s then
    mark.target, mark.s = target, s
    mark.tex:SetWidth(QP.glyph * s)
    mark.tex:SetHeight(QP.glyph * s)
    mark.tex:ClearAllPoints()
    mark.tex:SetPoint("CENTER", target, point, x * s, y * s)
  end
  if not mark.shown then
    mark.shown = true
    mark.tex:Show()
  end
end

function QP.HideGlyphs()
  if QP.holderShown then
    QP.holderShown = false
    QP.holder:Hide()
  end
end

-- Each pad update (windowpad.lua), after the A glyph.
function QP.Draw()
  local journal = QP.Journal()
  if not journal or not QP.M.gamepadBar or not QP.WP.glow then
    QP.HideGlyphs()
    return
  end
  QP.Calm(journal)
  QP.Jump()
  if journal.menuOpen or journal.rewardTip then
    QP.HideGlyphs()
    return
  end
  if not QP.holder then
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("TOOLTIP")
    holder:SetAllPoints(UIParent)
    holder:EnableMouse(false)
    QP.holder = holder
  end
  -- Over the focus glow, under its A glyph (WP.Draw: the glow's level + 2).
  local level = QP.WP.glow.holder:GetFrameLevel() + 1
  if QP.level ~= level then
    QP.level = level
    QP.holder:SetFrameLevel(level)
  end
  local s, focus = journal.s or 1, QP.WP.focus
  local tabs = journal.tabs
  QP.Mark("LB", "LB", tabs.all, "LEFT", 34, 0, s)
  QP.Mark("RB", "RB", tabs.zone, "RIGHT", -34, 0, s)
  -- Where the A glyph sits on the focus, the button's own glyph steps aside.
  QP.Mark("LS", "LS", journal.searchButton, "TOPRIGHT", -2, -2, s, focus == journal.searchButton)
  QP.Mark("X", "X", journal.track, "LEFT", 44, 0, s)
  QP.Mark("Y", "Y", journal.map or journal.link, "LEFT", 44, 0, s)
  QP.Mark("BACK", "BACK", journal.more, "TOPRIGHT", -8, -8, s)
  QP.Mark("B", "B", journal.close, "BOTTOMLEFT", 2, 10, s, focus == journal.close)
  QP.Mark("RSV", "RSV", journal.detailBar and journal.detailBar.down, "CENTER", 0, 12, s,
    not QP.Scrollable(journal))
  if not QP.holderShown then
    QP.holderShown = true
    QP.holder:Show()
  end
end
