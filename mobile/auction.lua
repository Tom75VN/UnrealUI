-- unrealUI :: mobile/auction.lua
--
-- Mobile client: a fullscreen auction house in the trainer's and crafting
-- window's design (user request 2026-12-12). Left: Browse, Bids, Sell and My
-- Auctions, with the search filters, sorting and a finger-scrolled list.
-- Right: the picked auction's item, prices and actions, or the sell form.
--
-- The client's AuctionFrame stays shown at alpha 0 and off screen, as the
-- trainer's (trainer.lua TR.Conceal): hiding it ends the interaction. Closing
-- here calls CloseAuctionHouse; AUCTION_HOUSE_CLOSED closes this.
--
-- Measured on MuMu 2026-12-12: a query is refused for 5 s after the last one,
-- so a search waits here until the client takes it; sorting reorders the
-- current page only; GetAuctionSellItemInfo reports quality -1;
-- CalculateAuctionDeposit takes minutes, as StartAuction does.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local QJ = M.questJournal
local SB = M.spellbook
if not QJ or not QJ.Client or not SB then return end
local Client = QJ.Client

local AH = {}
M.auction = AH

local NAME = "UnrealUIMobileAuction"
local TICK = 0.25
local PAGE_SIZE = 50
local ANSWER_WAIT = 8    -- a search unanswered this long is given up
local NOTICE_TIME = 5
local PRICE_KEPT = 60    -- a going price is good this long for the next stack
local ARMOR_CLASS = 2    -- the class whose subclasses have inventory slots
local DURATIONS = { 120, 480, 1440 }

-- Design units (Client.MOBILE_JOURNAL: 941-high screen).
AH.SPEC = {
  LEFT_SHARE = 0.62,
  TAB_TOP = 130, TAB_HEIGHT = 60, TAB_INSET = 20, TAB_GAP = 12, TAB_SIZE = 28,
  INSET = 28, GAP = 12,
  BAND_X = 8, BAND_TOP = 200, BAND_HEIGHT = 136,
  ROW1 = 211, ROW2 = 272, FIELD = 50, TEXT = 25,
  QUALITY_WIDTH = 200, USABLE_WIDTH = 170, LEVEL_FIELD = 70, SEARCH_WIDTH = 230,
  SORT_TOP_BROWSE = 346, SORT_TOP = 204, SORT_HEIGHT = 46, SORT_GAP = 8, SORT_SIZE = 24,
  PAGE_BUTTON = 60, PAGE_TEXT = 130,
  LIST_GAP = 12, LIST_LEFT = 24, LIST_RIGHT = 62, LIST_BOTTOM = 18, SCROLL_RIGHT = 26,
  ROW_HEIGHT = 86, ROW_GAP = 8, ROW_ICON_PAD = 9, ROW_NAME = 27, ROW_SUB = 22,
  ROW_MONEY = 310, ROW_COIN = 22, ROW_COIN_TEXT = 24,
  CELL = 96, CELL_GAP = 14, CELL_COUNT = 26, CELL_CHECK = 40,
  CARD_TOP = 130, CARD_INSET = 18, CARD_PAD = 22,
  ICON = 96, NAME_SIZE = 34, SUB_SIZE = 25, LINE_SIZE = 24, LINE_GAP = 4,
  COMPARE_WIDTH = 170, COMPARE_HEIGHT = 44,
  PANEL_GAP = 14, DEAL_HEIGHT = 276, DEAL_ROW = 44, DEAL_SIZE = 26, DEAL_TOP = 14,
  MONEY_FIELD = 50, GOLD_WIDTH = 104, SMALL_WIDTH = 74, FIELD_COIN = 28,
  SELL_LABEL = 25, SELL_PAD = 14, SELL_STACK = 32, SELL_ROW = 58, SELL_PIECES = 60,
  SELL_HOURS = 62, SELL_DEPOSIT = 36, PIECE_SIZE = 22,
  GOING_HEIGHT = 174,
  ACTION_HEIGHT = 84, ACTION_BOTTOM = 20, ACTION_SIZE = 32, ACTION_GAP = 12,
  COIN = 28, COIN_GAP = 10, MONEY_SIZE = 28, MONEY_GAP = 30,
  EMBLEM_PORTRAIT = 92, NOTICE_SIZE = 27, NOTICE_GAP = 28,
  EMPTY_SIZE = 30,
  MENU_ROW = 58, MENU_WIDTH = 330, MENU_PAD = 14, MENU_GAP = 4, MENU_CHECK = 28, ARROW = 26,
  ASK_WIDTH = 760, ASK_HEIGHT = 330, ASK_PAD = 34, ASK_SIZE = 32, ASK_BUTTON = 78,
}

AH.TABS = { "browse", "bids", "sell", "mine" }
AH.KIND = { browse = "list", bids = "bidder", mine = "owner" }
AH.SORTS = {
  { id = "quality", label = "MOBILE_AUCTION_SORT_QUALITY" },
  { id = "level", label = "MOBILE_AUCTION_SORT_LEVEL" },
  { id = "duration", label = "MOBILE_AUCTION_SORT_TIME" },
  { id = "bid", label = "MOBILE_AUCTION_SORT_BID" },
  { id = "buyout", label = "MOBILE_AUCTION_SORT_BUYOUT" },
}
-- A price's three boxes: digits allowed, copper each.
AH.COIN_BOXES = { { "Gold", 5, 10000 }, { "Silver", 2, 100 }, { "Copper", 2, 1 } }

AH.built = false
AH.buildFailed = false
AH.shown = false
AH.tab = "browse"
AH.selected = {}      -- list kind -> key of the picked auction
AH.sort = {}          -- list kind -> the column last sorted by
AH.filter = { quality = -1, usable = false }
AH.bound = {}         -- bag slot and link -> true when it cannot be sold
AH.money = {}         -- field id -> its three boxes
AH.prices = {}        -- item name -> its cheapest offers, see CheckPrice
AH.duration = 2
AH.dirty = false
AH.opens = 0

-- Helpers -------------------------------------------------------------------------

local function L(key, a, b)
  local text = M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a, b)
    if ok then text = value end
  end
  return text
end

-- The client function's first results, nothing when it is missing or fails.
local function Read(name, a, b, c)
  local ok, r1, r2, r3, r4, r5, r6 = M.CallGlobal(name, a, b, c)
  if ok then return r1, r2, r3, r4, r5, r6 end
  return nil
end

local function Truthy(value)
  return value ~= nil and value ~= false and value ~= 0
end

local function Number(value)
  return tonumber(value) or 0
end

local function Color(name)
  return Client.MOBILE_JOURNAL.COLOR[name]
end

local function S(value)
  return value * (AH.s or 1)
end

local function Paint(object, color)
  if object and color then Client.SetMapDrawerColor(object, color) end
end

local function Show(object, shown)
  if shown then Client.ShowObject(object) else Client.HideObject(object) end
end

-- TOPLEFT of `object` at design (x, y) from `owner`'s (the root's) top-left.
local function At(object, x, y, width, height, owner)
  if not object then return end
  Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or AH.root, "TOPLEFT", S(x), -S(y))
  if width or height then
    Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
  end
end

local function Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
  end
end

local function Cover(object, target)
  if object and target then
    Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
    Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
  end
end

local function Label(owner, template)
  return Client.AddMobileJournalLabel(owner, template or "GameFontHighlight")
end

