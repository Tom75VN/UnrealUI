-- unrealUI :: mobile/quickmicrobar.lua
--
-- Mobile client: the Game Menu tab of the Quick Menu drawer
-- (quickactions.lua): one button per game window, drawn as the Actions tab's
-- buttons with the Modern WoW micro icons, gold while its window is open. The
-- native bottom row remains hidden.
--
-- Icons: the user's own sheet (2026-12-01, tools/make_mobile_micro_icons.py).
-- Professions (user request 2026-12-01) opens mobile/professions.lua's page,
-- or the Spellbook on its General tab if that page cannot be shown.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
if not qa then return end

local micro = {}
qa.micro = micro

micro.sheetW, micro.sheetH = 1024, 512 -- icon sheet
-- Icon sheet: 128 px cells, 8 columns, normal then dark per icon. An icon's
-- solid pixels span up to 106 of its cell and are centred on it.
micro.iconTexture = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\micro-icons"
micro.iconCell, micro.iconColumns = 128, 8
micro.iconSize = 80

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

-- `name` is a global name, or the frame itself when it has none.
local function Handler(name, script)
  local target = name
  if type(name) == "string" then target = Global(name) end
  if not target or type(target.GetScript) ~= "function" then return nil end
  local ok, handler = pcall(target.GetScript, target, script)
  if ok and type(handler) == "function" then return handler, target end
  return nil
end

-- Runs a native button's handler with the legacy `this` / `arg1` globals the
-- client's scripts read (as finder.Open in modules/microbar.lua).
local function RunScript(name, script)
  local handler, target = Handler(name, script)
  if not handler then return false end
  local oldThis, oldArg1 = this, arg1
  this, arg1 = target, "LeftButton"
  local ran = pcall(handler, target, "LeftButton")
  this, arg1 = oldThis, oldArg1
  return ran
end
micro.RunScript = RunScript

-- Group Finder (user request 2026-12-01): the eye runs the minimap group
-- finder button's own handler, and that button is hidden once the eye exists.
-- On desktop it is LFTMinimapButton with OnMouseUp only (MEASURED, group
-- `microbarfinder`); its mobile name and script are not recorded, so the other
-- click scripts and, failing the name, the minimap's direct children are tried
-- (one level, as modules/minimapgroup.lua). It may be created after login.
micro.finderName = "LFTMinimapButton"
micro.finderScripts = { "OnClick", "OnMouseUp", "OnMouseDown" }
micro.finderWalks = 5
micro.finderWait = 2

function micro.FinderScript(name)
  local n
  for n = 1, table.getn(micro.finderScripts) do
    if Handler(name, micro.finderScripts[n]) then return micro.finderScripts[n] end
  end
  return nil
end

function micro.WalkFinder(seen)
  local parents = { "Minimap", "MinimapBackdrop", "MinimapCluster" }
  local p
  for p = 1, table.getn(parents) do
    local parent = Global(parents[p])
    if parent then
      local children = { parent:GetChildren() }
      local n
      for n = 1, table.getn(children) do
        local name = children[n]:GetName()
        if type(name) == "string" then
          local lower = string.lower(name)
          local script = micro.FinderScript(name)
          if script and (string.find(lower, "lft", 1, true)
            or string.find(lower, "lfg", 1, true)
            or string.find(lower, "finder", 1, true)) then
            return name
          end
          table.insert(seen, parents[p] .. " | " .. name .. " | " .. tostring(script)
            .. " | " .. tostring(children[n]:IsShown()))
        end
      end
    end
  end
  return nil
end

-- The button's global name and click script, once found.
function micro.Finder()
  local script = micro.FinderScript(micro.finderName)
  if script then return micro.finderName, script end
  local now = GetTime()
  if micro.finderWalks <= 0 or now < (micro.finderNext or 0) then return nil end
  micro.finderWalks = micro.finderWalks - 1
  micro.finderNext = now + micro.finderWait
  local seen = {}
  local ok, name = pcall(micro.WalkFinder, seen)
  if ok and name then
    micro.finderName = name
    return name, micro.FinderScript(name)
  end
  if micro.finderWalks == 0 then
    -- Not found: what is there, for the next report.
    if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
    UnrealUIDiagDB.mobileFinder = seen
  end
  return nil
end

function micro.OpenFinder()
  local name, script = micro.Finder()
  if name then RunScript(name, script) end
end

