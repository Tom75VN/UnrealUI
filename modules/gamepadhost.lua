-- unrealUI :: modules/gamepadhost.lua
--
-- Desktop client: the host of the controller bar and its window navigation
-- (user request 2026-12-28: "the same gamepad handling on desktop as on
-- mobile"). The code is the mobile client's own (mobile/gamepad*.lua,
-- radialpad.lua, padglow.lua, dialogpad.lua, windowpad.lua); those files hang
-- off UnrealUIMobile, which must not exist here, so on desktop they hang off
-- this table, U.padHost, in its place.
--
-- It gives them what the mobile windows give on Android: strings, the round
-- icon pieces, scroll areas, the windows to walk, Back / Start, the settings
-- page and the bar's Edit Mode anchor. While the controller is the input in use
-- the action, stance and pet bars are hidden, as the touch buttons are on
-- mobile; the mouse or the keyboard brings them back.
--
-- NOT_TESTED in game. One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or UnrealUI.mobile or UnrealUIMobile then return end

local U = UnrealUI
local H = {
  desktop = true,
  L = U.L,
  AddStrings = U.RegisterLocale,
  G = U.G,
  Method = U.Method,
  -- dialogpad.lua only lends its helpers here: no window of its own.
  dialog = { all = {} },
  period = 0.05,
  -- Windows of ours that neither the client's panels nor UISpecialFrames list.
  windowNames = { UnrealUIGameSettings = true },
  -- What the controller bar stands in for. Only frames on screen are hidden,
  -- and only those come back.
  bars = { "UnrealUIStanceBar", "UnrealUIPetBar", "UnrealUIPetBarAnchor",
    "PetActionBarFrame" },
  -- The client's own bars, where it still draws them.
  stockBars = { "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarLeft", "MultiBarRight" },
  hidden = {},
  -- The client's windows, by its panel getters and by name (a getter may be
  -- missing, and a panel may have been taken off its list).
  panels = { "GetLeftFrame", "GetCenterFrame", "GetDoublewideFrame",
    "GetFullScreenFrame" },
  frames = { "LootFrame", "CharacterFrame", "SpellBookFrame", "TalentFrame",
    "QuestLogFrame", "FriendsFrame", "GossipFrame", "QuestFrame",
    "MerchantFrame", "ClassTrainerFrame", "TradeSkillFrame", "CraftFrame",
    "AuctionFrame", "MailFrame", "OpenMailFrame", "BankFrame", "TradeFrame",
    "MacroFrame", "InspectFrame", "TaxiFrame", "DressUpFrame", "ItemTextFrame",
    "PetStableFrame", "TabardFrame", "GuildRegistrarFrame", "PetitionFrame" },
  -- The client's pad cursor drives these well by itself.
  skip = { WorldMapFrame = true, GameMenuFrame = true },
}
U.padHost = H

-- Built once: both lists are read several times a second.
do
  local n
  for n = 1, 10 do table.insert(H.bars, "UnrealUIActionBar" .. n) end
  for n = 1, 12 do table.insert(H.frames, "ContainerFrame" .. n) end
end

local function Truthy(value)
  return value and value ~= 0 and true or false
end

local function Get(object, method, a)
  local fn = object and object[method]
  if type(fn) ~= "function" then return nil end
  local ok, value
  if a ~= nil then ok, value = pcall(fn, object, a) else ok, value = pcall(fn, object) end
  if ok then return value end
  return nil
end

function H.Shown(frame)
  return frame ~= nil and Truthy(Get(frame, "IsShown"))
end

function H.Visible(frame)
  return frame ~= nil and Truthy(Get(frame, "IsVisible"))
end

function H.ScreenHeight()
  local height = tonumber(U.UILayoutHeight())
  return height and height > 0 and height or 768
end

-- Round icons ----------------------------------------------------------------
--
-- What gamepadbar.lua takes from mobile/roundbuttons.lua (its header explains
-- both): the pieces of a round icon and the press burst.

H.roundButtons = { burst = {
  path = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\ui\\spell-alert-start",
  columns = 5, rows = 6, last = 15, cellTime = 0.7 / 30, ringShare = 0.61,
} }

