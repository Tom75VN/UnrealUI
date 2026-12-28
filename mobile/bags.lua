-- unrealUI :: mobile/bags.lua
--
-- Mobile client: the "Inventory" bag window (user request 2026-12-01: the
-- mockup's look on mobile only; the desktop bags keep their own design).
-- Opened by the Game Menu's Bags button (quickmicrobar.lua), and docked beside
-- the merchant (merchant.lua), bank (bank.lua) and mailbox (mail.lua) windows; the
-- client's own bag window stays for whatever else opens it itself and for Bag
-- Settings' "Default bags". The bank window is built from this file's parts:
-- where one takes an `owner`, that is the window's table (this one if nil).
--
-- Tabs: All Items, Categories, Keyring, Bag Slots (a tap selects a bag slot:
-- "Remove bag" below for an equipped one (its items move to the other bags
-- first), the bags to equip listed for an empty one; user request 2026-12-04). Tool row: search, Sort,
-- Stack and the "..." menu (bagsmenu.lua). The Categories tab is laid out by
-- bagscategories.lua. Footer: free slots and money. A tap on an item opens
-- bagsdetail.lua's panel.
--
-- Positions are reference units of the mockup times bw.k, at scale 1
-- (frames.root_scale_reaches_textures_not_text). The grid sits on an inner
-- frame inside a clipping ScrollFrame and is moved by re-anchoring it; a
-- moving touch is only visible as a moving cursor (quickmicrobar.lua
-- micro.Drag). Slots are plain addon buttons: using and moving items from one
-- needs no template (items.addon_item_use_questitem_v2).
--
-- The search field is a scriptless EditBox read by polling
-- (widgets.editbox_focus_crash); whether a phone raises its keyboard for it is
-- unknown (mobile.editbox_onscreen_keyboard).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = {}
M.bags = bw

bw.name = "UnrealUIMobileBags"
bw.art = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\bags\\"
bw.mobileArt = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
bw.media = "Interface\\AddOns\\unrealUI\\media\\"
-- The glow round the slot the item panel or a move is on.
bw.markArt = bw.media .. "Textures\\modern-wow\\ui\\talents\\icon-alert"

-- Window, detail panel and screen room, in reference units. The height is
-- the screen's less a margin, so every phone gets the full height.
bw.width, bw.margin = 930, 30
bw.screenWidth, bw.screenHeight = 1500, 800
bw.right = 16
bw.unit, bw.smallUnit = 0.7, 0.5      -- frame rim: units per art pixel
bw.side = 24
bw.columns, bw.pitch, bw.slot = 9, 98, 90
bw.rowPitch = 98
bw.moreWidth = 72
bw.gridTop, bw.footer = 208, 66
bw.buildPerPass = 20                  -- new slot buttons per pass
bw.font = { title = 30, tab = 20, tool = 20, count = 19, head = 21, foot = 20 }
bw.gold = { 1.00, 0.82, 0.00 }
bw.light = { 0.96, 0.92, 0.82 }
bw.dim = { 0.80, 0.76, 0.66 }
bw.off = { 0.50, 0.48, 0.44 }
bw.bagIds = { 0, 1, 2, 3, 4 }
bw.keyring = -2
bw.quality = {
  [2] = { 0.12, 1.00, 0.00 }, [3] = { 0.00, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1.00, 0.50, 0.00 },
}
bw.quest = { 225 / 255, 67 / 255, 67 / 255 } -- core/media.lua M.slotBorder.quest

-- Journal art: art width, bottom row, canvas width, height, top row (0); the
-- frame border is mobile/frameborder.lua's. Three-slice families:
-- left, right art width, art height, left, right, height canvas.
bw.pieces = {
  Content_Tile = { 128, 64, 128, 64 },
  Header_Background = { 2048, 94, 2048, 128 },
  Description_Divider = { 512, 16, 512, 16 },
}
bw.slices = {
  Tab_Normal = { 32, 32, 59, 32, 32, 64 },
  Tab_Selected = { 32, 32, 59, 32, 32, 64 },
  Button_Dark = { 64, 64, 96, 64, 64, 128 },
  Button_Gold = { 64, 64, 96, 64, 64, 128 },
  Row_Normal = { 32, 32, 76, 32, 32, 128 },
  Row_Selected = { 32, 32, 80, 32, 32, 128 },
}

bw.view = "all"
bw.bagView = 0
bw.offset, bw.content = 0, 0
bw.buttons = {}
bw.specialty = {}

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function bw.Coords(piece)
  local box = bw.pieces[piece]
  if box then
    return 0, box[1] / box[3], (box[5] or 0) / box[4], box[2] / box[4]
  end
  local _, _, family, part = string.find(piece, "^(.+)_([LMR])$")
  local slice = family and bw.slices[family]
  if not slice then return 0, 1, 0, 1 end
  local bottom = slice[3] / slice[6]
  if part == "L" then return 0, slice[1] / slice[4], 0, bottom end
  if part == "R" then return 0, slice[2] / slice[5], 0, bottom end
  return 0, 1, 0, bottom
end

function bw.SetArt(texture, piece)
  if not texture or texture.uuiPiece == piece then return end
  texture:SetTexture(UnrealUIMobile.uiArt.Path(piece)) -- mobile/uiart.lua
  texture:SetTexCoord(bw.Coords(piece))
  texture.uuiPiece = piece
end

function bw.Art(owner, layer, piece)
  local texture = owner:CreateTexture(nil, layer)
  bw.SetArt(texture, piece)
  return texture
end

function bw.Texture(owner, layer, path, size)
  local texture = owner:CreateTexture(nil, layer)
  texture:SetTexture(path)
  if size then
    texture:SetWidth(size * bw.k)
    texture:SetHeight(size * bw.k)
  end
  return texture
end

-- A three-slice face over `owner`, `height` reference units high.
function bw.Slices(owner, layer, family, height)
  local s = { family = family,
              L = bw.Art(owner, layer, family .. "_L"),
              M = bw.Art(owner, layer, family .. "_M"),
              R = bw.Art(owner, layer, family .. "_R") }
  local spec = bw.slices[family]
  local ratio = height * bw.k / spec[3]
  s.L:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
  s.L:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", 0, 0)
  s.L:SetWidth(spec[1] * ratio)
  s.R:SetPoint("TOPRIGHT", owner, "TOPRIGHT", 0, 0)
  s.R:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
  s.R:SetWidth(spec[2] * ratio)
  s.M:SetPoint("TOPLEFT", s.L, "TOPRIGHT", 0, 0)
  s.M:SetPoint("BOTTOMRIGHT", s.R, "BOTTOMLEFT", 0, 0)
  return s
end

function bw.SetSlices(s, family)
  if s.family == family then return end
  bw.SetArt(s.L, family .. "_L")
  bw.SetArt(s.M, family .. "_M")
  bw.SetArt(s.R, family .. "_R")
  s.family = family
end

-- The bronze frame border (mobile/frameborder.lua) and dark fill over the
-- whole of `window`.
function bw.Frame(window, unit)
  unit = unit * bw.k
  local border = UnrealUIMobile.frameBorder
  local inset = border.FILL_INSET * unit
  local fill = bw.Art(window, "BACKGROUND", "Content_Tile")
  fill:SetPoint("TOPLEFT", window, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -inset, inset)
  border.Lay(border.Build(window, "ARTWORK"), window, unit)
end

-- One 64 px art file with 16 px corners, over `owner`; corners drawn `corner`
-- reference units wide.
function bw.NineSlice(owner, layer, name, corner)
  local size = corner * bw.k
  local u = { { 0, 0.25 }, { 0.25, 0.75 }, { 0.75, 1 } }
  local row, column
  for row = 1, 3 do
    for column = 1, 3 do
      local t = bw.Texture(owner, layer, bw.art .. name)
      t:SetTexCoord(u[column][1], u[column][2], u[row][1], u[row][2])
      local left, right = column > 1 and size or 0, column < 3 and -size or 0
      local top, bottom = row > 1 and -size or 0, row < 3 and size or 0
      if column == 3 then
        t:SetPoint("TOPLEFT", owner, row == 3 and "BOTTOMRIGHT" or "TOPRIGHT", -size,
                   row == 3 and size or top)
      else
        t:SetPoint("TOPLEFT", owner, row == 3 and "BOTTOMLEFT" or "TOPLEFT", left,
                   row == 3 and size or top)
      end
      if column == 1 then
        t:SetPoint("BOTTOMRIGHT", owner, row == 1 and "TOPLEFT" or "BOTTOMLEFT", size,
                   row == 1 and -size or bottom)
      else
        t:SetPoint("BOTTOMRIGHT", owner, row == 1 and "TOPRIGHT" or "BOTTOMRIGHT", right,
                   row == 1 and -size or bottom)
      end
    end
  end
end

-- FontString:SetFont can draw larger than a font object at the same number
-- (mobile/professions.lua pp.FontRecord), so the factor is measured once.
function bw.FontRecord()
  if bw.fontRecord then return bw.fontRecord end
  local record = { path = "Fonts\\FRIZQT__.TTF", factor = 1 }
  pcall(function()
    local sample = bw.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sample:Hide()
    sample:SetText("Inventory")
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
  bw.fontRecord = record
  return record
end

function bw.FontSize(size)
  return math.max(8, math.floor(size * bw.k * bw.FontRecord().factor + 0.5))
end

function bw.Text(parent, size, color, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  pcall(text.SetFont, text, bw.FontRecord().path, bw.FontSize(size))
  text:SetTextColor(color[1], color[2], color[3])
  text:SetJustifyH(justify or "LEFT")
  text.uuiSize, text.uuiPx = size, bw.FontSize(size)
  return text
end

function bw.TextWidth(text)
  local ok, width = pcall(text.GetStringWidth, text)
  return (ok and tonumber(width)) or 0
end

-- Sets the text, smaller when it is wider than `room` (screen units).
function bw.FitText(text, value, room)
  local path = bw.FontRecord().path
  text.uuiPx = bw.FontSize(text.uuiSize)
  pcall(text.SetFont, text, path, text.uuiPx)
  text:SetText(value)
  local width = bw.TextWidth(text)
  if width > room and width > 0 then
    text.uuiPx = math.max(7, math.floor(text.uuiPx * room / width))
    pcall(text.SetFont, text, path, text.uuiPx)
  end
end

function bw.Color(text, c)
  text:SetTextColor(c[1], c[2], c[3])
end

function bw.Rule(owner, y, fromBottom)
  local rule = bw.Art(owner, "BORDER", "Description_Divider")
  local point = fromBottom and "BOTTOM" or "TOP"
  local at = (fromBottom and y or -y) * bw.k
  rule:SetHeight(12 * bw.k)
  rule:SetPoint(point .. "LEFT", owner, point .. "LEFT", 16 * bw.k, at)
  rule:SetPoint(point .. "RIGHT", owner, point .. "RIGHT", -16 * bw.k, at)
  return rule
end

-- Text on a gold face, as the quest journal's "Follow Quest".
bw.ink = { 0.20, 0.12, 0.04 }
bw.goldFonts = {}

-- Only a private Font is verified to draw without a shadow
-- (chat.native_private_font_removes_shadow), one per size.
function bw.GoldFont(size)
  local font = bw.goldFonts[size]
  if font ~= nil then return font end
  bw.goldFonts[size] = false
  if type(CreateFont) ~= "function" then return false end
  local ok, made = pcall(CreateFont, "UnrealUIMobileGoldFont" .. size)
  if not ok or not made or not pcall(made.SetFont, made, bw.FontRecord().path, size) then
    return false
  end
  pcall(made.SetShadowOffset, made, 0, 0)
  -- A fresh Font draws uncoloured text black (chat.private_font_default_colour_black).
  pcall(made.SetTextColor, made, 1, 1, 1)
  bw.goldFonts[size] = made
  return made
end

-- Colours the label of any button: dark and bare on gold, else `color` with the
-- shadowed face bw.Text gave it.
function bw.Label(label, gold, color)
  if gold then
    local font = bw.GoldFont(label.uuiPx)
    if font then pcall(label.SetFontObject, label, font) end
    pcall(label.SetShadowOffset, label, 0, 0)
    pcall(label.SetShadowColor, label, 0, 0, 0, 0)
    label.uuiGold = true
    color = bw.ink
  elseif label.uuiGold then
    label.uuiGold = nil
    local object = M.G("GameFontNormal")
    if object then pcall(label.SetFontObject, label, object) end
    pcall(label.SetFont, label, bw.FontRecord().path, label.uuiPx)
    pcall(label.SetShadowColor, label, 0, 0, 0, 1)
    pcall(label.SetShadowOffset, label, 1, -1)
  end
  pcall(label.SetJustifyH, label, "LEFT")
  bw.Color(label, color)
end

-- A labelled button; `icon` is one of the bags folder's Icon_ glyphs.
function bw.Button(parent, width, height, label, icon, onClick, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(width * bw.k)
  b:SetHeight(height * bw.k)
  b:EnableMouse(true)
  b.face = bw.Slices(b, "BACKGROUND", "Button_Dark", height)
  b.label = bw.Text(b, size or bw.font.tool, bw.light, "LEFT")
  b.on = true
  local iconSize = height * 0.5
  if icon then b.icon = bw.Texture(b, "ARTWORK", bw.art .. "Icon_" .. icon, iconSize) end

  function b.SetText(value)
    local iconRoom = b.icon and ((b.iconSize or iconSize) + 8) * bw.k or 0
    bw.FitText(b.label, value, b:GetWidth() - iconRoom - 20 * bw.k)
    local total = iconRoom + bw.TextWidth(b.label)
    if b.icon then
      b.icon:ClearAllPoints()
      b.icon:SetPoint("LEFT", b, "CENTER", -total / 2, 0)
    end
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "CENTER", -total / 2 + iconRoom,
                     (b.labelY or 0) * bw.k)
  end
  function b.Paint()
    local gold = b.on and b.down and true or false
    bw.Label(b.label, gold, b.on and bw.light or bw.off)
    if b.icon then b.icon:SetAlpha(b.on and 1 or 0.35) end
    bw.SetSlices(b.face, gold and "Button_Gold" or "Button_Dark")
  end
  function b.SetOn(on)
    on = on and true or false
    if b.on == on then return end
    b.on = on
    b.down = false
    b.Paint()
  end
  local function Up()
    b.down = false
    b.Paint()
  end
  b:SetScript("OnMouseDown", function()
    b.down = true
    b.Paint()
  end)
  b:SetScript("OnMouseUp", Up)
  b:SetScript("OnLeave", Up)
  b:SetScript("OnHide", Up)
  -- `b.onOff`, when a caller sets it, answers a tap on a button that is off.
  b:SetScript("OnClick", function()
    if b.on then onClick(b) elseif b.onOff then b.onOff(b) end
  end)
  b.SetText(label)
  return b
end

function bw.CloseButton(window, size, onClick, top)
  local b = CreateFrame("Button", nil, window)
  b:SetWidth(size * bw.k)
  b:SetHeight(size * bw.k)
  b:SetPoint("TOPRIGHT", window, "TOPRIGHT", -14 * bw.k, -(top or 12) * bw.k)
  b:SetFrameLevel(window:GetFrameLevel() + 6)
  local face = b:CreateTexture(nil, "ARTWORK")
  UnrealUIMobile.uiArt.SetClose(face) -- mobile/uiart.lua
  -- The 119x112 cell keeps the size it had centred on a 128 canvas.
  local unit = size * bw.k / 128
  face:SetPoint("TOPLEFT", b, "TOPLEFT", 4 * unit, -8 * unit)
  face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -5 * unit, 8 * unit)
  b:SetScript("OnMouseDown", function() face:SetVertexColor(0.7, 0.7, 0.7) end)
  local function Up() face:SetVertexColor(1, 1, 1) end
  b:SetScript("OnMouseUp", Up)
  b:SetScript("OnLeave", Up)
  b:SetScript("OnHide", Up)
  b:SetScript("OnClick", onClick)
  -- The controller's B presses it; its focus does not start on it (windowpad.lua).
  b.uuiPadClose = true
  if UnrealUIMobile.padClose then UnrealUIMobile.padClose.Add(b) end
  return b
end

-- Gold, silver and copper, right-aligned on `anchor`; zero parts left out.
function bw.Money(parent, size)
  local money = { parts = {} }
  local i
  for i = 1, 3 do
    local part = { icon = bw.Texture(parent, "ARTWORK", "Interface\\MoneyFrame\\UI-MoneyIcons", size),
                   text = bw.Text(parent, size, bw.light, "RIGHT") }
    part.icon:SetTexCoord((i - 1) * 0.25, i * 0.25, 0, 1)
    money.parts[i] = part
  end
  -- `fromLeft`: laid out rightwards from (x, y) instead of leftwards.
  function money.Set(copper, point, relative, relativePoint, x, y, fromLeft)
    local values = { math.floor(copper / 10000),
                     math.floor(math.mod(copper, 10000) / 100), math.mod(copper, 100) }
    local first, last, step = 3, 1, -1
    if fromLeft then first, last, step = 1, 3, 1 end
    local at = x
    local n
    for n = first, last, step do
      local part = money.parts[n]
      local shown = values[n] > 0 or (n == 3 and copper == 0)
      if shown then
        part.text:SetText(values[n])
        local textWidth, iconWidth = bw.TextWidth(part.text), size * bw.k
        part.icon:ClearAllPoints()
        part.text:ClearAllPoints()
        if fromLeft then
          part.text:SetPoint("LEFT", relative, relativePoint, at, y)
          part.icon:SetPoint("LEFT", relative, relativePoint, at + textWidth + 3 * bw.k, y)
          at = at + textWidth + iconWidth + 12 * bw.k
        else
          part.icon:SetPoint("RIGHT", relative, relativePoint, at, y)
          part.text:SetPoint("RIGHT", relative, relativePoint, at - iconWidth - 3 * bw.k, y)
          at = at - textWidth - iconWidth - 12 * bw.k
        end
        part.icon:Show()
        part.text:Show()
      else
        part.icon:Hide()
        part.text:Hide()
      end
    end
  end
  function money.Hide()
    local n
    for n = 1, 3 do
      money.parts[n].icon:Hide()
      money.parts[n].text:Hide()
    end
  end
  return money
end

-- ---------------------------------------------------------------------------
-- Slots
-- ---------------------------------------------------------------------------
-- The main bank pane and the bank bags (the keyring is -2).
function bw.InBank(bag)
  return bag == -1 or (bag or 0) > 4
end

function bw.NewButton(owner)
  owner = owner or bw
  local k = bw.k
  local b = CreateFrame("Button", nil, owner.list)
  b.owner = owner
  b:SetFrameLevel(owner.list:GetFrameLevel() + 3) -- over the category boxes
  b:SetWidth(bw.slot * k)
  b:SetHeight(bw.slot * k)
  b:EnableMouse(true)
  -- WoW Forever's slot and quality frames (user request, 2026-12-11), over
  -- the icon as its ItemButtonTemplate draws them.
  local frames = bw.media .. "Textures\\forever-wow\\ui\\"
  local face = b:CreateTexture(nil, "BACKGROUND")
  face:SetTexture("Interface\\Buttons\\WHITE8X8")
  face:SetVertexColor(0.086, 0.078, 0.078, 1)
  face:SetPoint("TOPLEFT", b, "TOPLEFT", 2 * k, -2 * k)
  face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2 * k, 2 * k)
  b.icon = b:CreateTexture(nil, "BORDER")
  b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2 * k, -2 * k)
  b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2 * k, 2 * k)
  b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  local edge = bw.Texture(b, "ARTWORK", frames .. "item-slot")
  edge:SetAllPoints(b)
  b.rim = bw.Texture(b, "OVERLAY", frames .. "item-quality")
  b.rim:SetAllPoints(b)
  b.rim:Hide()
  b.count = bw.Text(b, bw.font.count, { 1, 1, 1 }, "RIGHT")
  b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8 * k, 7 * k)
  b.timer = bw.Text(b, bw.font.count, bw.gold, "CENTER")
  b.timer:SetPoint("CENTER", b, "CENTER", 0, 0)
  b.star = bw.Texture(b, "OVERLAY", bw.art .. "Icon_Star", 26)
  b.star:SetPoint("TOPRIGHT", b, "TOPRIGHT", -3 * k, -3 * k)
  b.star:Hide()
  local function Up() b:SetAlpha(b.dim or 1) end
  -- Holding an item picks it up for drag and drop (bagsdrag.lua).
  b:SetScript("OnMouseDown", function()
    b:SetAlpha(0.6)
    if bw.dnd then bw.dnd.Press(b) end
  end)
  b:SetScript("OnMouseUp", function()
    Up()
    if bw.dnd then bw.dnd.Release(b) end
  end)
  b:SetScript("OnLeave", Up)
  b:SetScript("OnHide", Up)
  b:SetScript("OnClick", function()
    Up()
    if bw.dnd and bw.dnd.Click(b) then return end
    if bw.TapBlocked(b.owner) then return end
    bw.Tap(b.entry)
  end)
  return b
