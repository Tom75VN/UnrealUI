-- unrealUI :: mobile/quickpicker.lua
--
-- Mobile client: the list that edits a quick action slot (user request
-- 2026-12-01), in the Quick Menu drawer's style. It slides out from behind the
-- drawer, or from the screen edge for a slot pinned on the HUD.
--
-- The client's own menu stays the source: HUD_OpenQuickActionMenu fills
-- DropDownList1 (title, three options, then the actions; read live
-- 2026-12-01). Its rows are read and hidden in the same frame, and a tap here
-- runs the matching native row's OnClick. When the rows cannot be read, the
-- native menu is left shown.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
if not qa then return end

local picker = {}
qa.picker = picker

local ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\quick-drawer-"

-- The settings window's checkbox (core/media.lua, M.foreverWow.control.checkbox):
-- box and tick cells of its 64 px sheet.
picker.checkTexture =
  "Interface\\AddOns\\unrealUI\\media\\Textures\\forever-wow\\settings\\checkmark-minimal"
picker.checkSheet = 64
picker.boxCell = { 1, 31, 1, 30 }
picker.tickCell = { 1, 31, 32, 61 }
picker.boxWidth, picker.boxHeight = 40, 38.7

-- Reference pixels, as the drawer.
picker.width = 420
picker.rowLeft, picker.rowWidth = 26, 368
picker.options = 3
-- The third, "Double tap on camera stick", is not shown: cameratouch.lua turns
-- that stick off (user request 2026-12-01).
picker.hiddenOption = 3
picker.optionTop, picker.optionPitch = 110, 58
picker.dividerTop = 240
picker.listTop, picker.listBottom = 262, 1026
-- Rows shrink to fit down to minPitch; past that the list scrolls, with a
-- slider (user request 2026-12-01: small phones).
picker.maxPitch, picker.minPitch = 56, 50
-- Room inside the clip above and below the rows, for the selected row's bed.
picker.listPad = 6
-- The slider: track, its touch column, rows' width beside it, thumb minimum.
picker.barX, picker.barWidth = 392, 6
picker.barHitX, picker.barHitWidth = 380, 34
picker.scrollRowWidth = 350
picker.thumbMin = 60
picker.flat = "Interface\\Buttons\\WHITE8X8"
picker.iconSize = 46
picker.openTime, picker.closeTime = 0.26, 0.2
picker.rows = {}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- Native menu -------------------------------------------------------------

-- The menu's rows: n (native row), text, checked. nil when there are none.
function picker.Read()
  local list = Global("DropDownList1")
  if not list or not list:IsShown() then return nil end
  local entries = {}
  local n
  for n = 1, 32 do
    local button = Global("DropDownList1Button" .. n)
    if button and button:IsShown() then
      local text = button:GetText()
      if type(text) ~= "string" or text == "" then
        local label = Global("DropDownList1Button" .. n .. "NormalText")
        text = label and label:GetText() or ""
      end
      local check = Global("DropDownList1Button" .. n .. "Check")
      table.insert(entries, { n = n, text = text or "",
        checked = check and check:IsShown() and true or false })
    end
  end
  if table.getn(entries) < picker.options + 2 then return nil end
  return entries
end

function picker.HideNative()
  local list = Global("DropDownList1")
  if list and list:IsShown() then list:Hide() end
end

-- Fills the native menu for a slot without showing it.
function picker.Populate(index)
  local open = Global("HUD_OpenQuickActionMenu")
  if type(open) ~= "function" then return nil end
  picker.HideNative()
  picker.quiet = true
  pcall(open, index)
  picker.quiet = nil
  local ok, entries = pcall(picker.Read)
  picker.HideNative()
  return ok and entries or nil
end

-- The native row's own handler, with the legacy globals it reads.
function picker.Run(entry, stay)
  local index = picker.index
  if not index or not picker.Populate(index) then return end
  -- "Show on HUD" being unticked.
  if entry.n == 2 and entry.checked and qa.mover then qa.mover.Forget(index) end
  local button = Global("DropDownList1Button" .. entry.n)
  if not button then return end
  local ok, handler = pcall(button.GetScript, button, "OnClick")
  if ok and type(handler) == "function" then
    local oldThis, oldArg1 = this, arg1
    this, arg1 = button, "LeftButton"
    pcall(handler, button, "LeftButton")
    this, arg1 = oldThis, oldArg1
  end
  picker.HideNative()
  if stay then
    local entries = picker.Populate(index)
    if entries then picker.Fill(entries) end
  else
    picker.Close()
  end
  qa.Refresh()
