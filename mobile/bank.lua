-- unrealUI :: mobile/bank.lua
--
-- Mobile client: the bank window at a banker (user request 2026-12-04: the
-- addon's bag module and its style). Built from the bag window's own parts
-- (bags.lua): header, tabs, search, Sort and Stack, slot grid, Categories,
-- item panel and Move. The Inventory is docked on its right by bw.Dock, so an
-- item crosses over with Deposit / Withdraw (bagsdetail.lua) or with Move.
-- Bank bags are equipped and removed on its Bag Slots tab, as in the bag window.
--
-- The client's BankFrame stays shown, invisible and off screen: hiding it would
-- end the banker session (modules/bank.lua). Closing here calls CloseBankFrame;
-- BANKFRAME_CLOSED closes this window.
--
-- The main bank pane (-1) reports no stack counts on this client, and the
-- desktop's inferred counts are not ported, so its stacks show no number. Its
-- write route and size are bagscore.lua's. No call moves an item between two
-- main slots, so Move takes it there through a free bag slot (bk.StagedMove).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local bk = { name = "UnrealUIMobileBank", view = "all", offset = 0, content = 0,
             buttons = {}, tabs = {}, sections = {} }
M.bankWindow = bk

bk.maxWidth, bk.gap = 930, 16
bk.mainBag, bk.maxBags = -1, 6
bk.tool = 160

function bk.IsOpen()
  return bk.frame and bk.frame:IsShown() and true or false
end

-- ---------------------------------------------------------------------------
-- Containers
-- ---------------------------------------------------------------------------
function bk.Purchased()
  local ok, n = M.CallGlobal("GetNumBankSlots")
  n = ok and tonumber(n) or 0
  return math.max(0, math.min(bk.maxBags, n))
end

-- The main pane, then every purchased bank bag.
function bk.Bags()
  local list = { bk.mainBag }
  local i
  for i = 1, bk.Purchased() do table.insert(list, 4 + i) end
  return list
end

-- Deposit or Withdraw: lift the item and drop it into the other side.
function bk.Transfer(entry)
  if not bw.CanHandleBags() then return end
  local banked = bw.InBank(entry.bag)
  local bag, slot = bw.FreeSlot(banked and bw.bagIds or bk.Bags())
  if not bag then
    M.Print(M.L(banked and "BANK_BAGS_FULL" or "BANK_FULL"))
    return
  end
  M.PickupContainerSlot(entry.bag, entry.slot)
  if M.CursorHasItem() then M.PickupContainerSlot(bag, slot) end
  -- A refused drop leaves the item held: back to where it was.
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.Refresh()
end

-- ---------------------------------------------------------------------------
-- Moving within the main pane: source -> stage -> destination, then the item it
-- displaced goes stage -> source (core/itemsort.lua's staged swap). One leg per
-- tick, the next only once the last has landed. Meanwhile the slots are drawn
-- as they will end up (bw.Paint reads `shown`), so the detour is not seen.
-- ---------------------------------------------------------------------------
function bk.Snap(place)
  local texture, count, _, quality = M.ContainerSlotInfo(place.bag, place.slot)
  return { texture = texture, count = count, quality = quality,
           link = texture and M.ContainerSlotLink(place.bag, place.slot) }
end

function bk.Predict(from, to, stage)
  local moved, old = bk.Snap(from), bk.Snap(to)
  local shown = { [stage.bag .. ":" .. stage.slot] = {} }
  -- Two stacks of one item may merge: those two slots are drawn as they are.
  if moved.link ~= old.link then
    shown[to.bag .. ":" .. to.slot] = moved
    shown[from.bag .. ":" .. from.slot] = old
  end
  return shown
end

function bk.StagedMove(source, dest)
  if not bw.CanHandleBags() then return end
  local from = { bag = source.bag, slot = source.slot }
  local to = { bag = dest.bag, slot = dest.slot or dest.freeSlot }
  if not M.ContainerSlotHasItem(from.bag, from.slot) then return end
  local stage = bw.FreeSlots(bk.Bags(), bk.mainBag)[1] or bw.FreeSlots(bw.bagIds)[1]
  if not stage then
    bw.Alert(M.L("BANK_MOVE_REFUSED"))
    return
  end
  bw.staging = { legs = { { from, stage }, { stage, to }, { stage, from } },
                 index = 1, ticks = 0, shown = bk.Predict(from, to, stage) }
  M.RegisterUpdate("mobilebank.move", 0.2, bk.StepMove)
end

function bk.StopMove(message)
  if not bw.staging then return end
  bw.staging = nil
  M.UnregisterUpdate("mobilebank.move")
  if message then bw.Alert(message) end
  bk.Refresh()
  bw.Refresh()
end

function bk.Locked(place)
  local _, _, locked = M.ContainerSlotInfo(place.bag, place.slot)
  return locked and locked ~= 0 and true or false
end

function bk.StepMove()
  local run = bw.staging
  if not run then
    M.UnregisterUpdate("mobilebank.move")
    return
  end
  if not bk.IsOpen() then
    bk.StopMove()
    return
  end
  run.ticks = run.ticks + 1
  if run.ticks > 25 then -- 5 s without progress
    bk.StopMove(M.L("BANK_MOVE_REFUSED"))
    return
  end
  if M.CursorHasItem() then return end
  local landed = run.landed
  if landed then
    if M.ContainerSlotLink(landed.bag, landed.slot) ~= run.link then return end
    run.landed = nil
  end

  local leg = run.legs[run.index]
  if not leg then
    bk.StopMove()
    return
  end
  local from, to = leg[1], leg[2]
  if bk.Locked(from) or bk.Locked(to) then return end
  local link = M.ContainerSlotLink(from.bag, from.slot)
  if not link then
    -- The destination was empty: nothing to bring back.
    if run.index == 3 and not run.displaced then bk.StopMove() end
    return
  end
  if run.index == 2 then
    local old = M.ContainerSlotLink(to.bag, to.slot)
    run.displaced = old and old ~= link
  end
  M.PickupContainerSlot(from.bag, from.slot)
  if not M.CursorHasItem() then return end
  M.PickupContainerSlot(to.bag, to.slot)
  -- A swapped-out item (or a refused one) goes back where this leg began.
  if M.CursorHasItem() then M.PickupContainerSlot(from.bag, from.slot) end
  run.link, run.landed = link, to
  run.index, run.ticks = run.index + 1, 0
end

-- ---------------------------------------------------------------------------
-- Layout and refresh
-- ---------------------------------------------------------------------------
function bk.Sections()
  local items = {}
  local i
  if bk.view == "bags" then
    local row = {}
    for i = 1, bk.Purchased() do table.insert(row, { kind = "bag", bag = 4 + i }) end
    -- A bank bag slot takes a bag from the Inventory or the bank.
    local containers = bk.Bags()
    for i = 1, table.getn(bw.bagIds) do table.insert(containers, i, bw.bagIds[i]) end
    bw.AddSelected(bk, items, containers)
    return { { items = row }, { items = items, gap = true } }
  end
  local bags = bk.Bags()
  for i = 1, table.getn(bags) do bw.AddBag(items, bags[i]) end
  return { { items = items } }
end

-- The Categories tab is the bag window's, over the bank's containers and at
-- this window's width.
function bk.Categories(place)
  local m = bw.categories.m
  local budget, columns = m.budget, m.columns
  m.budget = bk.width - bw.side * 2 - 4
  m.columns = math.max(1, math.floor((m.budget - m.inset * 2 + m.gap) / m.pitch))
  local height = bw.categories.Layout(place, { list = bk.list, bags = bk.Bags(),
    sections = bk.sections, prefix = "bank:", refresh = function() bk.Refresh() end })
  m.budget, m.columns = budget, columns
  return height
end

function bk.Layout()
  local pass = bw.Pass(bk)
  local height
  if bk.view == "categories" then
    height = bk.Categories(pass.place)
  else
    bw.categories.Hide(bk.sections)
    height = bw.PlaceRuns(bk.Sections(), bk.columns, pass.place)
  end
  pass.finish()
  bk.content = height
  bw.ScrollTo(bk.offset, bk)
  bw.PaintMark(bk)
  return pass.complete
end

function bk.Cost()
  local ok, cost = M.CallGlobal("GetBankSlotCost")
  return ok and tonumber(cost) or 0
end

function bk.PaintChrome()
  local used, total = 0, 0
  local bags = bk.Bags()
  local i, slot
  for i = 1, table.getn(bags) do
    local size = M.ContainerSlotCount(bags[i])
    total = total + size
    for slot = 1, size do
      if M.ContainerSlotHasItem(bags[i], slot) then used = used + 1 end
    end
  end
  bk.count.SetText(used .. " / " .. total)
  if bw.moving or bw.dragged then
    bw.PaintFoot(bk, M.L("BAGS_MOVE_TAP"), bw.gold)
  else
    bw.PaintFoot(bk, string.format(M.L("BAGS_FREE_SLOTS"), total - used), bw.dim)
  end

  -- Bag Slots offers the next bank bag slot, with its price; the other tabs
  -- show the player's money.
  local k = bw.k
  if bk.view == "bags" and bk.Purchased() < bk.maxBags then
    bk.buy:Show()
    bk.money.Set(bk.Cost(), "RIGHT", bk.buy, "LEFT", -12 * k, 0)
  else
    bk.buy:Hide()
    local ok, copper = M.CallGlobal("GetMoney")
    bk.money.Set(ok and tonumber(copper) or 0, "RIGHT", bk.frame, "BOTTOMRIGHT",
                 -30 * k, 30 * k)
  end

  local busy = M.BagSortActive() or M.BagStackActive() or bw.emptying or bw.staging
  bk.sort.SetOn(not busy and bk.view ~= "categories")
  bk.stack.SetOn(not busy)
  for i = 1, table.getn(bk.tabs) do bk.tabs[i].Paint() end
end

function bk.Refresh()
  if not bk.IsOpen() then return end
  local purchased = bk.Purchased()
  if purchased == 0 then
    bk.bagView = nil
  elseif not bk.bagView or bk.bagView > 4 + purchased then
    bk.bagView = 5
  end
  bk.dirty = not bk.Layout()
  bk.PaintChrome()
end

function bk.SetView(view)
  bw.CloseMenu()
  bw.detail.Close()
  bk.view = view
  bk.offset = 0
  bk.Refresh()
end

-- ---------------------------------------------------------------------------
-- Tools
-- ---------------------------------------------------------------------------
-- A finished run frees both windows' Sort and Stack.
function bk.Done()
  bk.Refresh()
  bw.Refresh()
end

function bk.Sort()
  bw.detail.Close()
  M.SortBags(bk.Bags(), { onFinish = bk.Done, prefix = "BANK_SORT", owner = "mobilebank" })
  bk.Done()
end

function bk.Stack()
  bw.detail.Close()
  M.StackBags(bk.Bags(), { onFinish = bk.Done, prefix = "BANK_STACK", owner = "mobilebank" })
  bk.Done()
end

function bk.Price(copper)
  local parts = {}
  local gold = math.floor(copper / 10000)
  local silver = math.floor(math.mod(copper, 10000) / 100)
  if gold > 0 then table.insert(parts, gold .. "g") end
  if silver > 0 then table.insert(parts, silver .. "s") end
  if math.mod(copper, 100) > 0 then table.insert(parts, math.mod(copper, 100) .. "c") end
  return table.concat(parts, " ")
end

function bk.Buy()
  bw.Confirm("UNREALUI_MOBILE_BANKSLOT",
             M.L("BANK_BUY_SLOT") .. "\n" .. bk.Price(bk.Cost()), M.L("BANK_PURCHASE"),
             function()
               M.CallGlobal("PurchaseSlot")
               bk.dirty = true
             end)
end

-- ---------------------------------------------------------------------------
-- The client's bank window, kept shown, invisible and off screen (merchant.lua).
-- ---------------------------------------------------------------------------
function bk.MoveAway()
  local frame = M.G("BankFrame")
  if not frame or not bk.nativePoints then return end
  local ok, left = pcall(frame.GetLeft, frame)
  if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
end

function bk.Conceal(concealed)
  local frame = M.G("BankFrame")
  if not frame or type(frame.SetAlpha) ~= "function" then return end
  if concealed then
    if not bk.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      bk.nativeAlpha = ok and tonumber(alpha) or 1
    end
    if not bk.nativePoints then bk.nativePoints = M.merchant.ReadPoints(frame) end
    pcall(frame.SetClampedToScreen, frame, false)
    pcall(frame.SetAlpha, frame, 0)
    bk.MoveAway()
    return
  end
  if bk.nativeAlpha then
    pcall(frame.SetAlpha, frame, bk.nativeAlpha)
    bk.nativeAlpha = nil
  end
  local points = bk.nativePoints
  bk.nativePoints = nil
  if not points or table.getn(points) == 0 then return end
  pcall(frame.ClearAllPoints, frame)
  local i
  for i = 1, table.getn(points) do
    local p = points[i]
    pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
  end
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
function bk.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local room = screenH * uiW / uiH / k
  -- The bank and the docked Inventory share the screen's width.
  bk.width = math.min(bk.maxWidth, math.floor((room - bw.right * 2 - bk.gap - 16) / 2))
  bk.height = bw.normal.height
  bk.viewHeight = bk.height - bw.gridTop - bw.footer
  local inner = bk.width - bw.side * 2
  bk.columns = math.max(1, math.floor((inner - 8 + bw.pitch - bw.slot) / bw.pitch))

  local frame = CreateFrame("Frame", bk.name, UIParent)
  bk.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(bk.width * k)
  frame:SetHeight(bk.height * k)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", -(bw.right + bk.width + bk.gap) * k, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  -- Where bw.Dock lays the Inventory.
  local area = CreateFrame("Frame", nil, frame)
  bk.bagArea = area
  area:SetWidth(bk.width * k)
  area:SetHeight(bk.height * k)
  area:SetPoint("TOPLEFT", frame, "TOPRIGHT", bk.gap * k, 0)

  bk.title, bk.count = bw.BuildHeader(frame, bw.media .. "Textures\\modern-wow\\bags\\slot", 106,
                               M.L("BANK_TITLE"), function() bk.Close() end)

  local tabWidth = math.floor((inner - 30 - 16) / 3)
  bw.BuildTab(1, "all", M.L("BAGS_TAB_ALL"), tabWidth, bk)
  bw.BuildTab(2, "categories", M.L("BAGS_TAB_CATEGORIES"), tabWidth, bk)
  bw.BuildTab(3, "bags", M.L("BAGS_TAB_BAG_SLOTS"), tabWidth, bk)

  bk.stack = bw.Button(frame, bk.tool, 50, M.L("BAGS_STACK_SHORT"), "Stack", bk.Stack)
  bk.stack:SetPoint("RIGHT", frame, "TOPRIGHT", -bw.side * k, -165 * k)
  bk.sort = bw.Button(frame, bk.tool, 50, M.L("BAGS_SORT_SHORT"), "Sort", bk.Sort)
  bk.sort:SetPoint("RIGHT", bk.stack, "LEFT", -10 * k, 0)
  bw.BuildSearch(inner - bk.tool * 2 - 20, bk)
  bw.PadKeys(bk)
  bw.Rule(frame, 194)

  bw.BuildGrid(bk)

  bw.Rule(frame, bw.footer - 12, true)
  bk.free = bw.Text(frame, bw.font.foot, bw.dim)
  bk.free:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 30 * k)
  bk.money = bw.Money(frame, bw.font.foot)
  bk.buy = bw.Button(frame, 170, 44, M.L("BANK_PURCHASE"), nil, bk.Buy)
  bk.buy:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -bw.side * k, 30 * k)
  bk.buy:Hide()
  bw.BuildRemove(bk)

  local names = { "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED",
                  "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_MONEY" }
  local i
  for i = 1, table.getn(names) do pcall(frame.RegisterEvent, frame, names[i]) end
  -- The docked Inventory redraws too: its item panel may show a bank item.
  frame:SetScript("OnEvent", function()
    bk.dirty = true
    bw.dirty = true
  end)
  local nextTick, nextSlow = 0, 0
  frame:SetScript("OnUpdate", function()
    bw.Drag(bk)
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    bk.MoveAway()
    bw.PollSearch(bk)
    if now >= nextSlow then
      nextSlow = now + 0.5
      -- The contents can arrive after BANKFRAME_OPENED with no event.
      if now < (bk.settleUntil or 0) then bk.dirty = true end
      for i = 1, bk.shownButtons or 0 do
        if bk.buttons[i].hasItem then bw.PaintTimer(bk.buttons[i]) end
      end
    end
    if bk.dirty then bk.Refresh() end
  end)
  frame:SetScript("OnHide", function()
    bw.StopScroll(bk)
    bw.EndMove()
    bw.detail.Close()
    bw.StopRemove()
    bk.StopMove()
    M.StopSort("mobilebank")
    M.StopStack("mobilebank")
    M.CallGlobal("StaticPopup_Hide", "UNREALUI_MOBILE_BANKSLOT")
    bw.ClearSearch(bk)
    if not bk.quiet then M.CallGlobal("CloseBankFrame") end
    bk.Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, bk.name) end
  bk.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