end

function bw.ItemName(link)
  local _, _, name = string.find(link or "", "%[(.-)%]")
  return name
end

-- Whether the search text matches; nothing typed matches everything.
function bw.Matches(link, query)
  if not query or query == "" then return true end
  local name = bw.ItemName(link)
  return name and string.find(string.lower(name), query, 1, true) and true or false
end

-- An item's frame colour: red for a quest item, else its quality's unless
-- "Quality borders" is off. `known` is a saved bank item's quest mark.
function bw.RimColor(link, quality, known)
  if known or M.IsQuestItem(link) then return bw.quest end
  if bw.Saved().noRims then return nil end
  return bw.quality[tonumber(quality) or 0]
end

function bw.PaintTimer(b)
  local e = b.entry
  local left
  if e and e.slot and b.hasItem and e.kind ~= "saved" and e.kind ~= "guild" then
    local ok, start, duration = M.CallGlobal("GetContainerItemCooldown", e.bag, e.slot)
    start, duration = ok and tonumber(start), tonumber(duration)
    -- The shared 1.5 s cooldown is not shown.
    if start and duration and start > 0 and duration > 2 then
      left = start + duration - GetTime()
    end
  end
  local text = ""
  if left and left > 0 then
    if left >= 60 then
      text = math.ceil(left / 60) .. "m"
    else
      text = tostring(math.ceil(left))
    end
  end
  if b.timerText ~= text then
    b.timerText = text
    b.timer:SetText(text)
    b.icon:SetVertexColor(text == "" and 1 or 0.45, text == "" and 1 or 0.45,
                          text == "" and 1 or 0.45)
  end
