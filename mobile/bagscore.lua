-- unrealUI :: mobile/bagscore.lua
--
-- Mobile client: the client access the mobile bag (bags.lua, bagsdetail.lua)
-- and the shared item engines need. core/itemsortdata.lua, itemcategory.lua,
-- itemsort.lua, itemstack.lua and pricedata.lua load on both clients and take
-- UnrealUIMobile as their host here, so the functions below carry the names
-- those files call. Keep in step with core/compat.lua, the main bank pane's
-- special size and write route included (mobile/bank.lua).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local U = M

function U.G(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- pcall on a client global; ok followed by its results. Trailing nils are not
-- passed on: some client functions read their LAST argument (documented for
-- BuyMerchantItem), so (index, nil, nil) names no item.
function U.CallGlobal(name, a, b, c)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  if c ~= nil then return pcall(fn, a, b, c) end
  if b ~= nil then return pcall(fn, a, b) end
  if a ~= nil then return pcall(fn, a) end
  return pcall(fn)
end

function U.Print(text)
  local chat = U.G("DEFAULT_CHAT_FRAME")
  if chat and text then pcall(chat.AddMessage, chat, "|cffffd100unrealUI|r " .. text) end
end

-- ---------------------------------------------------------------------------
-- Timed updates: one driver frame, shown only while something is registered.
-- ---------------------------------------------------------------------------
local updates = {}
-- Ids due this tick; one list reused by every tick (no per-frame table).
local dueIds = {}
local driver = CreateFrame("Frame", nil, UIParent)
driver:Hide()
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  local due, count = dueIds, 0
  local id, entry
  local any = false
  for id, entry in pairs(updates) do
    any = true
    if now >= entry.at then
      count = count + 1
      due[count] = id
    end
  end
  if not any then
    driver:Hide()
    return
  end
  local i
  for i = 1, count do
    id = due[i]
    due[i] = nil
    entry = updates[id]
    if entry then
      entry.at = now + entry.interval
      local ok, err = pcall(entry.run)
      if not ok then
        updates[id] = nil
        U.Print(id .. ": " .. tostring(err))
      end
    end
  end
end)

function U.RegisterUpdate(id, interval, run)
  updates[id] = { interval = interval, run = run, at = GetTime() + interval }
  driver:Show()
end

function U.UnregisterUpdate(id)
  updates[id] = nil
end

-- ---------------------------------------------------------------------------
-- Private scanner tooltip, never meant to be seen. The client draws an armed
-- one (core/compat.lua), and on Android an empty tooltip box stayed over the
-- bag (user screenshot 2026-12-04). So a scanner has no backdrop, hangs under
-- a holder at alpha 0, and is released with the whole reset, since a plain
-- Hide does not always take a mobile tooltip off screen
-- (mobile.tooltip_tap_hide_needs_reset).
-- ---------------------------------------------------------------------------
local holder

local function ReleaseScanner(tip)
  pcall(tip.Hide, tip)
  pcall(tip.ClearLines, tip)
  pcall(tip.SetOwner, tip, UIParent, "ANCHOR_NONE")
  pcall(tip.Hide, tip)
end

function U.CreateScannerTooltip(name, parent)
  if not holder then
    holder = CreateFrame("Frame", nil, UIParent)
    holder:SetAlpha(0)
  end
  local ok, tip = pcall(CreateFrame, "GameTooltip", name, parent or holder,
                        "GameTooltipTemplate")
  if not ok or not tip then return nil end
  -- At an open vendor SetBagItem fires OnTooltipAddMoney, and the template's
  -- handler raises "Error moneyType not set" on a scanner's money frame. No
  -- scan reads money, so the handler is replaced.
  pcall(tip.SetScript, tip, "OnTooltipAddMoney", function() end)
  pcall(tip.SetBackdrop, tip, nil)
  ReleaseScanner(tip)
  return tip
end

function U.ScanWithTooltip(tip, read, a1, a2)
  if not tip or type(read) ~= "function" then return nil end
  pcall(tip.ClearLines, tip)
  pcall(tip.SetOwner, tip, U.G("WorldFrame") or UIParent, "ANCHOR_NONE")
  local ok, r1, r2, r3 = pcall(read, tip, a1, a2)
  ReleaseScanner(tip)
  if not ok then return nil end
  return r1, r2, r3
end

function U.TooltipRegionText(region)
  if not region or type(region.GetText) ~= "function" then return nil end
  local shownOk, shown = pcall(region.IsShown, region)
  if not shownOk or not shown then return nil end
  local ok, text = pcall(region.GetText, region)
  if not ok or type(text) ~= "string" or text == "" then return nil end
  return text
end

-- ---------------------------------------------------------------------------
-- Cursor and containers
-- ---------------------------------------------------------------------------
function U.CursorHasItem()
  local ok, value = U.CallGlobal("CursorHasItem")
  return ok and value and true or false
end

-- An empty slot's texture is "" on this client; normalised to nil.
function U.ContainerSlotInfo(bag, slot)
  local ok, texture, count, locked, quality, readable =
    pcall(GetContainerItemInfo, bag, slot)
  if not ok then return nil end
  if texture == "" or texture == 0 then texture = nil end
  return texture, count, locked, quality, readable
end

function U.ContainerSlotLink(bag, slot)
  local ok, link = pcall(GetContainerItemLink, bag, slot)
  if not ok or type(link) ~= "string" or link == "" then return nil end
  return link
end