end

-- Rows --------------------------------------------------------------------

-- Catalog labels to keys, for the icons: the menu only has the texts.
function picker.KeyOf(text)
  if not picker.keys then
    picker.keys = {}
    local catalog = Global("HUD_QUICK_ACTION_CATALOG")
    if type(catalog) == "table" then
      local n, action
      for n, action in pairs(catalog) do
        if type(action) == "table" and type(action.label) == "string" then
          local label = Global(action.label)
          if type(label) == "string" then picker.keys[label] = action.key end
        end
      end
    end
  end
  return picker.keys[text]
end

function picker.Cell(texture, cell)
  local s = picker.checkSheet
  texture:SetTexture(picker.checkTexture)
  texture:SetTexCoord(cell[1] / s, cell[2] / s, cell[3] / s, cell[4] / s)
end

-- Gold bed on the chosen action and under a finger.
function picker.Shade(row)
  if not row.bed then return end
  if row.pressed or (row.entry and row.entry.checked) then
    row.bed:Show()
  else
    row.bed:Hide()
  end
end

function picker.CreateRow(option)
  local w = picker.rowWidth
  -- Actions sit on the scrolled list, options on the panel.
  local parent = option and picker.frame or picker.body
  local button = CreateFrame("Button", nil, parent)
  local row = { button = button, option = option }
  row.rect = qa.Rect(button, parent, picker.rowLeft, 0, w, 50)
  if option then
    local bw, bh = picker.boxWidth, picker.boxHeight
    local y = (picker.optionPitch - bh) / 2
    row.rect.h = picker.optionPitch
    local box = qa.Texture(button, "BORDER", nil, 6, y, bw, bh)
    picker.Cell(box, picker.boxCell)
    row.tick = qa.Texture(button, "ARTWORK", nil, 6, y, bw, bh)
    picker.Cell(row.tick, picker.tickCell)
    row.label = qa.Text(button, 25, qa.white, "LEFT", 62,
      picker.optionPitch / 2, w - 62 - 8)
  else
    row.bed = button:CreateTexture(nil, "BORDER")
    row.bed:SetTexture(ART .. "list-selected")
    row.bedRect = qa.Rect(row.bed, button, -5, -5, w + 10, 60)
    row.bed:Hide()
    row.icon = button:CreateTexture(nil, "ARTWORK")
    row.iconRect = qa.Rect(row.icon, button, 10, 0, picker.iconSize, picker.iconSize)
    row.label = qa.Text(button, 25, qa.white, "LEFT", 76, 25, w - 76 - 12)
  end
  button:EnableMouse(true)
  button:SetScript("OnMouseDown", function()
    row.pressed = true
    row.pressedAt = GetTime()
    picker.Shade(row)
  end)
  local function Release()
    row.pressed = nil
    picker.Shade(row)
  end
  button:SetScript("OnMouseUp", Release)
  button:SetScript("OnLeave", Release)
  button:SetScript("OnHide", Release)
  button:SetScript("OnClick", function()
    Release()
    -- A finger lifted after scrolling the list is not a choice.
    if not option and picker.Dragged(row.pressedAt) then return end
    if row.entry then picker.Run(row.entry, option) end
  end)
  return row
end

function picker.PlaceRow(row, y, height, width)
  row.rect.y = y
  qa.ApplyRect(row.rect)
  if row.option then return end
  width = width or picker.rowWidth
  row.rect.h, row.rect.w = height, width
  row.bedRect.h, row.bedRect.w = height + 10, width + 10
  row.label.fit = width - 76 - 12
  row.iconRect.y = (height - row.iconRect.h) / 2
  row.label.y = height / 2 - 1
  qa.ApplyRect(row.rect)
  qa.ApplyRect(row.bedRect)
  qa.ApplyRect(row.iconRect)
  qa.ApplyText(row.label)
end

function picker.SetIcon(row, text)
  local key = picker.KeyOf(text)
  local art = key and qa.icons[key]
  local path = art and (ART .. "icon-" .. art) or nil
  local action = key and not art and Global("HUD_QuickActionByKey")
  if type(action) == "function" then
    local ok, found = pcall(action, key)
    if ok and type(found) == "table" and type(found.icon) == "string" then
      path = found.icon
    end
  end
  if not path then
    row.icon:Hide()
    return
  end
  row.icon:SetTexture(path)
  if art then
    row.icon:SetTexCoord(0, 1, 0, 1)
  else
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  row.icon:Show()
end

