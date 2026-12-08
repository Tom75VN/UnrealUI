-- unrealUI :: mobile/dialog.lua
--
-- Mobile client: the NPC window shared by the gossip (gossip.lua) and quest
-- (quest.lua) dialogues (user requests 2026-12-04, reference render): the
-- merchant window's header, a scrolling page and one or two buttons. As tall as its
-- content, up to the other windows' height.
--
-- The client's window it stands in for stays shown, drawn at alpha 0 and
-- parked far off screen: hiding it ends the conversation
-- (npc_dialog.stock_root_hide_closes_interaction). Its alpha does not reach
-- its text, only its position does, and a clamped frame stays on screen (user
-- screenshot 2026-12-04). While unrealQuest's own dialogue replaces that
-- window, this one stands down.
--
-- Drawn at scale 1 in reference units times bw.k, with the bag window's art and
-- helpers.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc, dt = M.bags, M.merchant, M.bags and M.bags.detail
if not bw or not mc or not dt then return end

local D = {}
M.dialog = D

D.all = {}
D.width = 660
D.top, D.bottom = 88, 92            -- header above the page, footer below it
D.minView = 180
D.rowSize = 24
D.rowHeight, D.rowGap = 66, 8
D.icon = 40
-- From a row's left edge: icon centre, separator centre, text.
D.iconX, D.separatorX, D.textX = 44, 82, 100
D.tileHeight, D.tileGap, D.tileSlot = 76, 8, 62
D.titleX = 92 -- the shared header's (merchant.lua mc.Head)
D.buttonWidth, D.buttonHeight, D.buttonBottom = 240, 54, 22
D.park = 4000
D.art = { line = mc.ui .. "Mobile\\quick-drawer-line",
          diamond = mc.ui .. "Mobile\\quick-drawer-diamond",
          separator = mc.ui .. "Mobile\\gossip-separator" }
-- The interact button's art without its pointer
-- (tools/make_mobile_interact_icons.py).
D.hd = mc.ui .. "Mobile\\gossip-"

local P = {}
local meta = { __index = P }

-- `spec`: name (the window's global), root (the client's window), close (ends
-- the interaction), render(dialog), ready(dialog) and onHide (optional).
function D.New(spec)
  local dialog = setmetatable({ spec = spec, offset = 0, content = 0, viewHeight = D.minView,
                        probes = {}, labels = {}, rows = {}, tiles = {}, money = {} }, meta)
  -- dialogpad.lua walks these with a controller.
  table.insert(D.all, dialog)
  return dialog
end

-- A gold line with a diamond at its middle, as two textures on `owner`.
function D.Ornament(owner)
  local line = bw.Texture(owner, "ARTWORK", D.art.line)
  line:SetHeight(6 * bw.k)
  local diamond = bw.Texture(owner, "OVERLAY", D.art.diamond, 14)
  diamond:SetPoint("CENTER", line, "CENTER", 0, 0)
  return line, diamond
end

-- ---------------------------------------------------------------------------
-- The client's window
-- ---------------------------------------------------------------------------
function P:Replaced()
  local frame = M.G(self.spec.root)
  return frame and frame.unrealQuestDialogueSuppress and true or false
end

function P:NativeShown()
  local frame = M.G(self.spec.root)
  if not frame or type(frame.IsShown) ~= "function" then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and shown ~= 0 and true or false
end

-- Asked every frame: the client may lay its window out again. Only a frame
-- that has moved is re-anchored; re-anchoring a parked one makes it blink.
function P:Park()
  local frame = M.G(self.spec.root)
  if not frame or not self.nativePoints then return end
  local ok, point, _, _, x, y = pcall(frame.GetPoint, frame, 1)
  if ok and point == "TOPLEFT" and x == -D.park and y == D.park then return end
  if type(frame.SetClampedToScreen) == "function" then
    pcall(frame.SetClampedToScreen, frame, false)
  end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPLEFT", -D.park, D.park)
end

