-- unrealUI :: mobile/popups.lua
--
-- Mobile client: the logout, quit, death, resurrect and flight popups in the
-- mobile windows' design (bronze frame, dark and gold buttons), as modules/logout.lua
-- does on desktop. The client's StaticPopup frames, texts and buttons stay the
-- real controls: only the artwork is replaced, so a tap and the controller
-- cursor work as before.
--
-- A StaticPopup is reused for every other question, so the art is put back
-- the moment it shows something that is not listed below.
--
-- Client structure (emulator dump 2026-12-11): StaticPopup1..4 is 320x88 at
-- scale 1.7; its own mobile chrome is textures named "<popup>MUI_*" on the
-- popup and "<button>Mobile_*" / "<button>MUI_*" on each button.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local bw = M.bags
if not bw then return end

local pop = {}
M.popups = pop

pop.tracked = {
  CAMP = true,
  QUIT = true,
  DEATH = true,
  RESURRECT = true,
  RESURRECT_NO_SICKNESS = true,
  RESURRECT_NO_TIMER = true,
  RECOVER_CORPSE = true,
  RECOVER_CORPSE_INSTANCE = true,
}
pop.count = 4
pop.dialogs = {} -- popup frame -> its art and the client regions it hides

-- The client's mobile chrome among `frame`'s textures, by name: our own
-- textures have none.
function pop.NativeArt(frame, list)
  if type(frame.GetRegions) ~= "function" then return list end
  local regions = { frame:GetRegions() }
  local i
  for i = 1, table.getn(regions) do
    local region = regions[i]
    local ok, name = pcall(region.GetName, region)
    if ok and type(name) == "string" and
       (string.find(name, "MUI_", 1, true) or string.find(name, "Mobile_", 1, true)) then
      table.insert(list, region)
    end
  end
  return list
end

-- Reference units that cover `height` of the popup's own units (bw.Slices).
local function Reference(height)
  return height / bw.k
end

function pop.Button(dialog, button, entry)
  local ok, height = pcall(button.GetHeight, button)
  height = ok and tonumber(height) or 30
  local art = { button = button }
  art.face = bw.Slices(button, "BACKGROUND", "Button_Dark", Reference(height))

  local function Face(down)
    -- A popup with its own layout draws its buttons itself (taxi).
    if not entry.shown or entry.custom then return end
    bw.SetSlices(art.face, down and "Button_Gold" or "Button_Dark")
    local label = pop.Label(button)
    if label then
      local color = down and bw.ink or bw.light
      pcall(label.SetTextColor, label, color[1], color[2], color[3])
      -- A dark label on gold takes no shadow.
      pcall(label.SetShadowColor, label, 0, 0, 0, down and 0 or 1)
    end
  end
  art.Face = Face
  local function Down() Face(true) end
  local function Up() Face(false) end
  U.PostHookScript(button, "OnMouseDown", Down)
  U.PostHookScript(button, "OnMouseUp", Up)
  U.PostHookScript(button, "OnLeave", Up)
  U.PostHookScript(button, "OnHide", Up)

  pop.NativeArt(button, entry.native)
  table.insert(entry.buttons, art)
end

function pop.Label(button)
  if type(button.GetFontString) ~= "function" then return nil end
  local ok, label = pcall(button.GetFontString, button)
  return ok and label or nil
end

-- Built on a popup's first tracked use.
function pop.Build(dialog, name)
  if not bw.built then bw.Build() end
  local entry = { native = {}, buttons = {}, art = {} }
  pop.dialogs[dialog] = entry

  local ok, scale = pcall(dialog.GetScale, dialog)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  -- The frame rim in the popup's own units, so it looks as on every window.
  local unit = bw.smallUnit * bw.k / scale

  pop.NativeArt(dialog, entry.native)

  local border = M.frameBorder
  local inset = border.FILL_INSET * unit
  local fill = bw.Art(dialog, "BACKGROUND", "Content_Tile")
  fill:SetPoint("TOPLEFT", dialog, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -inset, inset)
  table.insert(entry.art, fill)
  local parts = border.Build(dialog, "BORDER")
  border.Lay(parts, dialog, unit)
  local key, texture
  for key, texture in pairs(parts) do table.insert(entry.art, texture) end

  local i
  for i = 1, 2 do
    local button = U.G(name .. "Button" .. i)
    if button then pop.Button(dialog, button, entry) end
  end
  entry.text = U.G(name .. "Text")
  return entry
end

local function SetShown(list, shown)
  local i
  for i = 1, table.getn(list) do
    local region = list[i]
    if shown then pcall(region.Show, region) else pcall(region.Hide, region) end
  end
