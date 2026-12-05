-- unrealUI :: mobile/loot.lua
--
-- Mobile client: the loot window (user request 2026-12-05): the merchant
-- window's header, one large row per item with a Take face, and page buttons.
--
-- Only the client's own loot buttons can claim an item: scripted LootSlot does
-- nothing (loot.native_shift_autoloot_and_scripted_slot_failure, desktop). So
-- this window only draws. LootButton1..n, LootCloseButton and the page arrows
-- are laid over its rows and buttons at alpha 0, where they take the taps (an
-- alpha 0 button still does, see merchant.lua). LootFrame stays shown, alpha 0
-- and parked off screen: hiding it closes the loot. Its text does not follow
-- alpha (dialog.lua), so the rows' own strings are parked too.
--
-- A looted item leaves as on desktop (modules/lootdesign.lua, timings in
-- core/media.lua M.loot): a copy of its row slides right while it fades, and
-- its place stays empty until the client puts another item there.
--
-- "/uui loot [count]" (core/commands.lua) opens the window with made-up items.
--
-- Drawn at scale 1 in reference units times bw.k, with the bag window's art and
-- helpers.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local bw, mc = M.bags, M.merchant
if not bw or not mc then return end

local lt = { name = "UnrealUIMobileLoot", rows = {}, moved = {}, regions = {},
             shown = {}, fade = {}, ghosts = {}, ghostSerial = 0, ghostNext = 0 }
M.lootWindow = lt

lt.width = 600
lt.listTop, lt.bottom = 88, 18
lt.rowHeight, lt.rowPitch, lt.icon = 96, 104, 78
lt.takeWidth, lt.takeHeight = 108, 56
lt.footer = 80
lt.top = 300            -- window top above the screen's centre
lt.x = 0                -- off centre while roll cards show (lootroll.lua)
lt.maxRows = 12
lt.testRows = 4         -- rows of a test page, as the client's window
lt.park = 4000
lt.openGrace = 0.5      -- LootFrame may be shown after LOOT_OPENED reaches here
lt.font = { name = 23, sub = 17, count = 19, take = 19 }
lt.quality = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [6] = { 0.90, 0.80, 0.50 } }
-- The interact button's art without its pointer, as in the NPC dialogue.
lt.headIcon = mc.ui .. "Mobile\\gossip-lootall"
lt.samples = {
  { texture = "INV_Misc_Coin_05", name = "1 Silver, 35 Copper", coin = true },
  { texture = "INV_Misc_Food_14", name = "Chunk of Boar Meat", count = 3, quality = 1 },
  { texture = "INV_Sword_04", name = "Gleaming Claymore", quality = 2 },
  { texture = "INV_Misc_Pelt_Wolf_01", name = "Ruined Pelt", count = 2, quality = 0 },
  { texture = "INV_Chest_Cloth_17", name = "Robes of the Moonlit Wanderer", quality = 3 },
  { texture = "INV_Fabric_Linen_01", name = "Linen Cloth", count = 12, quality = 1 },
  { texture = "INV_Jewelry_Ring_03", name = "Band of the Forgotten King", quality = 4 },
  { texture = "INV_Hammer_05", name = "Sulfuron Hammer", quality = 5 },
}

function lt.Flag(value)
  return value and value ~= 0 and true or false
end

function lt.Shown(frame)
  if not frame then return false end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and lt.Flag(shown)
end

function lt.QualityColor(quality)
  return lt.quality[quality] or bw.quality[quality] or bw.light
end

-- ---------------------------------------------------------------------------
-- The client's buttons and window
-- ---------------------------------------------------------------------------
-- What an object looked like before it was first moved, for lt.Restore. `store`
-- keeps the roll cards' objects (lootroll.lua) apart from this window's.
function lt.Remember(object, store)
  store = store or lt.moved
  if store[object] then return end
  local state = { points = mc.ReadPoints(object) }
  local function Read(key, method)
    if type(object[method]) ~= "function" then return end
    local ok, value = pcall(object[method], object)
    if ok then state[key] = value end
  end
  Read("width", "GetWidth")
  Read("height", "GetHeight")
  Read("alpha", "GetAlpha")
  Read("level", "GetFrameLevel")
  Read("strata", "GetFrameStrata")
  store[object] = state
