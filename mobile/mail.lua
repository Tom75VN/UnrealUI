-- unrealUI :: mobile/mail.lua
--
-- Mobile client: the mailbox window (user request 2026-12-04: the bag module,
-- and the look of the other mobile windows): the merchant window's header, the
-- Inbox / Send Mail tabs, a letter list, a letter page and the new letter. The
-- Inventory (bags.lua) is docked on its right by bw.Dock; on Send Mail its item
-- panel (bagsdetail.lua) reads "Attach".
--
-- The client's MailFrame stays shown, invisible and far off screen
-- (dialog.lua's method): hiding it ends the mail interaction. Closing here
-- calls CloseMail; MAIL_CLOSED closes this window.
--
-- The letter page follows the user's reference too (2026-12-04): a framed sheet
-- with From and Subject, the message in its own scrolled box, the attachments
-- (a tap takes one) or "No Attachments", then Reply, Delete / Return and Close.
--
-- Send Mail keeps the layout of the user's reference (2026-12-04): To, Subject,
-- the message box, the attachment slot beside the amount, Send Money / C.O.D.,
-- postage, Send and Cancel. Its fields are scriptless EditBoxes read by polling,
-- as the bag window's search (widgets.editbox_focus_crash); whether a phone
-- raises its keyboard for them is unknown (mobile.editbox_onscreen_keyboard).
-- SetMultiLine is documented, not runtime-verified.
--
-- Mail calls are DOCUMENTED_NOT_RUNTIME_VERIFIED (documentation.json, Mail).
-- The mail event names other than MAIL_SHOW are Vanilla's, undocumented here.
-- SetSendMailMoney is documented to attach all of the player's money: the
-- amount is read back before SendMail and a letter that differs is not sent.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc, dlg = M.bags, M.merchant, M.dialog
if not bw or not mc or not dlg then return end

local ml = { name = "UnrealUIMobileMail", view = "inbox", tabs = {}, rows = {},
             edits = {}, labels = {}, moneyParts = {} }
M.mailWindow = ml

ml.maxWidth, ml.gap, ml.bagWidth = 590, 20, 840
ml.listTop, ml.listBottom = 146, 146
ml.rowHeight, ml.rowPitch, ml.icon = 86, 94, 70
ml.font = { sender = 19, subject = 20, days = 16, money = 18, button = 21, foot = 20,
            label = 23, field = 21, small = 20 }
ml.recipientMax, ml.subjectMax, ml.bodyMax = 24, 64, 500
-- Send Mail, reference units. From the top: the two fields and the message box.
-- From the bottom: the box's end, the amount, the radios and the buttons.
ml.send = { toTop = 146, subjectTop = 212, fieldHeight = 54, labelWidth = 132,
            bodyTop = 278, bodyBottom = 252, bodyPad = 12, linePitch = 24,
            slot = 90, slotY = 193, amountX = 128, amountY = 218, moneyY = 172,
            moneyHeight = 46, radioY = 118, radio = 34, codX = 244, buttonY = 56 }
-- The letter page, reference units: the sheet's sides, top and bottom; the two
-- header lines; the message box; the attachment rows above the buttons.
ml.read = { side = 20, top = 142, bottom = 18, pad = 36, fromY = 172, subjectY = 210,
            valueX = 160, boxTop = 234, subjectPitch = 26, boxPad = 12,
            takeBottom = 100, takeHeight = 54, takePitch = 60, takeMin = 112,
            buttonY = 60 }
ml.takeInterval, ml.takeTries = 0.5, 12
ml.sendTimeout = 8
ml.confirm = "UNREALUI_MOBILE_MAILASK"
ml.letterIcon = "Interface\\Icons\\INV_Letter_15"
ml.noteIcon = "Interface\\Icons\\INV_Misc_Note_01"
ml.coinIcon = "Interface\\Icons\\INV_Misc_Coin_01"

local function Flag(value)
  return value and value ~= 0 and true or false
end

local function Trim(text)
  text = string.gsub(text or "", "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text
end

-- ---------------------------------------------------------------------------
-- Client reads
-- ---------------------------------------------------------------------------
function ml.Number(name, a)
  local ok, value = M.CallGlobal(name, a)
  return ok and tonumber(value) or 0
end

function ml.Count()
  return ml.Number("GetInboxNumItems")
end

function ml.Header(index)
  local ok, _, stationery, sender, subject, money, cod, days, item, read, _, _, reply =
    M.CallGlobal("GetInboxHeaderInfo", index)
  if not ok or (not sender and not subject) then return nil end
  return { index = index, stationery = stationery, name = sender,
           sender = sender or M.L("MAILBOX_UNKNOWN_SENDER"), subject = subject or "",
           money = tonumber(money) or 0, cod = tonumber(cod) or 0,
           days = tonumber(days) or 0, item = Flag(item), read = Flag(read),
           reply = Flag(reply) }
end

-- The attached item of letter `index`, or nil (also while it is not cached).
function ml.Item(index)
  local ok, name, texture, count, quality = M.CallGlobal("GetInboxItem", index)
  if not ok or not name then return nil end
  return { name = name, texture = texture, count = tonumber(count) or 1,
           quality = tonumber(quality) }
end

function ml.Same(a, b)
  return a and b and a.sender == b.sender and a.subject == b.subject and
         math.abs(a.days - b.days) < 0.01
end

-- The header of the open letter; indices shift when a letter goes.
function ml.Current()
  local letter = ml.letter
  if not letter then return nil end
  local h = ml.Header(letter.index)
  if not ml.Same(h, letter) then
    h = nil
    local i
    for i = 1, ml.Count() do
      local other = ml.Header(i)
      if ml.Same(other, letter) then
        h = other
        break
      end
    end
  end
  if h then letter.index, letter.days = h.index, h.days end
  return h
end

-- The item attached to the letter being written, or nil.
function ml.Attached()
  local ok, name, texture, count = M.CallGlobal("GetSendMailItem")
  if not ok or not name then return nil end
  return { name = name, texture = texture, count = tonumber(count) or 1 }
end

function ml.Price(copper)
  if copper <= 0 then return "0c" end
  return M.bankWindow.Price(copper)
end

function ml.Days(days)
  if days < 1 then return M.L("MAILBOX_EXPIRES_SOON") end
  return M.LN("MAILBOX_DAYS", math.floor(days))
end

-- ---------------------------------------------------------------------------
-- Pages: one scrolled area each, with dialog.lua's page pieces
-- ---------------------------------------------------------------------------
-- Over `frame`, from its top left corner; `barTop` where its scrollbar starts.
function ml.NewPage(frame, x, top, inner, height, barTop)
  local k = bw.k
  local page = dlg.New({})
  page.inner, page.frame = inner, frame
  page.gridTop, page.viewHeight = barTop, height
  local scroll = CreateFrame("ScrollFrame", nil, frame)
  page.scroll = scroll
  scroll:SetWidth(inner * k)
  scroll:SetHeight(height * k)
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", x * k, -top * k)
  local child = CreateFrame("Frame", nil, scroll)
  page.child = child
  child:SetWidth(inner * k)
  child:SetHeight(height * k)
  scroll:SetScrollChild(child)
  page.list = CreateFrame("Frame", nil, child)
  page.list:SetWidth(inner * k)
  page.list:SetHeight(height * k)
  page.scrollBar = bw.NewScrollBar(frame, page, 80)
  scroll:Hide()
  return page
end

function ml.SetPageHeight(page, height)
  local k = bw.k
  page.viewHeight = height
  page.scroll:SetHeight(height * k)
  page.child:SetHeight(height * k)
  page.list:SetHeight(height * k)
end

-- `page` nil: none (Send Mail).
function ml.ShowPage(page)
  if ml.page == page then return end
  if ml.page then
    bw.StopScroll(ml.page)
    ml.page.scroll:Hide()
    ml.page.scrollBar:Hide()
  end
  ml.page = page
  if page then page.scroll:Show() end
end

function ml.FinishPage(page)
  page:Trim()
  page.content = page.y
  bw.ScrollTo(page.offset, page)
end

-- ---------------------------------------------------------------------------
-- Inbox list
-- ---------------------------------------------------------------------------
function ml.NewRow()
  local k, page = bw.k, ml.pages.inbox
  local row = CreateFrame("Button", nil, page.list)
  row:SetFrameLevel(page.list:GetFrameLevel() + 2)
  row:SetWidth(page.inner * k)
  row:SetHeight(ml.rowHeight * k)
  row:EnableMouse(true)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", ml.rowHeight)
  local slot = bw.Texture(row, "BORDER", bw.art .. "ItemSlot", ml.icon)
  slot:SetPoint("LEFT", row, "LEFT", 8 * k, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 4 * k, -4 * k)
  row.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -4 * k, 4 * k)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.count = bw.Text(row, ml.font.days, { 1, 1, 1 }, "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -6 * k, 6 * k)
  row.sender = bw.Text(row, ml.font.sender, bw.gold)
  row.sender:SetPoint("LEFT", row, "TOPLEFT", (ml.icon + 20) * k, -27 * k)
  row.subject = bw.Text(row, ml.font.subject, bw.light)
  row.subject:SetPoint("LEFT", row, "TOPLEFT", (ml.icon + 20) * k, -60 * k)
  row.days = bw.Text(row, ml.font.days, bw.dim, "RIGHT")
  row.days:SetPoint("RIGHT", row, "TOPRIGHT", -16 * k, -27 * k)
  row.money = bw.Money(row, ml.font.money)
  local function Up() row:SetAlpha(1) end
  row:SetScript("OnMouseDown", function() row:SetAlpha(0.7) end)
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    if bw.TapBlocked(page) then return end
    if row.index then ml.OpenLetter(row.index) end
  end)
  return row
end

function ml.FirstLine(text, width, size)
  local lines = ml.pages.inbox:Wrap(text, width, size)
  if table.getn(lines) > 1 then return lines[1] .. "..." end
  return lines[1] or ""
end

function ml.PaintRow(row, h)
  local k, page = bw.k, ml.pages.inbox
  row.index = h.index
  local item = h.item and ml.Item(h.index)
  local icon = item and item.texture
  if not icon and h.money > 0 then icon = ml.coinIcon end
  if not icon and type(h.stationery) == "string" and h.stationery ~= "" then
    icon = h.stationery
  end
  row.icon:SetTexture(icon or ml.letterIcon)
  row.icon:SetAlpha(h.read and 0.55 or 1)
  row.count:SetText(item and item.count > 1 and tostring(item.count) or "")
  local room = page.inner - ml.icon - 40
  row.sender:SetText(ml.FirstLine(h.sender, room - 130, ml.font.sender))
  bw.Color(row.sender, h.read and bw.dim or bw.gold)
  local sum = h.cod > 0 and h.cod or h.money
  row.subject:SetText(ml.FirstLine(h.subject, room - (sum > 0 and 170 or 0), ml.font.subject))
  bw.Color(row.subject, h.read and bw.dim or bw.light)
  row.days:SetText(ml.Days(h.days))
  if sum > 0 then
    row.money.Set(sum, "RIGHT", row, "BOTTOMRIGHT", -14 * k, 26 * k)
    -- Red: a price to pay (C.O.D.), not money to take.
    local n
    for n = 1, 3 do bw.Color(row.money.parts[n].text, h.cod > 0 and mc.red or bw.light) end
  else
    row.money.Hide()
  end
end

function ml.RenderInbox()
  local k, page = bw.k, ml.pages.inbox
  ml.ShowPage(page)
  local count, shown, takeable = ml.Count(), 0, false
  local i
  for i = 1, count do
    local h = ml.Header(i)
    if h then
      shown = shown + 1
      local row = ml.rows[shown]
      if not row then
        row = ml.NewRow()
        ml.rows[shown] = row
      end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", page.list, "TOPLEFT", 0, -(shown - 1) * ml.rowPitch * k)
      ml.PaintRow(row, h)
      row:Show()
      if h.cod == 0 and (h.money > 0 or h.item) then takeable = true end
    end
  end
  for i = shown + 1, table.getn(ml.rows) do ml.rows[i]:Hide() end
  page.content = shown * ml.rowPitch
  bw.ScrollTo(page.offset, page)
  if shown == 0 then
    ml.note:SetText(M.L("MAILBOX_EMPTY"))
    ml.note:Show()
  else
    ml.note:Hide()
  end
  ml.Title(M.L("MAILBOX_TITLE"), M.LN("MAILBOX_LETTERS", shown))
  ml.Footer({ { text = M.L(ml.taking and "MAILBOX_STOP" or "MAILBOX_OPEN_ALL"),
                gold = true, off = not (takeable or ml.taking),
                run = function()
                  if ml.taking then ml.StopTaking() else ml.OpenAll() end
                end } })
end

-- ---------------------------------------------------------------------------
-- One letter
-- ---------------------------------------------------------------------------
function ml.Read(index)
  local ok, body, _, canTake, invoice = M.CallGlobal("GetInboxText", index)
  if not ok then return nil, false, false end
  return type(body) == "string" and body or nil, Flag(canTake), Flag(invoice)
end

function ml.OpenLetter(index)
  if not ml.Header(index) then return end
  ml.StopTaking()
  ml.Read(index)
  -- Read again: opening an unread letter can shorten its days left.
  local h = ml.Header(index)
  if not h then return end
  ml.letter = { index = index, sender = h.sender, subject = h.subject, days = h.days }
  ml.pages.letter.offset = 0
  ml.Refresh()
end

function ml.CloseLetter()
  ml.letter = nil
  M.CallGlobal("StaticPopup_Hide", ml.confirm)
  ml.Refresh()
end

-- Runs `action(header)` only while the open letter is still there.
function ml.OnLetter(action)
  local h = ml.Current()
  if h then action(h) end
  ml.dirty = true
end

function ml.TakeItem()
  ml.OnLetter(function(h)
    if h.cod <= 0 then
      M.CallGlobal("TakeInboxItem", h.index)
      return
    end
    if h.cod > mc.Money() then
      M.Print(M.L("MERCHANT_NO_MONEY"))
      return
    end
    bw.Confirm(ml.confirm, string.format(M.L("MAILBOX_COD_CONFIRM"), ml.Price(h.cod)),
               M.L("MAILBOX_PAY"), function()
                 ml.OnLetter(function(now)
                   if now.cod == h.cod then M.CallGlobal("TakeInboxItem", now.index) end
                 end)
               end)
  end)
end

function ml.TakeMoney()
  ml.OnLetter(function(h) M.CallGlobal("TakeInboxMoney", h.index) end)
end

function ml.TakeCopy()
  ml.OnLetter(function(h) M.CallGlobal("TakeInboxTextItem", h.index) end)
end

function ml.CanDelete(index)
  local ok, can = M.CallGlobal("InboxItemCanDelete", index)
  return ok and Flag(can)
end

-- Delete, or Return to the sender where the client does not allow deleting.
function ml.Discard()
  ml.OnLetter(function(h)
    local delete = ml.CanDelete(h.index)
    local text = M.L(delete and "MAILBOX_DELETE_CONFIRM" or "MAILBOX_RETURN_CONFIRM")
    if delete and (h.item or h.money > 0) then
      text = text .. "\n" .. M.L("MAILBOX_ATTACHMENTS_LOST")
    end
    bw.Confirm(ml.confirm, text, M.L(delete and "COMMON_DELETE" or "MAILBOX_RETURN"),
               function()
                 ml.OnLetter(function(now)
                   if now.item ~= h.item or now.money ~= h.money or
                      ml.CanDelete(now.index) ~= delete then return end
                   M.CallGlobal(delete and "DeleteInboxItem" or "ReturnInboxItem", now.index)
                   ml.letter = nil
                 end)
               end)
  end)
end

function ml.Reply()
  ml.OnLetter(function(h)
    if not h.name then return end
    local prefix = M.L("MAILBOX_REPLY_PREFIX")
    local subject = h.subject
    if string.sub(subject, 1, string.len(prefix)) ~= prefix then
      subject = prefix .. subject
    end
    ml.SetDraft(h.name, string.sub(subject, 1, ml.subjectMax))
    ml.SetView("send")
  end)
end

function ml.Invoice(page, index)
  local ok, kind, item, player, bid, buyout, deposit, cut =
    M.CallGlobal("GetInboxInvoiceInfo", index)
  if not ok or not kind then return end
  if item then page:Text(item, 22, bw.gold) end
  if player then
    page:Text(string.format(M.L(kind == "buyer" and "MAILBOX_SELLER" or "MAILBOX_BUYER"),
                            player), 20, bw.light)
  end
  local sums = { { "MAILBOX_PRICE", bid }, { "MAILBOX_DEPOSIT", deposit },
                 { "MAILBOX_AUCTION_CUT", cut } }
  local i
  for i = 1, kind == "buyer" and 1 or 3 do
    page:Money(M.L(sums[i][1]), tonumber(sums[i][2]) or 0)
  end
  page:Gap(8)
end

-- ---------------------------------------------------------------------------
-- The letter page
-- ---------------------------------------------------------------------------
-- A frame of the letter page placed in the window's units.
function ml.ReadBox(parent, x, top, width, height)
  local k = bw.k
  local box = CreateFrame("Frame", nil, parent)
  box:SetFrameLevel(parent:GetFrameLevel() + 1)
  box:SetWidth(width * k)
  box:SetHeight(height * k)
  box:SetPoint("TOPLEFT", ml.frame, "TOPLEFT", x * k, -top * k)
  bw.NineSlice(box, "BACKGROUND", "BoxFrame", 14)
  return box
end

-- One attachment: icon, what a tap takes, and the price of a C.O.D. item.
function ml.NewTake()
  local k, r = bw.k, ml.read
  local width = ml.width - r.pad * 2
  local row = CreateFrame("Button", nil, ml.reader)
  row:SetFrameLevel(ml.reader:GetFrameLevel() + 2)
  row:SetWidth(width * k)
  row:SetHeight(r.takeHeight * k)
  row:EnableMouse(true)
  row.width = width
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", r.takeHeight)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetWidth((r.takeHeight - 12) * k)
  row.icon:SetHeight((r.takeHeight - 12) * k)
  row.icon:SetPoint("LEFT", row, "LEFT", 10 * k, 0)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.label = bw.Text(row, ml.font.field, bw.light)
  row.label:SetPoint("LEFT", row, "LEFT", (r.takeHeight + 12) * k, 0)
  row.cod = bw.Money(row, ml.font.money)
  local function Up() bw.SetSlices(row.face, "Row_Normal") end
  row:SetScript("OnMouseDown", function() bw.SetSlices(row.face, "Row_Selected") end)
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    if row.run then row.run() end
  end)
  return row
