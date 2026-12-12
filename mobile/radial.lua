-- unrealUI :: mobile/radial.lua
--
-- Mobile client: what the radial wheel (core/radial.lua) opens, and its
-- controller input.
--
-- Each segment is one of the Quick Menu's Game Menu entries
-- (quickmicrobar.lua, micro.list), so a window opens exactly as from that tab
-- and is drawn "down" while it is shown. Touch: the Game Menu tab's "Radial
-- menu" entry (also placeable on the HUD); a tap on a segment runs it, a tap
-- outside the wheel or on its middle closes it. Controller: Start held
-- (gamepadbar.lua) opens it, the left stick moves the focus, A runs it, B goes
-- back, LB / RB turn the page, Y opens the emotes, X sits (R.Handle). With
-- the "Hold, release to use" option, letting go of Start runs the focused
-- segment (R.Release).
--
-- The strings are core/radiallocale.lua's, copied into the mobile catalogue.

if not UnrealUIMobile or not UnrealUI then return end

local M = UnrealUIMobile
local U = UnrealUI
local R = U.Radial
if not R or not U.radialStrings then return end

local code, entries
for code, entries in pairs(U.radialStrings) do
  M.AddStrings(code, entries)
end

M.AddStrings("enUS", { RADIAL = "Radial menu" })
M.AddStrings("frFR", { RADIAL = "Menu radial" })
M.AddStrings("ruRU", { RADIAL = "Радиальное меню" })
M.AddStrings("zhCN", { RADIAL = "轮盘菜单" })

local function Micro(label)
  local qa = M.quickActions
  local micro = qa and qa.micro
  if not micro or not micro.list then return nil end
  local n
  for n = 1, table.getn(micro.list) do
    if micro.list[n].label == label then return micro.list[n], micro end
  end
  return nil
end

local function Entry(text, family, label)
  return {
    label = text,
    family = family,
    available = function()
      local entry, micro = Micro(label)
      return entry ~= nil and micro.Available(entry)
    end,
    run = function()
      local entry, micro = Micro(label)
      if entry then micro.Open(entry) end
    end,
    open = function()
      local entry = Micro(label)
      local window = entry and entry.window and U.G(entry.window)
      if not window or type(window.IsShown) ~= "function" then return false end
      local ok, shown = pcall(window.IsShown, window)
      return ok and shown and shown ~= 0 and true or false
    end,
  }
end

local function InGuild()
  local fn = U.G("IsInGuild") -- DOCUMENTED_NOT_RUNTIME_VERIFIED
  return type(fn) ~= "function" or fn()
end

-- Honor: the Character window's own page (mobile/characterpages.lua), else
-- the client's Character window on HonorFrame, as the Honor tab does.
local function OpenHonor()
  local ch = M.character
  if not ch then return end
  if ch:Open() and ch.PageFor("honor") then
    ch.page = "honor"
    ch.dirty = true
    pcall(ch.Refresh, ch)
    return
  end
  if U.G("HonorFrame") then ch:OpenNative("HonorFrame") end
end

local function HonorShown()
  local ch = M.character
  if ch and ch.shown and ch.page == "honor" then return true end
  local frame = U.G("HonorFrame")
  if not frame or type(frame.IsVisible) ~= "function" then return false end
  local ok, shown = pcall(frame.IsVisible, frame)
  return ok and shown and shown ~= 0 and true or false
end

-- Game Menu: latency / frame rate tooltip while the controller's focus is on
-- it (a tap runs it at once). Character does not also open the bags here, as
-- Forever's does: both are fullscreen windows on mobile.
local menu = Entry("RADIAL_MENU", "gamemenu", "MAIN_MENU")
menu.tooltip = R.PerfLines

