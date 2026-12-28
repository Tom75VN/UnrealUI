-- unrealUI :: mobile/gamepadmenu.lua
--
-- Both clients (desktop: modules/gamepadhost.lua): the unit menu while a controller is in use (user request and
-- approved mockup, 2026-12-05): a large panel with the unit's portrait, one
-- row per action with its icon, the selected row framed, A / B in a footer.
--
-- The client's menu stays the source and the click path: its own row buttons
-- are laid under the panel's rows, where a finger and the client's pad cursor
-- both reach them. The panel is only drawing and takes no mouse: with a
-- mouse-taking frame over its rows the cursor found none (emulator
-- 2026-12-05). The row the cursor tracks (global GamepadCursor_TrackNode) is
-- mirrored; the cursor's own box and strip are made transparent. The title and
-- Cancel rows are hidden so the cursor skips them (B closes), and the client's
-- row memory (GamepadCursor_Remembers) and its start on a ticked row
-- (GamepadCursor_CheckedMenuButton; the self menu's "Weekend XP Bonus" is one,
-- emulator 2026-12-05) are off for this menu, so it opens on the first action.
-- A ticked row shows the tick as its icon. A submenu (DropDownList2) stays the
-- client's, moved beside the panel.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not (UnrealUIMobile or UnrealUI.padHost) then return end

local GM = {
  M = UnrealUIMobile or UnrealUI.padHost,
  U = UnrealUI,
  media = "Interface\\AddOns\\unrealUI\\media\\Textures\\",
  textures = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
  -- Reference pixels of a 1440 high screen, as the mockup.
  screen = 1440,
  width = 660, head = 204, pitch = 108, foot = 112, rim = 22,
  right = 340,       -- from the screen's right edge
  low = 1075,        -- the panel's bottom stays above the face buttons
  margin = 40,
  iconSize = 68, glyphSize = 101,   -- 101 of 1440: the minimum glyph
  gold = { 1, 0.82, 0.29 },
  white = { 0.94, 0.94, 0.94 },
  grey = { 0.63, 0.63, 0.63 },
  period = 0.05,
  lastTick = 0,
  owners = {
    TargetFrameDropDown = "target",
    PlayerFrameDropDown = "player",
    PetFrameDropDown = "pet",
    PartyMemberFrame1DropDown = "party1",
    PartyMemberFrame2DropDown = "party2",
    PartyMemberFrame3DropDown = "party3",
    PartyMemberFrame4DropDown = "party4",
  },
  -- Row value -> art and the cell of it that holds the picture.
  icons = {
    SET_FOCUS = { "quick-drawer-icon-nearest-friend", 128, 23, 107, 19, 106 },
    CLEAR_FOCUS = { "quick-drawer-icon-nearest-friend", 128, 23, 107, 19, 106 },
    UNREALUI_CLEAR_FOCUS = { "quick-drawer-icon-nearest-friend", 128, 23, 107,
      19, 106 },
    WHISPER = { "gossip-speak", 128, 3, 123, 9, 119 },
    UNREALUI_WHISPER = { "gossip-speak", 128, 3, 123, 9, 119 },
    INSPECT = { "pad-x-inspect", 128, 4, 125, 4, 125 },
    INVITE = { "pad-y-invite", 256, 2, 254, 2, 254 },
    TRADE = { "pad-x-buy", 128, 4, 125, 4, 125 },
    FOLLOW = { "quick-drawer-icon-follow", 128, 11, 115, 18, 113 },
    DUEL = { "quick-drawer-icon-assist", 128, 15, 114, 10, 113 },
  },
  plain = { "quick-drawer-diamond", 32, 1, 31, 3, 31, size = 30 },
  -- A ticked row: the settings window's tick (core/media.lua, checkbox).
  tick = { "forever-wow\\settings\\checkmark-minimal", 64, 1, 31, 32, 61,
    size = 48, media = true },
  -- The client's cursor box, its A hint and its strip.
  covered = { "GamepadCursorHighlight", "GamepadCursorHighlightHint",
    "GamepadLegendFrame" },
  rows = {},
  -- The submenu's panel, beside the main one.
  subRows = {},
  subTicks = {},
  subWidth = 560, subPitch = 96, subPad = 34, subGap = 16,
  sizes = { {}, {} },
  risky = { RESET_INSTANCES = true, LEAVE = true, UNINVITE = true,
    PET_ABANDON = true, PET_DISMISS = true },
}
GM.M.gamepadMenu = GM

