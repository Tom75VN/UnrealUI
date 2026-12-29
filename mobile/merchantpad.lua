-- unrealUI :: mobile/merchantpad.lua
--
-- Mobile client: the merchant window (merchant.lua) with a controller (user
-- request 2026-12-06). While the pad bar is bound (gamepadbar.lua) the D-pad
-- moves the pad focus glow (padglow.lua) between the tabs, the filter, the
-- repair button, the item rows and the footer buttons (- / + / Buy / Sell
-- Junk); A presses the glowing one (an A glyph sits on its corner); LB / RB
-- switch to the Merchant / Buyback tab (their glyphs sit on the tabs); B
-- closes the filter list, then the item's panel, then the window. An open item
-- panel takes the focus (Buy / Buy Back, Link, Try on), as the filter list does;
-- so does the 3D preview Try on opens, and B there returns to the panel.
--
-- D-pad Right past the window's last button crosses into the docked Inventory:
-- windowpad.lua then walks it (or its item panel or "..." menu) and A, so an
-- item can be sold. Left past its first column, or B, comes back. In the
-- Inventory LB / RB and their glyphs are its own tabs'.
--
-- gamepadbar.lua hands every press to MP.Handle while the window is open;
-- gamepadbinds.lua unbinds the face buttons, the bumper tap and the layers
-- then (ctx.menu, as with the Quick Menu), so A never jumps and X never
-- interacts.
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
  tabInset = 8, bagInset = 0, margin = 8,
  flashTime = 0.15,
  popups = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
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

-- The client's pad cursor walks this window and the docked Inventory too and
-- presses the button it is on with A (see dialogpad.lua). Our focus leads and
-- the cursor follows it (MP.Sync); its own glow stays off (PG.Claimed).

function MP.Owns(node)
  local mc = MP.mc
  if mc.frame == nil then return false end
  if MP.DP.Under(node, mc.frame) then return true end
  -- A row's item panel is a child of the Inventory (MP.Panel).
  if MP.side or not MP.Active() then return false end
  local detail, preview = MP.Panel(), MP.Preview()
  return (detail and MP.DP.Under(node, detail.panel))
    or (preview and MP.DP.Under(node, preview.panel)) or false
end
table.insert(MP.M.padGlow.claims, MP.Owns)

-- The client lists its cursor's windows as "Name;Name;"
-- (GamepadCursor_GetWindows). The concealed MerchantFrame is left out: the
-- cursor walked it unseen, and Y there raised a client Lua error in
-- ContainerFrame.lua (MuMu 2026-12-12). So is the PetStableFrame (stable.lua).
function MP.StripNative(names, ...)
  if not names then return names, ... end
  local frame, name = MP.M.G("MerchantFrame"), "MerchantFrame"
  if not frame or not frame.uuiScreenGuardOff then
    frame, name = MP.M.G("PetStableFrame"), "PetStableFrame"
  end
  if not frame or not frame.uuiScreenGuardOff then return names, ... end
  if names ~= MP.namesIn or name ~= MP.nameOff then
    local list, found = ";" .. names, 1
    while found > 0 do list, found = string.gsub(list, ";" .. name .. ";", ";") end
    MP.namesIn, MP.nameOff, MP.namesOut = names, name, string.sub(list, 2)
  end
  return MP.namesOut, ...
end

function MP.HookWindows()
  local original = MP.M.G("GamepadCursor_GetWindows")
  if MP.windowsHooked or type(original) ~= "function" then return end
  MP.windowsHooked = true
  UnrealUI.SetG("GamepadCursor_GetWindows", function(...)
    return MP.StripNative(original(...))
  end)
end
MP.HookWindows()

-- Docked Inventory -----------------------------------------------------------

-- A client dialog (selling a favorite item) is up: windowpad.lua's.
function MP.Popup()
  local n
  for n = 1, table.getn(MP.popups) do
    local popup = MP.M.G(MP.popups[n])
    if popup and MP.DP.Truthy(popup:IsVisible()) then return true end
  end
  return false
end

-- The presses are windowpad.lua's for now, although the merchant is open.
function MP.Yield()
  -- The Inventory was closed under the pad: the presses are ours again.
  if MP.side and not MP.DP.Truthy(MP.M.bags.frame:IsShown()) then MP.LeaveBags() end
  return MP.side ~= nil or MP.Popup()
end