function P:Conceal(concealed)
  local frame = M.G(self.spec.root)
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not self.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      self.nativeAlpha = ok and tonumber(alpha) or 1
    end
    pcall(frame.SetAlpha, frame, 0)
    frame.uuiScreenGuardOff = true -- or core/screenguard.lua pulls it back, blinking
    if not self.nativePoints then
      self.nativePoints = mc.ReadPoints(frame)
      if type(frame.IsClampedToScreen) == "function" then
        local ok, clamped = pcall(frame.IsClampedToScreen, frame)
        self.nativeClamped = ok and clamped and clamped ~= 0 and true or false
      end
    end
    self:Park()
    return
  end
  frame.uuiScreenGuardOff = nil
  if self.nativeAlpha then
    pcall(frame.SetAlpha, frame, self.nativeAlpha)
    self.nativeAlpha = nil
  end
  local points, clamped = self.nativePoints, self.nativeClamped
  self.nativePoints, self.nativeClamped = nil, nil
  if clamped ~= nil and type(frame.SetClampedToScreen) == "function" then
    pcall(frame.SetClampedToScreen, frame, clamped)
  end
  if not points or table.getn(points) == 0 then return end
  pcall(frame.ClearAllPoints, frame)
  local i
  for i = 1, table.getn(points) do
    local p = points[i]
    pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
  end
end

-- ---------------------------------------------------------------------------
-- Text
-- ---------------------------------------------------------------------------
-- FontString has no GetStringHeight here: lines are cut by width and drawn one
-- per FontString. `width` in reference units.
function P:Wrap(text, width, size)
  local probe = self.probes[size]
  if not probe then
    probe = bw.Text(self.frame, size, bw.light)
    probe:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, 0)
    probe:SetAlpha(0)
    self.probes[size] = probe
  end
  -- The probe draws in the detail panel's font, so the widths are shared.
  return dt.Wrap(text or "", width * bw.k, size, function(value)
    probe:SetText(value)
    return bw.TextWidth(probe)
  end, dt.WidthCache(size))
end

-- Puts one line of text on `label`, touching only what changed: each page
-- event redraws the whole page (QUEST_DETAIL and QUEST_ITEM_UPDATE come
-- several times per quest), and setting a label's text lays it out again.
function D.PlaceLine(label, point, owner, x, y, text)
  if label.uuiLinePoint ~= point or label.uuiLineOwner ~= owner
     or label.uuiLineX ~= x or label.uuiLineY ~= y then
    label:ClearAllPoints()
    label:SetPoint(point, owner, "TOPLEFT", x, y)
    label.uuiLinePoint, label.uuiLineOwner = point, owner
    label.uuiLineX, label.uuiLineY = x, y
  end
  if label.uuiLineText ~= text then
    label:SetText(text)
    label.uuiLineText = text
  end
end

