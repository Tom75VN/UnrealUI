-- unrealUI :: mobile/roundbuttons.lua
--
-- Mobile client: round spell buttons on the bottom-right touch HUD.
--
-- The HUD's spell buttons are the stock ActionButton1-8 (CheckButton, parent
-- MainMenuBarArtFrame), laid out in an arc by the client; their art is the
-- vanilla template's and ActionButton_Update / ActionButton_UpdateUsable run
-- in Lua (UnrealRuntimeProbe mobilehud, 2026-11-30). ActionButton1 is the big
-- one (98 units, icon 83); the others are 68 (icon 57).
--
-- There is no mask API and SetPortraitToTexture draws nothing, so the icon is
-- drawn as a few overlapping rectangles whose corners and notches all lie
-- under a bronze rim (round.Rect; knowledge.json /
-- textures.round_icon_by_horizontal_slices). As few as the rim can hide: a
-- frame costs by its visible textures (actionbars.frame_cost_scales_with_regions),
-- and 16 strips per icon made the sound stutter (player report 2026-12-12: gone
-- with the square desktop style). The native icon is hidden
-- and its path is read from GetActionTexture, never from the native region.
--
-- Square state art is swapped for round art: normal (cleared after every
-- update, the client sets it again each time), pushed, highlight, checked,
-- flash and the equipped-item border. Count and macro name stay native; the
-- slot number (HotKey) and spell rank (Rank) are hidden.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local round = {}
M.roundButtons = round

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
-- Rings from tools/make_mobile_spell_rings.py. ringDisc sizes pre-rounded
-- icons. The strip discs are wider: they are how far the pieces' corners reach.
-- With 4 pieces the notches between them reach in to 0.894 of it, and both must
-- fall on the ring's solid metal (measured: small 0.85-0.96, main 0.83-0.96).
round.ringPath = TEXTURES .. "small-spell-ring"
round.ringLargePath = TEXTURES .. "small-spell-ring-large"  -- bigger buttons
round.discPath = TEXTURES .. "hud-menu-disc"
round.ringDisc = 0.875
round.mainRingPath = TEXTURES .. "main-spell-ring"
round.stripDisc = 0.958
-- The radius the ring leaves visible: the icon is fitted to it, so only the
-- square's corners are cut (user request 2026-12-08). The strips past it, up
-- to the disc, hide under the ring and take the icon's trimmed border.
round.ringView = 0.84
round.mainRingView = 0.82
round.mainStripDisc = 0.945
round.pushedPath = TEXTURES .. "actionbutton-pushed"
round.highlightPath = TEXTURES .. "actionbutton-highlight"
round.checkedPath = TEXTURES .. "actionbutton-checked"
round.flashPath = TEXTURES .. "actionbutton-flash"

round.count = 10           -- ActionButton1-8 form the HUD arc; 9-10 held pages
round.strips = 4           -- pieces of one icon: 3 show past the small ring's edge
round.crop0 = 0.08         -- trim the icon's own square border
round.crop1 = 0.92
round.iconShare = 83.04 / 98.16   -- icon side / button side, measured
round.state = {}
round.index = {}
round.laid = {}            -- icon state -> its button, every one ever laid

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2 = pcall(fn, object, a, b, c, d)
  if ok then return true, r1, r2 end
  return false
end

-- In a stance (warrior Battle Stance, emulator diag 2026-12-03) the client
-- shows BonusActionButton1-8 in place of ActionButton1-8, which it keeps at
-- alpha 0: both sets are rounded and laid out alike.
round.prefixes = { "ActionButton", "BonusActionButton" }

local i, p
for p = 1, table.getn(round.prefixes) do
  for i = 1, round.count do
    round.index[round.prefixes[p] .. i] = i
  end
end

-- Action slot of a HUD button, through the client's own paging when present.
function round.Slot(button)
  -- Addon buttons (hudextra.lua) know their own slot.
  if button and button.uuiSlot then return button.uuiSlot end
  if type(ActionButton_GetPagedID) == "function" then
    local ok, slot = pcall(ActionButton_GetPagedID, button)
    if ok and slot then return slot end
  end
  local ok, id = Call(button, "GetID")
  return ok and id or nil
end

