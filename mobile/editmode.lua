-- unrealUI :: mobile/editmode.lua
--
-- Mobile client: edit mode's windows, touch-first (user request 2026-12-04).
-- Only the chrome is mobile code. Anchors, dragging, snapping, scaling and
-- saved positions stay core/mover.lua's; the global options are its
-- U.MoverEditOptions; a frame's options are the module's own mover panel
-- (core/moverpanel.lua), built here from the same specs, so every value,
-- range and callback is the desktop one.
--
--   Toolbar: Grid, Magnet, Settings, Save and exit. Top of the screen, on the
--            first side where it covers no anchor. A finger drags it anywhere
--            (user request 2026-12-08); that place is kept until "Reset".
--   Panel:   one, the selected frame's options (tabs by section), docked on
--            the side away from it, or the global ones, on the side where it
--            covers fewer anchors. << / >> beside the X moves it across until
--            it closes or an anchor is dropped. Hidden while one is dragged.
--
-- A module's panel builder is run once with the U.Create* controls swapped for
-- recorders (E.Record): each control becomes a model this file draws.
--
-- The panel is as tall as its content, never past the screen: more than fits
-- scrolls by finger.
--
-- Smooth scrolling, as the settings window (mobile/settingswindow.lua): rows
-- move by the finger's exact distance and glide on after a flick. Nothing
-- clips on this client, so two bands (E.head, E.foot) above the rows cover a
-- row half out of the list, and no line is taller than a band, so none ever
-- draws past the panel.
-- A sideways finger on a slider moves it. The finger is read from the cursor
-- (knowledge.json / mobile.touch_drag_no_mouse_events). Sizes are design
-- units of a 941-high screen (Client.GetMobileJournalScale).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local QJ = M.questJournal
if not QJ or not QJ.Client then return end

local E = {
  Client = QJ.Client,
  NAME = "UnrealUIMobileEdit",
  WHITE = "Interface\\Buttons\\WHITE8X8",
  ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
  SECTIONS = { "layout", "text", "auras", "hots" },
  cache = {},           -- mover panel spec -> { models, refresh }
  lines = {}, rows = {}, tabs = {}, tools = {},
  mode = nil,           -- "frame", "global" or nil (no panel)
  offset = 0, maxOffset = 0, velocity = 0,
  dock = "RIGHT",
  barSide = "TOPRIGHT",
  -- Seconds; slop in design units.
  GAP = 0.2, SLOP = 12, TAP_GUARD = 0.25, DRAG_HOLD = 1,
  -- Scrolling, the settings window's values (design units per second).
  TOUCH_GAP = 0.12, RELEASE_GAP = 0.08, JUMP = 200, FRICTION = 5,
  FLING_MIN = 450, FLING_MAX = 6000, GLIDE_STOP = 25,
}

E.SPEC = {
  SAFE_SHARE = 0.03, SAFE_X = 18, SAFE_Y = 12,
  TOUCH = 96, CHIP = 88, TITLE = 48,
  BAR_PAD = 12, BAR_GAP = 12, BAR_MIN = 170, BAR_SIZE = 30,
  PANEL_SHARE = 0.38, PANEL_MIN = 580, PANEL_MAX = 780,
  PAD = 26, HEAD = 100, HEAD_SIZE = 36, CLOSE = 72,
  SWAP = 104, SWAP_GAP = 12, SWAP_SIZE = 36,
  TAB = 84, TAB_GAP = 8, TAB_SIZE = 28,
  TEXT = 30, SMALL = 27, HEADING = 32,
  SWITCH_WIDTH = 124, SWITCH_HEIGHT = 62,
  CHIP_MIN = 120, CHIP_GAP = 10,
  -- Checks recorded `pair`: two cards a line, this far apart, text this far in.
  PAIR_GAP = 28, PAIR_INSET = 18,
  -- Checks recorded `card`: a full-width card, its hint under the name.
  CARD_PAD = 18, HINT_GAP = 6,
  STEP = 92, TRACK = 14, THUMB = 36,
  LINE_GAP = 8,
}

E.COLOR = {
  gold = { 0.98, 0.78, 0.36 },
  title = { 0.96, 0.92, 0.84 },
  dim = { 0.68, 0.64, 0.56 },
  off = { 0.45, 0.43, 0.40 },
  dark = { 0.20, 0.12, 0.04 },
  danger = { 1, 0.48, 0.38 },
  track = { 0.05, 0.04, 0.03, 0.95 },
  filled = { 0.80, 0.60, 0.20, 1 },
}

M.AddStrings("enUS", {
  EDIT_GRID = "Grid", EDIT_MAGNET = "Magnet", EDIT_SETTINGS = "Settings",
  EDIT_TAB_LAYOUT = "Layout", EDIT_TAB_TEXT = "Text", EDIT_TAB_HOTS = "HoTs",
  EDIT_RESET_POSITION = "Reset position", EDIT_SIZE = "Size",
})
M.AddStrings("frFR", {
  EDIT_GRID = "Grille", EDIT_MAGNET = "Aimant", EDIT_SETTINGS = "Reglages",
  EDIT_TAB_LAYOUT = "Disposition", EDIT_TAB_TEXT = "Texte",
  EDIT_TAB_HOTS = "Soins",
  EDIT_RESET_POSITION = "Reinitialiser la position", EDIT_SIZE = "Taille",
})
M.AddStrings("ruRU", {
  EDIT_GRID = "Сетка", EDIT_MAGNET = "Магнит", EDIT_SETTINGS = "Настройки",
  EDIT_TAB_LAYOUT = "Макет", EDIT_TAB_TEXT = "Текст", EDIT_TAB_HOTS = "HoT",
  EDIT_RESET_POSITION = "Сбросить позицию", EDIT_SIZE = "Размер",
})
M.AddStrings("zhCN", {
  EDIT_GRID = "网格", EDIT_MAGNET = "磁吸", EDIT_SETTINGS = "设置",
  EDIT_TAB_LAYOUT = "布局", EDIT_TAB_TEXT = "文字", EDIT_TAB_HOTS = "持续治疗",
  EDIT_RESET_POSITION = "重置位置", EDIT_SIZE = "尺寸",
})

-- Helpers -------------------------------------------------------------------------

function E.S(value)
  return value * (E.s or 1)
end

function E.Now()
  return E.Client.Now() or 0
end

function E.Show(object, shown)
  if shown then E.Client.ShowObject(object) else E.Client.HideObject(object) end
end

function E.Place(object, point, relative, relativePoint, x, y)
  if object and relative then
    E.Client.PlaceMapDrawerObject(object, point, relative, relativePoint,
      E.S(x or 0), E.S(y or 0))
  end
end

-- At x, y from the top left of `owner`, width x height.
function E.At(object, owner, x, y, width, height)
  if not object then return end
  E.Place(object, "TOPLEFT", owner, "TOPLEFT", x, -y)
  E.Client.SetObjectSize(object, width and E.S(width) or nil,
    height and E.S(height) or nil)
end

function E.Cover(object, target)
  if not object or not target then return end
  E.Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
  E.Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
end

function E.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function E.Label(owner)
  return E.Client.AddMobileJournalLabel(owner, "GameFontNormal")
end

-- One line, cut with "..." past `limit`; returns the drawn design width.
function E.Fit(label, text, size, limit, color)
  if not label then return 0 end
  E.Client.SizeMobileJournalLabel(label, E.S(size))
  local width = E.Client.FitMobileJournalLabel(label, text or "",
    E.S(math.max(limit, 10)))
  if color then E.Client.SetMapDrawerColor(label, color) end
  return width / (E.s or 1)
end

-- Wrapped at `width`; returns the design height.
function E.Wrap(label, text, size, width, color)
  if not label then return 0 end
  E.Client.SizeMobileJournalLabel(label, E.S(size))
  if color then E.Client.SetMapDrawerColor(label, color) end
  local height = E.Client.WrapMobileJournalLabel(label, text or "",
    E.S(math.max(width, 10)))
  return height / (E.s or 1)
end

function E.Button(name, parent)
  return E.Client.CreateMapDrawerButton(E.NAME .. name, parent, nil,
    function(button) E.OnTap(button) end)