end

function ml.BuildReader()
  local k, r = bw.k, ml.read
  local reader = CreateFrame("Frame", nil, ml.frame)
  ml.reader = reader
  reader:SetFrameLevel(ml.frame:GetFrameLevel() + 1)
  reader:SetWidth((ml.width - r.side * 2) * k)
  reader:SetHeight((ml.height - r.top - r.bottom) * k)
  reader:SetPoint("TOPLEFT", ml.frame, "TOPLEFT", r.side * k, -r.top * k)
  bw.NineSlice(reader, "BACKGROUND", "BoxFrame", 14)
  local function Line(key, y, size, color)
    local label = bw.Text(reader, ml.font.label, bw.dim)
    label:SetPoint("LEFT", ml.frame, "TOPLEFT", r.pad * k, -y * k)
    bw.FitText(label, M.L(key), (r.valueX - r.pad - 8) * k)
    local value = bw.Text(reader, size, color)
    value:SetPoint("LEFT", ml.frame, "TOPLEFT", r.valueX * k, -y * k)
    return value
  end
  ml.from = Line("MAILBOX_LABEL_FROM", r.fromY, ml.font.sender + 6, bw.gold)
  ml.subjects = { Line("MAILBOX_LABEL_SUBJECT", r.subjectY, ml.font.field, bw.light),
                  bw.Text(reader, ml.font.field, bw.light) }
  ml.subjects[2]:SetPoint("LEFT", ml.frame, "TOPLEFT", r.valueX * k,
                          -(r.subjectY + r.subjectPitch) * k)
  local width = ml.width - r.pad * 2
  ml.bodyBox = ml.ReadBox(reader, r.pad, r.boxTop, width, 200)
  ml.pages.letter = ml.NewPage(ml.bodyBox, r.boxPad, r.boxPad, width - r.boxPad * 2 - 8,
                               200 - r.boxPad * 2, r.boxPad)
  ml.takes = { ml.NewTake(), ml.NewTake(), ml.NewTake() }
  ml.noTakes = bw.Text(reader, ml.font.label, bw.off)
  ml.noTakes:SetText(M.L("MAILBOX_NO_ATTACHMENTS"))
  reader:Hide()
