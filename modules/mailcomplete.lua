-- unrealUI :: modules/mailcomplete.lua
--
-- Desktop: name suggestions under the Send Mail "To" field (user request
-- 2026-12-20). Names and matching: core/namecomplete.lua. A click on a row
-- takes it. Every theme, so not part of mail.lua.
--
-- The client's text boxes are never scripted or focused (.claude/design/
-- core.md): their text is read by a poll that runs only while SendMailFrame is
-- shown, and a picked name is written with SetText. SendMailNameEditBox,
-- SendMailSubjectEditBox, SendMailBodyEditBox and MAIL_SEND_SUCCESS are
-- Vanilla's names, not runtime-verified here; a missing one is left alone.

if not UnrealUI or UnrealUI.mobile then return end
local U = UnrealUI
local M = U.media
local NC = U.nameComplete
local Module = U.RegisterModule("mailcomplete")

local MC = {
  ROW = 16,
  PAD = 4,
  MIN_WIDTH = 130,
  INTERVAL = 0.1,
  state = NC.NewState(),
  rows = {},
  next = 0,
}

function MC.Read(box)
  if not box then return "" end
  local ok, text = pcall(box.GetText, box)
  return ok and type(text) == "string" and text or ""
end

function MC.Text()
  return MC.Read(MC.box)
end

function MC.Paint()
  local list = MC.state.list
  local count = table.getn(list)
  local i
  for i = 1, NC.MAX do
    local row = MC.rows[i]
    if i <= count then
      row.name = list[i]
      row.label:SetText(list[i])
      row:Show()
    else
      row.name = nil
      row:Hide()
    end
  end
  if count > 0 then
    MC.panel:SetHeight(count * MC.ROW + MC.PAD * 2)
    MC.panel:Show()
  else
    MC.panel:Hide()
  end
end

function MC.Dismiss()
  NC.Dismiss(MC.state, MC.Text())
  MC.Paint()
end

function MC.Take(name)
  if not name then return end
  MC.typed = name
  pcall(MC.box.SetText, MC.box, name)
  MC.Dismiss()
end

function MC.Poll()
  local now = GetTime()
  if now < MC.next then return end
  MC.next = now + MC.INTERVAL
  local text = MC.Text()
  if text ~= "" then MC.typed = text end
  -- The list drops over the subject: typing there or in the letter closes it.
  local subject, body = MC.Read(MC.subject), MC.Read(MC.body)
  if subject ~= MC.subjectText or body ~= MC.bodyText then
    MC.subjectText, MC.bodyText = subject, body
    MC.Dismiss()
  end
  if NC.Step(MC.state, text) then MC.Paint() end
end

function MC.NewRow(index, width)
  local row = CreateFrame("Button", nil, MC.panel)
  row:SetWidth(width - MC.PAD * 2)
  row:SetHeight(MC.ROW)
  row:SetPoint("TOPLEFT", MC.panel, "TOPLEFT", MC.PAD,
               -(MC.PAD + (index - 1) * MC.ROW))
  row:SetFrameLevel(MC.panel:GetFrameLevel() + 1)
  row:EnableMouse(true)
  local glow = row:CreateTexture(nil, "BACKGROUND")
  glow:SetTexture(M.texture.plain)
  glow:SetVertexColor(M.Unpack(M.color.accentFill))
  glow:SetAllPoints(row)
  glow:Hide()
  row.label = U.CreateLabel(row, { size = M.fontSize.small, justify = "LEFT" })
  row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
  row:SetScript("OnEnter", function() glow:Show() end)
  row:SetScript("OnLeave", function() glow:Hide() end)
  row:SetScript("OnHide", function() glow:Hide() end)
  row:SetScript("OnClick", function() MC.Take(row.name) end)
  return row
end

function MC.Build()
  local sendFrame, box = U.G("SendMailFrame"), U.G("SendMailNameEditBox")
  if not sendFrame or not box then return false end
  MC.box = box
  MC.subject, MC.body = U.G("SendMailSubjectEditBox"), U.G("SendMailBodyEditBox")
  MC.subjectText, MC.bodyText = MC.Read(MC.subject), MC.Read(MC.body)

  local ok, boxWidth = pcall(box.GetWidth, box)
  local width = math.max(MC.MIN_WIDTH, (ok and tonumber(boxWidth) or 0) + 16)
  MC.panel = U.CreatePanel(sendFrame, {
    name = "UnrealUIMailSuggest",
    width = width,
    height = MC.ROW,
    background = { 0.01, 0.01, 0.01, 0.96 },
  })
  MC.panel:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -8, -2)
  -- Above the subject field and the letter it drops over.
  MC.panel:SetFrameStrata("DIALOG")
  MC.panel:EnableMouse(true)
  MC.panel:Hide()
  local i
  for i = 1, NC.MAX do MC.rows[i] = MC.NewRow(i, width) end

  local watch = CreateFrame("Frame", nil, sendFrame)
  watch:SetScript("OnUpdate", MC.Poll)
  return true
end

function MC.TryBuild()
  if MC.panel or not MC.Build() then return end
  U.UnregisterEvent("ADDON_LOADED", MC.TryBuild)
  U.UnregisterEvent("MAIL_SHOW", MC.TryBuild)
end

function MC.Sent()
  if MC.typed then NC.Remember(MC.typed) end
  MC.typed = nil
end

function Module:OnEnable()
  U.RegisterEvent("MAIL_SEND_SUCCESS", MC.Sent)
  U.RegisterEvent("ADDON_LOADED", MC.TryBuild)
  U.RegisterEvent("MAIL_SHOW", MC.TryBuild)
  MC.TryBuild()
end