end

-- Draws an entry's item; unchanged regions are left alone.
function bw.Paint(b)
  local e = b.entry
  local texture, count, locked, quality, link, text
  if e.kind == "bag" then
    if e.bag == 0 then
      texture = "Interface\\Buttons\\Button-Backpack-Up"
    else
      local ok, icon = M.CallGlobal("GetInventoryItemTexture", "player",
                                    M.BagInventorySlot(e.bag))
      texture = ok and type(icon) == "string" and icon ~= "" and icon or nil
    end
    local size, free = M.ContainerSlotCount(e.bag), 0
    if size > 0 then
      local slot
      for slot = 1, size do
        if not M.ContainerSlotHasItem(e.bag, slot) then free = free + 1 end
      end
      text = (size - free) .. "/" .. size
    else
      text = ""
      texture = texture or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
    end
  elseif e.kind == "free" then
    text = tostring(e.free)
  elseif e.kind == "saved" then
    local item = e.item
    texture = item and bw.bank.Icon(item)
    link = item and item.l
    quality = item and item.q
    text = item and tonumber(item.c) and item.c > 1 and tostring(item.c) or ""
  elseif e.kind == "guild" then
    -- A guild bank slot (guildbank.lua).
    local guild = M.guildBank
    texture, count, locked = guild.ItemInfo(e.tab, e.slot)
    link = texture and guild.ItemLink(e.tab, e.slot)
    count = tonumber(count) or 0
    text = count > 1 and tostring(count) or ""
  else
    -- A move through a third slot shows its result at once (bank.lua).
    local shown = bw.staging and bw.staging.shown[e.bag .. ":" .. e.slot]
    if shown then
      texture, count, quality, link = shown.texture, shown.count, shown.quality, shown.link
    else
      texture, count, locked, quality = M.ContainerSlotInfo(e.bag, e.slot)
      link = texture and M.ContainerSlotLink(e.bag, e.slot)
    end
    count = tonumber(count) or 0
    text = count > 1 and tostring(count) or ""
  end
  b.hasItem = texture and e.slot and true or false
  if b.hasItem then quality = M.ItemQuality(link, quality) end

  if b.texture ~= texture then
    b.texture = texture
    if texture then
      b.icon:SetTexture(texture)
      b.icon:Show()
    else
      b.icon:Hide()
    end
  end
  if b.text ~= text then
    b.text = text
    b.count:SetText(text)
  end

  -- A specialty bag's faded icon on its empty slot. Its own region: PaintTimer
  -- recolours b.icon.
  local ghost = not e.kind and not texture and M.BagGhostIcon(e.bag) or nil
  if ghost and not b.ghost then
    b.ghost = b:CreateTexture(nil, "BORDER")
    b.ghost:SetAllPoints(b.icon)
    b.ghost:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.ghost:Hide()
  end
  if b.ghost and b.ghostTexture ~= ghost then
    b.ghostTexture = ghost
    if ghost then
      b.ghost:SetTexture(ghost)
      M.StyleBagGhost(b.ghost, ghost)
      b.ghost:Show()
    else
      b.ghost:Hide()
    end
  end

  local rim = nil
  if b.hasItem then
    rim = bw.RimColor(link, quality, e.kind == "saved" and e.item.k)
  end
  if e.kind == "bag" and b.owner.bagView == e.bag then rim = bw.gold end
  if b.rimColor ~= rim then
    b.rimColor = rim
    if rim then
      b.rim:SetVertexColor(rim[1], rim[2], rim[3])
      b.rim:Show()
    else
      b.rim:Hide()
    end
  end

  -- Retail's junk coin on a poor-quality bag item, with or without a vendor open
  -- (desktop shows it at a vendor only). core/itemslot.lua does not load here,
  -- so the coin is drawn here with its M.junkCoin geometry (20x18 on a 37 slot,
  -- 1 in from the top left).
  local junk = not e.kind and e.bag >= 0 and e.bag <= 4 and b.hasItem and
               tonumber(quality) == 0 or false
  if junk and not b.coin then
    local scale = bw.slot * bw.k / 37
    b.coin = bw.Texture(b, "OVERLAY", bw.media .. "Textures\\modern-wow\\bags\\junk-coin")
    b.coin:SetWidth(20 * scale)
    b.coin:SetHeight(18 * scale)
    b.coin:SetPoint("TOPLEFT", b, "TOPLEFT", scale, 0)
    b.coin:Hide()
  end
  if b.coin and b.junk ~= junk then
    b.junk = junk
    if junk then b.coin:Show() else b.coin:Hide() end
  end

  -- unrealQuest's gear advisor arrow on gear that can be worn (core/gearadvisor.lua).
  local advisor = M.gearAdvisor
  if advisor and not e.kind and e.slot and b.hasItem and link and
     not (bw.staging and bw.staging.shown[e.bag .. ":" .. e.slot]) then
    if not bw.gearHooked then
      bw.gearHooked = true
      advisor.OnChanged(bw.GearChanged)
    end
    advisor.Request(b, e.bag, e.slot, link, bw.PaintGear)
  else
    -- A scan still queued for this button's last item must not land here.
    b.uuiGearLink = nil
    if b.gearVerdict then bw.PaintGear(b, nil) end
  end

  local star = link and not e.kind and e.bag >= 0 and not bw.InBank(e.bag) and
               M.IsFavoriteLink(link) or false
  if b.starred ~= star then
    b.starred = star
    if star then b.star:Show() else b.star:Hide() end
  end

  -- The tick on an item chosen for bulk send (core/bulkmail.lua).
  local bulk = UnrealUI.bulkMail
  local ticked = bulk and bulk.on and not e.kind and e.slot and e.bag >= 0 and
                 e.bag <= 4 and bulk.IsPicked(e.bag, e.slot) or false
  if ticked and not b.tick then
    b.tickWash = bw.Texture(b, "OVERLAY", "Interface\\Buttons\\WHITE8X8")
    b.tickWash:SetAllPoints(b.icon)
    b.tickWash:SetVertexColor(bw.gold[1], bw.gold[2], bw.gold[3], 0.35)
    b.tick = bw.Texture(b, "OVERLAY", "Interface\\Buttons\\UI-CheckBox-Check",
                        bw.slot * 0.7)
    b.tick:SetPoint("CENTER", b, "CENTER", 0, 0)
  end
  if b.tick and b.ticked ~= ticked then
    b.ticked = ticked
    if ticked then
      b.tickWash:Show()
      b.tick:Show()
    else
      b.tickWash:Hide()
      b.tick:Hide()
    end
  end

  -- Feeding the pet, only its food stays lit (core/petfood.lua).
  local unfit = e.kind ~= "saved" and e.kind ~= "guild" and e.slot and not bw.InBank(e.bag) and
                UnrealUI.PetFoodDims(link)
  local dim = 1
  if e.slot and (locked or unfit or not bw.Matches(link, b.owner.query)) then
    dim = locked and 0.5 or 0.2
  end
  if b.dim ~= dim then
    b.dim = dim
    b:SetAlpha(dim)
  end
  bw.PaintTimer(b)
end

-- The gear advisor arrow in the slot's bottom-right corner: green for an
-- upgrade, red pointing down for gear no better than what is worn.
function bw.PaintGear(b, verdict)
  local token = UnrealUI and UnrealUI.media and UnrealUI.media.gearAdvisor
  local cell = verdict and token and token[verdict]
  if b.gearVerdict == (cell and verdict or nil) then return end
  b.gearVerdict = cell and verdict or nil
  if not cell then
    if b.gear then b.gear:Hide() end
    return
  end
  if not b.gear then
    local size = math.floor(bw.slot * bw.k * token.share + 0.5)
    b.gear = bw.Texture(b, "OVERLAY", token.texture)
    b.gear:SetWidth(size)
    b.gear:SetHeight(size)
    b.gear:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3 * bw.k, 3 * bw.k)
  end
  b.gear:SetTexCoord(cell[1], cell[2], cell[3], cell[4])
  b.gear:Show()