end

-- The attachments of the open letter, each: icon, text, run, cod.
function ml.Takes(h, body, canTake)
  local list = {}
  if h.item then
    local item = ml.Item(h.index)
    local name = item and item.name or "..."
    if item and item.count > 1 then name = name .. " x" .. item.count end
    table.insert(list, { icon = item and item.texture or ml.letterIcon, cod = h.cod,
                         text = string.format(M.L("MAILBOX_TAKE"), name), run = ml.TakeItem })
  end
  if h.money > 0 then
    table.insert(list, { icon = ml.coinIcon, run = ml.TakeMoney,
                         text = string.format(M.L("MAILBOX_TAKE"), ml.Price(h.money)) })
  end
  if canTake and body then
    table.insert(list, { icon = ml.noteIcon, text = M.L("MAILBOX_COPY"), run = ml.TakeCopy })
  end
  return list
end

-- The rows stand over the buttons; the message box ends above them.
function ml.PlaceTakes(list, boxTop)
  local k, r = bw.k, ml.read
  local count = table.getn(list)
  local area = math.max(r.takeMin, count * r.takePitch)
  local top = ml.height - r.takeBottom - area
  local i
  for i = 1, 3 do
    local row, take = ml.takes[i], list[i]
    if take then
      row.run = take.run
      row.icon:SetTexture(take.icon)
      local room = row.width - r.takeHeight - 28
      if take.cod and take.cod > 0 then
        room = room - 170
        row.cod.Set(take.cod, "RIGHT", row, "RIGHT", -16 * k, 0)
        local n
        for n = 1, 3 do bw.Color(row.cod.parts[n].text, mc.red) end
      else
        row.cod.Hide()
      end
      row.label:SetText(ml.FirstLine(take.text, room, ml.font.field))
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", ml.frame, "TOPLEFT", r.pad * k,
                   -(top + (i - 1) * r.takePitch) * k)
      row:Show()
    else
      row:Hide()
    end
  end
  ml.noTakes:ClearAllPoints()
  ml.noTakes:SetPoint("LEFT", ml.frame, "TOPLEFT", r.pad * k, -(top + 18) * k)
  if count == 0 then ml.noTakes:Show() else ml.noTakes:Hide() end
  local height = top - 10 - boxTop
  ml.bodyBox:ClearAllPoints()
  ml.bodyBox:SetPoint("TOPLEFT", ml.frame, "TOPLEFT", r.pad * k, -boxTop * k)
  ml.bodyBox:SetHeight(height * k)
  ml.SetPageHeight(ml.pages.letter, height - r.boxPad * 2)
