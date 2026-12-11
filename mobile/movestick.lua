-- unrealUI :: mobile/movestick.lua
--
-- Mobile client: UnrealUI art for the left on-screen stick (character
-- movement). The right stick (camera) is hidden by mobile/cameratouch.lua.
--
-- LeftThumbstick is the client's own Thumbstick widget (documentation.json
-- widgets/Thumbstick, DOCUMENTED_NOT_RUNTIME_VERIFIED). User screenshots
-- 2026-11-30 showed:
--   * hiding its readable-path texture regions removed the ornate base art,
--     but a dotted ring and the run icon stayed;
--   * SetAlpha(0) on the stick hid nothing at all;
--   * SetCursorTexture draws the knob at the file's pixel size, no resizing.
-- So the stick keeps all touch and movement, and only loses its art:
--   * every texture on it, its children and LeftThumbstick* globals is hidden
--     (UnrealUI's own art is not on it, so no path test is needed), its
--     backdrop is cleared and its knob is set to the blank texture;
--   * UnrealUI draws its own base and knob on its own mouse-disabled frame
--     just above the stick, covering whatever the widget still draws itself,
--     placed from the stick's measured geometry rather than anchored to it
--     (.claude/reference/native-frames.md);
--   * the knob follows the stick's OnThumbstickMove (angle in degrees,
--     magnitude 0-1), which is wrapped, never replaced: the client's own
--     handler, when it has one, runs first with the arguments it was given.
-- User-confirmed 2026-11-30: a mouse-disabled plain Frame over the stick leaves
-- its touches alone (unlike a ScrollFrame,
-- mobile.uiparent_scrollframe_blocks_thumbstick).

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local stick = {}
M.moveStick = stick

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\"
stick.basePath = TEXTURES .. "joystick-base"
stick.thumbPath = TEXTURES .. "joystick-thumb"
stick.blankPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\clear"
-- Knob size and travel, as shares of the stick's width. The knob art is half
-- the base art (256 / 512). At full push the knob's centre reaches the base's
-- inner rim and the knob hangs over it, as in most mobile games (user
-- request 2026-12-01; was 0.22, knob kept inside).
stick.thumbShare = 0.65   -- 0.5 + 30% (user request 2026-11-30)
stick.travelShare = 0.33
-- The client widget is made this much larger (user request 2026-12-04). Its
-- documented knob follows the pointer clamped to the widget, so the widget's
-- rectangle is taken to be the touch area; not yet confirmed in game.
stick.sizeScale = 1.25
-- Edit Mode's scale of the stick and its page buttons.
stick.factor = 1
stick.anchorName = "UnrealUIMobileStickAnchor"

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- Five arguments: SetPoint needs them all (with two, the offsets were dropped
-- and the stick centred on the screen, user screenshot 2026-12-01).
local function Call(object, method, a, b, c, d, e)
  if not object or type(object[method]) ~= "function" then return false end
  local ok, r1, r2, r3, r4, r5 = pcall(object[method], object, a, b, c, d, e)
  if ok then return true, r1, r2, r3, r4, r5 end
  return false
end

-- The stick's centre and width in UIParent units.
local function Geometry(native)
  local _, x, y = Call(native, "GetCenter")
  local _, width = Call(native, "GetWidth")
  local _, scale = Call(native, "GetEffectiveScale")
  local _, uiScale = Call(UIParent, "GetEffectiveScale")
  if not x or not y or not width then return nil end
  local factor = 1
  if tonumber(scale) and tonumber(uiScale) and uiScale > 0 then
    factor = scale / uiScale
  end
  return x * factor, y * factor, width * factor, factor
end
-- Also used by mobile/camerastick.lua for the right stick.
stick.Measure = Geometry

-- Shared with mobile/pagebuttons.lua and mobile/petbar.lua, in UIParent
-- units: the stick's centre, the client's width times Edit Mode's scale (what
-- neighbouring buttons are sized from) and the enlarged width (what they stay clear of). nil before the
-- stick exists.
function stick.Geometry()
  if not stick.native then return nil end
  local x, y, width = Geometry(stick.native)
  if not x then return nil end
  return x, y, width / (stick.grown or 1), width
end

