-- unrealUI :: modules/supportpopup.lua
--
-- A one-time reminder, a few seconds after login, asking the player to like
-- UnrealUI (user request, 2026-11-26, after unrealMap's
-- SupportPopup.lua). "I already liked it" stops it for good, account-wide
-- (U.SupportPopupDismissed in core/config.lua); "OK, I will add a like"
-- opens its page and closes it until the next login.
--
-- Made of the pieces of modules/warfrontpromo.lua (user request, 2026-12-28), as
-- wide as unrealMap's and unrealQuest's, so three still fit side by side.
-- "/uui like" shows it whatever was answered. Nothing is built for a dismissed
-- popup.

if not UnrealUI or UnrealUI.mobile then return end -- mobile: see core/init.lua
local U = UnrealUI

local G = U.RegisterModule("supportpopup")

local support = {
  -- Seconds after the first frame, a long one of the loading counting for
  -- `frame`: every addon joined the turns before anyone decides.
  delay = 6, frame = 0.5,
  id = "unrealui", sameSession = 1800,
  title = "|cffffffffUnreal |cfff5ae0aUI|r",
  -- Under promo.NOTICE's row: 8, a line of 16, 16, the buttons of 34, 16. The
  -- buttons: 16 at each side, 8 between.
  width = 368, height = 246,
  noteY = -172,
  buttonWidth = 164, buttonSide = 16, arrowRight = 10,
  url = "https://emberveil.org/wiki/addons/unrealui",
}

-- One addon a login asks for a like, each in turn (user request, 2026-12-28).
-- Shared protocol, the same as libs/UnrealSettings/Like.lua of the other Unreal
-- addons: before anyone decides, each is in the global UnrealLikeTurns as
-- [id] = { turn, at, asks }, the number and the time of its last window and
-- whether it still asks. The lowest number shows and saves the highest one plus
-- 1. Nobody asks within `sameSession` seconds of the last window: that is a
-- /reload or another character.
function support.Join()
  if type(UnrealLikeTurns) ~= "table" then UnrealLikeTurns = {} end
  local turn, at = U.SupportPopupTurn()
  UnrealLikeTurns[support.id] = { turn = turn or 0, at = at or 0,
                                  asks = not U.SupportPopupDismissed() }
end

-- Whether the window shows at this login, which is then saved.
function support.TakeTurn()
  local id, own = support.id, UnrealLikeTurns[support.id]
  local now, highest = U.GetModule("warfrontpromo").Now(), 0
  local other, entry
  for other, entry in pairs(UnrealLikeTurns) do
    local since = now - entry.at
    if entry.at > 0 and since >= 0 and since < support.sameSession then
      return false
    end
    if entry.asks and (entry.turn < own.turn or
                       entry.turn == own.turn and other < id) then
      return false
    end
    highest = math.max(highest, entry.turn)
  end
  U.SetSupportPopupTurn(highest + 1, now)
  return true
end

-- Side by side with the other Unreal addons' like popups (unrealQuest,
-- unrealMap all show theirs a few seconds after login, centred). Shared
-- protocol, identical in each addon: every popup adds its frame once to the
-- global UnrealSupportPopups list, and showing or hiding one re-lays every
-- shown popup in centred rows, wrapping when a row would leave the screen.
support.gap = 12

function support.Layout()
  local list = UnrealSupportPopups
  if type(list) ~= "table" then return end
  local shown = {}
  local width, height = 0, 0
  local i
  for i = 1, table.getn(list) do
    local f = list[i]
    local ok, visible = pcall(f.IsShown, f)
    if ok and visible then
      table.insert(shown, f)
      local okW, w = pcall(f.GetWidth, f)
      local okH, h = pcall(f.GetHeight, f)
      w = okW and tonumber(w) or 0
      h = okH and tonumber(h) or 0
      if w > width then width = w end
      if h > height then height = h end
    end
  end
  local n = table.getn(shown)
  if n == 0 then return end

  local gap = support.gap
  local okP, screen = pcall(UIParent.GetWidth, UIParent)
  screen = okP and tonumber(screen) or 0
  local perRow = n
  if screen > 0 and width > 0 then
    perRow = math.floor((screen - gap) / (width + gap))
    if perRow < 1 then perRow = 1 end
    if perRow > n then perRow = n end
  end
  local rows = math.ceil(n / perRow)
  for i = 1, n do
    local row = math.floor((i - 1) / perRow)
    local col = (i - 1) - row * perRow
    local inRow = math.min(perRow, n - row * perRow)
    local x = (col - (inRow - 1) / 2) * (width + gap)
    local y = ((rows - 1) / 2 - row) * (height + gap)
    pcall(shown[i].ClearAllPoints, shown[i])
    pcall(shown[i].SetPoint, shown[i], "CENTER", UIParent, "CENTER", x, y)
  end
