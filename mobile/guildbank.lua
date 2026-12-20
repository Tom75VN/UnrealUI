-- unrealUI :: mobile/guildbank.lua
--
-- Mobile client: the guild bank window at a guild banker, drawn as the bank
-- window (user request 2026-12-20: "redesign the guild bank as the personal
-- bank"). Built from the bag window's parts (bags.lua): header, tabs, search,
-- slot grid, item panel (bagsdetail.lua) and the docked Inventory on its right
-- (bw.Dock).
--
--   Tabs:      Guild Bank (items), Log, Money Log, Tab Info -- the client's
--              own words for them (GUILD_BANK, GUILD_BANK_LOG, ...).
--   Tool row:  one button per guild bank tab, search, Sort and Stack (full
--              access only, guildbanksort.lua); on Money Log the amount the
--              player may take and Deposit / Withdraw money.
--   Grid:      the 98 slots of the shown tab. A tap opens the item panel,
--              whose Use reads Withdraw (AutoStoreGuildBankItem) and whose
--              Move takes it to the next guild or bag slot tapped. An
--              Inventory item's Use reads Deposit while this window is open,
--              and a dragged Inventory item drops into the guild slot.
--   Log:       newest first; an item's name in its quality colour, and a tap
--              on its rows opens it in the item panel, read only (user
--              request 2026-12-20).
--   Footer:    the tab's remaining withdrawals, the guild bank's money.
--
-- The client's guild bank (FrameXMLShared/GuildBankUI.lua with
-- FrameXMLMobile/GuildBankFrame.lua) and its API were read by
-- UnrealRuntimeProbe guildbank.v2 / v3 (MuMu, 2026-12-20): the 3.3 API names,
-- 98 slots a tab, GetGuildBankItemInfo -> texture, count, locked;
-- GetGuildBankTabInfo -> name, icon, viewable, canDeposit, withdrawals,
-- remaining; log rows as 3.3. Not tested on this client: the item moves
-- (PickupGuildBankItem, AutoStoreGuildBankItem), the money calls and
-- GUILDBANKFRAME_CLOSED; the window also closes when GuildBankFrame does.
--
-- GuildBankFrame stays shown, invisible and off screen as BankFrame does
-- (bank.lua): its OnHide is assumed to end the session as BankFrame's does.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local gb = { name = "UnrealUIMobileGuildBank", view = "items", offset = 0, content = 0,
             buttons = {}, tabs = {}, chips = {}, rows = {}, hits = {}, coinRows = {}, edits = {} }
M.guildBank = gb

gb.maxWidth, gb.gap = 930, 16
gb.slots, gb.maxTabs = 98, 6          -- MAX_GUILDBANK_SLOTS_PER_TAB, MAX_GUILDBANK_TABS
gb.chip, gb.chipGap = 54, 8
gb.tool = 170
gb.arrangeButton, gb.arrangeGap = 60, 10
gb.lineSize, gb.linePitch, gb.entryGap = 20, 28, 10
gb.coins = { { "gold", 150, 6 }, { "silver", 80, 2 }, { "copper", 80, 2 } }

function gb.IsOpen()
  return gb.frame and gb.frame:IsShown() and true or false
end

-- A client string (they come translated); the key itself if it is missing.
function gb.S(name)
  local value = M.G(name)
  return type(value) == "string" and value or name
end

function gb.Number(name, a, b)
  local ok, value = M.CallGlobal(name, a, b)
  return ok and tonumber(value) or nil
end

-- ---------------------------------------------------------------------------
-- Reading the bank
-- ---------------------------------------------------------------------------
function gb.TabCount()
  return math.max(0, math.min(gb.maxTabs, gb.Number("GetNumGuildBankTabs") or 0))
end

function gb.Current()
  return gb.Number("GetCurrentGuildBankTab") or 1
end

-- name, icon, viewable, canDeposit, withdrawals, remaining
function gb.TabInfo(tab)
  local ok, name, icon, viewable, deposit, withdrawals, remaining =
    M.CallGlobal("GetGuildBankTabInfo", tab)
  if not ok then return nil end
  return name, icon, viewable and true or false, deposit and true or false,
         tonumber(withdrawals) or 0, tonumber(remaining) or 0
end

function gb.ItemInfo(tab, slot)
  local ok, texture, count, locked = M.CallGlobal("GetGuildBankItemInfo", tab, slot)
  if not ok or type(texture) ~= "string" or texture == "" then return nil end
  return texture, tonumber(count) or 1, locked and true or false
end

function gb.ItemLink(tab, slot)
  local ok, link = M.CallGlobal("GetGuildBankItemLink", tab, slot)
  return ok and type(link) == "string" and link ~= "" and link or nil
end

function gb.Permission(tab)
  local _, _, _, deposit, withdrawals = gb.TabInfo(tab)
  if deposit and withdrawals ~= 0 then return gb.S("GUILDBANK_TAB_FULL_ACCESS") end
  if deposit then return gb.S("GUILDBANK_TAB_DEPOSIT_ONLY") end
  if withdrawals ~= 0 then return gb.S("GUILDBANK_TAB_WITHDRAW_ONLY") end
  return gb.S("GUILDBANK_TAB_LOCKED")
end

function gb.CanWithdrawItems(tab)
  local _, _, viewable, _, withdrawals, remaining = gb.TabInfo(tab or gb.Current())
  return viewable and withdrawals ~= 0 and remaining ~= 0 and true or false
end

