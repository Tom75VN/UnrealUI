-- unrealUI :: mobile/merchant.lua
--
-- Mobile client: the merchant window (user request 2026-12-03, reference
-- render): NPC header, Merchant / Buyback tabs, search and filter, a two-column
-- item list, the quantity stepper with Buy and Sell Junk, and the money line.
-- The Inventory (bags.lua) is docked on its right by bw.Dock, so selling,
-- sorting and the item panel are the bag window's own. A tapped row opens that
-- panel (bagsdetail.lua) over the Inventory.
--
-- The client's MerchantFrame stays shown but drawn at alpha 0 (a parent's
-- alpha multiplies its children on this client): hiding it would end the
-- interaction, and M.MerchantOpen, which the bag reads to sell, asks it.
-- It is also moved off screen (mc.Conceal). Closing here calls
-- CloseMerchant; MERCHANT_CLOSED closes this window.
--
-- BuyMerchantItem always sends a count of 1 here (client documentation), so a
-- quantity of N buys the vendor's lot N times, one per tick. Buyback indexes
-- stay sparse after a repurchase (merchant.buyback_sparse_indices_and_refresh):
-- all 12 are read.
--
-- Drawn at scale 1 in reference units times bw.k, with the bag window's art and
-- helpers; the list scrolls by re-anchoring, as the bag grid does.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local mc = {}
M.merchant = mc

mc.name = "UnrealUIMobileMerchant"
mc.maxWidth, mc.gap, mc.bagWidth = 590, 20, 840
mc.listTop, mc.listBottom = 208, 146
mc.rowHeight, mc.rowPitch, mc.columnGap = 84, 92, 10
mc.icon = 70
mc.maxQuantity = 99
mc.buyInterval = 0.2
mc.font = { name = 28, sub = 17, tab = 21, tool = 20, row = 19, price = 18,
            count = 18, foot = 20, menu = 21, step = 30 }
mc.red = { 1.00, 0.25, 0.20 }
mc.ui = "Interface\\AddOns\\unrealUI\\media\\Textures\\"
-- tools/make_mobile_merchant_icons.py (user art 2026-12-04).
mc.icons = { coins = mc.ui .. "Mobile\\merchant-coins",
             junk = mc.ui .. "Mobile\\merchant-junk",
             buyback = mc.ui .. "Mobile\\merchant-buyback" }
-- The gold icons would not show on a gold button: there they swap to the user's
-- bronze art, and the sack, which has none, is tinted.
mc.bronze = { [mc.icons.coins] = mc.ui .. "Mobile\\merchant-coins-bronze",
              [mc.icons.buyback] = mc.ui .. "Mobile\\merchant-buyback-bronze" }
mc.ink = { 0.36, 0.21, 0.05 }
-- A label on a gold button: the dark text of the Spellbook's Assign.
mc.dark = { 0.20, 0.12, 0.04 }
mc.goldFonts = {}
mc.filters = { "all", "usable", "affordable" }
mc.filterLabel = { all = "MERCHANT_FILTER_ALL", usable = "MERCHANT_FILTER_USABLE",
                   affordable = "MERCHANT_FILTER_AFFORDABLE" }
-- Header portrait, in reference units: its centre from the window's top left
-- corner, over which it hangs as the Inventory's bag does, ring outer size,
-- then the round portrait and its disc.
mc.emblem = { x = 28, y = 36, ring = 96, portrait = 84, disc = 84 }
-- ui-merchant-repair-icons.tga (512x256): the repair-all cell, in texels.
mc.repairCell = { 1, 73, 138, 210 }

mc.tab = "merchant"
mc.filter = "all"
mc.quantity = 1
mc.offset, mc.content = 0, 0
mc.rows = {}
mc.entries = {}

-- ---------------------------------------------------------------------------
-- Client reads
-- ---------------------------------------------------------------------------
function mc.Money()
  local ok, copper = M.CallGlobal("GetMoney")
  return ok and tonumber(copper) or 0
end

-- The |cffRRGGBB colour of an item link, or nil.
function mc.LinkColor(link)
  if type(link) ~= "string" then return nil end
  local _, _, r, g, b = string.find(link, "|c%x%x(%x%x)(%x%x)(%x%x)")
  if not r then return nil end
  return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 }
end

function mc.ReadMerchant()
  local list = {}
  local ok, count = M.CallGlobal("GetMerchantNumItems")
  count = ok and tonumber(count) or 0
  local i
  for i = 1, count do
    local okInfo, name, texture, price, quantity, available, usable =
      M.CallGlobal("GetMerchantItemInfo", i)
    if okInfo and name and name ~= "" then
      local okLink, link = M.CallGlobal("GetMerchantItemLink", i)
      table.insert(list, { index = i, name = name, texture = texture,
                           price = tonumber(price) or 0,
                           quantity = tonumber(quantity) or 1,
                           available = tonumber(available) or -1,
                           usable = usable and true or false,
                           color = okLink and mc.LinkColor(link) or nil })
    end
  end
  return list
