-- unrealUI :: mobile/swipeslots.lua
--
-- Mobile client: four more spells on every HUD spell slot (user request
-- 2026-12-20). Touch a spell button and slide the finger: four round slots
-- open around it (top, right, bottom, left); the one the
-- finger is on lights, and letting go casts it. Letting go anywhere else
-- closes them and casts nothing.
-- Letting go on an empty slot ("+") opens the Spellbook to choose its spell;
-- resting on a filled one for a moment (out of combat) marks it, and letting
-- go then opens the Spellbook to change or clear it (Assign / Clear Slot).
--
-- Each action slot has its own four, so pages and stances keep theirs. They
-- are spell names of the character's own (UnrealUIMobileDB.swipeSlots), cast
-- with a /cast line (RunMacroText): CastSpell and CastSpellByName are
-- protected here, and every one of the 120 action slots is already used
-- (pages 1-6, hudpins.lua, hudbar.lua). Spells only: no items or macros.
--
-- Client facts (UnrealUIDiagDB probe on the emulator, 2026-12-20):
-- - A native HUD button fires OnMouseDown at touch-down; the cursor follows
--   the finger while it slides; a tap then fires OnMouseUp, UseAction
--   (the Lua global) and OnClick, all in one frame.
-- - A slide fires ActionButton_OnSwipe(button, "UP"|"RIGHT"|"DOWN"|"LEFT")
--   (FrameXMLMobile/ActionButton.lua, a Lua global), then OnMouseUp; no
--   OnClick. The client's own use of it ("Swipe casts pages 2-5", HUD layout
--   option, ACTIONBAR_SWIPE_CAST / ACTIONBAR_SWIPE_PAGES) is replaced while
--   this is on: the swipe is read here, from the cursor.
-- - A slide the client takes for a tap still runs UseAction on the button's
--   slot after OnMouseUp, not always in the same frame: while the slots are
--   open and for sw.swallowTime after, that call is dropped (sw.swallowSlot).
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local sw = {
  M = UnrealUIMobile,
  U = UnrealUI,
  dirs = { "UP", "RIGHT", "DOWN", "LEFT" },
  -- Unit offsets of each direction's slot.
  dx = { UP = 0, RIGHT = 1, DOWN = 0, LEFT = -1 },
  dy = { UP = 1, RIGHT = 0, DOWN = -1, LEFT = 0 },
  -- Shares of the touched button's side (UIParent units).
  openShare = 0.35,     -- slide that opens the slots and picks one
  slotShare = 0.8,      -- a swipe slot's side
  minSlot = 52,
  maxSlot = 96,         -- about a small fan slot: the big one's are no bigger
  gap = 8,
  hitShare = 0.7,
  swallowTime = 0.5,    -- seconds the button's own use stays blocked after a release       -- a slot is picked within this share of its side
  holdTime = 1.2,       -- still on a filled slot: change it on release (out of combat)
  holdSlack = 6,        -- finger moves allowed while holding
  timeout = 15,         -- a touch with no release ends here
  cdPeriod = 0.1,
  fadeAlpha = 0.2,      -- the HUD's other spell buttons while the slots are open
  faded = {},           -- button -> its alpha before the fade
  prefixes = { "ActionButton", "BonusActionButton", "UnrealUIMobileActionButton" },
  count = 10,
  hooked = {},
  slots = {},
  textures = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
}
sw.M.swipeSlots = sw

function sw.G(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function sw.Call(object, method, a, b, c)
  local fn = object and object[method]
  if not fn then return false end
  return pcall(fn, object, a, b, c)
end

function sw.Now()
  return GetTime and GetTime() or 0
end

-- Settings ---------------------------------------------------------------------

function sw.Config()
  return sw.U.ModuleConfig("mobileswipeslots", { enabled = true })
end

function sw.Enabled()
  return sw.Config().enabled and true or false
end

function sw.SetEnabled(on)
  sw.Config().enabled = on and true or false
  if not on then sw.Reset() end
end

-- Saved spells: per character, action slot -> { UP = name, ... }.
function sw.Store()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.swipeSlots) ~= "table" then UnrealUIMobileDB.swipeSlots = {} end
  return UnrealUIMobileDB.swipeSlots
