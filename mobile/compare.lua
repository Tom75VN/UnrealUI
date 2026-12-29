-- unrealUI :: mobile/compare.lua
--
-- Mobile client: "Currently Equipped" beside the details of an item that can be
-- equipped, as the desktop comparison tooltips do (user request, 2026-12-04).
-- Used by the item panel (bagsdetail.lua), the quest window (quest.lua) and the
-- Quest Log's reward tooltip (questjournal.lua). The worn slots and the stat
-- changes are core/itemcompare.lua's.
--
-- One panel for every host: it follows the host passed to Show and hides itself
-- when that host does. Two rings or trinkets share it, one above the other.
-- Every line of the worn item is listed; what is taller than the screen scrolls
-- by finger, with the stat changes moved above the item's text.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw or not bw.detail or not M.compare then return end

local dt = bw.detail
local compare = M.compare
local cp = {}
compare.panel = cp

cp.scanner = "UnrealUIMobileCompareTip"
cp.width, cp.pad, cp.gap = 360, 22, 10
cp.size, cp.pitch = 18, 23
cp.gain = { 0.25, 0.75, 0.30 }
cp.loss = { 1.00, 0.20, 0.20 }

M.AddStrings("enUS", { COMPARE_EQUIPPED = "Currently Equipped",
                       COMPARE_SUMMARY = "If you replace this item :" })
M.AddStrings("frFR", { COMPARE_EQUIPPED = "Actuellement equipe",
                       COMPARE_SUMMARY = "Si vous remplacez cet objet :" })
M.AddStrings("ruRU", { COMPARE_EQUIPPED = "Сейчас надето",
                       COMPARE_SUMMARY = "Если заменить этот предмет:" })
M.AddStrings("zhCN", { COMPARE_EQUIPPED = "当前装备",
                       COMPARE_SUMMARY = "如果替换此物品：" })

function cp.Build()
  if cp.frame then return end
  -- The scale and the drawing helpers are the Inventory window's.
  if not bw.built then bw.Build() end
  local frame = CreateFrame("Frame", "UnrealUIMobileCompare", UIParent)
  cp.frame = frame
  frame:Hide()
  frame:SetFrameStrata("TOOLTIP")
  frame:SetWidth(cp.width * bw.k)
  frame:SetHeight(120 * bw.k)
  frame:EnableMouse(true)
  frame:SetScript("OnMouseDown", function() cp.pressX, cp.pressY = M.scroll.Cursor() end)
  frame:SetScript("OnMouseUp", cp.Tap)
  frame:SetScript("OnUpdate", cp.OnUpdate)
  bw.Frame(frame, bw.smallUnit)
  cp.probe = bw.Text(frame, cp.size, bw.light)
  cp.probe:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  cp.probe:SetAlpha(0)
  cp.text = dt.NewText(frame, cp.size, cp.pitch)
  cp.level = frame:GetFrameLevel()
end

-- A tap closes the panel; a drag that scrolled its text does not.
function cp.Tap()
  local list = cp.text.list
  if list.max > 0 then
    local _, y = M.scroll.Cursor()
    if list.scroller:TapBlocked() or (y and cp.pressY and math.abs(y - cp.pressY) > 12) then
      return
    end
  end
  cp.Hide()
end

cp.popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" }

function cp.Asking()
  local i
  for i = 1, 4 do
    local popup = M.G(cp.popups[i])
    if popup and popup:IsShown() then return true end
  end
  return false
end

-- The panel's strata is above the client's dialogs, so while one is up (the
-- bind-on-equip question) it is unseen and takes no tap (user report
-- 2026-12-11).
function cp.Yield()
  local asking = cp.Asking()
  if asking then
    cp.frame:SetAlpha(0)
  elseif cp.yielded and cp.place then
    cp.frame:SetAlpha(1)
  end
  if asking ~= cp.yielded then
    cp.yielded = asking
    cp.frame:EnableMouse(not asking)
  end
end

function cp.OnUpdate()
  if cp.text.list.max > 0 then cp.text.list:Step() end
  cp.Follow()
  if cp.host then cp.Yield() end
end

function cp.Hide()
  cp.host = nil
  if cp.frame then cp.frame:Hide() end