function GM.Get(object, method, a)
  if not object then return nil end
  local ok, r1, r2 = pcall(function()
    if a ~= nil then return object[method](object, a) end
    return object[method](object)
  end)
  if ok then return r1, r2 end
  return nil
end

function GM.Api(name, a, b)
  local fn = GM.U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2
  if b ~= nil then ok, r1, r2 = pcall(fn, a, b)
  elseif a ~= nil then ok, r1, r2 = pcall(fn, a)
  else ok, r1, r2 = pcall(fn) end
  if ok then return r1, r2 end
  return nil
end

function GM.True(value)
  return value and value ~= 0 and true or false
end

function GM.Shown(frame)
  return GM.True(GM.Get(frame, "IsShown"))
end

-- The client's menu -------------------------------------------------------

function GM.Button(n, level)
  return GM.U.G("DropDownList" .. (level or 1) .. "Button" .. n)
end

-- The rows the client shows: n, text, value, enabled, arrow, title.
function GM.Read(level)
  level = level or 1
  local rows = {}
  local n
  for n = 1, 32 do
    local name = "DropDownList" .. level .. "Button" .. n
    local button = GM.U.G(name)
    if button and GM.Shown(button) then
      local text = GM.Get(button, "GetText")
      if type(text) ~= "string" or text == "" then
        text = GM.Get(GM.U.G(name .. "NormalText"), "GetText")
      end
      local enabled = GM.True(GM.Get(button, "IsEnabled"))
      table.insert(rows, { n = n, text = text or "", value = button.value,
        enabled = enabled, title = level == 1 and n == 1 and not enabled,
        checked = GM.Shown(GM.U.G(name .. "Check"))
          or (level == 2 and GM.subTicks[n] or false),
        arrow = GM.Shown(GM.U.G(name .. "ExpandArrow")) })
    end
  end
  return rows
end

-- The client's cursor lands on a submenu's ticked row (Uncommon), pulling the
-- cursor out of the panel's row, unlike the other submenus. The tick is
-- remembered for the drawing and taken off the client's row.
function GM.HideTicks()
  local n
  for n = 1, 32 do
    local name = "DropDownList2Button" .. n
    local button = GM.U.G(name)
    if button and GM.Shown(button) then
      local check = GM.U.G(name .. "Check")
      if GM.Shown(check) or button.checked then GM.subTicks[n] = true end
      GM.Get(check, "Hide")
      pcall(function() button.checked = nil end)
    end
  end
end

-- The submenu's rows; its Cancel is hidden unless it is the only one.
function GM.SubActions()
  GM.HideTicks()
  local rows = GM.Read(2)
  local actions, cancel = {}, nil
  local n
  for n = 1, table.getn(rows) do
    if rows[n].value == "CANCEL" then cancel = rows[n]
    else table.insert(actions, rows[n]) end
  end
  if cancel then
    if table.getn(actions) > 0 then
      GM.Get(GM.Button(cancel.n, 2), "Hide")
    else
      table.insert(actions, cancel)
    end
  end
  return actions
end

-- Hides the title and Cancel, so the cursor walks the actions only; returns
-- those. Cancel stays when it is the only row.
function GM.Actions()
  local rows = GM.Read()
  local actions, cancel = {}, nil
  local n
  for n = 1, table.getn(rows) do
    local row = rows[n]
    if row.title then
      GM.Get(GM.Button(row.n), "Hide")
    elseif row.value == "CANCEL" then
      cancel = row
    else
      table.insert(actions, row)
    end
  end
  if cancel then
    if table.getn(actions) > 0 then
      GM.Get(GM.Button(cancel.n), "Hide")
    else
      table.insert(actions, cancel)
    end
  end
  return actions
end

-- The menu row the pad cursor is on.
function GM.Selected(level)
  local name = GM.node and GM.Get(GM.node, "GetName")
  if type(name) ~= "string" then return nil end
  local _, _, n = string.find(name, "^DropDownList" .. (level or 1) .. "Button(%d+)")
  return tonumber(n)
end

