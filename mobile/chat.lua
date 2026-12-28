-- unrealUI :: mobile/chat.lua
--
-- Mobile client: keeps the native chat above the action bar page buttons
-- arced around the movement stick, which covered its lower lines and its Reply
-- button (user screenshots 2026-12-01). From the bottom: the arc, the button
-- row (ChatFrameMenuButton and the client's Reply button right of it),
-- ChatFrame1. The combat log (ChatFrame2) is never shown. Only bottom edges are
-- raised; left, width and height stay the client's. A frame already high enough
-- is not touched.
--
-- Native rects (unrealUI diag mobileStickScan): ChatFrameMenuButton 25-67 x
-- 242-284, ChatFrame1 bottom 284. The menu button
-- stayed there when ChatFrame1 was raised (emulator screenshot 2026-12-01).
--
-- The Reply button's name and anchor are not known: it is taken to be the
-- visible Button right of the menu button. If it stayed in the native row when
-- the menu button moved, it is moved by the same distance.
--
-- The client may lay the chat out again (reload, chat window updates, and on
-- mobile as messages arrive: the chat flashed between its place and ours, user
-- report 2026-12-14), so the positions are checked twice a second and whenever
-- one changes. At rest the place we set is held (chat.Holding): put back in the
-- client's own SetPoint / SetWidth / SetHeight call, else in the same update.
-- None of these frames is taken to be protected, so this also runs in combat.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local chat = {}
M.chat = chat

chat.gap = 4                -- UIParent units between the arc and the row
chat.strata = "LOW"         -- over the nameplates and the page buttons
chat.windows = 7
chat.period = 0.5
chat.scanPeriod = 5         -- looking for Reply, until it is found
chat.scanStep = 40          -- frames looked at per update

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and object[method]
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

-- A frame's rectangle in UIParent units, and the ratio from its own units.
function chat.Rect(frame)
  local _, eff = Call(frame, "GetEffectiveScale")
  local _, uiEff = Call(UIParent, "GetEffectiveScale")
  local _, left = Call(frame, "GetLeft")
  local _, bottom = Call(frame, "GetBottom")
  local _, width = Call(frame, "GetWidth")
  local _, height = Call(frame, "GetHeight")
  eff, uiEff = tonumber(eff), tonumber(uiEff)
  left, bottom = tonumber(left), tonumber(bottom)
  width, height = tonumber(width), tonumber(height)
  if not eff or not uiEff or eff <= 0 or uiEff <= 0 then return nil end
  if not left or not bottom or not width or not height then return nil end
  local r = eff / uiEff
  return { left = left * r, bottom = bottom * r, width = width * r,
    height = height * r, r = r }
end

-- Moves the bottom edge to `bottom` (UIParent units). `busy` keeps our own
-- SetPoint out of the hooks below.
function chat.Move(frame, rect, bottom)
  local r = rect.r
  local busy = chat.busy
  chat.busy = true
  Call(frame, "ClearAllPoints")
  Call(frame, "SetPoint", "BOTTOMLEFT", UIParent, "BOTTOMLEFT",
    rect.left / r, bottom / r)
  Call(frame, "SetWidth", rect.width / r)
  Call(frame, "SetHeight", rect.height / r)
  chat.busy = busy
  rect.bottom = bottom
  chat.Keep(frame, rect)
end

-- At rest, the place we set is the place held (a copy: callers reuse rect).
function chat.Keep(frame, rect)
  if chat.full or chat.InputOpen() then return end
  local last = chat.last[frame]
  if not last then
    last = {}
    chat.last[frame] = last
  end
  last.left, last.bottom, last.width, last.height, last.r =
    rect.left, rect.bottom, rect.width, rect.height, rect.r
end

-- A widget reader, held without garbage (mobile/widgetread.lua).
function chat.Read(frame, name)
  local fn = M.Method and M.Method(frame, name) or frame[name]
  if not fn then return nil end
  local ok, value = pcall(fn, frame)
  if ok then return value end
  return nil
end

-- True when the frame is on `rect` with one anchor point: a second point the
-- client adds after ours places it elsewhere
-- (frames.extra_anchor_point_survives_addon_setpoint).
function chat.Same(frame, rect)
  local points = tonumber(chat.Read(frame, "GetNumPoints"))
  if points and points ~= 1 then return false end
  local now = chat.Rect(frame)
  if not now then return false end
  return math.abs(now.left - rect.left) <= 0.5
    and math.abs(now.bottom - rect.bottom) <= 0.5
    and math.abs(now.width - rect.width) <= 0.5
    and math.abs(now.height - rect.height) <= 0.5
end

-- Holding still ----------------------------------------------------------

-- Closing the chat input makes the client lay the chat out again at its native
-- place, seen until the next check (user report 2026-12-01). Each frame's place
-- is remembered while the input is closed and put back at once: on the input's
-- OnHide, after any client SetPoint for chat.settle seconds, and on the first
-- update where a bottom edge differs.
--
-- Outside these, once chat.grace seconds have passed since the last loading
-- screen, our place is held too: any client move is undone in its own call
-- (hooks) or in the same update (chat.Moved reads every edge, not only the
-- bottom one), before the frame is drawn. During the grace the client's late
-- layout is taken as before.
chat.last = {}
chat.rawL, chat.rawB, chat.rawW, chat.rawH = {}, {}, {}, {}
chat.hooked = {}
chat.settle = 2
chat.settleUntil = 0
chat.grace = 5
chat.holdFrom = nil         -- set on the first update after a loading screen
chat.holdNames = { "ChatFrameMenuButton", "ChatFrame1" }
chat.hookMethods = { "SetPoint", "SetWidth", "SetHeight", "SetAllPoints" }

function chat.Holding()
  return chat.holdFrom ~= nil and GetTime() >= chat.holdFrom
end

function chat.Held(i)
  if i <= table.getn(chat.holdNames) then return Global(chat.holdNames[i]) end
  return chat.reply
end

function chat.InputOpen()
  local _, visible = Call(Global("ChatFrameEditBox"), "IsVisible")
  return visible and visible ~= 0 and true or false
end

-- `force` re-anchors even a frame that reads as in place (input open: a second
-- client SetPoint of the same layout).
function chat.Restore(frame, force)
  local last = chat.last[frame]
  if not last then return end
  if not force and chat.Same(frame, last) then return end
  chat.Move(frame, last, last.bottom)
end

function chat.RestoreAll()
  local i
  for i = 1, table.getn(chat.holdNames) + 1 do
    local frame = chat.Held(i)
    if frame then chat.Restore(frame) end
  end
end

-- While the input is open the client may move the chat up, never down.
function chat.OnMoved(frame)
  if chat.busy then return end
  local last = chat.last[frame]
  if not last then return end
  if chat.InputOpen() then
    if chat.full and frame == Global("ChatFrame1") then
      chat.Expand()
      return
    end
    -- Placed from Edit Mode: held there while typing too (chat.PlaceUser).
    if not chat.full and chat.layout and chat.layout.Placed() then
      chat.PlaceUser(Global("ChatFrame1"))
      return
    end
    -- A second SetPoint of the same layout would stretch a restored frame.
    local mixed = chat.mixedFrame == frame and chat.mixedAt == GetTime()
    local rect = chat.Rect(frame)
    if not mixed and (not rect or rect.bottom >= last.bottom - 0.5) then return end
    chat.mixedFrame, chat.mixedAt = frame, GetTime()
    chat.Restore(frame, true)
  elseif not chat.full and (GetTime() < chat.settleUntil or chat.Holding()) then
    chat.Restore(frame)
  end
end

function chat.OnInput(closed)
  chat.settleUntil = GetTime() + chat.settle
  if closed then
    chat.Shrink()
    chat.RestoreAll()
  elseif not chat.Expand() then
    chat.Place()
  end
end

function chat.Hook()
  local i
  for i = 1, table.getn(chat.holdNames) + 1 do
    local frame = chat.Held(i)
    if frame and not chat.hooked[frame] and type(hooksecurefunc) == "function" then
      chat.hooked[frame] = true
      local moved = function() chat.OnMoved(frame) end
      local m
      for m = 1, table.getn(chat.hookMethods) do
        if frame[chat.hookMethods[m]] then
          pcall(hooksecurefunc, frame, chat.hookMethods[m], moved)
        end
      end
    end
  end
  local box = Global("ChatFrameEditBox")
  if box and not chat.hooked[box] then
    chat.hooked[box] = true
    Call(box, "HookScript", "OnShow", function() chat.OnInput(false) end)
    Call(box, "HookScript", "OnHide", function() chat.OnInput(true) end)
  end
end

-- True when a held frame is not where the last check left it: its bottom and
-- left edges, and ChatFrame1's size too (the client may only resize it).
-- Runs every update: readers held, no garbage.
function chat.Moved()
  local main = Global("ChatFrame1")
  local i
  for i = 1, table.getn(chat.holdNames) + 1 do
    local frame = chat.Held(i)
    -- The full screen chat moves as it scrolls.
    if frame and not (chat.full and frame == main) then
      if chat.Read(frame, "GetBottom") ~= chat.rawB[i]
          or chat.Read(frame, "GetLeft") ~= chat.rawL[i] then
        return true
      end
      if frame == main and (chat.Read(frame, "GetWidth") ~= chat.rawW[i]
          or chat.Read(frame, "GetHeight") ~= chat.rawH[i]) then
        return true
      end
    end
  end
  return false
end

function chat.Record()
  local rest = not chat.InputOpen() and GetTime() >= chat.settleUntil
  local i
  for i = 1, table.getn(chat.holdNames) + 1 do
    local frame = chat.Held(i)
    if frame then
      chat.rawB[i] = chat.Read(frame, "GetBottom")
      chat.rawL[i] = chat.Read(frame, "GetLeft")
      chat.rawW[i] = chat.Read(frame, "GetWidth")
      chat.rawH[i] = chat.Read(frame, "GetHeight")
      if rest then chat.last[frame] = chat.Rect(frame) end
    end
  end
end

-- Combat log -------------------------------------------------------------

-- ChatFrame2 and its tab are never shown on mobile (user request 2026-12-05).
-- Only hidden: its events and the saved chat settings are not changed. The
-- hooks catch a Show from Lua at once, the periodic check any other.
chat.logNames = { "ChatFrame2", "ChatFrame2Tab" }
chat.logHooked = {}

function chat.HideLog()
  local i
  for i = 1, table.getn(chat.logNames) do
    local frame = Global(chat.logNames[i])
    if frame then
      if not chat.logHooked[frame] then
        chat.logHooked[frame] = true
        local hide = function() Call(frame, "Hide") end
        Call(frame, "HookScript", "OnShow", hide)
        if type(hooksecurefunc) == "function" then
          pcall(hooksecurefunc, frame, "Show", hide)
        end
      end
      local _, shown = Call(frame, "IsShown")
      if shown and shown ~= 0 then Call(frame, "Hide") end
    end
  end
end

-- Text style -------------------------------------------------------------

-- The client's own chat lines have a heavy dark border that is hard to read on
-- a phone (user screenshot). ChatFontNormal is white with a plain drop shadow
-- (chat.native_shadow_edit_candidate, desktop). A CreateFont font cannot be
-- given a shadow: the setters only change one declared in XML (documented).
chat.textFont = "ChatFontNormal"
chat.textBonus = 3          -- added to the client's own chat font size
chat.textSize = {}          -- what GetFont reported after our last change
chat.textBase = {}          -- the client's own size, per window
chat.textWant = {}          -- the size last asked for, per window

-- The size wanted: the Edit Mode text size (mobile/chatlayout.lua), else the
-- client's own plus textBonus.
function chat.TextWant(n)
  local custom = chat.layout and chat.layout.TextSize()
  return custom or (chat.textBase[n] + chat.textBonus)
end

-- Compared with the size read back, not the one requested, so a client that
-- reports another number is not enlarged again on every check. A size the
-- client sets later differs from it and is styled again.
-- ScrollingMessageFrame:SetFontObject then SetFont on mobile:
-- DOCUMENTED_NOT_RUNTIME_VERIFIED, hence the sizes kept for diagnosis.
function chat.TextStyle()
  local font = Global(chat.textFont)
  local n
  for n = 1, chat.windows do
    local window = Global("ChatFrame" .. n)
    local ok, path, size = Call(window, "GetFont")
    size = ok and tonumber(size)
    if size and size > 0 and size ~= chat.textSize[n] then
      chat.textBase[n], chat.textSize[n] = size, nil
    end
    local want = size and size > 0 and chat.TextWant(n)
    if want and (not chat.textSize[n] or chat.textWant[n] ~= want) then
      if type(path) ~= "string" or path == "" then
        path = "Fonts\\FRIZQT__.TTF"
      end
      local bound = font and Call(window, "SetFontObject", font)
      if Call(window, "SetFont", path, want) then
        local _, _, now = Call(window, "GetFont")
        chat.textSize[n], chat.textWant[n] = tonumber(now), want
        if n == 1 then
          if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
          UnrealUIDiagDB.mobileChatFont = { before = chat.textBase[n],
            after = now, path = path, bound = bound and true or false }
        end
      end
    end
  end
end

-- Full screen ------------------------------------------------------------

-- While the chat input is open ChatFrame1 covers the screen above the input,
-- over a dark shade, and the rest of the HUD is made invisible. It scrolls by
-- finger (mobile/chatscroll.lua). The input goes to the bottom of the screen:
-- opening it makes the client raise the chat by the input's height
-- (ChatMobile_LayoutOpen, emulator 2026-12-10, no keyboard involved), which
-- must not be kept.
-- chat.last, recorded only with the input closed, is what Shrink puts back.
-- Two anchors set the size: a width and height computed from UIParent's drew
-- the chat short of the screen (user screenshot).
chat.fullStrata = "FULLSCREEN_DIALOG"
chat.shadeStrata = "FULLSCREEN"
chat.shadeAlpha = 0.6        -- 0.75 less 20% (user request 2026-12-06)
chat.shadeName = "UnrealUIMobileChatShade"
chat.faded = {}             -- HUD frames made invisible, with their alpha
chat.raised = {}            -- input buttons lifted over the shade

function chat.Shade()
  if not chat.shade then
    local shade = CreateFrame("Frame", chat.shadeName, UIParent)
    shade:SetAllPoints(UIParent)
    shade:SetFrameStrata(chat.shadeStrata)
    shade:EnableMouse(true)     -- no tap reaches the invisible HUD
    local dark = shade:CreateTexture(nil, "BACKGROUND")
    dark:SetTexture("Interface\\Buttons\\WHITE8X8")
    dark:SetVertexColor(0, 0, 0)
    dark:SetAlpha(chat.shadeAlpha)
    dark:SetAllPoints(shade)
    shade.dark = dark
    shade:Hide()
    chat.shade = shade
  end
  return chat.shade
end

-- Half width ---------------------------------------------------------------

-- The full screen chat can be folded to the left half of the screen with the
-- button left of the red X (user request 2026-12-06), so the game stays in
-- view. The choice is kept per character and used the next time it opens. The
-- shade still covers the whole screen for touches (the faded HUD must not be
-- tapped), only its dark paint stops at the chat's right edge.
chat.halfFraction = 0.476       -- the 56% it first drew, less 15%

-- The full screen chat (and its fold) is a setting, off by default (user
-- request 2026-12-07): off, the open input leaves the chat at its own place.
function chat.FullEnabled()
  return type(UnrealUIMobileDB) == "table" and type(UnrealUIMobileDB.chat) == "table"
    and UnrealUIMobileDB.chat.full == true
end

function chat.SetFullEnabled(value)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.chat) ~= "table" then UnrealUIMobileDB.chat = {} end
  UnrealUIMobileDB.chat.full = value and true or nil
  if not value then chat.Shrink() end
