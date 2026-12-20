-- unrealUI :: modules/chat.lua
--
-- Adds one explicit resize grip to the primary native chat window, and an
-- opt-in switch that takes the drop shadow off the chat text. Chat tabs,
-- channels, message handling and drawing remain owned by the client.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI
local M = U.media

local Chat = U.RegisterModule("chat")

local GRIP_SIZE = 20
local MIN_WIDTH = 180
local MIN_HEIGHT = 70
local LIVE_UPDATE_ID = "chat.resize.live"
local LOCK_UPDATE_ID = "chat.resize.lock"
local POSITION_UPDATE_ID = "chat.position.sync"
local POSITION_INTERVAL = 0.15
local RESTORE_PASSES = 8
local DRIFT_EPSILON = 1
local ALPHA_EPSILON = 0.01
-- Consecutive corrections tolerated before the enforcement gives up. At the
-- position interval this is a few seconds of an unbroken fight with another
-- owner, which no legitimate late layout produces.
local ENFORCE_LIMIT = 40

local frame, grip, config
local dragging = false
local startFrameWidth, startFrameHeight, startFrameLeft, startFrameBottom
local startGripLeft, startGripBottom
local lastGripLeft, lastGripBottom
local lastGripShown
local lastSavedWidth, lastSavedHeight, lastSavedLeft, lastSavedBottom
local restorePasses = 0
local positionWasUnlocked = false
local enforceRuns = 0
local enforceStopped = false
local shadowFonts = {}
local shadowTouched = false
local shadowReport = { bound = false, applied = false }
local chatBackground = {
  alpha = 0.25,
  hoverAlpha = 0.5,
  update = "chat.background",
  records = {},
}

-- Runs every frame for the chat background hover test, so it avoids the
-- client's Lua type() wrapper (lua.type_is_client_lua_wrapper): a widget
-- getter is a function when present, and tonumber is the C builtin.
local function ReadNumber(object, method)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, value = pcall(fn, object)
  if ok then return tonumber(value) end
  return nil
end

local function Clamp(value, minimum, maximum)
  if value < minimum then return minimum end
  if value > maximum then return maximum end
  return value
end

local function LayoutSizeFor(target)
  local ratio = 1
  local frameScale = ReadNumber(target, "GetEffectiveScale")
  local uiScale = ReadNumber(UIParent, "GetEffectiveScale")
  if frameScale and frameScale > 0 and uiScale and uiScale > 0 then
    ratio = frameScale / uiScale
  end
  return U.UILayoutWidth() / ratio, U.UILayoutHeight() / ratio
end

-- The highest the chat's top edge may reach, in the chat's own units: the
-- screen top less the General tab, which sits above the chat (user report
-- 2026-12-06: a tall chat pushed its tab off the screen).
local TAB_HEIGHT = 32
local TOP_GAP = 4

local function TopLimit()
  local _, layoutHeight = LayoutSizeFor(frame)
  local tab = _G["ChatFrame1Tab"]
  local tabHeight = ReadNumber(tab, "GetHeight")
  if not tabHeight or tabHeight <= 0 then tabHeight = TAB_HEIGHT end
  local limit = layoutHeight - tabHeight - TOP_GAP
  if limit < MIN_HEIGHT then limit = MIN_HEIGHT end
  return limit
end

local function AnchorGrip()
  if not grip or not frame then return end
  grip:ClearAllPoints()
  grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
end

-- chat.lock_state_detection.v1 (SUPPORTED, BEHAVIOR_VERIFIED): the native
-- field is numeric 1 while General is locked and nil while it is unlocked.
-- ChatFrame1.locked stayed nil in both states and FCF_IsLocked was unavailable,
-- so neither is used as a fallback.
local function ChatIsLocked()
  if not frame then return true end
  -- A plain field read on the frame table; no closure on this 0.1s path.
  return frame.isLocked == 1
end

local function ChatIsVisible()
  if not frame or type(frame.IsVisible) ~= "function" then return true end
  local ok, visible = pcall(frame.IsVisible, frame)
  if not ok then return true end
  return visible and true or false
end

local function SetGripShown(show)
  if not grip then return end
  show = show and true or false
  if show == lastGripShown then return end
  lastGripShown = show

  -- rendering.parent_alpha_not_propagated: toggle the texture explicitly with
  -- its Button instead of trusting child visibility to follow the parent.
  if show then
    grip:Show()
    if grip.icon then grip.icon:Show() end
  else
    if grip.icon then grip.icon:Hide() end
    grip:Hide()
  end
end

local function UpdateLockVisibility()
  if U.PerfDisabled and U.PerfDisabled("chat") then return end

  -- A menu cannot normally change the lock during a drag. If it somehow does,
  -- finish the current interaction first rather than hiding its active Button.
  if dragging then return end
  SetGripShown(not ChatIsLocked() and ChatIsVisible())
