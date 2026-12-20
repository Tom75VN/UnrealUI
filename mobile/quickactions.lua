-- unrealUI :: mobile/quickactions.lua
--
-- Mobile client: the Quick Menu, a drawer that slides in from the right screen
-- edge (user reference image 2026-12-01), and the HUD button that opens it.
--
-- The drawer is addon-owned. Its Actions tab runs the client's own quick
-- action slots through QuickActionsButton1-8's OnClick; the native
-- QuickActionsDrawer stays hidden, so its frames never decide when the drawer
-- is drawn and the closing slide can play. Its Game Menu tab is
-- mobile/quickmicrobar.lua, its Addons tab mobile/quickminimap.lua.
--
-- Slots keep the native reading order (slot 8 first, slot 1 last). The player
-- chooses each slot's action: HUD_QuickActionSlotKey(i) is its key,
-- HUD_OpenQuickActionMenu(i) the client's picker (read live 2026-12-01).
-- The client keeps each toggled action's state in <name>Active.
--
-- Every position is in pixels of the reference image: the drawer is 587 x 1070
-- and fills the screen height. Everything is drawn at scale 1 and multiplied
-- by qa.k (frames.root_scale_reaches_textures_not_text). Art comes from
-- tools/make_mobile_quick_drawer.py.
--
-- A slot pinned on the HUD by the player ("Always visible") keeps its native
-- button; its icon is swapped for the matching round art, and the player can
-- move it (quickmove.lua).
--
-- The square bezel around a native button is not a button region: it is an
-- unnamed (generated name) sibling Frame whose one texture is UI-Quickslot2,
-- centred on the button (unrealUI diag 2026-12-01).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local round = M.roundButtons
if not round then return end

local qa = {}
M.quickActions = qa

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
local ART = TEXTURES .. "quick-drawer-"
local SOUNDS = "Interface\\AddOns\\unrealUI\\media\\Sounds\\"

-- Action key -> its art: ART .. "icon-" .. name, TEXTURES .. "qa-" .. name.
qa.icons = {
  follow = "follow",
  assist = "assist",
  nearestFriend = "nearest-friend",
  flipCamera = "look-back",
  enemyPlates = "enemy-plates",
  sit = "sit",
  walk = "walk",
  autorun = "autorun",
  friendPlates = "friend-plates",
  sheath = "sheathe",
  lastEnemy = "last-enemy",
  prevEnemy = "previous-enemy",
  diablo = "top-down", -- "Top-down view"
}
-- Actions that stay on. A tap shows the new state at once: the client's own
-- comes late (sitting waits for the server), and the border blinked between.
qa.toggles = { enemyPlates = true, friendPlates = true, walk = true,
  autorun = true, sit = true, diablo = true }
qa.expectTime = 1.5

qa.width, qa.height = 587, 1070
qa.footerTop = 960
qa.slotWidth, qa.slotHeight = 259, 102
qa.columns = { 27, 299 }
qa.rows = { 281, 401, 604, 728 }
qa.textLeft = { 103, 112 }
qa.slideTime, qa.slideMin = 0.6, 0.08 -- matches the 0.6 s drawer sounds
qa.bounce = 0.3 -- rebound restitution
qa.openSound, qa.closeSound = "LeftGlueScreenPopUpShort", "LeftGlueScreenPopDownShort"
qa.longPress = 0.5
qa.flashTime = 0.3
qa.page = "actions"
-- The gold tab's place per page (Game Menu, Actions, then Addons).
qa.tabX = { game = 24, actions = 201.5, minimap = 379 }
qa.gold = { 0.94, 0.71, 0.33 }
qa.white = { 0.95, 0.92, 0.87 }
qa.grey = { 0.66, 0.65, 0.63 }
qa.dark = { 0.06, 0.04, 0.01 }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function CallGlobal(name, a, b)
  local f = Global(name)
  if type(f) ~= "function" then return nil end
  local ok, value = pcall(f, a, b)
  if ok then return value end
  return nil
end

local function SlotCount()
  local n = tonumber(Global("HUD_QUICK_ACTION_SLOTS"))
  if n and n > 0 then return n end
  return 8
end

qa.SlotCount = SlotCount

local function SlotKey(i)
  return CallGlobal("HUD_QuickActionSlotKey", i)
end

-- Layout -----------------------------------------------------------------

-- Regions and texts with their reference-pixel places, so the drawer can be
-- laid out again when the screen height changes.
qa.rects, qa.texts = {}, {}

function qa.ApplyRect(r)
  local k = qa.k
  r.region:ClearAllPoints()
  r.region:SetWidth(r.w * k)
  r.region:SetHeight(r.h * k)
  r.region:SetPoint("TOPLEFT", r.parent, "TOPLEFT", r.x * k, -r.y * k)
end

function qa.Rect(region, parent, x, y, w, h)
  local r = { region = region, parent = parent, x = x, y = y, w = w, h = h }
  table.insert(qa.rects, r)
  if qa.k then qa.ApplyRect(r) end
  return r
end

-- FontString:SetFont can draw larger than a font object at the same number,
-- so the factor is measured once.
function qa.FontRecord()
  if qa.fontRecord then return qa.fontRecord end
  local record = { path = "Fonts\\FRIZQT__.TTF", factor = 1 }
  pcall(function()
    local sample = qa.drawer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sample:Hide()
    sample:SetText("Quick Menu")
    local path, base = sample:GetFont()
    base = tonumber(base)
    if type(path) == "string" and string.find(string.lower(path), "fonts[\\/]") then
      record.path = path
    end
    if not base or base <= 0 then return end
    local before = tonumber(sample:GetStringWidth()) or 0
    sample:SetFont(record.path, base * 2)
    local after = tonumber(sample:GetStringWidth()) or 0
    if before > 0 and after > before * 1.05 then
      record.factor = (before * 2) / after
    end
  end)
  qa.fontRecord = record
  return record
end

-- Sets the size, smaller when the text is wider than its space.
function qa.ApplyText(t)
  local k = qa.k
  local record = qa.FontRecord()
  local size = t.size * k * record.factor
  local function Set()
    pcall(t.region.SetFont, t.region, record.path, math.max(7, math.floor(size + 0.5)))
  end
  Set()
  local width = tonumber(t.region:GetStringWidth()) or 0
  if t.fit and width > t.fit * k then
    size = size * t.fit * k / width
    Set()
  end
  t.region:ClearAllPoints()
  t.region:SetPoint(t.point, t.parent, "TOPLEFT", t.x * k, -t.y * k)
end

-- `point` (LEFT or CENTER) of the text at (x, y); `fit` is its widest.
function qa.Text(parent, size, color, point, x, y, fit)
  local region = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  region:SetTextColor(color[1], color[2], color[3])
  pcall(region.SetShadowColor, region, 0, 0, 0, 1)
  pcall(region.SetShadowOffset, region, 1, -1)
  region:SetJustifyH(point)
  local t = { region = region, parent = parent, size = size, point = point,
    x = x, y = y, fit = fit }
  table.insert(qa.texts, t)
  return t
