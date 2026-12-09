-- unrealUI :: mobile/hudbar.lua
--
-- Mobile client: Bar layout, a choice under free mode (user request
-- 2026-12-07). Action bars as on desktop: bars 1-5, each enabled on its own,
-- with desktop's per-bar settings (modules/actionbar.lua: Enabled, Buttons,
-- PerRow, Size, Spacing) on one Edit Mode anchor per bar. Desktop's slot
-- border / slot background come with the "Desktop bar style"
-- choice (square buttons, below).
--
-- Slots. Bar 1 is the HUD's spell slots 1-10 (hudarc.lua: pages and stances
-- follow; the mobile pages hold 10). Bars 2-5 each hold one fixed desktop
-- bar's 12 slots, so a character played on both sees the same spells:
--   2: 61-72  desktop bar 5 (bottom left); its buttons are the extra
--             buttons (hudpins.lua), which use the same slots
--   3: 49-60  desktop bar 4 (bottom right); 49-50 / 51-60 are also mobile
--             pages 5 / 6's buttons 9-10 / 1-10
--   4: 37-48  desktop bar 3; 37-40 / 41-48 are also mobile pages 4 / 5's
--             buttons 7-10 / 1-8
--   5: 25-36  desktop bar 2; also mobile pages 3-4's buttons (21-40)
-- A button past the count, or on a disabled bar, is moved off screen, never
-- hidden, as with the pad bar: the client's ActionButtonDown / Up still
-- reach the HUD's own.
--
-- In Edit Mode a tap on one of a bar's buttons selects it: a soft gold glow
-- (padglow.lua) marks it and the panel's button reads "Choose spell (button
-- N)". A tap on an anchor re-selects it each time (core/mover.lua OnClick; a
-- moving touch fires none), so a new selection (editmode.lua editor.Selected)
-- with the cursor on a button is that tap: a still tap moves the cursor to the
-- finger (knowledge mobile.touch_drag_no_mouse_events).
--
-- Sizes are UIParent units, as the fan's (hudarc.lua bigSize etc.); the
-- anchors are not scaled, so their own units are UIParent's.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local B = {
  count = 5,
  -- Desktop's per-bar keys; mobile ranges (the fan's sizes are 92-164).
  limits = {
    Buttons = { min = 1, step = 1 },          -- max: the bar's own
    PerRow  = { min = 1, max = 12, step = 1 },
    Size    = { min = 50, max = 180, step = 1 },
    Spacing = { min = -3, max = 40, step = 1 },
  },
  sliders = {
    { key = "Buttons", text = "HUD_BAR_BUTTONS" },
    { key = "PerRow",  text = "HUD_BAR_PER_ROW" },
    { key = "Size",    text = "HUD_BAR_SIZE" },
    { key = "Spacing", text = "HUD_BAR_SPACING" },
  },
  -- first: first action slot (bars 2-5). Bottom-right, around target and
  -- jump (hudarc.lua arc.native); each grows up and left until moved.
  bars = {
    { max = 10, x = -170, y = 20,
      defaults = { Enabled = true, Buttons = 10, PerRow = 5, Size = 92, Spacing = 8 } },
    { max = 12, first = 61, x = -170, y = 230 },
    { max = 12, first = 49, x = -170, y = 420 },
    { max = 12, first = 37, x = -700, y = 230 },
    { max = 12, first = 25, x = -700, y = 420 },
  },
  defaults = { Enabled = false, Buttons = 12, PerRow = 6, Size = 80, Spacing = 8 },
  anchors = {}, panels = {}, cells = {},
  buttons = {},             -- [bar][i], bars 3-5
  list = {},                -- every bar 3-5 button, for chat.lua's fade
}
M.hudBar = B

function B.Call(object, method, a, b, c)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2 = pcall(object[method], object, a, b, c)
  if ok then return true, r1, r2 end
  return false
end

function B.Id(n)
  if n == 1 then return "mobilespellbar" end
  return "mobilespellbar" .. n
end

function B.Config()
  local arc = M.hudArc
  return arc and arc.Config and arc.Config() or nil
end