end

function E.Faced(name, parent, family)
  local button = E.Button(name, parent)
  if not button then return nil end
  button.slices = E.Client.BuildMobileJournalSlices(button, "BORDER",
    family or "Button_Dark")
  button.label = E.Label(button)
  if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
  return button
end

function E.Face(button, family, text, size, width, height, color)
  if not button then return end
  E.Client.SetMobileJournalSlicesFamily(button.slices, family)
  E.Client.PlaceMobileJournalSlices(button.slices, button, E.S(height))
  E.Fit(button.label, text, size, width - 24, color)
  E.Place(button.label, "CENTER", button, "CENTER", 0, 2)
  E.Client.ShowObject(button)
end

-- A mouse-enabled panel in the journal's fill and border, above the HUD.
function E.Window(name)
  local parent = getglobal("UIParent")
  local frame = E.Client.CreateMobileJournalPanel(E.NAME .. name, parent)
  if not frame then return nil end
  pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG")
  pcall(frame.EnableMouse, frame, true)
  frame.border = E.Client.BuildMobileJournalFrame(frame, "BORDER", "List_Tile")
  E.Client.HideObject(frame)
  return frame
end

function E.LayWindow(frame)
  E.Client.LayMobileJournalFrame(frame.border, frame,
    E.S(E.Client.MOBILE_JOURNAL.FRAME_UNIT))
end

-- Recording a module's panel --------------------------------------------------------

function E.Noop() end

function E.Control(model)
  model.SetPoint, model.ClearAllPoints = E.Noop, E.Noop
  model.Show, model.Hide = E.Noop, E.Noop
  model.SetValue = function(value) model.value = value end
  model.GetValue = function() return model.value end
  model.SetEnabled = function(enabled) model.enabled = enabled and true or false end
  -- A hidden model takes no line (E.Models); the next paint lays it out.
  model.SetShown = function(shown) model.hidden = not shown end
  return model
end

function E.Record(spec)
  if E.cache[spec] then return E.cache[spec] end
  local models, section = {}, "layout"
  local names = { "CreateCheckbox", "CreateDropdown", "CreateSlider",
                  "CreateSettingsLabel", "MoverPanelSection",
                  "CreateMoverPanelButton" }
  local saved, i = {}, nil
  for i = 1, table.getn(names) do saved[i] = U[names[i]] end

  local function Add(model)
    model.section = section
    table.insert(models, model)
    return model
  end

  U.CreateCheckbox = function(parent, o)
    return E.Control(Add({ kind = "check", text = o.text,
      value = o.value and true or false, onChange = o.onChange,
      pair = o.pair and true or false, card = o.card and true or false,
      hint = o.hint }))
  end
  U.CreateDropdown = function(parent, o)
    return E.Control(Add({ kind = "choice", text = o.title, value = o.value,
      items = o.items or {}, onChange = o.onChange }))
  end
  U.CreateSlider = function(parent, o)
    return E.Control(Add({ kind = "slider", text = o.text, value = o.value,
      min = o.min or 0, max = o.max or 100, step = o.step or 1,
      onChange = o.onChange, onInput = o.onInput,
      onInputStart = o.onInputStart, onInputEnd = o.onInputEnd }))
  end
  -- A caption becomes a heading; a control's own field label (`field`) is
  -- drawn from the control's `title` instead.
  U.CreateSettingsLabel = function(parent, o)
    local label = { kind = "heading" }
    function label:SetText(text) self.text = text end
    function label:SetPoint() end
    if not (o and o.field) then Add(label) end
    return label
  end
  U.MoverPanelSection = function(name) section = name end
  -- Mobile only: exists while a panel is recorded, so a builder checks for it.
  U.CreateMoverPanelButton = function(parent, o)
    return E.Control(Add({ kind = "button", text = o.text, onClick = o.onClick,
      color = E.COLOR.gold, beside = o.beside and true or false }))
  end

  local pad = U.MoverPanelPad()
  local ok, widgets, refresh = pcall(spec.build, E.panel,
    U.MoverPanelContentTop(), spec.width - pad * 2)
  for i = 1, table.getn(names) do U[names[i]] = saved[i] end

  if not ok then
    U.Error("mobile edit panel: " .. tostring(widgets))
    return nil
  end
  E.cache[spec] = { models = models, refresh = refresh }
  return E.cache[spec]
end

-- Models -----------------------------------------------------------------------------

function E.RunRefresh()
  local record = E.record
  if E.mode == "frame" and record and type(record.refresh) == "function" then
    pcall(record.refresh, E.frameId, E.anchor)
  end
  if E.scale and E.frameId then E.scale.value = E.scale.read() end
end

-- The scale row desktop adds under a scalable mover's panel. A mover set by
-- size (spell buttons) shows its width instead of a percent.
function E.ScaleModel(id)
  if not (U.MoverScalable and U.MoverScalable(id)) then return nil end
  local min, max, step = U.MoverScaleRange(id)
  local text, unit = U.L("MOVER_SCALE"), 1
  local base, sizeMin, sizeMax, sizeStep = U.MoverSizeRange(id)
  if base then
    text, unit = M.L("EDIT_SIZE"), base / 100
    min, max, step = sizeMin, sizeMax, sizeStep
  end
  local function Read() return math.floor(U.GetMoverScale(id) * unit + 0.5) end
  return E.Control({ kind = "slider", section = "layout",
    text = text, min = min, max = max, step = step,
    value = Read(), read = Read,
    onInput = function(value) U.PreviewMoverScale(id, value / unit) end,
    onChange = function(value) U.SetMoverScale(id, value / unit) end })
end

function E.GlobalModels()
  local options = U.MoverEditOptions()
  local config = options.Config()
  local models = {
    { kind = "check", text = U.L("MOVER_GROUP"), value = config.groupTouching,
      onChange = options.SetGroupTouching },
    { kind = "slider", text = U.L("MOVER_GRID_SIZE"), min = options.gridMin,
      max = options.gridMax, step = options.gridStep,
      value = options.GridSize(), onInput = options.PreviewGridSize,
      onChange = options.SetGridSize },
  }
  local groups = options.Groups()
  if table.getn(groups) > 0 then
    table.insert(models, { kind = "heading", text = U.L("MOVER_ADVANCED_ANCHORS") })
  end
  local i
  for i = 1, table.getn(groups) do
    local group = groups[i].group
    table.insert(models, { kind = "check", text = groups[i].label,
      value = options.GroupShown(group), enabled = options.GroupEnabled(group),
      onChange = function(value) options.ApplyGroup(group, value) end,
      onEnter = function() options.Highlight(group, true) end,
      onLeave = function() options.Highlight(group, false) end })
  end
  table.insert(models, { kind = "button", text = U.L("MOVER_RESET"),
    onClick = options.ConfirmReset })
  return models
end

-- Under the scale row of a mover that asks for it.
function E.ResetModel(id)
  if not (U.MoverResettable and U.MoverResettable(id)) then return nil end
  return { kind = "button", section = "layout",
    text = M.L("EDIT_RESET_POSITION"),
    onClick = function()
      -- The scale slider follows a reset that also reset the scale.
      if U.ResetMoverPosition(id) then
        E.RunRefresh()
        E.Redock()
      end
    end }
end

-- The sections the selected frame has, in tab order.
function E.Sections()
  local present, list = {}, {}
  local models = E.record and E.record.models or {}
  local i
  for i = 1, table.getn(models) do present[models[i].section] = true end
  if E.scale or E.reset then present.layout = true end
  for i = 1, table.getn(E.SECTIONS) do
    if present[E.SECTIONS[i]] then table.insert(list, E.SECTIONS[i]) end
  end
  return list
end

function E.TabText(section)
  if section == "auras" then return U.L("UF_TAB_AURAS") end
  return M.L("EDIT_TAB_" .. string.upper(section))
end