end

function ml.RenderLetter(h)
  local k, r = bw.k, ml.read
  local page = ml.pages.letter
  ml.ShowPage(page)
  ml.note:Hide()
  ml.Title(M.L("MAILBOX_TAB_INBOX"))
  local body, canTake, invoice = ml.Read(h.index)
  local room = ml.width - r.valueX - r.pad
  ml.from:SetText(ml.FirstLine(h.sender, room, ml.font.sender + 6))
  -- A long subject takes a second line.
  local lines = ml.pages.inbox:Wrap(h.subject, room, ml.font.field)
  ml.subjects[1]:SetText(lines[1] or "")
  ml.subjects[2]:SetText(lines[2] and (lines[2] .. (lines[3] and "..." or "")) or "")
  ml.PlaceTakes(ml.Takes(h, body, canTake),
                r.boxTop + (lines[2] and r.subjectPitch or 0))
  page:Begin()
  if invoice then ml.Invoice(page, h.index) end
  page:Text(body, ml.font.field, bw.light)
  ml.FinishPage(page)
  ml.Footer({ { text = M.L("MAILBOX_REPLY"), gold = true,
                off = not (h.reply and h.name), run = ml.Reply },
              { text = M.L(ml.CanDelete(h.index) and "COMMON_DELETE" or "MAILBOX_RETURN"),
                run = ml.Discard },
              { text = M.L("MAILBOX_CLOSE"), run = ml.CloseLetter } }, r.buttonY, r.pad)
end

-- ---------------------------------------------------------------------------
-- Open All: one request per step, money and free attachments, never a C.O.D.
-- ---------------------------------------------------------------------------
function ml.StopTaking(message)
  if not ml.taking then return end
  ml.taking = nil
  M.UnregisterUpdate("mobilemail.take")
  if message then M.Print(M.L(message)) end
  ml.dirty = true
end

function ml.TakeStep()
  local run = ml.taking
  if not run then return end
  local room = bw.FreeSlot(bw.bagIds) and true or false
  local blocked = false
  local i
  for i = ml.Count(), 1, -1 do
    local h = ml.Header(i)
    if h and h.cod == 0 and (h.money > 0 or h.item) then
      if h.money > 0 or room then
        local key = i .. h.sender .. h.subject .. h.money .. tostring(h.item)
        if key == run.key then
          run.tries = run.tries + 1
          if run.tries > ml.takeTries then
            ml.StopTaking("MAILBOX_STUCK")
            return
          end
        else
          run.key, run.tries = key, 0
        end
        M.CallGlobal(h.money > 0 and "TakeInboxMoney" or "TakeInboxItem", i)
        return
      end
      blocked = true
    end
  end
  ml.StopTaking(blocked and "BANK_BAGS_FULL" or nil)
end

function ml.OpenAll()
  bw.detail.Close()
  ml.taking = { tries = 0 }
  M.RegisterUpdate("mobilemail.take", ml.takeInterval, ml.TakeStep)
  ml.TakeStep()
  ml.Refresh()
end

-- ---------------------------------------------------------------------------
-- Send Mail: the fields hold the draft
-- ---------------------------------------------------------------------------
function ml.Writing()
  return ml.frame and ml.frame:IsShown() and ml.view == "send" and true or false
end

function ml.Typed(key)
  local edit = ml.edits[key]
  if not edit then return "" end
  local ok, text = pcall(edit.GetText, edit)
  return ok and type(text) == "string" and text or ""
end

function ml.Type(key, text)
  local edit = ml.edits[key]
  if edit then pcall(edit.SetText, edit, text or "") end
end

function ml.Blur()
  local _, edit
  for _, edit in pairs(ml.edits) do pcall(edit.ClearFocus, edit) end
end

-- ---------------------------------------------------------------------------
-- Name suggestions under "To" (core/namecomplete.lua), read by the same poll
-- ---------------------------------------------------------------------------
ml.suggest = { row = 52, pad = 8, max = 5, rows = {} }
ml.names = UnrealUI and UnrealUI.nameComplete
ml.nameState = ml.names and ml.names.NewState()

function ml.PaintSuggest()
  local sg = ml.suggest
  if not sg.frame then return end
  local list = ml.nameState.list
  local count = math.min(table.getn(list), sg.max)
  local i
  for i = 1, sg.max do
    local row = sg.rows[i]
    if i <= count then
      row.name = list[i]
      bw.FitText(row.label, list[i], (sg.width - sg.pad * 2 - 16) * bw.k)
      row:Show()
    else
      row.name = nil
      row:Hide()
    end
  end
  if count > 0 then
    sg.frame:SetHeight((count * sg.row + sg.pad * 2) * bw.k)
    sg.frame:Show()
  else
    sg.frame:Hide()
  end
end

-- Hidden until the recipient is typed again.
function ml.HideSuggest(text)
  if not ml.nameState then return end
  ml.names.Dismiss(ml.nameState, text or ml.Typed("to"))
  ml.PaintSuggest()
end

function ml.TakeName(name)
  if not name then return end
  ml.Blur()
  ml.Type("to", name)
  ml.HideSuggest(name)
end

-- The list covers the fields below, so typing in one of them closes it.
function ml.PollSuggest()
  if not ml.nameState then return end
  local below = ml.Typed("subject") .. "\n" .. ml.Typed("body")
  if below ~= ml.suggest.below then
    local first = ml.suggest.below == nil
    ml.suggest.below = below
    if not first then ml.HideSuggest() end
  end
  if ml.names.Step(ml.nameState, ml.Typed("to")) then ml.PaintSuggest() end
end

function ml.BuildSuggest(top, x, width)
  if not ml.names then return end
  local k, sg = bw.k, ml.suggest
  sg.width = width
  local frame = CreateFrame("Frame", nil, ml.panel)
  sg.frame = frame
  -- Above the fields (+2), the footer buttons' level (+10) included.
  frame:SetFrameLevel(ml.panel:GetFrameLevel() + 20)
  frame:SetWidth(width * k)
  frame:SetHeight(sg.row * k)
  frame:SetPoint("TOPLEFT", ml.panel, "TOPLEFT", x * k, -top * k)
  frame:EnableMouse(true)
  bw.NineSlice(frame, "BACKGROUND", "MenuFrame", 16)
  frame:Hide()
  local i
  for i = 1, sg.max do
    local row = CreateFrame("Button", nil, frame)
    row:SetFrameLevel(frame:GetFrameLevel() + 1)
    row:SetWidth((width - sg.pad * 2) * k)
    row:SetHeight(sg.row * k)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", sg.pad * k,
                 -(sg.pad + (i - 1) * sg.row) * k)
    row:EnableMouse(true)
    row.label = bw.Text(row, ml.font.field, bw.light)
    row.label:SetPoint("LEFT", row, "LEFT", 8 * k, 0)
    row:SetScript("OnClick", function() ml.TakeName(row.name) end)
    sg.rows[i] = row
  end
end

-- A new draft: recipient and subject given, everything else empty.
function ml.SetDraft(to, subject)
  ml.Blur()
  ml.Type("to", to)
  ml.Type("subject", subject)
  ml.Type("body", "")
  ml.Type("gold", "")
  ml.Type("silver", "")
  ml.Type("copper", "")
  ml.cod = false
  if ml.bodyPage then ml.bodyPage.offset, ml.bodyText = 0, nil end
  -- A reply's recipient is already given: no list for it.
  ml.suggest.below = nil
  ml.HideSuggest(to or "")
end