end

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
function cp.ReadTip(tip, slot)
  if not pcall(tip.SetInventoryItem, tip, "player", slot) then return nil end
  local ok, count = pcall(tip.NumLines, tip)
  count = ok and tonumber(count) or 0
  local lines = {}
  local i
  for i = 1, count do
    local left = M.G(cp.scanner .. "TextLeft" .. i)
    local text = M.TooltipRegionText(left)
    if text then
      local line = { text = text, color = { left:GetTextColor() } }
      local right = M.G(cp.scanner .. "TextRight" .. i)
      line.right = M.GearTypeText(M.TooltipRegionText(right))
      if line.right then line.rightColor = { right:GetTextColor() } end
      table.insert(lines, line)
    end
  end
  return UnrealUI.itemSets.Extend(tip, lines)
end

-- A host's lines as the flat texts compare.Changes reads. `left` is set where
-- `text` joins both sides (quest.lua).
function cp.Texts(lines)
  local texts = {}
  local i
  for i = 1, table.getn(lines) do
    table.insert(texts, lines[i].left or lines[i].text)
    if lines[i].right then table.insert(texts, lines[i].right) end
  end
  return texts
end

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------
function cp.Measure(text)
  cp.probe:SetText(text)
  return bw.TextWidth(cp.probe)
end

function cp.Wrap(text, room)
  return dt.Wrap(text, room, cp.size, cp.Measure)
end

-- One wrapped row per entry of `out`: { text, color, right, rightColor }.
function cp.Add(out, text, color, right, rightColor)
  local room = (cp.width - cp.pad * 2) * bw.k
  if right then room = room - cp.Measure(right) - 10 * bw.k end
  local rows = cp.Wrap(text, room)
  local i
  for i = 1, table.getn(rows) do
    table.insert(out, { text = rows[i], color = color,
                        right = i == 1 and right or nil, rightColor = rightColor })
  end
end

-- One worn item: its heading, its tooltip and the changes of replacing it.
function cp.Section(item, hovered)
  local lines = M.ScanWithTooltip(cp.tip, cp.ReadTip, item.slot)
  if type(lines) ~= "table" or table.getn(lines) == 0 then return nil end

  local own = {}
  local color = M.merchant and M.merchant.LinkColor(item.link) or lines[1].color
  cp.Add(own, lines[1].text, color)
  local i
  for i = 2, table.getn(lines) do
    local line = lines[i]
    cp.Add(own, line.text, dt.IsEffect(line.text) and dt.green or line.color,
           line.right, line.rightColor)
  end

  local tail = {}
  local changes = compare.Changes(hovered, cp.Texts(lines))
  if table.getn(changes) > 0 then
    cp.Add(tail, M.L("COMPARE_SUMMARY"), bw.gold)
    for i = 1, table.getn(changes) do
      cp.Add(tail, changes[i].text, changes[i].gain and cp.gain or cp.loss)
    end
  end

  local heading = M.G("CURRENTLY_EQUIPPED")
  if type(heading) ~= "string" or heading == "" then heading = M.L("COMPARE_EQUIPPED") end
  return { heading = { text = heading, color = bw.dim }, own = own, tail = tail }
end

local function Append(out, rows)
  local i
  for i = 1, table.getn(rows) do table.insert(out, rows[i]) end
end

-- All sections as one list of rows. The changes follow their item; when that
-- would leave them below the `most` rows in view, they come first.
function cp.Rows(sections, most)
  local total = 0
  local i
  for i = 1, table.getn(sections) do
    local s = sections[i]
    local tail = table.getn(s.tail)
    total = total + 1 + table.getn(s.own) + (tail > 0 and tail + 1 or 0)
            + (i > 1 and 1 or 0)
  end
  local out = {}
  local blank = { text = " ", color = bw.light }
  for i = 1, table.getn(sections) do
    local s = sections[i]
    local changed = table.getn(s.tail) > 0
    if i > 1 then table.insert(out, blank) end
    table.insert(out, s.heading)
    if changed and total > most then
      Append(out, s.tail)
      table.insert(out, blank)
      Append(out, s.own)
    else
      Append(out, s.own)
      if changed then
        table.insert(out, blank)
        Append(out, s.tail)
      end
    end
  end
  return out
