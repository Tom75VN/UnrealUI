-- unrealUI :: mobile/auctiondiag.lua
-- Temporary: records the client's auction events, calls and results into
-- UnrealUIDiagDB.auction. Remove once mobile/auction.lua is verified.

if not UnrealUIMobile then return end
local M = UnrealUIMobile
local AD = { log = {}, calls = {} }

local function Pack(...)
  local out = { n = arg and arg.n or select("#", ...) }
  local list = arg or { ... }
  local i
  for i = 1, out.n do out[i] = type(list[i]) .. ":" .. tostring(list[i]) end
  return out
end

local function Try(name, ...)
  local fn = M.G(name)
  if type(fn) ~= "function" then return { "missing" } end
  return Pack(pcall(fn, ...))
end

local function Save()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.auction = AD
end

local function Wrap(name)
  local original = M.G(name)
  if type(original) ~= "function" or AD.calls[name] then return end
  AD.calls[name] = {}
  UnrealUI.SetG(name, function(...)
    if table.getn(AD.calls[name]) < 25 then table.insert(AD.calls[name], Pack(...)) end
    return original(...)
  end)
end

local function Shape(name)
  local f = M.G(name)
  if not f then return "none" end
  local out = {}
  local methods = { "IsShown", "GetAlpha", "GetFrameStrata", "GetWidth", "GetHeight", "GetLeft",
    "GetTop", "GetScale", "GetNumPoints" }
  local i
  for i = 1, table.getn(methods) do
    local ok, v = pcall(f[methods[i]], f)
    out[methods[i]] = tostring(ok and v)
  end
  local ok, p = pcall(f.GetParent, f)
  if ok and p then out.parent = tostring(p:GetName()) end
  return out
end

local function Globals()
  local names, count = {}, 0
  local env = _G or getfenv(0)
  local k, v
  for k, v in pairs(env) do
    if type(k) == "string" and (string.find(k, "Auction") or string.find(k, "^AUCTION")
        or string.find(k, "^BUYOUT") or string.find(k, "^BID")) and count < 900 then
      count = count + 1
      names[k] = type(v) == "string" and v or type(v)
    end
  end
  AD.globals = names
end

local function Static()
  AD.frame = Shape("AuctionFrame")
  AD.classes = Try("GetAuctionItemClasses")
  AD.sub, AD.inv = {}, {}
  local i
  for i = 1, 11 do
    AD.sub[i] = Try("GetAuctionItemSubClasses", i)
    AD.inv[i] = Try("GetAuctionInvTypes", i, 1)
  end
  Globals()
end

local function Sell()
  AD.sell = { before = Try("GetAuctionSellItemInfo"), tries = {} }
  local bag, slot
  for bag = 0, 4 do
    for slot = 1, M.ContainerSlotCount(bag) do
      if table.getn(AD.sell.tries) < 12 and M.ContainerSlotHasItem(bag, slot) and not M.CursorHasItem() then
        M.PickupContainerSlot(bag, slot)
        local one = { link = M.ContainerSlotLink(bag, slot) }
        one.click = Try("ClickAuctionSellItemButton")
        one.cursor = M.CursorHasItem()
        one.info = Try("GetAuctionSellItemInfo")
        one.d120 = Try("CalculateAuctionDeposit", 120)
        one.d480 = Try("CalculateAuctionDeposit", 480)
        one.d7200 = Try("CalculateAuctionDeposit", 7200)
        one.d28800 = Try("CalculateAuctionDeposit", 28800)
        local _, _, locked = M.ContainerSlotInfo(bag, slot)
        one.locked = tostring(locked)
        table.insert(AD.sell.tries, one)
        if not one.cursor then
          M.CallGlobal("ClickAuctionSellItemButton")
          one.back = M.CursorHasItem()
        end
        M.CallGlobal("ClearCursor")
      end
    end
  end
end

local function Lists(kind)
  local out = { count = Try("GetNumAuctionItems", kind), rows = {} }
  local i
  for i = 1, 6 do
    out.rows[i] = { info = Try("GetAuctionItemInfo", kind, i), link = Try("GetAuctionItemLink", kind, i),
      left = Try("GetAuctionItemTimeLeft", kind, i) }
  end
  return out
end

local frame = CreateFrame("Frame")
pcall(frame.RegisterAllEvents, frame)
frame:SetScript("OnEvent", function(_, name)
  name = name or event
  if type(name) ~= "string" or not string.find(name, "AUCTION") then return end
  if table.getn(AD.log) < 120 then
    table.insert(AD.log, string.format("%.2f %s %s %s can=%s", GetTime(), name, tostring(arg1),
      tostring(arg2), tostring(CanSendAuctionQuery and CanSendAuctionQuery())))
  end
  Save()
  if name == "AUCTION_HOUSE_SHOW" then
    Wrap("QueryAuctionItems")
    Wrap("SortAuctionItems")
    Wrap("GetOwnerAuctionItems")
    Wrap("GetBidderAuctionItems")
    Wrap("SetSelectedAuctionItem")
    Wrap("CalculateAuctionDeposit")
    Wrap("CloseAuctionHouse")
    M.RegisterUpdate("auctiondiag", 1.5, function()
      M.UnregisterUpdate("auctiondiag")
      local ok, err = pcall(Static)
      if not ok then AD.staticError = tostring(err) end
      ok, err = pcall(Sell)
      if not ok then AD.sellError = tostring(err) end
    end)
  elseif name == "AUCTION_ITEM_LIST_UPDATE" then
    AD.list = Lists("list")
  elseif name == "AUCTION_BIDDER_LIST_UPDATE" then
    AD.bidder = Lists("bidder")
  elseif name == "AUCTION_OWNED_LIST_UPDATE" then
    AD.owner = Lists("owner")
  end
end)
