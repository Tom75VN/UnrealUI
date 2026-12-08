-- unrealUI :: mobile/interactbutton.lua
--
-- Mobile client: HD art for the icons of the native interaction button, and its
-- Edit Mode anchor (below).
--
-- The client sets InteractButton's normal texture in HUD_UpdateInteractIcon to
-- a low-resolution Interface\Cursor\<name> (seen for a vendor: Cursor\Buy;
-- unrealUI diag scan read through adb, 2026-12-01) and also has a table of
-- Interface\Buttons\MUI-Interact-<type> icons. That call is wrapped and a path
-- listed below is swapped for the matching art; any other path stays native and
-- is noted in UnrealUIDiagDB.mobileInteractPaths. Seen swapped in game: the
-- merchant and talk icons; the other names are the usual ones for each icon.
--
-- The marker over the NPC gets the same icon through SetInteractMarkerIcon,
-- given the addon path without extension (marker test on the mobile client,
-- 2026-12-02: "plain" spelling drew the HD art). A path without art is passed
-- through so the marker never keeps the previous NPC's icon. An earlier try
-- once drew a black square after a reload (emulator); not seen since.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local interact = {}
M.interactButton = interact

local TEXTURES = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\interact-"

-- Art name -> native paths below "interface\", lower case.
interact.sources = {
  buy = { "cursor\\buy", "buttons\\mui-interact-vendor" },
  flightmaster = { "cursor\\taxi", "cursor\\flightmaster",
    "buttons\\mui-interact-flightmaster" },
  interact = { "cursor\\interact", "buttons\\mui-interact-doororbutton",
    "buttons\\mui-interact-chair", "buttons\\mui-interact-meetingstone" },
  lootall = { "cursor\\lootall", "cursor\\loot", "buttons\\mui-interact-loot",
    "buttons\\mui-interact-chest" },
  mail = { "cursor\\mail", "buttons\\mui-interact-mailbox" },
  quest = { "cursor\\quest", "buttons\\mui-interact-questgiver" },
  speak = { "cursor\\speak", "buttons\\mui-interact-gossip" },
  stablemaster = { "cursor\\stablemaster",
    "buttons\\mui-interact-stablemaster" },
  trainer = { "cursor\\trainer" },
}

