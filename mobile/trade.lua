-- unrealUI :: mobile/trade.lua
--
-- Mobile client: the trade window (user request 2026-12-05): the merchant
-- window's header, one column per trader (money, six slots and the one that is
-- not traded), Trade and Cancel. The Inventory (bags.lua) is docked on its
-- right by bw.Dock; its item panel (bagsdetail.lua) reads "Offer". A tap on my
-- empty slot that is not traded lists the worn and carried gear, to put one
-- there for the other trader to enchant. When theirs holds an item my
-- Enchanting can take, "Enchant" under it opens the Enchanting window on it
-- (user screenshot 2026-12-21: nothing here started an enchant).
--
-- A strip under the columns shows the latest chat message, as the window covers
-- the chat (user screenshot 2026-12-05). A tap opens the chat input, and with it
-- chat.lua's full screen chat, replying to the other trader.
--
-- The client's TradeFrame stays shown, invisible and far off screen
-- (dialog.lua's method): hiding it ends the trade. Closing here calls
-- CloseTrade; TRADE_CLOSED closes this window.
--
-- Trade calls are DOCUMENTED_NOT_RUNTIME_VERIFIED (documentation.json,
-- Trading). The TRADE_* event names and their arguments are Vanilla's,
-- undocumented here, so the offers are also polled. Taking an item back by
-- ClickTradeButton with an empty cursor is Vanilla's behaviour too. The money
-- fields are scriptless EditBoxes read by polling, as the mailbox's
-- (widgets.editbox_focus_crash).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc, dlg, ml = M.bags, M.merchant, M.dialog, M.mailWindow
if not bw or not mc or not dlg or not ml then return end

local tr = { name = "UnrealUIMobileTrade", mine = {}, theirs = {}, edits = {},
             accepted = {} }
M.tradeWindow = tr

tr.maxWidth, tr.gap, tr.bagWidth = 590, 20, 840
tr.columnGap = 10
tr.slots, tr.keptSlot = 7, 7
-- Reference units from the window's top: the traders' names, the money line,
-- the six slots, the rule, the heading and the slot that is not traded.
tr.nameY, tr.moneyTop, tr.moneyHeight = 100, 118, 46
tr.slotTop, tr.rowHeight, tr.rowPitch, tr.icon = 172, 56, 60, 48
tr.ruleY, tr.keptY, tr.keptTop = 534, 558, 574
tr.buttonY, tr.buttonHeight = 46, 56
tr.font = { column = 21, item = 17, linePitch = 21, count = 17, money = 19, button = 21 }
tr.coins = { { "gold", 84, 6 }, { "silver", 48, 2 }, { "copper", 48, 2 } }
tr.moneyDelay = 0.8
tr.green = { 0.25, 0.95, 0.30 }
-- The chat strip: from the slot that is not traded to the rule over the buttons.
tr.chat = { top = 638, bottom = 92, side = 12, lines = 3 }
tr.whisper = { 1, 0.5, 1 }
-- Whispers from anyone are shown; the rest only from the other trader.
tr.chatEvents = { CHAT_MSG_WHISPER = true, CHAT_MSG_SAY = false,
                  CHAT_MSG_YELL = false, CHAT_MSG_PARTY = false }
-- The gear list, from the window's top; its page from the list's own top.
tr.pick = { top = 80, bottom = 12, side = 20, listTop = 60, footer = 82, size = 19 }
-- Worn slots, the enchantable ones first; shirt and tabard left out.
tr.worn = { 16, 17, 5, 15, 9, 10, 8, 7, 1, 3, 18, 6, 2, 11, 12, 13, 14 }

local function Flag(value)
  return value and value ~= 0 and value ~= "0" and true or false
end

-- ---------------------------------------------------------------------------
-- Client reads
-- ---------------------------------------------------------------------------
function tr.Number(name)
  local ok, value = M.CallGlobal(name)
  return ok and tonumber(value) or 0
end

-- The item in slot `index` of one side, or nil.
function tr.Item(theirs, index)
  local ok, name, texture, count, quality, fifth, sixth =
    M.CallGlobal(theirs and "GetTradeTargetItemInfo" or "GetTradePlayerItemInfo", index)
  if not ok or type(name) ~= "string" or name == "" then return nil end
  local enchant, usable = fifth, true
  if theirs then enchant, usable = sixth, Flag(fifth) end
  if type(enchant) ~= "string" or enchant == "" then enchant = nil end
  return { name = name, texture = texture, count = tonumber(count) or 1,
           quality = tonumber(quality), enchant = enchant, usable = usable }
end

function tr.FreeSlot()
  local i
  for i = 1, tr.slots - 1 do
    if not tr.Item(false, i) then return i end
  end
  return nil
end

function tr.IsOpen()
  return tr.frame and tr.frame:IsShown() and true or false
end

-- ---------------------------------------------------------------------------
-- Offering
-- ---------------------------------------------------------------------------
-- The cursor's item into my slot `index`. What stays on the cursor (a refused
-- item, or the one swapped out) goes back to its bag.
function tr.PlaceCursor(index)
  M.CallGlobal("ClickTradeButton", index)
  if M.CursorHasItem() then
    if not tr.Item(false, index) then M.Print(M.L("TRADE_REFUSED")) end
    M.CallGlobal("ClearCursor")
  end