-- Draws `lines` from (x, y) down in `owner`, reusing `pool`; `centred` on x.
function D.Lines(owner, pool, lines, size, x, y, pitch, color, centred)
  local k = bw.k
  local i
  for i = 1, table.getn(lines) do
    local label = pool[i]
    if not label then
      label = bw.Text(owner, size, bw.light)
      pool[i] = label
    end
    D.PlaceLine(label, centred and "CENTER" or "LEFT", owner, x * k,
                -(y + (i - 0.5) * pitch) * k, lines[i])
    bw.Color(label, color or bw.light)
    label:Show()
  end
  for i = table.getn(lines) + 1, table.getn(pool) do pool[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- Page: Begin, then the pieces top down, then End
-- ---------------------------------------------------------------------------
function P:Begin()
  self.y = 4
  self.used = { rows = 0, tiles = 0, money = 0 }
  local size, pool
  for size, pool in pairs(self.labels) do pool.used = 0 end
end

function P:Gap(height)
  self.y = self.y + height
end

-- A wrapped paragraph; `centred` across the page.
function P:Text(text, size, color, centred)
  if not text or text == "" then return end
  local lines = self:Wrap(text, self.inner - 8, size)
  local pool = self.labels[size]
  if not pool then
    pool = { used = 0 }
    self.labels[size] = pool
  end
  local pitch, k = size + 8, bw.k
  local i
  for i = 1, table.getn(lines) do
    pool.used = pool.used + 1
    local label = pool[pool.used]
    if not label then
      label = bw.Text(self.list, size, bw.light)
      pool[pool.used] = label
    end
    D.PlaceLine(label, centred and "CENTER" or "LEFT", self.list,
                (centred and self.inner / 2 or 4) * k,
                -(self.y + (i - 0.5) * pitch) * k, lines[i])
    bw.Color(label, color or bw.light)
    label:Show()
  end
  self.y = self.y + table.getn(lines) * pitch
end

function P:NewRow()
  local dialog, k = self, bw.k
  local row = CreateFrame("Button", nil, self.list)
  row:SetFrameLevel(self.list:GetFrameLevel() + 2)
  row:SetWidth(self.inner * k)
  row:SetHeight(D.rowHeight * k)
  row:EnableMouse(true)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", D.rowHeight)
  row.icon = bw.Texture(row, "ARTWORK", D.hd .. "speak", D.icon)
  row.icon:SetPoint("CENTER", row, "LEFT", D.iconX * k, 0)
  row.separator = bw.Texture(row, "ARTWORK", D.art.separator)
  row.separator:SetWidth(12 * k)
  row.separator:SetPoint("CENTER", row, "LEFT", D.separatorX * k, 0)
  row.lines = {}
  local function Up() bw.SetSlices(row.face, "Row_Normal") end
  row:SetScript("OnMouseDown", function()
    row.downAt = dialog.offset
    bw.SetSlices(row.face, "Row_Selected")
  end)
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    -- A drag that scrolled the page is not a choice.
    if bw.TapBlocked(dialog) or row.downAt and math.abs(dialog.offset - row.downAt) > 4 then return end
    if row.run then row.run() end
  end)
  return row
end

-- `entry`: icon, text, run, faded.
function P:Row(entry)
  local k = bw.k
  self.used.rows = self.used.rows + 1
  local row = self.rows[self.used.rows]
  if not row then
    row = self:NewRow()
    self.rows[self.used.rows] = row
  end
  row.run = entry.run
  row.icon:SetTexture(entry.icon)
  row.icon:SetAlpha(entry.faded and 0.45 or 1)
  local lines = self:Wrap(entry.text, self.inner - D.textX - 18, D.rowSize)
  local pitch = D.rowSize + 4
  local height = math.max(D.rowHeight, table.getn(lines) * pitch + 28)
  row:SetHeight(height * k)
  -- Where it sits in the page, for the controller's focus (dialogpad.lua).
  row.padY, row.padH, row.padText = self.y, height, entry.text
  row.separator:SetHeight((height - 18) * k)
  local spec = bw.slices.Row_Normal
  local ratio = D.rowHeight * k / spec[3]
  row.face.L:SetWidth(spec[1] * ratio)
  row.face.R:SetWidth(spec[2] * ratio)
  D.Lines(row, row.lines, lines, D.rowSize, D.textX,
          (height - table.getn(lines) * pitch) / 2, pitch)
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", self.list, "TOPLEFT", 0, -self.y * k)
  row:Show()
  self.y = self.y + height + D.rowGap
end

