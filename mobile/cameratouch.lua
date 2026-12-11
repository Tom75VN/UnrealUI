-- unrealUI :: mobile/cameratouch.lua
--
-- Mobile client: camera-drag feedback, shown anywhere on screen (cam.rightShare
-- = 0; it was the right half only before 2026-12-03). A glowing dot follows the
-- finger and a trail of glow particles, each shrinking and fading where it was
-- laid, follows the drag; both fade after release.
--
-- Observation only: the camera turn stays entirely client-owned. Nothing here
-- rotates the camera, and the only frame is a 1x1 mouse-disabled anchor (a
-- mouse-disabled plain Frame leaves touches alone, user-confirmed
-- 2026-11-30), so spell taps, buttons crossed during a drag and the left
-- stick stay with the client. One exception: while auto-running, the hidden
-- right stick is handed back, invisible and grown under the camera-drag area
-- (cam.Suppress): it turns the character without ending auto-run. With
-- "Camera stick on HUD" on, mobile/camerastick.lua keeps it shown instead.
--
-- Emulator traces and user tests, 2026-11-30 / 12-01 (mobile-client.md
-- "Camera stick"):
--   * A drag anywhere on the right half turns the camera; IsMouselooking
--     stays false, so the drag is read from the cursor, which follows a
--     moving touch: a jump after a rest is the touch-down, travel past
--     dragStart makes it a drag, a rest ends it.
--   * The right on-screen stick (RightThumbstick) covered the bottom-right
--     corner and turned the camera there like a stick, with the cursor
--     frozen. It is hidden: that corner then takes the same drag as the rest
--     (user-confirmed 2026-12-01).
-- Unverified: which finger the cursor follows while the left stick is held;
-- only cursor positions on the right half count.
--
-- The particles reuse the dot's texture: round, so nothing needs rotating.
-- They are additive; the alpha blend they fall back to also works with it.
-- "RGB camera trail" (off by default) swaps in a white copy of the texture and
-- tints it: the hue moves with time, each particle keeping the one it was laid
-- with, the dot showing the current one.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local cam = {}
M.cameraTouch = cam

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
cam.dotPath = TEXTURES .. "CameraTouch_Dot"
cam.whitePath = TEXTURES .. "CameraTouch_DotWhite"

cam.hueSpeed = 0.35     -- RGB trail: colour cycles per second
cam.saturation = 0.6    -- RGB trail

cam.dotSize = 96
cam.dotAlpha = 0.9
cam.dotFade = 0.2       -- seconds for the dot to fade after release
cam.trailSize = 56      -- side of a particle when it is laid
cam.trailAlpha = 0.85   -- of a particle when it is laid
cam.trailLife = 0.9     -- seconds for one particle to fade out; sets the length
cam.trailSpacing = 7    -- travel between two particles
cam.trailShrink = 0.75  -- share of its side a particle loses over its life
cam.trailAdditive = true
cam.maxParticles = 180  -- pooled textures, created once; only live ones are touched
cam.maxJump = 120       -- a larger move between two frames is a new touch
cam.rightShare = 0      -- the finger counts only right of this share of the screen (0: whole screen)
cam.touchGap = 0.2      -- a cursor move after this long at rest is a new touch
cam.dragStart = 12      -- travel from the touch-down point that makes a drag

local anchor, dot
local particles = {}
local nextParticle = 1
local liveParticles = 0
local active = false
local releaseAt
local sampleX, sampleY
local getCursor = GetCursorPosition

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, result, second = pcall(object[method], object, a)
  if ok then return true, result, second end
  return false
end

local function Now()
  local ok, value = pcall(GetTime)
  return ok and tonumber(value) or 0
end

-- Texture:SetAlpha darkens on this client; vertex alpha is translucent.
-- r, g, b default to white: the texture's own colours.
local function Opacity(texture, alpha, r, g, b)
  pcall(texture.SetVertexColor, texture, r or 1, g or 1, b or 1, alpha)