end

-- Gear, talents or level changed: open bag windows redraw their arrows.
function bw.GearChanged()
  if bw.frame and bw.frame:IsShown() then bw.dirty = true end
  local bank = M.bankWindow
  if bank and bank.frame and bank.frame:IsShown() then bank.dirty = true end
end

-- The gold ring on the selected or moving slot.
function bw.PaintMark(owner)
  if not owner then
    local bank = M.bankWindow
    if bank and bank.mark then bw.PaintMark(bank) end
    local guild = M.guildBank
    if guild and guild.mark then bw.PaintMark(guild) end
    owner = bw
  end
  local mark = owner.mark
  if not mark then return end
  local source = bw.moving or bw.dragged or (M.guildBank and M.guildBank.moving) or
                 (bw.detail and bw.detail.entry)
  local found
  if source then
    local i
    for i = 1, owner.shownButtons or 0 do
      local e = owner.buttons[i].entry
      if e.bag == source.bag and e.slot == source.slot and e.kind == source.kind then
        found = owner.buttons[i]
      end
    end
  end
  if not found then
    mark:Hide()
    return
  end
  -- The sheet is 68 px with a 14 px margin outside the rim.
  local size = bw.slot * bw.k * 68 / 40
  mark:ClearAllPoints()
  mark:SetPoint("CENTER", found, "CENTER", 0, 0)
  mark:SetWidth(size)
  mark:SetHeight(size)
  mark:SetFrameLevel(found:GetFrameLevel() + 3)
  -- The glow takes the slot's quality colour, on the grey copy of the art (a
  -- tint on the gold muddies it); gold without one.
  local color = found.rimColor ~= bw.gold and found.rimColor or nil
  if mark.color ~= color then
    mark.color = color
    mark.glow:SetTexture(color and bw.art .. "SelectGlowGrey" or bw.markArt)
    mark.glow:SetVertexColor(color and color[1] or 1, color and color[2] or 1,
                             color and color[3] or 1)
  end
  mark:Show()
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
function bw.Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.bags) ~= "table" then UnrealUIMobileDB.bags = {} end
  local saved = UnrealUIMobileDB.bags
  if type(saved.collapsed) ~= "table" then saved.collapsed = {} end
  return saved
end

-- A specialty bag's own name ("Herb Bag"), asked once per bag item.
function bw.SpecialtyLabel(bag)
  if bag <= 0 then return nil end
  local ok, name = M.CallGlobal("GetBagName", bag)
  name = ok and name or "?"
  local cached = bw.specialty[bag]
  if not cached or cached.name ~= name then
    cached = { name = name, label = M.BagSpecialtyLabel(bag) }
    bw.specialty[bag] = cached
  end
  return cached.label
end

-- Appends the slots of one bag to a section.
function bw.AddBag(items, bag)
  local slot
  for slot = 1, M.ContainerSlotCount(bag) do
    table.insert(items, { bag = bag, slot = slot })
  end
end

-- ---------------------------------------------------------------------------
-- Bag Slots: equipping and removing bags (the bank window uses these too)
-- ---------------------------------------------------------------------------
function bw.EmptySlot(bag)
  return bag and bag > 0 and M.ContainerSlotCount(bag) == 0 and true or false
end

-- A bag, quiver or ammo pouch (GetItemInfo's eighth result, as dt.Equippable).
function bw.IsBagItem(link)
  local id = M.ItemLinkId(link)
  if not id then return false end
  local ok, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, id)
  return ok and (equipLoc == "INVTYPE_BAG" or equipLoc == "INVTYPE_QUIVER") or false
end

-- Under the bag slot row: the selected bag's slots, or for an empty slot the
-- bags of `containers` that can go into it.
function bw.AddSelected(owner, items, containers)
  local target = owner.bagView
  owner.candidates = 0
  if not target then return end
  if not bw.EmptySlot(target) then
    bw.AddBag(items, target)
    return
  end
  local i, slot
  for i = 1, table.getn(containers) do
    local bag = containers[i]
    for slot = 1, M.ContainerSlotCount(bag) do
      if bw.IsBagItem(M.ContainerSlotLink(bag, slot)) then
        table.insert(items, { bag = bag, slot = slot, equipTo = target })
        owner.candidates = owner.candidates + 1
      end
    end
  end
end

-- The first empty slot of `bags` but `skip`: ordinary bags before specialty
-- ones, which refuse most items.
function bw.FreeSlot(bags, skip)
  local pass, i, slot
  for pass = 1, 2 do
    for i = 1, table.getn(bags) do
      local bag = bags[i]
      if bag ~= skip and (M.IsGeneralContainer(bag) and true or false) == (pass == 1) then
        for slot = 1, M.ContainerSlotCount(bag) do
          if not M.ContainerSlotHasItem(bag, slot) then return bag, slot end
        end
      end
    end
  end
  return nil
end

function bw.CanHandleBags()
  return not (bw.emptying or bw.staging or M.BagSortActive() or M.BagStackActive() or
              M.CursorHasItem())
end

-- Equips the bag item of `entry` into the empty bag slot `target`.
function bw.EquipBag(entry, target)
  if not bw.CanHandleBags() or not bw.EmptySlot(target) then return end
  if bw.Lift(entry) then M.CallGlobal("PutItemInBag", M.BagInventorySlot(target)) end
  -- A refused drop leaves the bag held: back to where it was.
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.Refresh()
end

-- The empty slots of the ordinary bags among `bags` but `skip`.
function bw.FreeSlots(bags, skip)
  local list = {}
  local i, slot
  for i = 1, table.getn(bags) do
    local bag = bags[i]
    if bag ~= skip and M.IsGeneralContainer(bag) then
      for slot = 1, M.ContainerSlotCount(bag) do
        if not M.ContainerSlotHasItem(bag, slot) then
          table.insert(list, { bag = bag, slot = slot })
        end
      end
    end
  end
  return list
end

-- A message the player has to see: chat lies behind the window.
function bw.Alert(text)
  local dialogs = M.G("StaticPopupDialogs")
  if type(dialogs) ~= "table" then
    M.Print(text)
    return
  end
  dialogs.UNREALUI_MOBILE_BAGS = { text = text, button1 = M.G("OKAY") or "OK",
                                   timeout = 0, whileDead = 1, hideOnEscape = 1 }
  M.CallGlobal("StaticPopup_Hide", "UNREALUI_MOBILE_BAGS")
  M.CallGlobal("StaticPopup_Show", "UNREALUI_MOBILE_BAGS")
end

-- Takes the equipped `bag` off (user request 2026-12-04): its items first move
-- into the other bags, then the bag into a free slot. Nothing is touched unless
-- there is room for all of it. A bank bag's items stay in the bank while it has
-- room; the bag itself goes to the Inventory first.
function bw.RemoveBag(bag)
  if not bag or bag <= 0 or bw.EmptySlot(bag) or not bw.CanHandleBags() then return end
  bw.detail.Close()
  local carried = bw.FreeSlots(bw.bagIds, bag)
  local banked = bw.InBank(bag) and bw.FreeSlots(M.bankWindow.Bags(), bag) or {}
  local forBag
  if table.getn(carried) > 0 then
    forBag = table.remove(carried)
  elseif table.getn(banked) > 0 then
    forBag = table.remove(banked)
  end
  local places, items = banked, {}
  local i, slot
  for i = 1, table.getn(carried) do table.insert(places, carried[i]) end
  for slot = 1, M.ContainerSlotCount(bag) do
    if M.ContainerSlotHasItem(bag, slot) then table.insert(items, slot) end
  end
  if not forBag or table.getn(places) < table.getn(items) then
    bw.Alert(string.format(M.L("BAGS_NO_ROOM"), table.getn(items) + 1))
    return
  end
  bw.emptying = { bag = bag, items = items, places = places, forBag = forBag,
                  index = 1, ticks = 0 }
  M.RegisterUpdate("mobilebags.empty", 0.2, bw.StepRemove)
  bw.Refresh()
end

function bw.StopRemove(message)
  if not bw.emptying then return end
  bw.emptying = nil
  M.UnregisterUpdate("mobilebags.empty")
  if message then bw.Alert(message) end
  bw.Refresh()
end

-- One move per tick, the next only once the last has landed.
function bw.StepRemove()
  local run = bw.emptying
  if not run then
    M.UnregisterUpdate("mobilebags.empty")
    return
  end
  if bw.InBank(run.bag) and not M.bankWindow.IsOpen() then
    bw.StopRemove()
    return
  end
  run.ticks = run.ticks + 1
  if run.ticks > 25 then -- 5 s without progress
    bw.StopRemove(M.L("BAGS_REMOVE_FAILED"))
    return
  end
  if M.CursorHasItem() then return end
  local moved = run.moved
  if moved then
    if M.ContainerSlotHasItem(run.bag, moved.from) or
       not M.ContainerSlotHasItem(moved.to.bag, moved.to.slot) then return end
    run.moved = nil
  end

  local from = run.items[run.index]
  if from then
    if not M.ContainerSlotHasItem(run.bag, from) then
      run.index = run.index + 1
      return
    end
    local to = run.places[run.index]
    if M.ContainerSlotHasItem(to.bag, to.slot) then
      bw.StopRemove(M.L("BAGS_REMOVE_FAILED"))
      return
    end
    local _, _, locked = M.ContainerSlotInfo(run.bag, from)
    if locked then return end
    M.PickupContainerSlot(run.bag, from)
    if not M.CursorHasItem() then return end
    M.PickupContainerSlot(to.bag, to.slot)
    if M.CursorHasItem() then -- refused: put back, tried again
      M.CallGlobal("ClearCursor")
      return
    end
    run.moved = { from = from, to = to }
    run.index, run.ticks = run.index + 1, 0
    return
  end

  -- Empty now. The client declines until the server agrees: tried again.
  M.CallGlobal("PickupBagFromSlot", M.BagInventorySlot(run.bag))
  if not M.CursorHasItem() then return end
  M.PickupContainerSlot(run.forBag.bag, run.forBag.slot)
  if M.CursorHasItem() then
    M.CallGlobal("ClearCursor")
    return
  end
  bw.StopRemove()