end

function chat.IsHalf()
  return type(UnrealUIMobileDB) == "table" and type(UnrealUIMobileDB.chat) == "table"
    and UnrealUIMobileDB.chat.half == true
end

-- Offsets of SetPoint are in the coordinates GetLeft / GetRight report, which
-- are wider than UIParent:GetWidth (emulator 2026-12-06: 1558.4 against 1371.4,
-- scale 0.88); a gap taken from GetWidth left the chat 12% too wide.
function chat.CoordWidth()
  local _, left = Call(UIParent, "GetLeft")
  local _, right = Call(UIParent, "GetRight")
  left, right = tonumber(left), tonumber(right)
  if left and right and right > left then return right - left end
  local _, width = Call(UIParent, "GetWidth")
  return tonumber(width)
end

-- What the dark shade and the strip under the input leave free on the right.
function chat.RightGap()
  local width = chat.CoordWidth()
  if width and chat.IsHalf() then return width * (1 - chat.halfFraction) end
  return 0
end

-- The chat window's own backdrop (ChatFrame1MobilePanel) reaches 10 past the
-- frame's right edge, so the frame stops that much short of the shade's edge
-- and the border lands on it. Full screen it is off the screen.
chat.edge = 10

-- What the frame, its input and our buttons leave free on the right.
function chat.FrameGap()
  if chat.IsHalf() then return chat.RightGap() + chat.edge end
  return 0
