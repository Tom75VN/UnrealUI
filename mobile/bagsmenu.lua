-- unrealUI :: mobile/bagsmenu.lua
--
-- Mobile client: the bag window's "..." menu, drawn after the user's reference
-- image (2026-12-01): Saved Bank, Delete Grey Items and Bag Settings, plus Pick
-- Lock for a Rogue who knows it. Selling greys is the merchant window's button
-- (mobile/merchant.lua). Also the settings panel and the saved bank the entries
-- open.
--
-- The saved bank is modules/bankview.lua's per-character snapshot
-- (UnrealUIBankCacheDB), taken here while a banker is open and shown read-only
-- in the bag window. The bank's main pane reports no stack counts on this
-- client (bank.stack_count_region_not_visible) and the desktop's inferred
-- counts are not ported, so its stacks are saved without a number.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local menu = { rows = {} }
bw.menu = menu

menu.width, menu.rowHeight, menu.headHeight = 450, 82, 64
menu.pad = 20
menu.titleSize, menu.labelSize = 27, 29
menu.cream = { 0.96, 0.86, 0.66 }

-- ---------------------------------------------------------------------------
-- Panels: the gold-rimmed frame with its arrow, title and divider lines
-- ---------------------------------------------------------------------------
function menu.Panel(title)
  local k = bw.k
  local p = CreateFrame("Frame", nil, bw.frame)
  p.uuiOverlay = true
  p:Hide()
  p:EnableMouse(true)
  p:SetWidth(menu.width * k)
  bw.NineSlice(p, "BACKGROUND", "MenuFrame", 18)
  p:SetPoint("TOPRIGHT", bw.more, "BOTTOMRIGHT", 14 * k, -18 * k)
  -- The arrow's foot covers the rim under it; its tip is under the button.
  local arrow = bw.Texture(p, "ARTWORK", bw.art .. "MenuArrow", 36)
  arrow:SetPoint("BOTTOM", p, "TOPRIGHT", -(14 + bw.moreWidth / 2) * k, -5 * k)
  p.title = bw.Text(p, menu.titleSize, bw.gold, "CENTER")
  p.title:SetPoint("CENTER", p, "TOP", 0, -32 * k)
  bw.FitText(p.title, title, (menu.width - 150) * k)
  local half = bw.TextWidth(p.title) / 2
  local function Ornament(point, mirrored)
    local t = bw.Texture(p, "ARTWORK", bw.art .. "MenuOrnament")
    t:SetWidth(70 * k)
    t:SetHeight(10 * k)
    if mirrored then t:SetTexCoord(1, 0, 0, 1) end
    t:SetPoint(point, p, "TOP", (mirrored and 1 or -1) * (half + 12 * k), -32 * k)
  end
  Ornament("RIGHT")
  Ornament("LEFT", true)
  p.lines = {}
  return p
end

-- A divider line `y` below the panel's top.
function menu.Line(p, index, y)
  local line = p.lines[index]
  if not line then
    line = bw.Texture(p, "ARTWORK", bw.art .. "MenuLine")
    line:SetHeight(8 * bw.k)
    p.lines[index] = line
  end
  line:ClearAllPoints()
  line:SetPoint("LEFT", p, "TOPLEFT", menu.pad * bw.k, -y * bw.k)
  line:SetPoint("RIGHT", p, "TOPRIGHT", -menu.pad * bw.k, -y * bw.k)
  line:Show()
end

