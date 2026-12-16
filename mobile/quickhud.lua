-- unrealUI :: mobile/quickhud.lua
--
-- Mobile client: Game Menu windows shown on the HUD (user request
-- 2026-12-01). The Quick Menu's Game Menu tab has a "Customize HUD" footer; in
-- that mode a tap puts the window's button on the HUD or takes it off
-- (quickmicrobar.lua). The Game Menu list itself never changes.
--
-- Each button is addon-owned: the quick actions' own dark disc without its
-- glyph (hud-menu-disc, tools/make_mobile_quick_icons.py; user request
-- 2026-12-01: exactly the same background), the micro icon and the small spell
-- ring, sized as qa.StyleRound at the Quick Menu button's size. By default they line up left of
-- the Quick Menu button; holding one moves it (quickmove.lua). They show only
-- while the Quick Menu button does, and glow while their window is open.
--
-- Emotes pinned from the Emotes window (emotes.lua, "Customize HUD"; user
-- request 2026-12-16) follow them in the same line: the emote's picture rounded
-- as a spell's, a tap performs it.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
local round = M.roundButtons
local micro = qa and qa.micro
if not qa or not round or not micro then return end

local hud = {}
qa.hud = hud

hud.discPath = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\hud-menu-disc"
hud.iconShare = 0.9   -- icon cell side / disc diameter
hud.pitch = 82        -- reference pixels between default centres (qa.menuScreen)
hud.buttons = {}
hud.emotes, hud.emoteList = {}, {} -- by token; in creation order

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

-- Per character: label -> true.
local function Saved()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.hudMenu) ~= "table" then UnrealUIMobileDB.hudMenu = {} end
  return UnrealUIMobileDB.hudMenu
end

-- Per character: emote tokens in the order pinned.
local function SavedEmotes()
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB.hudEmotes) ~= "table" then UnrealUIMobileDB.hudEmotes = {} end
  return UnrealUIMobileDB.hudEmotes
end

local function EmoteIndex(token)
  local saved = SavedEmotes()
  local n
  for n = 1, table.getn(saved) do
    if saved[n] == token then return n end
  end
  return nil
end

function hud.IsEmoteOn(token)
  return EmoteIndex(token) ~= nil
end

function hud.ToggleEmote(token)
  local index = EmoteIndex(token)
  if index then
    table.remove(SavedEmotes(), index)
    if qa.mover then qa.mover.Forget("emote:" .. token) end
  else
    table.insert(SavedEmotes(), token)
  end
  hud.Update()
end

-- The mover's key; the slots use numbers.
function hud.Key(entry)
  return "menu:" .. entry.label
end

function hud.IsOn(entry)
  return Saved()[entry.label] and true or false
end

-- Taking it off the HUD forgets where the player moved it.
function hud.Toggle(entry)
  local saved = Saved()
  if saved[entry.label] then
    saved[entry.label] = nil
    if qa.mover then qa.mover.Forget(hud.Key(entry)) end
  else
    saved[entry.label] = true
  end
  hud.Update()
end

function hud.Create(entry)
  local b = CreateFrame("Button", "UnrealUIMobileHud" .. entry.label, UIParent)
  local st = { button = b, entry = entry }
  b:SetFrameStrata("MEDIUM")
  b:EnableMouse(true)
  st.disc = b:CreateTexture(nil, "BACKGROUND")
  st.disc:SetTexture(hud.discPath)
  st.disc:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.icon = b:CreateTexture(nil, "BORDER")
  st.icon:SetTexture(micro.iconTexture)
  st.icon:SetTexCoord(micro.IconCoords(entry))
  st.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.ring = b:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(round.ringPath)
  st.ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.halo = b:CreateTexture(nil, "BORDER")
  st.halo:SetTexture("Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\qa-active-halo")
  st.halo:SetPoint("CENTER", b, "CENTER", 0, 0)
  st.halo:Hide()
  -- Opens at once; holding moves it, and the release that ends the hold
  -- (quickmove.lua) opens nothing.
  -- Only a click ends the press: the client sends OnMouseUp ~0.44 s into a
  -- held touch, with no click (emulator 2026-12-01).
  b:SetScript("OnClick", function()
    if qa.mover then
      if qa.mover.Swallow(hud.Key(entry)) then return end
      qa.mover.Release(hud.Key(entry))
    end
    micro.Open(entry)
  end)
  hud.buttons[entry.label] = st
  pcall(round.burst.Install, b:GetName())
  return st
end

-- The picture is cut round in strips (roundbuttons.lua, which also keeps them
-- on the ring through rescales); `plain`: no action slot to tint it by.
function hud.CreateEmote(token)
  local b = CreateFrame("Button", "UnrealUIMobileHudEmote" .. token, UIParent)
  local st = { button = b, token = token, key = "emote:" .. token, strips = {}, inDisc = {},
    disc = round.stripDisc, view = round.ringView, plain = true }
  b:SetFrameStrata("MEDIUM")
  b:EnableMouse(true)
  local n
  for n = 1, round.strips do
    st.strips[n] = b:CreateTexture(nil, "BACKGROUND")
  end
  st.ring = b:CreateTexture(nil, "ARTWORK")
  st.ring:SetTexture(round.ringPath)
  st.ring:SetPoint("CENTER", b, "CENTER", 0, 0)
  b:SetScript("OnClick", function()
    if qa.mover then
      if qa.mover.Swallow(st.key) then return end
      qa.mover.Release(st.key)
    end
    if type(DoEmote) == "function" then pcall(DoEmote, token) end
  end)
  hud.emotes[token] = st
  table.insert(hud.emoteList, st)
  pcall(round.burst.Install, b:GetName())
  return st
end