end

-- The frame's width in the units GetWidth / SetWidth use.
function chat.PanelWidth()
  local _, width = Call(UIParent, "GetWidth")
  width = tonumber(width)
  local coord = chat.CoordWidth()
  if width and coord and coord > 0 then
    return width * math.max(coord - chat.FrameGap(), 0) / coord
  end
  return width
end

function chat.LayoutShade()
  local dark = chat.Shade().dark
  dark:ClearAllPoints()
  dark:SetPoint("BOTTOMLEFT", chat.shade, "BOTTOMLEFT", 0, 0)
  dark:SetPoint("TOPRIGHT", chat.shade, "TOPRIGHT", -chat.RightGap(), 0)
  chat.LayoutOutside()
end

-- A tap on the game side of the half width chat closes the chat, as the red X
-- does (user request 2026-12-06). Over the shade, which still takes the touch.
function chat.LayoutOutside()
  local outside = chat.outside
  if not outside then
    outside = CreateFrame("Button", "UnrealUIMobileChat_outside", UIParent)
    outside:SetFrameStrata(chat.shadeStrata)
    outside:EnableMouse(true)
    outside:SetScript("OnClick", function()
      if chat.full and chat.IsHalf() then chat.CloseInput() end
    end)
    outside:Hide()
    chat.outside = outside
  end
  if not chat.IsHalf() then
    outside:Hide()
    return
  end
  local _, level = Call(chat.shade, "GetFrameLevel")
  outside:SetFrameLevel((tonumber(level) or 1) + 2)
  outside:ClearAllPoints()
  outside:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
  outside:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMRIGHT", -chat.RightGap(), 0)
  outside:Show()
end

function chat.IsChatName(frame)
  local _, name = Call(frame, "GetName")
  if type(name) ~= "string" then return false end
  return (string.find(name, "^ChatFrame%d")
    or string.find(name, "^ChatFrameEditBox")) and true or false
end

-- The spell slots, by name: they sit where the input goes, and their parent's
-- alpha is not relied on.
chat.slotPrefixes = { "ActionButton", "BonusActionButton" }
chat.slotNames = { "NearestTargetButton", "JumpButton", "DiabloDiveButton",
  "UnrealUIMobileHudArc" }

function chat.Fade(frame)
  local _, alpha = Call(frame, "GetAlpha")
  if (tonumber(alpha) or 0) > 0 and Call(frame, "SetAlpha", 0) then
    table.insert(chat.faded, { frame = frame, alpha = alpha })
  end
end

function chat.HideSlots()
  local p, i, button
  for p = 1, table.getn(chat.slotPrefixes) do
    for i = 1, 12 do
      chat.Fade(Global(chat.slotPrefixes[p] .. i))
    end
  end
  for p = 1, table.getn(chat.slotNames) do
    chat.Fade(Global(chat.slotNames[p]))
  end
  local extra = M.hudExtra and M.hudExtra.buttons
  if extra then
    for i, button in pairs(extra) do chat.Fade(button) end
  end
  -- Extra spell buttons added in Edit Mode (hudpins.lua).
  local pins = M.hudPins and M.hudPins.buttons
  if pins then
    for i, button in pairs(pins) do chat.Fade(button) end
  end
  -- Action bars 3-5 (hudbar.lua).
  local bars = M.hudBar and M.hudBar.list
  if bars then
    for i, button in pairs(bars) do chat.Fade(button) end
  end
end

-- HUD even where it overlaps the input: never taken for one of its buttons.
function chat.IsHudName(name)
  if type(name) ~= "string" then return false end
  return (string.find(name, "ActionButton%d") or string.find(name, "^UnrealUI")
    or string.find(name, "^Minimap") or name == "JumpButton"
    or name == "NearestTargetButton" or name == "DiabloDiveButton") and true or false
end

-- The map ignores alpha, so minimap.lua closes it as its own toggle does.
function chat.ApplyMinimap()
  local mm = M.minimap
  if mm and mm.Apply then pcall(mm.Apply, true) end
end

-- Input buttons ------------------------------------------------------------