end

function bw.BuildRemove(owner)
  local b = bw.Button(owner.frame, 220, 44, M.L("BAGS_REMOVE"), nil,
                      function() bw.RemoveBag(owner.bagView) end)
  b:SetPoint("LEFT", owner.frame, "BOTTOMLEFT", bw.side * bw.k, 30 * bw.k)
  b:Hide()
  owner.remove = b
end

-- The footer's left side: `text`, or on Bag Slots the selected slot's action.
function bw.PaintFoot(owner, text, color)
  local bag = owner.view == "bags" and not (bw.moving or bw.dragged) and owner.bagView
  if bw.emptying then
    bag, text, color = nil, M.L("BAGS_EMPTYING"), bw.gold
  end
  if bag and bw.EmptySlot(bag) then
    text = M.L((owner.candidates or 0) > 0 and "BAGS_PICK_BAG" or "BAGS_NO_BAG")
    color = bw.gold
  elseif bag and bag > 0 then
    owner.remove:Show()
    owner.free:Hide()
    return
  end
  owner.remove:Hide()
  owner.free:Show()
  bw.FitText(owner.free, text, (owner.width - 360) * bw.k)
  bw.Color(owner.free, color)
end

-- The slot runs of the plain tabs; `gap` leaves room above a run.
function bw.Sections()
  local i
  if bw.view == "keyring" then
    local items = {}
    bw.AddBag(items, bw.keyring)
    return { { items = items } }
  elseif bw.view == "bags" then
    local row, items = {}, {}
    for i = 1, 5 do table.insert(row, { kind = "bag", bag = bw.bagIds[i] }) end
    bw.AddSelected(bw, items, bw.bagIds)
    return { { items = row }, { items = items, gap = true } }
  elseif bw.view == "bank" then
    return { { items = (bw.bank.Entries()) } }
  end
  local items = {}
  for i = 1, 5 do bw.AddBag(items, bw.bagIds[i]) end
  return { { items = items } }
end

-- One layout pass over `owner`'s slot buttons: pass.place(entry, x, y), then
-- pass.finish(); pass.complete stays false while buttons are still to be made.
function bw.Pass(owner)
  local k = bw.k
  local pass = { used = 0, made = 0, complete = true }
  function pass.place(entry, px, py)
    local b = owner.buttons[pass.used + 1]
    if not b and pass.made < bw.buildPerPass then
      b = bw.NewButton(owner)
      owner.buttons[pass.used + 1] = b
      pass.made = pass.made + 1
    end
    if not b then
      pass.complete = false
      return
    end
    pass.used = pass.used + 1
    if b.px ~= px or b.py ~= py then
      b.px, b.py = px, py
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", owner.list, "TOPLEFT", px * k, -py * k)
    end
    b.entry = entry
    bw.Paint(b)
    b:Show()
  end
  function pass.finish()
    local i
    for i = pass.used + 1, table.getn(owner.buttons) do owner.buttons[i]:Hide() end
    owner.shownButtons = pass.used
  end
  return pass
end

-- Places the slot runs of `sections`; returns the height.
function bw.PlaceRuns(sections, columns, place)
  local y = 0
  local s, i
  for s = 1, table.getn(sections) do
    local section = sections[s]
    if section.gap then y = y + 14 end
    local count = table.getn(section.items)
    for i = 1, count do
      place(section.items[i], math.mod(i - 1, columns) * bw.pitch,
            y + math.floor((i - 1) / columns) * bw.rowPitch)
    end
    y = y + math.ceil(count / columns) * bw.rowPitch
  end
  return y
end

-- Lays every entry out; returns false while slot buttons are still to be made.
function bw.Layout()
  local pass = bw.Pass(bw)
  local y
  if bw.view == "categories" then
    y = bw.categories.Layout(pass.place)
  else
    bw.categories.Hide()
    y = bw.PlaceRuns(bw.Sections(), bw.columns, pass.place)
  end
  pass.finish()
  local used, complete = pass.used, pass.complete
  if bw.view == "bank" and used == 0 and complete then bw.note:Show() else bw.note:Hide() end
  bw.content = y
  bw.ScrollTo(bw.offset)
  bw.PaintMark()
  return complete
end

function bw.PaintChrome()
  local used, total = 0, 0
  local i, slot
  for i = 1, 5 do
    local bag = bw.bagIds[i]
    local size = M.ContainerSlotCount(bag)
    total = total + size
    for slot = 1, size do
      if M.ContainerSlotHasItem(bag, slot) then used = used + 1 end
    end
  end
  local inBank = bw.view == "bank"
  bw.title:SetText(M.L(inBank and "BAGS_SAVED_BANK" or "BAGS_JOURNAL_TITLE"))
  if inBank then
    local entries, held = bw.bank.Entries()
    bw.count.SetText(held .. " / " .. table.getn(entries))
  else
    bw.count.SetText(used .. " / " .. total)
  end
  if bw.moving or bw.dragged then
    bw.PaintFoot(bw, M.L("BAGS_MOVE_TAP"), bw.gold)
  elseif inBank then
    bw.PaintFoot(bw, M.L("BANK_VIEW_READONLY"), bw.dim)
  else
    bw.PaintFoot(bw, string.format(M.L("BAGS_FREE_SLOTS"), total - used), bw.dim)
  end
  local ok, copper = M.CallGlobal("GetMoney")
  bw.money.Set(ok and tonumber(copper) or 0, "RIGHT", bw.frame, "BOTTOMRIGHT",
               -30 * bw.k, 30 * bw.k)
  local busy = M.BagSortActive() or M.BagStackActive() or bw.emptying or bw.staging
  bw.sort.SetOn(not busy and not inBank and bw.view ~= "categories")
  bw.stack.SetOn(not busy and not inBank)
  for i = 1, table.getn(bw.tabs) do bw.tabs[i].Paint() end
end

function bw.Refresh()
  if not bw.frame or not bw.frame:IsShown() then return end
  bw.dirty = not bw.Layout()
  bw.PaintChrome()
  bw.detail.Refresh()
  -- A lifted or moved item shows in the bank window too.
  if M.bankWindow then M.bankWindow.dirty = true end
  if M.guildBank then M.guildBank.dirty = true end
end