-- One-time: strip textures, rim, and round state art on the button itself.
function round.Build(button, name)
  local main = round.index[name] == 1
  local st = { strips = {}, inDisc = {}, size = nil,
    disc = main and round.mainStripDisc or round.stripDisc,
    view = main and round.mainRingView or round.ringView,
    -- Template regions, made with the button: looked up once, not on every
    -- update (round.Refresh runs for each button on every page change).
    icon = Global(name .. "Icon"), hotKey = Global(name .. "HotKey"),
    rank = Global(name .. "Rank"), macroName = Global(name .. "Name") }
  local n
  for n = 1, round.strips do
    st.strips[n] = button:CreateTexture(nil, "BACKGROUND")
  end
  -- ARTWORK keeps the rim under the button's text: the macro name is
  -- OVERLAY and the count is lifted to OVERLAY below (same-layer order is
  -- not defined; the rim covered "reload", 2026-11-30).
  st.ring = button:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(main and round.mainRingPath or round.ringPath)
  st.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
  Call(Global(name .. "Count"), "SetDrawLayer", "OVERLAY")

  Call(button, "SetPushedTexture", round.pushedPath)
  Call(button, "SetHighlightTexture", round.highlightPath)
  Call(button, "SetCheckedTexture", round.checkedPath)
  Call(Global(name .. "Flash"), "SetTexture", round.flashPath)
  Call(Global(name .. "Border"), "SetTexture", round.checkedPath)

  round.state[name] = st
  return st
end

-- Piece `n` of `count` that together fill a disc: its half width and half
-- height. All are centred and overlap, from tall and narrow to low and wide,
-- each showing its own part of the same picture. Their corners lie at `r`, the
-- notches between them at r * sqrt(count / (count + 1)): the closest to a
-- circle that many rectangles can get.
function round.Rect(n, count, r)
  return r * math.sqrt(n / (count + 1)), r * math.sqrt((count + 1 - n) / (count + 1))
end

function round.Scale(button)
  local ok, scale = Call(button, "GetEffectiveScale")
  return ok and tonumber(scale) or 1
end

-- Strip geometry for the button's current size and scale: the client resizes
-- it, and hudarc.lua / Edit Mode rescale it. Pieces hang from the button's
-- centre, as the ring does, so the two cannot drift apart; points
-- set at an earlier scale left the icon off the ring (user report 2026-12-08).
function round.Layout(button, st)
  local ok, size = Call(button, "GetWidth")
  size = ok and tonumber(size) or nil
  if not size or size <= 0 then return end
  local scale = round.Scale(button)
  round.laid[st] = button
  if not st.stale and size == st.size and scale == st.scale then return end
  st.stale = nil
  st.size, st.scale = size, scale
  st.pass = (st.pass or 0) + 1   -- hudcooldown.lua re-places on a new pass

  local S = size * round.iconShare
  local half = S / 2
  local r = half * st.disc
  local mid = (round.crop0 + round.crop1) / 2
  -- Texture units per screen unit: the crop spans the visible circle.
  local per = (round.crop1 - round.crop0) / (S * st.view)
  st.ring:SetWidth(S)
  st.ring:SetHeight(S)

  local n
  for n = 1, round.strips do
    local tex = st.strips[n]
    local hw, hh = round.Rect(n, round.strips, r)
    tex:ClearAllPoints()
    tex:SetWidth(hw * 2)
    tex:SetHeight(hh * 2)
    tex:SetPoint("CENTER", button, "CENTER", 0, 0)
    tex:SetTexCoord(mid - hw * per, mid + hw * per, mid - hh * per, mid + hh * per)
    st.inDisc[n] = true
  end
end

-- The native square icon must never draw over the round strips. Hide() alone
-- let it through: when Stealth ends the Stealth-page buttons drew their full
-- square icon for a frame while IsShown() read false (emulator burst capture
-- 2026-12-10); likely the same on a player's macro slot (screenshot
-- 2026-12-09). It is also parked off screen,
-- as the nameplate text is (mobile/nameplates.lua MuteFont): Show() keeps the
-- anchor. Not SetAlpha: a texture's alpha darkens, not fades, here
-- (rendering.texture_setalpha_darkens_not_translucent).
-- Hides a client region and parks it off screen (also petbar.lua's stance
-- toggle, which flashed its square icon on every tap, emulator 2026-12-10).
-- `keepShown`: parked only (the pet toggle's art is faded, never hidden).
function round.Park(region, keepShown)
  if not region then return end
  if not keepShown then Call(region, "Hide") end
  local ok, point, relative = Call(region, "GetPoint", 1)
  if ok and point == "TOPRIGHT" and relative == UIParent then return end
  pcall(function()
    region:ClearAllPoints()
    region:SetWidth(1)
    region:SetHeight(1)
    region:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -2000, -2000)
  end)