-- The client puts the stick's centre ~8% of the screen width from the left
-- edge, where notches and rounded corners clip it (user screenshot
-- 2026-12-01). Its centre moves to centreShare of the width and `lift` units
-- above the client's height. The touch area follows the widget
-- (mobile.thumbstick_reposition_follows_touch). Never moved in combat.
stick.centreShare = 0.12
stick.lift = 4   -- user request 2026-12-04

local function Locked()
  if type(InCombatLockdown) ~= "function" then return false end
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked and true or false
end

function stick.Editing()
  local U = UnrealUI
  return U and U.IsUnlocked and U.IsUnlocked() and true or false
end

-- The page buttons beyond the anchor (the stick's square at 100%): left,
-- right, bottom, top, for Edit Mode's handle and its magnet. None while free
-- mode's "Page buttons" is off (hudarc.lua): the handle is the stick alone.
function stick.Outline()
  local pages, width = M.pageButtons, stick.clientWidth
  if not pages or not pages.Reach or not width then return 0, 0, 0, 0 end
  if pages.Off and pages.Off() then return 0, 0, 0, 0 end
  local half = width * stick.sizeScale / 2
  local right, bottom, top = pages.Reach(width, half * 2)
  return 0, math.max(0, right - half), math.max(0, -bottom - half),
    math.max(0, top - half)
end

function stick.Rescale(factor)
  stick.factor = factor
  stick.Grow()
  if not stick.moving then stick.Place(0, 0) end
  local pages = M.pageButtons
  if pages then pages.settleUntil = GetTime() + pages.settle end
end

-- The stick and its page buttons rest on one anchor, moved and scaled in Edit
-- Mode (user request 2026-12-07). Its default is the place Position gave the
-- stick; registered once the profile is loaded and the stick's size is read.
function stick.Anchor(x, y)
  local U = UnrealUI
  if stick.anchor or not stick.clientWidth or not U or not U.db or
     type(U.RegisterMover) ~= "function" then
    return
  end
  local anchor = CreateFrame("Frame", stick.anchorName, UIParent)
  anchor:SetWidth(stick.clientWidth * stick.sizeScale)
  anchor:SetHeight(stick.clientWidth * stick.sizeScale)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  stick.anchor, stick.homeY = anchor, y
  U.RegisterMover("mobilestick", anchor, {
    label = M.L("HUD_STICK"),
    default = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = x, y = y },
    visible = function()
      return not (M.gamepadBar and M.gamepadBar.active)
    end,
    inputStrata = "HIGH",
    scalable = true,
    onScale = stick.Rescale,
    outline = stick.Outline,
    resettable = true,
  })
  -- Free mode's "Page buttons" here too (hudarc.lua owns it; greyed out
  -- outside free mode), and "Tap to keep spell page".
  if type(U.RegisterMoverPanel) == "function" then
    U.RegisterMoverPanel("mobilestick", {
      name = "UnrealUIMobileStickMoverSettings",
      width = 220 + U.MoverPanelPad() * 2,
      height = 118 + 44,
      build = stick.BuildPanel,
      title = function() return M.L("HUD_STICK") end,
    })
  end
end

