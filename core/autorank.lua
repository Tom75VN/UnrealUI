-- unrealUI :: core/autorank.lua
--
-- Action bar auto-fill, both clients:
--   * a new class ability goes to the first empty slot of the shown bars;
--   * a new rank replaces the previous highest rank wherever it is on a bar.
--
-- Nothing but an older rank of the same spell is ever replaced, and a lower
-- rank kept beside the highest one stays. Each ability is handled once per
-- character (UnrealUIProfileDB.autoRank = { name = highest rank seen }), so a
-- button the player removes is not put back. Turning the option off forgets
-- that list: turning it on again fills the bars afresh.
--
-- The slots offered to a new ability come from U.AutoRankSlots, set by
-- modules/actionbar.lua (desktop) and mobile/hudextra.lua (mobile).
--
-- PickupSpell + PlaceAction: actionbars.addon_place_autoshot_empty_slot.
-- Slot identity: spellbook.action_slot_spell_identity_tooltip_unverified.

if not UnrealUI then return end
local U = UnrealUI

local AR = {
  UPDATE = "autorank",
  POLL = 0.25,
  DELAY = 1,        -- s, to let a burst of spell events settle
  LOGIN_DELAY = 5,  -- s in the world before the action slots are trusted
  RETRY = 3,        -- s, while the cursor is carrying something
  LAST_SLOT = 119,  -- GameTooltip:SetAction and PlaceAction range
  DEFAULTS = { enabled = true },
}

function AR.Config()
  return U.ModuleConfig("autorank", AR.DEFAULTS)
end

