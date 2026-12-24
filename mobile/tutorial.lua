-- unrealUI :: mobile/tutorial.lua
--
-- Mobile client: the native "Tip" / touch tour popup, TouchTutorialFrame.
--
-- Strata: it is HIGH, so it mixed with the merchant and bag windows; raised
-- to FULLSCREEN_DIALOG (mobile.touch_tutorial_frame_strata).
--
-- Look (user request 2026-12-03): the mobile journal's style -- List_Tile
-- fill in the bronze frame border, dark button faces at the client's size
-- with the settings window's button text size (user request). The
-- client still owns showing, text, layout and the buttons. Its chrome is its
-- own regions named <frame>MUI_* and <button>MUI_* / NormalTexture (unrealUI
-- frame dump via adb, emulator 2026-12-03), hidden by name, never by a region
-- walk (native-frames.md); the client may show them again on a layout, so
-- they are hidden again on every show and title change.
--
-- "Don't show tips at login" (checkbox on a tip, and Settings > Interface):
-- a tip popping up in the first LOGIN_WINDOW seconds of a UI session is
-- closed through its own Okay button, unseen. The touch tour (Step x of y,
-- with Skip) is never closed.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile then return end

local T = {
  M = UnrealUIMobile,
  NAME = "TouchTutorialFrame",
  CHECK_NAME = "UnrealUIMobileTipCheck",
  LOGIN_WINDOW = 30,
  TICK = 0.1,
  -- Design units (Client.MOBILE_JOURNAL); the frame's own size is the client's.
  BOX = 44, BOX_GAP = 14, CHECK_LEFT = 24, CHECK_BOTTOM = 19, LABEL_SHARE = 0.85,
  REGIONS = {
    "MUI_body", "MUI_bodyLeft", "MUI_bodyRight",
    "MUI_fillTL", "MUI_fillTR", "MUI_fillBL", "MUI_fillBR",
    "MUI_cornerTL", "MUI_cornerTR", "MUI_cornerBL", "MUI_cornerBR",
    "MUI_rimTop", "MUI_rimBottom", "MUI_rimLeft", "MUI_rimRight",
  },
  BUTTON_REGIONS = {
    "Mobile_mobileFill", "Mobile_anchor", "NormalTexture",
    "MUI_cornerTL", "MUI_cornerTR", "MUI_cornerBL", "MUI_cornerBR",
    "MUI_rimTop", "MUI_rimBottom", "MUI_rimLeft", "MUI_rimRight",
  },
  elapsed = 0,
  session = 0,
  entered = false,
}
UnrealUIMobile.tutorial = T

function T.Client()
  local QJ = T.M.questJournal
  return QJ and QJ.Client
end

function T.Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.tips) ~= "table" then UnrealUIMobileDB.tips = {} end
  return UnrealUIMobileDB.tips
end

function T.ShowAtLogin()
  return not T.Saved().noLogin
end

function T.SetShowAtLogin(value)
  T.Saved().noLogin = (not value) and true or nil
  T.UpdateCheck()
end

function T.Hide(object)
  if object and type(object.Hide) == "function" then pcall(object.Hide, object) end
end

function T.Text(name)
  local label = getglobal(name)
  if not label or type(label.GetText) ~= "function" then return nil end
  local ok, text = pcall(label.GetText, label)
  if ok then return text end
  return nil
end

function T.Number(object, method)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, value = pcall(fn, object)
  if ok and type(value) == "number" then return value end
  return nil
end

-- A situation tip, not a step of the touch tour.
function T.IsTip()
  local step = T.Text(T.NAME .. "Step")
  local label = getglobal("TOUCH_TUTORIAL_TIP_LABEL")
  return type(step) == "string" and type(label) == "string" and step == label
end

function T.Raise()
  local frame = getglobal(T.NAME)
  if not frame or not frame.SetFrameStrata then return end
  pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG")
end

-- Build --------------------------------------------------------------------------