-- The first empty slot of the shown tab.
function gb.FreeSlot()
  local tab, slot = gb.Current()
  for slot = 1, gb.slots do
    if not gb.ItemInfo(tab, slot) then return tab, slot end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- Item actions
-- ---------------------------------------------------------------------------
function gb.Changed()
  gb.dirty = true
  bw.dirty = true
end

-- Use on a guild item: into the bags.
function gb.Withdraw(entry)
  if not bw.CanHandleBags() or gb.Arranging() then return end
  if not bw.FreeSlot(bw.bagIds) then
    M.Print(M.L("BANK_BAGS_FULL"))
    return
  end
  M.CallGlobal("AutoStoreGuildBankItem", entry.tab, entry.slot)
  gb.Changed()
end

-- `source` (a bag slot) into the guild slot `target`; a swapped-out item goes
-- back where the moved one came from.
function gb.DropFromBag(source, target)
  -- Not bw.CanHandleBags: a Move has the item on the cursor already.
  if bw.emptying or bw.staging or M.BagSortActive() or M.BagStackActive() or
     gb.Arranging() then return end
  if not M.CursorHasItem() then M.PickupContainerSlot(source.bag, source.slot) end
  if not M.CursorHasItem() then return end
  M.CallGlobal("PickupGuildBankItem", target.tab, target.slot)
  if M.CursorHasItem() then M.PickupContainerSlot(source.bag, source.slot) end
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  gb.Changed()
end

-- Use on an Inventory item: into the first empty slot of the shown tab.
function gb.Deposit(entry)
  local tab, slot = gb.FreeSlot()
  if not tab then
    M.Print(gb.S("ERR_GUILDBANK_BANK_FULL"))
    return
  end
  gb.DropFromBag(entry, { tab = tab, slot = slot })
end

-- Move on a guild item: the next guild or bag slot tapped takes it.
function gb.StartMove(entry)
  if M.CursorHasItem() or gb.Arranging() then return end
  gb.moving = { kind = "guild", tab = entry.tab, slot = entry.slot }
  bw.PaintMark(gb)
  gb.PaintChrome()
end

function gb.EndMove()
  if not gb.moving then return end
  gb.moving = nil
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.PaintMark(gb)
end

function gb.Carry(source)
  M.CallGlobal("PickupGuildBankItem", source.tab, source.slot)
  return M.CursorHasItem()
end

-- A bag slot tapped while a guild item is moved (bags.lua bw.Tap).
function gb.PlaceInBag(entry)
  local source = gb.moving
  if entry.kind or not entry.slot then
    gb.EndMove()
    gb.Changed()
    return
  end
  if gb.Carry(source) then
    M.PickupContainerSlot(entry.bag, entry.slot)
    if M.CursorHasItem() then M.CallGlobal("PickupGuildBankItem", source.tab, source.slot) end
  end
  gb.EndMove()
  gb.Changed()
end

-- A guild slot tapped (bags.lua bw.Tap routes "guild" entries here).
function gb.Tap(entry)
  if gb.Arranging() then return end
  if bw.moving then
    -- An Inventory item lifted by its Move.
    local source = bw.moving
    bw.moving = nil
    gb.DropFromBag(source, entry)
    bw.EndMove()
    return
  end
  local source = gb.moving
  if source then
    if source.slot ~= entry.slot and gb.Carry(source) then
      M.CallGlobal("PickupGuildBankItem", entry.tab, entry.slot)
      if M.CursorHasItem() then M.CallGlobal("PickupGuildBankItem", source.tab, source.slot) end
    end
    gb.EndMove()
    gb.Changed()
    return
  end
  if M.CursorHasItem() then
    M.CallGlobal("PickupGuildBankItem", entry.tab, entry.slot)
    gb.Changed()
    return
  end
  if gb.ItemInfo(entry.tab, entry.slot) then
    bw.detail.Toggle(entry)
  else
    bw.detail.Close()
  end
end

-- ---------------------------------------------------------------------------
-- Logs and tab text
-- ---------------------------------------------------------------------------
-- Colour codes and link wrappers out: a wrapped row may not cut one in two.
function gb.Plain(text)
  text = string.gsub(text or "", "|H.-|h(.-)|h", "%1")
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  return text
end

-- "( 6 hours ago )" by the client's own helper (GuildBankUI.lua).
function gb.When(year, month, day, hour)
  local fn = M.G("GuildBank_RecentTimeDate")
  if type(fn) ~= "function" then return nil end
  local ok, text = pcall(fn, year, month, day, hour)
  if not ok or type(text) ~= "string" or text == "" then return nil end
  return string.format(gb.S("GUILD_BANK_LOG_TIME"), text)
end

function gb.Format(key, a, b, c, d, e)
  local ok, text = pcall(string.format, gb.S(key), a or "", b or "", c or "", d or "", e or "")
  return ok and text or ""
end

-- Newest first: { text, when } per entry.
function gb.LogEntries()
  local list = {}
  local tab = gb.Current()
  local count = gb.Number("GetNumGuildBankTransactions", tab) or 0
  local fn = M.G("GetGuildBankTransaction")
  if type(fn) ~= "function" then return list end
  local i
  for i = count, 1, -1 do
    local ok, kind, name, link, quantity, tab1, tab2, year, month, day, hour =
      pcall(fn, tab, i)
    if ok and kind then
      local item = link or ""
      local text
      if kind == "deposit" then
        text = gb.Format("GUILDBANK_DEPOSIT_FORMAT", name, item)
      elseif kind == "withdraw" then
        text = gb.Format("GUILDBANK_WITHDRAW_FORMAT", name, item)
      elseif kind == "move" then
        local from = gb.TabInfo(tab1) or ""
        local to = gb.TabInfo(tab2) or ""
        text = gb.Format("GUILDBANK_MOVE_FORMAT", name, item, tonumber(quantity) or 1, from, to)
      else
        text = tostring(name or "") .. " " .. tostring(kind) .. " " .. item
      end
      if kind ~= "move" and (tonumber(quantity) or 1) > 1 then
        text = text .. gb.Format("GUILDBANK_LOG_QUANTITY", tonumber(quantity))
      end
      local entry = { text = gb.Plain(text), when = gb.When(year, month, day, hour) }
      if type(link) == "string" and string.find(link, "item:%d") then
        entry.link, entry.count = link, tonumber(quantity) or 1
      end
      table.insert(list, entry)
    end
  end
  return list
