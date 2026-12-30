-- unrealUI :: mobile/bagsdetail.lua
--
-- Mobile client: the bag window's item panel (bags.lua). A tap on an item
-- opens it left of the window: icon, name, the item's tooltip text, vendor
-- price and four actions:
--   Use       UseContainerItem; reads "Equip" for gear, "Sell" at an open vendor, and asks first
--             for a favorite
--   Link      the item link into the chat box
--   Move      lifts the item; the next tapped slot takes it
--   Favorite  protects it from the grey sweep and from selling unasked
-- A second tap on the item closes it, as does the item leaving its slot.
--
-- A carried item gets an "Add to action bar" row: the bag fades out and the
-- player taps the HUD slot it goes to (barpicker.lua).
--
-- A carried piece of gear that takes an enchant, for a player with Enchanting,
-- gets an "Enchant" row after "Add to action bar".
--
-- Gear that shows on the character, bag, bank or merchant, gets a "Try on" row: the 3D
-- preview (dressup.lua) stands in for the panel until it is closed.
--
-- A carried item's last row is "Drop": it asks, then destroys the item (the
-- whole stack).
--
-- A carried stack of two or more gets one more row: "-", a count, "+" and
-- "Split", which puts that many into the first empty slot of an ordinary bag.
--
-- A Rogue's carried poison gets a first row, "Main hand" and "Off hand": the
-- touch stand-in for the desktop Shift-clicks (modules/rogue.lua).
--
-- The merchant window (merchant.lua) shows its tapped row here too, over the
-- docked bag, with Buy (or Buy back), Link and Try on as its actions. At a banker
-- (bank.lua) the panel also opens for bank items, and Use reads "Deposit" or
-- "Withdraw". While a letter is written (mail.lua) Use reads "Attach", and in a
-- trade (trade.lua) "Offer". At a guild banker (guildbank.lua) a guild item's
-- Use reads "Withdraw" and its Move goes to a guild or bag slot; an Inventory
-- item's Use reads "Deposit".
--
-- Text is read from a private scanner tooltip and wrapped here: this client
-- has no FontString:GetStringHeight. Text too long to sit above the buttons
-- raises the panel and tightens them (dt.fits); what still does not fit scrolls
-- by finger, so no line of an item is ever left out.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local dt = { names = {}, probes = {} }
bw.detail = dt

dt.width, dt.pad, dt.icon = 456, 28, 96
dt.nameSize, dt.nameLine = 26, 32
dt.lineSize, dt.lineHeight = 20, 27
dt.priceLine = 28
dt.buttonHeight = 58
-- Tried in turn until the whole item text fits above the buttons: `top` is the
-- panel's offset under the window's top, `button` and `gap` size the button
-- rows, `pair` pairs Add to bar, Enchant, Try on and Drop even when a label
-- has to shrink for it (player report 2026-12-11: a chest piece showed no
-- stats). Otherwise only labels that fit half the width share a row.
dt.fits = {
  { top = 112, button = 58, gap = 12 },
  { top = 8, button = 58, gap = 12 },
  { top = 8, button = 48, gap = 8 },
  { top = 8, button = 48, gap = 8, pair = true },
}
-- Darkness of the shade behind the panel at a merchant, and how far inside the
-- window's rim it stops.
dt.shade, dt.shadeInset = 0.72, 8
dt.scanner = "UnrealUIMobileBagScanner"
dt.gmatch = string.gmatch or string.gfind

-- ---------------------------------------------------------------------------
-- Reading the item
-- ---------------------------------------------------------------------------
-- A merchant or buyback row: it has an `index`, no bag slot.
function dt.Vendor(e)
  return e and (e.kind == "merchant" or e.kind == "buyback") and true or false
end

-- An item or bag of the bank (a saved-bank entry is not one).
function dt.Banked(e)
  return e and e.kind ~= "saved" and bw.InBank(e.bag) and true or false
end

-- A guild bank slot (guildbank.lua).
function dt.Guild(e)
  return e and e.kind == "guild" and true or false
end

-- Use puts this carried item into the open guild bank.
function dt.GuildDeposit(e)
  return e and e.slot and not e.kind and not e.equipTo and e.bag >= 0 and e.bag <= 4 and
         M.guildBank and M.guildBank.IsOpen() and true or false
end

-- Use moves this item to the other side while the bank window is open.
function dt.Transfers(e)
  return e and e.slot and not e.kind and not e.equipTo and e.bag ~= bw.keyring and
         M.bankWindow and M.bankWindow.IsOpen() and true or false
end

-- Use attaches this item to the letter being written.
function dt.Mails(e)
  return e and e.slot and not e.kind and not e.equipTo and e.bag >= 0 and
         M.mailWindow and M.mailWindow.Writing() and true or false
end

-- Use offers this item in the open trade (trade.lua).
function dt.Trades(e)
  return e and e.slot and not e.kind and not e.equipTo and e.bag >= 0 and
         M.tradeWindow and M.tradeWindow.IsOpen() and true or false
end

-- The size of a carried stack that can be split, or nil. Not the bank's: how
-- SplitContainerItem treats the main bank pane is unknown.
function dt.Stacked(e)
  if not (e and e.slot and not e.kind and not e.equipTo and e.bag >= 0) or dt.Banked(e) then
    return nil
  end
  local _, held = M.ContainerSlotInfo(e.bag, e.slot)
  held = tonumber(held)
  return held and held > 1 and held or nil
end

-- A carried item, not the bank's: Add to bar places it on the HUD, and Drop
-- destroys it.
function dt.Barable(e)
  return e and e.slot and not e.kind and not e.equipTo and e.bag >= 0 and
         not dt.Banked(e) and true or false
end

function dt.Link()
  local e = dt.entry
  if not e then return nil end
  if dt.Vendor(e) then
    local ok, link = M.CallGlobal(e.kind == "merchant" and "GetMerchantItemLink"
                                  or "GetBuybackItemLink", e.index)
    return ok and type(link) == "string" and link ~= "" and link or nil
  end
  if e.kind == "saved" then return e.item.l end
  if dt.Guild(e) then return M.guildBank.ItemLink(e.tab, e.slot) end
  if e.kind == "bag" then
    local ok, link = M.CallGlobal("GetInventoryItemLink", "player",
                                  M.BagInventorySlot(e.bag))
    return ok and type(link) == "string" and link ~= "" and link or nil
  end
  return M.ContainerSlotLink(e.bag, e.slot)
end

-- GetItemInfo's eighth result is an INVTYPE_* token for gear (bags and ammo
-- included: UseContainerItem equips those too).
function dt.Equippable(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  if not id then return false end
  local ok, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(id))
  return ok and type(equipLoc) == "string" and equipLoc ~= "INVTYPE_NON_EQUIP"
    and string.find(equipLoc, "^INVTYPE_") ~= nil
end

-- The action bar takes what can be used or worn, not a plain material (raw
-- meat stayed off it, user report 2026-12-11). GetItemSpell: the Use effect.
function dt.Slottable(link)
  if dt.Equippable(link) then return true end
  local _, _, id = string.find(link or "", "item:(%d+)")
  if not id then return false end
  if type(GetItemSpell) ~= "function" then return true end
  local ok, use = pcall(GetItemSpell, tonumber(id))
  return not ok or use ~= nil
end

-- Whether a plain "Use" does anything: a Use effect, a text to read, a quest
-- to start or something to open. `lines`: the item's tooltip (dt.Lines).
dt.uses = { "ITEM_SPELL_TRIGGER_ONUSE", "ITEM_STARTS_QUEST", "ITEM_OPENABLE" }
function dt.Usable(e, link, lines)
  local _, _, id = string.find(link or "", "item:(%d+)")
  if not id or type(GetItemSpell) ~= "function" then return true end
  local ok, use = pcall(GetItemSpell, tonumber(id))
  if not ok or use then return true end
  local read, _, _, _, _, readable = M.CallGlobal("GetContainerItemInfo", e.bag, e.slot)
  if read and readable and readable ~= 0 then return true end
  local i, n
  for i = 1, table.getn(lines) do
    for n = 1, table.getn(dt.uses) do
      local mark = M.G(dt.uses[n])
      if type(mark) == "string" and mark ~= "" and
         string.find(lines[i].text, mark, 1, true) then
        return true
      end
    end
    if string.find(lines[i].text, "Right Click to Open", 1, true) then return true end
  end
  return false
