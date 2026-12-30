-- unrealUI :: core/itemsets.lua
--
-- Item set lines on item tooltips: set name and pieces worn, the piece list and
-- the set bonuses. The client's own tooltip has none of them, on mobile or
-- desktop (knowledge.json / mobile.tooltip_no_item_set_lines; user report
-- "请让套装装备显示套装效果！"). Both clients.
--
-- The item level line (core/itemlevel.lua) is added here too, above the set
-- block, on every piece of gear.
--
-- Data: core/itemsetdata.lua (vanilla sets). A bonus's text is read from the
-- client's own tooltip of its spell, so it is in the client's language.
--
--   GameTooltip, ItemRefTooltip              filled here
--   a module's own panel of scanned lines    S.Extend(tip, lines)
--
-- The comparison tooltips are left alone: modules/tooltip.lua appends the item
-- level and its change summary to them, and a set block on top would pass the
-- line limit.
--
-- Client behaviour (knowledge.json / tooltip.addline_stale_lines_and_overflow):
-- AddLine writes after the lines still shown from an older, longer tooltip,
-- and filling the 30th line empties the tooltip.
-- The stock gear slot refills GameTooltip again and again while it is hovered:
-- a line written a frame later was wiped before it was drawn, and the theme
-- rim kept the taller size (user screenshot, 2026-12-29). The lines are
-- therefore written in a post-hook of each item setter, in the same call; the
-- per-frame pass only catches a filling that went through none of them.
--
-- Worn pieces are the player's own, also on an inspected unit's item.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI then return end
local U = UnrealUI

local S = {
  FRAMES = { "GameTooltip", "ItemRefTooltip" },
  SETTERS = {
    "SetInventoryItem", "SetBagItem", "SetHyperlink", "SetMerchantItem",
    "SetBuybackItem", "SetLootItem", "SetLootRollItem", "SetQuestItem",
    "SetQuestLogItem", "SetAuctionItem", "SetAuctionSellItem",
    "SetTradePlayerItem", "SetTradeTargetItem", "SetInboxItem",
    "SetSendMailItem", "SetCraftItem", "SetTradeSkillItem", "SetAction",
  },
  LINES = 30,
  SET_AGE = 0.5,
  LAST = 29, -- the highest line that is safe to add
  SCANNER = "UnrealUIItemSetScanner",
  GOLD = { 1.00, 0.82, 0.00 },
  WORN = { 1.00, 1.00, 0.60 },
  MISSING = { 0.50, 0.50, 0.50 },
  GREEN = { 0.12, 1.00, 0.00 },
  GEAR_SLOTS = 19,
  -- Set headers written so far: core/itemcompare.lua stops reading stats there.
  headers = {},
  descriptions = {},
  watched = {},
  -- Client globals first; these when the client has none.
  FORMATS = {
    enUS = { ITEM_SET_NAME = "%s (%d/%d)", ITEM_SET_BONUS = "Set: %s",
             ITEM_SET_BONUS_GRAY = "(%d) Set: %s" },
    frFR = { ITEM_SET_NAME = "%s (%d/%d)", ITEM_SET_BONUS = "Ensemble : %s",
             ITEM_SET_BONUS_GRAY = "(%d) Ensemble : %s" },
    ruRU = { ITEM_SET_NAME = "%s (%d/%d)", ITEM_SET_BONUS = "Комплект: %s",
             ITEM_SET_BONUS_GRAY = "(%d) Комплект: %s" },
    zhCN = { ITEM_SET_NAME = "%s (%d/%d)", ITEM_SET_BONUS = "套装：%s",
             ITEM_SET_BONUS_GRAY = "(%d) 套装：%s" },
  },
}
U.itemSets = S

function S.Format(key, a, b, c)
  local format = U.G(key)
  if type(format) == "string" then
    local ok, text = pcall(string.format, format, a, b, c)
    if ok then return text end
  end
  if not S.locale then
    local ok, locale = pcall(GetLocale)
    S.locale = ok and S.FORMATS[locale] and locale or "enUS"
  end
  return string.format(S.FORMATS[S.locale][key], a, b, c)
end

function S.ItemID(link)
  if type(link) == "number" then return link end
  if type(link) ~= "string" then return nil end
  local _, _, id = string.find(link, "item:(%d+)")
  return tonumber(id)
end

-- item id -> set id, and item name -> item id, built on first use.
function S.Index()
  if S.byItem then return S.byItem end
  local data = U.itemSetData
  local byItem, byName = {}, {}
  local id, set, i
  for id, set in pairs(data and data.sets or {}) do
    for i = 1, table.getn(set.items) do byItem[set.items[i]] = id end
  end
  for id, set in pairs(data and data.items or {}) do byName[set] = id end
  S.byItem, S.byName = byItem, byName
  return byItem
end

-- The mobile scanner hangs under a hidden holder (mobile/bagscore.lua).
function S.Scan(read, value)
  local host = UnrealUIMobile
  if not (host and host.CreateScannerTooltip) then host = U end
  if S.tip == nil then S.tip = host.CreateScannerTooltip(S.SCANNER) or false end
  if not S.tip then return nil end
  return host.ScanWithTooltip(S.tip, read, value)
