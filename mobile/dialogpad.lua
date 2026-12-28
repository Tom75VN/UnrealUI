-- unrealUI :: mobile/dialogpad.lua
--
-- Mobile client: the NPC dialogue windows (dialog.lua: gossip and quest) with a
-- controller (user request 2026-12-06). While the pad bar is bound
-- (gamepadbar.lua) the D-pad moves the pad focus glow (padglow.lua) between
-- the page's rows, reward tiles and footer buttons, A presses the glowing one
-- (an A glyph sits on it), B closes the window (as Goodbye / the X; a B glyph
-- sits on Goodbye). The page scrolls to keep the focused row whole. A page
-- holding only its two footer buttons has no glow (user request 2026-12-14):
-- A presses the first, B the second, each with its glyph.
--
-- gamepadbar.lua hands every press to DP.Handle while a dialogue is open;
-- gamepadbinds.lua unbinds the face buttons, the bumper tap and the layers
-- then (ctx.menu, as with the Quick Menu), so A never jumps and X never
-- interacts again. The client's own pad cursor is not used: it walks the
-- client's parked window, not these rows. Not seen in game yet.
--
-- Desktop (modules/gamepadhost.lua) has no such window: only the helpers
-- windowpad.lua takes from here run there.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile and not (UnrealUI and UnrealUI.padHost) then return end

local DP = {
  M = UnrealUIMobile or UnrealUI.padHost,
  period = 0.1, last = 0,
  -- Reference pixels (bw.k).
  rowInset = 32, margin = 8,
  backInset = 28,
  flashTime = 0.15,
}
DP.D = DP.M.dialog
if not DP.D or not (DP.M.bags or DP.M.desktop) or not DP.M.padGlow then return end
DP.M.dialogPad = DP

function DP.Truthy(value)
  return value and value ~= 0 and true or false
end

function DP.Debug(text)
  if UnrealUI and type(UnrealUI.Debug) == "function" then UnrealUI.Debug(text) end
end

-- The pad bar while it is bound (the pad is the input in use), else nil.
function DP.Bar()
  local bar = DP.M.gamepadBar
  if bar and bar.bound then return bar end
  return nil
end

-- The open dialogue, or nil; one at a time (the client opens one window).
function DP.Active()
  if not DP.Bar() then return nil end
  local n
  for n = 1, table.getn(DP.D.all) do
    local dialog = DP.D.all[n]
    if dialog.built and dialog.frame and dialog:Shown() and not dialog:Replaced() then
      return dialog
    end
  end
  return nil
end

-- Drawing: only while the last input was the pad (bar.active); a touch hides
-- the glow and the glyph.
function DP.Shown()
  local bar = DP.Bar()
  return bar ~= nil and bar.active and true or false
end

-- The client's pad cursor ---------------------------------------------------
-- It walks this window's buttons too, and its A presses the one it is on. So
-- while it sits on one of our items (padglow.lua PG.node) that item is the
-- focus, its own glow stays off (PG.Claimed), and D-pad and A are left to it:
-- a second focus of ours beside it showed a second glow on another row
-- (user screenshot 2026-12-06) and would press twice.

-- `node` is `frame` or lies inside it.
function DP.Under(node, frame)
  local n
  for n = 1, 12 do
    if not node or not frame then return false end
    if node == frame then return true end
    local ok, parent = pcall(node.GetParent, node)
    node = ok and parent or nil
  end
  return false
end

-- The one of `items` (a list of { frame = ... }) the client's cursor is on.
function DP.Node(items)
  local pg = DP.M.padGlow
  local node = pg and pg.node
  if not node or not DP.Truthy(pg.Get(node, "IsVisible")) then return nil end
  local n
  for n = 1, table.getn(items) do
    if DP.Under(node, items[n].frame) then return items[n].frame end
  end
  return nil
end

-- The cursor's node is in one of the dialogues.
function DP.Owns(node)
  local n
  for n = 1, table.getn(DP.D.all) do
    local dialog = DP.D.all[n]
    if dialog.built and dialog.frame and DP.Under(node, dialog.frame) then return true end
  end
  return false
end
table.insert(DP.M.padGlow.claims, DP.Owns)

-- The client's own window ----------------------------------------------------
-- The client's dialogue window stays shown (parked, invisible) and the client's
-- pad cursor still presses its buttons: A also fired the client's own gossip
-- button for the option the cursor sat on (emulator 2026-12-07: our A chose
-- "browse goods", then GossipTitleButton_OnClick chose "dungeons"). While a
-- dialogue is up with the pad, the client window's shown buttons are hidden
-- (every 0.1 s: the client shows them again on each event) and shown again
-- when the dialogue ends. Our own data comes from the API, not from them.