function AR.Call(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3, r4 = pcall(fn, a, b)
  if not ok then return nil end
  return r1, r2, r3, r4
end

function AR.Truthy(value)
  return value ~= nil and value ~= false and value ~= 0
end

-- One entry per spell name in the player book, at its highest rank (0 when the
-- book numbers none). Ranks are not in slot order on this client
-- (spellbook.spell_ranks_not_always_ascending_in_slot_order).
function AR.Book()
  local bookType = U.G("BOOKTYPE_SPELL") or "spell"
  local byName, list = {}, {}
  local tabs = tonumber((AR.Call("GetNumSpellTabs"))) or 0
  local tab, index

  for tab = 1, tabs do
    local _, _, offset, count = AR.Call("GetSpellTabInfo", tab)
    offset, count = tonumber(offset), tonumber(count)
    if offset and count then
      for index = offset + 1, offset + count do
        local name, sub = AR.Call("GetSpellName", index, bookType)
        if type(name) == "string" and name ~= "" then
          local number = U.SpellRankNumber(sub) or 0
          local spell = byName[name]
          if not spell then
            spell = { name = name, rank = -1 }
            byName[name] = spell
            table.insert(list, spell)
          end
          if number > spell.rank then
            spell.rank, spell.index, spell.tab = number, index, tab
          end
        end
      end
    end
  end
  return list, bookType
end

-- name -> { { slot, rank }, ... } for every spell on a slot, or nil when the
-- slots cannot be read (then nothing is placed).
function AR.Bars()
  if type(U.G("HasAction")) ~= "function" then return nil end

  local bars, occupied, resolved, slot = {}, 0, 0, nil
  for slot = 1, AR.LAST_SLOT do
    if AR.Truthy((AR.Call("HasAction", slot))) then
      local macro = AR.Call("GetActionText", slot)
      if type(macro) ~= "string" or macro == "" then
        occupied = occupied + 1
        local name, sub = U.ActionSlotSpellName(slot)
        if name then
          resolved = resolved + 1
          if not bars[name] then bars[name] = {} end
          table.insert(bars[name], { slot = slot, rank = U.SpellRankNumber(sub) })
        end
      end
    end
  end

  if occupied > 0 and resolved == 0 then return nil end
  return bars
end

-- Puts `spell` on `slot`; true once the placement was sent.
function AR.Put(spell, bookType, slot)
  if U.CursorBusy() then return false end
  AR.Call("PickupSpell", spell.index, bookType)
  if not AR.Truthy((AR.Call("CursorHasSpell"))) then return false end
  AR.Call("PlaceAction", slot)
  -- Drops the replaced action, or the spell itself after a refused placement.
  AR.Call("ClearCursor")
  return true
end

function AR.Holds(spell, slot)
  local name, sub = U.ActionSlotSpellName(slot)
  return name == spell.name and (U.SpellRankNumber(sub) or 0) == spell.rank
end

-- `before` is the highest rank handled last time, nil for an ability not seen.
function AR.Upgrade(spell, bookType, slots, before)
  if spell.rank <= 0 then return true end

  local target, n = before, nil
  if not target then
    -- First sight: only when no slot holds the highest rank, the best one there.
    for n = 1, table.getn(slots) do
      local number = slots[n].rank
      if number and (not target or number > target) then target = number end
    end
  end
  if not target or target >= spell.rank then return true end

  local done = true
  for n = 1, table.getn(slots) do
    local slot = slots[n].slot
    if slots[n].rank == target and
       not (AR.Put(spell, bookType, slot) and AR.Holds(spell, slot)) then
      done = false
    end
  end
  return done
end

-- A new class ability (tab 1 is General) that can be used, on the first empty
-- slot. Full bars count as handled.
function AR.Add(spell, bookType)
  if not spell.tab or spell.tab <= 1 then return true end
  if AR.Truthy((AR.Call("IsSpellPassive", spell.index, bookType))) then return true end
  if type(U.AutoRankSlots) ~= "function" then return false end

  local slots, n = U.AutoRankSlots(), nil
  if table.getn(slots) == 0 then return false end -- no bar built yet
  for n = 1, table.getn(slots) do
    local slot = slots[n]
    if slot >= 1 and slot <= AR.LAST_SLOT and
       not AR.Truthy((AR.Call("HasAction", slot))) then
      if not AR.Put(spell, bookType, slot) then return false end
      if AR.Truthy((AR.Call("HasAction", slot))) then return true end
    end
  end
  return true
end

function AR.Pass()
  if not U.db or type(UnrealUIProfileDB) ~= "table" then return end
  if not AR.Config().enabled then
    UnrealUIProfileDB.autoRank = nil
    return
  end

  local list, bookType = AR.Book()
  -- An unloaded book must not read as "everything unlearned".
  if table.getn(list) == 0 then return end

  local known = UnrealUIProfileDB.autoRank
  if type(known) ~= "table" then known = {} end

  local seen, work, n = {}, {}, nil
  for n = 1, table.getn(list) do
    local spell = list[n]
    local before = known[spell.name]
    if before == nil or spell.rank > before then
      table.insert(work, spell)
      seen[spell.name] = before
    else
      seen[spell.name] = spell.rank
    end
  end

  if table.getn(work) > 0 then
    if U.CursorBusy() then
      AR.Schedule(AR.RETRY)
      return
    end
    local bars = AR.Bars()
    if not bars then return end

    for n = 1, table.getn(work) do
      local spell = work[n]
      local before = known[spell.name]
      local done
      if bars[spell.name] then
        done = AR.Upgrade(spell, bookType, bars[spell.name], before)
      elseif before == nil then
        done = AR.Add(spell, bookType)
      else
        done = true -- taken off the bars by the player: left off
      end
      if done then seen[spell.name] = spell.rank end
    end
  end

  UnrealUIProfileDB.autoRank = seen
end

function AR.Tick()
  if (tonumber((AR.Call("GetTime"))) or 0) < AR.due then return end
  U.UnregisterUpdate(AR.UPDATE)
  AR.Pass()
end

-- Never before the login wait is over.
function AR.Schedule(delay)
  if not AR.ready then return end
  local due = (tonumber((AR.Call("GetTime"))) or 0) + delay
  if due < AR.ready then due = AR.ready end
  AR.due = due
  U.RegisterUpdate(AR.UPDATE, AR.POLL, AR.Tick)
end

function AR.SpellsChanged()
  AR.Schedule(AR.DELAY)
end

U.RegisterEvent("PLAYER_ENTERING_WORLD", function()
  AR.ready = (tonumber((AR.Call("GetTime"))) or 0) + AR.LOGIN_DELAY
  AR.Schedule(AR.LOGIN_DELAY)
end)
U.RegisterEvent("SPELLS_CHANGED", AR.SpellsChanged)
U.RegisterEvent("LEARNED_SPELL_IN_TAB", AR.SpellsChanged)

function U.AutoRankEnabled()
  return AR.Config().enabled and true or false
end

function U.SetAutoRankEnabled(value)
  AR.Config().enabled = value and true or false
  if type(UnrealUIProfileDB) == "table" then UnrealUIProfileDB.autoRank = nil end
  if value then AR.Schedule(0) end
end