end

function qa.SetText(t, text)
  if t.text == text and t.k == qa.k then return end
  t.text = text
  t.k = qa.k
  t.region:SetText(text)
  if qa.k then qa.ApplyText(t) end
end

function qa.Texture(parent, layer, name, x, y, w, h)
  local tex = parent:CreateTexture(nil, layer)
  if name then tex:SetTexture(ART .. name) end
  local rect = qa.Rect(tex, parent, x, y, w, h)
  return tex, rect
end

-- A category title over its rule; `y` is the title's centre.
function qa.Section(page, y, text)
  local section = { title = qa.Text(page, 28, qa.gold, "LEFT", 33, y, 500) }
  local _, line = qa.Texture(page, "ARTWORK", "line", 28, y + 15, 532, 8)
  section.line = line
  qa.SetText(section.title, text)
  return section
end

function qa.PlaceSection(section, y)
  section.title.y = y
  section.line.y = y + 15
  if qa.k then
    qa.ApplyText(section.title)
    qa.ApplyRect(section.line)
  end
end

-- UIParent reports 768 at any UI scale, so the screen height in its units is
-- that over its scale (emulator 2026-12-01, scale 0.9).
function qa.ScreenHeight()
  local height = tonumber(UIParent:GetHeight()) or 768
  local ok, scale = pcall(UIParent.GetEffectiveScale, UIParent)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  if height <= 0 then height = 768 end
  return height / scale
end

-- Laid out for the current screen height.
function qa.Layout()
  local height = qa.ScreenHeight()
  local k = height / qa.height
  if qa.k and math.abs(qa.k - k) < 0.001 then return true end
  qa.k = k
  qa.drawer:SetWidth(qa.width * k)
  qa.drawer:SetHeight(height)
  local n
  for n = 1, table.getn(qa.rects) do qa.ApplyRect(qa.rects[n]) end
  for n = 1, table.getn(qa.texts) do
    qa.ApplyText(qa.texts[n])
    qa.texts[n].k = k
  end
  qa.Place(qa.slide or 0)
  return true
end

-- Sliding ----------------------------------------------------------------

-- 0 is off screen, 1 fully open.
function qa.Place(slide)
  qa.slide = slide
  qa.drawer:ClearAllPoints()
  qa.drawer:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT",
    (1 - slide) * qa.width * (qa.k or 1), 0)
end

-- Soft bounce, as Warfront's Active Front drawer (user request 2026-12-03):
-- an eased approach, then two low rebounds (about 9 % then 1 % of the travel)
-- as sine arcs, never past the target. Same curve opening and closing.
function qa.SoftBounce(p)
  if p >= 1 then return 1 end
  local r = qa.bounce
  local fall = 1 / (1 + 2 * r + 2 * r * r)
  if p < fall then
    local t = p / fall
    return math.sin(t * math.pi / 2) * 0.35 + t * t * 0.65
  end
  local t = (p - fall) / fall
  local span = 2 * r
  if t < span then return 1 - r * r * math.sin(t / span * math.pi) end
  t = t - span
  span = 2 * r * r
  if t < span then return 1 - r * r * r * r * math.sin(t / span * math.pi) end
  return 1
end

-- Touching anywhere outside closes the drawer (user request 2026-12-01). A
-- full-screen frame under it takes taps, so the spells and the world there do
-- not react. A moving touch sends no mouse event to any frame and a held stick
-- freezes the cursor, so those two are read each frame.
qa.outside = {}

function qa.CloseOutside()
  local out = qa.outside
  if qa.picker and qa.picker.shown then
    qa.picker.Close()
    return
  end
  -- A native menu's own dismissing tap leaves the drawer open.
  if out.pickerAt and GetTime() - out.pickerAt < 0.4 then return end
  if not qa.open then return end
  out.closedAt = GetTime()
  qa.Close()
end

