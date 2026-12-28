-- unrealUI :: core/targetrange.lua
--
-- Distance to the current target, for the nameplates on both clients
-- (modules/nameplates.lua, mobile/nameplateparts.lua), and beside the target
-- frame (modules/unitframes.lua) while the target's nameplate is not up.
--
-- No call returns yards to a mob: GetPlayerMapPosition("target") is 0, 0 and
-- the client registers no distance function
-- (knowledge.json map.target_position_zero_no_unit_distance). Two layers:
--
-- 1. A band ("28-30 yd") from range checks that each say only inside/outside:
--    * CheckInteractDistance("target", 1): every index below 4 is one range
--      and 4 is always false (documentation). It flipped in the same 0.05 s
--      sample as a melee spell, both ways
--      (combat.autoshot_min_range_read_leads_server): melee reach, not
--      Vanilla's 10 yd.
--    * IsActionInRange(slot) for every ranged spell on the action bars, with
--      the yards from GetSpellInfo (documented, not runtime-verified).
-- 2. A position for a target that stands still. The player's map position
--    moves in whole yards (input.map_position_quantized_to_one_yard), so its
--    smallest steps give the map's yards. Each band read is a ring around the
--    player that holds the target; rings read from different places leave a
--    yard or two of candidate cells, which gives one number. A target that
--    moves empties the cells and they restart from the band; the shown value
--    never leaves the band. Moving is seen as a band change further than the
--    player walked, or the target's nameplate drifting on screen while the
--    player stands still: no movement input (IsPlayerMoving), same yard and
--    facing for a few reads, so a first step that stays inside one yard is not
--    taken for the target walking. A drift only hides the number and keeps
--    the cells: a camera turn or an idle animation moves the plate too, so the
--    next band change decides (it lands where the cells said: the number is
--    back; elsewhere: restart). U.TargetRangeDebug() prints why the number
--    went.
--    The cells stay where the target stands, so the number follows the
--    player's own position past the farthest spell range and the nameplate's
--    reach. Out there nothing says the target walked (no range answer flips,
--    no plate to drift): the number holds until the next answer contradicts
--    it.
--
-- A spell's "out of range" counts only after it has answered "in range" for the
-- same side (attackable or not) once this session: whether the client answers 0
-- or nil for a spell that cannot be cast on that unit is not measured.

if not UnrealUI then return end
local U = UnrealUI

local TR = {
  INTERVAL = 0.2,
  SLOTS = 120,
  MELEE = 5,          -- GetSpellInfo gives 0 / 0 for melee spells
  slots = {},         -- slot -> { key, min, max }, false for no usable spell
  proven = {},        -- spell key .. side -> true

  TOL = 1.5,          -- yards: whole-yard positions plus the units' reach
  EXACT = 3,          -- cells spread over this many yards or less: one number
  EXACT_KEEP = 5,     -- a number already shown stays up to this spread
  RING = 45,          -- no cells seeded for a band reaching farther
  ASPECT = 1.5,       -- zone maps are 3:2: a yard is 1.5 times as tall in y
  STEP_MIN = 0.000001,-- map units; smaller moves are float noise
  STEP_MAX = 0.01,    -- larger moves (teleport, map change) teach no scale
  CONFIRM = 4,        -- moves that agree before a scale is used
  DRIFT = 6,          -- UI units the plate may wander while the player stands
  SETTLE = 2,         -- still reads before the plate is anchored (camera eases)
  HOLD = 2,           -- still reads a drift must last to count
  DOUBT = 3,          -- disagreeing moves in a row that replace a known scale
  PLATE_KEEP = 0.5,   -- seconds the target's plate counts as up after it asked
  YARDS_MIN = 400,    -- plausible map widths in yards
  YARDS_MAX = 80000,
  scale = {},         -- map key -> map x units per yard
  agree = {},         -- map key -> moves that agreed with that scale
  doubt = {},         -- map key -> disagreeing moves in a row
  why = {}, whyAt = {}, whyA = {}, whyB = {}, whyNext = 1, -- last restarts
  cx = {}, cy = {},   -- candidate target cells, map yards
  cells = 0,
}

local function Truthy(value)
  return value and value ~= 0 and value ~= "" and true or false
end

function TR.Query(name, a, b)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, a, b)
  if not ok then return nil end
  return value