R.Define({
  bags = Entry("RADIAL_BAGS", "bags", "BAGS"),
  professions = Entry("RADIAL_PROFESSIONS", "professions", "PROFESSIONS"),
  character = Entry("RADIAL_CHARACTER", "character", "CHARACTER"),
  talents = Entry("RADIAL_TALENTS", "talents", "TALENTS"),
  quests = Entry("RADIAL_QUESTS", "quests", "QUEST_LOG"),
  chat = {
    label = "RADIAL_CHAT", family = "chat",
    available = function() return type(U.G("ChatFrame_OpenChat")) == "function" end,
    run = function() U.G("ChatFrame_OpenChat")("") end,
  },
  menu = menu,
  spellbook = Entry("RADIAL_SPELLBOOK", "spellbook", "SPELLBOOK"),
  finder = Entry("RADIAL_FINDER", "groupfinder", "GROUP_FINDER"),
  social = Entry("RADIAL_SOCIAL", "social", "SOCIAL"),
  map = Entry("RADIAL_MAP", "worldmap", "WORLD_MAP"),
  -- The Social window's Guild tab (mobile/social.lua), greyed out outside a guild.
  guild = {
    label = "RADIAL_GUILD", family = "communities",
    disabledText = "RADIAL_NO_GUILD",
    available = function() return M.social ~= nil end,
    enabled = InGuild,
    run = function() M.social.Toggle("guild") end,
    open = function()
      local so = M.social
      return so ~= nil and so.shown and so.tab == "guild" or false
    end,
  },
  pvp = {
    label = "RADIAL_PVP", family = "pvp",
    available = function()
      local ch = M.character
      return ch ~= nil and (ch.PageFor("honor") ~= nil
        or (U.G("HonorFrame") ~= nil and type(U.G("ToggleCharacter")) == "function"))
    end,
    run = OpenHonor,
    open = HonorShown,
  },
  -- OPie's Quest Items ring: a page of the usable quest items in the bags.
  questitems = R.QuestItemsEntry(),
  -- OPie's Hearthstones and Travel ring: travel items and teleport spells.
  travel = R.TravelEntry(),
})

-- A controller is the input in use while the pad bar is bound and active.
function R.Pad()
  local bar = M.gamepadBar
  return bar ~= nil and bar.bound and bar.active and true or false
end

-- The pad bar's button art, in the controller's own glyph set (the bar loads
-- after this file).
function R.PadGlyph(tex, id)
  M.gamepadBar.Glyph(tex, id)
end

-- "3 taps to open" (user request 2026-12-10). The game world gets no mouse
-- scripts, so taps are read from the cursor, which follows the finger
-- (mobile/cameratouch.lua): a move after a rest is a new touch, further travel
-- makes it a drag. Taps on a frame (buttons, sticks, windows) do not count,
-- nor any tap on an open interface (TT.OnInterface): a window's bare parts
-- take no mouse, so the frame under the finger alone does not tell.
-- A tap on the very pixel the cursor is already on does not move it (a mouse
-- on an emulator), and the world reports no press (MuMu 2026-12-10: no
-- WorldFrame mouse script, no IsMouseButtonDown). So a tiny frame rests under
-- the cursor on the world and takes that tap's OnMouseDown; a tap anywhere
-- else misses it and reaches the world as usual.
local TT = {
  taps = 3,
  gap = 0.6,      -- longest time from one tap to the next
  still = 0.08,   -- a cursor move after this long at rest is a new touch
  slop = 24,      -- more travel than this within one touch is a drag
  radius = 150,   -- the three taps stay this close to the first
  rest = 0.1,     -- seconds before the hover is trusted to name the target
  spot = 2,       -- side of the frame that catches a tap on the same point
  catchName = "UnrealUIRadialTapCatch",
  count = 0,
}
M.radialTap = TT

function TT.Enabled()
  return R.Option("tripleTap") and true or false
end

local function Far(x, y, fromX, fromY, limit)
  local dx, dy = x - fromX, y - fromY
  return dx * dx + dy * dy > limit * limit
end

-- A unit nameplate: a nameless ("" name) Button on the world frame (MuMu
-- 2026-12-10).
function TT.IsPlate(focus)
  local ok, parent = pcall(focus.GetParent, focus)
  if not ok or not parent or type(parent.GetName) ~= "function" then return false end
  local named, name = pcall(parent.GetName, parent)
  return named and name == "WorldFrame" or false
end

-- Only the game world: no frame, the world frame or a nameplate under the
-- finger.
function TT.OnWorld()
  if U.IsUnlocked and U.IsUnlocked() then return false end
  if type(GetMouseFocus) ~= "function" then return true end
  local ok, focus = pcall(GetMouseFocus)
  if not ok or not focus then return true end
  if type(focus.GetName) ~= "function" then return false end
  local named, name = pcall(focus.GetName, focus)
  if named and (not name or name == "") then return TT.IsPlate(focus) end
  return named and (name == "WorldFrame" or name == "UIParent"
    or name == TT.catchName) or false
end