end

function mc.ReadBuyback()
  local list = {}
  local ok, count = M.CallGlobal("GetNumBuybackItems")
  count = ok and tonumber(count) or 12
  local i
  for i = 1, count do
    -- The fourth result is the quality; the stack count is the fifth.
    local okInfo, name, texture, price, _, quantity = M.CallGlobal("GetBuybackItemInfo", i)
    if okInfo and name and name ~= "" then
      local okLink, link = M.CallGlobal("GetBuybackItemLink", i)
      table.insert(list, { index = i, name = name, texture = texture,
                           price = tonumber(price) or 0,
                           quantity = tonumber(quantity) or 1, available = -1,
                           usable = true, color = okLink and mc.LinkColor(link) or nil })
    end
  end
  return list
end

function mc.Shows(entry, money)
  if mc.query and mc.query ~= "" and
     not string.find(string.lower(entry.name), mc.query, 1, true) then
    return false
  end
  if mc.filter == "usable" then return entry.usable end
  if mc.filter == "affordable" then return entry.price <= money end
  return true
end

-- The NPC's subname ("Innkeeper"): its tooltip's second line when that line
-- has no number (otherwise it is the level line).
function mc.Subname()
  if not mc.tip then mc.tip = M.CreateScannerTooltip(mc.name .. "Tip") end
  local tipName = mc.name .. "Tip"
  local text = M.ScanWithTooltip(mc.tip, function(tip)
    tip:SetUnit("npc")
    return M.TooltipRegionText(M.G(tipName .. "TextLeft2"))
  end)
  if type(text) ~= "string" or string.find(text, "%d") then return nil end
  return text
end

-- ---------------------------------------------------------------------------
-- The client's merchant window, kept shown, invisible and off screen: at alpha
-- 0 alone its item buttons still took the taps meant for the rows above them
-- (focus MerchantItem4ItemButton, Android 2026-12-04).
-- ---------------------------------------------------------------------------
function mc.ReadPoints(frame)
  local points = {}
  local ok, count = pcall(frame.GetNumPoints, frame)
  local i
  for i = 1, ok and tonumber(count) or 1 do
    local got, point, rel, relPoint, x, y = pcall(frame.GetPoint, frame, i)
    if got and point then table.insert(points, { point, rel, relPoint, x, y }) end
  end
  return points
end

-- Asked again each tick: the client may lay its window out after MERCHANT_SHOW.
function mc.MoveAway()
  local frame = M.G("MerchantFrame")
  if not frame or not mc.nativePoints then return end
  local ok, left = pcall(frame.GetLeft, frame)
  if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
end

function mc.RestorePoints(frame)
  local points = mc.nativePoints
  mc.nativePoints = nil
  if not points or table.getn(points) == 0 then return end
  pcall(frame.ClearAllPoints, frame)
  local i
  for i = 1, table.getn(points) do
    local p = points[i]
    pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
  end
end

function mc.Conceal(concealed)
  local frame = M.G("MerchantFrame")
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not mc.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      mc.nativeAlpha = ok and tonumber(alpha) or 1
    end
    pcall(frame.SetAlpha, frame, 0)
    frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
    if not mc.nativePoints then mc.nativePoints = mc.ReadPoints(frame) end
    mc.MoveAway()
  else
    frame.uuiScreenGuardOff = nil
    if mc.nativeAlpha then
      pcall(frame.SetAlpha, frame, mc.nativeAlpha)
      mc.nativeAlpha = nil
    end
    mc.RestorePoints(frame)
  end
end

-- ---------------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------------
function mc.NewRow()
  local k = bw.k
  local row = CreateFrame("Button", nil, mc.list)
  row:SetFrameLevel(mc.list:GetFrameLevel() + 2)
  row:SetWidth(mc.columnWidth * k)
  row:SetHeight(mc.rowHeight * k)
  row:EnableMouse(true)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", mc.rowHeight)
  local slot = bw.Texture(row, "BORDER", bw.art .. "ItemSlot", mc.icon)
  slot:SetPoint("LEFT", row, "LEFT", 8 * k, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 4 * k, -4 * k)
  row.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -4 * k, 4 * k)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.count = bw.Text(row, mc.font.count, { 1, 1, 1 }, "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -6 * k, 6 * k)
  row.stock = bw.Text(row, mc.font.count, bw.gold, "LEFT")
  row.stock:SetPoint("TOPLEFT", slot, "TOPLEFT", 6 * k, -5 * k)
  row.label = bw.Text(row, mc.font.row, bw.light, "LEFT")
  row.label:SetPoint("TOPLEFT", row, "TOPLEFT", (mc.icon + 18) * k, -10 * k)
  row.label:SetWidth((mc.columnWidth - mc.icon - 28) * k)
  row.label:SetHeight(46 * k)
  pcall(row.label.SetJustifyV, row.label, "TOP")
  row.price = bw.Money(row, mc.font.price)
  row:SetScript("OnMouseDown", function() row:SetAlpha(0.7) end)
  local function Up() row:SetAlpha(1) end
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    if bw.TapBlocked(mc) then return end
    if row.entry then mc.Select(row.entry.index) end
  end)
  return row