end

-- A spell tooltip's last line is its description.
function S.ReadSpell(tip, spell)
  if not pcall(tip.SetHyperlink, tip, "spell:" .. spell) then return nil end
  local ok, count = pcall(tip.NumLines, tip)
  local i
  for i = ok and tonumber(count) or 0, 2, -1 do
    local text = U.TooltipLineText(S.SCANNER, "Left", i)
    if text then return text end
  end
  return nil
end

function S.Description(spell)
  local text = S.descriptions[spell]
  if text then return text end
  text = S.Scan(S.ReadSpell, spell)
  if text then S.descriptions[spell] = text end
  return text
end

-- Item ids the player wears.
function S.Worn()
  local worn = {}
  local slot
  for slot = 1, S.GEAR_SLOTS do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    local id = ok and S.ItemID(link)
    if id then worn[id] = true end
  end
  return worn
end

function S.PieceName(id)
  local ok, name = pcall(GetItemInfo, id)
  if ok and type(name) == "string" and name ~= "" then return name end
  return U.itemSetData.items[id]
end

-- The set lines of `item` (link or id) as { text, color }, or nil.
function S.Lines(item)
  local id = S.ItemID(item)
  local set = id and S.Index()[id]
  if not set then return nil end
  local data = U.itemSetData
  local entry = data.sets[set]
  local worn, count = S.Worn(), 0
  local pieces = {}
  local i
  for i = 1, table.getn(entry.items) do
    local piece = entry.items[i]
    local name = S.PieceName(piece)
    if worn[piece] then count = count + 1 end
    if name then
      table.insert(pieces, { text = "  " .. name, color = worn[piece] and S.WORN or S.MISSING,
                             piece = true })
    end
  end

  local header = S.Format("ITEM_SET_NAME", data.names[set] or "?", count,
                          table.getn(entry.items))
  S.headers[header] = true
  local lines = { { text = " ", color = S.GOLD },
                  { text = header, color = S.GOLD, header = true } }
  for i = 1, table.getn(pieces) do table.insert(lines, pieces[i]) end
  table.insert(lines, { text = " ", color = S.GOLD })
  for i = 1, table.getn(entry.bonus), 2 do
    local need = entry.bonus[i]
    local text = S.Description(entry.bonus[i + 1])
    if text then
      if count >= need then
        table.insert(lines, { text = S.Format("ITEM_SET_BONUS", text), color = S.GREEN,
                              wrap = 1 })
      else
        table.insert(lines, { text = S.Format("ITEM_SET_BONUS_GRAY", need, text),
                              color = S.MISSING, wrap = 1 })
      end
    end
  end
  return lines
end

-- The item a filled tooltip shows: its own answer, else its first line's name.
function S.TooltipItem(tip, name)
  if type(tip.GetItem) == "function" then
    local ok, _, link = pcall(tip.GetItem, tip)
    local id = ok and S.ItemID(link)
    if id then return id end
  end
  S.Index()
  local title = U.TooltipLineText(name, "Left", 1)
  return title and S.byName[title] or nil
end

-- A module's scanned lines, with the item level and the set lines of the item
-- on `tip` added.
function S.Extend(tip, lines)
  if not (tip and lines) then return lines end
  local ok, name = pcall(tip.GetName, tip)
  if not ok or not name then return lines end
  local item = S.TooltipItem(tip, name)
  local level = U.itemLevel.Line(item)
  if level then table.insert(lines, { text = level, color = S.GOLD }) end
  local set = S.Lines(item)
  local i
  for i = 1, set and table.getn(set) or 0 do table.insert(lines, set[i]) end
  return lines
end

local function Count(tip)
  local ok, count = pcall(tip.NumLines, tip)
  return ok and tonumber(count) or 0
end

-- A line's text, the region and its getter looked up once: Apply runs every
-- frame while the tooltip is up.
function S.Text(state, index)
  local region = state.regions[index]
  if not region then
    region = U.G(state.name .. "TextLeft" .. index)
    if not region then return nil end
    state.regions[index], state.getters[index] = region, region.GetText
  end
  local ok, text = pcall(state.getters[index], region)
  return ok and text or nil
end

-- Empties the line regions from `first` on. A refill can run every frame, so
-- the regions are looked up once and one already hidden costs a single read.
function S.HideFrom(state, first)
  local side, i
  for side = 1, 2 do
    local list = state.sides[side]
    for i = first, S.LINES do
      local line = list[i]
      if not line then
        local region = U.G(state.name .. (side == 1 and "TextLeft" or "TextRight") .. i)
        line = { region = region, shown = region and region.IsShown }
        list[i] = line
      end
      if line.region then
        local ok, shown = pcall(line.shown, line.region)
        if not ok or shown then
          pcall(line.region.SetText, line.region, "")
          pcall(line.region.Hide, line.region)
        end
      end
    end
  end
end

local function Without(lines, key, value)
  local kept = {}
  local i
  for i = 1, table.getn(lines) do
    if lines[i][key] ~= value then table.insert(kept, lines[i]) end
  end
  return kept
