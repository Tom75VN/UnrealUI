-- unrealUI :: mobile/scroll.lua
--
-- Mobile client: the shared finger scrolling. A list follows the finger by its
-- exact distance and glides on after a flick.
--
-- A moving touch sends no mouse event, only the cursor follows it
-- (mobile.touch_drag_no_mouse_events), so the finger counts as lifted once the
-- cursor stops for RELEASE_GAP. Clipping is an addon ScrollFrame whose offset
-- stays 0 while an inner frame is re-anchored: SetVerticalScroll is wrong on
-- Android (mobile-client.md "Scrolling lists"). The clip may not stop taps.
--
-- Distances are in the caller's own units, speeds in units per second.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local M = UnrealUIMobile

local SC = {
  TOUCH_GAP = 0.12,    -- no cursor move this long: the next move is a new touch
  RELEASE_GAP = 0.08,  -- no move this long during a drag: the finger left
  IDLE = 0.5,          -- not stepped this long (hidden): everything forgotten
  JUMP = 200,          -- one frame's move this far: a new touch, not a drag
  SLOP = 6,            -- travel under this stays a tap
  FRICTION = 5,        -- glide slows by e^-FRICTION per second
  FLING_MIN = 450,     -- slower releases stop dead
  FLING_MAX = 6000,
  GLIDE_STOP = 25,
  TAP_GUARD = 0.25,    -- a tap this soon after a drag or glide only stops it
  Scroller = {},
  List = {},
  -- Every scroller made, for the controller (windowpad.lua scrolls the list
  -- the pad focus is in). Built once per window: no growth.
  all = {},
}
M.scroll = SC

function SC.Cursor()
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end

-- Whether a cursor position is inside a shown, unscaled frame.
function SC.Over(region, x, y)
  if not region or not x or not region:IsVisible() then return false end
  local scale = region:GetEffectiveScale()
  local left, right = region:GetLeft(), region:GetRight()
  local top, bottom = region:GetTop(), region:GetBottom()
  if not (scale and left and right and top and bottom) then return false end
  return x >= left * scale and x <= right * scale
    and y >= bottom * scale and y <= top * scale
end

-- The controller is in use: its cursor warps the pointer from button to button,
-- which is no finger (it scrolled the settings menu back, MuMu 2026-12-13).
function SC.PadDriven()
  local bar = M.gamepadBar
  return bar and bar.bound and bar.active and true or false
end

-- Scroller -------------------------------------------------------------------
--
-- spec.over(x, y): a touch landing here scrolls. spec.pixels(): screen pixels
-- per unit. spec.get() / spec.set(offset): the offset; set keeps it in range.

function SC.New(spec)
  local s = { spec = spec, velocity = 0 }
  local name, fn
  for name, fn in pairs(SC.Scroller) do s[name] = fn end
  table.insert(SC.all, s)
  return s
end

function SC.Scroller:Stop()
  self.velocity, self.touch = 0, nil
end

-- False when the offset did not change.
function SC.Scroller:Move(offset)
  local before = self.spec.get()
  self.spec.set(offset)
  self.at = self.spec.get()
  return math.abs(self.at - before) > 0.01
end

-- An arrow tap: glides `distance` and stops.
function SC.Scroller:Glide(distance)
  if distance == 0 then return end
  self.at = self.spec.get()
  local push = distance * SC.FRICTION + (distance > 0 and SC.GLIDE_STOP or -SC.GLIDE_STOP)
  if self.velocity * distance > 0 then push = push + self.velocity end
  self.velocity = push
end

function SC.Scroller:TapBlocked()
  -- A controller press (windowpad.lua): no finger, nothing to guard.
  if M.padPress then return false end
  if self.velocity ~= 0 then
    self.velocity = 0
    return true
  end
  local now = GetTime()
  return now - (self.draggedAt or -10) < SC.TAP_GUARD
    or now - (self.caughtAt or -10) < SC.TAP_GUARD