-- Bar layout is on (free mode only).
function B.On()
  local arc = M.hudArc
  return arc and arc.Bar and arc.Bar() or false
end

function B.Default(n, key)
  local own = B.bars[n].defaults
  if own and own[key] ~= nil then return own[key] end
  return B.defaults[key]
end

-- Desktop's key shape: bar3Size.
function B.Key(n, key) return "bar" .. n .. key end

function B.Get(n, key)
  local config = B.Config()
  local value = config and config[B.Key(n, key)]
  if key == "Enabled" then
    if value == nil then return B.Default(n, key) end
    return value and true or false
  end
  local limit = B.limits[key]
  local max = key == "Buttons" and B.bars[n].max or limit.max
  value = math.floor((tonumber(value) or B.Default(n, key)) + 0.5)
  if value < limit.min then value = limit.min end
  if value > max then value = max end
  return value
end

function B.Enabled(n)
  return B.On() and B.Get(n, "Enabled")
end

-- count, per row, rows, size, spacing, width, height.
function B.Grid(n)
  local count, size, gap = B.Get(n, "Buttons"), B.Get(n, "Size"), B.Get(n, "Spacing")
  local per = math.min(B.Get(n, "PerRow"), count)
  local rows = math.ceil(count / per)
  return count, per, rows, size, gap, per * size + (per - 1) * gap,
    rows * size + (rows - 1) * gap
end

-- Centre of button `pos` of bar `n` from the anchor's centre, and its size;
-- nil past the count.
function B.Cell(n, pos)
  local count, per, _, size, gap, w, h = B.Grid(n)
  if pos < 1 or pos > count then return nil end
  local col = math.mod(pos - 1, per)
  local row = math.floor((pos - 1) / per)
  return -w / 2 + size / 2 + col * (size + gap),
    h / 2 - size / 2 - row * (size + gap), size
end

-- Created and registered once the profile is loaded (hudarc.lua arc.Group).
function B.Register()
  if B.registered then return true end
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  B.registered = true
  local n
  for n = 1, B.count do
    local index, bar = n, B.bars[n]
    local default = { point = "BOTTOMRIGHT", relativePoint = "BOTTOMRIGHT",
      x = bar.x, y = bar.y }
    local anchor = CreateFrame("Frame", "UnrealUIMobileSpellBar" .. n .. "Anchor", UIParent)
    B.anchors[n] = anchor
    B.cells[n] = 1
    B.Layout(n)
    anchor:SetPoint(default.point, UIParent, default.relativePoint, default.x, default.y)
    U.RegisterMover(B.Id(n), anchor, {
      label = string.format(M.L("HUD_BAR_N"), n),
      default = default,
      visible = function()
        local arc = M.hudArc
        return B.Enabled(index) and not (arc and arc.Replaced and arc.Replaced())
      end,
      inputStrata = "HIGH",
      resettable = true,
      alignGroup = "mobilehud",
    })
    if type(U.RegisterMoverPanel) == "function" then
      B.panels[n] = {
        name = "UnrealUIMobileSpellBar" .. n .. "MoverSettings",
        width = 220 + U.MoverPanelPad() * 2,
        height = 70,
        build = function(frame, contentTop) return B.BuildPanel(index, frame, contentTop) end,
        title = function() return string.format(M.L("HUD_BAR_N"), index) end,
      }
      U.RegisterMoverPanel(B.Id(n), B.panels[n])
    end
  end
  return true
end

-- The anchor takes the grid's size; Edit Mode's handle covers it.
function B.Layout(n)
  local anchor = B.anchors[n]
  if not anchor then return end
  local _, _, _, _, _, w, h = B.Grid(n)
  local _, ow = B.Call(anchor, "GetWidth")
  local _, oh = B.Call(anchor, "GetHeight")
  if math.abs((tonumber(ow) or 0) - w) > 0.5 or math.abs((tonumber(oh) or 0) - h) > 0.5 then
    anchor:SetWidth(w)
    anchor:SetHeight(h)
  end
end