function ml.Amount()
  return (tonumber(ml.Typed("gold")) or 0) * 10000 +
         (tonumber(ml.Typed("silver")) or 0) * 100 +
         (tonumber(ml.Typed("copper")) or 0)
end

-- A bare EditBox (bags.lua's search) filling `box`; `pad` from its sides.
function ml.NewEdit(key, box, width, height, letters, pad)
  local k = bw.k
  local size = bw.FontSize(ml.font.field)
  local ok, edit = pcall(CreateFrame, "EditBox", ml.name .. key, box)
  if not ok or not edit then return nil end
  edit:SetFrameLevel(box:GetFrameLevel() + 2)
  -- A single line is drawn at the top of its own height.
  edit:SetPoint("TOPLEFT", box, "TOPLEFT", pad * k, -(height * k - size) / 2)
  edit:SetWidth((width - pad * 2) * k)
  edit:SetHeight(height * k - (height * k - size) / 2)
  bw.EditFont(edit, size)
  pcall(edit.SetAutoFocus, edit, false)
  pcall(edit.SetMaxLetters, edit, letters)
  pcall(edit.ClearFocus, edit)
  edit.uuiPadArt = box
  ml.edits[key] = edit
  return edit
end

-- A framed box on the Send Mail panel, from its top left corner.
function ml.Box(x, y, width, height, from, art)
  local k = bw.k
  local box = CreateFrame("Frame", nil, ml.panel)
  box:SetFrameLevel(ml.panel:GetFrameLevel() + 1)
  box:SetWidth(width * k)
  box:SetHeight(height * k)
  box:SetPoint("TOPLEFT", ml.panel, from or "TOPLEFT", x * k, -y * k)
  bw.NineSlice(box, "BACKGROUND", art or "BoxFrame", 14)
  return box
end

function ml.Field(key, label, top, letters)
  local k, s = bw.k, ml.send
  local text = bw.Text(ml.panel, ml.font.label, bw.light, "RIGHT")
  ml.labels[key] = text
  text:SetPoint("RIGHT", ml.panel, "TOPLEFT", (bw.side + s.labelWidth) * k,
                -(top + s.fieldHeight / 2) * k)
  bw.FitText(text, M.L(label), (s.labelWidth - 4) * k)
  local x = bw.side + s.labelWidth + 10
  local width = ml.width - x - bw.side
  ml.NewEdit(key, ml.Box(x, top, width, s.fieldHeight), width, s.fieldHeight, letters, 14)
end

-- The message box: a multi-line EditBox in a clipped area, dragged by finger.
function ml.BuildBody()
  local k, s = bw.k, ml.send
  local width = ml.width - bw.side * 2
  local height = ml.height - s.bodyTop - s.bodyBottom
  local box = ml.Box(bw.side, s.bodyTop, width, height)
  local page = { frame = box, offset = 0, content = 0, gridTop = s.bodyPad,
                 viewHeight = height - s.bodyPad * 2, width = width - s.bodyPad * 2 - 12 }
  ml.bodyPage = page
  local scroll = CreateFrame("ScrollFrame", nil, box)
  page.scroll = scroll
  scroll:SetWidth(page.width * k)
  scroll:SetHeight(page.viewHeight * k)
  scroll:SetPoint("TOPLEFT", box, "TOPLEFT", s.bodyPad * k, -s.bodyPad * k)
  local child = CreateFrame("Frame", nil, scroll)
  page.child = child
  child:SetWidth(page.width * k)
  child:SetHeight(page.viewHeight * k)
  scroll:SetScrollChild(child)
  page.list = CreateFrame("Frame", nil, child)
  page.list:SetWidth(page.width * k)
  page.list:SetHeight(page.viewHeight * k)
  page.scrollBar = bw.NewScrollBar(box, page, 60)
  local ok, edit = pcall(CreateFrame, "EditBox", ml.name .. "body", page.list)
  if not ok or not edit then return end
  edit:SetPoint("TOPLEFT", page.list, "TOPLEFT", 0, 0)
  edit:SetWidth(page.width * k)
  edit:SetHeight(page.viewHeight * k)
  pcall(edit.SetMultiLine, edit, true)
  bw.EditFont(edit, bw.FontSize(ml.font.field))
  pcall(edit.SetAutoFocus, edit, false)
  pcall(edit.SetMaxLetters, edit, ml.bodyMax)
  pcall(edit.ClearFocus, edit)
  edit.uuiPadArt = box
  ml.edits.body = edit
end

-- The typed message's height is estimated from its wrapped lines (no
-- FontString:GetStringHeight here); typing past the box scrolls to the end.
function ml.MeasureBody()
  local text, page = ml.Typed("body"), ml.bodyPage
  if text == ml.bodyText then return end
  local typed = ml.bodyText ~= nil
  ml.bodyText = text
  local lines, segment = 0, nil
  for segment in bw.detail.gmatch(text .. "\n", "([^\n]*)\n") do
    lines = lines + math.max(1, table.getn(
      ml.pages.inbox:Wrap(segment, page.width, ml.font.field)))
  end
  page.content = lines * ml.send.linePitch
  local height = math.max(page.viewHeight, page.content) * bw.k
  page.list:SetHeight(height)
  if ml.edits.body then ml.edits.body:SetHeight(height) end
  if typed then page.offset = math.max(0, page.content - page.viewHeight) end
  bw.ScrollTo(page.offset, page)
end

function ml.NewRadio(x, label, room, onClick)
  local k, s = bw.k, ml.send
  local b = CreateFrame("Button", nil, ml.panel)
  b:SetFrameLevel(ml.panel:GetFrameLevel() + 2)
  b:SetWidth((s.radio + 8 + room) * k)
  b:SetHeight(48 * k)
  b:SetPoint("LEFT", ml.panel, "BOTTOMLEFT", x * k, s.radioY * k)
  b:EnableMouse(true)
  b.art = bw.Texture(b, "ARTWORK", mc.ui .. "Mobile\\page-button", s.radio)
  b.art:SetPoint("LEFT", b, "LEFT", 0, 0)
  b.label = bw.Text(b, ml.font.small, bw.light)
  b.label:SetPoint("LEFT", b, "LEFT", (s.radio + 8) * k, 0)
  bw.FitText(b.label, M.L(label), room * k)
  b:SetScript("OnClick", function() if b.on then onClick() end end)
  function b.Paint(selected, on)
    b.on = on
    b.art:SetTexture(mc.ui .. "Mobile\\" .. (selected and "page-button-selected" or "page-button"))
    b.art:SetAlpha(on and 1 or 0.45)
    bw.Color(b.label, on and bw.light or bw.off)
  end
  return b
end

function ml.BuildSlot()
  local k, s = bw.k, ml.send
  local slot = CreateFrame("Button", nil, ml.panel)
  ml.slot = slot
  slot:SetFrameLevel(ml.panel:GetFrameLevel() + 2)
  slot:SetWidth(s.slot * k)
  slot:SetHeight(s.slot * k)
  slot:SetPoint("LEFT", ml.panel, "BOTTOMLEFT", bw.side * k, s.slotY * k)
  slot:EnableMouse(true)
  bw.NineSlice(slot, "BACKGROUND", "MenuFrame", 16)
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 6 * k, -6 * k)
  slot.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -6 * k, 6 * k)
  slot.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  slot.count = bw.Text(slot, ml.font.days, { 1, 1, 1 }, "RIGHT")
  slot.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -8 * k, 8 * k)
  slot:SetScript("OnClick", function() ml.TapAttachment() end)
end