-- The client's own channel, send and emote buttons do not show in the full
-- screen chat and their names are not known, so these stand in for them, at
-- the input's two ends. The menus are the stock ChatMenu and EmoteMenu
-- (present in the desktop client's globals; not yet seen on mobile).
chat.menuNames = { "ChatMenu", "EmoteMenu", "LanguageMenu", "VoiceMacroMenu",
  "MacroMenu" }
chat.buttonDefs = {
  { key = "channel", side = "BOTTOMLEFT", slot = 0.6, menu = "ChatMenu",
    art = "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up" },
  { key = "send", side = "BOTTOMRIGHT", slot = -1.7,
    art = "Interface\\ChatFrame\\ChatFrameExpandArrow" },
  { key = "emote", side = "BOTTOMRIGHT", slot = -0.6, menu = "EmoteMenu",
    art = "Interface\\Icons\\INV_Misc_Head_Human_01" },
}
chat.menuHomes = {}         -- menu name -> its anchor and strata before ours

-- What Enter does: the input's own script, else the stock send function.
function chat.Send()
  local box = Global("ChatFrameEditBox")
  if not box then return end
  local _, script = Call(box, "GetScript", "OnEnterPressed")
  if type(script) == "function" then
    local old = this
    this = box
    pcall(script, box)
    this = old
  elseif type(ChatEdit_SendText) == "function"
    and pcall(ChatEdit_SendText, box, 1) then
    Call(box, "Hide")
  end
end

function chat.CloseMenus()
  local n
  for n = 1, table.getn(chat.menuNames) do
    local name = chat.menuNames[n]
    local menu, home = Global(name), chat.menuHomes[name]
    Call(menu, "Hide")
    if home then
      Call(menu, "SetFrameStrata", home.strata)
      if home.point then
        Call(menu, "ClearAllPoints")
        Call(menu, "SetPoint", home.point, home.rel, home.relPoint,
          home.x, home.y)
      end
      chat.menuHomes[name] = nil
    end
  end
end

-- Over the full screen chat's strata: in the same one the chat lines drew
-- across the open menu (user screenshot).
chat.menuStrata = "TOOLTIP"

-- The submenus too, as the channel menu opens them itself. Every strata is read
-- before the first change, which a child menu would otherwise report.
function chat.RaiseMenus()
  local n, name, strata
  for n = 1, table.getn(chat.menuNames) do
    name = chat.menuNames[n]
    local ok
    ok, strata = Call(Global(name), "GetFrameStrata")
    if ok and strata then chat.menuHomes[name] = { strata = strata } end
  end
  for name in pairs(chat.menuHomes) do
    Call(Global(name), "SetFrameStrata", chat.menuStrata)
  end
end

-- The stock menus in the mobile frame style (user request 2026-12-05): the
-- bronze border and fill of the mobile tooltips, painted and stripped by
-- mobile/tooltip.lua. Their rows and texts stay the client's. Styled on each
-- show, whoever opens them.
chat.menuArt = {}           -- menu name -> mobile/tooltip.lua entry

function chat.PaintMenu(frame, entry)
  local tt = M.tooltip
  if tt and tt.Client() then pcall(tt.Paint, frame, entry, true) end
end

-- Raised on each show too: opened by the client's own button (windowed chat),
-- the menu drew under the input (user screenshot).
function chat.ShowMenu(frame, entry)
  Call(frame, "SetFrameStrata", chat.menuStrata)
  chat.PaintMenu(frame, entry)
end

function chat.StyleMenus()
  local n
  for n = 1, table.getn(chat.menuNames) do
    local name = chat.menuNames[n]
    local menu = not chat.menuArt[name] and Global(name)
    if menu then
      local entry = { name = name, chrome = {} }
      chat.menuArt[name] = entry
      Call(menu, "HookScript", "OnShow", function()
        chat.ShowMenu(menu, entry)
      end)
      local _, shown = Call(menu, "IsShown")
      if shown and shown ~= 0 then chat.ShowMenu(menu, entry) end
    end
  end
end

-- Opens a stock menu above the button, over the chat; a second tap closes it.
function chat.ToggleMenu(name, button, side)
  local menu = Global(name)
  if not menu then return end
  local _, shown = Call(menu, "IsShown")
  chat.CloseMenus()
  if shown and shown ~= 0 then return end
  local _, point, rel, relPoint, x, y = Call(menu, "GetPoint", 1)
  chat.RaiseMenus()
  local home = chat.menuHomes[name]
  if home then
    home.point, home.rel, home.relPoint = point, rel, relPoint
    home.x, home.y = x, y
  end
  Call(menu, "ClearAllPoints")
  local edge = side == "BOTTOMLEFT" and "LEFT" or "RIGHT"
  Call(menu, "SetPoint", "BOTTOM" .. edge, button, "TOP" .. edge, 0, 4)
  Call(menu, "Show")
end

function chat.NewButton(def)
  local button = CreateFrame("Button", "UnrealUIMobileChat_" .. def.key,
    UIParent)
  button:SetFrameStrata(chat.fullStrata)
  button:EnableMouse(true)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(def.art)
  icon:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -4)
  icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 4)
  button:SetScript("OnClick", function()
    if def.key == "emote" then
      chat.CloseInput()
      Call(Global(def.menu), "Show")
    elseif def.menu then
      chat.ToggleMenu(def.menu, button, def.side)
    else
      chat.CloseMenus()
      chat.Send()
    end
  end)
  button:Hide()
  return button
end

-- The client's emote button --------------------------------------------

-- Its name is not known: it is the button just right of the input (user
-- screenshot). It is used as it is, only moved to the full screen input's right
-- end; the "emote" stand-in shows until it is found.
function chat.BoxRect()
  local box = Global("ChatFrameEditBox")
  local rect = box and chat.Rect(box)
  if not rect then return nil end
  -- A width set by two anchors is not what GetWidth reports.
  local _, right = Call(box, "GetRight")
  right = tonumber(right)
  if right then rect.width = right * rect.r - rect.left end
  return rect
end

function chat.IsEmoteSpot(frame, box)
  local _, kind = Call(frame, "GetObjectType")
  if kind ~= "Button" and kind ~= "CheckButton" then return false end
  local _, visible = Call(frame, "IsVisible")
  if not visible or visible == 0 then return false end
  local _, name = Call(frame, "GetName")
  if chat.IsHudName(name) then return false end
  local rect = chat.Rect(frame)
  if not rect or rect.width < 20 or rect.width > 90 or rect.height < 20
    or rect.height > 70 then return false end
  local y = rect.bottom + rect.height / 2
  local gap = rect.left - (box.left + box.width)
  return y >= box.bottom - 6 and y <= box.bottom + box.height + 6
    and gap >= -8 and gap <= 60
end

function chat.SearchEmote(parent, box, depth)
  local kids = { pcall(parent.GetChildren, parent) }
  if not kids[1] then return nil end
  local n
  for n = 2, table.getn(kids) do
    if chat.IsEmoteSpot(kids[n], box) then return kids[n] end
    local found = depth < 3 and chat.SearchEmote(kids[n], box, depth + 1)
    if found then return found end
  end
  return nil
end

-- Closes the input, and with it the full screen chat.
function chat.CloseInput()
  Call(Global("ChatFrameEditBox"), "Hide")
  chat.Shrink()
end