-- Whether (x, y), in UIParent units, lies on an open interface. The Quick
-- Menu, the pad's Game Menu, the full chat (half width too: its game side
-- closes it) and the world map take the whole screen; windows and popups
-- their own rect (windowpad.lua).
function TT.OnInterface(x, y)
  local qa, menu, chat, map = M.quickActions, M.gamepadMenu, M.chat, M.mapWindow
  if (qa and qa.IsOpen()) or (menu and menu.open) or (chat and chat.full)
      or (map and map.IsOpen and map.IsOpen()) then
    return true
  end
  local wp = M.windowPad
  if not wp then return false end
  local ok, scale = pcall(UIParent.GetEffectiveScale, UIParent)
  scale = ok and tonumber(scale) or 1
  return wp.Covers(x * scale, y * scale)
end

function TT.Uncatch()
  if not TT.caught then return end
  TT.caught = false
  TT.catch:Hide()
end

function TT.Stop()
  TT.count, TT.pressed = 0, nil
  TT.driver:Hide()
  TT.Uncatch()
end

-- Asked at the touch-down: the tap that closes a window is still on it.
local function Count(x, y, now)
  if TT.OnInterface(x, y) then
    TT.count = 0
    TT.driver:Show()
    return
  end
  if TT.count == 0 or now - TT.tapAt > TT.gap
      or Far(x, y, TT.firstX, TT.firstY, TT.radius) then
    TT.count = 0
    TT.firstX, TT.firstY = x, y
  end
  TT.count = TT.count + 1
  TT.tapAt, TT.x, TT.y = now, x, y
  TT.driver:Show()
end

-- The tap the cursor cannot show: the same point again.
function TT.Press()
  local now = GetTime()
  if not TT.curX or (TT.movedAt and now - TT.movedAt < TT.still) then return end
  if not TT.Enabled() or R.IsOpen() then return end
  TT.movedAt, TT.pressed = now, true
  Count(TT.curX, TT.curY, now)
end

-- Under the resting cursor. A frame takes the mouse only where it is, so it
-- never covers more than that point.
function TT.Catch()
  if TT.caught then return end
  local f = TT.catch
  if not f then
    f = CreateFrame("Frame", TT.catchName, UIParent)
    f:SetWidth(TT.spot)
    f:SetHeight(TT.spot)
    f:SetFrameStrata("LOW") -- over a nameplate, under the HUD's buttons
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() TT.Press() end)
    TT.catch = f
  end
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", TT.curX, TT.curY)
  f:Show()
  TT.caught = true
end

function TT.Move(x, y, now)
  local last = TT.movedAt
  TT.movedAt, TT.curX, TT.curY = now, x, y
  TT.Uncatch()
  if last and now - last < TT.still then
    if TT.pressed then
      -- The catcher saw this touch first; the cursor says where it is.
      TT.pressed, TT.x, TT.y = nil, x, y
    elseif TT.count > 0 and Far(x, y, TT.x, TT.y, TT.slop) then
      TT.count = 0 -- a drag
    end
    return
  end
  TT.pressed = nil
  -- The option is read once per touch, not on every move of a drag.
  if not TT.Enabled() then
    TT.Stop()
  elseif R.IsOpen() then
    -- Not counted; the driver puts the catcher back once the wheel is closed.
    TT.count = 0
    TT.driver:Show()
  else
    Count(x, y, now)
  end
end

-- Runs from a touch until the cursor has rested and no taps are pending.
TT.driver = CreateFrame("Frame", nil, UIParent)
TT.driver:Hide()
TT.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - TT.movedAt < TT.rest then return end
  local world = not R.IsOpen() and TT.OnWorld()
  if TT.count > 0 then
    if not world then
      TT.count = 0
    elseif TT.count >= TT.taps then
      TT.Stop()
      -- A window may have opened since the last tap.
      if not TT.OnInterface(TT.x, TT.y) then R.Open() end
      return
    elseif now - TT.tapAt > TT.gap then
      TT.count = 0
    end
  end
  if world then TT.Catch() end
  if TT.count == 0 then TT.driver:Hide() end
end)

if M.cameraTouch then M.cameraTouch.onCursorMove = TT.Move end

-- gamepadbar.lua hands every press here while the wheel is open.
M.radialPad = {
  Active = R.IsOpen,
  Handle = R.Handle,
  Open = R.Open,
  Close = R.Close,
  Release = R.Release,
}