end

function lt.Park(object, store)
  if not object then return end
  local ok, point, _, _, x, y = pcall(object.GetPoint, object, 1)
  if ok and point == "TOPLEFT" and x == -lt.park and y == lt.park then return end
  lt.Remember(object, store)
  pcall(object.ClearAllPoints, object)
  pcall(object.SetPoint, object, "TOPLEFT", UIParent, "TOPLEFT", -lt.park, lt.park)
end

function lt.ConcealFrame()
  local frame = M.G("LootFrame")
  if not frame then return end
  lt.Remember(frame)
  frame.uuiScreenGuardOff = true -- core/screenguard.lua leaves it off screen
  if type(frame.SetClampedToScreen) == "function" then
    pcall(frame.SetClampedToScreen, frame, false)
  end
  pcall(frame.SetAlpha, frame, 0)
  lt.Park(frame)
end

-- Lays the client's `button` over `target`, unseen. Re-anchored only when it
-- is somewhere else. `level` and `store`: for the roll cards.
function lt.Cover(button, target, level, store)
  if not button or not target then return end
  lt.Remember(button, store)
  pcall(button.SetAlpha, button, 0)
  level = level or lt.frame:GetFrameLevel() + 20
  pcall(function()
    if button:GetFrameStrata() ~= "HIGH" then button:SetFrameStrata("HIGH") end
    if button:GetFrameLevel() < level then button:SetFrameLevel(level) end
  end)
  pcall(function()
    local own, theirs = button:GetEffectiveScale(), target:GetEffectiveScale()
    local ratio = theirs / own
    local width, height = target:GetWidth() * ratio, target:GetHeight() * ratio
    local left, top = button:GetLeft(), button:GetTop()
    if left and top and math.abs(left - target:GetLeft() * ratio) < 1 and
       math.abs(top - target:GetTop() * ratio) < 1 and
       math.abs(button:GetWidth() - width) < 1 then
      return
    end
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
    button:SetWidth(width)
    button:SetHeight(height)
    if button.SetHitRectInsets then button:SetHitRectInsets(0, 0, 0, 0) end
  end)
end

-- The row's own art and strings, unseen. A walked region honours Hide
-- (widgets.region_walk_wrapper_hide_honoured_setalpha_ignored).
function lt.Blank(index, button)
  local regions = lt.regions[index]
  if not regions then
    local ok, list = pcall(function() return { button:GetRegions() } end)
    regions = ok and list or {}
    lt.regions[index] = regions
  end
  local i
  for i = 1, table.getn(regions) do pcall(regions[i].Hide, regions[i]) end
  lt.Park(M.G("LootButton" .. index .. "Text"))
  lt.Park(M.G("LootButton" .. index .. "Count"))
end

function lt.Restore(store)
  local object, state
  for object, state in pairs(store or lt.moved) do
    pcall(function()
      if table.getn(state.points) > 0 then
        object:ClearAllPoints()
        local i
        for i = 1, table.getn(state.points) do
          local p = state.points[i]
          object:SetPoint(p[1], p[2] or UIParent, p[3], p[4], p[5])
        end
      end
    end)
    if state.width then pcall(object.SetWidth, object, state.width) end
    if state.height then pcall(object.SetHeight, object, state.height) end
    if state.alpha then pcall(object.SetAlpha, object, state.alpha) end
    if state.strata then pcall(object.SetFrameStrata, object, state.strata) end
    if state.level then pcall(object.SetFrameLevel, object, state.level) end
    pcall(function() object.uuiScreenGuardOff = nil end)
  end
  if not store then lt.moved = {} end
end

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------
function lt.RowCount()
  local count = 0
  while count < lt.maxRows and M.G("LootButton" .. (count + 1)) do count = count + 1 end
  local declared = tonumber(M.G("LOOTFRAME_NUMBUTTONS"))
  if declared and declared >= 1 and declared < count then count = declared end
  return count
