-- unrealUI :: mobile/chatscroll.lua
--
-- Mobile client: smooth finger scrolling of the full screen chat
-- (mobile/chat.lua). The client's own chat drag (ChatFrame1MobileTouch) lies
-- under the full screen shade and steps whole messages.
--
-- The chat stays the native ChatFrame1. ScrollUp / ScrollDown move one whole
-- message, wrapped or not (emulator 2026-12-05); the rest of the distance is
-- done by lowering the frame, which reaches `above` lines past the screen top
-- so the next older line slides in. A black strip under the input hides what
-- slides out at the bottom. A message's height is not readable (the lines are
-- no Lua regions), so the texts are noted as they are added and measured on
-- our own FontString; an unseen message counts as one line.
--
-- The client refuses ScrollUp / ScrollDown by what it last drew, hence the
-- scroll is read back after every change.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local chat = M.chat
if not chat then return end

local CS = {
  KEEP = 128,         -- ChatFrame1's own history length
  ABOVE = 3,          -- lines the frame reaches past the screen top
  log = {},           -- messages as added, oldest first
  k = 0,              -- whole messages scrolled up
  f = 0,              -- the rest, UIParent units
  shift = 0,          -- how far the frame is lowered now
  pitch = 19,         -- one line, UIParent units; measured on opening
  factor = 0.77,      -- UIParent units per unit of the ruler's metrics
  width = 1000,       -- the chat's width, UIParent units
  menus = { "ChatMenu", "EmoteMenu", "LanguageMenu", "VoiceMacroMenu",
    "MacroMenu" },
}
chat.scroll = CS

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, ...)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2, r3 = pcall(object[method], object, ...)
  if ok then return true, r1, r2, r3 end
  return false
end

-- Message heights ----------------------------------------------------------

function CS.Add(text)
  if type(text) ~= "string" then return end
  table.insert(CS.log, { text = text })
  if table.getn(CS.log) > CS.KEEP then table.remove(CS.log, 1) end
end

function CS.Hook()
  local frame = Global("ChatFrame1")
  if CS.hooked or not frame or type(hooksecurefunc) ~= "function" then return end
  CS.hooked = pcall(hooksecurefunc, frame, "AddMessage", function(a, b)
    if type(a) == "string" then CS.Add(a) else CS.Add(b) end
  end)
end