end

function round.MuteIcon(st)
  round.Park(st.icon)
end

-- The timer's check: writes only to an icon shown again or moved back.
function round.KeepIconMuted(st)
  if not st.icon then return end
  local _, shown = Call(st.icon, "IsShown")
  local _, point, relative = Call(st.icon, "GetPoint", 1)
  if shown or point ~= "TOPRIGHT" or relative ~= UIParent then round.MuteIcon(st) end
end

-- Re-lays a built button after a size or scale change.
function round.Relayout(button)
  local ok, name = Call(button, "GetName")
  local st = ok and name and round.state[name]
  if st then round.Layout(button, st) end
end

function round.Color(st, r, g, b)
  local n
  for n = 1, round.strips do
    st.strips[n]:SetVertexColor(r, g, b)
  end
  if st.square then st.square.icon:SetVertexColor(r, g, b) end
end

-- Desktop style (hudbar.lua, Bar layout's "Modern WoW style", user request
-- 2026-12-07): a button on a bar is drawn square with desktop's Modern WoW
-- action-button art (modules/actionbar.lua modernWowAction, the same media
-- tokens and proportions): the slot plate (the bar's "Slot background"), the
-- ring ("Slot border"), the hover art as pushed, highlight and checked.
-- Everything is a region of the button itself: a child frame would not take
-- the button's alpha on this client (rendering.parent_alpha_not_propagated;
-- the stance swap and the full screen chat hide buttons by alpha). Layers:
-- plate BACKGROUND, icon BORDER, cooldown wipe ARTWORK (hudcooldown.lua),
-- ring OVERLAY.
round.stockFlash = "Interface\\Buttons\\UI-QuickslotRed"

function round.SquareSpec(name)
  local bar = M.hudBar
  if not bar or not bar.ButtonStyle then return nil end
  return bar.ButtonStyle(name)
end

-- The icon's inset from the button's edge while square, for the wipe.
function round.SquareInset(name)
  local st = round.state[name]
  local sq = st and st.square
  if not sq or not sq.on then return nil end
  return sq.inset
end

function round.PaintSquare(button, st, path, spec)
  local media = UnrealUI and UnrealUI.media and UnrealUI.media.modernWow
  if not media then return nil end
  local tex, geo = media.texture, media.actionBar
  local sq = st.square
  if not sq then
    sq = {
      face = button:CreateTexture(nil, "BACKGROUND"),
      icon = button:CreateTexture(nil, "BORDER"),
      ring = button:CreateTexture(nil, "OVERLAY"),
    }
    sq.face:SetTexture(tex.actionButton)
    sq.ring:SetTexture(tex.actionButtonBorder)
    sq.ring:SetVertexColor(0.9, 0.9, 0.9, 1)
    sq.icon:SetTexCoord(round.crop0, round.crop1, round.crop0, round.crop1)
    st.square = sq
    st.tint = nil   -- the new icon takes the tint (round.Usable)
  end
  -- Desktop's chrome is 5 units past a 30-unit button; kept in proportion.
  local ok, size = Call(button, "GetWidth")
  size = ok and tonumber(size) or nil
  if size and size > 0 then
    local grow = size * geo.buttonGrow / 30
    local chrome = size + grow
    -- With the plate the icon sits 2 in from a 30-unit edge; without it, out
    -- to the ring's inner line (modernWowAction.SyncFace).
    local inset = size * 2 / 30
    if not spec.slotBackground then
      inset = math.max(0, chrome * geo.borderOpening - grow / 2)
    end
    if sq.size ~= size or sq.slotBackground ~= spec.slotBackground then
      sq.size, sq.slotBackground, sq.inset, sq.chrome = size, spec.slotBackground, inset, chrome
      sq.face:ClearAllPoints()
      sq.face:SetPoint("CENTER", button, "CENTER", 0, 0)
      sq.face:SetWidth(chrome)
      sq.face:SetHeight(chrome)
      sq.ring:ClearAllPoints()
      sq.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
      sq.ring:SetWidth(chrome)
      sq.ring:SetHeight(chrome)
      sq.icon:ClearAllPoints()
      sq.icon:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
      sq.icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    end
  end
  if spec.slotBackground then sq.face:Show() else sq.face:Hide() end
  if spec.border then sq.ring:Show() else sq.ring:Hide() end
  if path then
    sq.icon:SetTexture(path)
    sq.icon:Show()
  else
    sq.icon:Hide()
  end
  return sq
