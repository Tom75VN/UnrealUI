-- unrealUI :: mobile/macro.lua
--
-- Mobile client: the client's "Create Macros" window redrawn in the journal
-- style (user request 2026-12-09): tabs and the 18 slots on the left, the
-- chosen macro on the right, and a name-and-icon page with a finger-scrolled
-- icon grid. "Add to action bar" is the bag items' way (barpicker.lua): the
-- window closes, the player taps a HUD slot, and the window comes back.
--
-- The client keeps the window and its logic (emulator frame dump 2026-12-09,
-- Interface/AddOnsMobile/Blizzard_MacroUI): our screens are children of
-- MacroFrame and MacroPopupFrame that cover the native widgets, and a tap runs
-- the native button's Click. MacroFrame.selectedMacro / macroBase and
-- MacroPopupFrame.mode / selectedIcon are read; selectedIcon is written.
-- The two EditBoxes stay the client's own (its text saving and phone keyboard
-- work with them), moved and raised into our boxes. MacroFrame hides the HUD,
-- hence the close before picking a slot.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end
local Client = QJ.Client

local MC = {
  NAME = "UnrealUIMobileMacro",
  SLOTS = 18, COLUMNS = 6, BODY_LETTERS = 255,
  SYNC = 0.2,
  WAIT = 2,        -- seconds for the HUD to return before giving up
  -- icon: the client's art is a round disc, drawn to fill the ring.
  EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, icon = 96 },
  RING = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\spellbook-header-emblem",
  EMBLEM_ICON = "Interface\\MacroFrame\\MacroFrame-Icon",
  WHITE = "Interface\\BUTTONS\\WHITE8X8",
  -- Design units (Client.MOBILE_JOURNAL: 941-high screen).
  SPEC = {
    LEFT_WIDTH = 760, PAD = 18,
    TAB_HEIGHT = 62, TAB_GAP = 14, TAB_SIZE = 28,
    GRID_TOP = 100, CELL_HEIGHT = 180, ICON = 100, LABEL_SIZE = 22, COUNT_SIZE = 24,
    BUTTON_HEIGHT = 84, BUTTON_SIZE = 32,
    MARK = 10,         -- room round the picker's icons for the chosen one's brackets
    DETAIL_ICON = 110, DETAIL_X = 30, NAME_SIZE = 38,
    ACTION_HEIGHT = 70, ACTION_SIZE = 27, EDIT_WIDTH = 300, BAR_WIDTH = 370,
    HEADING_Y = 190, HEADING_SIZE = 32,
    EDITOR_TOP = 228, EDITOR_PAD = 20, DELETE_WIDTH = 280,
    EMPTY_SIZE = 30,
    -- Name-and-icon page. Field and buttons on top: the keyboard covers the
    -- lower half.
    FIELD_TOP = 114, FIELD_HEIGHT = 74, FIELD_LABEL = 130, FIELD_WIDTH = 760,
    PICK_BUTTON = 240, ICONS_TOP = 204, PICK_ICON = 100, PICK_PITCH = 122,
  },
  slots = {}, tabs = {}, errors = 0,
}
M.macro = MC

-- Helpers ------------------------------------------------------------------------

function MC.G(name)
  return getglobal(name)
end

function MC.Read(object, method)
  local fn = object and object[method]
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, object)
  if ok then return value end
  return nil
end

function MC.Run(name, a, b, c)
  local fn = MC.G(name)
  if type(fn) ~= "function" then return false end
  local ok, r1, r2 = pcall(fn, a, b, c)
  return ok, r1, r2
end

-- The client's own button, though it is covered by our screen.
function MC.Native(name)
  local button = MC.G(name)
  if button then pcall(button.Click, button) end
end

function MC.Info(index)
  if not index then return nil end
  local ok, name, texture, body = pcall(GetMacroInfo, index)
  if not ok or not name then return nil end
  return name, texture, body
end

function MC.Base()
  local frame = MC.G("MacroFrame")
  return frame and tonumber(frame.macroBase) or 0
end

-- The chosen macro of the shown tab, or nil.
function MC.Selected()
  local frame = MC.G("MacroFrame")
  local index = frame and tonumber(frame.selectedMacro)
  local base = MC.Base()
  if not index or index <= base or index > base + MC.SLOTS or not MC.Info(index) then return nil end
  return index
end

function MC.Typed(name)
  local text = MC.Read(MC.G(name), "GetText")
  return type(text) == "string" and text or ""
end

function MC.Notice(key, r, g, b)
  local frame = MC.G("UIErrorsFrame")
  if frame then pcall(frame.AddMessage, frame, M.L(key), r, g, b, 1) end
end

function MC.Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

function MC.S(value)
  return value * (MC.s or 1)
end

function MC.At(object, relative, x, y, width, height)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", relative, "TOPLEFT", MC.S(x), -MC.S(y))
  if width or height then
    Client.SetObjectSize(object, width and MC.S(width) or nil, height and MC.S(height) or nil)
  end
end

function MC.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint, MC.S(x or 0), MC.S(y or 0))
  end
end

function MC.Fit(label, text, size, limit, color)
  if not label then return end
  Client.SizeMobileJournalLabel(label, MC.S(size))
  Client.FitMobileJournalLabel(label, text, MC.S(limit))
  if color then Client.SetMapDrawerColor(label, color) end
end

function MC.Show(object, shown)
  if not object then return end
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

