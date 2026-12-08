-- unrealUI :: mobile/groupfinder.lua
--
-- Mobile client: the client's Group Finder (LFTFrame) in the look of the
-- fullscreen Spellbook and quest journal (user request 2026-12-03): journal
-- fill, bronze frame, header with emblem, title and red close, then the
-- journal's tabs, gold / dark buttons, fields and rows on the native widgets.
--
-- The window stays the client's: its lists, queue, search, dropdown and popups
-- run unchanged; nothing native is moved or resized. Only its MUI chrome is
-- hidden. Native tree (unrealUI diag dump, emulator 2026-12-03):
--   LFTFrame (HIGH, level 1) draws its chrome as its own regions named
--   LFTFrameMUI_* (the list box's border too), children: LFTFrameTab1-2, LFTFrameRefreshButton,
--   LFTFrameNewGroupButton, LFTFrameSendMessageButton, LFTFrameMainButton,
--   LFTFrameDropDown, LFTFrameSearch (EditBox), LFTFrameRole1-3,
--   LFTFrameScrollFrame, LFTFrameInstanceEntry<n>, LFTFrameGroupEntry<n>,
--   LFTFrameCloseButton.
--   A tab is selected when its <tab>LeftDisabled texture is shown (no art).
--   A group row is selected when its <row>Highlight is shown.
--
-- Region walks match by GetName only (native-frames: wrappers are fresh), so
-- the addon's own unnamed textures are never hidden by a re-strip. The
-- backdrop is a child of LFTFrame one level below it, so it opens and closes
-- with the window and draws under every native widget; it is placed from
-- numbers read off the native frames, never anchored to them.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
if not QJ or not QJ.Client then return end
local Client = QJ.Client

local GF = {}
M.groupFinder = GF

local NAME = "UnrealUIMobileGroupFinder"
local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\"

GF.ART = {
  clear = TEXTURES .. "clear",
  emblem = TEXTURES .. "Mobile\\spellbook-header-emblem",
  microIcons = TEXTURES .. "Mobile\\micro-icons",
}

-- Header emblem as the Spellbook's (spellbook.lua SB.EMBLEM); the icon is the
-- Quick Menu's Group Finder cell (quickmicrobar.lua cell 6, normal version).
GF.EMBLEM = {
  canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 },
  iconSize = 104, icon = { 512 / 1024, 640 / 1024, 128 / 512, 256 / 512 },
}

-- Design units, except the row insets (native units of the row).
GF.SPEC = {
  PANEL_OUTSET = 14,   -- panel frame past the native window's sides
  LIST_OUTSET = 10,    -- list band past the list and its scrollbar
  ARROW_HEIGHT = 26,
  -- Native rows overlap their neighbours (group 84 tall every 76, instance
  -- 64 every 56): each row's art is inset to its own step, minus a gap.
  GROUP_ROW = { top = 2, bottom = 10 },
  INSTANCE_ROW = { top = 6, bottom = 10 },
  ROW_RIGHT = 6,
  MAX_ROWS = 30,
}

GF.TABS = { "LFTFrameTab1", "LFTFrameTab2" }
-- Gold: the window's main actions (as the Spellbook's Assign).
GF.BUTTONS = {
  { "LFTFrameMainButton", true },
  { "LFTFrameNewGroupButton", true },
  { "LFTFrameRefreshButton", false },
  { "LFTFrameSendMessageButton", false },
}
-- Native globals whose calls change the window's layout or rows.
GF.HOOKS = { "LFT_Update", "LFT_UpdateGroupsList", "LFT_UpdateInstances", "LFT_LayoutList",
  "LFT_LayoutButtons", "LFT_LayoutToolbar", "LFT_ApplyMobileLayout", "LFT_ApplyDesignLayout",
  "LFT_StyleButton", "LFT_Tab_OnClick", "LFTFrame_OnShow" }

GF.SYNC_INTERVAL = 0.25
GF.RESTYLE_INTERVAL = 1

GF.built = false
GF.dirty = true
GF.rows = {}
GF.styled = {}
GF.arrows = {}

