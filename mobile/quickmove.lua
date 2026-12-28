-- unrealUI :: mobile/quickmove.lua
--
-- Mobile client: moves a quick action shown on the HUD (user request
-- 2026-12-01). Holding its icon still starts, dragging moves it, a tap ends.
-- It was a double tap; a window button then had to wait out the second tap
-- before opening (user report 2026-12-01: the bag was slow to open).
--
-- The release that ends the hold runs nothing: a slot is disabled while it
-- moves, a HUD window button asks mv.Swallow. If the release reaches the
-- mover instead, it does not end the move (mv.held); a drag clears that too.
-- A moving touch sends no mouse event to any frame: the drag is read
-- from the cursor, which follows the finger (.claude-shared/mobile-client.md).
-- The client lays its HUD out again, so the place is checked with the slot's
-- art (quickactions.lua) and after its layout.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
local round = M.roundButtons
if not qa or not round then return end

local mv = {}
qa.mover = mv

mv.hold = qa.longPress or 0.5  -- seconds held still that start a move
mv.holdSlop = 12      -- finger travel that cancels a hold, UIParent units
mv.touchGap = 0.2     -- a move after this pause is a new touch
mv.maxJump = 120      -- and so is a longer jump, UIParent units
mv.tapGrace = 0.35    -- a click this soon after a move or the start is not a tap
mv.hooked, mv.own = {}, {}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Scale(frame)
  local ok, scale = pcall(frame.GetEffectiveScale, frame)
  scale = ok and tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  return scale
end

-- Screen size and cursor in UIParent units.
local function Screen()
  return (tonumber(UIParent:GetWidth()) or 1366) / Scale(UIParent), qa.ScreenHeight()
end

local function Cursor()
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not tonumber(x) or not tonumber(y) then return nil end
  local scale = Scale(UIParent)
  return x / scale, y / scale
end

local function Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.quickMove) ~= "table" then UnrealUIMobileDB.quickMove = {} end
  return UnrealUIMobileDB.quickMove
end

-- Centre at (x, y) UIParent units from the screen's bottom-left corner.
function mv.SetCentre(button, x, y)
  local r = Scale(button) / Scale(UIParent)
  x, y = x / r, y / r
  if button:GetNumPoints() == 1 then
    local point, rel, relPoint, px, py = button:GetPoint(1)
    if point == "CENTER" and rel == UIParent and relPoint == "BOTTOMLEFT"
      and px and py and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
      return
    end
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

-- The player's place, as shares of the screen.
function mv.Apply(i, button)
  if mv.index == i then return end
  local at = Saved()[i]
  if type(at) ~= "table" or not tonumber(at.x) or not tonumber(at.y) then return end
  local w, h = Screen()
  mv.SetCentre(button, at.x * w, at.y * h)
end

-- Taking the icon off the HUD puts its place back to the client's.
function mv.Forget(i)
  Saved()[i] = nil
end

-- Hands a saved place over, in UIParent units from the bottom-left corner, and
-- forgets it (hudarc.lua: jump and target now move in Edit Mode).
function mv.Take(i)
  local at = Saved()[i]
  Saved()[i] = nil
  if type(at) ~= "table" or not tonumber(at.x) or not tonumber(at.y) then return nil end
  local w, h = Screen()
  return at.x * w, at.y * h
end

function mv.Build()
  if mv.frame then return end
  local frame = CreateFrame("Button", nil, UIParent)
  mv.frame = frame
  frame:Hide()
  frame:SetFrameStrata("FULLSCREEN")
  frame:SetAllPoints(UIParent)
  frame:EnableMouse(true)
  frame:SetScript("OnClick", mv.Tap)
  frame:SetScript("OnUpdate", mv.Step)
  mv.glow = frame:CreateTexture(nil, "ARTWORK")
  mv.glow:SetTexture(round.checkedPath)
  local bar = frame:CreateTexture(nil, "BORDER")
  bar:SetTexture("Interface\\Buttons\\WHITE8X8")
  bar:SetVertexColor(0, 0, 0, 0.7)
  local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  text:SetText(M.L("MOVE_HINT"))
  text:SetTextColor(qa.gold[1], qa.gold[2], qa.gold[3])
  text:SetPoint("TOP", UIParent, "TOP", 0, -110)
  bar:SetPoint("TOP", UIParent, "TOP", 0, -100)
  bar:SetWidth((tonumber(text:GetStringWidth()) or 300) + 48)
  bar:SetHeight(38)
end

-- "Lock HUD buttons" (settingsdata.lua): holding moves nothing.
function mv.Locked()
  return type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.hudLock == true
end

-- Read by unrealQuest for its quest tracker's own hold-to-move.
if UnrealUI then UnrealUI.IsMobileHudLocked = mv.Locked end

