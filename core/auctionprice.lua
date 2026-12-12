-- unrealUI :: core/auctionprice.lua
--
-- The cheapest auction house buyout seen for each item, kept between sessions
-- and shown under the vendor price (user request 2026-12-12): the bag item
-- card on mobile (mobile/bagsdetail.lua), the item tooltip on desktop
-- (modules/itemprice.lua).
--
-- Every page of auctions the client receives is read, whoever asked for it.
-- A cheaper offer always replaces the saved price. A dearer one does so only
-- once the saved price is a day old, since no auction lasts longer, or when
-- every offer was checked (Set; mobile/auction.lua's price check).
--
-- Saved in UnrealUIPriceDB.auction["realm faction"], the item table the
-- vendor prices are in: price[key] in hundredths of a copper per piece (whole
-- numbers: a stack's price rarely divides evenly), at[key] its Unix time. The
-- key is the item id, or "id:suffix" for an item "of the Bear".
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end
local U = UnrealUI

local AP = {
  DAY = 86400,
  KEEP = 90,       -- days without a new sighting before a price is forgotten
  WAIT = 0.3,      -- the list event comes several times per page
}
U.auctionPrice = AP

function AP.Text(name, arg)
  local fn = U.G(name)
  if not fn then return nil end
  local ok, value = pcall(fn, arg)
  if ok and type(value) == "string" and value ~= "" then return value end
  return nil
end

function AP.Now()
  local fn = U.G("time")
  if not fn then return 0 end
  local ok, value = pcall(fn)
  return ok and tonumber(value) or 0
end

function AP.Key(link)
  if type(link) ~= "string" then return nil end
  local _, _, id, suffix = string.find(link, "item:(%d+):?%-?%d*:?(%-?%d*)")
  id = tonumber(id)
  if not id then return nil end
  suffix = tonumber(suffix)
  if suffix and suffix ~= 0 then return id .. ":" .. suffix end
  return id
end

function AP.Prune(book)
  local oldest = AP.Now() - AP.KEEP * AP.DAY
  local key, value
  for key, value in pairs(book.price) do
    local at = tonumber(book.at[key])
    if not tonumber(value) or value <= 0 or not at or at < oldest then book.price[key] = nil end
  end
  for key in pairs(book.at) do
    if not book.price[key] then book.at[key] = nil end
  end
end

-- This realm and faction's prices, nil until the player's are known.
function AP.Book()
  if AP.book then return AP.book end
  local realm, faction = AP.Text("GetRealmName"), AP.Text("UnitFactionGroup", "player")
  if not realm or not faction then return nil end
  local db = U.G("UnrealUIPriceDB")
  if type(db) ~= "table" then
    U.SetG("UnrealUIPriceDB", { version = 1 })
    db = U.G("UnrealUIPriceDB")
    if type(db) ~= "table" then return nil end
  end
  if type(db.auction) ~= "table" then db.auction = {} end
  local name = realm .. " " .. faction
  local book = db.auction[name]
  if type(book) ~= "table" then
    book = {}
    db.auction[name] = book
  end
  if type(book.price) ~= "table" then book.price = {} end
  if type(book.at) ~= "table" then book.at = {} end
  AP.Prune(book)
  AP.book = book
  return book
end

-- `certain`: the cheapest of every offer there is.
function AP.Save(link, buyout, count, certain)
  local key, book = AP.Key(link), AP.Book()
  buyout, count = tonumber(buyout) or 0, math.max(1, tonumber(count) or 1)
  if not key or not book or buyout <= 0 then return end
  local unit, now = math.max(1, math.floor(buyout * 100 / count + 0.5)), AP.Now()
  local saved = book.price[key]
  if saved and unit > saved and not certain and now - (book.at[key] or 0) < AP.DAY then return end
  book.price[key], book.at[key] = unit, now
end

-- What `count` pieces go for at the cheapest price seen, in copper, or nil.
function AP.Get(link, count)
  local key, book = AP.Key(link), AP.Book()
  local unit = key and book and book.price[key]
  if not unit then return nil end
  return math.max(1, math.floor(unit * math.max(1, tonumber(count) or 1) / 100 + 0.5))
end

function AP.Read()
  local info, link, total = U.G("GetAuctionItemInfo"), U.G("GetAuctionItemLink"), U.G("GetNumAuctionItems")
  if not info or not link or not total then return end
  local ok, shown = pcall(total, "list")
  shown = ok and tonumber(shown) or 0
  local i
  for i = 1, shown do
    local read, name, _, count, _, _, _, _, _, buyout = pcall(info, "list", i)
    if read and name and (tonumber(buyout) or 0) > 0 then
      local linked, item = pcall(link, "list", i)
      if linked then AP.Save(item, buyout, count) end
    end
  end
end

-- Hidden, so without an OnUpdate, except right after a list event.
AP.driver = CreateFrame("Frame")
AP.driver:Hide()
AP.driver:SetScript("OnEvent", function()
  AP.due = GetTime() + AP.WAIT
  AP.driver:Show()
end)
AP.driver:SetScript("OnUpdate", function()
  if GetTime() < AP.due then return end
  AP.driver:Hide()
  AP.Read()
end)
AP.driver:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