end

-- A carried poison a Rogue may apply. Not while Use means something else:
-- at a merchant UseContainerItem would sell it.
function dt.Poison(e)
  local host = UnrealUI
  if not (e and e.slot and not e.kind and not e.equipTo and e.bag >= 0) then return false end
  if not (host and host.IsRogue and (host.poisonTest or host.IsRogue())) then return false end
  if M.MerchantOpen() or dt.Transfers(e) or dt.Mails(e) or dt.Trades(e) then return false end
  -- "/uui poisontest": any carried item stands in for a poison.
  return host.poisonTest or host.IsPoisonItem(e.bag, e.slot)
end

-- Whether the hand's slot (16 main, 17 off) holds a weapon: a shield or a held
-- item takes no poison. OffhandHasWeapon is documented as always false here.
function dt.Armed(slot)
  if UnrealUI and UnrealUI.poisonTest then return true end
  local ok, link = M.CallGlobal("GetInventoryItemLink", "player", slot)
  if not ok or type(link) ~= "string" or link == "" then return false end
  local _, _, id = string.find(link, "item:(%d+)")
  if not id then return true end
  local known, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, tonumber(id))
  return not (known and (equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE"))
end

function dt.ArmLink(tip, link)
  local _, _, payload = string.find(link or "", "(item:[%-%d:]+)")
  return payload and pcall(tip.SetHyperlink, tip, payload)
end

function dt.Arm(tip, e)
  if e.kind == "saved" then return dt.ArmLink(tip, e.item.l) end
  if dt.Guild(e) then return dt.ArmLink(tip, dt.Link()) end
  -- The main bank pane: its item by link.
  if e.bag == -1 then return dt.ArmLink(tip, dt.Link()) end
  if dt.Vendor(e) then
    local method = e.kind == "merchant" and tip.SetMerchantItem or tip.SetBuybackItem
    return pcall(method, tip, e.index) or dt.ArmLink(tip, dt.Link())
  end
  if e.kind == "bag" then
    return pcall(tip.SetInventoryItem, tip, "player", M.BagInventorySlot(e.bag))
  end
  if e.bag == bw.keyring then
    local ok, id = M.CallGlobal("KeyRingButtonIDToInvSlotID", e.slot)
    if ok and tonumber(id) then
      return pcall(tip.SetInventoryItem, tip, "player", id)
    end
  end
  return pcall(tip.SetBagItem, tip, e.bag, e.slot)
end

function dt.ReadLines(tip, e)
  if not dt.Arm(tip, e) then return nil end
  local ok, count = pcall(tip.NumLines, tip)
  count = ok and tonumber(count) or 0
  local lines = {}
  local i
  for i = 1, count do
    local left = M.G(dt.scanner .. "TextLeft" .. i)
    local text = M.TooltipRegionText(left)
    if text then
      local line = { text = text, color = { left:GetTextColor() } }
      local right = M.G(dt.scanner .. "TextRight" .. i)
      line.right = M.GearTypeText(M.TooltipRegionText(right))
      if line.right then line.rightColor = { right:GetTextColor() } end
      table.insert(lines, line)
    end
  end
  return UnrealUI.itemSets.Extend(tip, lines)
end

-- Effect lines ("Use:", "Equip:", "Chance on hit:") are green in game; the
-- scanner reads them, and the name's quality colour, back as white. Bonus stats
-- ("+1 Spirit") are shown green too (user request 2026-12-11).
dt.effects = { "ITEM_SPELL_TRIGGER_ONUSE", "ITEM_SPELL_TRIGGER_ONEQUIP",
               "ITEM_SPELL_TRIGGER_ONPROC" }
dt.green = { 0.12, 1.00, 0.00 }

-- Whether a line is drawn green: an effect or a bonus stat.
function dt.IsEffect(text)
  if string.find(text, "^%+%d") then return true end
  local i
  for i = 1, table.getn(dt.effects) do
    local prefix = M.G(dt.effects[i])
    if type(prefix) == "string" and prefix ~= "" and
       string.sub(text, 1, string.len(prefix)) == prefix then
      return true
    end
  end
  return false
end

-- The panel item's quality, for its name and its icon's frame.
function dt.Quality(link)
  local e = dt.entry
  local quality
  if e.kind == "saved" then
    quality = e.item.q
  elseif e.slot and not dt.Vendor(e) and not dt.Guild(e) then
    local _, _, _, read = M.ContainerSlotInfo(e.bag, e.slot)
    quality = read
  end
  return M.ItemQuality(link, quality)
end

function dt.Lines()
  if dt.tip == nil then dt.tip = M.CreateScannerTooltip(dt.scanner) or false end
  local lines = dt.tip and M.ScanWithTooltip(dt.tip, dt.ReadLines, dt.entry)
  if type(lines) ~= "table" or table.getn(lines) == 0 then
    lines = { { text = bw.ItemName(dt.Link()) or "?", color = { 1, 1, 1 } } }
  end
  if dt.Vendor(dt.entry) then
    lines[1].color = dt.entry.color or lines[1].color
  elseif dt.entry.slot then
    local quality = dt.Quality(dt.Link()) or 1
    lines[1].color = bw.quality[quality] or (quality == 0 and { 0.62, 0.62, 0.62 })
                     or lines[1].color
  end
  local i
  for i = 2, table.getn(lines) do
    if dt.IsEffect(lines[i].text) then lines[i].color = dt.green end
  end
  return lines
end

-- ---------------------------------------------------------------------------
-- Text
-- ---------------------------------------------------------------------------
function dt.Probe(size)
  local probe = dt.probes[size]
  if not probe then
    probe = bw.Text(dt.panel, size, bw.light)
    probe:SetPoint("TOPLEFT", dt.panel, "TOPLEFT", 0, 0)
    probe:SetAlpha(0)
    dt.probes[size] = probe
  end
  return probe
end

function dt.Measure(text, size)
  local probe = dt.Probe(size)
  probe:SetText(text)
  return bw.TextWidth(probe)
end

-- Widths already measured, per font, size and measuring text: words, single
-- characters and the space between words. Each measure is a SetText that
-- lays the string out, and measuring the growing line twice per word made an
-- NPC window take 100-240 ms to open on mobile (MuMu frame trace,
-- 2026-12-08). A width summed from parts is trusted only away from the
-- limit; near it the real string is measured, so lines break as before.
dt.widthCaches = {}
dt.widthCacheLimit = 2000
dt.wrapCacheLimit = 64

-- `tag`: who measures (a caller's own measure may use another font).
function dt.WidthCache(size, tag)
  local key = tostring(tag or "") .. ":" .. tostring(size) .. ":"
              .. tostring(bw.FontRecord().path) .. ":" .. tostring(bw.FontSize(size))
  local cache = dt.widthCaches[key]
  if not cache then
    cache = { widths = {}, count = 0, wraps = {}, wrapCount = 0 }
    dt.widthCaches[key] = cache
  end
  return cache
end

local function PartWidth(cache, part, size, measure)
  local width = cache.widths[part]
  if not width then
    width = measure(part, size)
    if cache.count >= dt.widthCacheLimit then
      cache.widths, cache.count = {}, 0
    end
    cache.widths[part] = width
    cache.count = cache.count + 1
  end
  return width
end

-- Within this many pixels of the limit, a summed width is measured for real.
local function Margin(size)
  return 2 + (size or 12) * bw.k * 0.25
end

-- The longest start of `text` that fits: for text without spaces (Chinese),
-- cut between UTF-8 characters.
function dt.Cut(text, width, size, measure, cache)
  cache = cache or dt.WidthCache(size, measure)
  measure = measure or dt.Measure
  local margin = Margin(size)
  local cut, at, total = 0, 1, 0
  local length = string.len(text)
  while at <= length do
    local byte = string.byte(text, at)
    local step = byte >= 240 and 4 or byte >= 224 and 3 or byte >= 192 and 2 or 1
    total = total + PartWidth(cache, string.sub(text, at, at + step - 1), size, measure)
    if cut > 0 and total > width - margin then
      total = measure(string.sub(text, 1, at + step - 1), size)
      if total > width then break end
    end
    cut = at + step - 1
    at = at + step
  end
  return cut
end

local function CopyRows(rows)
  local copy = {}
  local i
  for i = 1, table.getn(rows) do copy[i] = rows[i] end
  return copy
end

-- `measure`: for a caller drawing outside this panel (gossip.lua); `cache`
-- (dt.WidthCache) shares widths with callers measuring in the same font.
-- Returns a fresh table: callers trim it.
function dt.Wrap(text, width, size, measure, cache)
  cache = cache or dt.WidthCache(size, measure)
  measure = measure or dt.Measure
  local wrapKey = tostring(width) .. "\n" .. text
  local known = cache.wraps[wrapKey]
  if known then return CopyRows(known) end
  if not cache.space then
    cache.space = math.max(0, measure("i i", size) - measure("ii", size))
  end
  local margin = Margin(size)
  local rows = {}
  local paragraph
  for paragraph in dt.gmatch(text, "[^\n]+") do
    local current, currentWidth
    local word
    for word in dt.gmatch(paragraph, "%S+") do
      local wordWidth = PartWidth(cache, word, size, measure)
      local candidate, candidateWidth = word, wordWidth
      if current then
        candidate = current .. " " .. word
        candidateWidth = currentWidth + cache.space + wordWidth
        if candidateWidth > width - margin and candidateWidth <= width + margin then
          candidateWidth = measure(candidate, size)
        end
        if candidateWidth > width then
          table.insert(rows, current)
          candidate, candidateWidth = word, wordWidth
        end
      end
      while candidateWidth > width do
        local cut = dt.Cut(candidate, width, size, measure, cache)
        if cut <= 0 or cut >= string.len(candidate) then break end
        table.insert(rows, string.sub(candidate, 1, cut))
        candidate = string.sub(candidate, cut + 1)
        candidateWidth = measure(candidate, size)
      end
      current, currentWidth = candidate, candidateWidth
    end
    if current then table.insert(rows, current) end
  end
  if cache.wrapCount >= dt.wrapCacheLimit then
    cache.wraps, cache.wrapCount = {}, 0
  end
  cache.wraps[wrapKey] = rows
  cache.wrapCount = cache.wrapCount + 1
  return CopyRows(rows)
end

function dt.Label(pool, index, size)
  local label = pool[index]
  if not label then
    label = bw.Text(dt.panel, size, bw.light)
    pool[index] = label
  end
  label:ClearAllPoints()
  label:Show()
  return label
end

function dt.HideFrom(pool, first)
  local i
  for i = first, table.getn(pool) do pool[i]:Hide() end
end

-- ---------------------------------------------------------------------------
-- A block of item text, one row per line, that scrolls by finger when it is
-- taller than its room (mobile/scroll.lua). Used here and by compare.lua.
-- A row: { text, color, right, rightColor }.
-- ---------------------------------------------------------------------------
function dt.NewTextRow(body, size)
  local row = CreateFrame("Frame", nil, body)
  -- The list would make each row take taps.
  row.EnableMouse = false
  row.label = bw.Text(row, size, bw.light)
  row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.right = bw.Text(row, size, bw.light, "RIGHT")
  row.right:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
  return row
end

function dt.DrawTextRow(block, row, item, body)
  local k, line = bw.k, item.line
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -item.top * k)
  row:SetWidth(block.width * k)
  row:SetHeight(block.pitch * k)
  pcall(row.SetFrameStrata, row, block.owner:GetFrameStrata())
  row:SetFrameLevel(body:GetFrameLevel() + 1)
  row.label:SetText(line.text)
  bw.Color(row.label, line.color)
  row.right:SetText(line.right or "")
  bw.Color(row.right, line.rightColor or line.color)
end

-- The bar beside text that has more below or above.
function dt.PaintThumb(block)
  local list = block.list
  block.scrollBar:Draw("TOPLEFT", block.x + block.width + 11, block.y, list.view,
                       list.offset, list.max, list.view, list.content)
end

function dt.NewText(owner, size, pitch)
  local block = { owner = owner, pitch = pitch, x = 0, y = 0, width = 0 }
  block.list = M.scroll.NewList({
    owner = owner,
    scale = function() return bw.k end,
    create = function(_, _, body) return dt.NewTextRow(body, size) end,
    draw = function(row, item, _, body) dt.DrawTextRow(block, row, item, body) end,
    moved = function() dt.PaintThumb(block) end,
  })
  block.scrollBar = M.scroll.NewBar({
    owner = owner, width = 10, step = pitch * 2,
    scale = function() return bw.k end,
    glide = function(distance) block.list:Glide(distance) end,
  })
  return block
end

-- The list's frames follow the owner's strata and level.
function dt.LevelText(block)
  local list = block.list
  local strata, level = block.owner:GetFrameStrata(), block.owner:GetFrameLevel()
  local frames = { list.frame, list.child, list.body }
  local pool = list.pools.line or {}
  local i
  for i = 1, 3 do
    pcall(frames[i].SetFrameStrata, frames[i], strata)
    frames[i]:SetFrameLevel(level + i)
  end
  block.scrollBar:Level(strata, level + 4)
  for i = 1, table.getn(pool) do
    pcall(pool[i].SetFrameStrata, pool[i], strata)
    pool[i]:SetFrameLevel(level + 4)
  end
end

-- `x`, `y`, `width` in units from the owner's top left; at most `most` rows in
-- view. Returns the height taken.
function dt.SetRows(block, rows, x, y, width, most)
  local count = table.getn(rows)
  local view = math.max(1, math.min(count, most)) * block.pitch
  local items = {}
  local i
  for i = 1, count do
    items[i] = { kind = "line", top = (i - 1) * block.pitch, height = block.pitch,
                 line = rows[i] }
  end
  block.x, block.y, block.width = x, y, width
  block.list:Lay(x, y, width, view)
  block.list:Set(items)
  dt.LevelText(block)
  dt.PaintThumb(block)
  return count > 0 and view or 0
end

-- Whether the 3D preview (dressup.lua) is up.
function dt.Previewing()
  local preview = M.dressUp and M.dressUp.panel
  return preview and preview:IsShown() and true or false
end

-- A finger on the panel or the comparison scrolls their text, not the item list
-- under them; with the preview up it turns the character only.
function dt.Covers(x, y)
  if dt.Previewing() then return true end
  local cp = M.compare and M.compare.panel
  return M.scroll.Over(dt.panel, x, y) or (cp and M.scroll.Over(cp.frame, x, y))
         or false
end

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
-- On the window's inner side.
function dt.Anchor()
  local panel, k = dt.panel, bw.k
  if not panel then return end
  local top = dt.top or dt.fits[1].top
  panel:ClearAllPoints()
  -- A bank item's panel lies over the docked bag, beside the bank.
  if dt.Vendor(dt.entry) or dt.Banked(dt.entry) or dt.Guild(dt.entry) then
    panel:SetPoint("TOPLEFT", bw.frame, "TOPLEFT", 22 * k, -top * k)
  elseif bw.Saved().left and not bw.docked then
    panel:SetPoint("TOPLEFT", bw.frame, "TOPRIGHT", 10 * k, -top * k)
  else
    panel:SetPoint("TOPRIGHT", bw.frame, "TOPLEFT", -22 * k, -top * k)
  end
end

-- Docked, the panel lies over the owner's window, so it goes above all of it:
-- the merchant's filter and its list reach 22 levels over the docked bag.
--
-- The panel is also a strata above every window it covers (merchant, bank,
-- mail, trade, docked bag), so no frame level left in those windows can lie
-- over its text (user report 2026-12-06: Duskwood merchant, the panel's stats
-- under the Inventory tabs). The window's strata follows its owner on Dock and
-- Undock and may reach the panel's children, hence the walk and the re-apply.
dt.strata = "TOOLTIP"

function dt.Restrata(frame, depth)
  if not frame or depth > 8 then return end
  if type(frame.SetFrameStrata) == "function" then pcall(frame.SetFrameStrata, frame, dt.strata) end
  local list = { pcall(frame.GetChildren, frame) }
  if not list[1] then return end
  local i
  for i = 2, table.getn(list) do dt.Restrata(list[i], depth + 1) end
end

function dt.Raise()
  bw.SetLevel(bw.frame:GetFrameLevel() + (bw.docked and 50 or 10), dt.panel, dt.use)
  dt.Restrata(dt.panel, 1)
  dt.LevelText(dt.text)
end

-- At a merchant the panel lies over a window full of items: that window is
-- shaded behind it (the Inventory under a merchant row, the merchant window
-- under a bag item), and a tap on the shade closes the panel.
function dt.PaintShade()
  local docked, merchant, bank, mail = bw.docked, M.merchant, M.bankWindow, M.mailWindow
  local trade, guild = M.tradeWindow, M.guildBank
  if not (dt.entry and dt.panel and docked and
          ((merchant and docked.owner == merchant.frame) or
           (bank and docked.owner == bank.frame) or
           (mail and docked.owner == mail.frame) or
           (trade and docked.owner == trade.frame) or
           (guild and docked.owner == guild.frame))) then
    if dt.veil then dt.veil:Hide() end
    return
  end
  local k = bw.k
  if not dt.veil then
    dt.veil = CreateFrame("Button", nil, bw.frame)
    dt.veil:EnableMouse(true)
    dt.veil:SetScript("OnClick", function() dt.Close() end)
    local dark = bw.Texture(dt.veil, "ARTWORK", "Interface\\BUTTONS\\WHITE8X8")
    dark:SetVertexColor(0, 0, 0)
    dark:SetAlpha(dt.shade)
    dark:SetAllPoints(dt.veil)
  end
  local over = (dt.Vendor(dt.entry) or dt.Banked(dt.entry) or dt.Guild(dt.entry)) and bw.frame
               or docked.owner
  local inset = dt.shadeInset * k
  dt.veil:ClearAllPoints()
  dt.veil:SetPoint("TOPLEFT", over, "TOPLEFT", inset, -inset)
  dt.veil:SetPoint("BOTTOMRIGHT", over, "BOTTOMRIGHT", -inset, inset)
  -- Over everything in either window, under the panel.
  dt.veil:SetFrameLevel(dt.panel:GetFrameLevel() - 2)
  dt.veil:Show()
end

-- The first tap on the panel's X can bring no click (user report 2026-12-04,
-- cause not found), so the tap is also read from the cursor, which follows the
-- finger (mobile.worldmap_tap_no_mouse_events): a jump onto the X that then
-- holds still. A drag keeps moving and does not count. Not with the pad: its
-- cursor warps the pointer, which closed the panel A had just opened on the
-- first slot (MuMu 2026-12-14); B closes it there.
function dt.WatchClose()
  if M.scroll.PadDriven() then
    dt.touch = nil
    return
  end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not x or not y then return end
  local touch = dt.touch
  if not touch then
    dt.touch = { x = x, y = y, movedAt = 0 }
    return
  end
  local now = GetTime()
  if math.abs(x - touch.x) > 1 or math.abs(y - touch.y) > 1 then
    touch.onClose = now - touch.movedAt >= 0.15 and dt.OverClose(x, y)
    touch.x, touch.y, touch.movedAt = x, y, now
  elseif touch.onClose and now - touch.movedAt >= 0.2 then
    dt.Close()
  end
end

function dt.OverClose(x, y)
  local b = dt.closeButton
  local scale = b:GetEffectiveScale()
  local left, right, top, bottom = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
  if not (scale and left and right and top and bottom) then return false end
  return x >= left * scale and x <= right * scale and
         y >= bottom * scale and y <= top * scale
end

function dt.OnUpdate()
  if dt.text.list.max > 0 then dt.text.list:Step() end
  dt.WatchClose()
end

function dt.Build()
  if dt.panel then return end
  local k = bw.k
  local panel = CreateFrame("Frame", "UnrealUIMobileBagDetail", bw.frame)
  dt.panel = panel
  panel.uuiPadModal = dt.Close
  panel:Hide()
  panel:EnableMouse(true)
  panel:SetFrameLevel(bw.frame:GetFrameLevel() + 10)
  panel:SetWidth(dt.width * k)
  dt.Anchor()
  bw.Frame(panel, bw.smallUnit)
  dt.closeButton = bw.CloseButton(panel, 42, function() dt.Close() end)
  dt.text = dt.NewText(panel, dt.lineSize, dt.lineHeight)
  panel:SetScript("OnUpdate", dt.OnUpdate)

  -- Drawn as a bag slot (bags.lua): the quality frame lies on the slot frame,
  -- so no grey edge shows round it.
  local frames = bw.media .. "Textures\\forever-wow\\ui\\"
  local edge = bw.Texture(panel, "ARTWORK", frames .. "item-slot", dt.icon)
  edge:SetPoint("TOPLEFT", panel, "TOPLEFT", dt.pad * k, -dt.pad * k)
  dt.art = panel:CreateTexture(nil, "BORDER")
  dt.art:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  dt.art:SetPoint("TOPLEFT", edge, "TOPLEFT", 2 * k, -2 * k)
  dt.art:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -2 * k, 2 * k)
  dt.rim = bw.Texture(panel, "OVERLAY", frames .. "item-quality")
  dt.rim:SetAllPoints(edge)
  dt.rim:Hide()

  dt.rule = bw.Art(panel, "BORDER", "Description_Divider")
  dt.rule:SetHeight(12 * k)
  dt.vendor = bw.Text(panel, dt.lineSize, bw.dim)
  dt.money = bw.Money(panel, dt.lineSize)
  -- The cheapest auction seen (core/auctionprice.lua), under the vendor's.
  dt.auction = bw.Text(panel, dt.lineSize, bw.dim)
  dt.auctionMoney = bw.Money(panel, dt.lineSize)

  local half = math.floor((dt.width - dt.pad * 2 - 12) / 2)
  local function Action(key, icon, onClick)
    return bw.Button(panel, half, dt.buttonHeight, M.L(key), icon, onClick)
  end
  dt.half = half
  dt.use = Action("BAGS_DETAIL_USE", "Use", dt.Use)
  local paintUse = dt.use.Paint
  function dt.use.Paint()
    paintUse()
    -- "Sell" wears the coins of Buy (user request 2026-12-28).
    if dt.selling then
      M.merchant.Ink(dt.use, M.merchant.icons.coins, dt.use.on and dt.use.down)
    else
      dt.use.icon:SetTexture(bw.art .. "Icon_Use")
    end
  end
  dt.link = Action("BAGS_DETAIL_LINK", "Link", dt.Chat)
  dt.move = Action("BAGS_DETAIL_MOVE", "Move", dt.Move)
  dt.favorite = Action("BAGS_DETAIL_FAVORITE", "Star", dt.Favorite)
  -- A Rogue's poisons only.
  dt.mainHand = Action("BAGS_DETAIL_MAIN_HAND", "Use", function() dt.Apply(16) end)
  dt.offHand = Action("BAGS_DETAIL_OFF_HAND", "Use", function() dt.Apply(17) end)
  -- Food the Hunter's pet eats: one full-width row on top.
  dt.feed = bw.Button(panel, dt.width - dt.pad * 2, dt.buttonHeight,
                      M.L("BAGS_DETAIL_FEED_PET"), "Use", dt.Feed)
  -- Merchant rows only: the merchant window's own Buy, with its quantity.
  dt.buy = Action("MERCHANT_BUY", "Coins", function() M.merchant.Buy() end)
  dt.buy.icon:SetTexture(M.merchant.icons.coins)
  dt.buy.onOff = function(button) M.merchant.BuyBlocked(button) end
  local paint = dt.buy.Paint
  function dt.buy.Paint()
    paint()
    -- Gold while pressed.
    M.merchant.Ink(dt.buy, M.merchant.icons.coins, dt.buy.on and dt.buy.down)
  end
  -- Stacks only: how many to take, then Split.
  local step, gap = 58, 6
  local function Stepper(label, delta)
    local b = bw.Button(panel, step, dt.buttonHeight, label, nil,
                        function() dt.Step(delta) end, 30)
    return b
  end
  dt.minus = Stepper("-", -1)
  dt.plus = Stepper("+", 1)
  dt.box = CreateFrame("Frame", nil, panel)
  dt.box:SetWidth((half - (step + gap) * 2) * k)
  dt.box:SetHeight(dt.buttonHeight * k)
  dt.box:SetPoint("LEFT", dt.minus, "RIGHT", gap * k, 0)
  bw.Texture(dt.box, "BACKGROUND", bw.art .. "BoxFrame"):SetAllPoints(dt.box)
  dt.amount = bw.Text(dt.box, 22, bw.light, "CENTER")
  dt.amount:SetPoint("CENTER", dt.box, "CENTER", 0, 0)
  dt.plus:SetPoint("LEFT", dt.box, "RIGHT", gap * k, 0)
  dt.split = Action("BAGS_DETAIL_SPLIT", "Stack", dt.Split)
  -- Carried items only: one full-width row.
  dt.toBar = bw.Button(panel, dt.width - dt.pad * 2, dt.buttonHeight,
                       M.L("BAGS_DETAIL_ADD_TO_BAR"), "ActionBar", dt.AddToBar)
  -- Gear a player with Enchanting can enchant: one full-width row.
  dt.enchant = bw.Button(panel, dt.width - dt.pad * 2, dt.buttonHeight,
                         M.L("MOBILE_CHARACTER_ENCHANT"), "Star", dt.Enchant)
  dt.drop = bw.Button(panel, dt.width - dt.pad * 2, dt.buttonHeight,
                      M.L("BAGS_DETAIL_DROP"), "Trash", dt.Drop)
  -- Gear that shows on the character: one full-width row.
  dt.tryOn = bw.Button(panel, dt.width - dt.pad * 2, dt.buttonHeight,
                       M.L("BAGS_DETAIL_TRY_ON"), "Search", dt.TryOn)