function menu.Row(p, rows, index, onClick)
  local row = rows[index]
  if row then return row end
  local k = bw.k
  row = CreateFrame("Button", nil, p)
  row:SetWidth((menu.width - 12) * k)
  row:SetHeight(menu.rowHeight * k)
  row.shade = bw.Texture(row, "BACKGROUND", "Interface\\BUTTONS\\WHITE8X8")
  row.shade:SetAllPoints(row)
  row.shade:SetVertexColor(1, 0.82, 0.3, 0.12)
  row.shade:Hide()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetWidth(56 * k)
  row.icon:SetHeight(56 * k)
  row.icon:SetPoint("CENTER", row, "LEFT", 54 * k, 0)
  row.label = bw.Text(row, menu.labelSize, menu.cream)
  row:SetScript("OnMouseDown", function() row.shade:Show() end)
  local function Up() row.shade:Hide() end
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function() onClick(row) end)
  rows[index] = row
  return row
end

function menu.PaintRow(row, label, icon)
  local k = bw.k
  if row.iconPath ~= icon then
    row.iconPath = icon
    row.icon:SetTexture(icon)
  end
  bw.FitText(row.label, label, (menu.width - 118) * k)
  row.label:ClearAllPoints()
  row.label:SetPoint("LEFT", row, "LEFT", 94 * k, 0)
end

-- The panel and its catcher go over everything in the window (user reports
-- 2026-12-09 and 2026-12-28: the menu under the bag slots). The strata is only
-- above a docked window's: the normal one is already in it, so the level counts
-- from the highest one the slots and the item panel have reached (bw.TopLevel).
-- Run on every open: Dock and Undock change the window's strata and levels.
function menu.Lift(frame, offset)
  bw.detail.Restrata(frame, 1)
  local level = bw.TopLevel(bw.frame, 1) + offset
  frame:SetFrameLevel(level)
  local children = { frame:GetChildren() }
  local i
  for i = 1, table.getn(children) do children[i]:SetFrameLevel(level + 2) end
end

-- A tap anywhere else on the window only closes the open panel.
function menu.Catch(shown)
  if not menu.catcher then
    local catcher = CreateFrame("Button", nil, bw.frame)
    menu.catcher = catcher
    catcher.uuiOverlay = true
    catcher:SetAllPoints(bw.frame)
    catcher:EnableMouse(true)
    catcher:SetScript("OnClick", function() bw.CloseMenu() end)
  end
  if shown then
    menu.Lift(menu.catcher, 10)
    menu.catcher:Show()
  else
    menu.catcher:Hide()
  end
end

function menu.Show(panel)
  bw.CloseMenu()
  menu.Catch(true)
  bw.more.SetOpen(true)
  menu.Lift(panel, 20)
  panel:Show()
  menu.open = panel
  panel.uuiPadModal = bw.CloseMenu
end

function bw.CloseMenu()
  if not menu.open then return end
  menu.open:Hide()
  menu.open = nil
  menu.Catch(false)
  bw.more.SetOpen(false)
end

-- ---------------------------------------------------------------------------
-- Bag Options
-- ---------------------------------------------------------------------------
function menu.Entries()
  local art = bw.art .. "Icon_"
  local list = {
    { M.L("BAGS_SAVED_BANK"), art .. "Chest", menu.OpenBank },
    { M.L("BAGS_DELETE_GREY"), art .. "Trash", bw.DeleteGreys },
  }
  if bw.KnowsPickLock() then
    table.insert(list, { M.L("BAGS_PICK_LOCK"), "Interface\\Icons\\Spell_Nature_MoonKey",
                         bw.PickLock })
  end
  table.insert(list, { M.L("BAGS_SETTINGS"), art .. "Gear", menu.OpenSettings })
  return list
end

function menu.Paint()
  local p = menu.panel
  local list = menu.Entries()
  local i
  for i = 1, table.getn(list) do
    local entry = list[i]
    local row = menu.Row(p, menu.rows, i, function(self)
      bw.CloseMenu()
      self.action()
    end)
    local y = menu.headHeight + (i - 1) * menu.rowHeight
    menu.Line(p, i, y)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", p, "TOPLEFT", 6 * bw.k, -y * bw.k)
    row.action = entry[3]
    menu.PaintRow(row, entry[1], entry[2])
    row:Show()
  end
  for i = table.getn(list) + 1, table.getn(menu.rows) do
    menu.rows[i]:Hide()
    if p.lines[i] then p.lines[i]:Hide() end
  end
  p:SetHeight((menu.headHeight + table.getn(list) * menu.rowHeight + 10) * bw.k)