function DP.Quiet(dialog)
  local root = DP.M.G(dialog.spec.root)
  if not root then return end
  dialog.padHidden = dialog.padHidden or {}
  local function Walk(frame, depth)
    local ok, kids = pcall(function() return { frame:GetChildren() } end)
    if not ok then return end
    local n
    for n = 1, table.getn(kids) do
      local kid = kids[n]
      local shown = DP.Truthy(DP.Pcall(kid, "IsShown"))
      if shown then
        if DP.Truthy(DP.Pcall(kid, "IsObjectType", "Button")) then
          pcall(kid.Hide, kid)
          table.insert(dialog.padHidden, kid)
        elseif depth < 6 then
          Walk(kid, depth + 1)
        end
      end
    end
  end
  Walk(root, 1)
end

function DP.Release(dialog)
  local list = dialog.padHidden
  if not list then return end
  dialog.padHidden = nil
  local n
  for n = 1, table.getn(list) do pcall(list[n].Show, list[n]) end
end

function DP.Pcall(object, method, a)
  if type(object[method]) ~= "function" then return nil end
  local ok, value = pcall(object[method], object, a)
  if ok then return value end
  return nil
end

-- Items --------------------------------------------------------------------

-- Centre and size of `frame` in screen units, or nil.
function DP.Rect(frame)
  local ok, left, right, top, bottom, scale = pcall(function()
    return frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom(),
      frame:GetEffectiveScale()
  end)
  if not ok or not left or not right or not top or not bottom then return nil end
  scale = tonumber(scale) or 1
  return { x = (left + right) / 2 * scale, y = (top + bottom) / 2 * scale,
    w = (right - left) * scale, h = (top - bottom) * scale }
end

-- The page's rows and tiles, then the footer buttons that can be pressed, top
-- to bottom, left to right.
function DP.Items(dialog)
  local list = {}
  local used = dialog.used
  local n
  local function Add(frame)
    if frame and DP.Truthy(frame:IsShown()) and frame.run then
      local rect = DP.Rect(frame)
      if rect then table.insert(list, { frame = frame, rect = rect }) end
    end
  end
  for n = 1, used and used.rows or 0 do Add(dialog.rows[n]) end
  for n = 1, used and used.tiles or 0 do Add(dialog.tiles[n]) end
  for n = 1, table.getn(dialog.buttons or {}) do
    if dialog.buttons[n].on ~= false then Add(dialog.buttons[n]) end
  end
  table.sort(list, function(a, b)
    if math.abs(a.rect.y - b.rect.y) > 1 then return a.rect.y > b.rect.y end
    return a.rect.x < b.rect.x
  end)
  return list
end

-- What the page holds: a new page starts on its first item.
function DP.Signature(items)
  local sign = ""
  local n
  for n = 1, table.getn(items) do
    sign = sign .. "|" .. tostring(items[n].frame.padText)
  end
  return sign
end

function DP.IndexOf(items, frame)
  local n
  for n = 1, table.getn(items) do
    if items[n].frame == frame then return n end
  end
  return nil
end

-- Index of the nearest item in direction `dir` from items[from], or nil. Up
-- and down keep the column when they can; left and right stay on the row.
function DP.Next(items, from, dir)
  local c = items[from].rect
  local best, bestScore
  local n
  for n = 1, table.getn(items) do
    local r = items[n].rect
    local dx, dy = r.x - c.x, r.y - c.y
    local score
    if dir == "DU" and dy > 1 then
      score = dy + math.abs(dx) * 3
    elseif dir == "DD" and dy < -1 then
      score = -dy + math.abs(dx) * 3
    elseif (dir == "DL" and dx < -1 or dir == "DR" and dx > 1)
        and math.abs(dy) < math.max(c.h, r.h) / 2 then
      score = math.abs(dx)
    end
    if score and (not bestScore or score < bestScore) then
      best, bestScore = n, score
    end
  end
  return best
end

-- The page scrolls so the focused row or tile is whole in its view.
function DP.Reveal(dialog, frame)
  local bw = DP.M.bags
  if not frame.padY or not frame.padH then return end
  local top = frame.padY - dialog.offset
  if top < DP.margin then
    bw.ScrollTo(frame.padY - DP.margin, dialog)
  elseif top + frame.padH > dialog.viewHeight - DP.margin then
    bw.ScrollTo(frame.padY + frame.padH - dialog.viewHeight + DP.margin, dialog)
  end
end

-- Drawing ------------------------------------------------------------------