function GM.CloseNative()
  if type(GM.U.G("CloseDropDownMenus")) == "function" then
    GM.Api("CloseDropDownMenus")
  else
    GM.Get(GM.U.G("DropDownList1"), "Hide")
  end
end

-- Drawing -------------------------------------------------------------------

function GM.Place(region, x, y, w, h)
  local k = GM.k
  region:ClearAllPoints()
  region:SetWidth(w * k)
  region:SetHeight(h * k)
  region:SetPoint("TOPLEFT", region.uuiParent, "TOPLEFT", x * k, -y * k)
end

function GM.Texture(parent, layer, name)
  local texture = parent:CreateTexture(nil, layer)
  if name then texture:SetTexture(GM.textures .. name) end
  texture.uuiParent = parent
  return texture
end

-- Nine textures of one art; `xs` / `ys` are its four cut lines.
function GM.Slices(parent, layer, name, sheetW, sheetH, xs, ys)
  local set = { xs = xs, ys = ys }
  local i, j
  for i = 1, 3 do
    for j = 1, 3 do
      local texture = GM.Texture(parent, layer, name)
      texture:SetTexCoord(xs[i] / sheetW, xs[i + 1] / sheetW,
        ys[j] / sheetH, ys[j + 1] / sheetH)
      texture.uuiI, texture.uuiJ = i, j
      table.insert(set, texture)
    end
  end
  return set
end

-- `corner` is the corners' drawn size.
function GM.PlaceSlices(set, x, y, w, h, corner)
  local xd = { 0, corner, w - corner, w }
  local yd = { 0, corner, h - corner, h }
  local n
  for n = 1, 9 do
    local t = set[n]
    local i, j = t.uuiI, t.uuiJ
    GM.Place(t, x + xd[i], y + yd[j], xd[i + 1] - xd[i], yd[j + 1] - yd[j])
  end
end

function GM.ShowSlices(set, shown)
  local n
  for n = 1, 9 do
    if shown then set[n]:Show() else set[n]:Hide() end
  end
end

