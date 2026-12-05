-- unrealUI :: mobile/bagscategories.lua
--
-- Mobile client: the bag window's Categories tab (bags.lua), laid out as the
-- desktop category view (user request 2026-12-01): framed boxes only as wide
-- as their items, packed side by side in order, every box on a row sharing
-- one height; the free slots are one unframed button at the top left; specialty
-- bags come last with their used / total count.
--
-- The row planner is modules/bagcategoryview.lua's CV.plan; keep in step.
-- Player-made categories (core/itemcustomcategory.lua, edited in the touch
-- settings) follow Favorites, as on desktop. Lengths are reference units.
--
-- The bank window (bank.lua) lays its containers out with the same code through
-- a `host`: its list frame, bag ids, section frames, fold prefix and refresh.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw = M.bags
if not bw then return end

local cat = { sections = {} }
bw.categories = cat

-- An edit to a player-made category redraws the open bag and bank windows.
if M.customCategories then
  M.customCategories.OnChanged = function()
    bw.Refresh()
    if M.bankWindow then M.bankWindow.Refresh() end
  end
end

cat.m = { columns = 9, pitch = 96, gap = 6, inset = 10, columnGap = 8,
          sectionGap = 10, budget = 878, head = 38, toggle = 28, pad = 6 }

-- Plus and minus cells of buttons/plus-minus-button (core/media.lua,
-- M.modernWow.plusMinusCell).
cat.plusMinus = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\buttons\\plus-minus-button"
cat.cells = { plus = { 2 / 64, 22 / 64, 0, 22 / 64 },
              minus = { 2 / 64, 22 / 64, 24 / 64, 46 / 64 } }

-- ---------------------------------------------------------------------------
-- Planner: numbers in, numbers out
-- ---------------------------------------------------------------------------
function cat.BoxWidth(slots)
  return cat.m.inset * 2 + slots * cat.m.pitch - cat.m.gap
end

function cat.BodyHeight(rows)
  if rows <= 0 then return 0 end
  return cat.m.inset * 2 + rows * cat.m.pitch - cat.m.gap
end

function cat.SlotsForWidth(width)
  local m = cat.m
  local slots = math.ceil((width - m.inset * 2 + m.gap) / m.pitch)
  return math.max(1, math.min(m.columns, slots))
end

-- One row at the lowest shared height that fits the width, or nil.
function cat.Fit(specs)
  local m = cat.m
  local count = table.getn(specs)
  local total, tallest = 0, 0
  local i, h
  for i = 1, count do
    total = total + specs[i].shown
    tallest = math.max(tallest, specs[i].shown)
  end
  local first = math.max(1, math.ceil(total / m.columns))
  for h = first, math.max(first, tallest) do
    local widths = {}
    local width = (count - 1) * m.columnGap
    for i = 1, count do
      local w = specs[i].minSlots
      if specs[i].shown > 0 then w = math.max(w, math.ceil(specs[i].shown / h)) end
      widths[i] = w
      width = width + cat.BoxWidth(w)
    end
    if width <= m.budget then
      local rows = total > 0 and h or 0
      return { widths = widths, rows = rows, width = width,
               height = m.head + cat.BodyHeight(rows) }
    end
  end
  return nil
end

-- The next category joins the row when it fits and the row grows no taller
-- than a row of its own would add. `pinned` opens the first row.
function cat.Rows(specs, pinned)
  local rows, current = {}, nil
  local i, j
  if pinned then
    current = { specs = { pinned }, fit = cat.Fit({ pinned }), pinned = true }
    table.insert(rows, current)
  end
  for i = 1, table.getn(specs) do
    local spec = specs[i]
    local alone = cat.Fit({ spec })
    local joined = false
    if current then
      local count = table.getn(current.specs)
      local candidate = {}
      for j = 1, count do candidate[j] = current.specs[j] end
      table.insert(candidate, spec)
      local shared = cat.Fit(candidate)
      if shared and ((current.pinned and count == 1) or
         shared.height <= current.fit.height + cat.m.sectionGap + alone.height) then
        current.specs, current.fit = candidate, shared
        joined = true
      end
    end
    if not joined then
      current = { specs = { spec }, fit = alone }
      table.insert(rows, current)
    end
  end
  return rows
end

