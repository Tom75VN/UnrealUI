-- unrealUI :: mobile/unitframes.lua
--
-- Mobile shares modules/unitframes.lua and modules/modernwow.lua with desktop
-- under every theme (Classic's Modern WoW overrides included), so the frames
-- that file builds are never dressed here. What is left is a fallback for a
-- native frame the desktop file does not own (its module off). It dresses the
-- client's own frames the way DragonflightUI does: the stock art regions get
-- the Dragonflight housing (core/media.lua M.modernWow.texture, keep in step),
-- and the bars, labels and bed move into its openings.
--
-- Geometry is the desktop layouts' (M.modernWow.sourceLayout, partyLayout,
-- ring), in display canvas units (x after any flip, y from the top). Every
-- piece is placed from the native portrait's centre, so it lands on the ring
-- whatever size or place the client gives the frame.
--
-- Native-frame rules (.claude/reference/native-frames.md): visual only. No
-- Show/Hide on TargetFrame, no script or event change, no addon frame anchored
-- to a native child; only native regions re-pointed and re-anchored inside
-- their own frame. The client swaps TargetFrameTexture per classification, so
-- a slow tick puts the housing back. Classic WoW and Modern keep the client
-- art. What was found is kept in UnrealUIDiagDB.mobileUnitFrames.

if not UnrealUIMobile then return end

local M = UnrealUIMobile

local uf = {}
M.unitFrames = uf

local ART = "Interface\\AddOns\\unrealUI\\media\\Textures\\modern-wow\\unitframes\\"

uf.period = 0.25
uf.fullPeriod = 2

-- The player's 2D portrait in the desktop-built Modern WoW frame, mobile only:
-- its circle stopped short of the ring and sat right of the opening, leaving a
-- see-through crescent (user report 2026-12-08). Measured on the art, the
-- opening is centred 1 left and 0.5 up of the portrait box, radius ~28; the
-- circle is ~0.93 of the icon, so 64 of 68 ends it just under the metal.
-- Read when the frame is built, after this file has loaded.
local media = UnrealUI and UnrealUI.media and UnrealUI.media.modernWow
local playerRing = media and media.ring and media.ring.playerFrame
if playerRing then
  playerRing.iconX, playerRing.iconY, playerRing.iconGrow = -1, 0.5, -4
end

-- One entry per frame family. `ring` is the portrait centre on the canvas,
-- `portrait` the native portrait side it was laid out for (stock XML), bars
-- are { x, y, w, h } on the canvas, inside the art's openings.
uf.layouts = {
  player = {
    art = ART .. "player-frame-large", bed = ART .. "player-frame-bg",
    flip = true, size = { 256, 128 }, ring = { 74, 43 }, portrait = 64,
    health = { 102, 34, 126, 18 }, power = { 102, 54.5, 126, 8 },
    headerY = 7,
  },
  target = {
    art = ART .. "target-frame-large", bed = ART .. "target-frame-bg",
    flip = false, size = { 256, 128 }, ring = { 185, 43.5 }, portrait = 64,
    health = { 28, 34, 126, 18 }, power = { 28, 54.5, 126, 8 },
    headerY = 7,
    -- M.modernWow.targetReaction: the name wash on the bar's top edge, its
    -- notched end 7 past the bar towards the ring.
    wash = { texture = ART .. "target-reaction-type", height = 17,
             right = 7, y = -7.5, alpha = 0.6 },
  },
  party = {
    art = ART .. "party-frame-2x",
    flip = false, size = { 128, 64 }, ring = { 24.5, 22.75 }, portrait = 37,
    health = { 44.5, 17.5, 69, 9 }, power = { 44.5, 28.5, 69, 5 },
    headerY = 5,
  },
}

-- The theme's grey fills, tinted by the client's own bar colours.
uf.healthFill = {
  player = ART .. "health-fill-tint",
  target = ART .. "health-fill-tint",
  party = ART .. "party-health-fill-tint-2x",
}
uf.powerFill = ART .. "power-fill-target"

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Call(object, method, a, b, c, d, e)
  local fn = object and object[method]
  if type(fn) ~= "function" then return nil end
  local ok, result = pcall(fn, object, a, b, c, d, e)
  if ok then return result end
  return nil
end

-- Mobile HUD placement is independent of desktop positions and native widgets,
-- whose geometry may be unavailable while their frames are hidden at login.
-- It is the default only: a place the player set in edit mode (stored apart
-- from desktop ones, core/config.lua PositionKey) wins, and core/mover.lua
-- then applies it.
uf.PLACED = { player = true, target = true, pet = true, party = true,
  focus = true }