function GM.Text(parent, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  pcall(text.SetShadowColor, text, 0, 0, 0, 1)
  pcall(text.SetShadowOffset, text, 1, -1)
  text:SetJustifyH(justify)
  text.uuiParent = parent
  return text
end

-- `size` and `fit` in reference pixels; smaller when wider than `fit`.
function GM.Write(region, value, size, color, fit)
  local font = GM.font
  local k = GM.k
  local px = size * k * font.factor
  pcall(region.SetFont, region, font.path, math.max(7, math.floor(px + 0.5)))
  region:SetText(value)
  region:SetTextColor(color[1], color[2], color[3])
  local width = tonumber(region:GetStringWidth()) or 0
  if fit and width > fit * k then
    px = px * fit * k / width
    pcall(region.SetFont, region, font.path, math.max(7, math.floor(px + 0.5)))
    width = fit * k
  end
  return width / k
end

function GM.PlaceText(region, point, x, y)
  region:ClearAllPoints()
  region:SetPoint(point, region.uuiParent, "TOPLEFT", x * GM.k, -y * GM.k)
end

function GM.Overlay(kind, strata, level)
  local frame = CreateFrame(kind, nil, UIParent)
  frame:Hide()
  frame:SetFrameStrata(strata)
  frame:SetFrameLevel(level)
  return frame
end

function GM.Build()
  if GM.panel then return true end
  local qa = GM.M.quickActions or GM.M.menuArt
  if not qa or not qa.Build() then return false end
  GM.font = qa.FontRecord()
  -- Under the client's menu: the world dimmed; a tap there closes the menu.
  GM.dim = GM.Overlay("Button", "FULLSCREEN_DIALOG", 1)
  GM.dim:EnableMouse(true)
  GM.dim:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
  GM.dim:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
  local shade = GM.dim:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints(GM.dim)
  shade:SetTexture(0, 0, 0, 0.45)
  GM.dim:SetScript("OnClick", GM.CloseNative)
  -- Over the client's rows, taking no mouse from them.
  local panel = GM.Overlay("Frame", "TOOLTIP", 20)
  panel:EnableMouse(false)
  GM.panel = panel
  GM.back = GM.Slices(panel, "BACKGROUND", "quick-drawer-list-panel", 512, 1024,
    { 0, 96, 416, 512 }, { 0, 96, 928, 1024 })
  GM.portrait = GM.Texture(panel, "ARTWORK")
  GM.ring = GM.Texture(panel, "OVERLAY", "portrait-ring-thick")
  GM.name = GM.Text(panel, "LEFT")
  GM.sub = GM.Text(panel, "LEFT")
  GM.topLine = GM.Texture(panel, "ARTWORK", "quick-drawer-line")
  GM.footLine = GM.Texture(panel, "ARTWORK", "quick-drawer-line")
  GM.footGlyphs, GM.footTexts = {}, {}
  -- The submenu's panel: the same art, no header or footer.
  local sub = GM.Overlay("Frame", "TOOLTIP", 20)
  sub:EnableMouse(false)
  GM.subPanel = sub
  GM.subBack = GM.Slices(sub, "BACKGROUND", "quick-drawer-list-panel", 512, 1024,
    { 0, 96, 416, 512 }, { 0, 96, 928, 1024 })
  return true
end

function GM.CreateRow(parent)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetFrameLevel(parent:GetFrameLevel() + 2)
  frame:EnableMouse(false)
  frame.uuiParent = parent
  local row = { frame = frame }
  row.bed = GM.Slices(frame, "BACKGROUND", "quick-drawer-list-selected",
    512, 128, { 0, 28, 484, 512 }, { 0, 28, 92, 120 })
  row.icon = GM.Texture(frame, "ARTWORK")
  row.label = GM.Text(frame, "LEFT")
  row.glyph = GM.Texture(frame, "OVERLAY")
  return row
end

function GM.SetIcon(row, entry, x, y, scale)
  local art = entry.checked and GM.tick or GM.icons[entry.value] or GM.plain
  local sheet = art[2]
  local w, h = art[4] - art[3], art[6] - art[5]
  local fit = (art.size or GM.iconSize) * scale / math.max(w, h)
  row.icon:SetTexture((art.media and GM.media or GM.textures) .. art[1])
  row.icon:SetTexCoord(art[3] / sheet, art[4] / sheet, art[5] / sheet, art[6] / sheet)
  GM.Place(row.icon, x - w * fit / 2, y - h * fit / 2, w * fit, h * fit)
end

function GM.Header()
  local unit = GM.unit
  GM.Place(GM.portrait, 52, 46, 128, 128)
  GM.Place(GM.ring, 40, 34, 152, 152)
  if not GM.True(GM.Api("UnitExists", unit)) then return end
  local portrait = GM.U.G("SetPortraitTexture")
  if type(portrait) == "function" then pcall(portrait, GM.portrait, unit) end
  local media = GM.U.media
  local player = GM.True(GM.Api("UnitIsPlayer", unit))
  local kind, r, g, b
  if player then
    local localized, token = GM.Api("UnitClass", unit)
    kind = localized
    r, g, b = media.ClassColor(token)
  else
    kind = GM.Api("UnitCreatureType", unit)
    r, g, b = media.ReactionColor(GM.Api("UnitReaction", unit, "player"))
  end
  GM.Write(GM.name, GM.Api("UnitName", unit) or "", 54,
    r and { r, g, b } or GM.gold, GM.width - 260)
  GM.PlaceText(GM.name, "LEFT", 220, 92)
  local level = tonumber(GM.Api("UnitLevel", unit)) or 0
  local word = GM.U.G("LEVEL")
  local line = (type(word) == "string" and word or "Level") .. " "
    .. (level > 0 and tostring(level) or "??")
  if type(kind) == "string" and kind ~= "" then line = line .. "  -  " .. kind end
  GM.Write(GM.sub, line, 36, GM.grey, GM.width - 260)
  GM.PlaceText(GM.sub, "LEFT", 220, 148)
end

-- The footer is the client strip's own entries ({ glyph, label }), in its
-- language, centred in the panel.
function GM.Footer(y)
  local legend, bar = GM.M.gamepadLegend, GM.M.gamepadBar
  local list = legend and legend.tokens and legend.entries
  local parts, total = {}, 0
  local n
  for n = 1, type(list) == "table" and table.getn(list) or 0 do
    local entry = list[n]
    local glyphs = type(entry) == "table" and type(entry[1]) == "string"
      and legend.Parse(entry[1])
    if glyphs and glyphs[1] and glyphs[1].id and type(entry[2]) == "string" then
      local index = table.getn(parts) + 1
      if not GM.footGlyphs[index] then
        GM.footGlyphs[index] = GM.Texture(GM.panel, "OVERLAY")
        GM.footTexts[index] = GM.Text(GM.panel, "LEFT")
      end
      local width = GM.Write(GM.footTexts[index], entry[2], 42, GM.white, 220)
      parts[index] = { id = glyphs[1].id, width = GM.glyphSize + 16 + width }
      total = total + parts[index].width + (index > 1 and 64 or 0)
    end
  end
  local x = (GM.width - total) / 2
  for n = 1, table.getn(GM.footGlyphs) do
    local glyph, text, part = GM.footGlyphs[n], GM.footTexts[n], parts[n]
    if part then
      bar.Glyph(glyph, part.id)
      GM.Place(glyph, x, y - GM.glyphSize / 2, GM.glyphSize, GM.glyphSize)
      GM.PlaceText(text, "LEFT", x + GM.glyphSize + 16, y)
      glyph:Show()
      text:Show()
      x = x + part.width + 64
    else
      glyph:Hide()
      text:Hide()
    end
  end
end

-- Lays the panel out for these actions.
function GM.Fill(actions)
  local count = table.getn(actions)
  local W = GM.width
  local room = GM.screen - 2 * GM.margin - GM.head - GM.foot - GM.rim
  local pitch = math.min(GM.pitch, room / math.max(1, count))
  local scale = pitch / GM.pitch
  GM.rowPitch = pitch
  local H = GM.head + pitch * count + GM.foot + GM.rim
  local y = math.max(GM.margin,
    math.min((GM.screen - H) / 2 - 60, GM.low - H))
  GM.y = y
  GM.panel:ClearAllPoints()
  GM.panel:SetWidth(W * GM.k)
  GM.panel:SetHeight(H * GM.k)
  GM.panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -GM.right * GM.k, -y * GM.k)
  GM.PlaceSlices(GM.back, 0, 0, W, H, 72)
  GM.Header()
  GM.Place(GM.topLine, 40, GM.head - 4, W - 80, 8)
  local n
  for n = 1, count do
    local row = GM.rows[n]
    if not row then
      row = GM.CreateRow(GM.panel)
      GM.rows[n] = row
    end
    row.entry = actions[n]
    GM.Place(row.frame, 22, GM.head + 12 + (n - 1) * pitch, W - 44, pitch)
    GM.PlaceSlices(row.bed, 0, -3, W - 44, pitch + 6, 31)
    GM.SetIcon(row, row.entry, 68, pitch / 2, scale)
    GM.Write(row.label, row.entry.text .. (row.entry.arrow and "  >" or ""),
      48 * scale, row.entry.enabled and GM.white or GM.grey, W - 286)
    GM.PlaceText(row.label, "LEFT", 134, pitch / 2)
    GM.Place(row.glyph, W - 138, (pitch - GM.glyphSize) / 2,
      GM.glyphSize, GM.glyphSize)
    row.selected = nil
    GM.ShowSlices(row.bed, false)
    row.glyph:Hide()
    row.frame:Show()
  end
  for n = count + 1, table.getn(GM.rows) do
    GM.rows[n].entry = nil
    GM.rows[n].frame:Hide()
  end
  local foot = GM.head + 12 + pitch * count + 8
  GM.Place(GM.footLine, 40, foot, W - 80, 8)
  GM.footY = foot + 56
  GM.Lay(1, GM.panel, actions, W, H, pitch, GM.head + 12, 22)
