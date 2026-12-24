-- unrealUI :: core/style.lua
--
-- Shared visual primitives: backdrops, borders, status bars and labels.
-- pfUI modern is the visual baseline -- near-black panels, one thin dark
-- outline, flat bar fills -- but none of pfUI's structure is reproduced here.

if not UnrealUI then return end -- mobile client: see core/init.lua
local U = UnrealUI
local M = U.media

-- ---------------------------------------------------------------------------
-- Borders
--
-- knowledge.json / rendering.backdrop_edge_fractional_not_rasterized: the
-- backdrop edgeFile is retained but a fractional edgeSize is not reliably
-- rasterised, so pfUI's thin outlines simply disappear on this client. The
-- background fill is unaffected.
--
-- unrealUI therefore keeps SetBackdrop for the fill only and draws every
-- outline from four plain textures, which behavior.json /
-- textures.pfui_bar_path.v1 verifies as a working drawing path. An outline is
-- never asked to be thinner than one full draw unit, because the sub-unit
-- request is exactly what fails to appear.
--
-- At the recorded 1920-wide display UIParent measures 1365.33 units, so one
-- physical pixel is ~0.71 units. Rounding up to 1 is the deliberate trade:
-- a slightly heavier border that renders beats a hairline that does not.
-- ---------------------------------------------------------------------------
local EDGES = {
  { "TOPLEFT",    "TOPRIGHT",    "horizontal" },
  { "BOTTOMLEFT", "BOTTOMRIGHT", "horizontal" },
  { "TOPLEFT",    "BOTTOMLEFT",  "vertical"   },
  { "TOPRIGHT",   "BOTTOMRIGHT", "vertical"   },
}

function U.BorderSize()
  return 1
end

-- Builds (or resizes) the four outline textures on a frame.
function U.CreateBorder(frame, thickness)
  if not frame or not frame.CreateTexture then return nil end

  thickness = tonumber(thickness) or U.BorderSize()
  if thickness < 1 then thickness = 1 end

  if not frame.uuiEdges then
    local edges, i = {}, nil
    for i = 1, table.getn(EDGES) do
      local anchor = EDGES[i]
      local edge = frame:CreateTexture(nil, "OVERLAY")
      edge:SetTexture(M.texture.plain)
      -- Start dark rather than at the texture's own white, so a frame is never
      -- outlined in white even for the one frame before it is tinted.
      U.SetColor(edge, M.Unpack(M.color.border))
      edge:SetPoint(anchor[1], frame, anchor[1], 0, 0)
      edge:SetPoint(anchor[2], frame, anchor[2], 0, 0)
      edges[i] = edge
    end
    frame.uuiEdges = edges
  end

  local i
  for i = 1, table.getn(EDGES) do
    if EDGES[i][3] == "horizontal" then
      frame.uuiEdges[i]:SetHeight(thickness)
    else
      frame.uuiEdges[i]:SetWidth(thickness)
    end
  end

  return frame.uuiEdges
end

function U.SetBorderColor(frame, r, g, b, a)
  if not frame or not frame.uuiEdges then return end
  local i
  for i = 1, table.getn(frame.uuiEdges) do
    U.SetColor(frame.uuiEdges[i], r, g, b, a)
  end
end

-- ---------------------------------------------------------------------------
-- Backdrops
-- ---------------------------------------------------------------------------

-- Applies the unrealUI panel look to an existing frame: flat fill plus the
-- explicit outline. Returns the frame for chaining.
function U.CreateBackdrop(frame, options)
  if not frame then return frame end
  options = options or {}

  local background = options.background or M.color.background
  local border = options.border or M.color.border
  -- Optional fill inset on all four sides, for a caller that draws its own
  -- rim and must keep the fill inside it (modules/tooltip.lua).
  local inset = tonumber(options.inset) or 0

  if frame.SetBackdrop then
    -- Only the fill is taken from the backdrop; edgeFile is deliberately
    -- omitted rather than requested and left invisible.
    local ok = pcall(frame.SetBackdrop, frame, {
      bgFile = M.texture.plain,
      tile = false,
      tileSize = 0,
      insets = { left = inset, right = inset, top = inset, bottom = inset },
    })
    if ok then
      pcall(frame.SetBackdropColor, frame, M.Unpack(background))
      -- knowledge.json / rendering.setbackdrop_keeps_native_edge_art
      -- (BEHAVIOR_VERIFIED, USER_CONFIRMED_INGAME): a backdrop table that
      -- omits edgeFile replaces the fill but leaves the frame's stock edge
      -- art drawing on top. It is not an enumerable region, so it survives
      -- StripTextures too; only SetBackdropBorderColor removes it.
      pcall(frame.SetBackdropBorderColor, frame, 0, 0, 0, 0)
    else
      -- No usable backdrop: fall back to a plain fill texture so the panel is
      -- still opaque rather than transparent.
      if not frame.uuiFill and frame.CreateTexture then
        local fill = frame:CreateTexture(nil, "BACKGROUND")
        fill:SetTexture(M.texture.plain)
        fill:SetAllPoints(frame)
        frame.uuiFill = fill
      end
      U.SetColor(frame.uuiFill, M.Unpack(background))
    end
  end

  if options.border ~= false then
    U.CreateBorder(frame, options.thickness)
    U.SetBorderColor(frame, M.Unpack(border))
  end

  return frame