function H.roundButtons.Rect(n, count, r)
  return r * math.sqrt(n / (count + 1)), r * math.sqrt((count + 1 - n) / (count + 1))
end

do
  local burst = H.roundButtons.burst

  function burst.Cell(st, index)
    local row = math.floor((index - 1) / burst.columns)
    local column = index - 1 - row * burst.columns
    st.tex:SetTexCoord(column / burst.columns, (column + 1) / burst.columns,
      row / burst.rows, (row + 1) / burst.rows)
    st.cell = index
  end

  function burst.Step(st)
    local index = math.floor((GetTime() - st.start) / burst.cellTime) + 1
    if index > burst.last then
      st.frame:Hide()
    elseif index ~= st.cell then
      burst.Cell(st, index)
    end
  end

  function burst.Play(st)
    local size = tonumber(Get(st.button, "GetWidth"))
    if not size or size <= 0 then return end
    if not st.frame then
      local frame = CreateFrame("Frame", nil, st.button)
      frame:Hide()
      frame:EnableMouse(false)
      frame:SetPoint("CENTER", st.button, "CENTER", 0, 0)
      st.tex = frame:CreateTexture(nil, "OVERLAY")
      st.tex:SetTexture(burst.path)
      st.tex:SetAllPoints(frame)
      frame:SetScript("OnUpdate", function() burst.Step(st) end)
      st.frame = frame
    end
    size = size * (st.share or 1) / burst.ringShare
    st.frame:SetWidth(size)
    st.frame:SetHeight(size)
    local level = tonumber(Get(st.button, "GetFrameLevel"))
    if level then st.frame:SetFrameLevel(level + 3) end
    st.start = GetTime()
    burst.Cell(st, 1)
    st.frame:Show()
  end
end

-- The bar --------------------------------------------------------------------

-- Unlike mobile's two halves at the screen's sides, one compact block at the
-- bottom centre (user 2026-12-28): the halves close in on the page numbers,
-- which sit under their middle, and the help line has a row of its own below.
-- `share`: of mobile's size.
H.share = 0.72

function H.PlaceBar(frame, bar)
  local height, s = H.ScreenHeight(), bar.scale
  -- Under the windows, as the bars it stands in for.
  frame:SetFrameStrata("LOW")
  bar.zoom = bar.zoom * H.share * height / 768
  frame:SetScale(bar.zoom)
  -- The glyphs over the page numbers keep the smallest side allowed (Forever
  -- units), so the row is spaced from it: LT, RT, RB, then LT and RT together.
  local side = height * 66 / 941 / bar.zoom
  local glyph = side / s
  local first = -(5 * glyph + 6) / 2 + glyph / 2
  bar.rowGlyph, bar.pairGap, bar.glyphUp = glyph, glyph, 9 + glyph / 2
  function bar.TabX(n)
    return first + (n - 1) * (glyph + 2) + (n == 4 and glyph / 2 or 0)
  end
  -- Its glyphs stay under D-pad Right and X, beside D-pad Down and A.
  bar.tabY = -10 - glyph / 2 - bar.glyphUp
  bar.margin = 8
  local down = bar.layout[2]
  local inner = (bar.reach.left + down.x + down.size / 2) * s
  frame:SetWidth(2 * (inner + bar.margin + 4) + (5 * glyph + 6) * s)
  bar.helpY = (bar.tabY - 10) * s - 4 - side / 2
  -- From the frame's bottom to the help line's (the frame's own height is what
  -- mobile gives it: 86).
  H.rest = math.ceil(4 + side / 2 - bar.helpY - 43 * s)
  frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, H.rest)
end

function H.BarMade(frame)
  if type(U.RegisterMover) ~= "function" then return end
  U.RegisterMover("gamepadbar", frame, {
    label = H.L("SET_GAMEPAD_BAR"),
    default = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = H.rest },
    visible = function() return H.gamepadBar.bound and true or false end,
    scalable = true,
  })
end