end

function sw.Get(slot, dir)
  local set = slot and sw.Store()[slot]
  local name = set and set[dir]
  if type(name) == "string" and name ~= "" then return name end
  return nil
end

function sw.Set(slot, dir, name)
  if not slot or not dir then return end
  local store = sw.Store()
  local set = store[slot]
  if type(set) ~= "table" then
    if not name then return end
    set = {}
    store[slot] = set
  end
  set[dir] = name
  if not next(set) then store[slot] = nil end
end

-- Spellbook --------------------------------------------------------------------

-- Name -> { index, icon }: the last book entry of a name is its highest rank,
-- the one a /cast line with no rank uses.
function sw.Book()
  if sw.book and not sw.bookDirty then return sw.book end
  local book = {}
  local kind = sw.M.spellbook and sw.M.spellbook.BookType() or "spell"
  local n
  for n = 1, 1024 do
    local ok, name = pcall(GetSpellName, n, kind)
    if not ok or type(name) ~= "string" then break end
    local _, icon = pcall(GetSpellTexture, n, kind)
    local entry = book[name] or {}
    entry.index, entry.icon = n, icon
    book[name] = entry
  end
  sw.book, sw.bookKind, sw.bookDirty = book, kind, false
  return book
end

function sw.SpellInfo(name)
  if not name then return nil end
  return sw.Book()[name]
end

-- Seconds left on a spell's cooldown, nil under the global cooldown.
function sw.CooldownLeft(name)
  local info = sw.SpellInfo(name)
  if not info or type(GetSpellCooldown) ~= "function" then return nil end
  local ok, start, duration, enable = pcall(GetSpellCooldown, info.index, sw.bookKind)
  start, duration = ok and tonumber(start), ok and tonumber(duration)
  if not start or not duration or duration <= 1.5 or enable == 0 then return nil end
  local left = start + duration - sw.Now()
  if left > 0 then return left end
  return nil
end

-- Drawing ----------------------------------------------------------------------

function sw.Font(parent, size)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local ok, path = sw.Call(fs, "GetFont")
  if ok and path then sw.Call(fs, "SetFont", path, size, "OUTLINE") end
  return fs
end

-- One round slot, drawn as the fan's (roundbuttons.lua strips under a ring).
function sw.BuildSlot(dir)
  local round = sw.M.roundButtons
  local f = CreateFrame("Frame", nil, sw.root)
  f:SetWidth(60)
  f:SetHeight(60)
  local st = { strips = {}, inDisc = {}, plain = true,
    disc = round and round.stripDisc or 0.958, view = round and round.ringView or 0.84 }
  local n
  for n = 1, (round and round.strips or 4) do
    st.strips[n] = f:CreateTexture(nil, "BACKGROUND")
  end
  st.ring = f:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(round and round.ringPath or (sw.textures .. "small-spell-ring"))
  st.ring:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.glow = f:CreateTexture(nil, "OVERLAY")
  f.glow:SetTexture(round and round.checkedPath or (sw.textures .. "actionbutton-checked"))
  f.glow:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.glow:Hide()
  f.plus = sw.Font(f, 30)
  f.plus:SetPoint("CENTER", f, "CENTER", 0, 1)
  f.plus:SetText("+")
  f.cd = sw.Font(f, 20)
  f.cd:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.st, f.dir, f.uuiSwipeSlot = st, dir, true
  sw.slots[dir] = f
  return f
end

function sw.Build()
  if sw.root then return true end
  local root = CreateFrame("Frame", "UnrealUIMobileSwipeSlots", UIParent)
  root:SetFrameStrata("DIALOG")
  root:SetWidth(1)
  root:SetHeight(1)
  root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 0, 0)
  root:Hide()
  sw.root = root
  sw.label = sw.Font(root, 18)
  local _, dir
  for _, dir in ipairs(sw.dirs) do sw.BuildSlot(dir) end
  return true