end

function mc.PaintRow(row, entry, money)
  row.entry = entry
  row.icon:SetTexture(entry.texture)
  local usable = entry.usable
  row.icon:SetVertexColor(1, usable and 1 or 0.3, usable and 1 or 0.3)
  row.count:SetText(entry.quantity > 1 and tostring(entry.quantity) or "")
  row.stock:SetText(entry.available >= 0 and "(" .. entry.available .. ")" or "")
  row.label:SetText(entry.name)
  bw.Color(row.label, entry.color or bw.light)
  bw.SetSlices(row.face, mc.selected == entry.index and "Row_Selected" or "Row_Normal")
  local k = bw.k
  row.price.Set(entry.price, "RIGHT", row, "BOTTOMRIGHT", -14 * k, 20 * k)
  local color = entry.price > money and mc.red or bw.light
  local n
  for n = 1, 3 do bw.Color(row.price.parts[n].text, color) end
end

-- ---------------------------------------------------------------------------
-- Layout and refresh
-- ---------------------------------------------------------------------------
function mc.Layout()
  local money = mc.Money()
  local source = mc.tab == "buyback" and mc.ReadBuyback() or mc.ReadMerchant()
  local shown = {}
  local i
  local found = false
  for i = 1, table.getn(source) do
    local entry = source[i]
    if mc.Shows(entry, money) then table.insert(shown, entry) end
    if entry.index == mc.selected then found = true end
  end
  if not found then mc.selected = nil end
  mc.entries = source

  local k = bw.k
  local count = table.getn(shown)
  for i = 1, count do
    local row = mc.rows[i]
    if not row then
      row = mc.NewRow()
      mc.rows[i] = row
    end
    local x = math.mod(i - 1, 2) * (mc.columnWidth + mc.columnGap)
    local y = math.floor((i - 1) / 2) * mc.rowPitch
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", mc.list, "TOPLEFT", x * k, -y * k)
    mc.PaintRow(row, shown[i], money)
    row:Show()
  end
  for i = count + 1, table.getn(mc.rows) do mc.rows[i]:Hide() end
  mc.content = math.ceil(count / 2) * mc.rowPitch
  if count == 0 then
    mc.note:SetText(M.L(mc.tab == "buyback" and "MERCHANT_BUYBACK_EMPTY" or "MERCHANT_EMPTY"))
    mc.note:Show()
  else
    mc.note:Hide()
  end
  mc.ScrollTo(mc.offset)
end

function mc.Entry(index)
  local i
  for i = 1, table.getn(mc.entries) do
    if mc.entries[i].index == index then return mc.entries[i] end
  end
  return nil
end

-- Lots of the selected item the player can buy now, at least 1.
function mc.MaxQuantity()
  local entry = mc.selected and mc.Entry(mc.selected)
  if not entry or mc.tab == "buyback" then return 1 end
  local most = mc.maxQuantity
  if entry.price > 0 then most = math.min(most, math.floor(mc.Money() / entry.price)) end
  if entry.available >= 0 then most = math.min(most, entry.available) end
  return math.max(1, most)
end

-- The selected row can be bought now.
function mc.CanBuy()
  local entry = mc.selected and mc.Entry(mc.selected)
  return entry and not mc.buying and entry.price <= mc.Money() and true or false
end

function mc.PaintChrome()
  local okName, name = M.CallGlobal("UnitName", "npc")
  bw.FitText(mc.title, okName and name or M.L("MERCHANT_TAB"),
             (mc.width - 92 - 160) * bw.k)
  local sub = mc.subname and (mc.subname .. " - " .. M.L("MERCHANT_TAB"))
              or M.L("MERCHANT_TAB")
  mc.subtitle:SetText(sub)
  local okRepair, repair = M.CallGlobal("CanMerchantRepair")
  if okRepair and repair then mc.repair:Show() else mc.repair:Hide() end

  mc.merchantTab.selected = mc.tab == "merchant"
  mc.buybackTab.selected = mc.tab == "buyback"
  mc.merchantTab.Paint()
  mc.buybackTab.Paint()

  local buyback = mc.tab == "buyback"
  mc.quantity = math.max(1, math.min(mc.quantity, mc.MaxQuantity()))
  mc.amount:SetText(tostring(mc.quantity))
  local entry = mc.selected and mc.Entry(mc.selected)
  local busy = mc.buying and true or false
  mc.minus.SetOn(not buyback and entry and not busy and mc.quantity > 1)
  mc.plus.SetOn(not buyback and entry and not busy and mc.quantity < mc.MaxQuantity())
  bw.Color(mc.amount, buyback and bw.off or bw.light)
  mc.buy.SetText(M.L(buyback and "MERCHANT_BUY_BACK" or "MERCHANT_BUY"))
  mc.buy.SetOn(mc.CanBuy())
  mc.buy.Paint()
  bw.detail.PaintBuy()

  mc.money.Set(mc.Money(), "RIGHT", mc.frame, "BOTTOMRIGHT", -30 * bw.k, 30 * bw.k)
