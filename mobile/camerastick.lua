-- unrealUI :: mobile/camerastick.lua
--
-- Mobile client: "Camera stick on HUD" (Settings, off by default). The
-- client's right stick (RightThumbstick), otherwise kept hidden by
-- mobile/cameratouch.lua, stays shown as on the native HUD: it turns the
-- camera, and during auto-run the character (mobile-client.md "Auto-run +
-- right stick"); a drag elsewhere still turns the camera.
--   * It wears the movement stick's art (mobile/movestick.lua): its own art
--     is stripped by cameratouch.lua, UnrealUI's is drawn on a mouse-disabled
--     frame above it, and the knob follows OnThumbstickMove, which
--     cameratouch.lua wraps and passes on to cs.OnMove.
--   * It rests on an Edit Mode anchor that moves and scales it (default:
--     left of the spell buttons). Scale resizes the widget (SetWidth /
--     SetHeight, as the movement stick does), never its strata: a strata
--     change with a resize crashed the client (same notes).
--   * The anchor's panel sets its opacity (50-100%); standing still, it fades
--     to 25% (cs.Fade).
--   * While it is kept, cameratouch.lua neither hides it nor grows it for
--     auto-run steering. Turned off, it is hidden again and put back to the
--     client's place and size.
-- Never moved or resized in combat, like the movement stick.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local cs = {}
M.cameraStick = cs

cs.anchorName = "UnrealUIMobileCameraStickAnchor"
cs.moverId = "mobilecamstick"
-- By analogy with LeftThumbstickTapBadge (mobile/movestick.lua); not seen yet.
cs.badgeName = "RightThumbstickTapBadge"
cs.factor = 1           -- Edit Mode's scale
cs.releaseGap = 0.2     -- seconds without a move that end a touch (mobile-client.md)
cs.defaultShare = 0.6   -- default centre, as a share of the screen width
-- Opacity (user request 2026-12-11): the anchor panel's slider sets it, in
-- percent; while the character stands still the stick fades to idleAlpha,
-- and back at once when it moves or the stick is touched. Vertex alpha:
-- Texture:SetAlpha darkens on this client (mobile/cameratouch.lua).
cs.alphaMin, cs.alphaMax, cs.alphaDefault = 50, 100, 100
cs.idleAlpha = 0.25
cs.idleDelay = 1        -- seconds still before the fade starts
cs.fadeIn = 0.15        -- seconds for a full 0-1 change, moving
cs.fadeOut = 0.5        -- seconds for a full 0-1 change, standing still

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- Five arguments: SetPoint needs them all (mobile/movestick.lua).
local function Call(object, method, a, b, c, d, e)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

local function Now()
  local ok, value = pcall(GetTime)
  return ok and tonumber(value) or 0
end

function cs.Enabled()
  return type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.cameraStick == true
end

function cs.SetEnabled(value)
  if type(UnrealUIMobileDB) ~= "table" then return end
  UnrealUIMobileDB.cameraStick = value and true or nil
  cs.Sync()
end

-- "Reverse camera stick" (user request 2026-12-20): pushing the stick down
-- moves the camera down.
function cs.Reversed()
  return type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.cameraStickReverse == true
end

function cs.SetReversed(value)
  if type(UnrealUIMobileDB) ~= "table" then return end
  UnrealUIMobileDB.cameraStickReverse = value and true or nil
end

-- A compass bearing with up and down swapped, left and right kept.
local function MirrorPitch(angle)
  local value = 180 - angle
  if value < 0 then value = value + 360 end
  return value
end

-- The client's own move handler, from cameratouch.lua's wrapper. Reversed, it
-- gets the mirrored angle, as an argument and through arg1 (this client's
-- handlers may read either); the drawn knob still follows the finger.
function cs.Forward(handler, a, b, c, d, e)
  if not (cs.bound and cs.Reversed()) then return handler(a, b, c, d, e) end
  if type(a) == "number" then
    a = MirrorPitch(a)
  elseif type(b) == "number" then
    b = MirrorPitch(b)
  end
  local global = Global("arg1")
  if type(global) == "number" then arg1 = MirrorPitch(global) end
  handler(a, b, c, d, e)
  if type(global) == "number" then arg1 = global end
end

function cs.Opacity()
  local value = type(UnrealUIMobileDB) == "table" and tonumber(UnrealUIMobileDB.cameraStickAlpha)
  if not value then return cs.alphaDefault end
  return math.max(cs.alphaMin, math.min(cs.alphaMax, value))
end

-- `preview`: a slider drag, shown but not saved.
function cs.SetOpacity(value, preview)
  value = math.max(cs.alphaMin, math.min(cs.alphaMax, math.floor((tonumber(value) or cs.alphaDefault) + 0.5)))
  if preview then
    cs.previewAlpha = value
  else
    cs.previewAlpha = nil
    if type(UnrealUIMobileDB) == "table" then
      UnrealUIMobileDB.cameraStickAlpha = value ~= cs.alphaDefault and value or nil
    end
  end
  cs.Fade(Now())
end

-- Player movement: the movement stick held, movement input (IsPlayerMoving,
-- documented 1 / nil; the probe read false while still) or auto-run.
local function CharacterMoving()
  local stick = M.moveStick
  if stick and stick.moving then return true end
  if IsPlayerMoving then
    local ok, on = pcall(IsPlayerMoving)
    if ok and on and on ~= 0 then return true end
  end
  if IsAutoRunning then
    local ok, on = pcall(IsAutoRunning)
    if ok and on and on ~= 0 then return true end
  end
  return false
end

-- The art's opacity wanted now: the chosen one while the stick is held, the
-- character moves (and idleDelay after), or in Edit Mode; idleAlpha else.
function cs.TargetAlpha(now)
  local full = (cs.previewAlpha or cs.Opacity()) / 100
  if cs.moving or cs.Editing() or CharacterMoving() then
    cs.activeAt = now
    return full
  end
  if cs.activeAt and now - cs.activeAt < cs.idleDelay then return full end
  return math.min(full, cs.idleAlpha)
end

local function Tint(texture, alpha)
  pcall(texture.SetVertexColor, texture, 1, 1, 1, alpha)
end

-- One step towards the target; cs.fading keeps the driver on every frame
-- until it is reached. Written only on change.
function cs.Fade(now)
  if not cs.art or not cs.bound then return end
  local target = cs.TargetAlpha(now)
  local current = cs.alpha or target
  if current ~= target then
    local dt = cs.fading and now - (cs.fadeAt or now) or 0
    if current < target then
      current = math.min(target, current + dt / cs.fadeIn)
    else
      current = math.max(target, current - dt / cs.fadeOut)
    end
  end
  cs.fadeAt = now
  cs.fading = current ~= target
  if current == cs.alpha then return end
  cs.alpha = current
  Tint(cs.base, current)
  Tint(cs.knob, current)
end

-- The anchor's panel in Edit Mode: the opacity slider.
function cs.BuildPanel(frame, contentTop, contentWidth)
  local U = UnrealUI
  local slider = U.CreateSlider(frame, {
    name = "UnrealUIMobileCameraStickAlpha",
    text = M.L("HUD_CAMERA_STICK_ALPHA"),
    width = contentWidth, boxWidth = 60,
    min = cs.alphaMin, max = cs.alphaMax, step = 1,
    value = cs.Opacity(),
    onInput = function(value) cs.SetOpacity(value, true) end,
    onChange = function(value) cs.SetOpacity(value) end,
    -- A drag that ends without onChange drops its preview.
    onInputEnd = function()
      if cs.previewAlpha then cs.SetOpacity(cs.Opacity()) end
    end,
  })
  slider.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop - 18)
  return { slider }, function() slider.SetValue(cs.Opacity()) end
