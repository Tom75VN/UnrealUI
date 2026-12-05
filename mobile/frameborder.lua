-- unrealUI :: mobile/frameborder.lua
--
-- The mobile windows' bronze frame border (quest journal, Spellbook,
-- Inventory): one nine-slice art set, media/Textures/Mobile/ui/mobile-frame-border-*
-- (tools/make_mobile_journal_frame.py). It is symmetric and transparent
-- outside its rim, so every piece uses its whole canvas. Every frame border
-- of this art goes through Build and Lay, never a copy of the files.

if not UnrealUIMobile then return end

local border = {}
UnrealUIMobile.frameBorder = border

border.PATH = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\ui\\mobile-frame-border-"
-- Piece: file suffix, width and height in texels.
border.PIECES = {
  TL = { "tl", 64, 64 }, TR = { "tr", 64, 64 },
  BL = { "bl", 64, 64 }, BR = { "br", 64, 64 },
  T = { "t", 256, 32 }, B = { "b", 256, 32 },
  L = { "l", 32, 256 }, R = { "r", 32, 256 },
}
border.ORDER = { "TL", "TR", "BL", "BR", "T", "B", "L", "R" }
-- Texels from the outer edge to a fill's edge: under the dark rim, inside
-- the gold line.
border.FILL_INSET = 8

function border.Build(owner, layer)
  local parts = {}
  if not owner or type(owner.CreateTexture) ~= "function" then return parts end
  local index = 1
  while border.ORDER[index] do
    local name = border.ORDER[index]
    local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "BORDER")
    if ok and texture then
      pcall(texture.SetTexture, texture, border.PATH .. border.PIECES[name][1])
      parts[name] = texture
    end
    index = index + 1
  end
  return parts
end

-- Over the whole of `target`; `unit` is UI units per texel. Corners keep
-- their size, edges stretch between them by two-point anchors.
function border.Lay(parts, target, unit)
  if not parts or not target or type(unit) ~= "number" then return false end
  local pieces = border.PIECES
  local index = 1
  while border.ORDER[index] do
    local texture = parts[border.ORDER[index]]
    if texture then pcall(texture.ClearAllPoints, texture) end
    index = index + 1
  end
  local function Corner(name, point)
    local texture = parts[name]
    if texture then
      pcall(texture.SetPoint, texture, point, target, point, 0, 0)
      pcall(texture.SetWidth, texture, pieces[name][2] * unit)
      pcall(texture.SetHeight, texture, pieces[name][3] * unit)
    end
  end
  Corner("TL", "TOPLEFT")
  Corner("TR", "TOPRIGHT")
  Corner("BL", "BOTTOMLEFT")
  Corner("BR", "BOTTOMRIGHT")
  local function Edge(name, firstPoint, first, firstRelative, secondPoint, second, secondRelative, across)
    local texture = parts[name]
    if texture and parts[first] and parts[second] then
      pcall(texture.SetPoint, texture, firstPoint, parts[first], firstRelative, 0, 0)
      pcall(texture.SetPoint, texture, secondPoint, parts[second], secondRelative, 0, 0)
      if across == "height" then
        pcall(texture.SetHeight, texture, pieces[name][3] * unit)
      else
        pcall(texture.SetWidth, texture, pieces[name][2] * unit)
      end
    end
  end
  Edge("T", "TOPLEFT", "TL", "TOPRIGHT", "TOPRIGHT", "TR", "TOPLEFT", "height")
  Edge("B", "BOTTOMLEFT", "BL", "BOTTOMRIGHT", "BOTTOMRIGHT", "BR", "BOTTOMLEFT", "height")
  Edge("L", "TOPLEFT", "TL", "BOTTOMLEFT", "BOTTOMLEFT", "BL", "TOPLEFT", "width")
  Edge("R", "TOPRIGHT", "TR", "BOTTOMRIGHT", "BOTTOMRIGHT", "BR", "TOPRIGHT", "width")
  return true
end