end

function cam.Rainbow()
  return type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.rgbCameraTrail == true
end

-- The RGB trail's colour at `now`; nothing when it is off.
local function Hue(now)
  if not cam.Rainbow() then return nil end
  local h = now * cam.hueSpeed
  h = (h - math.floor(h)) * 6
  local sector = math.floor(h)
  local f = h - sector
  local low = 1 - cam.saturation
  local down, up = 1 - cam.saturation * f, 1 - cam.saturation * (1 - f)
  if sector == 0 then return 1, up, low
  elseif sector == 1 then return down, 1, low
  elseif sector == 2 then return low, 1, up
  elseif sector == 3 then return low, down, 1
  elseif sector == 4 then return up, low, 1 end
  return 1, low, down
end

-- The raw cursor in UIParent units.
local function Cursor()
  if type(getCursor) ~= "function" then return nil end
  local ok, x, y = pcall(getCursor)
  if not ok or not tonumber(x) or not tonumber(y) then return nil end
  local _, scale = Call(UIParent, "GetEffectiveScale")
  if not tonumber(scale) or scale <= 0 then return nil end
  return x / scale, y / scale
end

local function RightSide(x)
  local _, width = Call(UIParent, "GetWidth")
  return not tonumber(width) or x >= width * cam.rightShare
end

-- Hover follows the finger, so a camera drag lit the highlight of every spell
-- button it crossed, and the last one stayed lit after release (user report
-- 2026-12-01). From a drag's start to the next touch-down, the highlight of
-- whatever the finger is over is made transparent (vertex alpha: SetAlpha
-- darkens here), then put back as it was.
local muted = {}        -- highlight texture -> its own { r, g, b, a }
local muting = false

local function MuteFocus()
  if type(GetMouseFocus) ~= "function" then return end
  local ok, focus = pcall(GetMouseFocus)
  if not ok or not focus then return end
  local _, highlight = Call(focus, "GetHighlightTexture")
  if not highlight or muted[highlight] then return end
  local okColor, r, g, b, a = pcall(highlight.GetVertexColor, highlight)
  if not okColor or not tonumber(r) then r, g, b, a = 1, 1, 1, 1 end
  muted[highlight] = { r, g, b, tonumber(a) or 1 }
  pcall(highlight.SetVertexColor, highlight, r, g, b, 0)
end

local function Unmute()
  muting = false
  local highlight, color
  for highlight, color in pairs(muted) do
    pcall(highlight.SetVertexColor, highlight, color[1], color[2], color[3], color[4])
    muted[highlight] = nil
  end
end

-- The finger in UIParent units while a right-side drag is under way, else
-- nil. A still tap (a spell button) never becomes a drag; buttons crossed
-- during a drag change nothing.
local cursorX, cursorY, cursorAt
local downX, downY
local dragging = false
local downOnButton = false

-- A button (a spell) under the finger. GetMouseFocus is not == comparable
-- and can be nil over a button (compat api.getmousefocus_not_identity_comparable):
-- read its type and name; the stick is a Thumbstick, never a Button.
local function OverButton()
  if not GetMouseFocus then return false end
  local ok, focus = pcall(GetMouseFocus)
  if not ok or not focus then return false end
  local _, kind = Call(focus, "GetObjectType")
  if kind ~= "Button" and kind ~= "CheckButton" then return false end
  local _, name = Call(focus, "GetName")
  return name ~= "RightThumbstick"
end