end

-- From the Inventory's item panel.
function tr.Offer(entry)
  local free = tr.FreeSlot()
  if not free then
    M.Print(M.L("TRADE_FULL"))
    return
  end
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.moving = nil
  M.PickupContainerSlot(entry.bag, entry.slot)
  if M.CursorHasItem() then tr.PlaceCursor(free) end
  bw.Refresh()
  tr.Refresh()
end

-- ---------------------------------------------------------------------------
-- Gear for the slot that is not traded
-- ---------------------------------------------------------------------------
function tr.Targeting()
  local ok, targeting = M.CallGlobal("SpellIsTargeting")
  return ok and Flag(targeting)
end

function tr.GearLink(gear)
  if gear.bag then return M.ContainerSlotLink(gear.bag, gear.slot) end
  local ok, link = M.CallGlobal("GetInventoryItemLink", "player", gear.slot)
  return ok and type(link) == "string" and link ~= "" and link or nil
end

function tr.WornGear()
  local list = {}
  local i
  for i = 1, table.getn(tr.worn) do
    local gear = { slot = tr.worn[i] }
    gear.link = tr.GearLink(gear)
    if gear.link then
      local ok, texture = M.CallGlobal("GetInventoryItemTexture", "player", gear.slot)
      gear.texture = ok and texture or nil
      table.insert(list, gear)
    end
  end
  return list
end

function tr.BagGear()
  local list = {}
  local i, slot
  for i = 1, table.getn(bw.bagIds) do
    local bag = bw.bagIds[i]
    for slot = 1, M.ContainerSlotCount(bag) do
      local link = M.ContainerSlotLink(bag, slot)
      if link and bw.detail.Equippable(link) and not bw.IsBagItem(link) then
        local texture = M.ContainerSlotInfo(bag, slot)
        table.insert(list, { bag = bag, slot = slot, link = link, texture = texture })
      end
    end
  end
  return list
end

function tr.ChooseGear(gear)
  tr.ClosePicker()
  -- A pick up while a spell waits for its target would cast it on the item.
  if tr.Targeting() then return end
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.moving = nil
  -- The slot may have changed while the list was open.
  if tr.GearLink(gear) ~= gear.link then return end
  if gear.bag then
    M.PickupContainerSlot(gear.bag, gear.slot)
  else
    M.CallGlobal("PickupInventoryItem", gear.slot)
  end
  if M.CursorHasItem() then tr.PlaceCursor(tr.keptSlot) end
  bw.Refresh()
  tr.Refresh()
end

function tr.ClosePicker()
  if not tr.picker then return end
  bw.StopScroll(tr.page)
  tr.picker:Hide()
end

function tr.BuildPicker()
  local k, p = bw.k, tr.pick
  local width = tr.width - p.side * 2 + 16
  local height = tr.height - p.top - p.bottom
  local panel = CreateFrame("Frame", nil, tr.frame)
  tr.picker = panel
  panel.uuiPadModal = tr.ClosePicker
  panel:Hide()
  panel:SetFrameLevel(tr.frame:GetFrameLevel() + 20)
  panel:SetWidth(width * k)
  panel:SetHeight(height * k)
  panel:SetPoint("TOPLEFT", tr.frame, "TOPLEFT", (p.side - 8) * k, -p.top * k)
  panel:EnableMouse(true)
  bw.Frame(panel, bw.smallUnit)
  local title = bw.Text(panel, tr.font.column, bw.gold, "CENTER")
  title:SetPoint("CENTER", panel, "TOP", 0, -32 * k)
  bw.FitText(title, M.L("TRADE_PICK_TITLE"), (width - 40) * k)
  tr.page = ml.NewPage(panel, p.side, p.listTop, width - p.side * 2,
                       height - p.listTop - p.footer, p.listTop)
  tr.page.scroll:Show()
  local back = bw.Button(panel, 240, tr.buttonHeight, M.L("TRADE_BACK"), nil,
                         tr.ClosePicker, tr.font.button)
  back:SetPoint("BOTTOM", panel, "BOTTOM", 0, 16 * k)
  back:SetFrameLevel(panel:GetFrameLevel() + 6)