-- The window's pop-ups: dialogs over the screen (DIALOG strata), the role
-- check and ready ones shown by the queue with or without the window. Their
-- chrome regions are made by the client's first layout, after this file's
-- art, so a re-strip by name finds them (`<widget>MUI_*`, `Mobile_mobileFill`).
GF.POPUPS = {
  { "LFTNewGroupFrame",
    buttons = { { "LFTNewGroupOkButton", true }, { "LFTNewGroupCancelButton" },
      { "LFTNewGroupFrameSavePresetButton" }, { "LFTNewGroupFrameDeleteButton" },
      { "LFTNewGroupFrameRoleCheckButton" } },
    fields = { "LFTNewGroupTitleBackground", "LFTNewGroupFramePresetDropDown",
      "LFTNewGroupRole1EditBox", "LFTNewGroupRole2EditBox", "LFTNewGroupRole3EditBox" },
    boxes = { "LFTNewGroupDescriptionBackground" },
    arrows = { "LFTNewGroupFramePresetDropDownButton" } },
  { "LFTRoleCheckFrame",
    buttons = { { "LFTRoleCheckFrameConfirmButton", true }, { "LFTRoleCheckFrameDeclineButton" } } },
  { "LFTGroupReadyFrame",
    buttons = { { "LFTGroupReadyFrameConfirmButton", true }, { "LFTGroupReadyFrameDeclineButton" } } },
  { "LFTGroupReadyStatusFrame" },
}

-- Helpers -------------------------------------------------------------------------

local function G(name)
  return getglobal(name)
end

local function Read(object, method, a)
  local fn = object and object[method]
  if type(fn) ~= "function" then return nil end
  local ok, x, y, z, w = pcall(fn, object, a)
  if ok then return x, y, z, w end
  return nil
end

local function Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

local function S(value)
  return value * (GF.s or 1)
end

local function Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

local function At(object, x, y, width, height)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", GF.root, "TOPLEFT", S(x), -S(y))
  if width or height then
    Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
  end
end

-- UIParent units from the root's top-left: x, y down, width, height.
local function Rect(frame)
  local root = GF.root
  local left, right = Read(frame, "GetLeft"), Read(frame, "GetRight")
  local top, bottom = Read(frame, "GetTop"), Read(frame, "GetBottom")
  local own, base = Read(frame, "GetEffectiveScale"), Read(root, "GetEffectiveScale")
  local rootLeft, rootTop = Read(root, "GetLeft"), Read(root, "GetTop")
  if type(left) ~= "number" or type(right) ~= "number" or type(top) ~= "number"
      or type(bottom) ~= "number" or type(own) ~= "number" or type(base) ~= "number"
      or base <= 0 or type(rootLeft) ~= "number" or type(rootTop) ~= "number" then
    return nil
  end
  local ratio = own / base
  return left * ratio - rootLeft, rootTop - top * ratio, (right - left) * ratio, (top - bottom) * ratio
end

local function Hide(object)
  if object and Read(object, "IsShown") then pcall(object.Hide, object) end
end

-- Hides the frame's native chrome regions, told apart by name.
local function Strip(frame)
  if not frame or type(frame.GetRegions) ~= "function" then return end
  local regions = { frame:GetRegions() }
  local n
  for n = 1, table.getn(regions) do
    local name = Read(regions[n], "GetName")
    if type(name) == "string" and (string.find(name, "MUI_", 1, true)
        or string.find(name, "Mobile_mobileFill", 1, true)
        or string.find(name, "Mobile_mobilePortrait", 1, true)) then
      Hide(regions[n])
    end
  end
end

-- Native art that must stay shown (its state is read) but draw nothing.
local function Clear(texture)
  if not texture or type(texture.SetTexture) ~= "function" then return end
  local path = Read(texture, "GetTexture")
  if type(path) == "string" and string.find(string.lower(path), "unrealui", 1, true) then return end
  pcall(texture.SetTexture, texture, GF.ART.clear)
end

local function Texture(owner, layer, path)
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