-- "Show on HUD", while ticked, says how to move the icon (user request
-- 2026-12-01): the label makes room for a second line in the same row.
function picker.SetHint(row, shown)
  if not row.hint then
    row.hint = qa.Text(row.button, 21, qa.grey, "LEFT", 62,
      picker.optionPitch / 2 + 15, picker.rowWidth - 62 - 8)
    qa.SetText(row.hint, M.L("MOVE_HOW"))
  end
  if shown then row.hint.region:Show() else row.hint.region:Hide() end
  row.label.y = picker.optionPitch / 2 - (shown and 12 or 0)
  qa.ApplyText(row.label)
end

-- entries[1] is the title, then the options, then the actions.
function picker.Fill(entries)
  local count = table.getn(entries)
  qa.SetText(picker.title, entries[1].text)
  local actions = count - 1 - picker.options
  local track = picker.listBottom - picker.listTop
  local pitch = math.max(picker.minPitch,
    math.min(picker.maxPitch, track / math.max(1, actions)))
  picker.range = math.max(0, actions * pitch - 4 - track)
  local width = picker.range > 0 and picker.scrollRowWidth or picker.rowWidth
  picker.FitList(actions * pitch - 4)
  local chosen
  local n
  for n = 2, count do
    local option = n - 1 <= picker.options
    local row = picker.rows[n - 1]
    if not row then
      row = picker.CreateRow(option)
      picker.rows[n - 1] = row
    end
    local entry = entries[n]
    row.entry = entry
    if option then
      picker.PlaceRow(row, picker.optionTop + (n - 2) * picker.optionPitch)
      if entry.checked then row.tick:Show() else row.tick:Hide() end
      -- The client says "Always visible" for the first (user request
      -- 2026-12-01).
      qa.SetText(row.label, n == 2 and M.L("SHOW_ON_HUD") or entry.text)
      if n == 2 then picker.SetHint(row, entry.checked) end
    else
      local place = n - 2 - picker.options
      if entry.checked then chosen = place end
      picker.PlaceRow(row, picker.listPad + place * pitch, pitch - 4, width)
      picker.SetIcon(row, entry.text)
      qa.SetText(row.label, qa.TitleCase(entry.text))
      picker.Shade(row)
    end
    if n - 1 == picker.hiddenOption then
      row.button:Hide()
    else
      row.button:Show()
    end
  end
  for n = count, table.getn(picker.rows) do
    picker.rows[n].entry = nil
    picker.rows[n].button:Hide()
  end
  -- A slot just opened shows its chosen action.
  if picker.offset == nil then
    picker.offset = chosen and (chosen * pitch + pitch / 2 - track / 2) or 0
  end
  picker.ScrollTo(picker.offset)
end

-- Scrolling ---------------------------------------------------------------

-- The ScrollFrame only clips; the addon moves the list itself, as the Game
-- Menu tab (quickmicrobar.lua: SetVerticalScroll is off on Android).
function picker.FitList(content)
  local k = qa.k
  local width = picker.width * k
  local view = (picker.listBottom - picker.listTop + 2 * picker.listPad) * k
  picker.child:SetWidth(width)
  picker.child:SetHeight(view)
  picker.body:SetWidth(width)
  picker.body:SetHeight(math.max(view, (content + 2 * picker.listPad) * k))
  pcall(picker.scroll.UpdateScrollChildRect, picker.scroll)
end

-- `offset` in reference pixels, kept inside the list.
function picker.ScrollTo(offset)
  if not picker.body then return end
  local range = picker.range or 0
  picker.offset = math.max(0, math.min(range, offset or 0))
  picker.body:ClearAllPoints()
  picker.body:SetPoint("TOPLEFT", picker.child, "TOPLEFT", 0, picker.offset * qa.k)
  -- The clip may not stop taps: a row cut by it takes none (it could sit
  -- over the options), one out of it is hidden.
  local top = picker.offset
  local bottom = top + picker.listBottom - picker.listTop + 2 * picker.listPad
  local n
  for n = picker.options + 1, table.getn(picker.rows) do
    local row = picker.rows[n]
    if row.entry then
      local y, h = row.rect.y, row.rect.h
      if y + h <= top or y >= bottom then
        row.button:Hide()
      else
        row.button:Show()
        row.button:EnableMouse(y >= top and y + h <= bottom)
      end
    end
  end
  picker.PlaceThumb()
end