end

function lt.Total()
  local ok, total = M.CallGlobal("GetNumLootItems")
  return ok and tonumber(total) or 0
end

-- The loot slot a native row shows: its `.slot`, else Vanilla's page sums.
function lt.Slot(button, index, total, rows)
  local slot = tonumber(button.slot)
  if slot and slot >= 1 and slot <= total then return slot end
  local frame = M.G("LootFrame")
  local page = frame and tonumber(frame.page) or 1
  local per = total > rows and rows - 1 or rows
  slot = per * (math.max(1, page) - 1) + index
  if slot > total then return nil end
  return slot
end

function lt.Entry(slot)
  local ok, texture, name, count, quality = M.CallGlobal("GetLootSlotInfo", slot)
  if not ok or not texture then return nil end
  local coinOk, coin = M.CallGlobal("LootSlotIsCoin", slot)
  return { texture = texture, name = name or "", count = tonumber(count) or 0,
           quality = tonumber(quality), coin = coinOk and lt.Flag(coin) }
end

-- Items of a page: all rows, or one fewer when there are pages.
function lt.PerPage(total, rows)
  return total > rows and rows - 1 or rows
end

-- Rows to draw, keyed by their place: { entry, slot, native }; then the items
-- left, the page buttons and the items of a page.
function lt.ReadClient()
  local list = {}
  local total, rows = lt.Total(), lt.RowCount()
  local left = 0
  local i
  for i = 1, total do
    local ok, texture = M.CallGlobal("GetLootSlotInfo", i)
    if ok and texture then left = left + 1 end
  end
  for i = 1, rows do
    local button = M.G("LootButton" .. i)
    lt.Blank(i, button)
    if lt.Shown(button) then
      local slot = lt.Slot(button, i, total, rows)
      local entry = slot and lt.Entry(slot)
      if entry then list[i] = { entry = entry, slot = slot, native = button } end
    end
  end
  return list, left, lt.Shown(M.G("LootFrameUpButton")),
         lt.Shown(M.G("LootFrameDownButton")), lt.PerPage(total, rows)
end

function lt.ReadTest()
  local total = table.getn(lt.test)
  local per = lt.PerPage(total, lt.testRows)
  local pages = math.max(1, math.ceil(total / per))
  lt.page = math.max(1, math.min(pages, lt.page))
  local list, left = {}, 0
  local i
  for i = 1, total do
    if not lt.test[i].taken then left = left + 1 end
  end
  for i = 1, per do
    local index = (lt.page - 1) * per + i
    local entry = lt.test[index]
    if entry and not entry.taken then list[i] = { entry = entry, slot = index } end
  end
  return list, left, lt.page > 1, lt.page < pages, per
end