-- A tap on the client's emote button leaves the full screen first, so its
-- interface opens over the normal HUD. The button's own handler is kept and
-- runs after. Which script it taps through is not known.
function chat.WrapEmote(button)
  local names = { "OnClick", "OnMouseUp", "OnMouseDown" }
  local n
  for n = 1, table.getn(names) do
    local _, own = Call(button, "GetScript", names[n])
    if type(own) == "function" then
      Call(button, "SetScript", names[n], function(a1, a2, a3)
        local clicked = this
        if chat.full then chat.CloseInput() end
        this = clicked
        return own(a1, a2, a3)
      end)
      return names[n]
    end
  end
  -- No script to run before: close after whatever the client does.
  Call(button, "HookScript", "OnClick", function()
    if chat.full then chat.CloseInput() end
  end)
  return nil
end

-- Beside where the input was as it opened, or beside where it is now.
function chat.FindEmote()
  if chat.emote then return end
  local found = chat.emoteBox and chat.SearchEmote(UIParent, chat.emoteBox, 1)
  local now = not found and chat.BoxRect()
  if now then found = chat.SearchEmote(UIParent, now, 1) end
  if not found then return end
  chat.emote = found
  local _, name = Call(found, "GetName")
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileChatEmote = { name = name,
    script = chat.WrapEmote(found) }
end

function chat.PlaceEmote(inputBottom, size)
  local emote = chat.emote
  local rect = emote and chat.Rect(emote)
  if not rect then return false end
  if not chat.emoteHome then
    local home = { points = {} }
    local _, strata = Call(emote, "GetFrameStrata")
    local _, level = Call(emote, "GetFrameLevel")
    local _, count = Call(emote, "GetNumPoints")
    home.strata, home.level = strata, level
    local n
    for n = 1, tonumber(count) or 1 do
      local ok, point, rel, relPoint, x, y = Call(emote, "GetPoint", n)
      if ok and point then
        table.insert(home.points, { point, rel, relPoint, x, y })
      end
    end
    chat.emoteHome = home
  end
  Call(emote, "SetFrameStrata", chat.fullStrata)
  local _, level = Call(Global("ChatFrameEditBox"), "GetFrameLevel")
  Call(emote, "SetFrameLevel", (tonumber(level) or 1) + 10)
  Call(emote, "SetAlpha", 1)
  Call(emote, "ClearAllPoints")
  -- One slot right of the send button. Its icon draws low and to the right in
  -- its own rect (user screenshots), hence up 0.25 and 0.1 less to the right.
  Call(emote, "SetPoint", "CENTER", chat.buttons.send, "CENTER",
    size / rect.r, 0.25 * size / rect.r)
  return true
end

function chat.RestoreEmote()
  local emote, home = chat.emote, chat.emoteHome
  if not emote or not home then return end
  chat.emoteHome = nil
  Call(emote, "SetFrameStrata", home.strata)
  Call(emote, "SetFrameLevel", home.level)
  if table.getn(home.points) == 0 then return end
  Call(emote, "ClearAllPoints")
  local n, p
  for n = 1, table.getn(home.points) do
    p = home.points[n]
    Call(emote, "SetPoint", p[1], p[2], p[3], p[4], p[5])
  end
end

-- Room for the buttons ----------------------------------------------------

-- The buttons stay inside the input. The client's channel name could not be
-- placed (its anchor change had no effect, and padded with spaces the typed
-- text ran over it, user screenshots), so its text is emptied and drawn by our
-- own label right of the channel button. The typed text starts after that
-- label, measured on our own region, and ends before send and emote. Applied on
-- every check, as the client writes the name again when the channel changes.
function chat.Label()
  if not chat.label then
    local holder = CreateFrame("Frame", "UnrealUIMobileChat_label", UIParent)
    holder:SetFrameStrata(chat.fullStrata)
    holder:SetWidth(1)
    holder:SetHeight(1)
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
    holder.text = holder:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
    holder:Hide()
    chat.label = holder
  end
  return chat.label
end

function chat.NarrowInput(size, inputBottom)
  local box = Global("ChatFrameEditBox")
  local rect = box and chat.Rect(box)
  if not rect then return end
  local label = chat.Label()
  local header = Global("ChatFrameEditBoxHeader")
  local _, text = Call(header, "GetText")
  if type(text) == "string" and text ~= "" then
    chat.headerText = text
    label.text:SetText(text)
    local ok, r, g, b = Call(header, "GetTextColor")
    if ok and r then label.text:SetTextColor(r, g, b) end
    Call(header, "SetText", "")
  end

  local x = 1.1 * size + 4
  local _, level = Call(box, "GetFrameLevel")
  label:SetFrameLevel((tonumber(level) or 1) + 10)
  label.text:ClearAllPoints()
  label.text:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x,
    inputBottom + rect.height / 2)
  label:Show()

  local _, width = Call(label.text, "GetStringWidth")
  local start = x + (tonumber(width) or 0) + 6
  Call(box, "SetTextInsets", (start - rect.left) / rect.r,
    2.2 * size / rect.r, 0, 0)
end

function chat.WidenInput()
  local box = Global("ChatFrameEditBox")
  local header = Global("ChatFrameEditBoxHeader")
  if chat.label then chat.label:Hide() end
  if chat.headerText then
    Call(header, "SetText", chat.headerText)
    chat.headerText = nil
  end
  local _, width = Call(header, "GetWidth")
  Call(box, "SetTextInsets", 15 + (tonumber(width) or 0), 13, 0, 0)
  if type(ChatEdit_UpdateHeader) == "function" then
    pcall(ChatEdit_UpdateHeader, box)
  end
end

-- inputBottom: where the input's lower edge is, UIParent units.
function chat.ButtonSize()
  local box = Global("ChatFrameEditBox")
  local rect = box and chat.Rect(box)
  return math.min(math.max(rect and rect.height or 40, 30), 60)
end

-- Leaves the full screen chat, top right: the mobile windows' red X.
function chat.ShowClose(size)
  local button = chat.buttons.close
  if not button then
    button = CreateFrame("Button", "UnrealUIMobileChat_close", UIParent)
    button:SetFrameStrata(chat.fullStrata)
    button:EnableMouse(true)
    local face = button:CreateTexture(nil, "ARTWORK")
    if M.uiArt then M.uiArt.SetClose(face) end
    face:SetAllPoints(button)
    button:SetScript("OnClick", function() chat.CloseInput() end)
    chat.buttons.close = button
    if M.padClose then M.padClose.Add(button) end
  end
  local _, level = Call(Global("ChatFrame1"), "GetFrameLevel")
  button:SetWidth(1.1 * size)
  button:SetHeight(1.1 * size)
  button:SetFrameLevel((tonumber(level) or 1) + 10)
  button:ClearAllPoints()
  button:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -8 - chat.FrameGap(), -8)
  button:Show()
  chat.ShowCollapse(size)
end

-- Folds the chat to half the screen width and back: left of the red X. The
-- Modern WoW red button atlas (U.CreateRedGlyphButton): the minimize cell while
-- the chat is full, the maximize cell while it is half.
function chat.NewCollapse()
  local U = UnrealUI
  if not U or type(U.CreateRedGlyphButton) ~= "function" then return nil end
  local button = U.CreateRedGlyphButton(UIParent, {
    name = "UnrealUIMobileChat_collapse", size = 40, glyph = "minimize",
    onClick = function() chat.ToggleHalf() end,
  })
  if button then button:SetFrameStrata(chat.fullStrata) end
  return button