-- Shown only when the list does not fit.
function picker.PlaceThumb()
  local bar = picker.bar
  if (picker.range or 0) <= 0 then
    bar:Hide()
    return
  end
  local track = picker.listBottom - picker.listTop
  local thumb = math.max(picker.thumbMin, track * track / (track + picker.range))
  picker.thumbHeight = thumb
  picker.thumbRect.h = thumb
  picker.thumbRect.y = picker.listPad + (track - thumb) * picker.offset / picker.range
  qa.ApplyRect(picker.thumbRect)
  bar:Show()
end

-- Whether a cursor position is over a region.
function picker.Over(region, x, y)
  if not region:IsShown() then return false end
  local scale = region:GetEffectiveScale()
  local left, right = region:GetLeft(), region:GetRight()
  local top, bottom = region:GetTop(), region:GetBottom()
  if not (scale and left and right and top and bottom) then return false end
  return x >= left * scale and x <= right * scale
    and y >= bottom * scale and y <= top * scale
end

-- The thumb's centre follows the finger on the slider.
function picker.ScrollToCursor(y)
  local bar = picker.bar
  local top, scale = bar:GetTop(), bar:GetEffectiveScale()
  if not top or not scale or scale <= 0 then return end
  local thumb = picker.thumbHeight or picker.thumbMin
  local span = picker.listBottom - picker.listTop - thumb
  if span <= 0 then return end
  local from = (top * scale - y) / scale / qa.k - picker.listPad - thumb / 2
  picker.ScrollTo(from / span * picker.range)
end

-- Every frame while out. The list scrolls by finger with a glide
-- (mobile/scroll.lua). On the slider one cursor jump goes there and the moves
-- after it drag it.
function picker.Drag()
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not x or not y then return end
  if not picker.scroller then
    picker.scroller = UnrealUIMobile.scroll.New({
      over = function(cx, cy)
        return (picker.range or 0) > 0 and not picker.Over(picker.bar, cx, cy)
          and picker.Over(picker.scroll, cx, cy)
      end,
      pixels = function() return picker.scroll:GetEffectiveScale() * qa.k end,
      get = function() return picker.offset or 0 end,
      set = picker.ScrollTo,
    })
  end
  picker.scroller:Step()
  local drag = picker.drag
  if not drag then
    picker.drag = { x = x, y = y }
    return
  end
  if math.abs(x - drag.x) <= 1 and math.abs(y - drag.y) <= 1 then return end
  local now = GetTime()
  if (picker.range or 0) > 0 then
    if not drag.movedAt or now - drag.movedAt >= 0.15 then
      drag.onBar = picker.Over(picker.bar, x, y)
    end
    if drag.onBar then
      picker.scroller:Stop()
      picker.ScrollToCursor(y)
      picker.draggedAt = now
    end
  end
  drag.movedAt = now
  drag.x, drag.y = x, y
end

-- Whether the list scrolled since `pressedAt` (or just now).
function picker.Dragged(pressedAt)
  if picker.scroller and picker.scroller:TapBlocked() then return true end
  local listAt = picker.scroller and picker.scroller.draggedAt
  if listAt and pressedAt and listAt >= pressedAt then return true end
  local at = picker.draggedAt
  if not at then return false end
  return GetTime() - at < 0.25 or (pressedAt and at >= pressedAt) and true or false
end

-- Frame -------------------------------------------------------------------

