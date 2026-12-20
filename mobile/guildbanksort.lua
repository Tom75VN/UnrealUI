-- unrealUI :: mobile/guildbanksort.lua
--
-- Mobile client: Sort and Stack for the shown guild bank tab (user request
-- 2026-12-20: "add the sort and stack function, for those who have the
-- permissions"). The tool buttons are guildbank.lua's; on only with the tab's
-- full access (deposit and withdraw items).
--
-- One move at a time, each a pick and a drop inside the tab
-- (PickupGuildBankItem twice). Every step reads the tab again and plans the
-- next move from what it holds, so a move the server merged or refused, or an
-- item someone else took, only changes the next plan:
--   Sort:  the order of the bag window's sort (M.ItemSortKey), bigger stacks
--          first, packed from the first slot.
--   Stack: the last part stack of an item onto its first.
-- A step waits for the moved slots to come back (GUILDBANKBAGSLOTS_CHANGED, or
-- a time out and a new query). The same move planned three times stops the
-- run. Not tested on this client: whether the server accepts moves inside a
-- tab, and that it counts none of them as withdrawals.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local gb, bw = M.guildBank, M.bags
if not gb or not bw then return end

gb.arrange = { id = "mobileguildbank.arrange", step = 0.15, wait = 4, tries = 3, moves = 400,
               keys = {}, keyCount = 0, maxStack = {} }
local ar = gb.arrange

-- Full access to the tab: what the guild bank asks to move its items.
function gb.CanArrange(tab)
  local _, _, viewable, deposit, withdrawals = gb.TabInfo(tab or gb.Current())
  return viewable and deposit and withdrawals ~= 0 and true or false
end

function gb.Arranging()
  return ar.run and true or false
end

-- ---------------------------------------------------------------------------
-- Reading the tab
-- ---------------------------------------------------------------------------
-- The item part of a link: the same item, whoever's link it is.
function ar.Key(link)
  local _, _, key = string.find(link, "(item:[%-%d:]+)")
  return key or link
end

-- Sort keys by link, capped (performance rules: caches).
function ar.SortKey(link)
  local key = ar.keys[link]
  if key then return key end
  if ar.keyCount > 500 then
    ar.keys, ar.keyCount = {}, 0
  end
  key = M.ItemSortKey(link)
  ar.keys[link] = key
  ar.keyCount = ar.keyCount + 1
  return key
end

function ar.MaxStack(key, link)
  local max = ar.maxStack[key]
  if max then return max end
  local ok, _, _, _, _, _, _, stack = pcall(GetItemInfo, link)
  max = ok and tonumber(stack) or 0
  if max > 0 then ar.maxStack[key] = max end
  return max
end

-- Fills run.slots; false while an item is locked or not yet known.
function ar.Read(run)
  local ready, slot = true
  for slot = 1, gb.slots do
    local s = run.slots[slot]
    local texture, count, locked = gb.ItemInfo(run.tab, slot)
    if texture then
      local link = gb.ItemLink(run.tab, slot)
      if locked or not link then ready = false end
      s.link, s.count = link, count
      s.key = link and ar.Key(link) or nil
    else
      s.link, s.count, s.key = nil, 0, nil
    end
  end
  return ready
end

-- ---------------------------------------------------------------------------
-- Plans: the next move as from, to; nil when there is none.
-- ---------------------------------------------------------------------------
function ar.Before(a, b)
  local slots = ar.run.slots
  local sa, sb = slots[a], slots[b]
  local ka, kb = ar.SortKey(sa.link), ar.SortKey(sb.link)
  if ka ~= kb then return ka < kb end
  if sa.count ~= sb.count then return sa.count > sb.count end
  return a < b
end

function ar.Same(a, b)
  return a.key == b.key and a.count == b.count
end

function ar.NextSort(run)
  local order, slots = run.order, run.slots
  local n, slot, i = 0
  for slot = 1, gb.slots do
    if slots[slot].link then
      n = n + 1
      order[n] = slot
    end
  end
  for i = table.getn(order), n + 1, -1 do table.remove(order, i) end
  table.sort(order, ar.Before)
  for i = 1, n do
    local want = slots[order[i]]
    if not ar.Same(slots[i], want) then
      for slot = i + 1, gb.slots do
        if ar.Same(slots[slot], want) then return slot, i end
      end
      return nil
    end
  end
  return nil
end

function ar.NextStack(run)
  local slots, first = run.slots, run.first
  local slot, key
  for key in pairs(first) do first[key] = nil end
  for slot = 1, gb.slots do
    local s = slots[slot]
    if s.key and s.count < ar.MaxStack(s.key, s.link) then
      if first[s.key] then
        -- The last part stack of the item goes onto its first.
        local last = slot
        local other
        for other = slot + 1, gb.slots do
          local o = slots[other]
          if o.key == s.key and o.count < ar.MaxStack(o.key, o.link) then last = other end
        end
        return last, first[s.key]
      end
      first[s.key] = slot
    end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- The run
-- ---------------------------------------------------------------------------
-- Pick and drop; a refused drop goes back where it came from.
function ar.Move(run, from, to)
  M.CallGlobal("PickupGuildBankItem", run.tab, from)
  if not M.CursorHasItem() then return false end
  M.CallGlobal("PickupGuildBankItem", run.tab, to)
  if M.CursorHasItem() then
    M.CallGlobal("PickupGuildBankItem", run.tab, from)
    if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
    return false
  end
  return true
end

function ar.Finish(result)
  local run = ar.run
  if not run then return end
  ar.run = nil
  M.UnregisterUpdate(ar.id)
  if result then M.Print(M.L(run.prefix .. "_" .. result)) end
  gb.Changed()
end

function ar.Step()
  local run = ar.run
  if not run then return end
  if not gb.IsOpen() or gb.Current() ~= run.tab then
    ar.Finish(nil)
    return
  end
  local now = GetTime()
  if run.waiting then
    if not run.changed and now - run.since < ar.wait then return end
    if not run.changed then M.CallGlobal("QueryGuildBankTab", run.tab) end
    run.waiting = false
  end
  -- The player's own item on the cursor: wait for it to be put down.
  if M.CursorHasItem() or not ar.Read(run) then
    if now - run.since > ar.wait * 3 then ar.Finish("FAILED") end
    return
  end
  local from, to = run.Next(run)
  if not from then
    ar.Finish(run.moves > 0 and "DONE" or "NOTHING")
    return
  end
  if from == run.from and to == run.to then
    run.tries = run.tries + 1
  else
    run.tries = 0
  end
  if run.tries >= ar.tries or run.moves >= ar.moves then
    ar.Finish("FAILED")
    return
  end
  run.from, run.to, run.since = from, to, now
  if not ar.Move(run, from, to) then
    run.tries = run.tries + 1
    return
  end
  run.moves = run.moves + 1
  run.waiting, run.changed = true, false
  gb.Changed()
end

function ar.Start(prefix, plan)
  bw.detail.Close()
  if ar.run or M.BagSortActive() or M.BagStackActive() or bw.emptying or bw.staging then
    M.Print(M.L("ITEMS_BUSY"))
    return
  end
  if M.CursorHasItem() then
    M.Print(M.L("BANK_SORT_CURSOR"))
    return
  end
  local tab = gb.Current()
  if not gb.CanArrange(tab) then return end
  gb.EndMove()
  local run = { tab = tab, prefix = prefix, Next = plan, slots = {}, order = {}, first = {},
                moves = 0, tries = 0, since = GetTime() }
  local slot
  for slot = 1, gb.slots do run.slots[slot] = {} end
  ar.run = run
  M.RegisterUpdate(ar.id, ar.step, ar.Step)
  gb.Changed()
end

function gb.Sort()
  ar.Start("GUILDBANK_SORT", ar.NextSort)
end

function gb.Stack()
  ar.Start("GUILDBANK_STACK", ar.NextStack)
end

-- The window hides or changes tab: the run ends without a word.
function gb.StopArrange()
  ar.Finish(nil)
end

local events = CreateFrame("Frame")
events:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
events:SetScript("OnEvent", function()
  if ar.run then ar.run.changed = true end
end)