end

function SC.Scroller:Release(now)
  local touch = self.touch
  self.touch = nil
  local v = touch.velocity
  if math.abs(v) < SC.FLING_MIN or now - touch.at >= SC.RELEASE_GAP * 2 then return end
  self.velocity = math.max(-SC.FLING_MAX, math.min(SC.FLING_MAX, v))
end

function SC.Scroller:Follow(x, y, now)
  local gap = now - (self.movedAt or -10)
  self.x, self.y, self.movedAt = x, y, now
  local px = self.spec.pixels()
  if not px or px <= 0 then return end
  local touch = self.touch
  -- Finger up (cursor y grows) pulls the content up: a larger offset.
  local delta = touch and (y - touch.lastY) / px or 0
  if not touch or gap > SC.TOUCH_GAP or math.abs(delta) > SC.JUMP then
    -- A new touch catches a glide.
    local over = self.spec.over(x, y)
    self.touch = over and { lastY = y, at = now, velocity = 0, travel = 0 } or nil
    if over and self.velocity ~= 0 then
      self.velocity, self.caughtAt = 0, now
    end
    return
  end
  touch.lastY = y
  touch.travel = touch.travel + math.abs(delta)
  local dt = math.max(now - touch.at, 0.008)
  touch.at = now
  touch.velocity = touch.velocity * 0.35 + (delta / dt) * 0.65
  if not self:Move(self.spec.get() + delta) then
    touch.velocity = 0
  elseif touch.travel > SC.SLOP then
    self.draggedAt = now
  end
end

-- Every frame while the list is shown.
function SC.Scroller:Step()
  local x, y = SC.Cursor()
  if not x then return end
  local now = GetTime()
  local last = self.stepped
  self.stepped = now
  if not last or now - last > SC.IDLE then
    self.x, self.y, self.movedAt = x, y, nil
    self:Stop()
    return
  end
  if math.abs(x - self.x) > 1 or math.abs(y - self.y) > 1 then
    if SC.PadDriven() then
      self.x, self.y, self.movedAt, self.touch = x, y, now, nil
    else
      self:Follow(x, y, now)
    end
  elseif self.touch and now - (self.movedAt or 0) > SC.RELEASE_GAP then
    self:Release(now)
  end
  if self.velocity == 0 or self.touch then return end
  -- The owner moved or reset the list itself: nothing left to glide.
  if math.abs(self.spec.get() - (self.at or 0)) > 0.5 then
    self.velocity = 0
    return
  end
  local dt = math.min(now - last, 0.05)
  local moved = self:Move(self.spec.get() + self.velocity * dt)
  self.velocity = self.velocity * math.exp(-SC.FRICTION * dt)
  if not moved or math.abs(self.velocity) < SC.GLIDE_STOP then self.velocity = 0 end
end

-- Scrollbar ------------------------------------------------------------------
--
-- The Modern WoW MinimalScrollBar (the quest journal's Scroll_* art and
-- proportions, mobile/questjournalclient.lua) for the areas that have no bar
-- of their own. Every list draws it through here. spec:
--   owner            the parent frame
--   scale()          UIParent units per unit
--   width            track width; the rest scales with it (journal: 16)
--   glide(distance)  an arrow tap; nil: no arrows
--   step             one arrow tap's distance

SC.Bar = {}