end

function mc.Refresh()
  if not mc.frame or not mc.frame:IsShown() then return end
  mc.dirty = false
  mc.Layout()
  mc.PaintChrome()
  if not mc.selected then
    bw.detail.CloseVendor()
  elseif bw.detail.ShowsVendor(mc.tab, mc.selected) then
    bw.detail.Refresh()
  end
end

-- ---------------------------------------------------------------------------
-- Scrolling (bags.lua's method)
-- ---------------------------------------------------------------------------
function mc.ScrollTo(offset)
  local range = math.max(0, mc.content - mc.viewHeight)
  mc.offset = math.max(0, math.min(range, offset))
  mc.list:ClearAllPoints()
  mc.list:SetPoint("TOPLEFT", mc.child, "TOPLEFT", 0, mc.offset * bw.k)
  if range > 0 then
    local track = mc.viewHeight
    local height = math.max(40, track * track / mc.content)
    mc.thumb:SetHeight(height * bw.k)
    mc.thumb:ClearAllPoints()
    mc.thumb:SetPoint("TOPRIGHT", mc.frame, "TOPRIGHT", -9 * bw.k,
                      -(mc.listTop + (track - height) * mc.offset / range) * bw.k)
    mc.thumb:Show()
  else
    mc.thumb:Hide()
  end
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
function mc.SetTab(tab)
  mc.CloseFilter()
  mc.StopBuying()
  mc.tab = tab
  mc.selected = nil
  mc.quantity = 1
  mc.offset = 0
  mc.Refresh()
end

function mc.Select(index)
  mc.CloseFilter()
  -- A tap on the selected row whose panel was closed reopens it.
  if mc.selected == index and bw.detail.ShowsVendor(mc.tab, index) then
    mc.selected = nil
  else
    mc.selected = index
  end
  mc.quantity = 1
  mc.Refresh()
  local entry = mc.selected and mc.Entry(mc.selected)
  if entry then bw.detail.ShowVendor(mc.tab, entry.index, entry.color) end
end

function mc.Step(delta)
  mc.quantity = math.max(1, math.min(mc.MaxQuantity(), mc.quantity + delta))
  mc.PaintChrome()
end

function mc.StopBuying()
  mc.buying = nil
  M.UnregisterUpdate("mobilemerchant.buy")
end

function mc.Buy()
  local entry = mc.selected and mc.Entry(mc.selected)
  if not entry then return end
  if entry.price > mc.Money() then
    M.Print(M.L("MERCHANT_NO_MONEY"))
    return
  end
  if mc.tab == "buyback" then
    M.CallGlobal("BuybackItem", entry.index)
    mc.dirty = true
    return
  end
  local index, left = entry.index, mc.quantity
  local function Step()
    if left <= 0 or not M.MerchantOpen() then
      mc.StopBuying()
      mc.quantity = 1
      mc.dirty = true
      return
    end
    left = left - 1
    M.CallGlobal("BuyMerchantItem", index)
  end
  mc.buying = true
  Step()
  M.RegisterUpdate("mobilemerchant.buy", mc.buyInterval, Step)
  mc.PaintChrome()
end

function mc.Repair()
  local ok, cost = M.CallGlobal("GetRepairAllCost")
  cost = ok and tonumber(cost) or 0
  if cost <= 0 then
    M.Print(M.L("MERCHANT_NO_REPAIR"))
  elseif cost > mc.Money() then
    M.Print(M.L("MERCHANT_NO_MONEY"))
  else
    M.CallGlobal("RepairAllItems")
  end
end

-- ---------------------------------------------------------------------------
-- Filter menu
-- ---------------------------------------------------------------------------
function mc.CloseFilter()
  if mc.filterPanel then mc.filterPanel:Hide() end
  if mc.catcher then mc.catcher:Hide() end
end

function mc.ToggleFilter()
  if mc.filterPanel:IsShown() then
    mc.CloseFilter()
    return
  end
  local i
  for i = 1, table.getn(mc.filterRows) do
    local row = mc.filterRows[i]
    bw.Color(row.label, mc.filter == row.filter and bw.gold or bw.light)
  end
  mc.catcher:Show()
  mc.filterPanel:Show()
end

function mc.SetFilter(filter)
  mc.filter = filter
  mc.CloseFilter()
  mc.SetDropdownText()
  mc.offset = 0
  mc.Refresh()
end

function mc.SetDropdownText()
  local b, k = mc.dropdown, bw.k
  bw.FitText(b.label, M.L(mc.filterLabel[mc.filter]), b:GetWidth() - 70 * k)
  b.label:ClearAllPoints()
  b.label:SetPoint("LEFT", b, "LEFT", 18 * k, 0)
end

function mc.BuildFilter()
  local k = bw.k
  local rowHeight, width = 58, mc.dropdownWidth + 40
  local catcher = CreateFrame("Button", nil, mc.frame)
  mc.catcher = catcher
  catcher:SetAllPoints(mc.frame)
  catcher:SetFrameLevel(mc.frame:GetFrameLevel() + 30)
  catcher:EnableMouse(true)
  catcher:SetScript("OnClick", function() mc.CloseFilter() end)
  catcher:Hide()
  local panel = CreateFrame("Frame", nil, mc.frame)
  mc.filterPanel = panel
  panel:Hide()
  panel:EnableMouse(true)
  panel:SetFrameLevel(mc.frame:GetFrameLevel() + 40)
  panel:SetWidth(width * k)
  panel:SetHeight((rowHeight * table.getn(mc.filters) + 24) * k)
  panel:SetPoint("TOPRIGHT", mc.dropdown, "BOTTOMRIGHT", 0, -6 * k)
  bw.NineSlice(panel, "BACKGROUND", "MenuFrame", 18)
  mc.filterRows = {}
  local i
  for i = 1, table.getn(mc.filters) do
    local filter = mc.filters[i]
    local row = CreateFrame("Button", nil, panel)
    row:SetWidth((width - 24) * k)
    row:SetHeight(rowHeight * k)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12 * k, -(12 + (i - 1) * rowHeight) * k)
    row:SetFrameLevel(panel:GetFrameLevel() + 2)
    row.filter = filter
    row.label = bw.Text(row, mc.font.menu, bw.light)
    row.label:SetPoint("LEFT", row, "LEFT", 16 * k, 0)
    bw.FitText(row.label, M.L(mc.filterLabel[filter]), (width - 60) * k)
    if i > 1 then
      local line = bw.Texture(row, "ARTWORK", bw.art .. "MenuLine")
      line:SetHeight(8 * k)
      line:SetPoint("LEFT", row, "TOPLEFT", 6 * k, 0)
      line:SetPoint("RIGHT", row, "TOPRIGHT", -6 * k, 0)
    end
    row:SetScript("OnClick", function() mc.SetFilter(filter) end)
    mc.filterRows[i] = row
  end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