-- A FontString in ChatFontNormal, never shown. Its metrics are in its own font
-- size and before the UI scale (emulator 2026-12-05: size 24, 24.4 per line,
-- while the chat's size 21 draws lines 18.8 UIParent units apart).
function CS.Ruler(text)
  if not CS.ruler then
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide()
    CS.ruler = holder:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
  end
  if not Call(CS.ruler, "SetText", text) then return 0, 0 end
  local _, width = Call(CS.ruler, "GetStringWidth")
  local _, height = Call(CS.ruler, "GetHeight")
  return tonumber(width) or 0, tonumber(height) or 0
end

function CS.Measure(text)
  local width = CS.Ruler(text)
  return width * CS.factor
end

function CS.Lines(entry)
  if entry.width == CS.width and entry.pitch == CS.pitch then
    return entry.lines
  end
  -- Inline textures show as raw text in a FontString: counted as one square.
  local text, icons = string.gsub(entry.text, "|T.-|t", "")
  local lines = 0
  local part
  for part in string.gfind(text .. "\n", "([^\n]*)\n") do
    local width = CS.Measure(part)
    if lines == 0 then width = width + icons * CS.pitch end
    lines = lines + math.max(math.ceil(width / CS.width), 1)
  end
  entry.lines = math.max(lines, 1)
  entry.width, entry.pitch = CS.width, CS.pitch
  return entry.lines
end

-- Height of the message `i` places before the newest one.
function CS.Height(i)
  local entry = CS.log[table.getn(CS.log) - i]
  return (entry and CS.Lines(entry) or 1) * CS.pitch
end

-- Position: UIParent units scrolled up from the newest line ------------------

function CS.Native()
  local frame = Global("ChatFrame1")
  local _, current = Call(frame, "GetCurrentScroll")
  local _, count = Call(frame, "GetNumMessages")
  return tonumber(current), tonumber(count), frame
end

function CS.Position()
  local current = CS.Native()
  if not current then return 0 end
  -- The client's own jump to the newest line drops the rest.
  if current == 0 and CS.k ~= 0 then CS.f = 0 end
  CS.k = current
  CS.f = math.max(0, math.min(CS.f, CS.Height(current) - 0.01))
  local position = CS.f
  local i
  for i = 0, current - 1 do position = position + CS.Height(i) end
  return position
end

-- The oldest line stops at the top of the screen.
function CS.Max(count)
  local _, height = Call(UIParent, "GetHeight")
  local total = 0
  local i
  for i = 0, count - 1 do total = total + CS.Height(i) end
  return math.max(total - ((tonumber(height) or 0) - (chat.fullBottom or 0)), 0)
end

function CS.SetPosition(position)
  local current, count, frame = CS.Native()
  if not current or not count then return end
  position = math.max(0, math.min(CS.Max(count), position))
  local k, below = 0, 0
  while k < count - 1 and below + CS.Height(k) <= position + 0.001 do
    below = below + CS.Height(k)
    k = k + 1
  end
  if k == 0 then
    if current ~= 0 then Call(frame, "ScrollToBottom") end
  else
    local n
    for n = current + 1, k do Call(frame, "ScrollUp") end
    for n = k + 1, current do Call(frame, "ScrollDown") end
  end
  local now = CS.Native()
  CS.k = now or k
  CS.f = CS.k == k and math.max(position - below, 0) or 0
  CS.Apply()
end

-- Layout -------------------------------------------------------------------

function CS.Above()
  return CS.ABOVE * CS.pitch
end

function CS.Apply()
  if chat.full and math.abs(CS.f - CS.shift) > 0.01 then chat.AnchorFull() end
end

-- The client's "to the newest line" button hangs on the chat: held in place
-- while the chat is lowered.
function CS.HoldButton()
  local button = Global("ChatFrame1BottomButton")
  if not button then return end
  local busy = chat.busy
  chat.busy = true
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
    -8 - chat.FrameGap(), (chat.fullBottom or 0) + 8)
  chat.busy = busy
end

-- The strip under the chat: above its lines, below the input.
function CS.Cover()
  if not CS.cover then
    local cover = CreateFrame("Frame", "UnrealUIMobileChat_cover", UIParent)
    cover:SetFrameStrata(chat.fullStrata)
    local dark = cover:CreateTexture(nil, "BACKGROUND")
    dark:SetTexture("Interface\\Buttons\\WHITE8X8")
    dark:SetVertexColor(0, 0, 0)
    dark:SetAllPoints(cover)
    cover:Hide()
    CS.cover = cover
  end
  return CS.cover
end

function CS.Layout()
  local frame = Global("ChatFrame1")
  local box = Global("ChatFrameEditBox")
  local _, level = Call(frame, "GetFrameLevel")
  level = tonumber(level) or 1
  local cover = CS.Cover()
  cover:SetFrameLevel(level + 2)
  cover:ClearAllPoints()
  cover:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
  cover:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", -chat.RightGap(),
    chat.fullBottom or 0)
  cover:Show()
  local _, own = Call(box, "GetFrameLevel")
  if (tonumber(own) or 0) <= level + 2 then
    CS.boxLevel = CS.boxLevel or own
    Call(box, "SetFrameLevel", level + 4)
  end
end