function stick.BuildPanel(frame, contentTop)
  local U, arc = UnrealUI, M.hudArc
  local check = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileStickPages",
    text = M.L("HUD_PAGE_BUTTONS"),
    hint = M.L("HUD_PAGE_BUTTONS_HINT"), card = true,
    value = not (arc and arc.PagesOff and arc.PagesOff()),
    onChange = function(value)
      if arc and arc.SetPages then arc.SetPages(value) end
    end,
  })
  check.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop)
  -- Settings' "Tap to keep spell page" here too (pagebuttons.lua owns it;
  -- user request 2026-12-07): its page 1 button sits beside the stick.
  local pages = M.pageButtons
  local tap = U.CreateCheckbox(frame, {
    name = "UnrealUIMobileStickPageTap",
    text = M.L("SET_SPELL_PAGE_TAP"),
    hint = M.L("SET_SPELL_PAGE_TAP_HINT"), card = true,
    value = pages and pages.TapMode and pages.TapMode() or false,
    onChange = function(value)
      if pages and pages.SetTapMode then pages.SetTapMode(value) end
    end,
  })
  tap.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop - 24)
  -- Page 5 and page 6 buttons, each on its own (pagebuttons.lua; user
  -- request 2026-12-09).
  local widgets, extra = { check, tap }, {}
  local e
  for e = 1, 2 do
    local page = 4 + e
    local box = U.CreateCheckbox(frame, {
      name = "UnrealUIMobileStickPage" .. page,
      text = string.format(M.L("HUD_PAGE_N_BUTTON"), page),
      hint = string.format(M.L("HUD_PAGE_N_BUTTON_HINT"), page), card = true,
      value = pages and pages.ExtraOn and pages.ExtraOn(page) or false,
      onChange = function(value)
        if pages and pages.SetExtra then pages.SetExtra(page, value) end
      end,
    })
    box.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop - 24 * (e + 1))
    box.page = page
    extra[e] = box
    table.insert(widgets, box)
  end
  -- Turns the whole arc around the stick (pagebuttons.lua pages.Turn).
  local turn   -- declared first: its onChange snaps it
  turn = U.CreateSlider(frame, {
    name = "UnrealUIMobileStickPageAngle",
    text = M.L("HUD_PAGE_ANGLE"),
    width = 220, boxWidth = 60,
    min = pages and pages.turnMin or -60, max = pages and pages.turnMax or 60, step = 1,
    value = pages and pages.Turn and pages.Turn() or 0,
    onInput = function(value)
      if pages and pages.SetTurn then pages.SetTurn(value, true) end
    end,
    onChange = function(value)
      if not (pages and pages.SetTurn) then return end
      -- Snaps back to the furthest turn that keeps every button on screen.
      local fitted = pages.SetTurn(value)
      if fitted ~= value and turn then turn.SetValue(fitted) end
    end,
    -- A drag that ends without onChange drops its preview.
    onInputEnd = function()
      if pages and pages.previewTurn then
        pages.previewTurn = nil
        pages.settleUntil = GetTime() + pages.settle
      end
    end,
  })
  turn.SetPoint("TOPLEFT", frame, "TOPLEFT", U.MoverPanelPad(), contentTop - 24 * 4 - 18)
  table.insert(widgets, turn)
  return widgets, function()
    local shown = not (arc and arc.PagesOff and arc.PagesOff())
    check.SetValue(shown)
    if check.SetEnabled then check.SetEnabled(arc and arc.Free and arc.Free() and true or false) end
    tap.SetValue(pages and pages.TapMode and pages.TapMode() or false)
    if tap.SetEnabled then tap.SetEnabled(shown) end
    local n
    for n = 1, table.getn(extra) do
      extra[n].SetValue(pages and pages.ExtraOn and pages.ExtraOn(extra[n].page) or false)
      if extra[n].SetEnabled then extra[n].SetEnabled(shown) end
    end
    turn.SetValue(pages and pages.Turn and pages.Turn() or 0)
    if turn.SetEnabled then turn.SetEnabled(shown) end
  end
end

-- Keeps the client's stick on the anchor.
function stick.Bind()
  local native = stick.native
  local _, count = Call(native, "GetNumPoints")
  if count == 1 then
    local _, _, rel = Call(native, "GetPoint", 1)
    if type(rel) ~= "string" then
      local _, name = Call(rel, "GetName")
      rel = name
    end
    if rel == stick.anchorName then return end
  end
  Call(native, "ClearAllPoints")
  Call(native, "SetPoint", "CENTER", stick.anchor, "CENTER", 0, 0)
end

function stick.Position()
  local native = stick.native
  if not native or Locked() then return end
  if stick.anchor then
    stick.Bind()
    return
  end
  local x, y, _, factor = Geometry(native)
  local _, uiWidth = Call(UIParent, "GetWidth")
  uiWidth = tonumber(uiWidth)
  if not x or not uiWidth or not factor or factor <= 0 then return end
  local want = uiWidth * stick.centreShare
  -- Heights are kept in the stick's own units, which a UI scale change leaves
  -- alone. Any height but the lifted one is the client's and is lifted once.
  local own = y / factor
  local lifted = stick.liftedY and math.abs(own - stick.liftedY) * factor < 0.5
  if not lifted or math.abs(x - want) >= 0.5 then
    if not lifted then stick.liftedY = own + stick.lift / factor end
    Call(native, "ClearAllPoints")
    Call(native, "SetPoint", "CENTER", UIParent, "BOTTOMLEFT", want / factor,
      stick.liftedY)
  end
  stick.Anchor(want, stick.liftedY * factor)