-- `path`: the button's gold icon; `gold`: the button is drawn gold.
function mc.Ink(b, path, gold)
  local bronze = mc.bronze[path]
  if bronze then
    b.icon:SetTexture(gold and bronze or path)
  elseif gold then
    b.icon:SetVertexColor(mc.ink[1], mc.ink[2], mc.ink[3])
  else
    b.icon:SetVertexColor(1, 1, 1)
  end
end

-- Only a private Font is verified to draw without a shadow
-- (chat.native_private_font_removes_shadow), one per size.
function mc.GoldFont(size)
  local font = mc.goldFonts[size]
  if font ~= nil then return font end
  mc.goldFonts[size] = false
  if type(CreateFont) ~= "function" then return false end
  local ok, made = pcall(CreateFont, "UnrealUIMobileGoldFont" .. size)
  if not ok or not made or not pcall(made.SetFont, made, bw.FontRecord().path, size) then
    return false
  end
  pcall(made.SetShadowOffset, made, 0, 0)
  -- A fresh Font draws uncoloured text black (chat.private_font_default_colour_black).
  pcall(made.SetTextColor, made, 1, 1, 1)
  mc.goldFonts[size] = made
  return made
end

-- Colours a button's label: dark and bare on gold, else `color` with the
-- shadowed face bw.Text gave it.
function mc.Label(label, gold, color)
  if gold then
    local font = mc.GoldFont(label.uuiPx)
    if font then pcall(label.SetFontObject, label, font) end
    pcall(label.SetShadowOffset, label, 0, 0)
    pcall(label.SetShadowColor, label, 0, 0, 0, 0)
    label.uuiGold = true
    color = mc.dark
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