function mv.SetLocked(value)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  UnrealUIMobileDB.hudLock = value and true or nil
  if value then
    mv.press = nil
    mv.Finish()
  end
end

-- `i` is a slot number, or a Game Menu key with its own `button` (quickhud.lua).
function mv.Begin(i, button)
  button = button or Global("QuickActionsButton" .. i)
  if not button or mv.index or mv.Locked() then return end
  if type(InCombatLockdown) == "function" then
    local ok, locked = pcall(InCombatLockdown)
    if ok and locked and locked ~= 0 then return end
  end
  local x, y = button:GetCenter()
  if not x or not y then return end
  if qa.picker then qa.picker.Close() end
  qa.Close()
  mv.Build()
  local r = Scale(button) / Scale(UIParent)
  mv.index, mv.button = i, button
  mv.x, mv.y = x * r, y * r
  mv.startedAt = GetTime()
  mv.movedAt = nil
  mv.cursorX, mv.cursorY = Cursor()
  mv.cursorAt = GetTime()
  mv.fromX, mv.fromY, mv.baseX, mv.baseY = mv.cursorX, mv.cursorY, mv.x, mv.y
  local size = (tonumber(button:GetWidth()) or 68) * r * 1.15
  mv.glow:ClearAllPoints()
  mv.glow:SetPoint("CENTER", button, "CENTER", 0, 0)
  mv.glow:SetWidth(size)
  mv.glow:SetHeight(size)
  mv.frame:Show()
end

function mv.Save()
  local w, h = Screen()
  Saved()[mv.index] = { x = mv.x / w, y = mv.y / h }
end

function mv.Finish()
  if not mv.index then return end
  if mv.movedAt then mv.Save() end
  if mv.disabled then
    pcall(mv.disabled.Enable, mv.disabled)
    mv.disabled = nil
  end
  mv.index, mv.button, mv.held = nil, nil, nil
  mv.frame:Hide()
end

function mv.Tap()
  if mv.held then
    mv.held = nil
    return
  end
  local now = GetTime()
  if now - mv.startedAt < mv.tapGrace then return end
  if mv.movedAt and now - mv.movedAt < mv.tapGrace then return end
  mv.Finish()
end

function mv.Step()
  local button = mv.button
  if not button or not button:IsVisible() then
    mv.Finish()
    return
  end
  local now = GetTime()
  mv.glow:SetVertexColor(1, 1, 1, 0.65 + 0.35 * math.sin(now * 6))
  local x, y = Cursor()
  if x and (x ~= mv.cursorX or y ~= mv.cursorY) then
    local dx = x - (mv.cursorX or x)
    local dy = y - (mv.cursorY or y)
    local fresh = now - mv.cursorAt >= mv.touchGap
      or dx * dx + dy * dy > mv.maxJump * mv.maxJump
    mv.cursorX, mv.cursorY, mv.cursorAt = x, y, now
    if fresh or not mv.fromX then
      mv.fromX, mv.fromY, mv.baseX, mv.baseY = x, y, mv.x, mv.y
    else
      local w, h = Screen()
      mv.x = math.max(24, math.min(w - 24, mv.baseX + x - mv.fromX))
      mv.y = math.max(24, math.min(h - 24, mv.baseY + y - mv.fromY))
      mv.movedAt = now
      mv.held = nil
    end
  end
  mv.SetCentre(button, mv.x, mv.y)
end

-- Whether the player moved it.
function mv.Moved(i)
  return type(Saved()[i]) == "table"
end

-- A click on the icon being moved is the release that ended the hold.
function mv.Swallow(i)
  return mv.index ~= nil and mv.index == i
end

-- Last hold on an icon, for /dump UnrealUIDiagDB.mobileMove.
local function Log(key, value)
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  if type(UnrealUIDiagDB.mobileMove) ~= "table" then UnrealUIDiagDB.mobileMove = {} end
  UnrealUIDiagDB.mobileMove[key] = value
end

-- Whether the cursor is over the button, with mv.holdSlop to spare.
local function Over(button)
  local x, y = Cursor()
  local left, bottom = button:GetLeft(), button:GetBottom()
  if not x or not left or not bottom then return nil end
  local r = Scale(button) / Scale(UIParent)
  local w = (tonumber(button:GetWidth()) or 0) * r
  local h = (tonumber(button:GetHeight()) or 0) * r
  left, bottom = left * r - mv.holdSlop, bottom * r - mv.holdSlop
  return x >= left and x <= left + w + 2 * mv.holdSlop
    and y >= bottom and y <= bottom + h + 2 * mv.holdSlop
end