end

-- The submenu beside the panel, level with the row it comes from.
function GM.FillSub(actions, parentRow)
  local count = table.getn(actions)
  local W = GM.subWidth
  local room = GM.screen - 2 * GM.margin - 2 * GM.subPad
  local pitch = math.min(GM.subPitch, room / math.max(1, count))
  local scale = pitch / GM.subPitch
  local H = 2 * GM.subPad + pitch * count
  local top = GM.y + GM.head + 12 + (parentRow - 1) * (GM.rowPitch or GM.pitch)
  local y = math.max(GM.margin, math.min(top - GM.subPad, GM.screen - GM.margin - H))
  GM.subPanel:ClearAllPoints()
  GM.subPanel:SetWidth(W * GM.k)
  GM.subPanel:SetHeight(H * GM.k)
  GM.subPanel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT",
    -(GM.right + GM.width + GM.subGap) * GM.k, -y * GM.k)
  GM.PlaceSlices(GM.subBack, 0, 0, W, H, 72)
  local n
  for n = 1, count do
    local row = GM.subRows[n]
    if not row then
      row = GM.CreateRow(GM.subPanel)
      GM.subRows[n] = row
    end
    row.entry = actions[n]
    GM.Place(row.frame, 22, GM.subPad + (n - 1) * pitch, W - 44, pitch)
    GM.PlaceSlices(row.bed, 0, -3, W - 44, pitch + 6, 31)
    GM.SetIcon(row, row.entry, 60, pitch / 2, scale)
    GM.Write(row.label, row.entry.text, 46 * scale,
      row.entry.enabled and GM.white or GM.grey, W - 250)
    GM.PlaceText(row.label, "LEFT", 112, pitch / 2)
    GM.Place(row.glyph, W - 126, (pitch - GM.glyphSize) / 2,
      GM.glyphSize, GM.glyphSize)
    row.selected = nil
    GM.ShowSlices(row.bed, false)
    row.glyph:Hide()
    row.frame:Show()
  end
  for n = count + 1, table.getn(GM.subRows) do
    GM.subRows[n].entry = nil
    GM.subRows[n].frame:Hide()
  end
  GM.Lay(2, GM.subPanel, actions, W, H, pitch, GM.subPad, 22)
