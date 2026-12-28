-- unrealUI :: mobile/hudarc.lua
--
-- Mobile client: places the HUD spell buttons (ActionButton1-8) in a fan
-- around a larger ActionButton1, bottom-right (user mock-up 2026-12-01).
--
-- Every size and offset below is in UIParent units, measured from the
-- mock-up (screen 768 high): ActionButton1's centre sits at a fixed offset
-- from the screen's bottom-right corner, the others on two rings around it
-- (user layout 2026-12-01, sizes 1 : 0.7 : 0.55): 2-4 medium on the inner
-- ring, 5-10 small on the outer ring, clockwise from bottom-left, 9-10 (held
-- pages only) last, so the most used slots sit nearest the thumb and every
-- page keeps the same positions. Each button is scaled so its width matches, and its
-- anchor offsets are converted to its own units (SetPoint offsets are in the
-- anchored frame's units) from the effective-scale ratio.
--
-- The client lays the arc out itself and may do it again, so the layout is
-- checked on every button update and twice a second. Never moved in combat
-- (InCombatLockdown exists on this client).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local arc = {}
M.hudArc = arc

-- Visible disc = 0.846 of the button (roundbuttons iconShare).
arc.bigSize = 164           -- disc ~139
arc.mediumSize = 116        -- disc ~98
arc.smallSize = 92          -- disc ~78
arc.medium = { [2] = true, [3] = true, [4] = true }
-- Big centre from screen bottom-right; 31 further left than the mock-up so a
-- medium target fits on its right.
arc.bigX, arc.bigY = -200, 147
-- Centres from the big centre. Inner ring radius 155 at 45 degree steps,
-- outer ring radius 273 at 22 degree steps: discs at least ~20 apart.
arc.offsets = {
  [2] = { -155,   0 },
  [3] = { -110, 110 },
  [4] = {    0, 155 },
  [5] = { -269, -47 },
  [6] = { -267,  57 },
  [7] = { -226, 153 },
  [8] = { -153, 226 },
  -- The client shows 9-10 only while page 2-4 is held (user screenshot
  -- 2026-12-01); on page 1 hudextra.lua's buttons take these places.
  [9]  = {  -57, 267 },
  [10] = {   47, 269 },
}
arc.last = 10               -- highest ActionButton placed
arc.period = 0.5

-- Target and jump, right of the big button (user request 2026-12-01). Target
-- is pressed about as often as a rotation spell: medium size, right beside
-- the big button. Jump below it. Centres from the big centre; a button with
-- no nativeSize keeps its own size.
arc.native = {
  NearestTargetButton = { 130, 40 },
  JumpButton = { 128, -67 },
}
arc.nativeSize = { NearestTargetButton = arc.mediumSize }
-- The client's Dive button (option "Dive button appears next to Jump while
-- swimming"): it anchors it on the target button (MuMu 2026-12-16), so it is
-- moved left of Jump and follows Jump's anchor, scale and pad replacement.
-- Offsets from Jump's centre, in Jump widths.
arc.dive = "DiabloDiveButton"
arc.diveX, arc.diveY = -1, -0.25
-- Each rests on an anchor of its own, moved in Edit Mode (user request
-- 2026-12-07; before, holding the button moved it).
arc.anchorSpec = {
  NearestTargetButton = { id = "mobiletarget", label = "HUD_TARGET",
    frame = "UnrealUIMobileTargetAnchor" },
  JumpButton = { id = "mobilejump", label = "HUD_JUMP",
    frame = "UnrealUIMobileJumpAnchor" },
}
arc.anchors = {}
-- Edit Mode's scale per button, and the unscaled size of one without a
-- nativeSize, read before the first rescale.
arc.factor, arc.baseSize = {}, {}
-- Places saved by the old hold (quickmove.lua), taken over once.
arc.oldKey = "hud:"
-- The spell fan (1-10) rests on one anchor, the big button's centre, moved and
-- scaled in Edit Mode (user request 2026-12-07). Measured on MuMu: UIParent
-- offsets and the arc's button offsets are drawn in the same units.
arc.groupFactor = 1
-- Free mode, a toggle in that anchor's panel (user request 2026-12-07): each
-- spell slot (1-10) rests on an anchor of its own, moved and sized alone (by
-- size, not scale: the fan has three sizes; user request 2026-12-07).
-- Edit Mode's magnet and red alignment guides (core/mover.lua) line them up.
-- Turned on, a slot never placed starts where the fan has it. Bar layout
-- (hudbar.lua) puts them on action bar 1 instead, with bars 2-5 beside it.
arc.slots, arc.slotFactor = {}, {}
arc.slotId = "mobilespell"  -- .. slot

-- Soft dark crescent behind both rings of spells (user choice 2026-12-01).
-- Drawn by tools/make_mobile_hud_arc.py, which prints the size and centre
-- (from the big centre, same units as bigSize) below: adjust its OUTER table
-- and rerun it when offsets change.
-- The client draws the HUD buttons ~1.47x larger than plain UIParent units
-- say (in-game screenshot 2026-12-01; not visible through
-- GetEffectiveScale), so the art is a sibling of ActionButton1 with its
-- scale, anchored to it and sized from its width, never in UIParent units.
arc.artPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\ability-wheel-arc"
arc.artW, arc.artH = 411.0, 411.0
arc.artX, arc.artY = -121.5, 77.5
arc.artAlpha = 0.25

local STRATA_BELOW = {
  LOW = "BACKGROUND", MEDIUM = "LOW", HIGH = "MEDIUM", DIALOG = "HIGH",
  FULLSCREEN = "DIALOG", FULLSCREEN_DIALOG = "FULLSCREEN", TOOLTIP = "FULLSCREEN_DIALOG",
}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and M.Method(object, method)
  if not fn then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(fn, object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

local function Num(object, method)
  local ok, v = Call(object, method)
  v = ok and tonumber(v) or nil
  if v and v > 0 then return v end
  return nil
end

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

local function Near(a, b, tol)
  a = tonumber(a)
  b = tonumber(b)
  if not a or not b then return false end
  return math.abs(a - b) < (tol or 0.5)
end

-- With a controller the gamepad bar (gamepadbar.lua) replaces the arc.
arc.away = 4000   -- UIParent units past the right screen edge
function arc.Replaced()
  return M.gamepadBar and M.gamepadBar.active and true or false
end

-- "Collapse spell buttons" (user request 2026-12-09), as the client's pet and
-- stance toggles: on, a HUD button (hudcollapse.lua) sends every spell button
-- (fan, slots 9-10, extra buttons, bars) off screen and back. Target and jump
-- stay. Edit Mode always shows them.
function arc.Collapsible()
  local config = arc.Config()
  return config and config.collapse == true or false
end

function arc.Collapsed()
  local config = arc.Config()
  if not config or config.collapse ~= true or config.collapsed ~= true then return false end
  local U = UnrealUI
  return not (U and U.IsUnlocked and U.IsUnlocked())
end

function arc.SetCollapsible(on)
  local config = arc.Config()
  if not config then return end
  config.collapse = on and true or false
  if not on then config.collapsed = false end
  arc.Apply()
end

-- The HUD button: at once, in combat too (arc.MovesInCombat).
function arc.SetCollapsed(on)
  local config = arc.Config()
  if not config or config.collapse ~= true then return end
  config.collapsed = on and true or false
  arc.Apply()
end

-- The client's buttons are left alone in combat, except with the pad bar
-- (gamepadbar.lua movesHud) or the collapse button, which must work mid-fight.
function arc.MovesInCombat()
  return (M.gamepadBar and M.gamepadBar.movesHud) or arc.Collapsible()
end

-- Scale so the button is `size` UIParent units wide (nil keeps its scale),
-- then centre it at (x, y) UIParent units from the screen's bottom-right
-- corner, or from the centre of `anchor`. `spell`: collapsed with the others.
local function Place(button, size, x, y, uiEff, keepPoint, anchor, spell)
  -- Moved, not hidden: the client's ActionButtonDown / Up still reach them.
  if arc.Replaced() or (spell and arc.Collapsed()) then x = x + arc.away end
  local width = Num(button, "GetWidth")
  local scale = Num(button, "GetScale")
  local eff = Num(button, "GetEffectiveScale")
  if not width or not scale or not eff then return end

  -- eff / scale is the parent's effective scale.
  local want = size and size * uiEff / (width * eff / scale)
  if want and not Near(scale, want, 0.001) then
    Call(button, "SetScale", want)
    eff = eff / scale * want
    -- The round icon follows its new scale at once (roundbuttons.lua).
    if M.roundButtons then M.roundButtons.Relayout(button) end
  end

  if keepPoint then return end
  local r = eff / uiEff
  local ox, oy = x / r, y / r
  local target = anchor or UIParent
  local corner = anchor and "CENTER" or "BOTTOMRIGHT"
  local okN, n = Call(button, "GetNumPoints")
  if okN and n == 1 then
    local ok, point, rel, relPoint, px, py = Call(button, "GetPoint", 1)
    -- GetPoint may hand the relative frame back by name.
    if anchor and type(rel) == "string" then
      local _, own = Call(anchor, "GetName")
      if rel == own then rel = anchor end
    end
    if ok and point == "CENTER" and rel == target and relPoint == corner
      and Near(px, ox) and Near(py, oy) then
      return
    end
  end
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "CENTER", target, corner, ox, oy)
end

-- Width of HUD position `i`, UIParent units at 100%.
function arc.Size(i)
  if i == 1 then return arc.bigSize end
  return arc.medium[i] and arc.mediumSize or arc.smallSize
end

-- The fan beyond the anchor (the big button's square): left, right, bottom,
-- top, for Edit Mode's handle.
function arc.GroupOutline()
  local half = arc.bigSize / 2
  local left, right, bottom, top = -half, half, -half, half
  local i, off
  for i, off in pairs(arc.offsets) do
    local size = arc.Size(i) / 2
    left = math.min(left, off[1] - size)
    right = math.max(right, off[1] + size)
    bottom = math.min(bottom, off[2] - size)
    top = math.max(top, off[2] + size)
  end
  return -left - half, right - half, -bottom - half, top - half
end

-- Created and registered once the profile is loaded; nil before.
function arc.Group()
  if arc.group then return arc.group end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return nil end
  local anchor = CreateFrame("Frame", "UnrealUIMobileSpellsAnchor", UIParent)
  anchor:SetWidth(arc.bigSize)
  anchor:SetHeight(arc.bigSize)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", arc.bigX, arc.bigY)
  arc.group = anchor
  U.RegisterMover("mobilespells", anchor, {
    label = M.L("HUD_SPELLS"),
    default = { point = "CENTER", relativePoint = "BOTTOMRIGHT",
      x = arc.bigX, y = arc.bigY },
    visible = function() return not arc.Replaced() and not arc.Free() end,
    inputStrata = "HIGH",
    scalable = true,
    onScale = function(factor)
      arc.groupFactor = factor
      arc.Apply()
    end,
    outline = arc.GroupOutline,
    resettable = true,
  })
  arc.RegisterPanel("mobilespells")
  arc.Slots()
  if M.hudBar then M.hudBar.Register() end
  return anchor
end

-- Free mode ----------------------------------------------------------------------

-- The spell buttons' settings (free, pages, extras: hudpins.lua); nil before
-- the profile is loaded.
function arc.Config()
  local U = UnrealUI
  if not U or not U.db or not U.ModuleConfig then return nil end
  return U.ModuleConfig("mobileSpells")
end

function arc.Free()
  local config = arc.Config()
  return config and config.free and true or false
end

function arc.SetFree(on)
  local config = arc.Config()
  if not config then return end
  config.free = on and true or false
  -- Desktop bar style (hudbar.lua) goes off with free mode: turning free mode
  -- back on starts from round buttons (user request 2026-12-07).
  if not on then config.barModern = false end
  if on then pcall(arc.SeedSlots) end
  arc.Settle()
  if M.hudBar then M.hudBar.Changed() else arc.Apply() end
  arc.StickOutline()
  arc.FocusBar()
end

-- Bar layout (hudbar.lua): free mode's spell buttons on action bars 1-5, as
-- on desktop.
function arc.Bar()
  local config = arc.Config()
  return arc.Free() and config.bar == true
end

function arc.SetBar(on)
  local config = arc.Config()
  if not config then return end
  -- Turned off from a bar's panel, whose anchor goes with it: the panel moves
  -- to a spell slot's instead of closing (user request 2026-12-07).
  local editor = UnrealUI and UnrealUI.MobileEditor
  local current = editor and editor.Selected and editor.Selected()
  config.bar = on and true or false
  if not on then config.barModern = false end   -- as with free mode
  arc.Settle()
  if M.hudBar then M.hudBar.Changed() else arc.Apply() end
  arc.FocusBar()
  if not on and type(current) == "string" and string.find(current, "^mobilespellbar") then
    pcall(arc.Reselect)
  end
end

-- In Edit Mode a bar's anchor is selected as they appear: the panel the
-- choice was made in belongs to an anchor that has just gone.
function arc.FocusBar()
  if arc.Bar() and M.hudBar then M.hudBar.Focus() end
end

-- The stick's handle covers the page buttons only while they are shown
-- (movestick.lua stick.Outline).
function arc.StickOutline()
  local U = UnrealUI
  if U and type(U.RefreshMoverOutline) == "function" then
    pcall(U.RefreshMoverOutline, "mobilestick")
  end
end

-- "Page buttons" (on): free mode only. Off, the page buttons beside the stick
-- go away (pagebuttons.lua), so a placed button keeps its spell.
function arc.PagesOff()
  local config = arc.Config()
  return arc.Free() and config.pages == false
end

function arc.SetPages(on)
  local config = arc.Config()
  if not config then return end
  config.pages = on and true or false
  -- A page held when they go is let go of.
  local pages = M.pageButtons
  if not on and arc.Page() > 1 and pages and pages.Select then pcall(pages.Select, 1) end
  arc.StickOutline()
end

-- One anchor per slot, shown in Edit Mode only in free mode.
function arc.Slots()
  local U = UnrealUI
  local i
  for i = 1, arc.last do
    if not arc.slots[i] then
      local index = i
      local off = i == 1 and { 0, 0 } or arc.offsets[i]
      local x, y = arc.bigX + off[1], arc.bigY + off[2]
      local slot = CreateFrame("Frame", "UnrealUIMobileSpellAnchor" .. i, UIParent)
      slot:SetWidth(arc.Size(i))
      slot:SetHeight(arc.Size(i))
      slot:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", x, y)
      arc.slots[i] = slot
      U.RegisterMover(arc.slotId .. i, slot, {
        label = string.format(M.L("HUD_SPELL_SLOT"), i),
        default = { point = "CENTER", relativePoint = "BOTTOMRIGHT", x = x, y = y },
        visible = function() return arc.Free() and not arc.Bar() and not arc.Replaced() end,
        inputStrata = "HIGH",
        scalable = true,
        sizeBase = arc.Size(i),
        onScale = function(factor)
          arc.slotFactor[index] = factor
          arc.Apply()
        end,
        resettable = true,
        -- Reset position also puts the slot back to its fan size.
        resetScale = true,
        -- Lines up with the other HUD buttons (mover.lua; Magnet off: guides only).
        alignGroup = "mobilehud",
      })
      arc.RegisterPanel(arc.slotId .. i)
    end
  end
end

-- A slot with no place of its own starts where the fan draws it, at the
-- fan's scale. Bounds are UIParent units from the bottom-left (U.MoverBounds),
-- outline included; a slot's offsets are in its own, scaled units.
function arc.SeedSlots()
  local U = UnrealUI
  local group = arc.group
  local uiEff = Num(UIParent, "GetEffectiveScale")
  local groupEff = group and Num(group, "GetEffectiveScale")
  local left, _, bottom = U.MoverBounds("mobilespells")
  if not uiEff or not groupEff or not left then return end
  local gf = groupEff / uiEff
  local padLeft, _, padBottom = arc.GroupOutline()
  local half = arc.bigSize / 2
  local cx = left + (padLeft + half) * gf
  local cy = bottom + (padBottom + half) * gf
  local percent = U.GetMoverScale("mobilespells")
  local i
  for i = 1, arc.last do
    local id, slot = arc.slotId .. i, arc.slots[i]
    local off = i == 1 and { 0, 0 } or arc.offsets[i]
    if slot and off and not U.GetPosition(id) then
      U.SetMoverScale(id, percent)
      local s = (Num(slot, "GetEffectiveScale") or uiEff) / uiEff
      U.SavePosition(id, "CENTER", "BOTTOMLEFT",
        (cx + off[1] * gf) / s, (cy + off[2] * gf) / s)
      U.ReapplyMoverPosition(slot)
    end
  end
end

-- The fan's panel: Free mode, Page buttons and Bar layout (free mode only), Add button
-- (hudpins.lua), Add bar (hudbar.lua, free mode without Bar layout). A slot's adds Choose spell first. Buttons exist in the
-- mobile Edit Mode only (editmode.lua records them).
function arc.BuildPanel(frame, contentTop, slotPanel)
  local U = UnrealUI
  local widgets, pad = {}, U.MoverPanelPad()
  local button = type(U.CreateMoverPanelButton) == "function" and U.CreateMoverPanelButton
  -- Choose spell and Add button share the first line (editmode.lua `beside`).
  if slotPanel and button then
    table.insert(widgets, button(frame, {
      text = M.L("HUD_CHOOSE_SPELL"),
      onClick = arc.ChooseSpell,
    }))
  end
  local add
  if button then
    add = button(frame, {
      text = M.L("HUD_ADD_BUTTON"),
      beside = true,
      onClick = function() if M.hudPins then M.hudPins.Add() end end,
    })
    table.insert(widgets, add)
  end
  -- Free mode without Bar layout: a bar among the free buttons (hudbar.lua
  -- B.AddBar; user request 2026-12-11). Beside Add button on the fan's panel,
  -- under Choose spell / Add button on a slot's.
  local addBar
  if button and M.hudBar then
    addBar = button(frame, {
      text = M.L("HUD_ADD_BAR"),
      beside = true,
      onClick = function() M.hudBar.AddBar() end,
    })
    table.insert(widgets, addBar)
  end
  -- A filled slot's panel: Clear slot on a line of its own.
  local clear = slotPanel and M.hudExtra and M.hudExtra.ClearButton(frame, arc.PanelAction)
  if clear then table.insert(widgets, clear) end
  local prefix = slotPanel and "UnrealUIMobileSpell" or "UnrealUIMobileSpells"
  local check = U.CreateCheckbox(frame, {
    name = prefix .. "FreeMode",
    text = M.L("HUD_FREE_MODE"),
    hint = M.L("HUD_FREE_MODE_HINT"), card = true,
    value = arc.Free(),
    onChange = function(value)
      arc.SetFree(value)
      arc.Reselect()
    end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, contentTop)
  table.insert(widgets, check)
  -- Same order as the bars' panels (hudbar.lua).
  local bar = U.CreateCheckbox(frame, {
    name = prefix .. "BarLayout",
    text = M.L("HUD_BAR_LAYOUT"),
    hint = M.L("HUD_BAR_LAYOUT_HINT"), card = true,
    value = arc.Bar(),
    onChange = function(value) arc.SetBar(value) end,
  })
  bar.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, contentTop - 24)
  table.insert(widgets, bar)
  local pages = U.CreateCheckbox(frame, {
    name = prefix .. "Pages",
    text = M.L("HUD_PAGE_BUTTONS"),
    hint = M.L("HUD_PAGE_BUTTONS_HINT"), card = true,
    value = not arc.PagesOff(),
    onChange = function(value) arc.SetPages(value) end,
  })
  pages.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, contentTop - 48)
  table.insert(widgets, pages)
  local collapse = U.CreateCheckbox(frame, {
    name = prefix .. "Collapse",
    text = M.L("HUD_COLLAPSE"),
    hint = M.L("HUD_COLLAPSE_HINT"), card = true,
    value = arc.Collapsible(),
    onChange = function(value) arc.SetCollapsible(value) end,
  })
  collapse.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, contentTop - 72)
  table.insert(widgets, collapse)
  local timer = U.CreateCheckbox(frame, {
    name = prefix .. "CooldownText",
    text = M.L("HUD_COOLDOWN_TEXT"),
    hint = M.L("HUD_COOLDOWN_TEXT_HINT"), card = true,
    value = M.hudCooldown.TextEnabled(),
    onChange = function(value) M.hudCooldown.SetTextEnabled(value) end,
  })
  timer.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, contentTop - 96)
  table.insert(widgets, timer)
  -- Last: the editor adds Size / Scale and Reset position under it.
  local heading = U.CreateSettingsLabel(frame, {})
  if heading then
    heading:SetText(M.L(slotPanel and "HUD_BUTTON_SETTINGS" or "HUD_FAN_SETTINGS"))
    table.insert(widgets, heading)
  end
  return widgets, function(id)
    -- With every extra button added it says so, greyed out.
    local pins = M.hudPins
    if add and pins then
      local full = pins.Full()
      add.text = full and string.format(M.L("HUD_ADD_BUTTON_MAX"), pins.max, pins.max)
        or M.L("HUD_ADD_BUTTON")
      add.SetEnabled(not full)
    end
    local bars = M.hudBar
    if addBar and bars then
      local full = bars.AllAdded()
      local most = bars.Most()
      addBar.text = full and string.format(M.L("HUD_ADD_BUTTON_MAX"), most, most)
        or M.L("HUD_ADD_BAR")
      addBar.SetEnabled(not full)
      if addBar.SetShown then addBar.SetShown(arc.Free() and not arc.Bar()) end
    end
    check.SetValue(arc.Free())
    pages.SetValue(not arc.PagesOff())
    pages.SetEnabled(arc.Free())
    bar.SetValue(arc.Bar())
    bar.SetEnabled(arc.Free())
    collapse.SetValue(arc.Collapsible())
    timer.SetValue(M.hudCooldown.TextEnabled())
    -- The slot the panel is open for.
    if slotPanel and type(id) == "string" then
      arc.panelSlot = tonumber(string.sub(id, string.len(arc.slotId) + 1))
    end
    if clear then clear.Update() end
  end