end

local function SaveGeometry(width, height, left, bottom)
  if not config then return end
  width = U.Round(width)
  height = U.Round(height)
  left = U.Round(left)
  bottom = U.Round(bottom)

  if config.resized and width == lastSavedWidth and
     height == lastSavedHeight and left == lastSavedLeft and
     bottom == lastSavedBottom then
    return
  end

  config.resized = true
  config.width = width
  config.height = height
  config.left = left
  config.bottom = bottom
  lastSavedWidth, lastSavedHeight = width, height
  lastSavedLeft, lastSavedBottom = left, bottom
  -- A fresh placement is a new target, so an enforcement that had given up
  -- gets to try again.
  enforceRuns = 0
  enforceStopped = false
end

local function ApplyFrameGeometry(width, height, left, bottom)
  if not frame then return false end

  return pcall(function()
    frame:SetWidth(width)
    frame:SetHeight(height)
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
  end)
end

local function ApplyGeometry(width, height, left, bottom)
  local ok = ApplyFrameGeometry(width, height, left, bottom)
  -- Re-anchoring a frame during StartMoving breaks the native drag on this
  -- client. The live path therefore updates only the chat; the grip is put
  -- back into its corner after StopMovingOrSizing.
  if ok and not dragging then AnchorGrip() end
  return ok
end

-- The stored geometry clamped to the current screen, or nil while nothing has
-- been placed yet.
local function SavedGeometry()
  if not config or not config.resized then return nil end

  local width = tonumber(config.width)
  local height = tonumber(config.height)
  local left = tonumber(config.left)
  local bottom = tonumber(config.bottom)
  if not (width and height and left and bottom) then return nil end

  local layoutWidth = LayoutSizeFor(frame)
  local limit = TopLimit()
  width = Clamp(width, MIN_WIDTH, layoutWidth - left)
  height = Clamp(height, MIN_HEIGHT, limit)
  bottom = Clamp(bottom, 0, limit - height)
  return width, height, left, bottom
end

local function RestoreSavedGeometry()
  local width, height, left, bottom = SavedGeometry()
  if not width then return end
  ApplyGeometry(width, height, left, bottom)
end

-- frames.extra_anchor_point_survives_addon_setpoint (USER_CONFIRMED_INGAME):
-- a native frame this addon re-anchors can end up carrying a second anchor
-- point that actually places it while GetPoint(1) still reads back as ours, so
-- the point count is tested first and any count other than one counts as drift
-- by itself. The rect comparison is what catches the client's own late chat
-- layout writing a different corner or size.
local function GeometryDrifted(width, height, left, bottom)
  local okCount, count = pcall(frame.GetNumPoints, frame)
  if okCount and tonumber(count) and tonumber(count) ~= 1 then return true end

  local currentWidth = ReadNumber(frame, "GetWidth")
  local currentHeight = ReadNumber(frame, "GetHeight")
  local currentLeft = ReadNumber(frame, "GetLeft")
  local currentBottom = ReadNumber(frame, "GetBottom")
  if not (currentWidth and currentHeight and currentLeft and currentBottom) then
    return false
  end

  if math.abs(currentWidth - width) > DRIFT_EPSILON then return true end
  if math.abs(currentHeight - height) > DRIFT_EPSILON then return true end
  if math.abs(currentLeft - left) > DRIFT_EPSILON then return true end
  if math.abs(currentBottom - bottom) > DRIFT_EPSILON then return true end
  return false
end

-- Put the chat back on its saved geometry whenever something else has moved or
-- resized it. This only runs while the chat is locked, where the resize grip is
-- hidden and native tab dragging is unavailable, so any difference from the
-- stored numbers is the client's own layout rather than the player.
local function EnforceSavedGeometry()
  if enforceStopped or not frame then return end

  local width, height, left, bottom = SavedGeometry()
  if not width then return end

  if not GeometryDrifted(width, height, left, bottom) then
    enforceRuns = 0
    return
  end

  ApplyGeometry(width, height, left, bottom)
  enforceRuns = enforceRuns + 1
  if enforceRuns >= ENFORCE_LIMIT then
    -- Another owner is rewriting the chat on every pass. Stand down rather
    -- than flicker the frame between two placements for the whole session.
    enforceStopped = true
    U.Debug("chat position: stopped re-applying the saved geometry; " ..
            "something keeps moving the chat back")
  end
end

-- The client lays the chat out again as each message arrives (user report
-- 2026-12-17: it flashed between its place and ours; fixed on mobile first,
-- mobile/chat.lua). The 0.15s poll alone leaves the native place on screen
-- until the next pass, so our place is put back inside the client's own
-- SetPoint / SetWidth / SetHeight call, before the frame is drawn.
local HOOK_METHODS = { "SetPoint", "SetWidth", "SetHeight", "SetAllPoints" }
local holding = false