end

-- Resizes the client widget around its centre. The size set is read back and
-- remembered, so it is never multiplied twice; any other width is the client's
-- own and is enlarged again. Never resized in combat.
function stick.Grow()
  local native = stick.native
  if not native or Locked() then return end
  local _, width = Call(native, "GetWidth")
  local _, height = Call(native, "GetHeight")
  width, height = tonumber(width), tonumber(height)
  if not width or not height or width <= 0 or height <= 0 then return end
  if not stick.grownWidth or math.abs(width - stick.grownWidth) >= 0.5 then
    stick.ownWidth, stick.ownHeight = width, height
    local _, _, _, factor = Geometry(native)
    if factor then stick.clientWidth = width * factor end
  end
  local scale = stick.sizeScale * stick.factor
  if math.abs(width - stick.ownWidth * scale) < 0.5 then return end
  Call(native, "SetWidth", stick.ownWidth * scale)
  Call(native, "SetHeight", stick.ownHeight * scale)
  local _, now = Call(native, "GetWidth")
  stick.grownWidth = tonumber(now) or width
  stick.grown = stick.grownWidth / (stick.ownWidth * stick.factor)
end

-- Places the art on the stick and the knob at (angle, magnitude).
function stick.Place(angle, magnitude)
  local art = stick.art
  if not art then return end
  local x, y, width = Geometry(stick.native)
  if x then
    art:ClearAllPoints()
    art:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    art:SetWidth(width)
    art:SetHeight(width)
    stick.knob:SetWidth(width * stick.thumbShare)
    stick.knob:SetHeight(width * stick.thumbShare)
    stick.width = width
  end
  local radius = (stick.width or 0) * stick.travelShare * (tonumber(magnitude) or 0)
  local rad = math.rad(tonumber(angle) or 0)
  -- The angle is a compass bearing: 0 = up, growing clockwise. Read as a
  -- maths angle (cos, sin) the knob sat mirrored through the centre from a
  -- top-left finger, and negating both axes still left it wrong (user
  -- screenshots 2026-11-30); only the compass reading fits both.
  stick.knob:ClearAllPoints()
  stick.knob:SetPoint("CENTER", art, "CENTER",
    radius * math.sin(rad), radius * math.cos(rad))
end

-- The named global for a walked region, or the region itself when it has none:
-- a walked region is a fresh wrapper that may lack writers
-- (widgets.region_walk_wrapper_lacks_setters).
local function Writable(region)
  local ok, name = Call(region, "GetName")
  if ok and type(name) == "string" and name ~= "" then
    local object = Global(name)
    if object then return object end
  end
  return region
end

local function HideTexture(object)
  Call(object, "SetTexture", stick.blankPath)
  Call(object, "SetAlpha", 0)
  Call(object, "Hide")
end

-- Hides every texture region of `owner` and of its children, at any depth
-- (the run icon survived a one-level walk). Bounded: a stick has few children.
local function StripTextures(owner, depth)
  if not owner or type(owner.GetRegions) ~= "function" then return end
  depth = depth or 0
  local regions = { owner:GetRegions() }
  local i
  for i = 1, table.getn(regions) do
    local _, kind = Call(regions[i], "GetObjectType")
    if kind == "Texture" then HideTexture(Writable(regions[i])) end
  end
  if depth >= 4 or type(owner.GetChildren) ~= "function" then return end
  local children = { owner:GetChildren() }
  for i = 1, table.getn(children) do
    StripTextures(children[i], depth + 1)
  end
end

-- Login frame times, saved as UnrealUIDiagDB.mobileLogin for the first
-- 30 s of every load: frames of 100 ms or more, and the frame each marked
-- step ran in. No clock advances inside a frame here, so a step's cost shows
-- as the length of the frame after its mark.
local login = { version = 1, frames = 0, long = {}, marks = {} }
M.loginTrace = login