end

-- An item's quality colour as a text code: the item data's, else the link's
-- own, else white (an item not yet seen has no data).
gb.grey = { 0.62, 0.62, 0.62 }
function gb.LinkColor(link)
  local quality = M.ItemQuality(link)
  local c = quality == 0 and gb.grey or (quality and bw.quality[quality])
  if c then
    return string.format("ff%02x%02x%02x", math.floor(c[1] * 255 + 0.5),
                         math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
  end
  local _, _, own = string.find(link or "", "|c(%x%x%x%x%x%x%x%x)")
  return own or "ffffffff"
end

-- Colours each "[item name]" of wrapped rows; a name cut by the wrap goes on
-- coloured on the next row.
function gb.ColorRows(lines, hex)
  local open = false
  local n
  for n = 1, table.getn(lines) do
    local line, at = lines[n], 1
    local out = open and ("|c" .. hex) or ""
    while true do
      local found = string.find(line, open and "]" or "[", at, true)
      if not found then break end
      if open then
        out = out .. string.sub(line, at, found) .. "|r"
      else
        out = out .. string.sub(line, at, found - 1) .. "|c" .. hex .. "["
      end
      at = found + 1
      open = not open
    end
    out = out .. string.sub(line, at)
    if open then out = out .. "|r" end
    lines[n] = out
  end
end

-- A tap on a log row: the item panel (bagsdetail.lua) for its item, read only
-- as a Saved Bank item.
function gb.ShowItem(hit)
  if bw.TapBlocked(gb) or not hit.entry then return end
  local link = hit.entry.link
  local id, texture = M.ItemLinkId(link)
  if id then
    local ok, _, _, _, _, _, _, _, _, icon = pcall(GetItemInfo, id)
    if ok and type(icon) == "string" and icon ~= "" then texture = icon end
  end
  bw.detail.Toggle({ kind = "saved", slot = hit.index,
                     item = { l = link, c = hit.entry.count, q = M.ItemQuality(link),
                              i = texture } })
end

-- The tap area over a log entry's rows.
function gb.Hit(index)
  local hit = gb.hits[index]
  if hit then return hit end
  hit = CreateFrame("Button", nil, gb.list)
  hit:SetFrameLevel(gb.list:GetFrameLevel() + 2)
  hit:EnableMouse(true)
  local shade = bw.Texture(hit, "ARTWORK", "Interface\\Buttons\\WHITE8X8")
  shade:SetAllPoints(hit)
  shade:SetVertexColor(bw.gold[1], bw.gold[2], bw.gold[3], 0.12)
  shade:Hide()
  hit:SetScript("OnMouseDown", function() shade:Show() end)
  local function Up() shade:Hide() end
  hit:SetScript("OnMouseUp", Up)
  hit:SetScript("OnLeave", Up)
  hit:SetScript("OnHide", Up)
  hit:SetScript("OnClick", function() gb.ShowItem(hit) end)
  gb.hits[index] = hit
  return hit
end

-- Coins after a Money Log row (bw.Money: icon textures, not inline codes,
-- which this client prints as text), and the words after the amount.
function gb.Coins(index)
  local coins = gb.coinRows[index]
  if coins then return coins end
  coins = bw.Money(gb.list, gb.lineSize)
  coins.tail = bw.Text(gb.list, gb.lineSize, bw.light)
  gb.coinRows[index] = coins
  return coins
end

function gb.PlaceCoins(coins, row, entry)
  local k = bw.k
  coins.Set(entry.copper, "LEFT", row, "RIGHT", 8 * k, 0, true)
  local last, n
  for n = 3, 1, -1 do
    if not last and coins.parts[n].icon:IsShown() then last = coins.parts[n].icon end
  end
  if entry.after and last then
    coins.tail:ClearAllPoints()
    coins.tail:SetPoint("LEFT", last, "RIGHT", 6 * k, 0)
    coins.tail:SetText(entry.after)
    coins.tail:Show()
  else
    coins.tail:Hide()
  end
end

function gb.HideCoins(first)
  local i
  for i = first or 1, table.getn(gb.coinRows) do
    gb.coinRows[i].Hide()
    gb.coinRows[i].tail:Hide()
  end
end

function gb.HideHits(first)
  local i
  for i = first or 1, table.getn(gb.hits) do gb.hits[i]:Hide() end
end

gb.moneyFormats = {
  deposit = "GUILDBANK_DEPOSIT_MONEY_FORMAT", withdraw = "GUILDBANK_WITHDRAW_MONEY_FORMAT",
  repair = "GUILDBANK_REPAIR_MONEY_FORMAT",
  withdrawForTab = "GUILDBANK_WITHDRAWFORTAB_MONEY_FORMAT",
  buyTab = "GUILDBANK_BUYTAB_MONEY_FORMAT",
}

function gb.MoneyEntries()
  local list = {}
  local count = gb.Number("GetNumGuildBankMoneyTransactions") or 0
  local fn = M.G("GetGuildBankMoneyTransaction")
  if type(fn) ~= "function" then return list end
  local i
  for i = count, 1, -1 do
    local ok, kind, name, amount, year, month, day, hour = pcall(fn, i)
    if ok and kind then
      -- The text either side of the amount, which is drawn as coins.
      local key = gb.moneyFormats[kind]
      local full = key and gb.Format(key, name, "\1")
                   or (tostring(name or "") .. " " .. tostring(kind) .. " \1")
      local at = string.find(full, "\1", 1, true)
      local before = at and string.sub(full, 1, at - 1) or full
      local after = at and string.sub(full, at + 1) or ""
      before = string.gsub(gb.Plain(before), "%s+$", "")
      after = string.gsub(gb.Plain(after), "^%s+", "")
      table.insert(list, { text = before, copper = tonumber(amount) or 0,
                           after = after ~= "" and after or nil,
                           when = gb.When(year, month, day, hour) })
    end
  end
  return list
end

function gb.InfoEntries()
  local ok, text = M.CallGlobal("GetGuildBankText", gb.Current())
  if not ok or type(text) ~= "string" or text == "" then return {} end
  return { { text = gb.Plain(text) } }
end

-- Asks the server for what the view shows; its event marks the window dirty.
function gb.Query()
  local tab = gb.Current()
  if gb.view == "items" then
    M.CallGlobal("QueryGuildBankTab", tab)
  elseif gb.view == "log" then
    M.CallGlobal("QueryGuildBankLog", tab)
  elseif gb.view == "money" then
    M.CallGlobal("QueryGuildBankLog", gb.maxTabs + 1)
  elseif gb.view == "info" then
    M.CallGlobal("QueryGuildBankText", tab)
  end
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
function gb.Row(index)
  local row = gb.rows[index]
  if not row then
    row = bw.Text(gb.list, gb.lineSize, bw.light)
    gb.rows[index] = row
  end
  return row
end

-- The text views: each entry's wrapped rows, then its time, dimmed. A logged
-- item's name takes its quality colour and its rows open it on a tap.
function gb.PlaceText(entries)
  local k = bw.k
  local width = (gb.width - bw.side * 2 - 40) * k
  local wrap = bw.detail.Wrap
  local used, y, hits, coined = 0, 4, 0, 0
  local i, n
  if table.getn(entries) == 0 then
    entries = { { text = gb.S("GUILD_BANK_NO_LOG"), dim = true } }
  end
  for i = 1, table.getn(entries) do
    local entry = entries[i]
    local lines = wrap(entry.text, width, gb.lineSize)
    if entry.link then
      gb.ColorRows(lines, gb.LinkColor(entry.link))
      hits = hits + 1
      local hit = gb.Hit(hits)
      hit.entry, hit.index = entry, i
      hit:ClearAllPoints()
      hit:SetPoint("TOPLEFT", gb.list, "TOPLEFT", 0, -(y - 4) * k)
      hit:SetWidth(gb.list:GetWidth())
      hit:SetHeight((table.getn(lines) * gb.linePitch + 4) * k)
      hit:Show()
    end
    -- The coins go after the last row, or on a row of their own when it is full.
    if entry.copper and bw.detail.Measure(lines[table.getn(lines)] or "", gb.lineSize)
       > width - 260 * k then
      table.insert(lines, "")
    end
    local textRows = table.getn(lines)
    if entry.when then table.insert(lines, entry.when) end
    for n = 1, table.getn(lines) do
      used = used + 1
      local row = gb.Row(used)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", gb.list, "TOPLEFT", 8 * k, -y * k)
      row:SetText(lines[n])
      local dim = entry.dim or (entry.when and n == table.getn(lines))
      bw.Color(row, dim and bw.dim or bw.light)
      row:Show()
      if entry.copper and n == textRows then
        coined = coined + 1
        gb.PlaceCoins(gb.Coins(coined), row, entry)
      end
      y = y + gb.linePitch
    end
    y = y + gb.entryGap
  end
  for i = used + 1, table.getn(gb.rows) do gb.rows[i]:Hide() end
  gb.HideHits(hits + 1)
  gb.HideCoins(coined + 1)
  return y
end

function gb.Entries()
  local items, tab = {}, gb.Current()
  local _, _, viewable = gb.TabInfo(tab)
  if not viewable then return items end
  local slot
  for slot = 1, gb.slots do
    table.insert(items, { kind = "guild", tab = tab, slot = slot })
  end
  return items
end

function gb.Layout()
  local pass = bw.Pass(gb)
  local height
  if gb.view == "items" then
    local i
    for i = 1, table.getn(gb.rows) do gb.rows[i]:Hide() end
    gb.HideHits()
    gb.HideCoins()
    height = bw.PlaceRuns({ { items = gb.Entries() } }, gb.columns, pass.place)
  else
    if gb.view == "log" then
      height = gb.PlaceText(gb.LogEntries())
    elseif gb.view == "money" then
      height = gb.PlaceText(gb.MoneyEntries())
    else
      height = gb.PlaceText(gb.InfoEntries())
    end
  end
  pass.finish()
  gb.content = height
  bw.ScrollTo(gb.offset, gb)
  bw.PaintMark(gb)
  return pass.complete
end

function gb.Used(tab)
  local used, slot = 0
  for slot = 1, gb.slots do
    if gb.ItemInfo(tab, slot) then used = used + 1 end
  end
  return used
end

-- The guild tab buttons, then search over what is left of the row.
function gb.PaintChips(count, current)
  local k = bw.k
  local i
  for i = 1, gb.maxTabs do
    local chip = gb.chips[i]
    if i <= count and gb.view ~= "money" then
      local _, icon, viewable = gb.TabInfo(i)
      icon = type(icon) == "string" and icon ~= "" and icon
             or "Interface\\Icons\\INV_Misc_QuestionMark"
      if chip.texture ~= icon then
        chip.texture = icon
        chip.icon:SetTexture(icon)
      end
      chip.icon:SetAlpha(viewable and 1 or 0.35)
      bw.SetSlices(chip.face, i == current and "Button_Gold" or "Button_Dark")
      chip:Show()
    else
      chip:Hide()
    end
  end
  local shown = gb.view == "money" and 0 or count
  local items = gb.view == "items"
  if items then
    local on = count > 0 and gb.CanArrange(current) and not gb.Arranging() and
               not (M.BagSortActive() or M.BagStackActive() or bw.emptying or bw.staging)
    gb.sort.SetOn(on)
    gb.stack.SetOn(on)
    if not gb.sort:IsShown() then
      gb.sort:Show()
      gb.stack:Show()
    end
  elseif gb.sort:IsShown() then
    gb.sort:Hide()
    gb.stack:Hide()
  end
  if gb.searchBed then
    if items then
      local width = gb.width - bw.side * 2 - shown * (gb.chip + gb.chipGap) - 8 -
                    (gb.arrangeButton + gb.arrangeGap) * 2
      if gb.searchWidth ~= width then
        gb.searchWidth = width
        gb.searchBed:SetWidth(width * k)
        if gb.edit then gb.edit:SetWidth((width - 110) * k) end
      end
      gb.searchBed:Show()
    elseif gb.searchBed:IsShown() then
      bw.ClearSearch(gb)
      gb.searchBed:Hide()
    end
  end
end

function gb.PaintChrome()
  local k = bw.k
  local count, current = gb.TabCount(), gb.Current()
  local name = count > 0 and gb.TabInfo(current) or nil
  local title = gb.S("GUILD_BANK_TITLE")
  if gb.view ~= "money" and name then
    title = name .. "  |cffccc2a8(" .. gb.Permission(current) .. ")|r"
  end
  -- Between the round icon and the count box.
  bw.FitText(gb.title, title, (gb.width - 92 - 250) * k)
  if count > 0 and gb.view == "items" then
    gb.count.SetText(gb.Used(current) .. " / " .. gb.slots)
    gb.count:Show()
  else
    gb.count:Hide()
  end
  gb.PaintChips(count, current)

  -- The note over an empty grid: no tabs, or this tab may not be seen.
  local note
  if count == 0 then note = gb.S("NO_GUILDBANK_TABS") end
  local _, _, viewable = gb.TabInfo(current)
  if count > 0 and gb.view == "items" and not viewable then
    note = gb.S("NO_VIEWABLE_GUILDBANK_TABS")
  end
  if note then
    gb.note:SetText(note)
    gb.note:Show()
  else
    gb.note:Hide()
  end

  -- Footer: what the shown tab still lets the player take, or a move's hint.
  local money = gb.view == "money"
  local foot = ""
  if gb.moving or bw.moving then
    foot = M.L("BAGS_MOVE_TAP")
  elseif not money and name then
    local _, _, _, _, withdrawals, remaining = gb.TabInfo(current)
    local left = (withdrawals < 0 or remaining < 0) and gb.S("GUILDBANK_UNLIMITED")
                 or gb.Format("GUILDBANK_STACKS", remaining)
    foot = gb.Plain(gb.Format("GUILDBANK_REMAINING_MONEY", name, left))
  end
  bw.FitText(gb.free, foot, (gb.width - 380) * k)
  bw.Color(gb.free, (gb.moving or bw.moving) and bw.gold or bw.dim)
  gb.money.Set(gb.Number("GetGuildBankMoney") or 0, "RIGHT", gb.frame, "BOTTOMRIGHT",
               -30 * k, 30 * k)

  -- Money Log's tool row.
  if money then
    local limit = gb.Number("GetGuildBankWithdrawMoney") or 0
    gb.available:Show()
    if limit < 0 then
      gb.available:SetText(gb.S("GUILDBANK_AVAILABLE_MONEY") .. " " .. gb.S("GUILDBANK_UNLIMITED"))
      gb.availableMoney.Hide()
    else
      gb.available:SetText(gb.S("GUILDBANK_AVAILABLE_MONEY"))
      gb.availableMoney.Set(math.min(limit, gb.Number("GetGuildBankMoney") or 0), "LEFT",
                            gb.available, "RIGHT", 12 * k, 0, true)
    end
    gb.depositMoney:Show()
    gb.withdrawMoney:Show()
    local ok, can = M.CallGlobal("CanWithdrawGuildBankMoney")
    gb.withdrawMoney.SetOn(ok and can and true or false)
  else
    gb.available:Hide()
    gb.availableMoney.Hide()
    gb.depositMoney:Hide()
    gb.withdrawMoney:Hide()
  end
  local i
  for i = 1, table.getn(gb.tabs) do gb.tabs[i].Paint() end
end

function gb.Refresh()
  if not gb.IsOpen() then return end
  gb.dirty = not gb.Layout()
  gb.PaintChrome()
end

function gb.SetView(view)
  bw.CloseMenu()
  bw.detail.Close()
  gb.EndMove()
  gb.HideMoney()
  gb.view = view
  gb.offset = 0
  gb.Query()
  gb.Refresh()
end

function gb.SetTab(tab)
  local _, _, viewable = gb.TabInfo(tab)
  if not viewable then
    M.Print(gb.S("GUILDBANK_TAB_LOCKED"))
    return
  end
  bw.detail.Close()
  gb.EndMove()
  M.CallGlobal("SetCurrentGuildBankTab", tab)
  gb.offset = 0
  gb.Query()
  gb.Refresh()
end

-- ---------------------------------------------------------------------------
-- Deposit / withdraw money: an amount box over the list
-- ---------------------------------------------------------------------------
function gb.Typed(key)
  local edit = gb.edits[key]
  if not edit then return "" end
  local ok, text = pcall(edit.GetText, edit)
  return ok and type(text) == "string" and text or ""
end

function gb.Amount()
  return (tonumber(gb.Typed("gold")) or 0) * 10000 +
         (tonumber(gb.Typed("silver")) or 0) * 100 + (tonumber(gb.Typed("copper")) or 0)
end

-- The most the open box may move.
function gb.MoneyLimit()
  if gb.moneyMode == "deposit" then return gb.Number("GetMoney") or 0 end
  local bank = gb.Number("GetGuildBankMoney") or 0
  local limit = gb.Number("GetGuildBankWithdrawMoney") or 0
  if limit < 0 then return bank end
  return math.min(bank, limit)
end

function gb.PollMoney()
  local i
  for i = 1, 3 do
    local key = gb.coins[i][1]
    local text = gb.Typed(key)
    local digits = string.gsub(text, "%D", "")
    if digits ~= text then
      local edit = gb.edits[key]
      if edit then pcall(edit.SetText, edit, digits) end
    end
  end
  local amount = gb.Amount()
  local over = amount > gb.MoneyLimit()
  for i = 1, 3 do
    local edit = gb.edits[gb.coins[i][1]]
    if edit then pcall(edit.SetTextColor, edit, 1, over and 0.25 or 1, over and 0.25 or 1) end
  end
  gb.accept.SetOn(amount > 0 and not over)
end

function gb.ShowMoney(mode)
  local box = gb.moneyBox
  gb.moneyMode = mode
  gb.moneyTitle:SetText(gb.S(mode == "deposit" and "GUILDBANK_DEPOSIT" or "GUILDBANK_WITHDRAW"))
  local i
  for i = 1, 3 do
    local edit = gb.edits[gb.coins[i][1]]
    if edit then pcall(edit.SetText, edit, "") end
  end
  gb.limitMoney.Set(gb.MoneyLimit(), "LEFT", gb.limitLabel, "RIGHT", 10 * bw.k, 0, true)
  box:Show()
  gb.PollMoney()
end

function gb.HideMoney()
  if not gb.moneyBox then return end
  local i
  for i = 1, 3 do
    local edit = gb.edits[gb.coins[i][1]]
    if edit then pcall(edit.ClearFocus, edit) end
  end
  gb.moneyBox:Hide()
end

function gb.AcceptMoney()
  local amount = gb.Amount()
  if amount <= 0 or amount > gb.MoneyLimit() then return end
  if gb.moneyMode == "deposit" then
    M.CallGlobal("DepositGuildBankMoney", amount)
  else
    M.CallGlobal("WithdrawGuildBankMoney", amount)
  end
  gb.HideMoney()
  gb.dirty = true
end

function gb.BuildMoney()
  local k, frame = bw.k, gb.frame
  local width, height = 560, 300
  local box = CreateFrame("Frame", nil, frame)
  gb.moneyBox = box
  box:Hide()
  box:SetWidth(width * k)
  box:SetHeight(height * k)
  box:SetPoint("CENTER", gb.scroll, "CENTER", 0, 0)
  box:SetFrameLevel(frame:GetFrameLevel() + 40)
  box:EnableMouse(true)
  bw.Frame(box, bw.smallUnit)
  gb.moneyTitle = bw.Text(box, bw.font.head, bw.gold, "CENTER")
  gb.moneyTitle:SetPoint("TOP", box, "TOP", 0, -34 * k)

  local size = bw.FontSize(bw.font.tool)
  local x, boxHeight = 40, 52
  local i
  for i = 1, 3 do
    local key, w, letters = gb.coins[i][1], gb.coins[i][2], gb.coins[i][3]
    local bed = CreateFrame("Frame", nil, box)
    bed:SetFrameLevel(box:GetFrameLevel() + 3)
    bed:SetWidth(w * k)
    bed:SetHeight(boxHeight * k)
    bed:SetPoint("TOPLEFT", box, "TOPLEFT", x * k, -86 * k)
    bw.NineSlice(bed, "BACKGROUND", "BoxFrame", 14)
    local ok, edit = pcall(CreateFrame, "EditBox", gb.name .. "Money" .. key, bed)
    if ok and edit then
      edit:SetFrameLevel(bed:GetFrameLevel() + 2)
      -- A single line is drawn at the top of its own height.
      edit:SetPoint("TOPLEFT", bed, "TOPLEFT", 8 * k, -(boxHeight * k - size) / 2)
      edit:SetWidth((w - 12) * k)
      edit:SetHeight(boxHeight * k - (boxHeight * k - size) / 2)
      bw.EditFont(edit, size)
      pcall(edit.SetAutoFocus, edit, false)
      pcall(edit.SetMaxLetters, edit, letters)
      pcall(edit.ClearFocus, edit)
      edit.uuiPadArt = bed
      gb.edits[key] = edit
    end
    local coin = bw.Texture(box, "ARTWORK", "Interface\\MoneyFrame\\UI-MoneyIcons", 18)
    coin:SetTexCoord((i - 1) * 0.25, i * 0.25, 0, 1)
    coin:SetPoint("LEFT", bed, "RIGHT", 4 * k, 0)
    x = x + w + 36
  end

  gb.limitLabel = bw.Text(box, bw.font.foot, bw.dim)
  gb.limitLabel:SetPoint("LEFT", box, "TOPLEFT", 40 * k, -172 * k)
  gb.limitLabel:SetText(gb.S("GUILDBANK_AVAILABLE_MONEY"))
  gb.limitMoney = bw.Money(box, bw.font.foot)

  local half = (width - 80 - 16) / 2
  gb.accept = bw.Button(box, half, 52, gb.S("ACCEPT"), nil, gb.AcceptMoney)
  gb.accept:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 40 * k, 36 * k)
  local cancel = bw.Button(box, half, 52, gb.S("CANCEL"), nil, gb.HideMoney)
  cancel:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -40 * k, 36 * k)