end

-- Icon or "+" for a slot's spell, and its size.
function sw.Paint(f, name, side)
  local round = sw.M.roundButtons
  local info = sw.SpellInfo(name)
  local icon = info and info.icon
  if f.side ~= side then
    f.side = side
    f:SetWidth(side)
    f:SetHeight(side)
    local S = side * (round and round.iconShare or 0.846)
    f.glow:SetWidth(S)
    f.glow:SetHeight(S)
    f.st.stale = true
  end
  if f.icon ~= (icon or "") then
    f.icon = icon or ""
    local n
    for n = 1, table.getn(f.st.strips) do
      local tex = f.st.strips[n]
      if icon then
        tex:SetTexture(icon)
        tex:SetVertexColor(1, 1, 1)
      else
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        tex:SetVertexColor(0.07, 0.06, 0.05)
      end
    end
    if icon then f.plus:Hide() else f.plus:Show() end
    f.cd:SetText("")
    f.cdText = ""
  end
  if round then round.Layout(f, f.st) end
end

-- UIParent units of the cursor and of a frame's centre and side.
function sw.Cursor()
  local ok, x, y = pcall(GetCursorPosition)
  local eff = UIParent:GetEffectiveScale()
  if not ok or not x or not eff or eff <= 0 then return nil end
  return x / eff, y / eff
end

-- UIParent's anchor space, where sw.Box and sw.Cursor measure: its edge
-- span, not GetWidth / GetHeight, which give the screen under UI scale
-- (frames.ui_scale_frame_anchor_space_ratio).
function sw.Span()
  local U = sw.U
  local W = U.UILayoutWidth and U.UILayoutWidth()
  local H = U.UILayoutHeight and U.UILayoutHeight()
  local eff = UIParent:GetEffectiveScale()
  if not W or not H then
    W, H = UIParent:GetWidth() / eff, UIParent:GetHeight() / eff
  end
  return W, H
end

function sw.Box(frame)
  local ok, cx, cy = sw.Call(frame, "GetCenter")
  local _, w = sw.Call(frame, "GetWidth")
  local _, s = sw.Call(frame, "GetEffectiveScale")
  local eff = UIParent:GetEffectiveScale()
  if not ok or not cx or not w or not s or not eff or eff <= 0 then return nil end
  local k = s / eff
  return cx * k, cy * k, w * k
end

-- Lays the four slots around the touched button, which stays in their middle
-- (user request 2026-12-20): top, right, bottom, left where they fit. Near a
-- screen edge (the big slot sits in the corner) they turn around the button,
-- then close up into an arc on the free side, a little further out so they
-- do not touch; each keeps the place nearest its own direction. A slot is
-- picked by the finger being on it, so its place may move.
sw.dirAngle = { RIGHT = 0, UP = 90, LEFT = 180, DOWN = 270 }
sw.ccw = { "RIGHT", "UP", "LEFT", "DOWN" }
sw.steps = { 90, 72, 60, 45, 36 }

function sw.Fits(cx, cy, r, centre, step, half, W, H)
  local k
  for k = 0, 3 do
    local a = math.rad(centre + (k - 1.5) * step)
    local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
    if x - half < 0 or x + half > W or y - half < 0 or y + half > H then return false end
  end
  return true
end

-- Degrees between two angles, 0-180.
function sw.Apart(a, b)
  local d = math.mod(math.abs(a - b), 360)
  if d > 180 then d = 360 - d end
  return d
end

-- centre, step, radius of the first layout that fits, or the plain one.
function sw.Layout(cx, cy, side, slot, W, H)
  local half = slot / 2 + 2
  local reach = side / 2 + slot / 2 + sw.gap
  local free = math.deg(math.atan2(H / 2 - cy, W / 2 - cx))
  local i, n
  for i = 1, table.getn(sw.steps) do
    local step = sw.steps[i]
    local r = math.max(reach, (slot + sw.gap) / (2 * math.sin(math.rad(step / 2))))
    local first = step == 90 and 135 or free
    for n = 0, 36 do
      local turn = math.floor((n + 1) / 2) * 5
      if math.mod(n, 2) == 1 then turn = -turn end
      if sw.Fits(cx, cy, r, first + turn, step, half, W, H) then
        return first + turn, step, r
      end
    end
  end
  return 135, 90, reach