end

-- Frames `rows` show `chosen`; `entered` puts the A hint on it, `dim` frames
-- the row without it (the parent of the open submenu).
function GM.PaintRows(rows, chosen, entered)
  local n
  for n = 1, table.getn(rows) do
    local row = rows[n]
    if row.entry then
      local selected = row.entry.n == chosen
      local state = selected and (entered and 2 or 1) or 0
      if state ~= row.selected then
        row.selected = state
        GM.ShowSlices(row.bed, selected)
        local color = selected and GM.gold
          or row.entry.enabled and GM.white or GM.grey
        row.label:SetTextColor(color[1], color[2], color[3])
        local bar = GM.M.gamepadBar
        if state == 2 and bar then
          bar.Glyph(row.glyph, "A")
          row.glyph:Show()
        else
          row.glyph:Hide()
        end
      end
    end
  end
end

-- The panel's row is the cursor's; while the cursor is in the submenu, the row
-- the submenu comes from stays framed.
function GM.Paint()
  local inside = GM.Selected(1)
  local sub = GM.subShown and GM.Selected(2)
  GM.PaintRows(GM.rows, inside or (GM.subShown and GM.last) or nil, inside)
  if GM.subShown then GM.PaintRows(GM.subRows, sub, sub) end
end

-- The client's menu and cursor art ------------------------------------------

function GM.Cover(covered)
  local n
  for n = 1, table.getn(GM.covered) do
    GM.Get(GM.U.G(GM.covered[n]), "SetAlpha", covered and 0 or 1)
  end
end

-- The client's list and rows, under the panel's. It places them again on each
-- open, but keeps a changed size, so that is given back on close.
function GM.Lay(level, panel, actions, width, height, pitch, top, side)
  local list = GM.U.G("DropDownList" .. level)
  if not list then return end
  local function Put(frame, x, y, w, h)
    local own = tonumber(GM.Get(frame, "GetEffectiveScale"))
    local ratio = own and own > 0
      and (tonumber(GM.Get(panel, "GetEffectiveScale")) or own) / own or 1
    local k = GM.k * ratio
    pcall(function()
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x * k, -y * k)
      frame:SetWidth(w * k)
      frame:SetHeight(h * k)
    end)
  end
  Put(list, 0, 0, width, height)
  local n
  for n = 1, table.getn(actions) do
    local button = GM.Button(actions[n].n, level)
    if button then
      if not GM.sizes[level][actions[n].n] then
        GM.sizes[level][actions[n].n] = { GM.Get(button, "GetWidth"),
          GM.Get(button, "GetHeight") }
      end
      Put(button, side, top + (n - 1) * pitch, width - 2 * side, pitch)
    end
  end
end

