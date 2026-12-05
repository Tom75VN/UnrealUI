-- unrealUI :: mobile/partyframes.lua
--
-- Mobile client: moves the native party row off the target frame. The client
-- starts the row on the target's portrait (user screenshot 2026-12-01). The row
-- is put right of it, the members closer together so that four end about where
-- the client's own row does. A row the client or the player's HUD Layout put
-- clear of the target frame is not touched.
--
-- TargetFrame is only read, never moved (.claude/reference/native-frames.md).
-- It is larger than its art: the shares below are the part the art fills.
-- Measured on the emulator (TargetFrame right 649, portrait ring's right 586,
-- in 0.9-scale units); the left edge is inferred from the stock 232-wide frame.
-- What was found is kept in UnrealUIDiagDB.mobileParty.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local chat = M.chat
if not chat or not chat.Rect then return end

local party = {}
M.partyFrames = party

party.members = 4
party.targetRight = 0.83   -- of TargetFrame's width
party.targetBelow = 0.78   -- of its height, from the top
party.gap = 4              -- target to row, the row frame's own units
party.spacing = 2          -- between members, same units
party.period = 0.5

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Usable(rect)
  return rect and rect.width > 1 and rect.height > 1
end

-- The target art's box, UIParent units. Kept from the last good read.
function party.TargetBox()
  local frame = Global("TargetFrame")
  local rect = frame and chat.Rect(frame)
  if Usable(rect) then
    local top = rect.bottom + rect.height
    party.box = { left = rect.left, top = top,
      right = rect.left + rect.width * party.targetRight,
      bottom = top - rect.height * party.targetBelow }
  end
  return party.box
end

function party.Overlaps(rect, box)
  return rect.left < box.right - 1 and rect.left + rect.width > box.left + 1
    and rect.bottom < box.top - 1 and rect.bottom + rect.height > box.bottom + 1
end

function party.Diagnose(first, box)
  if party.logged then return end
  party.logged = true
  local log = { box = box, first = first, points = {} }
  local i
  for i = 1, party.members do
    local frame = Global("PartyMemberFrame" .. i)
    if frame then
      pcall(function()
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        log.points[i] = { point, rel and rel:GetName() or "?", relPoint, x, y }
      end)
    end
  end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileParty = log
end

-- Members 2-4 follow the one before, so moving the first moves the row.
function party.Chain()
  local i
  for i = 2, party.members do
    local frame, before = Global("PartyMemberFrame" .. i), Global("PartyMemberFrame" .. (i - 1))
    if frame and before then
      pcall(frame.ClearAllPoints, frame)
      pcall(frame.SetPoint, frame, "TOPLEFT", before, "TOPRIGHT", party.spacing, 0)
    end
  end
end

-- Still in the row: a client layout may put single members back.
function party.Chained()
  local i
  for i = 2, party.members do
    local frame = Global("PartyMemberFrame" .. i)
    if frame then
      local ok, point, rel, relPoint, x = pcall(frame.GetPoint, frame, 1)
      if ok and point and (point ~= "TOPLEFT" or relPoint ~= "TOPRIGHT"
        or math.abs((tonumber(x) or 0) - party.spacing) > 0.5) then
        return false
      end
    end
  end
  return true
end

function party.Place()
  -- modules/unitframes.lua owns the party (its own rows, or the native ones
  -- it anchors to its party block under Classic): nothing to move here.
  local owned = UnrealUI and UnrealUI.GetUnitFrame
  if owned and owned("party1") then return end
  local frame = Global("PartyMemberFrame1")
  if not frame then return end
  local box = party.TargetBox()
  local rect = chat.Rect(frame)
  if not box or not Usable(rect) then return end

  if party.Overlaps(rect, box) then
    party.Diagnose(rect, box)
    local x = box.right / rect.r + party.gap
    local y = (rect.bottom + rect.height) / rect.r
    pcall(frame.ClearAllPoints, frame)
    if not pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "BOTTOMLEFT", x, y) then return end
    party.left = x * rect.r
    party.Chain()
  elseif party.left and math.abs(rect.left - party.left) < 1 then
    if not party.Chained() then party.Chain() end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local last = 0

driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - last < party.period then return end
  last = now
  party.Place()
end)