end

function support.Register(frame)
  if type(UnrealSupportPopups) ~= "table" then UnrealSupportPopups = {} end
  local i
  for i = 1, table.getn(UnrealSupportPopups) do
    if UnrealSupportPopups[i] == frame then return end
  end
  table.insert(UnrealSupportPopups, frame)
end

function support.Build()
  local promo = U.GetModule("warfrontpromo")
  local page = promo.Extend(promo.NOTICE, support)
  local frame, modernWow, inset =
    promo.DesktopFrame("UnrealUISupportPopup", page.width, page)
  local notice = promo.Notice(frame, page, promo.NoticeKit(frame, inset),
                              promo.ICON_LIKE)
  notice.title:SetText(support.title)
  notice.subtitle:SetText(U.L("SUPPORT_POPUP_QUESTION"))
  notice.Line("text", page.rowY):SetText(U.L("SUPPORT_POPUP_MESSAGE"))
  notice.Line("gold", page.noteY):SetText(U.L("SUPPORT_POPUP_THANKS"))

  local function Close()
    frame:Hide()
    support.Layout()
  end
  local function Button(name, text, side, onClick)
    local button = promo.Button(frame, "UnrealUISupportPopup" .. name,
                                page.buttonWidth, page.buttonHeight, modernWow,
                                "GameFontNormal", onClick, U.L(text))
    button:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side,
                    side == "LEFT" and page.buttonSide or -page.buttonSide,
                    page.buttonBottom)
    return button
  end
  -- Left: never shown again, on any profile. Right: closed until the next
  -- login, and its page opens, where the player presses the heart (user request,
  -- 2026-12-28): an addon cannot like by itself.
  Button("Liked", "SUPPORT_POPUP_ALREADY_LIKED", "LEFT", function()
    U.SetSupportPopupDismissed(true)
    Close()
  end)
  local like = Button("Later", "SUPPORT_POPUP_WILL_LIKE", "RIGHT", function()
    Close()
    promo.Open(support.url)
  end)
  like.uuiText:SetPoint("CENTER", like, "CENTER", -8, 0)
  promo.Arrow(like, "OVERLAY"):SetPoint("RIGHT", like, "RIGHT", -support.arrowRight, 0)
  -- No answer: asked again at a later login.
  promo.CloseButton(frame, modernWow, Close)
  return frame
end

-- `force`: "/uui like", even once dismissed.
function G.Show(force)
  if not force and U.SupportPopupDismissed() then return end
  if G.frame == nil then
    local ok, frame = pcall(support.Build)
    if not ok then U.Error("supportpopup: " .. tostring(frame)) end
    G.frame = ok and frame or false
  end
  if not G.frame then return end
  support.Register(G.frame)
  G.frame:Show()
  support.Layout()
end

function G:OnEnable()
  -- Dismissed too: its last showing still counts for the others.
  support.Join()
  if U.SupportPopupDismissed() then return end
  local timer = CreateFrame("Frame", nil, UIParent)
  local waited, last = 0, nil
  timer:SetScript("OnUpdate", function()
    local now = type(GetTime) == "function" and GetTime() or 0
    waited = waited + math.min(now - (last or now), support.frame)
    last = now
    if waited < support.delay then return end
    timer:SetScript("OnUpdate", nil)
    timer:Hide()
    if not U.SupportPopupDismissed() and support.TakeTurn() then G.Show() end
  end)
end