end

-- ---------------------------------------------------------------------------
-- The client's guild bank window, kept shown, invisible and off screen.
-- ---------------------------------------------------------------------------
function gb.MoveAway()
  local frame = M.G("GuildBankFrame")
  if not frame or not gb.nativePoints then return end
  local ok, left = pcall(frame.GetLeft, frame)
  if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
end

function gb.Conceal(concealed)
  local frame = M.G("GuildBankFrame")
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not gb.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      gb.nativeAlpha = ok and tonumber(alpha) or 1
    end
    if not gb.nativePoints then gb.nativePoints = M.merchant.ReadPoints(frame) end
    pcall(frame.SetClampedToScreen, frame, false)
    pcall(frame.SetAlpha, frame, 0)
    gb.MoveAway()
    return
  end
  if gb.nativeAlpha then
    pcall(frame.SetAlpha, frame, gb.nativeAlpha)
    gb.nativeAlpha = nil
  end
  local points = gb.nativePoints
  gb.nativePoints = nil
  if not points or table.getn(points) == 0 then return end
  pcall(frame.ClearAllPoints, frame)
  local i
  for i = 1, table.getn(points) do
    local p = points[i]
    pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
  end
end

-- Whether the client's window has closed (walked away, or closed by the client).
function gb.NativeGone()
  local frame = M.G("GuildBankFrame")
  if not frame then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and not shown
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
function gb.BuildChip(index)
  local k = bw.k
  local chip = CreateFrame("Button", nil, gb.frame)
  chip:SetWidth(gb.chip * k)
  chip:SetHeight(gb.chip * k)
  chip:SetPoint("TOPLEFT", gb.frame, "TOPLEFT",
                (bw.side + (index - 1) * (gb.chip + gb.chipGap)) * k, -138 * k)
  chip.face = bw.Slices(chip, "BACKGROUND", "Button_Dark", gb.chip)
  chip.icon = chip:CreateTexture(nil, "ARTWORK")
  chip.icon:SetPoint("TOPLEFT", chip, "TOPLEFT", 7 * k, -7 * k)
  chip.icon:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -7 * k, 7 * k)
  chip.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  chip:SetScript("OnClick", function() gb.SetTab(index) end)
  chip:Hide()
  gb.chips[index] = chip