-- One line and the chat's width, from the chat as it is now.
function CS.Metrics()
  local frame = Global("ChatFrame1")
  local _, _, size = Call(frame, "GetFont")
  local _, scale = Call(frame, "GetEffectiveScale")
  CS.width = chat.PanelWidth() or CS.width
  size, scale = tonumber(size), tonumber(scale)
  if not size or not scale then return end
  local _, one = CS.Ruler("A")
  local _, ten = CS.Ruler("A" .. string.rep(string.char(10) .. "A", 9))
  local _, _, base = Call(CS.ruler, "GetFont")
  base = tonumber(base)
  if not base or base <= 0 or ten <= one then return end
  CS.factor = size / base * scale
  CS.pitch = (ten - one) / 9 * CS.factor
end

-- The input hangs on the chat's bottom edge: its own anchors are raised by what
-- the chat is lowered, and put back as they were once that is nothing.
function CS.HoldBox(shift)
  local box = Global("ChatFrameEditBox")
  if not CS.boxPoints then
    if shift == 0 then return end
    local _, count = Call(box, "GetNumPoints")
    local points = {}
    local n
    for n = 1, tonumber(count) or 0 do
      local ok, point, rel, relPoint, x, y = pcall(box.GetPoint, box, n)
      if ok and rel == Global("ChatFrame1") then
        table.insert(points, { point, rel, relPoint, x, y })
      end
    end
    CS.boxPoints = points
  end
  local rect = chat.Rect(box)
  local r = rect and rect.r or 1
  local n, p
  for n = 1, table.getn(CS.boxPoints) do
    p = CS.boxPoints[n]
    Call(box, "SetPoint", p[1], p[2], p[3], p[4], p[5] + shift / r)
  end
  if shift == 0 then CS.boxPoints = nil end
end

-- Opening and closing ------------------------------------------------------

function CS.Begin()
  CS.Metrics()
  CS.k, CS.f, CS.shift = 0, 0, 0
  if CS.scroller then CS.scroller:Stop() end
end

function CS.End()
  CS.k, CS.f, CS.shift = 0, 0, 0
  if CS.scroller then CS.scroller:Stop() end
  CS.HoldBox(0)
  if CS.cover then CS.cover:Hide() end
  if CS.boxLevel then
    Call(Global("ChatFrameEditBox"), "SetFrameLevel", CS.boxLevel)
    CS.boxLevel = nil
  end
  local frame = Global("ChatFrame1")
  Call(frame, "ScrollToBottom")
  if type(ChatMobile_PlaceBottomButton) == "function" then
    pcall(ChatMobile_PlaceBottomButton, frame)
  end
end

-- Touch --------------------------------------------------------------------

-- A touch on the chat itself: above the input, off its buttons and menus.
function CS.Over(x, y)
  local _, scale = Call(UIParent, "GetEffectiveScale")
  if not chat.full or not tonumber(scale) then return false end
  if y <= (chat.fullBottom or 0) * scale then return false end
  if x > (chat.PanelWidth() or 100000) then return false end
  local SC = M.scroll
  if SC.Over(chat.buttons and chat.buttons.close, x, y)
    or SC.Over(chat.buttons and chat.buttons.collapse, x, y)
    or SC.Over(Global("ChatFrame1BottomButton"), x, y)
    or (chat.tabs and chat.tabs.Over(x, y)) then return false end
  local n
  for n = 1, table.getn(CS.menus) do
    local _, shown = Call(Global(CS.menus[n]), "IsVisible")
    if shown and shown ~= 0 then return false end
  end
  return true
end

-- Every frame while the chat is full screen. The scroller counts up as the
-- finger goes up, towards the newest line: the negated position.
function CS.Step()
  if not M.scroll then return end
  if not CS.scroller then
    CS.scroller = M.scroll.New({
      over = CS.Over,
      pixels = function()
        local _, scale = Call(UIParent, "GetEffectiveScale")
        return tonumber(scale)
      end,
      get = function() return -CS.Position() end,
      set = function(offset) CS.SetPosition(-offset) end,
    })
  end
  CS.scroller:Step()
  CS.Position()
  CS.Apply()
end

CS.Hook()
