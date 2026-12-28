-- unrealUI :: mobile/radial.lua
--
-- Mobile client: what the radial wheel (core/radial.lua) opens. Its controller
-- input is radialpad.lua's.
--
-- Each segment is one of the Quick Menu's Game Menu entries
-- (quickmicrobar.lua, micro.list), so a window opens exactly as from that tab
-- and is drawn "down" while it is shown. Touch: the Game Menu tab's "Radial
-- menu" entry (also placeable on the HUD); a tap on a segment runs it, a tap
-- outside the wheel or on its middle closes it.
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
  -- A page that zooms the minimap, as Forever's Tracking menu does.
  minimapzoom = R.MinimapZoomEntry(),
})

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

M.radial = R

function R.MenuHoldEnabled()
  local config = R.Config()
  if not config then return false end
  if config.menuHold == nil then
    config.menuHold = not config.hud and config.mobileEnabled ~= false
  end
  return config.menuHold and not config.hud
end

-- Place and size (Customize, "Move & size") -----------------------------------
--
-- The wheel dims the screen and takes its touches, so edit mode gets a picture
-- of it instead: an anchor of its own, shown by no other edit mode
-- (U.UnlockMover). The wheel opens where that anchor was left; its size is the
-- wheel's own "scale" option.

R.layoutId = "radialwheel"
local ML = {}

-- The anchor's centre below the wheel's frame centre, so that it covers the
-- header above the disc and the actions under it.
function ML.Shift()
  return (R.top - R.bottom) / 2
end

function ML.Art(frame, rect, y)
  local wheel = U.RadialArt.wheel
  local t = frame:CreateTexture(nil, "ARTWORK")
  t:SetWidth(rect[3])
  t:SetHeight(rect[4])
  t:SetPoint("CENTER", frame, "CENTER", 0, y)
  R.Sheet(frame, t, wheel, rect)
end

function R.RegisterLayout()
  if ML.frame then return true end
  if not U.db or type(U.RegisterMover) ~= "function" then return false end
  local shift = ML.Shift()
  local frame = CreateFrame("Frame", "UnrealUIRadialLayout", UIParent)
  frame:SetWidth(R.width)
  frame:SetHeight(R.top + R.bottom)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, shift)
  frame:SetFrameStrata("MEDIUM")
  frame:SetFrameLevel(40)
  frame:SetScale(R.FitScale())

  local dim = frame:CreateTexture(nil, "BACKGROUND")
  dim:SetAllPoints(UIParent)
  dim:SetTexture("Interface\\Buttons\\WHITE8X8")
  dim:SetVertexColor(0, 0, 0, R.dim)
  local rects = U.RadialArt.wheel.rects
  -- Where R.Build puts them: the disc, the plate under the header, the box the
  -- actions sit in.
  ML.Art(frame, rects.disc, R.discY - shift)
  ML.Art(frame, rects.top, R.height / 2 + 29 - rects.top[4] / 2 - shift)
  ML.Art(frame, rects.bottom, -R.height / 2 - 10 - shift)
  frame:Hide()
  ML.frame = frame

  U.RegisterMover(R.layoutId, frame, {
    label = R.Text("RADIAL"),
    default = { point = "CENTER", relativePoint = "CENTER", x = 0, y = shift },
    soloOnly = true,
    scalable = true,
    scaleMin = R.scaleMin,
    scaleMax = R.scaleMax,
    scaleStore = {
      get = function() return R.Option("scale") end,
      set = function(value) R.SetOption("scale", value) end,
    },
    resettable = true,
    resetScale = true,
  })
  return true
end

-- How far along UIParent, or the frame, a point's name lies (0, half, 1).
function ML.Share(point, low, high)
  if string.find(point, low) then return 0 end
  if string.find(point, high) then return 1 end
  return 0.5
end

-- The wheel's centre for R.Place, in UIParent units from its bottom left, kept
-- whole on the screen; nil where it was never moved. Worked out from the saved
-- point: the anchor is hidden, and need not have a rect.
function R.SavedPoint()
  local at = type(U.GetPosition) == "function" and U.GetPosition(R.layoutId)
  if not at or not at.point then return nil end
  local w, h = U.UILayoutWidth(), U.UILayoutHeight()
  local scale = R.baseScale or 1
  local point, relative = at.point, at.relativePoint or at.point
  local x = w * ML.Share(relative, "LEFT", "RIGHT") + scale *
    ((tonumber(at.x) or 0) + R.width * (0.5 - ML.Share(point, "LEFT", "RIGHT")))
  local y = h * ML.Share(relative, "BOTTOM", "TOP") + scale *
    ((tonumber(at.y) or 0) + (R.top + R.bottom) *
      (0.5 - ML.Share(point, "BOTTOM", "TOP")) - ML.Shift())
  x = R.Within(x, R.width / 2 * scale, w - R.width / 2 * scale)
  y = R.Within(y, R.bottom * scale, h - R.top * scale)
  return x, y
end

-- Edit mode closed: back to the Customize screen it was opened from. A frame
-- later, so the tap on "Save and exit" cannot land on the wheel.
function ML.Back()
  R.Customize()
end

function ML.Done()
  ML.frame:Hide()
  U.DeferOnce("radial.layout.done", ML.Back)
end

function ML.Edit()
  ML.frame:Show()
  if not U.UnlockMover(R.layoutId, ML.Done) then ML.frame:Hide() end
end

function R.OpenLayout()
  if not R.RegisterLayout() then return end
  U.SetMoverBaseScale(ML.frame, R.FitScale())
  -- At once, not through the closing animation (R.OnHide clears its state).
  R.EscapeCloses(false)
  R.root:Hide()
  U.DeferOnce("radial.layout.edit", ML.Edit)
end
