-- unrealUI :: core/radialhud.lua
--
-- The radial menu's HUD icon, both clients (user request 2026-12-09): a round
-- button that opens the wheel, off by default ("Show a HUD icon"). It rests on
-- an anchor of its own, moved and scaled in Edit Mode like any other element;
-- the anchor and the button exist only while the option is on.
--
-- The profile is not loaded when this file runs, so the anchor is registered
-- by a slow tick, as the mobile HUD buttons are (mobile/hudcollapse.lua).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end

local U = UnrealUI
local R = U.Radial
if not R then return end

local H = {
  id = "radialhud",
  size = U.mobile and 68 or 60, -- UIParent units at 100 % (the Quick Menu's button on mobile)
  period = 0.25, elapsed = 0,
}
R.hud = H

function H.Enabled()
  local config = R.Config()
  return config and config.hud == true or false
end

function H.SetEnabled(on)
  local config = R.Config()
  if not config then return end
  config.hud = on and true or false
  H.Refresh()
end

-- Above the main action bar's left side on PC; above the spell buttons'
-- corner on mobile. Edit Mode moves it either way.
function H.Default()
  if U.mobile then
    return { point = "CENTER", relativePoint = "BOTTOMRIGHT", x = -75, y = 400 }
  end
  return { point = "BOTTOM", relativePoint = "BOTTOM", x = -330, y = 120 }
end

function H.Register()
  if H.anchor then return true end
  if not U.db or type(U.RegisterMover) ~= "function" then return false end
  local default = H.Default()
  local anchor = CreateFrame("Frame", "UnrealUIRadialHudAnchor", UIParent)
  anchor:SetWidth(H.size)
  anchor:SetHeight(H.size)
  anchor:SetFrameStrata("MEDIUM")
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
  H.anchor = anchor
  U.RegisterMover(H.id, anchor, {
    label = R.Text("RADIAL_HUD"),
    default = default,
    visible = function() return H.Enabled() end,
    scalable = true,
    sizeBase = H.size,
    resettable = true,
    resetScale = true,
    alignGroup = U.mobile and "mobilehud" or nil,
  })
  return true
end

function H.Build()
  if H.button then return H.button end
  local art = R.art
  local b = CreateFrame("Button", "UnrealUIRadialHud", H.anchor)
  b:SetAllPoints(H.anchor)
  b:EnableMouse(true)
  b:RegisterForClicks("LeftButtonUp")
  -- Drawn as the other HUD buttons (mobile/quickhud.lua): a dark disc, the
  -- glyph and the small spell ring over it, at their proportions.
  local M = UnrealUIMobile
  local qa = M and M.quickActions
  local round = M and M.roundButtons
  local micro = qa and qa.micro
  local bs = string.char(92)
  local textures = "Interface" .. bs .. "AddOns" .. bs .. "unrealUI" .. bs .. "media"
    .. bs .. "Textures" .. bs .. "Mobile" .. bs
  local ringShare = round and round.iconShare or 83.04 / 98.16
  local discShare = round and round.ringDisc or 0.875
  local S = H.size * ringShare
  local discSize = S * discShare
  local disc = b:CreateTexture(nil, "BACKGROUND")
  disc:SetWidth(discSize)
  disc:SetHeight(discSize)
  disc:SetPoint("CENTER", b, "CENTER", 0, 0)
  disc:SetTexture(qa and qa.hud and qa.hud.discPath or (textures .. "hud-menu-disc"))
  H.disc = disc
  local icon = b:CreateTexture(nil, "BORDER")
  local glyph = discSize * (qa and qa.hud and qa.hud.iconShare or 0.9)
  icon:SetWidth(glyph)
  icon:SetHeight(glyph)
  icon:SetPoint("CENTER", b, "CENTER", 0, 0)
  local cell
  if micro and micro.list then
    local n
    for n = 1, table.getn(micro.list) do
      if micro.list[n].label == "RADIAL" then cell = micro.list[n] end
    end
  end
  if cell and micro.iconTexture then
    -- The Quick Menu's own icon sheet, the Radial menu entry's cell.
    icon:SetTexture(micro.iconTexture)
    icon:SetTexCoord(micro.IconCoords(cell))
  else
    local info = art.families.gamemenu
    icon:SetTexture(art.path .. art.icons.file)
    if info then icon:SetTexCoord(R.CellCoords(art.icons, info[1])) end
    glyph = discSize * 0.6
    icon:SetWidth(glyph)
    icon:SetHeight(glyph)
  end
  H.icon = icon
  local ring = b:CreateTexture(nil, "ARTWORK")
  ring:SetWidth(S)
  ring:SetHeight(S)
  ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  ring:SetTexture(round and round.ringPath or (textures .. "small-spell-ring"))
  H.ring = ring
  if round and round.burst then pcall(round.burst.Install, "UnrealUIRadialHud") end
  -- "Hold, release to use" (R.Option "release"): the press opens the wheel
  -- and letting go over a segment uses it (R.PressStart / R.PressEnd); the
  -- click that follows is then skipped. Off: a click toggles the wheel.
  b:SetScript("OnMouseDown", function()
    if U.IsUnlocked and U.IsUnlocked() then return end
    if not R.Option("release") or R.IsOpen() then return end
    H.pressed = R.PressStart() or nil
  end)
  b:SetScript("OnMouseUp", function()
    if not H.pressed then return end
    H.pressed = nil
    H.releasedAt = R.Now()
    R.PressEnd()
  end)
  b:SetScript("OnClick", function()
    if U.IsUnlocked and U.IsUnlocked() then return end
    -- The click of the same release (it comes in the same frame).
    if H.releasedAt and R.Now() - H.releasedAt < 0.1 then
      H.releasedAt = nil
      return
    end
    R.Toggle()
  end)
  b:SetScript("OnEnter", function()
    icon:SetVertexColor(1, 0.9, 0.6)
    if type(U.ShowInfoTooltip) == "function" then
      pcall(U.ShowInfoTooltip, b, { { R.Text("RADIAL_TITLE") } })
    end
  end)
  b:SetScript("OnLeave", function()
    icon:SetVertexColor(1, 1, 1)
    if type(U.HideInfoTooltip) == "function" then pcall(U.HideInfoTooltip) end
  end)
  b:Hide()
  H.button = b
  return b
end

-- The mobile HUD is hidden in some views; the icon follows it, and a
-- controller replaces it.
function H.Wanted()
  if not H.Enabled() or R.Pad() then return false end
  local M = UnrealUIMobile
  if U.mobile and M and M.hudExtra and type(M.hudExtra.HudVisible) == "function" then
    local ok, shown = pcall(M.hudExtra.HudVisible)
    if ok and not shown then return false end
  end
  return true
end

function H.Refresh()
  if not H.Register() then return end
  if H.Wanted() then
    local b = H.Build()
    if not b:IsShown() then b:Show() end
  elseif H.button and H.button:IsShown() then
    H.button:Hide()
  end
end

H.driver = CreateFrame("Frame", nil, UIParent)
H.driver:SetScript("OnUpdate", function(a, b)
  H.elapsed = H.elapsed + (tonumber(b) or tonumber(arg1) or 0)
  if H.elapsed < H.period then return end
  H.elapsed = 0
  local ok, err = pcall(H.Refresh)
  if not ok and not H.failed then
    H.failed = true
    U.Error("radial hud: " .. tostring(err))
  end
end)