-- `button` as button `pos` of bar `n`, through hudarc.lua's own placement so
-- it is drawn as a fan button. The bar's first button lends the anchor its
-- layer (on bar 1, ActionButton1 only: the stance buttons sit one above).
function B.Place(button, n, pos)
  local arc = M.hudArc
  if not arc or not button or not B.Register() then return end
  local anchor = B.anchors[n]
  B.Layout(n)
  local x, y, size
  if B.Enabled(n) then x, y, size = B.Cell(n, pos) end
  if not x then x, y, size = arc.away, 0, B.Get(n, "Size") end
  arc.PlaceOn(button, size, anchor, x, y)
  local first = n > 1 and pos == 1
  if n == 1 then
    first = button == (getglobal and getglobal("ActionButton1") or (_G and _G.ActionButton1))
  end
  if first then arc.Layer(anchor, button) end
end

-- Extra button k (hudpins.lua) is button k of bar 2.
function B.HoldsExtra(k)
  return B.Enabled(2) and k <= B.Get(2, "Buttons")
end

-- Action slot of button `pos` of bar `n` (2-5).
function B.Slot(n, pos)
  return B.bars[n].first + pos - 1
end

-- Modern WoW style (user request 2026-12-07) -----------------------------------
-- Bar layout's own choice, off: square buttons with desktop's Modern WoW
-- button art (roundbuttons.lua round.DrawSquare). Desktop's per-bar slot
-- options come with it, same keys and defaults (modules/actionbar.lua): slot
-- border (bar<N>HideBackground), slot background (bar<N>SlotBackground, bar
-- 1 only by default). Never bar 1's housing or gryphons: they cover the HUD
-- around the bar (user requests 2026-12-07).

function B.Styled()
  local config = B.Config()
  return B.On() and config and config.barModern == true or false
end

function B.SetStyled(value)
  local config = B.Config()
  if not config then return end
  config.barModern = value and true or false
  B.Changed()
end

function B.Flag(n, key)
  local config = B.Config()
  local value = config and config[B.Key(n, key)]
  if value ~= nil then return value and true or false end
  if key == "SlotBackground" then return n == 1 end
  return false                -- HideBackground
end

function B.SetFlag(n, key, value)
  local config = B.Config()
  if not config then return end
  config[B.Key(n, key)] = value and true or false
  B.Changed()
end

-- Which bar a HUD button belongs to, by name; nil for none.
function B.BarOfName(name)
  if type(name) ~= "string" then return nil end
  if string.find(name, "^ActionButton%d+$") or string.find(name, "^BonusActionButton%d+$")
    or string.find(name, "^UnrealUIMobileActionButton%d+$") then
    return 1
  end
  local _, _, k = string.find(name, "^UnrealUIMobileExtraButton(%d+)$")
  if k then
    if B.HoldsExtra(tonumber(k)) then return 2 end
    return nil
  end
  local _, _, n = string.find(name, "^UnrealUIMobileBar(%d)Button%d+$")
  return n and tonumber(n) or nil
end

-- round.DrawSquare's spec for the button, or nil to stay round.
function B.ButtonStyle(name)
  if not B.Styled() then return nil end
  local n = B.BarOfName(name)
  if not n or not B.Enabled(n) then return nil end
  B.styles = B.styles or {}
  if not B.styles[n] then
    B.styles[n] = { slotBackground = B.Flag(n, "SlotBackground"),
      border = not B.Flag(n, "HideBackground") }
  end
  return B.styles[n]
end

-- Bars 3-5's own buttons, from hudpins.lua's refresh (same tick, same
-- `force`, shown with the HUD only).
function B.Refresh(force, hud, editing)
  local pins = M.hudPins
  if not pins or not B.Register() then return end
  local n, i
  for n = 3, B.count do
    B.buttons[n] = B.buttons[n] or {}
    local on, count = B.Enabled(n), B.Get(n, "Buttons")
    for i = 1, B.bars[n].max do
      local bar, pos = n, i
      local show = hud and on and i <= count
      local button = B.buttons[n][i]
      if show and not button then
        button = pins.Make("UnrealUIMobileBar" .. n .. "Button" .. i, B.Slot(n, i),
          100 + n * 12 + i)
        if button then
          B.buttons[n][i] = button
          table.insert(B.list, button)
        end
      end
      pins.Draw(button, show, force, editing, function() B.Place(button, bar, pos) end)
    end
  end