end

function sw.Open()
  local t = sw.touch
  local cx, cy, side = sw.Box(t.button)
  if not cx then return false end
  local W, H = sw.Span()
  local slot = math.min(sw.maxSlot, math.max(side * sw.slotShare, sw.minSlot))
  local centre, step, r = sw.Layout(cx, cy, side, slot, W, H)
  -- The four places counter-clockwise; the directions go round in the same
  -- order, turned so that each sits nearest its own.
  local places, k = {}, nil
  for k = 0, 3 do places[k + 1] = centre + (k - 1.5) * step end
  local shift, best, sh
  for sh = 0, 3 do
    local total = 0
    for k = 1, 4 do total = total + sw.Apart(places[k], sw.dirAngle[sw.ccw[math.mod(k - 1 + sh, 4) + 1]]) end
    if not best or total < best then shift, best = sh, total end
  end
  local top = cy
  for k = 1, 4 do
    local dir = sw.ccw[math.mod(k - 1 + shift, 4) + 1]
    local f = sw.slots[dir]
    local a = math.rad(places[k])
    sw.Paint(f, sw.Get(t.slot, dir), slot)
    f.cx, f.cy = cx + r * math.cos(a), cy + r * math.sin(a)
    if f.cy > top then top = f.cy end
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", f.cx, f.cy)
  end
  t.hit = slot * sw.hitShare
  -- Above the highest slot, kept off the screen's sides.
  local margin = math.min(W / 2, 180)
  sw.label:ClearAllPoints()
  sw.label:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT",
    math.max(margin, math.min(W - margin, cx)), top + slot / 2 + 6)
  t.open, t.side = true, side
  sw.root:Show()
  sw.Fade(t.button)
  sw.Light(nil)
  return true
end

-- The HUD's other round spell buttons (roundbuttons.lua round.laid: the fan,
-- slots 9-10, extra buttons, bars) fade behind the open slots (user request
-- 2026-12-20). The client keeps the buttons of a page it does not show at
-- alpha 0, so only shown ones are faded, and an alpha the client changed
-- meanwhile is left as it is.
function sw.Fade(touched)
  local round = sw.M.roundButtons
  if not round or not round.laid then return end
  local _, b
  for _, b in pairs(round.laid) do
    if b ~= touched and not b.uuiSwipeSlot and not sw.faded[b] then
      local okV, visible = sw.Call(b, "IsVisible")
      local okA, alpha = sw.Call(b, "GetAlpha")
      alpha = okA and tonumber(alpha)
      if okV and visible and alpha and alpha > 0.05 then
        sw.faded[b] = alpha
        sw.Call(b, "SetAlpha", alpha * sw.fadeAlpha)
      end
    end
  end
end

function sw.Unfade()
  local b, alpha
  for b, alpha in pairs(sw.faded) do
    local ok, now = sw.Call(b, "GetAlpha")
    now = ok and tonumber(now)
    if now and math.abs(now - alpha * sw.fadeAlpha) < 0.02 then sw.Call(b, "SetAlpha", alpha) end
    sw.faded[b] = nil
  end
end

function sw.LabelFor(dir)
  if not dir then return sw.M.L("SWIPE_SLOTS_CANCEL") end
  local t = sw.touch
  local name = sw.Get(t.slot, dir)
  if not name then return sw.M.L("SWIPE_SLOTS_CHOOSE") end
  if t.change then return sw.M.L("SWIPE_SLOTS_CHANGE") end
  return name
end