local function OnClientLayout()
  if holding or dragging or enforceStopped or not frame then return end
  if U.PerfDisabled and U.PerfDisabled("chat") then return end
  -- Unlocked, native tab dragging owns the frame.
  if not ChatIsLocked() then return end

  local width, height, left, bottom = SavedGeometry()
  if not width then return end
  if not GeometryDrifted(width, height, left, bottom) then return end

  -- Our own SetPoint / SetWidth / SetHeight come back through these hooks.
  holding = true
  ApplyGeometry(width, height, left, bottom)
  holding = false
end

local function HookClientLayout()
  if not frame or frame.unrealUIHeld or type(hooksecurefunc) ~= "function" then
    return
  end
  frame.unrealUIHeld = true
  for i = 1, #HOOK_METHODS do
    if frame[HOOK_METHODS[i]] then
      pcall(hooksecurefunc, frame, HOOK_METHODS[i], OnClientLayout)
    end
  end
end

local function CaptureCurrentGeometry()
  if dragging or not frame then return false end

  local width = ReadNumber(frame, "GetWidth")
  local height = ReadNumber(frame, "GetHeight")
  local left = ReadNumber(frame, "GetLeft")
  local bottom = ReadNumber(frame, "GetBottom")
  if not (width and height and left and bottom) then return false end

  SaveGeometry(width, height, left, bottom)
  return true
end

local function UpdatePositionPersistence()
  -- The native chat performs late layout work during reload, and it is not
  -- confined to the first second after login: with a single bounded restore
  -- window, any later native placement stood for the rest of the session,
  -- which is why the chat did not keep a custom position across a reload. The
  -- window now only suppresses capturing, so a late default layout cannot
  -- overwrite the correct SavedVariables values in memory; the saved geometry
  -- itself is re-applied for as long as the chat stays locked.
  if restorePasses > 0 then
    restorePasses = restorePasses - 1
    EnforceSavedGeometry()
    positionWasUnlocked = not ChatIsLocked()
    return
  end

  local unlocked = not ChatIsLocked()
  if unlocked and ChatIsVisible() then
    -- While unlocked, native tab dragging owns the frame. Polling only reads
    -- its resulting geometry and stores numbers; it never re-anchors the chat.
    CaptureCurrentGeometry()
  else
    if positionWasUnlocked then
      -- Capture once more on the unlocked -> locked transition so a quick lock
      -- immediately after dropping cannot miss the final position.
      CaptureCurrentGeometry()
    end
    EnforceSavedGeometry()
  end
  positionWasUnlocked = unlocked
end

local function ResetGripAfterFailure(message)
  U.UnregisterUpdate(LIVE_UPDATE_ID)
  dragging = false
  pcall(grip.StopMovingOrSizing, grip)
  AnchorGrip()
  U.Error("chat resize: " .. message)
end

local function GeometryAtGrip(gripLeft, gripBottom)
  local deltaX = gripLeft - startGripLeft
  local deltaY = gripBottom - startGripBottom
  local fixedTop = math.min(startFrameBottom + startFrameHeight, TopLimit())

  local layoutWidth = LayoutSizeFor(frame)
  local maxWidth = layoutWidth - startFrameLeft
  local maxHeight = fixedTop
  if maxWidth < MIN_WIDTH then maxWidth = MIN_WIDTH end
  if maxHeight < MIN_HEIGHT then maxHeight = MIN_HEIGHT end

  local width = Clamp(startFrameWidth + deltaX, MIN_WIDTH, maxWidth)
  -- The grip is on the lower edge, so dragging downward increases height while
  -- the chat's top-left corner stays fixed.
  local height = Clamp(startFrameHeight - deltaY, MIN_HEIGHT, maxHeight)
  local bottom = fixedTop - height
  return width, height, startFrameLeft, bottom
end

local function UpdateLiveGeometry()
  if U.PerfDisabled and U.PerfDisabled("chat") then return end

  if not dragging then return end

  local gripLeft = ReadNumber(grip, "GetLeft")
  local gripBottom = ReadNumber(grip, "GetBottom")
  if not (gripLeft and gripBottom) then return end
  if gripLeft == lastGripLeft and gripBottom == lastGripBottom then return end

  lastGripLeft, lastGripBottom = gripLeft, gripBottom
  local width, height, left, bottom = GeometryAtGrip(gripLeft, gripBottom)
  if not ApplyFrameGeometry(width, height, left, bottom) then
    ResetGripAfterFailure("the native chat frame rejected live resizing")
  end
end