-- Interaction type (HUD_UpdateInteractIcon's argument) -> art name; used when
-- the client sets a path not listed above, so the icon is never low-res.
interact.kinds = {
  auction = "buy", vendor = "buy", gossip = "speak", text = "speak",
  questgiver = "quest", chest = "lootall", loot = "lootall",
  chair = "interact", doororbutton = "interact", meetingstone = "interact",
  flightmaster = "flightmaster", mailbox = "mail",
  stablemaster = "stablemaster", trainer = "trainer",
}

interact.art = {}
do
  local name, list
  for name, list in pairs(interact.sources) do
    local i
    for i = 1, table.getn(list) do
      interact.art["interface\\" .. list[i]] = TEXTURES .. name
    end
  end
end

-- Out of range the client uses Cursor\Unable<name> (seen: UnableSpeak for a
-- quest giver, emulator 2026-12-02); same HD art, drawn dimmed.
function interact.Lookup(key, kind)
  local art = interact.art[key]
  if art then return art, false end
  local _, _, rest = string.find(key, "^interface\\cursor\\unable(.+)$")
  if rest then
    art = interact.art["interface\\cursor\\" .. rest]
    if art then return art, true end
  end
  local name = type(kind) == "string" and interact.kinds[string.lower(kind)]
  if name then return TEXTURES .. name, rest ~= nil end
  return nil, false
end

function interact.Dim(texture, dim)
  if dim then
    pcall(texture.SetVertexColor, texture, 0.55, 0.55, 0.55)
  else
    pcall(texture.SetVertexColor, texture, 1, 1, 1)
  end
  if texture.SetDesaturated then pcall(texture.SetDesaturated, texture, dim) end
end

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function SetGlobal(name, value)
  if setglobal then setglobal(name, value) elseif _G then _G[name] = value end
end

-- Keeps a native path without art, with the interaction type it came with.
function interact.Note(path, kind)
  if string.find(path, "unrealui", 1, true) then return end
  if type(UnrealUIDiagDB) ~= "table" then return end
  if type(UnrealUIDiagDB.mobileInteractPaths) ~= "table" then
    UnrealUIDiagDB.mobileInteractPaths = {}
  end
  UnrealUIDiagDB.mobileInteractPaths[path] = tostring(kind)
end

function interact.Skin(kind)
  local button = Global("InteractButton")
  if not button or not button.GetNormalTexture then return end
  local ok, texture = pcall(button.GetNormalTexture, button)
  if not ok or not texture then return end
  local read, path = pcall(texture.GetTexture, texture)
  if not read or type(path) ~= "string" then return end
  local key = string.lower(string.gsub(path, "/", "\\"))
  -- Already our art (client did not reset it): keep its dim state.
  if string.find(key, "unrealui", 1, true) then return end
  local art, dim = interact.Lookup(key, kind)
  interact.name = art and string.sub(art, string.len(TEXTURES) + 1) or nil
  interact.dim = art and dim or false
  interact.key, interact.kind = key, type(kind) == "string" and string.lower(kind) or nil
  if art then
    pcall(texture.SetTexture, texture, art)
    interact.Dim(texture, dim)
  else
    interact.Dim(texture, false)
  end
  if not interact.art[key] then interact.Note(key, kind) end
  interact.Marker(art or path)
end

-- What the client offers now (the pad bar's X icon, gamepadbar.lua): shown,
-- art name (nil for a path without art), out of range, then the client's own
-- path and type (lower case). The client hides InteractButton when there is
-- nothing to interact with.
function interact.Current()
  local button = Global("InteractButton")
  if not button or not button.IsVisible then return false end
  local ok, shown = pcall(button.IsVisible, button)
  if not ok or not shown or shown == 0 then return false end
  return true, interact.name, interact.dim, interact.key, interact.kind
end

-- Shows the same icon on the marker over the NPC.
function interact.Marker(path)
  local set = Global("SetInteractMarkerIcon")
  if type(set) ~= "function" or path == interact.markerPath then return end
  if pcall(set, path) then interact.markerPath = path end
end

-- Edit Mode moves and scales the button (user request 2026-12-08). InteractFrame
-- (the button, its name and hint all hang from its centre) is held on an addon
-- anchor whose default is the client's own place. It is not reparented, so the
-- client still shows and hides it. The client gives it one point on WorldFrame
-- (emulator probe 2026-12-05); point and scale are checked every frame in case
-- it is placed again. With the pad HUD, gamepadbar.lua parks it off screen.
interact.MOVER_ID = "mobileinteract"
interact.ANCHOR = "UnrealUIMobileInteractAnchor"
interact.factor = 1

function interact.PadActive()
  return M.gamepadBar and M.gamepadBar.active and true or false
end

local function Read(object, method)
  if not object or type(object[method]) ~= "function" then return nil end
  local ok, a, b = pcall(object[method], object)
  if ok then return a, b end
  return nil
end

-- Registered once the profile is loaded and the client's place is readable.
function interact.Register()
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  if interact.PadActive() then return false end
  local frame = Global("InteractFrame")
  if not frame then return false end
  local x, y = Read(frame, "GetCenter")
  local width = Read(frame, "GetWidth")
  local height = Read(frame, "GetHeight")
  local scale = Read(frame, "GetEffectiveScale")
  local uiScale = Read(UIParent, "GetEffectiveScale")
  if not x or not y or not width or width <= 0 or not height or height <= 0 or
     not scale or not uiScale or uiScale <= 0 then
    return false
  end
  local ratio = scale / uiScale
  x, y = x * ratio, y * ratio
  interact.baseScale = Read(frame, "GetScale") or 1

  local anchor = CreateFrame("Frame", interact.ANCHOR, UIParent)
  anchor:SetFrameStrata("LOW")
  anchor:SetWidth(width * ratio)
  anchor:SetHeight(height * ratio)
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  interact.anchor = anchor

  U.RegisterMover(interact.MOVER_ID, anchor, {
    label = M.L("HUD_INTERACT"),
    default = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = x, y = y },
    visible = function() return not interact.PadActive() end,
    inputStrata = "HIGH",
    scalable = true,
    onScale = function(factor) interact.factor = factor end,
    resettable = true,
    resetScale = true,
    alignGroup = "mobilehud",
  })
  -- The button is hidden with nothing to interact with.
  if type(U.RegisterMoverSample) == "function" then
    U.RegisterMoverSample(interact.MOVER_ID, {
      isEmpty = function() return not interact.Current() end,
      cells = { count = 1, inset = 4 },
    })
  end
  return true
end

function interact.Place()
  local frame = Global("InteractFrame")
  if not frame or interact.PadActive() then return end
  local want = interact.baseScale * interact.factor
  local scale = Read(frame, "GetScale")
  if scale and math.abs(scale - want) > 0.001 then
    pcall(frame.SetScale, frame, want)
  end
  -- By name: a native read may hand back another wrapper of the same frame.
  local ok, _, rel = pcall(frame.GetPoint, frame, 1)
  if ok and rel and type(rel) ~= "string" then rel = Read(rel, "GetName") end
  if ok and rel == interact.ANCHOR then return end
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "CENTER", interact.anchor, "CENTER", 0, 0)
end