function bk.Open()
  if not bk.built then bk.Build() end
  bk.Conceal(true)
  bk.view, bk.offset, bk.bagView = "all", 0, nil
  bw.ClearSearch(bk)
  bk.settleUntil = GetTime() + 3
  bk.frame:Show()
  bk.Refresh()
  bw.Dock(bk.frame, bk.bagArea, true, bk.Close) -- closing the bag closes both
  -- The client opens its own bags with the bank; the docked Inventory stands
  -- in for them.
  M.RegisterUpdate("mobilebank.bags", 0.05, function()
    M.UnregisterUpdate("mobilebank.bags")
    M.CallGlobal("CloseAllBags")
  end)
end

function bk.Close()
  if bk.frame then bk.frame:Hide() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:SetScript("OnEvent", function(_, name)
  if (name or event) == "BANKFRAME_CLOSED" then
    bk.quiet = true
    bk.Close()
    bk.quiet = nil
    bk.Conceal(false)
    return
  end
  if bk.failed then return end
  local ok, err = pcall(bk.Open)
  if not ok then
    bk.failed = true
    bk.quiet = true -- the client's window takes over: the banker stays open
    if bk.frame then pcall(bk.frame.Hide, bk.frame) end
    bk.quiet = nil
    bk.Conceal(false)
    M.Print("bank: " .. tostring(err))
  end
end)