-- The glow and the A glyph of `dialog`, made on first use.
function DP.Build(dialog)
  if dialog.pad then return dialog.pad end
  local bar, pg = DP.M.gamepadBar, DP.M.padGlow
  if not bar or not bar.Glyph then return nil end
  local pad = { glow = pg.New(dialog.frame) }
  -- The glyph rides on the glow's own frame, so it is always drawn over it.
  pad.focus = CreateFrame("Frame", nil, pad.glow.holder)
  pad.focus:Hide()
  pad.glyph = pad.focus:CreateTexture(nil, "OVERLAY")
  dialog.pad = pad
  return pad
end

function DP.Hide(dialog)
  local pad = dialog.pad
  if not pad then return end
  pad.focus:Hide()
  pad.glow:Hide()
  pad.frame = nil
end

-- The glow and the glyph over `frame`.
function DP.Show(dialog, frame)
  local pad = dialog.pad
  local bw, bar = DP.M.bags, DP.M.gamepadBar
  local k = bw.k
  if pad.frame ~= frame or pad.k ~= k then
    pad.frame, pad.k = frame, k
    pad.focus:ClearAllPoints()
    pad.focus:SetAllPoints(frame)
    pad.glyph:SetWidth(bar.GlyphSide())
    pad.glyph:SetHeight(bar.GlyphSide())
    pad.glyph:ClearAllPoints()
    -- A row is wide: the glyph sits inside its right end. A tile (it has a
    -- count) and a button take it on the corner.
    if frame.padY and not frame.count then
      pad.glyph:SetPoint("CENTER", pad.focus, "RIGHT", -DP.rowInset * k, 0)
    else
      pad.glyph:SetPoint("CENTER", pad.focus, "TOPRIGHT", -6 * k, -6 * k)
    end
  end
  if pad.family ~= bar.family then
    pad.family = bar.family
    bar.Glyph(pad.glyph, "A")
  end
  pad.glow:Attach(frame, 0)
  pad.focus:SetFrameLevel(pad.glow.holder:GetFrameLevel() + 2)
  pad.focus:Show()
end

-- The two footer buttons when they are all the page can press, else nil.
function DP.Pair(dialog)
  local yes, no = dialog.buttons and dialog.buttons[1], dialog.buttons and dialog.buttons[2]
  if not yes or not no then return nil end
  local items = DP.Items(dialog)
  if table.getn(items) ~= 2 or not DP.IndexOf(items, yes)
      or not DP.IndexOf(items, no) then
    return nil
  end
  return yes, no
end

-- The B glyph inside the left end of the footer button that leaves (spec.back),
-- or with `yes` and `no` (DP.Pair) the A and B glyphs inside theirs; made on
-- first use.
function DP.Hint(dialog, shown, yes, no)
  local bw, bar = DP.M.bags, DP.M.gamepadBar
  local n
  for n = 1, table.getn(dialog.buttons or {}) do
    local button = dialog.buttons[n]
    local id = "B"
    if button == yes then id = "A" end
    local want = shown and (yes ~= nil or button.back) and bar and bar.Glyph and true or false
    local glyph = button.padHint
    if want and not glyph then
      glyph = button:CreateTexture(nil, "OVERLAY")
      button.padHint = glyph
    end
    if want then
      if button.padHintK ~= bw.k then
        button.padHintK = bw.k
        glyph:SetWidth(bar.GlyphSide())
        glyph:SetHeight(bar.GlyphSide())
        glyph:ClearAllPoints()
        glyph:SetPoint("CENTER", button, "LEFT", DP.backInset * bw.k, 0)
      end
      if button.padHintFamily ~= bar.family or button.padHintId ~= id then
        button.padHintFamily, button.padHintId = bar.family, id
        bar.Glyph(glyph, id)
      end
    end
    if glyph and button.padHintShown ~= want then
      button.padHintShown = want
      if want then glyph:Show() else glyph:Hide() end
    end
  end
end

-- Every 0.1 s: the glow follows the focus while the pad is used.
function DP.Update()
  local active = DP.Active()
  -- Bindings follow the window at once, not at the next refresh (ctx.menu).
  if (active ~= nil) ~= (DP.was or false) then
    DP.was = active ~= nil
    local bar = DP.Bar()
    if bar then bar.Turn(true) end
  end
  local n
  for n = 1, table.getn(DP.D.all) do
    if DP.D.all[n] ~= active then
      DP.Hide(DP.D.all[n])
      DP.Hint(DP.D.all[n], false)
      DP.D.all[n].padLed = nil
      DP.Release(DP.D.all[n])
    end
  end
  DP.Unflash()
  DP.pin = nil
  local yes, no
  if active then
    DP.Quiet(active)
    yes, no = DP.Pair(active)
    DP.Hint(active, DP.Shown(), yes, no)
  end
  if yes then
    DP.Hide(active)
    -- The client's cursor stays on the A button: its A presses what it is on.
    if DP.Shown() then DP.pin = yes end
    return
  end
  if not active or not DP.Build(active) then return end
  local frame = DP.Focus(active)
  if not frame or not DP.Shown() then
    DP.Hide(active)
    return
  end
  -- A push of the right stick scrolls freely; the focus stays in view.
  local wp = DP.M.windowPad
  if wp and wp.hold then
    frame = wp.Settle(DP.Items(active), frame)
    active.padFrame = frame
  else
    DP.Reveal(active, frame)
  end
  DP.Show(active, frame)