end

function tr.GearTiles(heading, list)
  if table.getn(list) == 0 then return end
  local page = tr.page
  page:Text(M.L(heading), tr.pick.size, bw.dim)
  local entries = {}
  local i
  for i = 1, table.getn(list) do
    local gear = list[i]
    table.insert(entries, { name = bw.ItemName(gear.link) or "", texture = gear.texture,
                            color = mc.LinkColor(gear.link),
                            run = function() tr.ChooseGear(gear) end })
  end
  page:Tiles(entries)
end

function tr.OpenPicker()
  if not tr.picker then tr.BuildPicker() end
  tr.HideTip()
  bw.detail.Close()
  local page = tr.page
  page.offset = 0
  tr.picker:Show()
  page:Begin()
  local worn, carried = tr.WornGear(), tr.BagGear()
  tr.GearTiles("TRADE_EQUIPPED", worn)
  tr.GearTiles("TRADE_IN_BAGS", carried)
  if table.getn(worn) + table.getn(carried) == 0 then
    page:Text(M.L("TRADE_NO_GEAR"), tr.pick.size, bw.dim)
  end
  ml.FinishPage(page)
end

-- A tap on one of my slots: takes a moved or held item, else takes the offered
-- one back. The empty slot that is not traded opens the gear list.
function tr.TapMine(index)
  tr.Blur()
  tr.HideTip()
  if bw.moving then
    if M.CursorHasItem() or bw.Lift(bw.moving) then tr.PlaceCursor(index) end
    bw.EndMove()
    bw.Refresh()
  elseif M.CursorHasItem() then
    tr.PlaceCursor(index)
  elseif tr.Item(false, index) then
    M.CallGlobal("ClickTradeButton", index)
    if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
    bw.Refresh()
  elseif index == tr.keptSlot then
    if not tr.Targeting() then tr.OpenPicker() end
  else
    M.Print(M.L("TRADE_HINT"))
  end
  tr.Refresh()
end

function tr.HideTip()
  if not tr.tip then return end
  tr.tip = nil
  local tip = M.G("GameTooltip")
  if tip then pcall(tip.Hide, tip) end
end

-- A tap on one of their slots: an enchant waiting for its target goes on the
-- slot that is not traded, else the item's tooltip.
function tr.TapTheirs(index, button)
  tr.Blur()
  if index == tr.keptSlot and tr.Targeting() then
    M.CallGlobal("ClickTargetTradeButton", index)
    return
  end
  local shown = tr.tip
  tr.HideTip()
  local tip = M.G("GameTooltip")
  if shown == index or not tip or not tr.Item(true, index) then return end
  if not pcall(tip.SetOwner, tip, button, "ANCHOR_RIGHT") then return end
  if not pcall(tip.SetTradeTargetItem, tip, index) then return end
  pcall(tip.Show, tip)
  tr.tip = index
end

-- ---------------------------------------------------------------------------
-- Enchanting their item
-- ---------------------------------------------------------------------------
-- The link of their item that is not traded and the word its enchants are
-- named after, when my Enchanting can take it; else nil.
function tr.EnchantLink()
  if not tr.Item(true, tr.keptSlot) then return nil end
  local CI = M.characterItems
  if not (CI and CI.EnchantEntry and CI.EnchantEntry()) then return nil end
  local ok, link = M.CallGlobal("GetTradeTargetItemLink", tr.keptSlot)
  if not ok or type(link) ~= "string" then return nil end
  local part = CI.PartFor(link)
  if not part then return nil end
  return link, part
end