local function Fit(label, text, size, limit, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local width = Client.FitMobileJournalLabel(label, text, S(limit))
  Paint(label, color)
  return width / (AH.s or 1)
end

-- Fit, with the text drawn smaller (a longer word in another language)
-- before it is cut.
local function Squeeze(label, text, size, limit, color, least)
  local natural = Fit(label, text, size, 2000, color)
  local room = limit * 0.93
  if natural > room then size = math.max(least or 17, math.floor(size * room / natural)) end
  return Fit(label, text, size, limit, color)
end

local function Wrap(label, text, size, width, color)
  if not label then return 0 end
  Client.SizeMobileJournalLabel(label, S(size))
  local height = Client.WrapMobileJournalLabel(label, text, S(width))
  Paint(label, color)
  return height / (AH.s or 1)
end

local function Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

local function Panel(name, parent, raise)
  return Client.CreateMobileJournalPanel(NAME .. name, parent, raise or 1)
end

local function OnTap(button)
  local ok, err = pcall(AH.OnTap, AH, button)
  if not ok then AH.Fail(err) end
end

local function Button(name, parent, action)
  local button = Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
  if button then button.uuiAction = action end
  return button
end

local function Faced(name, parent, family, action)
  local button = Button(name, parent, action)
  if button then
    button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
    button.label = Label(button, "GameFontNormal")
    if family == "Button_Gold" then Client.ClearMobileJournalLabelShadow(button.label) end
  end
  return button
end

local function LayFaced(button, x, y, width, height, text, size, color)
  if not button then return end
  At(button, x, y, width, height)
  Client.PlaceMobileJournalSlices(button.slices, button, S(height))
  Squeeze(button.label, text, size, width - 22, color)
  Pin(button.label, "CENTER", button, "CENTER", 0, 1)
end

local function LayBox(holder, slices, box, x, y, width, height, textX)
  if not holder then return end
  At(holder, x, y, width, height)
  Client.PlaceMobileJournalSlices(slices, holder, S(height))
  if not box then return end
  local size = Client.MOBILE_JOURNAL.SEARCH_TEXT_SIZE
  local top = Client.GetMobileJournalSearchTop(height, size)
  Pin(box, "BOTTOMLEFT", holder, "BOTTOMLEFT", textX, 0)
  Client.SetObjectSize(box, S(width - textX - 8), S(height - top))
  Client.SizeMobileJournalSearchBox(box, S(size))
end

local function Typed(box)
  return Client.GetMobileJournalSearchText(box)
end

-- Plainly off; a tap still says why (AH:Explain).
local function Enable(button, enabled)
  if not button then return end
  button.on = enabled and true or false -- dims a shortcut glyph with it
  pcall(button.SetAlpha, button, enabled and 1 or 0.5)
end

-- An error once, in chat: an update must not repeat it every tick.
function AH.Fail(err)
  err = tostring(err)
  if AH.failure == err then return end
  AH.failure = err
  M.Print("auction house: " .. err)
end

function AH:Notice(text, color)
  if type(text) ~= "string" or text == "" then return end
  self.notice = { text = text, color = color or Color("heading"), till = GetTime() + NOTICE_TIME }
  self:DrawNotice()
end

-- Data -----------------------------------------------------------------------------

function AH.Purse()
  return Number((Read("GetMoney")))
end

function AH.PlayerName()
  return (Read("UnitName", "player"))
end

function AH.ReadAuction(kind, index)
  local ok, name, texture, count, quality, usable, level, minBid, increment, buyout, bid, high, owner =
    pcall(GetAuctionItemInfo, kind, index)
  if not ok or type(name) ~= "string" or name == "" then return nil end
  minBid, buyout, bid = Number(minBid), Number(buyout), Number(bid)
  local auction = {
    kind = kind, index = index, name = name, texture = texture, count = math.max(1, Number(count)),
    quality = Number(quality), usable = Truthy(usable), level = Number(level),
    minBid = minBid, buyout = buyout, bid = bid, owner = type(owner) == "string" and owner or nil,
  }
  if kind == "owner" then
    auction.bidder = type(high) == "string" and high ~= "" and high or nil
  else
    auction.high = Truthy(high)
  end
  auction.next = bid > 0 and bid + math.max(1, Number(increment)) or math.max(1, minBid)
  if buyout > 0 and auction.next > buyout then auction.next = buyout end
  auction.id = name .. "|" .. auction.count .. "|" .. minBid .. "|" .. buyout
  return auction
end

-- The client's current page. Equal auctions are told apart by their order;
-- the seller's name arrives late, so it is not part of the key.
function AH.ReadAuctions(kind)
  local out, seen = {}, {}
  local shown = Number((Read("GetNumAuctionItems", kind)))
  local i
  for i = 1, shown do
    local auction = AH.ReadAuction(kind, i)
    if auction then
      seen[auction.id] = (seen[auction.id] or 0) + 1
      auction.key = auction.id .. "#" .. seen[auction.id]
      table.insert(out, auction)
    end
  end
  return out
end

-- The picked auction in a fresh reading, or nil when it is gone.
function AH.Find(kind, key)
  local all = AH.ReadAuctions(kind)
  local i
  for i = 1, table.getn(all) do
    if all[i].key == key then return all[i] end
  end
  return nil
end

function AH.QualityColor(quality)
  if not quality or quality < 0 then return Color("cream") end
  if quality == 0 then return { 0.62, 0.62, 0.62 } end
  local r, g, b = Client.GetItemQualityRGB(quality)
  return { r, g, b }
end

function AH.TimeLeft(auction, detail)
  local band = Number((Read("GetAuctionItemTimeLeft", auction.kind, auction.index)))
  local text = M.G("AUCTION_TIME_LEFT" .. band .. (detail and "_DETAIL" or ""))
  return type(text) == "string" and text or "", band
end

-- Why the action would fail, as a string key, or nil.
function AH.BuyProblem(auction)
  if auction.buyout <= 0 then return "MOBILE_AUCTION_ERR_NO_BUYOUT" end
  if auction.owner and auction.owner == AH.PlayerName() then return "MOBILE_AUCTION_ERR_OWN" end
  -- The highest bidder pays only the difference.
  if auction.buyout - (auction.high and auction.bid or 0) > AH.Purse() then
    return "MOBILE_AUCTION_ERR_MONEY"
  end
  return nil
end

function AH.BidProblem(auction, amount)
  if auction.owner and auction.owner == AH.PlayerName() then return "MOBILE_AUCTION_ERR_OWN" end
  if auction.high then return "MOBILE_AUCTION_ERR_HIGH" end
  if amount < auction.next then return "MOBILE_AUCTION_ERR_LOW" end
  if amount > AH.Purse() then return "MOBILE_AUCTION_ERR_MONEY" end
  return nil
end

-- Tooltip lines ---------------------------------------------------------------------

function AH.RegionColor(region)
  local ok, r, g, b = pcall(region.GetTextColor, region)
  if ok and tonumber(r) and tonumber(g) and tonumber(b) then return { r, g, b } end
  return { 1, 1, 1 }
end

function AH.ReadTip(tip, method, pair)
  if not pcall(tip[method], tip, pair[1], pair[2]) then return nil end
  local ok, count = pcall(tip.NumLines, tip)
  local lines = {}
  local i
  for i = 1, math.min(ok and Number(count) or 0, 30) do
    local left = M.G(NAME .. "ScanTextLeft" .. i)
    local right = M.G(NAME .. "ScanTextRight" .. i)
    local text, other = M.TooltipRegionText(left), M.GearTypeText(M.TooltipRegionText(right))
    if text or other then
      local line = { text = text or "", color = left and AH.RegionColor(left) }
      if other then line.right, line.rightColor = other, AH.RegionColor(right) end
      table.insert(lines, line)
    end
  end
  return UnrealUI.itemSets.Extend(tip, lines)
end

-- Every tooltip line of an auction ("SetAuctionItem", kind, index) or a bag
-- slot ("SetBagItem", bag, slot); the first is the name.
function AH.Lines(method, a, b)
  if AH.tip == nil then AH.tip = M.CreateScannerTooltip(NAME .. "Scan") or false end
  local tip = AH.tip
  if not tip or type(tip[method]) ~= "function" then return {} end
  return M.ScanWithTooltip(tip, AH.ReadTip, method, { a, b }) or {}
end

-- Bags -------------------------------------------------------------------------------

-- Soulbound, quest and conjured items are refused by the server.
function AH.IsBound(lines)
  local words = { M.G("ITEM_SOULBOUND"), M.G("ITEM_BIND_QUEST"), M.G("ITEM_CONJURED") }
  local i, n
  for i = 2, table.getn(lines) do
    for n = 1, 3 do
      if words[n] and lines[i].text == words[n] then return true end
    end
  end
  return false
end

function AH:ReadBags()
  local out = {}
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, M.ContainerSlotCount(bag) do
      local texture, count = M.ContainerSlotInfo(bag, slot)
      local link = texture and M.ContainerSlotLink(bag, slot)
      if link then
        local key = bag .. ":" .. slot .. ":" .. link
        local placed = self.placed and self.placed.key == key
        if self.bound[key] == nil and not placed then
          self.bound[key] = AH.IsBound(AH.Lines("SetBagItem", bag, slot))
        end
        if placed or not self.bound[key] then
          table.insert(out, { bag = bag, slot = slot, link = link, key = key,
            texture = texture, count = math.max(1, Number(count)) })
        end
      end
    end
  end
  return out
end

-- The item in the client's sell slot, or nil.
function AH.SellInfo()
  local name, texture, count, _, _, price = Read("GetAuctionSellItemInfo")
  if type(name) ~= "string" or name == "" then return nil end
  return { name = name, texture = texture, count = math.max(1, Number(count)), price = Number(price) }
end

function AH.DropCursor()
  if M.CursorHasItem() then Read("ClearCursor") end
end

-- Puts the sell slot's item back into its bag.
function AH:TakeBack()
  self.placed, self.price = nil, nil
  if not AH.SellInfo() then return end
  AH.DropCursor()
  Read("ClickAuctionSellItemButton")
  AH.DropCursor()
end

-- A second tap on the same item takes it back.
function AH:PlaceItem(entry)
  local again = self.placed and self.placed.key == entry.key
  self:TakeBack()
  if again then return end
  -- For Compare, read before the pick: lost while the item is in the slot.
  local lines = AH.Lines("SetBagItem", entry.bag, entry.slot)
  AH.DropCursor()
  M.PickupContainerSlot(entry.bag, entry.slot)
  if not M.CursorHasItem() then return end
  Read("ClickAuctionSellItemButton")
  AH.DropCursor()
  local info = AH.SellInfo()
  if not info then
    self:Explain("MOBILE_AUCTION_ERR_ITEM")
    return
  end
  self.placed = { key = entry.key, link = entry.link, lines = lines }
  -- The client's own opening price: half more than a vendor pays.
  local start = math.max(100, math.floor(info.price * 1.5))
  self:SetMoney("Start", start)
  self:SetMoney("Buyout", 0)
  local _, _, name = string.find(entry.link, "%[(.-)%]")
  self:CheckPrice({ name = name or info.name, count = info.count, vendor = info.price,
    start = start, buyout = 0, link = entry.link })
end

function AH:Deposit()
  return Number((Read("CalculateAuctionDeposit", DURATIONS[self.duration])))
end

function AH:SellProblem()
  if not AH.SellInfo() then return "MOBILE_AUCTION_PICK_ITEM" end
  -- The price is about to change; one typed by hand is the player's word.
  if self.price and self.price.state == "checking" and not self:PriceEdited() then
    return "MOBILE_AUCTION_ERR_CHECKING"
  end
  local start, buyout = self:GetMoney("Start"), self:GetMoney("Buyout")
  if start <= 0 then return "MOBILE_AUCTION_ERR_START" end
  if buyout > 0 and buyout < start then return "MOBILE_AUCTION_ERR_BUYOUT" end
  if self:Deposit() > AH.Purse() then return "MOBILE_AUCTION_ERR_MONEY" end
  return nil
end

-- The going price --------------------------------------------------------------------
--
-- An item put up for sale is searched by name, every page of it (the client
-- takes one query per 5 s), and priced 1 copper under the cheapest buyout
-- (user request 2026-12-12). Stacks of another size count by their price per
-- piece. The search fills the client's one browse list, so Browse asks for
-- its own again (AH:SetTab).

-- price: { name, link, count, vendor, start, buyout } of the placed item; start and
-- buyout are what the fields were given, so anything else in them was typed.
function AH:CheckPrice(price)
  self.price = price
  local known = self.prices[price.name]
  if known and GetTime() - known.at < PRICE_KEPT then
    price.other, price.own = known.other, known.own
    self:PriceFound()
    return
  end
  price.state, price.page, price.pages, price.tries = "checking", 0, 1, 0
  self:AskPrice()
end

function AH:AskPrice()
  local price = self.price
  self.wanted = { name = price.name, low = "", high = "", quality = -1, page = price.page, check = price }
  self:SendWanted()
end

function AH:PriceEdited()
  local price = self.price
  return self:GetMoney("Start") ~= price.start or self:GetMoney("Buyout") ~= price.buyout
end

-- The cheaper of two offers { buyout, count } per piece.
function AH.Cheaper(a, b)
  if not a or b.buyout * a.count < a.buyout * b.count then return b end
  return a
end

-- What `count` pieces go for: 1 copper under the cheapest other offer, the
-- same as the player's own when that one is cheapest. Also the offer's price
-- for `count`, and whether it is the player's.
function AH.Undercut(other, own, count)
  if own and (not other or AH.Cheaper(other, own) == own) then
    local same = math.max(1, math.floor(own.buyout * count / own.count))
    return same, same, true
  end
  if not other then return nil end
  local theirs = math.ceil(other.buyout * count / other.count)
  return math.max(1, theirs - 1), theirs, false
end

-- One page of offers. The seller's name can arrive after the page, so the
-- player's own list tells them too.
function AH.ReadOffers(price, offers, mine, player)
  local i
  for i = 1, table.getn(offers) do
    local offer = offers[i]
    if offer.name == price.name and offer.buyout > 0 then
      local own = offer.owner == player
      if not offer.owner then own = mine[offer.id] end
      if own then
        price.own = AH.Cheaper(price.own, { buyout = offer.buyout, count = offer.count })
      else
        price.other = AH.Cheaper(price.other, { buyout = offer.buyout, count = offer.count })
      end
    end
  end
end

function AH:PriceAnswered(price)
  if price ~= self.price then return end
  local mine, owned = {}, AH.ReadAuctions("owner")
  local i
  for i = 1, table.getn(owned) do mine[owned[i].id] = true end
  AH.ReadOffers(price, AH.ReadAuctions("list"), mine, AH.PlayerName())
  price.pages, price.tries = AH.Pages(), 0
  price.page = price.page + 1
  if price.page < price.pages then
    if self.tab ~= "browse" then self:AskPrice() end
    return
  end
  self.prices[price.name] = { other = price.other, own = price.own, at = GetTime() }
  local best = price.other
  if price.own then best = AH.Cheaper(best, price.own) end
  if best then UnrealUI.auctionPrice.Save(price.link, best.buyout, best.count, true) end
  self:PriceFound()
end

function AH:PriceFound()
  local price = self.price
  local edited = self:PriceEdited()
  price.state = "done"
  local amount
  amount, price.cheapest, price.yours = AH.Undercut(price.other, price.own, price.count)
  if not amount or edited then return end
  -- Both prices: a lower start would let a bid win it for less.
  price.start, price.buyout = amount, amount
  self:SetMoney("Start", amount)
  self:SetMoney("Buyout", amount)
  if amount < price.vendor then self:Explain("MOBILE_AUCTION_UNDER_VENDOR") end
end

-- A lost answer is asked for once more.
function AH:PriceLost(price)
  if price ~= self.price then return end
  price.tries = price.tries + 1
  if price.tries > 1 then
    price.state = "failed"
  elseif self.tab ~= "browse" then
    self:AskPrice()
  end
end

-- Searching --------------------------------------------------------------------------

function AH:Want(page)
  local f = self.filter
  self.wanted = {
    name = Typed(self.searchBox),
    low = tonumber(Typed(self.lowBox)) or "", high = tonumber(Typed(self.highBox)) or "",
    slot = f.slot, class = f.class, sub = f.sub,
    usable = f.usable and 1 or nil, quality = f.quality, page = page or 0,
  }
  self:SendWanted()
end

-- Another page of the search the list came from, whatever was typed since.
function AH:WantPage(page)
  local q, name, value = {}, nil, nil
  for name, value in pairs(self.answer) do q[name] = value end
  q.page = page
  self.wanted = q
  self:SendWanted()
end

-- Sent once the client takes it; the last wish wins.
function AH:SendWanted()
  local q = self.wanted
  if q and q.check and q.check ~= self.price then
    self.wanted = nil
    return
  end
  if not q or not Truthy((Read("CanSendAuctionQuery"))) then return end
  self.wanted = nil
  local ok, err = pcall(QueryAuctionItems, q.name, q.low, q.high, q.slot, q.class, q.sub, q.page,
    q.usable, q.quality)
  if not ok then AH.Fail(err) return end
  self.asked, self.askedAt = q, GetTime()
  -- The client's list is no longer Browse's.
  if q.check then self.searched, self.taken = false, true end
end

function AH:Searching()
  return self.wanted ~= nil or self.asked ~= nil
end

function AH:Answered()
  local asked = self.asked
  if not asked then return end
  self.asked = nil
  if asked.check then
    self:PriceAnswered(asked.check)
    if self.tab == "sell" then self.dirty = true end
    return
  end
  self.answer, self.searched, self.taken = asked, true, false
  self.selected.list = nil
  self.list:Reset("list")
end

function AH.Pages()
  local _, total = Read("GetNumAuctionItems", "list")
  return math.max(1, math.ceil(Number(total) / PAGE_SIZE))
end

-- Money fields -----------------------------------------------------------------------

function AH:BuildMoney(id, owner)
  local set = { boxes = {}, value = 0 }
  local n
  for n = 1, 3 do
    local name = id .. AH.COIN_BOXES[n][1]
    local holder, slices, box = self:Field(name, owner)
    if holder then
      set.boxes[n] = { holder = holder, slices = slices, box = box, coin = Texture(owner, "ARTWORK") }
    end
  end
  self.money[id] = set
end

-- Gold, silver and copper from design `x`.
function AH:LayMoney(id, x, y)
  local spec = AH.SPEC
  local n
  for n = 1, 3 do
    local part = self.money[id].boxes[n]
    local width = n == 1 and spec.GOLD_WIDTH or spec.SMALL_WIDTH
    if part then
      LayBox(part.holder, part.slices, part.box, x, y, width, spec.MONEY_FIELD, 14)
      Client.SetMobileJournalIcon(part.coin, Client.COINS[n].texture, true)
      At(part.coin, x + width + 5, y + (spec.MONEY_FIELD - spec.FIELD_COIN) / 2,
        spec.FIELD_COIN, spec.FIELD_COIN)
    end
    x = x + width + spec.FIELD_COIN + 15
  end
end

function AH.MoneyWidth()
  local spec = AH.SPEC
  return spec.GOLD_WIDTH + spec.SMALL_WIDTH * 2 + (spec.FIELD_COIN + 15) * 3 - 10
end

function AH:SetMoney(id, copper)
  local set = self.money[id]
  local left = copper
  local n
  for n = 1, 3 do
    local unit = AH.COIN_BOXES[n][3]
    local amount = math.floor(left / unit)
    left = left - amount * unit
    local part = set.boxes[n]
    if part and part.box then
      pcall(part.box.SetText, part.box, amount > 0 and tostring(amount) or "")
    end
  end
  set.value = copper
end

-- Digits only, at most `most` of them, in an edit box; its text.
function AH.Digits(box, most)
  local text = Typed(box)
  if text == "" then return text end
  local digits = string.gsub(text, "%D", "")
  digits = string.sub(digits, 1, most)
  if digits ~= text then pcall(box.SetText, box, digits) end
  return digits
end

-- Typing has no event: polled. True when the amount changed.
function AH:PollMoney(id)
  local set = self.money[id]
  local total = 0
  local n
  for n = 1, 3 do
    local part, coin = set.boxes[n], AH.COIN_BOXES[n]
    if part then total = total + Number(AH.Digits(part.box, coin[2])) * coin[3] end
  end
  if total == set.value then return false end
  set.value = total
  return true
end

function AH:GetMoney(id)
  self:PollMoney(id)
  return self.money[id].value
end

-- Building ---------------------------------------------------------------------------

function AH:IconButton(name, parent, piece, action)
  local button = Button(name, parent, action)
  if button then
    button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece)
    Cover(button.art, button)
  end
  return button