-- Page 1 follows the stance, as Bar 1 (modules/actionbar.lua ActivePage); the
-- other pages are the mobile client's: ten slots each, so a character has the
-- same shortcuts on both clients.
function H.PageSlot(page, index)
  if page == 1 then
    local read = U.G("GetBonusBarOffset")
    local ok, offset
    if type(read) == "function" then ok, offset = pcall(read) end
    offset = ok and tonumber(offset) or 0
    if offset > 0 then return (6 + offset - 1) * 12 + index end
  end
  return (page - 1) * 10 + index
end

function H.Unlocked()
  return type(U.IsUnlocked) == "function" and U.IsUnlocked() and true or false
end

-- Edit Mode is used with the mouse, which puts the bar away: shown there anyway.
function H.EditShow()
  local bar = H.gamepadBar
  local frame = bar.frame
  if not frame then return end
  local want = H.Unlocked() and bar.bound and true or false
  if want == H.Shown(frame) then return end
  if want then frame:Show() else frame:Hide() end
end

-- The bars it stands in for -----------------------------------------------------

-- The client draws its own main bar: Classic's native mode, or the action bar
-- module off.
function H.StockBar()
  local native = U.ActionBarUsesNativeMainMenuBar
  if type(native) == "function" and native() then return true end
  -- Hidden by us, it still is the client's.
  return U.G("UnrealUIActionBar1") == nil
    and (H.hidden.MainMenuBar ~= nil or H.Visible(U.G("ActionButton1")))
end

function H.HideBar(name)
  local frame = U.G(name)
  if not frame or not H.Shown(frame) then return end
  H.hidden[name] = frame
  pcall(frame.Hide, frame)
end

function H.HideBars()
  local n
  for n = 1, table.getn(H.bars) do H.HideBar(H.bars[n]) end
  if H.StockBar() then
    for n = 1, table.getn(H.stockBars) do H.HideBar(H.stockBars[n]) end
  end
end

function H.ShowBars()
  local name, frame
  for name, frame in pairs(H.hidden) do
    -- The pet may have gone meanwhile.
    local has = name == "PetActionBarFrame" and U.G("PetHasActionBar")
    local ok, pet = true, true
    if type(has) == "function" then ok, pet = pcall(has) end
    if not ok or Truthy(pet) then pcall(frame.Show, frame) end
  end
  H.hidden = {}
end

-- Often while the controller is used: a module may show its bar again.
function H.Tick()
  local bar = H.gamepadBar
  if not bar then return end
  if bar.active and not H.Unlocked() then
    H.HideBars()
  elseif next(H.hidden) then
    H.ShowBars()
  end
end

H.OnPadActive = H.Tick

-- Back and Start ----------------------------------------------------------------

H.padActions = {
  calls = { BAGS = { "OpenAllBags", "ToggleBackpack" }, WORLD_MAP = { "ToggleWorldMap" } },
}

function H.padActions.Open(label)
  local names = H.padActions.calls[label]
  local n
  for n = 1, table.getn(names or {}) do
    local fn = U.G(names[n])
    if type(fn) == "function" then
      pcall(fn)
      return
    end
  end
end