-- A bag-window button with an icon from any path (bw.Button takes only the
-- bags folder's Icon_ glyphs); drawn gold while `selected`.
function mc.Button(width, height, label, path, onClick, size)
  local b = bw.Button(mc.frame, width, height, "", nil, onClick, size)
  if path then
    b.icon = bw.Texture(b, "ARTWORK", path, height * 0.5)
  end
  local inked = path == mc.icons.coins or path == mc.icons.junk or path == mc.icons.buyback
  function b.Paint()
    local gold = b.on and (b.selected or b.down)
    mc.Label(b.label, gold, b.on and bw.light or bw.off)
    if b.icon then b.icon:SetAlpha(b.on and 1 or 0.35) end
    if inked then mc.Ink(b, path, gold) end
    bw.SetSlices(b.face, gold and "Button_Gold" or "Button_Dark")
  end
  b.SetText(label)
  b.Paint()
  return b
end

-- Merchant / Buyback: active, drawn as the bag window's selected tab
-- (bw.BuildTab). bw.SetSlices keeps the end widths, which differ per family.
function mc.TabButton(width, height, label, path, onClick, size)
  local b = mc.Button(width, height, label, path, onClick, size)
  function b.Paint()
    local active = b.selected or b.down
    local family = active and "Tab_Selected" or "Button_Dark"
    local spec = bw.slices[family]
    local ratio = height * bw.k / spec[3]
    mc.Label(b.label, false, active and bw.gold or bw.light)
    bw.SetSlices(b.face, family)
    b.face.L:SetWidth(spec[1] * ratio)
    b.face.R:SetWidth(spec[2] * ratio)
  end
  b.Paint()
  return b
end

function mc.BuildSearch(width)
  local k = bw.k
  local bed = CreateFrame("Frame", nil, mc.frame)
  bed:SetWidth(width * k)
  bed:SetHeight(50 * k)
  bed:SetPoint("TOPLEFT", mc.frame, "TOPLEFT", bw.side * k, -140 * k)
  bw.Slices(bed, "BACKGROUND", "Row_Normal", 50)
  local icon = bw.Texture(bed, "ARTWORK", bw.art .. "Icon_Search", 26)
  icon:SetPoint("LEFT", bed, "LEFT", 14 * k, 0)
  mc.hint = bw.Text(bed, mc.font.tool, bw.off)
  mc.hint:SetPoint("LEFT", bed, "LEFT", 52 * k, 0)
  mc.hint:SetText(M.L("BAGS_SEARCH"))
  local size = bw.FontSize(mc.font.tool)
  local ok, edit = pcall(CreateFrame, "EditBox", mc.name .. "Search", bed)
  if not ok or not edit then return end
  edit:SetPoint("TOPLEFT", bed, "TOPLEFT", 52 * k, -(50 * k - size) / 2)
  edit:SetWidth((width - 70) * k)
  edit:SetHeight(50 * k - (50 * k - size) / 2)
  bw.EditFont(edit, size)
  pcall(edit.SetAutoFocus, edit, false)
  pcall(edit.ClearFocus, edit)
  mc.edit = edit
end

function mc.ClearSearch()
  mc.query = nil
  if mc.hint then mc.hint:Show() end
  if not mc.edit then return end
  pcall(mc.edit.SetText, mc.edit, "")
  pcall(mc.edit.ClearFocus, mc.edit)
end

function mc.PollSearch()
  if not mc.edit then return end
  local ok, text = pcall(mc.edit.GetText, mc.edit)
  text = ok and type(text) == "string" and string.lower(text) or ""
  if text == (mc.query or "") then return end
  mc.query = text
  if text == "" then mc.hint:Show() else mc.hint:Hide() end
  mc.offset = 0
  mc.dirty = true
end

-- The header shared with the NPC dialogue (dialog.lua): the band over its rule,
-- the ringed portrait over the window's top left corner, name and role beside it.
-- Returns the portrait texture, the title and the subtitle.
function mc.Head(frame)
  local k = bw.k
  local band = bw.Art(frame, "OVERLAY", "Header_Background")
  band:SetTexCoord(0, 1, 8 / 128, 84 / 128)
  band:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 * k, -10 * k)
  band:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10 * k, -10 * k)
  band:SetHeight(60 * k)

  -- The band's bottom border, on a child frame so nothing of the header covers it.
  local edge = CreateFrame("Frame", nil, frame)
  edge:SetAllPoints(frame)
  edge:SetFrameLevel(frame:GetFrameLevel() + 2)
  bw.Rule(edge, 64)

  -- On a child frame: the header band shares the window's OVERLAY layer.
  local e = mc.emblem
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetWidth(e.ring * k)
  holder:SetHeight(e.ring * k)
  holder:SetPoint("CENTER", frame, "TOPLEFT", e.x * k, -e.y * k)
  holder:SetFrameLevel(frame:GetFrameLevel() + 4)
  -- Round pieces only: the client paints the portrait as a circle, and a
  -- square backdrop showed past the ring (user screenshot 2026-12-04).
  local back = bw.Texture(holder, "BACKGROUND", mc.ui .. "Mobile\\hud-menu-disc", e.disc)
  back:SetPoint("CENTER", holder, "CENTER", 0, 0)
  local portrait = bw.Texture(holder, "BORDER", mc.ui .. "Mobile\\interact-buy", e.portrait)
  portrait:SetPoint("CENTER", holder, "CENTER", 0, 0)
  -- tools/make_mobile_head_ring.py
  local ring = bw.Texture(holder, "ARTWORK", mc.ui .. "Mobile\\portrait-ring-thick", e.ring)
  ring:SetPoint("CENTER", holder, "CENTER", 0, 0)

  local title = bw.Text(holder, mc.font.name, bw.gold)
  title:SetPoint("LEFT", frame, "TOPLEFT", 92 * k, -30 * k)
  local subtitle = bw.Text(holder, mc.font.sub, bw.dim)
  subtitle:SetPoint("LEFT", frame, "TOPLEFT", 93 * k, -55 * k)
  return portrait, title, subtitle