-- The Enchanting window opens on their item (craft.lua), or a spell already
-- waiting goes straight on it.
function tr.Enchant()
  tr.Blur()
  tr.HideTip()
  if tr.Targeting() then
    M.CallGlobal("ClickTargetTradeButton", tr.keptSlot)
    return
  end
  local link, part = tr.EnchantLink()
  local CR = M.craft
  if not link or not (CR and CR.Return) or M.CursorHasItem() then return end
  CR.Return({ kind = "trade", slot = tr.keptSlot, link = link }, part)
end

-- "Enchant" takes the chat strip's half under their column while it applies.
function tr.LayEnchant(shown)
  local strip = tr.strip
  if not strip or tr.enchantShown == shown then return end
  tr.enchantShown = shown
  local width = shown and tr.column or tr.width - bw.side * 2
  strip:SetWidth(width * bw.k)
  strip.room = width - tr.chat.side * 2
  if shown then tr.enchant:Show() else tr.enchant:Hide() end
  tr.PaintChat()
end

-- ---------------------------------------------------------------------------
-- Money
-- ---------------------------------------------------------------------------
function tr.Typed(key)
  local edit = tr.edits[key]
  if not edit then return "" end
  local ok, text = pcall(edit.GetText, edit)
  return ok and type(text) == "string" and text or ""
end

function tr.Type(key, text)
  local edit = tr.edits[key]
  if edit then pcall(edit.SetText, edit, text) end
end

function tr.Blur()
  local _, edit
  for _, edit in pairs(tr.edits) do pcall(edit.ClearFocus, edit) end
end

function tr.Amount()
  return (tonumber(tr.Typed("gold")) or 0) * 10000 +
         (tonumber(tr.Typed("silver")) or 0) * 100 +
         (tonumber(tr.Typed("copper")) or 0)
end

-- Offers the typed amount; false when the player does not have it.
function tr.SendMoney(amount)
  if amount > mc.Money() then return false end
  tr.sent = amount
  M.CallGlobal("SetTradeMoney", amount)
  return true
end

-- Typing has no event: digits only, offered once it has stopped changing.
function tr.PollMoney(now)
  local i
  for i = 1, 3 do
    local key = tr.coins[i][1]
    local text = tr.Typed(key)
    local digits = string.gsub(text, "%D", "")
    if digits ~= text then tr.Type(key, digits) end
  end
  local amount = tr.Amount()
  if amount ~= tr.typed then
    tr.typed, tr.typedAt = amount, now
    local color = amount > mc.Money() and mc.red or { 1, 1, 1 }
    for i = 1, 3 do
      local edit = tr.edits[tr.coins[i][1]]
      if edit then pcall(edit.SetTextColor, edit, color[1], color[2], color[3]) end
    end
  elseif amount ~= tr.sent and now - tr.typedAt >= tr.moneyDelay then
    tr.SendMoney(amount)
  end
end

-- ---------------------------------------------------------------------------
-- Accepting
-- ---------------------------------------------------------------------------
function tr.Accept()
  tr.Blur()
  tr.HideTip()
  -- Never accept while the offered sum differs from the one on screen.
  local amount = tr.Amount()
  if amount ~= tr.Number("GetPlayerTradeMoney") then
    M.Print(M.L(tr.SendMoney(amount) and "TRADE_MONEY_SET" or "MERCHANT_NO_MONEY"))
    return
  end
  M.CallGlobal("AcceptTrade")
end

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------
-- A message without its colour and link codes, which a cut line would break.
function tr.Plain(text)
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|H.-|h", "")
  text = string.gsub(text, "|[hr]", "")
  return text
end

function tr.PaintChat()
  local strip = tr.strip
  if not strip then return end
  local said = tr.said
  local text = said and (said.sender .. ": " .. said.text) or M.L("TRADE_CHAT")
  local lines = tr.native:Wrap(text, strip.room, tr.font.item)
  while table.getn(lines) > strip.most do table.remove(lines) end
  local pitch = tr.font.linePitch
  local color = bw.dim
  if said then color = said.whisper and tr.whisper or bw.light end
  dlg.Lines(strip, strip.lines, lines, tr.font.item, tr.chat.side,
            (strip.tall - table.getn(lines) * pitch) / 2, pitch, color)
end

function tr.Heard(name, text, sender)
  local whisper = tr.chatEvents[name]
  if type(text) ~= "string" or type(sender) ~= "string" or sender == "" then return end
  if not tr.IsOpen() or (not whisper and sender ~= tr.partner) then return end
  tr.said = { sender = sender, text = tr.Plain(text), whisper = whisper }
  tr.PaintChat()
