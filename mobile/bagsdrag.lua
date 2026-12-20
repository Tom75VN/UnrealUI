-- unrealUI :: mobile/bagsdrag.lua
--
-- Mobile client: drag and drop between the slots of the Inventory and the bank
-- window (user request); an Inventory item also drops into the guild bank
-- window's slots (guildbank.lua, user request 2026-12-20). A finger that lands on an item and moves sideways
-- carries it at once; one that moves up or down scrolls the list instead
-- (user report 2026-12-09: scrolling picked items up). Lifting the finger
-- puts it into the lit slot, the one under the finger or the nearest one in
-- that window. Lifting outside both windows, or
-- back on its own slot, cancels. A finger still for HOLD on an item picks it up
-- too, and it then follows the finger in any direction; the OnMouseUp a still
-- finger sends meanwhile is not a lift (dnd.Release); that press is then spent,
-- so the real lift is read from the cursor stopping (dnd.Step), and drops the
-- item into the slot under the finger at once, empty or not. The list scrolls from empty slots and gaps, and by itself while an item
-- is carried near the top or bottom edge. bw.Place (bags.lua) does the move,
-- so it follows Move's rules.
--
-- Touch on these slot buttons (emulator trace 2026-12-05, mobile-client.md):
-- touch-down sends OnMouseDown at once, the cursor follows the finger, and the
-- lift sends OnMouseUp to the pressed button, even after it moved, with no
-- click. A tap sends all three in one frame.
--
-- The carried icon is the addon's own: nothing is lifted onto the client's
-- cursor before the drop.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local dnd = {
  HOLD = 0.3,    -- a finger still this long on an item picks it up
  SLOP = 8,      -- travel over this, in UIParent units, is a drag
  SIDE = 1.5,    -- a drag carries only if its sideways travel is this many
                 -- times its vertical travel; otherwise the list scrolls
  LIFT = 0.3,    -- a held item's cursor still this long after moving: finger lifted
  QUIET = 0.3,   -- after a drop a new touch picks nothing up
  EDGE = 0.5,    -- slots from the grid's top or bottom edge that scroll it
  SPEED = 5,     -- edge scrolling, slots per second
}
bw.dnd = dnd

function dnd.Busy()
  return (bw.moving or bw.emptying or bw.staging or M.BagSortActive() or
          M.BagStackActive() or M.CursorHasItem()) and true or false
end

function dnd.Refresh()
  bw.Refresh()
  if M.bankWindow then M.bankWindow.Refresh() end
  if M.guildBank then M.guildBank.Refresh() end
end

-- Ends a press or a drag; nothing is moved.
function dnd.End()
  dnd.press, dnd.owner, bw.dragged = nil, nil, nil
  if dnd.frame then
    dnd.icon:Hide()
    dnd.light:Hide()
    dnd.frame:Hide()
  end
end

function dnd.Build()
  if dnd.frame then return end
  local frame = CreateFrame("Frame", nil, UIParent)
  frame:Hide()
  frame:SetFrameStrata("TOOLTIP")
  -- Over the bag and its item panel, which share this strata.
  frame:SetFrameLevel(400)
  dnd.size = bw.slot * bw.k * 1.35
  frame:SetWidth(dnd.size)
  frame:SetHeight(dnd.size)
  dnd.icon = frame:CreateTexture(nil, "OVERLAY")
  dnd.icon:SetAllPoints(frame)
  dnd.icon:Hide()
  -- Over the slot the item would go into.
  dnd.light = frame:CreateTexture(nil, "ARTWORK")
  dnd.light:SetTexture("Interface\\BUTTONS\\WHITE8X8")
  dnd.light:SetVertexColor(bw.gold[1], bw.gold[2], bw.gold[3], 0.4)
  dnd.light:Hide()
  frame:SetScript("OnUpdate", function() dnd.Step() end)
  dnd.frame = frame
end

-- Items only: not equipped bags, free space or saved bank entries.
function dnd.Draggable(b)
  local entry = b.entry
  if not entry or entry.kind or not entry.slot or not b.hasItem then return false end
  if b.owner ~= bw and b.owner ~= M.bankWindow then return false end
  return b:IsVisible() and not dnd.Busy()
end

-- The item panel and the "..." menu lie over slots.
function dnd.Covered(x, y)
  local dt = bw.detail
  return (bw.menu and bw.menu.open) or M.scroll.Over(dt.panel, x, y) or
         M.scroll.Over(dt.veil, x, y)
end