end

function pop.Apply(dialog, name)
  local entry = pop.dialogs[dialog] or pop.Build(dialog, name)
  if not entry.shown then
    -- Only what the client was showing is shown again afterwards.
    entry.hidden = {}
    local i
    for i = 1, table.getn(entry.native) do
      local region = entry.native[i]
      local ok, shown = pcall(region.IsShown, region)
      if ok and shown and shown ~= 0 then table.insert(entry.hidden, region) end
    end
    entry.shown = true
  end
  SetShown(entry.native, false)
  SetShown(entry.art, true)
  if entry.text then pcall(entry.text.SetTextColor, entry.text, bw.light[1], bw.light[2], bw.light[3]) end
  local i
  for i = 1, table.getn(entry.buttons) do
    local art = entry.buttons[i]
    art.face.L:Show()
    art.face.M:Show()
    art.face.R:Show()
    art.Face(false)
  end
end

-- ---------------------------------------------------------------------------
-- The flight master's question (user request 2026-12-14)
-- ---------------------------------------------------------------------------
-- CONFIRM_TAXI_FLIGHT ("Fly to %s?", money frame, Yes / No; emulator
-- 2026-12-14), laid out again: destination, zone, fare, Fly / Cancel. The
-- client's buttons stay the controls; the popup and its buttons get their
-- size and anchors back when it hides. Sizes in reference units (bw.k).
local taxi = {
  which = "CONFIRM_TAXI_FLIGHT",
  width = 520, height = 344,
  buttonWidth = 224, buttonHeight = 64, buttonGap = 20, buttonBottom = 26,
  iconY = 48, titleY = 94, nameY = 128, zoneY = 162, lineY = 192, fareY = 224,
  coin = 24, glyphInset = 28,
  -- The destination's picture behind the top, down to the divider: a quest
  -- journal Zones\ file, painted in the right half of its 512x128.
  artLeft = 0.5, artSize = { 256, 128 }, artShade = 0.6,
  muted = { 0.74, 0.68, 0.54 }, poor = { 1, 0.35, 0.30 },
}
pop.taxi = taxi
pop.tracked[taxi.which] = true

-- The node's name out of the shown question.
function taxi.Destination(label)
  local dialogs = U.G("StaticPopupDialogs")
  local def = dialogs and dialogs[taxi.which]
  local ok, text = pcall(label.GetText, label)
  if not def or not ok or type(text) ~= "string" then return nil end
  local from, to = string.find(def.text, "%s", 1, true)
  if not from then return nil end
  local prefix, suffix = string.sub(def.text, 1, from - 1), string.sub(def.text, to + 1)
  local last = string.len(text) - string.len(suffix)
  if string.sub(text, 1, string.len(prefix)) ~= prefix
     or string.sub(text, last + 1) ~= suffix then return nil end
  return string.sub(text, string.len(prefix) + 1, last)
end

-- Its fare in copper, from the flight map's own list.
function taxi.Cost(name)
  local ok, count = M.CallGlobal("NumTaxiNodes")
  local i
  for i = 1, ok and tonumber(count) or 0 do
    local named, node = M.CallGlobal("TaxiNodeName", i)
    if named and node == name then
      local asked, copper = M.CallGlobal("TaxiNodeCost", i)
      copper = asked and tonumber(copper)
      if copper and copper >= 0 then return copper end
    end
  end
  return nil
end

-- A zone name as questjournalart.lua keys it.
local function ArtKey(text)
  if type(text) ~= "string" then return nil end
  local key = string.gsub(text, "[^0-9A-Za-z\128-\255]", "")
  key = string.gsub(key, "[A-Z]", function(letter)
    return string.char(string.byte(letter) + 32)
  end)
  return key ~= "" and key or nil
end

-- The Zones\ art of one name, or nil. Flight names shorten some zones
-- ("Elwynn", "Stormwind"), so a name may also open a longer one.
function taxi.Slug(text)
  local names, key = M.questJournalArt, ArtKey(text)
  if not names or not key then return nil end
  local slug = names[key]
  if slug and string.sub(slug, 1, 6) == "Zones\\" then return slug end
  local best, length
  local name, value
  for name, value in pairs(names) do
    if string.sub(name, 1, string.len(key)) == key
       and string.sub(value, 1, 6) == "Zones\\"
       and (not length or string.len(name) < length) then
      best, length = value, string.len(name)
    end
  end
  return best
end