end

-- The action slot of the slot the panel is open for, on the page shown.
function arc.PanelAction()
  local slot, extra = arc.panelSlot, M.hudExtra
  if not slot or not extra then return nil end
  return extra.PageSlot(arc.Page(), slot)
end

-- Free mode swaps the anchors, which would close the panel it was toggled in
-- (user request 2026-12-07): the other mode's anchor is selected instead, the
-- last slot edited or the big one, or the fan's.
function arc.Reselect()
  local U = UnrealUI
  if type(U.SelectMover) ~= "function" then return end
  U.SelectMover(arc.Free() and arc.slotId .. (arc.panelSlot or 1) or "mobilespells")
end

-- Edit Mode's anchors and toolbar would sit over the book and take its taps:
-- Edit Mode closes, and the book's Assign or close opens it again with the
-- mover selected (spellbook.lua SB:Pick).
function arc.Pick(spec)
  local book, U = M.spellbook, UnrealUI
  if not book or type(book.Pick) ~= "function" then return end
  if U.IsUnlocked and U.IsUnlocked() then U.LockUI() end
  book:Pick(spec)
end

function arc.ChooseSpell()
  local slot = arc.panelSlot
  if slot then arc.Pick({ slot = slot, mover = arc.slotId .. slot }) end
end

function arc.RegisterPanel(id)
  local U = UnrealUI
  if type(U.RegisterMoverPanel) ~= "function" then return end
  local slotPanel = id ~= "mobilespells"
  local key = slotPanel and "slotPanel" or "panel"
  arc[key] = arc[key] or {
    name = slotPanel and "UnrealUIMobileSpellMoverSettings" or "UnrealUIMobileSpellsMoverSettings",
    width = 220 + U.MoverPanelPad() * 2,
    height = 70,
    build = function(frame, contentTop) return arc.BuildPanel(frame, contentTop, slotPanel) end,
    title = function() return M.L("HUD_SPELLS") end,
  }
  U.RegisterMoverPanel(id, arc[key])
