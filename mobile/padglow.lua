-- unrealUI :: mobile/padglow.lua
--
-- Both clients (desktop: modules/gamepadhost.lua): the controller focus glow (user request 2026-12-06), shown
-- wherever the pad moves from element to element, around the one that A
-- would press. A soft gold 9-slice glow (media/Textures/Mobile/pad-glow,
-- built by tools/make_mobile_pad_glow.py from the user's image) that pulses
-- slowly.
--
-- Two users:
-- - Addon windows that run their own pad focus (quickpad.lua) make a glow
--   with PG.New and Attach it to the focused button.
-- - Every client window the client's pad cursor walks (the login tip, the
--   Game Menu, the unit menu and its submenus, ...): the node the cursor is
--   on (GamepadCursor_TrackNode, gamepad.md) gets the glow, and the client's
--   own cursor box (GamepadCursorHighlight) is made transparent. Its A hint
--   stays (gamepadlegend.lua draws it as a glyph).
--
-- The glow is tinted through the vertex colour (Texture:SetAlpha darkens on
-- this client; quickactions.lua).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not (UnrealUIMobile or UnrealUI.padHost) then return end

local PG = {
  M = UnrealUIMobile or UnrealUI.padHost,
  U = UnrealUI,
  texture = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\pad-glow",
  -- Texture geometry (make_mobile_pad_glow.py): 256 square, the line 48
  -- texels in from each edge, corners cut at 104.
  size = 256, line = 48, cut = 104,
  -- UIParent units per texel: the glow reaches about 14 units each side of
  -- the line, its corners about 15 round.
  scale = 0.3,
  -- A framed panel (mobile/frameborder.lua art): a line twice as thick with
  -- that art's corners, lying over its gold line (user request 2026-12-13,
  -- design/core.md). `x`, `y`: the art's texels from the frame's edge in to
  -- the line, at the sides and at the top and bottom.
  panel = {
    texture = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\pad-glow-panel",
    scale = 0.6, x = 4, y = 12,
  },
  -- An icon with its own border (`uuiPadRim`, windowpad.lua): the panel's
  -- tight corners, a line near twice as thick (user request 2026-12-14).
  rim = {
    texture = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\pad-glow-panel",
    scale = 0.55,
  },
  -- An icon in a grid of gold-rimmed icons, where the gold glow is lost (the
  -- Auction House's Sell bags, user request 2026-12-14): over the rim glow a
  -- white frame, `edge` of the icon's width thick.
  loud = { edge = 0.075 },
  color = { 1, 0.78, 0.34 },
  -- Pulse: vertex alpha between low and 1 over `period` seconds.
  period = 1.6, low = 0.6,
  glows = {},
  -- The client's cursor box, hidden while the glow stands in for it.
  box = "GamepadCursorHighlight",
}
PG.M.padGlow = PG

local Glow = {}

function PG.Get(object, method, a)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, r1, r2 = pcall(fn, object, a)
  if ok then return r1, r2 end
  return nil
end

-- A glow drawn on its own frame under `parent`. `strata` optional, `look`
-- as PG.panel (the element glow without).
function PG.New(parent, strata, look)
  local holder = CreateFrame("Frame", nil, parent or UIParent)
  holder:Hide()
  holder:EnableMouse(false)
  -- Not HUD to the full screen chat (chat.Kind).
  holder.uuiPadGlow = true
  if strata then holder:SetFrameStrata(strata) end
  local cut = PG.cut
  local slices = PG.U.CreateNineSlice(holder, {
    texture = look and look.texture or PG.texture, sheet = { PG.size, PG.size },
    cell = { 0, 0, PG.size, PG.size },
    cuts = { left = cut, top = cut, right = cut, bottom = cut },
    layer = "OVERLAY",
  })
  local glow = { holder = holder, slices = slices, scale = look and look.scale }
  local key, fn
  for key, fn in pairs(Glow) do glow[key] = fn end
  table.insert(PG.glows, glow)
  PG.driver:Show()
  return glow
end