-- The town's own picture (a capital), else its zone's; none leaves it plain.
function taxi.Backdrop(ui, place, zone)
  local client = M.questJournal and M.questJournal.Client
  local slug = taxi.Slug(place) or taxi.Slug(zone)
  if not client or not slug then
    ui.art:Hide()
    ui.fade:Hide()
    bw.Color(ui.title, taxi.muted)
    return
  end
  ui.art:SetTexture(client.MOBILE_JOURNAL.ZONE_ART .. slug)
  ui.art:Show()
  ui.fade:Show()
  -- Over a picture the muted line is hard to read.
  bw.Color(ui.title, bw.light)
end

local function Centred(layer, y, size, color)
  local text = bw.Text(layer, size, color, "CENTER")
  text:SetPoint("CENTER", layer, "TOP", 0, -y * bw.k)
  return text
end

-- One of the client's two buttons under our face; `color`: its label.
function taxi.Face(button, scale, color)
  local face = CreateFrame("Frame", nil, button)
  face:SetScale(1 / scale)
  face:SetAllPoints(button)
  face:EnableMouse(false)
  face.slices = bw.Slices(face, "BACKGROUND", "Button_Dark", taxi.buttonHeight)
  face.label = bw.Text(face, 28, color)
  face.label:SetPoint("CENTER", face, "CENTER", 0, 0)
  local function Paint(down)
    bw.SetSlices(face.slices, down and "Button_Gold" or "Button_Dark")
    bw.Label(face.label, down, color)
  end
  local function Down() Paint(true) end
  local function Up() Paint(false) end
  face.Up = Up
  U.PostHookScript(button, "OnMouseDown", Down)
  U.PostHookScript(button, "OnMouseUp", Up)
  U.PostHookScript(button, "OnLeave", Up)
  return face
end

-- The popup and button sizes; the client sizes its popup again after OnShow.
function taxi.Layout(dialog, ui)
  local unit = bw.k / ui.scale
  dialog:SetWidth(taxi.width * unit)
  dialog:SetHeight(taxi.height * unit)
  local i
  for i = 1, 2 do
    local button = ui.buttons[i]
    local side = i == 1 and -1 or 1
    button:SetWidth(taxi.buttonWidth * unit)
    button:SetHeight(taxi.buttonHeight * unit)
    button:ClearAllPoints()
    button:SetPoint(i == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT", dialog, "BOTTOM",
                    side * taxi.buttonGap / 2 * unit, taxi.buttonBottom * unit)
  end
  ui.width, ui.height = dialog:GetWidth(), dialog:GetHeight()
end

-- While it is up: the size again if the client changed it, and with a
-- controller the A glyph on Fly and the B glyph on Cancel.
function taxi.Update(dialog, entry)
  local ui = entry.taxi
  if not entry.custom then return end
  if ui.dirty or dialog:GetWidth() ~= ui.width or dialog:GetHeight() ~= ui.height then
    ui.dirty = nil
    taxi.Layout(dialog, ui)
  end
  local bar = M.gamepadBar
  local pad = bar and bar.bound and bar.active and bar.Glyph and true or false
  if pad and ui.family ~= bar.family then
    ui.family = bar.family
    bar.Glyph(ui.glyphs[1], "A")
    bar.Glyph(ui.glyphs[2], "B")
  end
  if ui.pad ~= pad then
    ui.pad = pad
    SetShown(ui.glyphs, pad)
  end
end