end

-- Toggles a backdrop built by U.CreateBackdrop between its normal fill/outline
-- and fully invisible, without discarding the regions -- so a caller that
-- wants slots to disappear completely (no fill, no outline) can flip it back
-- on later at the same colors instead of recreating the backdrop.
function U.SetBackdropShown(frame, shown)
  if not frame then return end

  if frame.SetBackdrop and frame.uuiFill == nil then
    if shown then
      pcall(frame.SetBackdropColor, frame, M.Unpack(M.color.background))
    else
      pcall(frame.SetBackdropColor, frame, 0, 0, 0, 0)
    end
  elseif frame.uuiFill then
    if shown then
      U.SetColor(frame.uuiFill, M.Unpack(M.color.background))
    else
      U.SetColor(frame.uuiFill, 0, 0, 0, 0)
    end
  end

  local i
  for i = 1, table.getn(frame.uuiEdges or {}) do
    if shown then frame.uuiEdges[i]:Show() else frame.uuiEdges[i]:Hide() end
  end
end

function U.SetBackgroundColor(frame, r, g, b, a)
  if not frame then return end
  if frame.uuiFill then
    U.SetColor(frame.uuiFill, r, g, b, a)
    return
  end
  if frame.SetBackdropColor then
    pcall(frame.SetBackdropColor, frame,
          tonumber(r) or 0, tonumber(g) or 0, tonumber(b) or 0, tonumber(a) or 1)
  end
end

-- Creates a new styled panel.
function U.CreatePanel(parent, options)
  local frame = CreateFrame("Frame", (options and options.name) or nil,
                            parent or UIParent)
  frame:SetWidth((options and options.width) or 100)
  frame:SetHeight((options and options.height) or 20)
  return U.CreateBackdrop(frame, options)
end

-- Keep a bag-family window above the HUD and under the interface windows
-- (user request, 2026-09-29, every theme).
--
-- History: the windows were first raised to TOOLTIP so a world object's tooltip
-- could not draw over them (probe worldhover.suppression.v1: only TOOLTIP put
-- the window on top, because GameTooltip lives there), which covered every
-- window and dialog. 2026-09-21 they were dropped to BACKGROUND so nothing could
-- sit below them -- but that also put them under the HUD (unit frames, action
-- bars, bag bar, trackers), which are all LOW.
--
-- LOW, lifted high inside it. The HUD is LOW at low levels, so a high level
-- draws the bag over it; the stock interface panels (character, spellbook,
-- ...) are MEDIUM, one strata up, so they draw over the bag whatever level
-- either has. Caveat from 2026-09-21: a LOW attempt once left the Social window
-- under the bag "because this client's own panels are not all MEDIUM". That
-- window is now drawn by UnrealUI's housing; if any window still comes out
-- underneath, measure its GetFrameStrata rather than lowering this again.
--
-- The level argument orders the bag family against itself (the bank has to stay
-- above the carried bag's nested slot layers) and above the HUD's levels; it
-- never crosses a strata.
--
-- Consequences, accepted with the request: a world object's tooltip can draw
-- over these windows again, and MEDIUM HUD (micro bar, native aura buttons)
-- draws over them.
function U.LowerWindowBelowInterface(frame, level)
  if not frame then return false end

  local ok = pcall(frame.SetFrameStrata, frame, "LOW")
  pcall(frame.SetFrameLevel, frame, level or 100)
  return ok and true or false
end

-- ---------------------------------------------------------------------------
-- Status bars
--
-- Not the client's StatusBar widget. unrealUI's first unit frames built one,
-- created the fill as a texture object and handed it to SetStatusBarTexture,
-- and the result on screen was a fixed green block hanging outside the frame's
-- bounds instead of a bar: the fill kept its creation tint and was not laid out
-- from the bar's value at all.
--
-- UnrealPfUI does not use the widget either. api/ui-widgets.lua builds every
-- bar from a plain frame plus two textures and computes the fill extent itself
-- by re-anchoring the fill's far corner (CreateStatusBar / DisplayValue). That
-- is a working implementation on this client, so unrealUI matches it -- and it
-- only needs plain textures, which behavior.json / textures.pfui_bar_path.v1
-- verifies.
--
-- The object keeps the Vanilla method names (SetMinMaxValues / SetValue /
-- GetValue / GetMinMaxValues / SetOrientation) so callers read like normal bar
-- code. They are unrealUI's own functions on a plain Frame, not overrides of a
-- client widget: a Frame has none of these to begin with.
--
-- knowledge.json / statusbar.native_widget_fill_not_laid_out.
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- Prediction segments
--
-- Extra fills chained onto the end of the real one, in ElvUI's arrangement:
--
--   horizontal   [ CURRENT HEALTH ][ YOUR HEAL ][ OTHER HEALS ]
--   vertical     the same stack, built upward from the bottom
--
-- Each segment is measured against the bar's own 0 -> max range, exactly as
-- ElvUI's prediction StatusBars are, so a heal worth 20% of maximum health
-- occupies 20% of the bar. The first starts precisely at the right edge of the
-- health fill and the second precisely at the right edge of the first: no gap,
-- no overlap, and no overflow past the bar's end (ElvUI's maxOverflow default
-- of 0, which is also all this bar could draw).
--
-- This is a shared status-bar capability rather than a unit-frame texture
-- because it is pure bar arithmetic -- the same code answers "incoming heal"
-- for a health bar and would answer any other pending-value question -- and
-- because it has to be recomputed by exactly the same paths that move the fill
-- (SetValue, SetMinMaxValues, SetOrientation).
--
-- Nothing is created until a caller asks for a non-zero prediction, so a bar
-- that never predicts costs one nil check per fill update.
-- ---------------------------------------------------------------------------