-- What windowpad.lua walks while the pad is in the Inventory: the "..." menu,
-- a bag item's panel, else the whole bag window; nil on the merchant's side.
-- The slot focused before a panel opened is focused again when it closes.
function MP.BagRoot()
  if not MP.side or not MP.Active() then return nil end
  local bw, wp = MP.M.bags, MP.M.windowPad
  local detail, menu = bw.detail, bw.menu
  local root = bw.frame
  if menu and menu.open then
    root = menu.open
  elseif detail.panel and detail.entry and not detail.Vendor(detail.entry)
      and MP.DP.Truthy(detail.panel:IsShown()) then
    root = detail.panel
  end
  if root ~= MP.root then
    if MP.root == bw.frame then MP.slot = wp.focus end
    wp.focus, wp.scanned = nil, 0
    if root == bw.frame then wp.focus = MP.slot end
    MP.root = root
  end
  return root
end

-- Right from the merchant: onto the Inventory element on its left edge, level
-- with the focus. A vendor panel over the Inventory is closed first.
function MP.EnterBags()
  local bw, wp = MP.M.bags, MP.M.windowPad
  if not wp or not bw.docked or not MP.DP.Truthy(bw.frame:IsShown()) then return end
  local from = MP.frame and MP.DP.Rect(MP.frame)
  if not from then return end
  bw.detail.CloseVendor()
  MP.side, MP.root, MP.slot = "bags", bw.frame, nil
  -- Already "active": its own first update must not reset the focus set here.
  wp.was, wp.focus, wp.scanned = true, nil, 0
  wp.Windows()
  wp.Scan()
  local best, bestScore
  local n
  for n = 1, table.getn(wp.items) do
    local item = wp.items[n]
    if not wp.IsClose(item.frame) then
      local score = math.abs(item.rect.y - from.y) * 3 + item.rect.x
      if not bestScore or score < bestScore then best, bestScore = item.frame, score end
    end
  end
  wp.focus = best
  local ok, why = pcall(wp.Update)
  if not ok then MP.Debug("merchant pad: " .. tostring(why)) end
end

function MP.LeaveBags()
  local bw, wp = MP.M.bags, MP.M.windowPad
  local detail = bw.detail
  bw.CloseMenu()
  if detail.entry and not detail.Vendor(detail.entry) then detail.Close() end
  MP.side, MP.root, MP.slot, MP.asked = nil, nil, nil, nil
  wp.was, wp.focus = false, nil
  wp.Hide()
end

-- B in the Inventory: the menu or the item's panel closes, else back to the
-- merchant.
function MP.BagBack()
  local bw = MP.M.bags
  local detail = bw.detail
  MP.backAt = GetTime()
  if bw.menu and bw.menu.open then
    bw.CloseMenu()
  elseif detail.entry and not detail.Vendor(detail.entry) then
    detail.Close()
  else
    MP.LeaveBags()
  end
end

-- One B press reaches both the pad handlers and the client's Escape.
function MP.JustBacked()
  return MP.backAt ~= nil and GetTime() - MP.backAt < 2 * MP.period
end

-- The client's Escape (its B on the cursor), asked by WP.InnerClose.
function MP.BagEscape()
  if MP.JustBacked() then return true end
  if not MP.Active() or not MP.CursorOn() then return false end
  if MP.side then
    MP.BagBack()
  elseif MP.Panel() or MP.Preview() then
    MP.Back()
  else
    return false
  end
  return true
end

-- Left of the focus there is nothing level with it: the merchant is next.
function MP.AtLeftEdge()
  local wp = MP.M.windowPad
  local focus = wp.Focus(true)
  local from = wp.IndexOf(focus)
  if not from or wp.Is(focus, "Slider") then return false end
  local to = wp.Next(from, "DL")
  if not to then return true end
  local a, b = wp.items[from].rect, wp.items[to].rect
  if wp.Gap(a.y, a.h, b.y, b.h) == 0 then return false end
  -- A shorter category next door is still in the Inventory.
  local _, _, box, inside = wp.Section(focus)
  return not (inside and wp.Next(from, "DL", nil, box))
end

-- A finger or the pad has the item panel, its 3D preview or the filter list open
-- over the screen.
function MP.Covered()
  local mc = MP.mc
  return (MP.Panel() or MP.Preview() or (mc.filterPanel and MP.DP.Truthy(mc.filterPanel:IsShown()))) and true or false
end