end

function TR.SpellRange(query)
  local fn = U.G("GetSpellInfo")
  if type(fn) ~= "function" then return nil end
  local ok, name, _, _, _, _, _, _, low, high = pcall(fn, query)
  if not ok or not name then return nil end
  return tonumber(low), tonumber(high)
end

function TR.ReadSlot(slot)
  if not Truthy(TR.Query("HasAction", slot)) then return false end
  -- Auto Attack always answers 1 and measures nothing.
  if Truthy(TR.Query("IsAttackAction", slot)) then return false end
  if not Truthy(TR.Query("ActionHasRange", slot)) then return false end
  if type(U.ActionSlotSpellName) ~= "function" then return false end
  local name, rank = U.ActionSlotSpellName(slot)
  if not name then return false end
  local key = name
  if rank and rank ~= "" then key = name .. "(" .. rank .. ")" end
  local low, high = TR.SpellRange(key)
  if not high then low, high = TR.SpellRange(name) end
  if not high then return false end
  low = low or 0
  if high <= 0 then low, high = 0, TR.MELEE end
  return { key = key, min = low, max = high, slot = slot }
end

-- One probe per spell; slots already read keep their answer until the client
-- says the slot changed.
function TR.Probes()
  if TR.list then return TR.list end
  local list, seen = {}, {}
  local slot
  for slot = 1, TR.SLOTS do
    local entry = TR.slots[slot]
    if entry == nil then
      entry = TR.ReadSlot(slot)
      TR.slots[slot] = entry
    end
    if entry and not seen[entry.key] then
      seen[entry.key] = true
      table.insert(list, entry)
    end
  end
  TR.list = list
  return list
end

-- U.TargetRangeText(10, 30) -> "10-30 yd", (27, 27) -> "27 yd"; nil with
-- neither bound.
function U.TargetRangeText(low, high)
  local text
  low = low and math.floor(low + 0.5) or 0
  high = high and math.floor(high + 0.5) or nil
  if high and low >= high then
    text = tostring(high)
  elseif high and low > 0 then
    text = low .. "-" .. high
  elseif high then
    text = "<" .. high
  elseif low > 0 then
    text = low .. "+"
  else
    return nil
  end
  return U.L("NP_DISTANCE_YARDS", text)
end

-- The band from range checks: low, high in yards (high nil past every range).
function TR.Band()
  local low, high = 0, nil
  if type(U.G("CheckInteractDistance")) == "function" then
    if Truthy(TR.Query("CheckInteractDistance", "target", 1)) then
      high = TR.MELEE
    else
      low = TR.MELEE
    end
  end

  local side = Truthy(TR.Query("UnitCanAttack", "player", "target")) and
               ":attack" or ":help"
  local list = TR.Probes()
  local gated  -- minimum-range spells that answered out, read after the rest
  local i
  for i = 1, table.getn(list) do
    local probe = list[i]
    local answer = TR.Query("IsActionInRange", probe.slot)
    if answer == true or answer == 1 then
      TR.proven[probe.key .. side] = true
      if not high or probe.max < high then high = probe.max end
      if probe.min > low then low = probe.min end
    elseif (answer == 0 or answer == false) and TR.proven[probe.key .. side] then
      if probe.min <= 0 then
        if probe.max > low then low = probe.max end
      else
        gated = gated or {}
        table.insert(gated, probe)
      end
    end
  end

  -- Out of a minimum-range spell is either too close or too far; the other
  -- bounds say which.
  if gated then
    for i = 1, table.getn(gated) do
      local probe = gated[i]
      if high and high <= probe.max then
        if probe.min < high then high = probe.min end
      elseif low >= probe.min and probe.max > low then
        low = probe.max
      end
    end
  end

  -- A positive answer outranks a negative one that contradicts it.
  if high and low >= high then low = 0 end
  return low, high
end

-- Map key of the viewed map: positions from two maps never mix.
function TR.MapKey()
  local continent = tonumber(TR.Query("GetCurrentMapContinent")) or 0
  local zone = tonumber(TR.Query("GetCurrentMapZone")) or 0
  return continent * 1000 + zone
end