-- The models on screen.
function E.Models()
  if E.mode == "global" then
    E.global = E.global or E.GlobalModels()
    return E.global
  end
  local list = {}
  local models = E.record and E.record.models or {}
  local count = table.getn(models)
  local i
  for i = 1, count do
    local model = models[i]
    if model.section == E.section and not model.hidden then
      -- The only heading of a tab repeats the tab's own name.
      local alone = model.kind == "heading" and E.section == "auras" and
        model.text == U.L("UF_TAB_AURAS")
      if not alone then table.insert(list, model) end
    end
  end
  if E.scale and E.section == "layout" then table.insert(list, E.scale) end
  if E.reset and E.section == "layout" then table.insert(list, E.reset) end
  return list
end

-- Lines: each model as one or more blocks no taller than a slider ------------------

-- On a shown, empty label: a hidden one may not measure.
function E.Measure(text, size)
  local width = E.Fit(E.measure, text, size, 2000)
  pcall(E.measure.SetText, E.measure, "")
  return width
end

function E.Lines(models, width)
  local spec = E.SPEC
  local lines = {}
  local i
  for i = 1, table.getn(models) do
    local model = models[i]
    if model.kind == "choice" then
      local count = table.getn(model.items)
      local widest, n = spec.CHIP_MIN, nil
      for n = 1, count do
        widest = math.max(widest, E.Measure(model.items[n].text, spec.SMALL) + 36)
      end
      local per = math.floor((width + spec.CHIP_GAP) / (widest + spec.CHIP_GAP))
      per = math.max(1, math.min(per, count))
      if model.text then
        table.insert(lines, { model = model, kind = "title",
          height = spec.TITLE })
      end
      local first = 1
      while first <= count do
        table.insert(lines, { model = model, kind = "choice", first = first,
          last = math.min(first + per - 1, count), per = per,
          height = spec.CHIP })
        first = first + per
      end
    else
      local height = spec.TOUCH
      if model.kind == "heading" then
        height = 62
      elseif model.kind == "slider" then
        height = spec.STEP
        table.insert(lines, { model = model, kind = "title",
          height = spec.TITLE })
      elseif model.kind == "check" then
        height = math.max(spec.TOUCH, 24 + E.Wrap(E.measure, model.text,
          spec.TEXT, width - spec.SWITCH_WIDTH - 24))
        pcall(E.measure.SetText, E.measure, "")
      end
      -- A button or check recorded `beside` shares the line before it, if that
      -- line is a single one of its kind: two side by side.
      local last = lines[table.getn(lines)]
      -- Checks recorded `pair` go two to a line, each on a card of its own.
      if model.kind == "check" and model.card then
        local w = E.CardTextWidth(width)
        local h = E.Wrap(E.measure, model.text, spec.TEXT, w)
        if model.hint then
          h = h + spec.HINT_GAP + E.Wrap(E.measure, model.hint, spec.SMALL, w)
        end
        pcall(E.measure.SetText, E.measure, "")
        table.insert(lines, { model = model, kind = "check", card = true,
          height = math.max(spec.CHIP, h + 2 * spec.CARD_PAD) })
      elseif model.kind == "check" and model.pair then
        if last and last.pair and not last.second then
          last.second = model
        else
          table.insert(lines, { model = model, kind = "check", pair = true,
            height = spec.CHIP })
        end
      elseif model.kind == "button" and model.beside and last and
         last.kind == "button" and not last.second then
        last.second = model
      else
        table.insert(lines, { model = model, kind = model.kind, height = height })
      end
    end
  end
  return lines
end

-- Rows --------------------------------------------------------------------------------

function E.Row(n)
  if E.rows[n] then return E.rows[n] end
  local row = E.Button("Row" .. n, E.panel)
  if not row then return nil end
  row.uuiAction = "check"
  row.title = E.Label(row)
  row.value = E.Label(row)
  row.rule = E.Texture(row, "ARTWORK", E.ART .. "quick-drawer-divider")
  E.Switch(row)
  row.cards = {}
  row.chips = {}
  row.minus = E.Faced("Row" .. n .. "Minus", row)
  if row.minus then row.minus.uuiAction, row.minus.uuiStep = "step", -1 end
  row.plus = E.Faced("Row" .. n .. "Plus", row)
  if row.plus then row.plus.uuiAction, row.plus.uuiStep = "step", 1 end
  row.track = E.Button("Row" .. n .. "Track", row)
  if row.track then
    row.track.uuiAction = "track"
    row.track.bed = E.Texture(row.track, "BACKGROUND", E.WHITE)
    E.Client.SetMapDrawerColor(row.track.bed, E.COLOR.track)
    row.track.fill = E.Texture(row.track, "ARTWORK", E.WHITE)
    E.Client.SetMapDrawerColor(row.track.fill, E.COLOR.filled)
    row.track.thumb = E.Texture(row.track, "OVERLAY",
      E.ART .. "quick-drawer-diamond")
  end
  row.action = E.Faced("Row" .. n .. "Action", row)
  if row.action then row.action.uuiAction = "button" end
  row.action2 = E.Faced("Row" .. n .. "Action2", row)
  if row.action2 then row.action2.uuiAction = "button" end
  -- Hover follows a finger: an advanced anchor row lights its anchors.
  row:SetScript("OnEnter", function()
    local model = row.uuiModel
    if model and model.onEnter then model.onEnter() end
  end)
  row:SetScript("OnLeave", function()
    local model = row.uuiModel
    if model and model.onLeave then model.onLeave() end
  end)
  E.rows[n] = row
  return row
end

function E.Switch(owner)
  owner.switch = E.Texture(owner, "ARTWORK")
  owner.state = E.Label(owner)
  if owner.state then
    pcall(owner.state.SetJustifyH, owner.state, "CENTER")
    E.Client.ClearMobileJournalLabelShadow(owner.state)
  end
end

-- A check's text and switch across `width` of `owner` (a row or a card),
-- `inset` in from both sides.
function E.DrawCheck(owner, model, width, height, inset, titleColor)
  local spec = E.SPEC
  local enabled = model.enabled ~= false
  inset = inset or 0
  titleColor = titleColor or (enabled and E.COLOR.title or E.COLOR.off)
  E.Wrap(owner.title, model.text, spec.TEXT,
    width - spec.SWITCH_WIDTH - 2 * inset - 12, titleColor)
  E.Place(owner.title, "LEFT", owner, "LEFT", inset, 0)
  local on = model.value and true or false
  pcall(owner.switch.SetTexture, owner.switch,
    E.ART .. (on and "quick-drawer-toggle-on" or "quick-drawer-toggle-off"))
  E.Client.SetMapDrawerColor(owner.switch, { 1, 1, 1, enabled and 1 or 0.45 })
  E.At(owner.switch, owner, width - spec.SWITCH_WIDTH - inset,
    (height - spec.SWITCH_HEIGHT) / 2, spec.SWITCH_WIDTH, spec.SWITCH_HEIGHT)
  E.Fit(owner.state, M.L(on and "SET_ON" or "SET_OFF"), spec.SMALL,
    spec.SWITCH_WIDTH - 20, on and E.COLOR.dark or titleColor)
  E.Place(owner.state, "CENTER", owner.switch, "CENTER", 0, 1)
end

-- Card `k` of a line of paired checks: a tile as the choice chips', the
-- whole card a tap target.
function E.Card(row, k)
  if row.cards[k] then return row.cards[k] end
  local card = E.Button(row:GetName() .. "Card" .. k, row)
  if not card then return nil end
  card.uuiAction = "check"
  card.slices = E.Client.BuildMobileJournalSlices(card, "BORDER", "Row_Normal")
  card.title = E.Label(card)
  card.hint = E.Label(card)
  if card.hint then pcall(card.hint.SetJustifyH, card.hint, "LEFT") end
  E.Switch(card)
  row.cards[k] = card
  return card
end

function E.CardTextWidth(width)
  local spec = E.SPEC
  return width - spec.SWITCH_WIDTH - 2 * spec.PAIR_INSET - 12
end