end

-- The input opens over this window (chat.lua), whispering the other trader.
function tr.OpenChat()
  tr.Blur()
  tr.HideTip()
  if tr.partner and tr.partner ~= "" and
     M.CallGlobal("ChatFrame_SendTell", tr.partner) then return end
  M.CallGlobal("ChatFrame_OpenChat", "")
end

function tr.BuildChat(width)
  local k = bw.k
  local tall = tr.height - tr.chat.bottom - tr.chat.top
  local strip = CreateFrame("Button", nil, tr.frame)
  tr.strip = strip
  strip:SetFrameLevel(tr.frame:GetFrameLevel() + 3)
  strip:SetWidth(width * k)
  strip:SetHeight(tall * k)
  strip:SetPoint("TOPLEFT", tr.frame, "TOPLEFT", bw.side * k, -tr.chat.top * k)
  strip:EnableMouse(true)
  strip.tall, strip.room = tall, width - tr.chat.side * 2
  strip.lines = {}
  strip.most = math.max(1, math.min(tr.chat.lines,
                                    math.floor(tall / tr.font.linePitch)))
  local face = bw.Slices(strip, "BACKGROUND", "Row_Normal", tall)
  local function Up() bw.SetSlices(face, "Row_Normal") end
  strip:SetScript("OnMouseDown", function() bw.SetSlices(face, "Row_Selected") end)
  strip:SetScript("OnMouseUp", Up)
  strip:SetScript("OnLeave", Up)
  strip:SetScript("OnHide", Up)
  strip:SetScript("OnClick", function()
    Up()
    tr.OpenChat()
  end)
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function tr.NewSlot(theirs, index, x, top)
  local k = bw.k
  local row = CreateFrame("Button", nil, tr.frame)
  row:SetFrameLevel(tr.frame:GetFrameLevel() + 3)
  row:SetWidth(tr.column * k)
  row:SetHeight(tr.rowHeight * k)
  row:SetPoint("TOPLEFT", tr.frame, "TOPLEFT", x * k, -top * k)
  row:EnableMouse(true)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", tr.rowHeight)
  local slot = bw.Texture(row, "BORDER", bw.art .. "ItemSlot", tr.icon)
  slot:SetPoint("LEFT", row, "LEFT", 4 * k, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 3 * k, -3 * k)
  row.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -3 * k, 3 * k)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.count = bw.Text(row, tr.font.count, { 1, 1, 1 }, "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -5 * k, 5 * k)
  row.lines = {}
  local function Up() bw.SetSlices(row.face, "Row_Normal") end
  row:SetScript("OnMouseDown", function() bw.SetSlices(row.face, "Row_Selected") end)
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    if theirs then tr.TapTheirs(index, row) else tr.TapMine(index) end
  end)
  return row
end

-- `empty`: what an empty slot says.
function tr.PaintSlot(row, item, empty)
  if item then
    row.icon:SetTexture(item.texture)
    row.icon:SetVertexColor(1, item.usable and 1 or 0.3, item.usable and 1 or 0.3)
    row.icon:Show()
  else
    row.icon:Hide()
  end
  row.count:SetText(item and item.count > 1 and tostring(item.count) or "")
  local lines = {}
  local x = tr.icon + 12
  local room = tr.column - x - 8
  if item then
    lines = tr.native:Wrap(item.name, room, tr.font.item)
    local most = item.enchant and 1 or 2
    while table.getn(lines) > most do table.remove(lines) end
    if item.enchant then
      table.insert(lines, tr.native:Wrap(item.enchant, room, tr.font.item)[1])
    end
  elseif empty then
    lines = tr.native:Wrap(empty, room, tr.font.item)
    while table.getn(lines) > 2 do table.remove(lines) end
  end
  local pitch = tr.font.linePitch
  local color = bw.dim
  if item then color = item.quality and bw.quality[item.quality] or bw.light end
  dlg.Lines(row, row.lines, lines, tr.font.item, x,
            (tr.rowHeight - table.getn(lines) * pitch) / 2, pitch, color)
  if item and item.enchant then bw.Color(row.lines[table.getn(lines)], tr.green) end
end