function qa.WatchOutside()
  local out = qa.outside
  local now = GetTime()
  local picker = Global("DropDownList1")
  if picker and picker:IsShown() then out.pickerAt = now end

  local stick = M.moveStick
  local moving = stick and stick.moving and true or false
  if moving and out.stick == false then qa.Close() end
  out.stick = moving
  -- A drag may be a finger moving over the list.
  if qa.picker and qa.picker.shown then
    out.movedAt = nil
    return
  end

  -- One jump is a tap (the frame's business); a run of moves is a drag.
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not x or not y then return end
  if out.x and (math.abs(x - out.x) > 1 or math.abs(y - out.y) > 1) then
    local left = qa.drawer:GetLeft()
    local scale = qa.drawer:GetEffectiveScale()
    local drag = out.movedAt and now - out.movedAt < 0.15
    out.movedAt = now
    if drag and left and scale and x < left * scale and not qa.anim then
      qa.CloseOutside()
    end
  end
  out.x, out.y = x, y
end

-- Child OnUpdate, so it runs only while the drawer is drawn. The client passes
-- no reliable elapsed: progress is measured against GetTime.
function qa.Step()
  if qa.open then
    pcall(qa.WatchOutside)
    if qa.page == "game" and qa.micro then pcall(qa.micro.Drag) end
  end
  qa.StepTab()
  local a = qa.anim
  if not a then return end
  local p = (GetTime() - a.start) / a.time
  if p >= 1 then
    qa.anim = nil
    qa.Place(a.to)
    if a.to == 0 then
      qa.drawer:Hide()
      qa.UpdateCatcher()
    end
    return
  end
  qa.Place(a.from + (a.to - a.from) * qa.SoftBounce(p))
end

function qa.Animate(to)
  local from = qa.slide or 0
  -- A drawer caught half way only has the rest to go.
  local left = math.abs(to - from)
  qa.anim = { from = from, to = to, start = GetTime(),
    time = math.max(qa.slideMin, qa.slideTime * left) }
end

function qa.Sound(name)
  if type(PlaySoundFile) == "function" then
    pcall(PlaySoundFile, SOUNDS .. name .. ".wav")
  end
end

function qa.IsOpen()
  return qa.open and true or false
end

function qa.Open()
  if qa.open then return end
  if not qa.Build() or not qa.Layout() then return end
  qa.open = true
  qa.SetCustomize(false)
  qa.SetPage("game")
  qa.Place(qa.slide or 0)
  qa.outside = {}
  qa.drawer:Show()
  qa.UpdateCatcher()
  qa.Animate(1)
  qa.Sound(qa.openSound)
end

function qa.UpdateCatcher()
  local picker = qa.picker
  if qa.drawer:IsShown() or (picker and picker.frame and picker.frame:IsShown()) then
    qa.catcher:Show()
  else
    qa.catcher:Hide()
  end
end

function qa.Close()
  if not qa.open then return end
  if qa.picker then qa.picker.Close() end
  if qa.mapIcons then pcall(qa.mapIcons.Reset) end
  qa.open = nil
  qa.Animate(0)
  qa.Sound(qa.closeSound)
end

-- The touch that closed the drawer may still end as a click on the HUD button.
function qa.Toggle()
  local closedAt = qa.outside.closedAt
  if qa.open then
    qa.Close()
  elseif not closedAt or GetTime() - closedAt > 0.5 then
    qa.Open()
  end
end

-- Holding the HUD button opens the radial menu. A held touch gets OnMouseDown
-- and OnMouseUp ~0.44 s in and no OnClick, a tap all three in one frame: an
-- OnMouseUp with no click by the next frame is a hold.
qa.menuHold = {}

function qa.MenuClick()
  local hold = qa.menuHold
  hold.upAt = nil
  if hold.frame then hold.frame:Hide() end
  qa.Toggle()
end

function qa.HookMenu(button)
  local hold = qa.menuHold
  if hold.frame or type(button.HookScript) ~= "function" then return end
  hold.frame = CreateFrame("Frame", nil, button)
  hold.frame:Hide()
  pcall(button.HookScript, button, "OnMouseUp", function()
    hold.upAt = GetTime()
    hold.frame:Show()
  end)
  hold.frame:SetScript("OnUpdate", function()
    if not hold.upAt or GetTime() <= hold.upAt then return end
    hold.upAt = nil
    hold.frame:Hide()
    local radial = M.radial
    if not radial or not radial.MenuHoldEnabled() or radial.IsOpen() then return end
    qa.Close()
    radial.Open()
  end)
end

-- Slots ------------------------------------------------------------------

function qa.Shade(slot)
  local flash = slot.flashUntil and GetTime() < slot.flashUntil
  if not flash then slot.flashUntil = nil end
  local selected = slot.on or slot.pressed or flash
  selected = selected and true or false
  if slot.shaded == selected then return end
  slot.shaded = selected
  if selected then
    slot.selected:Show()
    slot.bed:Hide()
  else
    slot.selected:Hide()
    slot.bed:Show()
  end
end

function qa.SetSlotPlace(slot, column, y)
  slot.rect.x = qa.columns[column]
  slot.rect.y = y
  slot.label.x = qa.textLeft[column]
  slot.label.fit = qa.slotWidth - slot.label.x - 14
  slot.iconRect.x = (column == 1 and 54 or 57) - slot.iconRect.w / 2
  if qa.k then
    qa.ApplyRect(slot.rect)
    qa.ApplyRect(slot.iconRect)
    qa.ApplyText(slot.label)
  end
end

-- A rectangular button: bed, icon, label. `click` runs on a tap, `hold` on a
-- press of qa.longPress.
function qa.CreateSlot(page, iconSize, click, hold, height)
  local w, h = qa.slotWidth, height or qa.slotHeight
  local button = CreateFrame("Button", nil, page)
  local slot = { button = button, click = click, hold = hold }
  slot.rect = qa.Rect(button, page, qa.columns[1], qa.rows[1], w, h)
  slot.bed = qa.Texture(button, "BORDER", "button", -6, -8, w + 12, h + 15)
  slot.selected = qa.Texture(button, "BORDER", "button-selected", -6, -8, w + 12, h + 15)
  slot.selected:Hide()
  slot.icon = button:CreateTexture(nil, "ARTWORK")
  slot.iconRect = qa.Rect(slot.icon, button, 54 - iconSize / 2,
    h / 2 - iconSize / 2, iconSize, iconSize)
  slot.label = qa.Text(button, 25, qa.white, "LEFT", qa.textLeft[1], h / 2 - 3, 142)
  button:EnableMouse(true)
  button:SetScript("OnMouseDown", function()
    slot.pressed = true
    slot.pressedAt = GetTime()
    qa.Shade(slot)
  end)
  local function Release()
    slot.pressed = nil
    qa.Shade(slot)
  end
  -- A held touch gets OnMouseDown and OnMouseUp ~0.44 s in and no OnClick; a
  -- tap gets all three in one frame (emulator 2026-12-01). So an OnMouseUp
  -- with no click by the next frame is a hold.
  button:SetScript("OnMouseUp", function()
    Release()
    slot.upAt = GetTime()
  end)
  button:SetScript("OnUpdate", function()
    if not slot.upAt or GetTime() <= slot.upAt then return end
    slot.upAt = nil
    slot.pressedAt = nil
    -- No hold: a finger resting before it scrolls the list opens nothing.
    if slot.hold then
      slot.hold()
      qa.Refresh()
    end
  end)
  -- A finger that slides off sends no OnMouseUp.
  button:SetScript("OnLeave", Release)
  button:SetScript("OnHide", function()
    Release()
    slot.upAt = nil
  end)
  button:SetScript("OnClick", function()
    Release()
    slot.upAt = nil
    local held = slot.pressedAt and GetTime() - slot.pressedAt >= qa.longPress
    slot.pressedAt = nil
    if held and slot.hold then slot.hold() else slot.click() end
    qa.Refresh()
  end)
  return slot
end

-- The native handler, with the legacy `this` / `arg1` globals it may read.
function qa.RunSlot(i)
  local button = Global("QuickActionsButton" .. i)
  if not button then return end
  local ok, handler = pcall(button.GetScript, button, "OnClick")
  if not ok or type(handler) ~= "function" then return end
  local oldThis, oldArg1 = this, arg1
  this, arg1 = button, "LeftButton"
  qa.running = true
  pcall(handler, button, "LeftButton")
  qa.running = nil
  this, arg1 = oldThis, oldArg1
end

function qa.TapSlot(i)
  local slot = qa.slots[i]
  if qa.toggles[slot.key or ""] then
    local shown = slot.native
    if slot.expect ~= nil then shown = slot.expect end
    slot.expect = not shown
    slot.expectUntil = GetTime() + qa.expectTime
  else
    -- A short tap is over too soon to be seen.
    slot.flashUntil = GetTime() + qa.flashTime
  end
  qa.RunSlot(i)
end

function qa.PickSlot(i)
  if qa.slots[i] then qa.slots[i].expect = nil end
  qa.picking = true
  CallGlobal("HUD_OpenQuickActionMenu", i)
  qa.picking = nil
end

-- English labels in title case, as in the reference image.
function qa.TitleCase(text)
  if type(GetLocale) == "function" and GetLocale() ~= "enUS" then return text end
  return (string.gsub(text, "(%a)([%w']*)", function(first, rest)
    return string.upper(first) .. rest
  end))
end

function qa.RefreshSlot(i)
  local slot = qa.slots[i]
  local name = "QuickActionsButton" .. i
  local key = SlotKey(i) or ""
  local action = key ~= "" and CallGlobal("HUD_QuickActionByKey", key) or nil
  if type(action) ~= "table" then action = {} end

  -- The catalog's label names a global string (QUICKACTION_FOLLOW).
  local text = action.label
  if type(text) == "string" and type(Global(text)) == "string" then
    text = Global(text)
  else
    text = nil
  end
  if type(text) ~= "string" or text == "" then
    local caption = Global(name .. "Caption")
    text = caption and caption:GetText() or ""
  end
  qa.SetText(slot.label, qa.TitleCase(text))

  local path
  local art = qa.icons[key]
  if art then
    path = ART .. "icon-" .. art
  else
    path = action.icon
    if type(path) ~= "string" then path = nil end
  end
  if slot.path ~= path then
    slot.path = path
    if path then
      slot.icon:SetTexture(path)
      if art then
        slot.icon:SetTexCoord(0, 1, 0, 1)
      else
        slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      end
      slot.icon:Show()
    else
      slot.icon:Hide()
    end
    -- A square game icon fills its whole texture; the glyphs do not.
    slot.iconRect.w = art and 76 or 56
    slot.iconRect.h = slot.iconRect.w
    slot.iconRect.y = qa.slotHeight / 2 - slot.iconRect.h / 2
    qa.SetSlotPlace(slot, slot.column, slot.rect.y)
  end

  local active = Global(name .. "Active")
  local on = active and active:IsShown() and true or false
  slot.key = key
  slot.native = on
  if slot.expect ~= nil then
    if slot.expect == on or GetTime() >= slot.expectUntil then
      slot.expect = nil
    else
      on = slot.expect
    end
  end
  local editing = qa.picker and qa.picker.shown and qa.picker.index
  if editing then
    slot.on = editing == i
  else
    slot.on = on or qa.customize
  end
  qa.Shade(slot)
  if on and not qa.customize and not editing then
    slot.pill:Show()
  else
    slot.pill:Hide()
  end
end

function qa.Refresh()
  if not qa.open or not qa.drawer then return end
  if qa.page == "actions" then
    local i
    for i = 1, SlotCount() do
      if qa.slots[i] then pcall(qa.RefreshSlot, i) end
    end
    if qa.extra then pcall(qa.extra.Refresh) end
  elseif qa.page == "game" and qa.micro then
    pcall(qa.micro.Update)
  elseif qa.page == "minimap" and qa.mapIcons then
    pcall(qa.mapIcons.Update)
  end
end

-- Pages ------------------------------------------------------------------

function qa.SetCustomize(on)
  qa.customize = on and true or nil
  if not on and qa.picker then qa.picker.Close() end
  if qa.footer then
    qa.SetFooter(qa.footer, M.L(on and "CUSTOMIZE_HINT" or "CUSTOMIZE_SHORTCUTS"))
  end
  qa.Refresh()
end

-- A page's bottom rule and its gear + underlined label; `click` runs on a tap.
function qa.Footer(page, click)
  local f = {}
  local centerY = (qa.footerTop + 8 + qa.height - 20) / 2
  qa.Texture(page, "ARTWORK", "line", 28, qa.footerTop, 532, 8)
  local _, gear = qa.Texture(page, "ARTWORK", "gear", 151, centerY - 16.5, 33, 33)
  f.gear = gear
  f.text = qa.Text(page, 25, qa.gold, "LEFT", 197, centerY, 440)
  local line = page:CreateTexture(nil, "ARTWORK")
  line:SetTexture("Interface\\Buttons\\WHITE8X8")
  line:SetVertexColor(qa.gold[1], qa.gold[2], qa.gold[3])
  f.underline = qa.Rect(line, page, 197, centerY + 13, 222, 1.6)
  local button = CreateFrame("Button", nil, page)
  qa.Rect(button, page, 120, centerY - 32, 347, 64)
  button:SetFrameLevel(qa.drawer:GetFrameLevel() + 20) -- over a list's clipped rows
  button:EnableMouse(true)
  button:SetScript("OnClick", click)
  return f
end

function qa.SetFooter(f, text)
  qa.SetText(f.text, text)
  qa.PlaceFooter(f)
end

-- The gear and label are centred together, the underline spans the label.
function qa.PlaceFooter(f)
  if not qa.k then return end
  local width = (tonumber(f.text.region:GetStringWidth()) or 0) / qa.k
  local left = (qa.width - (46 + width)) / 2
  f.gear.x = left
  f.text.x = left + 46
  f.underline.x = left + 46
  f.underline.w = width
  qa.ApplyRect(f.gear)
  qa.ApplyText(f.text)
  qa.ApplyRect(f.underline)
end

-- The gold tab ----------------------------------------------------------

-- Sliding to another tab, its leading edge runs ahead and the other follows,
-- so it stretches (and thins a little) on the way. Three slices keep the
-- pointed ends. Each label whitens as the gold passes under it.
qa.tabWidth, qa.tabHeight, qa.tabTop = 183, 80, 115
qa.tabCap = 54 -- 108 of the art's 366 pixels
qa.tabStep = 177.5 -- between two tabs
qa.tabTime, qa.tabSquash = 0.24, 8

function qa.BuildTab()
  local chosen = CreateFrame("Frame", nil, qa.drawer)
  qa.tabRect = qa.Rect(chosen, qa.drawer, qa.tabX.game, qa.tabTop,
    qa.tabWidth, qa.tabHeight)
  chosen:SetFrameLevel(qa.drawer:GetFrameLevel() + 2)
  local cap, u = qa.tabCap, 108 / 366
  local function Part(x, w, from, to)
    local tex, rect = qa.Texture(chosen, "BORDER", "tab-selected-third",
      x, 0, w, qa.tabHeight)
    tex:SetTexCoord(from, to, 0, 1)
    return rect
  end
  qa.tabParts = {
    Part(0, cap, 0, u),
    Part(cap, qa.tabWidth - 2 * cap, u, 1 - u),
    Part(qa.tabWidth - cap, cap, 1 - u, 1),
  }
end

-- `left` and `right` are the gold's edges.
function qa.PlaceTab(left, right)
  qa.tabLeft, qa.tabRight = left, right
  local w = right - left
  local stretch = math.min(1, math.max(0, (w - qa.tabWidth) / qa.tabStep))
  local squash = stretch * qa.tabSquash
  local h = qa.tabHeight - squash
  local rect, parts = qa.tabRect, qa.tabParts
  rect.x, rect.y, rect.w, rect.h = left, qa.tabTop + squash / 2, w, h
  parts[1].h, parts[2].h, parts[3].h = h, h, h
  parts[2].w = w - 2 * qa.tabCap
  parts[3].x = w - qa.tabCap
  if qa.k then
    qa.ApplyRect(rect)
    local n
    for n = 1, 3 do qa.ApplyRect(parts[n]) end
  end
  local centre = (left + right) / 2
  local grey, white = qa.grey, qa.white
  local name, label
  for name, label in pairs(qa.tabs) do
    local near = 1 - math.abs(centre - qa.tabX[name] - qa.tabWidth / 2) / qa.tabStep
    near = math.min(1, math.max(0, near))
    label.region:SetTextColor(grey[1] + (white[1] - grey[1]) * near,
      grey[2] + (white[2] - grey[2]) * near,
      grey[3] + (white[3] - grey[3]) * near)
  end
end

-- At once while the drawer is not drawn, so it opens on its tab.
function qa.SetTab(page)
  local x = qa.tabX[page]
  local a = qa.tabAnim
  if not qa.drawer:IsShown() or not qa.tabLeft then
    qa.tabAnim = nil
    qa.PlaceTab(x, x + qa.tabWidth)
    return
  end
  if (a and a.toLeft or qa.tabLeft) == x then return end
  qa.tabAnim = { left = qa.tabLeft, right = qa.tabRight, toLeft = x,
    toRight = x + qa.tabWidth, start = GetTime() }
end

function qa.StepTab()
  local a = qa.tabAnim
  if not a then return end
  local p = (GetTime() - a.start) / qa.tabTime
  if p >= 1 then
    qa.tabAnim = nil
    qa.PlaceTab(a.toLeft, a.toRight)
    return
  end
  -- Ease-out for the front edge; a later ease-in-out for the back one.
  local q = 1 - math.min(1, p / 0.7)
  local lead = 1 - q * q * q
  local t = math.max(0, (p - 0.15) / 0.85)
  local trail = 4 * t * t * t
  if t >= 0.5 then
    local r = 2 - 2 * t
    trail = 1 - r * r * r / 2
  end
  local kl, kr = lead, trail
  if a.toLeft >= a.left then kl, kr = trail, lead end
  qa.PlaceTab(a.left + (a.toLeft - a.left) * kl,
    a.right + (a.toRight - a.right) * kr)
end

function qa.SetPage(page)
  if not qa.tabX[page] then page = "actions" end
  qa.page = page
  if qa.micro then pcall(qa.micro.SetCustomize, false) end
  if qa.mapIcons then pcall(qa.mapIcons.Reset) end
  if not qa.drawer then return end
  qa.SetTab(page)
  if page ~= "actions" then qa.SetCustomize(false) end
  local name
  for name in pairs(qa.pages) do
    if name == page then qa.pages[name]:Show() else qa.pages[name]:Hide() end
  end
  if page == "game" and qa.micro then pcall(qa.micro.Reset) end
  qa.Refresh()
end

function qa.BuildActions(page)
  qa.Section(page, 238, M.L("TARGETING"))
  qa.Section(page, 555, M.L("MOVEMENT_DISPLAY"))

  qa.slots = {}
  local count = SlotCount()
  local i
  for i = 1, count do
    local n = i
    local slot = qa.CreateSlot(page, 76, function()
      if qa.customize then qa.PickSlot(n) else qa.TapSlot(n) end
    end, function() qa.PickSlot(n) end)
    local index = count - i
    local row = math.floor(index / 2)
    slot.column = index - row * 2 + 1
    qa.SetSlotPlace(slot, slot.column, qa.rows[row + 1] or (728 + (row - 3) * 120))
    slot.pill = CreateFrame("Frame", nil, slot.button)
    qa.Rect(slot.pill, slot.button, 196, 65, 56, 30)
    qa.Texture(slot.pill, "BORDER", "toggle-on", 0, 0, 56, 30)
    local on = qa.Text(slot.pill, 19, qa.dark, "CENTER", 28, 14.5, 44)
    pcall(on.region.SetShadowColor, on.region, 0, 0, 0, 0)
    pcall(on.region.SetShadowOffset, on.region, 0, 0)
    qa.SetText(on, M.L("ON"))
    slot.pill:Hide()
    qa.slots[i] = slot
  end

  if qa.extra then pcall(qa.extra.Build, page) end

  qa.footer = qa.Footer(page, function() qa.SetCustomize(not qa.customize) end)
end

function qa.Build()
  if qa.drawer then return true end
  local catcher = CreateFrame("Button", nil, UIParent)
  qa.catcher = catcher
  catcher:Hide()
  catcher:SetFrameStrata("DIALOG")
  catcher:SetFrameLevel(0)
  catcher:SetAllPoints(UIParent)
  catcher:EnableMouse(true)
  -- One touch closes one thing: its click only counts without a press.
  catcher:SetScript("OnMouseDown", function()
    catcher.pressed = true
    qa.CloseOutside()
  end)
  catcher:SetScript("OnClick", function()
    if not catcher.pressed then qa.CloseOutside() end
    catcher.pressed = nil
  end)

  local drawer = CreateFrame("Frame", "UnrealUIMobileQuickMenu", UIParent)
  qa.drawer = drawer
  drawer:Hide()
  drawer:SetFrameStrata("DIALOG")
  drawer:SetFrameLevel(10)
  drawer:EnableMouse(true) -- taps never reach the HUD or the world under it
  local height = qa.ScreenHeight()
  qa.k = height / qa.height
  drawer:SetWidth(qa.width * qa.k)
  drawer:SetHeight(height)
  qa.Place(0)

  -- The shortcut list's narrower panel, cut in three columns so its 95 px
  -- corners keep their shape at the drawer's width.
  local cut, cap = 190 / 840, 95
  qa.Texture(drawer, "BORDER", "list-panel", 0, 0, cap, qa.height)
    :SetTexCoord(0, cut, 0, 1)
  qa.Texture(drawer, "BORDER", "list-panel", cap, 0, qa.width - 2 * cap, qa.height)
    :SetTexCoord(cut, 1 - cut, 0, 1)
  qa.Texture(drawer, "BORDER", "list-panel", qa.width - cap, 0, cap, qa.height)
    :SetTexCoord(1 - cut, 1, 0, 1)
  local faction = type(UnitFactionGroup) == "function" and UnitFactionGroup("player")
  local emblem = qa.Texture(drawer, "ARTWORK",
    faction == "Alliance" and "alliance" or "horde", 24, 34, 88, 88)
  -- Faint through the vertex colour: Texture:SetAlpha darkens here.
  emblem:SetVertexColor(1, 1, 1, 0.07)
  qa.Texture(drawer, "ARTWORK", "line", 90, 96, 460, 8)
  local title = qa.Text(drawer, 45, qa.gold, "CENTER", 286, 57, 400)
  qa.SetText(title, M.L("QUICK_MENU"))

  local close = CreateFrame("Button", nil, drawer)
  qa.Rect(close, drawer, 505, 14, 76, 76)
  qa.Texture(close, "BORDER", "close", 6, 10, 57, 57)
  close:EnableMouse(true)
  close:SetScript("OnClick", qa.Close)
  if UnrealUIMobile.padClose then UnrealUIMobile.padClose.Add(close) end

  -- One empty bar; the gold tab covers the chosen third.
  local bar = CreateFrame("Frame", nil, drawer)
  qa.Rect(bar, drawer, 0, 115, qa.width, 80)
  bar:SetFrameLevel(drawer:GetFrameLevel() + 1)
  qa.Texture(bar, "BORDER", "tab", 24, 4, 538, 71)
  qa.BuildTab()
  qa.tabs, qa.pages = {}, {}
  local function Tab(page, x, text)
    local button = CreateFrame("Button", nil, drawer)
    qa.Rect(button, drawer, x, 115, 179, 80)
    button:SetFrameLevel(drawer:GetFrameLevel() + 20) -- over a list's clipped rows
    button:EnableMouse(true)
    button:SetScript("OnClick", function() qa.SetPage(page) end)
    local label = qa.Text(button, 28, qa.white, "CENTER", 90, 40, 150)
    qa.SetText(label, text)
    qa.tabs[page] = label
    qa.pages[page] = CreateFrame("Frame", nil, drawer)
    qa.Rect(qa.pages[page], drawer, 0, 0, qa.width, qa.height)
  end
  Tab("game", 24, M.L("GAME_MENU"))
  Tab("actions", 203, M.L("ACTIONS"))
  Tab("minimap", 383, M.L("ADDONS"))

  qa.actionsPage = qa.pages.actions
  qa.gamePage = qa.pages.game
  qa.minimapPage = qa.pages.minimap
  qa.BuildActions(qa.actionsPage)

  local watch = CreateFrame("Frame", nil, drawer)
  local last = 0
  watch:SetScript("OnUpdate", function()
    qa.Step()
    local now = GetTime()
    if now - last < 0.25 then return end
    last = now
    if not qa.open then return end
    qa.Layout()
    CallGlobal("HUD_RefreshQuickActions")
    qa.Refresh()
  end)
  return true
end

-- Native buttons ----------------------------------------------------------

function qa.IsBezel(frame)
  if frame:GetObjectType() ~= "Frame" then return false end
  local regions = { frame:GetRegions() }
  if table.getn(regions) ~= 1 or regions[1]:GetObjectType() ~= "Texture" then
    return false
  end
  local path = regions[1]:GetTexture()
  return type(path) == "string"
    and string.find(string.lower(path), "ui-quickslot2", 1, true) ~= nil
end

local function Scale(frame)
  local ok, scale = pcall(frame.GetEffectiveScale, frame)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  return scale
end

-- A frame's centre in screen space, comparable across scales.
local function ScreenCentre(frame)
  local x, y = frame:GetCenter()
  if not x or not y then return nil end
  local scale = Scale(frame)
  return x * scale, y * scale
end

-- Only the bezel centred on the button is hidden: its neighbours keep theirs.
-- `st.homeX` / `homeY` is the native place of a button the addon moved, where
-- the client may draw its bezel again.
function qa.HideBezel(button, st)
  local parent = button:GetParent()
  local bx, by = ScreenCentre(button)
  if not parent or not bx then return end
  local near = 4 * Scale(button)
  local children = { parent:GetChildren() }
  local n
  for n = 1, table.getn(children) do
    local child = children[n]
    local ok, bezel = pcall(qa.IsBezel, child)
    if ok and bezel then
      local x, y = ScreenCentre(child)
      if x and ((math.abs(x - bx) < near and math.abs(y - by) < near)
        or (st.homeX and math.abs(x - st.homeX) < near
          and math.abs(y - st.homeY) < near)) then
        child:Hide()
        return true
      end
    end
  end
end

-- Round icon, ring and no bezel on a native button. `st` keeps its state.
function qa.StyleRound(st, button, name, path)
  local icon = Global(name .. "Mobile_mobileIcon")
  if not icon then return end
  if not st.ring then
    st.ring = button:CreateTexture(nil, "ARTWORK")
    st.ring:SetTexture(round.ringPath)
    st.ring:SetPoint("CENTER", button, "CENTER", 0, 0)
    st.tries = 8
  end
  local size = tonumber(button:GetWidth()) or 0
  if size <= 0 then return end
  local current = icon:GetTexture()
  if type(current) ~= "string"
    or not string.find(string.lower(current), string.lower(path.key), 1, true)
    or (path.avoid and string.find(string.lower(current), path.avoid, 1, true)) then
    icon:SetTexture(path.full)
    st.size = nil
  end
  local scale = round.Scale(button)
  if st.size ~= size or st.scale ~= scale then
    st.size, st.scale = size, scale
    local S = size * round.iconShare
    st.ring:SetWidth(S)
    st.ring:SetHeight(S)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    icon:SetWidth(S * round.ringDisc)
    icon:SetHeight(S * round.ringDisc)
  end
  st.ring:Show()
  icon:SetTexCoord(0, 1, 0, 1)
  local fill = Global(name .. "Mobile_mobileFill")
  if fill then fill:Hide() end
  if st.tries > 0 then
    st.tries = st.tries - 1
    local ok, done = pcall(qa.HideBezel, button, st)
    if ok and done then st.tries = 0 end
  end
end

qa.menu = {}
qa.menuPath = { key = "hud-quick-menu", full = TEXTURES .. "hud-quick-menu" }

-- Under the minimap (user request 2026-12-01): the centre's distance from the
-- screen's right and top edges, in pixels of a reference screenshot 888 high.
-- That is its default; Edit Mode moves and scales it (user request
-- 2026-12-08).
qa.menuRight, qa.menuTop, qa.menuScreen = 63, 335, 888
qa.menuMoverId = "mobilequickmenu"
qa.menu.factor = 1

-- The button at Edit Mode's scale; its ring and icon follow its width
-- (qa.StyleRound).
function qa.SizeMenu(button)
  local base = qa.menu.base
  if not base then return end
  local w, h = base.w * qa.menu.factor, base.h * qa.menu.factor
  if math.abs((tonumber(button:GetWidth()) or 0) - w) < 0.5
    and math.abs((tonumber(button:GetHeight()) or 0) - h) < 0.5 then
    return
  end
  button:SetWidth(w)
  button:SetHeight(h)
end

function qa.RescaleMenu(factor)
  qa.menu.factor = factor
  local button = Global("QuickActionsButton")
  if not button then return end
  pcall(qa.SizeMenu, button)
  pcall(qa.StyleRound, qa.menu, button, "QuickActionsButton", qa.menuPath)
end

-- The Edit Mode anchor, once the profile is loaded and the size is read.
-- x, y: the default place; r: the button's scale against UIParent's.
function qa.MenuAnchor(x, y, r)
  local U, base = UnrealUI, qa.menu.base
  if qa.menu.anchor or not base or not U or not U.db
    or type(U.RegisterMover) ~= "function" then
    return qa.menu.anchor
  end
  local anchor = CreateFrame("Frame", "UnrealUIMobileQuickMenuAnchor", UIParent)
  anchor:SetWidth(base.w * r)
  anchor:SetHeight(base.h * r)
  anchor:SetPoint("CENTER", UIParent, "TOPRIGHT", x, y)
  qa.menu.anchor = anchor
  U.RegisterMover(qa.menuMoverId, anchor, {
    label = M.L("QUICK_MENU"),
    default = { point = "CENTER", relativePoint = "TOPRIGHT", x = x, y = y },
    visible = function() return not qa.PadHidden() end,
    inputStrata = "HIGH",
    -- A swipe on it moved nothing (user report and emulator 2026-12-08).
    touchRect = true,
    scalable = true,
    onScale = qa.RescaleMenu,
    resettable = true,
  })
  return anchor
end

-- A width `w` (the button's units) the player can see and tap: 3% to 40% of
-- the screen height, the bounds qa.MenuLost uses. False while UIParent has no
-- size yet.
function qa.MenuWidthOk(button, w)
  local sh = (tonumber(UIParent:GetTop()) or 0) * Scale(UIParent)
  if sh <= 0 then return false end
  local px = (tonumber(w) or 0) * Scale(button)
  return px >= sh * 0.03 and px <= sh * 0.4
end

function qa.PlaceMenu(button)
  if type(InCombatLockdown) == "function" then
    local ok, locked = pcall(InCombatLockdown)
    if ok and locked and locked ~= 0 then return end
  end
  local r = Scale(button) / Scale(UIParent)
  if not qa.menu.base then
    -- Read once, as every later size is this times the Edit Mode scale: a size
    -- read while the client is still laying out its HUD is not kept, or the
    -- button stays that size and the safety net below cannot bring it back.
    local w, h = tonumber(button:GetWidth()), tonumber(button:GetHeight())
    if w and h and w > 0 and h > 0 and qa.MenuWidthOk(button, w) then
      qa.menu.base = { w = w, h = h }
    end
  end
  -- Read before the first move: the client's bezel is drawn there.
  if not qa.menu.homeX then
    qa.menu.homeX, qa.menu.homeY = ScreenCentre(button)
  end
  local unit = qa.ScreenHeight() / qa.menuScreen
  local x, y = -qa.menuRight * unit, -qa.menuTop * unit
  local anchor = qa.MenuAnchor(x, y, r)
  local to, toPoint = UIParent, "TOPRIGHT"
  if anchor then
    qa.SizeMenu(button)
    to, toPoint, x, y = anchor, "CENTER", 0, 0
  else
    -- UIParent units to the button's own.
    x, y = x / r, y / r
  end
  if button:GetNumPoints() == 1 then
    local point, rel, relPoint, px, py = button:GetPoint(1)
    if point == "CENTER" and rel == to and relPoint == toPoint
      and px and py and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
      return
    end
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", to, toPoint, x, y)
end

-- While the pad is the input in use (bar.active, not just connected; a touch
-- brings them back; user request 2026-12-06) the Quick Menu button and the
-- pinned action icons are off: Start opens the drawer (quickpad.lua). Faded,
-- not hidden: the watch frame below is the menu button's child and its tick
-- must keep running to bring them back.
function qa.PadHidden()
  local bar = M.gamepadBar
  return bar and bar.active and true or false
end

function qa.PadHide(st, button)
  local hide = qa.PadHidden()
  if hide == (st.padHid and true or false) then return end
  st.padHid = hide
  pcall(button.SetAlpha, button, hide and 0 or 1)
  pcall(button.EnableMouse, button, not hide)
end

-- In Edit Mode a tap on the button selects its anchor: the button took the tap
-- and opened the menu (user report 2026-12-08). Held off on every tick, as
-- qa.PadHide may turn the mouse back on.
function qa.EditMouse(button)
  local U = UnrealUI
  local editing = U and U.IsUnlocked and U.IsUnlocked() and true or false
  if editing then
    pcall(button.EnableMouse, button, false)
  elseif qa.menu.editing then
    pcall(button.EnableMouse, button, not qa.PadHidden())
  end
  qa.menu.editing = editing
end

-- Safety net (user report 2026-12-09: a player lost the button until Reset).
-- A button that stays off the screen or at an unusable size goes back to its
-- default place and scale; one that stays invisible while no pad is the input
-- only gets its alpha back. Seen on 8 ticks in a row (about 2 s), outside Edit
-- Mode and combat, and tried twice at most so a layout that is simply not ready
-- cannot make it loop.
qa.menu.bad, qa.menu.rescues = 0, 0

function qa.MenuLost(button)
  local sw = (tonumber(UIParent:GetRight()) or 0) * Scale(UIParent)
  local sh = (tonumber(UIParent:GetTop()) or 0) * Scale(UIParent)
  if sw <= 0 or sh <= 0 then return false end
  local x, y = ScreenCentre(button)
  if not x or not y then return "place" end
  if x < 0 or y < 0 or x > sw or y > sh then return "place" end
  if not qa.MenuWidthOk(button, button:GetWidth()) then return "place" end
  -- A faint button may be an opacity the player saved in the client's layout.
  if (tonumber(button:GetAlpha()) or 1) < 0.05 and not qa.PadHidden() then
    return "alpha"
  end
  return false
end

function qa.RescueMenu(button)
  local st, U = qa.menu, UnrealUI
  if st.rescues >= 2 or not U or not st.anchor then return end
  if (U.IsUnlocked and U.IsUnlocked()) or qa.PadHidden() then
    st.bad = 0
    return
  end
  if type(InCombatLockdown) == "function" then
    local ok, locked = pcall(InCombatLockdown)
    if ok and locked and locked ~= 0 then return end
  end
  local ok, lost = pcall(qa.MenuLost, button)
  if not ok or not lost then
    st.bad = 0
    return
  end
  st.bad = st.bad + 1
  if st.bad < 8 then return end
  st.bad, st.rescues = 0, st.rescues + 1
  pcall(button.SetAlpha, button, 1)
  if lost ~= "place" then return end
  if type(U.SetMoverScale) == "function" then pcall(U.SetMoverScale, qa.menuMoverId, 100) end
  if type(U.ResetMoverPosition) == "function" then pcall(U.ResetMoverPosition, qa.menuMoverId) end
  st.factor = 1
  pcall(qa.SizeMenu, button)
  pcall(qa.PlaceMenu, button)
end

-- The client's buttons sit in HIGH, the addon windows' own strata
-- (mobile/bags.lua), where a client button takes the tap through the window
-- drawn over it (user report 2026-12-14: the bags opened the Quick Menu;
-- reproduced on MuMu). Under the windows, as the other HUD icons.
function qa.UnderWindows(button)
  local ok, strata = pcall(button.GetFrameStrata, button)
  if ok and strata == "HIGH" then pcall(button.SetFrameStrata, button, "MEDIUM") end
end

function qa.StyleMenu()
  local button = Global("QuickActionsButton")
  if not button then return end
  qa.PadHide(qa.menu, button)
  qa.EditMouse(button)
  pcall(qa.RescueMenu, button)
  local ok, handler = pcall(button.GetScript, button, "OnClick")
  if ok and handler ~= qa.MenuClick then button:SetScript("OnClick", qa.MenuClick) end
  qa.HookMenu(button)
  -- Styled first: the bezel is matched at the native place.
  qa.StyleRound(qa.menu, button, "QuickActionsButton", qa.menuPath)
  qa.PlaceMenu(button)
  qa.UnderWindows(button)
  if M.hudArc then M.hudArc.Lift(button) end
end

-- A slot the player pinned is drawn by the client outside its drawer.
qa.pinned = {}

-- No name over a HUD icon (user request 2026-12-01). The client shows it again
-- on its refreshes, so this also follows them.
function qa.HideCaptions()
  local i
  for i = 1, SlotCount() do
    local caption = Global("QuickActionsButton" .. i .. "Caption")
    local plate = Global("QuickActionsButton" .. i .. "CaptionPlate")
    if caption and caption:IsShown() then caption:Hide() end
    if plate and plate:IsShown() then plate:Hide() end
  end
end

-- An active HUD action is lit: a dark glyph on a gold disc and a halo, instead
-- of the client's square (user requests 2026-12-01). The client creates
-- <name>Active and the MUI_* rims on the first toggle and keeps Active's shown
-- flag as the state, so they are only made invisible. The halo is hollow: its
-- order against the icon does not matter.
qa.haloShare = 0.62 -- the disc's radius in the halo texture
qa.rims = { "cornerTL", "cornerTR", "cornerBL", "cornerBR",
  "rimTop", "rimBottom", "rimLeft", "rimRight" }

function qa.StyleActive(st, button, name)
  local active = Global(name .. "Active")
  local n
  if active then active:SetAlpha(0) end
  for n = 1, table.getn(qa.rims) do
    local rim = Global(name .. "MUI_" .. qa.rims[n])
    if rim then rim:SetAlpha(0) end
  end
  st.on = active and active:IsShown() and true or false
  if st.on then
    if not st.halo then
      st.halo = button:CreateTexture(nil, "BORDER")
      st.halo:SetTexture(TEXTURES .. "qa-active-halo")
      st.halo:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
    local disc = (tonumber(button:GetWidth()) or 68) * round.iconShare * round.ringDisc
    st.halo:SetWidth(disc / qa.haloShare)
    st.halo:SetHeight(disc / qa.haloShare)
    st.halo:Show()
  elseif st.halo then
    st.halo:Hide()
  end
end

function qa.StylePinned()
  pcall(qa.HideCaptions)
  local i
  for i = 1, SlotCount() do
    local name = "QuickActionsButton" .. i
    local button = Global(name)
    if button and button:IsVisible() then
      local st = qa.pinned[i]
      if not st then
        st = {}
        qa.pinned[i] = st
      end
      qa.PadHide(st, button)
      pcall(qa.StyleActive, st, button, name)
      local art = qa.icons[SlotKey(i) or ""]
      if art then
        local key = "qa-" .. art .. (st.on and "-on" or "")
        qa.StyleRound(st, button, name, { key = key, full = TEXTURES .. key,
          avoid = not st.on and "-on" or nil })
      elseif st.ring then
        st.ring:Hide()
      end
      if not st.burst then
        st.burst = true
        local n = i
        -- The spells' press flash, for actions that do not stay on (user
        -- request 2026-12-01). Not for a tap in the drawer.
        pcall(round.burst.Install, name, function()
          return not qa.running and not qa.toggles[SlotKey(n) or ""]
        end)
      end
      qa.UnderWindows(button)
      if M.hudArc then M.hudArc.Lift(button) end
      if qa.mover then pcall(qa.mover.Attach, i, button) end
    end
  end
end

-- The client may still open its own drawer (not through the HUD button).
function qa.HideNativeDrawer()
  local drawer = Global("QuickActionsDrawer")
  if not drawer or not drawer:IsShown() then return end
  drawer:Hide()
  qa.Toggle()
end

-- The client's own layout draws every bezel again (seen on pinning a slot,
-- emulator 2026-12-01).
function qa.BezelsAgain()
  qa.menu.tries = 8
  local i
  for i = 1, SlotCount() do
    if qa.pinned[i] then qa.pinned[i].tries = 8 end
  end
  -- At once: the bezels are matched at the native places, then moved icons
  -- (quickmove.lua) go back where the player put them.
  pcall(qa.StyleMenu)
  pcall(qa.StylePinned)