function P:NewTile()
  local dialog, k = self, bw.k
  local width = (self.inner - D.tileGap) / 2
  local tile = CreateFrame("Button", nil, self.list)
  tile:SetFrameLevel(self.list:GetFrameLevel() + 2)
  tile:SetWidth(width * k)
  tile:SetHeight(D.tileHeight * k)
  tile:EnableMouse(true)
  tile.width = width
  tile.face = bw.Slices(tile, "BACKGROUND", "Row_Normal", D.tileHeight)
  local slot = bw.Texture(tile, "BORDER", bw.art .. "ItemSlot", D.tileSlot)
  slot:SetPoint("LEFT", tile, "LEFT", 8 * k, 0)
  tile.icon = tile:CreateTexture(nil, "ARTWORK")
  tile.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 4 * k, -4 * k)
  tile.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -4 * k, 4 * k)
  tile.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  tile.count = bw.Text(tile, 18, { 1, 1, 1 }, "RIGHT")
  tile.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -5 * k, 5 * k)
  tile.lines = {}
  tile:SetScript("OnMouseDown", function() tile.downAt = dialog.offset end)
  tile:SetScript("OnClick", function()
    if bw.TapBlocked(dialog) or tile.downAt and math.abs(dialog.offset - tile.downAt) > 4 then return end
    if tile.run then tile.run() end
  end)
  return tile
end

-- Items in two columns. Each: name, texture, count, color, usable, selected, run.
function P:Tiles(entries)
  local k = bw.k
  local count = table.getn(entries)
  local i
  for i = 1, count do
    local entry = entries[i]
    self.used.tiles = self.used.tiles + 1
    local tile = self.tiles[self.used.tiles]
    if not tile then
      tile = self:NewTile()
      self.tiles[self.used.tiles] = tile
    end
    tile.run = entry.run
    tile.padY = self.y + math.floor((i - 1) / 2) * (D.tileHeight + D.tileGap)
    tile.padH, tile.padText = D.tileHeight, entry.name
    tile.icon:SetTexture(entry.texture)
    tile.icon:SetVertexColor(1, entry.usable == false and 0.3 or 1,
                             entry.usable == false and 0.3 or 1)
    tile.count:SetText(entry.count and entry.count > 1 and tostring(entry.count) or "")
    bw.SetSlices(tile.face, entry.selected and "Row_Selected" or "Row_Normal")
    local x = D.tileSlot + 18
    local lines = self:Wrap(entry.name, tile.width - x - 10, 19)
    while table.getn(lines) > 2 do table.remove(lines) end
    D.Lines(tile, tile.lines, lines, 19, x, (D.tileHeight - table.getn(lines) * 24) / 2,
            24, entry.color)
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT", self.list, "TOPLEFT",
                  math.mod(i - 1, 2) * (tile.width + D.tileGap) * k,
                  -(self.y + math.floor((i - 1) / 2) * (D.tileHeight + D.tileGap)) * k)
    tile:Show()
  end
  self.y = self.y + math.ceil(count / 2) * (D.tileHeight + D.tileGap)
end

-- A label and a sum of money on one line.
function P:Money(label, copper)
  local k = bw.k
  self.used.money = self.used.money + 1
  local line = self.money[self.used.money]
  if not line then
    line = { label = bw.Text(self.list, 20, bw.light), coins = bw.Money(self.list, 20) }
    self.money[self.used.money] = line
  end
  line.label:ClearAllPoints()
  line.label:SetPoint("LEFT", self.list, "TOPLEFT", 4 * k, -(self.y + 15) * k)
  line.label:SetText(label)
  line.label:Show()
  line.coins.Set(copper, "LEFT", self.list, "TOPLEFT",
                 12 * k + bw.TextWidth(line.label), -(self.y + 15) * k, true)
  self.y = self.y + 32
end