-- ---------------------------------------------------------------------------
-- Scrolling (quickmicrobar.lua's method)
-- ---------------------------------------------------------------------------
function bw.ScrollTo(offset, owner)
  owner = owner or bw
  local range = math.max(0, owner.content - owner.viewHeight)
  owner.offset = math.max(0, math.min(range, offset))
  owner.list:ClearAllPoints()
  owner.list:SetPoint("TOPLEFT", owner.child, "TOPLEFT", 0, owner.offset * bw.k)
  bw.DrawScrollBar(owner, owner.gridTop or bw.gridTop, range)
end

-- The window's scrollbar in its right margin (scroll.lua, SC.NewBar); an
-- arrow tap glides `step` units. Also for the merchant, mail and dialogs.
bw.barWidth, bw.barRight = 12, 13
function bw.NewScrollBar(parent, owner, step)
  return M.scroll.NewBar({
    owner = parent, width = bw.barWidth, step = step,
    scale = function() return bw.k end,
    glide = function(distance)
      if owner.scroller then owner.scroller:Glide(distance) end
    end,
  })
end

function bw.DrawScrollBar(owner, top, range)
  owner.scrollBar:Draw("TOPRIGHT", -bw.barRight, top, owner.viewHeight, owner.offset,
                       range, owner.viewHeight, owner.content)
end

function bw.OverGrid(x, y, owner)
  local s = (owner or bw).scroll
  local scale = s:GetEffectiveScale()
  local left, right, top, bottom = s:GetLeft(), s:GetRight(), s:GetTop(), s:GetBottom()
  if not (scale and left and right and top and bottom) then return false end
  return x >= left * scale and x <= right * scale and
         y >= bottom * scale and y <= top * scale
end

-- Every frame while shown: finger scrolling with a glide (mobile/scroll.lua).
function bw.Drag(owner)
  owner = owner or bw
  -- A finger on an item carries it (bagsdrag.lua): the list does not scroll.
  if bw.dragged or (bw.dnd and bw.dnd.press) then
    bw.StopScroll(owner)
    return
  end
  if not owner.scroller then
    owner.scroller = M.scroll.New({
      -- Not under the item panel or the comparison, which scroll their own.
      over = function(x, y)
        return bw.OverGrid(x, y, owner) and not (bw.detail and bw.detail.Covers(x, y))
      end,
      pixels = function() return owner.scroll:GetEffectiveScale() * bw.k end,
      get = function() return owner.offset or 0 end,
      -- The merchant scrolls its list its own way (mc.ScrollTo).
      set = function(offset) (owner.ScrollTo or bw.ScrollTo)(offset, owner) end,
    })
    -- The controller's right stick (windowpad.lua).
    owner.scroller.padArea = owner.scroll
  end
  owner.scroller:Step()
end

-- Whether a tap on a scrolled row only ended a drag or stopped a glide.
function bw.TapBlocked(owner)
  local scroller = (owner or bw).scroller
  return scroller and scroller:TapBlocked() or false
end

function bw.StopScroll(owner)
  local scroller = (owner or bw).scroller
  if scroller then scroller:Stop() end
end

-- ---------------------------------------------------------------------------
-- Taps
-- ---------------------------------------------------------------------------
function bw.Targeting()
  local ok, value = M.CallGlobal("SpellIsTargeting")
  return ok and value and value ~= 0 and true or false
end

-- Lifts an entry (an item, or an equipped bag) onto the cursor.
function bw.Lift(entry)
  if entry.kind == "bag" then
    M.CallGlobal("PickupBagFromSlot", M.BagInventorySlot(entry.bag))
  else
    M.PickupContainerSlot(entry.bag, entry.slot)
  end
  return M.CursorHasItem()
end

-- Puts the cursor's item into an entry.
function bw.Drop(entry)
  if entry.kind == "bag" then
    if entry.bag == 0 then
      M.CallGlobal("PutItemInBackpack")
    else
      M.CallGlobal("PutItemInBag", M.BagInventorySlot(entry.bag))
    end
  else
    M.PickupContainerSlot(entry.bag, entry.slot or entry.freeSlot)
  end
end

function bw.StartMove(entry)
  if M.BagSortActive() or M.BagStackActive() or M.CursorHasItem() then return end
  if not bw.Lift(entry) then return end
  bw.moving = entry
  bw.Refresh()
end

function bw.EndMove(keep)
  if bw.dnd then bw.dnd.End() end
  if bw.moving and not keep and M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.moving = nil
end

-- The client may have dropped the carried item in between: it is lifted again.
function bw.Place(entry)
  local source = bw.moving
  if source.kind == entry.kind and source.bag == entry.bag and
     source.slot == entry.slot then
    bw.EndMove()
    bw.Refresh()
    return
  end
  if source.slot and not M.ContainerSlotsCanExchange(source.bag,
     entry.bag) then
    -- Two main bank slots: through a free bag slot (bank.lua).
    bw.EndMove()
    M.bankWindow.StagedMove(source, entry)
    bw.Refresh()
    return
  end
  if M.CursorHasItem() or bw.Lift(source) then
    bw.Drop(entry)
    -- A swapped-out item goes to where the moved one came from.
    if M.CursorHasItem() and source.slot then
      M.PickupContainerSlot(source.bag, source.slot)
    end
  end
  bw.EndMove()
  bw.Refresh()
end

function bw.Tap(entry)
  if not entry or bw.emptying or bw.staging or M.BagSortActive() or M.BagStackActive() then
    return
  end
  bw.CloseMenu()
  -- Ticking items for bulk send (mail.lua): the tap does nothing else.
  if M.mailWindow and M.mailWindow.BulkTap and M.mailWindow.BulkTap(entry) then return end
  -- Choosing the item an enchant goes on (characteritem.lua).
  if bw.linking then
    bw.linking(entry)
    return
  end
  if entry.kind == "saved" then
    if entry.item then bw.detail.Toggle(entry) else bw.detail.Close() end
    return
  end
  -- A guild bank slot, or a bag slot taking a moved guild item (guildbank.lua).
  local guild = M.guildBank
  if entry.kind == "guild" then
    guild.Tap(entry)
    return
  end
  if guild and guild.moving then
    guild.PlaceInBag(entry)
    return
  end
  if bw.moving then
    bw.Place(entry)
    return
  end
  if M.CursorHasItem() then
    bw.Drop(entry)
    bw.Refresh()
    return
  end
  if entry.kind == "bag" then
    local view = bw.InBank(entry.bag) and M.bankWindow or bw
    local open = view.bagView == entry.bag
    view.bagView = entry.bag
    if open and entry.bag > 0 and M.ContainerSlotCount(entry.bag) > 0 then
      bw.detail.Toggle(entry)
    else
      bw.detail.Close()
    end
    bw.Refresh()
    return
  end
  if not entry.slot or not M.ContainerSlotHasItem(entry.bag, entry.slot) then
    bw.detail.Close()
    return
  end
  if bw.Targeting() then
    M.PickupContainerSlot(entry.bag, entry.slot)
    if M.gearPicker then M.gearPicker.DropRefused() end
    return
  end
  bw.detail.Toggle(entry)
end

-- ---------------------------------------------------------------------------
-- Tools
-- ---------------------------------------------------------------------------
function bw.Sort()
  bw.detail.Close()
  M.SortBags(bw.bagIds, { onFinish = bw.Refresh, owner = "mobilebags" })
  bw.Refresh()
end

function bw.Stack()
  bw.detail.Close()
  M.StackBags(bw.bagIds, { onFinish = bw.Refresh, owner = "mobilebags" })
  bw.Refresh()
end

-- Grey items of the carried bags; a favorite is never swept up.
function bw.Greys()
  local list = {}
  local i, slot
  for i = 1, 5 do
    local bag = bw.bagIds[i]
    for slot = 1, M.ContainerSlotCount(bag) do
      local texture, _, locked, quality = M.ContainerSlotInfo(bag, slot)
      local link = texture and M.ContainerSlotLink(bag, slot)
      if link and M.ItemQuality(link, quality) == 0 and not locked and
         not M.IsFavoriteLink(link) then
        table.insert(list, { bag = bag, slot = slot, link = link })
      end
    end
  end
  return list
end

-- One item per tick; each slot is read again before it is touched.
function bw.RunGreys(items, sell)
  local index = 0
  M.RegisterUpdate("mobilebags.greys", 0.15, function()
    index = index + 1
    local item = items[index]
    if not item or (sell and not M.MerchantOpen()) then
      M.UnregisterUpdate("mobilebags.greys")
      bw.Refresh()
      return
    end
    local _, _, locked, quality = M.ContainerSlotInfo(item.bag, item.slot)
    if locked or M.ItemQuality(item.link, quality) ~= 0 or
       M.ContainerSlotLink(item.bag, item.slot) ~= item.link then
      return
    end
    if sell then
      pcall(UseContainerItem, item.bag, item.slot)
    elseif not M.CursorHasItem() then
      M.PickupContainerSlot(item.bag, item.slot)
      local _, _, lifted = M.ContainerSlotInfo(item.bag, item.slot)
      if M.CursorHasItem() and lifted then
        M.CallGlobal("DeleteCursorItem")
      elseif M.CursorHasItem() then
        M.CallGlobal("ClearCursor")
      end
    end
  end)
end

function bw.Confirm(name, text, accept, onAccept)
  local dialogs = M.G("StaticPopupDialogs")
  if type(dialogs) ~= "table" then return end
  dialogs[name] = {
    text = text, button1 = accept, button2 = M.L("COMMON_CANCEL"),
    OnAccept = onAccept, timeout = 0, whileDead = 1, hideOnEscape = 1, showAlert = 1,
  }
  M.CallGlobal("StaticPopup_Hide", name)
  M.CallGlobal("StaticPopup_Show", name)
end

function bw.SellGreys()
  local items = bw.Greys()
  if table.getn(items) == 0 then
    M.Print(M.L("BAGS_NO_GREYS"))
  elseif M.MerchantOpen() then
    bw.RunGreys(items, true)
  end
end

function bw.DeleteGreys()
  local items = bw.Greys()
  local count = table.getn(items)
  if count == 0 then
    M.Print(M.L("BAGS_NO_GREYS"))
    return
  end
  bw.Confirm("UNREALUI_MOBILE_GREYS", M.LN("BAGS_DELETE_CONFIRM", count) ..
             "\n" .. M.L("COMMON_CANNOT_BE_UNDONE"), M.L("COMMON_DELETE"),
             function() bw.RunGreys(items, false) end)
end

-- Rogue: the spell's place in the book, and an action slot holding it
-- (modules/rogue.lua: CastSpell is documented as protected there).
bw.pickLockIcon = "spell_nature_moonkey"

function bw.KnowsPickLock()
  local ok, _, class = M.CallGlobal("UnitClass", "player")
  if not ok or class ~= "ROGUE" then return false end
  local book = M.G("BOOKTYPE_SPELL") or "spell"
  local slot
  for slot = 1, 200 do
    local nameOk, name = M.CallGlobal("GetSpellName", slot, book)
    if not nameOk or not name then return false end
    local iconOk, icon = M.CallGlobal("GetSpellTexture", slot, book)
    if iconOk and type(icon) == "string" and
       string.find(string.lower(icon), bw.pickLockIcon, 1, true) then
      return true
    end
  end
  return false
end

function bw.PickLock()
  local action
  for action = 1, 120 do
    local ok, icon = M.CallGlobal("GetActionTexture", action)
    if ok and type(icon) == "string" and
       string.find(string.lower(icon), bw.pickLockIcon, 1, true) then
      M.CallGlobal("UseAction", action)
      return
    end
  end
  M.Print(M.L("BAGS_PICK_LOCK_ACTION_HINT"))
end

function bw.DefaultBags()
  local micro = M.quickActions and M.quickActions.micro
  bw.Close()
  if micro then micro.OpenNativeBags() end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
function bw.SetView(view)
  bw.CloseMenu()
  bw.detail.Close()
  bw.EndMove()
  bw.view = view
  if view ~= "bank" then bw.Saved().view = view end
  bw.offset = 0
  bw.Refresh()
end

function bw.BuildTab(index, view, label, width, owner)
  owner = owner or bw
  local tab = CreateFrame("Button", nil, owner.frame)
  tab:SetWidth(width * bw.k)
  tab:SetHeight(48 * bw.k)
  tab:SetPoint("TOPLEFT", owner.frame, "TOPLEFT",
               (bw.side + 30 + (index - 1) * (width + 8)) * bw.k, -78 * bw.k)
  tab.face = bw.Slices(tab, "BACKGROUND", "Tab_Normal", 48)
  tab.label = bw.Text(tab, bw.font.tab, bw.dim, "CENTER")
  -- The client draws this text above its anchor's centre (user screenshots).
  tab.label:SetPoint("CENTER", tab, "CENTER", 0, -1 * bw.k)
  tab.text = label
  tab.view = view -- merchantpad.lua: which tab LB / RB are on
  bw.FitText(tab.label, label, (width - 24) * bw.k)
  function tab.Paint()
    local selected = owner.view == view
    bw.Color(tab.label, selected and bw.gold or bw.dim)
    bw.SetSlices(tab.face, selected and "Tab_Selected" or "Tab_Normal")
  end
  tab:SetScript("OnClick", function() owner.SetView(view) end)
  owner.tabs[index] = tab
end

-- A bare EditBox has no inner font string, and EditBox:SetFont does nothing
-- without one (client documentation): the font object creates it, or the typed
-- text is never drawn.
function bw.EditFont(edit, size)
  local object = M.G("GameFontHighlight")
  if object then pcall(edit.SetFontObject, edit, object) end
  pcall(edit.SetFont, edit, bw.FontRecord().path, size)
  pcall(edit.SetJustifyH, edit, "LEFT")
  pcall(edit.SetTextColor, edit, 1, 1, 1)
end

function bw.BuildSearch(width, owner)
  owner = owner or bw
  local k = bw.k
  local bed = CreateFrame("Frame", nil, owner.frame)
  owner.searchBed = bed
  bed:SetWidth(width * k)
  bed:SetHeight(50 * k)
  bed:SetPoint("TOPLEFT", owner.frame, "TOPLEFT", bw.side * k, -140 * k)
  bw.Slices(bed, "BACKGROUND", "Row_Normal", 50)
  local icon = bw.Texture(bed, "ARTWORK", bw.art .. "Icon_Search", 26)
  icon:SetPoint("LEFT", bed, "LEFT", 14 * k, 0)
  local size = bw.FontSize(bw.font.tool)
  local ok, edit = pcall(CreateFrame, "EditBox", owner.name .. "Search", bed)
  if not ok or not edit then return end
  owner.hint = bw.Text(bed, bw.font.tool, bw.off)
  owner.hint:SetPoint("LEFT", bed, "LEFT", 52 * k, 0)
  owner.hint:SetText(M.L("BAGS_SEARCH"))
  -- A single line is drawn at the top of its own height.
  edit:SetPoint("TOPLEFT", bed, "TOPLEFT", 52 * k, -(50 * k - size) / 2)
  edit:SetWidth((width - 110) * k)
  edit:SetHeight(50 * k - (50 * k - size) / 2)
  bw.EditFont(edit, size)
  pcall(edit.SetAutoFocus, edit, false)
  pcall(edit.ClearFocus, edit)
  edit.uuiPadArt = bed
  owner.edit = edit
  local clear = CreateFrame("Button", nil, bed)
  clear:SetWidth(50 * k)
  clear:SetHeight(50 * k)
  clear:SetPoint("RIGHT", bed, "RIGHT", 0, 0)
  clear:SetFrameLevel(bed:GetFrameLevel() + 3)
  clear.text = bw.Text(clear, bw.font.tool, bw.dim, "CENTER")
  clear.text:SetPoint("CENTER", clear, "CENTER", 0, 0)
  clear.text:SetText("x")
  clear:SetScript("OnClick", function() bw.ClearSearch(owner) end)
  clear:Hide()
  owner.clear = clear
end

-- The controller opens the "..." menu by a button of its own, its glyph on it;
-- the D-pad passes it (windowpad.lua). Search, Sort and Stack are reached with
-- the D-pad (user request 2026-12-14). For the Inventory and the Bank window.
function bw.PadKeys(owner)
  -- Right corner: the left one is under Stack's A glyph.
  if owner.more then owner.more.uuiPadShortcut = { id = "BACK", point = "TOPRIGHT" } end
end

function bw.ClearSearch(owner)
  local edit = (owner or bw).edit
  if not edit then return end
  pcall(edit.SetText, edit, "")
  pcall(edit.ClearFocus, edit)
end

function bw.PollSearch(owner)
  owner = owner or bw
  if not owner.edit then return end
  local ok, text = pcall(owner.edit.GetText, owner.edit)
  text = ok and type(text) == "string" and string.lower(text) or ""
  if text == (owner.query or "") then return end
  owner.query = text
  if text == "" then
    owner.hint:Show()
    owner.clear:Hide()
  else
    owner.hint:Hide()
    owner.clear:Show()
  end
  owner.dirty = true
end

-- Right edge of the screen, or the left (Bag Settings); docked, over its
-- area (bw.Dock).
function bw.Anchor()
  local frame, k = bw.frame, bw.k
  frame:ClearAllPoints()
  if bw.docked then
    frame:SetPoint("TOPLEFT", bw.docked.area, "TOPLEFT", 0, 0)
  elseif bw.Saved().left then
    frame:SetPoint("LEFT", UIParent, "LEFT", (bw.right + 30) * k, 0)
  else
    frame:SetPoint("RIGHT", UIParent, "RIGHT", -bw.right * k, 0)
  end
  bw.detail.Anchor()
end

-- The title band with its round icon, close button and used / total box.
-- Returns the title and the box.
function bw.BuildHeader(frame, icon, iconSize, text, onClose)
  local k = bw.k
  bw.Rule(frame, 64)
  -- Fills from the rim's gold line (10) to the divider's (70), over the dark
  -- parts of both; the art rows 8..84 leave its own gold lines out.
  local band = bw.Art(frame, "OVERLAY", "Header_Background")
  band:SetTexCoord(0, 1, 8 / 128, 84 / 128)
  band:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 * k, -10 * k)
  band:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10 * k, -10 * k)
  band:SetHeight(60 * k)

  local portrait = CreateFrame("Frame", nil, frame)
  portrait:SetWidth(94 * k)
  portrait:SetHeight(94 * k)
  portrait:SetPoint("CENTER", frame, "TOPLEFT", 30 * k, -34 * k)
  portrait:SetFrameLevel(frame:GetFrameLevel() + 4)
  local art = bw.Texture(portrait, "ARTWORK", icon, iconSize)
  art:SetPoint("CENTER", portrait, "CENTER", 0, 0)

  -- On the child frame: the header band shares the window's OVERLAY layer.
  local title = bw.Text(portrait, bw.font.title, bw.gold)
  title:SetPoint("LEFT", frame, "TOPLEFT", 92 * k, -41 * k)
  title:SetText(text)
  -- The art fills 112 of its 128 rows: 62 draws it about 54 high, nearly the
  -- header's height.
  bw.CloseButton(frame, 62, onClose, 10)
  local count = bw.Button(frame, 140, 46, "", nil, function() end)
  count:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -84 * k, -18 * k)
  count.labelY = 1
  pcall(count.EnableMouse, count, false)
  return title, count