function M.LoginMark(what)
  if table.getn(login.marks) < 20 then
    table.insert(login.marks, { frame = login.frames, what = what })
  end
end

-- Thumbstick* globals, from ONE walk of the global table shared by both
-- sticks (it ran once per stick). The cheap plain find goes first: type()
-- is a client Lua wrapper here (lua.type_is_client_lua_wrapper).
local function ThumbstickGlobals()
  if stick.globals then return stick.globals end
  local found, count = {}, 0
  local globals = _G or getfenv(0)
  if type(globals) == "table" then
    local name, value
    for name, value in pairs(globals) do
      count = count + 1
      if type(name) == "string" and
         string.find(name, "Thumbstick", 1, true) and
         type(value) == "table" then
        table.insert(found, { name = name, value = value })
      end
    end
  end
  stick.globals = found
  login.globals = count
  M.LoginMark("global walk")
  return found
end

-- The stick's own art, its children's, and anything named <prefix>*.
-- Child frames stay shown and keep their input; only textures are hidden.
local function StripNative(native, prefix)
  Call(native, "SetBackdrop", nil)
  Call(native, "SetCursorTexture", stick.blankPath)
  StripTextures(native)

  local list = ThumbstickGlobals()
  local pattern = "^" .. prefix
  local i
  for i = 1, table.getn(list) do
    local name, value = list[i].name, list[i].value
    if name ~= prefix and string.find(name, pattern) then
      local _, kind = Call(value, "GetObjectType")
      if kind == "Texture" then
        HideTexture(value)
      elseif kind then
        StripTextures(value)
      end
    end
  end
  M.LoginMark("strip " .. prefix)
end
-- Also used by mobile/cameratouch.lua to blank the hidden right stick.
stick.StripNative = StripNative

-- OnThumbstickMove arrives as (self, angle, magnitude), (angle, magnitude) or
-- through arg1 / arg2, like any handler on this client (core/init.lua).
local function MoveArgs(a, b, c)
  if type(a) == "number" then return a, b end
  if type(b) == "number" then return b, c end
  return Global("arg1"), Global("arg2")
end

-- The client's LeftThumbstickTapBadge (a Frame on the stick showing
-- Interface\Icons\Ability_Rogue_Sprint, found by a frame scan read through
-- adb 2026-11-30) is created at the first touch, after the strip above has
-- run, so it is hidden on every move and every Sync. The frame stays shown and
-- keeps any input; only its alpha and textures go. `name`: another stick's
-- badge (mobile/camerastick.lua).
function stick.HideBadge(name)
  local badge = Global(name or "LeftThumbstickTapBadge")
  if not badge then return end
  Call(badge, "SetAlpha", 0)
  StripTextures(badge)
end

function stick.Apply()
  if stick.applied then return true end
  local native = Global("LeftThumbstick")
  if not native then return false end
  stick.applied = true
  stick.native = native

  local art = CreateFrame("Frame", "UnrealUIMobileMoveStick", UIParent)
  art:EnableMouse(false)
  local _, strata = Call(native, "GetFrameStrata")
  local _, level = Call(native, "GetFrameLevel")
  if strata then art:SetFrameStrata(strata) end
  -- Above the stick and its children (the tap badge sits at level 1).
  art:SetFrameLevel((tonumber(level) or 1) + 20)
  local base = art:CreateTexture(nil, "BACKGROUND")
  base:SetTexture(stick.basePath)
  base:SetAllPoints(art)
  local knob = art:CreateTexture(nil, "ARTWORK")
  knob:SetTexture(stick.thumbPath)
  stick.art, stick.base, stick.knob = art, base, knob

  StripNative(native, "LeftThumbstick")
  local _, original = Call(native, "GetScript", "OnThumbstickMove")
  stick.hooked = Call(native, "SetScript", "OnThumbstickMove", function(a, b, c, d, e)
    if original then original(a, b, c, d, e) end
    -- The client's handler may set its run icon as the knob again; keep the
    -- native knob blank.
    Call(native, "SetCursorTexture", stick.blankPath)
    stick.HideBadge()
    local angle, magnitude = MoveArgs(a, b, c)
    stick.moving = (tonumber(magnitude) or 0) > 0
    stick.Place(angle, magnitude)
  end)

  stick.Position()
  stick.Grow()
  stick.Place(0, 0)
  stick.HideStatusIcons()
  return true