-- Journal slices over `target`, inset (native units) from its top, bottom and
-- right; the ends keep the art's aspect.
local function PlaceSlices(slices, target, top, bottom, right)
  local spec = slices and Client.MOBILE_JOURNAL.SLICES[slices.family]
  local height = Read(target, "GetHeight")
  if not spec or type(height) ~= "number" then return end
  local inner = height - top - bottom
  if inner <= 0 then return end
  local ratio = inner / spec[3]
  local function Pin(texture, side, x, width)
    if not texture then return end
    pcall(texture.ClearAllPoints, texture)
    pcall(texture.SetPoint, texture, "TOP" .. side, target, "TOP" .. side, x, -top)
    pcall(texture.SetPoint, texture, "BOTTOM" .. side, target, "BOTTOM" .. side, x, bottom)
    Client.SetObjectSize(texture, width)
  end
  Pin(slices.L, "LEFT", 0, spec[1] * ratio)
  Pin(slices.R, "RIGHT", -right, spec[2] * ratio)
  if slices.M and slices.L and slices.R then
    pcall(slices.M.ClearAllPoints, slices.M)
    pcall(slices.M.SetPoint, slices.M, "TOPLEFT", slices.L, "TOPRIGHT", 0, 0)
    pcall(slices.M.SetPoint, slices.M, "BOTTOMRIGHT", slices.R, "BOTTOMLEFT", 0, 0)
  end
end

local function SetFamily(slices, family)
  Client.SetMobileJournalSlicesFamily(slices, family)
end

-- Building ---------------------------------------------------------------------------