-- LT / RT (windowpad.lua WP.Switch): the merchant, or the docked Inventory.
function MP.Switch(right)
  if not MP.Active() or MP.Popup() then return end
  if right then
    if MP.side or MP.Covered() then return end
    MP.Focus()
    MP.EnterBags()
  elseif MP.side and MP.root == MP.M.bags.frame then
    MP.LeaveBags()
  end
end

-- WP.Handle asks first; true when the press is dealt with here.
function MP.BagHandle(id)
  if not MP.side then return false end
  if id == "B" then
    MP.BagBack()
    return true
  end
  local inner = MP.root ~= MP.M.bags.frame
  if id == "LB" or id == "RB" then
    local bw = MP.M.bags
    if not inner then MP.M.windowPad.TabStep(bw, bw.frame, id == "LB" and -1 or 1) end
    return true
  end
  if id == "DL" and not inner and MP.AtLeftEdge() then
    MP.LeaveBags()
    return true
  end
  return false
end

-- Items --------------------------------------------------------------------

-- The item panel of a merchant row while it is open, else nil. The pad is in it
-- then: Buy / Buy Back there was out of reach (user report 2026-12-13).
function MP.Panel()
  local mc, detail = MP.mc, MP.M.bags.detail
  if not mc.selected or not detail or not detail.panel then return nil end
  if not detail.ShowsVendor(mc.tab, mc.selected) then return nil end
  return MP.DP.Truthy(detail.panel:IsVisible()) and detail or nil
end

-- The 3D preview (dressup.lua) of a merchant row while it is open, else nil. It
-- stands in for the item panel, which is hidden then.
function MP.Preview()
  local mc, detail = MP.mc, MP.M.bags.detail
  if not mc.selected or not detail or not detail.Previewing() then return nil end
  return detail.ShowsVendor(mc.tab, mc.selected) and MP.M.dressUp or nil
end

-- The frames the D-pad can reach, top to bottom, left to right: the filter
-- list, the item panel or its preview's X alone while one is open, else the whole window. Buttons that cannot be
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
  elseif MP.Panel() then
    local detail = MP.Panel()
    Add(detail.buy)
    Add(detail.link)
    Add(detail.tryOn)
  elseif MP.Preview() then
    Add(MP.Preview().closeButton)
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

-- Where the focus starts: the panel's Buy, else the filter in force, else the
-- selected row, else the first row, else the first item.
function MP.Start(items)
  local mc = MP.mc
  local detail = MP.Panel()
  if detail and MP.DP.IndexOf(items, detail.buy) then return detail.buy end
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
  return MP.frame
end

-- The client's pad cursor is up (it presses its own button with A).
function MP.CursorOn()
  local fn = MP.M.G("IsGamepadCursorActive")
  if type(fn) ~= "function" then return false end
  local ok, on = pcall(fn)
  return ok and MP.DP.Truthy(on)
end

-- The client's cursor onto `frame`, so its A presses what the glow shows and
-- never a bag slot beside it. Unnamed frames go by the client's generated name.
function MP.Sync(frame)
  if MP.M.padGlow.node == frame or not MP.CursorOn() then return end
  local set = MP.M.G("SetGamepadCursorFrame")
  local ok, name = pcall(frame.GetName, frame)
  if type(set) ~= "function" or not ok or type(name) ~= "string" then return end
  if MP.asked ~= frame then MP.asked, MP.askedAt = frame, GetTime() end
  pcall(set, name)
end

-- The cursor is on the focus, or on its way there.
function MP.Following()
  if not MP.frame or not MP.CursorOn() then return false end
  if MP.M.padGlow.node == MP.frame then return true end
  return MP.asked == MP.frame and GetTime() - MP.askedAt < 2 * MP.period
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
    pad.glyph:SetWidth(bar.GlyphSide())
    pad.glyph:SetHeight(bar.GlyphSide())
    pad.glyph:ClearAllPoints()
    pad.glyph:SetPoint("CENTER", pad.focus, "TOPRIGHT", -2 * k, 0)
    pad.lb:SetWidth(bar.GlyphSide())
    pad.lb:SetHeight(bar.GlyphSide())
    pad.rb:SetWidth(bar.GlyphSide())
    pad.rb:SetHeight(bar.GlyphSide())
    pad.left, pad.right = nil, nil
    pad.frame = nil
  end
  if pad.family ~= bar.family then
    pad.family = bar.family
    bar.Glyph(pad.glyph, "A")
    bar.Glyph(pad.lb, "LB")
    bar.Glyph(pad.rb, "RB")
  end
end