local function Finger(now)
  local x, y = Cursor()
  if not x then return nil end
  if x ~= cursorX or y ~= cursorY then
    local jump = cursorX and
      (x - cursorX) * (x - cursorX) + (y - cursorY) * (y - cursorY) or 0
    local touchDown = not cursorAt or now - cursorAt >= cam.touchGap or
                      jump > cam.maxJump * cam.maxJump
    cursorX, cursorY, cursorAt = x, y, now
    -- Every finger move, for the radial menu's "3 taps" (mobile/radial.lua).
    if cam.onCursorMove then pcall(cam.onCursorMove, x, y, now) end
    if touchDown then
      dragging = false
      downX, downY = x, y
      downOnButton = false
      Unmute()
    elseif not dragging and downX and RightSide(downX) and RightSide(x) then
      local dx, dy = x - downX, y - downY
      if dx * dx + dy * dy >= cam.dragStart * cam.dragStart then
        dragging = true
        muting = true
        cam.dragAt = now
      end
    end
    -- While steering, from the touch-down to the drag start (the finger is
    -- still on what it came down on; the focus may lag the cursor a frame).
    if cam.steering and not downOnButton and (not dragging or cam.dragAt == now) then
      downOnButton = OverButton()
      if downOnButton then cam.Trace("button touch") end
    end
  elseif dragging and now - cursorAt >= cam.touchGap then
    dragging = false
  end

  if dragging and RightSide(x) then return x, y end
  return nil
end

local function Resize(texture, side)
  texture:SetWidth(side)
  texture:SetHeight(side)
end

-- One particle at (x, y); it stays there for its whole life. A full pool
-- reuses the oldest.
local function Spawn(x, y, now)
  local entry = particles[nextParticle]
  nextParticle = nextParticle + 1
  if nextParticle > cam.maxParticles then nextParticle = 1 end
  if not entry.live then liveParticles = liveParticles + 1 end
  entry.live = true
  entry.born = now

  local texture = entry.texture
  texture:ClearAllPoints()
  texture:SetPoint("CENTER", anchor, "BOTTOMLEFT", x, y)
  Resize(texture, cam.trailSize)
  entry.r, entry.g, entry.b = Hue(now)
  Opacity(texture, cam.trailAlpha, entry.r, entry.g, entry.b)
  texture:Show()
end

-- Lays particles every trailSpacing from the last sample towards (x, y).
local function Extend(x, y, now)
  local dx, dy = x - sampleX, y - sampleY
  local distance = math.sqrt(dx * dx + dy * dy)
  while distance >= cam.trailSpacing do
    local ratio = cam.trailSpacing / distance
    sampleX, sampleY = sampleX + dx * ratio, sampleY + dy * ratio
    Spawn(sampleX, sampleY, now)
    dx, dy = x - sampleX, y - sampleY
    distance = math.sqrt(dx * dx + dy * dy)
  end
end

local function PlaceDot(x, y)
  dot:ClearAllPoints()
  dot:SetPoint("CENTER", anchor, "BOTTOMLEFT", x, y)
end

local function FadeTrail(now)
  if liveParticles < 1 then return end
  local i
  for i = 1, cam.maxParticles do
    local entry = particles[i]
    if entry.live then
      local age = now - entry.born
      if age >= cam.trailLife then
        entry.live = false
        entry.texture:Hide()
        liveParticles = liveParticles - 1
      else
        local spent = age / cam.trailLife
        Resize(entry.texture, cam.trailSize * (1 - cam.trailShrink * spent))
        Opacity(entry.texture, cam.trailAlpha * (1 - spent) * (1 - spent),
                entry.r, entry.g, entry.b)
      end
    end
  end
end

local function FadeDot(now)
  if active or not releaseAt then return end
  local progress = (now - releaseAt) / cam.dotFade
  if progress >= 1 then
    releaseAt = nil
    dot:Hide()
    return
  end
  Opacity(dot, cam.dotAlpha * (1 - progress) * (1 - progress), Hue(now))
end

-- "Camera trail" on the settings window's Mobile page (mobile/settings.lua).
-- Off only hides the dot and the trail; the right stick stays suppressed and
-- the finger is still tracked for muting, so the drag behaves the same.
function cam.Enabled()
  return not (type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.noCameraTrail)
end

function cam.Clear()
  active, releaseAt = false, nil
  dot:Hide()
  local i
  for i = 1, cam.maxParticles do
    particles[i].live = false
    particles[i].texture:Hide()
  end
  liveParticles = 0
