-- unrealUI :: core/zonetext.lua
--
-- The zone name shown on screen when entering a zone, both clients. The client
-- draws ZoneTextString twice: in its place, and again beside it in plain dark
-- blue (user report 2026-12-29). The world map's hovered name has the same
-- defect (knowledge.json / map.area_label_drawn_twice): the copy follows the
-- native text, and fading the native label does not reliably hide it. So the
-- text itself is taken: ZoneTextString is emptied and a label of ours on the
-- same frame, which keeps the client's own fade, shows the name.
--
-- Not runtime-verified: that this copy also follows ZoneTextString's text.
-- Whatever cannot be read or built leaves the native text as it is.

if not UnrealUI then return end
local U = UnrealUI

local Z = {}
U.zoneText = Z

local function Read(object, method)
  local read = object[method]
  if not read then return nil end
  local ok, a, b, c = pcall(read, object)
  if ok then return a, b, c end
  return nil
end

-- The native string's centre relative to its frame's, as plain numbers: no
-- anchor on a client-owned region (reference/native-frames.md).
local function CentreOffset(frame, native)
  local l, r = tonumber(Read(native, "GetLeft")), tonumber(Read(native, "GetRight"))
  local t, b = tonumber(Read(native, "GetTop")), tonumber(Read(native, "GetBottom"))
  local fl, fr = tonumber(Read(frame, "GetLeft")), tonumber(Read(frame, "GetRight"))
  local ft, fb = tonumber(Read(frame, "GetTop")), tonumber(Read(frame, "GetBottom"))
  if not (l and r and t and b and fl and fr and ft and fb) then return 0, 0 end
  return (l + r - fl - fr) / 2, (t + b - ft - fb) / 2
end

-- Called with the native text still in place, so its size can be measured.
function Z.Build(frame, native, text)
  if Z.label or Z.failed then return Z.label end
  Z.failed = true
  local path, size = Read(native, "GetFont")
  size = tonumber(size)
  if type(path) ~= "string" or path == "" or not size or size <= 0 then return nil end

  local made, label = pcall(frame.CreateFontString, frame, nil, "ARTWORK")
  if not made or not label then return nil end
  local function Face(height)
    return pcall(label.SetFont, label, path, height, "THICKOUTLINE") and
      Read(label, "GetFont") ~= nil
  end
  if not Face(size) then return nil end
  -- SetFont can draw larger than a font object at the same number
  -- (modules/worldmap.lua EnsureZoneLabel): match the native width.
  pcall(label.SetText, label, text)
  local wanted = tonumber(Read(native, "GetStringWidth"))
  local drawn = tonumber(Read(label, "GetStringWidth"))
  if wanted and drawn and wanted > 0 and drawn > 0 and
     math.abs(drawn - wanted) > wanted * 0.05 then
    Face(math.max(6, math.floor(size * wanted / drawn + 0.5)))
  end
  U.ClearTextShadow(label)
  pcall(label.SetJustifyH, label, "CENTER")
  local x, y = CentreOffset(frame, native)
  if not pcall(label.SetPoint, label, "CENTER", frame, "CENTER", x, y) then return nil end

  -- The line under the name hangs from the native string: emptied, it keeps
  -- the height of one line.
  local height = tonumber(Read(native, "GetHeight"))
  if not height or height <= 0 then height = size end
  pcall(native.SetHeight, native, height)

  Z.failed = nil
  Z.label = label
  return label
end

-- Runs only while the banner is shown, after the client's own handler. The
-- client writes the name first and colours it later, so both are followed.
function Z.Sync()
  local frame, native = Z.frame, Z.native
  local text = Read(native, "GetText")
  if type(text) == "string" and text ~= "" then
    local label = Z.Build(frame, native, text)
    if not label then return end
    if text ~= Z.text then
      if not pcall(label.SetText, label, text) then return end
      Z.text = text
    end
    pcall(native.SetText, native, "")
  end
  local label = Z.label
  if not label then return end
  local r, g, b = Read(native, "GetTextColor")
  if tonumber(r) and tonumber(g) and tonumber(b) and
     (r ~= Z.r or g ~= Z.g or b ~= Z.b) then
    Z.r, Z.g, Z.b = r, g, b
    pcall(label.SetTextColor, label, r, g, b)
  end
end

local P = U.RegisterModule("zonetext")

function P:OnEnable()
  local frame, native = U.G("ZoneTextFrame"), U.G("ZoneTextString")
  if not frame or not native or not native.GetText or not native.SetText then return end
  Z.frame, Z.native = frame, native
  U.PostHookScript(frame, "OnShow", Z.Sync)
  U.PostHookScript(frame, "OnUpdate", Z.Sync)
  if Read(frame, "IsShown") then Z.Sync() end
end
