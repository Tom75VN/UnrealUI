-- unrealUI :: modules/mailbulk.lua
--
-- Desktop: bulk send (user request 2026-12-20). A small panel beside the Send
-- Mail tab: "Select items" opens the bags, a click there ticks an item,
-- "Send all" asks with the total cost, then core/bulkmail.lua sends one letter
-- per item to the name in "To". Ticking needs unrealUI's own bag window.

if not UnrealUI or UnrealUI.mobile then return end
local U = UnrealUI
local M = U.media
local BM = U.bulkMail
local Module = U.RegisterModule("mailbulk")

local MB = {
  WIDTH = 170,
  HEIGHT = 146,
  next = 0,
}

function MB.Name()
  local box = U.G("SendMailNameEditBox")
  if not box then return "" end
  local ok, text = pcall(box.GetText, box)
  if not ok or type(text) ~= "string" then return "" end
  text = string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")
  return text
end

-- A run that stopped: the native frame cleared "To" after the last letter.
function MB.RestoreName(to)
  local box = U.G("SendMailNameEditBox")
  if box and to and MB.Name() == "" then pcall(box.SetText, box, to) end
end

function MB.Paint()
  if not MB.panel then return end
  local job = BM.job
  if job then
    MB.text:SetText(U.L("MAILBULK_SENDING", math.min(job.sent + 1, job.total),
                        job.total, job.to))
    MB.primary:Hide()
    MB.secondary.label:SetText(U.L("MAILBULK_STOP"))
    MB.secondary:Show()
  elseif BM.on then
    MB.text:SetText(U.L("MAILBULK_SELECTING") .. "\n\n" ..
                    U.L("MAILBULK_LETTERS", BM.Items(), BM.Count()) .. "\n" ..
                    U.L("MAILBULK_TOTAL", BM.Price(BM.Cost())))
    MB.primary.label:SetText(U.L("MAILBULK_SEND_ALL"))
    MB.primary:Show()
    MB.secondary.label:SetText(U.L("COMMON_CANCEL"))
    MB.secondary:Show()
  else
    MB.text:SetText(U.L("MAILBULK_HINT"))
    MB.primary.label:SetText(U.L("MAILBULK_SELECT"))
    MB.primary:Show()
    MB.secondary:Hide()
  end
end

function MB.Select()
  if not U.BagsEnabled or not U.BagsEnabled() then
    U.Print(U.L("MAILBULK_NEEDBAGS"))
    return
  end
  BM.Begin()
  local open = U.G("OpenBackpack")
  if open then pcall(open) end
end

-- The confirmation, with the total cost of every letter.
function MB.Ask()
  local to = MB.Name()
  local problem = BM.Check(to)
  if problem then
    U.Print(U.L("MAILBULK_" .. problem))
    return
  end
  local count = BM.Count()
  U.ShowConfirm({
    owner = "mailbulk",
    text = U.L("MAILBULK_CONFIRM", to, BM.Items(), count),
    moneyCopper = BM.Cost(),
    acceptText = U.L("MAILBULK_SEND_ALL"),
    onAccept = function()
      -- Ticks or name changed under the dialog: ask again with the new total.
      if BM.Count() ~= count or MB.Name() ~= to then return MB.Ask() end
      local started, why = BM.Start(to)
      if not started and why then U.Print(U.L("MAILBULK_" .. why)) end
    end,
  })
end

function MB.Primary()
  if BM.job then return end
  if BM.on then MB.Ask() else MB.Select() end
end

function MB.Secondary()
  if BM.job then BM.Finish("STOPPED") else BM.End() end
end

function MB.OnChange(result, sent, total, to)
  if U.PaintBagMailTicks then U.PaintBagMailTicks() end
  if not BM.on then U.HideConfirm("mailbulk") end
  if result == "DONE" then
    U.Print(U.L("MAILBULK_DONE", sent, to))
  elseif result then
    local why = result == "STOPPED" and "" or " " .. U.L("MAILBULK_" .. result)
    U.Print(U.L("MAILBULK_ENDED", sent, total) .. why)
    MB.RestoreName(to)
  end
  MB.Paint()
end

function MB.Build()
  local mail, sendFrame = U.G("MailFrame"), U.G("SendMailFrame")
  if not mail or not sendFrame then return false end

  MB.panel = U.CreatePanel(sendFrame, {
    name = "UnrealUIMailBulk",
    width = MB.WIDTH,
    height = MB.HEIGHT,
    background = { 0.01, 0.01, 0.01, 0.78 },
  })
  -- Beside the window, whose art ends 32 inside the frame's right edge.
  MB.panel:SetPoint("TOPLEFT", mail, "TOPRIGHT", -26, -10)
  MB.panel:EnableMouse(true)

  local title = U.CreateLabel(MB.panel, { size = M.fontSize.large, color = M.color.accent })
  title:SetPoint("TOP", MB.panel, "TOP", 0, -8)
  title:SetText(U.L("MAILBULK_TITLE"))
  MB.text = U.CreateLabel(MB.panel, {
    size = M.fontSize.small, width = MB.WIDTH - 16, justify = "CENTER",
  })
  MB.text:SetPoint("TOP", MB.panel, "TOP", 0, -28)

  MB.primary = U.CreateButton(MB.panel, {
    text = "", width = MB.WIDTH - 16, height = 22, onClick = MB.Primary,
  })
  MB.primary:SetPoint("BOTTOM", MB.panel, "BOTTOM", 0, 34)
  MB.secondary = U.CreateButton(MB.panel, {
    text = "", width = MB.WIDTH - 16, height = 22, onClick = MB.Secondary,
  })
  MB.secondary:SetPoint("BOTTOM", MB.panel, "BOTTOM", 0, 8)

  -- Runs only while the Send Mail tab is shown.
  local watch = CreateFrame("Frame", nil, sendFrame)
  watch:SetScript("OnUpdate", function()
    local now = GetTime()
    if now < MB.next or not BM.on then return end
    MB.next = now + 0.3
    BM.Prune()
  end)
  -- Leaving the tab ends the ticking; a run in progress carries on.
  watch:SetScript("OnHide", function()
    if not BM.job then BM.End() end
  end)
  MB.Paint()
  return true
end

function MB.TryBuild()
  if MB.panel or not MB.Build() then return end
  U.UnregisterEvent("ADDON_LOADED", MB.TryBuild)
  U.UnregisterEvent("MAIL_SHOW", MB.TryBuild)
end

-- modules/bags.lua asks before its own click handling; true claims the click.
function U.TryBulkMailClick(bag, slot)
  if not BM.on or bag < 0 or bag > 4 then return false end
  if U.CursorHasItem and U.CursorHasItem() then return false end
  BM.Toggle(bag, slot)
  return true
end

function Module:OnEnable()
  BM.listeners.desktop = MB.OnChange
  U.RegisterEvent("ADDON_LOADED", MB.TryBuild)
  U.RegisterEvent("MAIL_SHOW", MB.TryBuild)
  MB.TryBuild()
end