-- Addon windows lie over the HUD icons, and the press is read from the cursor:
-- a tap on a window must not read as a hold on the icon under it. The Quick
-- Menu's did (emulator 2026-12-02: it closed and the icon started to move).
-- Edit Mode's toolbar and panel count only where the finger is on them.
function mv.Covered()
  local function Shown(frame)
    return frame and frame:IsShown() and true or false
  end
  -- A child of the client's panel: its own shown flag stays set when closed.
  local function Visible(frame)
    return frame and frame:IsVisible() and true or false
  end
  local editor = UnrealUI and UnrealUI.MobileEditor
  if editor and editor.CoversCursor and editor.CoversCursor() then return true end
  local bags, picker = M.bags, qa.picker
  return Shown(qa.drawer) or Shown(picker and picker.frame)
    or Shown(bags and bags.frame) or Shown(Global("UnrealUIMobileProfessions"))
    or Visible(Global("UnrealUIMobileEmotes"))
    or (M.stableWindow and M.stableWindow.Covers()) or false
end

-- A press on an icon; mv.Watch starts the move once it is held there.
function mv.Press(i, button)
  Log("press", { key = tostring(i), at = GetTime(), busy = mv.index and true or nil })
  if qa.running or mv.index or mv.Locked() then return end
  mv.held = nil
  mv.press = { i = i, button = button, at = GetTime() }
end

-- The release reached the icon, so the mover's next tap is a real one.
function mv.Release(i)
  if mv.press and mv.press.i == i then
    Log("release", { key = tostring(i), after = GetTime() - mv.press.at })
    mv.press = nil
  end
  if mv.held == i then mv.held = nil end
end

-- A held touch gets OnMouseDown and OnMouseUp together ~0.44 s in and never
-- an OnClick; a tap gets all three on release (emulator 2026-12-01). So a HUD
-- window button's press is read from the cursor, which jumps to the finger on
-- touch-down: the cursor landing on it starts a press, its click (a tap) or
-- the finger leaving it ends one.
-- Slots also get the client's own long press (mv.TakeHold).
-- Only a touch-down counts: the cursor moving again after mv.touchGap still.
-- A camera drag slides the cursor onto an icon, and the cursor stays where
-- the finger lifts; neither is a hold (user report 2026-12-05: turning the
-- camera moved the icons).
function mv.Watch()
  local now = GetTime()
  local x, y = Cursor()
  if x and (x ~= mv.lastX or y ~= mv.lastY) then
    local fresh = not mv.lastAt or now - mv.lastAt >= mv.touchGap
    mv.lastX, mv.lastY, mv.lastAt = x, y, now
    if mv.press and not Over(mv.press.button) then
      Log("cancel", { key = tostring(mv.press.i), after = now - mv.press.at })
      mv.press = nil
    elseif fresh and not mv.press and not mv.index and not qa.running and not mv.Covered() then
      local i, button
      for i, button in pairs(mv.own) do
        if button:IsVisible() and Over(button) then
          mv.Press(i, button)
          break
        end
      end
    end
  end
  local press = mv.press
  if not press then return end
  if mv.index or not press.button:IsVisible() or mv.Covered() then
    mv.press = nil
    return
  end
  if now - press.at < mv.hold then return end
  Log("hold", { key = tostring(press.i) })
  mv.StartHold(press.i, press.button)
end

function mv.StartHold(i, button)
  mv.press = nil
  mv.Begin(i, button)
  if mv.index ~= i then return end
  mv.held = i
  -- A slot runs the client's own click; disabled, the release runs nothing.
  if not mv.own[i] and button.IsEnabled and button:IsEnabled() then
    pcall(button.Disable, button)
    mv.disabled = button
  end
end

-- The client's own long press on a slot on the HUD opens its slot menu
-- (quickpicker.lua): holding moves instead (user choice 2026-12-01); the slot
-- is edited from the Quick Menu. True when it was taken. Locked, it is taken
-- and does nothing: no move and no slot menu.
function mv.TakeHold(i)
  if mv.index == i then return true end
  local button = Global("QuickActionsButton" .. i)
  if not button or not button:IsVisible() then return false end
  if mv.Locked() then return true end
  mv.StartHold(i, button)
  return mv.index == i
end

local watcher = CreateFrame("Frame", nil, UIParent)
watcher:SetScript("OnUpdate", function() pcall(mv.Watch) end)

-- From quickactions.lua, for each slot shown on the HUD, and quickhud.lua,
-- whose buttons ask mv.Swallow themselves (`own`).
function mv.Attach(i, button, own)
  -- `own` buttons: the press is read from the cursor (mv.Watch); they call
  -- mv.Release themselves (quickhud.lua).
  if own then mv.own[i] = button end
  if not own and not mv.hooked[i] and type(button.HookScript) == "function" then
    mv.hooked[i] = true
    pcall(button.HookScript, button, "OnMouseDown", function() mv.Press(i, button) end)
    pcall(button.HookScript, button, "OnMouseUp", function() mv.Release(i) end)
  end
  mv.Apply(i, button)
end