end

-- The clipped, drag-scrolled slot area under the tool row, and the ring that
-- marks a slot.
function bw.BuildGrid(owner)
  local k, frame = bw.k, owner.frame
  local width = (owner.width - bw.side * 2) * k
  local scroll = CreateFrame("ScrollFrame", nil, frame)
  owner.scroll = scroll
  scroll:SetWidth(width)
  scroll:SetHeight(owner.viewHeight * k)
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", (bw.side + 4) * k, -bw.gridTop * k)
  local child = CreateFrame("Frame", nil, scroll)
  owner.child = child
  child:SetWidth(width)
  child:SetHeight(owner.viewHeight * k)
  scroll:SetScrollChild(child)
  owner.list = CreateFrame("Frame", nil, child)
  owner.list:SetWidth(width)
  owner.list:SetHeight(owner.viewHeight * k)
  owner.scrollBar = bw.NewScrollBar(frame, owner, bw.pitch)
  local mark = CreateFrame("Frame", nil, owner.list)
  owner.mark = mark
  pcall(mark.EnableMouse, mark, false)
  local glow = bw.Texture(mark, "OVERLAY", bw.markArt)
  mark.glow = glow
  glow:SetAllPoints(mark)
  mark:Hide()
end

function bw.Build()
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local screenW = screenH * uiW / uiH
  bw.k = math.min(screenW / bw.screenWidth, screenH / bw.screenHeight)
  local k = bw.k
  bw.height = math.floor(screenH / k - bw.margin)
  bw.viewHeight = bw.height - bw.gridTop - bw.footer

  local frame = CreateFrame("Frame", bw.name, UIParent)
  bw.frame = frame
  frame:Hide()
  frame:SetFrameStrata(bw.STRATA)
  frame:SetFrameLevel(bw.LEVEL)
  frame:SetWidth(bw.width * k)
  frame:SetHeight(bw.height * k)
  bw.Anchor()
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  bw.title, bw.count = bw.BuildHeader(frame, bw.media .. "Textures\\modern-wow\\bags\\slot",
                                      106, M.L("BAGS_JOURNAL_TITLE"),
                                      function() bw.Dismiss() end)

  bw.tabs = {}
  local tabWidth = math.floor((bw.width - bw.side * 2 - 30 - 24) / 4)
  bw.BuildTab(1, "all", M.L("BAGS_TAB_ALL"), tabWidth)
  bw.BuildTab(2, "categories", M.L("BAGS_TAB_CATEGORIES"), tabWidth)
  bw.BuildTab(3, "keyring", M.L("BAGS_TAB_KEYRING"), tabWidth)
  bw.BuildTab(4, "bags", M.L("BAGS_TAB_BAG_SLOTS"), tabWidth)

  local more = CreateFrame("Button", nil, frame)
  bw.more = more
  more:SetWidth(bw.moreWidth * k)
  more:SetHeight(50 * k)
  more:SetPoint("RIGHT", frame, "TOPRIGHT", -bw.side * k, -165 * k)
  more.face = bw.Slices(more, "BACKGROUND", "Button_Dark", 50)
  -- The open face: the selected tab's, its own height's slices.
  more.openFace = bw.Slices(more, "BORDER", "Tab_Selected", 50)
  local dots = bw.Texture(more, "ARTWORK", bw.art .. "Icon_Dots", 36)
  dots:SetPoint("CENTER", more, "CENTER", 0, 0)
  function more.SetOpen(open)
    local _, part
    for _, part in pairs({ more.openFace.L, more.openFace.M, more.openFace.R }) do
      if open then part:Show() else part:Hide() end
    end
  end
  more.SetOpen(false)
  more:SetFrameLevel(frame:GetFrameLevel() + 31)
  more:SetScript("OnClick", function() bw.ToggleMenu() end)
  bw.stack = bw.Button(frame, 160, 50, M.L("BAGS_STACK_SHORT"), "Stack", bw.Stack)
  bw.stack:SetPoint("RIGHT", more, "LEFT", -10 * k, 0)
  bw.sort = bw.Button(frame, 160, 50, M.L("BAGS_SORT_SHORT"), "Sort", bw.Sort)
  bw.sort:SetPoint("RIGHT", bw.stack, "LEFT", -10 * k, 0)
  bw.BuildSearch(bw.width - bw.side * 2 - bw.moreWidth - 160 * 2 - 30)
  bw.PadKeys(bw)
  bw.Rule(frame, 194)

  bw.BuildGrid(bw)

  bw.note = bw.Text(frame, bw.font.tool, bw.dim, "CENTER")
  bw.note:SetPoint("CENTER", bw.scroll, "CENTER", 0, 0)
  bw.note:SetWidth((bw.width - 160) * k)
  bw.note:SetText(M.L("BANK_VIEW_EMPTY"))
  bw.note:Hide()

  bw.Rule(frame, bw.footer - 12, true)
  bw.free = bw.Text(frame, bw.font.foot, bw.dim)
  bw.free:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 30 * k)
  bw.money = bw.Money(frame, bw.font.foot)
  bw.BuildRemove(bw)

  local saved = bw.Saved().view
  if saved == "categories" or saved == "keyring" or saved == "bags" then bw.view = saved end

  local events = { "BAG_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
                   "PLAYER_MONEY", "UNIT_INVENTORY_CHANGED", "MERCHANT_SHOW",
                   "MERCHANT_CLOSED" }
  local i
  for i = 1, table.getn(events) do pcall(frame.RegisterEvent, frame, events[i]) end
  frame:SetScript("OnEvent", function()
    if frame:IsShown() then bw.dirty = true end
  end)
  UnrealUI.OnPetFoodChanged(function()
    if frame:IsShown() then bw.dirty = true end
  end)
  local nextTick, nextTimer = 0, 0
  frame:SetScript("OnUpdate", function()
    bw.Drag()
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    bw.PollSearch()
    if bw.dirty then bw.Refresh() end
    if now >= nextTimer then
      nextTimer = now + 0.5
      for i = 1, bw.shownButtons or 0 do
        if bw.buttons[i].hasItem then bw.PaintTimer(bw.buttons[i]) end
      end
    end
  end)
  frame:SetScript("OnHide", function()
    bw.EndMove()
    bw.CloseMenu()
    bw.detail.Close()
    bw.StopScroll()
    M.UnregisterUpdate("mobilebags.greys")
    bw.StopRemove()
    M.StopSort("mobilebags")
    M.StopStack("mobilebags")
    if bw.edit then pcall(bw.edit.ClearFocus, bw.edit) end
    bw.Undock()
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, bw.name) end
  bw.normal = { width = bw.width, height = bw.height }
  bw.built = true