-- One card across the line: the name, its hint under it (dim), the switch.
-- Selected tile and gold name while on, as the paired cards.
function E.DrawCard(row, line, width)
  local spec = E.SPEC
  local model = line.model
  local other = row.cards[2]
  if other then
    other.uuiModel = nil
    E.Client.HideObject(other)
  end
  local card = E.Card(row, 1)
  if not card then return end
  local on = model.value and true or false
  local enabled = model.enabled ~= false
  local inset = spec.PAIR_INSET
  card.uuiModel = model
  E.At(card, row, 0, 0, width, line.height)
  E.Client.SetMobileJournalSlicesFamily(card.slices,
    (on and enabled) and "Row_Selected" or "Row_Normal")
  E.Client.PlaceMobileJournalSlices(card.slices, card, E.S(line.height))
  E.DrawCheck(card, model, width, line.height, inset,
    not enabled and E.COLOR.off or (on and E.COLOR.gold or E.COLOR.title))
  local w = E.CardTextWidth(width)
  local titleHeight = E.Wrap(card.title, model.text, spec.TEXT, w)
  local hintHeight = 0
  if model.hint then
    hintHeight = spec.HINT_GAP + E.Wrap(card.hint, model.hint, spec.SMALL, w,
      enabled and E.COLOR.dim or E.COLOR.off)
  end
  E.Show(card.hint, model.hint ~= nil)
  local top = (line.height - titleHeight - hintHeight) / 2
  E.Place(card.title, "TOPLEFT", card, "TOPLEFT", inset, -top)
  if model.hint then
    E.Place(card.hint, "TOPLEFT", card, "TOPLEFT", inset, -(top + titleHeight + spec.HINT_GAP))
  end
  E.Client.ShowObject(card)
end

-- Two cards across the line; an odd one keeps the left column. Selected
-- tile and gold text while on, as a chosen chip.
function E.DrawPair(row, line, width)
  local spec = E.SPEC
  local each = (width - spec.PAIR_GAP) / 2
  local k
  for k = 1, 2 do
    local model = k == 1 and line.model or line.second
    local card = model and E.Card(row, k) or row.cards[k]
    if model and card then
      local on = model.value and true or false
      local enabled = model.enabled ~= false
      card.uuiModel = model
      E.Show(card.hint, false)
      E.At(card, row, (k - 1) * (each + spec.PAIR_GAP), 0, each, line.height)
      E.Client.SetMobileJournalSlicesFamily(card.slices, on and "Row_Selected" or "Row_Normal")
      E.Client.PlaceMobileJournalSlices(card.slices, card, E.S(line.height))
      E.DrawCheck(card, model, each, line.height, spec.PAIR_INSET,
        not enabled and E.COLOR.off or (on and E.COLOR.gold or E.COLOR.title))
      E.Client.ShowObject(card)
    elseif card then
      card.uuiModel = nil
      E.Client.HideObject(card)
    end
  end
end

function E.Chip(row, n)
  if row.chips[n] then return row.chips[n] end
  local chip = E.Faced(row:GetName() .. "Chip" .. n, row, "Row_Normal")
  if chip then chip.uuiAction = "chip" end
  row.chips[n] = chip
  return chip
end

function E.DrawSlider(row, model, width)
  local spec = E.SPEC
  local value = tonumber(model.value) or model.min
  -- The number sits on the title line above.
  local above = E.rows[(row.uuiIndex or 1) - 1]
  if above then
    E.Fit(above.value, tostring(value), spec.TEXT, 140, E.COLOR.gold)
    E.Place(above.value, "RIGHT", above, "RIGHT", 0, 0)
  end
  local track = row.track
  if not track then return end
  local trackWidth = width - (spec.STEP + 14) * 2
  E.At(track, row, spec.STEP + 14, 0, trackWidth, spec.STEP)
  E.At(track.bed, track, 0, (spec.STEP - spec.TRACK) / 2, trackWidth, spec.TRACK)
  local share = 0
  if model.max > model.min then
    share = (value - model.min) / (model.max - model.min)
  end
  share = math.max(0, math.min(1, share))
  local x = share * (trackWidth - spec.THUMB)
  E.At(track.fill, track, 0, (spec.STEP - spec.TRACK) / 2,
    math.max(1, x + spec.THUMB / 2), spec.TRACK)
  E.At(track.thumb, track, x, (spec.STEP - spec.THUMB) / 2, spec.THUMB, spec.THUMB)
  E.Client.ShowObject(track)
end

-- A disabled panel button is dim (and takes no tap, below).
function E.ButtonColor(model)
  if model.enabled == false then return E.COLOR.off end
  return model.color or E.COLOR.danger
end

function E.DrawRow(row, line, width)
  local spec = E.SPEC
  local model, kind = line.model, line.kind
  local enabled = model.enabled ~= false
  local titleColor = enabled and E.COLOR.title or E.COLOR.off
  row.uuiModel, row.uuiLine = model, line
  local pair = kind == "check" and (line.pair or line.card)
  pcall(row.EnableMouse, row, kind == "check" and not pair)
  if not pair then
    local k
    for k = 1, 2 do
      if row.cards[k] then
        row.cards[k].uuiModel = nil
        E.Client.HideObject(row.cards[k])
      end
    end
  end
  if pair then kind = line.card and "card" or "pair" end

  E.Show(row.title, kind == "check" or kind == "heading" or kind == "title")
  E.Show(row.value, kind == "title" and model.kind == "slider")
  E.Show(row.rule, kind == "heading")
  E.Show(row.switch, kind == "check")
  E.Show(row.state, kind == "check")
  E.Show(row.minus, kind == "slider")
  E.Show(row.plus, kind == "slider")
  E.Show(row.track, kind == "slider")
  E.Show(row.action, kind == "button")
  E.Show(row.action2, kind == "button" and line.second ~= nil)
  local i = kind == "choice" and line.last - line.first + 2 or 1
  while row.chips[i] do
    E.Client.HideObject(row.chips[i])
    i = i + 1
  end

  if kind == "heading" then
    E.Fit(row.title, model.text, spec.HEADING, width, E.COLOR.gold)
    E.Place(row.title, "BOTTOMLEFT", row, "BOTTOMLEFT", 0, 18)
    E.At(row.rule, row, 0, line.height - 14, width, 12)
  elseif kind == "pair" then
    E.DrawPair(row, line, width)
  elseif kind == "card" then
    E.DrawCard(row, line, width)
  elseif kind == "check" then
    E.DrawCheck(row, model, width, line.height)
  elseif kind == "title" then
    E.Fit(row.title, model.text, spec.TEXT,
      width - (model.kind == "slider" and 160 or 0), titleColor)
    E.Place(row.title, "LEFT", row, "LEFT", 0, 0)
  elseif kind == "choice" then
    local each = (width - (line.per - 1) * spec.CHIP_GAP) / line.per
    local n
    for n = line.first, line.last do
      local slot = n - line.first + 1
      local chip = E.Chip(row, slot)
      local item = model.items[n]
      if chip and item then
        local selected = model.value == item.value
        chip.uuiModel, chip.uuiValue = model, item.value
        E.At(chip, row, (slot - 1) * (each + spec.CHIP_GAP), 0, each, spec.CHIP)
        E.Face(chip, selected and "Row_Selected" or "Row_Normal", item.text,
          spec.SMALL, each, spec.CHIP,
          not enabled and E.COLOR.off or (selected and E.COLOR.gold or E.COLOR.title))
      end
    end
  elseif kind == "slider" then
    local steps = { { row.minus, "-", 0 }, { row.plus, "+", width - spec.STEP } }
    local n
    for n = 1, 2 do
      local button = steps[n][1]
      if button then
        button.uuiModel = model
        E.At(button, row, steps[n][3], 0, spec.STEP, spec.STEP)
        E.Face(button, "Button_Dark", steps[n][2], 40, spec.STEP, spec.STEP,
          enabled and E.COLOR.gold or E.COLOR.off)
      end
    end
    if row.track then row.track.uuiModel, row.track.uuiRow = model, row end
    E.DrawSlider(row, model, width)
  elseif kind == "button" and row.action and line.second and row.action2 then
    -- Two halves of the line, the smaller text so both labels fit.
    local each = (width - spec.CHIP_GAP) / 2
    local pair = { { row.action, model, 0 }, { row.action2, line.second, each + spec.CHIP_GAP } }
    local n
    for n = 1, 2 do
      local button, own = pair[n][1], pair[n][2]
      button.uuiModel = own
      E.At(button, row, pair[n][3], 0, each, spec.TOUCH)
      E.Face(button, "Button_Dark", own.text, spec.SMALL, each, spec.TOUCH,
        E.ButtonColor(own))
    end
  elseif kind == "button" and row.action then
    row.action.uuiModel = model
    E.At(row.action, row, width / 6, 0, width * 2 / 3, spec.TOUCH)
    E.Face(row.action, "Button_Dark", model.text, spec.TEXT, width * 2 / 3,
      spec.TOUCH, E.ButtonColor(model))
  end