-- The client shows the button again by itself: called from the always-running
-- watch of the opening button (quickactions.lua).
function micro.HideFinder()
  local name = micro.Finder()
  local button = name and Global(name)
  if not button then return end
  if button:IsShown() then button:Hide() end
end

-- The native bottom row (user request 2026-12-01: the micro bar replaces it).
-- All are MobileNavFrame children (unrealUI diag 2026-12-01), beside
-- QuickActionsButton, which stays: the parent is never hidden. Hide() alone
-- left the game menu button blinking (user report 2026-12-01; presumably the
-- client shows it again), so each button and its bezel goes under a hidden frame.
-- Their scripts still run from the micro bar there.
micro.nativeButtons = { "CharacterMicroButton", "SpellbookMicroButton",
  "TalentMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
  "MainMenuBarBackpackButton", "MainMenuMobileMicroButton" }
micro.nativeTries = 8

function micro.Bury(frame)
  if not micro.holder then
    micro.holder = CreateFrame("Frame", nil, UIParent)
    micro.holder:Hide()
  end
  frame:SetParent(micro.holder)
end

-- Each button's square bezel is a sibling frame on the same centre, so the
-- centres are read before the buttons move. True when every bezel was found.
function micro.BuryNative()
  local nav = Global("MobileNavFrame")
  if not nav then return false end
  local wanted = table.getn(micro.nativeButtons)
  micro.centres = micro.centres or {}
  local n, i
  for n = 1, wanted do
    local button = Global(micro.nativeButtons[n])
    if button and not micro.centres[n] then
      local x, y = button:GetCenter()
      if x and y then micro.centres[n] = { x = x, y = y, button = button } end
    end
  end
  local children = { nav:GetChildren() }
  for n = 1, table.getn(children) do
    local child = children[n]
    local ok, bezel = pcall(qa.IsBezel, child)
    if ok and bezel then
      local x, y = child:GetCenter()
      for i = 1, wanted do
        local at = micro.centres[i]
        if at and x and y and math.abs(x - at.x) < 4 and math.abs(y - at.y) < 4 then
          micro.Bury(child)
          micro.bezels = (micro.bezels or 0) + 1
          break
        end
      end
    end
  end
  local buttons = 0
  for i = 1, wanted do
    local at = micro.centres[i]
    if at then
      if not at.buried then
        micro.Bury(at.button)
        at.buried = true
      end
      buttons = buttons + 1
    end
  end
  return buttons >= wanted and (micro.bezels or 0) >= wanted
end

-- From the same always-running watch, until done or out of tries.
function micro.HideNative()
  if micro.nativeTries <= 0 then return end
  micro.nativeTries = micro.nativeTries - 1
  local ok, done = pcall(micro.BuryNative)
  if ok and done then micro.nativeTries = 0 end
end

-- The client's HUD layout editor takes buried buttons back and keeps them after
-- it closes (user report 2026-12-01), so every frame each is checked and buried
-- again before it is drawn. Looked up by name: the client may replace the object.
function micro.Guard()
  local holder = micro.holder
  if not holder then return end -- nothing buried yet
  if M.Method(holder, "IsShown")(holder) then holder:Hide() end
  local n
  for n = 1, table.getn(micro.nativeButtons) do
    local name = micro.nativeButtons[n]
    local button = Global(name)
    if button and M.Method(button, "IsVisible")(button) then
      local parent = button:GetParent()
      local at = micro.centres and micro.centres[n]
      local x, y = button:GetCenter()
      if at and x and y then at.x, at.y, at.button = x, y, button end
      micro.Bury(button)
      if button:IsVisible() then button:Hide() end
      -- Its bezel may be drawn again too: one more scan.
      if micro.nativeTries <= 0 then micro.nativeTries = 1 end
      micro.returns = (micro.returns or 0) + 1
      local now = GetTime()
      if not micro.loggedAt or now - micro.loggedAt >= 1 then
        micro.loggedAt = now
        if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
        UnrealUIDiagDB.mobileNav = { returns = micro.returns, at = now,
          button = name, parent = tostring(parent and parent:GetName()) }
      end
    end
  end
end

micro.guard = CreateFrame("Frame", nil, UIParent)
micro.guard:SetScript("OnUpdate", function() pcall(micro.Guard) end)

-- The fullscreen Character window (mobile/character.lua); the native one if
-- it cannot be built.
function micro.OpenCharacter()
  local character = M.character
  if character and character.Toggle() then return end
  local toggle = Global("ToggleCharacter")
  if type(toggle) == "function" then pcall(toggle, "PaperDollFrame") end