function sw.Light(dir)
  local t = sw.touch
  t.dir = dir
  local _, d
  for _, d in ipairs(sw.dirs) do
    local f = sw.slots[d]
    if d == dir then f.glow:Show() else f.glow:Hide() end
  end
  sw.label:SetText(sw.LabelFor(dir))
end

function sw.Cooldowns()
  local _, dir
  for _, dir in ipairs(sw.dirs) do
    local f = sw.slots[dir]
    local left = sw.CooldownLeft(sw.Get(sw.touch.slot, dir))
    local text = ""
    if left then text = left >= 60 and (math.ceil(left / 60) .. "m") or tostring(math.ceil(left)) end
    if f.cdText ~= text then
      f.cdText = text
      f.cd:SetText(text)
    end
  end
end

-- Touch ------------------------------------------------------------------------

function sw.Busy()
  local M, U = sw.M, sw.U
  if U.IsUnlocked and U.IsUnlocked() then return true end
  if M.gamepadBar and M.gamepadBar.active then return true end
  if M.barPicker and M.barPicker.Active and M.barPicker.Active() then return true end
  if M.spellbook and M.spellbook.shown then return true end
  local _, spell = pcall(CursorHasSpell)
  local _, item = pcall(CursorHasItem)
  return (spell or item) and true or false
end

function sw.InCombat()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

function sw.SlotOf(button)
  local round = sw.M.roundButtons
  if round and round.Slot then return round.Slot(button) end
  if button.uuiSlot then return button.uuiSlot end
  local ok, slot = pcall(ActionButton_GetPagedID, button)
  return ok and slot or nil
end

function sw.Down(button)
  if not sw.Enabled() or sw.Busy() then return end
  local x, y = sw.Cursor()
  local slot = sw.SlotOf(button)
  if not x or not slot then return end
  if not sw.Build() then return end
  sw.touch = { button = button, slot = slot, x = x, y = y, at = sw.Now() }
  sw.tracker:Show()
end

function sw.Reset()
  sw.touch = nil
  sw.Unfade()
  if sw.tracker then sw.tracker:Hide() end
  if sw.root then sw.root:Hide() end
end

-- Per frame while a finger is down on a spell button.
function sw.Step()
  local t = sw.touch
  if not t then sw.tracker:Hide() return end
  local now = sw.Now()
  local visible = t.button:IsVisible()
  if not visible or now - t.at > sw.timeout or sw.Busy() then
    sw.Reset()
    return
  end
  local x, y = sw.Cursor()
  if not x then return end
  if not t.side then
    local _, _, side = sw.Box(t.button)
    if not side then return end
    t.side = side
  end
  local ddx, ddy = x - t.x, y - t.y
  local far = (ddx * ddx + ddy * ddy) >= (t.side * sw.openShare) ^ 2
  if not t.open then
    if not far then return end
    if not sw.Open() then sw.Reset() return end
  end
  -- Only a finger over a slot picks it: a release anywhere else just closes.
  local dir, best
  local _, d
  for _, d in ipairs(sw.dirs) do
    local f = sw.slots[d]
    local hx, hy = x - f.cx, y - f.cy
    local dist = hx * hx + hy * hy
    if dist <= t.hit * t.hit and (not best or dist < best) then dir, best = d, dist end
  end
  -- Resting on a filled slot: a release then changes it.
  if dir ~= t.dir or not t.restX or math.abs(x - t.restX) > sw.holdSlack
     or math.abs(y - t.restY) > sw.holdSlack then
    t.restX, t.restY, t.restAt, t.change = x, y, now, nil
    sw.Light(dir)
  elseif dir and not t.change and now - t.restAt >= sw.holdTime and sw.Get(t.slot, dir)
     and not sw.InCombat() then
    t.change = true
    sw.label:SetText(sw.LabelFor(dir))
  end
  if now - (t.cdAt or 0) >= sw.cdPeriod then
    t.cdAt = now
    sw.Cooldowns()
  end
end