end

function E.ContentHeight(lines)
  local total, n = 0, nil
  for n = 1, table.getn(lines) do
    total = total + lines[n].height + (n > 1 and E.SPEC.LINE_GAP or 0)
  end
  return total
end

-- Every line is drawn once, one pooled row each, at its place in the list
-- (E.tops); scrolling only moves the rows (E.PlaceRows).
function E.DrawList()
  local spec = E.SPEC
  local lines = E.lines
  local count = table.getn(lines)
  local width = E.rowWidth
  local tops, y, n = {}, 0, nil
  for n = 1, count do
    local row = E.Row(n)
    if row then
      row.uuiIndex = n
      E.Client.ShowObject(row)
      E.Client.SetObjectSize(row, E.S(width), E.S(lines[n].height))
      E.DrawRow(row, lines[n], width)
    end
    tops[n] = y
    y = y + lines[n].height + spec.LINE_GAP
  end
  n = count + 1
  while E.rows[n] do
    E.rows[n].uuiModel = nil
    E.Client.HideObject(E.rows[n])
    n = n + 1
  end
  E.tops, E.count = tops, count
  E.maxOffset = math.max(0, E.ContentHeight(lines) - E.listHeight)
  E.PlaceRows()
end

-- Rows at the current offset; one out of the list hides, one half out goes on
-- under the band that covers it, one reaching past the band hides too.
function E.PlaceRows()
  E.offset = math.max(0, math.min(E.offset, E.maxOffset))
  local room = E.listHeight
  local n
  for n = 1, (E.count or 0) do
    local row = E.rows[n]
    if row then
      local top = E.tops[n] - E.offset
      local bottom = top + E.lines[n].height
      if bottom <= 0 or top >= room or -top > E.headRoom or
         bottom - room > E.footRoom then
        E.Client.HideObject(row)
      else
        E.At(row, E.panel, E.SPEC.PAD, E.listTop + top)
        E.Client.ShowObject(row)
      end
    end
  end
end

-- Moves the list to `offset`; false when it was already there (or at an end).
function E.ScrollTo(offset)
  offset = math.max(0, math.min(offset, E.maxOffset))
  if math.abs(offset - E.offset) < 0.01 then return false end
  E.offset = offset
  E.PlaceRows()
  return true
end

function E.ResetScroll()
  E.offset, E.velocity, E.touch = 0, 0, nil
end

-- Panel -------------------------------------------------------------------------------

function E.PanelRect()
  local spec = E.SPEC
  local width = math.max(spec.PANEL_MIN,
    math.min(spec.PANEL_MAX, E.W * spec.PANEL_SHARE))
  local x = E.dock == "LEFT" and E.safeX or E.W - E.safeX - width
  return x, width
end

-- The border's rim, design units from the panel's edge to its fill.
function E.Inset()
  return M.frameBorder.FILL_INSET * E.Client.MOBILE_JOURNAL.FRAME_UNIT
end

-- A band over the panel from `top` down: its stretch of the panel's fill.
function E.LayBand(band, top, height, panelHeight, width)
  local inset = E.Inset()
  local first = math.max(top, inset)
  local last = math.min(top + height, panelHeight - inset)
  E.At(band, E.panel, 0, top, width, height)
  E.At(band.fill, band, inset, first - top, width - inset * 2, last - first)
  local c = E.Client.GetMobileJournalCoords("List_Tile")
  local room = panelHeight - inset * 2
  local from = math.max(0, math.min(1, (first - inset) / room))
  local to = math.max(0, math.min(1, (last - inset) / room))
  pcall(band.fill.SetTexCoord, band.fill, c[1], c[2],
    c[3] + (c[4] - c[3]) * from, c[3] + (c[4] - c[3]) * to)
end

function E.Band(name)
  local band = E.Client.CreateMobileJournalPanel(E.NAME .. name, E.panel, 10)
  if not band then return nil end
  pcall(band.EnableMouse, band, true)
  band.fill = E.Client.AddMobileJournalArt(band, "BACKGROUND", "List_Tile")
  return band
end

function E.DrawTabs(width, top)
  local spec = E.SPEC
  local sections = E.mode == "frame" and E.Sections() or {}
  local count = table.getn(sections)
  local found, i = false, nil
  for i = 1, count do
    if sections[i] == E.section then found = true end
  end
  if not found then E.section = sections[1] end
  local each = count > 0 and (width - spec.PAD * 2 - (count - 1) * spec.TAB_GAP) / count
  for i = 1, count > 1 and count or 0 do
    local tab = E.tabs[i] or E.Faced("Tab" .. i, E.head, "Tab_Normal")
    E.tabs[i] = tab
    if tab then
      local selected = sections[i] == E.section
      tab.uuiAction, tab.uuiValue = "tab", sections[i]
      E.At(tab, E.head, spec.PAD + (i - 1) * (each + spec.TAB_GAP),
        top + spec.HEAD, each, spec.TAB)
      E.Face(tab, selected and "Tab_Selected" or "Tab_Normal",
        E.TabText(sections[i]), spec.TAB_SIZE, each, spec.TAB,
        selected and E.COLOR.gold or E.COLOR.title)
    end
  end
  i = count > 1 and count + 1 or 1
  while E.tabs[i] do
    E.Client.HideObject(E.tabs[i])
    i = i + 1
  end
  return count > 1 and spec.TAB + 12 or 0
end

function E.Hidden()
  return E.dragging or (E.held and E.Now() < E.held)
end

function E.DrawPanel()
  local panel = E.panel
  if not E.mode or E.Hidden() then
    E.velocity = 0
    E.Client.HideObject(panel)
    return
  end
  local spec = E.SPEC
  local x, width = E.PanelRect()

  -- The screen left for it: clear of the toolbar where it is over this side.
  local top, bottom = spec.SAFE_Y, spec.SAFE_Y
  if E.barX < x + width and E.barX + E.barWidth > x then
    if E.barSide == "BOTTOM" then
      bottom = math.max(bottom, E.H - E.barY + 8)
    else
      top = math.max(top, E.barY + E.BarHeight() + 8)
    end
  end
  local room = E.H - top - bottom

  local title = U.L("MOVER_TITLE")
  if E.mode == "frame" then
    title = E.anchor and E.anchor.label or title
  end
  E.Fit(E.title, title, spec.HEAD_SIZE,
    width - spec.PAD * 2 - spec.CLOSE - spec.SWAP - spec.SWAP_GAP - 12,
    E.COLOR.gold)
  E.Place(E.title, "LEFT", E.head, "TOPLEFT", spec.PAD, -spec.HEAD / 2)
  E.At(E.close, E.head, width - spec.PAD / 2 - spec.CLOSE,
    (spec.HEAD - spec.CLOSE) / 2, spec.CLOSE, spec.CLOSE)
  E.At(E.swap, E.head,
    width - spec.PAD / 2 - spec.CLOSE - spec.SWAP_GAP - spec.SWAP,
    (spec.HEAD - spec.CLOSE) / 2, spec.SWAP, spec.CLOSE)
  -- The arrows point where the panel goes.
  E.Face(E.swap, "Button_Dark", E.dock == "LEFT" and ">>" or "<<",
    spec.SWAP_SIZE, spec.SWAP, spec.CLOSE, E.COLOR.gold)

  E.listTop = spec.HEAD + E.DrawTabs(width, 0)
  E.rowWidth = width - spec.PAD * 2
  E.lines = E.Lines(E.Models(), E.rowWidth)

  -- As tall as the content, or all the room with a scrolling list.
  local content = E.ContentHeight(E.lines)
  local scroll = E.listTop + content + spec.PAD > room
  local height = scroll and room or E.listTop + content + spec.PAD
  E.listHeight = math.max(1, height - E.listTop - spec.PAD)
  E.headRoom = E.listTop - E.Inset()
  E.footRoom = spec.PAD - E.Inset()

  E.At(panel, getglobal("UIParent"), x, top, width, height)
  E.LayWindow(panel)
  E.Client.ShowObject(panel)
  E.Client.LayMobileJournalFrame(E.edge.border, panel,
    E.S(E.Client.MOBILE_JOURNAL.FRAME_UNIT))
  E.LayBand(E.head, 0, E.listTop, height, width)
  E.Show(E.foot, scroll)
  if scroll then
    E.LayBand(E.foot, height - spec.PAD, spec.PAD, height, width)
  end
  E.At(E.area, panel, spec.PAD, E.listTop, E.rowWidth, E.listHeight)
  E.DrawList()
