-- unrealUI :: mobile/windowpad.lua
--
-- Both clients: every other window with a controller (user request
-- 2026-12-11: "move between each interaction element with the gamepad on all
-- interface"). The Quick Menu, NPC dialogue, merchant, unit menu and radial
-- wheel keep their own pad code (quickpad.lua, dialogpad.lua, merchantpad.lua,
-- gamepadmenu.lua, radial.lua); this file covers the rest:
--
-- - the fullscreen journal windows (UnrealUIMobile.windowNames: character,
--   spellbook, talents, social, trainer, quest log, settings, group finder,
--   inspect, macros, transmog, crafting, emotes, Edit Mode, ...),
-- - the windows Escape closes (UISpecialFrames: bags, bank, mail, trade,
--   professions, the client's own special frames),
-- - a few named addon panels (loot, quick picker, hands, bar picker),
-- - the client's StaticPopups, alone while one is up (modal).
--
-- While one is open and the pad bar is bound, gamepadbinds.lua unbinds every
-- button (ctx.menu, as with the Quick Menu) and gamepadbar.lua hands each
-- press but Start to WP.Handle:
--
-- - D-pad: the pad focus glow (padglow.lua, A glyph on its corner) moves to
--   the nearest pressable element in that direction, in any open window.
--   A list scrolls (mobile/scroll.lua scrollers) before the focus leaves it.
--   On a slider, left / right change its value.
-- - A: presses the framed element (Click, else its OnClick / mouse scripts);
--   an edit box takes the keyboard.
-- - B: the topmost close / cancel button, else hides the window.
-- - Y: the shortcut screen (padassign.lua) for the spell, macro or item in
--   focus; a small Y hint sits under an item slot that can have one. A button
--   marked `uuiPadShortcut` with Y comes first (the Auction House's Buyout).
-- - LB / RB: the window's previous / next tab (journal tabs, uuiAction "tab").
--   The Inventory, alone or docked beside a window (bank, mail, trade): those of
--   the panel the focus is in, with their glyphs on its end tabs. The Auction
--   House's too (WP.Paged).
-- - X / Back: a button marked `uuiPadShortcut`, its glyph on it (the bags'
--   "..." menu).
-- - LT / RT: with the Inventory docked (merchant too), the left / right panel;
--   the Auction House's two panels too (WP.SwitchPanel).
-- - Right stick up / down: scrolls the section the focus is in, from any of its
--   elements (also the merchant's and an NPC dialogue's page). A scrollbar is
--   never focused.
--
-- Elements are found, not listed: visible, mouse-enabled Buttons, edit boxes,
-- sliders and frames with mouse scripts, not wider than most of the window
-- (veils and backgrounds), not cut off by a scroll clip. A frame sets
-- `uuiPadSkip = true` to stay out, `uuiPadBlock = true` with all it holds.
--
-- The client's pad cursor walks some of these windows too and presses its own
-- node with A (dialogpad.lua): while its node is one of our elements the focus
-- follows it and D-pad / A are left to it, so nothing is pressed twice. The
-- left stick moves only that cursor (no stick id reaches Lua): on a popup the
-- focus goes where the cursor went (WP.Follow), so it works as the D-pad.
-- A question with only a yes and a no has no focus to move (user request
-- 2026-12-14): no glow, an A glyph on yes and a B glyph on no, A and B press
-- them and the cursor is held on yes. That is a popup with two buttons and no
-- field, or a `uuiPadModal` carrying `uuiPadA` / `uuiPadB`. A popup carrying
-- `uuiPadA` (the flight question) draws its own glyphs.
--
-- A menu or panel open over a window (the bags' "..." menu, an item panel, a
-- picker, a question) carries `uuiPadModal`: its close function, or the catcher
-- frame a tap outside would hit. While one is shown the focus stays inside the
-- topmost one and B closes it.
--
-- The Quest Log's list, page and shortcuts are questlogpad.lua's.
--
-- Desktop (modules/gamepadhost.lua, `WP.M.desktop`): the client's own windows.
-- The host lists them (PadWindows, PadSkip), their tabs (PadTabs) and their
-- scroll frames (scroll.Note); X is a right click (PadUse) and Back stays the
-- bags' and the map's.
--
-- A pad press sets UnrealUIMobile.padPress around the click: the finger tap
-- guards (scroll.lua, settingswindow.lua, editmode.lua) read the finger's
-- place and would drop it. NOT_TESTED in game.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not (UnrealUIMobile or UnrealUI.padHost) then return end

local WP = {
  M = UnrealUIMobile or UnrealUI.padHost,
  U = UnrealUI,
  period = 0.1, last = 0,
  -- Elements are walked again at most this often without input.
  rescan = 0.5, scanned = 0,
  depth = 14, budget = 2500,
  -- An element wider and taller than this share of its window is a veil.
  big = 0.7,
  minSize = 6,
  -- Right stick: deflection ignored, deflection that is full speed, window
  -- heights a second at full speed, and the pause that ends a push.
  stickDead = 0.25, stickFull = 0.85, stickSpeed = 0.9, stickGap = 0.2,
  -- bagInset: the Inventory's tabs are narrow for their labels, so the glyph
  -- sits further out there.
  tabInset = 8, bagInset = 0,
  -- The LT / RT glyphs, after each panel's name: a 72 cell shows a button about
  -- 42 square. switchTop: the header's middle (the cell is 1 above the art's).
  -- titleX: where bw.BuildHeader and mc.Head start the name; switchGap: from
  -- its end to the glyph's centre. The count or repair box takes switchKeep of
  -- the right side. `kept`: the element each panel was left on, by panel frame.
  seekFor = 1, padGrace = 0.4,
  switchGlyph = 72, switchTop = 40, titleX = 92, switchGap = 36, switchKeep = 262,
  kept = {},
  -- The screens with the Inventory docked beside them (bw.Dock); the merchant's
  -- is merchantpad.lua's.
  docked = { "bankWindow", "mailWindow", "tradeWindow" },
  popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
  -- A popup's two buttons, then what makes it more than a yes or no. `parts`:
  -- their frame names by popup name.
  popupParts = { "Button1", "Button2", "Button3", "EditBox", "WideEditBox",
    "MoneyInputFrame" },
  parts = {},
  -- Seconds a question is up before A answers yes: a press that opened it must
  -- not answer it too.
  askGrace = 0.2,
  -- Addon panels that are neither journals nor in UISpecialFrames.
  extra = { "UnrealUIMobileLoot", "UnrealUIMobileQuickPicker",
    "UnrealUIMobileHands", "UnrealUIMobileBarPicker", "UnrealQuestMobileJournal" },
  closeActions = { close = true, cancel = true, menuclose = true, dismiss = true },
  shortcuts = { "B", "X", "Y", "BACK" },
  -- Pages in none of those lists (modules/screenalerts.lua), for WP.Covers.
  pages = { "UnrealUIMobileMacroWindow", "UnrealUIMobileMacroPicker",
    "UnrealUIMobileProfessions", "UnrealUIMobileGroupFinder",
    "UnrealUIGameSettings" },
  windows = {}, items = {}, hits = {}, none = {}, scrolling = {},
  scripts = { "OnClick", "OnMouseUp", "OnMouseDown" },
}
WP.DP, WP.PG = WP.M.dialogPad, WP.M.padGlow
if not WP.DP or not WP.PG then return end
WP.M.windowPad = WP

function WP.Truthy(value)
  return value and value ~= 0 and true or false
end

function WP.Debug(text)
  if type(WP.U.Debug) == "function" then WP.U.Debug("window pad: " .. tostring(text)) end
end

function WP.Get(object, method, a)
  return WP.PG.Get(object, method, a)
end

-- The pad bar while it is bound (the pad is the input in use), else nil.
function WP.Bar()
  return WP.DP.Bar()
end

-- A menu or screen with its own pad code lies over the windows.
function WP.Overlaid()
  local M = WP.M
  local qa, dialogs = M.quickActions, M.dialogPad
  local radial, menu, assign = M.radialPad, M.gamepadMenu, M.padAssign
  return (qa and qa.IsOpen()) or (assign and assign.Active()) or (dialogs and dialogs.Active() ~= nil)
    or (radial and radial.Active())
    or (menu and menu.open) or false
end

-- A window with its own pad code is up: those keep every press.
function WP.Busy()
  local merchant = WP.M.merchantPad
  return WP.Overlaid() or (merchant and merchant.Active() and not merchant.Yield()) or false
end

-- Windows --------------------------------------------------------------------

function WP.Shown(frame)
  return frame ~= nil and WP.Truthy(WP.Get(frame, "IsVisible"))
end

-- Parked out of sight (alpha 0 or off screen): not a window the player sees.
function WP.Parked(frame)
  local node, n = frame, 0
  while node and n < 20 do
    local alpha = tonumber(WP.Get(node, "GetAlpha"))
    if alpha and alpha < 0.02 then return true end
    node = WP.Get(node, "GetParent")
    n = n + 1
  end
  local rect = WP.DP.Rect(frame)
  local root = WP.root
  if not rect or not root then return true end
  return rect.x + rect.w / 2 < root.x - root.w / 2 or rect.x - rect.w / 2 > root.x + root.w / 2
    or rect.y + rect.h / 2 < root.y - root.h / 2 or rect.y - rect.h / 2 > root.y + root.h / 2
end

function WP.Add(list, frame)
  if not WP.Shown(frame) or WP.Parked(frame) then return end
  if WP.M.PadSkip and WP.M.PadSkip(frame) then return end
  local n
  for n = 1, table.getn(list) do
    if list[n] == frame or WP.DP.Under(frame, list[n]) then return end
  end
  -- A window inside this one was listed first: the outer one replaces it.
  n = 1
  while list[n] do
    if WP.DP.Under(list[n], frame) then table.remove(list, n) else n = n + 1 end
  end
  table.insert(list, frame)
end

-- The open windows into WP.windows (reused); true when a popup is up (only
-- the popups are listed then).
function WP.Windows()
  local list = WP.windows
  while table.getn(list) > 0 do table.remove(list) end
  local G = WP.U.G
  WP.root = WP.DP.Rect(UIParent)
  local n
  for n = 1, table.getn(WP.popups) do WP.Add(list, G(WP.popups[n])) end
  WP.popup = table.getn(list) > 0
  if WP.popup then return list, true end
  -- From the merchant into its docked Inventory (merchantpad.lua): that only.
  local merchant = WP.M.merchantPad
  local root = merchant and merchant.BagRoot()
  if root then WP.Add(list, root) else WP.Collect(list) end
  return list, false
end

-- Every open window but the popups, added to `list`.
function WP.Collect(list)
  local G = WP.U.G
  local n
  local names = WP.M.windowNames
  if names then
    local name
    for name in pairs(names) do WP.Add(list, G(name)) end
  end
  local special = G("UISpecialFrames")
  if type(special) == "table" then
    for n = 1, table.getn(special) do WP.Add(list, G(special[n])) end
  end
  for n = 1, table.getn(WP.extra) do WP.Add(list, G(WP.extra[n])) end
  if WP.M.PadWindows then WP.M.PadWindows(WP.Add, list) end
end

-- Every popup, window and page on screen, in a list of its own: the pad's
-- WP.windows stays as it is.
function WP.Everything()
  local list = WP.hits
  while table.getn(list) > 0 do table.remove(list) end
  local G = WP.U.G
  WP.root = WP.DP.Rect(UIParent)
  local n
  for n = 1, table.getn(WP.popups) do WP.Add(list, G(WP.popups[n])) end
  WP.Collect(list)
  for n = 1, table.getn(WP.pages) do WP.Add(list, G(WP.pages[n])) end
  return list
end

-- Whether an interface is up: Start then leaves the Quick Menu shut
-- (gamepadbar.lua; user request 2026-12-14).
function WP.AnyOpen()
  local M = WP.M
  local dialogs, assign, menu = M.dialogPad, M.padAssign, M.gamepadMenu
  if (dialogs and dialogs.Active() ~= nil) or (assign and assign.Active())
      or (menu and menu.open) or WP.Shown(WP.U.G("GameMenuFrame")) then
    return true
  end
  return table.getn(WP.Everything()) > 0
end

-- Whether an open window or popup lies under the point, in cursor pixels
-- (the radial menu's "3 taps", radial.lua).
function WP.Covers(x, y)
  local list = WP.Everything()
  local n
  for n = 1, table.getn(list) do
    local rect = WP.DP.Rect(list[n])
    if rect and math.abs(x - rect.x) <= rect.w / 2
        and math.abs(y - rect.y) <= rect.h / 2 then
      return true
    end
  end
  return false
end

-- Input: an open window and the pad bound (its first press counts).
function WP.Active()
  if not WP.Bar() or WP.Busy() then return false end
  local list = WP.Windows()
  return table.getn(list) > 0
end

-- `node` lies in one of the open windows.
function WP.Owns(node)
  if not node then return false end
  local list = WP.windows
  local n
  for n = 1, table.getn(list) do
    if WP.DP.Under(node, list[n]) then return true end
  end
  return false
end
table.insert(WP.PG.claims, WP.Owns)

-- Elements -------------------------------------------------------------------

function WP.Is(frame, kind)
  return WP.Truthy(WP.Get(frame, "IsObjectType", kind))
end

function WP.HasScript(frame)
  local n
  for n = 1, table.getn(WP.scripts) do
    local ok, script = pcall(frame.GetScript, frame, WP.scripts[n])
    if ok and script then return true end
  end
  return false
end

-- Whether `frame` is something A can press.
function WP.Pressable(frame)
  if frame.uuiPadSkip then return false end
  -- An edit box takes taps without the mouse flag (the bags' Search did).
  if WP.Is(frame, "EditBox") then return true end
  if type(frame.IsMouseEnabled) == "function" then
    local ok, on = pcall(frame.IsMouseEnabled, frame)
    if ok and not WP.Truthy(on) then return false end
  end
  if WP.Is(frame, "Slider") then return true end
  if type(frame.GetScript) ~= "function" then return false end
  return WP.HasScript(frame)
end

-- `rect` is inside `clip` (screen units), with a pixel of slack.
function WP.Inside(rect, clip)
  return rect.x >= clip.x - clip.w / 2 - 1 and rect.x <= clip.x + clip.w / 2 + 1
    and rect.y >= clip.y - clip.h / 2 - 1 and rect.y <= clip.y + clip.h / 2 + 1
end

-- Menus and panels over a window --------------------------------------------

WP.strata = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
  FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- A shown `uuiPadModal` frame the walk met: the highest one wins.
function WP.Found(frame)
  local height = (WP.strata[WP.Get(frame, "GetFrameStrata") or ""] or 0) * 10000
    + (tonumber(WP.Get(frame, "GetFrameLevel")) or 0)
  if not WP.modal or height >= WP.modalHeight then
    WP.modal, WP.modalHeight = frame, height
  end
end

-- After a walk: with one up, only what it holds, and the shortcut buttons
-- marked `uuiPadKeep` (talents.lua: the advisor's X). The focus it covered
-- comes back when it closes.
function WP.Narrow()
  local modal = WP.modal
  if modal then
    local items = WP.items
    local n = 1
    while items[n] do
      local frame = items[n].frame
      if frame.uuiPadKeep or WP.DP.Under(frame, modal) then n = n + 1 else table.remove(items, n) end
    end
    if not WP.covered then WP.covered, WP.behind = true, WP.focus end
  elseif WP.covered then
    if WP.behind then WP.focus = WP.behind end
    WP.covered, WP.behind = nil, nil
  end
end

-- B's part with one up; false without.
function WP.CloseModal()
  local modal = WP.modal
  if not modal then return false end
  local close = modal.uuiPadModal
  if type(close) == "table" then
    WP.Press(close)
  else
    local ok, why = pcall(close)
    if not ok then WP.Debug(why) end
    WP.scanned = 0
  end
  return true
end

-- One of the client's scrollbars: its slider and arrows are never focused.
function WP.IsScrollbar(frame)
  if not WP.Is(frame, "Slider") then return false end
  local name = WP.Get(frame, "GetName")
  return type(name) == "string" and string.find(name, "ScrollBar", 1, true) ~= nil
end

-- Every pressable element under `frame`, into WP.items. `clip`: the rect of
-- the nearest ScrollFrame above it, `limit`: its window's size.
function WP.Walk(frame, depth, clip, limit)
  -- `uuiPadBlock`: covered by its window's own menu or question (auction.lua).
  if WP.count >= WP.budget or frame.uuiPadBlock then return end
  WP.count = WP.count + 1
  if frame.uuiPadModal then WP.Found(frame) end
  if WP.IsScrollbar(frame) or frame.unrealQuestAction == "scroll" then return end
  if WP.Is(frame, "ScrollFrame") then
    clip = WP.DP.Rect(frame) or clip
    if WP.M.desktop then WP.M.scroll.Note(frame) end
  end
  if WP.Pressable(frame) then
    local rect = WP.DP.Rect(frame)
    if rect and rect.w >= WP.minSize and rect.h >= WP.minSize
        and not (rect.w > limit.w * WP.big and rect.h > limit.h * WP.big)
        and (not clip or WP.Inside(rect, clip)) then
      table.insert(WP.items, { frame = frame, rect = rect })
    end
  end
  if depth >= WP.depth then return end
  local ok, kids = pcall(WP.Children, frame)
  if not ok or not kids then return end
  local n
  for n = 1, table.getn(kids) do
    if WP.Shown(kids[n]) then WP.Walk(kids[n], depth + 1, clip, limit) end
  end
end

function WP.Children(frame)
  return { frame:GetChildren() }
end

-- Top to bottom, then left to right (a row is items level within 4 units).
function WP.Before(a, b)
  if math.abs(a.rect.y - b.rect.y) > 4 then return a.rect.y > b.rect.y end
  return a.rect.x < b.rect.x
end

-- Walks the open windows again: WP.items, reading order.
function WP.Scan()
  WP.scanned = GetTime()
  local items = WP.items
  while table.getn(items) > 0 do table.remove(items) end
  WP.count, WP.modal = 0, nil
  if WP.M.desktop then WP.M.scroll.Reset() end
  -- The Quest Log's buttons with a shortcut stay out (questlogpad.lua).
  if WP.M.questPad then WP.M.questPad.Skip() end
  local list = WP.windows
  local n
  for n = 1, table.getn(list) do
    local window = list[n]
    if window == WP.U.G("UnrealQuestMobileJournal") then
      local menu = WP.U.G("UnrealQuestMobileJournalMenu")
      if WP.Shown(menu) then window = menu end
    end
    local limit = WP.DP.Rect(window)
    if limit then WP.Walk(window, 1, nil, limit) end
  end
  WP.Narrow()
  table.sort(items, WP.Before)
  return items
end

function WP.IndexOf(frame)
  if not frame then return nil end
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    if items[n].frame == frame then return n end
  end
  return nil
end

-- Distance outside the overlap of two spans (0 when they overlap).
function WP.Gap(a, aSize, b, bSize)
  return math.max(0, math.abs(a - b) - (aSize + bSize) / 2)
end

-- Index of the nearest item in direction `dir` from items[from], or nil.
-- Along the direction first; sideways distance outside the overlap counts
-- three times, so a row or column is kept when it can be. With `box` (DL /
-- DR only): just the items inside it that lie wholly beside the focus.
function WP.Next(from, dir, column, box, within)
  local items = WP.items
  local c = items[from].rect
  local best, bestScore
  local n
  for n = 1, table.getn(items) do
    if n ~= from and not items[n].frame.uuiPadShortcut
        and (not within or WP.DP.Under(items[n].frame, within)) then
      local r = items[n].rect
      local dx, dy = r.x - c.x, r.y - c.y
      local along, side
      if dir == "DU" and dy > 1 then along = dy
      elseif dir == "DD" and dy < -1 then along = -dy
      elseif dir == "DR" and dx > 1 then along = dx
      elseif dir == "DL" and dx < -1 then along = -dx
      end
      if along then
        if dir == "DU" or dir == "DD" then
          side = WP.Gap(c.x, c.w, r.x, r.w)
        else
          side = WP.Gap(c.y, c.h, r.y, r.h)
        end
        if column and side > 0 and math.abs(r.x - column.x) <= column.w / 2 then
          along = nil
        elseif box and (not WP.Inside(r, box) or along < (c.w + r.w) / 2 - 2) then
          along = nil
        end
      end
      if along then
        -- Anything level with the focus (overlapping across the direction)
        -- comes first: Left from Stack is Sort, not an item below-left.
        local score = along + side * 3
        if side > 0 then score = score + 100000 end
        if not bestScore or score < bestScore then best, bestScore = n, score end
      end
    end
  end
  return best
end

-- A close or cancel button (B presses the topmost).
function WP.IsClose(frame)
  if frame.uuiPadClose or WP.closeActions[frame.uuiAction or ""] then return true end
  local name = WP.Get(frame, "GetName")
  return type(name) == "string" and string.find(name, "Close", 1, true) ~= nil
end

-- The first element: reading order, past the close buttons.
function WP.Start()
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if not WP.IsClose(frame) and not frame.uuiPadShortcut then return frame end
  end
  return items[1] and items[1].frame
end

-- Scrolling ------------------------------------------------------------------

-- The scroller (scroll.lua) whose list holds `rect`, or nil.
function WP.ScrollerAt(rect)
  local SC = WP.M.scroll
  local all = SC and SC.all
  if not all or not rect then return nil end
  local n
  for n = 1, table.getn(all) do
    local s = all[n]
    local ok, over = pcall(s.spec.over, rect.x, rect.y)
    -- Not a list behind the open menu or panel.
    if ok and over and (not WP.modal
        or WP.DP.Under(s.clip or s.spec.clip, WP.modal)) then
      return s
    end
  end
  return nil
end

-- Scrolls `s` by `pixels` screen units (positive: further down the list);
-- false at an end.
function WP.ScrollBy(s, pixels)
  local ok, px = pcall(s.spec.pixels)
  px = ok and tonumber(px) or nil
  if not px or px <= 0 then return false end
  if s.Stop then s:Stop() end
  local moved
  ok, moved = pcall(s.Move, s, s.spec.get() + pixels / px)
  return ok and moved and true or false
end

-- The focused element whole inside its list's clip (spec.clip or s.clip).
function WP.Reveal(frame)
  local rect = WP.DP.Rect(frame)
  local s = WP.ScrollerAt(rect)
  local clip = s and (s.clip or s.spec.clip)
  local box = clip and WP.DP.Rect(clip)
  if not box then return end
  local top, bottom = rect.y + rect.h / 2, rect.y - rect.h / 2
  local clipTop, clipBottom = box.y + box.h / 2, box.y - box.h / 2
  if top > clipTop + 1 then
    WP.ScrollBy(s, -(top - clipTop))
  elseif bottom < clipBottom - 1 then
    WP.ScrollBy(s, clipBottom - bottom)
  end
end

-- Drawing --------------------------------------------------------------------

function WP.Build()
  if WP.glow then return true end
  local bar = WP.M.gamepadBar
  if not bar or not bar.Glyph then return false end
  WP.glow = WP.PG.New(UIParent, "TOOLTIP")
  WP.plain = WP.glow
  -- The glyph rides on the glow's own frame, so it is always drawn over it.
  WP.mark = CreateFrame("Frame", nil, WP.glow.holder)
  WP.mark:Hide()
  WP.glyphTex = WP.mark:CreateTexture(nil, "OVERLAY")
  return true
end

-- The Spellbook's own LB / RB glyphs (spellbookpad.lua).
function WP.BookGlyphs(focus)
  local book = WP.M.spellbook
  if not book or not book.DrawShoulders then return end
  if focus and not WP.modal then book:DrawShoulders(focus) else book:HideShoulders() end
end

function WP.Hide()
  WP.BookGlyphs(nil)
  if WP.pair then WP.pair:Hide() end
  if WP.keys then WP.keys:Hide() end
  if WP.tabs then WP.tabs:Hide() end
  if WP.hint then WP.hint:Hide() end
  if WP.M.questPad then WP.M.questPad.HideGlyphs() end
  if not WP.glow then return end
  WP.mark:Hide()
  WP.glow:Hide()
  WP.drawn = nil
end

-- The glow `frame` takes. One whose drawn border lies outside it says how far,
-- as a share of its width, in `uuiPadRim` (talents.lua): the thicker glow with
-- tight corners (padglow.lua PG.rim), fitted on that border; `pad` UIParent
-- units. With `uuiPadLoud` too: a white frame (PG.NewLoud).
function WP.Fit(frame)
  local glow, pad = WP.plain, 0
  local share = frame.uuiPadRim
  if share then
    if frame.uuiPadLoud then
      WP.loud = WP.loud or WP.PG.NewLoud(UIParent, "TOOLTIP")
      glow = WP.loud
    else
      WP.rim = WP.rim or WP.PG.New(UIParent, "TOOLTIP", WP.PG.rim)
      glow = WP.rim
    end
    local rect = WP.DP.Rect(frame)
    local scale = tonumber(WP.Get(UIParent, "GetEffectiveScale")) or 1
    if rect and scale > 0 then pad = share * rect.w / scale end
  end
  if glow ~= WP.glow then
    WP.glow:Hide()
    WP.glow = glow
    WP.mark:SetParent(glow.holder)
    WP.drawn = nil
  end
  return glow, pad
end

-- The glow and the A glyph over `frame`.
function WP.Draw(frame)
  local glow, pad = WP.Fit(frame)
  local bar = WP.M.gamepadBar
  local size = bar.GlyphSide()
  if WP.drawn ~= frame or WP.size ~= size then
    WP.drawn, WP.size = frame, size
    WP.mark:ClearAllPoints()
    WP.mark:SetAllPoints(WP.PG.Art(frame))
    WP.glyphTex:SetWidth(size)
    WP.glyphTex:SetHeight(size)
    WP.glyphTex:ClearAllPoints()
    WP.glyphTex:SetPoint("CENTER", WP.mark, "TOPRIGHT", -0.15 * size, -0.15 * size)
  end
  if WP.family ~= bar.family then
    WP.family = bar.family
    bar.Glyph(WP.glyphTex, "A")
  end
  glow:Attach(frame, pad)
  WP.mark:SetFrameLevel(WP.glow.holder:GetFrameLevel() + 2)
  -- No A where the focus alone does it (the Spellbook's page chips).
  if frame.uuiPadNoA then WP.mark:Hide() else WP.mark:Show() end
end

-- Shortcut buttons -----------------------------------------------------------

-- A button with `uuiPadShortcut` = { id, point, x, y, size } (UIParent units;
-- no size: the pad bar's glyph side) is pressed by the pad button `id`, shows
-- its glyph and takes no D-pad focus (character.lua: Close and Transmogrify;
-- user request 2026-12-14; talents.lua: Close and Build Advisor; bags.lua
-- bw.PadKeys: the Inventory's and the Bank's tool rows). With two panels up,
-- the one the focus is in has the shortcuts.
function WP.Shortcut(id)
  local items = WP.items
  local _, root = WP.Side()
  local other
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    local key = frame.uuiPadShortcut
    if key and key.id == id then
      if not root or WP.InPanel(frame, root) then return frame end
      other = other or frame
    end
  end
  if WP.Dual() then return nil end
  return other
end

-- Their glyphs; a button that is hidden or under a menu is not in WP.items.
function WP.DrawKeys()
  local holder = WP.keys
  if not holder then
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("TOOLTIP")
    holder:SetAllPoints(UIParent)
    holder:EnableMouse(false)
    holder.marks = {}
    WP.keys = holder
  end
  local bar = WP.M.gamepadBar
  local n
  for n = 1, table.getn(WP.shortcuts) do
    local id = WP.shortcuts[n]
    local button = WP.Shortcut(id)
    local mark = holder.marks[id]
    if button then
      if not mark then
        mark = holder:CreateTexture(nil, "OVERLAY")
        holder.marks[id] = mark
      end
      local key = button.uuiPadShortcut
      local size = key.size or bar.GlyphSide()
      if mark.button ~= button or mark.key ~= key or mark.size ~= size then
        mark.button, mark.key, mark.size = button, key, size
        mark:SetWidth(size)
        mark:SetHeight(size)
        mark:ClearAllPoints()
        mark:SetPoint("CENTER", button, key.point, key.x or 0, key.y or 0)
      end
      if mark.family ~= bar.family then
        mark.family = bar.family
        bar.Glyph(mark, id)
      end
      -- Dimmed with its button (Sort on the Categories tab).
      local off = button.on == false
      if mark.off ~= off then
        mark.off = off
        mark:SetAlpha(off and 0.35 or 1)
      end
      mark:Show()
    elseif mark then
      mark:Hide()
    end
  end
  -- Over the focus glow, under its A glyph, as the tabs' glyphs.
  local level = WP.glow.holder:GetFrameLevel() + 1
  if WP.keyLevel ~= level then
    WP.keyLevel = level
    holder:SetFrameLevel(level)
  end
  holder:Show()
end

-- Yes or no -------------------------------------------------------------------

function WP.Parts(name)
  local parts = WP.parts[name]
  if not parts then
    parts = {}
    local n
    for n = 1, table.getn(WP.popupParts) do parts[n] = name .. WP.popupParts[n] end
    WP.parts[name] = parts
  end
  return parts
end

-- The question up with only a yes and a no: its two buttons, and true when it
-- draws their glyphs itself; else nil.
function WP.Pair()
  if not WP.popup then
    local modal = WP.modal
    if modal and WP.Shown(modal.uuiPadA) and WP.Shown(modal.uuiPadB) then
      return modal.uuiPadA, modal.uuiPadB
    end
    return nil
  end
  if table.getn(WP.windows) ~= 1 then return nil end
  local popup = WP.windows[1]
  local name = WP.Get(popup, "GetName")
  if type(name) ~= "string" then return nil end
  local parts = WP.Parts(name)
  local G = WP.U.G
  local yes, no = G(parts[1]), G(parts[2])
  if popup.uuiPadA then return popup.uuiPadA, no, true end
  if not WP.Shown(yes) or not WP.Shown(no) then return nil end
  local n
  for n = 3, table.getn(parts) do
    if WP.Shown(G(parts[n])) then return nil end
  end
  return yes, no
end

-- The A glyph on `yes`'s corner and the B glyph on `no`'s.
function WP.DrawPair(yes, no)
  local holder = WP.pair
  if not holder then
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("TOOLTIP")
    holder:SetAllPoints(UIParent)
    holder:EnableMouse(false)
    holder.a = holder:CreateTexture(nil, "OVERLAY")
    holder.b = holder:CreateTexture(nil, "OVERLAY")
    WP.pair = holder
  end
  local bar = WP.M.gamepadBar
  local size = bar.GlyphSide()
  if holder.yes ~= yes or holder.no ~= no or holder.size ~= size then
    holder.yes, holder.no, holder.size = yes, no, size
    WP.Corner(holder.a, yes, size)
    WP.Corner(holder.b, no, size)
  end
  if holder.family ~= bar.family then
    holder.family = bar.family
    bar.Glyph(holder.a, "A")
    bar.Glyph(holder.b, "B")
  end
  holder:Show()
end

function WP.Corner(mark, button, size)
  mark:SetWidth(size)
  mark:SetHeight(size)
  mark:ClearAllPoints()
  mark:SetPoint("CENTER", WP.PG.Art(button), "TOPRIGHT", -0.15 * size, -0.15 * size)
end

-- Docked screens -------------------------------------------------------------

-- The window the Inventory is docked beside, the merchant's included; else nil.
function WP.Dual()
  local bw = WP.M.bags
  local docked = bw and bw.docked
  if not docked or not WP.Shown(bw.frame) then return nil end
  local merchant = WP.M.merchant
  if merchant and merchant.frame == docked.owner then return merchant end
  local n
  for n = 1, table.getn(WP.docked) do
    local window = WP.M[WP.docked[n]]
    if window and window.frame == docked.owner then return window end
  end
  return nil
end

-- The Inventory on its own (not docked, no popup over it), else nil.
function WP.Alone()
  local bw = WP.M.bags
  if not bw or bw.docked or WP.popup or not WP.Shown(bw.frame) then return nil end
  return bw
end

-- The panel the focus is in, as the module whose tabs LB / RB step (the
-- Inventory, or the window it is docked beside) and its frame; else nil.
-- The merchant's are merchantpad.lua's.
function WP.Side()
  local window = WP.Dual()
  if window and window == WP.M.merchant then return nil end
  local bw = WP.M.bags
  if not window then
    local alone = WP.Alone()
    if alone and WP.DP.Under(WP.focus, alone.frame) then return alone, alone.frame end
    return nil
  end
  if WP.DP.Under(WP.focus, bw.frame) then return bw, bw.frame end
  if WP.DP.Under(WP.focus, window.frame) then return window, window.frame end
  return nil
end

-- Whether `frame` is in the panel `root`; the Inventory is a child of the
-- window it is docked beside.
function WP.InPanel(frame, root)
  local bags = WP.M.bags.frame
  return WP.DP.Under(frame, root) and (root == bags or not WP.DP.Under(frame, bags))
end

-- The first item of the panel `root`, or nil.
function WP.First(root)
  local n
  for n = 1, table.getn(WP.items) do
    local frame = WP.items[n].frame
    if frame.entry and WP.InPanel(frame, root) then return frame end
  end
  return nil
end

-- The content of the panel `root`: its first item, else the first element of
-- its list (the inbox's rows); nil when it has tabs and buttons only.
function WP.Content(root)
  local first = WP.First(root)
  if first then return first end
  local n
  for n = 1, table.getn(WP.items) do
    local frame = WP.items[n].frame
    if WP.InPanel(frame, root) and not WP.IsClose(frame) then
      local s, _, _, inside = WP.Section(frame)
      if s and inside then return frame end
    end
  end
  return nil
end

-- The Inventory or a docked screen just opened: its focus goes to the content
-- (LB / RB have the tabs), the left panel's before the Inventory's. Its rows
-- may come late, so this is retried until WP.seek passes. The merchant has
-- merchantpad.lua.
function WP.Seek()
  local window = WP.Dual() or WP.Alone()
  if not window or window == WP.M.merchant or WP.Inner() then return end
  if WP.hold then
    WP.seek = nil
    return
  end
  local content = WP.Content(window.frame)
  if content then
    WP.seek = nil
  else
    content = WP.Content(WP.M.bags.frame)
  end
  if content then WP.focus = content end
  if WP.seek and GetTime() > WP.seek then WP.seek = nil end
end

-- LT / RT with the Inventory docked: the window on the left, the Inventory on
-- the right, each on the element it was left on. One way each, so a second
-- report of the same press changes nothing.
function WP.Switch(right)
  local window = WP.Dual()
  if not window then
    WP.SwitchPanel(right)
    return
  end
  if WP.PopupUp() then return end
  local n
  if window == WP.M.merchant then
    local pad = WP.M.merchantPad
    if pad then pad.Switch(right) end
    return
  end
  if WP.Inner() then return end
  local bw = WP.M.bags
  local focus = WP.Focus(true)
  if (WP.DP.Under(focus, bw.frame) and true or false) == right then return end
  local from, root = right and window.frame or bw.frame, right and bw.frame or window.frame
  if focus then WP.kept[from] = focus end
  local to = WP.kept[root]
  if not WP.IndexOf(to) or not WP.InPanel(to, root) then to = WP.Content(root) end
  -- A panel without items (Send Mail, the trade window): its first element.
  n = 1
  while not to and WP.items[n] do
    local frame = WP.items[n].frame
    if WP.InPanel(frame, root) and not WP.IsClose(frame) then to = frame end
    n = n + 1
  end
  if not to then return end
  -- A push of the right stick ends here: its focus is not settled back.
  WP.focus, WP.hold, WP.seek = to, nil, nil
  WP.Reveal(to)
  WP.Sync()
end

function WP.PopupUp()
  local n
  for n = 1, table.getn(WP.popups) do
    if WP.Shown(WP.U.G(WP.popups[n])) then return true end
  end
  return false
end

-- A window with two panels of its own (`left`, `right`: auction.lua), shown.
function WP.Split()
  local window = WP.M.auction
  if window and window.right and window.root and WP.Shown(window.root) then return window end
  return nil
end

-- LT / RT there: the left / right panel. The window says where to land
-- (`PadPanel`): rightwards where the focus was left comes first, leftwards the
-- row of what is shown on the right.
function WP.SwitchPanel(right)
  local focus = WP.Focus(true)
  local window = WP.Paged()
  if not window or not window.PadPanel or WP.modal then return end
  local root, from = window.right, window.left
  if not right then root, from = from, root end
  if WP.DP.Under(focus, root) then return end
  if WP.DP.Under(focus, from) then WP.kept[from] = focus end
  local first, second = WP.kept[root], window:PadPanel(right)
  if not right then first, second = second, first end
  local to = first
  if not (WP.IndexOf(to) and WP.DP.Under(to, root)) then to = second end
  if not (WP.IndexOf(to) and WP.DP.Under(to, root)) then
    to = not right and WP.Content(root) or nil
  end
  local n = 1
  while not to and WP.items[n] do
    local frame = WP.items[n].frame
    if not frame.uuiPadShortcut and WP.DP.Under(frame, root) then to = frame end
    n = n + 1
  end
  if not to then return end
  WP.focus, WP.hold, WP.seek = to, nil, nil
  WP.Reveal(to)
  WP.Sync()
end

-- LT reaches an addon as a held modifier, and not for certain as a button
-- (gamepad.md section 9): polled while two panels are up.
function WP.PollLT()
  local bar = WP.Bar()
  if not bar then return end
  local held = string.find(bar.Modifiers(), "LT", 1, true) ~= nil
  if held and not WP.lt and not WP.Busy() and not bar.Typing() then
    WP.Switch(false)
    local ok, why = pcall(WP.Update)
    if not ok then WP.Debug(why) end
  end
  WP.lt = held
end

-- Where the glyph's centre goes on `panel`'s header, in units from its left:
-- after the longer of the name and the line under it.
function WP.SwitchX(panel)
  local bw = WP.M.bags
  local k = bw.k
  local width = panel.title and bw.TextWidth(panel.title) or 0
  if panel.subtitle then width = math.max(width, bw.TextWidth(panel.subtitle)) end
  local x = WP.titleX + width / k + WP.switchGap
  local room = tonumber(WP.Get(panel.frame, "GetWidth"))
  if room then x = math.min(x, room / k - WP.switchKeep) end
  return x
end

-- The LT and RT glyphs in the two headers, after the panel names, or on the top
-- edge of the Auction House's two panels while the right one has something to
-- go to; none under a menu, a panel or a question (`show` false hides them).
function WP.DrawSwitch(show)
  local window = show and WP.Dual()
  local split = show and not window and WP.Split()
  local bar = WP.M.gamepadBar
  if (window or split) and (WP.PopupUp() or bar.Typing() or WP.Overlaid()) then
    window, split = nil, nil
  end
  if window and WP.Inner() then window = nil end
  if window and window == WP.M.merchant then
    local pad = WP.M.merchantPad
    if pad and pad.Covered() then window = nil end
  end
  if split and (WP.modal or not WP.Shown(split:PadPanel(true))) then split = nil end
  local holder = WP.switch
  if not window and not split then
    if holder then holder:Hide() end
    return
  end
  if not holder then
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("TOOLTIP")
    holder:SetAllPoints(UIParent)
    holder:EnableMouse(false)
    holder.lt = holder:CreateTexture(nil, "OVERLAY")
    holder.rt = holder:CreateTexture(nil, "OVERLAY")
    WP.switch = holder
  end
  if holder.family ~= bar.family then
    holder.family = bar.family
    bar.Glyph(holder.lt, "LT")
    bar.Glyph(holder.rt, "RT")
  end
  if split then
    local size = bar.GlyphSide()
    if holder.window ~= split or holder.k ~= size then
      holder.window, holder.k = split, size
      local n
      for n = 1, 2 do
        local glyph = n == 1 and holder.lt or holder.rt
        glyph.x = nil
        glyph:SetWidth(size)
        glyph:SetHeight(size)
        glyph:ClearAllPoints()
        glyph:SetPoint("CENTER", n == 1 and split.left or split.right, "TOP", 0, 0)
      end
    end
    holder:Show()
    return
  end
  local bw = WP.M.bags
  local k = bw.k
  local fresh = holder.window ~= window or holder.k ~= k
  holder.window, holder.k = window, k
  local n
  for n = 1, 2 do
    local glyph = n == 1 and holder.lt or holder.rt
    local panel = n == 1 and window or bw
    -- The names change: the merchant's, the trade partner's, a saved bank's.
    local x = WP.SwitchX(panel)
    if fresh or glyph.x ~= x then
      glyph.x = x
      glyph:SetWidth(WP.switchGlyph * k)
      glyph:SetHeight(WP.switchGlyph * k)
      glyph:ClearAllPoints()
      glyph:SetPoint("CENTER", panel.frame, "TOPLEFT", x * k, -WP.switchTop * k)
    end
  end
  holder:Show()
end

-- An item's panel or the "..." menu lies over the tabs: they are not stepped.
function WP.Inner()
  local bw = WP.M.bags
  return WP.modal ~= nil or (bw.menu and bw.menu.open)
    or (bw.detail and bw.detail.panel and WP.Shown(bw.detail.panel)) or false
end

-- The first and last shown tab of `owner` (bw.BuildTab), and the positions in
-- owner.tabs of the one in force.
function WP.TabEnds(owner)
  local tabs = owner and owner.tabs
  local first, last, at
  local n
  for n = 1, table.getn(tabs or WP.none) do
    local tab = tabs[n]
    if WP.Shown(tab) then
      first, last = first or n, n
      if tab.view == owner.view then at = n end
    end
  end
  return first, last, at
end

-- The tab before / after the one in force, round, and the focus on the first
-- item of its panel `root` (else on the tab).
function WP.TabStep(owner, root, step)
  local first, last, at = WP.TabEnds(owner)
  if not first then return end
  at = (at or (step > 0 and first - 1 or last + 1)) + step
  if at < first then at = last elseif at > last then at = first end
  local tab = owner.tabs[at]
  WP.Press(tab)
  WP.Scan()
  WP.focus = WP.Content(root) or tab
end

-- A fullscreen window that steps its own tabs (`tabs`, each with a `view`, the
-- one in force in `view`, its scale `s`: auction.lua), while the focus is in it.
function WP.Paged()
  local window = WP.M.auction
  if window and window.root and WP.Shown(window.root) and WP.DP.Under(WP.focus, window.root) then
    return window
  end
  return nil
end

-- LB / RB on the end tabs of the panel the pad is in; none over its item panel
-- or menu, or on a panel without tabs. Over everything (a strata of its own),
-- so no layer of the docked Inventory covers them.
function WP.DrawTabs()
  local side = WP.Side()
  local covered, k, inset
  if side then
    covered, k = WP.Inner(), WP.M.bags.k
    inset = side == WP.M.bags and WP.bagInset or WP.tabInset
  else
    side = WP.Paged()
    covered, k, inset = WP.modal ~= nil, side and side.s or 1, 0
  end
  local first, last
  if side and not covered then first, last = WP.TabEnds(side) end
  if not first then
    if WP.tabs then WP.tabs:Hide() end
    return
  end
  local bar = WP.M.gamepadBar
  if not WP.tabs then
    WP.tabs = CreateFrame("Frame", nil, UIParent)
    WP.tabs:SetFrameStrata("TOOLTIP")
    WP.tabs:SetAllPoints(UIParent)
    WP.tabs:EnableMouse(false)
    WP.lb = WP.tabs:CreateTexture(nil, "OVERLAY")
    WP.rb = WP.tabs:CreateTexture(nil, "OVERLAY")
  end
  local left, right = side.tabs[first], side.tabs[last]
  if WP.left ~= left or WP.right ~= right or WP.tabK ~= k then
    WP.left, WP.right, WP.tabK = left, right, k
    local size = bar.GlyphSide()
    WP.lb:SetWidth(size)
    WP.lb:SetHeight(size)
    WP.lb:ClearAllPoints()
    WP.lb:SetPoint("CENTER", left, "LEFT", inset * k, 0)
    WP.rb:SetWidth(size)
    WP.rb:SetHeight(size)
    WP.rb:ClearAllPoints()
    WP.rb:SetPoint("CENTER", right, "RIGHT", -inset * k, 0)
  end
  if WP.tabFamily ~= bar.family then
    WP.tabFamily = bar.family
    bar.Glyph(WP.lb, "LB")
    bar.Glyph(WP.rb, "RB")
  end
  -- Over the focus glow, under its A glyph (WP.Draw: the glow's level + 2).
  local level = WP.glow.holder:GetFrameLevel() + 1
  if WP.tabLevel ~= level then
    WP.tabLevel = level
    WP.tabs:SetFrameLevel(level)
  end
  WP.tabs:Show()
end

-- Y: on the button it stands for when that is on screen ("Add to action bar",
-- the Spellbook's Assign), else in a small tag under the focused item slot.
-- None on an element without a shortcut (padassign.lua PA.Subject).
function WP.DrawHint(frame)
  local assign, bags = WP.M.padAssign, WP.M.bags
  local now = GetTime()
  if WP.hintFor ~= frame or now >= (WP.hintAt or 0) then
    WP.hintFor, WP.hintAt = frame, now + WP.rescan
    WP.hintOn = assign and bags and assign.Subject(frame) ~= nil or false
    -- Its scale and fonts are the bags'.
    if WP.hintOn and not bags.built then
      pcall(bags.Build)
      WP.hintOn = bags.built and true or false
    end
  end
  if not WP.hintOn then
    if WP.hint then WP.hint:Hide() end
    return
  end
  local bar, k = WP.M.gamepadBar, bags.k
  local hint = WP.hint
  if not hint then
    hint = CreateFrame("Frame", nil, UIParent)
    hint:SetFrameStrata("TOOLTIP")
    hint:SetFrameLevel(40)
    hint:EnableMouse(false)
    hint.bed = hint:CreateTexture(nil, "BACKGROUND")
    hint.bed:SetTexture("Interface\\Buttons\\WHITE8X8")
    hint.bed:SetVertexColor(0, 0, 0, 0.85)
    hint.bed:SetAllPoints(hint)
    hint.glyph = hint:CreateTexture(nil, "OVERLAY")
    hint.text = bags.Text(hint, 19, bags.light)
    hint.text:SetText(WP.M.L("PAD_ASSIGN_HINT"))
    hint.text:SetPoint("LEFT", hint.glyph, "RIGHT", 4 * k, 0)
    WP.hint = hint
  end
  local button = assign.Button()
  local on = button or WP.PG.Art(frame)
  if hint.on ~= on then
    hint.on = on
    hint:ClearAllPoints()
    hint.glyph:ClearAllPoints()
    local size = bar.GlyphSide()
    hint.glyph:SetWidth(size)
    hint.glyph:SetHeight(size)
    hint:SetHeight(size)
    if button then
      hint.bed:Hide()
      hint.text:Hide()
      hint:SetWidth(size)
      hint:SetPoint("CENTER", button, "LEFT", WP.tabInset * k, 0)
    else
      hint.bed:Show()
      hint.text:Show()
      hint:SetWidth(size + bags.TextWidth(hint.text) + 14 * k)
      hint:SetPoint("TOP", on, "BOTTOM", 0, -2 * k)
    end
    hint.glyph:SetPoint("LEFT", hint, "LEFT", 0, 0)
  end
  if hint.family ~= bar.family then
    hint.family = bar.family
    bar.Glyph(hint.glyph, "Y")
  end
  hint:Show()
end

-- Focus ----------------------------------------------------------------------

-- The client's cursor node when it is one of our elements, else nil.
function WP.Node()
  local node = WP.PG.node
  if not node or not WP.Shown(node) then return nil end
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if WP.DP.Under(node, frame) and not frame.uuiPadShortcut then return frame end
  end
  return nil
end

-- The focused element, kept while it is still pressable and in view.
function WP.Focus(fresh)
  local focus = WP.focus
  if fresh or not focus or not WP.Shown(focus)
      or GetTime() - WP.scanned > WP.rescan then
    WP.Scan()
  end
  -- The Quest Log's list and page (questlogpad.lua).
  local quests = WP.M.questPad
  if quests then WP.focus = quests.Focus(WP.focus) end
  if not WP.IndexOf(WP.focus) and not (quests and quests.Holds(WP.focus)) then
    -- Not onto a close button the client's cursor picked for itself (the bags'
    -- item panel by the first slot, MuMu 2026-12-14).
    local node = WP.Node()
    if node and WP.IsClose(node) then node = nil end
    WP.focus = node or WP.Start()
  end
  -- The right stick scrolled the list: the focus stays where it was on screen.
  if WP.hold then
    WP.Scan()
    WP.focus = WP.Settle(WP.items, WP.focus)
  end
  WP.focus = WP.Fixed() or WP.focus
  return WP.focus
end

-- The yes button of a yes or no question (WP.Pair), which keeps the focus.
function WP.Fixed()
  local yes = WP.Pair()
  return yes
end

-- The client's cursor back on WP.pin: its A presses the node it is on, and the
-- stick and D-pad move it. Every frame, so a press finds it there.
function WP.Pin()
  WP.PinTo(WP.pin)
end

function WP.PinTo(button)
  if not button or not WP.Shown(button) or not WP.CursorOn() then return end
  local get = WP.U.G("GetGamepadCursorFrame")
  if type(get) ~= "function" then return end
  local ok, node = pcall(get)
  if ok and node ~= button then WP.Point(button) end
end

-- On a popup, a move of the client's cursor that was not ours (the left
-- stick) moves the focus. `seen`: the node it was on last time. The D-pad
-- moves that cursor too, round the ends (MuMu 2026-12-14: Right on Cancel went
-- to Fly), so for `padGrace` after a press its moves are not followed.
function WP.Follow()
  local quests = WP.M.questPad
  if not WP.popup and not (quests and quests.Active()) then
    WP.seen = nil
    return
  end
  local node = WP.CursorOn() and WP.Node() or nil
  local now = GetTime()
  if node and WP.seen and node ~= WP.seen and node ~= WP.focus
      and now - (WP.padAt or 0) >= WP.padGrace then
    WP.before, WP.followedAt = WP.focus, now
    WP.focus = node
  end
  WP.seen = node
end

-- The client's pad cursor is up (it walks some of these windows itself).
function WP.CursorOn()
  local fn = WP.U.G("IsGamepadCursorActive")
  if type(fn) ~= "function" then return false end
  local ok, on = pcall(fn)
  return ok and WP.Truthy(on)
end

-- The client's cursor onto our focus: GetGamepadCursorFrame returns the
-- button the cursor is on, and its walk is erratic in our windows (bags,
-- MuMu 2026-12-11: D-pad Down from a tab to Search, Up from Search to the
-- fourth row). Our move leads, the client's cursor follows, and its A
-- presses what the glow shows. Our frames without a name of their own go by
-- the client's generated one (GetName "GeneratedLuaUIObject_n").
function WP.Sync()
  local focus = WP.focus
  if not focus or not WP.CursorOn() then return end
  if WP.Node() ~= focus then WP.Point(focus) end
end

function WP.Point(frame)
  local set = WP.U.G("SetGamepadCursorFrame")
  local name = WP.Get(frame, "GetName")
  if type(set) ~= "function" or type(name) ~= "string" then return end
  pcall(set, name)
end

-- Right stick ----------------------------------------------------------------

-- The frame the pad is on in whichever window has it, and the NPC dialogue
-- when it is one.
function WP.Target()
  local merchant = WP.M.merchantPad
  if merchant and merchant.Active() and not merchant.Yield() then return merchant.frame end
  local dialogs = WP.M.dialogPad
  local dialog = dialogs and dialogs.Active()
  if dialog then return dialog.padFrame, dialog end
  if WP.was and not WP.Busy() then return WP.focus end
  return nil
end

-- The scroller whose section `frame` is in: a row of its list first, then a
-- frame over its view, then anything else in its column (the tabs above a list,
-- the buttons under a page). Also the view and whether `frame` is inside it.
function WP.Section(frame)
  local SC = WP.M.scroll
  local rect = WP.DP.Rect(frame)
  WP.root = WP.DP.Rect(UIParent)
  if not SC or not SC.all or not rect or not WP.root then return nil end
  local modal = WP.was and WP.modal
  local best, bestScore, bestArea, bestBox
  local n
  for n = 1, table.getn(SC.all) do
    local s = SC.all[n]
    local area = s.padArea or s.clip or (s.spec and s.spec.clip)
    if area and WP.Shown(area) and not WP.Parked(area)
        and (not modal or WP.DP.Under(area, modal)) then
      local box = WP.DP.Rect(area)
      local score
      if box then
        if WP.DP.Under(frame, area) then
          score = 0
        elseif WP.Inside(rect, box) then
          score = 1
        elseif math.abs(rect.x - box.x) <= box.w / 2 then
          score = 2 + math.abs(rect.y - box.y) / WP.root.h
        end
      end
      if score and (not bestScore or score < bestScore) then
        best, bestScore, bestArea, bestBox = s, score, area, box
      end
    end
  end
  return best, bestArea, bestBox, bestScore ~= nil and bestScore < 2
end

-- The start of a push: what it scrolls, kept until the stick rests.
function WP.Grab(now)
  local frame, dialog = WP.Target()
  if not frame then return nil end
  if WP.missed == frame and now - WP.missedAt < WP.stickGap then return nil end
  local s, area, box, inside = WP.Section(frame)
  -- A dialogue is one page and its buttons: all of it is the section.
  if not s and dialog and dialog.scroller then
    s, area = dialog.scroller, dialog.scroll
    box, inside = WP.DP.Rect(area), false
  end
  local rect = WP.DP.Rect(frame)
  if not s or not box or not rect then
    WP.missed, WP.missedAt = frame, now
    return nil
  end
  return { scroller = s, area = area, box = box, inside = inside,
    x = rect.x, y = rect.y, at = now - 1 / 60 }
end

-- y is down (a push down gives y > 0). True when the stick is this section's,
-- so the client's own handler does not run.
function WP.Stick(x, y)
  y = tonumber(y)
  if not y or not WP.Bar() then return false end
  local quests = WP.M.questPad
  if quests and quests.Stick(y) then return true end
  local now = GetTime()
  local hold = WP.hold
  if not hold or now - hold.at > WP.stickGap then
    hold = WP.Grab(now)
    WP.hold = hold
    if not hold then return false end
  end
  local dt = math.min(now - hold.at, 0.05)
  hold.at = now
  local push = (math.abs(y) - WP.stickDead) / (WP.stickFull - WP.stickDead)
  if push <= 0 or dt <= 0 then return true end
  local pixels = math.min(push, 1) * WP.stickSpeed * WP.root.h * dt
  if WP.ScrollBy(hold.scroller, y > 0 and pixels or -pixels) then hold.moved = true end
  return true
end

-- The focus after a push: from a row that scrolled, the item of `items` now
-- nearest where the focus was. A button outside the list keeps it.
function WP.Settle(items, focus)
  local hold = WP.hold
  if not hold then return focus end
  if GetTime() - hold.at > WP.stickGap then WP.hold = nil end
  if not hold.moved or not hold.inside then return focus end
  local best, bestScore
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    local rect = WP.DP.Rect(frame)
    if rect and WP.Shown(frame) and WP.Inside(rect, hold.box) then
      local score = math.abs(rect.x - hold.x) + math.abs(rect.y - hold.y)
      if not WP.DP.Under(frame, hold.area) then score = score + 100000 end
      if not bestScore or score < bestScore then best, bestScore = frame, score end
    end
  end
  if not best or best == focus then return focus end
  if WP.CursorOn() then WP.Point(best) end
  return best
end

-- The client hands the right stick to this global while its cursor runs
-- (radial.lua wraps it too, for the wheel).
function WP.HookStick()
  local old = WP.U.G("GamepadCursor_OnStick")
  if WP.stickHooked or type(old) ~= "function" then return end
  WP.stickHooked = true
  WP.U.SetG("GamepadCursor_OnStick", function(...)
    local ok, taken = pcall(WP.Stick, ...)
    if ok and taken then return end
    if not ok then WP.Debug(taken) end
    return old(...)
  end)
end

-- The client runs its cursor, and so hands over the right stick, only over the
-- windows it lists ("Name;Name;"): a window of ours with a scroll area joins
-- the list (the settings window had none, MuMu 2026-12-13).
function WP.ListScrolling(on)
  local names = WP.scrolling
  while table.getn(names) > 0 do table.remove(names) end
  local SC = WP.M.scroll
  if not on or not SC or not SC.all then return end
  local n, i
  -- UnrealQuest's journal scrolls without scroll.lua (questlogpad.lua).
  local quests = WP.M.questPad
  local journal = quests and quests.Journal()
  local root = journal and WP.Get(journal.root, "GetName")
  if type(root) == "string" and journal.listEntries then table.insert(names, root) end
  for n = 1, table.getn(WP.windows) do
    local window = WP.windows[n]
    local name = WP.Get(window, "GetName")
    for i = 1, table.getn(SC.all) do
      local s = SC.all[i]
      local area = s.padArea or s.clip or (s.spec and s.spec.clip)
      if type(name) == "string" and area and WP.Shown(area) and WP.DP.Under(area, window) then
        table.insert(names, name)
        break
      end
    end
  end
end

function WP.AddNames(names, ...)
  local n
  for n = 1, table.getn(WP.scrolling) do
    local name = WP.scrolling[n] .. ";"
    names = names or ""
    if not string.find(";" .. names, ";" .. name, 1, true) then names = names .. name end
  end
  return names, ...
end

function WP.HookWindows()
  local original = WP.U.G("GamepadCursor_GetWindows")
  if WP.windowsHooked or type(original) ~= "function" then return end
  WP.windowsHooked = true
  WP.U.SetG("GamepadCursor_GetWindows", function(...)
    return WP.AddNames(original(...))
  end)
end

-- Every 0.1 s: bindings follow the windows, the glow follows the focus.
function WP.Update()
  WP.pin = nil
  -- Under the shortcut screen the window keeps its focus.
  local assign = WP.M.padAssign
  if assign and assign.Active() then
    WP.Hide()
    return
  end
  local active = WP.Active()
  if active ~= (WP.was or false) then
    WP.was = active
    WP.focus, WP.tab = nil, nil
    WP.covered, WP.behind = nil, nil
    local bar = WP.Bar()
    if bar then bar.Turn(true) end
  end
  -- The docked screen or the Inventory on its own, newly up.
  local paired = active and (WP.Dual() or WP.Alone()) or nil
  if paired ~= WP.paired then
    WP.paired = paired
    WP.seek = paired and GetTime() + WP.seekFor or nil
  end
  if not active then
    WP.asked = nil
    WP.ListScrolling(false)
    WP.Hide()
    -- The client's cursor has the Macro window: only the Y hint is ours.
    local pad = WP.Bar()
    local node = assign and pad and pad.active and assign.MacroNode()
    if node then
      assign.Return()
      WP.DrawHint(node)
    end
    return
  end
  local bar = WP.Bar()
  WP.ListScrolling(bar.active)
  if not bar.active or not WP.Build() then
    WP.Hide()
    return
  end
  -- Typing on the client's keyboard: the focus stays on its field, and the
  -- glyphs go (A, LB and RB are the keyboard's).
  if bar.Typing() then
    if WP.mark then WP.mark:Hide() end
    if WP.tabs then WP.tabs:Hide() end
    if WP.hint then WP.hint:Hide() end
    if WP.keys then WP.keys:Hide() end
    WP.BookGlyphs(nil)
    if WP.M.questPad then WP.M.questPad.HideGlyphs() end
    return
  end
  -- On the client's cursor node too: our claim (WP.Owns) keeps padglow.lua's
  -- own glow off it, so this is the only one.
  local frame = WP.Focus()
  local yes, no, own = WP.Pair()
  if frame and yes then
    WP.Hide()
    WP.seen = nil
    if WP.asked ~= yes then WP.asked, WP.askedAt = yes, GetTime() end
    if not own then WP.DrawPair(yes, no) end
    WP.pin = yes
    WP.Pin()
    return
  end
  WP.asked = nil
  if frame then
    WP.Follow()
    frame = WP.focus
  end
  if frame and WP.seek then
    WP.Seek()
    frame = WP.focus
  end
  if not frame then
    WP.Hide()
    return
  end
  WP.Sync()
  WP.Draw(frame)
  WP.DrawTabs()
  WP.DrawKeys()
  WP.BookGlyphs(frame)
  WP.DrawHint(frame)
  if WP.M.questPad then WP.M.questPad.Draw() end
end

-- Input ----------------------------------------------------------------------

-- `script` of `frame` run as a click: `this` and arg1 as the client sets them.
function WP.Run(frame, script, button)
  button = button or "LeftButton"
  local ok, fn = pcall(frame.GetScript, frame, script)
  if not ok or not fn then return false end
  local previous, previousArg = this, arg1
  this, arg1 = frame, button
  local done, why = pcall(fn, frame, button)
  this, arg1 = previous, previousArg
  if not done then WP.Debug(why) end
  return true
end

-- The client's on-screen keyboard is FULLSCREEN_DIALOG level 1, the layer of
-- our fullscreen windows, and was drawn behind them: under the trainer only
-- its button hints showed (MuMu 2026-12-13). It goes above every window, once,
-- at load and not only with a window up: the merchant, the radial wheel and the
-- chat open text inputs too, and raised while the opening A was still down it
-- typed a letter.
function WP.RaiseKeyboard()
  local keyboard = WP.U.G("GamepadKeyboardFrame")
  if keyboard then
    WP.raised = pcall(keyboard.SetFrameStrata, keyboard, "TOOLTIP")
    -- Over a raised question too (popups.lua), whose edit box it types into.
    local popups = WP.M.popups
    if popups then
      local ok, probe = pcall(keyboard.GetChildren, keyboard)
      pcall(WP.M.bags.SetLevel, popups.LEVEL + 100, keyboard, ok and probe or nil)
    end
  end
end

-- A text input picked with the pad: the focus, and the keyboard. The client
-- opens it itself for a newly focused box, not for one it was closed on (B) and
-- that kept the focus. Not with the on-screen keyboard setting off.
function WP.Type(box)
  pcall(box.SetFocus, box)
  local show = WP.U.G("GamepadKeyboard_Show")
  local cvar = WP.U.G("GetCVar")
  if type(show) == "function" and not WP.Shown(WP.U.G("GamepadKeyboardFrame")) then
    local ok, value = pcall(cvar, "gamepadOnScreenKeyboard")
    if not ok or value ~= "0" then pcall(show, box) end
  end
end

-- A: what a tap on the element does.
function WP.Press(frame)
  if not frame then return end
  WP.M.padPress = true
  if WP.Is(frame, "EditBox") then
    WP.Type(frame)
  elseif WP.Is(frame, "Slider") then
    -- Nothing to press: left / right move it.
  elseif WP.Is(frame, "Button") and type(frame.Click) == "function"
      and WP.Get(frame, "GetScript", "OnClick") then
    -- A disabled button does nothing, as under a finger.
    local enabled = WP.Get(frame, "IsEnabled")
    if enabled == nil or WP.Truthy(enabled) then
      local previous = this
      this = frame
      local ok, why = pcall(frame.Click, frame)
      this = previous
      if not ok then WP.Debug(why) end
    end
  elseif not WP.Run(frame, "OnClick") then
    -- Frames that read taps from the mouse scripts (a press, then a release).
    WP.Run(frame, "OnMouseDown")
    WP.Run(frame, "OnMouseUp")
  end
  WP.M.padPress = nil
  WP.scanned = 0
end

-- Left / right on a slider: one step (or a twentieth of its range).
function WP.Slide(frame, dir)
  local value = tonumber(WP.Get(frame, "GetValue"))
  local low, high = WP.Get(frame, "GetMinMaxValues")
  low, high = tonumber(low), tonumber(high)
  if not value or not low or not high then return end
  local step = tonumber(WP.Get(frame, "GetValueStep")) or 0
  if step <= 0 then step = (high - low) / 20 end
  value = value + (dir == "DR" and step or -step)
  pcall(frame.SetValue, frame, math.max(low, math.min(high, value)))
end

function WP.Move(dir)
  if WP.Fixed() then return end
  local focus = WP.Focus(true)
  local from = WP.IndexOf(focus)
  if not from then return end
  if WP.Is(focus, "Slider") and (dir == "DL" or dir == "DR") then
    WP.Slide(focus, dir)
    return
  end
  -- `uuiPadUp`: where Up goes from here (character.lua's top slots).
  if dir == "DU" and focus.uuiPadUp and WP.IndexOf(focus.uuiPadUp) then
    WP.focus = focus.uuiPadUp
    return
  end
  -- A step the window knows better than the nearest element (auction.lua).
  local paged = WP.Paged()
  local jump = paged and paged.PadStep and paged:PadStep(focus, dir)
  if jump and WP.IndexOf(jump) then
    WP.focus = jump
    WP.Reveal(jump)
    return
  end
  -- Out of a list's side: what lies beside it, not a button above or below it.
  local column, to
  if dir == "DL" or dir == "DR" then
    local _, _, box, inside = WP.Section(focus)
    if inside then
      column = box
      -- With two panels, a shorter category next door comes before the other
      -- panel (user 2026-12-13: Left from Quest Items went to the Bank).
      if WP.Dual() then to = WP.Next(from, dir, nil, box) end
    end
  end
  to = to or WP.Next(from, dir, column)
  if not to and column then to = WP.Next(from, dir) end
  -- In a list that scrolls: its next rows come before what lies past it.
  if dir == "DU" or dir == "DD" then
    local rect = WP.items[from].rect
    local s = WP.ScrollerAt(rect)
    if s and (not to or WP.ScrollerAt(WP.items[to].rect) ~= s) then
      local step = math.max(rect.h, 8)
      if WP.ScrollBy(s, dir == "DD" and step or -step) then
        WP.Scan()
        from = WP.IndexOf(focus)
        to = from and WP.Next(from, dir) or nil
      end
    end
  end
  if to and WP.items[to] then
    WP.focus = WP.items[to].frame
    WP.Reveal(WP.focus)
  end
end

-- B while an item is being moved (its panel's Move) puts it back; the bags
-- stay open.
function WP.CancelMove()
  local bw = WP.M.bags
  if not bw or not bw.moving or not WP.Shown(bw.frame) then return false end
  bw.EndMove()
  bw.Refresh()
  return true
end

-- B: the topmost close or cancel button, else the topmost window hides.
function WP.Back(modal)
  if modal then
    local n
    for n = 1, table.getn(WP.popups) do
      local cancel = WP.U.G(WP.popups[n] .. "Button2")
      if WP.Shown(WP.U.G(WP.popups[n])) and WP.Shown(cancel) then
        WP.Press(cancel)
        return
      end
    end
  end
  WP.Scan()
  if WP.CloseModal() then return end
  if WP.CancelMove() then return end
  local best, bestLevel
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if WP.IsClose(frame) then
      local level = tonumber(WP.Get(frame, "GetFrameLevel")) or 0
      if not bestLevel or level > bestLevel then best, bestLevel = frame, level end
    end
  end
  if best then
    WP.Press(best)
    return
  end
  local top, topLevel
  for n = 1, table.getn(WP.windows) do
    local level = tonumber(WP.Get(WP.windows[n], "GetFrameLevel")) or 0
    if not topLevel or level >= topLevel then top, topLevel = WP.windows[n], level end
  end
  if not top then return end
  local hide = WP.U.G("HideUIPanel")
  if type(hide) == "function" then pcall(hide, top) end
  if WP.Shown(top) then pcall(top.Hide, top) end
end

-- Whether `frame` lies in one of our fullscreen windows (windowNames): those
-- are no windows of the client's, so its Escape leaves them open (spellbook,
-- MuMu 2026-12-13; social, user 2026-12-14).
function WP.InJournal(frame)
  local names = WP.M.windowNames
  if not names then return false end
  local list = WP.windows
  local n
  for n = 1, table.getn(list) do
    local name = WP.Get(list[n], "GetName")
    if name and names[name] and WP.DP.Under(frame, list[n]) then return true end
  end
  return false
end

-- Escape (the client's pad B on its cursor, or a key) with a panel open
-- inside a window, such as the bags' item panel: that panel's close button,
-- not the whole window (MuMu 2026-12-11: B closed the bags under it). In one
-- of our own windows also its only close button. True when it pressed one.
function WP.InnerClose()
  if WP.closing == GetTime() then return true end
  -- The same B, seen as Escape once the cursor is empty: the bags stay.
  if WP.cancelled and GetTime() - WP.cancelled < 0.2 then return true end
  -- Over the window, the shortcut screen goes first (padassign.lua).
  local assign = WP.M.padAssign
  if assign and assign.Escape() then
    WP.closing = GetTime()
    return true
  end
  local quests = WP.M.questPad
  if quests and quests.Escape() then
    WP.closing = GetTime()
    return true
  end
  local merchant = WP.M.merchantPad
  if merchant and merchant.BagEscape() then
    WP.closing = GetTime()
    return true
  end
  WP.Windows()
  if table.getn(WP.windows) == 0 then return false end
  WP.Scan()
  if WP.modal then
    WP.closing = GetTime()
    return WP.CloseModal()
  end
  if WP.CancelMove() then
    WP.closing = GetTime()
    return true
  end
  local best, bestLevel, count
  count = 0
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if WP.IsClose(frame) then
      count = count + 1
      local level = tonumber(WP.Get(frame, "GetFrameLevel")) or 0
      if not bestLevel or level > bestLevel then best, bestLevel = frame, level end
    end
  end
  if count == 0 or (count == 1 and not WP.InJournal(best)) then return false end
  WP.closing = GetTime()
  WP.Press(best)
  WP.focus = nil
  return true
end

-- The client's Escape chain (CloseAllWindows, CloseSpecialWindows) asks
-- WP.InnerClose first. Arguments passed through (vararg FrameXML).
function WP.HookEscape()
  if WP.escapeHooked then return end
  WP.escapeHooked = true
  local names = { "CloseAllWindows", "CloseSpecialWindows" }
  local n
  for n = 1, 2 do
    local name = names[n]
    local original = WP.U.G(name)
    if type(original) == "function" then
      WP.U.SetG(name, function(...)
        local ok, done = pcall(WP.InnerClose)
        if ok and done then return 1 end
        return original(...)
      end)
    end
  end
end
WP.HookEscape()

-- LB / RB: the tab before / after the selected one, in the focus's window.
function WP.Tab(step)
  WP.Scan()
  local tabs, selected = {}, nil
  local items = WP.items
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if frame.uuiAction == "tab" then
      table.insert(tabs, frame)
      if frame.slices and frame.slices.family == "Tab_Selected" then selected = table.getn(tabs) end
    end
  end
  if WP.M.PadTabs then tabs, selected = WP.M.PadTabs(items, WP.focus) end
  local count = table.getn(tabs)
  if count == 0 then return end
  local at = selected or WP.tab or 1
  at = at + step
  if at < 1 then at = count elseif at > count then at = 1 end
  WP.tab = at
  WP.Press(tabs[at])
  WP.focus = tabs[at]
end

-- LB / RB: the tabs of the docked screen's panel in use, else the window's.
function WP.Shoulder(step)
  local focus = WP.Focus(true)
  -- The Spellbook's shortcut pages (spellbookpad.lua).
  local book = WP.M.spellbook
  if not WP.modal and book and book.PadShoulder and book:PadShoulder(focus, step) then return end
  local side, root = WP.Side()
  if side then
    if not WP.Inner() then WP.TabStep(side, root, step) end
    return
  end
  side = WP.Paged()
  if not side then
    WP.Tab(step)
  elseif not WP.modal then
    WP.TabStep(side, side.root, step)
  end
end

-- Called by gamepadbar.lua for each button while a window is open.
function WP.Handle(id, down)
  if id == "START" or (id == "BACK" and WP.M.desktop) then return false end
  if not WP.Active() then return false end
  local quests = WP.M.questPad
  if not down then
    if quests then quests.Release(id) end
    return true
  end
  -- The player leads now: a late row no longer takes the focus.
  WP.seek = nil
  local _, modal = WP.Windows()
  -- A press ends a push of the right stick: its focus is settled first.
  if WP.hold then
    WP.Focus(true)
    WP.hold = nil
  end
  local dpad = id == "DU" or id == "DD" or id == "DL" or id == "DR"
  -- Ahead of the client's cursor: its B only empties the cursor and would leave
  -- the move pending (MuMu 2026-12-14).
  if id == "B" and WP.CancelMove() then
    WP.cancelled = GetTime()
    return true
  end
  if id == "A" or id == "B" then
    WP.Focus(true)
    local node = WP.CursorOn() and WP.Node()
    if node then
      -- The client's cursor is on one of our elements (WP.Sync put it on the
      -- focus): its A presses it, its B is Escape. Ours too pressed twice:
      -- B closed the bags and then opened the Game Menu (MuMu 2026-12-11).
      WP.focus = node
      if quests then quests.ClientPress(id, node) end
      return false
    end
  end
  local merchant = WP.M.merchantPad
  local yes, no = WP.Pair()
  if yes then
    -- Only a yes and a no: the other buttons do nothing.
    if id == "A" then
      if WP.asked == yes and GetTime() - WP.askedAt >= WP.askGrace then WP.Press(yes) end
    elseif id == "B" then
      WP.Press(no)
    end
  elseif not modal and ((quests and quests.Handle(id)) or (merchant and merchant.BagHandle(id))) then
  elseif id == "LT" or id == "RT" then
    WP.Switch(id == "RT")
  elseif id == "B" then
    WP.Back(modal)
  elseif id == "A" then
    WP.Press(WP.Focus())
  elseif id == "X" or id == "BACK" then
    WP.Focus(true)
    local button = WP.Shortcut(id)
    if not button and WP.M.PadUse then
      WP.M.PadUse(WP.focus)
    else
      WP.Press(button)
    end
  elseif id == "Y" then
    WP.Focus(true)
    local button = WP.Shortcut(id)
    if button then
      WP.Press(button)
    else
      local assign = WP.M.padAssign
      local run = assign and assign.Subject(WP.Focus())
      if run then assign.Guard(run) end
    end
  elseif id == "LB" then
    WP.Shoulder(-1)
  elseif id == "RB" then
    WP.Shoulder(1)
  elseif dpad then
    local now = GetTime()
    -- The cursor may have moved on this press before it arrived (WP.Follow).
    if WP.followedAt and now - WP.followedAt < 0.15 then WP.focus = WP.before end
    WP.padAt, WP.followedAt = now, nil
    WP.Move(id)
    WP.Sync()
  end
  local ok, why = pcall(WP.Update)
  if not ok then WP.Debug(why) end
  return true
end

WP.HookStick()
WP.HookWindows()

WP.driver = CreateFrame("Frame", nil, UIParent)
WP.driver:SetScript("OnUpdate", function()
  -- Every frame with two panels up: a short LT press is not missed.
  if WP.dual then
    local ok, why = pcall(WP.PollLT)
    if not ok then WP.Debug(why) end
  end
  if WP.pin then
    local ok, why = pcall(WP.Pin)
    if not ok then WP.Debug(why) end
  end
  local now = GetTime()
  if now - WP.last < WP.period then return end
  WP.last = now
  if not WP.raised then WP.RaiseKeyboard() end
  local pad = WP.Bar()
  WP.dual = pad and (WP.Dual() or WP.Split()) and true or false
  local shown, why = pcall(WP.DrawSwitch, WP.dual and pad.active)
  if not shown then WP.Debug(why) end
  if not pad and not WP.was then return end
  local ok, problem = pcall(WP.Update)
  if not ok then WP.Debug(problem) end
end)