interact.driver = CreateFrame("Frame", nil, UIParent)
interact.driver:SetScript("OnUpdate", function()
  if interact.failed then return end
  local ok, err = pcall(function()
    if not interact.anchor and not interact.Register() then return end
    interact.Place()
  end)
  if not ok then
    interact.failed = true
    M.Print("interact button: " .. tostring(err))
  end
end)

local update = Global("HUD_UpdateInteractIcon")
if type(update) == "function" then
  SetGlobal("HUD_UpdateInteractIcon", function(a, b, c, d)
    update(a, b, c, d)
    interact.Skin(a)
  end)
end

interact.Skin()
-- TEMPPROBE (remove)
do
  local out = { marker = "probe2" }
  local function S(v) return tostring(v) end
  local function vals(...)
    local a = {}
    local i
    for i = 1, select("#", ...) do a[i] = S((select(i, ...))) end
    return table.concat(a, " , ")
  end
  local function info()
    local r = {}
    local _, n
    for _, n in ipairs({ "HasNearestObjectToInteract", "GetInteractObjectType", "GetInteractObjectName",
      "GetInteractObjectCursor", "GetInteractObjectGuid" }) do
      local f = getglobal(n)
      r[n] = vals(pcall(f))
    end
    r.button = S(InteractButton:IsShown())
    r.name = S(InteractObjectName:GetText()) .. " shown=" .. S(InteractObjectName:IsShown())
    r.hint = S(InteractGamepadHint and InteractGamepadHint:IsShown())
    return r
  end
  local near = NearbyButtonUpdate
  out.near = near and vals(debug.getinfo(near, "S").source, debug.getinfo(near, "S").linedefined,
    debug.getinfo(near, "S").lastlinedefined) or "nil"
  local count = 0
  local function trace()
    local lines = {}
    debug.sethook(function(event, line)
      local i = debug.getinfo(2, "nS")
      if table.getn(lines) > 200 then return end
      if not string.find(S(i.source), "UIParent") then return end
      local l, n = {}, 1
      while true do
        local k, v = debug.getlocal(2, n)
        if not k then break end
        table.insert(l, k .. "=" .. S(v))
        n = n + 1
      end
      table.insert(lines, S(line) .. " " .. table.concat(l, " "))
    end, "l")
    local ok, err = pcall(near, this and this.elapsed)
    debug.sethook()
    return lines, ok, err
  end
  if near then
    NearbyButtonUpdate = function(...)
      count = count + 1
      out.args = vals(...)
      return near(...)
    end
  end
  local d, last, n = CreateFrame("Frame"), 0, 0
  d:SetScript("OnUpdate", function()
    if GetTime() - last < 2 or n >= 8 then return end
    last = GetTime()
    n = n + 1
    if type(UnrealUIDiagDB) ~= "table" then return end
    UnrealUIDiagDB.interactProbe = out
    out.count = count
    out["info" .. n] = info()
    if near and (n == 4 or n == 6) then
      local lines, ok, err = trace()
      out["trace" .. n] = lines
      out["trace" .. n .. "ok"] = vals(ok, err)
    end
    local up, i = {}, 1
    while near do
      local k, v = debug.getupvalue(near, i)
      if not k then break end
      up[k] = S(v)
      i = i + 1
    end
    out.up = up
  end)
end