end

-- Toolbar -----------------------------------------------------------------------------

function E.BarHeight()
  return E.SPEC.TOUCH + E.SPEC.BAR_PAD * 2
end

-- The place the player dragged the toolbar to, per character; design units.
function E.SavedBar()
  local saved = type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.editBar
  if type(saved) == "table" and tonumber(saved.x) and tonumber(saved.y) then
    return saved
  end
  return nil
end

function E.ClampBar(x, y)
  return math.max(0, math.min(x, E.W - E.barWidth)),
    math.max(0, math.min(y, E.H - E.BarHeight()))
end

-- Which half it is in: the hint and the panel go on the other side of it.
function E.BarSideAt(y)
  return y + E.BarHeight() / 2 > E.H / 2 and "BOTTOM" or "TOP"
end

-- A finger that started on the toolbar. Nothing moves within the slop, so a
-- tap stays a tap.
function E.DragBar(touch, x, y, px, now)
  local dx, dy = x - touch.x, y - touch.y
  if not touch.moving then
    if math.max(math.abs(dx), math.abs(dy)) < E.SLOP * px then return end
    touch.moving = true
  end
  E.draggedAt, E.barDraggedAt = now, now
  E.barX, E.barY = E.ClampBar(touch.barX + dx / px, touch.barY - dy / px)
  E.barSide = E.BarSideAt(E.barY)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  UnrealUIMobileDB.editBar = { x = E.barX, y = E.barY }
  E.At(E.bar, getglobal("UIParent"), E.barX, E.barY, E.barWidth, E.BarHeight())
  -- The hint and the panel follow on the next full paint.
  E.dirty = true
end

-- The first side where the toolbar covers no anchor.
function E.PickBarSide(width)
  local spec = E.SPEC
  local anchors = U.MoverEditOptions().Anchors()
  local height = E.BarHeight()
  local places = {
    { "TOPRIGHT", E.W - E.safeX - width, spec.SAFE_Y },
    { "TOP", (E.W - width) / 2, spec.SAFE_Y },
    { "TOPLEFT", E.safeX, spec.SAFE_Y },
    { "BOTTOM", (E.W - width) / 2, E.H - spec.SAFE_Y - height },
  }
  local screen = E.H * (E.s or 1)
  local i, n
  for i = 1, table.getn(places) do
    local left, right = E.S(places[i][2]), E.S(places[i][2] + width)
    local top = screen - E.S(places[i][3])
    local bottom = top - E.S(height)
    local clear = true
    for n = 1, table.getn(anchors) do
      local a = anchors[n]
      if a.left < right and a.right > left and a.bottom < top and a.top > bottom then
        clear = false
        break
      end
    end
    if clear then return places[i][1], places[i][2], places[i][3] end
  end
  return places[1][1], places[1][2], places[1][3]
end

function E.DrawBar(place)
  local spec = E.SPEC
  local config = U.MoverEditOptions().Config()
  local items = {
    { "grid", M.L("EDIT_GRID"), config.gridShown },
    { "magnet", M.L("EDIT_MAGNET"), U.MoverEditOptions().Magnet() },
    { "settings", M.L("EDIT_SETTINGS"), E.mode == "global" },
    { "save", U.L("MOVER_SAVE_EXIT"), false },
  }
  -- One anchor alone (U.UnlockMover): no options for the whole layout.
  if U.SoloMover() then table.remove(items, 3) end
  local widths, total, i = {}, spec.BAR_PAD * 2, nil
  for i = 1, table.getn(items) do
    widths[i] = math.max(spec.BAR_MIN, E.Measure(items[i][2], spec.BAR_SIZE) + 52)
    total = total + widths[i] + (i > 1 and spec.BAR_GAP or 0)
  end
  E.barWidth = total
  local saved = E.SavedBar()
  if saved then
    E.barX, E.barY = E.ClampBar(saved.x, saved.y)
    E.barSide = E.BarSideAt(E.barY)
  elseif place or not E.barX then
    E.barSide, E.barX, E.barY = E.PickBarSide(total)
  end
  E.At(E.bar, getglobal("UIParent"), E.barX, E.barY, total, E.BarHeight())
  E.LayWindow(E.bar)
  E.Client.ShowObject(E.bar)

  local x = spec.BAR_PAD
  for i = 1, table.getn(items) do
    local button = E.tools[i]
    if not button then
      button = E.Faced("Tool" .. i, E.bar)
      -- Dark text on the gold face: no shadow.
      if button then E.Client.ClearMobileJournalLabelShadow(button.label) end
      E.tools[i] = button
    end
    if button then
      local on = items[i][3]
      button.uuiAction, button.uuiValue = "tool", items[i][1]
      E.At(button, E.bar, x, spec.BAR_PAD, widths[i], spec.TOUCH)
      E.Face(button, on and "Button_Gold" or "Button_Dark", items[i][2],
        spec.BAR_SIZE, widths[i], spec.TOUCH,
        on and E.COLOR.dark or (items[i][1] == "save" and E.COLOR.gold or E.COLOR.title))
    end
    x = x + widths[i] + spec.BAR_GAP
  end
  i = table.getn(items) + 1
  while E.tools[i] do
    E.Client.HideObject(E.tools[i])
    i = i + 1
  end

  -- The touch hint, beside the toolbar while no panel is open.
  local hint = not E.mode and not E.dragging
  E.Show(E.hint, hint)
  if hint then
    E.Wrap(E.hintText, U.L("MOVER_HINT_TOUCH"), spec.SMALL, total, E.COLOR.title)
    E.At(E.hint, E.bar, 0, E.barSide == "BOTTOM" and -44 or E.BarHeight() + 6,
      total, 34)
    E.Place(E.hintText, "TOP", E.hint, "TOP", 0, 0)
  end
end

-- Layout and redraw -------------------------------------------------------------------

function E.UpdateScale()
  local s, W, H = E.Client.GetMobileJournalScale()
  if not s then s, W, H = E.s or 1, E.W or 1672, E.H or 941 end
  E.s, E.W, E.H = s, W, H
  E.safeX = math.max(E.SPEC.SAFE_X, W * E.SPEC.SAFE_SHARE)
end

-- The side where the panel covers fewer anchors; the right one on a tie.
function E.FreeSide()
  local _, width = E.PanelRect()
  local anchors = U.MoverEditOptions().Anchors()
  local leftFrom, leftTo = E.S(E.safeX), E.S(E.safeX + width)
  local rightFrom, rightTo = E.S(E.W - E.safeX - width), E.S(E.W - E.safeX)
  local left, right, n = 0, 0, nil
  for n = 1, table.getn(anchors) do
    local a = anchors[n]
    if a.left < leftTo and a.right > leftFrom then left = left + 1 end
    if a.left < rightTo and a.right > rightFrom then right = right + 1 end
  end
  return left < right and "LEFT" or "RIGHT"
end

-- A side picked with << / >> stays; else away from the selected frame, or for
-- the global options the freer side.
function E.Redock()
  if E.manualSide then
    E.dock = E.manualSide
    return
  end
  local side = "RIGHT"
  if E.mode == "global" then
    side = E.FreeSide()
  elseif E.mode == "frame" and E.frameId then
    local left, right = U.MoverEditOptions().Bounds(E.frameId)
    if left and right and (left + right) / 2 > U.UILayoutWidth() / 2 then
      side = "LEFT"
    end
  end
  E.dock = side
end