end

-- The item text under its name, wrapped into the rows dt.SetRows draws.
function dt.Rows(lines, inner)
  local k = bw.k
  local rows = {}
  local i, n
  for i = 2, table.getn(lines) do
    local line = lines[i]
    local right = line.right and dt.Measure(line.right, dt.lineSize) + 10 * k or 0
    local wrapped = dt.Wrap(line.text, inner * k - right, dt.lineSize)
    for n = 1, math.max(table.getn(wrapped), line.right and 1 or 0) do
      table.insert(rows, { text = wrapped[n] or "", color = line.color,
                           right = n == 1 and line.right or nil,
                           rightColor = line.rightColor })
    end
  end
  return rows
end

-- Whether a button's label fits half the panel without shrinking.
function dt.Compact(button, key)
  button:SetWidth(dt.half * bw.k)
  button.SetText(M.L(key))
  return button.label.uuiPx >= bw.FontSize(button.label.uuiSize)
end

-- The rows of `wide`, one button or two each, in order. `all` pairs any two.
function dt.Pair(wide, all)
  local rows = {}
  local i, n = 1, table.getn(wide)
  while i <= n do
    local a, b = wide[i], wide[i + 1]
    if b and (all or (a.compact and b.compact)) then
      table.insert(rows, { a, b })
      i = i + 2
    else
      table.insert(rows, { a })
      i = i + 1
    end
  end
  return rows
