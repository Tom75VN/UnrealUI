-- unrealUI :: core/bulkmail.lua
--
-- Bulk send, both clients (user request 2026-12-20): the ticked bag items go to
-- one player, one letter each, since a letter takes a single attachment. This
-- file owns the ticks and the queue; modules/mailbulk.lua (desktop) and
-- mobile/mail.lua (mobile) draw them and ask for confirmation with the total.
--
-- Per letter: attach, send, wait for MAIL_SEND_SUCCESS (SendMail is ignored
-- while a request is in flight), then the next. Anything unexpected stops the
-- run; the letters not sent stay ticked. No money and no C.O.D.
--
-- The mail and container calls are documented, not runtime-verified;
-- MAIL_SEND_SUCCESS, MAIL_FAILED and MAIL_CLOSED are Vanilla's names.

if not UnrealUI then return end
local U = UnrealUI

local BM = {
  POSTAGE = 30,   -- copper, when GetSendMailPrice says nothing
  GAP = 0.4,      -- between two letters
  WAIT = 10,      -- seconds for one step before giving up
  on = false,     -- ticking items
  job = nil,      -- the run in progress
  picks = {},     -- in the order ticked
  listeners = {},
}
U.bulkMail = BM

-- First return values of a client call, or nothing.
function BM.Call(name, a, b, c)
  local fn = U.G(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3
  if a == nil then ok, r1, r2, r3 = pcall(fn)
  elseif b == nil then ok, r1, r2, r3 = pcall(fn, a)
  elseif c == nil then ok, r1, r2, r3 = pcall(fn, a, b)
  else ok, r1, r2, r3 = pcall(fn, a, b, c) end
  if ok then return r1, r2, r3 end
  return nil
end

function BM.Flag(value)
  return value and value ~= 0 and true or false
end

-- UIs redraw from these; `result` is set when a run has just ended.
function BM.Changed(result, sent, total, to)
  local _, listener
  for _, listener in pairs(BM.listeners) do
    local ok, err = pcall(listener, result, sent, total, to)
    if not ok then U.Debug("bulkmail: " .. tostring(err)) end
  end
end

-- ---------------------------------------------------------------------------
-- Ticks
-- ---------------------------------------------------------------------------
function BM.Link(bag, slot)
  local link = BM.Call("GetContainerItemLink", bag, slot)
  if type(link) == "string" and link ~= "" then return link end
  return nil
end

function BM.Find(bag, slot)
  local i
  for i = 1, table.getn(BM.picks) do
    local pick = BM.picks[i]
    if pick.bag == bag and pick.slot == slot then return i, pick end
  end
  return nil
end

-- A tick counts only while the same item is still in the slot.
function BM.IsPicked(bag, slot)
  local _, pick = BM.Find(bag, slot)
  return pick and BM.Link(bag, slot) == pick.link and true or false
end

function BM.Toggle(bag, slot)
  if BM.job or not BM.on then return end
  if not bag or not slot or bag < 0 or bag > 4 then return end
  local index = BM.Find(bag, slot)
  if index and BM.IsPicked(bag, slot) then
    table.remove(BM.picks, index)
  else
    if index then table.remove(BM.picks, index) end
    local link = BM.Link(bag, slot)
    if not link then return end
    local _, _, name = string.find(link, "%[(.-)%]")
    table.insert(BM.picks, { bag = bag, slot = slot, link = link, name = name or "Item" })
  end
  BM.Changed()
end

-- Drops the ticks whose item moved or left.
function BM.Prune()
  if BM.job then return end
  local i, changed
  for i = table.getn(BM.picks), 1, -1 do
    local pick = BM.picks[i]
    if BM.Link(pick.bag, pick.slot) ~= pick.link then
      table.remove(BM.picks, i)
      changed = true
    end
  end
  if changed then BM.Changed() end
end

function BM.Count()
  return table.getn(BM.picks)
end

-- Pieces across the ticked stacks; a whole stack travels in one letter.
function BM.Items()
  local total = 0
  local i
  for i = 1, BM.Count() do
    local _, count = BM.Call("GetContainerItemInfo", BM.picks[i].bag, BM.picks[i].slot)
    total = total + math.max(1, tonumber(count) or 1)
  end
  return total
end

-- The total the run will charge: one postage per letter.
function BM.Cost()
  local price = tonumber(BM.Call("GetSendMailPrice")) or 0
  if price <= 0 then price = BM.POSTAGE end
  return price * BM.Count()
end

function BM.Price(copper)
  local text = ""
  local gold = math.floor(copper / 10000)
  local silver = math.floor((copper - gold * 10000) / 100)
  local rest = copper - gold * 10000 - silver * 100
  if gold > 0 then text = gold .. "g " end
  if silver > 0 then text = text .. silver .. "s " end
  if rest > 0 or text == "" then text = text .. rest .. "c " end
  return (string.gsub(text, " $", ""))
end

function BM.Begin()
  if BM.job then return end
  BM.on, BM.picks = true, {}
  BM.Changed()
end

function BM.End()
  if BM.job then BM.Finish("STOPPED") end
  if not BM.on then return end
  BM.on, BM.picks = false, {}
  BM.Changed()
end

-- ---------------------------------------------------------------------------
-- The run
-- ---------------------------------------------------------------------------
-- "NOTO", "NONE" or "MONEY" when a run cannot start.
function BM.Check(to)
  if type(to) ~= "string" or to == "" then return "NOTO" end
  BM.Prune()
  if BM.Count() == 0 then return "NONE" end
  local money = tonumber(BM.Call("GetMoney"))
  if money and money < BM.Cost() then return "MONEY" end
  return nil
end

function BM.Start(to)
  if BM.job or not BM.on then return false end
  local problem = BM.Check(to)
  if problem then return false, problem end
  BM.job = { to = to, sent = 0, total = BM.Count(), state = "attach", at = GetTime() }
  U.RegisterUpdate("bulkmail", 0.1, BM.Step)
  BM.Changed()
  return true
end

-- Ends the run. `result`: DONE, STOPPED, CLOSED, FAILED, TIMEOUT, MOVED,
-- REFUSED (the item cannot be mailed) or CURSOR.
function BM.Finish(result)
  local job = BM.job
  if not job then return end
  BM.job = nil
  U.UnregisterUpdate("bulkmail")
  if result ~= "DONE" then BM.Call("ClearSendMail") end
  if job.sent > 0 and U.nameComplete then U.nameComplete.Remember(job.to) end
  if result == "DONE" then BM.on, BM.picks = false, {} end
  BM.Changed(result, job.sent, job.total, job.to)
end

function BM.MailOpen()
  local frame = U.G("MailFrame")
  if not frame or not frame.IsShown then return true end
  local ok, shown = pcall(frame.IsShown, frame)
  return not ok or BM.Flag(shown)
end

function BM.Attach(job, pick)
  if BM.Flag(BM.Call("CursorHasItem")) then return BM.Finish("CURSOR") end
  if BM.Link(pick.bag, pick.slot) ~= pick.link then return BM.Finish("MOVED") end
  local _, _, locked = BM.Call("GetContainerItemInfo", pick.bag, pick.slot)
  -- Still locked from the last move: the next step tries again.
  if BM.Flag(locked) then
    if GetTime() - job.at > BM.WAIT then BM.Finish("TIMEOUT") end
    return
  end
  BM.Call("ClearSendMail")
  BM.Call("PickupContainerItem", pick.bag, pick.slot)
  BM.Call("ClickSendMailItemButton")
  -- Refused (soulbound, quest item...): back where it was.
  if BM.Flag(BM.Call("CursorHasItem")) then
    BM.Call("ClearCursor")
    return BM.Finish("REFUSED")
  end
  job.state, job.at = "send", GetTime()
end

function BM.Send(job, pick)
  if not BM.Call("GetSendMailItem") then
    if GetTime() - job.at > BM.WAIT then BM.Finish("REFUSED") end
    return
  end
  -- A letter of the run never carries money.
  if (tonumber(BM.Call("GetSendMailMoney")) or 0) > 0 or
     (tonumber(BM.Call("GetSendMailCOD")) or 0) > 0 then
    return BM.Finish("FAILED")
  end
  job.state, job.at = "wait", GetTime()
  BM.Call("SendMail", job.to, pick.name, "")
end

function BM.Step()
  local job = BM.job
  if not job then return end
  if not BM.MailOpen() then return BM.Finish("CLOSED") end
  local pick = BM.picks[1]
  if job.state == "wait" then
    if GetTime() - job.at > BM.WAIT then BM.Finish("TIMEOUT") end
  elseif not pick then
    BM.Finish("DONE")
  elseif GetTime() >= job.at then
    if job.state == "attach" then BM.Attach(job, pick) else BM.Send(job, pick) end
  end
end

U.RegisterEvent("MAIL_SEND_SUCCESS", function()
  local job = BM.job
  if not job or job.state ~= "wait" then return end
  job.sent = job.sent + 1
  table.remove(BM.picks, 1)
  if table.getn(BM.picks) == 0 then return BM.Finish("DONE") end
  job.state, job.at = "attach", GetTime() + BM.GAP
  BM.Changed()
end)

U.RegisterEvent("MAIL_FAILED", function()
  if BM.job and BM.job.state == "wait" then BM.Finish("FAILED") end
end)

U.RegisterEvent("MAIL_CLOSED", function()
  BM.Finish("CLOSED")
  BM.End()
end)