-- One trader's side: the name, and the green wash and check of an accept.
function tr.BuildColumn(x)
  local k = bw.k
  local column = {}
  local wash = CreateFrame("Frame", nil, tr.frame)
  column.wash = wash
  wash:SetFrameLevel(tr.frame:GetFrameLevel() + 1)
  wash:SetWidth((tr.column + 8) * k)
  wash:SetHeight((tr.ruleY - tr.nameY + 16) * k)
  wash:SetPoint("TOPLEFT", tr.frame, "TOPLEFT", (x - 4) * k, -(tr.nameY - 16) * k)
  local tint = bw.Texture(wash, "ARTWORK", "Interface\\BUTTONS\\WHITE8X8")
  tint:SetVertexColor(tr.green[1], tr.green[2], tr.green[3])
  tint:SetAlpha(0.16)
  tint:SetAllPoints(wash)
  local check = bw.Texture(wash, "OVERLAY", M.uiArt.Path("Status_Green_Check"), 24)
  check:SetPoint("RIGHT", tr.frame, "TOPLEFT", (x + tr.column - 4) * k, -tr.nameY * k)
  wash:Hide()
  local holder = CreateFrame("Frame", nil, tr.frame)
  holder:SetAllPoints(tr.frame)
  holder:SetFrameLevel(tr.frame:GetFrameLevel() + 2)
  column.label = bw.Text(holder, tr.font.column, bw.gold)
  column.label:SetPoint("LEFT", tr.frame, "TOPLEFT", (x + 2) * k, -tr.nameY * k)
  local kept = bw.Text(holder, tr.font.item, bw.dim)
  kept:SetPoint("LEFT", tr.frame, "TOPLEFT", (x + 2) * k, -tr.keptY * k)
  bw.FitText(kept, M.L("TRADE_WILL_NOT"), (tr.column - 4) * k)
  return column
end

function tr.BuildMoney()
  local k = bw.k
  local size = bw.FontSize(tr.font.money)
  local x = bw.side
  local i
  for i = 1, 3 do
    local key, width, letters = tr.coins[i][1], tr.coins[i][2], tr.coins[i][3]
    local box = CreateFrame("Frame", nil, tr.frame)
    box:SetFrameLevel(tr.frame:GetFrameLevel() + 3)
    box:SetWidth(width * k)
    box:SetHeight(tr.moneyHeight * k)
    box:SetPoint("TOPLEFT", tr.frame, "TOPLEFT", x * k, -tr.moneyTop * k)
    bw.NineSlice(box, "BACKGROUND", "BoxFrame", 14)
    local ok, edit = pcall(CreateFrame, "EditBox", tr.name .. key, box)
    if ok and edit then
      edit:SetFrameLevel(box:GetFrameLevel() + 2)
      -- A single line is drawn at the top of its own height.
      edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8 * k, -(tr.moneyHeight * k - size) / 2)
      edit:SetWidth((width - 12) * k)
      edit:SetHeight(tr.moneyHeight * k - (tr.moneyHeight * k - size) / 2)
      bw.EditFont(edit, size)
      pcall(edit.SetAutoFocus, edit, false)
      pcall(edit.SetMaxLetters, edit, letters)
      pcall(edit.ClearFocus, edit)
      edit.uuiPadArt = box
      tr.edits[key] = edit
    end
    local coin = bw.Texture(tr.frame, "ARTWORK", "Interface\\MoneyFrame\\UI-MoneyIcons", 18)
    coin:SetTexCoord((i - 1) * 0.25, i * 0.25, 0, 1)
    coin:SetPoint("LEFT", box, "RIGHT", 4 * k, 0)
    x = x + width + 28
  end
end

function tr.NewButton(width, x, text, onClick, gold)
  local k = bw.k
  local b = bw.Button(tr.frame, width, tr.buttonHeight, text, nil, onClick, tr.font.button)
  b:SetPoint("LEFT", tr.frame, "BOTTOMLEFT", x * k, tr.buttonY * k)
  b:SetFrameLevel(tr.frame:GetFrameLevel() + 6)
  -- Gold for the main action and while pressed, with the merchant's label.
  function b.Paint()
    local lit = b.on and (gold or b.down) and true or false
    mc.Label(b.label, lit, b.on and bw.light or bw.off)
    bw.SetSlices(b.face, lit and "Button_Gold" or "Button_Dark")
  end
  b.Paint()
  return b
end