-- Centre to centre of player and target under the client's own art (Classic
-- WoW): the mobile client's frames are 348 wide, not the stock 232, around a
-- much narrower mover, and its own layout stands them 347 apart
-- (runtime-reports/uui-mobile-pages-saved.lua, mobileUnitProbe).
uf.CLIENT_ART_SPACING = 348

-- UnrealQuest's mobile quest tracker hangs under the player frame, where the
-- party column would start: with that addon loaded the column stands right of
-- it instead (user request 2026-12-05; below it is the chat). The tracker's
-- own anchor frame, gap and full width are mirrored, not the tracker frame, so
-- the column stays put when the tracker folds or shrinks to its icon.
uf.TRACKER_GAP_TOP = 6    -- its Client.MOBILE_TRACKER.PORTRAIT_GAP
uf.TRACKER_GAP_RIGHT = 8
uf.TRACKER_WIDTH = 330    -- its widest, when it cannot be asked

-- The frame the tracker hangs from (may be nil) and the column's x and y from
-- that frame's bottom left, UIParent units; nil without UnrealQuest.
function uf.BesideQuestTracker()
  local quest = Global("UnrealQuest")
  if type(quest) ~= "table" then return nil end
  local client = quest.Client
  local anchor, width
  if client and client.GetPlayerPortraitFrame then
    local ok, frame = pcall(client.GetPlayerPortraitFrame)
    if ok then anchor = frame end
  end
  if client and client.GetMobileTrackerWidth then
    local ok, value = pcall(client.GetMobileTrackerWidth)
    if ok then width = tonumber(value) end
  end
  return anchor, (width or uf.TRACKER_WIDTH) + uf.TRACKER_GAP_RIGHT,
    -uf.TRACKER_GAP_TOP
end

-- The mobile placement id of a desktop unit frame or the party anchor, or nil.
function UnrealUI.MobileUnitFramePlacementId(frame)
  local id = frame and (frame.uuiMobilePlacementId or
                         (frame.spec and frame.spec.id))
  if id and uf.PLACED[id] then return id end
  return nil
end

function UnrealUI.ApplyMobileUnitFramePosition(frame)
  local id = UnrealUI.MobileUnitFramePlacementId(frame)
  if not id then return false end
  if UnrealUI.GetPosition and UnrealUI.GetPosition("unitframes." .. id) then
    return false
  end
  -- Classic WoW's player and target rest where the client puts them; the
  -- places below stand in while its frames cannot be measured.
  if UnrealUI.PlaceOnClientUnitFrame and
     UnrealUI.PlaceOnClientUnitFrame(frame) then
    return true
  end
  local relative, point, relativePoint, x, y = UIParent, "TOPLEFT", "TOPLEFT", 16, -24
  local get = UnrealUI.GetUnitFrame
  if id == "target" then
    relative = get and get("player")
    relativePoint, x, y = "TOPRIGHT", 24, 0
  elseif id == "focus" then
    -- Under the target and its target-of-target (user request 2026-12-06).
    relative = get and get("target")
    relativePoint, x, y = "BOTTOMLEFT", 0, -48
  elseif id == "pet" then
    relative = get and get("player")
    relativePoint, x, y = "BOTTOMLEFT", 0, -16
  elseif id == "party" then
    relative = get and get("player")
    relativePoint, x, y = "BOTTOMLEFT", 0, -80
    local anchor, besideX, besideY = uf.BesideQuestTracker()
    if besideX then
      relative, x, y = anchor or relative, besideX, besideY
    end
  end
  if not relative then return false end
  local scale = tonumber(Call(frame, "GetEffectiveScale")) or 1
  if scale <= 0 then return false end
  local ratio = (tonumber(Call(UIParent, "GetEffectiveScale")) or 1) / scale
  if id == "target" and UnrealUI.UnitFrameUsesClientArt and
     UnrealUI.UnitFrameUsesClientArt(id) then
    local width = tonumber(Call(frame, "GetWidth")) or 0
    x = math.max(x, uf.CLIENT_ART_SPACING - width / ratio)
  end
  local offsetY = y * ratio
  if id == "target" and frame.uuiModernWow and relative.uuiModernWow then
    local targetBar = frame.health and frame.health.uuiModernWowBarGeometry
    local playerBar = relative.health and relative.health.uuiModernWowBarGeometry
    local targetTop = targetBar and targetBar.top
    local playerTop = playerBar and playerBar.top
    local playerScale = tonumber(Call(relative, "GetEffectiveScale")) or scale
    if targetTop and playerTop then
      offsetY = targetTop - playerTop * playerScale / scale
    end
  end
  frame:ClearAllPoints()
  frame:SetPoint(point, relative, relativePoint, x * ratio, offsetY)
  return true