end

-- The set block cut to `room` lines: the blank rows go first, then the piece
-- list (a large tier set on a long item).
function S.Fit(lines, room)
  if table.getn(lines) > room then lines = Without(lines, "text", " ") end
  if table.getn(lines) > room then lines = Without(lines, "piece", true) end
  -- On a copy: the caller keeps the whole block (S.SetEntries).
  if table.getn(lines) > room then lines = Without(lines, "none", true) end
  while table.getn(lines) > math.max(room, 0) do table.remove(lines) end
  return lines
end

-- Whether the line is on the tooltip; without `text`, any set header (its worn
-- count may have changed since it was written).
function S.Find(state, text, count)
  local i
  for i = 2, count do
    local line = S.Text(state, i)
    if line and (line == text or not text and S.headers[line]) then return true end
  end
  return false
end

-- The item level line's entry, kept while the item stays the same.
function S.LevelEntry(state, item)
  if state.item ~= item then
    state.item = item
    state.level.text = U.itemLevel.Line(item)
  end
  return state.level.text and state.level or nil
end

-- The item's set block, read again only every SET_AGE seconds: a hovered gear
-- slot can refill its tooltip every frame.
function S.SetEntries(state, item)
  if not item then return nil end
  local now = GetTime()
  if state.setItem ~= item or now - state.setAt > S.SET_AGE then
    state.setItem, state.setAt, state.set = item, now, S.Lines(item)
  end
  return state.set
end

-- Adds the lines to a shown tooltip, once per filling. Always looked for first,
-- after a setter too: clicking the same chat link again leaves the lines of the
-- open window in place (user screenshot, 2026-12-30).
function S.Apply(name)
  local state = S.watched[name]
  local tip = state and state.tip
  if not tip then return end
  local ok, count = pcall(state.numLines, tip)
  if not ok or not count or count == 0 then return end
  local title = S.Text(state, 1)
  if count == state.count and title == state.title and
     (not state.header or S.Text(state, state.index) == state.header) then
    return
  end
  state.header, state.title, state.count = nil, title, count

  local item = S.TooltipItem(tip, name)
  local add = state.add
  local i
  for i = table.getn(add), 1, -1 do table.remove(add) end
  local level = S.LevelEntry(state, item)
  if level and count < S.LAST and not S.Find(state, level.text, count) then
    table.insert(add, level)
  end
  local set = S.SetEntries(state, item)
  if set and not S.Find(state, nil, count) then
    set = S.Fit(set, S.LAST - count - table.getn(add))
    for i = 1, table.getn(set) do table.insert(add, set[i]) end
  end
  if table.getn(add) == 0 then return end
  -- The Classic price row stands in height it added to the tooltip
  -- (modules/itemprice.lua, desktop): taken off, then put under the new lines.
  local priced = U.SuspendItemPrice and U.SuspendItemPrice(tip)
  S.HideFrom(state, count + 1)
  for i = 1, table.getn(add) do
    local color = add[i].color
    -- The last argument wraps a long bonus instead of widening the tooltip.
    pcall(tip.AddLine, tip, add[i].text, color[1], color[2], color[3], add[i].wrap)
    if add[i].header then state.header, state.index = add[i].text, count + i end
  end
  -- Show resizes the frame to the added lines.
  pcall(tip.Show, tip)
  if priced then U.ResumeItemPrice(tip) end
  state.count = Count(tip)
end

function S.Forget(name)
  local state = S.watched[name]
  if state then state.header, state.title, state.count = nil, nil, nil end
end

-- hooksecurefunc takes a widget method (api.wotlk_335_ports_wotlkports_v1).
function S.HookSetters(name, tip)
  if type(hooksecurefunc) ~= "function" then return end
  local function Filled()
    S.Forget(name)
    S.Apply(name)
  end
  local i
  for i = 1, table.getn(S.SETTERS) do
    if type(tip[S.SETTERS[i]]) == "function" then
      pcall(hooksecurefunc, tip, S.SETTERS[i], Filled)
    end
  end
end

-- A child frame runs only while its tooltip is shown, and sees a refill of an
-- already shown one.
function S.Watch(name)
  local tip = U.G(name)
  if not tip or S.watched[name] then return end
  local state = { tip = tip, name = name, numLines = tip.NumLines,
                  regions = {}, getters = {}, sides = { {}, {} }, add = {},
                  -- `header`: the line whose loss shows the tooltip was
                  -- filled again.
                  level = { color = S.GOLD, header = true } }
  S.watched[name] = state
  S.HookSetters(name, tip)
  local ok, child = pcall(CreateFrame, "Frame", nil, tip)
  if not ok or not child then return end
  state.child = child
  -- The write waits a frame, so the client's own filling is finished.
  child:SetScript("OnShow", function() S.Forget(name) end)
  child:SetScript("OnHide", function() S.Forget(name) end)
  child:SetScript("OnUpdate", function() S.Apply(name) end)
end

local n
for n = 1, table.getn(S.FRAMES) do S.Watch(S.FRAMES[n]) end
