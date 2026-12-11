-- unrealUI :: mobile/chatlayout.lua
--
-- Mobile client: the chat in Edit Mode (user request 2026-12-07). An addon
-- anchor stands for ChatFrame1: it can be dragged and resized from a grip on
-- its bottom right corner, and its panel has a text size. The chat has no
-- scale option and stays at 100% (user request 2026-12-07).
--
-- Until the anchor is first moved or resized it follows the chat, which keeps
-- mobile/chat.lua's own placement over the spell page arc. Once placed, the
-- chat is put on the anchor (chat.PlaceUser) with its button row under it.
-- Edit Mode's Reset puts the chat back where it was (chat.ResetPlace).
--
-- Size and text size are kept in the profile (U.ModuleConfig "mobileChat"),
-- the anchor's own units; the place is core/mover.lua's.
--
-- The grip is read from the cursor: a moving touch sends no press to any
-- frame (knowledge.json / mobile.touch_drag_no_mouse_events), as for the
-- anchors' own drag (core/mover.lua touchDrag). A touch that starts on the
-- grip is claimed from that drag (U.AddMoverTouchClaim).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local chat = M.chat
if not chat then return end

local CL = {
  ID = "chat",
  MIN_WIDTH = 200, MIN_HEIGHT = 80,   -- UIParent units
  GRIP = 36, GRIP_SLOP = 10,          -- UIParent units
  TEXT_MIN = 10, TEXT_MAX = 28,
  GAP = 0.2, JUMP = 200,              -- touch rest (s), new touch (units)
  FOLLOW = 0.25,                      -- s between follows outside Edit Mode
}
chat.layout = CL

M.AddStrings("enUS", { CHAT_LAYOUT_LABEL = "Chat", CHAT_LAYOUT_TEXT = "Text size" })
M.AddStrings("frFR", { CHAT_LAYOUT_LABEL = "Chat", CHAT_LAYOUT_TEXT = "Taille du texte" })
M.AddStrings("ruRU", { CHAT_LAYOUT_LABEL = "Чат", CHAT_LAYOUT_TEXT = "Размер текста" })
M.AddStrings("zhCN", { CHAT_LAYOUT_LABEL = "聊天", CHAT_LAYOUT_TEXT = "文字大小" })

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function CL.Config()
  if not U.db then return {} end
  return U.ModuleConfig("mobileChat")
end

function CL.UiScale()
  local ok, unit = pcall(UIParent.GetEffectiveScale, UIParent)
  unit = ok and tonumber(unit) or nil
  if not unit or unit <= 0 then return 1 end
  return unit
end

-- Placed: moved or resized once, or being dragged or resized now.
function CL.Placed()
  if not CL.entry then return false end
  if CL.resizing or CL.entry.dragging then return true end
  return U.GetPosition(CL.ID) ~= nil
end

-- The anchor in UIParent units (chat.Rect).
function CL.Rect()
  local rect = chat.Rect(CL.anchor)
  if not rect or rect.width < 1 or rect.height < 1 then return nil end
  return rect
end

-- Text size --------------------------------------------------------------------

function CL.TextSize()
  if CL.previewText then return CL.previewText end
  return tonumber(CL.Config().textSize)
end

function CL.CurrentTextSize()
  local size = CL.TextSize() or chat.textSize[1]
  if not size and chat.textBase[1] then size = chat.textBase[1] + chat.textBonus end
  size = math.floor((tonumber(size) or 17) + 0.5)
  return math.max(CL.TEXT_MIN, math.min(CL.TEXT_MAX, size))
end

function CL.SetTextSize(value, preview)
  value = tonumber(value)
  if not value then return end
  value = math.max(CL.TEXT_MIN, math.min(CL.TEXT_MAX, math.floor(value + 0.5)))
  if preview then
    CL.previewText = value
  else
    CL.previewText = nil
    CL.Config().textSize = value
  end
  chat.TextStyle()
end

-- Anchor -------------------------------------------------------------------------

-- Unplaced, the anchor covers the chat wherever mobile/chat.lua put it, and
-- that place is kept for Edit Mode's Reset (chat.ResetPlace).
function CL.Follow()
  if chat.full or chat.InputOpen() then return end
  local rect = chat.Rect(Global("ChatFrame1"))
  local own = chat.Rect(CL.anchor)
  if not rect or not own then return end
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  UnrealUIMobileDB.chatAuto = { left = rect.left, bottom = rect.bottom,
    width = rect.width, height = rect.height }
  if math.abs(own.left - rect.left) <= 0.5 and math.abs(own.bottom - rect.bottom) <= 0.5
      and math.abs(own.width - rect.width) <= 0.5
      and math.abs(own.height - rect.height) <= 0.5 then
    return
  end
  local r = own.r
  CL.anchor:ClearAllPoints()
  CL.anchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left / r, rect.bottom / r)
  CL.anchor:SetWidth(rect.width / r)
  CL.anchor:SetHeight(rect.height / r)
  if U.IsUnlocked() and type(U.RefreshMoverOutline) == "function" then
    U.RefreshMoverOutline(CL.ID)
  end