-- Two moves are whole multiples of the yard; Euclid on them leaves the yard.
function TR.CommonStep(a, b)
  local i
  for i = 1, 6 do
    if b < a then a, b = b, a end
    local n = math.floor(b / a + 0.5)
    local rest = math.abs(b - n * a)
    if rest < a * 0.15 then return a end
    if rest < TR.STEP_MIN then return nil end
    b = rest
  end
  return nil
end

function TR.LearnStep(key, d)
  if d < TR.STEP_MIN or d > TR.STEP_MAX then return end
  local step = TR.scale[key]
  if not step then
    TR.scale[key], TR.agree[key] = d, 0
    return
  end
  local common = TR.CommonStep(step, d)
  if not common then return end
  if common < step * 0.85 then
    -- One odd move (a knockback, a server correction) does not undo a scale
    -- that many moves agreed on.
    if TR.agree[key] >= TR.CONFIRM then
      TR.doubt[key] = (TR.doubt[key] or 0) + 1
      if TR.doubt[key] < TR.DOUBT then return end
      TR.Why("rescale")
    end
    TR.scale[key], TR.agree[key], TR.doubt[key] = common, 0, 0
  else
    TR.agree[key], TR.doubt[key] = TR.agree[key] + 1, 0
  end
end

-- Player position in map yards, and the map key; nil until the map's yard is
-- known.
function TR.Position()
  local fn = U.G("GetPlayerMapPosition")
  if not fn then return nil end
  local ok, x, y = pcall(fn, "player")
  x, y = tonumber(x), tonumber(y)
  if not ok or not x or not y or (x == 0 and y == 0) then
    TR.lastKey = nil
    return nil
  end
  local key = TR.MapKey()
  if key == TR.lastKey then
    local dx, dy = math.abs(x - TR.lastX), math.abs(y - TR.lastY)
    if dx > 0 then TR.LearnStep(key, dx) end
    if dy > 0 then TR.LearnStep(key, dy / TR.ASPECT) end
  end
  TR.lastKey, TR.lastX, TR.lastY = key, x, y

  local step = TR.scale[key]
  if not step or TR.agree[key] < TR.CONFIRM then return nil end
  local yards = 1 / step
  if yards < TR.YARDS_MIN or yards > TR.YARDS_MAX then return nil end
  return x * yards, y * yards / TR.ASPECT, key
end

-- Every 1-yard cell inside the band around the player.
function TR.Seed(px, py, low, high)
  local cx, cy = TR.cx, TR.cy
  local n = 0
  local lo, hi = low - TR.TOL, high + TR.TOL
  if high <= TR.RING then
    local lo2 = lo > 0 and lo * lo or 0
    local hi2 = hi * hi
    local r = math.floor(hi)
    local i, j
    for i = -r, r do
      for j = -r, r do
        local d2 = i * i + j * j
        if d2 >= lo2 and d2 <= hi2 then
          n = n + 1
          cx[n], cy[n] = px + i, py + j
        end
      end
    end
  end
  TR.cells = n
end

-- Keeps the cells the band allows from here; nearest, farthest and mean
-- distance of those kept (nil with none left), then, with wantMean, the
-- mean of all cells before the cut. Squared distances first: a fresh ring
-- holds thousands of cells.
function TR.Filter(px, py, low, high, wantMean)
  local cx, cy = TR.cx, TR.cy
  local lo = low - TR.TOL
  local lo2 = lo > 0 and lo * lo or 0
  local hi2 = high and (high + TR.TOL) * (high + TR.TOL)
  local sqrt = math.sqrt
  local count, tight = TR.cells, wantMean
  local n, sum, all, near, far = 0, 0, 0, nil, nil
  local i
  for i = 1, count do
    local x, y = cx[i], cy[i]
    local dx, dy = x - px, y - py
    local d2 = dx * dx + dy * dy
    if tight then all = all + sqrt(d2) end
    if d2 >= lo2 and (not hi2 or d2 <= hi2) then
      local d = sqrt(d2)
      n = n + 1
      cx[n], cy[n] = x, y
      sum = sum + d
      if not near or d < near then near = d end
      if not far or d > far then far = d end
    end
  end
  TR.cells = n
  if n == 0 then return nil, nil, nil, all / count end
  return near, far, sum / n, all / count
end