-- From a slot button's OnMouseDown: a finger landed on it.
function dnd.Press(b)
  b.pressed = true
  dnd.press = nil
  if bw.dragged or GetTime() < (dnd.quietUntil or 0) or not dnd.Draggable(b) then return end
  local x, y = M.scroll.Cursor()
  if not x or dnd.Covered(x, y) then return end
  -- A touch that stops a gliding list only stops it.
  local scroller = b.owner.scroller
  if scroller and scroller.velocity ~= 0 then return end
  dnd.press = { button = b, x = x, y = y, at = GetTime() }
end

-- From OnMouseUp: the finger left; it arrives on the pressed button.
function dnd.Release(b)
  b.pressed = nil
  dnd.press = nil
  if not bw.dragged then return end
  local x, y = M.scroll.Cursor()
  -- A finger held still sends OnMouseUp about 0.44 s in while it is still down
  -- (mobile-client.md "Touch input"), which dropped a held item a moment after
  -- it was picked up (user report 2026-12-09). Before the item has moved, an
  -- OnMouseUp is not a lift: it stays carried until a drag ends or a slot is tapped.
  if not dnd.moved and not dnd.Away(x, y) then
    -- That press is spent: the real lift will send nothing (Step watches the
    -- cursor for it).
    dnd.upSeen = true
    return
  end
  dnd.DropAt(x, y)
end

-- Whether the cursor is beyond the slop from where the carry started.
function dnd.Away(x, y)
  if not (x and dnd.startX) then return true end
  local slop = dnd.SLOP * (UIParent:GetEffectiveScale() or 1)
  return math.abs(x - dnd.startX) > slop or math.abs(y - dnd.startY) > slop
end

-- True when the tap is used up here: it placed a carried item, or it is the
-- click of a lift that just dropped one.
function dnd.Click(b)
  dnd.press = nil
  if GetTime() - (dnd.droppedAt or -10) < 0.15 then return true end
  if not bw.dragged then return false end
  -- No lift arrived: a tap on another slot places it, on its own slot cancels.
  if b.entry.bag == bw.dragged.bag and b.entry.slot == bw.dragged.slot then
    dnd.End()
    dnd.Refresh()
    return true
  end
  dnd.Drop(b.entry)
  return true
end

-- The icon above the finger, so the slot under it stays in view.
function dnd.Follow(x, y)
  local scale = UIParent:GetEffectiveScale() or 1
  dnd.frame:ClearAllPoints()
  dnd.frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale,
                     y / scale + dnd.size)
end

-- `how`: what started it, for /dump UnrealUIDiagDB.mobileDrag.
function dnd.Start(b, how)
  local entry = b.entry
  if not dnd.Draggable(b) then return end
  dnd.Build()
  local _, _, locked = M.ContainerSlotInfo(entry.bag, entry.slot)
  local x, y = M.scroll.Cursor()
  if (locked and locked ~= 0) or not x then return end

  bw.CloseMenu()
  bw.detail.Close()
  bw.StopScroll(b.owner)
  bw.dragged = { bag = entry.bag, slot = entry.slot }
  dnd.owner = b.owner
  dnd.link = M.ContainerSlotLink(entry.bag, entry.slot)
  dnd.steppedAt = GetTime()
  dnd.startX, dnd.startY, dnd.moved = x, y, false
  dnd.upSeen, dnd.lastX, dnd.lastY, dnd.lastMoveAt = false, x, y, GetTime()
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileDrag = { how = how }
  dnd.icon:SetTexture(b.texture)
  dnd.icon:Show()
  dnd.Follow(x, y)
  dnd.Light(dnd.Nearest(x, y))
  dnd.frame:Show()
  dnd.Refresh()
end

-- The shown windows, the Inventory first.
function dnd.Windows()
  local list, bank = {}, M.bankWindow
  if bw.frame and bw.frame:IsVisible() then table.insert(list, bw) end
  if bank and bank.frame and bank.frame:IsVisible() then table.insert(list, bank) end
  local guild = M.guildBank
  if guild and guild.frame and guild.frame:IsVisible() then table.insert(list, guild) end
  return list
end

-- The slot button under a cursor position, or the nearest slot in view in the
-- window under it; nil outside both windows.
function dnd.Nearest(x, y)
  if not x then return nil end
  local windows = dnd.Windows()
  local n, i
  for n = 1, table.getn(windows) do
    local owner = windows[n]
    if M.scroll.Over(owner.frame, x, y) then
      local best, bestD
      for i = 1, owner.shownButtons or 0 do
        local b = owner.buttons[i]
        if b.entry and b.entry.kind ~= "saved" and b:IsVisible() then
          if bw.OverGrid(x, y, owner) and M.scroll.Over(b, x, y) then return b end
          local cx, cy = b:GetCenter()
          local scale = b:GetEffectiveScale()
          if cx and scale then
            cx, cy = cx * scale, cy * scale
            if bw.OverGrid(cx, cy, owner) then
              local d = (cx - x) * (cx - x) + (cy - y) * (cy - y)
              if not bestD or d < bestD then best, bestD = b, d end
            end
          end
        end
      end
      return best
    end
  end
  return nil
