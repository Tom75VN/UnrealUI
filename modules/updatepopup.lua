-- unrealUI :: modules/updatepopup.lua
--
-- The window, in the middle of the screen, telling the player to update
-- UnrealUI (user request, 2026-12-25). core/versioncheck.lua finds the newer
-- version and calls G.Announce; the window then waits until nothing else is
-- open and the player is out of combat (the rules of modules/warfrontpromo.lua,
-- whose pieces it is made of: user request, 2026-12-28). One window per newer version, remembered only
-- once it was shown. "/uui update" shows it with a sample version.
--
-- Both clients. This file decides and draws the desktop window;
-- mobile/updatepopup.lua sets G.BuildMobile.

if not UnrealUI then return end
local U = UnrealUI

local G = U.RegisterModule("updatepopup")
local promo = U.GetModule("warfrontpromo")

G.NAME = "UnrealUIUpdatePopup"
G.UPDATE_ID = "uui.updatepopup"
G.TITLE = "|cffffffffUnreal |cfff5ae0aUI|r"
-- The four lines: locale key, field of G holding the version it names.
G.LINES = {
  { "UPDATE_POPUP_NEW" },
  { "UPDATE_POPUP_YOURS", "current" },
  { "UPDATE_POPUP_LATEST", "version" },
  { "UPDATE_POPUP_HOWTO" },
}

-- Under the row: 16, one or two lines in 32, 16, the button of 34, 16.
local desk = promo.Extend(promo.NOTICE, {
  width = 440, height = 270,
  noteY = -188,
  buttonWidth = 200,
})

function G.LineText(i)
  local spec = G.LINES[i]
  if spec[2] then return U.L(spec[1], G[spec[2]]) end
  return U.L(spec[1])
end

-- Puts the title and the four lines on `frame`, for both clients.
function G.Fill(frame, page, kit, title)
  local notice = promo.Notice(frame, page, kit, promo.ICON_UPDATE)
  frame.title = notice.title
  frame.title:SetText(title)
  frame.lines = {
    notice.subtitle,
    notice.Line("text", page.rowY + page.lineStep / 2),
    notice.Line("gold", page.rowY - page.lineStep / 2),
    notice.Line("strong", page.noteY),
  }
end

function G.BuildDesktop(name, title)
  local frame, modernWow, inset = promo.DesktopFrame(name, desk.width, desk)
  G.Fill(frame, desk, promo.NoticeKit(frame, inset), title)

  local function Close() frame:Hide() end
  local button = promo.Button(frame, name .. "OK", desk.buttonWidth,
                              desk.buttonHeight, modernWow, "GameFontNormal",
                              Close, U.L("COMMON_CLOSE"))
  button:SetPoint("BOTTOM", frame, "BOTTOM", 0, desk.buttonBottom)
  promo.CloseButton(frame, modernWow, Close)

  -- Escape closes it.
  local special = U.G("UISpecialFrames")
  if type(special) == "table" then table.insert(special, name) end
  return frame
end

-- The window, hidden, or nil: a frame with its `title` and four `lines`, which
-- have SetText; the title also sets the emblem and the colour. Also
-- for the other Unreal addons (libs/UnrealSettings/Update.lua, type-checked
-- there), so all of them look the same under every theme.
function U.BuildUpdateWindow(name, title)
  local build = G.BuildDesktop
  if U.mobile then build = G.BuildMobile end
  return build and build(name, title or "") or nil
end

-- Returns whether the window is on screen.
function G.Show(version)
  G.version, G.current = version, U.version
  if G.frame == nil then
    local ok, frame = pcall(U.BuildUpdateWindow, G.NAME, G.TITLE)
    if not ok then U.Error("updatepopup: " .. tostring(frame)) end
    G.frame = ok and frame or false
  end
  if not G.frame then return false end
  local i
  for i = 1, table.getn(G.LINES) do G.frame.lines[i]:SetText(G.LineText(i)) end
  G.frame:Show()
  return true
end

function G.Busy()
  return U.IsConfirmShown() or promo.LikeOpen() or promo.OtherPopup()
end

-- Registered only from the detection to the window.
function G.Wait()
  if G.Busy() then return end
  U.UnregisterUpdate(G.UPDATE_ID)
  G.Show(G.pending)
  -- Also when it could not be built: the chat line has told the player.
  U.SetNoticedVersion(G.pending)
end

function G.Announce(version)
  G.pending = version
  U.RegisterUpdate(G.UPDATE_ID, 0.5, G.Wait)
end