-- Left stick (user request 2026-12-12). No stick value reaches Lua (call
-- trace, MuMu 2026-12-12): with the wheel on Escape's list (R.EscapeCloses)
-- the client's pad cursor runs over it and steps natively from button to
-- button, in 4 directions only (the stick's larger axis: 20 and 40 degrees
-- both step right), at once on a new direction and every ~0.15 s while held.
-- (GamepadCursor_OnStick, the client's analog stick handler, gets the right
-- stick only.) The wheel keeps the cursor on a hidden hub button with one
-- hidden button right, up, left and down of it: a push lands on one, which
-- names the direction, and the cursor goes back to the hub.
-- Diagonals (user request): turning while held from one direction to the next
-- crosses their 45 degree line, which lights the segment between them; held
-- there, it stays. In a spin (a second turn the same way, the last direction
-- held under SP.spin) the light goes on to the new direction's own segment
-- half that time later, so a turn lights every segment.
local SP = {
  radius = 28,      -- ring buttons, from the disc's centre: nearer than anything
  size = 10,
  hubName = "UnrealUIRadialStickHub",
  ringName = "UnrealUIRadialStick",
  dirs = { 1, 3, 5, 7 }, -- right, up, left, down (segment slots)
  dpadGap = 0.1,    -- a cursor step this soon after a D-pad press is the D-pad's
  releaseGap = 0.45, -- no step for this long: the stick was let go
  spin = 1.0,
  ring = {},
  slotOf = {},
}
M.radialStick = SP

function SP.Button(name, x, y)
  local b = CreateFrame("Button", name, R.root)
  b:SetWidth(SP.size)
  b:SetHeight(SP.size)
  b:SetPoint("CENTER", R.root, "CENTER", x, y + R.discY)
  b:SetFrameLevel(R.root:GetFrameLevel() + 20)
  b:EnableMouse(true)
  b:Hide()
  return b
end

function SP.Build()
  if SP.hub then return true end
  if not R.root then return false end
  SP.hub = SP.Button(SP.hubName, 0, 0)
  local n
  for n = 1, table.getn(SP.dirs) do
    local slot = SP.dirs[n]
    local angle = R.Angle(slot)
    local b = SP.Button(SP.ringName .. slot, SP.radius * math.cos(angle),
      SP.radius * math.sin(angle))
    SP.ring[n] = b
    SP.slotOf[b] = slot
  end
  -- A child of the wheel: runs only while it is shown.
  SP.driver = CreateFrame("Frame", nil, R.root)
  SP.driver:SetScript("OnUpdate", SP.Update)
  return true
end

-- Shown only while the pad drives: hidden buttons are skipped by the cursor,
-- and touch taps reach the hub under them. The segments and the wheel's hub
-- leave the cursor's path meanwhile (no mouse), so a push from the hub can
-- only land on the ring.
function SP.Show(on)
  SP.on = on
  SP.dir, SP.atHub = nil, nil
  local method = on and "Show" or "Hide"
  SP.hub[method](SP.hub)
  SP.Ring(on)
  local n
  for n = 1, R.slots do
    local seg = R.seg[n]
    if seg then seg.btn:EnableMouse(not on) end
  end
  if R.hub then R.hub.btn:EnableMouse(not on) end
end

-- The client's cursor box drew a glow on the hidden hub (MuMu 2026-12-12):
-- kept transparent while the ring is up, given back when the wheel closes.
SP.boxes = { "GamepadCursorHighlight", "GamepadCursorHighlightHint" }

function SP.HideBoxes()
  local n
  for n = 1, table.getn(SP.boxes) do
    local box = U.G(SP.boxes[n])
    if box and box:GetAlpha() ~= 0 then
      box:SetAlpha(0)
      SP.boxHid = true
    end
  end
end

function SP.GiveBoxes()
  if not SP.boxHid then return end
  SP.boxHid = nil
  local n
  for n = 1, table.getn(SP.boxes) do
    local box = U.G(SP.boxes[n])
    if box then box:SetAlpha(1) end
  end
end

function SP.Ring(on)
  SP.ringOn = on
  local method = on and "Show" or "Hide"
  local n
  for n = 1, table.getn(SP.ring) do SP.ring[n][method](SP.ring[n]) end
end

-- One cursor step toward `dir` (a slot of SP.dirs) at `now`.
function SP.Step(dir, now)
  local held = SP.dir and now - SP.stepAt <= SP.releaseGap
  SP.stepAt = now
  if held and dir == SP.dir then return end
  local light = dir
  local sense = nil
  SP.nextAt = nil
  if held then
    local turn = math.mod(dir - SP.dir + R.slots, R.slots)
    if turn == 2 or turn == R.slots - 2 then
      -- Turned to the next direction: the segment between the two.
      sense = turn == 2 and 1 or -1
      light = math.mod(SP.dir - 1 + sense + R.slots, R.slots) + 1
      local took = now - SP.dirAt
      if sense == SP.sense and took < SP.spin then SP.nextAt = now + took / 2 end
    end
  end
  SP.sense = sense
  SP.dir, SP.dirAt = dir, now
  R.StickDir(light)