end

-- The fullscreen Spellbook (mobile/spellbook.lua); the native one if it
-- cannot be built.
function micro.OpenSpellbook()
  local book = M.spellbook
  if book and book.Toggle() then return end
  local toggle = Global("ToggleSpellBook")
  if type(toggle) == "function" then pcall(toggle, "spell") end
end

-- The fullscreen Social window (mobile/social.lua); the native one if it
-- cannot be built.
function micro.OpenSocial()
  local social = M.social
  if social and social.Toggle() then return end
  local toggle = Global("ToggleFriendsFrame")
  if type(toggle) == "function" then pcall(toggle) end
end

-- The fullscreen Talents window (mobile/talents.lua); the native one if it
-- cannot be built.
function micro.OpenTalents()
  local talents = M.talents
  if talents and talents.Toggle() then return end
  local toggle = Global("ToggleTalentFrame")
  if type(toggle) == "function" then pcall(toggle) end
end

function micro.OpenProfessions()
  local page = M.professions
  if page and page.Toggle() then return end
  local frame = Global("SpellBookFrame")
  local toggle = Global("ToggleSpellBook")
  if type(toggle) == "function" and not (frame and frame:IsShown()) then
    pcall(toggle, "spell")
  end
  RunScript("SpellBookSkillLineTab1", "OnClick")
end

-- Bags (user report 2026-12-01: the Bags button opened nothing). The native
-- backpack button is buried (micro.BuryNative), so its script can run without
-- error and still show nothing. Each way is tried until a bag window is
-- visible; what happened is kept in UnrealUIDiagDB.mobileBags.
micro.bagFrames = 12

function micro.BagShown()
  local n
  for n = 1, micro.bagFrames do
    local frame = Global("ContainerFrame" .. n)
    if frame and frame:IsVisible() then return frame end
  end
  return nil
end

-- A bag the client shows under a hidden parent (the buried button) is moved
-- to UIParent.
function micro.LiftBags()
  local n
  for n = 1, micro.bagFrames do
    local frame = Global("ContainerFrame" .. n)
    if frame and frame:IsShown() and not frame:IsVisible() then
      pcall(frame.SetParent, frame, UIParent)
    end
  end
end

function micro.BagsAvailable()
  if Handler("MainMenuBarBackpackButton", "OnClick") then return true end
  local names = { "OpenAllBags", "ToggleBackpack", "OpenBackpack", "OpenBag" }
  local n
  for n = 1, table.getn(names) do
    if type(Global(names[n])) == "function" then return true end
  end
  return false
end

-- The addon's bag window (bags.lua); the client's bags if it cannot be shown.
function micro.OpenBags()
  local bags = M.bags
  if bags and bags.Toggle() then return end
  micro.OpenNativeBags()
end

function micro.OpenNativeBags()
  local log = { at = GetTime(), steps = {} }
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileBags = log
  if micro.BagShown() then
    log.closing = true
    local close = Global("CloseAllBags")
    if type(close) == "function" then pcall(close) end
    if micro.BagShown() then RunScript("MainMenuBarBackpackButton", "OnClick") end
    log.closed = not micro.BagShown()
    return
  end
  local ways = {
    { "native", function() return RunScript("MainMenuBarBackpackButton", "OnClick") end },
    { "OpenAllBags", function() local f = Global("OpenAllBags")
      return type(f) == "function" and pcall(f, 1) end },
    { "ToggleBackpack", function() local f = Global("ToggleBackpack")
      return type(f) == "function" and pcall(f) end },
    { "OpenBackpack", function() local f = Global("OpenBackpack")
      return type(f) == "function" and pcall(f) end },
    { "OpenBag", function() local f = Global("OpenBag")
      return type(f) == "function" and pcall(f, 0) end },
  }
  local n
  for n = 1, table.getn(ways) do
    local ran = ways[n][2]() and true or false
    micro.LiftBags()
    local shown = micro.BagShown()
    table.insert(log.steps, ways[n][1] .. " ran=" .. tostring(ran)
      .. " shown=" .. tostring(shown and shown:GetName() or false))
    if shown then return end
  end
end

-- Edit Mode (user request 2026-12-07): the mover overlay, as the Game Menu's
-- own row (modules/gamemenu.lua).
function micro.EditModeAvailable()
  local U = UnrealUI
  return U and type(U.UnlockUI) == "function"
end

function micro.OpenEditMode()
  if micro.EditModeAvailable() then UnrealUI.UnlockUI() end