end

function AH:BuildScrollbar(owner)
  local art = Client.AddMobileJournalArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  bar.up = self:IconButton("ScrollUp", owner, "Scroll_Up", "prev")
  bar.down = self:IconButton("ScrollDown", owner, "Scroll_Down", "next")
  -- The controller never focuses a scrollbar (windowpad.lua).
  if bar.up then bar.up.uuiPadSkip = true end
  if bar.down then bar.down.uuiPadSkip = true end
  return bar
end

function AH:BuildCoins(owner)
  local set = {}
  local n
  for n = 1, 3 do
    set[n] = { label = Label(owner), icon = Texture(owner, "ARTWORK") }
  end
  return set
end

function AH:Dropdown(name, owner, action)
  local button = Faced(name, owner, "Tab_Normal", action)
  if button then button.arrow = Texture(button, "ARTWORK", SB.ART.dropdownArrow) end
  return button
end

-- A bed with a scriptless edit box: holder, its slices, the box.
function AH:Field(name, owner)
  local holder = Panel(name .. "Field", owner)
  if not holder then return nil end
  return holder, Client.BuildMobileJournalSlices(holder, "BORDER", "Field"),
    Client.CreateMobileJournalSearchBox(holder, NAME .. name .. "Box")
end

function AH:BuildHeader(root)
  self.fill = Client.AddMobileJournalArt(root, "BACKGROUND", "List_Tile")
  Cover(self.fill, root)
  self.header = Client.AddMobileJournalArt(root, "ARTWORK", "Header_Background")
  local e = SB.EMBLEM
  self.emblem = Texture(root, "OVERLAY", SB.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local face = Panel("Emblem", root, 2)
  if face then
    self.face = face
    self.faceDisc = Texture(face, "BACKGROUND", SB.ART.disc)
    self.portrait = Texture(face, "ARTWORK")
  end
  self.title = Label(root, "GameFontNormalLarge")
  self.noticeText = Label(root)
  self.purse = self:BuildCoins(root)
  self.close = self:IconButton("Close", root, "Close", "close")
end

-- Search filters (Browse) and the sort row (every auction list).
function AH:BuildFilters(left)
  local group = Panel("Filters", left)
  self.filters = group
  Cover(group, left)
  self.band = Panel("Band", group, 0)
  self.bandFrame = Client.BuildMobileJournalFrame(group, "ARTWORK")
  self.category = self:Dropdown("Category", group, "category")
  self.quality = self:Dropdown("Quality", group, "quality")
  self.levelText, self.levelDash = Label(group), Label(group)
  self.lowHolder, self.lowSlices, self.lowBox = self:Field("Low", group)
  self.highHolder, self.highSlices, self.highBox = self:Field("High", group)
  self.usable = Faced("Usable", group, "Tab_Normal", "usable")
  self.searchHolder, self.searchSlices, self.searchBox = self:Field("Search", group)
  self.searchGlass = Client.AddMobileJournalArt(self.searchHolder, "ARTWORK", "Field_Glass")
  self.searchHint = Label(self.searchHolder)
  self.searchButton = Faced("Find", group, "Button_Gold", "search")

  local sorts = Panel("Sorts", left)
  self.sorts = sorts
  Cover(sorts, left)
  self.sortButtons = {}
  local n
  for n = 1, table.getn(AH.SORTS) do
    local button = self:Dropdown("Sort" .. n, sorts, "sort")
    if button then button.uuiSubject = AH.SORTS[n].id end
    self.sortButtons[n] = button
  end
  self.pageBack = Faced("PageBack", sorts, "Tab_Normal", "page")
  self.pageNext = Faced("PageNext", sorts, "Tab_Normal", "page")
  self.pageBack.uuiSubject, self.pageNext.uuiSubject = -1, 1
  self.pageText = Label(sorts)
end

function AH:BuildCard(right)
  local card = Panel("Card", right)
  self.card = card
  self.cardFrame = Client.BuildMobileJournalFrame(card, "BORDER", "Content_Tile")
  local text = Panel("CardText", card)
  self.cardText = text
  Cover(text, card)
  self.itemIcon = SB:FramedIcon(text)
  self.itemCount = Label(self.itemIcon.border or text, "NumberFontNormal")
  self.itemName = Label(text, "GameFontNormalLarge")
  self.itemSub = Label(text)
  self.compareButton = Faced("Compare", text, "Tab_Normal", "compare")
  self.itemRule = Client.AddMobileJournalArt(text, "ARTWORK", "Description_Divider")
  self.tipPage = M.scroll.NewList({
    owner = text,
    scale = function() return AH.s or 1 end,
  })
  self.tipLines = {}
  self.emptyCard = Label(text)
end

function AH:BuildDeal(right)
  local deal = Panel("Deal", right)
  self.deal = deal
  self.dealFrame = Client.BuildMobileJournalFrame(deal, "BORDER", "Content_Tile")
  self.dealRows = {}
  local n
  for n = 1, 4 do
    self.dealRows[n] = { label = Label(deal), value = Label(deal), coins = self:BuildCoins(deal) }
  end
  self.bidRow = Panel("BidRow", deal)
  Cover(self.bidRow, deal)
  self.bidRule = Client.AddMobileJournalArt(self.bidRow, "ARTWORK", "Description_Divider")
  self.bidText = Label(self.bidRow)
  self:BuildMoney("Bid", self.bidRow)
  self.bidButton = Faced("PlaceBid", right, "Button_Dark", "bid")
  self.buyButton = Faced("Buy", right, "Button_Gold", "buyout")
  self.cancelButton = Faced("CancelAuction", right, "Button_Dark", "cancelauction")
end

function AH:BuildSell(right)
  local sell = Panel("SellForm", right)
  self.sell = sell
  self.sellFrame = Client.BuildMobileJournalFrame(sell, "BORDER", "Content_Tile")
  self.stackText, self.depositText = Label(sell), Label(sell)
  local going = Panel("Going", right)
  self.going = going
  self.goingFrame = Client.BuildMobileJournalFrame(going, "BORDER", "Content_Tile")
  self.goingText, self.goingNote = Label(going), Label(going)
  self.goingRule = Client.AddMobileJournalArt(going, "ARTWORK", "Description_Divider")
  -- The price per piece, then the stack's.
  self.goingPrices = {}
  local i
  for i = 1, 2 do
    self.goingPrices[i] = { word = Label(going), coins = self:BuildCoins(going) }
  end
  self.rowY, self.sellRows = {}, {}
  local ids = { "Start", "Buyout" }
  for i = 1, 2 do
    self.sellRows[ids[i]] = { text = Label(sell), each = Label(sell), coins = self:BuildCoins(sell) }
  end
  self:BuildMoney("Start", sell)
  self:BuildMoney("Buyout", sell)
  self.hours = {}
  local n
  for n = 1, 3 do
    local button = Faced("Hours" .. n, sell, "Tab_Normal", "duration")
    if button then button.uuiSubject = n end
    self.hours[n] = button
  end
  self.depositCoins = self:BuildCoins(sell)
  self.createButton = Faced("Create", right, "Button_Gold", "create")
end

-- The dropdown's list and the question, over one catcher.
function AH:BuildOverlays(root)
  local catcher = Button("Catcher", root, "menuclose")
  Client.RaiseMobileJournalObject(catcher, root, 30)
  self.catcher = catcher
  self.shade = Texture(catcher, "BACKGROUND", "Interface\\Buttons\\WHITE8X8")
  Cover(self.shade, catcher)
  Cover(catcher, root)

  local menu, ask = Panel("Menu", root, 40), Panel("Ask", root, 40)
  pcall(menu.EnableMouse, menu, true)
  pcall(ask.EnableMouse, ask, true)
  self.menu, self.ask = menu, ask
  local function CloseOver() self:CloseOver() end
  menu.uuiPadModal, ask.uuiPadModal = CloseOver, CloseOver
  self.menuFrame = Client.BuildMobileJournalFrame(menu, "BORDER", "List_Tile")
  self.menuRows = {}
  self.askFrame = Client.BuildMobileJournalFrame(ask, "BORDER", "List_Tile")
  self.askText = Label(ask)
  self.askCoins = self:BuildCoins(ask)
  self.askNo = Faced("AskNo", ask, "Button_Dark", "dismiss")
  self.askYes = Faced("AskYes", ask, "Button_Gold", "confirm")
  -- A controller answers with A and B, no focus (windowpad.lua WP.Pair).
  ask.uuiPadA, ask.uuiPadB = self.askYes, self.askNo
  Client.HideObject(catcher)
  Client.HideObject(menu)
  Client.HideObject(ask)
end

function AH:Build()
  local root = Client.CreateMobileJournal(NAME)
  if not root then return false end
  self.root = root
  self:BuildHeader(root)
  local left, right = Panel("Left", root), Panel("Right", root)
  if not left or not right then return false end
  self.left, self.right = left, right
  self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
  self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")

  self.tabs = {}
  local n
  for n = 1, table.getn(AH.TABS) do
    local tab = Faced("Tab" .. n, left, "Tab_Normal", "tab")
    -- `view`: for the controller's LB / RB (windowpad.lua WP.Paged).
    if tab then tab.uuiSubject, tab.view = AH.TABS[n], AH.TABS[n] end
    self.tabs[n] = tab
  end
  self:BuildFilters(left)
  self.sellHint = Label(left)

  self.list = M.scroll.NewList({
    owner = left,
    scale = function() return AH.s or 1 end,
    create = function(kind, index, body)
      if kind == "cell" then return AH:CreateCell(index, body) end
      return AH:CreateRow(index, body)
    end,
    draw = function(row, item)
      if item.kind == "cell" then AH:DrawCell(row, item) else AH:DrawRow(row, item) end
    end,
    moved = function() AH:DrawScrollbar() end,
  })
  self.emptyList = Label(left)
  self.bar = self:BuildScrollbar(left)

  self:BuildCard(right)
  self:BuildDeal(right)
  self:BuildSell(right)
  self:BuildOverlays(root)
  return true
end

-- Layout -----------------------------------------------------------------------------

function AH:LayoutFilters(spec, journal)
  local x = journal.MARGIN + spec.INSET
  local width = self.leftWidth - spec.INSET * 2
  At(self.band, journal.MARGIN + spec.BAND_X, spec.BAND_TOP, self.leftWidth - spec.BAND_X * 2, spec.BAND_HEIGHT)
  Client.LayMobileJournalFrame(self.bandFrame, self.band, S(journal.FRAME_UNIT))

  -- Row 1, from the right: Usable, the level range, quality; the category
  -- takes what is left.
  local middle = -(spec.ROW1 + spec.FIELD / 2)
  local right = x + width
  self.usableX = right - spec.USABLE_WIDTH
  right = self.usableX - spec.GAP - spec.LEVEL_FIELD
  LayBox(self.highHolder, self.highSlices, self.highBox, right, spec.ROW1, spec.LEVEL_FIELD, spec.FIELD, 16)
  Fit(self.levelDash, "-", spec.TEXT, 30, Color("muted"))
  Pin(self.levelDash, "CENTER", self.root, "TOPLEFT", right - 11, middle)
  right = right - 22 - spec.LEVEL_FIELD
  LayBox(self.lowHolder, self.lowSlices, self.lowBox, right, spec.ROW1, spec.LEVEL_FIELD, spec.FIELD, 16)
  right = right - 8
  local text = Fit(self.levelText, L("MOBILE_AUCTION_LEVEL"), spec.TEXT, 120, Color("tab"))
  Pin(self.levelText, "RIGHT", self.root, "TOPLEFT", right, middle)
  right = right - text - spec.GAP
  self.qualityX = right - spec.QUALITY_WIDTH
  self.categoryX, self.categoryWidth = x, self.qualityX - spec.GAP - x

  -- Row 2: the name, and Search.
  self.searchX = x + width - spec.SEARCH_WIDTH
  self.nameWidth = width - spec.SEARCH_WIDTH - spec.GAP
  LayBox(self.searchHolder, self.searchSlices, self.searchBox, x, spec.ROW2, self.nameWidth,
    spec.FIELD, journal.FIELD_TEXT_X)
  Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", journal.FIELD_GLASS_X, 0)
  Client.SetObjectSize(self.searchGlass, S(journal.FIELD_GLASS), S(journal.FIELD_GLASS))
  Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
end

function AH:LayoutRight(spec, journal)
  local unit = S(journal.FRAME_UNIT)
  local x = journal.MARGIN + self.leftWidth + journal.GUTTER
  local width = self.W - x - journal.MARGIN
  At(self.right, x, journal.PANEL_TOP, width, self.H - journal.PANEL_TOP - journal.PANEL_BOTTOM)
  Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)
  self.innerX, self.innerWidth = x + spec.CARD_INSET, width - spec.CARD_INSET * 2
  self.actionTop = self.H - journal.PANEL_BOTTOM - spec.ACTION_BOTTOM - spec.ACTION_HEIGHT
  local inner = self.innerX + spec.CARD_PAD
  local room = self.innerWidth - spec.CARD_PAD * 2

  self.dealTop = self.actionTop - spec.PANEL_GAP - spec.DEAL_HEIGHT
  At(self.deal, self.innerX, self.dealTop, self.innerWidth, spec.DEAL_HEIGHT)
  Client.LayMobileJournalFrame(self.dealFrame, self.deal, unit)
  local bidTop = self.dealTop + spec.DEAL_TOP + spec.DEAL_ROW * 4 + 18
  At(self.bidRule, inner, bidTop - 12, room, 9)
  local money = AH.MoneyWidth()
  self:LayMoney("Bid", inner + room - money, bidTop + 4)
  Squeeze(self.bidText, L("MOBILE_AUCTION_YOUR_BID"), spec.DEAL_SIZE, math.max(60, room - money - 6),
    Color("heading"))
  Pin(self.bidText, "LEFT", self.root, "TOPLEFT", inner, -(bidTop + 4 + spec.MONEY_FIELD / 2))

  self.sellLaid = nil -- laid for the item as it is drawn (AH:LaySell)