end

-- Settings ---------------------------------------------------------------------------

function B.Set(n, key, value)
  local config = B.Config()
  if not config then return end
  if key == "Enabled" then
    value = value and true or false
    -- One bar stays: with none, no anchor is left to turn one back on.
    if not value and B.EnabledCount() <= 1 then return end
    config[B.Key(n, key)] = value
  else
    config[B.Key(n, key)] = tonumber(value)
  end
  -- The panel stays on the bar it is open for. That bar turned off, it goes to
  -- the first bar still on rather than closing (core/mover.lua advanced.Sync
  -- would drop the selection with the anchor).
  local editor = UnrealUI.MobileEditor
  local current = editor and editor.Selected and editor.Selected()
  B.Changed()
  if key == "Enabled" and not value and current == B.Id(n) then B.Focus() end
end

function B.EnabledCount()
  local total, n = 0, nil
  for n = 1, B.count do
    if B.Get(n, "Enabled") then total = total + 1 end
  end
  return total
end

function B.Changed()
  local n
  for n = 1, B.count do B.Layout(n) end
  B.styles = nil
  local arc = M.hudArc
  if arc and arc.Apply then arc.Apply() end
  if M.hudPins and M.hudPins.Refresh then pcall(M.hudPins.Refresh, true) end
  if M.hudExtra and M.hudExtra.Refresh then pcall(M.hudExtra.Refresh, true) end
  if M.roundButtons and M.roundButtons.RefreshAll then pcall(M.roundButtons.RefreshAll) end
end

-- In Edit Mode, selects bar `n`, or the first one enabled.
function B.Focus(n)
  local U = UnrealUI
  if not B.On() or not (U and U.IsUnlocked and U.IsUnlocked()) then return end
  if not n then
    local i
    for i = B.count, 1, -1 do
      if B.Get(i, "Enabled") then n = i end
    end
  end
  if n and type(U.SelectMover) == "function" then pcall(U.SelectMover, B.Id(n)) end
end