end

function chat.ShowCollapse(size)
  local close = chat.buttons.close
  local button = chat.buttons.collapse
  if not button then
    button = chat.NewCollapse()
    if not button then return end
    chat.buttons.collapse = button
  end
  local _, level = Call(Global("ChatFrame1"), "GetFrameLevel")
  button:SetWidth(1.1 * size)
  button:SetHeight(1.1 * size)
  button:SetFrameLevel((tonumber(level) or 1) + 10)
  button:ClearAllPoints()
  button:SetPoint("TOPRIGHT", close, "TOPLEFT", -8, 0)
  button.uuiSetGlyph(chat.IsHalf() and "maximize" or "minimize")
  button:Show()
end

-- Flips the width and keeps it for the next opening.
function chat.ToggleHalf()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.chat) ~= "table" then UnrealUIMobileDB.chat = {} end
  UnrealUIMobileDB.chat.half = not chat.IsHalf()
  if not chat.full then return end
  chat.CloseMenus()
  if chat.scroll then chat.scroll.Metrics() end
  chat.LayoutShade()
  chat.AnchorFull()
  local frame = Global("ChatFrame1")
  local rect = frame and chat.Rect(frame)
  local drop = rect and chat.InputDrop(rect) or 40
  chat.ShowButtons(math.max((chat.fullBottom or 0) - drop, 0))
  if chat.scroll then chat.scroll.Layout() end
end

function chat.ShowButtons(inputBottom)
  local box = Global("ChatFrameEditBox")
  local size = chat.ButtonSize()
  local _, level = Call(box, "GetFrameLevel")
  chat.buttons = chat.buttons or {}
  local n
  for n = 1, table.getn(chat.buttonDefs) do
    local def = chat.buttonDefs[n]
    local button = chat.buttons[def.key]
    if not button then
      button = chat.NewButton(def)
      chat.buttons[def.key] = button
    end
    button:SetWidth(size)
    button:SetHeight(size)
    button:SetFrameLevel((tonumber(level) or 1) + 10)
    button:ClearAllPoints()
    local x = def.slot * size
    if def.side == "BOTTOMRIGHT" then x = x - chat.FrameGap() end
    button:SetPoint("CENTER", UIParent, def.side, x, inputBottom + size / 2)
    button:Show()
  end
  chat.NarrowInput(size, inputBottom)
  chat.ShowClose(size)
  chat.FindEmote()
  if chat.PlaceEmote(inputBottom, size) then chat.buttons.emote:Hide() end
end

function chat.HideButtons()
  chat.CloseMenus()
  local key, button
  for key, button in pairs(chat.buttons or {}) do button:Hide() end
end

-- Our input buttons and the stock chat menus stay over the shade.
function chat.IsInputExtra(name)
  if type(name) ~= "string" then return false end
  if string.find(name, "^UnrealUIMobileChat_") then return true end
  local n
  for n = 1, table.getn(chat.menuNames) do
    if name == chat.menuNames[n] then return true end
  end
  return false
end

-- "chat" for a chat window or a frame holding one, "input" for a button drawn
-- inside the input, "protected" for the target frames, which are left alone
-- (.claude/reference/native-frames.md). Anything else is HUD.
function chat.Kind(frame, box)
  local _, name = Call(frame, "GetName")
  if name == chat.shadeName or chat.IsInputExtra(name)
    or frame == chat.emote then return "chat" end
  if type(name) == "string" and (string.find(name, "^TargetFrame")
    or name == "ComboFrame") then return "protected" end
  if chat.IsChatName(frame) then return "chat" end
  -- The client's pad keyboard (GamepadKeyboardFrame) is the chat's own typing:
  -- faded as HUD it showed only its button hints (MuMu 2026-12-13).
  if type(name) == "string" and string.find(name, "^GamepadKeyboard") then
    return "chat"
  end
  -- The controller's focus glow (padglow.lua) is the only highlight on the
  -- keyboard's keys: faded as HUD, no key showed as focused (MuMu 2026-12-13).
  if frame.uuiPadGlow then return "chat" end
  local kids = { pcall(frame.GetChildren, frame) }
  local n
  for n = 2, table.getn(kids) do
    if chat.IsChatName(kids[n]) or (chat.emote and kids[n] == chat.emote) then
      return "chat"
    end
  end
  local rect = box and not chat.IsHudName(name) and chat.Rect(frame)
  if rect and rect.height <= box.height * 2 and rect.width <= box.width then
    local x = rect.left + rect.width / 2
    local y = rect.bottom + rect.height / 2
    if x >= box.left and x <= box.left + box.width
      and y >= box.bottom and y <= box.bottom + box.height then
      return "input"
    end
  end
  return nil
end

-- Our own windows (UnrealUIMobile.windowNames) are the exception: alpha takes
-- their art away and leaves their texts over the chat (emulator 2026-12-10,
-- settings window). They are hidden, not closed, and shown again after.
chat.windowsHidden = {}     -- frame -> true while we keep it hidden
chat.windowHooked = {}

function chat.HideWindow(frame)
  if not chat.windowHooked[frame] and type(hooksecurefunc) == "function" then
    chat.windowHooked[frame] = true
    -- Closed by its own module meanwhile: it must not come back.
    pcall(hooksecurefunc, frame, "Hide", function()
      if not chat.hidingWindow then chat.windowsHidden[frame] = nil end
    end)
  end
  chat.hidingWindow = true
  if Call(frame, "Hide") then chat.windowsHidden[frame] = true end
  chat.hidingWindow = nil
end

function chat.ShowWindows()
  local frame
  for frame in pairs(chat.windowsHidden) do Call(frame, "Show") end
  chat.windowsHidden = {}
end

-- Alpha, not Hide: no frame's scripts run and nothing is closed.
function chat.HideHud()
  chat.HideSlots()
  local input = Global("ChatFrameEditBox")
  local box = input and chat.Rect(input)
  local list = { pcall(UIParent.GetChildren, UIParent) }
  if not list[1] then return end
  local n
  for n = 2, table.getn(list) do
    local frame = list[n]
    local _, visible = Call(frame, "IsVisible")
    if visible and visible ~= 0 then
      local _, name = Call(frame, "GetName")
      local window = name and M.windowNames and M.windowNames[name]
      local kind = not window and chat.Kind(frame, box)
      if window then
        chat.HideWindow(frame)
      elseif not kind then
        chat.Fade(frame)
      elseif kind == "input" then
        local _, strata = Call(frame, "GetFrameStrata")
        if strata and strata ~= chat.fullStrata
          and Call(frame, "SetFrameStrata", chat.fullStrata) then
          table.insert(chat.raised, { frame = frame, strata = strata })
        end
      end
    end
  end
end

-- Backwards, so a frame listed twice ends with its first value.
function chat.ShowHud()
  local n
  for n = table.getn(chat.faded), 1, -1 do
    Call(chat.faded[n].frame, "SetAlpha", chat.faded[n].alpha)
  end
  for n = table.getn(chat.raised), 1, -1 do
    Call(chat.raised[n].frame, "SetFrameStrata", chat.raised[n].strata)
  end
  chat.faded, chat.raised = {}, {}
  chat.ShowWindows()
end