end

-- Selling: the item (its icon and name only, user request 2026-12-12), what it
-- goes for in a panel of its own, then the form. A stack's rows are taller,
-- with the price per piece under each label.
function AH.SellCardBottom()
  return AH.SPEC.CARD_TOP + AH.SPEC.CARD_PAD * 2 + AH.SPEC.ICON
end

function AH:LaySell(stack)
  local key = stack and "stack" or "one"
  if self.sellLaid == key then return end
  self.sellLaid = key
  local spec = AH.SPEC
  local unit = S(Client.MOBILE_JOURNAL.FRAME_UNIT)
  self.goingTop = AH.SellCardBottom() + spec.PANEL_GAP
  At(self.going, self.innerX, self.goingTop, self.innerWidth, spec.GOING_HEIGHT)
  Client.LayMobileJournalFrame(self.goingFrame, self.going, unit)
  self.sellTop = self.goingTop + spec.GOING_HEIGHT + spec.PANEL_GAP
  local height = self.actionTop - spec.PANEL_GAP - self.sellTop
  local rows = stack and spec.SELL_STACK + spec.SELL_PIECES * 2 or spec.SELL_ROW * 2
  local gap = math.max(0, height - spec.SELL_PAD * 2 - rows - spec.SELL_HOURS - spec.SELL_DEPOSIT) / 4
  local inner = self.innerX + spec.CARD_PAD
  local right = inner + self.innerWidth - spec.CARD_PAD * 2
  local money = AH.MoneyWidth()
  At(self.sell, self.innerX, self.sellTop, self.innerWidth, height)
  Client.LayMobileJournalFrame(self.sellFrame, self.sell, unit)
  self.sellX, self.sellRight, self.sellLabel = inner, right, right - inner - money - 14
  local y = self.sellTop + spec.SELL_PAD
  if stack then
    self.stackY = y + spec.SELL_STACK / 2
    y = y + spec.SELL_STACK
  end
  local function Row(id, tall)
    self.rowY[id] = y + tall / 2
    y = y + tall + gap
  end
  Row("Start", stack and spec.SELL_PIECES or spec.SELL_ROW)
  Row("Buyout", stack and spec.SELL_PIECES or spec.SELL_ROW)
  self:LayMoney("Start", right - money, self.rowY.Start - spec.MONEY_FIELD / 2)
  self:LayMoney("Buyout", right - money, self.rowY.Buyout - spec.MONEY_FIELD / 2)
  Row("Hours", spec.SELL_HOURS)
  Row("Deposit", spec.SELL_DEPOSIT)
end

function AH:Layout()
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  At(self.header, 0, 0, self.W, journal.HEADER_HEIGHT)
  local e = SB.EMBLEM
  At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  local size = spec.EMBLEM_PORTRAIT
  At(self.face, journal.EMBLEM_X + e.centre[1] - size / 2, journal.EMBLEM_Y + e.centre[2] - size / 2, size, size)
  Cover(self.faceDisc, self.face)
  Cover(self.portrait, self.face)
  At(self.close, self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)

  self.leftWidth = math.floor((self.W - journal.MARGIN * 2 - journal.GUTTER) * spec.LEFT_SHARE)
  At(self.left, journal.MARGIN, journal.PANEL_TOP, self.leftWidth,
    self.H - journal.PANEL_TOP - journal.PANEL_BOTTOM)
  Client.LayMobileJournalFrame(self.leftFrame, self.left, S(journal.FRAME_UNIT))
  self.listX = journal.MARGIN + spec.LIST_LEFT
  self.listWidth = self.leftWidth - spec.LIST_LEFT - spec.LIST_RIGHT
  self.listBottom = self.H - journal.PANEL_BOTTOM - spec.LIST_BOTTOM
  self.scrollX = journal.MARGIN + self.leftWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
  self:LayoutFilters(spec, journal)
  self:LayoutRight(spec, journal)
  -- The controller's shortcuts on the gold buttons, their glyph inside the left
  -- end (windowpad.lua): X searches or creates, Y buys out.
  local keys = { { self.searchButton, "X" }, { self.createButton, "X" }, { self.buyButton, "Y" } }
  local n
  for n = 1, 3 do
    local button = keys[n][1]
    if button then button.uuiPadShortcut = { id = keys[n][2], point = "LEFT", x = S(30), y = 0 } end
  end
  -- Rows and the list's place are laid again as they are drawn.
  self.rowLayout = (self.rowLayout or 0) + 1
  self.laidTab = nil
end

function AH:UpdateScale()
  local s, W, H = Client.GetMobileJournalScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or Client.MOBILE_JOURNAL.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - self.H) < 0.5 then
    return
  end
  self.s, self.W, self.H = s, W, H
  self:Layout()
end

-- Drawing: shared ----------------------------------------------------------------------

-- Coins centred on `y`, from design `x` of `owner`: rightwards, or ending at
-- `x` when `fromRight`. A nil amount hides them.
function AH:DrawCoins(set, copper, owner, x, y, color, fromRight, coinSize, textSize)
  local spec = AH.SPEC
  local side, size = coinSize or spec.COIN, textSize or spec.MONEY_SIZE
  local parts = copper and Client.GetMobileJournalCoins(copper) or {}
  if copper == 0 then parts = { { amount = 0, texture = Client.COINS[3].texture } } end
  local widths, total = {}, 0
  local n
  for n = 1, 3 do
    local coin, part = set[n], parts[n]
    Show(coin.label, part ~= nil)
    Show(coin.icon, part ~= nil)
    if part then
      widths[n] = Fit(coin.label, tostring(part.amount), size, 170, color)
      total = total + widths[n] + side + (n > 1 and spec.COIN_GAP or 0)
    end
  end
  local at = fromRight and x - total or x
  for n = 1, table.getn(parts) do
    local coin = set[n]
    Pin(coin.label, "LEFT", owner, "TOPLEFT", at, -y)
    at = at + widths[n]
    Client.SetMobileJournalIcon(coin.icon, parts[n].texture, true)
    Pin(coin.icon, "LEFT", owner, "TOPLEFT", at, -y)
    Client.SetObjectSize(coin.icon, S(side), S(side))
    at = at + side + spec.COIN_GAP
  end
  return total
end

-- `arrow`: "down", "up" or nil for none.
function AH:DrawDropdown(button, x, y, width, height, text, size, color, arrow)
  if not button then return end
  local side = AH.SPEC.ARROW
  At(button, x, y, width, height)
  Client.PlaceMobileJournalSlices(button.slices, button, S(height))
  Squeeze(button.label, text, size, width - (arrow and side + 32 or 24), color)
  Show(button.arrow, arrow ~= nil)
  if not arrow then
    Pin(button.label, "CENTER", button, "CENTER", 0, 0)
    return
  end
  Pin(button.label, "LEFT", button, "LEFT", 18, 0)
  Pin(button.arrow, "RIGHT", button, "RIGHT", -10, 0)
  Client.SetObjectSize(button.arrow, S(side), S(side))
  local up = arrow == "up"
  pcall(button.arrow.SetTexCoord, button.arrow, 0, 1, up and 1 or 0, up and 0 or 1)
end

function AH:DrawNotice()
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  local note = self.notice
  if note and GetTime() >= note.till then note, self.notice = nil, nil end
  local room = (self.titleRoom or 0) - spec.NOTICE_GAP
  local shown = note ~= nil and room > 120
  Show(self.noticeText, shown)
  if not shown then return end
  Squeeze(self.noticeText, note.text, spec.NOTICE_SIZE, room, note.color, 20)
  Pin(self.noticeText, "LEFT", self.root, "TOPLEFT", self.titleEnd + spec.NOTICE_GAP,
    -journal.HEADER_HEIGHT / 2 - 2)
end

function AH:DrawHeader()
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  local middle = journal.HEADER_HEIGHT / 2
  local right = self.W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH - spec.MONEY_GAP
  local purse = self:DrawCoins(self.purse, AH.Purse(), self.root, right, middle, Color("cream"), true)
  local limit = right - purse - spec.MONEY_GAP - journal.TITLE_X
  local width = Fit(self.title, L("MOBILE_AUCTION_TITLE"), journal.TITLE_SIZE, limit, Color("cream"))
  Pin(self.title, "LEFT", self.root, "TOPLEFT", journal.TITLE_X, -middle)
  self.titleEnd, self.titleRoom = journal.TITLE_X + width, limit - width
  self:DrawNotice()
end

function AH:DrawTabs()
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  local count = table.getn(AH.TABS)
  self.view = self.tab
  local width = (self.leftWidth - spec.TAB_INSET * 2 - spec.TAB_GAP * (count - 1)) / count
  local n
  for n = 1, count do
    local tab, id = self.tabs[n], AH.TABS[n]
    if tab then
      local on = self.tab == id
      -- A does nothing on the tab in force, and its glyph covered RB's.
      tab.uuiPadNoA = on or nil
      Client.SetMobileJournalSlicesFamily(tab.slices, on and "Tab_Selected" or "Tab_Normal")
      LayFaced(tab, journal.MARGIN + spec.TAB_INSET + (n - 1) * (width + spec.TAB_GAP), spec.TAB_TOP,
        width, spec.TAB_HEIGHT, L("MOBILE_AUCTION_TAB_" .. string.upper(id)), spec.TAB_SIZE,
        on and Color("tabSelected") or Color("muted"))
    end
  end
end

-- Drawing: Browse's filters ---------------------------------------------------------------

-- The client's own names: a class, or one of its subclasses.
function AH.ClassName(class, sub)
  local names
  if sub then
    names = { M.CallGlobal("GetAuctionItemSubClasses", class) }
    return names[1] and names[sub + 1] or ""
  end
  names = { M.CallGlobal("GetAuctionItemClasses") }
  return names[1] and names[class + 1] or ""
end

function AH.SlotWord(token)
  local text = type(token) == "string" and M.G(token)
  return type(text) == "string" and text or tostring(token or "")
end

function AH.QualityName(quality)
  if quality < 0 then return L("MOBILE_AUCTION_ALL_QUALITIES") end
  local text = M.G("ITEM_QUALITY" .. quality .. "_DESC")
  return type(text) == "string" and text or tostring(quality)
end

function AH:CategoryName()
  local f = self.filter
  if not f.class then return L("MOBILE_AUCTION_ALL_CATEGORIES") end
  if f.slot then
    local names = { M.CallGlobal("GetAuctionInvTypes", f.class, f.sub) }
    return AH.ClassName(f.class, f.sub) .. ", " .. AH.SlotWord(names[f.slot + 1])
  end
  return AH.ClassName(f.class, f.sub)
end

-- Search is off while the client still refuses or owes an answer.
function AH:DrawSearchButton()
  local busy = self:Searching()
  self.drawnBusy = busy
  local spec = AH.SPEC
  LayFaced(self.searchButton, self.searchX, spec.ROW2, spec.SEARCH_WIDTH, spec.FIELD,
    L(busy and "MOBILE_AUCTION_SEARCHING" or "MOBILE_AUCTION_SEARCH"), spec.TEXT + 2, Color("dark"))
  Enable(self.searchButton, not busy)
end

function AH:DrawFilters()
  local spec, journal, f = AH.SPEC, Client.MOBILE_JOURNAL, self.filter
  self:DrawDropdown(self.category, self.categoryX, spec.ROW1, self.categoryWidth, spec.FIELD,
    self:CategoryName(), spec.TEXT, Color(f.class and "tabSelected" or "tab"), "down")
  self:DrawDropdown(self.quality, self.qualityX, spec.ROW1, spec.QUALITY_WIDTH, spec.FIELD,
    AH.QualityName(f.quality), spec.TEXT,
    f.quality >= 0 and AH.QualityColor(f.quality) or Color("tab"), "down")
  Client.SetMobileJournalSlicesFamily(self.usable.slices, f.usable and "Tab_Selected" or "Tab_Normal")
  LayFaced(self.usable, self.usableX, spec.ROW1, spec.USABLE_WIDTH, spec.FIELD,
    L("MOBILE_AUCTION_USABLE"), spec.TEXT, f.usable and Color("tabSelected") or Color("muted"))
  Fit(self.searchHint, L("MOBILE_AUCTION_SEARCH_HINT"), journal.SEARCH_TEXT_SIZE,
    self.nameWidth - 80, Color("muted"))
  self.typed = Typed(self.searchBox) ~= ""
  Show(self.searchHint, not self.typed)
  self:DrawSearchButton()
end

