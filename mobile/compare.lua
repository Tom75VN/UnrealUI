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

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw or not bw.detail or not M.compare then return end

local dt = bw.detail
local compare = M.compare
local cp = { rows = {}, rights = {} }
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
  frame:SetScript("OnMouseUp", function() cp.Hide() end)
  frame:SetScript("OnUpdate", cp.Follow)
  bw.Frame(frame, bw.smallUnit)
  cp.probe = bw.Text(frame, cp.size, bw.light)
  cp.probe:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  cp.probe:SetAlpha(0)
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
      line.right = M.TooltipRegionText(right)
      if line.right then line.rightColor = { right:GetTextColor() } end
      table.insert(lines, line)
    end
  end
  return lines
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

function cp.Label(pool, index)
  local label = pool[index]
  if not label then
    label = bw.Text(cp.frame, cp.size, bw.light)
    pool[index] = label
  end
  label:ClearAllPoints()
  label:Show()
  return label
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

-- One worn item: its heading, its tooltip and the change of replacing it, in
-- `room` rows. The item's own lines give way before the changes do.
function cp.Section(out, item, hovered, room)
  local lines = M.ScanWithTooltip(cp.tip, cp.ReadTip, item.slot)
  if type(lines) ~= "table" or table.getn(lines) == 0 then return end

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
    table.insert(tail, { text = " ", color = bw.light })
    cp.Add(tail, M.L("COMPARE_SUMMARY"), bw.gold)
    for i = 1, table.getn(changes) do
      cp.Add(tail, changes[i].text, changes[i].gain and cp.gain or cp.loss)
    end
  end

  local heading = M.G("CURRENTLY_EQUIPPED")
  if type(heading) ~= "string" or heading == "" then heading = M.L("COMPARE_EQUIPPED") end
  if table.getn(out) > 0 then table.insert(out, { text = " ", color = bw.light }) end
  table.insert(out, { text = heading, color = bw.dim })
  local keep = math.max(1, room - 1 - table.getn(tail))
  for i = 1, math.min(keep, table.getn(own)) do table.insert(out, own[i]) end
  for i = 1, table.getn(tail) do table.insert(out, tail[i]) end
end

function cp.Draw(out)
  local frame, k = cp.frame, bw.k
  local rights = 0
  local i
  for i = 1, table.getn(out) do
    local row = out[i]
    local y = -(cp.pad + (i - 1) * cp.pitch) * k
    local label = cp.Label(cp.rows, i)
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", cp.pad * k, y)
    label:SetText(row.text)
    bw.Color(label, row.color)
    if row.right then
      rights = rights + 1
      local right = cp.Label(cp.rights, rights)
      right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -cp.pad * k, y)
      right:SetText(row.right)
      bw.Color(right, row.rightColor or row.color)
    end
  end
  dt.HideFrom(cp.rows, table.getn(out) + 1)
  dt.HideFrom(cp.rights, rights + 1)
  cp.height = (cp.pad * 2 + table.getn(out) * cp.pitch) * k
  frame:SetHeight(cp.height)
end

-- ---------------------------------------------------------------------------
-- Placement
-- ---------------------------------------------------------------------------
-- Beside the host, tops level: on the preferred side when the screen has room
-- there, else on the other, else on the roomier one; raised to stay on screen.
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

  local need = (cp.width + cp.gap) * bw.k * own
  local roomLeft = left * scale
  local roomRight = edge * UIParent:GetEffectiveScale() - right * scale
  local toRight = cp.preferRight
  if toRight and roomRight < need then toRight = roomLeft < need and roomRight > roomLeft
  elseif not toRight and roomLeft < need then toRight = roomRight >= need or roomRight > roomLeft
  end
  local lift = math.max(0, cp.height - top * scale / own)

  local place = tostring(toRight) .. ":" .. math.floor(lift + 0.5)
  if cp.place == place and cp.placedHost == host then return end
  frame:SetAlpha(1)
  cp.place, cp.placedHost = place, host
  frame:ClearAllPoints()
  if toRight then
    frame:SetPoint("TOPLEFT", host, "TOPRIGHT", cp.gap * bw.k, lift)
  else
    frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -cp.gap * bw.k, lift)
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
  local count = table.getn(worn)
  local room = math.floor((bw.height - cp.pad * 2) / cp.pitch)
  -- Two sections also have a blank row between them.
  room = math.floor((room - (count - 1)) / count)
  local out = {}
  local i
  for i = 1, count do cp.Section(out, worn[i], hovered, room) end
  if table.getn(out) == 0 then
    cp.Hide()
    return
  end

  cp.host, cp.preferRight = host, preferRight and true or false
  cp.place = nil
  -- Unseen until Follow has put it beside the host.
  cp.frame:SetAlpha(0)
  cp.frame:Show()
  cp.Draw(out)
  -- Anchored somewhere until Follow can measure the host.
  cp.frame:ClearAllPoints()
  cp.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end