end

function bw.ToggleMenu()
  if menu.open then
    bw.CloseMenu()
    return
  end
  if not menu.panel then menu.panel = menu.Panel(M.L("BAGS_OPTIONS")) end
  menu.Paint()
  menu.Show(menu.panel)
end

-- ---------------------------------------------------------------------------
-- Bag Settings
-- ---------------------------------------------------------------------------
-- saved key, label, on when the saved value is this, what to run after.
menu.settings = {
  { key = "left", label = "BAGS_SET_LEFT", on = true,
    run = function() bw.Anchor() end },
  { key = "noRims", label = "BAGS_SET_RIMS", on = false,
    run = function() bw.Refresh() end },
}

function menu.BuildSettings()
  local p = menu.Panel(M.L("BAGS_SETTINGS"))
  menu.settingsPanel = p
  local k = bw.k
  local rows = {}
  menu.settingsRows = rows
  local count = table.getn(menu.settings)
  local i
  for i = 1, count do
    local setting = menu.settings[i]
    local y = menu.headHeight + (i - 1) * menu.rowHeight
    menu.Line(p, i, y)
    local row = menu.Row(p, rows, i, function(self)
      local saved = bw.Saved()
      saved[setting.key] = not saved[setting.key] and true or nil
      self.PaintToggle()
      if setting.run then setting.run() end
    end)
    row:SetPoint("TOPLEFT", p, "TOPLEFT", 6 * k, -y * k)
    row.icon:Hide()
    bw.FitText(row.label, M.L(setting.label), (menu.width - 150) * k)
    row.label:SetPoint("LEFT", row, "LEFT", 22 * k, 0)
    row.toggle = row:CreateTexture(nil, "ARTWORK")
    row.toggle:SetWidth(76 * k)
    row.toggle:SetHeight(38 * k)
    row.toggle:SetPoint("RIGHT", row, "RIGHT", -20 * k, 0)
    function row.PaintToggle()
      local on = (bw.Saved()[setting.key] and true or false) == setting.on
      row.toggle:SetTexture(bw.mobileArt .. "quick-drawer-toggle-" .. (on and "on" or "off"))
    end
    row.PaintToggle()
  end
  local y = menu.headHeight + count * menu.rowHeight
  menu.Line(p, count + 1, y)
  local row = menu.Row(p, rows, count + 1, function()
    bw.CloseMenu()
    bw.DefaultBags()
  end)
  row:SetPoint("TOPLEFT", p, "TOPLEFT", 6 * k, -y * k)
  row.icon:Hide()
  bw.FitText(row.label, M.L("BAGS_DEFAULT"), (menu.width - 60) * k)
  row.label:SetPoint("LEFT", row, "LEFT", 22 * k, 0)
  p:SetHeight((menu.headHeight + (count + 1) * menu.rowHeight + 10) * k)
end

function menu.OpenSettings()
  if not menu.settingsPanel then menu.BuildSettings() end
  -- The settings window's Mobile page writes the same values
  -- (mobile/settings.lua), so the toggles are repainted on every open.
  local i
  for i = 1, table.getn(menu.settingsRows or {}) do
    local row = menu.settingsRows[i]
    if row and row.PaintToggle then row.PaintToggle() end
  end
  menu.Show(menu.settingsPanel)
end

-- ---------------------------------------------------------------------------
-- Saved bank
-- ---------------------------------------------------------------------------
local bank = { live = false, pending = 0, sawItems = false }
bw.bank = bank
bank.mainSlots = 24