end

-- The first of dt.fits that holds `need` text rows starting at `y`, else the
-- last: the fit, its button rows' height and the text rows it holds. `extra`
-- is what a second price line takes, `pairedRows` the button rows a fit with
-- `pair` needs.
function dt.Fit(need, y, buttonRows, pairedRows, extra)
  local fit, buttons, rows
  local i
  for i = 1, table.getn(dt.fits) do
    fit = dt.fits[i]
    local count = fit.pair and pairedRows or buttonRows
    buttons = count * fit.button + (count - 1) * fit.gap
    local room = bw.height - fit.top - y - (44 + extra + buttons + dt.pad + 24)
    rows = math.max(3, math.floor(room / dt.lineHeight))
    if need <= rows then break end
  end
  return fit, buttons, rows
end

-- How many pieces the prices are for.
function dt.Held(vendorRow)
  local e = dt.entry
  local held
  if vendorRow then
    held = e.stack
  elseif e.kind == "saved" then
    held = e.item.c
  elseif dt.Guild(e) then
    local _
    _, held = M.guildBank.ItemInfo(e.tab, e.slot)
  elseif e.slot then
    local _
    _, held = M.ContainerSlotInfo(e.bag, e.slot)
  end
  return math.max(1, tonumber(held) or 1)
end