-- Lays one segment between two extents along the bar, or hides it. Sub-pixel
-- segments are dropped rather than drawn: a heal worth less than a pixel would
-- otherwise flicker a hairline on and off with every tick.
local function PlaceStatusBarSegment(bar, segment, size, from, to)
  if not segment then return end

  if to - from < 1 then
    segment:Hide()
    return
  end

  segment:ClearAllPoints()
  if bar.uuiVertical then
    segment:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -(size - to))
    segment:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, from)
  else
    segment:SetPoint("TOPLEFT", bar, "TOPLEFT", from, 0)
    segment:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -(size - to), 0)
  end
  segment:Show()
end

local function UpdateStatusBarPrediction(bar)
  local mineSegment = bar.uuiPredictTexture
  local otherSegment = bar.uuiPredictOtherTexture
  if not mineSegment and not otherSegment then return end

  -- Runs on every step of an animated fill, nearly always with nothing
  -- pending: the segments are hidden once, not on each step.
  local mine = bar.uuiPredict or 0
  local others = bar.uuiPredictOther or 0
  if mine <= 0 and others <= 0 then
    if bar.uuiPredictDrawn == false then return end
    bar.uuiPredictDrawn = false
    if mineSegment then mineSegment:Hide() end
    if otherSegment then otherSegment:Hide() end
    return
  end
  bar.uuiPredictDrawn = true

  local size
  if bar.uuiVertical then
    size = tonumber(bar:GetHeight())
  else
    size = tonumber(bar:GetWidth())
  end
  size = size or 0

  local range = (bar.uuiMax or 0) - (bar.uuiMin or 0)

  if range <= 0 or size <= 0 then
    if mineSegment then mineSegment:Hide() end
    if otherSegment then otherSegment:Hide() end
    return
  end

  local scale = size / range
  local from = scale * ((bar.uuiValue or 0) - (bar.uuiMin or 0))
  if from < 0 then from = 0 end
  if from > size then from = size end

  -- Chained, and both clamped at the bar's end: your heal is drawn first
  -- because it is the one you can still decide not to cast, so an overheal
  -- that is yours is the one that gets squeezed out at the boundary.
  local mineEnd = from + scale * mine
  if mineEnd > size then mineEnd = size end

  local otherEnd = mineEnd + scale * others
  if otherEnd > size then otherEnd = size end

  PlaceStatusBarSegment(bar, mineSegment, size, from, mineEnd)
  PlaceStatusBarSegment(bar, otherSegment, size, mineEnd, otherEnd)
end

local FILL_STEP = 0.05   -- units