end

-- The native region names of one frame (stock FrameXML).
function uf.Names(kind, index)
  if kind == "player" then
    return { frame = "PlayerFrame", art = "PlayerFrameTexture",
      bed = "PlayerFrameBackground", portrait = "PlayerPortrait",
      health = "PlayerFrameHealthBar", power = "PlayerFrameManaBar",
      name = "PlayerName", level = "PlayerLevelText",
      healthText = "PlayerFrameHealthBarText", powerText = "PlayerFrameManaBarText",
      hide = { "PlayerStatusTexture" } }
  elseif kind == "target" then
    return { frame = "TargetFrame", art = "TargetFrameTexture",
      bed = "TargetFrameBackground", portrait = "TargetPortrait",
      health = "TargetFrameHealthBar", power = "TargetFrameManaBar",
      name = "TargetName", level = "TargetLevelText",
      healthText = "TargetFrameHealthBarText", powerText = "TargetFrameManaBarText",
      dead = "TargetDeadText", wash = "TargetFrameNameBackground" }
  end
  local p = "PartyMemberFrame" .. index
  return { frame = p, art = p .. "Texture", portrait = p .. "Portrait",
    health = p .. "HealthBar", power = p .. "ManaBar", name = p .. "Name",
    healthText = p .. "HealthBarText", powerText = p .. "ManaBarText" }
end

-- Every frame this file may dress: { kind, names } pairs.
function uf.Targets()
  local list = {}
  local theme = M.theme
  if not theme then return list end
  if theme.Surface("unitframes") == "modern-wow" then
    table.insert(list, { kind = "player", key = "player", names = uf.Names("player") })
    table.insert(list, { kind = "target", key = "target", names = uf.Names("target") })
  end
  if theme.Surface("partyframes") == "modern-wow" then
    local i
    for i = 1, 4 do
      table.insert(list, { kind = "party", key = "party" .. i, names = uf.Names("party", i) })
    end
  end
  return list
end

-- Canvas point (x, y) as an offset from the portrait centre.
local function Offset(L, k, x, y)
  return (x - L.ring[1]) * k, -(y - L.ring[2]) * k
end

local function PlaceRect(region, portrait, L, k, rect)
  if not region then return end
  local x, y = Offset(L, k, rect[1], rect[2])
  Call(region, "ClearAllPoints")
  Call(region, "SetPoint", "TOPLEFT", portrait, "CENTER", x, y)
  Call(region, "SetWidth", rect[3] * k)
  Call(region, "SetHeight", rect[4] * k)
end

-- The whole canvas, from the portrait centre. `flip` mirrors it.
local function PlaceCanvas(texture, path, flip, portrait, L, k)
  if not texture then return nil end
  Call(texture, "SetTexture", path)
  if flip then
    Call(texture, "SetTexCoord", 1, 0, 0, 1)
  else
    Call(texture, "SetTexCoord", 0, 1, 0, 1)
  end
  Call(texture, "SetVertexColor", 1, 1, 1, 1)
  PlaceRect(texture, portrait, L, k, { 0, 0, L.size[1], L.size[2] })
  return Call(texture, "GetTexture")
end

local function Label(fs, anchor, point, relPoint, x, y, justify)
  if not fs or not anchor then return end
  Call(fs, "ClearAllPoints")
  Call(fs, "SetPoint", point, anchor, relPoint, x, y)
  if justify then Call(fs, "SetJustifyH", justify) end
end