-- Hides the pieces this page did not use (also for mail.lua's fixed pages).
function P:Trim()
  local i
  local size, pool
  for size, pool in pairs(self.labels) do
    for i = pool.used + 1, table.getn(pool) do pool[i]:Hide() end
  end
  for i = self.used.rows + 1, table.getn(self.rows) do self.rows[i]:Hide() end
  for i = self.used.tiles + 1, table.getn(self.tiles) do self.tiles[i]:Hide() end
  for i = self.used.money + 1, table.getn(self.money) do
    self.money[i].label:Hide()
    self.money[i].coins.Hide()
  end
end

function P:End()
  local k = bw.k
  self:Trim()
  self.content = self.y
  local most = bw.normal.height - D.top - D.bottom
  self.viewHeight = math.max(D.minView, math.min(most, self.y))
  self.frame:SetHeight((D.top + self.viewHeight + D.bottom) * k)
  self.scroll:SetHeight(self.viewHeight * k)
  self.child:SetHeight(self.viewHeight * k)
  self.list:SetHeight(self.viewHeight * k)
  bw.ScrollTo(self.offset, self)
end

-- ---------------------------------------------------------------------------
-- Header and footer
-- ---------------------------------------------------------------------------
function P:Header(name, role, unit, fallback)
  -- The same NPC on another page event: the portrait is not drawn again.
  local key = tostring(name) .. "|" .. tostring(role) .. "|" .. tostring(unit)
              .. "|" .. tostring(fallback)
  if self.headerKey == key then return end
  self.headerKey = key
  local k = bw.k
  bw.FitText(self.title, name or "", (D.width - D.titleX - 90) * k)
  role = role or ""
  self.subtitle:SetText(role)
  -- Without a role the name sits in the middle of the header band.
  self.title:ClearAllPoints()
  self.title:SetPoint("LEFT", self.frame, "TOPLEFT", D.titleX * k,
                      -(role ~= "" and 30 or 40) * k)
  if not unit or type(SetPortraitTexture) ~= "function" or
     not pcall(SetPortraitTexture, self.portrait, unit) then
    self.portrait:SetTexture(fallback or mc.ui .. "Mobile\\interact-buy")
  end
end

-- One or two buttons, each: text, run, off. A single one sits between ornaments.
function P:Buttons(list)
  local k = bw.k
  local count = table.getn(list)
  local gap = 24
  local i
  for i = 1, 2 do
    local button, spec = self.buttons[i], list[i]
    if spec then
      button.run = spec.run
      button.SetText(spec.text)
      button.on = not spec.off
      button.down = false
      button.Paint()
      button:ClearAllPoints()
      local x = count == 2 and (i == 1 and -1 or 1) * (D.buttonWidth + gap) / 2 or 0
      button:SetPoint("BOTTOM", self.frame, "BOTTOM", x * k, D.buttonBottom * k)
      button:Show()
    else
      button:Hide()
    end
  end
  for i = 1, table.getn(self.ornaments) do
    if count == 1 then self.ornaments[i]:Show() else self.ornaments[i]:Hide() end
  end
end

function P:BuildHeader()
  local dialog, frame = self, self.frame
  self.portrait, self.title, self.subtitle = mc.Head(frame)
  bw.CloseButton(frame, 62, function() dialog:Close() end, 10)
end

function P:BuildFooter()
  local frame, k = self.frame, bw.k
  self.buttons = {}
  local i
  for i = 1, 2 do
    local button
    button = bw.Button(frame, D.buttonWidth, D.buttonHeight, "", nil, function()
      if button.run then button.run() end
    end, mc.font.tab + 2)
    -- Over a row scrolled out of the page.
    button:SetFrameLevel(frame:GetFrameLevel() + 10)
    self.buttons[i] = button
  end
  local room = (D.width - D.buttonWidth) / 2 - bw.side - 16
  local middle = D.buttonBottom + D.buttonHeight / 2
  local left, leftMark = D.Ornament(frame)
  left:SetWidth(room * k)
  left:SetPoint("LEFT", frame, "BOTTOMLEFT", bw.side * k, middle * k)
  local right, rightMark = D.Ornament(frame)
  right:SetWidth(room * k)
  right:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -bw.side * k, middle * k)
  self.ornaments = { left, leftMark, right, rightMark }
end