local function UpdateStatusBarFill(bar)
  UpdateStatusBarPrediction(bar)

  local fill = bar.uuiFillTexture
  if not fill then return end

  local vertical = bar.uuiVertical and true or false
  -- The bar holds its own readers: this runs for each moving bar every frame.
  if not bar.uuiReadShown then
    bar.uuiReadWidth = U.Method(bar, "GetWidth")
    bar.uuiReadHeight = U.Method(bar, "GetHeight")
    bar.uuiReadShown = U.Method(fill, "IsShown")
  end
  local size = tonumber(vertical and bar.uuiReadHeight(bar) or
                        not vertical and bar.uuiReadWidth(bar)) or 0

  local range = (bar.uuiMax or 0) - (bar.uuiMin or 0)
  local extent = 0
  if range > 0 and size > 0 then
    extent = size / range * ((bar.uuiValue or 0) - (bar.uuiMin or 0))
  end

  if extent < 0 then extent = 0 end
  if extent > size then extent = size end

  -- A zero-extent texture is hidden rather than left at zero size: a texture
  -- asked for no width is exactly the case that rendered as a stray block.
  if extent <= 0 then
    fill:Hide()
    return
  end

  -- An animated bar (core/statusbarfx.lua) comes here on every frame, for its
  -- last stretch by less than any screen can draw. Only this function anchors
  -- the fill, so its far corner is moved only once it is FILL_STEP away from
  -- where it was last put.
  local inset = size - extent
  local drawn = bar.uuiFillInset
  if not drawn or bar.uuiFillVertical ~= vertical or
     math.abs(drawn - inset) >= FILL_STEP or (inset == 0 and drawn ~= 0) then
    bar.uuiFillInset, bar.uuiFillVertical = inset, vertical
    fill:ClearAllPoints()
    if vertical then
      fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -inset)
      fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    else
      fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
      fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -inset, 0)
    end
  end
  -- Read, not remembered: a cast bar hides and shows its fill itself.
  if not bar.uuiReadShown(fill) then fill:Show() end
end

local function BarSetMinMaxValues(self, minimum, maximum)
  minimum = tonumber(minimum) or 0
  maximum = tonumber(maximum) or 0
  if self.uuiMin == minimum and self.uuiMax == maximum then return end
  self.uuiMin = minimum
  self.uuiMax = maximum
  UpdateStatusBarFill(self)
end

local function BarGetMinMaxValues(self)
  return self.uuiMin, self.uuiMax
end

local function BarSetValue(self, value)
  value = tonumber(value) or 0
  if self.uuiValue == value then return end
  self.uuiValue = value
  UpdateStatusBarFill(self)
end

local function BarGetValue(self)
  return self.uuiValue
end

local function BarSetOrientation(self, mode)
  local vertical = (type(mode) == "string" and string.upper(mode) == "VERTICAL")
  if self.uuiVertical == vertical then return end
  self.uuiVertical = vertical
  UpdateStatusBarFill(self)
end