-- How far the input hangs under ChatFrame1; read once per opening.
function chat.InputDrop(rect)
  if chat.drop then return chat.drop end
  local box = Global("ChatFrameEditBox")
  local input = box and chat.Rect(box)
  local drop = input and rect.bottom - input.bottom
  if drop and drop >= 0 and drop <= 120 then
    chat.drop = drop
    return drop
  end
  return 40
end

function chat.Expand()
  if not chat.FullEnabled() then return false end
  local frame = Global("ChatFrame1")
  -- chat.last is what Shrink puts back: without it, stay closed.
  local rect = frame and chat.last[frame] and chat.Rect(frame)
  local _, uiWidth = Call(UIParent, "GetWidth")
  local _, uiHeight = Call(UIParent, "GetHeight")
  uiWidth, uiHeight = tonumber(uiWidth), tonumber(uiHeight)
  if not rect or not uiWidth or not uiHeight then return false end
  local drop = chat.InputDrop(rect)

  if not chat.full then
    chat.full = true
    chat.emoteBox = chat.BoxRect()
    local box = Global("ChatFrameEditBox")
    local _, strata = Call(box, "GetFrameStrata")
    chat.boxStrata = strata
    Call(box, "SetFrameStrata", chat.fullStrata)
    Call(frame, "SetFrameStrata", chat.fullStrata)
    chat.LayoutShade()
    chat.Shade():Show()
    chat.ApplyMinimap()
    if chat.scroll then chat.scroll.Begin() end
  end

  -- The input sits on the screen's bottom edge, the chat on the input.
  chat.fullBottom = drop
  chat.AnchorFull()

  chat.ShowButtons(0)
  if chat.scroll then chat.scroll.Layout() end
  chat.HideHud()
  return true
end

-- The full screen chat's place: lowered by what is scrolled past a whole
-- message, and reaching past the screen top for the line that slides in.
function chat.AnchorFull()
  local frame = Global("ChatFrame1")
  local rect = frame and chat.Rect(frame)
  local _, uiWidth = Call(UIParent, "GetWidth")
  local _, uiHeight = Call(UIParent, "GetHeight")
  uiWidth, uiHeight = tonumber(uiWidth), tonumber(uiHeight)
  if not rect or not uiWidth or not uiHeight then return end
  local scroll = chat.scroll
  local shift = scroll and scroll.f or 0
  local above = scroll and scroll.Above() or 0
  local bottom = chat.fullBottom
  local busy = chat.busy
  local gap = chat.FrameGap()
  chat.busy = true
  Call(frame, "ClearAllPoints")
  Call(frame, "SetPoint", "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0,
    (bottom - shift) / rect.r)
  Call(frame, "SetPoint", "TOPRIGHT", UIParent, "TOPRIGHT", -gap / rect.r,
    (above - shift) / rect.r)
  -- The client keeps reporting the set size, which lines may wrap by.
  Call(frame, "SetWidth", chat.PanelWidth() / rect.r)
  Call(frame, "SetHeight", math.max(uiHeight - bottom + above, 40) / rect.r)
  chat.busy = busy
  if scroll then
    scroll.shift = shift
    scroll.HoldBox(shift)
    scroll.HoldButton()
  end
end

function chat.Shrink()
  if not chat.full then return end
  chat.full = nil
  chat.fullBottom = nil
  chat.drop = nil
  if chat.scroll then chat.scroll.End() end
  chat.HideButtons()
  chat.WidenInput()
  chat.ShowHud()
  chat.RestoreEmote()
  chat.Shade():Hide()
  if chat.outside then chat.outside:Hide() end
  chat.ApplyMinimap()
  local frame = Global("ChatFrame1")
  Call(frame, "SetFrameStrata", chat.strata)
  if chat.boxStrata then
    Call(Global("ChatFrameEditBox"), "SetFrameStrata", chat.boxStrata)
    chat.boxStrata = nil
  end
  chat.Restore(frame)
end

function chat.Check()
  chat.HideLog()
  chat.TextStyle()
  chat.Hook()
  chat.StyleMenus()
  if chat.InputOpen() and chat.FullEnabled() then
    if chat.Expand() then
      chat.Record()
      return
    end
  else
    chat.Shrink()
  end
  if not chat.InputOpen() and (GetTime() < chat.settleUntil or chat.Holding()) then
    chat.RestoreAll()
  end
  chat.Place()
  chat.Record()
end

-- Raises a chat window, shortened rather than pushed off the top.
function chat.Raise(frame, rect, want)
  if rect.bottom >= want - 0.5 then return end
  local _, uiHeight = Call(UIParent, "GetHeight")
  uiHeight = tonumber(uiHeight)
  if uiHeight and want + rect.height > uiHeight then
    rect.height = math.max(uiHeight - want, 40)
  end
  chat.Move(frame, rect, want)
end

-- Raises the button row over the arc. Returns the row's top, or nil when it is
-- not on the arc's side of the screen.
function chat.PlaceRow(want)
  local menu = Global("ChatFrameMenuButton")
  local rect = menu and chat.Rect(menu)
  if not rect or rect.height <= 0 then return nil end
  local _, uiWidth = Call(UIParent, "GetWidth")
  uiWidth = tonumber(uiWidth)
  if not uiWidth or rect.left > uiWidth / 2 then return nil end
  if rect.bottom < want - 0.5 then
    chat.home = { left = rect.left, bottom = rect.bottom,
      width = rect.width, height = rect.height }
    chat.Move(menu, rect, want)
  end
  chat.row = rect
  chat.FollowReply(rect)
  return rect.bottom + rect.height
end

-- Reply keeps its native distance from the menu button, both ways.
function chat.FollowReply(row)
  local reply = chat.reply and chat.home and chat.Rect(chat.reply)
  if not reply then return end
  local bottom = chat.replyBottom + row.bottom - chat.home.bottom
  local left = (chat.replyLeft or reply.left) + row.left - chat.home.left
  if math.abs(reply.bottom - bottom) > 0.5 or math.abs(reply.left - left) > 0.5 then
    reply.left = left
    chat.Move(chat.reply, reply, bottom)
  end
end

-- Placed from Edit Mode -----------------------------------------------------

-- The chat on the player's own anchor (mobile/chatlayout.lua): its place and
-- size, with the button row under its left edge. Not while the input is open:
-- the client raises the chat then.
-- Kept there while typing too: the client's own typing layout put the chat
-- back at its native place until the message was sent (user report
-- 2026-12-14). The input hangs under the chat (chat.InputDrop), so a chat
-- placed lower than that is raised while typing to keep the input on screen.
function chat.PlaceUser(frame)
  local anchor = chat.layout and chat.layout.Rect()
  local rect = frame and chat.Rect(frame)
  if not anchor or not rect or chat.full then return end
  local bottom = anchor.bottom
  if chat.InputOpen() then bottom = math.max(bottom, chat.InputDrop(rect)) end
  local points = tonumber(chat.Read(frame, "GetNumPoints"))
  if math.abs(rect.left - anchor.left) > 0.5 or math.abs(rect.bottom - bottom) > 0.5
      or math.abs(rect.width - anchor.width) > 0.5
      or math.abs(rect.height - anchor.height) > 0.5
      or (points and points ~= 1) then
    rect.left, rect.width, rect.height = anchor.left, anchor.width, anchor.height
    chat.Move(frame, rect, bottom)
  end
  chat.PlaceRowAt(anchor.left, bottom)