function ml.BuildAmount()
  local k, s = bw.k, ml.send
  ml.amountLabel = bw.Text(ml.panel, ml.font.small, bw.dim)
  ml.amountLabel:SetPoint("LEFT", ml.panel, "BOTTOMLEFT", s.amountX * k, s.amountY * k)
  local coins = { { "gold", 112, 6 }, { "silver", 68, 2 }, { "copper", 68, 2 } }
  local x = s.amountX
  local i
  for i = 1, 3 do
    local key, width = coins[i][1], coins[i][2]
    local box = ml.Box(x, -(s.moneyY + s.moneyHeight / 2), width, s.moneyHeight, "BOTTOMLEFT")
    ml.NewEdit(key, box, width, s.moneyHeight, coins[i][3], 10)
    local coin = bw.Texture(ml.panel, "ARTWORK", "Interface\\MoneyFrame\\UI-MoneyIcons", 20)
    coin:SetTexCoord((i - 1) * 0.25, i * 0.25, 0, 1)
    coin:SetPoint("LEFT", box, "RIGHT", 6 * k, 0)
    table.insert(ml.moneyParts, box)
    table.insert(ml.moneyParts, coin)
    x = x + width + 46
  end
end

function ml.BuildSend()
  local s = ml.send
  local panel = CreateFrame("Frame", nil, ml.frame)
  ml.panel = panel
  panel:SetAllPoints(ml.frame)
  panel:SetFrameLevel(ml.frame:GetFrameLevel() + 1)
  panel:Hide()
  ml.Field("to", "MAILBOX_LABEL_TO", s.toTop, ml.recipientMax)
  ml.Field("subject", "MAILBOX_LABEL_SUBJECT", s.subjectTop, ml.subjectMax)
  local toX = bw.side + s.labelWidth + 10
  ml.BuildSuggest(s.toTop + s.fieldHeight, toX, ml.width - toX - bw.side)
  ml.BuildBody()
  ml.BuildSlot()
  ml.BuildAmount()
  ml.moneyRadio = ml.NewRadio(bw.side, "MAILBOX_RADIO_MONEY", s.codX - bw.side - 50,
                              function() ml.SetCOD(false) end)
  ml.codRadio = ml.NewRadio(s.codX, "MAILBOX_RADIO_COD", 80,
                            function() ml.SetCOD(true) end)
  ml.postageLabel = bw.Text(panel, ml.font.small, bw.light, "RIGHT")
  ml.postage = bw.Money(panel, ml.font.small)
  ml.bulkText = bw.Text(panel, ml.font.label, bw.light, "CENTER")
  ml.bulkText:SetPoint("CENTER", panel, "TOPLEFT", ml.width / 2 * bw.k,
                       -(s.bodyTop + 40) * bw.k)
  ml.bulkText:Hide()
end

function ml.SetCOD(cod)
  ml.Blur()
  ml.cod = cod
  ml.Refresh()
end

-- The item on the cursor becomes the attachment, in place of any other.
function ml.AttachCursor()
  if ml.Attached() then M.CallGlobal("ClearSendMail") end
  M.CallGlobal("ClickSendMailItemButton")
  -- Refused (soulbound, quest item...): back where it was.
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  local item = ml.Attached()
  if item and Trim(ml.Typed("subject")) == "" then ml.Type("subject", item.name) end
end

-- From the Inventory's item panel.
function ml.Attach(entry)
  if M.CursorHasItem() then M.CallGlobal("ClearCursor") end
  bw.moving = nil
  M.PickupContainerSlot(entry.bag, entry.slot)
  if M.CursorHasItem() then ml.AttachCursor() end
  bw.Refresh()
  ml.Refresh()
end

-- A tap on the attachment slot: takes a moved or held item, else empties it.
function ml.TapAttachment()
  ml.Blur()
  if bw.moving then
    if M.CursorHasItem() or bw.Lift(bw.moving) then ml.AttachCursor() end
    bw.EndMove()
    bw.Refresh()
  elseif M.CursorHasItem() then
    ml.AttachCursor()
  elseif ml.Attached() then
    M.CallGlobal("ClearSendMail")
  else
    M.Print(M.L("MAILBOX_ATTACH_HINT"))
  end
  ml.Refresh()
end

function ml.Send()
  if ml.pending then return end
  ml.Blur()
  local item = ml.Attached()
  local to, subject = Trim(ml.Typed("to")), Trim(ml.Typed("subject"))
  if subject == "" and item then subject = item.name end
  if to == "" or subject == "" then return end
  local amount = ml.Amount()
  local cod = ml.cod and item and amount or 0
  local money = cod == 0 and not ml.cod and amount or 0
  if money + ml.Number("GetSendMailPrice") > mc.Money() then
    M.Print(M.L("MERCHANT_NO_MONEY"))
    return
  end
  if money > 0 then M.CallGlobal("SetSendMailMoney", money) end
  if cod > 0 or ml.Number("GetSendMailCOD") > 0 then M.CallGlobal("SetSendMailCOD", cod) end
  if ml.Number("GetSendMailMoney") ~= money or ml.Number("GetSendMailCOD") ~= cod then
    M.CallGlobal("ClearSendMail")
    M.Print(M.L("MAILBOX_AMOUNT_REFUSED"))
    ml.Refresh()
    return
  end
  ml.pending = GetTime()
  ml.sentTo = to
  ml.HideSuggest()
  M.CallGlobal("SendMail", to, subject, ml.Typed("body"))
  ml.Refresh()
end

function ml.CanSend()
  return not ml.pending and Trim(ml.Typed("to")) ~= "" and
         (Trim(ml.Typed("subject")) ~= "" or ml.Attached() ~= nil)
end

function ml.PaintSend()
  ml.canSend = ml.CanSend() and true or false
  local bulk = ml.bulk
  if bulk and bulk.job then
    ml.Footer({ { text = M.L("MAILBOX_STOP"), gold = true,
                  run = function() bulk.Finish("STOPPED") end } }, ml.send.buttonY)
    return
  end
  if bulk and bulk.on then
    ml.Footer({ { text = string.format(M.L("MAILBOX_BULK_SEND_ALL"), bulk.Count()),
                  gold = true, off = bulk.Count() == 0, run = ml.AskBulk },
                { text = M.L("COMMON_CANCEL"), run = bulk.End } }, ml.send.buttonY)
    return
  end
  local list = { { text = M.L(ml.pending and "MAILBOX_SENDING" or "MAILBOX_SEND"), gold = true,
                   off = not ml.canSend, run = ml.Send } }
  if bulk then
    table.insert(list, { text = M.L("MAILBOX_BULK"), off = ml.pending and true or false,
                         run = ml.BeginBulk })
  end
  table.insert(list, { text = M.L("COMMON_CANCEL"), run = ml.Close })
  ml.Footer(list, ml.send.buttonY)
end

-- ---------------------------------------------------------------------------
-- Bulk send (core/bulkmail.lua): tap items to tick them, one letter each
-- ---------------------------------------------------------------------------
ml.bulk = UnrealUI and UnrealUI.bulkMail
ml.bulkConfirm = "UNREALUI_MOBILE_BULKASK"

function ml.BeginBulk()
  if not ml.bulk or ml.pending then return end
  ml.Blur()
  bw.EndMove()
  bw.detail.Close()
  ml.bulk.Begin()
end

-- A bag tap while ticking: true claims it.
function ml.BulkTap(e)
  local bulk = ml.bulk
  if not bulk or not bulk.on or not ml.Writing() then return false end
  if not e or e.kind or not e.slot or e.bag < 0 or e.bag > 4 then return false end
  bw.detail.Close()
  bulk.Toggle(e.bag, e.slot)
  return true
end