-- ---------------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------------
function lt.NewRow(parent, level)
  local k = bw.k
  local row = CreateFrame("Button", nil, parent)
  local width = lt.width - bw.side * 2
  row:SetWidth(width * k)
  row:SetHeight(lt.rowHeight * k)
  row:SetFrameLevel(level or lt.frame:GetFrameLevel() + 3)
  row.face = bw.Slices(row, "BACKGROUND", "Row_Normal", lt.rowHeight)
  local slot = bw.Texture(row, "BORDER", bw.art .. "ItemSlot", lt.icon)
  slot:SetPoint("LEFT", row, "LEFT", 10 * k, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 5 * k, -5 * k)
  row.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -5 * k, 5 * k)
  row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  row.rim = bw.Texture(row, "OVERLAY", bw.art .. "ItemRim")
  row.rim:SetAllPoints(slot)
  -- On a child frame, over the rim.
  local over = CreateFrame("Frame", nil, row)
  over:SetAllPoints(row)
  over:SetFrameLevel(row:GetFrameLevel() + 1)
  row.count = bw.Text(over, lt.font.count, { 1, 1, 1 }, "RIGHT")
  row.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -7 * k, 7 * k)
  local textX = lt.icon + 24
  row.nameRoom = (width - textX - lt.takeWidth - 24) * k
  row.name = bw.Text(over, lt.font.name, bw.light, "LEFT")
  row.name:SetPoint("LEFT", row, "LEFT", textX * k, 14 * k)
  row.sub = bw.Text(over, lt.font.sub, bw.dim, "LEFT")
  row.sub:SetPoint("LEFT", row, "LEFT", textX * k, -18 * k)

  local take = CreateFrame("Frame", nil, over)
  take:SetWidth(lt.takeWidth * k)
  take:SetHeight(lt.takeHeight * k)
  take:SetPoint("RIGHT", row, "RIGHT", -12 * k, 0)
  take:SetFrameLevel(over:GetFrameLevel() + 1)
  row.take = bw.Slices(take, "BACKGROUND", "Button_Dark", lt.takeHeight)
  row.takeLabel = bw.Text(take, lt.font.take, bw.gold, "CENTER")
  row.takeLabel:SetPoint("CENTER", take, "CENTER", 0, 0)
  bw.FitText(row.takeLabel, M.L("LOOT_TAKE"), (lt.takeWidth - 16) * k)

  -- Taps reach these rows in a test only: the client's button covers a real one.
  row:SetScript("OnMouseDown", function() row.down = true; lt.Press(row, true) end)
  local function Up() row.down = nil; lt.Press(row, false) end
  row:SetScript("OnMouseUp", Up)
  row:SetScript("OnLeave", Up)
  row:SetScript("OnHide", Up)
  row:SetScript("OnClick", function()
    Up()
    if lt.test and row.index then lt.TestTake(row.index) end
  end)
  return row
end

function lt.Press(row, down)
  if row.pressed == down then return end
  row.pressed = down
  bw.SetSlices(row.face, down and "Row_Selected" or "Row_Normal")
  bw.SetSlices(row.take, down and "Button_Gold" or "Button_Dark")
  bw.Color(row.takeLabel, down and mc.dark or bw.gold)
end

function lt.PaintRow(row, entry)
  local key = tostring(entry.texture) .. "|" .. entry.name .. "|" ..
              tostring(entry.count) .. "|" .. tostring(entry.quality)
  if row.key == key then return end
  row.key = key
  row.icon:SetTexture(entry.texture)
  row.count:SetText((entry.count or 0) > 1 and tostring(entry.count) or "")
  local color = bw.light
  local sub = M.L("LOOT_COINS")
  if not entry.coin then
    local quality = entry.quality or 1
    color = lt.QualityColor(quality)
    sub = quality >= 0 and quality <= 6 and M.L("LOOT_Q" .. quality) or ""
  end
  -- The client's coin name is one line per metal.
  bw.FitText(row.name, (string.gsub(entry.name, "\n", ", ")), row.nameRoom)
  bw.Color(row.name, entry.coin and bw.gold or color)
  row.sub:SetText(sub)
  if not entry.coin and (entry.quality or 0) >= 2 then
    row.rim:SetVertexColor(color[1], color[2], color[3])
    row.rim:Show()
  else
    row.rim:Hide()
  end
end