function dt.Layout(lines)
  local k, pad = bw.k, dt.pad
  local panel = dt.panel
  local inner = dt.width - pad * 2
  local function Color(label, c) label:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1) end

  local nameLeft = pad + dt.icon + 14
  local names = dt.Wrap(lines[1].text, (dt.width - nameLeft - pad - 34) * k, dt.nameSize)
  local count = table.getn(names)
  local top = pad + math.max(0, (dt.icon - count * dt.nameLine) / 2)
  local i, n
  for i = 1, count do
    local label = dt.Label(dt.names, i, dt.nameSize)
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", nameLeft * k,
                   -(top + (i - 1) * dt.nameLine) * k)
    label:SetText(names[i])
    Color(label, lines[1].color)
  end
  dt.HideFrom(dt.names, count + 1)
  local y = pad + math.max(dt.icon, count * dt.nameLine) + 12

  -- What the price row and the buttons below need is kept free.
  local vendorRow = dt.Vendor(dt.entry)
  -- Add to bar, Enchant, Try on, Drop: two to a row where the labels allow. A
  -- merchant row has Try on only (dt.Barable is false for it).
  local wide = {}
  local function Want(button, key, wanted)
    if wanted then
      table.insert(wide, { button = button, key = key,
                           compact = dt.Compact(button, key) })
    else
      button:Hide()
    end
  end
  Want(dt.toBar, "BAGS_DETAIL_ADD_TO_BAR", dt.barRow and dt.toBarRow)
  Want(dt.enchant, "MOBILE_CHARACTER_ENCHANT", dt.barRow and dt.enchantRow)
  Want(dt.tryOn, "BAGS_DETAIL_TRY_ON", dt.tryOnRow)
  -- Last, away from the buttons tapped often. Any item carried in the bags.
  Want(dt.drop, "BAGS_DETAIL_DROP", dt.barRow)
  local single, tight = dt.Pair(wide), dt.Pair(wide, true)
  local ownRows = vendorRow and 1 or
                  2 + (dt.poisonRow and 1 or 0) + (dt.feedRow and 1 or 0)
  local splitRows = (not vendorRow and dt.stackSize) and 1 or 0
  local stack = dt.Held(vendorRow)
  local auction = UnrealUI.auctionPrice.Get(dt.Link(), stack)
  local rows = dt.Rows(lines, inner)
  local fit, buttons, maxRows = dt.Fit(table.getn(rows), y,
    ownRows + splitRows + table.getn(single),
    ownRows + splitRows + table.getn(tight), auction and dt.priceLine or 0)
  dt.top = fit.top
  dt.Anchor()
  y = y + dt.SetRows(dt.text, rows, pad, y, inner, maxRows) + 8

  dt.rule:ClearAllPoints()
  dt.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", (pad - 8) * k, -y * k)
  dt.rule:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -(pad - 8) * k, -y * k)
  y = y + 34

  dt.priceY = y
  dt.PaintPrice()
  y = y + dt.priceLine
  if auction then
    dt.auction:ClearAllPoints()
    dt.auction:SetPoint("LEFT", panel, "TOPLEFT", pad * k, -y * k)
    dt.auction:SetText(M.L("BAGS_DETAIL_AUCTION"))
    dt.auction:Show()
    dt.auctionMoney.Set(auction, "LEFT", panel, "TOPLEFT",
                        pad * k + bw.TextWidth(dt.auction) + 12 * k, -y * k, true)
    y = y + dt.priceLine
  else
    dt.auction:Hide()
    dt.auctionMoney.Hide()
  end

  local function Put(button, column, line)
    button:ClearAllPoints()
    button:SetHeight(fit.button * k)
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", (pad + column * (dt.half + 12)) * k,
                    -(y + line * (fit.button + fit.gap)) * k)
  end
  local own = { dt.use, dt.move, dt.favorite }
  for i = 1, table.getn(own) do
    if vendorRow then own[i]:Hide() else own[i]:Show() end
  end
  local first = 0
  if dt.poisonRow then
    first = 1
    dt.mainHand:Show()
    dt.offHand:Show()
    Put(dt.mainHand, 0, 0)
    Put(dt.offHand, 1, 0)
  else
    dt.mainHand:Hide()
    dt.offHand:Hide()
  end
  if not vendorRow and dt.feedRow then
    dt.feed:Show()
    Put(dt.feed, 0, first)
    first = first + 1
  else
    dt.feed:Hide()
  end
  if vendorRow then
    dt.buy:Show()
    dt.buy.SetText(M.L(dt.entry.kind == "buyback" and "MERCHANT_BUY_BACK" or "MERCHANT_BUY"))
    dt.PaintBuy()
    Put(dt.buy, 0, 0)
    Put(dt.link, 1, 0)
    dt.link:SetWidth(dt.half * k)
  else
    dt.buy:Hide()
    -- Without "Use", Link takes the whole row.
    if dt.useRow then
      Put(dt.use, 0, first)
      Put(dt.link, 1, first)
    else
      dt.use:Hide()
      Put(dt.link, 0, first)
    end
    dt.link:SetWidth((dt.useRow and dt.half or inner) * k)
    Put(dt.move, 0, first + 1)
    Put(dt.favorite, 1, first + 1)
  end
  local line = vendorRow and 1 or first + 2
  local splitting = not vendorRow and dt.stackSize
  local parts = { dt.minus, dt.box, dt.plus, dt.split }
  for i = 1, table.getn(parts) do
    if splitting then parts[i]:Show() else parts[i]:Hide() end
  end
  if splitting then
    dt.box:SetHeight(fit.button * k)
    dt.plus:SetHeight(fit.button * k)
    Put(dt.minus, 0, line)
    Put(dt.split, 1, line)
    line = line + 1
  end
  local below = fit.pair and tight or single
  for i = 1, table.getn(below) do
    local row = below[i]
    for n = 1, table.getn(row) do
      local button = row[n].button
      button:Show()
      button:SetWidth((row[2] and dt.half or inner) * k)
      button.SetText(M.L(row[n].key))
      Put(button, n - 1, line)
    end
    line = line + 1
  end
  panel:SetHeight((y + buttons + pad) * k)