end

-- The radial wheel (core/radial.lua, mobile/radial.lua), set up after this file.
function micro.OpenRadial()
  if M.radial then M.radial.Open() end
end

function micro.RadialAvailable()
  return M.radial ~= nil
end

-- "3 taps to open" (mobile/radial.lua) takes the wheel's button off the HUD.
function micro.RadialTapOn()
  return M.radialTap ~= nil and M.radialTap.Enabled()
end

-- Icon (0-based pair in the sheet), window, and how it opens: the client's toggle
-- function, else a native button's script, else the panel (`nativeFirst`: the
-- script before the function).
-- Categories (user request 2026-12-01), titled like the Actions tab's; an
-- entry's `group` is its place here.
micro.groups = { "CATEGORY_CHARACTER", "CATEGORY_ADVENTURE",
  "CATEGORY_SOCIAL_SYSTEM" }
micro.list = {
  { group = 1, cell = 0, label = "CHARACTER", window = "UnrealUIMobileCharacter",
    toggle = "ToggleCharacter", arg = "PaperDollFrame", open = micro.OpenCharacter,
    native = "CharacterMicroButton" },
  { group = 1, cell = 1, label = "SPELLBOOK", window = "UnrealUIMobileSpellbook",
    toggle = "ToggleSpellBook", arg = "spell", open = micro.OpenSpellbook,
    native = "SpellbookMicroButton" },
  { group = 1, cell = 2, label = "PROFESSIONS",
    window = "UnrealUIMobileProfessions",
    toggle = "ToggleSpellBook", open = micro.OpenProfessions },
  { group = 1, cell = 3, label = "TALENTS", window = "UnrealUIMobileTalents",
    toggle = "ToggleTalentFrame", open = micro.OpenTalents, native = "TalentMicroButton",
    minLevel = 10 }, -- first talent point; not shown before (user request)
  { group = 1, cell = 8, label = "BAGS", window = "UnrealUIMobileBags",
    open = micro.OpenBags, available = micro.BagsAvailable },
  { group = 2, cell = 4, label = "QUEST_LOG", window = "QuestLogFrame",
    toggle = "ToggleQuestLog", native = "QuestLogMicroButton" },
  { group = 2, cell = 7, label = "WORLD_MAP", window = "WorldMapFrame",
    toggle = "ToggleWorldMap", native = "WorldMapMicroButton" },
  { group = 2, cell = 6, label = "GROUP_FINDER", window = "LFTFrame",
    open = micro.OpenFinder, available = micro.Finder },
  { group = 3, cell = 5, label = "SOCIAL", window = "UnrealUIMobileSocial",
    toggle = "ToggleFriendsFrame", open = micro.OpenSocial, native = "SocialsMicroButton" },
  { group = 3, cell = 9, label = "MAIN_MENU", window = "GameMenuFrame",
    native = "MainMenuMobileMicroButton", panel = "GameMenuFrame" },
  { group = 3, cell = 11, label = "EDIT_MODE",
    open = micro.OpenEditMode, available = micro.EditModeAvailable },
  { group = 3, cell = 12, label = "RADIAL",
    open = micro.OpenRadial, available = micro.RadialAvailable,
    hudHidden = micro.RadialTapOn },
  -- The client's Emotes panel, redrawn by mobile/emotes.lua.
  { group = 3, cell = 13, label = "EMOTES", window = "EmoteMenuFrame",
    toggle = "ToggleEmotePanel" },
  { group = 3, cell = 10, label = "HELP", window = "HelpFrame",
    toggle = "ToggleHelpFrame", native = "HelpMicroButton" },
}