end

-- The stick is UnrealUI's right now: cameratouch.lua leaves it shown.
function cs.Kept()
  return cs.bound and not cs.suppressed and true or false
end

function cs.Editing()
  local U = UnrealUI
  return U and U.IsUnlocked and U.IsUnlocked() and true or false
end

function cs.MoverVisible()
  return cs.Enabled() and not (M.gamepadBar and M.gamepadBar.active)
end

-- The client's place and size, read once before the stick is first moved.
local function ReadHome(native)
  local ok, point, rel, relPoint, x, y = pcall(native.GetPoint, native, 1)
  local _, w = Call(native, "GetWidth")
  local _, h = Call(native, "GetHeight")
  w, h = tonumber(w), tonumber(h)
  if not w or not h or w <= 0 or h <= 0 then return nil end
  return { point = ok and point or nil, rel = rel, relPoint = relPoint,
           x = x, y = y, w = w, h = h }
end

-- Stick units to UIParent units (they differ: mobile-client.md).
local function Ratio(native)
  local _, scale = Call(native, "GetEffectiveScale")
  local _, uiScale = Call(UIParent, "GetEffectiveScale")
  scale, uiScale = tonumber(scale), tonumber(uiScale)
  if not scale or not uiScale or uiScale <= 0 then return nil end
  return scale / uiScale
end