end

function round.DrawSquare(button, name, st, path, spec)
  local sq = round.PaintSquare(button, st, path, spec)
  if not sq then return false end
  if not sq.on then
    sq.on = true
    local hover = UnrealUI.media.modernWow.texture.actionButtonHover
    Call(button, "SetPushedTexture", hover)
    Call(button, "SetHighlightTexture", hover)
    Call(button, "SetCheckedTexture", hover)
    Call(Global(name .. "Flash"), "SetTexture", round.stockFlash)
    Call(Global(name .. "Border"), "SetTexture", hover)
    st.ring:Hide()
    local n
    for n = 1, round.strips do st.strips[n]:Hide() end
    st.stripPath = nil   -- round.Refresh draws the strips again when back
  end
  return true
end

-- Back to the round art (Bar layout or its style turned off).
function round.Unsquare(button, name, st)
  local sq = st.square
  if not sq or not sq.on then return end
  sq.on = false
  sq.face:Hide()
  sq.icon:Hide()
  sq.ring:Hide()
  Call(button, "SetPushedTexture", round.pushedPath)
  Call(button, "SetHighlightTexture", round.highlightPath)
  Call(button, "SetCheckedTexture", round.checkedPath)
  Call(Global(name .. "Flash"), "SetTexture", round.flashPath)
  Call(Global(name .. "Border"), "SetTexture", round.checkedPath)
  st.ring:Show()
end

-- The current target is too far (or too close) for the slot's spell. Measured
-- on this client: IsActionInRange gives 0 out of range, true in range and nil
-- with no target (actionbars.range_calls_runtime_unverified); false is read as
-- 0, as desktop's UpdateUsable does.
function round.OutOfRange(slot)
  if type(IsActionInRange) ~= "function" then return false end
  if type(ActionHasRange) == "function" then
    local okHas, has = pcall(ActionHasRange, slot)
    if not okHas or not has then return false end
  end
  local ok, range = pcall(IsActionInRange, slot)
  return ok and (range == 0 or range == false)
end

-- Out of range: a dimmed icon under a muted red rim, so ready spells stand
-- out. A strong red tint flattened warm icons into blobs, and a bright rim
-- read as an active button (user screenshots 2026-12-10).
function round.RangeRim(st, out)
  if out then
    st.ring:SetVertexColor(0.7, 0.32, 0.32)
  else
    st.ring:SetVertexColor(1, 1, 1)
  end
  local sq = st.square
  if not sq then return end
  if out then
    sq.ring:SetVertexColor(0.7, 0.32, 0.32)
  else
    sq.ring:SetVertexColor(0.9, 0.9, 0.9)   -- as round.DrawSquare draws it
  end
end

-- Mirrors ActionButton_UpdateUsable's icon tint from the action API, plus the
-- out of range look. `slot` when the caller has just read it. Range has no
-- event: round.Watch polls it.
function round.Usable(button, st, slot)
  slot = slot or round.Slot(button)
  if not slot or type(IsUsableAction) ~= "function" then return end
  local ok, usable, noMana = pcall(IsUsableAction, slot)
  if not ok then return end
  -- An unchanged tint is not set again: ActionButton_Update and
  -- ActionButton_UpdateUsable run for every button on each page change.
  local tint = 3
  if round.OutOfRange(slot) then
    tint = 4
  elseif usable then
    tint = 1
  elseif noMana then
    tint = 2
  end
  if st.tint == tint then return end
  st.tint = tint
  round.RangeRim(st, tint == 4)
  if tint == 1 then
    round.Color(st, 1, 1, 1)
  elseif tint == 2 then
    round.Color(st, 0.5, 0.5, 1)
  elseif tint == 4 then
    round.Color(st, 0.68, 0.5, 0.5)
  else
    round.Color(st, 0.4, 0.4, 0.4)
  end
end

