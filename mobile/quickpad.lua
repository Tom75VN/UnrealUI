-- unrealUI :: mobile/quickpad.lua
--
-- Mobile client: the Quick Menu (quickactions.lua) with a controller (user
-- request 2026-12-06). While the pad bar is bound (gamepadbar.lua) the D-pad
-- moves the pad focus glow (padglow.lua) between the open tab's buttons, A
-- presses the glowing one (an A glyph sits on its corner), B closes the
-- drawer and LB / RB change tab (their glyphs flank the tab bar). gamepadbar.lua hands every press to
-- qp.Press while the drawer is open; gamepadbinds.lua unbinds the face
-- buttons, the bumper tap and the layers then (ctx.menu), so A never jumps.
--
-- The left stick is not read: the client gives addons no stick input (no
-- stick directions in GetGamepadButtons), and it still moves the character.
-- The client's own pad cursor on the drawer (SetGamepadCursorFrame, emulator
-- 2026-12-06) closed it on the first D-pad press: not used.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local qp = {
  M = UnrealUIMobile,
  qa = UnrealUIMobile.quickActions,
  index = {},          -- focused item per page
  tabs = { "game", "actions", "minimap" },
  -- Reference pixels of the drawer (qa.k).
  glyph = 72, tabGlyph = 80,
  tabY = 155,          -- the tab bar's centre
  tabEdge = { 36, 551 }, -- glyph centres, on the bar's two ends
  period = 0.1, last = 0,
}
if not qp.qa then return end
qp.M.quickPad = qp

-- The pad bar while it is bound (the pad is the input in use), else nil.
function qp.Bar()
  local bar = qp.M.gamepadBar
  if bar and bar.bound then return bar end
  return nil
end

-- Input: the drawer is open and the pad is bound (its first press counts).
function qp.Active()
  return qp.qa.IsOpen() and qp.Bar() ~= nil
end

-- Drawing: only while the last input was the pad (bar.active); a touch
-- hides the glow and the glyphs (user 2026-12-06).
function qp.Shown()
  local bar = qp.Bar()
  return qp.qa.IsOpen() and bar ~= nil and bar.active and true or false
end

-- The open tab's buttons, top to bottom, left to right. Game rows scrolled
-- out of view are hidden but still listed: focusing one scrolls to it.
function qp.Items()
  local qa = qp.qa
  local items = {}
  local n
  if qa.page == "actions" then
    for n = 1, table.getn(qa.slots or {}) do
      table.insert(items, qa.slots[n])
    end
    local extra = qa.extra and qa.extra.slots or {}
    for n = 1, table.getn(extra) do
      table.insert(items, extra[n])
    end
  elseif qa.page == "game" and qa.micro then
    local list = qa.micro.list or {}
    for n = 1, table.getn(list) do
      if list[n].slot then table.insert(items, list[n].slot) end
    end
  elseif qa.page == "minimap" and qa.mapIcons then
    local slots = qa.mapIcons.slots or {}
    for n = 1, table.getn(slots) do
      if slots[n].entry then table.insert(items, slots[n]) end
    end
  end
  table.sort(items, function(a, b)
    if math.abs(a.rect.y - b.rect.y) > 1 then return a.rect.y < b.rect.y end
    return a.rect.x < b.rect.x
  end)
  return items
end

-- Index of the nearest item in direction `dir` from items[from], or nil.
-- Up / down keep the column when they can; left / right stay on the row.
function qp.Next(items, from, dir)
  local c = items[from].rect
  local best, bestScore
  local n
  for n = 1, table.getn(items) do
    local r = items[n].rect
    local dx, dy = r.x - c.x, r.y - c.y
    local score
    if dir == "DU" and dy < -1 then
      score = -dy + math.abs(dx) * 3
    elseif dir == "DD" and dy > 1 then
      score = dy + math.abs(dx) * 3
    elseif dir == "DL" and dx < -1 and math.abs(dy) < 40 then
      score = -dx
    elseif dir == "DR" and dx > 1 and math.abs(dy) < 40 then
      score = dx
    end
    if score and (not bestScore or score < bestScore) then
      best, bestScore = n, score
    end
  end
  return best
end

-- Past an edge the focus loops: the far end of the same column (up / down) or
-- row (left / right), reached by walking the other way. nil when alone there.
qp.opposite = { DU = "DD", DD = "DU", DL = "DR", DR = "DL" }

function qp.Wrap(items, from, dir)
  local back = qp.opposite[dir]
  local to
  local step = qp.Next(items, from, back)
  while step do
    to = step
    step = qp.Next(items, to, back)
  end
  return to
end

-- The Game tab scrolls so the focused row is whole in its view.
function qp.Reveal(slot)
  local qa = qp.qa
  local micro = qa.micro
  if qa.page ~= "game" or not micro or not micro.ScrollTo then return end
  local top = slot.rect.y - micro.offset
  local margin = 12
  if top < margin then
    micro.ScrollTo(slot.rect.y - margin)
  elseif top + slot.rect.h > micro.viewHeight - margin then
    micro.ScrollTo(slot.rect.y + slot.rect.h - micro.viewHeight + margin)
  end
end

-- Drawing ----------------------------------------------------------------