-- The confirmation, with the total cost of every letter.
function ml.AskBulk()
  local bulk = ml.bulk
  ml.Blur()
  ml.HideSuggest()
  local to = Trim(ml.Typed("to"))
  local problem = bulk.Check(to)
  if problem then
    M.Print(M.L("MAILBOX_BULK_" .. problem))
    return
  end
  local count = bulk.Count()
  local text = string.format(M.L("MAILBOX_BULK_CONFIRM"), to, bulk.Items(), count) .. "\n" ..
               string.format(M.L("MAILBOX_BULK_TOTAL"), bulk.Price(bulk.Cost()))
  bw.Confirm(ml.bulkConfirm, text, M.L("MAILBOX_SEND"), function()
    -- Ticks or name changed under the popup: ask again with the new total.
    if bulk.Count() ~= count or Trim(ml.Typed("to")) ~= to then
      M.RegisterUpdate("mobilemail.bulkask", 0.05, function()
        M.UnregisterUpdate("mobilemail.bulkask")
        ml.AskBulk()
      end)
      return
    end
    local started, why = bulk.Start(to)
    if not started and why then M.Print(M.L("MAILBOX_BULK_" .. why)) end
  end)
end

-- While ticking, the single letter's fields give way to the run's summary.
function ml.PaintBulk()
  local bulk = ml.bulk
  local on = bulk and bulk.on or false
  local parts = { ml.labels.subject, ml.edits.subject and ml.edits.subject.uuiPadArt,
                  ml.bodyPage and ml.bodyPage.frame, ml.slot, ml.amountLabel,
                  ml.moneyRadio, ml.codRadio }
  local i
  for i = 1, table.getn(ml.moneyParts) do table.insert(parts, ml.moneyParts[i]) end
  for i = 1, table.getn(parts) do
    if on then parts[i]:Hide() else parts[i]:Show() end
  end
  if not on then
    ml.bulkText:Hide()
    return
  end
  local job = bulk.job
  if job then
    ml.bulkText:SetText(string.format(M.L("MAILBOX_BULK_SENDING"),
                                      math.min(job.sent + 1, job.total), job.total, job.to))
  else
    ml.bulkText:SetText(M.L("MAILBOX_BULK_HINT") .. "\n\n" ..
                        string.format(M.L("MAILBOX_BULK_LETTERS"), bulk.Items(), bulk.Count()))
  end
  ml.bulkText:Show()
end

function ml.OnBulk(result, sent, total, to)
  if not ml.bulk.on then M.CallGlobal("StaticPopup_Hide", ml.bulkConfirm) end
  if result == "DONE" then
    M.Print(string.format(M.L("MAILBOX_BULK_DONE"), sent, to))
  elseif result then
    local why = result == "STOPPED" and "" or " " .. M.L("MAILBOX_BULK_" .. result)
    M.Print(string.format(M.L("MAILBOX_BULK_ENDED"), sent, total) .. why)
  end
  if ml.frame and ml.frame:IsShown() then
    bw.Refresh()
    ml.Refresh()
  end
end
if ml.bulk then ml.bulk.listeners.mobile = ml.OnBulk end

-- Typing has no event: the money fields keep digits only, the message box
-- follows its text and Send follows the fields.
function ml.PollSend()
  local keys = { "gold", "silver", "copper" }
  local i
  for i = 1, 3 do
    local text = ml.Typed(keys[i])
    local digits = string.gsub(text, "%D", "")
    if digits ~= text then ml.Type(keys[i], digits) end
  end
  ml.MeasureBody()
  ml.PollSuggest()
  if ml.bulk and ml.bulk.on then ml.bulk.Prune() end
  if (ml.CanSend() and true or false) ~= ml.canSend then ml.PaintSend() end
end

function ml.RenderSend()
  local k, s = bw.k, ml.send
  ml.ShowPage(nil)
  ml.note:Hide()
  ml.Title(M.L("MAILBOX_TAB_SEND"))
  local item = ml.Attached()
  ml.slot.icon:SetTexture(item and item.texture or nil)
  if item then ml.slot.icon:Show() else ml.slot.icon:Hide() end
  ml.slot.count:SetText(item and item.count > 1 and tostring(item.count) or "")
  -- Cash on delivery needs an item.
  if not item then ml.cod = false end
  ml.moneyRadio.Paint(not ml.cod, true)
  ml.codRadio.Paint(ml.cod, item ~= nil)
  ml.amountLabel:SetText(M.L(ml.cod and "MAILBOX_AMOUNT_COD" or "MAILBOX_AMOUNT_SEND"))
  local price = ml.Number("GetSendMailPrice")
  local bulking = ml.bulk and ml.bulk.on
  if bulking then price = ml.bulk.Cost() end
  ml.postage.Set(price, "RIGHT", ml.panel, "BOTTOMRIGHT", -bw.side * k, s.radioY * k)
  -- Left of the price's first coin.
  local first = price >= 10000 and 1 or price >= 100 and 2 or 3
  ml.postageLabel:ClearAllPoints()
  ml.postageLabel:SetPoint("RIGHT", ml.postage.parts[first].text, "LEFT", -10 * k, 0)
  bw.FitText(ml.postageLabel, M.L(bulking and "MAILBOX_BULK_COST" or "MAILBOX_POSTAGE"),
             130 * k)
  ml.MeasureBody()
  ml.PaintBulk()
  ml.PaintSend()
end

-- ---------------------------------------------------------------------------
-- Chrome and refresh
-- ---------------------------------------------------------------------------
-- The header's name and, below it, its role; a name alone sits mid band.
function ml.Title(name, role)
  local k = bw.k
  bw.FitText(ml.title, name, (ml.width - 92 - 90) * k)
  ml.subtitle:SetText(role or "")
  ml.title:ClearAllPoints()
  ml.title:SetPoint("LEFT", ml.frame, "TOPLEFT", 92 * k, -(role and 30 or 40) * k)
end

-- Up to three footer buttons, each: text, run, off, gold; `y` their centre
-- from the window's bottom, `side` their room from its sides.
function ml.Footer(list, y, side)
  local k = bw.k
  local count = table.getn(list)
  local inner = ml.width - (side or bw.side) * 2
  local width = count == 1 and 300 or math.floor((inner - (count - 1) * 12) / count)
  local left = (ml.width - width * count - 12 * (count - 1)) / 2
  local i
  for i = 1, 3 do
    local b, spec = ml.buttons[i], list[i]
    if spec then
      b.run, b.gold, b.on = spec.run, spec.gold, not spec.off
      b:SetWidth(width * k)
      b:ClearAllPoints()
      b:SetPoint("LEFT", ml.frame, "BOTTOMLEFT", (left + (i - 1) * (width + 12)) * k,
                 (y or 100) * k)
      b.SetText(spec.text)
      b.Paint()
      b:Show()
    else
      b:Hide()
    end
  end
end

function ml.NewButton()
  local b
  b = bw.Button(ml.frame, 200, 56, "", nil, function()
    if b.run then b.run() end
  end, ml.font.button)
  b:SetFrameLevel(ml.frame:GetFrameLevel() + 10)
  -- Gold for the main action and while pressed, with the merchant's label.
  function b.Paint()
    local gold = b.on and (b.gold or b.down) and true or false
    mc.Label(b.label, gold, b.on and bw.light or bw.off)
    bw.SetSlices(b.face, gold and "Button_Gold" or "Button_Dark")
  end
  return b
end

function ml.Refresh()
  if not ml.frame or not ml.frame:IsShown() then return end
  ml.dirty = false
  local h = ml.letter and ml.Current()
  if ml.letter and not h then ml.letter = nil end
  -- Only the list has the money line: elsewhere the buttons take the foot.
  local mode = ml.view == "send" and "send" or h and "letter" or "list"
  if mode == "send" then ml.panel:Show() else ml.panel:Hide() end
  if mode == "letter" then ml.reader:Show() else ml.reader:Hide() end
  if mode == "list" then ml.foot:Show() else ml.foot:Hide() end
  if mode == "send" then
    ml.RenderSend()
  elseif mode == "letter" then
    ml.RenderLetter(h)
  else
    ml.RenderInbox()
    ml.money.Set(mc.Money(), "RIGHT", ml.frame, "BOTTOMRIGHT", -30 * bw.k, 30 * bw.k)
  end
  local i
  for i = 1, table.getn(ml.tabs) do ml.tabs[i].Paint() end
  ml.state = ml.State()