function round.Refresh(button)
  if not button then return end
  local ok, name = Call(button, "GetName")
  if not ok or not name or not round.index[name] then return end
  local st = round.state[name] or round.Build(button, name)
  round.Layout(button, st)

  local slot = round.Slot(button)
  local path
  if slot and type(GetActionTexture) == "function" then
    local okTex, value = pcall(GetActionTexture, slot)
    if okTex then path = value end
  end
  -- A filled slot with no texture from the API (not seen; guards the
  -- player's macro report) takes the client's own icon picture: the native
  -- icon is parked off screen (round.MuteIcon), so it would leave an empty
  -- ring. Empty slots keep a stale picture there, hence HasAction.
  if (not path or path == "") and slot and type(HasAction) == "function" then
    local okHas, has = pcall(HasAction, slot)
    local _, native = Call(st.icon, "GetTexture")
    if okHas and has and type(native) == "string" and native ~= "" then
      path = native
    end
  end

  round.MuteIcon(st)
  Call(button, "SetNormalTexture", "")
  -- Slot number (top right) and spell rank (bottom left) are not shown
  -- (user request 2026-11-30).
  Call(st.hotKey, "Hide")
  Call(st.rank, "Hide")
  -- A pet food's feed macro looks like the item: no name under it.
  if slot and UnrealUI and UnrealUI.IsFeedMacroSlot(slot) then
    st.nameHidden = true
    Call(st.macroName, "Hide")
  elseif st.nameHidden then
    st.nameHidden = nil
    Call(st.macroName, "Show")
  end

  local square = round.SquareSpec(name)
  if square and round.DrawSquare(button, name, st, path, square) then
    round.Usable(button, st, slot)
    return
  end
  round.Unsquare(button, name, st)

  -- Redrawn only for a new icon or a new layout (round.Layout's pass), not
  -- on every native update of an unchanged button.
  if st.stripPath ~= (path or false) or st.stripPass ~= st.pass then
    st.stripPath, st.stripPass = path or false, st.pass
    local n
    for n = 1, round.strips do
      local tex = st.strips[n]
      if path and st.inDisc[n] then
        tex:SetTexture(path)
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
  round.Usable(button, st, slot)
end

function round.RefreshUsable(button)
  if not button then return end
  local ok, name = Call(button, "GetName")
  if not ok or not name then return end
  local st = round.state[name]
  if st then round.Usable(button, st) end
end

function round.RefreshAll()
  local n, p
  for p = 1, table.getn(round.prefixes) do
    for n = 1, round.count do
      round.Refresh(Global(round.prefixes[p] .. n))
    end
  end
end

-- Post-hooks keep the round art after every native update in the same frame.
-- The vanilla handlers take the button as `this`.
function round.Hook()
  if round.hooked then return true end
  if type(hooksecurefunc) ~= "function" then return false end
  local okA = pcall(hooksecurefunc, "ActionButton_Update", function()
    round.Refresh(this)
  end)
  local okB = pcall(hooksecurefunc, "ActionButton_UpdateUsable", function()
    round.RefreshUsable(this)
  end)
  round.hooked = okA and okB
  return round.hooked
end

-- Jump and target: plain Buttons under MainMenuBar (68 units) whose only art
-- is the NormalTexture (UI-Jump-Up, UI-PanelMobile-Target-Up; unrealUI diag
-- 2026-12-01). Their icon is swapped for a pre-rounded TGA
-- (tools/make_mobile_hud_icons.py) under the same small ring as the spells,
-- darkened while the button is held.
round.native = {
  { name = "JumpButton", path = TEXTURES .. "hud-jump", key = "hud-jump" },
  { name = "NearestTargetButton", path = TEXTURES .. "hud-target", key = "hud-target" },
  -- The client's swim Dive button (placed by hudarc.lua): its square "active"
  -- highlight turns round and its "Dive" caption goes, as Jump has none.
  { name = "DiabloDiveButton", path = TEXTURES .. "hud-dive", key = "hud-dive",
    active = "DiabloDiveButtonActive", label = "DiabloDiveButtonLabel" },
}
round.nativeState = {}
round.nativePushedShade = 0.65   -- the icon darkens while held

-- The button's state texture holding the entry's icon, re-applied when the
-- path differs (the client could set its own art again); true when it was.
function round.NativeArt(button, entry, state)
  local _, tex = Call(button, "Get" .. state .. "Texture")
  local _, current = Call(tex, "GetTexture")
  if type(current) == "string"
    and string.find(string.lower(current), entry.key, 1, true) then
    return tex, false
  end
  Call(button, "Set" .. state .. "Texture", entry.path)
  _, tex = Call(button, "Get" .. state .. "Texture")
  return tex, true
end

function round.StyleNative(entry)
  local button = Global(entry.name)
  if not button then return end
  local st = round.nativeState[entry.name]
  if not st then
    st = {}
    -- OVERLAY: above the NormalTexture (ARTWORK); these buttons carry no text.
    st.ring = button:CreateTexture(nil, "OVERLAY")
    st.ring:SetTexture(round.ringPath)
    st.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
    Call(button, "SetHighlightTexture", round.highlightPath)
    round.nativeState[entry.name] = st
  end

  if entry.label then Call(Global(entry.label), "Hide") end

  -- A held button draws its pushed texture instead of the normal one, so both
  -- carry the icon (a see-through overlay there made it vanish on press).
  local normal, newNormal = round.NativeArt(button, entry, "Normal")
  local pushed, newPushed = round.NativeArt(button, entry, "Pushed")
  -- A disabled button keeps the icon too: else it vanishes.
  local off, newOff = round.NativeArt(button, entry, "Disabled")
  if newNormal or newPushed or newOff then st.size = nil end

  local ok, size = Call(button, "GetWidth")
  size = ok and tonumber(size) or nil
  local scale = round.Scale(button)
  if not size or size <= 0 or (size == st.size and scale == st.scale)
    or not normal or not pushed or not off then
    return
  end
  st.size, st.scale = size, scale
  local active = entry.active and Global(entry.active)
  if active then
    -- Direct: Call pads nil arguments, which blanks a texture here.
    active:SetTexture(round.checkedPath)
    active:ClearAllPoints()
    active:SetPoint("CENTER", button, "CENTER", 0, 0)
    active:SetWidth(size)
    active:SetHeight(size)
  end
  local S = size * round.iconShare
  local disc = S * round.ringDisc
  st.ring:SetWidth(S)
  st.ring:SetHeight(S)
  local _, tex
  for _, tex in ipairs({ normal, pushed, off }) do
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", button, "CENTER", 0, 0)
    tex:SetWidth(disc)
    tex:SetHeight(disc)
  end
  local shade = round.nativePushedShade
  pushed:SetVertexColor(shade, shade, shade)
end

function round.StyleNativeAll()
  local n
  for n = 1, table.getn(round.native) do
    round.StyleNative(round.native[n])
  end
end

-- Press burst on every spell button (user request 2026-12-01): the first half of
-- the action-bar proc alert, spell-alert-start. The sheet is 5x6 cells of 128;
-- cells 1-15 are the round flash closing into sparks, the square border starts
-- at cell 16 and is never drawn. No FlipBook API here, so cells are stepped by
-- hand at Blizzard's rate (30 cells in 0.7 s).
round.burst = {
  path = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\ui\\spell-alert-start",
  columns = 5,
  rows = 6,
  last = 15,
  cellTime = 0.7 / 30,
  ringShare = 0.61,        -- bright ring's outer diameter / cell side, measured
  state = {},              -- button name -> its burst
}

function round.burst.Cell(st, index)
  local b = round.burst
  local row = math.floor((index - 1) / b.columns)
  local column = index - 1 - row * b.columns
  st.tex:SetTexCoord(column / b.columns, (column + 1) / b.columns,
    row / b.rows, (row + 1) / b.rows)
  st.cell = index
end

function round.burst.Step(st)
  local b = round.burst
  local index = math.floor((GetTime() - st.start) / b.cellTime) + 1
  if index > b.last then
    st.frame:Hide()
  elseif index ~= st.cell then
    b.Cell(st, index)
  end
end

-- The frame is built on the button's first press: an unused button costs no
-- extra region.
function round.burst.Build(st)
  local frame = CreateFrame("Frame", nil, st.button)
  frame:Hide()
  Call(frame, "EnableMouse", false)
  frame:SetPoint("CENTER", st.button, "CENTER", 0, 0)
  local tex = frame:CreateTexture(nil, "OVERLAY")
  tex:SetTexture(round.burst.path)
  tex:SetAllPoints(frame)
  frame:SetScript("OnUpdate", function() round.burst.Step(st) end)
  st.frame, st.tex = frame, tex
end

-- Each press restarts it. Sized from the button so the ring lands on the rim,
-- `st.share` of the button's width (the pad bar's rim fills its button).
function round.burst.Play(st)
  local b = round.burst
  local ok, size = Call(st.button, "GetWidth")
  size = ok and tonumber(size) or nil
  if not size or size <= 0 then return end
  if not st.frame then b.Build(st) end
  size = size * (st.share or round.iconShare) / b.ringShare
  st.frame:SetWidth(size)
  st.frame:SetHeight(size)
  local okLevel, level = Call(st.button, "GetFrameLevel")
  level = okLevel and tonumber(level) or nil
  if level then Call(st.frame, "SetFrameLevel", level + 3) end
  st.start = GetTime()
  b.Cell(st, 1)
  st.frame:Show()
end

-- Played from OnClick only, so the flash means the button really fired. A
-- touch that starts on a button and then slides turns the camera: the client
-- may send OnMouseDown but never OnClick, and a press-time flash showed a
-- spell that never went off (user report 2026-12-01). `allow`, when given,
-- says whether this click plays it.
function round.burst.Install(name, allow)
  local b = round.burst
  if b.state[name] then return end
  local button = Global(name)
  if not button or type(button.HookScript) ~= "function" then return end
  local st = { button = button }
  b.state[name] = st
  Call(button, "HookScript", "OnClick", function()
    if not allow or allow() then b.Play(st) end
  end)
end

function round.burst.InstallAll()
  local n, p
  for p = 1, table.getn(round.prefixes) do
    for n = 1, round.count do
      round.burst.Install(round.prefixes[p] .. n)
    end
  end
  -- Jump and target (user request 2026-12-01).
  for n = 1, table.getn(round.native) do
    round.burst.Install(round.native[n].name)
  end
end

-- An icon must never stay off its ring (player screenshot 2026-12-08), so
-- three things re-lay it. A parent's rescale reaches a button with no native
-- update: size and scale are re-checked on a short tick. A screen change may
-- keep both values: every icon is re-laid then. For any cause not known, one
-- icon on screen per healPeriod is re-laid anyway, the longest waiting first,
-- and a button back on screen at once. Not every button on every tick: 80
-- layout writes each time kept the game laying out its HUD without a pause
-- (more writes than the client's own HUD, 2026-12-12).
round.watch = CreateFrame("Frame", nil, UIParent)
round.watchPeriod = 0.2
round.hiddenPeriod = 1   -- for buttons not on screen (stance set, empty pet bar)
round.healPeriod = 0.6
round.watchLast = 0

function round.Invalidate()
  local st
  for st in pairs(round.laid) do st.stale = true end
  local _, native
  for _, native in pairs(round.nativeState) do native.size = nil end
end

function round.Watch()
  local now = GetTime()
  if now - round.watchLast < round.watchPeriod then return end
  round.watchLast = now
  local st, button, oldest
  local all = now >= (round.hiddenAt or 0)
  if all then round.hiddenAt = now + round.hiddenPeriod end
  for st, button in pairs(round.laid) do
    local _, visible = Call(button, "IsVisible")
    visible = visible and true or false
    if visible and not st.onScreen then st.stale, st.healed = true, now end
    st.onScreen = visible
    if visible and (not oldest or (st.healed or 0) < (oldest.healed or 0)) then oldest = st end
    if visible or all or st.stale then
      round.Layout(button, st)
      round.KeepIconMuted(st)   -- a native re-anchor outside the hooks
    end
    if visible and not st.plain then round.Usable(button, st) end
  end
  -- Re-laid on the next tick.
  if oldest and now >= (round.healAt or 0) then
    round.healAt = now + round.healPeriod
    oldest.stale, oldest.healed = true, now
  end
end

round.watch:SetScript("OnUpdate", round.Watch)
round.watch:SetScript("OnEvent", round.Invalidate)
local _, screenEvent
for _, screenEvent in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED",
  "PLAYER_ENTERING_WORLD" }) do
  pcall(round.watch.RegisterEvent, round.watch, screenEvent)
end

-- PLAYER_LOGIN / PLAYER_ENTERING_WORLD are EXISTENCE_ONLY on this client (see
-- core/init.lua), so a one-second timer on the same frame is the fallback.
local driver = CreateFrame("Frame", nil, UIParent)
local waited = 0
local lastTick

local function Finish()
  if not Global("ActionButton1") then return end
  round.Hook()
  round.RefreshAll()
  round.StyleNativeAll()
  round.burst.InstallAll()
  if M.LoginMark then M.LoginMark("round buttons") end
  driver:UnregisterAllEvents()
  driver:SetScript("OnUpdate", nil)
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", Finish)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then waited = waited + (now - lastTick) end
  lastTick = now
  if waited >= 1 then
    waited = 0
    Finish()
  end
end)