end

-- SetGamepadCursorFrame does not move the cursor on the wheel (MuMu
-- 2026-12-12, by name or frame). A cursor whose button hides falls back to
-- the hub, so the ring hides for a frame after each step.
function SP.Update()
  local on = R.Pad() and not R.closeT and not R.pickSlot and not R.RingOptionsShown()
  if on ~= SP.on then SP.Show(on) end
  if not on then
    SP.GiveBoxes()
    return
  end
  SP.HideBoxes()
  local now = GetTime()
  if type(UnrealUIDiagDB) == "table" and R.focus ~= SP.logFocus then -- TEMP
    SP.logFocus = R.focus
    if not SP.logged then
      SP.logged = true
      UnrealUIDiagDB.radialStick = {}
    end
    table.insert(UnrealUIDiagDB.radialStick, string.format("%.3f %s", now, tostring(R.focus)))
  end
  if SP.nextAt and now >= SP.nextAt then
    SP.nextAt = nil
    if now - SP.stepAt <= SP.releaseGap then R.StickDir(SP.dir) end
  end
  local get = U.G("GetGamepadCursorFrame")
  if type(get) ~= "function" then return end
  local ok, node = pcall(get)
  if not ok then return end
  if SP.away then
    -- Hidden last frame to send the cursor home: back on screen.
    SP.away:Show()
    SP.away = nil
  end
  if not SP.ringOn then
    SP.Ring(true)
    return
  end
  if node == SP.hub then
    SP.atHub = true
    return
  end
  local dir = node and SP.slotOf[node]
  if dir then
    -- Only a step from the hub is the stick's: the cursor can also open on
    -- the ring by itself.
    if SP.atHub and now - (R.dpadAt or -1) > SP.dpadGap then SP.Step(dir, now) end
    SP.atHub = nil
    SP.Ring(false)
  elseif node and M.radialPad.Owns(node) then
    -- The cursor opens on one of the wheel's own buttons (a segment): hidden
    -- for a frame with the ring, it goes to the hub.
    SP.away = node
    node:Hide()
    SP.Ring(false)
  end
end

R.onOpen = function()
  SP.atHub = nil
  if SP.Build() then SP.Show(R.Pad()) end
end

R.onClose = function()
  SP.on = nil
  SP.GiveBoxes()
end

-- The wheel stays on Escape's list for the pad cursor (R.EscapeCloses), so the
-- client's B would close it outright. While a controller drives the open wheel
-- the client's close calls do nothing; the wheel's own B (R.Handle) goes back
-- one level. Its picker and ring options still close on the client's B.
-- The B that closes the wheel from its first page reaches the client right
-- after, with nothing left to close, and opened the Game Menu (MuMu
-- 2026-12-12): the same calls do nothing for SP.backGap after the wheel's B.
SP.keep = { "CloseSpecialWindows", "GamepadCursor_CloseLayer", "ToggleGameMenu" }
SP.kept = {}
SP.backGap = 0.3

function SP.Keeps()
  if R.padBackAt and GetTime() - R.padBackAt < SP.backGap then return true end
  return R.IsOpen() and R.Pad() and not R.pickSlot and not R.RingOptionsShown()
end

function SP.Keep(name)
  local old = getglobal(name)
  if type(old) ~= "function" or SP.kept[name] then return end
  SP.kept[name] = old
  setglobal(name, function(...)
    if SP.Keeps() then return 1 end
    return old(...)
  end)
end

local k
for k = 1, table.getn(SP.keep) do SP.Keep(SP.keep[k]) end

-- The client's pad cursor also walks the wheel's segment buttons, and the
-- pad glow (padglow.lua) followed it onto another segment than the wheel's
-- own D-pad focus (MuMu 2026-12-11). The wheel claims its frames, as the
-- dialogue windows do (dialogpad.lua), so only its own light shows.
function M.radialPad.Owns(node)
  local root = R.root
  local depth = 0
  while node and root and depth < 8 do
    -- Panels the client's cursor walks itself: its glow must show there.
    if node == R.picker or node == R.ringPanel then return false end
    if node == root then return true end
    local ok, parent = pcall(node.GetParent, node)
    node = ok and parent or nil
    depth = depth + 1
  end
  return false
end
M.radial = R