-- a, b: numbers worth seeing next to the reason, or nil.
function TR.Why(reason, a, b)
  local i = TR.whyNext
  TR.why[i], TR.whyAt[i], TR.whyA[i], TR.whyB[i] = reason, GetTime(), a, b
  TR.whyNext = i < 8 and i + 1 or 1
end

function TR.Forget()
  TR.cells, TR.tight, TR.prevLow, TR.prevHigh = 0, false, nil, nil
  TR.confirmed, TR.suspect, TR.plate = false, false, nil
end

-- True when the target's nameplate drifted on screen while the player stood
-- still: no movement input, same yard and facing for SETTLE reads before the
-- anchor and HOLD reads with the drift.
function TR.PlateDrifted(plate, px, py)
  local facing = TR.Query("GetPlayerFacing")
  if Truthy(TR.Query("IsPlayerMoving")) or plate ~= TR.plate or
     px ~= TR.stillX or py ~= TR.stillY or facing ~= TR.stillFacing then
    TR.plate, TR.stillX, TR.stillY, TR.stillFacing = plate, px, py, facing
    TR.still, TR.plateX, TR.driftAt = 0, nil, nil
    return false
  end
  TR.still = TR.still + 1
  local getCenter = plate and plate.GetCenter
  if TR.still < TR.SETTLE or not getCenter then return false end
  local ok, x, y = pcall(getCenter, plate)
  x, y = ok and tonumber(x), ok and tonumber(y)
  if not x or not y then return false end
  if not TR.plateX then
    TR.plateX, TR.plateY = x, y
    return false
  end
  local dx, dy = x - TR.plateX, y - TR.plateY
  if dx * dx + dy * dy <= TR.DRIFT * TR.DRIFT then
    TR.driftAt = nil
    return false
  end
  TR.driftAt = TR.driftAt or TR.still
  if TR.still - TR.driftAt < TR.HOLD then return false end
  TR.plateX, TR.plateY, TR.driftAt = x, y, nil
  return true, dx, dy
end

-- Narrows the band with the target's candidate cells; plate is the target's
-- native nameplate, or nil.
function TR.Locate(low, high, plate)
  local had = TR.cells > 0
  local px, py, key = TR.Position()
  if not px then
    if had then TR.Why("no position") end
    TR.Forget()
    return low, high
  end
  if key ~= TR.cellKey then
    if had then TR.Why("map changed") end
    TR.Forget()
    TR.cellKey = key
  end

  -- A still target's distance changes by no more than the player moved since
  -- the last read: right after the band changes, that leaves a thin ring at
  -- the crossed edge. A band further away than that means the target moved.
  local cutLow, cutHigh, why, crossed = low, high, nil, false
  if TR.prevLow then
    crossed = low ~= TR.prevLow or high ~= TR.prevHigh
    local dx, dy = px - TR.prevX, py - TR.prevY
    local step = math.sqrt(dx * dx + dy * dy)
    if TR.prevLow - step > cutLow then cutLow = TR.prevLow - step end
    if TR.prevHigh and (not cutHigh or TR.prevHigh + step < cutHigh) then
      cutHigh = TR.prevHigh + step
    end
    if cutHigh and cutLow > cutHigh + 2 * TR.TOL then why = "band jumped" end
  end
  TR.prevLow, TR.prevHigh, TR.prevX, TR.prevY = low, high, px, py
  local drifted, driftX, driftY = TR.PlateDrifted(plate, px, py)
  if drifted and had and not why then
    if TR.confirmed then
      TR.Why("plate drifted", driftX, driftY)
      TR.suspect = true
    end
    TR.confirmed = false
  end

  local wasTight = TR.tight
  local near, far, mean, before
  if TR.cells > 0 and not why then
    near, far, mean, before = TR.Filter(px, py, cutLow, cutHigh,
                                        TR.tight or TR.suspect)
    -- A tight fix the band now puts out of reach: the target moved. Cutting
    -- would only drag the fix to the band's edge.
    if TR.tight and (before < low - TR.TOL or
                     (high and before > high + TR.TOL)) then
      near, why = nil, "fix out of band"
      TR.whyMean, TR.whyEdge = before, before < low and low or high
    elseif not near then
      why = "no cell left"
    elseif TR.suspect and crossed then
      -- After a plate drift, the band change has to land where the cells
      -- said: elsewhere, the target did walk.
      if before < cutLow - TR.TOL or (cutHigh and before > cutHigh + TR.TOL) then
        near, why = nil, "moved after drift"
      end
      TR.suspect = false
    end
  end
  TR.tight = false
  if not near then
    -- New target, or it moved: start again from the band.
    if why and had then
      if why == "fix out of band" then
        TR.Why(why, TR.whyMean, TR.whyEdge)
      else
        TR.Why(why)
      end
    end
    if high then TR.Seed(px, py, low, high) else TR.cells = 0 end
    TR.confirmed, TR.suspect = false, false
    return low, high
  end
  -- Cells a walking target left behind can agree with a wide band for a
  -- while; they are believed once a band change has landed where they said.
  if crossed then TR.confirmed = true end
  if not TR.confirmed then return low, high end

  -- No high past the farthest range: the cells alone bound the far side.
  local a = near > low and near or low
  local b = far
  if high and far > high then b = high end
  -- The cells form a short arc: seen along it, their spread grows.
  if b - a <= (wasTight and TR.EXACT_KEEP or TR.EXACT) then
    TR.tight = true
    if mean < low then
      mean = low
    elseif high and mean > high then
      mean = high
    end
    return mean, mean
  end
  return a, b