-- The sort row, with Browse's pages at its end.
function AH:DrawSorts(kind)
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  local paging = self.tab == "browse"
  local top = paging and spec.SORT_TOP_BROWSE or spec.SORT_TOP
  local room = self.leftWidth - spec.LIST_LEFT * 2
  local pager = spec.PAGE_BUTTON * 2 + spec.PAGE_TEXT
  if paging then room = room - pager - spec.SORT_GAP end
  local count = table.getn(AH.SORTS)
  local width = math.min(190, (room - spec.SORT_GAP * (count - 1)) / count)
  local n
  for n = 1, count do
    local button, sort = self.sortButtons[n], AH.SORTS[n]
    local on = self.sort[kind] == sort.id
    local arrow
    if on then arrow = Truthy((Read("IsAuctionSortReversed", kind, sort.id))) and "down" or "up" end
    if button then
      Client.SetMobileJournalSlicesFamily(button.slices, on and "Tab_Selected" or "Tab_Normal")
      self:DrawDropdown(button, self.listX + (n - 1) * (width + spec.SORT_GAP), top, width,
        spec.SORT_HEIGHT, L(sort.label), spec.SORT_SIZE, on and Color("tabSelected") or Color("muted"), arrow)
    end
  end
  Show(self.pageBack, paging)
  Show(self.pageNext, paging)
  Show(self.pageText, paging)
  if not paging then return end
  local pages, page = self.searched and AH.Pages() or 1, self.answer and self.answer.page or 0
  local x = journal.MARGIN + self.leftWidth - spec.LIST_LEFT - pager
  LayFaced(self.pageBack, x, top, spec.PAGE_BUTTON, spec.SORT_HEIGHT, "<", spec.SORT_SIZE + 4, Color("tab"))
  LayFaced(self.pageNext, x + spec.PAGE_BUTTON + spec.PAGE_TEXT, top, spec.PAGE_BUTTON,
    spec.SORT_HEIGHT, ">", spec.SORT_SIZE + 4, Color("tab"))
  Enable(self.pageBack, page > 0)
  Enable(self.pageNext, page < pages - 1)
  Fit(self.pageText, L("MOBILE_AUCTION_PAGE", page + 1, pages), spec.SORT_SIZE, spec.PAGE_TEXT, Color("cream"))
  Pin(self.pageText, "CENTER", self.root, "TOPLEFT", x + spec.PAGE_BUTTON + spec.PAGE_TEXT / 2,
    -(top + spec.SORT_HEIGHT / 2))
end

-- Drawing: the left list ------------------------------------------------------------------

function AH:DrawScrollbar()
  SB.LayScrollbar(self.bar, self.list, self.root, self.s or 1, self.scrollX, self.listTop, self.listBottom)
end

function AH:LayList()
  if self.laidTab == self.tab then return end
  self.laidTab = self.tab
  local spec = AH.SPEC
  local top = self.tab == "browse" and spec.SORT_TOP_BROWSE or spec.SORT_TOP
  self.listTop = top + spec.SORT_HEIGHT + spec.LIST_GAP
  self.list:Lay(self.listX, self.listTop, self.listWidth, self.listBottom - self.listTop, self.root)
end

function AH:DrawEmpty(key, count)
  Show(self.emptyList, count == 0)
  if count > 0 then return end
  pcall(self.emptyList.SetJustifyH, self.emptyList, "CENTER")
  Wrap(self.emptyList, L(key), AH.SPEC.EMPTY_SIZE, self.listWidth - 80, Color("muted"))
  Pin(self.emptyList, "TOP", self.root, "TOPLEFT", self.listX + self.listWidth / 2, -(self.listTop + 70))
end

function AH:DrawAuctions(kind, auctions)
  local spec = AH.SPEC
  self:LayList()
  local items = {}
  local n
  for n = 1, table.getn(auctions) do
    items[n] = { kind = "row", top = (n - 1) * (spec.ROW_HEIGHT + spec.ROW_GAP),
      height = spec.ROW_HEIGHT, auction = auctions[n] }
  end
  self.list:Set(items, kind)
  local empty = "MOBILE_AUCTION_NO_BIDS"
  if kind == "owner" then
    empty = "MOBILE_AUCTION_NO_AUCTIONS"
  elseif kind == "list" then
    empty = self:Searching() and "MOBILE_AUCTION_SEARCHING"
      or self.searched and "MOBILE_AUCTION_NO_RESULTS" or "MOBILE_AUCTION_START"
  end
  self:DrawEmpty(empty, table.getn(items))
  self:DrawScrollbar()
end

function AH:CreateRow(n, body)
  local row = Button("Row" .. n, body, "auction")
  if not row then return nil end
  row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
  row.framed = SB:FramedIcon(row)
  row.count = Label(row.framed.border or row, "NumberFontNormal")
  row.name, row.mark, row.sub = Label(row), Label(row), Label(row)
  row.bidText, row.buyText = Label(row), Label(row)
  row.bidCoins, row.buyCoins = self:BuildCoins(row), self:BuildCoins(row)
  return row
end

function AH:LayRow(row)
  local spec = AH.SPEC
  Client.SetObjectSize(row, S(self.listWidth), S(spec.ROW_HEIGHT))
  local icon = spec.ROW_HEIGHT - spec.ROW_ICON_PAD * 2
  SB:PlaceFramedIcon(row.framed, row, spec.ROW_ICON_PAD + 3, spec.ROW_ICON_PAD, icon, self.s)
  row.textX = spec.ROW_ICON_PAD + icon + 18
  Pin(row.name, "BOTTOMLEFT", row, "LEFT", row.textX, 2)
  Pin(row.mark, "TOPLEFT", row, "LEFT", row.textX, -5)
  Pin(row.count, "BOTTOMRIGHT", row, "BOTTOMLEFT", spec.ROW_ICON_PAD + icon, spec.ROW_ICON_PAD + 3)
  local x = self.listWidth - spec.ROW_MONEY
  Fit(row.bidText, L("MOBILE_AUCTION_SORT_BID"), spec.ROW_SUB, 100, Color("muted"))
  Fit(row.buyText, L("MOBILE_AUCTION_SORT_BUYOUT"), spec.ROW_SUB, 100, Color("muted"))
  Pin(row.bidText, "LEFT", row, "TOPLEFT", x, -spec.ROW_HEIGHT * 0.3)
  Pin(row.buyText, "LEFT", row, "TOPLEFT", x, -spec.ROW_HEIGHT * 0.7)
  row.laid = self.rowLayout
end

-- A short mark before the details: whose bid leads, on the lists where it
-- matters.
function AH.RowMark(auction)
  if auction.kind == "owner" then
    if auction.bid <= 0 then return L("MOBILE_AUCTION_NOBODY"), Color("muted") end
    return auction.bidder or L("MOBILE_AUCTION_SORT_BID"), Color("done")
  end
  if auction.high then return L("MOBILE_AUCTION_HIGH_BIDDER"), Color("done") end
  if auction.kind == "bidder" then return L("MOBILE_AUCTION_OUTBID"), Color("failed") end
  return nil
end

function AH:DrawRow(row, item)
  local spec, auction = AH.SPEC, item.auction
  if row.laid ~= self.rowLayout then self:LayRow(row) end
  At(row, 0, item.top, nil, nil, self.list.body)
  row.uuiSubject = auction
  local selected = self.selected[auction.kind] == auction.key
  Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
  Client.PlaceMobileJournalSlices(row.slices, row, S(spec.ROW_HEIGHT))
  Client.SetMobileJournalIcon(row.framed.icon, auction.texture)
  -- Red on what the player cannot use, as in the client's list.
  Paint(row.framed.icon, (auction.usable or auction.kind == "owner") and { 1, 1, 1 } or { 1, 0.3, 0.3 })
  Show(row.count, auction.count > 1)
  if auction.count > 1 then Fit(row.count, tostring(auction.count), spec.ROW_SUB, 60, { 1, 1, 1 }) end

  local limit = self.listWidth - spec.ROW_MONEY - row.textX - 14
  Fit(row.name, auction.name, spec.ROW_NAME, limit, AH.QualityColor(auction.quality))
  local mark, color = AH.RowMark(auction)
  local used = 0
  Show(row.mark, mark ~= nil)
  if mark then used = Fit(row.mark, mark, spec.ROW_SUB, limit * 0.6, color) + 16 end
  local sub, band = AH.TimeLeft(auction)
  if auction.level > 1 then sub = L("MOBILE_AUCTION_ITEM_LEVEL", auction.level) .. "  -  " .. sub end
  if auction.kind == "list" and auction.owner then sub = sub .. "  -  " .. auction.owner end
  Fit(row.sub, sub, spec.ROW_SUB, math.max(40, limit - used), band == 1 and Color("danger") or Color("muted"))
  Pin(row.sub, "TOPLEFT", row, "LEFT", row.textX + used, -5)

  local right = self.listWidth - 18
  self:DrawCoins(row.bidCoins, auction.bid > 0 and auction.bid or auction.minBid, row, right,
    spec.ROW_HEIGHT * 0.3, Color("cream"), true, spec.ROW_COIN, spec.ROW_COIN_TEXT)
  local buyout = auction.buyout > 0
  Show(row.buyText, buyout)
  self:DrawCoins(row.buyCoins, buyout and auction.buyout or nil, row, right, spec.ROW_HEIGHT * 0.7,
    Color("tabSelected"), true, spec.ROW_COIN, spec.ROW_COIN_TEXT)
end

-- Sell: the bags as one grid.
function AH:DrawBags(entries)
  local spec = AH.SPEC
  self:LayList()
  local pitch = spec.CELL + spec.CELL_GAP
  local columns = math.max(1, math.floor((self.listWidth - 8 + spec.CELL_GAP) / pitch))
  local indent = (self.listWidth - columns * pitch + spec.CELL_GAP) / 2
  local items = {}
  local n
  for n = 1, table.getn(entries) do
    local column = (n - 1) % columns
    items[n] = { kind = "cell", top = 6 + (n - 1 - column) / columns * pitch, height = spec.CELL,
      x = indent + column * pitch, entry = entries[n] }
  end
  self.list:Set(items, "bags")
  self:DrawEmpty("MOBILE_AUCTION_NO_ITEMS", table.getn(items))
  self:DrawScrollbar()
end

function AH:CreateCell(n, body)
  local cell = Button("Cell" .. n, body, "item")
  if not cell then return nil end
  -- The controller's focus: the bright one, on the icon's rim (windowpad.lua).
  local spec = SB.SPEC
  cell.uuiPadRim, cell.uuiPadLoud = spec.BORDER_RIM - spec.BORDER_OVERLAP, true
  cell.framed = SB:FramedIcon(cell)
  local over = cell.framed.border or cell
  cell.count = Label(over, "NumberFontNormal")
  cell.check = Client.AddMobileJournalArt(over, "OVERLAY", "Status_Green_Check")
  return cell
end

function AH:DrawCell(cell, item)
  local spec, entry = AH.SPEC, item.entry
  At(cell, item.x, item.top, spec.CELL, spec.CELL, self.list.body)
  if cell.laid ~= self.rowLayout then
    cell.laid = self.rowLayout
    SB:PlaceFramedIcon(cell.framed, cell, 0, 0, spec.CELL, self.s)
    Pin(cell.count, "BOTTOMRIGHT", cell, "BOTTOMRIGHT", -8, 8)
    Pin(cell.check, "CENTER", cell, "CENTER", 0, 0)
    Client.SetObjectSize(cell.check, S(spec.CELL_CHECK), S(spec.CELL_CHECK * 46 / 53))
  end
  cell.uuiSubject = entry
  local placed = self.placed ~= nil and self.placed.key == entry.key
  Client.SetMobileJournalIcon(cell.framed.icon, entry.texture)
  Paint(cell.framed.icon, placed and { 0.45, 0.45, 0.45 } or { 1, 1, 1 })
  Show(cell.check, placed)
  Show(cell.count, entry.count > 1)
  if entry.count > 1 then Fit(cell.count, tostring(entry.count), spec.CELL_COUNT, 80, { 1, 1, 1 }) end
end

-- Drawing: the right side -------------------------------------------------------------------

-- The item: { key, name, texture, count, color, sub, lines, link }, or nil.
function AH:DrawCard(item, bottom, emptyKey)
  local spec = AH.SPEC
  local height = bottom - spec.CARD_TOP
  self.item = item
  At(self.card, self.innerX, spec.CARD_TOP, self.innerWidth, height)
  Client.LayMobileJournalFrame(self.cardFrame, self.card, S(Client.MOBILE_JOURNAL.FRAME_UNIT))
  local parts = { self.itemIcon.icon, self.itemIcon.border, self.itemName, self.itemSub, self.itemRule,
    self.tipPage.frame }
  local n
  for n = 1, table.getn(parts) do Show(parts[n], item ~= nil) end
  Show(self.emptyCard, item == nil)
  if not item then
    Show(self.compareButton, false)
    pcall(self.emptyCard.SetJustifyH, self.emptyCard, "CENTER")
    Wrap(self.emptyCard, L(emptyKey), spec.EMPTY_SIZE, self.innerWidth - 60, Color("muted"))
    Pin(self.emptyCard, "CENTER", self.card, "CENTER", 0, 0)
    return
  end
  local pad, icon = spec.CARD_PAD, spec.ICON
  SB:PlaceFramedIcon(self.itemIcon, self.cardText, pad + 4, pad, icon, self.s)
  Client.SetMobileJournalIcon(self.itemIcon.icon, item.texture)
  Show(self.itemCount, item.count > 1)
  if item.count > 1 then
    Fit(self.itemCount, tostring(item.count), spec.CELL_COUNT, 80, { 1, 1, 1 })
    Pin(self.itemCount, "BOTTOMRIGHT", self.cardText, "TOPLEFT", pad + icon - 4, -(pad + icon - 8))
  end
  local x = pad + icon + 24
  local room = self.innerWidth - x - pad
  Squeeze(self.itemName, item.name, spec.NAME_SIZE, room, item.color, 24)
  At(self.itemName, x, pad + 6, nil, nil, self.cardText)

  local worn = AH.HasWorn(item.link)
  Show(self.compareButton, worn)
  local subRoom = room
  if worn then
    subRoom = room - spec.COMPARE_WIDTH - 10
    LayFaced(self.compareButton, self.innerX + self.innerWidth - pad - spec.COMPARE_WIDTH,
      spec.CARD_TOP + pad + icon - spec.COMPARE_HEIGHT, spec.COMPARE_WIDTH, spec.COMPARE_HEIGHT,
      L("MOBILE_AUCTION_COMPARE"), spec.SUB_SIZE - 2, Color("tab"))
  end
  Fit(self.itemSub, item.sub, spec.SUB_SIZE, subRoom, Color("muted"))
  At(self.itemSub, x, pad + icon - 36, nil, nil, self.cardText)
  self:DrawLines(item, pad, pad + icon + 16, self.innerWidth - pad * 2, height)