function lt.Refresh()
  if not lt.frame or not lt.frame:IsShown() then return end
  local list, left, previous, nextPage, per
  if lt.test then
    list, left, previous, nextPage, per = lt.ReadTest()
  else
    lt.ConcealFrame()
    list, left, previous, nextPage, per = lt.ReadClient()
  end

  local k = bw.k
  local paged = previous or nextPage
  -- Down to the lowest item; a paged window keeps its page buttons in place.
  local depth = paged and per or 1
  local i
  for i = 1, lt.maxRows do
    if list[i] and i > depth then depth = i end
  end
  local height = lt.listTop + depth * lt.rowPitch +
                 (paged and lt.footer or 0) + lt.bottom
  if lt.height ~= height then
    lt.height = height
    lt.frame:SetHeight(height * k)
  end

  for i = 1, lt.maxRows do
    local item, row = list[i], lt.rows[i]
    if item then
      if not row then
        row = lt.NewRow(lt.frame)
        row:SetPoint("TOPLEFT", lt.frame, "TOPLEFT", bw.side * k, lt.RowY(i) * k)
        lt.rows[i] = row
      end
      row.index = item.slot
      row:EnableMouse(lt.test and true or false)
      lt.PaintRow(row, item.entry)
      row:Show()
      row.native = item.native
      if item.native then lt.Cover(item.native, row) end
      -- Kept for the slide: a cleared slot can no longer be read.
      lt.shown[item.slot] = { row = i, entry = item.entry }
      lt.FadeIn(i, item.slot)
    elseif row then
      row.native = nil
      row:Hide()
    end
  end

  lt.subtitle:SetText(left == 1 and M.L("LOOT_ITEM_ONE")
                      or string.format(M.L("LOOT_ITEMS"), left))
  if previous then lt.previous:Show() else lt.previous:Hide() end
  if nextPage then lt.next:Show() else lt.next:Hide() end

  if lt.test then return end
  lt.Cover(M.G("LootCloseButton"), lt.closeArea)
  if previous then lt.Cover(M.G("LootFrameUpButton"), lt.previous) end
  if nextPage then lt.Cover(M.G("LootFrameDownButton"), lt.next) end
end

-- ---------------------------------------------------------------------------
-- The looted item
-- ---------------------------------------------------------------------------
-- A row's top, below the window's top.
function lt.RowY(index)
  return -(lt.listTop + (index - 1) * lt.rowPitch)
end

function lt.Anim()
  local media = UnrealUI and UnrealUI.media
  if not media or not media.loot or type(UnrealUI.StartEasing) ~= "function" then
    return nil
  end
  return media.loot.anim
end

function lt.SetRowAlpha(row, alpha)
  row:SetAlpha(alpha)
  row.name:SetAlpha(alpha)
  row.sub:SetAlpha(alpha)
  row.count:SetAlpha(alpha)
  row.takeLabel:SetAlpha(alpha)
end

-- A copy of a row on UIParent, so a slide still ends after the window closed.
function lt.NewGhost()
  local i
  for i = 1, table.getn(lt.ghosts) do
    if not lt.ghosts[i].busy then return lt.ghosts[i] end
  end
  if not lt.layer then
    -- Set before the rows are made: their children take the strata from it.
    lt.layer = CreateFrame("Frame", nil, UIParent)
    lt.layer:SetFrameStrata("HIGH")
  end
  local ghost = lt.NewRow(lt.layer, lt.frame:GetFrameLevel() + 30)
  ghost:Hide()
  ghost:EnableMouse(false)
  table.insert(lt.ghosts, ghost)
  return ghost
end

function lt.PlaceGhost(ghost, index, dx)
  local k = bw.k
  ghost:ClearAllPoints()
  ghost:SetPoint("TOPLEFT", UIParent, "CENTER",
                 (lt.x + bw.side - lt.width / 2 + dx) * k, (lt.top + lt.RowY(index)) * k)
end

-- Clears that arrive together (everything looted at once) start apart.
function lt.Launch(slot)
  local info = slot and lt.shown[slot]
  local a = lt.Anim()
  if not info or not a or not lt.frame then return end
  lt.shown[slot] = nil
  lt.fade[info.row] = slot
  local ghost = lt.NewGhost()
  ghost.busy = true
  ghost.key = nil
  lt.PaintRow(ghost, info.entry)
  lt.PlaceGhost(ghost, info.row, 0)
  lt.SetRowAlpha(ghost, 1)
  ghost:Show()

  local now = GetTime()
  local delay = math.max(0, lt.ghostNext - now)
  lt.ghostNext = now + delay + a.ghostStagger
  local total = delay + a.ghost

  lt.ghostSerial = lt.ghostSerial + 1
  UnrealUI.StartEasing("mobileloot.ghost" .. lt.ghostSerial, { from = 0, to = 1,
    duration = total,
    ease = function(progress)
      local part = (progress * total - delay) / a.ghost
      if part <= 0 then return 0 end
      return UnrealUI.EaseOutCubic(part)
    end,
    onUpdate = function(value)
      lt.PlaceGhost(ghost, info.row, a.ghostSlide * value)
      lt.SetRowAlpha(ghost, 1 - value)
    end,
    onComplete = function()
      ghost:Hide()
      ghost.busy = false
    end })
