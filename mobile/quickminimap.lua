-- unrealUI :: mobile/quickminimap.lua
--
-- Mobile client: the Minimap tab of the Quick Menu drawer (quickactions.lua):
-- one button per icon around the minimap (user request 2026-12-01). A tap runs
-- the icon's own click script; an icon that only informs shows its own tooltip.
-- Addon buttons are listed here only: they are hidden around the minimap (user
-- request 2026-12-02). The client's own icons stay there.
--
-- unrealMap and unrealQuest hand their settings to unrealUI, and unrealMap
-- then never creates its minimap button (its Settings.lua polls: the button
-- is only made while no unrealUI has answered; user report 2026-12-04). So
-- their entries do not depend on a button: with pages registered here
-- (`scope`) they are listed anyway and open those pages.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local qa = M.quickActions
if not qa or not qa.micro then return end
local micro = qa.micro

local tab = {}
qa.mapIcons = tab

-- Reference pixels: the first row's top, the row pitch and the room for rows.
tab.top, tab.pitch, tab.slotHeight, tab.room = 214, 100, 92, 820
tab.iconSize = 56
tab.scanWait = 1

-- The client's and the suite's own icons, in the order they are listed.
tab.known = {
  { name = "MiniMapTrackingFrame", label = "TRACKING", info = true },
  { name = "MiniMapMailFrame", label = "MAIL", info = true },
  { name = "MiniMapBattlefieldFrame", label = "BATTLEFIELD" },
  { name = "MiniMapMeetingStoneFrame", label = "MEETING_STONE" },
  { name = "LFTMinimapButton", label = "GROUP_FINDER", cell = 6 },
  -- The radio's button: an addon icon to the player (user report 2026-12-02).
  { name = "OOBR_Minimap", text = "OOBR", addon = true },
  { name = "unrealMapMinimapButton", text = "Unreal Map", addon = true, scope = "unrealmap" },
  { name = "UnrealQuestMinimapButton", text = "Unreal Quest", addon = true, scope = "unrealquest" },
  -- The client's shop icon by the map: an addon icon to the player (user
  -- request 2026-12-02), so it leaves the map for the Addons list.
  { name = "MinimapShopFrame", text = "Shop", addon = true },
  -- The suite's own logo by the map (minimap.lua): an addon icon like the rest
  -- (user request 2026-12-02). Listed by name, as its name holds "unrealui".
  { name = "UnrealUIMobileMinimapLogo", text = "Unreal UI", addon = true },
}
tab.hidden = {} -- addon buttons taken off the minimap, by name

-- Lower-case parts of names that are never an addon's icon: the map's own
-- controls and this addon's frames.
tab.notIcons = { "minimapzoom", "minimapzone", "minimaptoggle",
  "minimapworldmap", "minimapbackdrop", "gametime", "unrealui" }