end

-- Gear that would replace something worn.
function AH.HasWorn(link)
  if not link or not M.compare or not M.compare.Worn or not M.compare.panel then return false end
  local ok, list = pcall(M.compare.Worn, link)
  return ok and type(list) == "table" and table.getn(list) > 0
end

function AH:TipLine(n)
  local line = self.tipLines[n]
  if not line then
    line = { left = Label(self.tipPage.body), right = Label(self.tipPage.body) }
    self.tipLines[n] = line
  end
  return line
end

-- The item's tooltip under its name, finger scrolled when it is longer.
function AH:DrawLines(item, x, top, width, height)
  local spec, page = AH.SPEC, self.tipPage
  local count = table.getn(item.lines)
  Show(self.itemRule, count > 1)
  if count < 2 then
    Show(page.frame, false)
    return
  end
  At(self.itemRule, x, top, width, 9, self.cardText)
  top = top + 18
  local room = height - top - 12
  Show(page.frame, room > 30)
  if room <= 30 then return end
  page:Lay(x, top, width, room)
  local y = 0
  local n
  for n = 2, count do
    local data, line = item.lines[n], self:TipLine(n - 1)
    local right = 0
    Show(line.left, true)
    Show(line.right, data.right ~= nil)
    if data.right then
      right = Fit(line.right, data.right, spec.LINE_SIZE, width * 0.5, data.rightColor) + 12
      Pin(line.right, "TOPRIGHT", page.body, "TOPRIGHT", 0, -y)
    end
    At(line.left, 0, y, nil, nil, page.body)
    y = y + math.max(spec.LINE_SIZE, Wrap(line.left, data.text, spec.LINE_SIZE, width - right, data.color))
      + spec.LINE_GAP
  end
  for n = math.max(1, count), table.getn(self.tipLines) do
    Show(self.tipLines[n].left, false)
    Show(self.tipLines[n].right, false)
  end
  if self.linesKey ~= item.key then
    self.linesKey = item.key
    page:Reset()
  end
  page:Set({}, 1, y)
end

-- The tooltip is read once per picked auction, again while still unknown.
function AH:AuctionItem(auction)
  local key = auction.kind .. auction.key
  local cache = self.tipCache
  if not cache or cache.key ~= key or table.getn(cache.lines) < 2 then
    cache = { key = key, lines = AH.Lines("SetAuctionItem", auction.kind, auction.index),
      link = (Read("GetAuctionItemLink", auction.kind, auction.index)) }
    self.tipCache = cache
  end
  return { key = key, name = auction.name, texture = auction.texture, count = auction.count,
    color = AH.QualityColor(auction.quality), lines = cache.lines,
    sub = auction.level > 1 and L("MOBILE_AUCTION_ITEM_LEVEL", auction.level) or "",
    link = type(cache.link) == "string" and cache.link or nil }
end

function AH:DealRow(n, key, text, copper, color)
  local spec = AH.SPEC
  local row = self.dealRows[n]
  local middle = spec.DEAL_TOP + spec.DEAL_ROW * (n - 0.5)
  local width = self.innerWidth - spec.CARD_PAD * 2
  color = color or Color("cream")
  local label = Fit(row.label, L(key), spec.DEAL_SIZE, width * 0.5, Color("heading"))
  Pin(row.label, "LEFT", self.deal, "TOPLEFT", spec.CARD_PAD, -middle)
  Show(row.value, text ~= nil)
  if text then
    Fit(row.value, text, spec.DEAL_SIZE, width - label - 16, color)
    Pin(row.value, "RIGHT", self.deal, "TOPRIGHT", -spec.CARD_PAD, -middle)
  end
  self:DrawCoins(row.coins, copper, self.deal, self.innerWidth - spec.CARD_PAD, middle, color, true)
end

function AH:DrawDeal(auction)
  local spec = AH.SPEC
  local mine = self.tab == "mine"
  local open = auction ~= nil and not mine
  Show(self.deal, auction ~= nil)
  Show(self.bidRow, open)
  Show(self.bidButton, open)
  Show(self.buyButton, open)
  Show(self.cancelButton, auction ~= nil and mine)
  if not auction then return end

  if mine then
    self:DealRow(1, "MOBILE_AUCTION_HIGH_BIDDER", auction.bidder or L("MOBILE_AUCTION_NOBODY"))
  else
    self:DealRow(1, "MOBILE_AUCTION_SELLER", auction.owner or "...")
  end
  local time, band = AH.TimeLeft(auction, true)
  self:DealRow(2, "MOBILE_AUCTION_TIME_LEFT", time, nil, band == 1 and Color("danger") or nil)
  if auction.bid > 0 then
    self:DealRow(3, "MOBILE_AUCTION_CURRENT_BID", nil, auction.bid, auction.high and Color("done") or nil)
  else
    self:DealRow(3, "MOBILE_AUCTION_STARTING_BID", nil, auction.minBid)
  end
  if auction.buyout > 0 then
    self:DealRow(4, "MOBILE_AUCTION_BUYOUT", nil, auction.buyout)
  else
    self:DealRow(4, "MOBILE_AUCTION_BUYOUT", L("MOBILE_AUCTION_NONE"), nil, Color("muted"))
  end

  local x, y, width, height = self.innerX, self.actionTop, self.innerWidth, spec.ACTION_HEIGHT
  if mine then
    LayFaced(self.cancelButton, x, y, width, height, L("MOBILE_AUCTION_CANCEL_AUCTION"),
      spec.ACTION_SIZE, Color("cream"))
    return
  end
  -- The least accepted bid, offered again whenever the price moves.
  local key = auction.kind .. auction.key .. ":" .. auction.next
  if self.bidKey ~= key then
    self.bidKey = key
    self:SetMoney("Bid", auction.next)
  end
  local half = (width - spec.ACTION_GAP) / 2
  LayFaced(self.bidButton, x, y, half, height, L("MOBILE_AUCTION_BID"), spec.ACTION_SIZE, Color("cream"))
  LayFaced(self.buyButton, x + half + spec.ACTION_GAP, y, half, height, L("MOBILE_AUCTION_BUYOUT"),
    spec.ACTION_SIZE, Color("dark"))
  self:TintDeal(auction)
end

function AH:TintDeal(auction)
  Enable(self.bidButton, AH.BidProblem(auction, self.money.Bid.value) == nil)
  Enable(self.buyButton, AH.BuyProblem(auction) == nil)
end

-- "Trade Goods", "Armor - Cloth".
function AH.Kind(link)
  local id = M.ItemLinkId(link)
  local ok, _, _, _, _, class, sub = pcall(GetItemInfo, id or 0)
  if not ok or type(class) ~= "string" then return "" end
  if type(sub) ~= "string" or sub == "" or sub == class then return class end
  return class .. " - " .. sub
end

function AH:SellItem()
  local info = AH.SellInfo()
  if not info then
    self.placed, self.price = nil, nil
    return nil
  end
  local placed = self.placed or {}
  return { key = "sell" .. (placed.key or info.name), name = info.name, texture = info.texture,
    count = info.count, color = M.merchant.LinkColor(placed.link) or Color("cream"), sub = AH.Kind(placed.link),
    link = placed.link, lines = {}, tip = placed.lines }
end

-- A row's label; for a stack, what `copper` for all of it makes per piece
-- under it (rounded down). `note` stands there when there is no amount.
function AH:DrawSellRow(id, title, copper, count, limit, note)
  local spec, row, y = AH.SPEC, self.sellRows[id], self.rowY[id]
  local amount = copper ~= nil and copper > 0
  local pieces = count > 1 and amount
  if amount then note = nil end
  Squeeze(row.text, title, spec.SELL_LABEL, limit, Color("heading"))
  Pin(row.text, "LEFT", self.root, "TOPLEFT", self.sellX, -((pieces or note) and y - 14 or y))
  Show(row.each, pieces or note ~= nil)
  local wide = self:DrawCoins(row.coins, pieces and math.floor(copper / count) or nil, self.root,
    self.sellX, y + 15, Color("muted"), false, spec.PIECE_SIZE, spec.PIECE_SIZE)
  if not pieces and not note then return end
  local at = pieces and wide + 8 or 0
  Squeeze(row.each, note or L("MOBILE_AUCTION_EACH"), spec.PIECE_SIZE, limit - at, Color("muted"), 15)
  Pin(row.each, "LEFT", self.root, "TOPLEFT", self.sellX + at, -(y + 15))
end

function AH:DrawPrices(count)
  self:DrawSellRow("Start", L("MOBILE_AUCTION_START_PRICE"), self:GetMoney("Start"), count,
    self.sellLabel)
  self:DrawSellRow("Buyout", L("MOBILE_AUCTION_BUYOUT_PRICE"), self:GetMoney("Buyout"), count,
    self.sellLabel, L("MOBILE_AUCTION_OPTIONAL"))
end

-- One price centred on `middle`, smaller when it needs more than `room`,
-- with its word above it.
function AH:DrawGoingPrice(price, copper, word, middle, room)
  local spec = AH.SPEC
  local y = word and 138 or 117
  Show(price.word, copper ~= nil and word ~= nil)
  local size, color = spec.MONEY_SIZE, Color("tabSelected")
  local wide = self:DrawCoins(price.coins, copper, self.going, 0, y, color, false, size, size)
  if not copper then return end
  if wide > room then
    size = math.max(20, math.floor(size * room / wide))
    wide = self:DrawCoins(price.coins, copper, self.going, 0, y, color, false, size, size)
  end
  self:DrawCoins(price.coins, copper, self.going, middle - wide / 2, y, color, false, size, size)
  if not word then return end
  Squeeze(price.word, word, spec.SELL_LABEL, room, Color("muted"))
  Pin(price.word, "CENTER", self.going, "TOPLEFT", middle, -98)
end

-- The cheapest offer, per piece and for as many as are sold here, or how the
-- check stands.
function AH:DrawGoing(count)
  local spec, price, width = AH.SPEC, self.price, self.innerWidth
  local state = price and price.state
  local found = state == "done" and price.cheapest or nil
  Squeeze(self.goingText, L(found and price.yours and "MOBILE_AUCTION_CHEAPEST_YOURS"
    or "MOBILE_AUCTION_CHEAPEST"), spec.SELL_LABEL, width - spec.CARD_PAD * 2, Color("heading"))
  Pin(self.goingText, "CENTER", self.going, "TOPLEFT", width / 2, -35)
  At(self.goingRule, spec.CARD_PAD, 60, width - spec.CARD_PAD * 2, 9, self.going)
  local one, all = self.goingPrices[1], self.goingPrices[2]
  local half = width / 2 - spec.CARD_PAD - 8
  if count > 1 then
    self:DrawGoingPrice(one, found and math.max(1, math.floor(found / count)),
      L("MOBILE_AUCTION_PER_PIECE"), width * 0.27, half)
    self:DrawGoingPrice(all, found, L("MOBILE_AUCTION_YOUR_STACK", count), width * 0.73, half)
  else
    self:DrawGoingPrice(one, nil)
    self:DrawGoingPrice(all, found, nil, width / 2, width - spec.CARD_PAD * 2)
  end
  Show(self.goingNote, not found)
  if found then return end
  local note = "-"
  if state == "checking" then
    note = L("MOBILE_AUCTION_CHECKING", math.min(price.page + 1, price.pages), price.pages)
  elseif state == "failed" then
    note = L("MOBILE_AUCTION_NO_ANSWER")
  elseif state then
    note = L("MOBILE_AUCTION_NONE_ON_SALE")
  end
  Squeeze(self.goingNote, note, spec.SELL_LABEL, width - spec.CARD_PAD * 2, Color("muted"))
  Pin(self.goingNote, "CENTER", self.going, "TOPLEFT", width / 2, -117)
end