end

-- The row a slide left, once the client gives it another item. Unseen while
-- it still reads the looted one.
function lt.FadeIn(index, slot)
  local cleared = lt.fade[index]
  local a = lt.Anim()
  if not cleared or not a then return end
  local row = lt.rows[index]
  if slot == cleared then
    lt.SetRowAlpha(row, 0)
    return
  end
  lt.fade[index] = nil
  UnrealUI.StartEasing("mobileloot.row" .. index, { from = 0, to = 1,
    duration = a.row, ease = UnrealUI.EaseOutCubic,
    onUpdate = function(value) lt.SetRowAlpha(row, value) end })
end

function lt.ResetAnim()
  lt.shown, lt.fade, lt.ghostNext = {}, {}, 0
  local index, row
  for index, row in pairs(lt.rows) do
    if lt.Anim() then UnrealUI.StopEasing("mobileloot.row" .. index) end
    lt.SetRowAlpha(row, 1)
    row.key = nil
  end
end

-- Every slot as it opens: when all is looted at once the slots clear before
-- the window has drawn them. Pages past the first reuse the row places.
function lt.Snapshot()
  local total, rows = lt.Total(), lt.RowCount()
  local per = lt.PerPage(total, rows)
  if per < 1 then return end
  local slot
  for slot = 1, total do
    local entry = lt.Entry(slot)
    if entry then
      lt.shown[slot] = { row = slot - per * math.floor((slot - 1) / per), entry = entry }
    end
  end
end

-- A test's take: slides out as a real one; an emptied page gives way to the
-- first with items.
function lt.TestTake(index)
  local entry = lt.test[index]
  if not entry or entry.taken then return end
  entry.taken = true
  lt.Launch(index)
  local list, left, _, _, per = lt.ReadTest()
  if left == 0 then
    lt.Close()
    return
  end
  local any, i = false, nil
  for i = 1, per do
    if list[i] then any = true end
  end
  if not any then
    for i = 1, table.getn(lt.test) do
      if not lt.test[i].taken then
        lt.page = math.ceil(i / per)
        break
      end
    end
  end
  lt.Refresh()
end

-- Every frame: the row under a held finger lights up, read off the client's
-- button.
function lt.PaintPressed()
  local i
  for i = 1, lt.maxRows do
    local row = lt.rows[i]
    if row and row.native then
      local ok, state = pcall(row.native.GetButtonState, row.native)
      lt.Press(row, ok and state == "PUSHED" and true or false)
    end
  end
end

function lt.Turn(delta)
  if not lt.test then return end
  lt.page = lt.page + delta
  lt.Refresh()
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------
-- Moves the window `x` off centre.
function lt.Place(x)
  if lt.x == x then return end
  lt.x = x
  if not lt.frame then return end
  lt.frame:ClearAllPoints()
  lt.frame:SetPoint("TOP", UIParent, "CENTER", x * bw.k, lt.top * bw.k)