function picker.Build()
  if picker.frame then return end
  local frame = CreateFrame("Frame", "UnrealUIMobileQuickPicker", UIParent)
  picker.frame = frame
  frame:Hide()
  frame:SetFrameStrata("DIALOG")
  frame:SetFrameLevel(2) -- over the touch catcher, under the drawer
  frame:EnableMouse(true)
  local w = picker.width
  qa.Texture(frame, "BORDER", "list-panel", 0, 0, w, qa.height)
  picker.title = qa.Text(frame, 36, qa.gold, "CENTER", w / 2, 57, 240)
  qa.Texture(frame, "ARTWORK", "line", 40, 96, w - 80, 8)
  qa.Texture(frame, "ARTWORK", "line", 24, picker.dividerTop, w - 48, 8)
  qa.Texture(frame, "OVERLAY", "diamond", w / 2 - 7, picker.dividerTop - 3, 14, 14)
  local close = CreateFrame("Button", nil, frame)
  qa.Rect(close, frame, w - 82, 14, 76, 76)
  qa.Texture(close, "BORDER", "close", 6, 10, 57, 57)
  close:EnableMouse(true)
  close:SetScript("OnClick", picker.Close)
  -- The action list, clipped between the divider and the panel's rim.
  local pad = picker.listPad
  local view = picker.listBottom - picker.listTop + 2 * pad
  local scroll = CreateFrame("ScrollFrame", nil, frame)
  qa.Rect(scroll, frame, 0, picker.listTop - pad, w, view)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetWidth(w * qa.k)
  child:SetHeight(view * qa.k)
  scroll:SetScrollChild(child)
  picker.scroll, picker.child = scroll, child
  picker.body = CreateFrame("Frame", nil, child)
  -- The slider: a touch column (no mouse, so rows never lose a tap to it).
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetFrameLevel(frame:GetFrameLevel() + 5)
  qa.Rect(bar, frame, picker.barHitX, picker.listTop - pad, picker.barHitWidth, view)
  local x = picker.barX - picker.barHitX
  local track = qa.Texture(bar, "BORDER", nil, x, pad, picker.barWidth,
    picker.listBottom - picker.listTop)
  track:SetTexture(picker.flat)
  track:SetVertexColor(qa.grey[1], qa.grey[2], qa.grey[3], 0.3)
  local thumb, thumbRect = qa.Texture(bar, "ARTWORK", nil, x, pad, picker.barWidth,
    picker.thumbMin)
  thumb:SetTexture(picker.flat)
  thumb:SetVertexColor(qa.gold[1], qa.gold[2], qa.gold[3], 1)
  picker.bar, picker.thumbRect = bar, thumbRect
  bar:Hide()
  frame:SetScript("OnUpdate", picker.Step)
end

-- 0 is hidden behind the drawer (or the screen edge), 1 is out.
function picker.Place(slide)
  picker.slide = slide
  local frame = picker.frame
  frame:ClearAllPoints()
  local x = (1 - slide) * picker.width * qa.k
  if picker.docked then
    frame:SetPoint("TOPRIGHT", qa.drawer, "TOPLEFT", x, 0)
  else
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, 0)
  end
end

function picker.Step()
  local a = picker.anim
  if not a then
    if picker.shown then picker.Drag() end
    return
  end
  local p = (GetTime() - a.start) / a.time
  if p >= 1 then
    picker.anim = nil
    picker.Place(a.to)
    if a.to == 0 then
      picker.frame:Hide()
      qa.UpdateCatcher()
    end
    return
  end
  local q = 1 - p
  local eased = a.to == 1 and 1 - q * q * q or p * p * p
  picker.Place(a.from + (a.to - a.from) * eased)
end

function picker.Animate(to, time)
  local from = picker.slide or 0
  picker.anim = { from = from, to = to, start = GetTime(),
    time = math.max(0.01, time * math.abs(to - from)) }
end

function picker.Show(index)
  if not qa.Build() or not qa.Layout() then return end
  local entries = picker.Populate(index)
  if not entries then return false end
  picker.Build()
  picker.frame:SetWidth(picker.width * qa.k)
  picker.frame:SetHeight(qa.ScreenHeight())
  local docked = qa.open and true or false
  if picker.docked ~= docked then
    picker.docked = docked
    picker.slide = 0
  end
  if picker.index ~= index or not picker.shown then
    picker.offset = nil
    picker.drag = nil
    if picker.scroller then picker.scroller:Stop() end
  end
  picker.index = index
  picker.Fill(entries)
  if not picker.shown then
    picker.shown = true
    picker.Place(picker.slide or 0)
    picker.frame:Show()
    picker.Animate(1, picker.openTime)
  end
  qa.UpdateCatcher()
  qa.Refresh()
  return true
end

function picker.Close()
  if not picker.shown then return end
  picker.shown = nil
  picker.index = nil
  picker.Animate(0, picker.closeTime)
  qa.Refresh()
end

-- Not the client's own long press on a pinned slot: that moves the icon
-- (quickmove.lua, user choice 2026-12-01). Only the Quick Menu (qa.picking).
function picker.Hook()
  if picker.hooked or type(hooksecurefunc) ~= "function" then return end
  if type(Global("HUD_OpenQuickActionMenu")) ~= "function" then return end
  picker.hooked = true
  pcall(hooksecurefunc, "HUD_OpenQuickActionMenu", function(index)
    if picker.quiet or type(index) ~= "number" then return end
    if not qa.picking and qa.mover and qa.mover.TakeHold(index) then
      picker.HideNative()
      return
    end
    -- Not readable: give the player the native menu back.
    if picker.Show(index) == false then
      picker.quiet = true
      pcall(Global("HUD_OpenQuickActionMenu"), index)
      picker.quiet = nil
    end
  end)
end