end

function TR.Measure(plate)
  if not Truthy(TR.Query("UnitExists", "target")) then return nil end
  if Truthy(TR.Query("UnitIsUnit", "target", "player")) then return nil end
  local low, high = TR.Band()
  TR.bandLow, TR.bandHigh = low, high
  return TR.Locate(low, high, plate)
end

-- The distance for the current target as shown text, or nil; plate is the
-- target's native nameplate. Read at most every INTERVAL seconds; nameplates
-- ask on every refresh (0.1 s on both clients) while the target's plate is
-- shown, the target frame on its own tick once it is not.
function U.TargetRange(plate)
  local now = GetTime()
  if plate then TR.seenAt = now end
  if TR.at and now >= TR.at and now - TR.at < TR.INTERVAL then
    return TR.text
  end
  TR.at = now
  local low, high = TR.Measure(plate)
  if not low then
    TR.text, TR.shownLow, TR.shownHigh = nil, nil, nil
    return nil
  end
  low = math.floor(low + 0.5)
  high = high and math.floor(high + 0.5) or false
  if low ~= TR.shownLow or high ~= TR.shownHigh then
    TR.shownLow, TR.shownHigh = low, high
    TR.text = U.TargetRangeText(low, high or nil)
  end
  return TR.text
end

-- The target frame's text, or nil: the distance while the nameplates'
-- "Show target distance" is on and the target's plate is not up to show it
-- (out of its reach, or plates hidden). Both clients' nameplates keep that
-- option in the desktop's saved table (U.ModuleConfig "nameplates").
function U.TargetRangeOffPlate()
  local db = U.db
  local modules = db and db.modules
  local nameplates = modules and modules.nameplates
  if not nameplates or not nameplates.showDistance then return nil end
  if TR.seenAt and GetTime() - TR.seenAt < TR.PLATE_KEEP then return nil end
  return U.TargetRange()
end

-- /script UnrealUI.TargetRangeDebug(): map yards learned, cells, the band,
-- what the number still waits for, and why it last went, newest first
-- (plate drift: screen move x, y; fix out of band: fix, band edge).
function U.TargetRangeDebug()
  local key = TR.lastKey
  local step = key and TR.scale[key]
  local agree = key and TR.agree[key] or 0
  U.Print(string.format("Target distance: map %s, map yards %s (%d moves agree), %d cells%s",
    tostring(key), step and string.format("%.1f", 1 / step) or "?", agree,
    TR.cells, TR.confirmed and ", confirmed" or ""))
  local hasTarget = Truthy(TR.Query("UnitExists", "target"))
  local hint
  if not hasTarget then
    hint = "select a target"
  elseif not step or agree < TR.CONFIRM then
    hint = "walk a few steps with the target selected (learns the map yards)"
  elseif not TR.bandHigh and TR.cells == 0 then
    hint = "no spell on your bars reaches it: a range only"
  elseif TR.bandHigh and TR.bandHigh > TR.RING and TR.cells == 0 then
    hint = "come within " .. TR.RING .. " yd"
  elseif not TR.confirmed then
    hint = "walk around it until the range changes"
  else
    hint = "none"
  end
  U.Print(string.format("  band %s, %d range spells on bars; next: %s",
    hasTarget and tostring(U.TargetRangeText(TR.bandLow, TR.bandHigh) or "none") or "-",
    TR.list and table.getn(TR.list) or 0, hint))
  local now, i, n = GetTime(), TR.whyNext, 0
  for n = 1, 8 do
    i = i > 1 and i - 1 or 8
    if TR.why[i] then
      local extra = ""
      if TR.whyA[i] then
        extra = string.format(" (%.1f, %.1f)", TR.whyA[i], TR.whyB[i] or 0)
      end
      U.Print(string.format("  %.1fs ago: %s%s", now - TR.whyAt[i], TR.why[i],
                            extra))
    end
  end
