-- unrealUI :: mobile/merchantpad.lua
--
-- Mobile client: the merchant window (merchant.lua) with a controller (user
-- request 2026-12-06). While the pad bar is bound (gamepadbar.lua) the D-pad
-- moves the pad focus glow (padglow.lua) between the tabs, the filter, the
-- repair button, the item rows and the footer buttons (- / + / Buy / Sell
-- Junk); A presses the glowing one (an A glyph sits on its corner); LB / RB
-- switch to the Merchant / Buyback tab (their glyphs sit on the tabs); B
-- closes the filter list, then the item's panel, then the window.
--
-- gamepadbar.lua hands every press to MP.Handle while the window is open;
-- gamepadbinds.lua unbinds the face buttons, the bumper tap and the layers
-- then (ctx.menu, as with the Quick Menu), so A never jumps and X never
-- interacts. The client's own pad cursor is not used: it would walk the
-- client's MerchantFrame, which is parked off screen. The docked Inventory
-- (its grid, sort, the item panel's buttons) is not reached by the pad; Sell
-- Junk is. Not seen in game yet.
--
-- Reuses the geometry helpers of dialogpad.lua (loaded before this file).
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local MP = {
  M = UnrealUIMobile,
  mc = UnrealUIMobile.merchant,
  DP = UnrealUIMobile.dialogPad,
  period = 0.1, last = 0,
  -- Reference pixels (bw.k).
  glyph = 40, tabGlyph = 36, tabInset = 24, margin = 8,
  flashTime = 0.15,
}
if not MP.mc or not MP.DP or not MP.M.bags or not MP.M.padGlow then return end
MP.M.merchantPad = MP

function MP.Debug(text)
  MP.DP.Debug(text)
end

-- The pad bar while it is bound (the pad is the input in use), else nil.
function MP.Bar()
  return MP.DP.Bar()
end

-- The merchant window is open and the pad is bound (its first press counts).
function MP.Active()
  local mc = MP.mc
  if not MP.Bar() or not mc.built or not mc.frame then return false end
  return MP.DP.Truthy(mc.frame:IsShown())
end

-- Drawing: only while the last input was the pad (bar.active); a touch hides
-- the glow and the glyphs.
function MP.Shown()
  local bar = MP.Bar()
  return bar ~= nil and bar.active and true or false
end

-- The client's pad cursor walks this window's buttons too and presses the one
-- it is on with A (see dialogpad.lua): while it sits on one of our items that
-- item is the focus, its own glow stays off (PG.Claimed), D-pad and A are its.

function MP.Owns(node)
  local mc = MP.mc
  return mc.frame ~= nil and MP.DP.Under(node, mc.frame)
end
table.insert(MP.M.padGlow.claims, MP.Owns)

-- Items --------------------------------------------------------------------

-- The frames the D-pad can reach, top to bottom, left to right: the filter
-- list alone while it is open, else the whole window. Buttons that cannot be
-- pressed now (a dimmed Buy) stay in the list so the focus does not jump.
function MP.Items()
  local mc, DP = MP.mc, MP.DP
  local list = {}
  local n
  local function Add(frame)
    if frame and DP.Truthy(frame:IsShown()) then
      local rect = DP.Rect(frame)
      if rect then table.insert(list, { frame = frame, rect = rect }) end
    end
  end
  if mc.filterPanel and DP.Truthy(mc.filterPanel:IsShown()) then
    for n = 1, table.getn(mc.filterRows or {}) do Add(mc.filterRows[n]) end
  else
    Add(mc.merchantTab)
    Add(mc.buybackTab)
    Add(mc.dropdown)
    Add(mc.repair)
    for n = 1, table.getn(mc.rows) do
      if mc.rows[n].entry then Add(mc.rows[n]) end
    end
    Add(mc.minus)
    Add(mc.plus)
    Add(mc.buy)
    Add(mc.junk)
  end
  table.sort(list, function(a, b)
    if math.abs(a.rect.y - b.rect.y) > 1 then return a.rect.y > b.rect.y end
    return a.rect.x < b.rect.x
  end)
  return list
end

-- Where the focus starts: the filter in force, else the selected row, else the
-- first row, else the first item.
function MP.Start(items)
  local mc = MP.mc
  local n
  for n = 1, table.getn(items) do
    if items[n].frame.filter == mc.filter then return items[n].frame end
  end
  for n = 1, table.getn(items) do
    local frame = items[n].frame
    if frame.entry and mc.selected == frame.entry.index then return frame end
  end
  for n = 1, table.getn(items) do
    if items[n].frame.entry then return items[n].frame end
  end
  -- No rows (an empty Buyback): the tab in force.
  local tab = mc.tab == "buyback" and mc.buybackTab or mc.merchantTab
  for n = 1, table.getn(items) do
    if items[n].frame == tab then return tab end
  end
  return items[1].frame
end

-- The focused frame: kept while it is still reachable, else a start.
function MP.Focus()
  local items = MP.Items()
  if table.getn(items) == 0 then
    MP.frame = nil
    return nil
  end
  if not MP.frame or not MP.DP.IndexOf(items, MP.frame) then
    MP.frame = MP.Start(items)
  end
  -- The client's cursor leads while it is on one of the items.
  local node = MP.DP.Node(items)
  if node then
    MP.frame = node
    -- Kept until the window closes (see dialogpad.lua): the client's A may
    -- change the page before our press event arrives.
    MP.led = true
  end
  return MP.frame
end

-- The list scrolls so the focused row is whole in its view.
function MP.Reveal(frame)
  local mc = MP.mc
  if not frame.entry then return end
  local n, at
  for n = 1, table.getn(mc.rows) do
    if mc.rows[n] == frame then at = n end
  end
  if not at then return end
  local y = math.floor((at - 1) / 2) * mc.rowPitch
  local top = y - mc.offset
  if top < MP.margin then
    mc.ScrollTo(y - MP.margin)
  elseif top + mc.rowHeight > mc.viewHeight - MP.margin then
    mc.ScrollTo(y + mc.rowHeight - mc.viewHeight + MP.margin)
  end
end

-- Drawing ------------------------------------------------------------------

-- The glow, the A glyph and the tab glyphs, made on first use.
function MP.Build()
  if MP.pad then return MP.pad end
  local mc = MP.mc
  local bar, pg = MP.M.gamepadBar, MP.M.padGlow
  if not bar or not bar.Glyph or not mc.frame then return nil end
  local pad = { glow = pg.New(mc.frame) }
  -- The glyph rides on the glow's own frame, so it is always drawn over it.
  pad.focus = CreateFrame("Frame", nil, pad.glow.holder)
  pad.focus:Hide()
  pad.glyph = pad.focus:CreateTexture(nil, "OVERLAY")
  -- LB / RB on the two tabs.
  pad.tabs = CreateFrame("Frame", nil, mc.frame)
  pad.tabs:SetFrameLevel(mc.frame:GetFrameLevel() + 25)
  pad.tabs:SetAllPoints(mc.frame)
  pad.tabs:Hide()
  pad.lb = pad.tabs:CreateTexture(nil, "OVERLAY")
  pad.rb = pad.tabs:CreateTexture(nil, "OVERLAY")
  MP.pad = pad
  return pad
end

function MP.Hide()
  local pad = MP.pad
  if not pad then return end
  pad.focus:Hide()
  pad.glow:Hide()
  pad.tabs:Hide()
  pad.frame = nil
end

-- Sizes follow bw.k; glyph art follows the controller family.
function MP.Layout(pad)
  local mc, bar, k = MP.mc, MP.M.gamepadBar, MP.M.bags.k
  if pad.laidOut ~= k then
    pad.laidOut = k
    pad.glyph:SetWidth(MP.glyph * k)
    pad.glyph:SetHeight(MP.glyph * k)
    pad.glyph:ClearAllPoints()
    pad.glyph:SetPoint("CENTER", pad.focus, "TOPRIGHT", -2 * k, 0)
    pad.lb:SetWidth(MP.tabGlyph * k)
    pad.lb:SetHeight(MP.tabGlyph * k)
    pad.lb:ClearAllPoints()
    pad.lb:SetPoint("CENTER", mc.merchantTab, "LEFT", MP.tabInset * k, 0)
    pad.rb:SetWidth(MP.tabGlyph * k)
    pad.rb:SetHeight(MP.tabGlyph * k)
    pad.rb:ClearAllPoints()
    pad.rb:SetPoint("CENTER", mc.buybackTab, "RIGHT", -MP.tabInset * k, 0)
    pad.frame = nil
  end
  if pad.family ~= bar.family then
    pad.family = bar.family
    bar.Glyph(pad.glyph, "A")
    bar.Glyph(pad.lb, "LB")
    bar.Glyph(pad.rb, "RB")
  end
end

-- The glow and the glyph over `frame`.
function MP.Show(pad, frame)
  if pad.frame ~= frame then
    pad.frame = frame
    pad.focus:ClearAllPoints()
    pad.focus:SetAllPoints(frame)
  end
  pad.glow:Attach(frame, 0)
  pad.focus:SetFrameLevel(pad.glow.holder:GetFrameLevel() + 2)
  pad.focus:Show()
end

-- Every 0.1 s: the glow follows the focus while the pad is used.
function MP.Update()
  local active = MP.Active()
  -- Bindings follow the window at once, not at the next refresh (ctx.menu).
  if active ~= (MP.was or false) then
    MP.was = active
    MP.frame = nil
    MP.led = nil
    MP.Unflash(true)
    local bar = MP.Bar()
    if bar then bar.Turn(true) end
  end
  MP.Unflash()
  if not active or not MP.Shown() then
    MP.Hide()
    return
  end
  local pad = MP.Build()
  if not pad then return end
  MP.Layout(pad)
  local frame = MP.Focus()
  if not frame then
    MP.Hide()
    return
  end
  pad.tabs:Show()
  MP.Reveal(frame)
  MP.Show(pad, frame)
end

-- Input --------------------------------------------------------------------

-- A pressed: the frame lights for a moment, then does what a tap does.
function MP.Press(frame)
  if not frame then return end
  local bw = MP.M.bags
  local ok, script = pcall(frame.GetScript, frame, "OnClick")
  if not ok or type(script) ~= "function" then return end
  if frame.Paint and frame.on ~= false then
    frame.down = true
    frame.Paint()
    MP.flashed, MP.flashUntil = frame, GetTime() + MP.flashTime
  elseif frame.face and frame.entry and bw.SetSlices then
    bw.SetSlices(frame.face, "Row_Selected")
    MP.flashed, MP.flashUntil = frame, GetTime() + MP.flashTime
  end
  local done, why = pcall(script, frame)
  if not done then MP.Debug("merchant pad: " .. tostring(why)) end
end

-- Puts a lit frame back (the row repaints from the window's state).
function MP.Unflash(force)
  local frame = MP.flashed
  if not frame or (not force and GetTime() < MP.flashUntil) then return end
  MP.flashed = nil
  if frame.Paint then
    frame.down = false
    frame.Paint()
  elseif frame.entry and MP.mc.selected ~= frame.entry.index then
    MP.M.bags.SetSlices(frame.face, "Row_Normal")
  end
end

function MP.Move(id)
  MP.Focus()
  local items = MP.Items()
  local count = table.getn(items)
  if count == 0 then return end
  local from = MP.DP.IndexOf(items, MP.frame) or 1
  local to = MP.DP.Next(items, from, id)
  -- Past the last item the focus goes round.
  if not to and id == "DU" then
    to = count
  elseif not to and id == "DD" then
    to = 1
  end
  if to then MP.frame = items[to].frame end
end

-- B: the filter list first, then the item's panel, then the window.
function MP.Back()
  local mc = MP.mc
  if mc.filterPanel and MP.DP.Truthy(mc.filterPanel:IsShown()) then
    mc.CloseFilter()
    MP.frame = nil
  elseif mc.selected and MP.M.bags.detail.ShowsVendor(mc.tab, mc.selected) then
    MP.M.bags.detail.CloseVendor()
  else
    mc.Close()
  end
end

function MP.Tab(tab)
  local mc = MP.mc
  if mc.tab == tab then return end
  mc.SetTab(tab)
  MP.frame = nil
end

-- Called by gamepadbar.lua for each button while the window is open; true when
-- the press is the window's (all but Start, which toggles the Quick Menu).
function MP.Handle(id, down)
  if id == "START" or not MP.Active() then return false end
  if not down then return true end
  if (id == "A" or id == "DU" or id == "DD" or id == "DL" or id == "DR")
      and (MP.led or MP.DP.Node(MP.Items())) then
    -- The client's cursor is on one of our items: it moves and presses.
    return false
  end
  if id == "B" then
    MP.Back()
  elseif id == "A" then
    MP.Press(MP.Focus())
  elseif id == "LB" then
    MP.Tab("merchant")
  elseif id == "RB" then
    MP.Tab("buyback")
  elseif id == "DU" or id == "DD" or id == "DL" or id == "DR" then
    MP.Move(id)
  end
  local ok, why = pcall(MP.Update)
  if not ok then MP.Debug("merchant pad: " .. tostring(why)) end
  return true
end

MP.driver = CreateFrame("Frame", nil, UIParent)
MP.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - MP.last < MP.period then return end
  MP.last = now
  local ok, why = pcall(MP.Update)
  if not ok then MP.Debug("merchant pad: " .. tostring(why)) end
end)