-- Mobile Edit Mode only (editmode.lua records it): Choose spell, the
-- free-mode choices, the bar's own settings as on desktop, then which bars
-- are on.
function B.BuildPanel(n, frame, contentTop)
  local U, arc = UnrealUI, M.hudArc
  local widgets, pad = {}, U.MoverPanelPad()
  local y = contentTop
  local function Put(widget, height)
    widget.SetPoint("TOPLEFT", frame, "TOPLEFT", pad, y)
    table.insert(widgets, widget)
    y = y - height
    return widget
  end
  -- A full-width card with a hint line (editmode.lua `card`).
  local function Check(name, text, hint, value, onChange)
    return Put(U.CreateCheckbox(frame, { name = "UnrealUIMobileSpellBar" .. n .. name,
      text = text, hint = hint, card = true, value = value, onChange = onChange }), 24)
  end
  -- Mobile only: the model, whose text names the selected button.
  local choose
  if type(U.CreateMoverPanelButton) == "function" then
    choose = U.CreateMoverPanelButton(frame, {
      text = M.L("HUD_CHOOSE_SPELL"), onClick = function() B.ChooseSpell(n) end })
    table.insert(widgets, choose)
  end
  -- The selected button filled: Clear slot beside Choose spell.
  local clear = M.hudExtra and M.hudExtra.ClearButton(frame, function() return B.CellAction(n) end)
  if clear then table.insert(widgets, clear) end
  -- On every bar's panel (user request 2026-12-07).
  local free = Check("FreeMode", M.L("HUD_FREE_MODE"), M.L("HUD_FREE_MODE_HINT"), arc.Free(),
    function(value) arc.SetFree(value) end)
  local layout = Check("Layout", M.L("HUD_BAR_LAYOUT"), M.L("HUD_BAR_LAYOUT_HINT"), arc.Bar(),
    function(value) arc.SetBar(value) end)
  local styled = Check("Style", M.L("HUD_BAR_STYLE"), M.L("HUD_BAR_STYLE_HINT"), B.Styled(),
    function(value) B.SetStyled(value) end)
  local pages = Check("Pages", M.L("HUD_PAGE_BUTTONS"), M.L("HUD_PAGE_BUTTONS_HINT"),
    not arc.PagesOff(),
    function(value) arc.SetPages(value) end)
  local collapse = Check("Collapse", M.L("HUD_COLLAPSE"), M.L("HUD_COLLAPSE_HINT"),
    arc.Collapsible(), function(value) arc.SetCollapsible(value) end)
  -- The bar's own settings under a heading of their own, as "Action bars".
  local function Heading(text)
    local label = U.CreateSettingsLabel(frame, {})
    if label then
      label:SetText(text)
      table.insert(widgets, label)
    end
  end
  Heading(M.L("HUD_BAR_SETTINGS"))
  local sliders, i = {}, nil
  for i = 1, table.getn(B.sliders) do
    local key = B.sliders[i].key
    local limit = B.limits[key]
    sliders[key] = Put(U.CreateSlider(frame, {
      name = "UnrealUIMobileSpellBar" .. n .. key,
      text = M.L(B.sliders[i].text),
      min = limit.min, max = limit.max or B.bars[n].max, step = limit.step,
      value = B.Get(n, key),
      onInput = function(value) B.Set(n, key, value) end,
      onChange = function(value) B.Set(n, key, value) end,
    }), 56)
  end
  -- Desktop's slot options (Modern WoW style only), desktop's own wording.
  local flags = {}
  local function Flag(key, text, inverse)
    flags[key] = { inverse = inverse, widget = Put(U.CreateCheckbox(frame, {
      name = "UnrealUIMobileSpellBar" .. n .. key, text = text, card = true,
      value = (B.Flag(n, key) and true or false) ~= (inverse and true or false),
      onChange = function(value)
        if inverse then value = not value end
        B.SetFlag(n, key, value)
      end }), 24) }
  end
  Flag("HideBackground", U.L("ABC_SLOT_BORDER"), true)
  Flag("SlotBackground", U.L("ABC_SLOT_BACKGROUND"))
  -- Which bars are on: a heading, then two cards a line (editmode.lua `pair`).
  Heading(M.L("HUD_BARS"))
  local enable = {}
  for i = 1, B.count do
    local bar = i
    enable[i] = Put(U.CreateCheckbox(frame, { name = "UnrealUIMobileSpellBar" .. n .. "Enable" .. i,
      text = string.format(M.L("HUD_BAR_N"), i), value = B.Get(i, "Enabled"),
      pair = true,
      onChange = function(value) B.Set(bar, "Enabled", value) end }), 24)
  end
  return widgets, function()
    B.Tapped(n)
    B.cells[n] = math.min(B.cells[n] or 1, B.Get(n, "Buttons"))
    if type(choose) == "table" then
      choose.text = string.format(M.L("HUD_BAR_CHOOSE"), B.cells[n])
    end
    if clear then clear.Update() end
    free.SetValue(arc.Free())
    layout.SetValue(arc.Bar())
    styled.SetValue(B.Styled())
    pages.SetValue(not arc.PagesOff())
    collapse.SetValue(arc.Collapsible())
    for key in pairs(flags) do
      local flag = flags[key]
      flag.widget.SetValue((B.Flag(n, key) and true or false) ~= (flag.inverse and true or false))
      if flag.widget.SetEnabled then flag.widget.SetEnabled(B.Styled()) end
    end
    local j, key
    for j = 1, B.count do enable[j].SetValue(B.Get(j, "Enabled")) end
    for key in pairs(sliders) do sliders[key].SetValue(B.Get(n, key)) end
  end
end

-- Action slot of bar `n`'s selected button, as B.ChooseSpell picks it (bar 1
-- on the page shown).
function B.CellAction(n)
  local arc, pins, extra = M.hudArc, M.hudPins, M.hudExtra
  local pos = math.min(B.cells[n] or 1, B.Get(n, "Buttons"))
  if n == 1 then
    return extra and extra.PageSlot(arc and arc.Page() or 1, pos) or nil
  elseif n == 2 then
    return pins and pins.Slot(pos) or nil
  end
  return B.Slot(n, pos)