-- The anchor's default centre: left of the spell buttons, at the movement
-- stick's height. The client's own place lies under UnrealUI's spell buttons,
-- which then take every touch (MuMu 2026-12-11).
local function DefaultCentre(width)
  local _, uiWidth = Call(UIParent, "GetWidth")
  uiWidth = tonumber(uiWidth) or 1024
  local stick = M.moveStick
  local ly
  if stick and stick.Geometry then
    local _
    _, ly = stick.Geometry()
  end
  return uiWidth * cs.defaultShare, ly or width
end

-- Registered once the profile is loaded, the first time the option is on.
function cs.Anchor(native)
  local U = UnrealUI
  if cs.anchor then return true end
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  local ratio = Ratio(native)
  if not ratio or ratio <= 0 then return false end
  local width = cs.home.w * ratio
  local x, y = DefaultCentre(width)
  local anchor = CreateFrame("Frame", cs.anchorName, UIParent)
  anchor:SetWidth(width)
  anchor:SetHeight(cs.home.h * ratio)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  cs.anchor = anchor
  U.RegisterMover(cs.moverId, anchor, {
    label = M.L("HUD_CAMERA_STICK"),
    default = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = x, y = y },
    visible = cs.MoverVisible,
    inputStrata = "HIGH",
    scalable = true,
    onScale = cs.Rescale,
    resettable = true,
    resetScale = true,
  })
  if type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel(cs.moverId, {
      name = "UnrealUIMobileCameraStickMoverSettings",
      width = 220 + U.MoverPanelPad() * 2,
      height = 80,
      build = cs.BuildPanel,
      title = function() return M.L("HUD_CAMERA_STICK") end,
    })
  end
  return true
end

function cs.MakeArt(native)
  local stick = M.moveStick
  local art = CreateFrame("Frame", "UnrealUIMobileCameraStick", UIParent)
  art:EnableMouse(false)
  local _, strata = Call(native, "GetFrameStrata")
  local _, level = Call(native, "GetFrameLevel")
  if strata then art:SetFrameStrata(strata) end
  art:SetFrameLevel((tonumber(level) or 1) + 20)
  local base = art:CreateTexture(nil, "BACKGROUND")
  base:SetTexture(stick.basePath)
  base:SetAllPoints(art)
  local knob = art:CreateTexture(nil, "ARTWORK")
  knob:SetTexture(stick.thumbPath)
  art:Hide()
  cs.art, cs.base, cs.knob = art, base, knob
end

-- Keeps the client's stick on the anchor.
function cs.Bind()
  local native = cs.native
  local _, count = Call(native, "GetNumPoints")
  if count == 1 then
    local _, _, rel = Call(native, "GetPoint", 1)
    if rel and type(rel) ~= "string" then
      local _, name = Call(rel, "GetName")
      rel = name
    end
    if rel == cs.anchorName then return end
  end
  Call(native, "ClearAllPoints")
  Call(native, "SetPoint", "CENTER", cs.anchor, "CENTER", 0, 0)
end

-- The client's size times Edit Mode's scale; written only on change.
function cs.Size()
  local native, home = cs.native, cs.home
  if not native or not home or not cs.bound or Locked() then return end
  local w = home.w * cs.factor
  local _, now = Call(native, "GetWidth")
  now = tonumber(now)
  if now and math.abs(now - w) < 0.5 then return end
  Call(native, "SetWidth", w)
  Call(native, "SetHeight", home.h * cs.factor)
end

function cs.Rescale(factor)
  cs.factor = tonumber(factor) or 1
  cs.Size()
  if not cs.moving then cs.Place(0, 0) end
end

-- Places the art on the stick and the knob at (angle, magnitude), as
-- movestick.lua's stick.Place (angle: compass bearing).
function cs.Place(angle, magnitude)
  local art, stick = cs.art, M.moveStick
  if not art or not cs.bound then return end
  local x, y, width = stick.Measure(cs.native)
  if x and (x ~= cs.lastX or y ~= cs.lastY or width ~= cs.width) then
    cs.lastX, cs.lastY, cs.width = x, y, width
    art:ClearAllPoints()
    art:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    art:SetWidth(width)
    art:SetHeight(width)
    cs.knob:SetWidth(width * stick.thumbShare)
    cs.knob:SetHeight(width * stick.thumbShare)
    cs.knobX = nil
  end
  local radius = (cs.width or 0) * stick.travelShare * (tonumber(magnitude) or 0)
  local rad = math.rad(tonumber(angle) or 0)
  local kx, ky = radius * math.sin(rad), radius * math.cos(rad)
  if kx == cs.knobX and ky == cs.knobY then return end
  cs.knobX, cs.knobY = kx, ky
  cs.knob:ClearAllPoints()
  cs.knob:SetPoint("CENTER", art, "CENTER", kx, ky)
end