-- LB / RB on the end tabs of the panel the pad is in: the merchant's, else the
-- Inventory's; none while its item panel or menu takes the presses.
function MP.TabGlyphs(pad)
  local mc, bw = MP.mc, MP.M.bags
  local left, right = mc.merchantTab, mc.buybackTab
  if MP.side then
    left, right = nil, nil
    if MP.root == bw.frame then
      local n
      for n = 1, table.getn(bw.tabs) do
        if MP.DP.Truthy(bw.tabs[n]:IsShown()) then
          left, right = left or bw.tabs[n], bw.tabs[n]
        end
      end
    end
  end
  if not left then
    pad.tabs:Hide()
    return
  end
  if pad.left ~= left or pad.right ~= right then
    pad.left, pad.right = left, right
    local k = bw.k
    local inset = MP.side and MP.bagInset or MP.tabInset
    pad.lb:ClearAllPoints()
    pad.lb:SetPoint("CENTER", left, "LEFT", inset * k, 0)
    pad.rb:ClearAllPoints()
    pad.rb:SetPoint("CENTER", right, "RIGHT", -inset * k, 0)
  end
  -- Over the tab itself, read each time: the docked Inventory's layers rise at
  -- every reopen (tab 40, then 78, MuMu 2026-12-13) and covered the glyphs.
  local level = left:GetFrameLevel() + 5
  if pad.tabs:GetFrameLevel() ~= level then pad.tabs:SetFrameLevel(level) end
  pad.tabs:Show()
end

-- The glow and the glyph over `frame`.
function MP.Show(pad, frame)
  if pad.frame ~= frame then
    pad.frame = frame
    -- The item panel and its preview are a strata above the window the glow
    -- belongs to.
    local detail = MP.M.bags.detail
    local strata = (MP.Panel() or MP.Preview()) and detail.strata or MP.mc.frame:GetFrameStrata()
    pad.glow.holder:SetFrameStrata(strata)
    pad.focus:SetFrameStrata(strata)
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
    MP.asked = nil
    MP.side, MP.root, MP.slot = nil, nil, nil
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
  MP.TabGlyphs(pad)
  -- In the Inventory or a dialog the glow is windowpad.lua's.
  if MP.Yield() then
    pad.focus:Hide()
    pad.glow:Hide()
    pad.frame = nil
    return
  end
  local frame = MP.Focus()
  if not frame then
    MP.Hide()
    return
  end
  -- A push of the right stick scrolls freely; the focus stays in view.
  local wp = MP.M.windowPad
  if wp and wp.hold then
    frame = wp.Settle(MP.Items(), frame)
    MP.frame = frame
  else
    MP.Reveal(frame)
  end
  MP.Show(pad, frame)
  MP.Sync(frame)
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
  if to then
    MP.frame = items[to].frame
  elseif id == "DR" and not MP.Covered() then
    MP.EnterBags()
  end
end

-- B: the filter list first, then the 3D preview, the item's panel, the window.
function MP.Back()
  local mc = MP.mc
  if mc.filterPanel and MP.DP.Truthy(mc.filterPanel:IsShown()) then
    mc.CloseFilter()
    MP.frame = nil
  elseif MP.Preview() then
    -- Back to the item's panel, on its Try on.
    MP.backAt = GetTime()
    MP.Preview().Hide()
    MP.frame = MP.M.bags.detail.tryOn
  elseif mc.selected and MP.M.bags.detail.ShowsVendor(mc.tab, mc.selected) then
    -- The same B reaches the client's Escape, which would close the window too.
    MP.backAt = GetTime()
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
  if id == "START" or not MP.Active() or MP.Yield() then return false end
  if not down then return true end
  if id == "B" and MP.JustBacked() then return true end
  -- The client's cursor is on the focus: its A presses it.
  if id == "A" and MP.Following() then return false end
  if id == "B" then
    MP.Back()
  elseif id == "A" then
    MP.Press(MP.Focus())
  elseif id == "LB" then
    MP.Tab("merchant")
  elseif id == "RB" then
    MP.Tab("buyback")
  elseif id == "LT" or id == "RT" then
    MP.Switch(id == "RT")
  elseif id == "DU" or id == "DD" or id == "DL" or id == "DR" then
    MP.Move(id)
  end
  -- An A that opened a panel or the preview leaves the client's cursor where it
  -- is until the next tick, so the same press cannot reach Buy or the X.
  if id == "A" and (MP.Panel() or MP.Preview()) then return true end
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