function AH:DrawSell(item)
  local spec = AH.SPEC
  Show(self.sell, item ~= nil)
  Show(self.going, item ~= nil)
  Show(self.createButton, item ~= nil)
  if not item then return end
  local inner, room = self.sellX, self.sellRight - self.sellX
  local width = (room - spec.ACTION_GAP * 2) / 3
  Show(self.stackText, item.count > 1)
  if item.count > 1 then
    Squeeze(self.stackText, L("MOBILE_AUCTION_YOUR_STACK", item.count), spec.SELL_LABEL, room,
      Color("cream"))
    Pin(self.stackText, "RIGHT", self.root, "TOPLEFT", self.sellRight, -self.stackY)
  end
  self.sellCount = item.count
  self:DrawPrices(item.count)
  self:DrawGoing(item.count)
  local n
  for n = 1, 3 do
    local on = self.duration == n
    Client.SetMobileJournalSlicesFamily(self.hours[n].slices, on and "Tab_Selected" or "Tab_Normal")
    LayFaced(self.hours[n], inner + (n - 1) * (width + spec.ACTION_GAP),
      self.rowY.Hours - spec.MONEY_FIELD / 2, width,
      spec.MONEY_FIELD, L("MOBILE_AUCTION_HOURS", DURATIONS[n] / 60), spec.TEXT,
      on and Color("tabSelected") or Color("muted"))
  end
  Fit(self.depositText, L("MOBILE_AUCTION_DEPOSIT"), spec.SELL_LABEL, room * 0.5, Color("heading"))
  Pin(self.depositText, "LEFT", self.root, "TOPLEFT", inner, -self.rowY.Deposit)
  local deposit = self:Deposit()
  self:DrawCoins(self.depositCoins, deposit, self.root, inner + room, self.rowY.Deposit,
    deposit > AH.Purse() and Color("failed") or Color("cream"), true)
  LayFaced(self.createButton, self.innerX, self.actionTop, self.innerWidth, spec.ACTION_HEIGHT,
    L("MOBILE_AUCTION_CREATE"), spec.ACTION_SIZE, Color("dark"))
  Enable(self.createButton, self:SellProblem() == nil)
end

-- Refresh ----------------------------------------------------------------------------

function AH:Refresh()
  if not self.shown or not self.root then return end
  self.dirty = false
  self:UpdateScale()
  self:DrawHeader()
  self:DrawTabs()
  local spec = AH.SPEC
  local kind = AH.KIND[self.tab]
  Show(self.filters, self.tab == "browse")
  Show(self.sorts, kind ~= nil)
  Show(self.sellHint, kind == nil)
  if self.tab == "browse" then self:DrawFilters() end
  local full = self.actionTop + spec.ACTION_HEIGHT

  if not kind then
    self.picked = nil
    Fit(self.sellHint, L("MOBILE_AUCTION_PICK_ITEM"), spec.DEAL_SIZE, self.listWidth, Color("heading"))
    At(self.sellHint, self.listX + 8, spec.SORT_TOP + 10)
    local item = self:SellItem()
    self:DrawBags(self:ReadBags())
    self:DrawDeal(nil)
    if item then self:LaySell(item.count > 1) end
    self:DrawCard(item, item and AH.SellCardBottom() or full, "MOBILE_AUCTION_PICK_ITEM")
    self:DrawSell(item)
    return
  end

  local auctions = {}
  if kind ~= "list" or self.searched then auctions = AH.ReadAuctions(kind) end
  local picked
  local n
  for n = 1, table.getn(auctions) do
    if auctions[n].key == self.selected[kind] then picked = auctions[n] end
  end
  if not picked then self.selected[kind] = nil end
  self.picked = picked
  self:DrawSorts(kind)
  self:DrawAuctions(kind, auctions)
  self:DrawSell(nil)
  self:DrawDeal(picked)
  self:DrawCard(picked and self:AuctionItem(picked) or nil,
    picked and self.dealTop - spec.PANEL_GAP or full, "MOBILE_AUCTION_PICK_AUCTION")
end

-- Menus ------------------------------------------------------------------------------

-- What is open over the window takes every tap, and the controller stays in
-- it (windowpad.lua uuiPadBlock).
function AH:Block(on, dark)
  Show(self.catcher, on)
  self.left.uuiPadBlock, self.right.uuiPadBlock = on or nil, on or nil
  if on then Paint(self.shade, { 0, 0, 0, dark and 0.6 or 0.01 }) end
end

function AH:CloseOver()
  self.question, self.menuOpen = nil, nil
  self:Block(false)
  Client.HideObject(self.menu)
  Client.HideObject(self.ask)
end

function AH:MenuRow(n)
  local row = self.menuRows[n]
  if row then return row end
  row = Button("MenuRow" .. n, self.menu, "pick")
  if not row then return nil end
  row.check = Client.AddMobileJournalArt(row, "OVERLAY", "Status_Green_Check")
  row.label = Label(row)
  self.menuRows[n] = row
  return row
end

-- entries: { text, on, color, run }, under the filter row from design `x`, in
-- as many columns as the screen's height asks for.
function AH:OpenMenu(x, entries)
  local spec, journal = AH.SPEC, Client.MOBILE_JOURNAL
  local y = spec.ROW1 + spec.FIELD + spec.MENU_GAP
  local count = table.getn(entries)
  local fits = math.max(1, math.floor((self.H - y - journal.PANEL_BOTTOM - spec.MENU_PAD * 2) / spec.MENU_ROW))
  local columns = math.ceil(count / fits)
  local rows = math.ceil(count / columns)
  local width = spec.MENU_WIDTH * columns + spec.MENU_PAD * 2
  x = math.max(journal.MARGIN, math.min(x, self.W - journal.MARGIN - width))
  At(self.menu, x, y, width, spec.MENU_ROW * rows + spec.MENU_PAD * 2)
  Client.LayMobileJournalFrame(self.menuFrame, self.menu, S(journal.FRAME_UNIT))
  local n
  for n = 1, math.max(count, table.getn(self.menuRows)) do
    local entry = entries[n]
    local row = entry and self:MenuRow(n) or self.menuRows[n]
    if row and entry then
      local column = math.floor((n - 1) / rows)
      At(row, spec.MENU_PAD + column * spec.MENU_WIDTH, spec.MENU_PAD + (n - 1 - column * rows) * spec.MENU_ROW,
        spec.MENU_WIDTH, spec.MENU_ROW, self.menu)
      row.uuiSubject = entry
      Show(row.check, entry.on and true or false)
      if entry.on then
        Pin(row.check, "LEFT", row, "LEFT", 8, 0)
        Client.SetObjectSize(row.check, S(spec.MENU_CHECK), S(spec.MENU_CHECK * 46 / 53))
      end
      Squeeze(row.label, entry.text, spec.TEXT + 2, spec.MENU_WIDTH - spec.MENU_CHECK - 30,
        entry.color or Color(entry.on and "tabSelected" or "cream"))
      Pin(row.label, "LEFT", row, "LEFT", spec.MENU_CHECK + 20, 0)
    end
    if row then Show(row, entry ~= nil) end
  end
  self.menuOpen = true
  self:Block(true)
  Client.ShowObject(self.menu)
end

-- A filter was picked: the list follows at once, from its first page.
function AH:PickFilter()
  self:CloseOver()
  self:Want(0)
  self:Refresh()
end

function AH:PickCategory(class, sub, slot)
  local f = self.filter
  f.class, f.sub, f.slot = class, sub, slot
  self:PickFilter()
end

-- One level of the categories: the classes, a class's subclasses or (armour)
-- a subclass's slots. An entry with a level below opens it; its first entry
-- takes the level as it is.
function AH:CategoryMenu(class, sub)
  local f = self.filter
  local entries, names = {}, nil
  if class then
    table.insert(entries, { text = "<  " .. L("MOBILE_AUCTION_BACK"), color = Color("heading"),
      run = function() AH:CategoryMenu(sub and class or nil) end })
    table.insert(entries, { text = L("MOBILE_AUCTION_ALL_OF", AH.ClassName(class, sub)),
      on = f.class == class and f.sub == sub and not f.slot,
      run = function() AH:PickCategory(class, sub) end })
  else
    table.insert(entries, { text = L("MOBILE_AUCTION_ALL_CATEGORIES"), on = f.class == nil,
      run = function() AH:PickCategory() end })
  end
  if sub then
    names = { M.CallGlobal("GetAuctionInvTypes", class, sub) }
  elseif class then
    names = { M.CallGlobal("GetAuctionItemSubClasses", class) }
  else
    names = { M.CallGlobal("GetAuctionItemClasses") }
  end
  local n
  for n = 2, names[1] and table.getn(names) or 0 do
    local index, text = n - 1, names[n]
    -- The client lists a few dead subclasses, marked so in English.
    if type(text) == "string" and not string.find(text, "OBSOLETE", 1, true) then
      if sub then
        table.insert(entries, { text = AH.SlotWord(text),
          on = f.class == class and f.sub == sub and f.slot == index,
          run = function() AH:PickCategory(class, sub, index) end })
      elseif class then
        table.insert(entries, { text = text, on = f.class == class and f.sub == index,
          run = function() AH:OpenLevel("GetAuctionInvTypes", class, index) end })
      else
        table.insert(entries, { text = text, on = f.class == index,
          run = function() AH:OpenLevel("GetAuctionItemSubClasses", index) end })
      end
    end
  end
  self:OpenMenu(self.categoryX, entries)
end

-- The menu's next level when the client has more than one entry there.
function AH:OpenLevel(reader, class, sub)
  local below = { M.CallGlobal(reader, class, sub) }
  if below[1] and below[3] and (not sub or class == ARMOR_CLASS) then
    self:CategoryMenu(class, sub)
  else
    self:PickCategory(class, sub)
  end
end

function AH:QualityMenu()
  local entries = {}
  local quality
  for quality = -1, 5 do
    local value = quality
    table.insert(entries, { text = AH.QualityName(value), on = self.filter.quality == value,
      color = value >= 0 and AH.QualityColor(value) or nil,
      run = function()
        AH.filter.quality = value
        AH:PickFilter()
      end })
  end
  self:OpenMenu(self.qualityX, entries)
end

-- The question --------------------------------------------------------------------------

-- Asked in the window itself: the client's popups lie under it.
function AH:Ask(text, copper, run)
  local spec = AH.SPEC
  local x, y = (self.W - spec.ASK_WIDTH) / 2, (self.H - spec.ASK_HEIGHT) / 2
  At(self.ask, x, y, spec.ASK_WIDTH, spec.ASK_HEIGHT)
  Client.LayMobileJournalFrame(self.askFrame, self.ask, S(Client.MOBILE_JOURNAL.FRAME_UNIT))
  local room = spec.ASK_WIDTH - spec.ASK_PAD * 2
  pcall(self.askText.SetJustifyH, self.askText, "CENTER")
  Wrap(self.askText, text, spec.ASK_SIZE, room, Color("cream"))
  Pin(self.askText, "TOP", self.ask, "TOP", 0, -spec.ASK_PAD)
  -- Drawn once for its width, then centred with it.
  local middle = spec.ASK_HEIGHT - spec.ASK_PAD - spec.ASK_BUTTON - 44
  local width = self:DrawCoins(self.askCoins, copper, self.ask, 0, middle, Color("tabSelected"), false, 34, 36)
  self:DrawCoins(self.askCoins, copper, self.ask, (spec.ASK_WIDTH - width) / 2, middle,
    Color("tabSelected"), false, 34, 36)
  local half = (room - spec.ACTION_GAP) / 2
  local top = y + spec.ASK_HEIGHT - spec.ASK_PAD + 8 - spec.ASK_BUTTON
  LayFaced(self.askNo, x + spec.ASK_PAD, top, half, spec.ASK_BUTTON, L("MOBILE_AUCTION_NO"), 30, Color("cream"))
  LayFaced(self.askYes, x + spec.ASK_PAD + half + spec.ACTION_GAP, top, half, spec.ASK_BUTTON,
    L("MOBILE_AUCTION_YES"), 30, Color("dark"))
  self.question = run
  self:Block(true, true)
  Client.ShowObject(self.ask)
end

-- Actions ----------------------------------------------------------------------------

function AH:Explain(problem)
  self:Notice(L(problem), Color("failed"))
end

-- The auction a question was about, unless its price moved meanwhile.
function AH:Same(asked)
  local now = AH.Find(asked.kind, asked.key)
  if now and now.next == asked.next and now.bid == asked.bid then return now end
  self:Explain("MOBILE_AUCTION_ERR_CHANGED")
  return nil
end

function AH:Act(name, a, b, c)
  self.actedAt = GetTime()
  local ok, err = M.CallGlobal(name, a, b, c)
  if not ok then AH.Fail(err or name) end
end

function AH:Bid(buyout)
  local auction = self.picked
  if not auction then return end
  local amount = buyout and auction.buyout or self:GetMoney("Bid")
  -- A bid at or over the buyout is a buyout: it costs no more than that.
  if auction.buyout > 0 and amount >= auction.buyout then
    buyout, amount = true, auction.buyout
  end
  local problem
  if buyout then problem = AH.BuyProblem(auction) else problem = AH.BidProblem(auction, amount) end
  if problem then
    self:Explain(problem)
    return
  end
  local name = auction.name .. (auction.count > 1 and " x" .. auction.count or "")
  self:Ask(L(buyout and "MOBILE_AUCTION_CONFIRM_BUYOUT" or "MOBILE_AUCTION_CONFIRM_BID", name), amount,
    function()
      local now = AH:Same(auction)
      if now then AH:Act("PlaceAuctionBid", now.kind, now.index, amount) end
    end)
end

function AH:CancelAuction()
  local auction = self.picked
  if not auction then return end
  -- With a bid on it the house keeps its cut of that bid.
  local cost
  if auction.bid > 0 then
    cost = math.floor(auction.bid * Number((Read("GetAuctionHouseDepositRate"))) / 100)
    if cost <= 0 then cost = nil end
  end
  self:Ask(L(cost and "MOBILE_AUCTION_CONFIRM_CANCEL_BID" or "MOBILE_AUCTION_CONFIRM_CANCEL", auction.name),
    cost, function()
      local now = AH:Same(auction)
      if now then AH:Act("CancelAuction", now.index) end
    end)
end