function T.Build(frame)
  if T.built or T.buildFailed then return T.built end
  local Client = T.Client()
  if not Client then
    T.buildFailed = true
    return false
  end
  T.built = true
  T.art = Client.BuildMobileJournalFrame(frame, "BORDER", "List_Tile")

  T.buttons = {}
  local suffixes = { "NextButton", "SkipButton" }
  local n
  for n = 1, table.getn(suffixes) do
    local button = getglobal(T.NAME .. suffixes[n])
    if button then
      T.buttons[suffixes[n]] = {
        button = button,
        slices = Client.BuildMobileJournalSlices(button, "BACKGROUND", "Button_Dark"),
      }
    end
  end

  -- "Don't show at login": box and label are one tap target.
  local check = Client.CreateMapDrawerButton(T.CHECK_NAME, frame, nil, function()
    T.SetShowAtLogin(not T.ShowAtLogin())
  end)
  if check then
    local media = UnrealUI and UnrealUI.media
    local control = media and media.foreverWow and media.foreverWow.control
    local spec = control and control.checkbox
    check.box = check:CreateTexture(nil, "ARTWORK")
    check.mark = check:CreateTexture(nil, "OVERLAY")
    check.label = Client.AddMobileJournalLabel(check, "GameFontHighlight")
    if spec then
      local function Cell(texture, path, sheet, cell)
        pcall(texture.SetTexture, texture, path)
        pcall(texture.SetTexCoord, texture, (cell[1] - 1) / sheet, cell[2] / sheet,
          (cell[3] - 1) / sheet, cell[4] / sheet)
      end
      Cell(check.box, spec.texture, spec.sheet, spec.cell)
      Cell(check.mark, spec.checkTexture, spec.checkSheet, spec.check)
    end
    T.check = check
  end
  return true
end

-- Paint ----------------------------------------------------------------------------

function T.Paint(frame)
  if not T.Build(frame) then return end
  local Client = T.Client()
  local color = Client.MOBILE_JOURNAL.COLOR
  local scale = Client.GetMobileJournalScale() or 1
  local n

  for n = 1, table.getn(T.REGIONS) do T.Hide(getglobal(T.NAME .. T.REGIONS[n])) end
  Client.LayMobileJournalFrame(T.art, frame, Client.MOBILE_JOURNAL.FRAME_UNIT * scale)

  Client.SetMapDrawerColor(getglobal(T.NAME .. "Step"), color.heading)
  Client.SetMapDrawerColor(getglobal(T.NAME .. "Title"), color.cream)
  Client.SetMapDrawerColor(getglobal(T.NAME .. "Text"), color.section)

  -- Button text at the settings window's Cancel / Apply size
  -- (mobile/settingswindow.lua); the buttons keep the client's size.
  local settings = T.M.settingsWindow
  local textSize = (settings and settings.SPEC and settings.SPEC.BUTTON_SIZE or 32) * scale
  local suffix, entry
  for suffix, entry in pairs(T.buttons) do
    local name = T.NAME .. suffix
    for n = 1, table.getn(T.BUTTON_REGIONS) do T.Hide(getglobal(name .. T.BUTTON_REGIONS[n])) end
    local height = T.Number(entry.button, "GetHeight")
    if height and height > 0 then Client.PlaceMobileJournalSlices(entry.slices, entry.button, height) end
    local label = getglobal(name .. "Text")
    if label then
      Client.SizeMobileJournalLabel(label, textSize)
      Client.SetMapDrawerColor(label, color.cream)
    end
  end

  T.PaintCheck(frame, scale)
end

function T.PaintCheck(frame, scale)
  local check = T.check
  if not check then return end
  local skip = getglobal(T.NAME .. "SkipButton")
  local tour = skip and type(skip.IsShown) == "function" and skip:IsShown()
  if tour or not T.IsTip() then
    T.Hide(check)
    return
  end
  local Client = T.Client()
  local box = T.BOX * scale
  local gap = T.BOX_GAP * scale
  -- The label at the tip text's own size, a little smaller.
  local size = 20
  local text = getglobal(T.NAME .. "Text")
  if text and type(text.GetFont) == "function" then
    local ok, _, height = pcall(text.GetFont, text)
    if ok and type(height) == "number" and height > 0 then size = height * T.LABEL_SHARE end
  end
  local okay = getglobal(T.NAME .. "NextButton")
  local frameWidth, okayWidth = T.Number(frame, "GetWidth"), T.Number(okay, "GetWidth")
  local limit = 300
  if frameWidth and okayWidth then
    limit = frameWidth - okayWidth - 2 * T.CHECK_LEFT - box - gap - 24
  end

  Client.SizeMobileJournalLabel(check.label, size)
  local width = Client.FitMobileJournalLabel(check.label, T.M.L("TIP_DONT_SHOW_LOGIN"), math.max(limit, 60))
  Client.SetMapDrawerColor(check.label, Client.MOBILE_JOURNAL.COLOR.section)

  -- As tall as Okay beside it, so the whole row is an easy tap.
  local height = math.max(box, T.Number(okay, "GetHeight") or 0)
  Client.SetObjectSize(check, box + gap + width, height)
  Client.PlaceMapDrawerObject(check, "BOTTOMLEFT", frame, "BOTTOMLEFT", T.CHECK_LEFT, T.CHECK_BOTTOM)
  Client.SetObjectSize(check.box, box, box)
  Client.PlaceMapDrawerObject(check.box, "LEFT", check, "LEFT", 0, 0)
  Client.SetObjectSize(check.mark, box, box)
  Client.PlaceMapDrawerObject(check.mark, "CENTER", check.box, "CENTER", 0, 0)
  Client.PlaceMapDrawerObject(check.label, "LEFT", check.box, "RIGHT", gap, 0)
  Client.ShowObject(check)
  T.UpdateCheck()