end

-- The texture the dot and the particles wear, changed only with the option.
local function Dress()
  local path = cam.Rainbow() and cam.whitePath or cam.dotPath
  if path == cam.worn then return end
  cam.worn = path
  dot:SetTexture(path)
  local i
  for i = 1, cam.maxParticles do particles[i].texture:SetTexture(path) end
end

local function Tick()
  local now = Now()
  local x, y = Finger(now)
  if muting then MuteFocus() end
  if not cam.Enabled() then
    if active or releaseAt or liveParticles > 0 then cam.Clear() end
    return
  end
  if x then
    if not active then
      active, releaseAt = true, nil
      sampleX, sampleY = x, y
      Dress()
      dot:Show()
    else
      Extend(x, y, now)
    end
    Opacity(dot, cam.dotAlpha, Hue(now))
    PlaceDot(x, y)
  elseif active then
    active, releaseAt = false, now
  end
  FadeTrail(now)
  FadeDot(now)
end

-- Auto-run steering (MuMu probe 2026-12-07, mobile-client.md "Auto-run +
-- right stick"): left stick input ends auto-run, but RightThumbstick, shown
-- and mouse-enabled, turns the character and auto-run stays on. So while
-- IsAutoRunning() is 1 the stick is handed back, grown over the steering
-- area (cam.Grow), its art still stripped (invisible); when auto-run ends it
-- is disabled, hidden and put back (cam.Shrink). Never change its strata:
-- Show + EnableMouse + SetFrameStrata("BACKGROUND") + a 55% x 100% resize
-- crashed the client.
-- UnrealUIDiagDB.autoRunStickOff = true keeps the old full suppression (to
-- compare against, see the trace below).
local function AutoRunning()
  if type(IsAutoRunning) ~= "function" then return false end
  local ok, on = pcall(IsAutoRunning)
  return ok and on ~= nil and on ~= false and on ~= 0
end

-- "Camera stick on HUD" (mobile/camerastick.lua): with the option on there is
-- no steering (the shown stick steers itself); while it keeps the stick, the
-- stick is neither hidden nor re-hidden here.
local function StickOn()
  local cs = M.cameraStick
  return cs ~= nil and cs.Enabled()
end

local function Kept()
  local cs = M.cameraStick
  return cs ~= nil and cs.Kept()
end

-- cam.steerFailed: the stick missed a drag this auto-run (cam.StickMissed);
-- the right side is left to the camera until auto-run ends.
local function SteerWanted()
  if type(UnrealUIDiagDB) == "table" and UnrealUIDiagDB.autoRunStickOff then
    return false
  end
  if StickOn() then return false end
  if not AutoRunning() then
    cam.steerFailed = false
    return false
  end
  return not cam.steerFailed
end

-- Player report on 0.15.1 (not reproduced on MuMu): during auto-run the
-- right side neither turned the camera nor steered. The cursor moving in a
-- drag that began over the steering area while the stick reports no move
-- means the stick is not getting the touch (with the touch, the cursor
-- stays frozen). cam.missGap: how long such a drag may last.
cam.missGap = 0.3

-- A drag that began on a HUD button is that button's touch (the stick lies
-- under the buttons): the client only turns the camera, the character does
-- not follow. That is no stick failure; counting it turned steering off for
-- the rest of the auto-run (user repro 2026-12-10).
function cam.StickMissed(now)
  if not dragging or not downX or not cam.dragAt or downOnButton then return false end
  if now - cam.dragAt < cam.missGap then return false end
  if cam.lastMove and cam.lastMove >= cam.dragAt then return false end
  local _, width = Call(UIParent, "GetWidth")
  width = tonumber(width)
  if not width or width <= 0 or downX < width * cam.steerArea[1] then
    return false
  end
  -- Nor a drag that began above or below the stick (cam.Grow's cut).
  local _, scale = Call(UIParent, "GetEffectiveScale")
  local y = downY * (tonumber(scale) or 1)
  return not cam.areaTop or (y <= cam.areaTop and y >= cam.areaBottom)
end

-- Trace UnrealUIDiagDB.autoRunStick, printed by /uui steer (core/commands.lua;
-- players have no /dump), as entries: the client showing the stick
-- (OnShow), the per-frame re-hide catching it visible, the stick receiving a
-- move, auto-run starting or ending, and each quarter-second the facing turns
-- while auto-running, each with the stick's state then. Last traceMax kept.
cam.traceMax = 120
cam.moveGap = 0.5       -- seconds between two logged stick moves
cam.showGap = 5         -- seconds between two logged client re-shows

local function StickState(native)
  local _, shown = Call(native, "IsShown")
  local _, mouse = Call(native, "IsMouseEnabled")
  return shown and true or false, mouse and true or false
end

function cam.Trace(ev, extra)
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  local log = UnrealUIDiagDB.autoRunStick
  if type(log) ~= "table" or log.version ~= 1 then
    log = { version = 1, entries = {} }
    UnrealUIDiagDB.autoRunStick = log
  end
  local entry = extra or {}
  entry.ev = ev
  entry.t = math.floor(Now() * 100) / 100
  entry.auto = AutoRunning()
  entry.steering = cam.steering and true or false
  if cam.native then entry.shown, entry.mouse = StickState(cam.native) end
  table.insert(log.entries, entry)
  while table.getn(log.entries) > cam.traceMax do table.remove(log.entries, 1) end
end

-- Quarter-second: a facing change while auto-running, and auto-run edges.
local lastFacing
local wasAuto = false
function cam.TraceTurn()
  local auto = AutoRunning()
  if auto ~= wasAuto then
    wasAuto = auto
    cam.Trace(auto and "autorun on" or "autorun off")
  end
  if not auto or type(GetPlayerFacing) ~= "function" then
    lastFacing = nil
    return
  end
  local ok, facing = pcall(GetPlayerFacing)
  facing = ok and tonumber(facing)
  if not facing then return end
  if lastFacing then
    local d = facing - lastFacing
    if d > math.pi then d = d - 2 * math.pi elseif d < -math.pi then d = d + 2 * math.pi end
    if d > 0.02 or d < -0.02 then
      cam.Trace("turn", { d = math.floor(d * 1000) / 1000 })
    end
  end
  lastFacing = facing
end

-- While auto-running the stick covers the steering area, so a camera drag
-- anywhere there starts on it (a touch belongs to the frame it began on: the
-- stick cannot jump under a finger already down). Its own units: scale 1,
-- parent ~1371 x 771 at 2560 x 1440 (MuMu 2026-12-07). Grown step by step
-- without a strata change (26%, 48% x 69%, then 65% x 100%: no crash); the
-- earlier 55% x 100% + BACKGROUND strata probe crashed, so the strata stays.
-- left, bottom, right, top as shares of the stick's parent; the left part
-- stays free for the movement stick, and the minimap is cut out (ClearOfMap).
cam.steerArea = { 0.35, 0, 1, 1 }
cam.releaseGap = 0.2    -- seconds without a stick move that end a touch
cam.settle = 0.1        -- seconds after touch-down the stick may re-centre
cam.catchScale = 0.7    -- caught stick vs its own size: full turn with less travel

local function Rect(native)
  local _, left = Call(native, "GetLeft")
  local _, bottom = Call(native, "GetBottom")
  local _, width = Call(native, "GetWidth")
  local _, height = Call(native, "GetHeight")
  return { left = left, bottom = bottom, width = width, height = height }
end

-- The stick's parent and its size, in the stick's units.
local function Parent(native)
  local okParent, parent = pcall(native.GetParent, native)
  if not okParent or not parent then return nil end
  local _, pw = Call(parent, "GetWidth")
  local _, ph = Call(parent, "GetHeight")
  pw, ph = tonumber(pw), tonumber(ph)
  if not pw or not ph or pw <= 0 or ph <= 0 then return nil end
  return parent, pw, ph
end

local function Place(native, parent, point, x, y, w, h)
  Call(native, "ClearAllPoints")
  pcall(native.SetPoint, native, point, parent, "BOTTOMLEFT", x, y)
  Call(native, "SetWidth", w)
  Call(native, "SetHeight", h)
end

-- The steering area's bottom and top, in stick units, cut back so the stick
-- does not take the minimap's taps (they open the world map): a map in the
-- upper half lowers the top to its bottom edge, one in the lower half raises
-- the bottom to its top edge. Also keeps the edges in screen pixels.
local function ClearOfMap(native, left, right, bottom, top)
  local _, scale = Call(native, "GetEffectiveScale")
  scale = tonumber(scale)
  if not scale or scale <= 0 then
    cam.areaBottom, cam.areaTop = nil, nil
    return bottom, top
  end
  local ml, mr, mt, mb
  if M.minimap and M.minimap.TouchRect then ml, mr, mt, mb = M.minimap.TouchRect() end
  if ml and mr / scale > left and ml / scale < right then
    mt, mb = mt / scale, mb / scale
    if mt + mb >= bottom + top then
      top = math.max(bottom, math.min(top, mb))
    else
      bottom = math.min(top, math.max(bottom, mt))
    end
  end
  cam.areaBottom, cam.areaTop = bottom * scale, top * scale
  return bottom, top
end

-- Over the whole steering area, waiting for a touch-down.
function cam.Grow(native)
  local parent, pw, ph = Parent(native)
  if not parent then return end
  if not cam.home then
    local ok, point, rel, relPoint, x, y = pcall(native.GetPoint, native, 1)
    local _, w = Call(native, "GetWidth")
    local _, h = Call(native, "GetHeight")
    cam.home = { point = ok and point or nil, rel = rel, relPoint = relPoint,
                 x = x, y = y, w = tonumber(w), h = tonumber(h) }
  end
  local a = cam.steerArea
  local left, right = a[1] * pw, a[3] * pw
  local bottom, top = ClearOfMap(native, left, right, a[2] * ph, a[4] * ph)
  Place(native, parent, "BOTTOMLEFT", left, bottom, right - left, top - bottom)
  cam.grown, cam.catching = true, true
end

-- The stick's centre is fixed (MuMu 2026-12-07: a touch-down 0.95 of the
-- half-width from it read magnitude 0.94 at once), so a grown stick would
-- turn the character at the touch-down. On the first move of a touch it is
-- put back to its own size (x cam.catchScale), centred on the finger; the finger keeps the stick
-- (it owns the touch), and it then deflects from where it came down, as the
-- native stick does. The finger is the centre plus magnitude x half-width
-- along the angle (compass bearing: 0 = up, clockwise).
function cam.Catch(native, angle, magnitude)
  -- A failed catch must not stay pending: every later move would be kept
  -- from the client's handler and the stick would never turn anything.
  cam.catching = false
  local home, parent = cam.home, Parent(native)
  if not parent or not home or not home.w or not home.h then
    cam.Trace("catch skipped", { reason = "size" })
    return
  end
  local okL, left = pcall(native.GetLeft, native)
  local okB, bottom = pcall(native.GetBottom, native)
  local okPL, pl = pcall(parent.GetLeft, parent)
  local okPB, pb = pcall(parent.GetBottom, parent)
  local _, w = Call(native, "GetWidth")
  local _, h = Call(native, "GetHeight")
  left, bottom, w, h = tonumber(left), tonumber(bottom), tonumber(w), tonumber(h)
  if not okL or not okB or not left or not bottom or not w or not h then
    cam.Trace("catch skipped", { reason = "rect" })
    return
  end
  pl = okPL and tonumber(pl) or 0
  pb = okPB and tonumber(pb) or 0
  local r = (tonumber(magnitude) or 0) * w / 2
  local a = math.rad(tonumber(angle) or 0)
  local x = left - pl + w / 2 + r * math.sin(a)
  local y = bottom - pb + h / 2 + r * math.cos(a)
  Place(native, parent, "CENTER", x, y, home.w * cam.catchScale, home.h * cam.catchScale)
  cam.catching = false
  cam.Trace("catch", { x = math.floor(x), y = math.floor(y),
                       mag = math.floor((tonumber(magnitude) or 0) * 100) / 100 })