end

-- For hudpins.lua: `button` `size` UIParent units wide (a fan size times
-- Edit Mode's scale), centred on `anchor`, through the same conversion as
-- the fan's buttons so both are drawn alike.
-- x, y: from the anchor's centre (hudbar.lua), UIParent units.
function arc.PlaceOn(button, size, anchor, x, y)
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if button and anchor and uiEff then
    Place(button, size, x or 0, y or 0, uiEff, false, anchor, true)
  end
end

-- As PlaceOn, never collapsed (hudcollapse.lua's own button).
function arc.PlaceFixed(button, size, anchor)
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if button and anchor and uiEff then
    Place(button, size, 0, 0, uiEff, false, anchor)
  end
end

-- The anchor takes the button's layer, so Edit Mode's handle covers it.
function arc.Layer(anchor, button)
  local _, strata = Call(button, "GetFrameStrata")
  local _, own = Call(anchor, "GetFrameStrata")
  if strata and own ~= strata then Call(anchor, "SetFrameStrata", strata) end
  local _, level = Call(button, "GetFrameLevel")
  local _, ownLevel = Call(anchor, "GetFrameLevel")
  if tonumber(level) and ownLevel ~= level then Call(anchor, "SetFrameLevel", level) end
end

-- Round HUD buttons draw whole over the spell bars: at a bar button's frame
-- level the draw layers mix, and only the ring (ARTWORK) showed through its
-- square art (user screenshot 2026-12-10). Only ever raises, so a button
-- already higher (the Quick Menu's, a window's strata) is left alone.
arc.lift = 4   -- levels over ActionButton1; the extra buttons sit one or two up
arc.strataRank = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
  FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

function arc.Lift(frame)
  if not frame or Locked() then return end
  local big = Global("ActionButton1")
  local _, level = Call(big, "GetFrameLevel")
  local _, strata = Call(big, "GetFrameStrata")
  level = tonumber(level)
  if not level or not strata then return end
  local _, own = Call(frame, "GetFrameStrata")
  local rank, ownRank = arc.strataRank[strata], arc.strataRank[own]
  if rank and ownRank and ownRank > rank then return end
  if own ~= strata then Call(frame, "SetFrameStrata", strata) end
  local _, ownLevel = Call(frame, "GetFrameLevel")
  ownLevel = tonumber(ownLevel)
  if not ownLevel or ownLevel < level + arc.lift then
    Call(frame, "SetFrameLevel", level + arc.lift)
  end
end

-- The normal and the stance button of a slot share its anchor, one frame level
-- apart: the stance one, placed last, sets the anchor's. Both set it in turn,
-- so every pass changed the level of every anchor twice, for nothing.
local function LayersSlot(button, i)
  local top = Global("BonusActionButton" .. i) or Global("ActionButton" .. i)
  return not top or button == top
end

local centre = { 0, 0 }

local function PlaceInGroup(button, i, uiEff)
  local off = i == 1 and centre or arc.offsets[i]
  if not button or not off then return end
  if M.hudBar and arc.Bar() then
    M.hudBar.Place(button, 1, i)
    return
  end
  local slot = arc.slots[i]
  if slot and arc.Free() then
    if LayersSlot(button, i) then arc.Layer(slot, button) end
    Place(button, arc.Size(i) * (arc.slotFactor[i] or 1), 0, 0, uiEff, false, slot, true)
    return
  end
  local anchor = arc.group
  if anchor then
    local f = arc.groupFactor
    Place(button, arc.Size(i) * f, off[1] * f, off[2] * f, uiEff, false, anchor, true)
  else
    Place(button, arc.Size(i), arc.bigX + off[1], arc.bigY + off[2], uiEff, false, nil, true)
  end
end

-- Our own frame (not protected): a sibling of ActionButton1 with its scale,
-- so it is drawn in the buttons' units; kept just under the lowest HUD
-- button and shown only while ActionButton1 is.
function arc.Art(big)
  local art = arc.art
  if not art then
    local _, parent = Call(big, "GetParent")
    art = CreateFrame("Frame", "UnrealUIMobileHudArc", parent or UIParent)
    Call(art, "EnableMouse", false)
    local tex = art:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(arc.artPath)
    tex:SetAllPoints(art)
    tex:SetAlpha(arc.artAlpha)
    arc.art, arc.tex = art, tex
  end

  -- bigSize arc units = ActionButton1's own width; same scale, same units.
  local width = Num(big, "GetWidth")
  local scale = Num(big, "GetScale")
  if width and scale then
    if not Near(Num(art, "GetScale"), scale, 0.001) then Call(art, "SetScale", scale) end
    local u = width / arc.bigSize
    if not Near(Num(art, "GetWidth"), arc.artW * u) then
      art:SetWidth(arc.artW * u)
      art:SetHeight(arc.artH * u)
      art:ClearAllPoints()
      art:SetPoint("CENTER", big, "CENTER", arc.artX * u, arc.artY * u)
    end
  end

  local _, strata = Call(big, "GetFrameStrata")
  local low
  local i
  for i = 1, 8 do
    local _, lv = Call(Global("ActionButton" .. i), "GetFrameLevel")
    lv = tonumber(lv)
    if lv and (not low or lv < low) then low = lv end
  end
  if strata then
    local level = 0
    if low and low > 1 then
      level = low - 1
    else
      strata = STRATA_BELOW[strata] or strata
    end
    local _, curStrata = Call(art, "GetFrameStrata")
    if curStrata ~= strata then Call(art, "SetFrameStrata", strata) end
    local _, curLevel = Call(art, "GetFrameLevel")
    if curLevel ~= level then Call(art, "SetFrameLevel", level) end
  end

  -- The crescent is the fan's: free mode and collapse leave it out.
  local _, visible = Call(big, "IsVisible")
  if visible and not arc.Replaced() and not arc.Free() and not arc.Collapsed() then
    if not art:IsShown() then art:Show() end
  elseif art:IsShown() then
    art:Hide()
  end
end

-- Page held through the bar page buttons (2-4), else 1.
function arc.Page()
  if type(GetActionBarPage) == "function" then
    local ok, page = pcall(GetActionBarPage)
    if ok and tonumber(page) then return tonumber(page) end
  end
  return tonumber(CURRENT_ACTIONBAR_PAGE) or 1
end

-- The client hides target and jump while page 2-4 is held (user screenshot
-- 2026-12-01; whether by Hide or alpha is not known, both are undone). They
-- stay while the HUD shows (user request 2026-12-01). Page 1 is left to the
-- client.
function arc.KeepNative(name)
  if arc.Page() <= 1 or Locked() then return end
  -- The full screen chat (chat.lua) keeps them invisible.
  if M.chat and M.chat.full then return end
  local _, visible = Call(Global("ActionButton1"), "IsVisible")
  if not visible then return end
  local button = Global(name)
  local _, shown = Call(button, "IsShown")
  if not shown then
    -- Shown again where it was placed: its OnShow asks for no layout pass,
    -- else a client hiding it each frame of a held page cost a pass a frame.
    arc.reshowing = true
    Call(button, "Show")
    arc.reshowing = false
  end
  local _, alpha = Call(button, "GetAlpha")
  if tonumber(alpha) and tonumber(alpha) < 0.01 then Call(button, "SetAlpha", 1) end
end

-- OnHide re-shows at once, not on the next half-second tick.
function arc.HookNative(name)
  arc.nativeHooked = arc.nativeHooked or {}
  if arc.nativeHooked[name] then return end
  local button = Global(name)
  if not button or type(button.HookScript) ~= "function" then return end
  arc.nativeHooked[name] = true
  Call(button, "HookScript", "OnHide", function() arc.KeepNative(name) end)
end

-- In a stance the client shows BonusActionButton1-8 and keeps ActionButton1-8
-- at alpha 0 (warrior, emulator diag 2026-12-03). Both sets go on the same
-- arc, so each bonus button is kept just above its ActionButton: an
-- invisible ActionButton on top would take the tap. A hidden bonus button
-- takes no tap, so outside a stance the ActionButtons get it.
arc.prefixes = { "ActionButton", "BonusActionButton" }

function arc.LiftBonus()
  local i
  for i = 1, arc.last do
    local under = Global("ActionButton" .. i)
    local over = Global("BonusActionButton" .. i)
    if under and over then
      local _, strata = Call(under, "GetFrameStrata")
      local _, own = Call(over, "GetFrameStrata")
      if strata and own ~= strata then Call(over, "SetFrameStrata", strata) end
      local _, low = Call(under, "GetFrameLevel")
      local _, level = Call(over, "GetFrameLevel")
      low, level = tonumber(low), tonumber(level)
      if low and (not level or level <= low) then
        Call(over, "SetFrameLevel", low + 1)
      end
    end
  end
end

-- Registered once the profile is loaded.
function arc.Register(name, anchor, x, y)
  local spec = arc.anchorSpec[name]
  local U = UnrealUI
  if spec.registered or not U or not U.db or type(U.RegisterMover) ~= "function" then
    return
  end
  spec.registered = true
  local mv = M.quickActions and M.quickActions.mover
  if mv and mv.Take then
    local oldX, oldY = mv.Take(arc.oldKey .. name)
    if oldX then U.SavePosition(spec.id, "CENTER", "BOTTOMLEFT", oldX, oldY) end
  end
  U.RegisterMover(spec.id, anchor, {
    label = M.L(spec.label),
    default = { point = "CENTER", relativePoint = "BOTTOMRIGHT", x = x, y = y },
    visible = function() return not arc.Replaced() end,
    -- Above the client's HUD, under the editor's panels (FULLSCREEN_DIALOG).
    inputStrata = "HIGH",
    scalable = true,
    onScale = function(factor) arc.Rescale(name, factor) end,
    resettable = true,
    alignGroup = "mobilehud",
  })
end

-- The mover scales the anchor; the button is not its child, so it follows here.
function arc.Rescale(name, factor)
  arc.factor[name] = factor
  local button, uiEff = Global(name), Num(UIParent, "GetEffectiveScale")
  if not button or not uiEff or Locked() then return end
  local was = arc.busy
  arc.busy = true
  pcall(arc.PlaceNative, name, button, uiEff)
  arc.busy = was
end

function arc.NativeSize(name, button, uiEff)
  local size = arc.nativeSize[name] or arc.baseSize[name]
  if not size then
    local width, eff = Num(button, "GetWidth"), Num(button, "GetEffectiveScale")
    if not width or not eff then return nil end
    size = width * eff / uiEff
    arc.baseSize[name] = size
  end
  return size * (arc.factor[name] or 1)
end

-- The anchor takes the button's size and layer, so Edit Mode's handle covers it.
function arc.Anchor(name, button, uiEff)
  local off = arc.native[name]
  local x, y = arc.bigX + off[1], arc.bigY + off[2]
  local anchor = arc.anchors[name]
  if not anchor then
    anchor = CreateFrame("Frame", arc.anchorSpec[name].frame, UIParent)
    anchor:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", x, y)
    arc.anchors[name] = anchor
  end
  local width, eff = Num(button, "GetWidth"), Num(button, "GetEffectiveScale")
  local anchorEff = Num(anchor, "GetEffectiveScale")
  if width and eff and anchorEff then
    -- In the anchor's own units: Edit Mode's scale is on it too.
    local size = width * eff / anchorEff
    if not Near(Num(anchor, "GetWidth"), size) then
      anchor:SetWidth(size)
      anchor:SetHeight(size)
    end
  end
  arc.Lift(button)
  arc.Layer(anchor, button)
  arc.Register(name, anchor, x, y)
  return anchor
end

-- GetPoint may hand the relative frame back by name.
function arc.Bound(button, anchorName)
  local _, count = Call(button, "GetNumPoints")
  if count ~= 1 then return false end
  local _, _, rel = Call(button, "GetPoint", 1)
  if type(rel) ~= "string" then
    local _, name = Call(rel, "GetName")
    rel = name
  end
  return rel == anchorName
end

-- Both are children of MainMenuBar, so with Jump's scale the offsets are in
-- the same units. In combat too: the client places it when the swim starts.
function arc.PlaceDive()
  local dive, jump = Global(arc.dive), Global("JumpButton")
  if not dive or not jump then return end
  local width, scale = Num(jump, "GetWidth"), Num(jump, "GetScale")
  if not width or not scale then return end
  if not Near(Num(dive, "GetScale"), scale, 0.001) then
    Call(dive, "SetScale", scale)
  end
  local x, y = width * arc.diveX, width * arc.diveY
  local _, count = Call(dive, "GetNumPoints")
  if count == 1 then
    local _, point, rel, _, px, py = Call(dive, "GetPoint", 1)
    if type(rel) ~= "string" then
      local _, name = Call(rel, "GetName")
      rel = name
    end
    if point == "CENTER" and rel == "JumpButton" and Near(px, x) and Near(py, y) then
      return
    end
  end
  Call(dive, "ClearAllPoints")
  Call(dive, "SetPoint", "CENTER", jump, "CENTER", x, y)
end

local function OnDiveMoved()
  if arc.busy then return end
  arc.busy = true
  pcall(arc.PlaceDive)
  arc.busy = false
end

function arc.HookDive()
  if arc.diveHooked or type(hooksecurefunc) ~= "function" then return end
  local dive = Global(arc.dive)
  if not dive then return end
  arc.diveHooked = true
  pcall(hooksecurefunc, dive, "SetPoint", OnDiveMoved)
  pcall(hooksecurefunc, dive, "SetScale", OnDiveMoved)
  -- Shown: one pass, which also restyles it (roundbuttons.lua).
  pcall(hooksecurefunc, dive, "Show", arc.Request)
end

-- With the gamepad bar the button is sent away with the arc, else it follows
-- its anchor.
function arc.PlaceNative(name, button, uiEff)
  local off = arc.native[name]
  local replaced = arc.Replaced()
  Place(button, arc.NativeSize(name, button, uiEff), arc.bigX + off[1],
    arc.bigY + off[2], uiEff, not replaced)
  local anchor = arc.Anchor(name, button, uiEff)
  if name == "JumpButton" then arc.PlaceDive() end
  if replaced or arc.Bound(button, arc.anchorSpec[name].frame) then return end
  Call(button, "ClearAllPoints")
  Call(button, "SetPoint", "CENTER", anchor, "CENTER", 0, 0)
end

local function ApplyAll()
  local big = Global("ActionButton1")
  if not big then return end
  local name
  for name in pairs(arc.native) do
    arc.HookNative(name)
    arc.KeepNative(name)
  end
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if not uiEff then return end
  arc.Group()
  -- Page 1's slots 9-10 (hudextra.lua) take the held pages' places. Our own
  -- frames, so placed in combat too: one first shown in combat had no anchor
  -- and was not drawn until combat ended.
  local i, button
  if M.hudExtra then
    for i, button in pairs(M.hudExtra.buttons) do
      PlaceInGroup(button, i, uiEff)
    end
  end
  if Locked() and not arc.MovesInCombat() then
    arc.PlaceDive()
    arc.Art(big)
    return
  end
  local p
  for p = 1, table.getn(arc.prefixes) do
    for i = 1, arc.last do
      PlaceInGroup(Global(arc.prefixes[p] .. i), i, uiEff)
    end
  end
  -- After the buttons: the art takes the big one's new scale.
  arc.Art(big)
  arc.LiftBonus()
  for name in pairs(arc.native) do
    local button = Global(name)
    if button then arc.PlaceNative(name, button, uiEff) end
  end
end

-- `busy` stops our own SetPoint / SetScale from re-entering through the
-- button hooks below.
function arc.Apply()
  if arc.busy then return end
  arc.busy = true
  pcall(ApplyAll)
  arc.busy = false
end

-- The buttons used to show at the client's spot first and jump to the arc up
-- to a tick later on login / reload (user report 2026-12-01). Now they are
-- placed at load, re-placed right after any client SetPoint / SetScale or
-- OnShow (widget-instance hooksecurefunc and HookScript, both verified on
-- this client, wotlkports.v1 2026-11-26), and checked every frame for
-- arc.settle seconds after load, entering the world or a scale change, in
-- case the client moves them without going through Lua.
arc.settle = 3
arc.settleUntil = 0

function arc.Settle()
  arc.settleUntil = GetTime() + arc.settle
end

-- A client move re-places only the button it moved, at once and as the full
-- pass would (fan slot `i`, or target / jump when `i` is nil); the rest of the
-- pass (art, layers) follows on the next frame. Each client SetPoint /
-- SetScale used to run the whole layout, so a client re-laying the fan when a
-- spell page is held ran dozens of full passes in one frame (user report
-- 2026-12-08). In combat the full pass moves no client button either.
local function OnMoved(name, i)
  if arc.busy then return end
  arc.Request()
  if Locked() and not arc.MovesInCombat() then return end
  local button, uiEff = Global(name), Num(UIParent, "GetEffectiveScale")
  if not button or not uiEff or not Global("ActionButton1") then return end
  arc.busy = true
  pcall(arc.Group)
  if i then
    pcall(PlaceInGroup, button, i, uiEff)
  else
    pcall(arc.PlaceNative, name, button, uiEff)
  end
  arc.busy = false
end

-- A client update or a button showing asks for one pass on the next frame
-- instead of running the whole layout at once: ActionButton_Update runs per
-- button and every button's OnShow fires when the HUD comes back (an NPC
-- window closing), so each request was a full pass, dozens in one frame,
-- and OnShow also re-placed the HUD every frame for arc.settle seconds (MuMu
-- frame trace, 2026-12-08). A button that is shown again sits where it was
-- placed; a real client move still goes through OnMoved at once, and the
-- arc.period recheck stays the fallback.
arc.pending = false
function arc.Request()
  arc.pending = true
end

local function OnShown()
  if not arc.reshowing then arc.Request() end
end

-- `i`: the button's fan slot (1-10), nil for target and jump.
function arc.HookButton(name, i)
  arc.buttonHooked = arc.buttonHooked or {}
  if arc.buttonHooked[name] then return end
  local button = Global(name)
  if not button then return end
  arc.buttonHooked[name] = true
  if type(hooksecurefunc) == "function" then
    local moved = function() OnMoved(name, i) end
    pcall(hooksecurefunc, button, "SetPoint", moved)
    pcall(hooksecurefunc, button, "SetScale", moved)
  end
  Call(button, "HookScript", "OnShow", OnShown)
end

-- One fan slot's button placed alone (hudextra.lua's slot 9-10 buttons, our
-- own frames: placed in combat too, as in the full pass).
function arc.PlaceSlot(button, i)
  if arc.busy then return end
  local uiEff = Num(UIParent, "GetEffectiveScale")
  if not button or not uiEff then return end
  arc.busy = true
  pcall(arc.Group)
  pcall(PlaceInGroup, button, i, uiEff)
  arc.busy = false