-- `place`: choose the toolbar's side again.
function E.Paint(place)
  if not E.shown then return end
  E.dirty = false
  E.paintedAt = E.Now()
  E.DrawBar(place)
  E.DrawPanel()
end

function E.Build()
  if E.built then return true end
  E.bar = E.Window("Bar")
  E.panel = E.Window("Panel")
  if not E.bar or not E.panel then return false end
  -- Over the panel and its bands; set before the toolbar gets its children.
  local ok, level = pcall(E.panel.GetFrameLevel, E.panel)
  if ok and level then pcall(E.bar.SetFrameLevel, E.bar, level + 30) end
  E.head, E.foot = E.Band("Head"), E.Band("Foot")
  if not E.head or not E.foot then return false end
  -- The border again, above the bands and rows; takes no mouse.
  E.edge = E.Client.CreateMobileJournalPanel(E.NAME .. "Edge", E.panel, 20)
  if not E.edge then return false end
  E.Cover(E.edge, E.panel)
  E.edge.border = M.frameBorder.Build(E.edge, "OVERLAY")

  E.measure = E.Label(E.bar)
  E.Client.PlaceMapDrawerObject(E.measure, "TOPLEFT", E.bar, "TOPLEFT", 0, 0)

  E.hint = E.Client.CreateMobileJournalPanel(E.NAME .. "Hint", E.bar)
  E.hintText = E.Label(E.hint)
  if E.hintText then pcall(E.hintText.SetJustifyH, E.hintText, "CENTER") end

  E.title = E.Label(E.head)
  E.close = E.Button("Close", E.head)
  if E.close then
    E.close.uuiAction = "close"
    E.close.art = E.Client.AddMobileJournalArt(E.close, "ARTWORK", "Close")
    E.Cover(E.close.art, E.close)
  end
  E.swap = E.Faced("Swap", E.head)
  if not E.swap then return false end
  E.swap.uuiAction = "swap"
  E.area = E.Client.CreateMobileJournalPanel(E.NAME .. "Area", E.panel, 0)

  -- "Reset" puts the toolbar back to choosing its own side.
  if type(U.OnPositionReset) == "function" then
    U.OnPositionReset(function()
      if type(UnrealUIMobileDB) == "table" then UnrealUIMobileDB.editBar = nil end
      E.barX = nil
      E.dirty = true
      return false
    end)
  end

  E.ticker = CreateFrame("Frame")
  E.ticker:SetScript("OnUpdate", function()
    if E.shown and not pcall(E.Tick) then E.errors = (E.errors or 0) + 1 end
  end)
  E.built = true
  return true
end

-- Touch -------------------------------------------------------------------------------

function E.CursorValue(track, model, x)
  local scale = E.Client.GetObjectEffectiveScale(track)
  local okLeft, left = pcall(track.GetLeft, track)
  local okWidth, width = pcall(track.GetWidth, track)
  if not scale or not okLeft or not okWidth or not left or not width then return nil end
  local thumb = E.S(E.SPEC.THUMB)
  if width <= thumb then return nil end
  local share = (x / scale - left - thumb / 2) / (width - thumb)
  share = math.max(0, math.min(1, share))
  return E.Snap(model, model.min + share * (model.max - model.min))
end

function E.Snap(model, value)
  value = math.floor((value - model.min) / model.step + 0.5) * model.step + model.min
  return math.max(model.min, math.min(model.max, value))
end

-- The desktop slider's order: onInput while moving, onChange, onInputEnd.
function E.SlideStart(track)
  local model = track.uuiModel
  if not model or model.enabled == false then return end
  E.slide = { track = track, row = track.uuiRow, model = model, from = model.value }
  if model.onInputStart then model.onInputStart() end
end

function E.SlideMove(x)
  local slide = E.slide
  local value = E.CursorValue(slide.track, slide.model, x)
  if not value or value == slide.model.value then return end
  slide.model.value = value
  if slide.model.onInput then slide.model.onInput(value) end
  E.DrawSlider(slide.row, slide.model, E.rowWidth)
end

function E.SlideEnd()
  local slide = E.slide
  if not slide then return end
  E.slide = nil
  local model = slide.model
  if model.value ~= slide.from and model.onChange then model.onChange(model.value) end
  if model.onInputEnd then model.onInputEnd() end
  E.RunRefresh()
  E.dirty = true
end

-- One committed value from a tap.
function E.SetSlider(model, value)
  if not model or model.enabled == false or value == model.value then return end
  if model.onInputStart then model.onInputStart() end
  model.value = value
  if model.onChange then model.onChange(value) end
  if model.onInputEnd then model.onInputEnd() end
end

function E.TrackUnder(x, y)
  local i
  for i = 1, table.getn(E.rows) do
    local track = E.rows[i].track
    if track and E.Client.IsCursorOnObject(track, x, y) then return track end
  end
  return nil
end

function E.StepTouch(now)
  local x, y = E.Client.GetCursorPixels()
  if not x then return end
  local touch = E.touch
  if x == E.cursorX and y == E.cursorY then
    if not touch then return end
    local rest = now - (E.movedAt or 0)
    if touch.axis == "scroll" and rest > E.RELEASE_GAP then
      -- Lifted: a fast finger leaves the list gliding.
      E.touch = nil
      local v = touch.velocity
      if math.abs(v) >= E.FLING_MIN and now - touch.at < E.RELEASE_GAP * 2 then
        E.velocity = math.max(-E.FLING_MAX, math.min(E.FLING_MAX, v))
      end
    elseif touch.axis ~= "scroll" and rest > E.GAP then
      E.touch = nil
      E.SlideEnd()
    end
    return
  end
  local first = E.cursorX == nil
  local gap = now - (E.movedAt or 0)
  E.cursorX, E.cursorY, E.movedAt = x, y, now
  if first then return end
  -- Screen pixels per design unit.
  local px = E.S(1) * (E.Client.GetObjectEffectiveScale(E.panel) or 1)
  if px <= 0 then return end

  local limit = (touch and touch.axis == "slide") and E.GAP or E.TOUCH_GAP
  if not touch or gap > limit or
     (touch.axis == "scroll" and math.abs(y - touch.lastY) > E.JUMP * px) or
     (touch.bar and (math.abs(x - touch.lastX) > E.JUMP * px or
                     math.abs(y - touch.lastY) > E.JUMP * px)) then
    -- A new touch: on the list it catches a glide.
    E.SlideEnd()
    E.touch = nil
    if E.Client.IsCursorOnObject(E.bar, x, y) then
      E.touch = { bar = true, x = x, y = y, lastX = x, lastY = y,
                  barX = E.barX, barY = E.barY }
    elseif E.mode and E.Client.IsCursorOnObject(E.area, x, y) then
      E.touch = { x = x, y = y, lastY = y, at = now, velocity = 0,
                  track = E.TrackUnder(x, y) }
      if E.velocity ~= 0 then
        E.velocity = 0
        E.caughtAt = now
      end
    end
    return
  end

  if touch.bar then
    touch.lastX, touch.lastY = x, y
    E.DragBar(touch, x, y, px, now)
    return
  end

  if not touch.axis then
    if touch.track then
      -- On a slider: which way the finger goes decides.
      local dx, dy = math.abs(x - touch.x), math.abs(y - touch.y)
      if math.max(dx, dy) < E.SLOP * px then return end
      if dx > dy then
        touch.axis = "slide"
        E.SlideStart(touch.track)
      else
        touch.axis = "scroll"
      end
    else
      touch.axis = "scroll"
    end
  end
  if touch.axis == "slide" then
    E.draggedAt = now
    if E.slide then E.SlideMove(x) end
    return
  end

  -- Finger up (cursor y grows) pulls the rows up: a larger offset.
  local delta = (y - touch.lastY) / px
  touch.lastY = y
  if math.abs(delta) > 0.5 then E.draggedAt = now end
  local dt = math.max(0.008, now - touch.at)
  touch.at = now
  touch.velocity = touch.velocity * 0.35 + (delta / dt) * 0.65
  if not E.ScrollTo(E.offset + delta) then touch.velocity = 0 end
end

