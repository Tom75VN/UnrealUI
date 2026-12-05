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

-- Lower-case parts of minimap children's names that are not icons: map pins,
-- the map's own controls and this addon's frames.
tab.notIcons = { "pin", "note", "minimapzoom", "minimapzone", "minimaptoggle",
  "minimapworldmap", "minimapbackdrop", "gametime", "unrealui" }

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Shown(obj)
  local ok, v = pcall(obj.IsShown, obj)
  return ok and v and true or false
end

-- Another addon's button on the map: a named child with a click script.
function tab.LooksLikeButton(frame)
  local name = frame:GetName()
  if type(name) ~= "string" then return nil end
  local lower = string.lower(name)
  if not (string.find(lower, "button", 1, true)
    or string.find(lower, "icon", 1, true)
    or string.find(lower, "minimap", 1, true)) then return nil end
  local n
  for n = 1, table.getn(tab.notIcons) do
    if string.find(lower, tab.notIcons[n], 1, true) then return nil end
  end
  -- Pins are smaller than any button, panels larger.
  local width = tonumber(frame:GetWidth()) or 0
  if width < 18 or width > 80 then return nil end
  if not micro.FinderScript(name) then return nil end
  return name
end

function tab.Scan(list, known)
  local parents = { "Minimap", "MinimapBackdrop", "MinimapCluster" }
  local p
  for p = 1, table.getn(parents) do
    local parent = Global(parents[p])
    if parent then
      local children = { parent:GetChildren() }
      local n
      for n = 1, table.getn(children) do
        local ok, name = pcall(tab.LooksLikeButton, children[n])
        if ok and name and not known[name] then
          known[name] = true
          local text = string.gsub(name, "^LibDBIcon10_", "")
          text = string.gsub(text, "_?Mini[Mm]ap", "")
          text = string.gsub(text, "Button$", "")
          -- The client's own frames are named MiniMap...
          table.insert(list, { name = name, text = text ~= "" and text or name,
            addon = string.find(string.lower(name), "minimap", 1, true) ~= 1 })
        end
      end
    end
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
    local frame = entry.addon and Global(entry.name)
    if frame and Shown(frame) then
      tab.hidden[entry.name] = true
      pcall(frame.Hide, frame)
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
  local found = {}
  pcall(tab.Scan, found, known)
  for n = 1, table.getn(found) do
    local frame = Global(found[n].name)
    if frame and (tab.hidden[found[n].name] or closed[frame] or Shown(frame)) then
      table.insert(list, found[n])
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
    local button = Global(entry.name)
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
  micro.RunScript(button, "OnLeave")
  local tooltip = Global("GameTooltip")
  if tooltip then pcall(tooltip.Hide, tooltip) end
end

-- The icon's own tooltip, moved beside the tapped button.
function tab.ShowTip(entry, slot)
  local again = tab.tip == entry.name
  tab.HideTip()
  if again or not micro.RunScript(entry.name, "OnEnter") then return end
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
  local script = not entry.info and micro.FinderScript(entry.name)
  if not script then
    tab.ShowTip(entry, slot)
    return
  end
  qa.Close()
  micro.RunScript(entry.name, script)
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