end

-- Back to the client's own place and size.
function cam.Shrink(native)
  local home = cam.home
  if not cam.grown or not home then return end
  cam.grown, cam.catching = false, false
  if home.point then
    Call(native, "ClearAllPoints")
    pcall(native.SetPoint, native, home.point, home.rel, home.relPoint, home.x, home.y)
  end
  if home.w then Call(native, "SetWidth", home.w) end
  if home.h then Call(native, "SetHeight", home.h) end
end

-- Hides the right stick (and keeps it hidden if the client shows it again)
-- so its corner takes the same camera drag as the rest of the right half.
-- After a fresh client start the client re-shows it, and hiding it only on
-- the quarter-second pass let it draw in between (a blink, user report
-- 2026-12-01). So its art is also blanked once, like the left stick's
-- (mobile/movestick.lua), it is hidden again from its own OnShow (wrapped,
-- never replaced), and the check runs every frame. While auto-running it is
-- handed back instead (see above).
function cam.Suppress()
  local native = cam.native or Global("RightThumbstick")
  if not native then return end
  if not cam.native then
    cam.native = native
    if M.moveStick and M.moveStick.StripNative then
      pcall(M.moveStick.StripNative, native, "RightThumbstick")
    end
    local _, original = Call(native, "GetScript", "OnShow")
    pcall(native.SetScript, native, "OnShow", function(a, b, c)
      if original then original(a, b, c) end
      if cam.steering or Kept() then return end
      -- The client shows it ~10 times a second (MuMu 2026-12-07): one entry
      -- per cam.showGap, counting the shows in between.
      local now = Now()
      cam.shows = (cam.shows or 0) + 1
      if not cam.shownAt or now - cam.shownAt >= cam.showGap then
        cam.shownAt = now
        cam.Trace("onshow", { n = cam.shows })
        cam.shows = 0
      end
      Call(native, "EnableMouse", false)
      Call(native, "Hide")
    end)
    -- The client's move handler may set a knob texture again; keep it blank.
    local _, onMove = Call(native, "GetScript", "OnThumbstickMove")
    pcall(native.SetScript, native, "OnThumbstickMove", function(a, b, c, d, e)
      -- (self, angle, magnitude) or (angle, magnitude), as in movestick.lua.
      local angle, magnitude = a, b
      if type(a) ~= "number" then angle, magnitude = b, c end
      local now = Now()
      -- The first move of a touch (after a pause) always: its magnitude says
      -- whether the stick centres on the finger or keeps its own centre.
      local first = not cam.lastMove or now - cam.lastMove > cam.releaseGap
      cam.lastMove = now
      if first then cam.touchAt, cam.catches = now, 0 end
      -- Magnitude stops at 1, so a touch-down beyond the grown stick's
      -- half-width is placed short of the finger: the first moves after it
      -- re-centre again from the small stick's reading (cam.settle).
      local settling = cam.touchAt and now - cam.touchAt < cam.settle and
                       (tonumber(magnitude) or 0) > 0.05 and cam.catches < 4
      local catch = cam.steering and (cam.catching or settling)
      -- A catching move is the finger's distance from the wrong centre: the
      -- client's handler does not get it (it would jolt the turn).
      if onMove and not catch then onMove(a, b, c, d, e) end
      if M.moveStick and M.moveStick.blankPath then
        Call(native, "SetCursorTexture", M.moveStick.blankPath)
      end
      local kept = Kept()
      if kept then pcall(M.cameraStick.OnMove, angle, magnitude) end
      if catch then
        cam.catches = cam.catches + 1
        local ok, err = pcall(cam.Catch, native, angle, magnitude)
        if not ok then
          cam.catching = false
          cam.Trace("catch error", { err = tostring(err) })
        end
      end
      -- The auto-run trace only: a kept stick is in ordinary use.
      if not kept and (first or not cam.movedAt or now - cam.movedAt >= cam.moveGap) then
        cam.movedAt = now
        cam.Trace(first and "touch" or "move", {
          angle = tonumber(angle) and math.floor(angle) or nil,
          mag = tonumber(magnitude) and math.floor(magnitude * 100) / 100 or nil })
      end
    end)
  end

  if cam.steering and not cam.steerFailed and cam.StickMissed(Now()) then
    cam.steerFailed = true
    cam.Trace("stick missed", { downX = math.floor(downX) })
  end

  if SteerWanted() then
    local shown = StickState(native)
    if not cam.steering then
      cam.steering = true
      -- Re-strip: art the client made since (a tap badge) stays hidden.
      if M.moveStick and M.moveStick.StripNative then
        pcall(M.moveStick.StripNative, native, "RightThumbstick")
      end
      cam.Grow(native)
      Call(native, "Show")
      Call(native, "EnableMouse", true)
      cam.Trace("steer on", Rect(native))
    elseif not shown then
      -- The client hid it during auto-run: hand it back again.
      Call(native, "Show")
      Call(native, "EnableMouse", true)
      cam.Trace("reshow")
    elseif not cam.catching and (not cam.lastMove or Now() - cam.lastMove > cam.releaseGap) then
      -- Released (OnThumbstickMove fires every frame while held, even at
      -- rest): wait over the whole area for the next touch-down.
      cam.Grow(native)
      cam.Trace("release")
    end
    return
  end
  if cam.steering then
    cam.steering = false
    Call(native, "EnableMouse", false)
    Call(native, "Hide")
    cam.Shrink(native)
    cam.Trace("steer off", Rect(native))
    return
  end

  if Kept() then return end
  local _, visible = Call(native, "IsVisible")
  if not visible then return end
  cam.Trace("rehide")
  Call(native, "EnableMouse", false)
  Call(native, "Hide")