function MC.Texture(owner, layer, path)
  local texture = owner:CreateTexture(nil, layer or "ARTWORK")
  if path then texture:SetTexture(path) end
  return texture
end

function MC.Guard(fn, a, b)
  local ok, message = pcall(fn, a, b)
  if ok then return end
  MC.errors = MC.errors + 1
  MC.lastError = tostring(message)
  if type(UnrealUIDiagDB) == "table" then
    UnrealUIDiagDB.mobileMacro = { errors = MC.errors, lastError = MC.lastError }
  end
end

function MC.Button(name, parent, onTap)
  return Client.CreateMapDrawerButton(MC.NAME .. name, parent, nil, function(button)
    MC.Guard(onTap, button)
  end)
end

function MC.Faced(name, parent, family, onTap)
  local button = MC.Button(name, parent, onTap)
  button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
  button.label = Client.AddMobileJournalLabel(button, "GameFontNormal")
  -- Dark text on the gold face: no shadow.
  if family == "Button_Gold" then Client.ClearMobileJournalLabelShadow(button.label) end
  return button
end

function MC.LayFaced(button, relative, x, y, width, height)
  MC.At(button, relative, x, y, width, height)
  Client.PlaceMobileJournalSlices(button.slices, button, MC.S(height))
  MC.Pin(button.label, "CENTER", button, "CENTER", 0, 0)
  button.uuiWidth, button.uuiHeight = width, height
end

-- `color` nil: the family's own text colour; `off` greys it out.
function MC.DrawFaced(button, family, text, size, off, color)
  if off then family = "Button_Dark" end
  if Client.SetMobileJournalSlicesFamily(button.slices, family) then
    Client.PlaceMobileJournalSlices(button.slices, button, MC.S(button.uuiHeight))
  end
  button.uuiOff = off
  color = off and MC.Color("muted") or color
    or MC.Color(family == "Button_Gold" and "dark" or "cream")
  MC.Fit(button.label, text, size, button.uuiWidth - 30, color)
end

-- The chosen icon wears the Spellbook's gold corner brackets (spellbook.lua
-- SB.BRACKETS and BracketFrame): they snap in, then breathe and glint.
MC.BRACKET_SHARE = 1.28   -- bracket art side / icon side: corners just outside

function MC.AnimateBrackets(set)
  local SB = M.spellbook
  local b, t = SB.BRACKETS, GetTime() - set.start
  local c
  for c = 1, 4 do
    local corner, quarter = set.corners[c], b.corners[c]
    local out, alpha, glow = SB:BracketFrame(b, c, t, set.rest)
    if corner.out ~= out or corner.rest ~= set.rest then
      corner.out, corner.rest = out, set.rest
      local x, y = quarter[6] * out, quarter[7] * out
      Client.PlaceMapDrawerObject(corner.art, quarter[5], set.holder, "CENTER", x, y)
      Client.PlaceMapDrawerObject(corner.glow, quarter[5], set.holder, "CENTER", x, y)
    end
    corner.art:SetAlpha(alpha)
    corner.glow:SetAlpha(glow * alpha)
  end
end

function MC.NewBrackets(button)
  local SB = M.spellbook
  local set = { holder = CreateFrame("Frame", nil, button), corners = {} }
  set.holder:Hide()
  set.holder:SetFrameLevel(button:GetFrameLevel() + 5)
  local c
  for c = 1, 4 do
    local quarter = SB.BRACKETS.corners[c]
    local corner = { art = MC.Texture(set.holder, "ARTWORK", SB.ART.brackets),
      glow = MC.Texture(set.holder, "OVERLAY", SB.ART.brackets) }
    corner.art:SetTexCoord(quarter[1], quarter[2], quarter[3], quarter[4])
    corner.glow:SetTexCoord(quarter[1], quarter[2], quarter[3], quarter[4])
    corner.glow:SetBlendMode("ADD")
    set.corners[c] = corner
  end
  set.holder:SetScript("OnUpdate", function() MC.Guard(MC.AnimateBrackets, set) end)
  return set
end

-- `target` is a frame the icon's size; the brackets are made the first time
-- `button` is chosen, and snap in each time it becomes the chosen one.
function MC.Mark(button, target, on)
  local set = button.brackets
  if not on then
    if set then
      set.holder:Hide()
      set.start = nil
    end
    return
  end
  if not (M.spellbook and M.spellbook.BRACKETS) then return end
  if not set then
    set = MC.NewBrackets(button)
    button.brackets = set
  end
  local side = target:GetWidth()
  set.rest = side * MC.BRACKET_SHARE
  set.holder:ClearAllPoints()
  set.holder:SetPoint("CENTER", target, "CENTER", 0, 0)
  set.holder:SetWidth(side)
  set.holder:SetHeight(side)
  local c
  for c = 1, 4 do
    Client.SetObjectSize(set.corners[c].art, set.rest / 2, set.rest / 2)
    Client.SetObjectSize(set.corners[c].glow, set.rest / 2, set.rest / 2)
  end
  set.start = set.start or GetTime()
  set.holder:Show()
  MC.AnimateBrackets(set)
end