-- Known map pins and notes, by a lower-case part of their name (the desktop
-- group's list, modules/minimapgroup.lua).
tab.pins = { "minimappin", "minimapnote", "minimappoi", "gathermatepin",
  "questienote", "gathernote", "mininotepoi", "cartographernotespoi",
  "reciperadarminimapicon", "westpointer", "jquest", "naut_" }
-- What another addon's pins end with, their number aside. "Notepad" or "Spin"
-- followed by "MinimapButton" is a button.
tab.pinEnds = { "pin", "pins", "note", "notes", "poi", "pois", "node", "nodes",
  "marker", "blip", "dot", "arrow", "waypoint" }
-- The client names every frame created without a name.
tab.generated = "^GeneratedLuaUIObject_"

tab.parents = { "Minimap", "MinimapBackdrop", "MinimapCluster" }
tab.minSize, tab.maxSize = 18, 80 -- pins are smaller than any button, panels larger
tab.frames = {} -- found frames by name: a generated name may not be a global
tab.rings = {} -- names of the frames seen with the standard button ring
-- UIParent has hundreds of children: walked when their number changes, at most
-- every outsideWait seconds, else every outsideLong, and when the page opens.
tab.outsideWait, tab.outsideLong = 5, 30

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Shown(obj)
  local ok, v = pcall(obj.IsShown, obj)
  return ok and v and true or false
end

local function Frame(name)
  return Global(name) or tab.frames[name]
end

local function HasAny(lower, parts)
  local n
  for n = 1, table.getn(parts) do
    if string.find(lower, parts[n], 1, true) then return true end
  end
  return false
end

local function EndsWithAny(lower, ends)
  local n
  for n = 1, table.getn(ends) do
    if string.sub(lower, -string.len(ends[n])) == ends[n] then return true end
  end
  return false
end

-- The gold ring every standard minimap button wears, and no map pin does.
function tab.HasRing(frame, name)
  if tab.rings[name] then return true end
  local list = { frame:GetRegions() }
  local n
  for n = 1, table.getn(list) do
    local path = list[n]:GetObjectType() == "Texture" and list[n]:GetTexture()
    if type(path) == "string"
      and string.find(string.lower(path), "trackingborder", 1, true) then
      tab.rings[name] = true
      return true
    end
  end
  return false
end

function tab.IsSized(frame)
  local width = tonumber(frame:GetWidth()) or 0
  return width >= tab.minSize and width <= tab.maxSize
end

-- Another addon's button: icon sized, with a click script, and not a map pin.
-- A name that could be a pin's, or none, needs the ring to tell them apart.
function tab.LooksLikeButton(frame)
  local name = frame:GetName()
  if type(name) ~= "string" or name == "" then return nil end
  local lower = string.lower(name)
  if HasAny(lower, tab.notIcons) or HasAny(lower, tab.pins) then return nil end
  if not tab.IsSized(frame) or not micro.FinderScript(frame) then return nil end
  if string.find(name, "^LibDBIcon") then return name end
  local base = string.gsub(lower, "[%d_]+$", "")
  local numbered = base ~= lower and not string.find(base, "button", 1, true)
  if (numbered or EndsWithAny(base, tab.pinEnds) or string.find(name, tab.generated))
    and not tab.HasRing(frame, name) then return nil end
  return name
end

-- The addon's name, from the button's, or from its picture's folder when the
-- button has no name of its own.
function tab.TextOf(frame, name)
  if string.find(name, tab.generated) then
    local ok, path = pcall(tab.Picture, frame)
    local _, _, folder = string.find(ok and path or "", "[Aa]dd[Oo]ns[\\/]([^\\/]+)")
    return folder or "Addon"
  end
  local text = string.gsub(name, "^LibDBIcon10_", "")
  text = string.gsub(text, "_?[Mm]ini[Mm]ap", "")
  text = string.gsub(text, "Button$", "")
  return text ~= "" and text or name
end

-- `holder`: the small frame an addon put its button in, hidden with it.
function tab.Add(list, known, frame, holder)
  local name = tab.LooksLikeButton(frame)
  if not name or known[name] then return end
  known[name] = true
  tab.frames[name] = frame
  local held = holder and holder:GetName()
  if held then tab.frames[held] = holder end
  -- The client's own frames are named MiniMap...
  table.insert(list, { name = name, holder = held, text = tab.TextOf(frame, name),
    addon = string.find(string.lower(name), "minimap", 1, true) ~= 1 })
end

-- One child of the map: a button, or a small frame around one.
function tab.AddChild(list, known, child)
  local name = child:GetName()
  if type(name) ~= "string" or name == "" or known[name] then return end
  if micro.FinderScript(child) then
    tab.Add(list, known, child)
    return
  end
  local lower = string.lower(name)
  if string.find(lower, "minimap", 1, true) == 1 or HasAny(lower, tab.notIcons)
    or HasAny(lower, tab.pins) or not tab.IsSized(child) then return end
  local children = { child:GetChildren() }
  local n
  for n = 1, table.getn(children) do pcall(tab.Add, list, known, children[n], child) end
end

-- A button outside the map's own frames: anchored to the map, or named after it.
function tab.AddOutside(list, child)
  local name = child:GetName()
  if type(name) ~= "string" or name == "" or not tab.IsSized(child) then return end
  local lower = string.lower(name)
  local at = string.find(lower, "minimap", 1, true)
  if at == 1 then return end
  if not at then
    -- This client gives the other frame by its name; a frame is read too.
    local _, to = child:GetPoint(1)
    if to and type(to) ~= "string" then to = to:GetName() end
    if to ~= "Minimap" and to ~= "MinimapBackdrop" then return end
  end
  tab.Add(list, {}, child)
end

function tab.Outside()
  local ok, count = pcall(UIParent.GetNumChildren, UIParent)
  if not ok then count = nil end
  local now = GetTime()
  local since = tab.outside and now - tab.outsideAt
  if since and (since < tab.outsideWait
    or since < tab.outsideLong and count == tab.outsideCount) then return tab.outside end
  tab.outsideAt, tab.outsideCount = now, count
  local list = {}
  local children = { UIParent:GetChildren() }
  local n
  for n = 1, table.getn(children) do pcall(tab.AddOutside, list, children[n]) end
  tab.outside = list
  return list
end

-- No event or hook tells that an icon joins the minimap on this client, so its
-- children are read again: that also finds the ones made before this file.
function tab.Scan(list, known)
  local p, n
  for p = 1, table.getn(tab.parents) do
    local parent = Global(tab.parents[p])
    if parent then
      local children = { parent:GetChildren() }
      for n = 1, table.getn(children) do pcall(tab.AddChild, list, known, children[n]) end
    end
  end
  local ok, outside = pcall(tab.Outside)
  if not ok then return end
  for n = 1, table.getn(outside) do
    if not known[outside[n].name] then
      known[outside[n].name] = true
      table.insert(list, outside[n])
    end
  end
end

local function HideIcon(name)
  local frame = name and Frame(name)
  if frame and Shown(frame) then
    tab.hidden[name] = true
    pcall(frame.Hide, frame)
  end
end

-- Called from the always-running watch of the opening button (quickactions.lua)
-- and after the minimap reopens: owners may show their button again.
function tab.HideAddons()
  local now = GetTime()
  if not tab.addons or now - tab.addonsAt >= tab.scanWait then
    tab.addonsAt = now
    local list, known = {}, {}
    local n
    for n = 1, table.getn(tab.known) do
      local entry = tab.known[n]
      known[entry.name] = true
      if entry.addon then table.insert(list, entry) end
    end
    pcall(tab.Scan, list, known)
    tab.addons = list
  end
  local n
  for n = 1, table.getn(tab.addons) do
    local entry = tab.addons[n]
    if entry.addon then
      HideIcon(entry.name)
      HideIcon(entry.holder)
    end
  end
end

-- Whether a sibling addon has registered its settings pages here.
function tab.Hosted(scope)
  local U = UnrealUI
  if not scope or not U or type(U.HasIntegratedSettingsScope) ~= "function" then return false end
  local ok, hosted = pcall(U.HasIntegratedSettingsScope, scope)
  return ok and hosted and true or false
end

-- Every icon the player has now. One hidden here, by the closed minimap
-- (minimap.lua) or by the Group Finder eye (quickmicrobar.lua) still counts.
function tab.Entries()
  local list, known = {}, {}
  local finder = micro.Finder()
  local closed = M.minimap and M.minimap.closedSet or {}
  local n
  for n = 1, table.getn(tab.known) do
    local entry = tab.known[n]
    local name = entry.name
    if name == "LFTMinimapButton" and finder then name = finder end
    local frame = Global(name)
    known[name] = true
    if frame and (name == finder or tab.hidden[name] or closed[frame]
      or Shown(frame)) then
      table.insert(list, { name = name, label = entry.label, text = entry.text,
        info = entry.info, cell = entry.cell })
    elseif tab.Hosted(entry.scope) then
      table.insert(list, { name = name, text = entry.text, scope = entry.scope })
    end
  end
  local function Present(name)
    local frame = Frame(name)
    return frame and (tab.hidden[name] or closed[frame] or Shown(frame))
  end
  local found = {}
  pcall(tab.Scan, found, known)
  for n = 1, table.getn(found) do
    local entry = found[n]
    if Present(entry.name) and (not entry.holder or Present(entry.holder)) then
      table.insert(list, entry)
    end
  end
  return list
end

-- The button's picture: the one minimap.lua moved into its ring, else its
-- largest texture that is neither ring nor highlight.
function tab.Picture(button)
  local st = M.minimap and M.minimap.rimStyled[button]
  local region = st and st.icon
  if not region then
    local list = { button:GetRegions() }
    local best = 0
    local n
    for n = 1, table.getn(list) do
      local r = list[n]
      local path = r:GetObjectType() == "Texture" and r:GetTexture()
      if type(path) == "string" then
        local lower = string.lower(path)
        local width = tonumber(r:GetWidth()) or 0
        -- The dark backing disc (UI-Minimap-Background) can outsize the icon.
        if width > best and not string.find(lower, "border", 1, true)
          and not string.find(lower, "highlight", 1, true)
          and not string.find(lower, "background", 1, true) then
          region, best = r, width
        end
      end
    end
  end
  if not region and type(button.GetNormalTexture) == "function" then
    region = button:GetNormalTexture()
  end
  local path = region and region:GetTexture()
  if type(path) == "string" and path ~= "" then return path end
  return nil
end

function tab.SetIcon(slot, entry)
  local path, cell = nil, entry.cell
  if cell then
    path = micro.iconTexture
  elseif entry.scope then
    -- The logo that addon registered with its pages.
    path = UnrealUI.GetIntegratedSettingsIcon(entry.scope)
  else
    local button = Frame(entry.name)
    local ok, found = pcall(tab.Picture, button)
    if ok then path = found end
  end
  local key = tostring(path) .. ":" .. tostring(cell)
  if slot.iconKey == key then return end
  slot.iconKey = key
  if not path then
    slot.icon:Hide()
    return
  end
  slot.icon:SetTexture(path)
  if cell then
    slot.icon:SetTexCoord(micro.IconCoords(entry))
  elseif string.find(string.lower(path), "interface[\\/]icons[\\/]") then
    -- Only the client's icons carry a border; the uUI logo is drawn whole.
    slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  else
    slot.icon:SetTexCoord(0, 1, 0, 1)
  end
  -- The sheet's glyphs have a margin inside their cell.
  slot.iconRect.w = cell and micro.iconSize or tab.iconSize
  slot.iconRect.h = slot.iconRect.w
  slot.iconRect.y = tab.slotHeight / 2 - slot.iconRect.h / 2
  qa.SetSlotPlace(slot, slot.column, slot.rect.y)
  slot.icon:Show()
end

function tab.HideTip()
  local button = tab.tip
  if not button then return end
  tab.tip = nil
  micro.RunScript(Frame(button), "OnLeave")
  local tooltip = Global("GameTooltip")
  if tooltip then pcall(tooltip.Hide, tooltip) end
end

-- The icon's own tooltip, moved beside the tapped button.
function tab.ShowTip(entry, slot)
  local again = tab.tip == entry.name
  tab.HideTip()
  if again or not micro.RunScript(Frame(entry.name), "OnEnter") then return end
  tab.tip = entry.name
  local tooltip = Global("GameTooltip")
  if not tooltip then return end
  pcall(tooltip.ClearAllPoints, tooltip)
  pcall(tooltip.SetPoint, tooltip, "TOPRIGHT", slot.button, "BOTTOMRIGHT", 0, 0)
end

function tab.Tap(slot)
  local entry = slot.entry
  if not entry then return end
  slot.flashUntil = GetTime() + qa.flashTime
  if entry.scope then
    qa.Close()
    pcall(UnrealUI.OpenGameSettings, entry.scope)
    return
  end
  local script = not entry.info and micro.FinderScript(Frame(entry.name))
  if not script then
    tab.ShowTip(entry, slot)
    return
  end
  qa.Close()
  micro.RunScript(Frame(entry.name), script)
end

function tab.Slot(index)
  local slot = tab.slots[index]
  if slot then return slot end
  slot = qa.CreateSlot(qa.minimapPage, tab.iconSize,
    function() tab.Tap(tab.slots[index]) end, nil, tab.slotHeight)
  tab.slots[index] = slot
  return slot
end

-- Two columns; the rows close up when they would pass the panel's foot.
function tab.Place(entries)
  if not tab.slots then tab.slots = {} end
  local count = table.getn(entries)
  local rows = math.ceil(count / 2)
  local pitch = tab.pitch
  if rows * pitch > tab.room then pitch = tab.room / rows end
  local n
  for n = 1, count do
    local entry = entries[n]
    local slot = tab.Slot(n)
    slot.entry = entry
    local row = math.floor((n - 1) / 2)
    slot.column = n - row * 2
    qa.SetSlotPlace(slot, slot.column, tab.top + row * pitch)
    qa.SetText(slot.label, entry.label and M.L(entry.label) or entry.text
      or entry.name)
    slot.button:Show()
  end
  for n = count + 1, table.getn(tab.slots) do
    tab.slots[n].entry = nil
    tab.slots[n].button:Hide()
  end
  if not tab.empty then
    tab.empty = qa.Text(qa.minimapPage, 25, qa.grey, "CENTER",
      qa.width / 2, tab.top + 40, 500)
  end
  qa.SetText(tab.empty, count == 0 and M.L("NO_MINIMAP_ICONS") or "")
end

-- Every pass while the page is shown: icons come and go (mail, tracking).
function tab.Update()
  if not qa.minimapPage or not qa.k then return end
  local now = GetTime()
  if not tab.entries or now - tab.scannedAt >= tab.scanWait then
    tab.scannedAt = now
    if not tab.entries then tab.outside = nil end -- the page just opened
    tab.entries = tab.Entries()
    local names = {}
    local n
    for n = 1, table.getn(tab.entries) do names[n] = tab.entries[n].name end
    local signature = table.concat(names, ",")
    if signature ~= tab.signature then
      tab.signature = signature
      tab.Place(tab.entries)
    end
  end
  local n
  for n = 1, table.getn(tab.slots or {}) do
    local slot = tab.slots[n]
    if slot.entry then
      pcall(tab.SetIcon, slot, slot.entry)
      qa.Shade(slot)
    end
  end
end

-- On leaving the page or closing the drawer.
function tab.Reset()
  tab.HideTip()
  tab.entries = nil
end