end

-- Native updates can re-run the client's layout: re-check right after.
function arc.Hook()
  if not arc.hooked and type(hooksecurefunc) == "function" then
    arc.hooked = pcall(hooksecurefunc, "ActionButton_Update", arc.Request)
  end
  local i, p
  for p = 1, table.getn(arc.prefixes) do
    for i = 1, arc.last do
      arc.HookButton(arc.prefixes[p] .. i, i)
    end
  end
  local name
  for name in pairs(arc.native) do
    arc.HookButton(name, nil)
  end
  arc.HookDive()
end

-- In Edit Mode a tap on target, jump or a spell selects its anchor: the
-- buttons took the tap and ran their action (user report 2026-12-07).
arc.editing = false
function arc.EditMouse()
  local U = UnrealUI
  local editing = U and U.IsUnlocked and U.IsUnlocked() and true or false
  if editing == arc.editing or Locked() then return end
  arc.editing = editing
  -- Collapsed spell buttons come back in Edit Mode (arc.Collapsed).
  if arc.Collapsible() then arc.Request() end
  local name
  for name in pairs(arc.native) do
    Call(Global(name), "EnableMouse", not editing)
  end
  Call(Global(arc.dive), "EnableMouse", not editing)
  local p, i, button
  for p = 1, table.getn(arc.prefixes) do
    for i = 1, arc.last do
      Call(Global(arc.prefixes[p] .. i), "EnableMouse", not editing)
    end
  end
  if M.hudExtra then
    for i, button in pairs(M.hudExtra.buttons) do
      Call(button, "EnableMouse", not editing)
    end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local elapsed = 0