local function StartResize()
  startFrameWidth = ReadNumber(frame, "GetWidth")
  startFrameHeight = ReadNumber(frame, "GetHeight")
  startFrameLeft = ReadNumber(frame, "GetLeft")
  startFrameBottom = ReadNumber(frame, "GetBottom")
  if not (startFrameWidth and startFrameHeight and startFrameLeft and
          startFrameBottom) then
    ResetGripAfterFailure("could not read the chat geometry")
    return
  end

  if not pcall(grip.SetMovable, grip, true) then
    ResetGripAfterFailure("the corner grip could not be made draggable")
    return
  end

  -- frames.movable_drag_requires_button_handle: this client needs the same
  -- throwaway move/stop pair used by unrealUI's mover before a real drag.
  if pcall(grip.StartMoving, grip) then
    pcall(grip.StopMovingOrSizing, grip)
  end

  startGripLeft = ReadNumber(grip, "GetLeft")
  startGripBottom = ReadNumber(grip, "GetBottom")
  if not (startGripLeft and startGripBottom) then
    ResetGripAfterFailure("could not read the corner grip position")
    return
  end

  if not pcall(grip.StartMoving, grip) then
    ResetGripAfterFailure("the corner grip did not start dragging")
    return
  end

  dragging = true
  lastGripLeft, lastGripBottom = startGripLeft, startGripBottom
  U.RegisterUpdate(LIVE_UPDATE_ID, 0, UpdateLiveGeometry)
end

local function StopResize()
  U.UnregisterUpdate(LIVE_UPDATE_ID)
  if not dragging then
    AnchorGrip()
    return
  end
  dragging = false

  pcall(grip.StopMovingOrSizing, grip)

  local finalLeft = ReadNumber(grip, "GetLeft")
  local finalBottom = ReadNumber(grip, "GetBottom")
  if not (finalLeft and finalBottom) then
    ResetGripAfterFailure("could not read the dropped corner position")
    return
  end

  local width, height, left, bottom = GeometryAtGrip(finalLeft, finalBottom)

  -- chat.chatframe1_resize.v1 (SUPPORTED, BEHAVIOR_VERIFIED) measured this
  -- exact native frame accepting SetWidth/SetHeight and reading both values
  -- back, then restoring its original dimensions.
  if not ApplyGeometry(width, height, left, bottom) then
    ResetGripAfterFailure("the native chat frame rejected its new size")
    return
  end

  SaveGeometry(width, height, left, bottom)
end

local function CreateGrip()
  grip = CreateFrame("Button", "UnrealUIChatResizeGrip", frame)
  grip:Hide()
  grip:SetWidth(GRIP_SIZE)
  grip:SetHeight(GRIP_SIZE)
  grip:RegisterForDrag("LeftButton")
  pcall(grip.EnableMouse, grip, true)

  local level = ReadNumber(frame, "GetFrameLevel")
  if level then pcall(grip.SetFrameLevel, grip, level + 10) end

  local icon = grip:CreateTexture(nil, "ARTWORK")
  local textureOk = pcall(icon.SetTexture, icon, M.texture.chatResizeGrip)
  icon:SetAllPoints(grip)
  grip.icon = icon
  icon:Hide()
  if not textureOk then
    U.Error("chat resize: the bundled grip texture could not be loaded")
  end

  grip:SetScript("OnDragStart", StartResize)
  grip:SetScript("OnDragStop", StopResize)

  AnchorGrip()
end

-- ---------------------------------------------------------------------------
-- Chat text shadow
--
-- chat.native_private_font_removes_shadow: native probe v2 + user screenshot
-- verified SetFont(stock path, measured size), an owned FontString bound to
-- that private Font, SetTextColor(1,1,1), then ChatFrame1:SetFontObject(font).
-- White initialization is essential: a fresh Font otherwise makes new
-- default-color messages dark. Explicit message colors remain intact.
-- The same class/sequence is used on ChatFrame2; its visual result is pending.
-- No shadow setters, native region walks, message hooks or font polling.
-- Native chat has no GetFontObject, so disabling defers restoration to reload.
-- ---------------------------------------------------------------------------

local function BoundFontName(region)
  if not region or type(region.GetFontObject) ~= "function" then return nil end

  local ok, object = pcall(region.GetFontObject, region)
  if not ok or not object or type(object.GetName) ~= "function" then
    return nil
  end

  local nameOk, name = pcall(object.GetName, object)
  if not nameOk or type(name) ~= "string" then return nil end
  return name
end

