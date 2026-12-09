-- unrealUI :: mobile/hudcollapse.lua
--
-- Mobile client: the HUD button of "Collapse spell buttons" (user request
-- 2026-12-09), as the client's pet and stance toggles open and close their
-- row. A tap sends every spell button (fan, slots 9-10, extra buttons, bars)
-- off screen or brings them back (hudarc.lua arc.Collapsed); the state is
-- kept in the profile. Shown only while the option is on, with the HUD.
--
-- Drawn as the Quick Menu's HUD buttons (quickhud.lua): full off/on state
-- art, with a down arrow while spells are visible and an up arrow while
-- they are collapsed. It rests on an anchor of its own, moved and scaled in
-- Edit Mode; a sibling of ActionButton1, placed by hudarc.lua's own
-- conversion (arc.PlaceFixed) so it is drawn at the fan's sizes.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local C = {
  id = "mobilespelltoggle",
  base = 68,                -- the client's button width; PlaceFixed scales it
  factor = 1,
  period = 0.1, elapsed = 0,
  collapsePath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\spell-toggle-collapse",
  expandPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\spell-toggle-expand",
}
M.hudCollapse = C

function C.Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function C.Call(object, method, a, b)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2 = pcall(object[method], object, a, b)
  if ok then return true, r1, r2 end
  return false
end

function C.Size()
  local arc = M.hudArc
  return (arc and arc.smallSize or 92) * (C.factor or 1)
end

-- Right of spell 4, above target, from the screen's bottom-right corner.
function C.Default()
  local arc = M.hudArc
  return { point = "CENTER", relativePoint = "BOTTOMRIGHT",
    x = (arc and arc.bigX or -200) + 125, y = (arc and arc.bigY or 147) + 140 }
end

function C.Shown()
  local arc, extra = M.hudArc, M.hudExtra
  return arc and arc.Collapsible() and not arc.Replaced()
    and extra and extra.HudVisible() and true or false
end

-- Registered once the profile is loaded.
function C.Register()
  if C.anchor then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  local default = C.Default()
  local anchor = CreateFrame("Frame", "UnrealUIMobileSpellToggleAnchor", UIParent)
  anchor:SetWidth(C.Size())
  anchor:SetHeight(C.Size())
  anchor:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", default.x, default.y)
  C.anchor = anchor
  U.RegisterMover(C.id, anchor, {
    label = M.L("HUD_COLLAPSE_BUTTON"),
    default = default,
    visible = function()
      local arc = M.hudArc
      return arc and arc.Collapsible() and not arc.Replaced() or false
    end,
    inputStrata = "HIGH",
    scalable = true,
    sizeBase = C.Size(),
    -- The button is not the anchor's child: it follows on the next tick.
    onScale = function(factor) C.factor = factor end,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  return true
end

-- nil before the client's HUD exists.
function C.Build()
  if C.button then return C.button end
  local big = C.Global("ActionButton1")
  if not big then return nil end
  local _, parent = C.Call(big, "GetParent")
  local b = CreateFrame("Button", "UnrealUIMobileSpellToggle", parent or UIParent)
  b:SetWidth(C.base)
  b:SetHeight(C.base)
  C.Call(b, "RegisterForClicks", "LeftButtonUp")
  local round = M.roundButtons
  local S = C.base * (round and round.iconShare or 0.846)
  local function Art(layer, path, size)
    local tex = b:CreateTexture(nil, layer)
    tex:SetTexture(path)
    tex:SetWidth(size)
    tex:SetHeight(size)
    tex:SetPoint("CENTER", b, "CENTER", 0, 0)
    return tex
  end
  -- The small spell ring over the disc, as the other HUD buttons (qa.hud.Layout).
  -- The art's own disc spans 216 of its 256 pixels; it is sized to the ring's
  -- opening (S * ringDisc) like the other buttons' disc, not the whole cell.
  C.state = Art("BACKGROUND", C.collapsePath, S * (round and round.ringDisc or 0.875) * 256 / 216)
  if round and round.ringPath then C.ring = Art("ARTWORK", round.ringPath, S) end
  b:SetScript("OnClick", function()
    local arc = M.hudArc
    if arc then arc.SetCollapsed(not arc.Collapsed()) end
    C.Paint()
  end)
  if round and round.burst then pcall(round.burst.Install, "UnrealUIMobileSpellToggle") end
  b:Hide()
  C.button = b
  return b
end

-- Down arrow while spells are shown; up arrow while they are away.
function C.Paint()
  local arc = M.hudArc
  local open = not (arc and arc.Collapsed())
  if C.state then C.state:SetTexture(open and C.collapsePath or C.expandPath) end
end

function C.Refresh()
  if not C.Register() then return end
  local b = C.button
  if not C.Shown() then
    if b and b:IsShown() then b:Hide() end
    return
  end
  b = C.Build()
  if not b then return end
  if not b:IsShown() then b:Show() end
  local arc, U = M.hudArc, UnrealUI
  arc.PlaceFixed(b, C.Size(), C.anchor)
  -- Above the spell buttons it shares the corner with; the anchor takes its
  -- layer (arc.Layer) so Edit Mode's handle covers it.
  local _, level = C.Call(C.Global("ActionButton1"), "GetFrameLevel")
  level = tonumber(level)
  local _, own = C.Call(b, "GetFrameLevel")
  if level and tonumber(own) ~= level + 2 then C.Call(b, "SetFrameLevel", level + 2) end
  local _, strata = C.Call(C.Global("ActionButton1"), "GetFrameStrata")
  local _, ownStrata = C.Call(b, "GetFrameStrata")
  if strata and ownStrata ~= strata then C.Call(b, "SetFrameStrata", strata) end
  arc.Layer(C.anchor, b)
  -- In Edit Mode a tap selects the anchor.
  local editing = U.IsUnlocked and U.IsUnlocked() and true or false
  if b.uuiEditing ~= editing then
    b.uuiEditing = editing
    C.Call(b, "EnableMouse", not editing)
  end
  C.Paint()
end

C.driver = CreateFrame("Frame", nil, UIParent)
C.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if C.lastTick then C.elapsed = C.elapsed + (now - C.lastTick) end
  C.lastTick = now
  if C.elapsed < C.period then return end
  C.elapsed = 0
  local ok, err = pcall(C.Refresh)
  if not ok and not C.failed then
    C.failed = true
    if UnrealUI and UnrealUI.Error then UnrealUI.Error("mobile spell toggle: " .. tostring(err)) end
  end
end)