function sw.Pick(slot, dir)
  local book = sw.M.spellbook
  if not book or type(book.Pick) ~= "function" then return end
  if sw.InCombat() then
    local errors = sw.G("UIErrorsFrame")
    if errors then pcall(errors.AddMessage, errors, sw.M.L("SWIPE_SLOTS_COMBAT"), 1, 0.1, 0.1) end
    return
  end
  book:Pick({
    label = sw.M.L("SWIPE_SLOTS_" .. dir),
    swipe = {
      get = function() return sw.Get(slot, dir) end,
      set = function(name) sw.Set(slot, dir, name) end,
    },
  })
end

-- Release: OnMouseUp of the touched button, after ActionButton_OnSwipe.
function sw.Up(button)
  local t = sw.touch
  if not t or t.button ~= button then return end
  sw.Reset()
  if not t.open then return end
  -- An open ring never casts the touched button's own spell: a release the
  -- client takes for a tap uses its slot next (Hearthstone went off on the
  -- big slot with a same-frame check only, MuMu 2026-12-20).
  sw.swallowSlot, sw.swallowAt = t.slot, sw.Now()
  if not t.dir then return end
  local name = sw.Get(t.slot, t.dir)
  if not name or t.change then
    sw.Pick(t.slot, t.dir)
  else
    sw.M.CallGlobal("RunMacroText", "/cast " .. name)
  end
end

-- Hooks ------------------------------------------------------------------------

function sw.Hook(button)
  if not button or sw.hooked[button] or type(button.HookScript) ~= "function" then return end
  sw.hooked[button] = true
  pcall(button.HookScript, button, "OnMouseDown", function() sw.Down(button) end)
  pcall(button.HookScript, button, "OnMouseUp", function() sw.Up(button) end)
end

function sw.HookAll()
  local p, i
  for p = 1, table.getn(sw.prefixes) do
    for i = 1, sw.count do
      local b = sw.G(sw.prefixes[p] .. i)
      if b then sw.Hook(b) end
    end
  end
end

-- The client's own swipe use (pages 2-5) gives way while this is on.
function sw.WrapSwipe()
  local original = sw.G("ActionButton_OnSwipe")
  if type(original) ~= "function" or sw.nativeSwipe then return end
  sw.nativeSwipe = original
  ActionButton_OnSwipe = function(...)
    if sw.Enabled() then return end
    return original(...)
  end
end

function sw.WrapUseAction()
  local original = sw.G("UseAction")
  if type(original) ~= "function" or sw.nativeUse then return end
  sw.nativeUse = original
  UseAction = function(slot, a2, a3, a4)
    -- The touched button's own use while its slots are open, or once just
    -- after they closed: the client's release may come a frame later.
    local t = sw.touch
    if t and t.open and slot == t.slot then return end
    if sw.swallowSlot and slot == sw.swallowSlot and sw.Now() - sw.swallowAt <= sw.swallowTime then
      sw.swallowSlot = nil
      return
    end
    return original(slot, a2, a3, a4)
  end
end

sw.tracker = CreateFrame("Frame", nil, UIParent)
sw.tracker:Hide()
sw.tracker:SetScript("OnUpdate", sw.Step)

-- Buttons appear late (hudextra.lua builds 9-10 on demand): hooked on a slow
-- poll that stops once every one is.
sw.driver = CreateFrame("Frame", nil, UIParent)
sw.driver.wait = 0
sw.driver:RegisterEvent("PLAYER_ENTERING_WORLD")
sw.driver:RegisterEvent("SPELLS_CHANGED")
sw.driver:RegisterEvent("LEARNED_SPELL_IN_TAB")
sw.driver:SetScript("OnEvent", function()
  sw.bookDirty = true
end)
sw.driver:SetScript("OnUpdate", function()
  local now = sw.Now()
  if now < sw.driver.wait then return end
  sw.driver.wait = now + 1
  if not sw.G("ActionButton1") then return end
  sw.WrapSwipe()
  sw.WrapUseAction()
  sw.HookAll()
  local all = sw.hooked[sw.G("UnrealUIMobileActionButton10") or 0]
  if all then sw.driver:SetScript("OnUpdate", nil) end
end)