function U.CreateStatusBar(parent, options)
  options = options or {}

  local bar = CreateFrame("Frame", options.name, parent or UIParent)
  bar:SetWidth(options.width or 100)
  bar:SetHeight(options.height or 12)

  -- Background sits behind the fill and shows the depleted portion.
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture(M.texture.plain)
  bg:SetAllPoints(bar)
  U.SetColor(bg, M.Unpack(options.background or M.color.healthBg))
  bar.uuiBackground = bg

  local fill = bar:CreateTexture(nil, "ARTWORK")
  fill:SetTexture(options.texture or M.texture.plain)
  -- A fill drawn from part of its file (the raid power strip's 7 of 8 rows).
  -- Only set when asked, so no other bar's coordinates are touched.
  local crop = options.crop
  if crop then
    pcall(fill.SetTexCoord, fill, crop[1], crop[2], crop[3], crop[4])
  end
  U.SetColor(fill, M.Unpack(options.color or M.color.health))
  bar.uuiFillTexture = fill

  -- Remembered rather than read back off the texture when a prediction segment
  -- needs it: GetTexture is not verified to return the path that was set on
  -- this client, and a segment must never guess its own material.
  bar.uuiTexturePath = options.texture or M.texture.plain

  bar.uuiMin, bar.uuiMax, bar.uuiValue = 0, 1, 1
  bar.uuiVertical = (options.orientation == "VERTICAL")

  bar.SetMinMaxValues = BarSetMinMaxValues
  bar.GetMinMaxValues = BarGetMinMaxValues
  bar.SetValue = BarSetValue
  bar.GetValue = BarGetValue
  bar.SetOrientation = BarSetOrientation

  UpdateStatusBarFill(bar)
  return bar
end

-- ---------------------------------------------------------------------------
-- Nine-slice
--
-- One sheet cell drawn as nine textures: the corners keep a single uniform
-- scale, the edges stretch along their own axis and the middle both ways, so
-- framed art can grow in one direction without its rounded corners
-- deforming. options: texture, sheet = { width, height } in pixels,
-- cell = { left, top, right, bottom } in sheet pixels, cuts = { left, top,
-- right, bottom } corner sizes in pixels from each cell edge, layer.
-- Returns a group whose Show, Hide and SetVertexColor reach every piece;
-- U.LayoutNineSlice places it.
-- ---------------------------------------------------------------------------
function U.CreateNineSlice(parent, options)
  if not parent or type(options) ~= "table" then return nil end
  local sheet, cell, cuts = options.sheet, options.cell, options.cuts
  local xs = { cell[1], cell[1] + cuts.left, cell[3] - cuts.right, cell[3] }
  local ys = { cell[2], cell[2] + cuts.top, cell[4] - cuts.bottom, cell[4] }
  local group = { pieces = {}, cuts = cuts }
  local row, col
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = parent:CreateTexture(nil, options.layer or "BACKGROUND")
      piece:SetTexture(options.texture)
      piece:SetTexCoord(xs[col] / sheet[1], xs[col + 1] / sheet[1],
                        ys[row] / sheet[2], ys[row + 1] / sheet[2])
      group.pieces[(row - 1) * 3 + col] = piece
    end
  end

  function group:Show()
    self.shown = true
    local i
    for i = 1, 9 do
      if self.pieces[i].uuiEmpty then self.pieces[i]:Hide()
      else self.pieces[i]:Show() end
    end
  end
  function group:Hide()
    self.shown = false
    local i
    for i = 1, 9 do self.pieces[i]:Hide() end
  end
  function group:SetVertexColor(r, g, b, a)
    local i
    for i = 1, 9 do self.pieces[i]:SetVertexColor(r, g, b, a) end
  end
  return group
end

-- Places a nine-slice around `frame` (width x height). scale: units per
-- texel for the corners and edge thickness. outset: how many texels of the
-- cell lie outside the frame on each side ({ left, top, right, bottom },
-- default 0), so a frame's rect can map onto a window inside the art. The
-- scale shrinks if the corners would otherwise meet.
function U.LayoutNineSlice(group, frame, scale, width, height, outset)
  if not group or not frame then return end
  local c = group.cuts
  outset = outset or {}
  local oL, oT = outset.left or 0, outset.top or 0
  local oR, oB = outset.right or 0, outset.bottom or 0
  local k = tonumber(scale) or 1
  local across = (c.left - oL) + (c.right - oR)
  if across > 0 and across * k > width then k = width / across end
  local down = (c.top - oT) + (c.bottom - oB)
  if down > 0 and down * k > height then k = height / down end

  -- Each piece takes ONE point, the frame's TOPLEFT, plus an explicit size.
  -- Two-point anchoring was observed failing here (user screenshot,
  -- 2026-11-26): the right-edge and bottom-edge pieces -- TOPLEFT on one of
  -- the frame's points and BOTTOMRIGHT on its BOTTOMRIGHT -- never drew,
  -- while every piece whose two points shared a corner did. Cause not
  -- measured; one point and a size sidesteps it.
  -- Column edges right of the frame's left, row edges down from its top.
  local xs = { -oL * k, (c.left - oL) * k,
               width - (c.right - oR) * k, width + oR * k }
  local ys = { -oT * k, (c.top - oT) * k,
               height - (c.bottom - oB) * k, height + oB * k }
  local row, col
  for row = 1, 3 do
    for col = 1, 3 do
      local piece = group.pieces[(row - 1) * 3 + col]
      local w, h = xs[col + 1] - xs[col], ys[row + 1] - ys[row]
      piece:ClearAllPoints()
      piece:SetPoint("TOPLEFT", frame, "TOPLEFT", xs[col], -ys[row])
      -- A texture asked for no size renders as a stray block on this client
      -- (UpdateStatusBarFill above), so an empty middle is hidden instead.
      piece.uuiEmpty = w < 0.01 or h < 0.01
      if not piece.uuiEmpty then
        piece:SetWidth(w)
        piece:SetHeight(h)
      end
      if piece.uuiEmpty or group.shown == false then
        piece:Hide()
      else
        piece:Show()
      end
    end
  end
end

-- Re-measures the fill and prediction segments after a caller resizes the
-- bar: SetWidth/SetHeight do not reach UpdateStatusBarFill, and SetValue
-- skips an unchanged value. modules/raidframes.lua resizes from its settings.
function U.RefreshStatusBar(bar)
  if bar and bar.uuiFillTexture then UpdateStatusBarFill(bar) end
end

function U.SetStatusBarColor(bar, r, g, b, a)
  if not bar or not bar.uuiFillTexture then return end
  U.SetColor(bar.uuiFillTexture, r, g, b, a)
end

-- The prediction segments follow the fill. A health bar switches material at
-- runtime -- normTex2 for target, party and class colouring, flat otherwise
-- (modules/unitframes.lua, ApplyHealthColor) -- and an incoming-heal band left
-- on the old one would sit flat beside a shaded fill.
function U.SetStatusBarTexture(bar, texture)
  if not bar or not bar.uuiFillTexture then return end

  texture = texture or M.texture.plain
  if bar.uuiTexturePath == texture then return end
  bar.uuiTexturePath = texture

  bar.uuiFillTexture:SetTexture(texture)
  if bar.uuiPredictTexture then
    bar.uuiPredictTexture:SetTexture(texture)
  end
  if bar.uuiPredictOtherTexture then
    bar.uuiPredictOtherTexture:SetTexture(texture)
  end
end

-- OVERLAY, not ARTWORK: the segments never overlap the fill, but a bar whose
-- fill carries a gradient texture must not be able to draw over it if a future
-- caller ever does overlap them.
--
-- The segment is built on the bar's own texture rather than a flat one, which
-- is how ElvUI does it -- its prediction StatusBars take the health bar's
-- statusbar texture, so the incoming band is the same material as the health
-- beside it at a different tint, and the seam between them is a colour change
-- and nothing else. U.SetStatusBarTexture keeps existing segments in step when
-- the bar changes material later.
local function CreateStatusBarSegment(bar, color)
  local segment = bar:CreateTexture(nil, "OVERLAY")
  segment:SetTexture(bar.uuiTexturePath or M.texture.plain)
  U.SetColor(segment, M.Unpack(color))
  segment:Hide()
  return segment
end

-- How far past the current value the bar should show pending change, in the
-- bar's own units: `mine` is drawn first, `others` chained onto its end. Zero
-- (or nil) clears either one. Each segment is created on the first non-zero
-- call and reused after that, so a bar that is asked for zero before it ever
-- predicts stays exactly as cheap as one that has no prediction at all -- and a
-- client that can only ever answer for the player never builds the second
-- texture at all.
function U.SetStatusBarPrediction(bar, mine, others)
  if not bar then return end

  mine = tonumber(mine) or 0
  others = tonumber(others) or 0
  if mine < 0 then mine = 0 end
  if others < 0 then others = 0 end

  local wanted = (mine > 0 or bar.uuiPredictTexture) and true or false
  local wantedOther = (others > 0 or bar.uuiPredictOtherTexture) and true or false
  if not wanted and not wantedOther then return end
  if bar.uuiPredict == mine and bar.uuiPredictOther == others then return end

  bar.uuiPredict = mine
  bar.uuiPredictOther = others

  if mine > 0 and not bar.uuiPredictTexture then
    bar.uuiPredictTexture =
      CreateStatusBarSegment(bar, M.color.healPredictionMine)
  end
  if others > 0 and not bar.uuiPredictOtherTexture then
    bar.uuiPredictOtherTexture =
      CreateStatusBarSegment(bar, M.color.healPredictionOthers)
  end

  UpdateStatusBarPrediction(bar)
end

-- ---------------------------------------------------------------------------
-- Radial wipe
--
-- The clock wipe: a dark quarter that starts covering the whole square and is
-- eaten away clockwise from twelve, clearing exactly at 100%. It is shared by
-- the aura, HoT, raid, stance, pet and radial menu icons.
--
-- It is addon-drawn because this client renders nothing from the native
-- shape. knowledge.json / cooldown.model_swipe_not_rendered: CreateFrame(
-- "Model", name, button, "CooldownFrameTemplate") driven by
-- CooldownFrame_SetTimer -- UnrealPfUI's vanilla branch, COOLDOWN_FRAME_TYPE in
-- compat/vanilla.lua -- produces a frame but no wipe, USER_CONFIRMED_INGAME on
-- a live spell cooldown. The client's own action bar does wipe, so it draws
-- that internally rather than through a widget an addon can create.
--
-- Every step of the wipe is one cell of a baked sheet
-- (tools/make_mobile_cooldown_wipe.py), as on the action bars and the mobile
-- spell buttons: a wipe is one texture, and a step only changes its texture
-- coordinates. It was 4 quads plus a strip and a soft edge per row, up to 44
-- textures an icon, and a frame costs by its textures here
-- (actionbars.frame_cost_scales_with_regions).
-- ---------------------------------------------------------------------------
local WIPE_SHEET = {
  path = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\cooldown-wipe-square",
  columns = 16, rows = 8, cells = 128,
  -- Half a texel of the 64-unit cell, so no neighbour cell bleeds in.
  trimX = 0.5 / 1024, trimY = 0.5 / 512,
}

-- Work census for the wipe, read by core/perf.lua. Counted only while
-- U.perfActive, so an ordinary session pays one boolean read per redraw.
local wipeWork = { applies = 0, writes = 0 }

function U.RadialWipeStats()
  return { applies = wipeWork.applies, writes = wipeWork.writes }
end

function U.ResetRadialWipeStats()
  wipeWork.applies, wipeWork.writes = 0, 0
end

-- The texture is created on the first draw, not with its owner: most buttons
-- and icons never sweep.
local function BuildRadialWipe(wipe)
  local texture = wipe.frame:CreateTexture(nil, wipe.layer)
  texture:SetTexture(WIPE_SHEET.path)
  U.SetColor(texture, M.Unpack(wipe.color))
  texture:SetPoint("TOPLEFT", wipe.frame, "TOPLEFT", 0, 0)
  texture:SetWidth(wipe.size)
  texture:SetHeight(wipe.size)
  texture:Hide()
  wipe.texture = texture
  return texture
end

-- The side of the square the wipe covers, from its frame's top left corner.
function U.SizeRadialWipe(wipe, size)
  if not wipe then return end

  size = tonumber(size) or 0
  if size <= 0 or size == wipe.size then return end

  wipe.size = size
  local texture = wipe.texture
  if texture then
    texture:SetWidth(size)
    texture:SetHeight(size)
  end
end

function U.CreateRadialWipe(frame, options)
  if not frame or not frame.CreateTexture then return nil end
  options = options or {}

  local wipe = {
    frame = frame,
    layer = options.layer or "BACKGROUND",
    color = options.color or M.color.cooldownWipe,
    size = 0,
  }

  local okWidth, width = pcall(frame.GetWidth, frame)
  U.SizeRadialWipe(wipe, okWidth and width or options.size)
  return wipe
end

function U.HideRadialWipe(wipe)
  if not wipe or not wipe.shown then return end
  wipe.shown = nil
  wipe.texture:Hide()
end

function U.SetRadialWipeColor(wipe, r, g, b, a)
  if not wipe then return end
  wipe.color = { r, g, b, a }
  if wipe.texture then U.SetColor(wipe.texture, r, g, b, a) end
end

-- progress is 0..1 of the way through the cooldown, so the dark area is what is
-- left: 0 covers the square, 1 clears it.
function U.SetRadialWipeProgress(wipe, progress)
  if not wipe or wipe.size <= 0 then return end

  progress = tonumber(progress) or 0
  if progress >= 1 then U.HideRadialWipe(wipe) return end
  if progress < 0 then progress = 0 end
  if U.perfActive then wipeWork.applies = wipeWork.applies + 1 end

  local sheet = WIPE_SHEET
  local texture = wipe.texture or BuildRadialWipe(wipe)
  local cell = math.floor(progress * sheet.cells)
  if cell ~= wipe.cell then
    wipe.cell = cell
    local columns, rows = sheet.columns, sheet.rows
    local row = math.floor(cell / columns)
    local column = cell - row * columns
    texture:SetTexCoord(column / columns + sheet.trimX,
                        (column + 1) / columns - sheet.trimX,
                        row / rows + sheet.trimY,
                        (row + 1) / rows - sheet.trimY)
    if U.perfActive then wipeWork.writes = wipeWork.writes + 1 end
  end
  if not wipe.shown then
    wipe.shown = true
    texture:Show()
  end
end

-- ---------------------------------------------------------------------------
-- Text
--
-- knowledge.json / fonts.stretched_justification_ignored: horizontal
-- justification can be ignored on a region stretched between two corners.
-- Labels are therefore anchored to the single edge they belong to; callers
-- should place them with one SetPoint, not two.
-- ---------------------------------------------------------------------------
-- options.inherits names a stock font object to inherit from. It matters when
-- U.ResolveFont finds no path this client will resize: a fontstring created
-- with no template and no working SetFont has no font at all, and inheriting a
-- stock object is the only thing guaranteeing the text appears. The template
-- form is attempted first and dropped if this client rejects the extra
-- argument, since neither shape is verified in the compact DB.
function U.CreateLabel(parent, options)
  if not parent or not parent.CreateFontString then return nil end
  options = options or {}

  local layer = options.layer or "OVERLAY"
  local ok, label = false, nil

  if options.inherits then
    ok, label = pcall(parent.CreateFontString, parent, options.name, layer,
                      options.inherits)
  end

  if not ok or not label then
    ok, label = pcall(parent.CreateFontString, parent, options.name, layer)
  end
  if not ok or not label then return nil end

  U.SetFont(label, options.size or M.fontSize.normal, options.flags,
            options.fontRole, options.privateFont and options.shadow == false)
  if options.shadow == false and not options.privateFont then
    U.ClearTextShadow(label)
  elseif options.shadowOffset or options.shadowColor then
    U.SetTextShadow(label, options.shadowOffset, options.shadowColor)
  end

  local color = options.color or M.color.text
  pcall(label.SetTextColor, label, M.Unpack(color))

  if options.justify then
    pcall(label.SetJustifyH, label, options.justify)
  end

  -- A FontString with no explicit width grows to the full text width and can
  -- draw beyond its owning panel. Settings widgets pass their available width
  -- through this shared option so both normal words and long, unbroken values
  -- stay inside the interface. UnrealPfUI uses SetNonSpaceWrap on this client;
  -- keep the call guarded because the compact runtime DB has no direct record.
  if options.width then
    pcall(label.SetWidth, label, options.width)
  end
  if options.height then
    pcall(label.SetHeight, label, options.height)
  end
  if options.nonSpaceWrap ~= nil and label.SetNonSpaceWrap then
    pcall(label.SetNonSpaceWrap, label, options.nonSpaceWrap and true or false)
  end

  return label
end

-- ---------------------------------------------------------------------------
-- Buttons
--
-- knowledge.json / buttons.plain_settext_no_fontstring: an untemplated Button
-- accepts SetText without ever showing a FontString, so the label is a region
-- unrealUI creates and owns rather than the Button's own text.
--
-- Button is also the widget type this client is known to route mouse input to
-- (frames.movable_drag_requires_button_handle), so it is used even where a
-- clickable Frame would do in Vanilla.
-- ---------------------------------------------------------------------------
-- This client vertically centres a FontString's glyphs within its own
-- height rather than its cap-height, which sits the text a couple of pixels
-- above true visual centre inside a button. Every button label -- whether
-- unrealUI creates the FontString (U.CreateButton) or reuses a native one
-- (U.StyleStockButton) -- goes through this single offset, so correcting it
-- here re-centres every button label in every UnrealUI interface at once.
U.BUTTON_LABEL_OFFSET_Y = -2

function U.CenterButtonLabel(label, button)
  if not label or not button then return end
  pcall(label.ClearAllPoints, label)
  pcall(label.SetPoint, label, "CENTER", button, "CENTER", 0, U.BUTTON_LABEL_OFFSET_Y)
end

function U.CreateButton(parent, options)
  options = options or {}

  local width = options.width or 100
  local height = options.height or 22

  local button = CreateFrame("Button", options.name, parent or UIParent)
  button:SetWidth(width)
  button:SetHeight(height)
  pcall(button.EnableMouse, button, true)

  U.CreateBackdrop(button, options)

  local label = U.CreateLabel(button, {
    size = options.size or M.fontSize.normal,
    color = options.textColor or M.color.text,
    inherits = options.inherits or "GameFontNormal",
    width = math.max(1, width - 8),
    height = math.max(1, height - 4),
    nonSpaceWrap = true,
  })
  if label then
    U.CenterButtonLabel(label, button)
    label:SetText(options.text or "")
  end
  button.label = label

  -- Closures over `button`, never `this`: scripts.handler_arguments_direct
  -- means the handler argument shape is not guaranteed.
  button:SetScript("OnEnter", function()
    U.SetBorderColor(button, M.Unpack(options.hoverBorder or M.color.moverEdge))
  end)
  button:SetScript("OnLeave", function()
    U.SetBorderColor(button, M.Unpack(options.border or M.color.border))
  end)

  if type(options.onClick) == "function" then
    button:SetScript("OnClick", options.onClick)
  end

  return button
end

-- ---------------------------------------------------------------------------
-- Stripping stock art
--
-- knowledge.json / rendering.native_texture_strip_requires_alpha and
-- frames.stock_singletons_structure_nonvanilla: stock windows do not reliably
-- expose the regions upstream skins assume, and a texture can survive Hide().
-- Enumerate what is actually there and use the clear + hide + alpha-0 path.
--
-- This is a primitive only. Each stock window still needs its own
-- capability-checked skin; see the native-interface work, not this file.
-- ---------------------------------------------------------------------------
function U.StripTextures(frame, keep)
  if not frame or not frame.GetRegions then return 0 end

  local ok, regions = pcall(function() return { frame:GetRegions() } end)
  if not ok or type(regions) ~= "table" then return 0 end

  local stripped, i = 0, nil
  for i = 1, table.getn(regions) do
    local region = regions[i]
    local isTexture = false
    if region and region.GetObjectType then
      local typeOk, objectType = pcall(region.GetObjectType, region)
      isTexture = typeOk and objectType == "Texture"
    end

    if isTexture and not (keep and keep[region]) then
      U.HideRegion(region)
      stripped = stripped + 1
    end
  end

  return stripped
end