end

function dnd.Other(b)
  local source = bw.dragged
  return b and source and not (b.entry.bag == source.bag and b.entry.slot == source.slot)
end

function dnd.Light(b)
  if not dnd.Other(b) then
    dnd.light:Hide()
    return
  end
  dnd.light:ClearAllPoints()
  dnd.light:SetAllPoints(b)
  dnd.light:Show()
end

function dnd.Drop(target)
  local source, link = bw.dragged, dnd.link
  dnd.End()
  dnd.droppedAt = GetTime()
  dnd.quietUntil = dnd.droppedAt + dnd.QUIET
  local fresh = target and source and M.ContainerSlotLink(source.bag, source.slot) == link
               and not dnd.Busy()
  if fresh and target.kind == "guild" then
    -- Into the guild bank (guildbank.lua).
    M.guildBank.DropFromBag(source, target)
  elseif fresh and target.kind ~= "saved" then
    bw.moving = source
    bw.Place(target)
  end
  dnd.Refresh()
end

-- The lift: into the nearest slot, or nothing.
function dnd.DropAt(x, y)
  local b = dnd.Nearest(x, y)
  if dnd.Other(b) then
    dnd.Drop(b.entry)
  else
    dnd.Drop(nil)
  end
end

-- A carried item near the grid's top or bottom edge scrolls that window.
function dnd.EdgeScroll(x, y, dt)
  local windows = dnd.Windows()
  local n
  for n = 1, table.getn(windows) do
    local owner = windows[n]
    local s = owner.scroll
    local scale = s:GetEffectiveScale()
    local left, right, top, bottom = s:GetLeft(), s:GetRight(), s:GetTop(), s:GetBottom()
    if scale and left and x >= left * scale and x <= right * scale then
      local edge = bw.slot * bw.k * dnd.EDGE * scale
      local step = bw.slot * dnd.SPEED * dt
      local set = owner.ScrollTo or bw.ScrollTo
      if y <= top * scale + edge and y >= top * scale - edge then
        set((owner.offset or 0) - step, owner)
      elseif y >= bottom * scale - edge and y <= bottom * scale + edge then
        set((owner.offset or 0) + step, owner)
      end
    end
  end
end

-- Every frame while a window is shown: a pressed item that moves or stays.
function dnd.Watch()
  local press = dnd.press
  if not press or bw.dragged then return end
  local b = press.button
  if not b:IsVisible() or dnd.Busy() then
    dnd.press = nil
    return
  end
  local x, y = M.scroll.Cursor()
  if not x then return end
  local slop = dnd.SLOP * (UIParent:GetEffectiveScale() or 1)
  if math.abs(x - press.x) > slop or math.abs(y - press.y) > slop then
    dnd.press = nil
    if math.abs(x - press.x) > dnd.SIDE * math.abs(y - press.y) then
      dnd.Start(b, "drag")
    end
    -- Otherwise bw.Drag takes the touch over and scrolls from here.
  elseif GetTime() - press.at >= dnd.HOLD then
    dnd.press = nil
    dnd.Start(b, "hold")
  end
end

-- Every frame while an item is carried.
function dnd.Step()
  if not bw.dragged then
    dnd.frame:Hide()
    return
  end
  if not dnd.owner.frame:IsVisible() or dnd.Busy() then
    dnd.End()
    dnd.Refresh()
    return
  end
  local now = GetTime()
  local dt = math.min(now - (dnd.steppedAt or now), 0.05)
  dnd.steppedAt = now
  local x, y = M.scroll.Cursor()
  if not x then return end
  -- Any direction counts: a held item moves up and down as freely as sideways.
  if not dnd.moved and dnd.Away(x, y) then dnd.moved = true end
  -- A held item's press ended early (dnd.Release), so the lift sends no
  -- OnMouseUp: a cursor that stopped after moving is the finger leaving
  -- (the cursor only updates while touching). Drops into the slot under it.
  if math.abs(x - dnd.lastX) > 1 or math.abs(y - dnd.lastY) > 1 then
    dnd.lastX, dnd.lastY, dnd.lastMoveAt = x, y, now
  elseif dnd.upSeen and dnd.moved and now - dnd.lastMoveAt > dnd.LIFT then
    dnd.DropAt(x, y)
    return
  end
  dnd.Follow(x, y)
  dnd.EdgeScroll(x, y, dt)
  dnd.Light(dnd.Nearest(x, y))
end

local watcher = CreateFrame("Frame", nil, UIParent)
watcher:SetScript("OnUpdate", function() dnd.Watch() end)