function GM.GiveBack(level)
  local n, size
  for n, size in pairs(GM.sizes[level]) do
    local button = GM.Button(n, level)
    if size[1] then GM.Get(button, "SetWidth", size[1]) end
    if size[2] then GM.Get(button, "SetHeight", size[2]) end
  end
  GM.sizes[level] = {}
end

-- The row of the panel the open submenu comes from: the client keeps that
-- row's value as the submenu's.
function GM.Parent(actions)
  local value = GM.U.G("UIDROPDOWNMENU_MENU_VALUE")
  local n
  for n = 1, table.getn(actions) do
    if actions[n].arrow and value ~= nil and actions[n].value == value then
      return actions[n].n, n
    end
  end
  for n = 1, table.getn(actions) do
    if actions[n].n == GM.last then return actions[n].n, n end
  end
  return nil
end

-- The client's submenu stays the click path under its own panel.
function GM.Submenu(actions)
  local list = GM.U.G("DropDownList2")
  if not list or not GM.Shown(list) then
    GM.subTicks = {}
    if GM.subShown then
      GM.subShown = nil
      GM.subPanel:Hide()
      GM.GiveBack(2)
    end
    return false
  end
  local parent, index = GM.Parent(actions)
  if parent then GM.last = parent end
  local sub = GM.SubActions()
  local sign = tostring(parent)
  local n
  for n = 1, table.getn(sub) do
    sign = sign .. "|" .. sub[n].n .. sub[n].text .. tostring(sub[n].enabled)
      .. tostring(sub[n].checked)
  end
  if not GM.subShown or sign ~= GM.subSign then
    GM.subSign = sign
    GM.FillSub(sub, index or 1)
  end
  GM.subShown = true
  GM.subPanel:Show()
  return true
end

-- Driver ----------------------------------------------------------------------

function GM.Sync()
  if not GM.Shown(GM.U.G("DropDownList1")) then
    GM.Close()
    return
  end
  local actions = GM.skip and GM.actions or GM.Actions()
  GM.actions = actions
  local sign = tostring(GM.unit) .. tostring(GM.Api("UnitName", GM.unit))
  local n
  for n = 1, table.getn(actions) do
    local row = actions[n]
    sign = sign .. "|" .. row.n .. row.text .. tostring(row.enabled)
      .. tostring(row.checked)
  end
  if sign ~= GM.sign then
    GM.sign = sign
    GM.Fill(actions)
    GM.footAt = nil
  end
  -- The client fills its strip after the cursor lands.
  local legend = GM.M.gamepadLegend
  if not GM.footAt or (legend and legend.entries ~= GM.footAt) then
    GM.footAt = legend and legend.entries or true
    GM.Footer(GM.footY)
  end
  local row = GM.Selected()
  if row then GM.last = row end
  GM.Start(actions)
  GM.Submenu(actions)
  GM.Paint()
  GM.Cover(true)
end

-- The cursor lands on the first row that is enabled, opens no submenu and
-- destroys nothing (user request 2026-12-05, after a blind A A confirmed
-- "Reset all instances"). The client's cursor skips hidden buttons and
-- SetGamepadCursorFrame does not pick a row, so the rows above that one are
-- hidden until the cursor has landed.
function GM.Start(actions)
  if GM.started then return end
  if GM.skip then
    GM.skip = GM.skip + 1
    if GM.node or GM.skip > 20 then GM.Unhide() end
    return
  end
  local pick
  local n
  for n = 1, table.getn(actions) do
    local row = actions[n]
    if not pick and row.enabled and not row.arrow and not GM.risky[row.value] then
      pick = n
    end
  end
  if GM.node or not pick or pick == 1 then
    GM.started = true
    return
  end
  GM.hidden = {}
  for n = 1, pick - 1 do
    GM.Get(GM.Button(actions[n].n), "Hide")
    table.insert(GM.hidden, actions[n].n)
  end
  GM.skip = 0
end

function GM.Unhide()
  local n
  for n = 1, table.getn(GM.hidden or {}) do
    GM.Get(GM.Button(GM.hidden[n]), "Show")
  end
  GM.hidden, GM.skip, GM.started = nil, nil, true
end