function SC.NewBar(spec)
  local Client = M.questJournal.Client
  local art = Client.AddMobileJournalArt
  local frame = CreateFrame("Frame", nil, spec.owner)
  frame:SetFrameLevel(spec.owner:GetFrameLevel() + 5)
  local bar = { spec = spec, frame = frame,
    trackTop = art(frame, "BORDER", "Scroll_TrackTop"),
    track = art(frame, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(frame, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(frame, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(frame, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(frame, "OVERLAY", "Scroll_ThumbBottom") }
  local name, fn
  for name, fn in pairs(SC.Bar) do bar[name] = fn end
  if spec.glide then
    bar.up = bar:Arrow("Scroll_Up", -1)
    bar.down = bar:Arrow("Scroll_Down", 1)
  end
  frame:Hide()
  return bar
end

function SC.Bar:Arrow(piece, step)
  local button = CreateFrame("Button", nil, self.frame)
  button:SetFrameLevel(self.frame:GetFrameLevel() + 1)
  button:EnableMouse(true)
  -- The controller never focuses a scrollbar (windowpad.lua).
  button.uuiPadSkip = true
  button.art = M.questJournal.Client.AddMobileJournalArt(button, "ARTWORK", piece)
  button.art:SetPoint("CENTER", button, "CENTER", 0, 0)
  local spec = self.spec
  button:SetScript("OnClick", function() spec.glide(step * spec.step) end)
  return button
end

-- A piece `top` units down the bar, on its centre line.
function SC.Bar:Put(object, top, width, height)
  local k = self.k
  object:ClearAllPoints()
  object:SetPoint("TOP", self.frame, "TOP", 0, -top * k)
  object:SetWidth(width * k)
  object:SetHeight(height * k)
end

-- Track and arrows, only when the height or the scale changed.
function SC.Bar:Lay(height)
  local J = M.questJournal.Client.MOBILE_JOURNAL
  local u = self.spec.width / J.SCROLL_WIDTH
  local k = self.k
  self.u, self.height = u, height
  self.frame:SetWidth(self.spec.width * k)
  self.frame:SetHeight(height * k)

  local arrow = J.SCROLL_ARROW_HEIGHT * u
  local inset = arrow + J.SCROLL_ARROW_GAP * u
  -- A view too short for both arrows and a thumb keeps the thumb.
  local arrows = self.up and height - inset * 2 >= J.SCROLL_THUMB_MIN * u
  if not arrows then inset = 0 end
  local n
  for n = 1, 2 do
    local button = n == 1 and self.up or (n == 2 and self.down)
    if button then
      if arrows then
        local hit = J.SCROLL_ARROW_HIT * u
        self:Put(button, (n == 1 and 0 or height - arrow) + (arrow - hit) / 2, hit, hit)
        button.art:SetWidth(J.SCROLL_ARROW_WIDTH * u * k)
        button.art:SetHeight(arrow * k)
        button:Show()
      else
        button:Hide()
      end
    end
  end

  local length = height - inset * 2
  local cap = math.min(J.SCROLL_CAP * u, length / 2)
  self.trackStart, self.trackLength = inset, length
  self:Put(self.trackTop, inset, self.spec.width, cap)
  self:Put(self.track, inset + cap, self.spec.width, length - cap * 2)
  self:Put(self.trackBottom, inset + length - cap, self.spec.width, cap)
  self.thumbAt = nil
end

-- A dimmed arrow cannot move the list. Vertex alpha: Texture:SetAlpha darkens.
function SC.Bar:Dim(button, live)
  if not button or button.live == live then return end
  button.live = live
  local J = M.questJournal.Client.MOBILE_JOURNAL
  button.art:SetVertexColor(1, 1, 1, live and 1 or J.SCROLL_ARROW_DIM)
end

-- The bar over `height` units, its top centre `x`, `y` units in from the
-- owner's `point` (y downwards). `offset` of `range`; `view` of `content`
-- sizes the thumb. Hidden when nothing scrolls.
function SC.Bar:Draw(point, x, y, height, offset, range, view, content)
  if not range or range <= 0.5 or not content or content <= 0 or height <= 0 then
    self:Hide()
    return
  end
  local k = self.spec.scale()
  if point ~= self.point or x ~= self.x or y ~= self.y or k ~= self.k then
    if k ~= self.k then self.height = nil end
    self.point, self.x, self.y, self.k = point, x, y, k
    self.frame:ClearAllPoints()
    self.frame:SetPoint("TOP", self.spec.owner, point, x * k, -y * k)
  end
  if height ~= self.height then self:Lay(height) end

  local J = M.questJournal.Client.MOBILE_JOURNAL
  local u = self.u
  local least = J.SCROLL_THUMB_MIN * u
  local length = math.min(math.max(self.trackLength * view / content, least), self.trackLength)
  local at = self.trackStart + (self.trackLength - length) * math.min(offset, range) / range
  if at ~= self.thumbAt or length ~= self.length then
    self.thumbAt, self.length = at, length
    -- A track shorter than the least thumb shrinks its caps with it.
    local f = u * math.min(1, length / least)
    local top, bottom = J.SCROLL_THUMB_TOP * f, J.SCROLL_THUMB_BOTTOM * f
    self:Put(self.thumbTop, at, self.spec.width, top)
    -- The body runs under the bottom cap's faded rows.
    self:Put(self.thumb, at + top, self.spec.width,
             length - top - bottom + J.SCROLL_THUMB_FADE * f)
    self:Put(self.thumbBottom, at + length - bottom, self.spec.width, bottom)
  end
  self:Dim(self.up, offset > 0.5)
  self:Dim(self.down, offset < range - 0.5)
  self.frame:Show()
end

function SC.Bar:Hide()
  self.frame:Hide()
end

-- The owner's strata and level, for a panel raised over another window.
function SC.Bar:Level(strata, level)
  pcall(self.frame.SetFrameStrata, self.frame, strata)
  self.frame:SetFrameLevel(level)
  local n
  for n = 1, 2 do
    local button = n == 1 and self.up or (n == 2 and self.down)
    if button then
      pcall(button.SetFrameStrata, button, strata)
      button:SetFrameLevel(level + 1)
    end
  end
end

-- Clipped rows ---------------------------------------------------------------
--
-- Only the rows in view have a widget. spec:
--   owner            the frame holding the clip
--   scale()          UIParent units per unit
--   create(kind, n, body)  a row widget (a child of body), nil when it fails
--   draw(row, item, index, body)  fills it and places it at item.top in body
--   hide(row)        optional, instead of row:Hide()
--   moved()          the offset changed: redraw the scrollbar
-- An item is { kind, top, height, ... }, top measured from the content's top.

function SC.NewList(spec)
  local list = { spec = spec, offset = 0, max = 0, view = 0, content = 0,
    items = {}, pools = {}, used = {}, offsets = {} }
  local name, fn
  for name, fn in pairs(SC.List) do list[name] = fn end
  local scroll = CreateFrame("ScrollFrame", nil, spec.owner)
  scroll:SetFrameLevel(spec.owner:GetFrameLevel() + 1)
  local child = CreateFrame("Frame", nil, scroll)
  scroll:SetScrollChild(child)
  local body = CreateFrame("Frame", nil, child)
  list.frame, list.child, list.body = scroll, child, body
  list.scroller = SC.New({
    over = function(x, y)
      if spec.over and not spec.over(x, y) then return false end
      return SC.Over(scroll, x, y)
    end,
    pixels = function() return spec.scale() * (spec.owner:GetEffectiveScale() or 1) end,
    get = function() return list.offset end,
    set = function(offset) list:ScrollTo(offset) end,
  })
  -- The clip, for the controller's reveal (windowpad.lua).
  list.scroller.clip = scroll
  return list
end

-- The clip's rectangle, in units from the top left of `anchor` (the owner).
function SC.List:Lay(x, y, width, height, anchor)
  local k = self.spec.scale()
  self.view = height
  self.frame:ClearAllPoints()
  self.frame:SetPoint("TOPLEFT", anchor or self.spec.owner, "TOPLEFT", x * k, -y * k)
  local parts = { self.frame, self.child, self.body }
  local n
  for n = 1, 3 do
    parts[n]:SetWidth(width * k)
    parts[n]:SetHeight(height * k)
  end
  pcall(self.frame.UpdateScrollChildRect, self.frame)
end

function SC.List:Hide(row)
  if self.spec.hide then self.spec.hide(row) else row:Hide() end
end

function SC.List:Take(kind)
  local pool = self.pools[kind]
  if not pool then
    pool = {}
    self.pools[kind] = pool
  end
  local n = 1
  while pool[n] do
    if not pool[n].uuiIndex then return pool[n] end
    n = n + 1
  end
  pool[n] = self.spec.create(kind, n, self.body)
  return pool[n]
end

function SC.List:Render()
  local k = self.spec.scale()
  self.body:ClearAllPoints()
  self.body:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, self.offset * k)
  local top, bottom = self.offset, self.offset + self.view
  local index, row
  for index, row in pairs(self.used) do
    local item = self.items[index]
    if not item or item.top + item.height <= top or item.top >= bottom then
      row.uuiIndex = nil
      self.used[index] = nil
      self:Hide(row)
    end
  end
  local n
  for n = 1, table.getn(self.items) do
    local item = self.items[n]
    if item.top + item.height > top and item.top < bottom then
      row = self.used[n]
      if not row then
        row = self:Take(item.kind)
        if row then
          row.uuiIndex = n
          self.used[n] = row
          self.spec.draw(row, item, n, self.body)
          row:Show()
        end
      end
      -- A row mostly out of view takes no tap from what lies there.
      if row and row.EnableMouse then
        local centre = item.top + item.height / 2
        row:EnableMouse(centre >= top and centre <= bottom)
      end
    end
  end
end

-- New or changed rows. `key` names what is listed: each keeps its own offset.
-- `content`: the height of a page the caller placed in the body itself (no
-- items then).
function SC.List:Set(items, key, content)
  key = key or 1
  if key ~= self.key then
    self.key = key
    self.offset = self.offsets[key] or 0
    self.scroller:Stop()
  end
  content = content or 0
  local n
  for n = 1, table.getn(items) do
    content = math.max(content, items[n].top + items[n].height)
  end
  self.items, self.content = items, content
  self.max = content - self.view > 0.5 and content - self.view or 0
  self.offset = math.max(0, math.min(self.max, self.offset))
  self.offsets[key] = self.offset
  local index, row
  for index, row in pairs(self.used) do row.uuiIndex = nil end
  self.used = {}
  self:Render()
  local kind, pool
  for kind, pool in pairs(self.pools) do
    n = 1
    while pool[n] do
      if not pool[n].uuiIndex then self:Hide(pool[n]) end
      n = n + 1
    end
  end
end

function SC.List:ScrollTo(offset)
  offset = math.max(0, math.min(self.max, offset))
  if math.abs(offset - self.offset) < 0.01 then return end
  self.offset = offset
  if self.key then self.offsets[self.key] = offset end
  self:Render()
  if self.spec.moved then self.spec.moved() end
end

-- Back to the top.
function SC.List:Reset(key)
  self.offsets[key or self.key or 1] = nil
  if not key or key == self.key then
    self.offset = 0
    self.scroller:Stop()
  end
end

-- The least scrolling that shows `top`..`top + height`.
function SC.List:Reveal(top, height)
  if top < self.offset then
    self:ScrollTo(top)
  elseif top + height > self.offset + self.view then
    self:ScrollTo(top + height - self.view)
  end
end

function SC.List:Step()
  self.scroller:Step()
end

function SC.List:Glide(distance)
  self.scroller:Glide(distance)
end

-- Whether a row's tap is to be dropped: it ended a drag, stopped a glide, or
-- landed on the part of a row the clip cuts off.
function SC.List:TapBlocked()
  if M.padPress then return false end
  if self.scroller:TapBlocked() then return true end
  local x, y = SC.Cursor()
  return x ~= nil and not SC.Over(self.frame, x, y)
end