-- Asked again until the client has the emote's own picture.
function hud.SetEmoteIcon(st)
  if st.real or not M.emotes then return end
  local path, real = M.emotes.Icon(st.token)
  st.real = real
  if st.path == path then return end
  st.path = path
  local n
  for n = 1, round.strips do st.strips[n]:SetTexture(path) end
end

-- The Quick Menu button's own size in UIParent units: its Edit Mode scale is
-- its alone.
function hud.Size()
  local menu = Global("QuickActionsButton")
  local base = qa.menu.base
  local size = base and base.w or menu and tonumber(menu:GetWidth()) or nil
  if not size or size <= 0 then return 68 end
  return size * Scale(menu) / Scale(UIParent)
end

-- Ring and disc as qa.StyleRound, sized once per size.
function hud.Layout(st, size)
  if st.size == size then return end
  st.size = size
  local b = st.button
  b:SetWidth(size)
  b:SetHeight(size)
  local S = size * round.iconShare
  st.ring:SetWidth(S)
  st.ring:SetHeight(S)
  local disc = S * round.ringDisc
  st.disc:SetWidth(disc)
  st.disc:SetHeight(disc)
  st.icon:SetWidth(disc * hud.iconShare)
  st.icon:SetHeight(disc * hud.iconShare)
  st.halo:SetWidth(disc / qa.haloShare)
  st.halo:SetHeight(disc / qa.haloShare)
end

function hud.LayoutEmote(st, size)
  if st.width ~= size then
    st.width = size
    st.button:SetWidth(size)
    st.button:SetHeight(size)
  end
  round.Layout(st.button, st)
end

-- `index` places left of the Quick Menu button, as qa.PlaceMenu.
function hud.PlaceDefault(b, index)
  local r = Scale(b) / Scale(UIParent)
  local unit = qa.ScreenHeight() / qa.menuScreen / r
  local x = -(qa.menuRight + index * hud.pitch) * unit
  local y = -qa.menuTop * unit
  if b:GetNumPoints() == 1 then
    local point, rel, relPoint, px, py = b:GetPoint(1)
    if point == "CENTER" and rel == UIParent and relPoint == "TOPRIGHT"
      and px and py and math.abs(px - x) < 0.5 and math.abs(py - y) < 0.5 then
      return
    end
  end
  b:ClearAllPoints()
  b:SetPoint("CENTER", UIParent, "TOPRIGHT", x, y)
end

-- A new profile, and the first login after updating, start with nothing from
-- the Quick Menu on the HUD (user request 2026-12-05): no window button and no
-- quick action. What the player adds afterwards stays. The actions' pins are the
-- client's own, account-wide (emulator 2026-12-05).
function hud.ClearOnce()
  local U = UnrealUI
  if not qa.attached or not U or not U.MobileQuickHudPending
    or not U.MobileQuickHudPending() then return end
  if type(InCombatLockdown) == "function" then
    local ok, locked = pcall(InCombatLockdown)
    if ok and locked and locked ~= 0 then return end
  end
  local isPinned = Global("HUD_IsQuickActionPinned")
  local setPinned = Global("HUD_SetQuickActionPinned")
  if type(isPinned) ~= "function" or type(setPinned) ~= "function" then return end
  local i
  for i = 1, qa.SlotCount() do
    local ok, pinned = pcall(isPinned, i)
    if not ok then return end
    if pinned and pinned ~= 0 and not pcall(setPinned, i, false) then return end
  end
  if type(UnrealUIMobileDB) == "table" then
    UnrealUIMobileDB.hudMenu = nil
    UnrealUIMobileDB.hudEmotes = nil
    UnrealUIMobileDB.quickMove = nil -- places of the buttons taken off
  end
  U.SetMobileQuickHudCleared()
end

-- Where the player moved it, else its default place; then shown.
function hud.Show(b, key, index)
  if M.hudArc then M.hudArc.Lift(b) end
  local mv = qa.mover
  if mv then pcall(mv.Attach, key, b, true) end
  if not (mv and (mv.Moved(key) or mv.index == key)) then
    hud.PlaceDefault(b, index)
  end
  b:Show()
end

function hud.Update()
  local menu = Global("QuickActionsButton")
  -- Off with a controller (user request 2026-12-06).
  local visible = menu and menu:IsVisible() and not qa.PadHidden() and true or false
  local size = hud.Size()
  local index = 0
  local n
  for n = 1, table.getn(micro.list) do
    local entry = micro.list[n]
    local st = hud.buttons[entry.label]
    if visible and hud.IsOn(entry) and micro.Available(entry)
      and not (entry.hudHidden and entry.hudHidden()) then
      index = index + 1
      if not st then st = hud.Create(entry) end
      hud.Layout(st, size)
      local window = entry.window and Global(entry.window)
      if window and window:IsShown() then st.halo:Show() else st.halo:Hide() end
      hud.Show(st.button, hud.Key(entry), index)
    elseif st then
      st.button:Hide()
    end
  end
  local saved = SavedEmotes()
  for n = 1, table.getn(hud.emoteList) do hud.emoteList[n].wanted = nil end
  if visible then
    for n = 1, table.getn(saved) do
      local st = hud.emotes[saved[n]] or hud.CreateEmote(saved[n])
      st.wanted = true
      index = index + 1
      hud.SetEmoteIcon(st)
      hud.LayoutEmote(st, size)
      hud.Show(st.button, st.key, index)
    end
  end
  for n = 1, table.getn(hud.emoteList) do
    local st = hud.emoteList[n]
    if not st.wanted then st.button:Hide() end
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local last = 0
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - last < 0.25 then return end
  last = now
  pcall(hud.ClearOnce)
  pcall(hud.Update)
end)