end

function chat.PlaceRowAt(left, top)
  local menu = Global("ChatFrameMenuButton")
  local rect = menu and chat.Rect(menu)
  if not rect or rect.height <= 0 then return end
  if not chat.home then
    chat.home = { left = rect.left, bottom = rect.bottom,
      width = rect.width, height = rect.height }
  end
  local bottom = math.max(top - rect.height, 0)
  if math.abs(rect.left - left) > 0.5 or math.abs(rect.bottom - bottom) > 0.5 then
    rect.left = left
    chat.Move(menu, rect, bottom)
  end
  chat.row = rect
  chat.FollowReply(rect)
end

-- Edit Mode's Reset: back to the place the chat had before it was moved
-- (UnrealUIMobileDB.chatAuto, kept by mobile/chatlayout.lua), then the usual
-- placement over the arc.
function chat.ResetPlace()
  local frame = Global("ChatFrame1")
  local rect = frame and chat.Rect(frame)
  local auto = type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.chatAuto
  if rect and type(auto) == "table" and tonumber(auto.left) and tonumber(auto.bottom)
      and tonumber(auto.width) and tonumber(auto.height) then
    rect.left, rect.width, rect.height = auto.left, auto.width, auto.height
    chat.Move(frame, rect, auto.bottom)
  end
  local menu = Global("ChatFrameMenuButton")
  local row = menu and chat.home and chat.Rect(menu)
  if row then
    row.left = chat.home.left
    chat.Move(menu, row, chat.home.bottom)
  end
  chat.Place()
  chat.Record()
end

-- The chat windows are in BACKGROUND, where nameplates also draw.
function chat.Strata()
  local n
  for n = 1, chat.windows do
    local window = Global("ChatFrame" .. n)
    local ok, strata = Call(window, "GetFrameStrata")
    if ok and strata ~= chat.strata then
      Call(window, "SetFrameStrata", chat.strata)
    end
  end
end

-- Height -----------------------------------------------------------------

chat.heightScale = 2        -- times the client's own ChatFrame1 height

-- Makes ChatFrame1 taller, no higher than the screen. The client's height and
-- ours are saved (the frame's own units), so a height the client kept over a
-- reload is not doubled again; any other height is taken as a new client one.
function chat.Grow(frame, rect, bottom)
  local _, uiHeight = Call(UIParent, "GetHeight")
  uiHeight = tonumber(uiHeight)
  if not uiHeight or chat.InputOpen() then return end

  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.chatHeight) ~= "table" then
    UnrealUIMobileDB.chatHeight = {}
  end
  local saved = UnrealUIMobileDB.chatHeight

  local height = rect.height / rect.r
  if not saved.base or (math.abs(height - saved.base) >= 1
      and math.abs(height - (saved.target or 0)) >= 1) then
    saved.base = height
  end
  saved.target = math.max(saved.base,
    math.min(saved.base * chat.heightScale, (uiHeight - bottom) / rect.r))

  if math.abs(height - saved.target) >= 1 then
    rect.height = saved.target * rect.r
    chat.Move(frame, rect, rect.bottom)
  end
end

function chat.Place()
  chat.Strata()
  local frame = Global("ChatFrame1")
  if frame and chat.layout and chat.layout.Placed() then
    chat.PlaceUser(frame)
    return
  end
  local pages = M.pageButtons
  if not frame or not pages or not pages.Top then return end
  local top = pages.Top()
  if not top then return end
  local want = top + chat.gap
  want = chat.PlaceRow(want) or want

  local rect = chat.Rect(frame)
  if not rect then return end

  chat.Grow(frame, rect, math.max(rect.bottom, want))
  chat.Raise(frame, rect, want)
end

-- Reply ------------------------------------------------------------------

-- "home" in the native row, "row" when it moved along with the menu button.
function chat.ReplyRow(frame)
  local _, kind = Call(frame, "GetObjectType")
  if kind ~= "Button" then return nil end
  local _, visible = Call(frame, "IsVisible")
  if not visible or visible == 0 then return nil end
  local rect = chat.Rect(frame)
  if not rect or rect.width < 40 or rect.height < 20 or rect.height > 70 then
    return nil
  end
  local _, name = Call(frame, "GetName")
  if type(name) == "string" and string.find(string.lower(name), "^unreal") then
    return nil
  end
  -- Right of the row it is in: the native one, or the moved one.
  local centre = rect.bottom + rect.height / 2
  local function Beside(row)
    local gap = rect.left - (row.left + row.width)
    return gap >= -4 and gap <= 30
      and math.abs(centre - row.bottom - row.height / 2) < 8
  end
  if Beside(chat.home) then return "home", rect, name end
  if Beside(chat.row) then return "row", rect, name end
  return nil
end

function chat.StartScan()
  chat.list = {}
  chat.index = 1
  local names = { "UIParent", "ChatFrame1", "ChatFrameMenuButton",
    "ChatFrame1MobileTouch" }
  local p, n
  for p = 1, table.getn(names) do
    local parent = Global(names[p])
    local found = parent and { pcall(parent.GetChildren, parent) }
    if found and found[1] then
      for n = 2, table.getn(found) do table.insert(chat.list, found[n]) end
    end
  end
end

function chat.StepScan()
  local count = table.getn(chat.list)
  local last = math.min(chat.index + chat.scanStep - 1, count)
  local n
  for n = chat.index, last do
    local frame = chat.list[n]
    local ok, where, rect, name = pcall(chat.ReplyRow, frame)
    if ok and where then
      if where == "home" then
        chat.reply, chat.replyBottom, chat.replyLeft = frame, rect.bottom, rect.left
      end
      chat.found = true
      chat.list = nil
      if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
      UnrealUIDiagDB.mobileChatReply = { name = name, row = where,
        left = rect.left, bottom = rect.bottom,
        width = rect.width, height = rect.height }
      chat.Place()
      return
    end
  end
  chat.index = last + 1
  if chat.index > count then chat.list = nil end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = chat.period
local lastTick
local lastScan = 0

-- Reply shows after a whisper: look for it soon after one.
pcall(driver.RegisterEvent, driver, "CHAT_MSG_WHISPER")
-- After a loading screen the client lays the chat out late: held after a grace.
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function()
  if event == "PLAYER_ENTERING_WORLD" then
    -- GetTime() reads 0 here after a reload (knowledge.json /
    -- api.gettime_zero_at_entering_world): the grace starts on an update.
    chat.holdFrom, chat.entered = nil, true
    return
  end
  lastScan = math.min(lastScan, GetTime() - chat.scanPeriod + 0.5)
end)

driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  if chat.entered and now > 0 then
    chat.holdFrom, chat.entered = now + chat.grace, nil
  end
  if chat.full and chat.scroll then chat.scroll.Step() end
  if chat.list then
    chat.StepScan()
  elseif not chat.found and chat.home and chat.row
    and now - lastScan >= chat.scanPeriod then
    lastScan = now
    chat.StartScan()
  end
  if elapsed < chat.period and not chat.Moved() then return end
  elapsed = 0
  chat.Check()
end)