function tr.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local room = screenH * uiW / uiH / k
  tr.width = math.min(tr.maxWidth, room - bw.right * 2 - tr.gap - tr.bagWidth - 16)
  tr.height = bw.normal.height
  local inner = tr.width - bw.side * 2
  tr.column = (inner - tr.columnGap) / 2
  local second = bw.side + tr.column + tr.columnGap

  local frame = CreateFrame("Frame", tr.name, UIParent)
  tr.frame = frame
  tr.native.frame = frame -- P:Wrap measures on it
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(tr.width * k)
  frame:SetHeight(tr.height * k)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", -(bw.right + tr.bagWidth + tr.gap) * k, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  -- Where bw.Dock lays the Inventory.
  local area = CreateFrame("Frame", nil, frame)
  tr.bagArea = area
  area:SetWidth(tr.bagWidth * k)
  area:SetHeight(tr.height * k)
  area:SetPoint("TOPLEFT", frame, "TOPRIGHT", tr.gap * k, 0)

  tr.portrait, tr.title, tr.subtitle = mc.Head(frame)
  tr.subtitle:SetText(M.L("TRADE_TITLE"))
  bw.CloseButton(frame, 62, function() tr.Close() end, 10)

  tr.myColumn = tr.BuildColumn(bw.side)
  tr.theirColumn = tr.BuildColumn(second)
  tr.BuildMoney()
  tr.theirMoney = bw.Money(frame, tr.font.money)
  tr.theirX = second

  local i
  for i = 1, tr.slots do
    local top = i == tr.keptSlot and tr.keptTop or tr.slotTop + (i - 1) * tr.rowPitch
    tr.mine[i] = tr.NewSlot(false, i, bw.side, top)
    tr.theirs[i] = tr.NewSlot(true, i, second, top)
  end
  tr.BuildChat(inner)
  tr.enchant = tr.NewButton(tr.column, second, M.L("MOBILE_CHARACTER_ENCHANT"),
                            tr.Enchant, true)
  tr.enchant:ClearAllPoints()
  tr.enchant:SetPoint("LEFT", frame, "TOPLEFT", second * k,
                      -(tr.chat.top + tr.strip.tall / 2) * k)
  tr.enchant:Hide()
  bw.Rule(frame, tr.ruleY)
  bw.Rule(frame, tr.buttonY + tr.buttonHeight / 2 + 6, true)

  local width = (inner - 12) / 2
  tr.accept = tr.NewButton(width, bw.side, M.L("TRADE_ACCEPT"), tr.Accept, true)
  tr.cancel = tr.NewButton(width, bw.side + width + 12, M.L("COMMON_CANCEL"),
                           function() tr.Close() end)

  local nextTick = 0
  frame:SetScript("OnUpdate", function()
    tr.native:Park()
    if tr.picker and tr.picker:IsShown() then bw.Drag(tr.page) end
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    tr.native:Conceal(true)
    tr.PollMoney(now)
    if tr.dirty or tr.State() ~= tr.state then tr.Refresh() end
  end)
  frame:SetScript("OnHide", function()
    tr.Blur()
    tr.HideTip()
    tr.ClosePicker()
    if not tr.quiet then M.CallGlobal("CloseTrade") end
    tr.native:Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, tr.name) end
  tr.built = true
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------
-- What the window shows: a change with no event still redraws it.
function tr.State()
  -- The item's data may arrive after its name (tr.EnchantLink).
  local parts = { tostring(tr.Number("GetTargetTradeMoney")),
                  tostring(tr.EnchantLink()) }
  local side, i
  for side = 1, 2 do
    for i = 1, tr.slots do
      local item = tr.Item(side == 2, i)
      table.insert(parts, item and item.name .. item.count .. tostring(item.texture) ..
                          (item.enchant or "") or "")
    end
  end
  return table.concat(parts, "|")
end

