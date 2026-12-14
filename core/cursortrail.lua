-- unrealUI :: core/cursortrail.lua
--
-- The glow trail behind a moving point, both clients: pooled particles, each
-- shrinking and fading where it was laid. Drivers: mobile/cameratouch.lua (the
-- finger while it turns the camera) and modules/cursortrail.lua (the desktop
-- cursor). Particles are round, so nothing needs rotating; they are additive,
-- and the alpha blend they fall back to also works with the textures.
--
-- A style is { size, alpha, life, spacing, shrink, count }: a particle's side
-- and alpha when laid, its seconds to fade out (sets the length), the travel
-- between two particles, the share of its side it loses, and the pool size.

if not UnrealUI then return end
local U = UnrealUI

local CT = {}
U.cursorTrail = CT

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
CT.dotPath = TEXTURES .. "CameraTouch_Dot"
-- The same art in white, for the RGB trail to tint.
CT.whitePath = TEXTURES .. "CameraTouch_DotWhite"

CT.hueSpeed = 0.35     -- RGB trail: colour cycles per second
CT.saturation = 0.6    -- RGB trail

-- Texture:SetAlpha darkens on this client; vertex alpha is translucent.
-- r, g, b default to white: the texture's own colours.
function CT.Opacity(texture, alpha, r, g, b)
  pcall(texture.SetVertexColor, texture, r or 1, g or 1, b or 1, alpha)
end

-- The RGB trail's colour at `now`.
function CT.Hue(now)
  local h = now * CT.hueSpeed
  h = (h - math.floor(h)) * 6
  local sector = math.floor(h)
  local f = h - sector
  local low = 1 - CT.saturation
  local down, up = 1 - CT.saturation * f, 1 - CT.saturation * (1 - f)
  if sector == 0 then return 1, up, low
  elseif sector == 1 then return down, 1, low
  elseif sector == 2 then return low, 1, up
  elseif sector == 3 then return low, down, 1
  elseif sector == 4 then return up, low, 1 end
  return 1, low, down
end

local function Resize(texture, side)
  texture:SetWidth(side)
  texture:SetHeight(side)
end

-- Builds the pool on `anchor`, a frame at UIParent's bottom left: positions are
-- in UIParent units from there.
function CT.New(anchor, style)
  local trail = { anchor = anchor, style = style, particles = {},
                  nextParticle = 1, live = 0 }
  local i
  for i = 1, style.count do
    local texture = anchor:CreateTexture(nil, "ARTWORK")
    texture:SetTexture(CT.dotPath)
    if texture.SetBlendMode then pcall(texture.SetBlendMode, texture, "ADD") end
    Resize(texture, style.size)
    texture:Hide()
    trail.particles[i] = { texture = texture, live = false, born = 0 }
  end
  return trail
end

function CT.SetTexture(trail, path)
  local i
  for i = 1, trail.style.count do trail.particles[i].texture:SetTexture(path) end
end

-- One particle at (x, y); it stays there for its whole life. A full pool
-- reuses the oldest.
local function Spawn(trail, x, y, now, rainbow)
  local style = trail.style
  local entry = trail.particles[trail.nextParticle]
  trail.nextParticle = trail.nextParticle + 1
  if trail.nextParticle > style.count then trail.nextParticle = 1 end
  if not entry.live then trail.live = trail.live + 1 end
  entry.live = true
  entry.born = now

  local texture = entry.texture
  texture:ClearAllPoints()
  texture:SetPoint("CENTER", trail.anchor, "BOTTOMLEFT", x, y)
  Resize(texture, style.size)
  if rainbow then
    entry.r, entry.g, entry.b = CT.Hue(now)
  else
    entry.r, entry.g, entry.b = nil, nil, nil
  end
  CT.Opacity(texture, style.alpha, entry.r, entry.g, entry.b)
  texture:Show()
end

-- A new stroke begins at (x, y): nothing joins it to the one before.
function CT.Start(trail, x, y)
  trail.sampleX, trail.sampleY = x, y
end

-- Lays particles every `spacing` from the last sample towards (x, y).
function CT.Extend(trail, x, y, now, rainbow)
  local spacing = trail.style.spacing
  local dx, dy = x - trail.sampleX, y - trail.sampleY
  local distance = math.sqrt(dx * dx + dy * dy)
  while distance >= spacing do
    local ratio = spacing / distance
    trail.sampleX = trail.sampleX + dx * ratio
    trail.sampleY = trail.sampleY + dy * ratio
    Spawn(trail, trail.sampleX, trail.sampleY, now, rainbow)
    dx, dy = x - trail.sampleX, y - trail.sampleY
    distance = math.sqrt(dx * dx + dy * dy)
  end
end

function CT.Fade(trail, now)
  if trail.live < 1 then return end
  local style = trail.style
  local i
  for i = 1, style.count do
    local entry = trail.particles[i]
    if entry.live then
      local age = now - entry.born
      if age >= style.life then
        entry.live = false
        entry.texture:Hide()
        trail.live = trail.live - 1
      else
        local spent = age / style.life
        Resize(entry.texture, style.size * (1 - style.shrink * spent))
        CT.Opacity(entry.texture, style.alpha * (1 - spent) * (1 - spent),
                   entry.r, entry.g, entry.b)
      end
    end
  end
end

function CT.Clear(trail)
  local i
  for i = 1, trail.style.count do
    trail.particles[i].live = false
    trail.particles[i].texture:Hide()
  end
  trail.live = 0
end
