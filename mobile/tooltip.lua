-- unrealUI :: mobile/tooltip.lua
--
-- Mobile client: the client's own tooltips (GameTooltip, ItemRefTooltip,
-- ShoppingTooltip1-2) in the mobile windows' style (user request 2026-12-04):
-- the bronze frame border (mobile/frameborder.lua) over the Content_Tile fill,
-- as the "Currently Equipped" panel beside them (mobile/compare.lua) has.
-- The client still owns showing, text, lines, size and placement; the desktop
-- tooltip module (modules/tooltip.lua) is off on this client.
--
-- Native chrome: assumed to be the client's regions named <frame>MUI_*, as
-- on TouchTutorialFrame (mobile/tutorial.lua; not yet seen on a tooltip).
-- They are hidden by name on every show and size change. The first show also
-- lists the tooltip's region names that look like client chrome (one walk per
-- tooltip, names only) into UnrealUIDiagDB.mobileTooltip, and hides those
-- too: the evidence if any native rim still shows.
--
-- Fade-out (user request 2026-12-04): the client fades GameTooltip as an alpha
-- ramp of about one second (knowledge.json / tooltip.fixed_fade_healthbar_flicker,
-- measured on desktop; not yet measured on mobile). A faster ramp is written
-- over it, every frame, for the saved duration. GameTooltip is never hidden
-- while the client's fade runs: that breaks world hover (modules/tooltip.lua,
-- placement.FadeOutWorld). The ramp can only be shortened, never lengthened.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local TT = {
  M = UnrealUIMobile,
  FRAMES = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" },
  REGIONS = {
    "MUI_body", "MUI_bodyLeft", "MUI_bodyRight",
    "MUI_fillTL", "MUI_fillTR", "MUI_fillBL", "MUI_fillBR",
    "MUI_cornerTL", "MUI_cornerTR", "MUI_cornerBL", "MUI_cornerBR",
    "MUI_rimTop", "MUI_rimBottom", "MUI_rimLeft", "MUI_rimRight",
  },
  CHROME = { "MUI_", "Mobile_mobile" },
  FILL = "Content_Tile",
  -- The border's corner art is 64 texels: a short tooltip gets a thinner rim
  -- rather than corners that overlap.
  CORNER = 64,
  -- The Edit Mode anchor: mover id and its box in UIParent units.
  ID = "mobiletooltip",
  ANCHOR_W = 180,
  ANCHOR_H = 64,
  TICK = 0.05,
  elapsed = 0,
  styled = {},
  -- Fade-out seconds: the default and the setting's range.
  FADE_DEFAULT = 0.5,
  FADE_MIN = 0.1,
  FADE_MAX = 1,
  -- The client's own ramp, and when a still shown tooltip is closed.
  FADE_NATIVE = 1,
  FADE_LIMIT = 2,
}
UnrealUIMobile.tooltip = TT

function TT.Client()
  local QJ = TT.M.questJournal
  return QJ and QJ.Client
end

function TT.Number(object, method)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, value = pcall(fn, object)
  if ok and type(value) == "number" then return value end
  return nil
end

function TT.Hide(object)
  if object and type(object.Hide) == "function" then pcall(object.Hide, object) end
end

function TT.IsChrome(name)
  if type(name) ~= "string" then return false end
  local n
  for n = 1, table.getn(TT.CHROME) do
    if string.find(name, TT.CHROME[n], 1, true) then return true end
  end
  return false
end

-- Names only: a walked region is a fresh wrapper on this client
-- (native-frames.md), so each later strip looks the name up again.
function TT.FindChrome(frame, name)
  local found = {}
  if type(frame.GetRegions) == "function" then
    local regions = { frame:GetRegions() }
    local n
    for n = 1, table.getn(regions) do
      local region = regions[n]
      local ok, regionName = false, nil
      if region and type(region.GetName) == "function" then
        ok, regionName = pcall(region.GetName, region)
      end
      if ok and TT.IsChrome(regionName) then table.insert(found, regionName) end
    end
  end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  if type(UnrealUIDiagDB.mobileTooltip) ~= "table" then UnrealUIDiagDB.mobileTooltip = {} end
  UnrealUIDiagDB.mobileTooltip[name] = found
  return found
end

function TT.Strip(frame, entry)
  local n
  for n = 1, table.getn(TT.REGIONS) do TT.Hide(getglobal(entry.name .. TT.REGIONS[n])) end
  for n = 1, table.getn(entry.chrome) do TT.Hide(getglobal(entry.chrome[n])) end
  -- A backdrop, if this client gives the tooltip one: invisible, not removed.
  if type(frame.SetBackdropColor) == "function" then
    pcall(frame.SetBackdropColor, frame, 0, 0, 0, 0)
  end
  if type(frame.SetBackdropBorderColor) == "function" then
    pcall(frame.SetBackdropBorderColor, frame, 0, 0, 0, 0)
  end