end

-- Redraws from the slot; closes when the item has left it. The text is read
-- again only when the item, its count, its mark or the vendor changed.
function dt.Refresh()
  local e = dt.entry
  if not e then return end
  local texture, held
  if dt.Vendor(e) then
    local ok, _, icon, _, fourth, fifth = M.CallGlobal(e.kind == "merchant"
      and "GetMerchantItemInfo" or "GetBuybackItemInfo", e.index)
    texture = ok and type(icon) == "string" and icon ~= "" and icon or nil
    -- The stack count: fourth for a vendor item, fifth for a buyback slot.
    if e.kind == "buyback" then held = fifth else held = fourth end
    e.stack = held
  elseif e.kind == "saved" then
    texture, held = bw.bank.Icon(e.item), e.item.c
  elseif dt.Guild(e) then
    texture, held = M.guildBank.ItemInfo(e.tab, e.slot)
  elseif e.kind == "bag" then
    local ok, icon = M.CallGlobal("GetInventoryItemTexture", "player",
                                  M.BagInventorySlot(e.bag))
    texture = ok and type(icon) == "string" and icon ~= "" and icon or nil
  else
    texture, held = M.ContainerSlotInfo(e.bag, e.slot)
  end
  local link = dt.Link()
  if not texture or (dt.shownTexture and (dt.shownTexture ~= texture or dt.shownLink ~= link)) then
    dt.Close()
    return
  end
  local favorite = link and M.IsFavoriteLink(link)
  local vendor = M.MerchantOpen()
  local guild = dt.Guild(e)
  local equip = e.slot and e.kind ~= "saved" and not guild and dt.Equippable(link)
  local transfer = dt.Transfers(e)
  local guildDeposit = dt.GuildDeposit(e)
  local mails = dt.Mails(e)
  local trades = dt.Trades(e)
  local poison = dt.Poison(e)
  local mainHand = poison and dt.Armed(16)
  local offHand = poison and dt.Armed(17)
  -- Gear to enchant: Enchanting learned and a slot an enchant fits.
  local CI = M.characterItems
  local enchant = dt.Barable(e) and link and CI and CI.PartFor(link) and CI.EnchantEntry() and true or false
  local feed = dt.Barable(e) and UnrealUI.PetEats(link)
  local tryOn = M.dressUp and M.dressUp.ItemId(link) and true or false
  local state = tostring(tryOn) .. tostring(feed) .. tostring(enchant) .. tostring(held) .. tostring(favorite) .. tostring(vendor) .. tostring(equip)
                .. tostring(transfer) .. tostring(mails) .. tostring(trades)
                .. tostring(guildDeposit)
                .. tostring(poison) .. tostring(mainHand) .. tostring(offHand)
  if dt.shownTexture and dt.state == state then return end
  dt.state = state
  dt.shownTexture, dt.shownLink = texture, link

  dt.art:SetTexture(texture)
  local rim = bw.RimColor(link, dt.Quality(link), e.kind == "saved" and e.item.k)
  if rim then
    dt.rim:SetVertexColor(rim[1], rim[2], rim[3])
    dt.rim:Show()
  else
    dt.rim:Hide()
  end
  local item = e.slot and e.kind ~= "saved" and not guild
  -- An equipped bag's first button takes it off.
  local removable = e.kind == "bag" and e.bag > 0
  local use = removable and "BAGS_REMOVE"
    or guild and "BANK_WITHDRAW"
    or guildDeposit and "BANK_DEPOSIT"
    or transfer and (dt.Banked(e) and "BANK_WITHDRAW" or "BANK_DEPOSIT")
    or mails and "MAILBOX_ATTACH"
    or trades and "TRADE_OFFER"
    or vendor and not e.equipTo and "BAGS_FAVORITE_SELL_ACCEPT"
    or equip and "BAGS_DETAIL_EQUIP" or "BAGS_DETAIL_USE"
  dt.selling = use == "BAGS_FAVORITE_SELL_ACCEPT"
  dt.use.SetText(M.L(use))
  dt.use.SetOn(item or removable or (guild and M.guildBank.CanWithdrawItems(e.tab)))
  dt.use.Paint()
  dt.link.SetOn(link)
  dt.move.SetOn(e.kind ~= "saved")
  dt.favorite.SetText(M.L(favorite and "BAGS_DETAIL_UNFAVORITE" or "BAGS_DETAIL_FAVORITE"))
  dt.favorite.SetOn(item and e.bag >= 0 and not dt.Banked(e) and link)
  dt.poisonRow = poison
  dt.mainHand.SetOn(mainHand)
  dt.offHand.SetOn(offHand)
  dt.feedRow = feed
  dt.feed.SetOn(feed)
  dt.barRow = dt.Barable(e)
  dt.toBarRow = dt.barRow and (dt.Slottable(link) or UnrealUI.IsPetFood(link))
  dt.enchantRow = enchant
  dt.enchant.SetOn(true)
  dt.tryOnRow = tryOn
  dt.stackSize = dt.Stacked(e)
  if dt.stackSize then dt.PaintSplit() end
  local lines = dt.Lines()
  -- "Use" goes when it would do nothing; the other labels always act.
  dt.useRow = removable or guild or guildDeposit or transfer or mails or trades or equip or
              (vendor and not e.equipTo) or not item or dt.Usable(e, link, lines)
  dt.Layout(lines)
  dt.Compare(link, lines)
end