-- A fullscreen page under `parent`: fill, header with emblem, title and close.
function MC.Page(name, parent, strata, onClose)
  local page = { root = CreateFrame("Frame", MC.NAME .. name, parent) }
  local root = page.root
  root:SetAllPoints(UIParent)
  root:SetFrameStrata(strata)
  root:SetFrameLevel(20)
  root:EnableMouse(true)
  page.fill = Client.AddMobileJournalArt(root, "BACKGROUND", "List_Tile")
  page.header = Client.AddMobileJournalArt(root, "ARTWORK", "Header_Background")
  local e = MC.EMBLEM
  page.ring = MC.Texture(root, "OVERLAY", MC.RING)
  page.ring:SetTexCoord(0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  local holder = Client.CreateMobileJournalPanel(MC.NAME .. name .. "Emblem", root, 2)
  page.emblem = MC.Texture(holder, "OVERLAY", MC.EMBLEM_ICON)
  page.title = Client.AddMobileJournalLabel(root, "GameFontNormalLarge")
  page.close = MC.Button(name .. "Close", root, onClose)
  page.close.art = Client.AddMobileJournalArt(page.close, "ARTWORK", "Close")
  page.close.art:SetAllPoints(page.close)
  return page
end

function MC.LayPage(page, title)
  local J, e, root = Client.MOBILE_JOURNAL, MC.EMBLEM, page.root
  page.fill:ClearAllPoints()
  page.fill:SetAllPoints(root)
  MC.At(page.header, root, 0, 0, MC.W, J.HEADER_HEIGHT)
  MC.At(page.ring, root, J.EMBLEM_X, J.EMBLEM_Y, e.box[1], e.box[2])
  MC.At(page.emblem, root, J.EMBLEM_X + e.centre[1] - e.icon / 2,
    J.EMBLEM_Y + e.centre[2] - e.icon / 2, e.icon, e.icon)
  MC.Pin(page.title, "LEFT", root, "TOPLEFT", J.TITLE_X, -J.HEADER_HEIGHT / 2)
  MC.Fit(page.title, title, J.TITLE_SIZE, 700, MC.Color("heading"))
  MC.At(page.close, root, MC.W - J.CLOSE_RIGHT - J.CLOSE_WIDTH, J.CLOSE_TOP,
    J.CLOSE_WIDTH, J.CLOSE_HEIGHT)
end

function MC.Scale()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then return false end
  MC.s, MC.W, MC.H = s, W, H
  return true
end

-- Native widgets ------------------------------------------------------------------

-- Puts a native widget at `x`, `y` of `holder`, above our screen.
function MC.Hold(name, holder, strata, level, x, y, width, height)
  local frame = MC.G(name)
  if not frame then return end
  pcall(frame.SetFrameStrata, frame, strata)
  pcall(frame.SetFrameLevel, frame, level)
  if holder then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
  end
  if width then frame:SetWidth(width) end
  if height then frame:SetHeight(height) end
end

-- The client lays its window out again when it opens, so this is repeated.
function MC.HoldEditor()
  if not MC.editor or not MC.editorWidth then return end
  local pad = MC.S(MC.SPEC.EDITOR_PAD)
  local width, height = MC.S(MC.editorWidth) - pad * 2, MC.S(MC.editorHeight) - pad * 2
  local level = MC.editor:GetFrameLevel() + 4
  MC.Hold("MacroFrameScrollFrame", MC.editor, "HIGH", level, pad, pad, width, height)
  MC.Hold("MacroFrameText", nil, "HIGH", level + 1, 0, 0, width)
  MC.Hold("MacroFrameTextButton", MC.editor, "HIGH", level, pad, pad, width, height)
  -- The pad glow wraps the drawn field, not the inset client widgets.
  local text, button = MC.G("MacroFrameText"), MC.G("MacroFrameTextButton")
  if text then text.uuiPadArt = MC.editor end
  if button then button.uuiPadArt = MC.editor end
  -- A focused box takes its own taps; the button over it only gives focus.
  local scroll = MC.G("MacroFrameScrollFrame")
  if scroll then pcall(scroll.UpdateScrollChildRect, scroll) end
end

-- The name box's own chrome would draw over our field.
function MC.HoldName()
  local box = MC.G("MacroPopupEditBox")
  if not box or not MC.field then return end
  local height = MC.S(MC.SPEC.FIELD_HEIGHT - 8)
  MC.Hold("MacroPopupEditBox", MC.field, "FULLSCREEN_DIALOG", MC.field:GetFrameLevel() + 4,
    MC.S(14), MC.S(4), MC.S(MC.SPEC.FIELD_WIDTH - 28), height)
  box.uuiPadArt = MC.field
  local regions = { box:GetRegions() }
  local n
  for n = 1, table.getn(regions) do
    local region = regions[n]
    if MC.Read(region, "GetObjectType") == "Texture" and MC.Read(region, "IsShown") then
      region:Hide()
    end
  end
end

-- Actions -------------------------------------------------------------------------

function MC.Close()
  MC.Native("MacroExitButton")
  local frame = MC.G("MacroFrame")
  if MC.Read(frame, "IsShown") then MC.Run("HideUIPanel", frame) end
end

function MC.Reopen()
  if MC.Run("MacroFrame_Show") then return end
  MC.Run("ShowUIPanel", MC.G("MacroFrame"))
end

function MC.Unfocus()
  local box = MC.G("MacroFrameText")
  if box then pcall(box.ClearFocus, box) end
end

function MC.Save()
  MC.Run("MacroFrame_SaveMacro")
  MC.Unfocus()
end

function MC.TapSlot(button)
  if not button.uuiFilled then return end
  MC.Native("MacroButton" .. button.uuiSlot)
  MC.Draw()
end

function MC.TapTab(button)
  MC.Native("MacroFrameTab" .. button.uuiTab)
  MC.Draw()
end

function MC.TapNew(button)
  if button.uuiOff then return end
  MC.Unfocus()
  MC.Native("MacroNewButton")
end

function MC.TapEdit()
  if not MC.Selected() then return end
  MC.Unfocus()
  MC.Native("MacroEditButton")
end

function MC.TapDelete()
  local index = MC.Selected()
  local bw = M.bags
  if not index or not bw then return end
  MC.Unfocus()
  local name = MC.Info(index)
  -- The popup formats its text: a "%" in the name must be doubled.
  local text = string.gsub(string.format(M.L("MOBILE_MACRO_DELETE_CONFIRM"), name) .. "\n" ..
                           M.L("COMMON_CANNOT_BE_UNDONE"), "%%", "%%%%")
  bw.Confirm("UNREALUI_MOBILE_MACRO_DELETE", text, M.L("COMMON_DELETE"), function()
    -- The choice may have changed while the question was open.
    if MC.Selected() ~= index or MC.Info(index) ~= name then return end
    MC.Native("MacroDeleteButton")
    MC.Draw()
  end)
end

-- The window closes so the HUD returns, then the slot is picked.
function MC.TapToBar()
  local index = MC.Selected()
  if not index or not M.barPicker then return end
  MC.Save()
  local name, texture = MC.Info(index)
  -- The controller's screen lies over this one and needs no HUD.
  if M.padAssign and M.padAssign.Wanted() then
    local pick = { index = index, name = name }
    M.padAssign.Start({ texture = texture, name = name, what = { macro = name },
      onPick = function(action) MC.Place(pick, action) end })
    return
  end
  MC.pick = { index = index, name = name, texture = texture, at = GetTime() }
  MC.Close()
  MC.waiter:Show()
end

-- The controller's Y (padassign.lua): the macro in focus, else the chosen one.
function MC.PadSubject(frame)
  if not MC.page or not M.dialogPad.Under(frame, MC.page.root) then return nil end
  local picked = frame.uuiSlot and frame.uuiFilled
  if not picked and not MC.Selected() then return nil end
  return function()
    if picked then MC.TapSlot(frame) end
    MC.TapToBar()
  end
end

function MC.Place(pick, action)
  if MC.Info(pick.index) ~= pick.name or M.CursorHasItem() then return end
  M.CallGlobal("ClearCursor")
  M.CallGlobal("PickupMacro", pick.index)
  M.CallGlobal("PlaceAction", action)
  M.CallGlobal("ClearCursor")
  local ok, has = M.CallGlobal("HasAction", action)
  if ok and has then MC.Notice("BAGS_DETAIL_ADDED_TO_BAR", 1, 0.82, 0) end
end

function MC.Wait()
  local pick = MC.pick
  if not pick then
    MC.waiter:Hide()
    return
  end
  -- The picker draws with the Inventory window's scale and helpers.
  local bw, extra = M.bags, M.hudExtra
  if bw and not bw.built then pcall(bw.Build) end
  local started = extra and extra.HudVisible() and M.barPicker.Start({
    texture = pick.texture, link = pick.name,
    onPick = function(action) MC.Place(pick, action) end,
    onStop = function() MC.Reopen() end,
  })
  if not started and GetTime() - pick.at < MC.WAIT then return end
  MC.pick = nil
  MC.waiter:Hide()
  if not started then
    MC.Notice("BAGS_DETAIL_BAR_HIDDEN", 1, 0.1, 0.1)
    MC.Reopen()
  end
end

-- The main window ------------------------------------------------------------------

function MC.BuildSlot(n)
  local button = MC.Button("Slot" .. n, MC.left, MC.TapSlot)
  button.uuiSlot = n
  button.back = MC.Texture(button, "BACKGROUND", MC.WHITE)
  button.back:SetVertexColor(0, 0, 0, 0.45)
  button.framed = M.spellbook:FramedIcon(button)
  button.spot = CreateFrame("Frame", nil, button)   -- the icon's square
  button.label = Client.AddMobileJournalLabel(button, "GameFontNormal")
  return button
end

function MC.BuildWindow(native)
  local page = MC.Page("Window", native, "HIGH", function() MC.Close() end)
  local root = page.root
  MC.page = page
  MC.left = Client.CreateMobileJournalPanel(MC.NAME .. "Left", root, 1)
  MC.right = Client.CreateMobileJournalPanel(MC.NAME .. "Right", root, 1)
  MC.leftFrame = Client.BuildMobileJournalFrame(MC.left, "BORDER", "Content_Tile")
  MC.rightFrame = Client.BuildMobileJournalFrame(MC.right, "BORDER", "Content_Tile")
  local n
  for n = 1, 2 do
    MC.tabs[n] = MC.Faced("Tab" .. n, MC.left, "Tab_Normal", MC.TapTab)
    MC.tabs[n].uuiTab = n
  end
  for n = 1, MC.SLOTS do MC.slots[n] = MC.BuildSlot(n) end
  MC.count = Client.AddMobileJournalLabel(MC.left, "GameFontHighlight")
  MC.new = MC.Faced("New", MC.left, "Button_Gold", MC.TapNew)

  -- Everything about the chosen macro, hidden with none.
  local detail = Client.CreateMobileJournalPanel(MC.NAME .. "Detail", MC.right, 1)
  MC.detail = detail
  MC.icon = M.spellbook:FramedIcon(detail)
  MC.title = Client.AddMobileJournalLabel(detail, "GameFontNormalLarge")
  MC.edit = MC.Faced("Edit", detail, "Button_Dark", MC.TapEdit)
  MC.toBar = MC.Faced("ToBar", detail, "Button_Gold", MC.TapToBar)
  MC.heading = Client.AddMobileJournalLabel(detail, "GameFontNormal")
  MC.letters = Client.AddMobileJournalLabel(detail, "GameFontHighlight")
  MC.editor = Client.CreateMobileJournalPanel(MC.NAME .. "Editor", detail, 1)
  MC.editorFrame = Client.BuildMobileJournalFrame(MC.editor, "BORDER", "List_Tile")
  MC.delete = MC.Faced("Delete", detail, "Button_Dark", MC.TapDelete)
  MC.empty = Client.AddMobileJournalLabel(MC.right, "GameFontHighlight")

  root:SetScript("OnShow", function() MC.Guard(MC.OnShow) end)
  root:SetScript("OnHide", function() MC.Unfocus() end)
  root:SetScript("OnUpdate", function() MC.Guard(MC.OnUpdate) end)
end

function MC.LayoutWindow()
  if not MC.Scale() then return end
  local J, spec, root = Client.MOBILE_JOURNAL, MC.SPEC, MC.page.root
  local unit = MC.S(J.FRAME_UNIT)
  MC.LayPage(MC.page, M.L("MOBILE_MACRO_TITLE"))
  local top = J.PANEL_TOP
  local height = MC.H - J.PANEL_BOTTOM - top
  local leftWidth = spec.LEFT_WIDTH
  local rightX = J.MARGIN + leftWidth + J.GUTTER
  local rightWidth = MC.W - J.MARGIN - rightX
  MC.At(MC.left, root, J.MARGIN, top, leftWidth, height)
  MC.At(MC.right, root, rightX, top, rightWidth, height)
  Client.LayMobileJournalFrame(MC.leftFrame, MC.left, unit)
  Client.LayMobileJournalFrame(MC.rightFrame, MC.right, unit)

  local pad = spec.PAD
  local tab = (leftWidth - pad * 2 - spec.TAB_GAP) / 2
  local n
  for n = 1, 2 do
    MC.LayFaced(MC.tabs[n], MC.left, pad + (n - 1) * (tab + spec.TAB_GAP), pad, tab, spec.TAB_HEIGHT)
  end
  local cell = (leftWidth - pad * 2) / MC.COLUMNS
  MC.cell = cell
  local x = (cell - spec.ICON) / 2
  for n = 1, MC.SLOTS do
    local button = MC.slots[n]
    local row = math.floor((n - 1) / MC.COLUMNS)
    local column = n - 1 - row * MC.COLUMNS
    MC.At(button, MC.left, pad + column * cell, spec.GRID_TOP + row * spec.CELL_HEIGHT,
      cell, spec.CELL_HEIGHT - 10)
    MC.At(button.back, button, x, 8, spec.ICON, spec.ICON)
    M.spellbook:PlaceFramedIcon(button.framed, button, x, 8, spec.ICON, MC.s)
    MC.At(button.spot, button, x, 8, spec.ICON, spec.ICON)
    MC.Pin(button.label, "TOP", button, "TOP", 0, -(spec.ICON + 28))
  end
  local buttonTop = height - pad - spec.BUTTON_HEIGHT
  MC.Pin(MC.count, "BOTTOM", MC.left, "TOPLEFT", leftWidth / 2, -(buttonTop - 14))
  MC.LayFaced(MC.new, MC.left, pad, buttonTop, leftWidth - pad * 2, spec.BUTTON_HEIGHT)

  MC.At(MC.detail, MC.right, 0, 0, rightWidth, height)
  local dx = spec.DETAIL_X
  M.spellbook:PlaceFramedIcon(MC.icon, MC.detail, dx, 30, spec.DETAIL_ICON, MC.s)
  local textX = dx + spec.DETAIL_ICON + 30
  MC.nameRoom = rightWidth - textX - dx
  MC.At(MC.title, MC.detail, textX, 28)
  local editWidth = spec.EDIT_WIDTH
  local barWidth = math.min(spec.BAR_WIDTH, MC.nameRoom - editWidth - 16)
  MC.LayFaced(MC.edit, MC.detail, textX, 80, editWidth, spec.ACTION_HEIGHT)
  MC.LayFaced(MC.toBar, MC.detail, textX + editWidth + 16, 80, barWidth, spec.ACTION_HEIGHT)
  MC.At(MC.heading, MC.detail, dx, spec.HEADING_Y - 8)
  MC.Pin(MC.letters, "TOPRIGHT", MC.detail, "TOPRIGHT", -dx, -(spec.HEADING_Y - 4))
  MC.editorWidth = rightWidth - dx * 2
  MC.editorHeight = buttonTop - 20 - spec.EDITOR_TOP
  MC.At(MC.editor, MC.detail, dx, spec.EDITOR_TOP, MC.editorWidth, MC.editorHeight)
  Client.LayMobileJournalFrame(MC.editorFrame, MC.editor, unit)
  -- No Save: the client saves on close and on switching macros (user request
  -- 2026-12-09).
  MC.LayFaced(MC.delete, MC.detail, dx, buttonTop, spec.DELETE_WIDTH, spec.BUTTON_HEIGHT)
  MC.Pin(MC.empty, "CENTER", MC.right, "CENTER", 0, 0)
  MC.rightWidth = rightWidth
end

-- What the window shows, as one string: a change redraws it.
function MC.State()
  local base = MC.Base()
  local parts = { base, tostring(MC.Selected()) }
  local n
  for n = 1, MC.SLOTS do
    local name, texture = MC.Info(base + n)
    table.insert(parts, tostring(name) .. ":" .. tostring(texture))
  end
  table.insert(parts, string.len(MC.Typed("MacroFrameText")))
  return table.concat(parts, "|")
end

function MC.Draw()
  if not MC.cell then return end
  local spec = MC.SPEC
  local base, selected = MC.Base(), MC.Selected()
  MC.state = MC.State()
  local n
  for n = 1, 2 do
    local tab = MC.tabs[n]
    local on = (n == 1) == (base == 0)
    local text = n == 1 and M.L("MOBILE_MACRO_GENERAL") or UnitName("player")
    MC.DrawFaced(tab, on and "Tab_Selected" or "Tab_Normal", text, spec.TAB_SIZE, false,
      MC.Color(on and "tabSelected" or "tab"))
  end
  local used = 0
  for n = 1, MC.SLOTS do
    local button = MC.slots[n]
    local name, texture = MC.Info(base + n)
    local chosen = selected == base + n
    button.uuiFilled = name ~= nil
    MC.Show(button.framed.icon, name ~= nil)
    if name then
      used = used + 1
      Client.SetMobileJournalIcon(button.framed.icon, texture)
    end
    local key, piece
    for key, piece in pairs(button.framed.pieces) do
      Client.SetMapDrawerColor(piece, name and { 1, 1, 1 } or { 0.45, 0.45, 0.45 })
    end
    MC.Mark(button, button.spot, chosen)
    MC.Fit(button.label, name or "", spec.LABEL_SIZE, MC.cell - 6,
      MC.Color(chosen and "tabSelected" or "cream"))
  end
  MC.Fit(MC.count, used .. " / " .. MC.SLOTS, spec.COUNT_SIZE, 200, MC.Color("muted"))
  MC.DrawFaced(MC.new, "Button_Gold", M.L("MOBILE_MACRO_NEW"), spec.BUTTON_SIZE, used >= MC.SLOTS)

  MC.Show(MC.detail, selected ~= nil)
  MC.Show(MC.empty, selected == nil)
  if not selected then
    MC.Fit(MC.empty, M.L("MOBILE_MACRO_EMPTY"), spec.EMPTY_SIZE, MC.rightWidth - 60, MC.Color("muted"))
    return
  end
  local name, texture = MC.Info(selected)
  Client.SetMobileJournalIcon(MC.icon.icon, texture)
  MC.Fit(MC.title, name, spec.NAME_SIZE, MC.nameRoom, MC.Color("heading"))
  MC.DrawFaced(MC.edit, "Button_Dark", M.L("MOBILE_MACRO_EDIT"), spec.ACTION_SIZE)
  MC.DrawFaced(MC.toBar, "Button_Gold", M.L("BAGS_DETAIL_ADD_TO_BAR"), spec.ACTION_SIZE)
  MC.Fit(MC.heading, M.L("MOBILE_MACRO_COMMANDS"), spec.HEADING_SIZE, 400, MC.Color("heading"))
  MC.Fit(MC.letters, string.len(MC.Typed("MacroFrameText")) .. " / " .. MC.BODY_LETTERS,
    spec.COUNT_SIZE, 200, MC.Color("muted"))
  MC.DrawFaced(MC.delete, "Button_Dark", M.L("COMMON_DELETE"), spec.BUTTON_SIZE, false,
    MC.Color("danger"))
end

function MC.OnShow()
  MC.LayoutWindow()
  MC.HoldEditor()
  MC.Draw()
  MC.syncedAt = GetTime()
  -- Once more next frame: the client's own layout may run after this.
  MC.settle = true
end

function MC.OnUpdate()
  local now = GetTime()
  if not MC.settle and now - (MC.syncedAt or 0) < MC.SYNC then return end
  MC.settle = nil
  MC.syncedAt = now
  if not MC.cell then MC.LayoutWindow() end
  MC.HoldEditor()
  if MC.State() ~= MC.state then MC.Draw() end
end

-- The name-and-icon page ------------------------------------------------------------

function MC.Icon(index)
  local ok, texture = pcall(GetMacroIconInfo, index)
  if ok then return texture end
  return nil
end

-- Whether icon `index` is the one OK would give.
function MC.IsChosen(index, texture)
  local popup = MC.G("MacroPopupFrame")
  if popup.selectedIcon then return popup.selectedIcon == index end
  return MC.current ~= nil and texture == MC.current
end

function MC.CanAccept()
  local popup = MC.G("MacroPopupFrame")
  return MC.Typed("MacroPopupEditBox") ~= ""
    and (popup.mode == "edit" or popup.selectedIcon ~= nil)
end

function MC.TapIcon(button)
  if MC.icons:TapBlocked() then return end
  local popup = MC.G("MacroPopupFrame")
  popup.selectedIcon = button.uuiIcon
  popup.selectedIconTexture = nil
  MC.Run("MacroPopupOkayButton_Update")
  local box = MC.G("MacroPopupEditBox")
  if box then pcall(box.ClearFocus, box) end
  MC.MarkIcons()
  MC.DrawPickButtons()
end

function MC.TapAccept()
  if not MC.CanAccept() then return end
  MC.Run("MacroPopupOkayButton_Update")
  MC.Native("MacroPopupOkayButton")
end

function MC.TapCancel()
  MC.Native("MacroPopupCancelButton")
end

function MC.CreateIconRow(_, n, body)
  local row = CreateFrame("Frame", nil, body)
  row.buttons = {}
  local column
  for column = 1, MC.iconColumns do
    local button = MC.Button("Icon" .. n .. "x" .. column, row, MC.TapIcon)
    button.icon = MC.Texture(button, "ARTWORK")
    row.buttons[column] = button
  end
  return row
end

function MC.DrawIconRow(row, item)
  local spec = MC.SPEC
  MC.At(row, MC.icons.body, 0, item.top, MC.iconColumns * spec.PICK_PITCH, spec.PICK_PITCH)
  local column
  for column = 1, MC.iconColumns do
    local button = row.buttons[column]
    local index = item.first + column - 1
    if index <= MC.iconCount then
      local texture = MC.Icon(index)
      button.uuiIcon = index
      MC.At(button, row, spec.MARK + (column - 1) * spec.PICK_PITCH, spec.MARK,
        spec.PICK_ICON, spec.PICK_ICON)
      button.icon:SetAllPoints(button)
      Client.SetMobileJournalIcon(button.icon, texture)
      MC.Mark(button, button, MC.IsChosen(index, texture))
      button:Show()
    else
      button.uuiIcon = nil
      button:Hide()
    end
  end
end

function MC.MarkIcons()
  local _, row, column
  for _, row in pairs(MC.icons.used) do
    for column = 1, MC.iconColumns do
      local button = row.buttons[column]
      if button.uuiIcon then
        MC.Mark(button, button, MC.IsChosen(button.uuiIcon, MC.Icon(button.uuiIcon)))
      end
    end
  end
end

-- A row mostly out of view takes no tap from the field and buttons above.
function MC.GuardIconTaps()
  local list = MC.icons
  local n, row, column
  for n, row in pairs(list.used) do
    local item = list.items[n]
    local centre = item.top + item.height / 2
    local inside = centre >= list.offset and centre <= list.offset + list.view
    for column = 1, MC.iconColumns do row.buttons[column]:EnableMouse(inside) end
  end
end

function MC.DrawIconBar()
  MC.GuardIconTaps()
  M.spellbook.LayScrollbar(MC.bar, MC.icons, MC.pop.root, MC.s or 1, MC.barX, MC.barTop, MC.barBottom)
end

function MC.BuildBar(owner)
  local art = Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  local ends = { { "up", "Scroll_Up", -1 }, { "down", "Scroll_Down", 1 } }
  local n
  for n = 1, 2 do
    local key, piece, way = ends[n][1], ends[n][2], ends[n][3]
    local button = MC.Button("Scroll" .. key, owner, function()
      MC.icons:Glide(way * MC.icons.view * 0.9)
    end)
    button.art = art(button, "ARTWORK", piece)
    -- The controller never focuses a scrollbar (windowpad.lua).
    button.uuiPadSkip = true
    bar[key] = button
  end
  return bar
end

function MC.BuildPicker(popup)
  local page = MC.Page("Picker", popup, "FULLSCREEN_DIALOG", function() MC.TapCancel() end)
  local root = page.root
  MC.pop = page
  -- On the client's popup: its name box is held over our page, not under it.
  popup.uuiPadModal = function() MC.TapCancel() end
  MC.nameLabel = Client.AddMobileJournalLabel(root, "GameFontNormal")
  MC.field = Client.CreateMobileJournalPanel(MC.NAME .. "Field", root, 1)
  MC.fieldSlices = Client.BuildMobileJournalSlices(MC.field, "BORDER", "Field")
  MC.accept = MC.Faced("Accept", root, "Button_Gold", MC.TapAccept)
  MC.cancel = MC.Faced("Cancel", root, "Button_Dark", MC.TapCancel)
  MC.iconPanel = Client.CreateMobileJournalPanel(MC.NAME .. "Icons", root, 1)
  MC.iconFrame = Client.BuildMobileJournalFrame(MC.iconPanel, "BORDER", "Content_Tile")
  MC.icons = M.scroll.NewList({
    owner = MC.iconPanel,
    scale = function() return MC.s or 1 end,
    create = MC.CreateIconRow,
    draw = MC.DrawIconRow,
    moved = function() MC.DrawIconBar() end,
  })
  MC.bar = MC.BuildBar(MC.iconPanel)
  root:SetScript("OnShow", function() MC.Guard(MC.OnPickShow) end)
  root:SetScript("OnUpdate", function() MC.Guard(MC.OnPickUpdate) end)
end

function MC.DrawPickButtons()
  local spec = MC.SPEC
  MC.accepting = MC.CanAccept()
  MC.DrawFaced(MC.accept, "Button_Gold", M.L("MOBILE_MACRO_OK"), spec.BUTTON_SIZE,
    not MC.accepting)
  MC.DrawFaced(MC.cancel, "Button_Dark", M.L("COMMON_CANCEL"), spec.BUTTON_SIZE)
end

function MC.OnPickShow()
  if not MC.Scale() then return end
  local J, spec, popup = Client.MOBILE_JOURNAL, MC.SPEC, MC.G("MacroPopupFrame")
  local root = MC.pop.root
  local editing = popup.mode == "edit"
  MC.current = nil
  if editing then
    local _, texture = MC.Info(MC.Selected())
    MC.current = texture
  end
  MC.LayPage(MC.pop, M.L(editing and "MOBILE_MACRO_EDIT" or "MOBILE_MACRO_NEW"))

  local x = J.MARGIN + 18
  MC.Pin(MC.nameLabel, "LEFT", root, "TOPLEFT", x, -(spec.FIELD_TOP + spec.FIELD_HEIGHT / 2))
  MC.Fit(MC.nameLabel, M.L("MOBILE_MACRO_NAME"), spec.HEADING_SIZE, spec.FIELD_LABEL - 10,
    MC.Color("heading"))
  x = x + spec.FIELD_LABEL
  MC.At(MC.field, root, x, spec.FIELD_TOP, spec.FIELD_WIDTH, spec.FIELD_HEIGHT)
  Client.PlaceMobileJournalSlices(MC.fieldSlices, MC.field, MC.S(spec.FIELD_HEIGHT))
  local right = MC.W - J.MARGIN - spec.PICK_BUTTON
  MC.LayFaced(MC.accept, root, right, spec.FIELD_TOP, spec.PICK_BUTTON, spec.FIELD_HEIGHT)
  MC.LayFaced(MC.cancel, root, right - spec.PICK_BUTTON - 20, spec.FIELD_TOP,
    spec.PICK_BUTTON, spec.FIELD_HEIGHT)

  local width, height = MC.W - J.MARGIN * 2, MC.H - J.PANEL_BOTTOM - spec.ICONS_TOP
  MC.At(MC.iconPanel, root, J.MARGIN, spec.ICONS_TOP, width, height)
  Client.LayMobileJournalFrame(MC.iconFrame, MC.iconPanel, MC.S(J.FRAME_UNIT))
  local pad, bar = 24, 60
  -- Counted once: the rows keep the number of buttons they were built with.
  if not MC.iconColumns then
    MC.iconColumns = math.floor((width - pad * 2 - bar) / spec.PICK_PITCH)
  end
  local gridWidth = MC.iconColumns * spec.PICK_PITCH
  local gridX = (width - bar - gridWidth) / 2 + (spec.PICK_PITCH - spec.PICK_ICON) / 2
  local view = height - pad * 2
  -- The clip reaches MARK further, so it does not cut the chosen icon's brackets.
  MC.icons:Lay(gridX - spec.MARK, pad - spec.MARK, gridWidth + spec.MARK * 2,
    view + spec.MARK, MC.iconPanel)
  MC.barX = J.MARGIN + width - pad - J.SCROLL_WIDTH - 8
  MC.barTop, MC.barBottom = spec.ICONS_TOP + pad, spec.ICONS_TOP + pad + view

  local ok, count = pcall(GetNumMacroIcons)
  MC.iconCount = ok and tonumber(count) or 0
  local items, row = {}, nil
  for row = 1, math.ceil(MC.iconCount / MC.iconColumns) do
    items[row] = { kind = "row", top = (row - 1) * spec.PICK_PITCH, height = spec.PICK_PITCH,
      first = (row - 1) * MC.iconColumns + 1 }
  end
  MC.icons:Reset(1)
  MC.icons:Set(items, 1)
  MC.DrawIconBar()
  MC.HoldName()
  MC.DrawPickButtons()
  MC.pickAt = GetTime()
end

function MC.OnPickUpdate()
  MC.icons:Step()
  if MC.CanAccept() ~= MC.accepting then MC.DrawPickButtons() end
  local now = GetTime()
  if now - (MC.pickAt or 0) < MC.SYNC then return end
  MC.pickAt = now
  MC.HoldName()
end

-- Start -----------------------------------------------------------------------------

function MC.Build()
  local native, popup = MC.G("MacroFrame"), MC.G("MacroPopupFrame")
  if not native or not popup or not M.spellbook or not M.scroll then return false end
  local ok, message = pcall(function()
    MC.BuildWindow(native)
    MC.BuildPicker(popup)
  end)
  if not ok then
    MC.lastError = tostring(message)
    if MC.page then MC.page.root:Hide() end
    if MC.pop then MC.pop.root:Hide() end
    if type(UnrealUIDiagDB) == "table" then
      UnrealUIDiagDB.mobileMacro = { errors = 1, lastError = MC.lastError }
    end
    return true
  end
  -- OnShow does not fire for a window already up.
  if MC.Read(native, "IsShown") then MC.Guard(MC.OnShow) end
  if MC.Read(popup, "IsShown") then MC.Guard(MC.OnPickShow) end
  return true
end

MC.waiter = CreateFrame("Frame")
MC.waiter:Hide()
MC.waiter:SetScript("OnUpdate", function() MC.Guard(MC.Wait) end)

-- The macro window is loaded on its first opening: looked for every frame.
MC.loader = CreateFrame("Frame")
MC.loader:SetScript("OnUpdate", function()
  if MC.Build() then MC.loader:SetScript("OnUpdate", nil) end
end)