function tr.Refresh()
  if not tr.IsOpen() then return end
  tr.dirty = false
  local k = bw.k
  local i
  for i = 1, tr.slots do
    tr.PaintSlot(tr.mine[i], tr.Item(false, i),
                 i == tr.keptSlot and M.L("TRADE_ADD_GEAR") or nil)
    tr.PaintSlot(tr.theirs[i], tr.Item(true, i))
  end
  if tr.tip and not tr.Item(true, tr.tip) then tr.HideTip() end
  tr.LayEnchant(tr.EnchantLink() and true or false)
  tr.theirMoney.Set(tr.Number("GetTargetTradeMoney"), "LEFT", tr.frame, "TOPLEFT",
                    (tr.theirX + 4) * k, -(tr.moneyTop + tr.moneyHeight / 2) * k, true)
  local mine, theirs = tr.accepted.mine, tr.accepted.theirs
  if mine then tr.myColumn.wash:Show() else tr.myColumn.wash:Hide() end
  if theirs then tr.theirColumn.wash:Show() else tr.theirColumn.wash:Hide() end
  tr.accept.SetText(M.L(mine and "TRADE_WAITING" or "TRADE_ACCEPT"))
  tr.accept.SetOn(not mine)
  tr.accept.Paint()
  tr.state = tr.State()
end

function tr.Names()
  local k = bw.k
  local ok, partner = M.CallGlobal("UnitName", "npc")
  partner = ok and type(partner) == "string" and partner or ""
  tr.partner = partner
  local okSelf, player = M.CallGlobal("UnitName", "player")
  bw.FitText(tr.title, partner, (tr.width - 92 - 90) * k)
  local room = (tr.column - 34) * k
  bw.FitText(tr.myColumn.label, okSelf and player or "", room)
  bw.FitText(tr.theirColumn.label, partner, room)
  if type(SetPortraitTexture) ~= "function" or
     not pcall(SetPortraitTexture, tr.portrait, "npc") then
    tr.portrait:SetTexture(mc.ui .. "Mobile\\interact-buy")
  end
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
tr.native = dlg.New({ root = "TradeFrame" })

function tr.Open()
  if not tr.built then tr.Build() end
  tr.native:Conceal(true)
  tr.accepted = {}
  tr.tip, tr.typed, tr.typedAt, tr.sent = nil, 0, 0, 0
  local i
  for i = 1, 3 do tr.Type(tr.coins[i][1], "") end
  tr.Blur()
  tr.ClosePicker()
  tr.said = nil
  tr.frame:Show()
  tr.Names()
  tr.PaintChat()
  tr.Refresh()
  bw.Dock(tr.frame, tr.bagArea, true, tr.Close) -- closing the bag closes both
  -- The client may open its own bags; the docked Inventory stands in for them.
  M.RegisterUpdate("mobiletrade.bags", 0.05, function()
    M.UnregisterUpdate("mobiletrade.bags")
    M.CallGlobal("CloseAllBags")
  end)
end

function tr.Close()
  if tr.frame then tr.frame:Hide() end
end

-- The client ended the trade, or this window cannot be drawn: the client's
-- window is left as it is.
function tr.Finish()
  tr.quiet = true
  if tr.frame then pcall(tr.frame.Hide, tr.frame) end
  tr.quiet = nil
  tr.native:Conceal(false)
end

function tr.OnEvent(name, first, second)
  if tr.chatEvents[name] ~= nil then
    tr.Heard(name, first, second)
    return
  end
  if name == "TRADE_SHOW" then
    if tr.failed then return end
    local ok, err = pcall(tr.Open)
    if not ok then
      tr.failed = true
      tr.Finish()
      M.Print("trade: " .. tostring(err))
    end
    return
  end
  if name == "TRADE_CLOSED" or name == "TRADE_REQUEST_CANCEL" then
    tr.Finish()
    return
  end
  if name == "TRADE_ACCEPT_UPDATE" then
    tr.accepted = { mine = Flag(first), theirs = Flag(second) }
  elseif name == "TRADE_PLAYER_ITEM_CHANGED" or name == "TRADE_TARGET_ITEM_CHANGED"
         or name == "TRADE_MONEY_CHANGED" then
    -- A changed offer withdraws both accepts.
    tr.accepted = {}
  end
  tr.dirty = true
end

local events = CreateFrame("Frame")
local names = { "TRADE_SHOW", "TRADE_CLOSED", "TRADE_REQUEST_CANCEL", "TRADE_UPDATE",
                "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
                "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE" }
local i
for i = 1, table.getn(names) do pcall(events.RegisterEvent, events, names[i]) end
local chatEvent
for chatEvent in pairs(tr.chatEvents) do pcall(events.RegisterEvent, events, chatEvent) end
events:SetScript("OnEvent", function(_, name, first, second)
  tr.OnEvent(name or event, first or arg1, second or arg2)
end)