end

-- The client's latency bars and voice (speaker) icon below the stick (frame
-- and texture names from the mobileStickScan frame scan). Hiding them on each
-- Sync made them blink: the client shows them again (user report 2026-12-04).
-- So each frame is moved once under a hidden parent, where its own Show draws
-- nothing, and its textures are blanked as well.
stick.statusIcons = {
  { frame = "MainMenuBarPerformanceBarFrame",
    textures = { "MainMenuBarPerformanceBar", "MainMenuBarPerformanceBarBorder" } },
  { frame = "VoiceTransmitFrame",
    textures = { "VoiceTransmitIcon", "VoiceTransmitBorder" } },
}

function stick.HideStatusIcons()
  local i, j
  for i = 1, table.getn(stick.statusIcons) do
    local icon = stick.statusIcons[i]
    local frame = not icon.done and Global(icon.frame)
    if frame then
      if not stick.stash then
        stick.stash = CreateFrame("Frame", nil, UIParent)
        stick.stash:Hide()
      end
      icon.done = Call(frame, "SetParent", stick.stash)
      Call(frame, "Hide")
      for j = 1, table.getn(icon.textures) do
        local texture = Global(icon.textures[j])
        if texture then HideTexture(texture) end
      end
    end
  end
end

-- The client shows its stick again when a keyboard shortcut ends the pad's
-- turn; mobile/gamepadbar.lua holds it hidden while its pad HUD stays. `show`
-- puts back a stick hidden here (not wanted when the pad is back in use: the
-- client hides it then).
function stick.Suppress(on, show)
  local native = stick.native
  if not native then return end
  if on then
    local _, shown = Call(native, "IsShown")
    if not shown or shown == 0 then return end
    stick.suppressed = true
    Call(native, "Hide")
  else
    if not stick.suppressed then return end
    stick.suppressed = nil
    if show then Call(native, "Show") end
  end
  stick.Sync()
end

-- In Edit Mode a finger on the stick drags its anchor, not the character.
stick.editing = false
function stick.EditMouse()
  local editing = stick.Editing()
  if not stick.native or editing == stick.editing or Locked() then return end
  stick.editing = editing
  Call(stick.native, "EnableMouse", not editing)
end

-- Between touches: follow the stick's visibility and any change of its place
-- or size (layout, UI scale) while the knob rests.
function stick.Sync()
  local native, art = stick.native, stick.art
  if not native or not art then return end
  local _, visible = Call(native, "IsVisible")
  if visible then art:Show() else art:Hide() end
  stick.HideBadge()
  stick.HideStatusIcons()
  if visible and not stick.moving then
    stick.Position()
    stick.Grow()
    stick.Place(0, 0)
  end
end

-- PLAYER_LOGIN / PLAYER_ENTERING_WORLD are EXISTENCE_ONLY on this client (see
-- core/init.lua), so the timer on the same frame is the fallback. Once the
-- art exists the timer keeps running at a quarter second for stick.Sync.
local driver = CreateFrame("Frame", nil, UIParent)
local waited = 0
local lastTick

driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function()
  if stick.Apply() then driver:UnregisterAllEvents() end
end)
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if lastTick then waited = waited + (now - lastTick) end
  if not login.done then
    login.frames = login.frames + 1
    if lastTick and lastTick > 0 and now - lastTick >= 0.1 and
       table.getn(login.long) < 60 then
      table.insert(login.long, { frame = login.frames, t = now,
        ms = math.floor((now - lastTick) * 1000 + 0.5) })
    end
    if not login.started and now > 0 then login.started = now end
    if login.started and now - login.started >= 30 then login.done = true end
    if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
    UnrealUIDiagDB.mobileLogin = login
  end
  lastTick = now
  stick.EditMouse()
  -- Every frame in Edit Mode, so the art follows a drag.
  if waited < 0.25 and not stick.editing then return end
  waited = 0
  if stick.Apply() then stick.Sync() end
end)