end

-- The client may set the art again through a local reference, so a child of
-- the opening button re-checks it while it is shown.
function qa.Attach()
  if qa.attached then return true end
  local menu = Global("QuickActionsButton")
  local drawer = Global("QuickActionsDrawer")
  if not menu or not drawer or not Global("QuickActionsButton1") then return false end
  drawer:Hide()
  local watch = CreateFrame("Frame", nil, menu)
  local last = 0
  watch:SetScript("OnShow", function()
    qa.menu.tries = 8
    pcall(qa.StyleMenu)
  end)
  watch:SetScript("OnUpdate", function()
    local now = GetTime()
    if now - last < 0.25 then return end
    last = now
    pcall(qa.StyleMenu)
    pcall(qa.StylePinned)
    if qa.micro then
      pcall(qa.micro.HideFinder)
      pcall(qa.micro.HideNative)
    end
    if qa.mapIcons then pcall(qa.mapIcons.HideAddons) end
  end)
  pcall(qa.StyleMenu)
  if qa.micro then pcall(qa.micro.HideNative) end
  if type(hooksecurefunc) == "function" then
    if type(Global("HUD_ToggleQuickActions")) == "function" then
      pcall(hooksecurefunc, "HUD_ToggleQuickActions", qa.HideNativeDrawer)
    end
    if type(Global("HUD_RefreshQuickActions")) == "function" then
      pcall(hooksecurefunc, "HUD_RefreshQuickActions", qa.StylePinned)
    end
    if type(Global("HUD_LayoutQuickActions")) == "function" then
      pcall(hooksecurefunc, "HUD_LayoutQuickActions", qa.BezelsAgain)
    end
    if type(Global("HUD_SetQuickActionSlot")) == "function" then
      pcall(hooksecurefunc, "HUD_SetQuickActionSlot", function() qa.Refresh() end)
    end
  end
  if qa.picker then qa.picker.Hook() end
  qa.attached = true
  return true
end

-- Same login fallback as roundbuttons.lua: events are existence-only here.
-- No give-up: a new character's first login can sit in its intro for longer
-- than any fixed wait, and every character must end up with the mobile HUD.
local driver = CreateFrame("Frame", nil, UIParent)
local lastTry = 0
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - lastTry < 1 then return end
  lastTry = now
  if qa.Attach() then
    if M.LoginMark then M.LoginMark("quick actions") end
    driver:SetScript("OnUpdate", nil)
  end
end)