local lastTick

local function Watch(event)
  pcall(driver.RegisterEvent, driver, event)
end
Watch("PLAYER_REGEN_ENABLED")
Watch("PLAYER_ENTERING_WORLD")
Watch("UI_SCALE_CHANGED")
Watch("DISPLAY_SIZE_CHANGED")
driver:SetScript("OnEvent", function(a1, a2)
  -- (self, event) on 3.3.5-style handlers, the `event` global on 1.12 ones.
  local ev = type(a2) == "string" and a2 or event
  if ev ~= "PLAYER_REGEN_ENABLED" then arc.Settle() end
  arc.Hook()
  arc.Apply()
end)
driver:SetScript("OnUpdate", function()
  arc.EditMouse()
  local now = GetTime()
  if lastTick then elapsed = elapsed + (now - lastTick) end
  lastTick = now
  -- Set in a loading event of a reload, where GetTime() reads 0 (knowledge.json
  -- / api.gettime_zero_at_entering_world): the settling starts now.
  if arc.settleUntil <= arc.settle then arc.Settle() end
  if now >= arc.settleUntil and elapsed < arc.period and not arc.pending then return end
  elapsed = 0
  arc.pending = false
  if not Global("ActionButton1") then return end
  arc.Hook()
  arc.Apply()
  -- Jump / target art (roundbuttons.lua) is re-checked on the same tick.
  if M.roundButtons and M.roundButtons.StyleNativeAll then
    M.roundButtons.StyleNativeAll()
  end
end)