end

-- The focused frame of `dialog`: kept while the page is the same, else the
-- first item.
function DP.Focus(dialog)
  local items = DP.Items(dialog)
  if table.getn(items) == 0 then
    dialog.padFrame = nil
    return nil
  end
  local sign = DP.Signature(items)
  if sign ~= dialog.padSign then
    dialog.padSign, dialog.padFrame = sign, nil
  end
  if not dialog.padFrame or not DP.IndexOf(items, dialog.padFrame) then
    dialog.padFrame = items[1].frame
  end
  -- The client's cursor leads while it is on one of the items.
  local node = DP.Node(items)
  if node then
    dialog.padFrame = node
    -- Kept until the window closes: the client's A may change the page before
    -- our press event arrives, and the node is gone by then (user 2026-12-06:
    -- A on "browse goods" also pressed another option).
    dialog.padLed = true
  end
  return dialog.padFrame
end

-- Input --------------------------------------------------------------------

-- A pressed: the row, tile or button lights for a moment, then does its work.
function DP.Press(frame)
  if not frame or not frame.run then return end
  local bw = DP.M.bags
  if frame.Paint then
    frame.down = true
    frame.Paint()
  elseif frame.face and frame.padY and bw.SetSlices then
    bw.SetSlices(frame.face, "Row_Selected")
  end
  DP.flashed, DP.flashUntil = frame, GetTime() + DP.flashTime
  local ok, why = pcall(frame.run)
  if not ok then DP.Debug("dialog pad: " .. tostring(why)) end
end

function DP.Unflash()
  local frame = DP.flashed
  if not frame or GetTime() < DP.flashUntil then return end
  DP.flashed = nil
  if frame.Paint then
    frame.down = false
    frame.Paint()
  elseif frame.face and frame.padY then
    DP.M.bags.SetSlices(frame.face, "Row_Normal")
  end
end

function DP.Move(dialog, id)
  DP.Focus(dialog)
  local items = DP.Items(dialog)
  local count = table.getn(items)
  if count == 0 then return end
  local from = DP.IndexOf(items, dialog.padFrame) or 1
  local to = DP.Next(items, from, id)
  if not to and id == "DU" then
    -- Past the first item: the text above it, else round to the last.
    if dialog.offset > 0 then
      DP.M.bags.ScrollTo(0, dialog)
      return
    end
    to = count
  elseif not to and id == "DD" then
    to = 1
  end
  if to then
    dialog.padFrame = items[to].frame
    DP.Reveal(dialog, items[to].frame)
  end
end

-- Called by gamepadbar.lua for each button while a dialogue is open; true when
-- the press is the dialogue's (all but Start, which toggles the Quick Menu).
function DP.Handle(id, down)
  if id == "START" then return false end
  local dialog = DP.Active()
  if not dialog then return false end
  if not down then return true end
  if (id == "A" or id == "DU" or id == "DD" or id == "DL" or id == "DR")
      and (dialog.padLed or DP.Node(DP.Items(dialog))) then
    -- The client's cursor is on one of our items: it moves and presses.
    return false
  end
  local yes, no = DP.Pair(dialog)
  if yes then
    if id == "A" then DP.Press(yes) elseif id == "B" then DP.Press(no) end
    return true
  end
  if id == "B" then
    dialog:Close()
  elseif id == "A" then
    DP.Press(DP.Focus(dialog))
  elseif id == "DU" or id == "DD" or id == "DL" or id == "DR" then
    DP.Move(dialog, id)
    DP.Update()
  end
  return true
end

DP.driver = CreateFrame("Frame", nil, UIParent)
DP.driver:SetScript("OnUpdate", function()
  -- Every frame while pinned, so a press finds the cursor there.
  local wp = DP.M.windowPad
  if DP.pin and wp then pcall(wp.PinTo, DP.pin) end
  local now = GetTime()
  if now - DP.last < DP.period then return end
  DP.last = now
  local ok, why = pcall(DP.Update)
  if not ok then DP.Debug("dialog pad: " .. tostring(why)) end
end)