local function ChatShadowFont(chat, index)
  local cached = shadowFonts[index]
  if cached then return cached.ready and cached.font or nil end
  local ok, _, size = pcall(function() return chat:GetFont() end)
  if not ok or type(size) ~= "number" or size <= 0 then return nil end
  -- Retain only owned objects, never a client-owned message region.
  local record = {}
  shadowFonts[index] = record
  local created = pcall(function()
    local name = "UnrealUIChatNoShadowFont" .. index
    record.font = CreateFont(name)
    record.font:SetFont("Fonts\\FRIZQT__.TTF", size)
    -- Messages printed without a colour (other addons, channel notices) take
    -- the Font's own colour, which starts black. The proxy step below did not
    -- reliably whiten it in game (2026-11-26), so set it on the Font itself
    -- where the method exists; Font:SetTextColor is not documented here.
    if type(record.font.SetTextColor) == "function" then
      pcall(record.font.SetTextColor, record.font, 1, 1, 1)
    end
    record.holder = CreateFrame("Frame", nil, UIParent)
    record.holder:Hide()
    record.proxy = record.holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    record.proxy:SetFontObject(record.font)
    if BoundFontName(record.proxy) ~= name then return end
    record.proxy:SetTextColor(1, 1, 1)
    record.proxy:SetText("AaBb 123")
    local width = record.proxy:GetStringWidth()
    record.ready = type(width) == "number" and width > 0
  end)
  if not created or not record.ready then return nil end
  return record.font
end

-- Is the cursor inside this chat frame?
--
-- GetMouseFocus reports <none> on this client (core/commands.lua records the
-- 8s hover watch that found it useless), and the chat frames are client-owned,
-- so no OnEnter/OnLeave script may be taken from them. The cursor rectangle
-- test is the same GetCursorPosition/GetEffectiveScale pattern the world map
-- and minimap already rely on. An unreadable rect answers "not hovered", which
-- simply leaves the background at its idle opacity.
local function CursorOverFrame(frame, cursorX, cursorY)
  if not cursorX or not cursorY then return false end

  local scale = ReadNumber(frame, "GetEffectiveScale")
  if not scale or scale <= 0 then return false end

  local left = ReadNumber(frame, "GetLeft")
  local bottom = ReadNumber(frame, "GetBottom")
  local width = ReadNumber(frame, "GetWidth")
  local height = ReadNumber(frame, "GetHeight")
  if not (left and bottom and width and height) then return false end
  if width <= 0 or height <= 0 then return false end

  local x, y = cursorX / scale, cursorY / scale
  return x >= left and x <= left + width and y >= bottom and y <= bottom + height
end

local function CursorPoint()
  if not GetCursorPosition then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok then return nil end
  return tonumber(x), tonumber(y)
end

chatBackground.CHAT_NAMES = { "ChatFrame1", "ChatFrame2" }
chatBackground.TEXTURE_NAMES = { "ChatFrame1Background", "ChatFrame2Background" }

-- One chat frame's pass. A named function rather than a closure built inside
-- the per-frame loop, which left garbage behind on every rendered frame.
function chatBackground.Step(i, chat, cursorX, cursorY)
  local record = chatBackground.records[i]
  if not record then
    record = {}
    chatBackground.records[i] = record
  end
  local target = chatBackground.alpha
  if CursorOverFrame(chat, cursorX, cursorY) then
    target = chatBackground.hoverAlpha
  end
  local texture = U.G(chatBackground.TEXTURE_NAMES[i])
  if texture and texture.SetAlpha and texture.Show then
    if not record.native then
      record.alpha = ReadNumber(texture, "GetAlpha")
      local ok, shown = pcall(texture.IsShown, texture)
      if ok then record.shown = shown and shown ~= 0 and true or false end
      record.native = true
    end
    if record.owned and record.ownedShown ~= false then
      record.ownedShown = false
      record.owned:Hide()
    end
  else
    if not record.owned then
      record.owned = chat:CreateTexture(nil, "BACKGROUND")
      record.owned:SetTexture(M.texture.plain)
      record.owned:SetVertexColor(0, 0, 0, 1)
      record.owned:SetAllPoints(chat)
    end
    record.ownedShown = nil
    texture = record.owned
  end
  -- Compared with a tolerance because the native fade animates: an
  -- exact test would re-set the alpha on every frame of it.
  local alpha = ReadNumber(texture, "GetAlpha")
  if not alpha or alpha > target + ALPHA_EPSILON
      or alpha < target - ALPHA_EPSILON then
    texture:SetAlpha(target)
  end
  local ok, shown = pcall(texture.IsShown, texture)
  if not ok or not shown or shown == 0 then texture:Show() end
end