end

-- A place made by a drag keeps the size the anchor had then.
function CL.KeepSize()
  local config = CL.Config()
  if tonumber(config.width) and tonumber(config.height) then return end
  local okW, width = pcall(CL.anchor.GetWidth, CL.anchor)
  local okH, height = pcall(CL.anchor.GetHeight, CL.anchor)
  width, height = okW and tonumber(width), okH and tonumber(height)
  if width and height and width > 1 and height > 1 then
    config.width, config.height = width, height
  end
end

function CL.Reset()
  local config = CL.Config()
  config.width, config.height = nil, nil
  CL.resizing = nil
  chat.ResetPlace()
  CL.Follow()
  return true
end

-- Panel ---------------------------------------------------------------------------

-- Drawn by mobile/editmode.lua from these controls. "Full screen chat" is the
-- Settings window's option (mobile/settingsdata.lua), here too (user request
-- 2026-12-11).
function CL.BuildPanel(frame, contentTop, contentWidth)
  local full = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileChatFull",
    text = M.L("SET_CHAT_FULL"),
    hint = M.L("SET_CHAT_FULL_HINT"), card = true,
    value = chat.FullEnabled(),
    onChange = function(value) chat.SetFullEnabled(value) end,
  })
  full.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  local slider = U.CreateSlider(frame, {
    name = "UnrealUIMobileChatTextSize",
    text = M.L("CHAT_LAYOUT_TEXT"),
    width = contentWidth, boxWidth = 60,
    min = CL.TEXT_MIN, max = CL.TEXT_MAX, step = 1,
    value = CL.CurrentTextSize(),
    onInput = function(value) CL.SetTextSize(value, true) end,
    onChange = function(value) CL.SetTextSize(value) end,
  })
  slider.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop - 24 - 18)
  return { full, slider }, function()
    full.SetValue(chat.FullEnabled())
    slider.SetValue(CL.CurrentTextSize())
  end
end

-- Resize grip ------------------------------------------------------------------

function CL.Grip()
  if CL.grip then return CL.grip end
  local grip = CreateFrame("Button", "UnrealUIMobileChatResizeGrip", UIParent)
  grip:SetFrameStrata("HIGH")
  grip:SetFrameLevel(60)
  grip:SetWidth(CL.GRIP)
  grip:SetHeight(CL.GRIP)
  grip:SetPoint("BOTTOMRIGHT", CL.anchor, "BOTTOMRIGHT", 0, 0)
  pcall(grip.EnableMouse, grip, true)   -- a tap on it reaches nothing under it
  local icon = grip:CreateTexture(nil, "OVERLAY")
  icon:SetTexture(U.media.texture.chatResizeGrip)
  icon:SetAllPoints(grip)
  grip:Hide()
  CL.grip = grip
  return grip
end

-- A screen point (GetCursorPosition) on the grip, with some slop.
function CL.OverGrip(x, y)
  local grip = CL.grip
  local shown = grip and grip:IsShown()
  local rect = shown and chat.Rect(grip)
  if not rect then return false end
  local editor = U.MobileEditor
  if editor and editor.Covers and editor.Covers(x, y) then return false end
  local unit = CL.UiScale()
  x, y = x / unit, y / unit
  local slop = CL.GRIP_SLOP
  return x >= rect.left - slop and x <= rect.left + rect.width + slop
    and y >= rect.bottom - slop and y <= rect.bottom + rect.height + slop
end

function CL.BeginResize(x, y)
  local rect = CL.Rect()
  if not rect then return end
  CL.resizing = { x = x, y = y, left = rect.left, top = rect.bottom + rect.height,
    width = rect.width, height = rect.height, r = rect.r }
end

-- The top left corner stays; the bottom right one follows the finger.
function CL.Resize(x, y)
  local s = CL.resizing
  local unit = CL.UiScale()
  local width = math.max(CL.MIN_WIDTH, s.width + (x - s.x) / unit)
  local height = math.max(CL.MIN_HEIGHT, s.height + (s.y - y) / unit)
  width = math.min(width, U.UILayoutWidth() - s.left)
  height = math.min(height, s.top)
  CL.anchor:ClearAllPoints()
  CL.anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.left / s.r, s.top / s.r)
  CL.anchor:SetWidth(width / s.r)
  CL.anchor:SetHeight(height / s.r)
  s.changed = true
  if type(U.RefreshMoverOutline) == "function" then U.RefreshMoverOutline(CL.ID) end
