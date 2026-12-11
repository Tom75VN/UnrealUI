-- unrealUI :: mobile/durability.lua
--
-- Mobile client: the native armour durability figure. Its stock place (under
-- the minimap cluster) leaves the shield and ranged icons off the screen and
-- the rest under the zoom and Quick Menu buttons (emulator capture
-- 2026-12-05). The figure is moved onto an addon anchor left of the minimap,
-- with no background (user request 2026-12-05), and Edit Mode moves and
-- scales it. Art, colours and show / hide stay the client's.
--
-- Native widget (same capture): DurabilityFrame 60x65, art laid out from 12
-- left of it to 19 past its right and 11 below. UIParent_ManageFramePositions
-- (FrameXMLMobile/HUDDesign.lua) anchors it to MinimapCluster, so the anchor
-- is re-checked every frame.
--
-- "/uui durability [low|broken|off]" (core/commands.lua) previews damage.

if not UnrealUIMobile then return end

local M = UnrealUIMobile
local dur = {}
M.durability = dur

dur.MOVER_ID = "mobiledurability"
dur.NAME = "UnrealUIMobileDurabilityAnchor"
dur.width, dur.height = 124, 106
-- Left of the minimap and under the buff rows.
dur.x, dur.y = -176, -150
-- The figure a fifth larger than native, for a phone screen.
dur.scale = 1.2
-- The client clips the figure at the frame's right and bottom edges once it
-- is moved here, so the frame is widened to hold all of it. The head hangs
-- from the frame's top centre, so the layout is unchanged.
dur.frameWidth, dur.frameHeight = 100, 80
-- The drawn art's centre from that frame's centre, native units.
dur.artX, dur.artY = 3, 2
dur.testPeriod = 0.5

-- Alert index: 1 head, 2 shoulders, 3 chest, 4 waist, 5 legs, 6 feet,
-- 7 wrists, 8 hands, 9 main hand, 10 off hand, 11 ranged. Code 3 is damaged
-- (yellow), 4 broken (red) (client documentation GetInventoryAlertStatus).
dur.previews = {
  mixed = { 3, 0, 4, 0, 3, 0, 0, 4, 3, 4, 3 },
  low = { 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3 },
  broken = { 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4 },
}

local function Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

local function Shown(obj)
  local ok, v = pcall(obj.IsShown, obj)
  return ok and v and v ~= 0 and true or false
end

-- By name: a native read may hand back another wrapper of the same frame.
local function Anchored(frame)
  local ok, _, rel = pcall(frame.GetPoint, frame, 1)
  if not ok or not rel then return false end
  local okName, name = pcall(rel.GetName, rel)
  return okName and name == dur.NAME
end

function dur.Bind(frame)
  pcall(frame.SetParent, frame, dur.anchor)
  pcall(frame.SetScale, frame, dur.scale)
  pcall(frame.SetWidth, frame, dur.frameWidth)
  pcall(frame.SetHeight, frame, dur.frameHeight)
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "CENTER", dur.anchor, "CENTER", -dur.artX, -dur.artY)
  pcall(frame.SetFrameStrata, frame, "LOW")
  local ok, level = pcall(dur.anchor.GetFrameLevel, dur.anchor)
  if ok and level then pcall(frame.SetFrameLevel, frame, level + 1) end
  -- A camera drag starting on the figure must still turn the camera.
  pcall(frame.EnableMouse, frame, false)
end

function dur.Build()
  local anchor = CreateFrame("Frame", dur.NAME, UIParent)
  anchor:SetFrameStrata("LOW")
  anchor:SetWidth(dur.width)
  anchor:SetHeight(dur.height)
  anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", dur.x, dur.y)

  dur.anchor = anchor
end

-- Registered once the profile is loaded. Its own id: a desktop position of
-- the "durability" mover does not fit this screen.
function dur.Register()
  local U = UnrealUI
  if not U or not U.db or type(U.RegisterMover) ~= "function" then return false end
  if not Global("DurabilityFrame") then return false end
  dur.Build()
  U.RegisterMover(dur.MOVER_ID, dur.anchor, {
    label = U.L("MOVER_LABEL_DURABILITY"),
    default = { point = "TOPRIGHT", relativePoint = "TOPRIGHT",
                x = dur.x, y = dur.y },
    scalable = true,
  })
  if type(U.RegisterMoverSample) == "function" then
    U.RegisterMoverSample(dur.MOVER_ID, {
      isEmpty = function()
        local frame = Global("DurabilityFrame")
        return not frame or not Shown(frame)
      end,
      cells = { count = 1, inset = 8 },
    })
  end
  if type(U.GuardOnScreen) == "function" then
    U.GuardOnScreen(dur.anchor, { id = dur.MOVER_ID, fit = false,
      suspended = function() return U.IsUnlocked() end })
  end
  return true
end

-- Runs the client's own repaint, with `codes` standing in for the gear's
-- alert codes during that one call; nil repaints the real state.
function dur.Repaint(codes)
  local paint = Global("DurabilityFrame_SetAlerts")
  if type(paint) ~= "function" then return false end
  if not codes then return pcall(paint) end
  local real = GetInventoryAlertStatus
  GetInventoryAlertStatus = function(index) return codes[index] or 0 end
  local ok = pcall(paint)
  GetInventoryAlertStatus = real
  return ok
end

-- "/uui durability": the same word again, or no word while on, ends it.
-- Nothing is saved and no gear is touched.
function dur.Test(word)
  if word == "" then word = nil end
  if word == "off" or (dur.testing and (not word or word == dur.testing)) then
    dur.testing = nil
    dur.Repaint(nil)
    M.Print("durability test off")
    return
  end
  word = word or "mixed"
  if not dur.previews[word] then
    M.Print("/uui durability [low|broken|off]")
    return
  end
  if not dur.anchor or not dur.Repaint(dur.previews[word]) then
    M.Print("durability test: the figure is not available")
    return
  end
  dur.testing, dur.testAt = word, GetTime()
  M.Print("durability test: " .. word .. " - /uui durability off ends it")
end

function dur.Tick()
  local frame = Global("DurabilityFrame")
  if not frame then return end
  if not Anchored(frame) then dur.Bind(frame) end
  -- A real durability event repaints over the preview.
  if dur.testing and GetTime() - dur.testAt >= dur.testPeriod then
    dur.testAt = GetTime()
    dur.Repaint(dur.previews[dur.testing])
  end
end

-- One frame's work, named so the per-frame pcall below builds no closure.
function dur.Step()
  if not dur.registered then
    dur.registered = dur.Register()
    if not dur.registered then return end
  end
  dur.Tick()
end

local driver = CreateFrame("Frame", nil, UIParent)
driver:SetScript("OnUpdate", function()
  if dur.failed then return end
  local ok, err = pcall(dur.Step)
  if not ok then
    dur.failed = true
    M.Print("durability: " .. tostring(err))
  end
end)