-- Start: the Game Menu, never over an interface (as mobile's Quick Menu).
function H.padActions.Menu(windows)
  local menu = U.G("GameMenuFrame")
  if not menu then return end
  local open = H.Visible(menu)
  if not open and windows and windows.AnyOpen() then return end
  local fn = U.G(open and "HideUIPanel" or "ShowUIPanel")
  if type(fn) == "function" then
    pcall(fn, menu)
  else
    pcall(U.G("ToggleGameMenu"))
  end
end

-- gamepadmenu.lua's text measure and screen height (mobile/quickactions.lua).
H.menuArt = { ScreenHeight = H.ScreenHeight }

function H.menuArt.Build()
  return true
end

function H.menuArt.FontRecord()
  if H.fontRecord then return H.fontRecord end
  local record = { path = "Fonts\\FRIZQT__.TTF", factor = 1 }
  pcall(function()
    local holder = CreateFrame("Frame", nil, UIParent)
    local sample = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sample:Hide()
    sample:SetText("Game Menu")
    local path, base = sample:GetFont()
    base = tonumber(base)
    if type(path) == "string" and path ~= "" then record.path = path end
    if not base or base <= 0 then return end
    local before = tonumber(sample:GetStringWidth()) or 0
    sample:SetFont(record.path, base * 2)
    local after = tonumber(sample:GetStringWidth()) or 0
    if before > 0 and after > before * 1.05 then record.factor = before * 2 / after end
  end)
  H.fontRecord = record
  return record
end

-- Windows (windowpad.lua) -----------------------------------------------------------

function H.PadSkip(frame)
  local name = Get(frame, "GetName")
  return type(name) == "string" and H.skip[name] or false
end

-- Every client window that may be open, to `add(list, frame)`, which keeps the
-- visible ones.
function H.PadWindows(add, list)
  local n
  for n = 1, table.getn(H.panels) do
    local read = U.G(H.panels[n])
    if type(read) == "function" then
      local ok, frame = pcall(read)
      if ok and type(frame) == "table" then add(list, frame) end
    end
  end
  for n = 1, table.getn(H.frames) do add(list, U.G(H.frames[n])) end
end

-- LB / RB: the client's tabs are named "...Tab1", "...TabButton1". With two sets
-- on screen (Friends) the focus's own, else the lowest. The selected tab is the
-- disabled one. The Spellbook's side tabs are not pages: the D-pad has them.
function H.PadTabs(items, focus)
  local sets, last, own = {}, nil, nil
  local n
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    local name = Get(frame, "GetName")
    local base
    if type(name) == "string" and not string.find(name, "SkillLineTab", 1, true) then
      local _, _, found = string.find(name, "^(.*Tab)%d+$")
      if not found then _, _, found = string.find(name, "^(.*TabButton)%d+$") end
      base = found
    end
    if base then
      if not sets[base] then sets[base] = {} end
      table.insert(sets[base], frame)
      last = base
      if frame == focus then own = base end
    end
  end
  local tabs = sets[own or last or ""] or {}
  table.sort(tabs, function(a, b)
    return (tonumber(Get(a, "GetLeft")) or 0) < (tonumber(Get(b, "GetLeft")) or 0)
  end)
  local selected
  for n = 1, table.getn(tabs) do
    if not Truthy(Get(tabs[n], "IsEnabled")) then selected = n end
  end
  return tabs, selected
end

-- X on an element without a shortcut of its own: a right click (use, equip,
-- sell). Buttons only.
function H.PadUse(frame)
  if not frame or not Truthy(Get(frame, "IsObjectType", "Button")) then return end
  if not Truthy(Get(frame, "IsEnabled")) then return end
  local windows = H.windowPad
  windows.Run(frame, "OnClick", "RightButton")
  windows.scanned = 0
end

-- Scroll areas ------------------------------------------------------------------------
--
-- The client's ScrollFrames as mobile/scroll.lua scrollers (spec.over, .pixels,
-- .get, clip, Move), found while windowpad.lua walks a window. One with a
-- scrollbar is moved through it: a list drawn row by row (FauxScrollFrame)
-- follows nothing else.

H.scroll = { all = {}, known = {}, settle = 0.3 }

function H.scroll.Reset()
  while table.getn(H.scroll.all) > 0 do table.remove(H.scroll.all) end
end

-- Offset, highest offset and step of `s`, in the frame's units.
function H.scroll.Read(s)
  local bar = s.bar
  if bar and H.Shown(bar) then
    local value = tonumber(Get(bar, "GetValue")) or 0
    local ok, low, high = pcall(bar.GetMinMaxValues, bar)
    low, high = ok and tonumber(low) or 0, ok and tonumber(high) or 0
    s.low = low
    return value - low, high - low, tonumber(Get(bar, "GetValueStep")) or 0
  end
  return tonumber(Get(s.clip, "GetVerticalScroll")) or 0,
    tonumber(Get(s.clip, "GetVerticalScrollRange")) or 0, 0
end

-- A stepped bar rounds a small push away: what was asked for is kept until it
-- adds up to a step.
function H.scroll.At(s)
  local now, _, step = H.scroll.Read(s)
  if s.want and GetTime() - s.wantAt < H.scroll.settle
      and math.abs(s.want - now) <= math.max(step, 1) then
    return s.want
  end
  return now