end

-- What the window shows: a change with no event still redraws it.
function ml.State()
  local parts = { tostring(mc.Money()) }
  if ml.view == "send" then
    local item = ml.Attached()
    table.insert(parts, item and item.name .. item.count or "")
  else
    local i
    for i = 1, ml.Count() do
      local h = ml.Header(i)
      if h then
        local item = h.item and ml.Item(i)
        table.insert(parts, h.sender .. h.subject .. h.money .. ":" .. h.cod .. ":" ..
                     tostring(h.item) .. tostring(h.read) .. (item and item.name or ""))
      end
    end
  end
  return table.concat(parts, "|")
end

function ml.SetView(view)
  bw.CloseMenu()
  bw.detail.Close()
  ml.StopTaking()
  ml.Blur()
  M.CallGlobal("StaticPopup_Hide", ml.confirm)
  -- Leaving the tab ends the ticking; a run in progress carries on.
  if view ~= "send" and ml.bulk and not ml.bulk.job then ml.bulk.End() end
  ml.view, ml.letter = view, nil
  ml.Refresh()
end

function ml.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  local screenH = M.quickActions.ScreenHeight()
  local uiW = tonumber(UIParent:GetWidth()) or 1366
  local uiH = tonumber(UIParent:GetHeight()) or 768
  local room = screenH * uiW / uiH / k
  ml.width = math.min(ml.maxWidth, room - bw.right * 2 - ml.gap - ml.bagWidth - 16)
  ml.height = bw.normal.height
  ml.viewHeight = ml.height - ml.listTop - ml.listBottom
  local inner = ml.width - bw.side * 2

  local frame = CreateFrame("Frame", ml.name, UIParent)
  ml.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(ml.width * k)
  frame:SetHeight(ml.height * k)
  frame:SetPoint("RIGHT", UIParent, "RIGHT", -(bw.right + ml.bagWidth + ml.gap) * k, 0)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  -- Where bw.Dock lays the Inventory.
  local area = CreateFrame("Frame", nil, frame)
  ml.bagArea = area
  area:SetWidth(ml.bagWidth * k)
  area:SetHeight(ml.height * k)
  area:SetPoint("TOPLEFT", frame, "TOPRIGHT", ml.gap * k, 0)

  local portrait, title, subtitle = mc.Head(frame)
  portrait:SetTexture(mc.ui .. "Mobile\\gossip-mail")
  ml.title, ml.subtitle = title, subtitle
  bw.CloseButton(frame, 62, function() ml.Close() end, 10)

  local tabWidth = math.floor((inner - 30 - 8) / 2)
  bw.BuildTab(1, "inbox", M.L("MAILBOX_TAB_INBOX"), tabWidth, ml)
  bw.BuildTab(2, "send", M.L("MAILBOX_TAB_SEND"), tabWidth, ml)
  bw.Rule(frame, ml.listTop - 14)

  ml.pages = { inbox = ml.NewPage(frame, bw.side, ml.listTop, inner, ml.viewHeight,
                                  ml.listTop) }
  ml.BuildReader()
  ml.BuildSend()
  ml.note = bw.Text(frame, ml.font.foot, bw.dim, "CENTER")
  ml.note:SetPoint("CENTER", frame, "TOPLEFT", ml.width / 2 * k,
                   -(ml.listTop + ml.viewHeight / 2) * k)
  ml.note:Hide()

  ml.buttons = { ml.NewButton(), ml.NewButton(), ml.NewButton() }
  -- The inbox's foot: the rules and the money line.
  local foot = CreateFrame("Frame", nil, frame)
  ml.foot = foot
  foot:SetAllPoints(frame)
  foot:SetFrameLevel(frame:GetFrameLevel() + 1)
  bw.Rule(foot, ml.listBottom - 6, true)
  bw.Rule(foot, bw.footer - 12, true)
  local label = bw.Text(foot, ml.font.foot, bw.dim)
  label:SetPoint("LEFT", frame, "BOTTOMLEFT", 30 * k, 30 * k)
  label:SetText(M.L("MERCHANT_YOUR_MONEY"))
  ml.money = bw.Money(foot, ml.font.foot)

  local nextTick, nextSlow = 0, 0
  frame:SetScript("OnUpdate", function()
    ml.native:Park()
    if ml.page then
      bw.Drag(ml.page)
    elseif ml.view == "send" then
      bw.Drag(ml.bodyPage)
    end
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.1
    ml.native:Conceal(true)
    if ml.pending and now - ml.pending > ml.sendTimeout then
      ml.pending = nil
      ml.dirty = true
    end
    if now >= nextSlow then
      nextSlow = now + 0.5
      if ml.State() ~= ml.state then ml.dirty = true end
    end
    if ml.dirty then ml.Refresh() end
    if ml.view == "send" then ml.PollSend() end
  end)
  frame:SetScript("OnHide", function()
    ml.StopTaking()
    if ml.page then bw.StopScroll(ml.page) end
    bw.StopScroll(ml.bodyPage)
    ml.Blur()
    M.CallGlobal("StaticPopup_Hide", ml.confirm)
    if ml.bulk then ml.bulk.End() end
    if not ml.quiet then M.CallGlobal("CloseMail") end
    ml.native:Conceal(false)
  end)
  local special = M.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, ml.name) end
  ml.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
ml.native = dlg.New({ root = "MailFrame" })

function ml.Open()
  if not ml.built then ml.Build() end
  ml.native:Conceal(true)
  ml.view, ml.letter, ml.pending = "inbox", nil, nil
  ml.SetDraft()
  local name, page
  for name, page in pairs(ml.pages) do page.offset = 0 end
  ml.frame:Show()
  ml.Refresh()
  M.CallGlobal("CheckInbox")
  bw.Dock(ml.frame, ml.bagArea, true, ml.Close) -- closing the bag closes both
  -- The client may open its own bags; the docked Inventory stands in for them.
  M.RegisterUpdate("mobilemail.bags", 0.05, function()
    M.UnregisterUpdate("mobilemail.bags")
    M.CallGlobal("CloseAllBags")
  end)
end

function ml.Close()
  if ml.frame then ml.frame:Hide() end
end

-- The client ended the interaction, or this window cannot be drawn: the
-- client's window is left as it is.
function ml.Finish()
  ml.quiet = true
  if ml.frame then pcall(ml.frame.Hide, ml.frame) end
  ml.quiet = nil
  ml.native:Conceal(false)
end

function ml.OnEvent(name)
  if name == "MAIL_SHOW" then
    if ml.failed then return end
    local ok, err = pcall(ml.Open)
    if not ok then
      ml.failed = true
      ml.Finish()
      M.Print("mail: " .. tostring(err))
    end
    return
  end
  if name == "MAIL_CLOSED" then
    ml.Finish()
    return
  end
  if name == "MAIL_SEND_SUCCESS" and ml.pending then
    ml.pending = nil
    if ml.names and ml.sentTo then ml.names.Remember(ml.sentTo) end
    ml.SetDraft()
    M.Print(M.L("MAILBOX_SENT"))
  elseif name == "MAIL_FAILED" then
    ml.pending = nil
  end
  ml.dirty = true
end

local events = CreateFrame("Frame")
local names = { "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_INFO_UPDATE",
                "MAIL_SEND_SUCCESS", "MAIL_FAILED", "PLAYER_MONEY" }
local i
for i = 1, table.getn(names) do pcall(events.RegisterEvent, events, names[i]) end
events:SetScript("OnEvent", function(_, name) ml.OnEvent(name or event) end)