-- WORKING_SOURCE: UnrealPfUI/modules/chat.lua addresses ChatFrameNBackground
-- directly. No native region discovery or cached native texture references.
-- The background is held at the configured idle and hover opacity. Unlike the
-- earlier floor-only treatment this overrides the native hover fade in both
-- directions, so the two states stay the ones configured here. Chat text and
-- frame alpha stay intact.
function chatBackground.Tick()
  if not config or not config.backgroundEnabled then return end
  local cursorX, cursorY = CursorPoint()
  local i
  for i = 1, 2 do
    local chat = U.G(chatBackground.CHAT_NAMES[i])
    if chat then pcall(chatBackground.Step, i, chat, cursorX, cursorY) end
  end
end

function chatBackground.Apply(enabled)
  if enabled then
    chatBackground.alpha = Clamp((tonumber(config.backgroundAlpha) or 25) / 100,
                                 0, 1)
    chatBackground.hoverAlpha = Clamp(
      (tonumber(config.backgroundHoverAlpha) or 50) / 100, 0, 1)
    chatBackground.Tick()
    U.RegisterUpdate(chatBackground.update, 0, chatBackground.Tick)
    return
  end
  U.UnregisterUpdate(chatBackground.update)
  local index, record
  for index, record in pairs(chatBackground.records) do
    if record.owned then pcall(record.owned.Hide, record.owned) end
    if record.native then
      local texture = U.G("ChatFrame" .. index .. "Background")
      if texture then
        if record.alpha then pcall(texture.SetAlpha, texture, record.alpha) end
        if record.shown == false then pcall(texture.Hide, texture) end
        if record.shown == true then pcall(texture.Show, texture) end
      end
      record.native = nil
    end
  end
end

function U.ApplyChatTextShadow()
  local remove = config and config.noTextShadow and true or false
  if not remove then
    shadowReport.applied = false
    -- Return whether settings must display the reload notice. No guessed
    -- ChatFontNormal restore: the original native font cannot be read back.
    return shadowTouched
  end
  local applied, bound, found = true, true, false
  local index
  for index = 1, 2 do
    local chat = U.G("ChatFrame" .. index)
    if chat then
      found = true
      local font = ChatShadowFont(chat, index)
      if not font then
        bound, applied = false, false
      else
        local ok = pcall(chat.SetFontObject, chat, font)
        if ok then shadowTouched = true else applied = false end
      end
    end
  end
  shadowReport.bound = found and bound
  shadowReport.applied = found and applied
  return false
end

function U.ApplyChatAppearance()
  chatBackground.Apply(config and config.backgroundEnabled and true or false)
  return U.ApplyChatTextShadow()
end