end

-- Stored as the mover stores a place, own units, from the bottom left corner:
-- UIParent:GetHeight is not in layout units on mobile (quickactions.lua
-- qa.ScreenHeight), and a TOPLEFT offset taken from it put the chat higher on
-- release (user report 2026-12-07). The edges chat.Rect reads need no height.
function CL.EndResize()
  local s = CL.resizing
  CL.resizing = nil
  if not s or not s.changed then return end
  local rect = CL.Rect()
  if not rect then return end
  local config = CL.Config()
  config.width, config.height = rect.width / rect.r, rect.height / rect.r
  U.SavePosition(CL.ID, "BOTTOMLEFT", "BOTTOMLEFT", rect.left / rect.r,
    rect.bottom / rect.r)
  if type(U.ReapplyMoverPosition) == "function" then U.ReapplyMoverPosition(CL.anchor) end
end

-- A move after a rest, or a jump, is a new touch (core/mover.lua touchDrag).
function CL.StepTouch()
  local cursor = Global("GetCursorPosition")
  if type(cursor) ~= "function" then return end
  local ok, x, y = pcall(cursor)
  x, y = tonumber(x), tonumber(y)
  if not ok or not x or not y then return end
  if not CL.tx then
    CL.tx, CL.ty = x, y
    return
  end
  local now = GetTime()
  local rested = not CL.tat or now - CL.tat > CL.GAP
  if x == CL.tx and y == CL.ty then
    if rested and CL.resizing then CL.EndResize() end
    return
  end
  local jump = CL.JUMP * CL.UiScale()
  local fresh = rested or math.abs(x - CL.tx) > jump or math.abs(y - CL.ty) > jump
  CL.tx, CL.ty, CL.tat = x, y, now
  if fresh then
    if CL.resizing then CL.EndResize() end
    if CL.OverGrip(x, y) then CL.BeginResize(x, y) end
    return
  end
  if CL.resizing then CL.Resize(x, y) end
end

-- Driver ---------------------------------------------------------------------------

function CL.Register()
  if CL.entry or not U.db or type(U.RegisterMover) ~= "function" then return end
  CL.done = true
  local config = CL.Config()
  if U.GetPosition(CL.ID) and tonumber(config.width) and tonumber(config.height) then
    CL.anchor:SetWidth(config.width)
    CL.anchor:SetHeight(config.height)
  else
    CL.Follow()
  end
  CL.entry = U.RegisterMover(CL.ID, CL.anchor, {
    label = M.L("CHAT_LAYOUT_LABEL"),
  })
  if not CL.entry then return end
  if type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel(CL.ID, {
      name = "UnrealUIMobileChatMoverSettings",
      width = 280 + U.MoverPanelPad() * 2,
      height = 80 + 24 + 18,
      build = CL.BuildPanel,
      title = function() return M.L("CHAT_LAYOUT_LABEL") end,
    })
  end
  if type(U.OnPositionReset) == "function" then U.OnPositionReset(CL.Reset) end
  if type(U.AddMoverTouchClaim) == "function" then
    U.AddMoverTouchClaim(function(x, y) return CL.OverGrip(x, y) end)
  end
  CL.Grip()
  chat.TextStyle()
end

function CL.Tick()
  if not CL.done then CL.Register() end
  if not CL.entry then return end
  local unlocked = U.IsUnlocked()
  local grip = CL.grip
  if grip then
    local shown = grip:IsShown() and true or false
    if unlocked ~= shown then
      if unlocked then grip:Show() else grip:Hide() end
    end
  end
  if unlocked then
    CL.StepTouch()
  elseif CL.resizing then
    CL.EndResize()
  end
  if CL.Placed() then
    if U.GetPosition(CL.ID) then CL.KeepSize() end
    if unlocked then chat.PlaceUser(Global("ChatFrame1")) end
  elseif unlocked or GetTime() - (CL.followedAt or 0) >= CL.FOLLOW then
    CL.followedAt = GetTime()
    CL.Follow()
  end
end

-- Low strata, never drawn: only Edit Mode's handle shows it.
CL.anchor = CreateFrame("Frame", "UnrealUIMobileChatAnchor", UIParent)
CL.anchor:SetFrameStrata("LOW")
CL.anchor:SetWidth(1)
CL.anchor:SetHeight(1)
CL.anchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)

CL.driver = CreateFrame("Frame")
CL.driver:SetScript("OnUpdate", function()
  local ok, err = pcall(CL.Tick)
  if not ok and not CL.failed then
    CL.failed = true
    U.Error("mobile chat layout: " .. tostring(err))
  end
end)