end

anchor = CreateFrame("Frame", "UnrealUIMobileCameraTouch", UIParent)
anchor:EnableMouse(false)
anchor:SetFrameStrata("HIGH")
anchor:SetWidth(1)
anchor:SetHeight(1)
anchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)

dot = anchor:CreateTexture(nil, "OVERLAY")
dot:SetTexture(cam.dotPath)
dot:SetWidth(cam.dotSize)
dot:SetHeight(cam.dotSize)
dot:Hide()

do
  local i
  for i = 1, cam.maxParticles do
    local texture = anchor:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(cam.dotPath)
    if cam.trailAdditive then Call(texture, "SetBlendMode", "ADD") end
    Resize(texture, cam.trailSize)
    texture:Hide()
    particles[i] = { texture = texture, live = false, born = 0 }
  end
end

-- Every frame: the feedback, and the right stick hidden again if needed (it
-- may appear after login: PLAYER_LOGIN is EXISTENCE_ONLY here, see
-- core/init.lua). The first quarter-second pass also drops the old
-- development trace from SavedVariables.
local waited = 0
local lastTick
local cleaned = false
anchor:SetScript("OnUpdate", function()
  local now = Now()
  if lastTick then waited = waited + (now - lastTick) end
  lastTick = now
  cam.Suppress()
  if waited >= 0.25 then
    waited = 0
    cam.TraceTurn()
    if not cleaned then
      cleaned = true
      if type(UnrealUIDiagDB) == "table" then UnrealUIDiagDB.cameraTouch = nil end
    end
  end
  Tick()
end)