end

-- The journal's frame unit, in the tooltip's own units.
function TT.Unit(frame, width, height)
  local Client = TT.Client()
  local unit = Client.MOBILE_JOURNAL.FRAME_UNIT * (Client.GetMobileJournalScale() or 1)
  local own = TT.Number(frame, "GetEffectiveScale")
  local base = TT.Number(UIParent, "GetEffectiveScale")
  if own and base and own > 0 then unit = unit * base / own end
  local fit = math.min(width, height) / (2 * TT.CORNER)
  if fit < unit then unit = fit end
  return unit
end

function TT.Paint(frame, entry, force)
  local width, height = TT.Number(frame, "GetWidth"), TT.Number(frame, "GetHeight")
  if not width or not height or width <= 0 or height <= 0 then return end
  if not force and width == entry.width and height == entry.height then return end
  entry.width, entry.height = width, height
  local Client = TT.Client()
  if not entry.art then
    entry.chrome = TT.FindChrome(frame, entry.name)
    entry.art = Client.BuildMobileJournalFrame(frame, "BORDER", TT.FILL)
  end
  TT.Strip(frame, entry)
  Client.LayMobileJournalFrame(entry.art, frame, TT.Unit(frame, width, height))
end

-- Saved fade-out seconds (the settings window's Interface page).
function TT.FadeSeconds()
  local value = type(UnrealUIMobileDB) == "table" and tonumber(UnrealUIMobileDB.tooltipFade)
  if not value then return TT.FADE_DEFAULT end
  if value < TT.FADE_MIN then return TT.FADE_MIN end
  if value > TT.FADE_MAX then return TT.FADE_MAX end
  return value
end

function TT.SetFadeSeconds(value)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  UnrealUIMobileDB.tooltipFade = tonumber(value)
end

function TT.Alpha(object, alpha)
  if object and type(object.SetAlpha) == "function" then pcall(object.SetAlpha, object, alpha) end
end

-- Every drawn piece: parent alpha does not reliably reach children here
-- (knowledge.json / rendering.parent_alpha_not_propagated).
function TT.SetFadeAlpha(frame, alpha)
  TT.Alpha(frame, alpha)
  local lines = TT.Number(frame, "NumLines") or 0
  local n
  for n = 1, lines do
    TT.Alpha(getglobal("GameTooltipTextLeft" .. n), alpha)
    TT.Alpha(getglobal("GameTooltipTextRight" .. n), alpha)
  end
  TT.Alpha(getglobal("GameTooltipStatusBar"), alpha)
  local entry = TT.styled.GameTooltip
  if entry and entry.art then
    local _, part
    for _, part in pairs(entry.art) do TT.Alpha(part, alpha) end
  end
end

function TT.Title()
  local line = getglobal("GameTooltipTextLeft1")
  if not line or type(line.GetText) ~= "function" then return nil end
  local ok, text = pcall(line.GetText, line)
  if ok then return text end
  return nil
end

function TT.UnitToken(frame)
  if type(frame.GetUnit) ~= "function" then return nil end
  local ok, _, unit = pcall(frame.GetUnit, frame)
  if ok then return unit end
  return nil
end

-- Something new is in the tooltip, or it closed: full opacity again.
function TT.EndFade(frame)
  if not TT.fade then return end
  TT.fade = nil
  TT.SetFadeAlpha(frame, 1)
end

-- Every frame. A fade starts only on a tooltip last seen opaque whose alpha
-- dropped a little: a large drop is another addon hiding it under its own.
function TT.FadeStep()
  local frame = getglobal("GameTooltip")
  if not frame or type(frame.IsShown) ~= "function" then return end
  if not frame:IsShown() then
    TT.EndFade(frame)
    TT.opaque = nil
    return
  end
  local alpha = TT.Number(frame, "GetAlpha")
  if not alpha then return end
  local now = GetTime()
  local fade = TT.fade
  if not fade then
    if alpha >= 0.999 then
      TT.opaque = true
      return
    end
    if not TT.opaque or alpha < 0.5 then
      TT.opaque = nil
      return
    end
    TT.opaque = nil
    -- Back-dated by the part of the client's ramp that already ran.
    fade = { at = now - (1 - alpha) * TT.FADE_NATIVE, title = TT.Title(),
             unit = TT.UnitToken(frame), wrote = 1 }
    TT.fade = fade
  elseif TT.Title() ~= fade.title or
         (fade.unit ~= "mouseover" and TT.UnitToken(frame) == "mouseover") or
         (alpha >= 0.999 and fade.wrote < 0.999) then
    TT.EndFade(frame)
    return
  end
  if now - fade.at >= TT.FADE_LIMIT then
    TT.EndFade(frame)
    pcall(frame.Hide, frame)
    return
  end
  local value = 1 - (now - fade.at) / TT.FadeSeconds()
  if value < 0 then value = 0 elseif value > 1 then value = 1 end
  fade.wrote = value
  TT.SetFadeAlpha(frame, value)
end

-- World tooltip anchor (user request 2026-12-15): an owned, empty frame the
-- shared mover drags in Edit Mode, as the desktop tooltip module does
-- (modules/tooltip.lua placement.Register). The tooltip itself is transient
-- and is placed against this guide, never parented to it.
-- Mobile placement measured on MuMu (2026-12-20): a world unit's tooltip is
-- ANCHOR_NONE, BOTTOMLEFT to WorldFrame BOTTOMLEFT (533, 214), not the
-- desktop UIParent BOTTOMRIGHT corner. The takeover accepts either screen
-- frame and leaves owner-relative and cursor anchors to the client.
function TT.Register()
  if TT.anchor then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  local default = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT", x = -103, y = 97 }
  local anchor = CreateFrame("Frame", "UnrealUIMobileTooltipAnchor", UIParent)
  anchor:SetFrameStrata("LOW")
  anchor:SetWidth(TT.ANCHOR_W)
  anchor:SetHeight(TT.ANCHOR_H)
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
  anchor:EnableMouse(false)
  TT.anchor = anchor
  U.RegisterMover(TT.ID, anchor, {
    label = TT.M.L("MOVER_TOOLTIP"),
    default = default,
    inputStrata = "HIGH",
    resettable = true,
  })
  if type(U.RegisterMoverSample) == "function" then
    U.RegisterMoverSample(TT.ID, {
      lines = {
        { width = 0.70, height = 8 },
        { width = 0.44, height = 5 },
        { width = 0.60, height = 5 },
        { width = 1.00, height = 7 },
        spacing = 5,
        inset = 8,
      },
    })
  end
  return true
end

-- Only a screen placement (WorldFrame or UIParent) is taken over: a tooltip
-- with an owner-relative or cursor position keeps what the client gave it.
function TT.Place(frame)
  local anchor = TT.anchor
  if not anchor or TT.placing then return end
  local ok, kind = pcall(frame.GetAnchorType, frame)
  if not ok or kind ~= "ANCHOR_NONE" then return end
  local point, relative, relativePoint, x, y = UnrealUI.GetFramePoint(frame)
  if relative == anchor then
    if point == "BOTTOMRIGHT" and relativePoint == "BOTTOMRIGHT" and x == 0 and y == 0 then
      return
    end
  elseif relative ~= WorldFrame and relative ~= UIParent then
    return
  end
  TT.placing = true
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  TT.placing = nil
end

function TT.Hook(name)
  if TT.styled[name] then return end
  local frame = getglobal(name)
  if not frame or type(frame.HookScript) ~= "function" then return end
  local entry = { name = name, chrome = {} }
  TT.styled[name] = entry
  pcall(frame.HookScript, frame, "OnShow", function()
    if name == "GameTooltip" then
      pcall(TT.EndFade, frame)
      pcall(TT.Place, frame)
    end
    UnrealUIMobile.TranslateGearType(name)
    pcall(TT.Paint, frame, entry, true)
  end)
  if type(frame.IsShown) == "function" and frame:IsShown() then pcall(TT.Paint, frame, entry, true) end
end

-- Lines added after Show resize the tooltip; the shown ones are re-laid then.
function TT.Step(elapsed)
  TT.elapsed = TT.elapsed + (elapsed or 0)
  if TT.elapsed < TT.TICK then return end
  TT.elapsed = 0
  if not TT.anchor then pcall(TT.Register) end
  if not TT.Client() then return end
  local n
  for n = 1, table.getn(TT.FRAMES) do
    local name = TT.FRAMES[n]
    if not TT.styled[name] then TT.Hook(name) end
    local entry = TT.styled[name]
    local frame = entry and getglobal(name)
    if frame and type(frame.IsShown) == "function" and frame:IsShown() then
      UnrealUIMobile.TranslateGearType(name)
      pcall(TT.Paint, frame, entry, false)
    end
  end
end

-- Elapsed from GetTime(): OnUpdate gets no arguments here, and arg1 is the
-- last event's argument (knowledge.json / scripts.onupdate_elapsed_only_via_arg1),
-- which stalled the tick and so the anchor takeover (user report 2026-12-20).
-- GameTooltip is placed every frame while shown: the client resets its corner
-- anchor between frames (modules/tooltip.lua, tooltip.anchor_reset_trace.v1).
function TT.Frame()
  pcall(TT.FadeStep)
  local frame = TT.styled.GameTooltip and getglobal("GameTooltip")
  if frame and frame:IsShown() then pcall(TT.Place, frame) end
  local now = GetTime()
  local elapsed = now - (TT.last or now)
  TT.last = now
  TT.Step(elapsed)
end

TT.driver = CreateFrame("Frame")
TT.driver:SetScript("OnUpdate", TT.Frame)