function P:Build()
  if not bw.built then bw.Build() end
  local dialog, k = self, bw.k
  self.inner = D.width - bw.side * 2

  local frame = CreateFrame("Frame", self.spec.name, UIParent)
  self.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(D.width * k)
  frame:SetHeight((D.top + D.minView + D.bottom) * k)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  self:BuildHeader()

  local scroll = CreateFrame("ScrollFrame", nil, frame)
  self.scroll = scroll
  scroll:SetWidth(self.inner * k)
  scroll:SetHeight(D.minView * k)
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", bw.side * k, -D.top * k)
  local child = CreateFrame("Frame", nil, scroll)
  self.child = child
  child:SetWidth(self.inner * k)
  child:SetHeight(D.minView * k)
  scroll:SetScrollChild(child)
  self.list = CreateFrame("Frame", nil, child)
  self.list:SetWidth(self.inner * k)
  self.list:SetHeight(D.minView * k)
  self.thumb = frame:CreateTexture(nil, "OVERLAY")
  self.thumb:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  self.thumb:SetVertexColor(0.75, 0.6, 0.3, 0.7)
  self.thumb:SetWidth(5 * k)
  self.gridTop = D.top -- bw.ScrollTo's thumb track

  self:BuildFooter()

  frame:SetScript("OnUpdate", function()
    if dialog:Replaced() then
      dialog:StandDown()
      return
    end
    if not dialog:NativeShown() then
      dialog:Finish()
      return
    end
    dialog:Park()
    bw.Drag(dialog)
  end)
  frame:SetScript("OnHide", function()
    dialog.headerKey = nil
    bw.StopScroll(dialog)
    if dialog.spec.onHide then dialog.spec.onHide(dialog) end
    if not dialog.quiet then
      dialog.spec.close()
      dialog:Conceal(false)
    end
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, self.spec.name) end
  self.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
-- `keep`: the same page again, its scroll position kept.
function P:Open(keep)
  if self:Replaced() then
    self:StandDown()
    return
  end
  -- A deferred page event can outlive the native conversation.
  if not self:NativeShown() then
    self:Finish()
    return
  end
  if self.spec.ready and not self.spec.ready(self) then return false end
  if not self.built then self:Build() end
  if not keep then self.offset = 0 end
  self.spec.render(self)
  self:Conceal(true)
  self.frame:Show()
end

-- A page event: drawn next frame, after the client has filled its own window.
function P:Request(keep)
  if self.failed then return end
  local dialog, id = self, self.spec.name .. ".show"
  local deadline = GetTime() + 2
  local function TryOpen()
    M.UnregisterUpdate(id)
    local ok, result = pcall(dialog.Open, dialog, keep)
    if not ok then
      dialog:Fail(result)
    elseif result == false then
      -- Keep the native window usable while uncached dialogue data arrives.
      dialog:Finish()
      if GetTime() < deadline then M.RegisterUpdate(id, 0.1, TryOpen) end
    end
  end
  M.RegisterUpdate(id, 0.01, TryOpen)
end

function P:Shown()
  return self.frame and self.frame:IsShown() and true or false
end

-- The player closing it.
function P:Close()
  if self.frame then self.frame:Hide() end
end

function P:HideQuietly()
  M.UnregisterUpdate(self.spec.name .. ".show")
  self.quiet = true
  if self.frame then pcall(self.frame.Hide, self.frame) end
  self.quiet = nil
end

-- The client ended the interaction.
function P:Finish()
  self:HideQuietly()
  self:Conceal(false)
end

-- unrealQuest's dialogue now owns the client's window and its alpha.
function P:StandDown()
  self:HideQuietly()
  self.nativeAlpha, self.nativePoints, self.nativeClamped = nil, nil, nil
  local frame = M.G(self.spec.root)
  if frame then frame.uuiScreenGuardOff = nil end
end

function P:Fail(err)
  self.failed = true
  self:Finish() -- the client's window takes over: the conversation stays
  M.Print(self.spec.name .. ": " .. tostring(err))
end

-- The NPC's name and the unit it was read from: "npc" can be empty during a
-- quest dialogue (units.npc_unitid_empty_during_quest_dialogue).
function D.Npc()
  local units = { "npc", "questnpc" }
  local i
  for i = 1, 2 do
    local ok, name = M.CallGlobal("UnitName", units[i])
    if ok and type(name) == "string" and name ~= "" then return name, units[i] end
  end
  return nil, nil
end