-- What is worn in its place (compare.lua), on the panel's side away from the
-- bag window.
function dt.Compare(link, lines)
  local cp = M.compare and M.compare.panel
  -- It would draw over the 3D preview.
  if not cp or dt.Previewing() then return end
  cp.Show(dt.panel, link, lines, bw.Saved().left and not bw.docked
          and not dt.Vendor(dt.entry) and not dt.Banked(dt.entry))
end

function dt.Close()
  -- The item is gone or the window closes: its preview with it.
  if M.dressUp then
    M.dressUp.done = nil
    M.dressUp.Hide()
  end
  if dt.panel then dt.panel:Hide() end
  if dt.veil then dt.veil:Hide() end
  if not dt.entry then return end
  dt.entry, dt.shownTexture, dt.shownLink, dt.state = nil, nil, nil, nil
  dt.quantity = nil
  bw.PaintMark()
end

function dt.Open(entry)
  dt.Build()
  dt.entry = entry
  dt.shownTexture, dt.shownLink, dt.state = nil, nil, nil
  dt.quantity = nil
  dt.touch = nil -- the cursor still lies on the tapped item
  dt.text.list:Reset()
  dt.Anchor()
  dt.Refresh()
  if dt.entry then
    dt.Raise()
    dt.panel:Show()
  end
  dt.PaintShade()
  bw.PaintMark()
end

function dt.Toggle(entry)
  local old = dt.entry
  if old and old.kind == entry.kind and old.bag == entry.bag and old.slot == entry.slot then
    dt.Close()
    return
  end
  dt.Open({ kind = entry.kind, bag = entry.bag, slot = entry.slot, item = entry.item,
            equipTo = entry.equipTo, tab = entry.tab })
end

-- `kind`: "merchant" or "buyback". Only while the bag is docked and shown.
function dt.ShowVendor(kind, index, color)
  if not bw.docked or not bw.frame:IsShown() then return end
  bw.CloseMenu()
  dt.Open({ kind = kind, index = index, color = color })
end

function dt.ShowsVendor(kind, index)
  local e = dt.entry
  return e and e.kind == kind and e.index == index and true or false
end

-- A merchant row: what the chosen quantity costs, red when the money is short
-- (as in the list). Any other item: what a vendor pays for the stack.
function dt.PaintPrice()
  local label, copper, short
  if dt.Vendor(dt.entry) then
    local row = M.merchant.Entry(dt.entry.index)
    label = "BAGS_DETAIL_PRICE"
    copper = row and row.price * M.merchant.quantity
    short = copper and copper > M.merchant.Money()
  else
    local sell = M.ItemSellPrice(dt.Link())
    label = sell and "BAGS_DETAIL_VENDOR" or "BAGS_DETAIL_NO_VENDOR"
    copper = sell and sell * dt.Held()
  end
  local k, pad, y = bw.k, dt.pad, dt.priceY
  dt.vendor:ClearAllPoints()
  dt.vendor:SetPoint("LEFT", dt.panel, "TOPLEFT", pad * k, -y * k)
  dt.vendor:SetText(M.L(label))
  if not copper then
    dt.money.Hide()
    return
  end
  local n
  for n = 1, 3 do bw.Color(dt.money.parts[n].text, short and M.merchant.red or bw.light) end
  dt.money.Set(copper, "LEFT", dt.panel, "TOPLEFT",
               pad * k + bw.TextWidth(dt.vendor) + 12 * k, -y * k, true)
end

-- Follows the merchant window: Buy is on while its own is, the price follows
-- its quantity.
function dt.PaintBuy()
  if dt.buy and dt.Vendor(dt.entry) then
    dt.buy.SetOn(M.merchant.CanBuy())
    dt.PaintPrice()
  end
end

function dt.CloseVendor()
  if dt.Vendor(dt.entry) then dt.Close() end
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
-- The 3D preview stands in for the panel and the comparison until it closes.
function dt.TryOn()
  local link = dt.Link()
  if not (link and M.dressUp) then return end
  local color = bw.quality[dt.Quality(link) or 1]
  if not M.dressUp.Open(link, color, dt.Unhide) then return end
  dt.panel:Hide()
  local cp = M.compare and M.compare.panel
  if cp then cp.Hide() end
end

function dt.Unhide()
  if not dt.entry then return end
  dt.state, dt.touch = nil, nil
  dt.Refresh()
  if dt.entry then
    dt.Raise()
    dt.panel:Show()
  end
end

function dt.Use()
  local e, link = dt.entry, dt.Link()
  if e and e.kind == "bag" then
    bw.RemoveBag(e.bag)
    return
  end
  if e and dt.Guild(e) then
    dt.Close()
    M.guildBank.Withdraw(e)
    return
  end
  if not e or not e.slot or e.kind then return end
  -- Listed under an empty bag slot: equip it there.
  if e.equipTo then
    dt.Close()
    bw.EquipBag(e, e.equipTo)
    return
  end
  if dt.GuildDeposit(e) then
    dt.Close()
    M.guildBank.Deposit(e)
    return
  end
  if dt.Transfers(e) then
    dt.Close()
    M.bankWindow.Transfer(e)
    return
  end
  if dt.Mails(e) then
    dt.Close()
    M.mailWindow.Attach(e)
    return
  end
  if dt.Trades(e) then
    dt.Close()
    M.tradeWindow.Offer(e)
    return
  end
  -- A one-handed weapon fits both hands: ask which one (hands.lua).
  if not M.MerchantOpen() and M.hands and M.hands.Offer(e.bag, e.slot, link) then
    dt.Close()
    return
  end
  local function Run()
    -- The slot may have changed while the question was open.
    if M.ContainerSlotLink(e.bag, e.slot) == link then
      local texture = M.ContainerSlotInfo(e.bag, e.slot)
      -- A ready Hearthstone closes the bags, so its cast is in view. Read
      -- before the use; at a merchant the use would not cast it.
      local hearth = false
      if not M.MerchantOpen() and string.find(link or "", "item:6948:", 1, true) then
        local ok, start, duration = M.CallGlobal("GetContainerItemCooldown", e.bag, e.slot)
        hearth = not (ok and (tonumber(start) or 0) > 0 and (tonumber(duration) or 0) > 2)
      end
      pcall(UseContainerItem, e.bag, e.slot)
      if hearth then
        dt.Close()
        bw.Dismiss()
        return
      end
      if bw.Targeting() then dt.PickGear(texture, link) end
    end
  end
  if M.MerchantOpen() and link and M.IsFavoriteLink(link) then
    bw.Confirm("UNREALUI_MOBILE_FAVORITE", M.L("BAGS_FAVORITE_SELL_CONFIRM"),
               M.L("BAGS_FAVORITE_SELL_ACCEPT"), Run)
    return
  end
  Run()
end

-- An armor kit, stone, oil or lure opens the worn gear picker.
function dt.PickGear(texture, link)
  local picker = M.gearPicker
  if not picker then return end
  local docked = bw.docked
  dt.Close()
  picker.Start({
    texture = texture, name = link, set = picker.SetFor(link),
    title = M.L("MOBILE_CHARACTER_PICK_TITLE"),
    bags = not docked and bw or nil,
    fade = docked and docked.owner or nil,
  })
end

function dt.Apply(inventorySlot)
  local e, link = dt.entry, dt.Link()
  -- Checked again: the slot or an open window may have changed since drawing.
  if not link or not dt.Poison(e) or M.ContainerSlotLink(e.bag, e.slot) ~= link then return end
  local host = UnrealUI
  if host.CursorBusy() then return end
  -- Closed first, so the cast and a "replace enchant" question are in view.
  dt.Close()
  if host.poisonTest then
    host.Print("poison test: " .. link .. " would go on the " ..
               (inventorySlot == 16 and "main hand" or "off hand") .. "; nothing used")
    return
  end
  host.ApplyPoison(e.bag, e.slot, inventorySlot)
end

function dt.Feed()
  local e, link = dt.entry, dt.Link()
  -- Checked again: the slot or the pet may have changed since drawing.
  if not (link and dt.Barable(e) and UnrealUI.PetEats(link) and
          M.ContainerSlotLink(e.bag, e.slot) == link) then
    return
  end
  if M.CursorHasItem() then return end
  dt.Close()
  UnrealUI.FeedPet(e.bag, e.slot)
end

