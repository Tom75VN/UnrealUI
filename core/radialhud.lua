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
  if U.mobile and on then config.menuHold = false end
  H.Refresh()
end

-- Mobile "3 taps to open" (mobile/radial.lua) replaces the icon; the stored
-- "Show a HUD icon" value is kept for when it is turned off again.
function H.Replaced()
  return U.mobile and R.Option("tripleTap") and true or false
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
    visible = function() return H.Enabled() and not H.Replaced() end,
    scalable = true,
    sizeBase = H.size,
    resettable = true,
    resetScale = true,
    alignGroup = U.mobile and "mobilehud" or nil,
  })
  -- Mobile: "3 taps to open" on the icon's Edit Mode panel too (user request
  -- 2026-12-10). Turning it on hides the icon, which closes the panel; it is
  -- turned off again from the settings window.
  local M = UnrealUIMobile
  if U.mobile and M and M.radialTap and type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel(H.id, {
      name = "UnrealUIRadialHudMoverSettings",
      width = 220 + U.MoverPanelPad() * 2,
      height = 70,
      build = H.BuildPanel,
      title = function() return R.Text("RADIAL_HUD") end,
    })
  end
  return true
end

function H.BuildPanel(frame, contentTop)
  local check = U.CreateCheckbox(frame, {
    name = "UnrealUIRadialHudTap",
    text = R.Text("RADIAL_SET_TAP"),
    hint = R.Text("RADIAL_SET_TAP_HINT"), card = true,
    value = R.Option("tripleTap") and true or false,
    onChange = function(value)
      R.SetOption("tripleTap", value and true or false)
      H.Refresh()
    end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  return { check }, function()
    check.SetValue(R.Option("tripleTap") and true or false)
  end
end

-- The round button on `anchor`, drawn the same for the wheel and for a ring.
function H.MakeButton(name, anchor, title, onClick)
  local b = CreateFrame("Button", name, anchor)
  b:SetAllPoints(anchor)
  b:EnableMouse(true)
  b:RegisterForClicks("LeftButtonUp")
  -- Drawn as the other HUD buttons (mobile/quickhud.lua): a dark disc, the
  -- glyph and the small spell ring over it, at their proportions.
  local M = UnrealUIMobile
  local qa = M and M.quickActions
  local round = M and M.roundButtons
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
  local icon = b:CreateTexture(nil, "BORDER")
  local glyph = discSize * (qa and qa.hud and qa.hud.iconShare or 0.9)
  icon:SetWidth(glyph)
  icon:SetHeight(glyph)
  icon:SetPoint("CENTER", b, "CENTER", 0, 0)
  -- The Quick Menu's Radial menu icon on both clients: cell 12 of the micro
  -- icon sheet (micro.IconCoords, mobile/quickmicrobar.lua, mobile only).
  icon:SetTexture(textures .. "micro-icons")
  icon:SetTexCoord(0, 0.125, 0.75, 1)
  b.icon, b.glyph = icon, glyph
  local ring = b:CreateTexture(nil, "ARTWORK")
  ring:SetWidth(S)
  ring:SetHeight(S)
  ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  ring:SetTexture(round and round.ringPath or (textures .. "small-spell-ring"))
  if round and round.burst then pcall(round.burst.Install, name) end
  -- A click toggles the wheel. "Hold, release to use" is controller only
  -- (R.Release): a touch hold here sends press and release together and
  -- nothing when the finger lifts, so the pointer version was taken out.
  b:SetScript("OnClick", function()
    if U.IsUnlocked and U.IsUnlocked() then return end
    onClick()
  end)
  b:SetScript("OnEnter", function()
    icon:SetVertexColor(1, 0.9, 0.6)
    if type(U.ShowInfoTooltip) == "function" then
      pcall(U.ShowInfoTooltip, b, { { title() } })
    end
  end)
  b:SetScript("OnLeave", function()
    icon:SetVertexColor(1, 1, 1)
    if type(U.HideInfoTooltip) == "function" then pcall(U.HideInfoTooltip) end
  end)
  b:Hide()
  return b
end

function H.Title()
  return R.Text("RADIAL_TITLE")
end

function H.Build()
  if H.button then return H.button end
  H.button = H.MakeButton("UnrealUIRadialHud", H.anchor, H.Title, R.Toggle)
  return H.button
end

-- The mobile HUD is hidden in some views; the icon follows it, and a
-- controller replaces it.
function H.Wanted()
  if not H.Enabled() or H.Replaced() then return false end
  return H.Shown()
end

function H.Shown()
  if R.Pad() then return false end
  local M = UnrealUIMobile
  if U.mobile and M and M.hudExtra and type(M.hudExtra.HudVisible) == "function" then
    local ok, shown = pcall(M.hudExtra.HudVisible)
    if ok and not shown then return false end
  end
  return true
end

-- Mobile: the whole icon above the spell buttons and bars (hudarc.lua
-- arc.Lift); the anchor takes its layer, so Edit Mode's handle covers it.
function H.Layer(b, anchor)
  local M = UnrealUIMobile
  local arc = M and M.hudArc
  if not arc or not arc.Lift then return end
  arc.Lift(b)
  arc.Layer(anchor or H.anchor, b)
  -- In Edit Mode a tap selects the anchor.
  local editing = U.IsUnlocked and U.IsUnlocked() and true or false
  if b.uuiEditing ~= editing then
    b.uuiEditing = editing
    b:EnableMouse(not editing)
  end
end

-- A ring's own icon ("HUD icon" in its options), moved in Edit Mode.
H.rings = {} -- id -> { anchor, button, texture }
H.rowY = 540 -- mobile: the Quick Menu button's height

function H.RingWanted(id)
  return R.HasRing(id) and R.RingValue("ringHud", id) and true or false
end

function H.RegisterRing(id)
  if H.rings[id] then return H.rings[id] end
  local default = H.Default()
  local step = id * (H.size + 8)
  if U.mobile then
    -- A row left of the Quick Menu button: stacked above the wheel's icon,
    -- ring 2 sat under that button (MuMu 2026-12-11).
    default.x, default.y = default.x - step, H.rowY
  else
    default.y = default.y + step
  end
  local anchor = CreateFrame("Frame", "UnrealUIRadialRingAnchor" .. id, UIParent)
  anchor:SetWidth(H.size)
  anchor:SetHeight(H.size)
  anchor:SetFrameStrata("MEDIUM")
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
  U.RegisterMover("radialring" .. id, anchor, {
    label = string.format(R.Text("RADIAL_RING_NAME"), id),
    default = default,
    visible = function() return H.RingWanted(id) end,
    scalable = true,
    sizeBase = H.size,
    resettable = true,
    resetScale = true,
    alignGroup = U.mobile and "mobilehud" or nil,
  })
  H.rings[id] = { anchor = anchor }
  return H.rings[id]
end

-- The Quest Items icon ("Quest Items HUD icon"), shown while there is an item
-- to use; its anchor is moved in Edit Mode like the others.
function H.QuestEnabled()
  local config = R.Config()
  return config and config.questHud == true or false
end

function H.SetQuestEnabled(on)
  local config = R.Config()
  if not config then return end
  config.questHud = on and true or false
  H.Refresh()
end

function H.QuestDefault()
  local default = H.Default()
  if U.mobile then
    -- Above the rings' row, clear of the Quick Menu button.
    default.x, default.y = default.x - (H.size + 8), H.rowY + H.size + 8
  else
    default.x = default.x - (H.size + 8)
  end
  return default
end

function H.RegisterQuest()
  if H.quest then return H.quest end
  local default = H.QuestDefault()
  local anchor = CreateFrame("Frame", "UnrealUIRadialQuestAnchor", UIParent)
  anchor:SetWidth(H.size)
  anchor:SetHeight(H.size)
  anchor:SetFrameStrata("MEDIUM")
  anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
  U.RegisterMover("radialquest", anchor, {
    label = R.Text("RADIAL_QUEST_ITEMS"),
    default = default,
    visible = H.QuestEnabled,
    scalable = true,
    sizeBase = H.size,
    resettable = true,
    resetScale = true,
    alignGroup = U.mobile and "mobilehud" or nil,
  })
  H.quest = { anchor = anchor }
  return H.quest
end

function H.QuestTitle()
  return R.Text("RADIAL_QUEST_ITEMS")
end

function H.ToggleQuest()
  if R.IsOpen() and R.sub == "questitems" then
    R.Close()
  else
    R.OpenQuest()
  end
end

function H.RefreshQuest()
  local on = H.QuestEnabled()
  local own = H.quest
  if not own then
    if not on or type(U.RegisterMover) ~= "function" then return end
    own = H.RegisterQuest()
  end
  local texture = on and H.Shown() and R.QuestIcon() or nil
  if texture then
    local b = own.button
    if not b then
      b = H.MakeButton("UnrealUIRadialQuest", own.anchor, H.QuestTitle, H.ToggleQuest)
      own.button = b
    end
    if own.texture ~= texture then
      own.texture = texture
      b.icon:SetTexture(texture)
      b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      b.icon:SetWidth(b.glyph * 0.7)
      b.icon:SetHeight(b.glyph * 0.7)
    end
    if not b:IsShown() then b:Show() end
    if U.mobile then H.Layer(b, own.anchor) end
  elseif own.button and own.button:IsShown() then
    own.button:Hide()
  end
end

function H.ToggleRing(id)
  if R.IsOpen() and R.sub == "ring:" .. id then
    R.Close()
  elseif R.IsOpen() or R.Open() then
    R.OpenRing(id)
  end
end

function H.BuildRing(id, own)
  local b = H.MakeButton("UnrealUIRadialRing" .. id, own.anchor,
    function() return R.RingName(id) end, function() H.ToggleRing(id) end)
  -- The ring's number tells two icons apart.
  local number = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  number:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 8)
  number:SetText(id)
  own.button = b
  return b
end

function H.RefreshRing(id)
  local wanted = H.RingWanted(id)
  local own = H.rings[id]
  if not own then
    if not wanted then return end
    own = H.RegisterRing(id)
  end
  if wanted and R.RingForMe(id) and R.RingNow(id) and H.Shown() then
    local b = own.button or H.BuildRing(id, own)
    -- The first item or spell icon in the ring, else the wheel's own.
    local texture = R.RingTexture(id) or false
    if own.texture ~= texture then
      own.texture = texture
      if texture then
        b.icon:SetTexture(texture)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetWidth(b.glyph * 0.7)
        b.icon:SetHeight(b.glyph * 0.7)
      end
    end
    if not b:IsShown() then b:Show() end
    if U.mobile then H.Layer(b, own.anchor) end
  elseif own.button and own.button:IsShown() then
    own.button:Hide()
  end
end

function H.RefreshRings()
  local config = R.Config()
  if not config or not config.ringHud or type(U.RegisterMover) ~= "function" then return end
  local id
  for id = 1, R.ringMax do H.RefreshRing(id) end
end

function H.Refresh()
  if not H.Register() then return end
  -- Mobile: the wheel's own anchor (mobile/radial.lua).
  if R.RegisterLayout then R.RegisterLayout() end
  H.RefreshRings()
  H.RefreshQuest()
  if H.Wanted() then
    local b = H.Build()
    if not b:IsShown() then b:Show() end
    if U.mobile then H.Layer(b) end
  elseif H.button and H.button:IsShown() then
    H.button:Hide()
  end
end

H.driver = CreateFrame("Frame", nil, UIParent)
H.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  H.elapsed = H.elapsed + (now - (H.lastTick or now))
  H.lastTick = now
  if H.elapsed < H.period then return end
  H.elapsed = 0
  local ok, err = pcall(H.Refresh)
  if not ok and not H.failed then
    H.failed = true
    U.Error("radial hud: " .. tostring(err))
  end
end)