local function BuildSettingsPage(parent)
  local widgets = {}
  local header = U.CreateSectionHeader(parent, {
    text = U.L("SETTINGS_PAGE_CHAT"),
    width = U.SETTINGS_PAGE_WIDTH,
    y = -4,
  })
  table.insert(widgets, header)

  local backgroundAlpha, backgroundHoverAlpha
  local background = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsChatBackground",
    text = U.L("SETTINGS_CHAT_BACKGROUND"),
    value = config.backgroundEnabled,
    onChange = function(value)
      config.backgroundEnabled = value and true or false
      backgroundAlpha.SetEnabled(config.backgroundEnabled)
      backgroundHoverAlpha.SetEnabled(config.backgroundEnabled)
      chatBackground.Apply(config.backgroundEnabled)
    end,
  })
  background.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -34)
  table.insert(widgets, background)

  local backgroundHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = U.SETTINGS_PAGE_WIDTH,
  })
  if backgroundHint then
    U.AnchorSettingsDescription(backgroundHint, background.box)
    backgroundHint:SetText(U.L("SETTINGS_CHAT_BACKGROUND_HINT"))
    table.insert(widgets, backgroundHint)
  end

  backgroundAlpha = U.CreateSlider(parent, {
    name = "UnrealUISettingsChatBackgroundAlpha",
    text = U.L("SETTINGS_CHAT_BACKGROUND_ALPHA"),
    width = 220,
    min = 0,
    max = 100,
    step = 5,
    value = config.backgroundAlpha,
    onInput = function(value)
      config.backgroundAlpha = value
      chatBackground.Apply(config.backgroundEnabled)
    end,
    onChange = function(value)
      config.backgroundAlpha = value
      chatBackground.Apply(config.backgroundEnabled)
    end,
  })
  if backgroundHint then
    backgroundAlpha.SetPoint("TOPLEFT", backgroundHint, "BOTTOMLEFT", 0, -30)
  else
    backgroundAlpha.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -100)
  end
  backgroundAlpha.SetEnabled(config.backgroundEnabled)
  table.insert(widgets, backgroundAlpha)

  backgroundHoverAlpha = U.CreateSlider(parent, {
    name = "UnrealUISettingsChatBackgroundHoverAlpha",
    text = U.L("SETTINGS_CHAT_BACKGROUND_HOVER_ALPHA"),
    width = 220,
    min = 0,
    max = 100,
    step = 5,
    value = config.backgroundHoverAlpha,
    onInput = function(value)
      config.backgroundHoverAlpha = value
      chatBackground.Apply(config.backgroundEnabled)
    end,
    onChange = function(value)
      config.backgroundHoverAlpha = value
      chatBackground.Apply(config.backgroundEnabled)
    end,
  })
  backgroundHoverAlpha.SetPoint("TOPLEFT", backgroundAlpha.track,
                                "BOTTOMLEFT", 0, -54)
  backgroundHoverAlpha.SetEnabled(config.backgroundEnabled)
  table.insert(widgets, backgroundHoverAlpha)

  local shadow = U.CreateCheckbox(parent, {
    name = "UnrealUISettingsChatTextShadow",
    text = U.L("SETTINGS_CHAT_SHADOW"),
    value = config.noTextShadow,
    onChange = function(value)
      config.noTextShadow = value and true or false
      if U.ApplyChatTextShadow() then
        U.ShowConfirm({
          owner = "settings.chat-shadow-reload",
          centered = true,
          text = U.L("SETTINGS_CHAT_SHADOW"),
          detail = U.L("SETTINGS_CHAT_SHADOW_RELOAD"),
          acceptText = U.L("COMMON_OK_SHORT"),
          cancelText = U.L("COMMON_CLOSE"),
        })
      end
    end,
  })
  shadow.SetPoint("TOPLEFT", backgroundHoverAlpha.track, "BOTTOMLEFT", 0, -48)
  table.insert(widgets, shadow)

  local shadowHint = U.CreateSettingsLabel(parent, {
    size = M.fontSize.small,
    color = M.color.textDim,
    inherits = "GameFontNormalSmall",
    justify = "LEFT",
    width = U.SETTINGS_PAGE_WIDTH,
  })
  if shadowHint then
    U.AnchorSettingsDescription(shadowHint, shadow.box)
    shadowHint:SetText(U.L("SETTINGS_CHAT_SHADOW_HINT"))
    table.insert(widgets, shadowHint)
  end

  local history = U.chatHistory
  local keep
  if history then
    keep = U.CreateCheckbox(parent, {
      name = "UnrealUISettingsChatHistory",
      text = U.L("SETTINGS_CHAT_HISTORY"),
      value = history.Enabled(),
      onChange = function(value) history.SetEnabled(value and true or false) end,
    })
    keep.SetPoint("TOPLEFT", shadow.box, "BOTTOMLEFT", 0,
                  -(U.SettingsDescriptionDrop(shadowHint) + 16))
    table.insert(widgets, keep)

    local keepHint = U.CreateSettingsLabel(parent, {
      size = M.fontSize.small,
      color = M.color.textDim,
      inherits = "GameFontNormalSmall",
      justify = "LEFT",
      width = U.SETTINGS_PAGE_WIDTH,
    })
    if keepHint then
      U.AnchorSettingsDescription(keepHint, keep.box)
      keepHint:SetText(U.L("SETTINGS_CHAT_HISTORY_HINT"))
      table.insert(widgets, keepHint)
    end

    local clear = U.CreateButton(parent, {
      name = "UnrealUISettingsChatHistoryClear",
      text = U.L("SETTINGS_CHAT_HISTORY_CLEAR"),
      width = 180,
      onClick = function()
        U.ShowConfirm({
          owner = "settings.chat-history-clear",
          centered = true,
          text = U.L("SETTINGS_CHAT_HISTORY_CLEAR_ASK"),
          detail = U.L("COMMON_CANNOT_BE_UNDONE"),
          acceptText = U.L("SETTINGS_CHAT_HISTORY_CLEAR"),
          cancelText = U.L("COMMON_CLOSE"),
          onAccept = U.ClearChatHistory,
        })
      end,
    })
    clear:SetPoint("TOPLEFT", keep.box, "BOTTOMLEFT", 0,
                   -(U.SettingsDescriptionDrop(keepHint) + 10))
    table.insert(widgets, clear)
  end

  local function Refresh()
    background.SetValue(config.backgroundEnabled)
    backgroundAlpha.SetValue(config.backgroundAlpha)
    backgroundHoverAlpha.SetValue(config.backgroundHoverAlpha)
    backgroundAlpha.SetEnabled(config.backgroundEnabled)
    backgroundHoverAlpha.SetEnabled(config.backgroundEnabled)
    shadow.SetValue(config.noTextShadow)
    if keep then keep.SetValue(history.Enabled()) end
  end
  return widgets, Refresh
end