end

-- Window size in reference units: the normal window, or docked in the
-- Character window. Sets everything that follows the width; a window
-- narrower than the normal one shows Sort and Stack as icons only.
function bw.Fit(width, height)
  local k, frame = bw.k, bw.frame
  bw.width, bw.height = width, height
  bw.viewHeight = height - bw.gridTop - bw.footer
  local inner = width - bw.side * 2
  bw.columns = math.max(1, math.floor((inner - 8 + bw.pitch - bw.slot) / bw.pitch))
  local m = bw.categories and bw.categories.m
  if m then
    m.budget = inner - 4
    m.columns = math.max(1, math.floor((m.budget - m.inset * 2 + m.gap) / m.pitch))
  end
  frame:SetWidth(width * k)
  frame:SetHeight(height * k)

  local tabWidth = math.floor((inner - 30 - 24) / 4)
  local i
  for i = 1, table.getn(bw.tabs) do
    local tab = bw.tabs[i]
    tab:SetWidth(tabWidth * k)
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", frame, "TOPLEFT", (bw.side + 30 + (i - 1) * (tabWidth + 8)) * k, -78 * k)
    bw.FitText(tab.label, tab.text, (tabWidth - 24) * k)
  end

  local narrow = width < bw.normal.width and not (bw.docked and bw.docked.wide)
  local tool = narrow and 60 or 160
  bw.sort:SetWidth(tool * k)
  bw.stack:SetWidth(tool * k)
  bw.sort.SetText(narrow and "" or M.L("BAGS_SORT_SHORT"))
  bw.stack.SetText(narrow and "" or M.L("BAGS_STACK_SHORT"))
  local search = inner - bw.moreWidth - tool * 2 - 30
  if bw.searchBed then bw.searchBed:SetWidth(search * k) end
  if bw.edit then bw.edit:SetWidth((search - 110) * k) end

  bw.scroll:SetWidth(inner * k)
  bw.scroll:SetHeight(bw.viewHeight * k)
  bw.child:SetWidth(inner * k)
  bw.child:SetHeight(bw.viewHeight * k)
  bw.list:SetWidth(inner * k)
  bw.list:SetHeight(bw.viewHeight * k)
  bw.note:SetWidth((width - 160) * k)
  bw.dirty = true
end

-- The window at `level` with every frame under it moved by as much: a child
-- keeps the absolute level it was given (tabs, search, grid, slots), so the
-- window alone at the Character window's level left them all under that
-- window's art (user screenshot 2026-12-02: docked Inventory empty).
-- Every level is read before any is set: a client that moves the children along
-- with their parent would otherwise move them twice.
function bw.ShiftLevels(frame, delta, depth, levels)
  local first = not levels
  levels = levels or {}
  if depth <= 8 then
    local list = { pcall(frame.GetChildren, frame) }
    local i
    for i = 2, list[1] and table.getn(list) or 1 do
      local child = list[i]
      if child and type(child.GetFrameLevel) == "function" then
        local ok, level = pcall(child.GetFrameLevel, child)
        if ok and tonumber(level) then
          table.insert(levels, { frame = child, level = level + delta })
        end
        bw.ShiftLevels(child, delta, depth + 1, levels)
      end
    end
  end
  if not first then return end
  local n
  for n = 1, table.getn(levels) do -- parents first
    pcall(levels[n].frame.SetFrameLevel, levels[n].frame, levels[n].level)
  end
end

-- The standalone bag lies over the world tooltip (GameTooltip, TOOLTIP strata):
-- same strata, a level above it. Docked, it follows its owner instead.
-- Not measured in game: GameTooltip's own level is unknown.
bw.STRATA = "TOOLTIP"
bw.LEVEL = 100

-- `probe`: any child of `frame`.
function bw.SetLevel(level, frame, probe)
  if not frame then frame, probe = bw.frame, bw.scroll end
  local delta = level - (tonumber(frame:GetFrameLevel()) or level)
  local before = probe and tonumber(probe:GetFrameLevel())
  frame:SetFrameLevel(level)
  -- Only when the client did not move the children itself.
  local moved = before and tonumber(probe:GetFrameLevel()) ~= before
  if delta ~= 0 and not moved then bw.ShiftLevels(frame, delta, 1) end
end

-- The window under another parent, its children kept at the same distance above
-- it. SetParent may change the window's level alone, so the distance is read
-- before it: measured after, each Dock and Undock left the slots higher, up over
-- the "Try on" window (user screenshot 2026-12-28, after a merchant).
function bw.Rehome(parent, strata, level)
  local frame, probe = bw.frame, bw.scroll
  local gap = (tonumber(probe:GetFrameLevel()) or 0) - (tonumber(frame:GetFrameLevel()) or 0)
  frame:SetParent(parent)
  frame:SetFrameStrata(strata)
  frame:SetFrameLevel(level)
  local delta = level + gap - (tonumber(probe:GetFrameLevel()) or level + gap)
  if delta ~= 0 then bw.ShiftLevels(frame, delta, 1) end
end

-- The highest frame level in `frame` and everything under it, but the frames
-- marked uuiOverlay: they are placed from this level, so counting them would
-- raise them on every open.
function bw.TopLevel(frame, depth)
  local ok, top = pcall(frame.GetFrameLevel, frame)
  top = ok and tonumber(top) or 0
  if depth > 8 then return top end
  local list = { pcall(frame.GetChildren, frame) }
  if not list[1] then return top end
  local i
  for i = 2, table.getn(list) do
    local child = list[i]
    if child and not child.uuiOverlay and type(child.GetFrameLevel) == "function" then
      top = math.max(top, bw.TopLevel(child, depth + 1))
    end
  end
  return top
end

-- Docked (mobile/merchant.lua, mobile/bank.lua): over `area`, an addon frame
-- of the window `owner`, as the owner's child so it shows, hides and raises
-- with it, sized to the area. Closing undocks it. `wide` keeps the Sort and
-- Stack labels in an area narrower than the normal window. `onClose` runs when
-- the player closes the docked bag.
function bw.Dock(owner, area, wide, onClose)
  if bw.failed or not owner or not area then return false end
  local ok, err = pcall(function()
    if not bw.built then bw.Build() end
    if bw.frame:IsShown() then bw.frame:Hide() end
    local width, height = tonumber(area:GetWidth()), tonumber(area:GetHeight())
    if not width or not height or width <= 0 or height <= 0 then error("dock area has no size") end
    bw.docked = { owner = owner, area = area, wide = wide and true or nil,
                  onClose = onClose }
    bw.Rehome(owner, owner:GetFrameStrata(), owner:GetFrameLevel() + 20)
    if bw.detail and bw.detail.panel then bw.detail.Restrata(bw.detail.panel, 1) end
    bw.Fit(width / bw.k, height / bw.k)
    bw.Anchor()
    bw.Open()
  end)
  if not ok then
    bw.Undock()
    M.Print("bags: " .. tostring(err))
    return false
  end
  return true
end

-- Back to the normal window, hidden. Also run when the owner hides: the
-- window then still reads shown, so it is hidden here before it moves back
-- under UIParent.
function bw.Undock()
  if not bw.docked then return end
  bw.docked = nil
  local frame = bw.frame
  if frame:IsShown() then frame:Hide() end
  bw.Rehome(UIParent, bw.STRATA, bw.LEVEL)
  if bw.detail and bw.detail.panel then bw.detail.Restrata(bw.detail.panel, 1) end
  bw.Fit(bw.normal.width, bw.normal.height)
  bw.Anchor()
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function bw.Close()
  if bw.frame then bw.frame:Hide() end
end

-- The player closing it (the X, the bag button), not the addon.
function bw.Dismiss()
  local after = bw.docked and bw.docked.onClose
  bw.Close()
  if after then after() end
end

function bw.Open()
  if not bw.built then bw.Build() end
  bw.ClearSearch()
  bw.offset = 0
  if bw.view == "bank" then bw.view = "all" end
  bw.frame:Show()
  bw.Refresh()
end

-- False when the window could not be shown (the caller opens the default bags).
function bw.Toggle()
  if bw.failed then return false end
  if bw.frame and bw.frame:IsShown() then
    bw.Dismiss()
    return true
  end
  local ok, err = pcall(bw.Open)
  if not ok then
    bw.failed = true
    if bw.frame then pcall(bw.frame.Hide, bw.frame) end
    M.Print("bags: " .. tostring(err))
    return false
  end
  return true
end