end

-- The rows the screen's height holds.
function cp.Most()
  return math.floor((bw.height - cp.pad * 2) / cp.pitch)
end

function cp.Draw(out)
  local k = bw.k
  local view = dt.SetRows(cp.text, out, cp.pad, cp.pad, cp.width - cp.pad * 2, cp.Most())
  cp.height = cp.pad * 2 * k + view * k
  cp.frame:SetHeight(cp.height)
end

-- ---------------------------------------------------------------------------
-- Placement
-- ---------------------------------------------------------------------------
-- The standalone bag shares this panel's strata at a higher level, and hid it
-- wherever the two overlap (player report 2026-12-29): beside the item panel it
-- goes over the whole bag. Other hosts keep the level it was built with.
function cp.Raise()
  local level = cp.level
  if cp.host == dt.panel then level = math.max(level, bw.TopLevel(bw.frame, 1) + 2) end
  if cp.frame:GetFrameLevel() == level then return end
  bw.SetLevel(level, cp.frame, cp.text.list.frame)
  dt.LevelText(cp.text)
end

-- Beside the host, tops level: on the preferred side when the screen has room
-- there, else on the other, else on the roomier one; raised to stay on screen.
-- A side short of room by no more than the gap and the item panel's empty
-- margin still counts: the panel then stops at the screen's edge.
-- Per frame, since a host just shown may not be measurable yet.
function cp.Follow()
  local host, frame = cp.host, cp.frame
  if not host or not host:IsVisible() then
    cp.Hide()
    return
  end
  local scale = host:GetEffectiveScale()
  local left, right, top = host:GetLeft(), host:GetRight(), host:GetTop()
  local edge = UIParent:GetRight()
  local own = frame:GetEffectiveScale()
  if not (scale and left and right and top and edge and own) then return end

  local full = (cp.width + cp.gap) * bw.k * own
  local spare = host == dt.panel and (cp.gap + dt.pad) * bw.k * own or 0
  local need = full - spare
  local roomLeft = left * scale
  local roomRight = edge * UIParent:GetEffectiveScale() - right * scale
  local toRight = cp.preferRight
  if toRight and roomRight < need then toRight = roomLeft < need and roomRight > roomLeft
  elseif not toRight and roomLeft < need then toRight = roomRight >= need or roomRight > roomLeft
  end
  local lift = math.max(0, cp.height - top * scale / own)
  local short = math.min(spare, math.max(0, full - (toRight and roomRight or roomLeft)))
  local gap = cp.gap * bw.k - short / own

  local place = tostring(toRight) .. ":" .. math.floor(lift + 0.5) .. ":" .. math.floor(gap + 0.5)
  if cp.place == place and cp.placedHost == host then return end
  frame:SetAlpha(1)
  cp.place, cp.placedHost = place, host
  cp.Raise()
  frame:ClearAllPoints()
  if toRight then
    frame:SetPoint("TOPLEFT", host, "TOPRIGHT", gap, lift)
  else
    frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -gap, lift)
  end
end

-- Shows what is worn where `link` would go, beside `host`; `lines` are the
-- hovered item's tooltip lines. Hides for an item nothing worn competes with.
function cp.Show(host, link, lines, preferRight)
  local worn = host and compare.Worn(link) or {}
  if table.getn(worn) == 0 then
    cp.Hide()
    return
  end
  cp.Build()
  if cp.tip == nil then cp.tip = M.CreateScannerTooltip(cp.scanner) or false end
  if not cp.tip then return end

  local hovered = cp.Texts(lines or {})
  local sections = {}
  local i
  for i = 1, table.getn(worn) do
    local section = cp.Section(worn[i], hovered)
    if section then table.insert(sections, section) end
  end
  if table.getn(sections) == 0 then
    cp.Hide()
    return
  end
  local out = cp.Rows(sections, cp.Most())

  cp.host, cp.preferRight = host, preferRight and true or false
  cp.place = nil
  -- Unseen until Follow has put it beside the host.
  cp.frame:SetAlpha(0)
  cp.frame:Show()
  cp.text.list:Reset()
  cp.Draw(out)
  -- Anchored somewhere until Follow can measure the host.
  cp.frame:ClearAllPoints()
  cp.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end