end
function lt.Build()
  if not bw.built then bw.Build() end
  local k = bw.k
  local frame = CreateFrame("Frame", lt.name, UIParent)
  lt.frame = frame
  frame:Hide()
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(20)
  frame:SetWidth(lt.width * k)
  frame:SetHeight(400 * k)
  frame:SetPoint("TOP", UIParent, "CENTER", lt.x * k, lt.top * k)
  frame:EnableMouse(true)
  bw.Frame(frame, bw.unit)

  local portrait, title, subtitle = mc.Head(frame)
  portrait:SetTexture(lt.headIcon)
  -- This art fills its canvas: smaller than a portrait, to stay in the ring.
  portrait:SetWidth(68 * k)
  portrait:SetHeight(68 * k)
  bw.FitText(title, M.L("LOOT_TITLE"), (lt.width - 180) * k)
  lt.subtitle = subtitle

  bw.CloseButton(frame, 62, function() lt.Close() end, 10)
  lt.closeArea = CreateFrame("Frame", nil, frame)
  lt.closeArea:SetWidth(62 * k)
  lt.closeArea:SetHeight(62 * k)
  lt.closeArea:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14 * k, -10 * k)

  local width = math.floor((lt.width - bw.side * 2 - 14) / 2)
  lt.previous = bw.Button(frame, width, 62, M.L("LOOT_PREVIOUS"), nil,
                          function() lt.Turn(-1) end)
  lt.previous:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", bw.side * k, lt.bottom * k)
  lt.next = bw.Button(frame, width, 62, M.L("LOOT_NEXT"), nil, function() lt.Turn(1) end)
  lt.next:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -bw.side * k, lt.bottom * k)

  local nextTick = 0
  frame:SetScript("OnUpdate", function()
    if not lt.test then lt.PaintPressed() end
    local now = GetTime()
    if now < nextTick then return end
    nextTick = now + 0.05
    if not lt.test then
      if lt.Shown(M.G("LootFrame")) then
        lt.seen = true
      elseif lt.seen or now > lt.openedAt + lt.openGrace then
        frame:Hide()
        return
      end
    end
    lt.Safe(lt.Refresh)
  end)
  lt.built = true
end

-- ---------------------------------------------------------------------------
-- Open / close
-- ---------------------------------------------------------------------------
-- A failure hands the loot back to the client's own window.
function lt.Safe(run)
  local ok, err = pcall(run)
  if ok then return true end
  lt.failed = true
  if lt.frame then pcall(lt.frame.Hide, lt.frame) end
  lt.Restore()
  M.Print("loot: " .. tostring(err))
  return false
end

function lt.Show()
  if not lt.built then lt.Build() end
  lt.seen = nil
  lt.openedAt = GetTime()
  lt.ResetAnim()
  if not lt.test then lt.Snapshot() end
  lt.frame:Show()
  lt.Refresh()
end

function lt.Close()
  if not lt.test then M.CallGlobal("CloseLoot") end
  lt.test = nil
  if lt.frame then lt.frame:Hide() end
end

-- "/uui loot [count]": made-up items; again without a count closes it. A tap
-- takes an item, nothing real is touched.
function lt.Test(count)
  if lt.frame and lt.frame:IsShown() then
    if not lt.test then return end -- a real loot is open
    if not count then
      lt.Close()
      return
    end
  end
  count = math.max(1, math.min(30, math.floor(count or 6)))
  lt.test, lt.page = {}, 1
  local i
  for i = 1, count do
    local sample = lt.samples[math.mod(i - 1, table.getn(lt.samples)) + 1]
    table.insert(lt.test, { texture = "Interface\\Icons\\" .. sample.texture,
                            name = sample.name, count = sample.count or 1,
                            quality = sample.quality, coin = sample.coin })
  end
  local ok, err = pcall(lt.Show)
  if not ok then
    lt.test = nil
    if lt.frame then pcall(lt.frame.Hide, lt.frame) end
    M.Print("loot: " .. tostring(err))
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("LOOT_OPENED")
events:RegisterEvent("LOOT_SLOT_CLEARED")
events:RegisterEvent("LOOT_CLOSED")
events:SetScript("OnEvent", function(_, name, slot)
  name = name or event
  slot = tonumber(slot) or tonumber(arg1)
  if name == "LOOT_CLOSED" then
    if lt.frame and not lt.test then lt.frame:Hide() end
    return
  end
  if lt.failed then return end
  if name == "LOOT_OPENED" then
    lt.test = nil
    lt.Safe(lt.Show)
  elseif lt.frame and not lt.test then
    lt.Safe(function()
      lt.Launch(slot)
      lt.Refresh()
    end)
  end
end)
