-- unrealUI :: mobile/padclose.lua
--
-- Mobile client with a controller: a B glyph on the corner of every close X
-- (user request 2026-12-14). Our close buttons register themselves (PC.Add);
-- the client's own are looked up by name. The glyph is a texture of the
-- button, so it moves, scales and hides with it. Left out, as they draw their
-- own: the Character and Talents windows' (uuiPadShortcut, windowpad.lua), the Quest Log's
-- (uuiPadOwnGlyph, questlogpad.lua) and the world map's (mappad.lua).
-- MuMu 2026-12-14: seen on Bags, Talents (before it drew its own) and the Quick
-- Menu; the rest untested.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local PC = {
  M = UnrealUIMobile,
  U = UnrealUI,
  period = 0.2, last = 0,
  -- The glyph's side and its centre in from the bottom left corner, as shares
  -- of the button: the Character window's look (character.lua PAD_GLYPH).
  share = 0.8, inX = 0.1, inY = 0.13,
  buttons = {},
  -- Client windows the mobile UI does not redraw; made when the client wants.
  stock = { "ItemTextCloseButton", "PetStableFrameCloseButton",
    "TabardFrameCloseButton", "GuildRegistrarFrameCloseButton",
    "PetitionFrameCloseButton", "DressUpFrameCloseButton",
    "HelpFrameCloseButton", "BattlefieldFrameCloseButton" },
}
PC.M.padClose = PC

function PC.Add(button)
  if button then table.insert(PC.buttons, button) end
end

function PC.Stock()
  local n = 1
  while PC.stock[n] do
    local button = PC.U.G(PC.stock[n])
    if button then
      PC.Add(button)
      table.remove(PC.stock, n)
    else
      n = n + 1
    end
  end
end

function PC.Hide(button)
  if button.uuiCloseGlyphOn then
    button.uuiCloseGlyphOn = false
    button.uuiCloseGlyph:Hide()
  end
end

-- The glyph on one button, written only on a change.
function PC.Draw(button, bar)
  if button.uuiPadShortcut or button.uuiPadOwnGlyph then
    PC.Hide(button)
    return
  end
  local Method = PC.M.Method
  if not Method(button, "IsVisible")(button) then return end
  local width = tonumber(Method(button, "GetWidth")(button))
  local height = tonumber(Method(button, "GetHeight")(button))
  local side = width and height and math.min(width, height) or 0
  if side <= 0 then return end
  local glyph = button.uuiCloseGlyph
  if not glyph then
    glyph = button:CreateTexture(nil, "OVERLAY")
    button.uuiCloseGlyph, button.uuiCloseGlyphOn = glyph, true
  end
  if button.uuiCloseGlyphSide ~= side then
    button.uuiCloseGlyphSide = side
    local size = math.max(side * PC.share, bar.GlyphSide(button))
    glyph:SetWidth(size)
    glyph:SetHeight(size)
    glyph:ClearAllPoints()
    glyph:SetPoint("CENTER", button, "BOTTOMLEFT", side * PC.inX, side * PC.inY)
  end
  -- The art follows the controller family (gamepadbar.lua bar.Glyph).
  if button.uuiCloseGlyphFamily ~= bar.family or not button.uuiCloseGlyphSet then
    button.uuiCloseGlyphFamily, button.uuiCloseGlyphSet = bar.family, true
    bar.Glyph(glyph, "B")
  end
  if not button.uuiCloseGlyphOn then
    button.uuiCloseGlyphOn = true
    glyph:Show()
  end
end

-- Glyphs while the pad is the input in use, none otherwise.
function PC.Update()
  local bar = PC.M.gamepadBar
  local on = bar and bar.bound and bar.active and bar.Glyph and true or false
  if not on and not PC.on then return end
  PC.on = on
  if on then PC.Stock() end
  local n
  for n = 1, table.getn(PC.buttons) do
    if on then PC.Draw(PC.buttons[n], bar) else PC.Hide(PC.buttons[n]) end
  end
end

PC.driver = CreateFrame("Frame", nil, UIParent)
PC.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - PC.last < PC.period then return end
  PC.last = now
  local ok, why = pcall(PC.Update)
  if not ok and type(PC.U.Debug) == "function" then
    PC.U.Debug("pad close: " .. tostring(why))
  end
end)