-- A flick's glide, slowing by FRICTION.
function E.StepGlide(dt)
  if E.velocity == 0 or E.touch then return end
  local moved = E.ScrollTo(E.offset + E.velocity * dt)
  E.velocity = E.velocity * math.exp(-E.FRICTION * dt)
  if not moved or math.abs(E.velocity) < E.GLIDE_STOP then E.velocity = 0 end
end

-- A tap that lands while the list moves, or just after a drag, only stops it.
function E.TapBlocked()
  -- A controller press (windowpad.lua): no finger, nothing to guard.
  if UnrealUIMobile.padPress then return false end
  if E.velocity ~= 0 then
    E.velocity = 0
    return true
  end
  local now = E.Now()
  return now - (E.draggedAt or -10) < E.TAP_GUARD or
         now - (E.caughtAt or -10) < E.TAP_GUARD
end

function E.Tick()
  local now = E.Now()
  local dt = math.min(0.1, now - (E.frameAt or now))
  E.frameAt = now
  local dragging = U.MoverEditOptions().Dragging()
  if dragging then
    if not E.dragging then
      E.dragging = true
      E.SlideEnd()
      E.touch = nil
      E.Paint()
    end
    E.held = nil
    return
  end
  if E.dragging then
    -- A rest drops an anchor and the next move takes it again: the panel
    -- stays down a moment so it cannot come back under the finger.
    E.dragging = nil
    E.held = now + E.DRAG_HOLD
    E.manualSide = nil
    E.Redock()
    E.Paint(true)
    return
  end
  if E.held and now >= E.held then
    E.held = nil
    E.Paint()
    return
  end
  E.StepTouch(now)
  if dt > 0 then E.StepGlide(dt) end
  -- A full redraw measures every row: never while the list moves.
  if E.slide or E.touch or E.velocity ~= 0 then return end
  if E.dirty or now - (E.paintedAt or 0) > 2 then
    E.global = nil
    E.Paint()
  end
end

function E.OnTap(button)
  local action = button and button.uuiAction
  if not action or not E.shown then return end
  if (action == "check" or action == "chip" or action == "step" or
      action == "track" or action == "button") and E.TapBlocked() then
    return
  end
  -- The release that ends a toolbar drag presses nothing.
  if action == "tool" and E.Now() - (E.barDraggedAt or -10) < E.TAP_GUARD then
    return
  end
  local options = U.MoverEditOptions()
  local model = button.uuiModel

  if action == "tool" then
    local tool = button.uuiValue
    if tool == "save" then
      options.Exit()
      return
    elseif tool == "grid" then
      options.SetGrid(not options.Config().gridShown)
    elseif tool == "magnet" then
      options.SetMagnet(not options.Magnet())
    elseif tool == "settings" then
      if E.mode == "global" then
        E.mode = nil
        options.ClearHighlights()
      else
        -- Never both: the frame stays selected, its panel closes.
        if E.mode == "frame" and U.DismissMoverPanel then U.DismissMoverPanel() end
        E.mode, E.global, E.manualSide = "global", nil, nil
        E.ResetScroll()
        E.Redock()
      end
    end
  elseif action == "close" then
    if E.mode == "frame" then
      U.CloseMoverPanel()
    else
      E.mode = nil
      options.ClearHighlights()
    end
  elseif action == "swap" then
    E.manualSide = E.dock == "LEFT" and "RIGHT" or "LEFT"
    E.dock = E.manualSide
  elseif action == "tab" then
    E.section = button.uuiValue
    E.ResetScroll()
  elseif action == "check" and model then
    if model.enabled == false then return end
    model.value = not model.value
    if model.onChange then model.onChange(model.value) end
    E.RunRefresh()
  elseif action == "chip" and model then
    if model.enabled == false then return end
    model.value = button.uuiValue
    if model.onChange then model.onChange(model.value) end
    E.RunRefresh()
  elseif action == "step" and model then
    E.SetSlider(model, E.Snap(model,
      (tonumber(model.value) or model.min) + button.uuiStep * model.step))
    E.RunRefresh()
  elseif action == "track" and model then
    local x = E.Client.GetCursorPixels()
    local value = x and E.CursorValue(button, model, x)
    if value then
      E.SetSlider(model, value)
      E.RunRefresh()
    end
  elseif action == "button" and model and model.onClick then
    if model.enabled == false then return end
    model.onClick()
  end
  E.global = nil
  E.Paint()
end

-- What core/mover.lua and core/moverpanel.lua call --------------------------------

local editor = {}
U.MobileEditor = editor

function editor.Open()
  if not E.Build() then return false end
  E.shown = true
  E.mode, E.dragging, E.held, E.slide = nil, nil, nil, nil
  E.manualSide = nil
  E.ResetScroll()
  E.cursorX, E.barX, E.global = nil, nil, nil
  E.UpdateScale()
  E.Paint()
  -- The anchors show after this: the next tick places the toolbar again.
  E.barX = nil
  E.dirty = true
  return true
end

function editor.Close()
  if not E.shown then return end
  E.SlideEnd()
  E.shown, E.mode, E.touch = false, nil, nil
  E.Client.HideObject(E.panel)
  E.Client.HideObject(E.bar)
end

function editor.ShowFrame(id, anchor, spec)
  if not E.shown then return end
  E.SlideEnd()
  if id ~= E.frameId or E.mode == "global" then E.ResetScroll() end
  if id ~= E.frameId then E.section = "layout" end
  if id ~= E.frameId or E.mode ~= "frame" then E.manualSide = nil end
  E.frameId, E.anchor, E.mode = id, anchor, "frame"
  -- Counts selections: a tap on an anchor comes here each time (hudbar.lua).
  E.shows = (E.shows or 0) + 1
  E.record = spec and E.Record(spec) or nil
  E.scale = E.ScaleModel(id)
  E.reset = E.ResetModel(id)
  E.RunRefresh()
  E.Redock()
  E.Paint()
end

-- The mover whose panel is open, and how many selections so far; nil with
-- no frame panel.
function editor.Selected()
  if not E.shown or E.mode ~= "frame" then return nil end
  return E.frameId, E.shows
end

function editor.HideFrame()
  if not E.shown or E.mode ~= "frame" then return end
  E.SlideEnd()
  E.mode = nil
  E.Paint()
end

function editor.Refresh()
  if not E.shown or E.slide then return end
  E.RunRefresh()
  E.global = nil
  E.dirty = true
end

function editor.Redock()
  if not E.shown then return end
  E.Redock()
  E.dirty = true
end

-- A screen point (cursor pixels) on the editor's own windows.
function editor.Covers(x, y)
  if not E.shown then return false end
  return E.Client.IsCursorOnObject(E.bar, x, y) or
         E.Client.IsCursorOnObject(E.panel, x, y)
end

-- For HUD code that reads a press from the cursor rather than from its own
-- frame's clicks (mobile/quickmove.lua, mobile/chatlayout.lua): a finger on
-- the toolbar or the panel never presses what lies under them.
function editor.CoversCursor()
  if not E.shown then return false end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return false end
  return editor.Covers(x, y)
end

-- The client's HUD layout editor is off (user request 2026-12-14): this edit
-- mode places the HUD. Its button in Options (OptionsMobileSection8 on the
-- client seen, matched by its text) is hidden and its openers do nothing. A
-- layout the player already saved with it stays applied.
E.CLIENT_OPENERS = { "HUDLayoutEditor_Open", "HUDLayoutEditor_Toggle" }
E.CLIENT_BUTTON_TEXT = "HUD Layout"

function E.ClientEditorOff() end

function E.DisableClientEditor()
  if not getglobal or not setglobal then return end
  local i
  for i = 1, table.getn(E.CLIENT_OPENERS) do
    local name = E.CLIENT_OPENERS[i]
    if type(getglobal(name)) == "function" then
      setglobal(name, E.ClientEditorOff)
    end
  end
  for i = 1, 16 do
    local button = getglobal("OptionsMobileSection" .. i)
    if button and button:GetText() == E.CLIENT_BUTTON_TEXT then
      -- Under a hidden parent, so the client cannot show it again.
      local holder = CreateFrame("Frame", nil, UIParent)
      holder:Hide()
      button:SetParent(holder)
    end
  end
end

pcall(E.DisableClientEditor)