end

function mc.BuildHeader()
  local frame, k = mc.frame, bw.k
  mc.portrait, mc.title, mc.subtitle = mc.Head(frame)

  bw.CloseButton(frame, 62, function() mc.Close() end, 10)
  mc.repair = mc.Button(64, 46, "", mc.ui .. "modern-wow\\ui\\merchant\\ui-merchant-repair-icons",
                        mc.Repair)
  local c = mc.repairCell
  mc.repair.icon:SetTexCoord(c[1] / 512, c[2] / 512, c[3] / 256, c[4] / 256)
  mc.repair.icon:SetWidth(34 * k)
  mc.repair.icon:SetHeight(34 * k)
  mc.repair:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -84 * k, -18 * k)
  mc.repair:SetFrameLevel(frame:GetFrameLevel() + 6)
  mc.repair:Hide()
end

function mc.BuildFooter()
  local frame, k = mc.frame, bw.k
  local inner = mc.width - bw.side * 2
  bw.Rule(frame, mc.listBottom - 6, true)
  local y = 100
  local step = 54
  mc.minus = mc.Button(step, 50, "", nil, function() mc.Step(-1) end, mc.font.step)
  mc.minus:SetPoint("CENTER", frame, "BOTTOMLEFT", (bw.side + step / 2) * k, y * k)
  mc.minus.SetText("-")
  local box = CreateFrame("Frame", nil, frame)
  box:SetWidth(76 * k)
  box:SetHeight(50 * k)
  box:SetPoint("LEFT", mc.minus, "RIGHT", 6 * k, 0)
  local boxArt = bw.Texture(box, "BACKGROUND", bw.art .. "BoxFrame")
  boxArt:SetAllPoints(box)
  mc.amount = bw.Text(box, mc.font.tool + 2, bw.light, "CENTER")
  mc.amount:SetPoint("CENTER", box, "CENTER", 0, 0)
  mc.plus = mc.Button(step, 50, "", nil, function() mc.Step(1) end, mc.font.step)
  mc.plus:SetPoint("LEFT", box, "RIGHT", 6 * k, 0)
  mc.plus.SetText("+")

  local left = inner - step * 2 - 76 - 12 - 14 - 12
  local junkWidth = math.floor(left * 0.47)
  local buyWidth = left - junkWidth
  mc.buy = mc.Button(buyWidth, 56, M.L("MERCHANT_BUY"), mc.icons.coins, mc.Buy,
                     mc.font.tab)
  mc.buy.selected = true
  mc.buy:SetPoint("LEFT", mc.plus, "RIGHT", 14 * k, 0)
  mc.junk = mc.Button(junkWidth, 56, M.L("MERCHANT_SELL_JUNK"), mc.icons.junk,
                      function() bw.SellGreys() end, mc.font.tool)
  mc.junk:SetPoint("LEFT", mc.buy, "RIGHT", 12 * k, 0)

  bw.Rule(frame, bw.footer - 12, true)
  local label = bw.Text(frame, mc.font.foot, bw.dim)
  label:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 30 * k)
  label:SetText(M.L("MERCHANT_YOUR_MONEY"))
  mc.money = bw.Money(frame, mc.font.foot)
end