function U.ContainerSlotHasItem(bag, slot)
  if U.ContainerSlotInfo(bag, slot) then return true end
  return U.ContainerSlotLink(bag, slot) ~= nil
end

function U.ContainerSlotCount(bag)
  if bag == -2 then
    local ok, size = U.CallGlobal("GetKeyRingSize")
    size = ok and tonumber(size)
    if size and size > 0 then return size end
  end
  local ok, count = pcall(GetContainerNumSlots, bag)
  count = (ok and tonumber(count)) or 0
  -- The main bank pane (-1) reports no size while it is usable.
  if count <= 0 and bag == -1 then
    return tonumber(U.G("NUM_BANKGENERIC_SLOTS")) or 24
  end
  return count
end

-- The main bank pane reads as a container but is written through the inventory
-- API (behavior.json / bankmove).
function U.PickupContainerSlot(bag, slot)
  if bag == -1 then
    local ok, id = U.CallGlobal("BankButtonIDToInvSlotID", slot)
    id = ok and tonumber(id)
    if not id then return false end
    return pcall(PickupInventoryItem, id) and true or false
  end
  return pcall(PickupContainerItem, bag, slot) and true or false
end

-- No call moves an item from one main bank slot to another (probe bankinv).
function U.ContainerSlotsCanExchange(fromBag, toBag)
  return not (fromBag == -1 and toBag == -1)
end

function U.ItemLinkId(link)
  if type(link) ~= "string" then return nil end
  local _, _, id = string.find(link, "item:(%d+)")
  return tonumber(id)
end

-- The item's quality index. The item data answers before `quality`, the
-- container's own: that one left a player's gear uncoloured (user screenshot
-- 2026-12-12).
function U.ItemQuality(link, quality)
  local id = U.ItemLinkId(link)
  if id then
    local ok, _, _, known = pcall(GetItemInfo, id)
    if ok and tonumber(known) then return tonumber(known) end
  end
  return tonumber(quality)
end

-- Quest item, by the class name: GetItemInfo's fifth result, the same test as
-- core/itemslot.lua (desktop only).
function U.IsQuestItem(link)
  local id = U.ItemLinkId(link)
  if not id then return false end
  local ok, _, _, _, _, class = pcall(GetItemInfo, id)
  return ok and class == "Quest" or false
end

-- The inventory slot of an equipped bag (1-4), or of a bank bag (5-10: the
-- documented 64-69, measured by probe bankbagicon).
function U.BagInventorySlot(bag)
  if bag > 4 then return 59 + bag end
  local ok, id = U.CallGlobal("ContainerIDToInventoryID", bag)
  id = ok and tonumber(id)
  return id or (19 + bag)
end

-- The client's MerchantFrame is shown, or ours is (merchant.lua) with a vendor
-- list loaded: the client's panel manager refuses its own frame while a centre
-- or fullscreen panel holds the screen, and "Sell" was then missing (player
-- report 2026-12-28).
function U.MerchantOpen()
  local frame = U.G("MerchantFrame")
  if frame then
    local ok, shown = pcall(frame.IsShown, frame)
    if ok and shown then return true end
  end
  local own = U.merchant and U.merchant.frame
  return own and own:IsShown() and U.merchant.Listed() or false
end

-- ---------------------------------------------------------------------------
-- Vendor price: learned on a desktop client sharing the file first, then
-- core/pricedata.lua (modules/itemprice.lua's lookup order).
-- ---------------------------------------------------------------------------
function U.ItemSellPrice(link)
  local id = U.ItemLinkId(link)
  if not id then return nil end
  local db = U.G("UnrealUIPriceDB")
  local learned = type(db) == "table" and type(db.sell) == "table" and
                  tonumber(db.sell[id])
  if learned and learned > 0 then return learned end
  local packed = U.priceData and U.priceData[id]
  if type(packed) ~= "string" then return nil end
  local _, _, sell = string.find(packed, "^(%d+),")
  sell = tonumber(sell)
  if sell and sell > 0 then return sell end
  return nil
end

-- ---------------------------------------------------------------------------
-- Favorites: modules/bagfavorites.lua's store (UnrealUIFavoriteDB, item ids,
-- carried bags only).
-- ---------------------------------------------------------------------------
local function Favorites()
  if type(UnrealUIFavoriteDB) ~= "table" then UnrealUIFavoriteDB = { version = 1 } end
  if type(UnrealUIFavoriteDB.items) ~= "table" then UnrealUIFavoriteDB.items = {} end
  return UnrealUIFavoriteDB.items
end

function U.IsFavoriteLink(link)
  local id = U.ItemLinkId(link)
  return id and Favorites()[id] and true or false
end

function U.ToggleFavoriteLink(link)
  local id = U.ItemLinkId(link)
  if not id then return end
  local items = Favorites()
  if items[id] then items[id] = nil else items[id] = true end
end

-- Plural text: _ONE / _FEW / _MANY / _OTHER, as core/locale.lua's U.LN.
function U.LN(key, n)
  local suffix = n == 1 and "_ONE" or "_OTHER"
  local ok, locale = U.CallGlobal("GetLocale")
  if ok and locale == "ruRU" then
    local ten, hundred = math.mod(n, 10), math.mod(n, 100)
    if ten == 1 and hundred ~= 11 then
      suffix = "_ONE"
    elseif ten >= 2 and ten <= 4 and (hundred < 12 or hundred > 14) then
      suffix = "_FEW"
    else
      suffix = "_MANY"
    end
  end
  return string.format(U.L(key .. suffix), n)
end