-- First placement at load, before the HUD is ever drawn.
arc.Settle()
if Global("ActionButton1") then
  arc.Hook()
  arc.Apply()
end

-- "/uui spellfx" (core/commands.lua): a preview of the autocast sparkle
-- animation on the spell buttons, to judge how it looks. Nothing is drawn until
-- it runs, nothing is saved, a reload ends it. The sparkles are the client's
-- autocast particle model on a Model of our own over each shown button
-- (knowledge rendering.model_m2_spell_fx_in_ui: it ignores SetAlpha, Hide
-- works, it draws below the 2D art, its sparkles sit on a square about as wide
-- as the frame). The frame is as wide as the button, so they land on the rim
-- of the round icon.
do
  local sparkle = { models = {}, on = false, period = 0.5, elapsed = 0 }
  sparkle.path = "Interface\\Buttons\\UI-AutoCastButton.mdx"
  arc.sparkle = sparkle

  -- Builds a button's model on first use and keeps its width as the button's.
  local function Model(i, button)
    local entry = sparkle.models[i]
    if not entry then
      local ok, model = pcall(CreateFrame, "Model", nil, button)
      if not ok or not model then return nil end
      entry = { model = model }
      sparkle.models[i] = entry
      pcall(model.SetModel, model, sparkle.path)
    end
    local _, width = Call(button, "GetWidth")
    width = tonumber(width)
    if width and width > 0 and width ~= entry.width then
      entry.width = width
      Call(entry.model, "SetWidth", width)
      Call(entry.model, "SetHeight", width)
      Call(entry.model, "ClearAllPoints")
      Call(entry.model, "SetPoint", "CENTER", button, "CENTER", 0, 0)
    end
    return entry.model
  end

  -- On every shown spell button while on, hidden everywhere else; returns how
  -- many buttons have them.
  function sparkle.Refresh()
    local count, i = 0, nil
    for i = 1, arc.last do
      local button = Global("ActionButton" .. i)
      local entry = sparkle.models[i]
      local _, shown = Call(button, "IsShown")
      if sparkle.on and shown then
        local model = Model(i, button)
        if model then
          Call(model, "Show")
          count = count + 1
        end
      elseif entry then
        Call(entry.model, "Hide")
      end
    end
    return count
  end

  local watch = CreateFrame("Frame")
  local last
  local function Tick()
    local now = GetTime()
    if last then sparkle.elapsed = sparkle.elapsed + (now - last) end
    last = now
    if sparkle.elapsed < sparkle.period then return end
    sparkle.elapsed = 0
    sparkle.Refresh()
  end

  -- The same word again ends it. Buttons the client shows later (page 2-4
  -- held, pages 5-6) get the sparkles within half a second.
  function sparkle.Toggle()
    sparkle.on = not sparkle.on
    last, sparkle.elapsed = nil, 0
    if sparkle.on then
      watch:SetScript("OnUpdate", Tick)
      local count = sparkle.Refresh()
      M.Print("spell sparkle preview on (" .. count .. " button(s)); /uui spellfx ends it")
    else
      watch:SetScript("OnUpdate", nil)
      sparkle.Refresh()
      M.Print("spell sparkle preview off")
    end
  end
end