function taxi.Build(dialog, entry, one, two)
  local ok, scale = pcall(dialog.GetScale, dialog)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  local k = bw.k
  local ui = { scale = scale, buttons = { one, two } }
  -- Our art in the other windows' units, whatever the popup's scale.
  local layer = CreateFrame("Frame", nil, dialog)
  layer:SetScale(1 / scale)
  layer:SetAllPoints(dialog)
  layer:EnableMouse(false)
  ui.layer = layer

  -- The picture, inside the frame's gold line, fading into the panel.
  local inset = M.frameBorder.FILL_INSET * bw.smallUnit * k
  local height = taxi.lineY * k - inset
  ui.art = layer:CreateTexture(nil, "BACKGROUND")
  ui.art:SetPoint("TOPLEFT", layer, "TOPLEFT", inset, -inset)
  ui.art:SetPoint("TOPRIGHT", layer, "TOPRIGHT", -inset, -inset)
  ui.art:SetHeight(height)
  -- The middle of the picture at the panel's shape, not stretched.
  local shown = taxi.artSize[1] * height / (taxi.width * k - 2 * inset) / taxi.artSize[2]
  if shown > 1 then shown = 1 end
  ui.art:SetTexCoord(taxi.artLeft, 1, (1 - shown) / 2, (1 + shown) / 2)
  ui.art:SetVertexColor(taxi.artShade, taxi.artShade, taxi.artShade)
  ui.fade = layer:CreateTexture(nil, "BORDER")
  ui.fade:SetPoint("BOTTOMLEFT", ui.art, "BOTTOMLEFT", 0, 0)
  ui.fade:SetPoint("BOTTOMRIGHT", ui.art, "BOTTOMRIGHT", 0, 0)
  ui.fade:SetHeight(height / 2)
  local client = M.questJournal and M.questJournal.Client
  if client then client.SetMobileJournalArt(ui.fade, "Art_Fade") end

  local icon = bw.Texture(layer, "ARTWORK", M.dialog.hd .. "flightmaster", 52)
  icon:SetPoint("CENTER", layer, "TOP", 0, -taxi.iconY * k)
  ui.title = Centred(layer, taxi.titleY, 20, taxi.muted)
  ui.name = Centred(layer, taxi.nameY, 34, bw.gold)
  ui.zone = Centred(layer, taxi.zoneY, 21, bw.light)
  local line = M.dialog.Ornament(layer)
  line:SetWidth((taxi.width - 110) * k)
  line:SetPoint("CENTER", layer, "TOP", 0, -taxi.lineY * k)
  ui.fare = bw.Text(layer, 22, taxi.muted)
  ui.coins = bw.Money(layer, taxi.coin)

  ui.faces = { taxi.Face(one, scale, bw.gold), taxi.Face(two, scale, bw.light) }
  ui.glyphs = {}
  local i
  for i = 1, 2 do
    local glyph = ui.faces[i]:CreateTexture(nil, "OVERLAY")
    local side = M.gamepadBar and M.gamepadBar.GlyphSide() or 56 * k
    glyph:SetWidth(side)
    glyph:SetHeight(side)
    glyph:SetPoint("CENTER", ui.faces[i], "LEFT", taxi.glyphInset * k, 0)
    glyph:Hide()
    ui.glyphs[i] = glyph
  end
  ui.pad = false

  layer:SetScript("OnUpdate", function() taxi.Update(dialog, entry) end)
  entry.taxi = ui
  return ui
end

-- "Fare" and the coins, centred together; red when the purse is short.
function taxi.Fare(ui, copper)
  local k = bw.k
  local y = -taxi.fareY * k
  ui.fare:SetText(M.L("TAXI_FARE"))
  local label = bw.TextWidth(ui.fare) + 16 * k
  ui.coins.Set(copper, "LEFT", ui.layer, "TOP", 0, y, true)
  local values = { math.floor(copper / 10000),
                   math.floor(math.mod(copper, 10000) / 100), math.mod(copper, 100) }
  local asked, money = M.CallGlobal("GetMoney")
  local color = asked and tonumber(money) and tonumber(money) < copper and taxi.poor
                or bw.light
  local width = label - 9 * k
  local n
  for n = 1, 3 do
    local part = ui.coins.parts[n]
    if values[n] > 0 or n == 3 and copper == 0 then
      width = width + bw.TextWidth(part.text) + (taxi.coin + 12) * k
      bw.Color(part.text, color)
    end
  end
  ui.fare:ClearAllPoints()
  ui.fare:SetPoint("LEFT", ui.layer, "TOP", -width / 2, y)
  ui.coins.Set(copper, "LEFT", ui.layer, "TOP", -width / 2 + label, y, true)
end

-- Without a destination or a fare the client's own layout stays.
function taxi.Apply(dialog, name, entry)
  local one, two = U.G(name .. "Button1"), U.G(name .. "Button2")
  if not one or not two or not entry.text or not M.dialog or not M.merchant then return end
  local destination = taxi.Destination(entry.text)
  local copper = destination and taxi.Cost(destination)
  if not copper then return end
  local ui = entry.taxi or taxi.Build(dialog, entry, one, two)

  local _, _, place, zone = string.find(destination, "^(.*), (.-)$")
  ui.title:SetText(M.L("TAXI_TITLE"))
  bw.FitText(ui.name, place or destination, (taxi.width - 60) * bw.k)
  ui.zone:SetText(zone or "")
  ui.faces[1].label:SetText(M.L("TAXI_FLY"))
  ui.faces[2].label:SetText(M.L("TAXI_CANCEL"))
  taxi.Fare(ui, copper)
  taxi.Backdrop(ui, place or destination, zone)

  ui.size = { dialog:GetWidth(), dialog:GetHeight() }
  ui.stock = { entry.text }
  local money = U.G(name .. "MoneyFrame")
  if money then table.insert(ui.stock, money) end
  ui.was = {}
  local i
  for i = 1, 2 do
    local button = ui.buttons[i]
    ui.was[i] = { button:GetWidth(), button:GetHeight(), M.merchant.ReadPoints(button) }
    local label = pop.Label(button)
    if label then table.insert(ui.stock, label) end
    local face = entry.buttons[i].face
    face.L:Hide()
    face.M:Hide()
    face.R:Hide()
    ui.faces[i].Up()
    ui.faces[i]:Show()
  end
  SetShown(ui.stock, false)
  entry.custom = true
  -- A is Fly and B is Cancel: no focus moves here (windowpad.lua WP.Fixed).
  dialog.uuiPadA = one
  ui.dirty = true
  ui.layer:Show()
  taxi.Layout(dialog, ui)