-- The rim glow with a white frame (PG.loud), for Attach.
function PG.NewLoud(parent, strata)
  local glow = PG.New(parent, strata, PG.rim)
  local holder = glow.holder
  -- Top, bottom, left, right.
  local edges = {}
  local points = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
    { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
  local n
  for n = 1, 4 do
    edges[n] = holder:CreateTexture(nil, "OVERLAY")
    edges[n]:SetTexture("Interface\\Buttons\\WHITE8X8")
    edges[n]:SetPoint(points[n][1], holder, points[n][1], 0, 0)
    edges[n]:SetPoint(points[n][2], holder, points[n][2], 0, 0)
    edges[n]:SetVertexColor(1, 1, 1, 1)
  end
  glow.edges = edges
  return glow
end

-- The glow of a framed panel, for Attach(panel, 0). `unit`: UI units per
-- texel of its border, as given to border.Lay (bags.lua bw.Frame: unit * k).
function PG.NewPanel(parent, unit)
  local look = PG.panel
  local glow = PG.New(parent, nil, look)
  glow.padX, glow.padY = -look.x * unit, -look.y * unit
  return glow
end

-- What the glow wraps. An edit box is smaller than its drawn bed (its line is
-- inset and lowered in it): it names the bed in `uuiPadArt`.
function PG.Art(frame)
  return frame and frame.uuiPadArt or frame
end

-- Follows `target` (its size is read again each frame); `pad` UIParent
-- units between the target's edge and the glow's line, outward.
function Glow:Attach(target, pad)
  target = PG.Art(target)
  if not target then return self:Hide() end
  if self.target ~= target or self.pad ~= pad then
    self.target, self.pad, self.laid = target, pad or 0, nil
    local level = tonumber(PG.Get(target, "GetFrameLevel")) or 0
    self.holder:SetFrameLevel(level + 6)
  end
  self.holder:Show()
  self:Layout()
end

function Glow:Hide()
  self.target = nil
  self.holder:Hide()
end

function Glow:Shown()
  return self.target ~= nil and self.holder:IsShown()
end

-- Units of `region` per UIParent unit.
function PG.Ratio(region)
  local mine = tonumber(PG.Get(region, "GetEffectiveScale")) or 1
  local root = tonumber(PG.Get(UIParent, "GetEffectiveScale")) or 1
  if mine <= 0 then return 1 end
  return root / mine
end

-- The holder over the target (in its own units), the slices around it.
function Glow:Layout()
  local target, holder = self.target, self.holder
  local w = tonumber(PG.Get(target, "GetWidth")) or 0
  local h = tonumber(PG.Get(target, "GetHeight")) or 0
  local into = (tonumber(PG.Get(target, "GetEffectiveScale")) or 1)
    / (tonumber(PG.Get(holder, "GetEffectiveScale")) or 1)
  local ratio = PG.Ratio(holder)
  local padX, padY = (self.padX or self.pad) * ratio, (self.padY or self.pad) * ratio
  w, h = w * into + 2 * padX, h * into + 2 * padY
  -- Compared as numbers: no string built every frame.
  local sw, sh = math.floor(w * 10), math.floor(h * 10)
  if self.laid and self.laidW == sw and self.laidH == sh then return end
  self.laid, self.laidW, self.laidH = true, sw, sh
  holder:ClearAllPoints()
  holder:SetPoint("TOPLEFT", target, "TOPLEFT", -padX / into, padY / into)
  holder:SetWidth(math.max(w, 1))
  holder:SetHeight(math.max(h, 1))
  if self.edges then
    local thick = math.max(2, PG.loud.edge * w)
    self.edges[1]:SetHeight(thick)
    self.edges[2]:SetHeight(thick)
    self.edges[3]:SetWidth(thick)
    self.edges[4]:SetWidth(thick)
  end
  local line = PG.line
  PG.U.LayoutNineSlice(self.slices, holder, (self.scale or PG.scale) * ratio, w, h,
    { left = line, top = line, right = line, bottom = line })
  -- The middle of the texture is empty: never drawn.
  local middle = self.slices.pieces[5]
  middle.uuiEmpty = true
  middle:Hide()
end

-- Every frame while a glow exists: the pulse, and the size of what it follows.
function PG.Step()
  local t = GetTime()
  local wave = 0.5 + 0.5 * math.sin(t * 2 * math.pi / PG.period)
  local a = PG.low + (1 - PG.low) * wave
  local c = PG.color
  local n
  for n = 1, table.getn(PG.glows) do
    local glow = PG.glows[n]
    if glow:Shown() then
      if not PG.Get(glow.target, "IsVisible") then
        glow.holder:Hide()
      else
        glow:Layout()
        glow.slices:SetVertexColor(c[1], c[2], c[3], a)
      end
    elseif glow.target and PG.Get(glow.target, "IsVisible") then
      glow.holder:Show()
    end
  end
  PG.Cursor()
end

-- The client's pad cursor ------------------------------------------------

-- Addon windows with their own focus glow (dialogpad.lua, merchantpad.lua)
-- add a function here: true when `node` is one of their frames. The client's
-- cursor walks those windows' buttons too (user screenshot 2026-12-06: its
-- glow sat on another row than the window's own); they follow its node
-- instead (PG.node), and its glow stays off them.
PG.claims = {}
-- The radial wheel loads before this file (mobile/radialpad.lua).
if PG.M.radialPad and PG.M.radialPad.Owns then table.insert(PG.claims, PG.M.radialPad.Owns) end

function PG.Claimed(node)
  local n
  for n = 1, table.getn(PG.claims) do
    if PG.claims[n](node) then return true end
  end
  return false
end

-- The A glyph on the Game Menu's highlighted button (user request
-- 2026-12-13): the client's hint goes transparent with its box. It rides on
-- the cursor glow, hidden with it. Sized from the button's height: the
-- windows' scale (bags.k) is unset until the Inventory is first built.
PG.menu = { name = "GameMenuFrame", glyph = 0.8, inset = 0.1 }