end

function gb.Build()
  if not bw.built then bw.Build() end
  -- Its text measure wraps the log rows (dt.Wrap).
  bw.detail.Build()
  local k = bw.k
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local room = screenH * uiW / uiH / k
  -- The guild bank and the docked Inventory share the screen's width.
  gb.width = math.min(gb.maxWidth, math.floor((room - bw.right * 2 - gb.gap - 16) / 2))
  gb.height = bw.normal.height
  gb.viewHeight = gb.height - bw.gridTop - bw.footer
  local inner = gb.width - bw.side * 2
  gb.columns = math.max(1, math.floor((inner - 8 + bw.pitch - bw.slot) / bw.pitch))

  local frame = CreateFrame("Frame", gb.name, UIParent)
  gb.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(gb.width * k)
  frame:SetHeight(gb.height * k)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", -(bw.right + gb.width + gb.gap) * k, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  -- Where bw.Dock lays the Inventory.
  local area = CreateFrame("Frame", nil, frame)
  gb.bagArea = area
  area:SetWidth(gb.width * k)
  area:SetHeight(gb.height * k)
  area:SetPoint("TOPLEFT", frame, "TOPRIGHT", gb.gap * k, 0)

  gb.title, gb.count = bw.BuildHeader(frame, bw.media .. "Textures\\modern-wow\\bags\\slot", 106,
                                      gb.S("GUILD_BANK_TITLE"), function() gb.Close() end)

  local tabWidth = math.floor((inner - 30 - 24) / 4)
  bw.BuildTab(1, "items", gb.S("GUILD_BANK"), tabWidth, gb)
  bw.BuildTab(2, "log", gb.S("GUILD_BANK_LOG"), tabWidth, gb)
  bw.BuildTab(3, "money", gb.S("GUILD_BANK_MONEY_LOG"), tabWidth, gb)
  bw.BuildTab(4, "info", gb.S("GUILD_BANK_TAB_INFO"), tabWidth, gb)

  local i
  for i = 1, gb.maxTabs do gb.BuildChip(i) end
  -- Sort and Stack, icons only, at the row's right end; search before them.
  local arrange = (gb.arrangeButton + gb.arrangeGap) * 2
  gb.stack = bw.Button(frame, gb.arrangeButton, 50, "", "Stack", function() gb.Stack() end)
  gb.stack:SetPoint("RIGHT", frame, "TOPRIGHT", -bw.side * k, -165 * k)
  gb.sort = bw.Button(frame, gb.arrangeButton, 50, "", "Sort", function() gb.Sort() end)
  gb.sort:SetPoint("RIGHT", gb.stack, "LEFT", -gb.arrangeGap * k, 0)
  bw.BuildSearch(inner - 6 * (gb.chip + gb.chipGap) - 8 - arrange, gb)
  if gb.searchBed then
    gb.searchBed:ClearAllPoints()
    gb.searchBed:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(bw.side + arrange) * k, -140 * k)
  end

  -- Money Log's tool row: what may be taken, Deposit and Withdraw.
  gb.available = bw.Text(frame, bw.font.tool, bw.dim)
  gb.available:SetPoint("LEFT", frame, "TOPLEFT", (bw.side + 6) * k, -165 * k)
  gb.availableMoney = bw.Money(frame, bw.font.tool)
  gb.withdrawMoney = bw.Button(frame, gb.tool, 50, M.L("BANK_WITHDRAW"), nil,
                               function() gb.ShowMoney("withdraw") end)
  gb.withdrawMoney:SetPoint("RIGHT", frame, "TOPRIGHT", -bw.side * k, -165 * k)
  gb.depositMoney = bw.Button(frame, gb.tool, 50, M.L("BANK_DEPOSIT"), nil,
                              function() gb.ShowMoney("deposit") end)
  gb.depositMoney:SetPoint("RIGHT", gb.withdrawMoney, "LEFT", -10 * k, 0)
  bw.Rule(frame, 194)

  bw.BuildGrid(gb)
  gb.note = bw.Text(frame, bw.font.tool, bw.dim, "CENTER")
  gb.note:SetPoint("CENTER", gb.scroll, "CENTER", 0, 0)
  gb.note:SetWidth((gb.width - 160) * k)
  gb.note:Hide()

  bw.Rule(frame, bw.footer - 12, true)
  gb.free = bw.Text(frame, bw.font.foot, bw.dim)
  gb.free:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 30 * k)
  gb.money = bw.Money(frame, bw.font.foot)
  gb.BuildMoney()

  local names = { "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_TABS", "GUILDBANK_UPDATE_MONEY",
                  "GUILDBANK_UPDATE_WITHDRAWMONEY", "GUILDBANKLOG_UPDATE",
                  "GUILDBANK_UPDATE_TEXT", "GUILDBANK_ITEM_LOCK_CHANGED", "BAG_UPDATE",
                  "ITEM_LOCK_CHANGED", "PLAYER_MONEY" }
  for i = 1, table.getn(names) do pcall(frame.RegisterEvent, frame, names[i]) end
  -- The docked Inventory redraws too: its item panel may show a guild item.
  frame:SetScript("OnEvent", function()
    gb.dirty = true
    bw.dirty = true
  end)
  local nextTick, nextSlow = 0, 0
  frame:SetScript("OnUpdate", function()
    bw.Drag(gb)
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    gb.MoveAway()
    bw.PollSearch(gb)
    if gb.moneyBox:IsShown() then gb.PollMoney() end
    if now >= nextSlow then
      nextSlow = now + 0.5
      -- The contents can arrive after the window opened, with no event seen.
      if now < (gb.settleUntil or 0) then gb.dirty = true end
      if now > (gb.settleUntil or 0) and gb.NativeGone() then
        gb.quiet = true
        gb.Close()
        gb.quiet = nil
        return
      end
    end
    if gb.dirty then gb.Refresh() end
  end)
  frame:SetScript("OnHide", function()
    gb.StopArrange()
    bw.StopScroll(gb)
    bw.EndMove()
    gb.EndMove()
    bw.detail.Close()
    gb.HideMoney()
    bw.ClearSearch(gb)
    if not gb.quiet then M.CallGlobal("CloseGuildBankFrame") end
    gb.Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, gb.name) end
  gb.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function gb.Open()
  if not gb.built then gb.Build() end
  gb.Conceal(true)
  gb.view, gb.offset = "items", 0
  bw.ClearSearch(gb)
  gb.settleUntil = GetTime() + 3
  gb.frame:Show()
  gb.Query()
  gb.Refresh()
  bw.Dock(gb.frame, gb.bagArea, true, gb.Close) -- closing the bag closes both
  -- The client opens its own bags with the guild bank; the docked Inventory
  -- stands in for them.
  M.RegisterUpdate("mobileguildbank.bags", 0.05, function()
    M.UnregisterUpdate("mobileguildbank.bags")
    M.CallGlobal("CloseAllBags")
  end)
end

function gb.Close()
  if gb.frame then gb.frame:Hide() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("GUILDBANKFRAME_OPENED")
events:RegisterEvent("GUILDBANKFRAME_CLOSED")
events:SetScript("OnEvent", function(_, name)
  if (name or event) == "GUILDBANKFRAME_CLOSED" then
    gb.quiet = true
    gb.Close()
    gb.quiet = nil
    gb.Conceal(false)
    return
  end
  if gb.failed then return end
  local ok, err = pcall(gb.Open)
  if not ok then
    gb.failed = true
    gb.quiet = true -- the client's window takes over: the banker stays open
    if gb.frame then pcall(gb.frame.Hide, gb.frame) end
    gb.quiet = nil
    gb.Conceal(false)
    M.Print("guild bank: " .. tostring(err))
  end
end)