end

function taxi.Restore(dialog, entry)
  if not entry.custom then return end
  entry.custom = nil
  dialog.uuiPadA = nil
  local ui = entry.taxi
  ui.layer:Hide()
  dialog:SetWidth(ui.size[1])
  dialog:SetHeight(ui.size[2])
  local i, n
  for i = 1, 2 do
    local button, was = ui.buttons[i], ui.was[i]
    ui.faces[i]:Hide()
    button:SetWidth(was[1])
    button:SetHeight(was[2])
    if table.getn(was[3]) > 0 then
      button:ClearAllPoints()
      for n = 1, table.getn(was[3]) do
        local p = was[3][n]
        pcall(button.SetPoint, button, p[1], p[2] or dialog, p[3], p[4], p[5])
      end
    end
  end
  SetShown(ui.stock, true)
end

-- Back to the client's own look.
function pop.Restore(dialog)
  local entry = pop.dialogs[dialog]
  if not entry or not entry.shown then return end
  taxi.Restore(dialog, entry)
  entry.shown = nil
  SetShown(entry.art, false)
  SetShown(entry.hidden, true)
  if entry.text then pcall(entry.text.SetTextColor, entry.text, 1, 1, 1) end
  local i
  for i = 1, table.getn(entry.buttons) do
    local art = entry.buttons[i]
    art.face.L:Hide()
    art.face.M:Hide()
    art.face.R:Hide()
    local label = pop.Label(art.button)
    if label then
      pcall(label.SetTextColor, label, bw.gold[1], bw.gold[2], bw.gold[3])
      pcall(label.SetShadowColor, label, 0, 0, 0, 1)
    end
  end
end

-- A question lies over every window (user request 2026-12-20): the client's
-- popups and U.ShowConfirm, at the topmost strata and over the bag window (100)
-- and its drag ghost (400). The client's popup drew under the bag.
pop.LEVEL = 500

-- `probe`: any child frame of `dialog` (bw.SetLevel).
function pop.Raise(dialog, probe)
  if bw.detail then bw.detail.Restrata(dialog, 1) end
  bw.SetLevel(pop.LEVEL, dialog, probe)
end
U.RaiseDialog = pop.Raise

function pop.OnShow(dialog, name)
  pcall(pop.Raise, dialog, U.G(name .. "Button1"))
  local which = dialog.which
  local entry = pop.dialogs[dialog]
  if entry then pcall(taxi.Restore, dialog, entry) end
  if which and pop.tracked[which] then
    local ok, err = pcall(pop.Apply, dialog, name)
    if ok and which == taxi.which then
      ok, err = pcall(taxi.Apply, dialog, name, pop.dialogs[dialog])
    end
    if not ok then
      pop.Restore(dialog)
      if not pop.failed then
        pop.failed = true
        M.Print("popups: " .. tostring(err))
      end
    end
  else
    pop.Restore(dialog)
  end
end

function pop.Hook()
  if pop.hooked then return end
  local i
  for i = 1, pop.count do
    local name = "StaticPopup" .. i
    local dialog = U.G(name)
    if dialog then
      pop.hooked = true
      U.PostHookScript(dialog, "OnShow", function() pop.OnShow(dialog, name) end)
      -- A laid out popup hands its size and anchors back when it closes.
      U.PostHookScript(dialog, "OnHide", function()
        local entry = pop.dialogs[dialog]
        if entry and entry.custom then pcall(pop.Restore, dialog) end
      end)
      local ok, shown = pcall(dialog.IsShown, dialog)
      if ok and shown and shown ~= 0 then pop.OnShow(dialog, name) end
    end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function() pop.Hook() end)