function qp.Build()
  if qp.focus then return true end
  local qa = qp.qa
  if not qa.drawer or not qa.k then return false end
  local bar = qp.M.gamepadBar
  local pg = qp.M.padGlow
  if not bar or not bar.Glyph or not pg then return false end

  -- The shared pad focus glow, and the A glyph over it.
  qp.glow = pg.New(qa.drawer)
  -- The glyph rides on the glow's own frame, so it is always drawn over it.
  local focus = CreateFrame("Frame", nil, qp.glow.holder)
  qp.focus = focus
  focus:Hide()
  qp.select = focus:CreateTexture(nil, "OVERLAY")

  -- LB / RB on the tab bar's two ends, over the tab buttons.
  local tabs = CreateFrame("Frame", nil, qa.drawer)
  qp.tabFrame = tabs
  tabs:SetFrameLevel(qa.drawer:GetFrameLevel() + 30)
  tabs:SetAllPoints(qa.drawer)
  tabs:Hide()
  qp.lb = tabs:CreateTexture(nil, "OVERLAY")
  qp.rb = tabs:CreateTexture(nil, "OVERLAY")
  return true
end

-- Sizes follow qa.k, which changes with the screen height.
function qp.Layout()
  local qa = qp.qa
  local k = qa.k
  if qp.laidOut == k then return end
  qp.laidOut = k
  local bar = qp.M.gamepadBar
  local side = math.max(qp.glyph * k, bar.GlyphSide())
  qp.select:SetWidth(side)
  qp.select:SetHeight(side)
  qp.select:ClearAllPoints()
  qp.select:SetPoint("CENTER", qp.focus, "TOPRIGHT", -10 * k, -10 * k)
  local n
  local glyphs = { qp.lb, qp.rb }
  for n = 1, 2 do
    glyphs[n]:SetWidth(qp.tabGlyph * k)
    glyphs[n]:SetHeight(qp.tabGlyph * k)
    glyphs[n]:ClearAllPoints()
    glyphs[n]:SetPoint("CENTER", qp.tabFrame, "TOPLEFT",
      qp.tabEdge[n] * k, -qp.tabY * k)
  end
end

-- Glyph art follows the controller family (gamepadbar.lua bar.family).
function qp.Paint()
  local bar = qp.M.gamepadBar
  local family = bar.family or "xbox"
  if qp.family == family then return end
  qp.family = family
  bar.Glyph(qp.select, "A")
  bar.Glyph(qp.lb, "LB")
  bar.Glyph(qp.rb, "RB")
end

-- The frame over items[index], or nothing.
function qp.Show(items, index)
  local slot = items and index and items[index]
  if not slot then
    qp.focus:Hide()
    qp.glow:Hide()
    qp.slot = nil
    return
  end
  qp.Reveal(slot)
  if qp.slot ~= slot then
    qp.slot = slot
    qp.focus:ClearAllPoints()
    qp.focus:SetAllPoints(slot.button)
  end
  qp.glow:Attach(slot.button, 0)
  qp.focus:SetFrameLevel(qp.glow.holder:GetFrameLevel() + 2)
  qp.focus:Show()
end

-- Every 0.1 s while the drawer is drawn: glyphs only while the pad is used.
function qp.Update()
  local qa = qp.qa
  if not qa.drawer or not qa.drawer:IsShown() then return end
  if not qp.Build() then return end
  if not qp.Shown() then
    qp.focus:Hide()
    qp.glow:Hide()
    qp.tabFrame:Hide()
    qp.slot = nil
    return
  end
  qp.Layout()
  qp.Paint()
  qp.tabFrame:Show()
  local items = qp.Items()
  local count = table.getn(items)
  local index = qp.index[qa.page] or 1
  if index > count then index = count end
  if index < 1 then index = count > 0 and 1 or nil end
  qp.index[qa.page] = index
  qp.Show(items, index)
end

-- Input ------------------------------------------------------------------

-- LB / RB: the tab to the left / right, wrapping round.
function qp.Turn(step)
  local qa = qp.qa
  local n, at
  for n = 1, table.getn(qp.tabs) do
    if qp.tabs[n] == qa.page then at = n end
  end
  at = (at or 1) + step
  local count = table.getn(qp.tabs)
  if at < 1 then at = count elseif at > count then at = 1 end
  qa.SetPage(qp.tabs[at])
end

-- A: what a tap on the framed button does. The Game tab's own checks read
-- the finger's place (qa.padTap skips them).
function qp.Press(slot)
  if not slot or not slot.click then return end
  local qa = qp.qa
  slot.flashUntil = GetTime() + qa.flashTime
  qa.padTap = true
  pcall(slot.click)
  qa.padTap = nil
  qa.Refresh()
end

-- Called by gamepadbar.lua for each button while the drawer is open; true
-- when the press is the drawer's (all but Start, which toggles it).
function qp.Handle(id, down)
  if id == "START" or not qp.Active() then return false end
  if not down then return true end
  local qa = qp.qa
  if id == "B" then
    qa.Close()
  elseif id == "LB" then
    qp.Turn(-1)
  elseif id == "RB" then
    qp.Turn(1)
  elseif id == "A" then
    qp.Update()
    qp.Press(qp.slot)
  elseif id == "DU" or id == "DD" or id == "DL" or id == "DR" then
    local items = qp.Items()
    local from = qp.index[qa.page]
    if from and items[from] then
      local to = qp.Next(items, from, id) or qp.Wrap(items, from, id)
      if to then qp.index[qa.page] = to end
    end
    qp.Update()
  end
  return true
end

-- A new page opens on its first button.
qp.SetPage = qp.qa.SetPage
qp.qa.SetPage = function(page)
  qp.SetPage(page)
  qp.index[qp.qa.page] = 1
  if qp.focus then qp.Update() end
end

qp.driver = CreateFrame("Frame", nil, UIParent)
qp.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - qp.last < qp.period then return end
  qp.last = now
  qp.Update()
end)