function AH:Create()
  local problem = self:SellProblem()
  if problem then
    self:Explain(problem)
    return
  end
  self:Act("StartAuction", self:GetMoney("Start"), self:GetMoney("Buyout"), DURATIONS[self.duration])
end

-- The first tap on a column sorts it upwards, the next ones turn it round.
function AH:SortBy(id)
  local kind = AH.KIND[self.tab]
  -- A sort fires the same event as an answer: not while one is awaited.
  if not kind or (kind == "list" and self.asked) then return end
  Read("SortAuctionItems", kind, id)
  if self.sort[kind] ~= id and Truthy((Read("IsAuctionSortReversed", kind, id))) then
    Read("SortAuctionItems", kind, id)
  end
  self.sort[kind] = id
  self.list:Reset(kind)
end

function AH:SetTab(id)
  if self.tab == id then return end
  self.tab = id
  self.list.scroller:Stop()
  if id == "bids" then
    Read("GetBidderAuctionItems")
  elseif id == "mine" then
    Read("GetOwnerAuctionItems")
  elseif id == "browse" then
    -- Its list went to a price check: asked for again, as it was.
    if self.wanted and self.wanted.check then self.wanted = nil end
    if self.taken and self.answer then self:WantPage(self.answer.page) end
  elseif self.price and self.price.state == "checking" and not (self.asked and self.asked.check) then
    self:AskPrice()
  end
end

-- The worn item beside the card; a second tap closes it.
function AH:Compare()
  local panel, item = M.compare and M.compare.panel, self.item
  if not panel or not item or not item.link then return end
  local showing = self.comparing == item.key and panel.host ~= nil
  self:HideCompare()
  if showing then return end
  panel.Show(self.card, item.link, item.tip or item.lines, false)
  self.comparing = item.key
end

function AH:HideCompare()
  if not self.comparing then return end
  self.comparing = nil
  M.compare.panel.Hide()
end

function AH:RowStep()
  local spec = AH.SPEC
  return self.tab == "sell" and spec.CELL + spec.CELL_GAP or spec.ROW_HEIGHT + spec.ROW_GAP
end

-- The controller's LT / RT (windowpad.lua WP.SwitchPanel): where it lands on
-- the right panel, or on the left the row or bag item shown there.
function AH:PadPanel(right)
  if right then
    if self.tab == "sell" then
      local gold = self.money.Start.boxes[1]
      return gold and gold.box
    end
    if self.tab == "mine" then return self.cancelButton end
    return self.bidButton
  end
  local shown = self.picked
  if self.tab == "sell" then shown = self.placed end
  if not shown then return nil end
  local index, row
  for index, row in pairs(self.list.used) do
    if row.uuiSubject and row.uuiSubject.key == shown.key then return row end
  end
  return nil
end

-- The controller's right from an auction's row to the picked one's button, and
-- left back to that row (windowpad.lua WP.Move): the nearest element that way
-- is a page or sort button.
function AH:PadStep(focus, dir)
  if not self.picked or not focus then return nil end
  if dir == "DR" and focus.uuiAction == "auction" then return self:PadPanel(true) end
  local gold = self.money.Bid.boxes[1]
  if dir == "DL" and (focus == self.bidButton or focus == self.cancelButton
      or (gold and focus == gold.box)) then
    return self:PadPanel(false)
  end
  return nil
end

-- Taps after which the window is drawn again.
AH.ACTIONS = {
  tab = function(self, subject) self:SetTab(subject) end,
  search = function(self) if not self:Searching() then self:Want(0) end end,
  usable = function(self)
    self.filter.usable = not self.filter.usable
    self:Want(0)
  end,
  page = function(self, step)
    if not self.searched or self:Searching() then return end
    local page = self.answer.page + step
    if page >= 0 and page < AH.Pages() then self:WantPage(page) end
  end,
  sort = function(self, id) self:SortBy(id) end,
  auction = function(self, auction)
    if not self.list:TapBlocked() then self.selected[auction.kind] = auction.key end
  end,
  item = function(self, entry)
    if not self.list:TapBlocked() then self:PlaceItem(entry) end
  end,
  duration = function(self, n) self.duration = n end,
  create = function(self) self:Create() end,
}
-- Those that open something over it, or move what is there.
AH.OPENERS = {
  category = function(self) self:CategoryMenu() end,
  quality = function(self) self:QualityMenu() end,
  bid = function(self) self:Bid(false) end,
  buyout = function(self) self:Bid(true) end,
  cancelauction = function(self) self:CancelAuction() end,
  compare = function(self) self:Compare() end,
  prev = function(self) self.list:Glide(-self:RowStep()) end,
  next = function(self) self.list:Glide(self:RowStep()) end,
  close = function(self) self:Leave() end,
}

function AH:OnTap(button)
  local action = button and button.uuiAction
  if not action or not self.shown then return end
  local subject = button.uuiSubject
  if self.question or self.menuOpen then
    local run
    if action == "pick" and self.menuOpen then
      run = subject and subject.run
    elseif action == "confirm" then
      run = self.question
      self:CloseOver()
    elseif action == "menuclose" or action == "dismiss" or action == "close" then
      -- The controller's B lands on the window's close: what is open goes first.
      self:CloseOver()
    end
    if run then run() end
    return
  end
  if action ~= "compare" then self:HideCompare() end
  if AH.OPENERS[action] then
    AH.OPENERS[action](self, subject)
  elseif AH.ACTIONS[action] then
    AH.ACTIONS[action](self, subject)
    self:Refresh()
  end
end

-- The client's window ------------------------------------------------------------------

-- The client's tabs get their page number when first opened, which never
-- happens behind this window; their list updates then raised an error on it
-- (AuctionFrameAuctions, MuMu 2026-12-12).
function AH.PageClientTabs()
  local names = { "AuctionFrameBrowse", "AuctionFrameBid", "AuctionFrameAuctions" }
  local i
  for i = 1, 3 do
    local tab = M.G(names[i])
    if tab and tab.page == nil then tab.page = 0 end
  end
end

-- Asked again each tick: the client may lay out its window after the event.
function AH.Conceal(concealed)
  local frame = M.G("AuctionFrame")
  if not frame then return end
  if concealed then
    if not AH.nativeAlpha then
      local ok, alpha = pcall(frame.GetAlpha, frame)
      AH.nativeAlpha = ok and tonumber(alpha) or 1
      AH.nativePoints = M.merchant.ReadPoints(frame)
      frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
      AH.PageClientTabs()
    end
    pcall(frame.SetAlpha, frame, 0)
    local ok, left = pcall(frame.GetLeft, frame)
    if ok and tonumber(left) and left >= (tonumber(UIParent:GetWidth()) or 0) then return end
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPRIGHT", 1000, 0)
  elseif AH.nativeAlpha then
    frame.uuiScreenGuardOff = nil
    pcall(frame.SetAlpha, frame, AH.nativeAlpha)
    local points = AH.nativePoints
    AH.nativeAlpha, AH.nativePoints = nil, nil
    if table.getn(points) == 0 then return end
    pcall(frame.ClearAllPoints, frame)
    local i
    for i = 1, table.getn(points) do
      local p = points[i]
      pcall(frame.SetPoint, frame, p[1], p[2] or UIParent, p[3], p[4], p[5])
    end
  end
end

-- Open and close ---------------------------------------------------------------------

function AH:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    self.why = not ok and tostring(built) or "not built"
    if self.root then Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function AH:DrawPortrait()
  if not self.portrait then return end
  if type(SetPortraitTexture) == "function" and pcall(SetPortraitTexture, self.portrait, "npc") then return end
  pcall(self.portrait.SetTexture, self.portrait,
    "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\interact-buy")
end

-- The filters and typed texts are kept from the last visit.
function AH:Open()
  if not self:EnsureBuilt() then return false end
  if not self.shown then
    self.opens = self.opens + 1
    self.shown = true
    self.tab = "browse"
    self.selected, self.sort, self.bound = {}, {}, {}
    self.searched, self.wanted, self.asked, self.answer = false, nil, nil, nil
    self.taken, self.price, self.prices = false, nil, {}
    self.picked, self.placed, self.bidKey, self.notice, self.tipCache = nil, nil, nil, nil, nil
    self.list.offsets = {}
    self.list:Reset()
    self:CloseOver()
    Client.ShowObject(self.root)
    Client.RaiseMobileJournal(self.root)
    Read("GetBidderAuctionItems")
    Read("GetOwnerAuctionItems")
  end
  AH.Conceal(true)
  self:DrawPortrait()
  local ok, err = pcall(self.Refresh, self)
  if not ok then self.why = tostring(err) end
  return ok
end

function AH:Close()
  if not self.shown then return end
  self.shown = false
  self:HideCompare()
  self:CloseOver()
  pcall(self.searchBox.ClearFocus, self.searchBox)
  pcall(self.lowBox.ClearFocus, self.lowBox)
  pcall(self.highBox.ClearFocus, self.highBox)
  local id, set, n
  for id, set in pairs(self.money) do
    for n = 1, 3 do
      local part = set.boxes[n]
      if part then pcall(part.box.ClearFocus, part.box) end
    end
  end
  Client.HideObject(self.root)
end

-- Closed by the player: the item goes back before the client hears of it.
function AH:Leave()
  self:TakeBack()
  self:Close()
  Read("CloseAuctionHouse")
end

-- Updates ----------------------------------------------------------------------------

function AH:Tick()
  if self.wanted then self:SendWanted() end
  if self.asked and GetTime() - self.askedAt > ANSWER_WAIT then
    local lost = self.asked.check
    self.asked = nil
    if lost then self:PriceLost(lost) end
    self.dirty = true
  end
  if self.notice and GetTime() >= self.notice.till then self:DrawNotice() end
  if self.tab == "browse" then
    AH.Digits(self.lowBox, 2)
    AH.Digits(self.highBox, 2)
    local typed = Typed(self.searchBox) ~= ""
    if typed ~= self.typed then
      self.typed = typed
      Show(self.searchHint, not typed)
    end
    if self:Searching() ~= self.drawnBusy then self.dirty = true end
  end
  if self.tab == "sell" then
    local start, buyout = self:PollMoney("Start"), self:PollMoney("Buyout")
    if start or buyout then
      Enable(self.createButton, self:SellProblem() == nil)
      if self.placed and self.sellLaid then self:DrawPrices(self.sellCount or 1) end
    end
  elseif self.picked and self:PollMoney("Bid") then
    self:TintDeal(self.picked)
  end
  if self.dirty then self:Refresh() end
end

AH.LISTS = { AUCTION_ITEM_LIST_UPDATE = "browse", AUCTION_BIDDER_LIST_UPDATE = "bids",
  AUCTION_OWNED_LIST_UPDATE = "mine" }

function AH.OnEvent(name, a1)
  if name == "AUCTION_HOUSE_SHOW" then
    local ok, opened = pcall(AH.Open, AH)
    if not ok or not opened then
      -- The client's own window takes over: the auction house stays open.
      local why = not ok and opened or AH.why
      pcall(AH.Close, AH)
      if AH.root then Client.HideObject(AH.root) end
      AH.Conceal(false)
      AH.Fail(why)
    end
  elseif name == "AUCTION_HOUSE_CLOSED" then
    AH:Close()
    AH.Conceal(false)
  elseif not AH.shown then
    return
  elseif name == "UI_ERROR_MESSAGE" then
    -- The client's own line is drawn under the window.
    AH:Notice(a1, Color("failed"))
  elseif name == "CHAT_MSG_SYSTEM" then
    -- What the server answers to an action.
    if AH.actedAt and GetTime() - AH.actedAt < 3 then AH:Notice(a1, Color("done")) end
  elseif AH.LISTS[name] then
    if name == "AUCTION_ITEM_LIST_UPDATE" then AH:Answered() end
    if AH.LISTS[name] == AH.tab then AH.dirty = true end
  elseif name == "BAG_UPDATE" or name == "NEW_AUCTION_UPDATE" then
    if AH.tab == "sell" then AH.dirty = true end
  else
    AH.dirty = true
  end
end

AH.driver = CreateFrame("Frame")
AH.driver:RegisterEvent("AUCTION_HOUSE_SHOW")
AH.driver:RegisterEvent("AUCTION_HOUSE_CLOSED")
AH.driver:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
AH.driver:RegisterEvent("AUCTION_BIDDER_LIST_UPDATE")
AH.driver:RegisterEvent("AUCTION_OWNED_LIST_UPDATE")
AH.driver:RegisterEvent("NEW_AUCTION_UPDATE")
AH.driver:RegisterEvent("BAG_UPDATE")
AH.driver:RegisterEvent("PLAYER_MONEY")
AH.driver:RegisterEvent("UI_ERROR_MESSAGE")
AH.driver:RegisterEvent("CHAT_MSG_SYSTEM")
AH.driver:SetScript("OnEvent", function(_, name, a1)
  name = name or event
  if a1 == nil then a1 = arg1 end
  local ok, err = pcall(AH.OnEvent, name, a1)
  if not ok then AH.Fail(err) end
end)
AH.driver:SetScript("OnUpdate", function()
  if not AH.shown then return end
  AH.Conceal(true)
  local ok, err = true, nil
  -- A finger on a menu or question must not scroll what lies under it.
  if not AH.menuOpen and not AH.question then
    ok, err = pcall(AH.list.Step, AH.list)
    if ok and AH.tipPage.max > 0 then ok, err = pcall(AH.tipPage.Step, AH.tipPage) end
  end
  if not ok then AH.Fail(err) end
  local now = GetTime()
  if now - (AH.driver.last or 0) < TICK then return end
  AH.driver.last = now
  ok, err = pcall(AH.Tick, AH)
  if not ok then AH.Fail(err) end
end)