-- ---------------------------------------------------------------------------
-- Content
-- ---------------------------------------------------------------------------
function cat.Carried()
  return { list = bw.list, bags = bw.bagIds, sections = cat.sections, prefix = "",
           refresh = function() bw.Refresh() end }
end

-- Ordered specs of every category with items, and the free-slot spec.
function cat.Collect(bags)
  local byKey, special, list = {}, {}, {}
  local free, target = 0, nil
  local i, slot
  -- Resolved once per pass; nil while the player has no category of their own.
  local customFor = type(M.HasCustomCategories) == "function" and
                    M.HasCustomCategories() and M.CustomItemCategory or nil
  for i = 1, table.getn(bags) do
    local bag = bags[i]
    local label = bw.SpecialtyLabel(bag)
    local size = M.ContainerSlotCount(bag)
    local bucket
    if label then
      bucket = { key = "bag" .. bag, title = label, items = {}, special = true,
                 used = 0, total = size }
      table.insert(special, bucket)
    end
    for slot = 1, size do
      local link = M.ContainerSlotLink(bag, slot)
      if link then
        -- Favorites are a mark of the carried bags only.
        local favorite = not bw.InBank(bag) and M.IsFavoriteLink(link)
        -- A player-made category comes before the built-in one and lifts an
        -- item out of a specialty bag, as a favourite mark does.
        local custom = not favorite and customFor and customFor(link, bag, slot, true)
        local items
        if bucket then bucket.used = bucket.used + 1 end
        if bucket and not favorite and not custom then
          items = bucket.items
        else
          local key = (favorite and M.ItemCategoryFavorite()) or custom or
                      M.ItemCategoryFromLink(link)
          byKey[key] = byKey[key] or {}
          items = byKey[key]
        end
        table.insert(items, { bag = bag, slot = slot, sort = M.ItemSortKey(link) ..
                              string.format("|%02d|%04d", bag, slot) })
      else
        free = free + 1
        -- An ordinary bag takes any item, so its slot is the drop target.
        if not target or (target.special and not bucket) then
          target = { bag = bag, slot = slot, special = bucket and true or false }
        end
      end
    end
  end

  local function Sorted(items)
    table.sort(items, function(a, b) return a.sort < b.sort end)
    return items
  end
  local order = M.ItemCategoryOrder()
  -- Custom categories follow Favorites, in their own priority order.
  if type(M.CustomCategoryOrder) == "function" then
    local custom = M.CustomCategoryOrder()
    local at = (order[1] == M.ItemCategoryFavorite()) and 2 or 1
    for i = table.getn(custom), 1, -1 do table.insert(order, at, custom[i]) end
  end
  for i = 1, table.getn(order) do
    local items = byKey[order[i]]
    if items then
      table.insert(list, { key = order[i], title = M.ItemCategoryLabel(order[i]),
                           items = Sorted(items) })
    end
  end
  for i = 1, table.getn(special) do
    Sorted(special[i].items)
    table.insert(list, special[i])
  end
  local empty
  if target then
    empty = { key = "empty", title = M.L("BAGS_CATEGORY_EMPTY"), empty = true,
              items = { { kind = "free", bag = target.bag, free = free,
                          freeSlot = target.slot } } }
  end
  return list, empty
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function cat.Section(key, host)
  local s = host.sections[key]
  if s then return s end
  local k = bw.k
  s = { key = key }
  local level = host.list:GetFrameLevel()
  if key ~= "empty" then
    s.box = CreateFrame("Frame", nil, host.list)
    s.box:SetFrameLevel(level + 1)
    pcall(s.box.EnableMouse, s.box, false)
    bw.NineSlice(s.box, "BACKGROUND", "BoxFrame", 14)
  end
  local head = CreateFrame("Button", nil, host.list)
  head:SetFrameLevel(level + 2)
  head:SetHeight(cat.m.head * k)
  s.head = head
  s.title = bw.Text(head, bw.font.head, bw.gold)
  if key == "empty" then
    pcall(head.EnableMouse, head, false)
    s.title:SetPoint("LEFT", head, "LEFT", cat.m.pad * k, 0)
  else
    s.toggle = bw.Texture(head, "ARTWORK", cat.plusMinus, cat.m.toggle)
    s.toggle:SetPoint("LEFT", head, "LEFT", 2 * k, 0)
    s.title:SetPoint("LEFT", s.toggle, "RIGHT", cat.m.pad * k, 0)
    head:SetScript("OnClick", function()
      local collapsed = bw.Saved().collapsed
      local fold = host.prefix .. key
      collapsed[fold] = not collapsed[fold] and true or nil
      bw.CloseMenu()
      host.refresh()
    end)
  end
  s.countHolder = CreateFrame("Frame", nil, host.list)
  s.countHolder:SetFrameLevel(level + 6)
  s.countHolder:SetWidth(1)
  s.countHolder:SetHeight(1)
  s.count = bw.Text(s.countHolder, bw.font.count, { 1, 1, 1 }, "RIGHT")
  host.sections[key] = s
  return s