end

function H.scroll.Move(s, offset)
  local _, range = H.scroll.Read(s)
  local before = H.scroll.At(s)
  offset = math.max(0, math.min(range, tonumber(offset) or 0))
  if math.abs(offset - before) < 0.01 then return false end
  s.want, s.wantAt = offset, GetTime()
  if s.bar and H.Shown(s.bar) then
    pcall(s.bar.SetValue, s.bar, offset + (s.low or 0))
  else
    pcall(s.clip.SetVerticalScroll, s.clip, offset)
  end
  return true
end

function H.scroll.New(frame)
  local s = { clip = frame, Move = H.scroll.Move }
  local name = Get(frame, "GetName")
  if type(name) == "string" then s.bar = U.G(name .. "ScrollBar") end
  s.spec = {
    over = function(x, y)
      local rect = H.dialogPad.Rect(frame)
      return rect ~= nil and math.abs(x - rect.x) <= rect.w / 2
        and math.abs(y - rect.y) <= rect.h / 2
    end,
    pixels = function() return frame:GetEffectiveScale() end,
    get = function() return H.scroll.At(s) end,
  }
  return s
end

function H.scroll.Note(frame)
  local s = H.scroll.known[frame]
  if not s then
    s = H.scroll.New(frame)
    H.scroll.known[frame] = s
  end
  local _, range = H.scroll.Read(s)
  if range > 0.5 then table.insert(H.scroll.all, s) end
end

-- Settings page ---------------------------------------------------------------------

-- One choice of a row: `value`, and its words or the glyphs of its buttons.
-- Controller buttons are drawn, never written (rules/unreal-ui-gamepad.md).
function H.ChoiceButton(parent, name, option, onPick)
  local bar = H.gamepadBar
  local side = bar.GlyphSide(parent)
  local count = option.glyphs and table.getn(option.glyphs) or 0
  local width = option.width or 110
  if count > 0 then width = count * side + (count - 1) * 4 + 16 end
  local button = U.CreateButton(parent, {
    name = name, text = option.text or "", width = width,
    height = option.height or 24, onClick = function() onPick(option.value) end,
  })
  button.uuiWidth, button.uuiGlyphs = width, {}
  local n
  for n = 1, count do
    local tex = button:CreateTexture(nil, "OVERLAY")
    tex:SetWidth(side)
    tex:SetHeight(side)
    tex:SetPoint("LEFT", button, "LEFT", 8 + (n - 1) * (side + 4), 0)
    button.uuiGlyphs[n] = tex
  end
  return button
end

-- A titled row of choices at `y`; returns its refresh.
function H.ChoiceRow(parent, widgets, spec, y)
  local media = U.media
  local function Label(text, color, below)
    local label = U.CreateSettingsLabel(parent, {
      size = media.fontSize.small, color = color,
      inherits = "GameFontNormalSmall", justify = "LEFT",
    })
    if not label then return end
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, below)
    label:SetText(text)
    table.insert(widgets, label)
  end
  Label(spec.title, media.color.text, y)
  local buttons, x = {}, 0
  local function Refresh()
    local value = spec.get()
    local n, i
    for n = 1, table.getn(spec.options) do
      local on = spec.options[n].value == value
      local color = on and media.color.accent or media.color.border
      U.SetBorderColor(buttons[n], media.Unpack(color))
      for i = 1, table.getn(buttons[n].uuiGlyphs) do
        H.gamepadBar.Glyph(buttons[n].uuiGlyphs[i], spec.options[n].glyphs[i])
        buttons[n].uuiGlyphs[i]:SetVertexColor(on and 1 or 0.55, on and 1 or 0.55,
          on and 1 or 0.55)
      end
    end
  end
  local function Pick(value)
    spec.set(value)
    if H.RefreshPage then H.RefreshPage() end
  end
  local n
  for n = 1, table.getn(spec.options) do
    local option = spec.options[n]
    option.height = spec.height
    buttons[n] = H.ChoiceButton(parent, spec.name .. n, option, Pick)
    buttons[n]:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 20)
    x = x + buttons[n].uuiWidth + 6
    table.insert(widgets, buttons[n])
    -- The choice in force keeps its edge after a hover.
    local leave = buttons[n]:GetScript("OnLeave")
    buttons[n]:SetScript("OnLeave", function(...)
      if leave then leave(...) end
      Refresh()
    end)
  end
  Label(spec.hint, media.color.textDim, y - 20 - spec.height - 6)
  return Refresh