end

-- ---------------------------------------------------------------------------
-- Group members out of range (user request, 2026-12-28): the party rows
-- (modules/unitframes.lua) and the raid cells (modules/raidframes.lua)
--
-- One limit for every class: 40 yd, the reach of the healing spells. Spells
-- differ, but one frame shows one state, as Retail's group frames do. Layers,
-- first answer wins:
--   1. No world object (U.UnitObjectVisible): far away.
--   2. The member is the current target: the action-bar band says which side
--      of the limit. Works in dungeons.
--   3. Both map positions, in yards. A party member's position is documented,
--      not runtime-verified; 0, 0 is no answer (dungeons, another map).
-- No answer means in range: a row is never dimmed on a guess. The player's
-- own row or cell is never out of range, whatever a spell says of oneself.
-- ---------------------------------------------------------------------------
local PR = {
  RANGE = 40,
  BACK = 2,       -- yards past RANGE before a member in range counts as out
  CONFIRM = 12,   -- moves behind the map's yard; more than the target's number,
                  -- because an even pace can fake a scale of 2 yards at first
  out = {},       -- unit -> last answer from the positions
}

function PR.ByTarget(unit)
  if not Truthy(TR.Query("UnitIsUnit", "target", unit)) then return nil end
  local low, high = TR.Band()
  if high and high <= PR.RANGE then return false end
  if low >= PR.RANGE then return true end
  return nil
end

function PR.ByPosition(unit)
  -- One player read per tick serves every member; it also learns the yard.
  local now = GetTime()
  if PR.at ~= now then
    PR.at = now
    PR.x, PR.y, PR.key = TR.Position()
  end
  if not PR.x or TR.agree[PR.key] < PR.CONFIRM then return nil end
  local fn = U.G("GetPlayerMapPosition")
  local ok, x, y = pcall(fn, unit)
  x, y = tonumber(x), tonumber(y)
  if not ok or not x or not y or (x == 0 and y == 0) then return nil end
  local yards = 1 / TR.scale[PR.key]
  local dx, dy = x * yards - PR.x, y * yards / TR.ASPECT - PR.y
  local limit = PR.out[unit] and PR.RANGE or PR.RANGE + PR.BACK
  return dx * dx + dy * dy > limit * limit
end

function U.PartyOutOfRange(unit)
  if Truthy(TR.Query("UnitIsUnit", unit, "player")) then return false end
  if U.UnitObjectVisible(unit) == false then return true end
  local out = PR.ByTarget(unit)
  if out == nil then out = PR.ByPosition(unit) end
  PR.out[unit] = out
  return out == true
end

function TR.TargetChanged()
  TR.at, TR.seenAt = nil, nil
  TR.Forget()
end

function TR.SlotChanged(_, slot)
  slot = tonumber(slot)
  if slot and slot > 0 then
    TR.slots[slot] = nil
  else
    TR.slots = {}
  end
  TR.list = nil
end

function TR.SpellsChanged()
  TR.slots = {}
  TR.list = nil
end

U.RegisterEvent("PLAYER_TARGET_CHANGED", TR.TargetChanged)
U.RegisterEvent("ACTIONBAR_SLOT_CHANGED", TR.SlotChanged)
U.RegisterEvent("SPELLS_CHANGED", TR.SpellsChanged)
U.RegisterEvent("LEARNED_SPELL_IN_TAB", TR.SpellsChanged)