function dt.Notice(key, r, g, b)
  local frame = M.G("UIErrorsFrame")
  if frame then pcall(frame.AddMessage, frame, M.L(key), r, g, b, 1) end
end

-- The bag fades out and the player taps the HUD slot the item goes to
-- (barpicker.lua; user request 2026-12-08). A docked bag fades with its owner.
function dt.AddToBar()
  local e, link = dt.entry, dt.Link()
  if link then dt.EntryToBar(e, link) end
end

-- A bag item the action bar takes: gear, a usable item or pet food.
function dt.Keepable(e)
  local link = dt.Barable(e) and M.ContainerSlotLink(e.bag, e.slot)
  return link and (dt.Slottable(link) or UnrealUI.IsPetFood(link)) and link or nil
end

-- The controller's Y on a bag slot or in its item's panel (padassign.lua).
function dt.PadSubject(frame)
  local e
  if dt.entry and dt.panel and M.dialogPad.Under(frame, dt.panel) then
    e = dt.entry
  elseif M.dialogPad.Under(frame, bw.frame) then
    e = frame.entry
  end
  local link = e and dt.Keepable(e)
  return link and function() dt.EntryToBar(e, link) end or nil
end

function dt.EntryToBar(e, link)
  if not dt.Barable(e) or M.ContainerSlotLink(e.bag, e.slot) ~= link then return end
  if M.CursorHasItem() or not M.barPicker then return end
  local bag, slot = e.bag, e.slot
  local texture = M.ContainerSlotInfo(bag, slot)
  local docked = bw.docked
  dt.Close()
  local started = M.barPicker.Start({
    texture = texture, link = link,
    hide = docked and docked.owner or bw.frame,
    onPick = function(action) dt.PlaceOnBar(bag, slot, link, action) end,
  })
  if not started then dt.Notice("BAGS_DETAIL_BAR_HIDDEN", 1, 0.1, 0.1) end
end

-- PlaceAction leaves the item in its bag; ClearCursor drops a swapped-out
-- action and returns a refused item. Pet food the bar refuses goes there as a
-- feed macro (petfood.lua).
function dt.PlaceOnBar(bag, slot, link, action)
  if M.ContainerSlotLink(bag, slot) ~= link or M.CursorHasItem() then return end
  M.CallGlobal("ClearCursor")
  if dt.Slottable(link) then
    M.PickupContainerSlot(bag, slot)
    if not M.CursorHasItem() then return end
  else
    local index = UnrealUI.PetFoodMacro(link, (M.ContainerSlotInfo(bag, slot)))
    if not index then
      dt.Notice("BAGS_DETAIL_MACROS_FULL", 1, 0.1, 0.1)
      return
    end
    M.CallGlobal("PickupMacro", index)
  end
  M.CallGlobal("PlaceAction", action)
  M.CallGlobal("ClearCursor")
  local ok, has = M.CallGlobal("HasAction", action)
  if ok and has then dt.Notice("BAGS_DETAIL_ADDED_TO_BAR", 1, 0.82, 0) end
  bw.Refresh()
end

-- Opens the Enchanting window on this item (characteritem.lua CI.EnchantItem),
-- which lists its slot's enchants and puts each one created on it.
function dt.Enchant()
  local e, link, CI = dt.entry, dt.Link(), M.characterItems
  if not (CI and link and dt.Barable(e) and M.ContainerSlotLink(e.bag, e.slot) == link) then return end
  if M.CursorHasItem() or bw.moving or bw.dragged or bw.Targeting() then return end
  local target = { kind = "bag", bag = e.bag, slot = e.slot, link = link }
  dt.Close()
  CI.EnchantItem(target, link)
end

-- Asks first, then lifts the item and destroys it (bags.lua's grey sweep does
-- the same).
function dt.Drop()
  local e, link = dt.entry, dt.Link()
  if not link or not dt.Barable(e) or M.ContainerSlotLink(e.bag, e.slot) ~= link then return end
  local bag, slot = e.bag, e.slot
  local _, held = M.ContainerSlotInfo(bag, slot)
  held = tonumber(held) or 1
  local _, _, name = string.find(link, "%[(.-)%]")
  name = name or link
  if held > 1 then name = name .. " x" .. held end
  -- The popup formats its text: a "%" in the name must be doubled.
  local text = string.gsub(string.format(M.L("BAGS_DETAIL_DROP_CONFIRM"), name) .. "\n" ..
                           M.L("COMMON_CANNOT_BE_UNDONE"), "%%", "%%%%")
  bw.Confirm("UNREALUI_MOBILE_DROP", text, M.L("BAGS_DETAIL_DROP"), function()
    -- The slot may have changed while the question was open.
    if M.ContainerSlotLink(bag, slot) ~= link or M.CursorHasItem() or
       bw.moving or bw.dragged or bw.Targeting() then
      return
    end
    local _, _, locked = M.ContainerSlotInfo(bag, slot)
    if locked and locked ~= 0 then return end
    M.PickupContainerSlot(bag, slot)
    if not M.CursorHasItem() then return end
    local _, _, lifted = M.ContainerSlotInfo(bag, slot)
    -- Only what was lifted from this slot is destroyed.
    M.CallGlobal(lifted and lifted ~= 0 and "DeleteCursorItem" or "ClearCursor")
    bw.Refresh()
  end)
end

-- Half the stack at first; one item always stays behind.
function dt.PaintSplit()
  local most = dt.stackSize - 1
  dt.quantity = math.max(1, math.min(most, dt.quantity or math.floor(dt.stackSize / 2)))
  dt.amount:SetText(tostring(dt.quantity))
  dt.minus.SetOn(dt.quantity > 1)
  dt.plus.SetOn(dt.quantity < most)
end

function dt.Step(delta)
  if not dt.stackSize or not dt.quantity then return end
  dt.quantity = dt.quantity + delta
  dt.PaintSplit()
end

function dt.Split()
  local e, link, count = dt.entry, dt.Link(), dt.quantity
  local held = dt.Stacked(e)
  if not (held and count and count < held) or bw.moving or bw.dragged or
     not bw.CanHandleBags() or bw.Targeting() then
    return
  end
  local _, _, locked = M.ContainerSlotInfo(e.bag, e.slot)
  if (locked and locked ~= 0) or M.ContainerSlotLink(e.bag, e.slot) ~= link then return end
  -- bagIds' first five are the carried bags.
  local carried = {}
  local i
  for i = 1, 5 do carried[i] = bw.bagIds[i] end
  local to = bw.FreeSlots(carried)[1]
  if not to then
    bw.Alert(M.L("BANK_BAGS_FULL"))
    return
  end
  dt.Close()
  if pcall(SplitContainerItem, e.bag, e.slot, count) then
    M.PickupContainerSlot(to.bag, to.slot)
    -- A refused drop leaves the part held: back to its stack.
    if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  end
  bw.Refresh()
end

-- Puts a link in the chat input, opened when it is not.
function dt.SendLink(link)
  local edit = M.G("ChatFrameEditBox")
  local shown = false
  if edit then
    local ok, visible = pcall(edit.IsVisible, edit)
    shown = ok and visible and true or false
  end
  if shown and pcall(edit.Insert, edit, link) then return end
  if M.CallGlobal("ChatFrame_OpenChat", link) then return end
  M.Print(M.L("BAGS_DETAIL_LINK_NO_CHAT"))
end

-- The window goes first, so the chat is in view (user request, 2026-12-30). Not
-- a trade or a letter being written: closing those would cancel them.
function dt.Chat()
  local link = dt.Link()
  if not link then return end
  local mail, trade = M.mailWindow, M.tradeWindow
  dt.Close()
  if not (mail and mail.Writing()) and not (trade and trade.IsOpen()) then bw.Dismiss() end
  dt.SendLink(link)
end

function dt.Move()
  local e = dt.entry
  if not e or e.kind == "saved" then return end
  dt.Close()
  if dt.Guild(e) then
    M.guildBank.StartMove(e)
    return
  end
  bw.StartMove(e)
end

function dt.Favorite()
  local link = dt.Link()
  if not link then return end
  M.ToggleFavoriteLink(link)
  bw.Refresh()
end