-- From cameratouch.lua's OnThumbstickMove wrapper, while the stick is kept.
function cs.OnMove(angle, magnitude)
  if not cs.bound then return end
  M.moveStick.HideBadge(cs.badgeName)
  cs.movedAt = Now()
  cs.moving = (tonumber(magnitude) or 0) > 0
  cs.Place(angle, magnitude)
  -- A touch on the faded stick brings it back at once.
  if cs.moving and cs.alpha and cs.alpha < cs.Opacity() / 100 then cs.Fade(cs.movedAt) end
end

-- Takes the stick over: the client's place read, the art made, the anchor
-- registered. False until all of it could be done (the driver retries).
function cs.Take(native)
  local cam = M.cameraTouch
  -- Auto-run steering may hold it grown: cameratouch.lua puts it back on
  -- the next frame, steering being off while the option is on.
  if not M.moveStick or (cam and cam.grown) or Locked() then return false end
  cs.home = cs.home or ReadHome(native)
  if not cs.home or not cs.Anchor(native) then return false end
  if not cs.art then cs.MakeArt(native) end
  cs.restore = nil
  cs.bound = true
  cs.Bind()
  cs.Size()
  Call(native, "Show")
  return true
end

-- Option turned off: cameratouch.lua hides the stick from the next frame;
-- its place and size go back once out of combat (cs.Restore).
function cs.Drop()
  cs.bound, cs.moving, cs.suppressed, cs.artShown = false, false, nil, false
  if cs.art then cs.art:Hide() end
  cs.restore = true
end

function cs.Restore()
  local native, home, cam = cs.native, cs.home, M.cameraTouch
  if not native or not home or Locked() or (cam and cam.grown) then return end
  cs.restore = nil
  if home.point then
    Call(native, "ClearAllPoints")
    Call(native, "SetPoint", home.point, home.rel, home.relPoint, home.x, home.y)
  end
  Call(native, "SetWidth", home.w)
  Call(native, "SetHeight", home.h)
end

-- As movestick.lua's stick.Suppress, for mobile/gamepadbar.lua: held hidden
-- while the pad HUD stays after a keyboard shortcut.
function cs.Suppress(on, show)
  local native = cs.native
  if on then
    if not cs.bound or cs.suppressed then return end
    local _, shown = Call(native, "IsShown")
    if not shown or shown == 0 then return end
    cs.suppressed = true
    Call(native, "Hide")
  else
    if not cs.suppressed then return end
    cs.suppressed = nil
    if show and cs.bound then Call(native, "Show") end
  end
  cs.Sync()
end

-- The art follows the stick's visibility; in Edit Mode a finger on the stick
-- drags its anchor; between touches its place and size are kept.
function cs.Sync()
  if not cs.Enabled() then
    if cs.bound then cs.Drop() end
    if cs.restore then cs.Restore() end
    return
  end
  local native = cs.native or Global("RightThumbstick")
  if not native then return end
  cs.native = native
  if not cs.bound and not cs.Take(native) then return end

  local _, visible = Call(native, "IsVisible")
  visible = visible and true or false
  if visible ~= cs.artShown then
    cs.artShown = visible
    if visible then cs.art:Show() else cs.art:Hide() end
  end
  if cs.suppressed or not visible then return end

  local locked = Locked()
  cs.editing = cs.Editing()
  local _, mouse = Call(native, "IsMouseEnabled")
  if not locked and (mouse and true or false) == cs.editing then
    Call(native, "EnableMouse", not cs.editing)
  end
  M.moveStick.HideBadge(cs.badgeName)
  if cs.moving and Now() - (cs.movedAt or 0) > cs.releaseGap then cs.moving = false end
  if cs.moving then return end
  if not locked then
    cs.Bind()
    cs.Size()
  end
  cs.Place(0, 0)
end

-- Sync on a quarter-second poll, every frame in Edit Mode so the art follows
-- a drag. Opacity every tenth of a second, every frame while it fades. With
-- the option off and nothing to put back it returns at once.
cs.syncPeriod, cs.fadePeriod = 0.25, 0.1
local driver = CreateFrame("Frame", nil, UIParent)
local waited, sinceFade = 0, 0
local lastTick
driver:SetScript("OnUpdate", function()
  local now = Now()
  if lastTick then
    waited = waited + (now - lastTick)
    sinceFade = sinceFade + (now - lastTick)
  end
  lastTick = now
  if not cs.bound then
    if waited < cs.syncPeriod then return end
    waited = 0
    if cs.restore or cs.Enabled() then cs.Sync() end
    return
  end
  if waited >= cs.syncPeriod or cs.Editing() then
    waited = 0
    cs.Sync()
  end
  if cs.fading or sinceFade >= cs.fadePeriod then
    sinceFade = 0
    cs.Fade(now)
  end
end)