function GM.Open(unit)
  if not GM.Build() then return end
  local qa = GM.M.quickActions or GM.M.menuArt
  GM.k = qa.ScreenHeight() / GM.screen
  GM.unit = unit
  GM.sign, GM.footAt, GM.started, GM.last = nil, nil, nil, nil
  GM.skip, GM.hidden, GM.node = nil, nil, nil
  GM.subShown, GM.subSign = nil, nil
  GM.open = true
  GM.Sync()
  if not GM.open then return end
  GM.dim:Show()
  GM.panel:Show()
  GM.Rebind()
end

function GM.Close()
  if not GM.open then return end
  GM.open = nil
  if GM.hidden then GM.Unhide() end
  GM.dim:Hide()
  GM.panel:Hide()
  GM.Cover(false)
  GM.subShown = nil
  GM.subPanel:Hide()
  GM.GiveBack(1)
  GM.GiveBack(2)
  GM.Rebind()
end

-- The pad bar's bindings follow the menu at once (ctx.menu), not at the next
-- refresh: while it is open no button reaches the action bar.
function GM.Rebind()
  local bar = GM.M.gamepadBar
  if bar and bar.Turn then bar.Turn(true) end
end

-- Called by gamepadbar.lua for each button while the menu is open; true when
-- the press is the menu's (all but Start). Every bar binding is off then
-- (ctx.menu, as the Quick Menu): the client's pad cursor moves and presses the
-- rows itself, A no longer jumps, the D-pad fires no slot. B closes the menu.
function GM.Handle(id, down)
  if id == "START" or not GM.open then return false end
  if down and id == "B" then GM.CloseNative() end
  return true
end

-- After any dropdown toggle; level 2 and up are submenus of the open one.
function GM.Toggled(level, value, owner)
  if level and level ~= 1 then
    if level == 2 and GM.open then
      GM.subTicks = {}
      GM.HideTicks()
      -- Placed now, in the call that opens it: left to the next tick, the
      -- client's list showed at its own place (right) for a moment first.
      local ok, why = pcall(GM.Sync)
      if not ok then GM.U.Debug("gamepad menu: " .. tostring(why)) end
    end
    return
  end
  local name = type(owner) == "string" and owner or GM.Get(owner, "GetName")
  local unit = name and GM.owners[name]
  local bar = GM.M.gamepadBar
  if unit and bar and bar.active and GM.Shown(GM.U.G("DropDownList1")) then
    GM.Open(unit)
  else
    GM.Close()
  end
end

-- The global `name` answers `answer` for this menu and its submenu, so a
-- submenu's ticked row (Uncommon) does not pull the cursor in, as the others
-- do not. The client passes the window's name, not the frame (emulator trace
-- 2026-12-05).
function GM.Mute(name, answer)
  local original = GM.U.G(name)
  if type(original) ~= "function" then return end
  GM.U.SetG(name, function(window, ...)
    if GM.open and (window == "DropDownList1" or window == "DropDownList2") then
      return answer
    end
    return original(window, ...)
  end)
end

function GM.Hook()
  if type(hooksecurefunc) ~= "function"
    or type(GM.U.G("ToggleDropDownMenu")) ~= "function" then return end
  pcall(hooksecurefunc, "ToggleDropDownMenu", function(level, value, owner)
    local ok, why = pcall(GM.Toggled, level, value, owner)
    if not ok then GM.U.Debug("gamepad menu: " .. tostring(why)) end
  end)
  -- Arguments passed through as given
  -- (lua.posthook_global_fixed_arity_breaks_vararg_frameXML).
  local track = GM.U.G("GamepadCursor_TrackNode")
  if type(track) == "function" then
    GM.U.SetG("GamepadCursor_TrackNode", function(node, ...)
      GM.node = node
      return track(node, ...)
    end)
  end
  -- Where the client would start its cursor, other than on the first row.
  GM.Mute("GamepadCursor_Remembers", false)
  GM.Mute("GamepadCursor_CheckedMenuButton", nil)
end

GM.Hook()

GM.driver = CreateFrame("Frame")
GM.driver:SetScript("OnUpdate", function()
  if not GM.open then return end
  -- Off the clock: arg1 can hold the last event's text, an error to add
  -- (scripts.onupdate_elapsed_only_via_arg1).
  local now = GetTime()
  if now - GM.lastTick < GM.period then return end
  GM.lastTick = now
  local ok, why = pcall(GM.Sync)
  if not ok then
    GM.U.Debug("gamepad menu: " .. tostring(why))
    GM.Close()
  end
end)