end

-- The book for the selected button; back in Edit Mode the bar is selected
-- again, with the cursor still where the book's Assign was tapped.
function B.ChooseSpell(n)
  local arc, pins = M.hudArc, M.hudPins
  local pos = math.min(B.cells[n] or 1, B.Get(n, "Buttons"))
  if not arc or not arc.Pick then return end
  B.hold = true
  if n == 1 then
    arc.Pick({ slot = pos, mover = B.Id(n) })
  elseif n == 2 and pins then
    arc.Pick({ action = pins.Slot(pos), label = string.format(M.L("HUD_BAR_BUTTON"), n, pos),
      mover = B.Id(n) })
  else
    arc.Pick({ action = B.Slot(n, pos), label = string.format(M.L("HUD_BAR_BUTTON"), n, pos),
      mover = B.Id(n) })
  end
end

-- Button of bar `n` under the cursor, nil off the bar.
function B.CellAt(n, x, y)
  local anchor = B.anchors[n]
  local _, eff = B.Call(anchor, "GetEffectiveScale")
  local _, left = B.Call(anchor, "GetLeft")
  local _, top = B.Call(anchor, "GetTop")
  eff, left, top = tonumber(eff), tonumber(left), tonumber(top)
  if not tonumber(x) or not eff or eff <= 0 or not left or not top then return nil end
  local count, per, rows, size, gap, w, h = B.Grid(n)
  local dx, dy = x / eff - left, top - y / eff
  if dx < 0 or dy < 0 or dx > w or dy > h then return nil end
  local col = math.min(math.floor(dx / (size + gap)), per - 1)
  local row = math.min(math.floor(dy / (size + gap)), rows - 1)
  local pos = row * per + col + 1
  if pos > count then return nil end
  return pos
end

-- From bar `n`'s panel refresh: a new selection of the bar with the cursor
-- on one of its buttons is a tap there. The selection back from the
-- Spellbook (B.hold) is not, the cursor being where Assign was.
function B.Tapped(n)
  local editor = UnrealUI.MobileEditor
  if not editor or not editor.Selected then return end
  local id, shows = editor.Selected()
  if id ~= B.Id(n) or shows == B.shows then return end
  B.shows = shows
  if B.hold then
    B.hold = nil
    return
  end
  local ok, x, y = pcall(GetCursorPosition)
  local pos = ok and B.CellAt(n, x, y)
  if pos then B.cells[n] = pos end
end

-- The glow's target: an empty frame on the selected button's square.
function B.Mark(n)
  local mark = B.mark
  if not mark then
    mark = CreateFrame("Frame", nil, UIParent)
    mark:EnableMouse(false)
    B.mark = mark
    local PG = M.padGlow
    B.glow = PG and PG.New(UIParent, "DIALOG")
  end
  local x, y, size = B.Cell(n, B.cells[n] or 1)
  if not x then return nil end
  mark:ClearAllPoints()
  mark:SetWidth(size)
  mark:SetHeight(size)
  mark:SetPoint("CENTER", B.anchors[n], "CENTER", x, y)
  mark:Show()
  return mark
end

-- Every frame: the glow on the selected button while its bar's panel is open.
function B.Watch()
  local U = UnrealUI
  local editor = U and U.MobileEditor
  local id
  if B.registered and B.On() and editor and editor.Selected and
     U.IsUnlocked and U.IsUnlocked() then
    id = editor.Selected()
  end
  local n, shown
  for n = 1, B.count do
    if id == B.Id(n) and B.Enabled(n) then
      local mark = B.Mark(n)
      if mark and B.glow then
        B.glow:Attach(mark, 2)
        shown = true
      end
    end
  end
  if not shown then
    if B.glow then B.glow:Hide() end
    if B.mark then B.mark:Hide() end
  end
end

B.driver = CreateFrame("Frame", nil, UIParent)
B.driver:SetScript("OnUpdate", function()
  local ok, err = pcall(B.Watch)
  if not ok and not B.failed then
    B.failed = true
    if UnrealUI and UnrealUI.Error then UnrealUI.Error("mobile spell bars: " .. tostring(err)) end
  end
end)