-- Dresses one frame; returns the art path the client then reports, or nil.
function uf.Dress(entry)
  local n = entry.names
  local L = uf.layouts[entry.kind]
  local frame = Global(n.frame)
  local portrait = Global(n.portrait)
  local art = Global(n.art)
  if not frame or not portrait or not art then return nil end

  local width = tonumber(Call(portrait, "GetWidth")) or 0
  local k = width > 1 and width / L.portrait or 1

  local reported = PlaceCanvas(art, L.art, L.flip, portrait, L, k)

  -- The bed is never mirrored (desktop mw.BuildHousing: its opaque part only
  -- lies under the bars as authored). It takes the stock dark bar backing.
  if L.bed and n.bed then
    PlaceCanvas(Global(n.bed), L.bed, false, portrait, L, k)
  end

  local health, power = Global(n.health), Global(n.power)
  PlaceRect(health, portrait, L, k, L.health)
  PlaceRect(power, portrait, L, k, L.power)
  Call(health, "SetStatusBarTexture", uf.healthFill[entry.kind])
  Call(power, "SetStatusBarTexture", uf.powerFill)

  -- Name and level on the row above the health bar, in the housing's band.
  local y = L.headerY * k
  Label(Global(n.name), health, "LEFT", "TOPLEFT", 4 * k, y, "LEFT")
  Label(Global(n.level), health, "RIGHT", "TOPRIGHT", -4 * k, y)
  Label(Global(n.healthText), health, "CENTER", "CENTER", 0, 0)
  Label(Global(n.powerText), power, "CENTER", "CENTER", 0, 0)
  Label(n.dead and Global(n.dead), health, "CENTER", "CENTER", 0, 0)

  local wash = L.wash and n.wash and Global(n.wash)
  if wash and health then
    Call(wash, "SetTexture", L.wash.texture)
    Call(wash, "SetTexCoord", 0, 1, 0, 1)
    Call(wash, "SetAlpha", L.wash.alpha)
    Call(wash, "ClearAllPoints")
    Call(wash, "SetPoint", "BOTTOMLEFT", health, "TOPLEFT", 0, L.wash.y * k)
    Call(wash, "SetPoint", "BOTTOMRIGHT", health, "TOPRIGHT", L.wash.right * k, L.wash.y * k)
    Call(wash, "SetHeight", L.wash.height * k)
  end

  -- Stock art with no place on the housing (the player's status glow).
  if n.hide then
    local i
    for i = 1, table.getn(n.hide) do
      Call(Global(n.hide[i]), "SetAlpha", 0)
    end
  end
  return reported or L.art
end

function uf.Diagnose()
  if uf.logged then return end
  uf.logged = true
  local log = { style = M.theme and M.theme.Style(), frames = {} }
  local i
  for i = 1, table.getn(uf.list) do
    local entry = uf.list[i]
    local found = {}
    local key, name
    for key, name in pairs(entry.names) do
      if type(name) == "string" then found[key] = Global(name) and true or false end
    end
    local portrait = Global(entry.names.portrait)
    found.portraitWidth = tonumber(Call(portrait, "GetWidth"))
    log.frames[entry.key] = found
  end
  if type(UnrealUIDiagDB) ~= "table" then UnrealUIDiagDB = {} end
  UnrealUIDiagDB.mobileUnitFrames = log
end

-- Re-dresses a frame the client re-arted (target classification), and every
-- frame on the slow pass in case its layout put a region back. Never stops:
-- party frames and a late target must still be dressed.
function uf.Step(full)
  -- The full Modern WoW theme uses the desktop-owned frames. This native
  -- dressing path remains only for Classic's individual surface overrides.
  if UnrealUI and UnrealUI.GetActiveThemeStyle and
     UnrealUI.GetActiveThemeStyle() == "modern-wow" then return end
  local owned = UnrealUI and UnrealUI.GetUnitFrame
  if not uf.list then
    if not M.theme or not M.theme.CharacterKey() then return end
    uf.list = uf.Targets()
    uf.done = {}
    uf.Diagnose()
  end
  local i
  for i = 1, table.getn(uf.list) do
    local entry = uf.list[i]
    local art = Global(entry.names.art)
    local done = uf.done[entry.key]
    -- modules/unitframes.lua owns this unit (its frame, or the native one it
    -- anchors and suppresses): leave the native frame to it.
    if not (owned and owned(entry.key)) and
       (not done or full or Call(art, "GetTexture") ~= done) then
      uf.done[entry.key] = uf.Dress(entry)
    end
  end
end

-- The client's own classification swap, re-dressed in the same frame so the
-- stock art never shows (arguments passed through; the tick still covers a
-- client that does not call this global).
if type(TargetFrame_CheckClassification) == "function" then
  local original = TargetFrame_CheckClassification
  TargetFrame_CheckClassification = function(a1, a2, a3, a4)
    local r1, r2, r3, r4 = original(a1, a2, a3, a4)
    if uf.list then pcall(uf.Step, false) end
    return r1, r2, r3, r4
  end
end

local driver = CreateFrame("Frame", nil, UIParent)
local last, lastFull = 0, 0

driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - last < uf.period then return end
  last = now
  local full = now - lastFull >= uf.fullPeriod
  if full then lastFull = now end
  uf.Step(full)
end)