function Chat:OnInit()
  config = U.ModuleConfig("chat", {
    resized = false,
    width = 0,
    height = 0,
    left = 0,
    bottom = 0,
    noTextShadow = false,
  })
  -- Before this page existed the background treatment was coupled to the text
  -- shadow switch. Saved profiles that used it keep the same appearance.
  if type(config.backgroundEnabled) ~= "boolean" then
    config.backgroundEnabled = config.noTextShadow and true or false
  end
  config.backgroundAlpha = tonumber(config.backgroundAlpha) or 25
  config.backgroundHoverAlpha = tonumber(config.backgroundHoverAlpha) or 50
  if config and config.resized then
    lastSavedWidth = tonumber(config.width)
    lastSavedHeight = tonumber(config.height)
    lastSavedLeft = tonumber(config.left)
    lastSavedBottom = tonumber(config.bottom)
  end
  if type(U.RegisterSettingsTab) == "function" then
    U.RegisterSettingsTab("chat", U.L("SETTINGS_PAGE_CHAT"),
                          BuildSettingsPage, { after = "general" })
  end
end

-- The channel name and typed text in the chat input could be drawn black on
-- the dark input (user report 2026-12-06). Any of them reading as black is
-- repainted in the chat type's colour; other colours are left alone.
local function InputColor(box)
  local info
  if type(ChatTypeInfo) == "table" then
    local kind = box.chatType
    if type(kind) ~= "string" and type(box.GetAttribute) == "function" then
      local ok, value = pcall(box.GetAttribute, box, "chatType")
      if ok then kind = value end
    end
    if kind == "CHANNEL" and box.channelTarget then
      info = ChatTypeInfo["CHANNEL" .. tostring(box.channelTarget)]
    end
    if not info and type(kind) == "string" then info = ChatTypeInfo[kind] end
  end
  if info and tonumber(info.r) and tonumber(info.g) and tonumber(info.b)
     and info.r + info.g + info.b > 0.6 then
    return info.r, info.g, info.b
  end
  return 1, 0.75, 0.75
end

local function FixInputColor()
  local box = U.G("ChatFrameEditBox")
  if not box then return end
  local targets = { U.G("ChatFrameEditBoxHeader"), box }
  local i
  for i = 1, 2 do
    local target = targets[i]
    local ok, r, g, b = false, nil, nil, nil
    if target and type(target.GetTextColor) == "function" then
      ok, r, g, b = pcall(target.GetTextColor, target)
    end
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
    if ok and r and g and b and r + g + b <= 0.6 then
      pcall(target.SetTextColor, target, InputColor(box))
    end
  end
end

local function HookInputColor()
  if type(hooksecurefunc) == "function"
     and type(ChatEdit_UpdateHeader) == "function" then
    pcall(hooksecurefunc, "ChatEdit_UpdateHeader", FixInputColor)
  end
  local box = U.G("ChatFrameEditBox")
  if box and type(box.HookScript) == "function" then
    pcall(box.HookScript, box, "OnShow", FixInputColor)
  end
end

function Chat:OnEnable()
  frame = U.G("ChatFrame1")
  if not frame then
    U.Error("chat resize: ChatFrame1 is unavailable")
    return
  end

  HookInputColor()
  -- Mobile reads its own tabs (mobile/chattabs.lua).
  if U.chatChannel and not U.mobile then U.chatChannel.HookDesktop() end

  CreateGrip()
  U.ApplyChatAppearance()
  RestoreSavedGeometry()
  restorePasses = config and config.resized and RESTORE_PASSES or 0
  HookClientLayout()
  positionWasUnlocked = not ChatIsLocked()
  lastGripShown = nil
  UpdateLockVisibility()
  U.RegisterUpdate(LOCK_UPDATE_ID, 0.10, UpdateLockVisibility)
  U.RegisterUpdate(POSITION_UPDATE_ID, POSITION_INTERVAL,
                   UpdatePositionPersistence)
end

function U.ChatResizeReport()
  local gripShown = false
  if grip and type(grip.IsShown) == "function" then
    local ok, shown = pcall(grip.IsShown, grip)
    if ok then gripShown = shown and true or false end
  end
  return {
    frame = frame and true or false,
    grip = grip and true or false,
    dragging = dragging,
    saved = config and config.resized and true or false,
    locked = ChatIsLocked(),
    shown = gripShown,
    left = frame and ReadNumber(frame, "GetLeft") or nil,
    bottom = frame and ReadNumber(frame, "GetBottom") or nil,
    savedLeft = config and config.left or nil,
    savedBottom = config and config.bottom or nil,
    enforceRuns = enforceRuns,
    enforceStopped = enforceStopped,
    noTextShadow = config and config.noTextShadow and true or false,
    shadowBound = shadowReport.bound,
    shadowApplied = shadowReport.applied,
    width = frame and ReadNumber(frame, "GetWidth") or nil,
    height = frame and ReadNumber(frame, "GetHeight") or nil,
  }
end