-- Runs every frame: written only on change.
function PG.Mark(node)
  local bar = PG.M.gamepadBar
  if not bar or not bar.Glyph then return end
  if PG.marked == node and PG.markFamily == bar.family then return end
  PG.marked, PG.markFamily = node, bar.family
  local menu = PG.U.G(PG.menu.name)
  if not menu or PG.Get(node, "GetParent") ~= menu then
    if PG.mark then PG.mark:Hide() end
    return
  end
  if not PG.mark then
    PG.mark = CreateFrame("Frame", nil, PG.cursor.holder)
    PG.markTex = PG.mark:CreateTexture(nil, "OVERLAY")
  end
  PG.mark:ClearAllPoints()
  PG.mark:SetAllPoints(node)
  PG.mark:SetFrameLevel(PG.cursor.holder:GetFrameLevel() + 2)
  -- The button's height in the glyph's own units.
  local h = (tonumber(PG.Get(node, "GetHeight")) or 0)
    * (tonumber(PG.Get(node, "GetEffectiveScale")) or 1)
    / (tonumber(PG.Get(PG.mark, "GetEffectiveScale")) or 1)
  local size = math.max(PG.menu.glyph * h, bar.GlyphSide(PG.mark))
  PG.markTex:SetWidth(size)
  PG.markTex:SetHeight(size)
  PG.markTex:ClearAllPoints()
  PG.markTex:SetPoint("CENTER", PG.mark, "TOPRIGHT", -PG.menu.inset * h, -PG.menu.inset * h)
  bar.Glyph(PG.markTex, "A")
  PG.mark:Show()
end

-- The node the cursor is on (TrackNode is passed nil when there is none; a
-- node that went away is caught by IsVisible).
function PG.Cursor()
  local node = PG.node
  local box = PG.U.G(PG.box)
  if node and PG.Get(node, "IsVisible") then
    if PG.Claimed(node) then
      if PG.cursor and PG.cursor.target then PG.cursor:Hide() end
    else
      if not PG.cursor then PG.cursor = PG.New(UIParent, "TOOLTIP") end
      PG.cursor:Attach(node, 0)
      PG.Mark(node)
    end
    if box and PG.Get(box, "GetAlpha") ~= 0 then PG.Get(box, "SetAlpha", 0) end
    PG.hid = true
  elseif PG.cursor and PG.cursor.target then
    PG.cursor:Hide()
    -- The box is the client's: given back when no node is tracked.
    if box and PG.hid then PG.Get(box, "SetAlpha", 1) end
    PG.hid = nil
  end
end

-- Arguments passed through as given
-- (lua.posthook_global_fixed_arity_breaks_vararg_frameXML).
function PG.Hook()
  local track = PG.U.G("GamepadCursor_TrackNode")
  if type(track) ~= "function" or PG.hooked then return end
  PG.hooked = true
  PG.U.SetG("GamepadCursor_TrackNode", function(node, ...)
    PG.node = node
    return track(node, ...)
  end)
end

PG.driver = CreateFrame("Frame", nil, UIParent)
PG.driver:SetScript("OnUpdate", function()
  local ok, why = pcall(PG.Step)
  if not ok then PG.U.Debug("pad glow: " .. tostring(why)) end
end)