function GF:BuildBackdrop(frame)
  local ok, root = pcall(CreateFrame, "Frame", NAME, frame)
  if not ok or not root then return false end
  self.root = root
  pcall(root.SetAllPoints, root, UIParent)
  local level = Read(frame, "GetFrameLevel") or 1
  pcall(root.SetFrameLevel, root, level > 0 and level - 1 or 0)
  pcall(root.EnableMouse, root, true)
  local art = Client.AddMobileJournalArt

  -- Layers: the root fill under everything; panel and outer frames on BORDER;
  -- header and list fill on ARTWORK; emblem and list frame on OVERLAY.
  self.fill = art(root, "BACKGROUND", "List_Tile")
  self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
  self.panel = CreateFrame("Frame", nil, root)
  self.panelFrame = Client.BuildMobileJournalFrame(root, "BORDER")
  self.header = art(root, "ARTWORK", "Header_Background")
  self.list = CreateFrame("Frame", nil, root)
  self.listFill = art(root, "ARTWORK", "Content_Tile")
  self.listFrame = Client.BuildMobileJournalFrame(root, "OVERLAY")

  local e = GF.EMBLEM
  self.emblem = Texture(root, "OVERLAY", GF.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local holder = Client.CreateMobileJournalPanel(NAME .. "Emblem", root, 2)
  if holder then
    self.emblemIcon = Texture(holder, "OVERLAY", GF.ART.microIcons)
    local c = e.icon
    if self.emblemIcon then pcall(self.emblemIcon.SetTexCoord, self.emblemIcon, c[1], c[2], c[3], c[4]) end
  end
  self.title = Client.AddMobileJournalLabel(root, "GameFontNormalLarge")
  self.close = Client.CreateMapDrawerButton(NAME .. "Close", root, nil, function() GF:Close() end)
  if self.close then
    self.close.art = art(self.close, "ARTWORK", "Close")
    if self.close.art then pcall(self.close.art.SetAllPoints, self.close.art, self.close) end
  end
  pcall(root.SetScript, root, "OnShow", function() GF:OnShow() end)
  pcall(root.SetScript, root, "OnUpdate", function() GF:OnUpdate() end)
  return true
end

-- The journal's art on one native widget, made once.
function GF:Style(name, family, layer)
  local widget = G(name)
  if not widget then return nil end
  local style = self.styled[name]
  if not style then
    Strip(widget)
    style = { slices = Client.BuildMobileJournalSlices(widget, layer or "BORDER", family) }
    self.styled[name] = style
  end
  return style, widget
end

function GF:BuildWidgets()
  local n
  for n = 1, table.getn(GF.TABS) do
    local style, tab = self:Style(GF.TABS[n], "Tab_Normal")
    if tab then Clear(G(GF.TABS[n] .. "HighlightTexture")) end
  end
  for n = 1, table.getn(GF.BUTTONS) do
    self:Style(GF.BUTTONS[n][1], "Button_Dark")
  end
  self:Style("LFTFrameDropDown", "Field")
  self:Arrow("LFTFrameDropDownButton")
  self:Style("LFTFrameSearch", "Field", "BACKGROUND")
end

-- Rows appear as the lists fill; each is styled the first time it exists.
function GF:StyleRows()
  local kinds = { { "LFTFrameGroupEntry", GF.SPEC.GROUP_ROW }, { "LFTFrameInstanceEntry", GF.SPEC.INSTANCE_ROW } }
  local k
  for k = 1, 2 do
    local n
    for n = 1, GF.SPEC.MAX_ROWS do
      local name = kinds[k][1] .. n
      local row = G(name)
      if not row then break end
      local style = self.styled[name]
      if not style then
        style = { slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal"), inset = kinds[k][2] }
        self.styled[name] = style
        table.insert(self.rows, name)
      end
      Clear(G(name .. "Highlight"))
      PlaceSlices(style.slices, row, style.inset.top, style.inset.bottom, GF.SPEC.ROW_RIGHT)
    end
  end
end

function GF:HookNative()
  local n
  for n = 1, table.getn(GF.HOOKS) do
    local original = G(GF.HOOKS[n])
    if type(original) == "function" then
      setglobal(GF.HOOKS[n], function(a1, a2, a3, a4, a5, a6)
        local r1, r2, r3, r4 = original(a1, a2, a3, a4, a5, a6)
        GF.dirty = true
        return r1, r2, r3, r4
      end)
    end
  end
end

function GF:Build()
  if self.built or self.failed then return self.built end
  local frame = G("LFTFrame")
  if not frame then return false end
  local ok, done = pcall(self.BuildBackdrop, self, frame)
  if not ok or not done then
    self.failed = true
    self.error = tostring(done)
    return false
  end
  local widgetsOk, widgetsError = pcall(self.BuildWidgets, self)
  if not widgetsOk then self.error = tostring(widgetsError) end
  local n
  for n = 1, table.getn(GF.POPUPS) do
    local popupOk, popupError = pcall(self.BuildPopup, self, GF.POPUPS[n])
    if not popupOk then self.error = tostring(popupError) end
  end
  self:HookNative()
  self.built = true
  return true
end

-- Layout -----------------------------------------------------------------------------

function GF:Layout()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then return end
  self.s, self.W, self.H = s, W, H
  local J, spec = Client.MOBILE_JOURNAL, GF.SPEC
  local root = self.root
  local unit = S(J.FRAME_UNIT)
  Client.PlaceMapDrawerObject(self.fill, "TOPLEFT", root, "TOPLEFT", 0, 0)
  Client.PlaceMapDrawerObject(self.fill, "BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0, true)
  Client.LayMobileJournalFrame(self.outer, root, unit)
  At(self.header, 0, 0, W, J.HEADER_HEIGHT)
  local e = GF.EMBLEM
  At(self.emblem, J.EMBLEM_X, J.EMBLEM_Y, e.box[1], e.box[2])
  At(self.emblemIcon, J.EMBLEM_X + e.centre[1] - e.iconSize / 2,
    J.EMBLEM_Y + e.centre[2] - e.iconSize / 2, e.iconSize, e.iconSize)
  Client.PlaceMapDrawerObject(self.title, "LEFT", root, "TOPLEFT", S(J.TITLE_X), -S(J.HEADER_HEIGHT / 2))
  -- The native title (LFT_TITLE is a column heading, "Title").
  local title = Read(G("LFTFrameTitleText"), "GetText")
  if type(title) ~= "string" or title == "" then title = self.titleText end
  self.titleText = title
  Client.SizeMobileJournalLabel(self.title, S(J.TITLE_SIZE))
  Client.FitMobileJournalLabel(self.title, title or "", S(640))
  Paint(self.title, Color("cream"))
  At(self.close, W - J.CLOSE_RIGHT - J.CLOSE_WIDTH, J.CLOSE_TOP, J.CLOSE_WIDTH, J.CLOSE_HEIGHT)

  -- Panel: the native window's width, header to the journal's bottom margin.
  local frame = G("LFTFrame")
  local x, _, width = Rect(frame)
  if x then
    local out = S(spec.PANEL_OUTSET)
    local top = S(J.PANEL_TOP)
    Client.PlaceMapDrawerObject(self.panel, "TOPLEFT", root, "TOPLEFT", x - out, -top)
    Client.SetObjectSize(self.panel, width + out * 2, S(H - J.PANEL_BOTTOM) - top)
    Client.LayMobileJournalFrame(self.panelFrame, self.panel, unit)
  end
  -- List band: the list's ScrollFrame and its scrollbar.
  local lx, ly, lw, lh = Rect(G("LFTFrameScrollFrame"))
  local bx, _, bw = Rect(G("LFTFrameScrollFrameScrollBar"))
  if lx and bx and bx + bw > lx + lw then lw = bx + bw - lx end
  if lx then
    local out = S(spec.LIST_OUTSET)
    Client.PlaceMapDrawerObject(self.list, "TOPLEFT", root, "TOPLEFT", lx - out, -(ly - out))
    Client.SetObjectSize(self.list, lw + out * 2, lh + out * 2)
    local inset = UnrealUIMobile.frameBorder.FILL_INSET * unit
    Client.PlaceMapDrawerObject(self.listFill, "TOPLEFT", self.list, "TOPLEFT", inset, -inset)
    Client.PlaceMapDrawerObject(self.listFill, "BOTTOMRIGHT", self.list, "BOTTOMRIGHT", -inset, inset, true)
    Client.LayMobileJournalFrame(self.listFrame, self.list, unit)
  end

  self:PlaceStyled()
end

-- Every styled widget's art at its current size (rows: StyleRows).
function GF:PlaceStyled()
  local unit = S(Client.MOBILE_JOURNAL.FRAME_UNIT)
  local name, style
  for name, style in pairs(self.styled) do
    local widget = G(name)
    if style.parts then
      Client.LayMobileJournalFrame(style.parts, widget, unit)
    elseif style.slices and not style.inset then
      PlaceSlices(style.slices, widget, 0, 0, 0)
    end
  end
  local size = Client.MOBILE_JOURNAL.PIECES.Header_Count_Arrow
  local height = GF.SPEC.ARROW_HEIGHT
  local arrow
  for name, arrow in pairs(self.arrows) do
    Client.PlaceMapDrawerObject(arrow, "CENTER", G(name), "CENTER", 0, 0)
    Client.SetObjectSize(arrow, S(height * size[1] / size[2]), S(height))
  end
end

-- A dropdown's button: the journal's arrow over its own art, cleared.
function GF:Arrow(name)
  local button = G(name)
  if button and not self.arrows[name] then
    self.arrows[name] = Client.AddMobileJournalArt(button, "ARTWORK", "Header_Count_Arrow")
  end
end

-- The frame's bronze border and journal fill as its own regions.
function GF:Box(name, fill)
  local widget = G(name)
  if not widget or self.styled[name] then return end
  Strip(widget)
  self.styled[name] = { parts = Client.BuildMobileJournalFrame(widget, "BORDER", fill) }
end

function GF:ClearNative()
  local suffix = { "NormalTexture", "PushedTexture", "DisabledTexture", "HighlightTexture" }
  local name, n
  for name in pairs(self.arrows) do
    for n = 1, 4 do Clear(G(name .. suffix[n])) end
  end
  for name in pairs(self.styled) do Strip(G(name)) end
end

-- Re-hides native chrome the client may show again on a layout pass.
function GF:Restyle()
  self.dirty = false
  self.restyledAt = Client.Now() or 0
  Strip(G("LFTFrame"))
  self:ClearNative()
  Hide(G("LFTFrameTitleText"))
  Hide(G("LFTFrameCloseButton"))
  local n
  for n = 1, table.getn(GF.TABS) do Clear(G(GF.TABS[n] .. "HighlightTexture")) end
  self:StyleRows()
  self:Layout()
end

-- State --------------------------------------------------------------------------------

-- The client greys an unavailable action's text and leaves the button enabled
-- (Find Group below the level, Send Message with no group: emulator
-- 2026-12-03). Grey text = off; our own dark gold-button text keeps the last
-- reading.
function GF.Live(text, style)
  local r, g, b = Read(text, "GetTextColor")
  if type(r) ~= "number" then return style.live ~= false end
  local dark = Color("dark")
  if math.abs(r - dark[1]) < 0.02 and math.abs(g - dark[2]) < 0.02 and math.abs(b - dark[3]) < 0.02 then
    return style.live ~= false
  end
  style.live = not (math.abs(r - g) < 0.06 and math.abs(g - b) < 0.06 and r < 0.9)
  return style.live
end

-- Dark text on a gold button. Enable() redraws the label in its native
-- colour while GetTextColor still reads our dark, and a SetTextColor equal to
-- the stored colour draws nothing (New Group Okay, emulator 2026-12-03): set a
-- nearby colour first so the dark one always lands. A colour code in the text
-- would win over both.
function GF.DarkLabel(text)
  if not text then return end
  local value = Read(text, "GetText")
  if type(value) == "string" and string.find(value, "|c", 1, true) then
    value = string.gsub(value, "|c%x%x%x%x%x%x%x%x", "")
    value = string.gsub(value, "|r", "")
    pcall(text.SetText, text, value)
  end
  local dark = Color("dark")
  if type(text.SetTextColor) ~= "function" or not dark then
    Paint(text, dark)
    return
  end
  if type(value) == "string" then -- TEMP test
    pcall(text.SetText, text, value .. " ")
    pcall(text.SetText, text, value)
  end
  -- No shadow on gold; GF:SyncButton puts it back on a dark face.
  pcall(text.SetShadowOffset, text, 0, 0)
  pcall(text.SetShadowColor, text, 0, 0, 0, 0)
  text.uuiBare = true
  pcall(text.SetTextColor, text, dark[1] + 0.01, dark[2], dark[3], dark[4] or 1)
  pcall(text.SetTextColor, text, dark[1], dark[2], dark[3], dark[4] or 1)
end

-- Gold while a main action is available, else dark.
function GF:SyncButton(name, gold)
  local style, button = self.styled[name], G(name)
  if not style or not button then return end
  local text = G(name .. "Text")
  local enabled = Read(button, "IsEnabled") and GF.Live(text, style)
  local family = (gold and enabled) and "Button_Gold" or "Button_Dark"
  SetFamily(style.slices, family)
  if family == "Button_Gold" then
    GF.DarkLabel(text)
  elseif text and text.uuiBare then
    text.uuiBare = nil
    pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    pcall(text.SetShadowOffset, text, 1, -1)
  end
  if gold and family == "Button_Gold" and name == "LFTNewGroupOkButton" and not GF.methodProbe
    and type(UnrealUIDiagDB) == "table" and type(UnrealUIDiagDB.mobileGroupFinder) == "table" then
    -- TEMP probe: the Okay button's colour/font/text methods.
    GF.methodProbe = true
    local out, n = {}, nil
    local names = { "SetTextColor", "GetTextColor", "SetNormalTextColor", "SetHighlightTextColor",
      "SetDisabledTextColor", "SetEnabledTextColor", "SetPushedTextColor", "SetFontString", "GetFontString",
      "LockHighlight", "UnlockHighlight", "SetButtonState", "GetButtonState", "SetTextFontObject",
      "GetNormalFontObject", "SetFont", "SetTextHeight", "SetPushedTextOffset", "SetTextInsets" }
    for n = 1, table.getn(names) do
      local ok, v = pcall(function() return button[names[n]] end)
      table.insert(out, names[n] .. "=" .. (ok and type(v) or "err"))
    end
    table.insert(out, "state=" .. tostring(Read(button, "GetButtonState")))
    local cr, cg, cb = Read(button, "GetTextColor")
    table.insert(out, "btnColor=" .. tostring(cr) .. "," .. tostring(cg) .. "," .. tostring(cb))
    UnrealUIDiagDB.mobileGroupFinder.methods = out
  end
end

function GF:Sync()
  local n
  for n = 1, table.getn(GF.TABS) do
    local name = GF.TABS[n]
    local style = self.styled[name]
    if style then
      local selected = Read(G(name .. "LeftDisabled"), "IsShown") and true or false
      SetFamily(style.slices, selected and "Tab_Selected" or "Tab_Normal")
      Paint(G(name .. "Text"), selected and Color("tabSelected") or Color("tab"))
    end
  end
  for n = 1, table.getn(GF.BUTTONS) do
    self:SyncButton(GF.BUTTONS[n][1], GF.BUTTONS[n][2])
  end
  for n = 1, table.getn(self.rows) do
    local name = self.rows[n]
    local style = self.styled[name]
    local lit = Read(G(name .. "Highlight"), "IsShown")
      or Read(G(name .. "CheckButton"), "GetChecked")
    SetFamily(style.slices, lit and "Row_Selected" or "Row_Normal")
  end
  Paint(G("LFTFrameDropDownText"), Color("cream"))
  Paint(G("LFTFrameSearchLabel"), Color("muted"))
end

-- Pop-ups ------------------------------------------------------------------------------

function GF:BuildPopup(popup)
  local frame = G(popup[1])
  if not frame or popup.built then return end
  self:Box(popup[1], "List_Tile")
  local list, n = popup.buttons or {}, nil
  for n = 1, table.getn(list) do self:Style(list[n][1], "Button_Dark") end
  list = popup.fields or {}
  for n = 1, table.getn(list) do self:Style(list[n], "Field", "BACKGROUND") end
  list = popup.boxes or {}
  for n = 1, table.getn(list) do self:Box(list[n], "Content_Tile") end
  list = popup.arrows or {}
  for n = 1, table.getn(list) do self:Arrow(list[n]) end
  -- Runs only while the pop-up is shown.
  local watcher = CreateFrame("Frame", nil, frame)
  watcher:SetScript("OnShow", function() popup.restyledAt = nil end)
  watcher:SetScript("OnUpdate", function() GF:Guard(pcall(GF.PopupTick, GF, popup)) end)
  popup.built = true
end

function GF:PopupTick(popup)
  local now = Client.Now() or 0
  -- The New Group checks its title every frame and resets Okay's text colour.
  local list, n = popup.buttons or {}, nil
  for n = 1, table.getn(list) do
    local style = self.styled[list[n][1]]
    if style and style.slices.family == "Button_Gold" then GF.DarkLabel(G(list[n][1] .. "Text")) end
  end
  if now - (popup.syncedAt or 0) < GF.SYNC_INTERVAL then return end
  popup.syncedAt = now
  if not popup.restyledAt or now - popup.restyledAt >= GF.RESTYLE_INTERVAL then
    popup.restyledAt = now
    local s = Client.GetMobileJournalScale()
    if s then self.s = s end
    Strip(G(popup[1]))
    self:ClearNative()
    self:PlaceStyled()
  end
  for n = 1, table.getn(list) do self:SyncButton(list[n][1], list[n][2]) end
end

-- Open and close ---------------------------------------------------------------------

function GF:OnShow()
  self.dirty = true
  self.syncedAt = nil
end

function GF:OnUpdate()
  local now = Client.Now() or 0
  if now - (self.syncedAt or 0) < GF.SYNC_INTERVAL then return end
  self.syncedAt = now
  if self.dirty or now - (self.restyledAt or 0) >= GF.RESTYLE_INTERVAL then
    self.restyles = (self.restyles or 0) + 1
    self:Guard(pcall(self.Restyle, self))
  end
  self:Guard(pcall(self.Sync, self))
end

function GF:Guard(ok, message)
  if ok then return end
  self.errors = (self.errors or 0) + 1
  self.lastError = tostring(message)
  if type(UnrealUIDiagDB) == "table" then UnrealUIDiagDB.mobileGroupFinder = self:GetReport() end
end

-- The native close button's own handler, else a plain hide.
function GF:Close()
  local micro = M.quickActions and M.quickActions.micro
  if micro and micro.RunScript and micro.RunScript("LFTFrameCloseButton", "OnClick") then return end
  local frame = G("LFTFrame")
  if frame then pcall(frame.Hide, frame) end
end

GF.loader = CreateFrame("Frame")
GF.loader:RegisterEvent("PLAYER_ENTERING_WORLD")
GF.loader:SetScript("OnEvent", function()
  if GF:Build() or GF.failed then GF.loader:UnregisterAllEvents() end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileGroupFinder = GF:GetReport()
end)

function GF:GetReport()
  return {
    built = self.built and true or false, failed = self.failed and true or false,
    error = self.error, errors = self.errors or 0, lastError = self.lastError,
    rows = table.getn(self.rows), restyles = self.restyles or 0,
  }
end
