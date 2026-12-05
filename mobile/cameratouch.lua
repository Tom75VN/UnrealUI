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
-- stick stay with the client.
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

local function Finger(now)
  local x, y = Cursor()
  if not x then return nil end
  if x ~= cursorX or y ~= cursorY then
    local jump = cursorX and
      (x - cursorX) * (x - cursorX) + (y - cursorY) * (y - cursorY) or 0
    local touchDown = not cursorAt or now - cursorAt >= cam.touchGap or
                      jump > cam.maxJump * cam.maxJump
    cursorX, cursorY, cursorAt = x, y, now
    if touchDown then
      dragging = false
      downX, downY = x, y
      Unmute()
    elseif not dragging and downX and RightSide(downX) and RightSide(x) then
      local dx, dy = x - downX, y - downY
      if dx * dx + dy * dy >= cam.dragStart * cam.dragStart then
        dragging = true
        muting = true
      end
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

-- Hides the right stick (and keeps it hidden if the client shows it again)
-- so its corner takes the same camera drag as the rest of the right half.
-- After a fresh client start the client re-shows it, and hiding it only on
-- the quarter-second pass let it draw in between (a blink, user report
-- 2026-12-01). So its art is also blanked once, like the left stick's
-- (mobile/movestick.lua), it is hidden again from its own OnShow (wrapped,
-- never replaced), and the check runs every frame.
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
      Call(native, "EnableMouse", false)
      Call(native, "Hide")
    end)
  end
  local _, visible = Call(native, "IsVisible")
  if not visible then return end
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
    if not cleaned then
      cleaned = true
      if type(UnrealUIDiagDB) == "table" then UnrealUIDiagDB.cameraTouch = nil end
    end
  end
  Tick()
end)