function mc.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local room = screenH * uiW / uiH / k
  mc.width = math.min(mc.maxWidth, room - bw.right * 2 - mc.gap - mc.bagWidth - 16)
  mc.height = bw.normal.height
  mc.viewHeight = mc.height - mc.listTop - mc.listBottom
  local inner = mc.width - bw.side * 2
  mc.columnWidth = (inner - mc.columnGap) / 2

  local frame = CreateFrame("Frame", mc.name, UIParent)
  mc.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(mc.width * k)
  frame:SetHeight(mc.height * k)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", -(bw.right + mc.bagWidth + mc.gap) * k, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  -- Where bw.Dock lays the Inventory.
  local area = CreateFrame("Frame", nil, frame)
  mc.bagArea = area
  area:SetWidth(mc.bagWidth * k)
  area:SetHeight(mc.height * k)
  area:SetPoint("TOPLEFT", frame, "TOPRIGHT", mc.gap * k, 0)

  mc.BuildHeader()

  local tabWidth = math.floor((inner - 30 - 10) / 2)
  mc.merchantTab = mc.TabButton(tabWidth, 48, M.L("MERCHANT_TAB"), mc.icons.coins,
                                function() mc.SetTab("merchant") end, mc.font.tab)
  mc.merchantTab:SetPoint("TOPLEFT", frame, "TOPLEFT", (bw.side + 30) * k, -78 * k)
  mc.buybackTab = mc.TabButton(tabWidth, 48, M.L("MERCHANT_BUYBACK"), mc.icons.buyback,
                               function() mc.SetTab("buyback") end, mc.font.tab)
  mc.buybackTab:SetPoint("LEFT", mc.merchantTab, "RIGHT", 10 * k, 0)

  mc.dropdownWidth = 190
  mc.BuildSearch(inner - mc.dropdownWidth - 14)
  mc.dropdown = mc.Button(mc.dropdownWidth, 50, "", nil, function() mc.ToggleFilter() end,
                          mc.font.tool)
  mc.dropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -bw.side * k, -140 * k)
  mc.dropdown:SetFrameLevel(frame:GetFrameLevel() + 31) -- over the catcher
  local arrow = bw.Texture(mc.dropdown, "ARTWORK",
                           mc.ui .. "Mobile\\worldmap\\uui-mobilemap-arrow-dropdown", 34)
  arrow:SetPoint("RIGHT", mc.dropdown, "RIGHT", -12 * k, -2 * k)
  mc.SetDropdownText()
  bw.Rule(frame, 194)

  local scroll = CreateFrame("ScrollFrame", nil, frame)
  mc.scroll = scroll
  scroll:SetWidth(inner * k)
  scroll:SetHeight(mc.viewHeight * k)
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", bw.side * k, -mc.listTop * k)
  local child = CreateFrame("Frame", nil, scroll)
  mc.child = child
  child:SetWidth(inner * k)
  child:SetHeight(mc.viewHeight * k)
  scroll:SetScrollChild(child)
  mc.list = CreateFrame("Frame", nil, child)
  mc.list:SetWidth(inner * k)
  mc.list:SetHeight(mc.viewHeight * k)
  mc.thumb = frame:CreateTexture(nil, "OVERLAY")
  mc.thumb:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  mc.thumb:SetVertexColor(0.75, 0.6, 0.3, 0.7)
  mc.thumb:SetWidth(5 * k)
  mc.note = bw.Text(frame, mc.font.tool, bw.dim, "CENTER")
  mc.note:SetPoint("CENTER", scroll, "CENTER", 0, 0)
  mc.note:SetWidth((inner - 40) * k)
  mc.note:Hide()

  mc.BuildFooter()
  mc.BuildFilter()

  local events = { "MERCHANT_UPDATE", "PLAYER_MONEY", "BAG_UPDATE", "UNIT_PORTRAIT_UPDATE" }
  local i
  for i = 1, table.getn(events) do pcall(frame.RegisterEvent, frame, events[i]) end
  frame:SetScript("OnEvent", function() mc.dirty = true end)
  local nextTick = 0
  frame:SetScript("OnUpdate", function()
    bw.Drag(mc)
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    mc.MoveAway()
    mc.PollSearch()
    if mc.dirty then mc.Refresh() end
  end)
  frame:SetScript("OnHide", function()
    mc.StopBuying()
    mc.CloseFilter()
    bw.StopScroll(mc)
    if mc.edit then pcall(mc.edit.ClearFocus, mc.edit) end
    if not mc.quiet and M.MerchantOpen() then M.CallGlobal("CloseMerchant") end
    mc.Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, mc.name) end
  mc.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function mc.Open()
  if not mc.built then mc.Build() end
  mc.Conceal(true)
  mc.tab, mc.selected, mc.quantity, mc.offset = "merchant", nil, 1, 0
  mc.ClearSearch()
  mc.subname = mc.Subname()
  if type(SetPortraitTexture) ~= "function" or
     not pcall(SetPortraitTexture, mc.portrait, "npc") then
    mc.portrait:SetTexture(mc.ui .. "Mobile\\interact-buy")
  end
  mc.frame:Show()
  mc.Refresh()
  bw.Dock(mc.frame, mc.bagArea, true, mc.Close) -- closing the bag closes both
  -- The client opens its own bags with the merchant; the docked Inventory
  -- stands in for them.
  M.RegisterUpdate("mobilemerchant.bags", 0.05, function()
    M.UnregisterUpdate("mobilemerchant.bags")
    M.CallGlobal("CloseAllBags")
  end)
end

function mc.Close()
  if mc.frame then mc.frame:Hide() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_CLOSED")
events:SetScript("OnEvent", function(_, name)
  if (name or event) == "MERCHANT_CLOSED" then
    mc.quiet = true
    mc.Close()
    mc.quiet = nil
    mc.Conceal(false)
    return
  end
  if mc.failed then return end
  local ok, err = pcall(mc.Open)
  if not ok then
    mc.failed = true
    mc.quiet = true -- the client's window takes over: the vendor stays open
    if mc.frame then pcall(mc.frame.Hide, mc.frame) end
    mc.quiet = nil
    mc.Conceal(false)
    M.Print("merchant: " .. tostring(err))
  end
end)