end

function T.UpdateCheck()
  local check = T.check
  if not check or not check.mark then return end
  if T.ShowAtLogin() then T.Hide(check.mark) else pcall(check.mark.Show, check.mark) end
end

-- Login suppression ------------------------------------------------------------------

function T.ShouldClose()
  return T.entered and T.session <= T.LOGIN_WINDOW and not T.ShowAtLogin() and T.IsTip()
end

-- Through the tip's own Okay, so the client's queue moves on as if tapped.
function T.Dismiss()
  local okay = getglobal(T.NAME .. "NextButton")
  if not okay then return end
  if type(okay.Click) == "function" and pcall(okay.Click, okay) then return end
  local ok, handler = pcall(okay.GetScript, okay, "OnClick")
  if ok and type(handler) == "function" then
    local previous = this
    this = okay
    pcall(handler, okay, "LeftButton")
    this = previous
  end
end

-- Driver -----------------------------------------------------------------------------

-- Hidden at once (alpha) when it is to be closed: closed on the next tick,
-- not inside the client's own show.
function T.Check(frame)
  if T.ShouldClose() then
    pcall(frame.SetAlpha, frame, 0)
    T.closing = true
    return
  end
  pcall(frame.SetAlpha, frame, 1)
  T.closing = false
  pcall(T.Paint, frame)
end

function T.OnShow(frame)
  T.Raise()
  T.title = T.Text(T.NAME .. "Title")
  T.Check(frame)
end

function T.Hook()
  if T.hooked then return end
  local frame = getglobal(T.NAME)
  if not frame or type(frame.HookScript) ~= "function" then return end
  T.hooked = true
  pcall(frame.HookScript, frame, "OnShow", function() T.OnShow(frame) end)
  pcall(frame.HookScript, frame, "OnHide", function()
    T.closing = false
    pcall(frame.SetAlpha, frame, 1)
  end)
  if type(frame.IsShown) == "function" and frame:IsShown() then T.OnShow(frame) end
end

function T.Step(elapsed)
  T.session = T.session + (elapsed or 0)
  T.elapsed = T.elapsed + (elapsed or 0)
  if T.elapsed < T.TICK then return end
  T.elapsed = 0
  if not T.hooked then T.Hook() end
  local frame = getglobal(T.NAME)
  if not frame or type(frame.IsShown) ~= "function" or not frame:IsShown() then return end
  if T.closing then
    T.Dismiss()
    return
  end
  -- The next queued tip can reuse the shown frame: check again on a new title.
  local title = T.Text(T.NAME .. "Title")
  if title ~= T.title then
    T.title = title
    T.Check(frame)
  end
end

T.driver = CreateFrame("Frame")
pcall(T.driver.RegisterEvent, T.driver, "PLAYER_ENTERING_WORLD")
-- Again for each new tutorial, in case the popup is created late.
pcall(T.driver.RegisterEvent, T.driver, "TUTORIAL_TRIGGER")
T.driver:SetScript("OnEvent", function()
  if event == "PLAYER_ENTERING_WORLD" and not T.entered then
    T.entered = true
    T.session = 0
  end
  T.Raise()
  T.Hook()
end)
-- Off the clock: arg1 can hold the last event's text, an error to add
-- (scripts.onupdate_elapsed_only_via_arg1).
T.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  local elapsed = now - (T.lastTick or now)
  T.lastTick = now
  T.Step(elapsed)
end)