function bank.Store()
  if type(UnrealUIBankCacheDB) ~= "table" then UnrealUIBankCacheDB = { version = 1 } end
  if type(UnrealUIBankCacheDB.bags) ~= "table" then UnrealUIBankCacheDB.bags = {} end
  return UnrealUIBankCacheDB
end

-- Backslashes are not trusted to survive saving (modules/bankview.lua).
function bank.Item(bag, slot)
  local texture, count, _, quality = M.ContainerSlotInfo(bag, slot)
  local link = M.ContainerSlotLink(bag, slot)
  if not link then return nil end
  local item = { l = link, q = M.ItemQuality(link, quality) }
  if type(texture) == "string" and string.find(texture, "\\", 1, true) then
    item.i = string.gsub(texture, "\\", "/")
    item.b = 1
  else
    item.i = texture
  end
  count = tonumber(count)
  if count and count > 1 then item.c = count end
  return item
end

function bank.Icon(item)
  if type(item.i) == "string" and item.i ~= "" then
    if item.b then return (string.gsub(item.i, "/", "\\")) end
    return item.i
  end
  if type(item.i) == "number" then return item.i end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function bank.Snapshot()
  local ok, purchased = M.CallGlobal("GetNumBankSlots")
  purchased = ok and tonumber(purchased) or 0
  local ids = { -1 }
  local i, slot
  for i = 1, math.min(6, purchased) do table.insert(ids, i + 4) end
  local bags, found = {}, 0
  for i = 1, table.getn(ids) do
    local id = ids[i]
    local size = M.ContainerSlotCount(id)
    if id == -1 and size <= 0 then size = bank.mainSlots end
    if size > 0 then
      local entry = { id = id, size = size, items = {} }
      for slot = 1, size do
        local item = bank.Item(id, slot)
        if item then
          entry.items[slot] = item
          found = found + 1
        end
      end
      table.insert(bags, entry)
    end
  end
  -- The bank can open before its contents arrive: an empty read counts only
  -- after a filled one.
  if found == 0 and not bank.sawItems then return false end
  if found > 0 then bank.sawItems = true end
  local db = bank.Store()
  db.bags = bags
  local timeOk, now = M.CallGlobal("time")
  if timeOk and tonumber(now) then db.savedAt = now end
  return true
end

function bank.Tick()
  if not bank.live then
    M.UnregisterUpdate("mobilebags.bank")
    return
  end
  if bank.pending > 0 and not M.CursorHasItem() and bank.Snapshot() then
    bank.pending = bank.pending - 1
    if bw.view == "bank" then bw.dirty = true end
  end
end

-- Every saved slot, as read-only entries.
function bank.Entries()
  local list, used = {}, 0
  local bags = bank.Store().bags
  local i, slot
  for i = 1, table.getn(bags) do
    local bag = bags[i]
    if type(bag) == "table" and type(bag.items) == "table" then
      for slot = 1, math.min(64, tonumber(bag.size) or 0) do
        local item = bag.items[slot]
        if type(item) ~= "table" or type(item.l) ~= "string" then item = nil end
        if item then used = used + 1 end
        table.insert(list, { kind = "saved", bag = 1000 + i, slot = slot, item = item })
      end
    end
  end
  return list, used
end

function menu.OpenBank()
  bw.SetView("bank")
end

local events = CreateFrame("Frame", nil, UIParent)
local names = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
                "PLAYERBANKBAGSLOTS_CHANGED", "BAG_UPDATE" }
local n
for n = 1, table.getn(names) do pcall(events.RegisterEvent, events, names[n]) end
events:SetScript("OnEvent", function()
  if event == "BANKFRAME_OPENED" then
    bank.live, bank.sawItems, bank.pending = true, false, 1
    M.RegisterUpdate("mobilebags.bank", 0.25, bank.Tick)
  elseif event == "BANKFRAME_CLOSED" then
    bank.live = false
    M.UnregisterUpdate("mobilebags.bank")
  elseif bank.live then
    bank.pending = 1
  end
end)