-- Reference pixels. The list scrolls between the tabs and the footer's rule
-- (user report 2026-12-01: the last row ran over the panel's rim).
micro.viewTop = 198
micro.viewHeight = qa.footerTop - 6 - micro.viewTop
-- Inside the list: the first title's centre, a title to its first row, a last
-- row to the next title, and the room under the last row.
micro.top, micro.titleDrop, micro.titleRise = 18, 36, 28
micro.slotHeight, micro.rowGap = 92, 8
micro.bottomRoom = 12
micro.sections = {}
micro.offset, micro.contentHeight = 0, 0

-- Whether this client offers any way to run the entry.
function micro.Available(entry)
  -- Build asks again on each pass, so the button appears on reaching the level.
  if entry.minLevel and (tonumber(UnitLevel("player")) or 0) < entry.minLevel then
    return false
  end
  if entry.available then return entry.available() and true or false end
  if entry.toggle and type(Global(entry.toggle)) == "function" then return true end
  if Handler(entry.native, entry.script or "OnClick") then return true end
  return entry.panel and Global(entry.panel) and type(Global("ShowUIPanel")) == "function"
end

function micro.Open(entry)
  qa.Close()

  if entry.open then
    pcall(entry.open)
    return
  end
  if entry.nativeFirst and RunScript(entry.native, entry.script or "OnClick") then
    return
  end
  local toggle = entry.toggle and Global(entry.toggle)
  if type(toggle) == "function" then
    pcall(toggle, entry.arg)
    return
  end
  if RunScript(entry.native, entry.script or "OnClick") then return end
  local panel = entry.panel and Global(entry.panel)
  if panel then pcall(Global("ShowUIPanel"), panel) end
end

-- The sheet coordinates of an entry's icon, 0-based, in its normal version.
function micro.IconCoords(entry)
  local index = entry.cell * 2
  local row = math.floor(index / micro.iconColumns)
  local x = (index - row * micro.iconColumns) * micro.iconCell
  local y = row * micro.iconCell
  return x / micro.sheetW, (x + micro.iconCell) / micro.sheetW,
    y / micro.sheetH, (y + micro.iconCell) / micro.sheetH
end

-- Customize (user request 2026-12-01): a tap puts the window's button on the
-- HUD or takes it off (quickhud.lua); the list itself never changes.
function micro.Tap(entry)
  -- A pad press (quickpad.lua) has no finger to check.
  if not qa.padTap then
    if micro.scroller and micro.scroller:TapBlocked() then return end
    if not micro.InView() then return end
  end
  if micro.customize and qa.hud then
    qa.hud.Toggle(entry)
    micro.Update()
  else
    micro.Open(entry)
  end
end

function micro.SetCustomize(on)
  micro.customize = on and true or nil
  if micro.footer then
    qa.SetFooter(micro.footer, M.L(on and "HUD_HINT" or "CUSTOMIZE_HUD"))
  end
  if micro.body then micro.Update() end
end

function micro.Create(entry, page)
  local slot = qa.CreateSlot(page, micro.iconSize,
    function() micro.Tap(entry) end, nil, micro.slotHeight)
  entry.slot = slot
  slot.icon:SetTexture(micro.iconTexture)
  slot.icon:SetTexCoord(micro.IconCoords(entry))
  qa.SetText(slot.label, M.L(entry.label))
  -- "ON" while customizing, as the Actions tab's toggles.
  slot.pill = CreateFrame("Frame", nil, slot.button)
  qa.Rect(slot.pill, slot.button, 196, micro.slotHeight - 37, 56, 30)
  qa.Texture(slot.pill, "BORDER", "toggle-on", 0, 0, 56, 30)
  local on = qa.Text(slot.pill, 19, qa.dark, "CENTER", 28, 14.5, 44)
  pcall(on.region.SetShadowColor, on.region, 0, 0, 0, 0)
  pcall(on.region.SetShadowOffset, on.region, 0, 0)
  qa.SetText(on, M.L("ON"))
  slot.pill:Hide()
end

-- Two columns under each title; a category with nothing to show has none.
function micro.Place(page)
  local pitch = micro.slotHeight + micro.rowGap
  local y = micro.top
  local g, n
  for g = 1, table.getn(micro.groups) do
    local index = 0
    for n = 1, table.getn(micro.list) do
      local entry = micro.list[n]
      if entry.group == g and entry.slot then
        local row = math.floor(index / 2)
        qa.SetSlotPlace(entry.slot, index - row * 2 + 1,
          y + micro.titleDrop + row * pitch)
        index = index + 1
      end
    end
    if index > 0 then
      if micro.sections[g] then
        qa.PlaceSection(micro.sections[g], y)
      else
        micro.sections[g] = qa.Section(page, y, M.L(micro.groups[g]))
      end
      y = y + micro.titleDrop + math.floor((index + 1) / 2) * pitch
        - micro.rowGap + micro.titleRise
    end
  end
  micro.contentHeight = y - micro.titleRise + micro.bottomRoom
  micro.fitted = nil
end

-- Scrolling --------------------------------------------------------------

-- The ScrollFrame only clips. The titles and buttons sit on `list`, which the
-- addon moves itself: SetVerticalScroll travels about 2.5 times its value on
-- Android (emulator 2026-12-01).
function micro.Content()
  if micro.body then return micro.body end
  local page = qa.gamePage
  if not page or not qa.k then return nil end
  local scroll = CreateFrame("ScrollFrame", nil, page)
  qa.Rect(scroll, page, 0, micro.viewTop, qa.width, micro.viewHeight)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetWidth(qa.width * qa.k)
  child:SetHeight(micro.viewHeight * qa.k)
  scroll:SetScrollChild(child)
  local list = CreateFrame("Frame", nil, child)
  micro.scroll, micro.child, micro.body = scroll, child, list
  micro.footer = qa.Footer(page, function() micro.SetCustomize(not micro.customize) end)
  qa.SetFooter(micro.footer, M.L(micro.customize and "HUD_HINT" or "CUSTOMIZE_HUD"))
  micro.Fit()
  return list
end

-- `offset` in reference pixels, kept inside the list.
function micro.ScrollTo(offset)
  if not micro.body then return end
  local range = math.max(0, micro.contentHeight - micro.viewHeight)
  micro.offset = math.max(0, math.min(range, offset))
  micro.body:ClearAllPoints()
  micro.body:SetPoint("TOPLEFT", micro.child, "TOPLEFT", 0, micro.offset * qa.k)
  -- The clip may not stop taps (as quickpicker.lua): a row out of the view,
  -- under the tabs or the footer, is hidden.
  local n
  for n = 1, table.getn(micro.list) do
    local slot = micro.list[n].slot
    if slot then
      local y = slot.rect.y - micro.offset
      if y + slot.rect.h <= 0 or y >= micro.viewHeight then
        slot.button:Hide()
      else
        slot.button:Show()
      end
    end
  end
end

-- A tap on the part of a row the view cuts off runs nothing.
function micro.InView()
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or not x or not y or not micro.scroll then return true end
  return micro.Over(x, y)
end

-- Only when the list or the screen height changed.
function micro.Fit()
  if micro.fitted == qa.k then return end
  micro.fitted = qa.k
  local width, height = qa.width * qa.k, micro.viewHeight * qa.k
  micro.child:SetWidth(width)
  micro.child:SetHeight(height)
  micro.body:SetWidth(width)
  micro.body:SetHeight(height)
  pcall(micro.scroll.UpdateScrollChildRect, micro.scroll)
  micro.ScrollTo(micro.offset)
end

-- Whether a cursor position is over the list.
function micro.Over(x, y)
  local scroll = micro.scroll
  local scale = scroll:GetEffectiveScale()
  local left, right = scroll:GetLeft(), scroll:GetRight()
  local top, bottom = scroll:GetTop(), scroll:GetBottom()
  if not (scale and left and right and top and bottom) then return false end
  return x >= left * scale and x <= right * scale
    and y >= bottom * scale and y <= top * scale
end

-- Every frame while the page is shown: finger scrolling with a glide
-- (mobile/scroll.lua).
function micro.Drag()
  if not micro.scroll then return end
  if not micro.scroller then
    micro.scroller = UnrealUIMobile.scroll.New({
      over = micro.Over,
      pixels = function() return micro.scroll:GetEffectiveScale() * qa.k end,
      get = function() return micro.offset end,
      set = micro.ScrollTo,
    })
  end
  micro.scroller:Step()
end

-- The page opens at the top.
function micro.Reset()
  if micro.scroller then micro.scroller:Stop() end
  micro.ScrollTo(0)
end

-- Every pass while the page is shown: a native launcher can be created after
-- login, and Talents appears at its level.
function micro.Update()
  local page = micro.Content()
  if not page then return end
  local count = 0
  local n
  for n = 1, table.getn(micro.list) do
    local entry = micro.list[n]
    if not entry.slot and micro.Available(entry) then
      micro.Create(entry, page)
      micro.placed = nil
    end
    if entry.slot then count = count + 1 end
  end
  if micro.placed ~= count then
    micro.placed = count
    micro.Place(page)
  end
  micro.Fit()
  for n = 1, table.getn(micro.list) do
    local entry = micro.list[n]
    if entry.slot then
      local onHud = micro.customize and qa.hud and qa.hud.IsOn(entry)
      if micro.customize then
        entry.slot.on = onHud and true or false
      else
        local window = entry.window and Global(entry.window)
        entry.slot.on = window and window:IsShown() and true or false
      end
      qa.Shade(entry.slot)
      if onHud then entry.slot.pill:Show() else entry.slot.pill:Hide() end
    end
  end
end