end

function H.BuildSettings(parent)
  local media, bar, binds = U.media, H.gamepadBar, H.gamepadBinds
  local L = H.L
  local widgets = {}
  table.insert(widgets, U.CreateSectionHeader(parent, {
    text = L("SET_PC_PAD_TAB"), width = U.SETTINGS_PAGE_WIDTH, y = -4,
  }))
  local on = U.CreateCheckbox(parent, {
    name = "UnrealUIGamepadBarCheck",
    text = L("SET_GAMEPAD_BAR"),
    value = bar.Enabled(),
    onChange = function(value) bar.SetEnabled(value) end,
  })
  on.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
  table.insert(widgets, on)
  local hint = U.CreateSettingsLabel(parent, {
    size = media.fontSize.small, color = media.color.textDim,
    inherits = "GameFontNormalSmall", justify = "LEFT",
  })
  if hint then
    U.AnchorSettingsDescription(hint, on.box)
    hint:SetText(L("SET_PC_PAD_HINT"))
    table.insert(widgets, hint)
  end

  local side = math.ceil(bar.GlyphSide(parent))
  local rows = {
    { name = "UnrealUIGamepadGlyphs", height = 24,
      title = L("SET_PAD_GLYPHS"), hint = L("SET_PAD_GLYPHS_HINT"),
      options = {
        { value = "auto", text = L("SET_PAD_GLYPHS_AUTO") },
        { value = "playstation", text = "PlayStation" },
        { value = "xbox", text = "Xbox" },
        { value = "switch", text = "Nintendo Switch" },
      },
      get = function() return bar.GlyphStyle() or "auto" end,
      set = function(value) bar.SetGlyphStyle(value) end },
    { name = "UnrealUIGamepadStick", height = 24,
      title = L("SET_PAD_STICK"), hint = L("SET_PC_PAD_STICK_HINT"),
      options = {
        { value = "keys", text = L("SET_PAD_STICK_KEYS") },
        { value = "free", text = L("SET_PAD_STICK_FREE") },
      },
      get = function() return binds.StickFree() and "free" or "keys" end,
      set = function(value) binds.SetStickFree(value == "free") end },
    { name = "UnrealUIGamepadMain", height = side + 8,
      title = L("SET_PAD_MAIN"), hint = L("SET_PAD_MAIN_HINT"),
      options = {
        { value = "main", text = L("SET_PAD_MAIN_NONE"), width = 72 },
        { value = "LT", glyphs = { "LT" } },
        { value = "RT", glyphs = { "RT" } },
        { value = "RB", glyphs = { "RB" } },
        { value = "LT+RT", glyphs = { "LT", "RT" } },
      },
      get = function() return bar.MainPage() or "main" end,
      set = function(value) bar.SetMainPage(value ~= "main" and value or nil) end },
  }
  local refresh, y = {}, -130
  local n
  for n = 1, table.getn(rows) do
    refresh[n] = H.ChoiceRow(parent, widgets, rows[n], y)
    y = y - rows[n].height - 80
  end
  H.RefreshPage = function()
    on.SetValue(bar.Enabled())
    local i
    for i = 1, table.getn(refresh) do refresh[i]() end
  end
  return widgets, H.RefreshPage
end

-- Module ----------------------------------------------------------------------------

function H:OnInit()
  if H.gamepadBar and type(U.RegisterSettingsTab) == "function" then
    U.RegisterSettingsTab("gamepad", H.L("SET_PC_PAD_TAB"), H.BuildSettings)
  end
end

function H:OnEnable()
  U.RegisterUpdate("gamepad.host", H.period, H.Tick)
end

U.RegisterModule("gamepadhost", H)