end

function cat.HideSection(s)
  if s.box then s.box:Hide() end
  s.head:Hide()
  s.countHolder:Hide()
end

function cat.Hide(sections)
  local _, s
  for _, s in pairs(sections or cat.sections) do cat.HideSection(s) end
end

-- Places every slot button through `place(entry, x, y)`; returns the height.
function cat.Layout(place, host)
  host = host or cat.Carried()
  local k, m = bw.k, cat.m
  local collapsed = bw.Saved().collapsed
  local list, empty = cat.Collect(host.bags)
  local i, j, n

  local function Measure(spec)
    local s = cat.Section(spec.key, host)
    spec.section = s
    spec.folded = not spec.empty and collapsed[host.prefix .. spec.key] and true or false
    s.title:SetText(spec.title)
    local width = bw.TextWidth(s.title) / k + m.pad * 2
    if not spec.empty then width = width + m.toggle + 4 end
    spec.shown = 0
    if not spec.folded then
      -- A specialty bag's count takes a cell of its own.
      spec.shown = table.getn(spec.items) + (spec.special and 1 or 0)
    end
    if spec.special then
      s.count:SetText(spec.used .. "/" .. spec.total)
      if spec.folded then width = width + bw.TextWidth(s.count) / k + m.pad end
    end
    spec.minSlots = cat.SlotsForWidth(width)
  end
  for i = 1, table.getn(list) do Measure(list[i]) end
  if empty then Measure(empty) end

  local rows = cat.Rows(list, empty)
  local block = 0
  for i = 1, table.getn(rows) do block = math.max(block, rows[i].fit.width) end
  local left = math.floor((m.budget - block) / 2)
  local drawn = {}
  local y = 0
  for i = 1, table.getn(rows) do
    local row = rows[i]
    local x = left
    for j = 1, table.getn(row.specs) do
      local spec = row.specs[j]
      local s = spec.section
      local columns = row.fit.widths[j]
      local width = cat.BoxWidth(columns)
      drawn[spec.key] = true
      s.head:ClearAllPoints()
      s.head:SetWidth(width * k)
      s.head:SetPoint("TOPLEFT", host.list, "TOPLEFT", (x + (spec.empty and 4 or 0)) * k, -y * k)
      s.head:Show()
      if s.toggle then
        local cell = spec.folded and cat.cells.plus or cat.cells.minus
        s.toggle:SetTexCoord(cell[1], cell[2], cell[3], cell[4])
      end
      local bodyY = y + m.head
      if s.box then
        if spec.shown > 0 then
          s.box:ClearAllPoints()
          s.box:SetWidth(width * k)
          s.box:SetHeight(cat.BodyHeight(row.fit.rows) * k)
          s.box:SetPoint("TOPLEFT", host.list, "TOPLEFT", x * k, -bodyY * k)
          s.box:Show()
        else
          s.box:Hide()
        end
      end
      if spec.special then
        s.count:ClearAllPoints()
        if spec.folded then
          s.count:SetPoint("LEFT", s.title, "RIGHT", m.pad * k, 0)
        else
          s.count:SetPoint("BOTTOMRIGHT", s.box, "BOTTOMRIGHT",
                           -(m.inset + 4) * k, (m.inset + 2) * k)
        end
        s.countHolder:Show()
      else
        s.countHolder:Hide()
      end
      if not spec.folded then
        for n = 1, table.getn(spec.items) do
          place(spec.items[n], x + m.inset + math.mod(n - 1, columns) * m.pitch,
                bodyY + m.inset + math.floor((n - 1) / columns) * m.pitch)
        end
      end
      x = x + width + m.columnGap
    end
    y = y + row.fit.height + m.sectionGap
  end

  local key, s
  for key, s in pairs(host.sections) do
    if not drawn[key] then cat.HideSection(s) end
  end
  return y
end
