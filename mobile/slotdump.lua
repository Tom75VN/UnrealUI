-- unrealUI :: mobile/slotdump.lua
--
-- /uui slotdump: one-shot dump of every HUD action button for "why is this
-- macro slot square inside the round ring" reports (player screenshot
-- 2026-12-09). Per button: the slot, what the client says is in it (action
-- text, texture path, macro icon), every region (type, layer, path, size,
-- texcoord, shown) and roundbuttons.lua's state (strips, ring, square style).
-- Chat gets a header and up to MAX_CHAT macro buttons; everything is saved to
-- UnrealUIDiagDB.slotDump. Read-only: nothing on screen is changed.
-- This client has no GetActionInfo: the macro is found by GetActionText +
-- GetMacroInfo.

if not UnrealUIMobile or not UnrealUI then return end

local U, M = UnrealUI, UnrealUIMobile

local D = {
  MAX_DETAIL = 40,
  MAX_REGIONS = 40,
  MAX_MACROS = 36,
  MAX_CHAT = 3,
  PER_PREFIX = 12,
  PREFIXES = { "ActionButton", "BonusActionButton", "UnrealUIMobileActionButton" },
  BARS = { 3, 4, 5 },
}
U.SlotDump = D

-- Printable, bounded copy of any value (safe for SavedVariables).
function D.Str(value)
  if value == nil then return nil end
  local s = tostring(value)
  s = string.gsub(s, "[%c]", "?")
  s = string.gsub(s, "\"", "'")
  if string.len(s) > 140 then s = string.sub(s, 1, 137) .. "..." end
  return s
end

function D.Short(value)
  local s = D.Str(value) or "nil"
  s = string.gsub(s, "\\", "/")
  s = string.gsub(s, "^Interface/", "")
  if string.len(s) > 42 then s = ".." .. string.sub(s, -40) end
  return s
end

function D.Num(value)
  value = tonumber(value)
  if not value then return nil end
  return math.floor(value * 100 + 0.5) / 100
end

function D.Global(name)
  if getglobal then return getglobal(name) end
  if _G then return _G[name] end
  return nil
end

function D.Call(object, method, a, b)
  if not object or type(object[method]) ~= "function" then return nil end
  local ok, r1, r2, r3, r4 = pcall(object[method], object, a, b)
  if ok then return r1, r2, r3, r4 end
  return nil
end

function D.Fn(name, a, b)
  local fn = D.Global(name)
  if type(fn) ~= "function" then return nil end
  local ok, r1, r2, r3, r4 = pcall(fn, a, b)
  if ok then return r1, r2, r3, r4 end
  return nil
end

-- One region (Texture or FontString).
function D.Region(region)
  local C = D.Call
  local entry = {
    type = D.Str(C(region, "GetObjectType")),
    name = D.Str(C(region, "GetName")),
    layer = D.Str(C(region, "GetDrawLayer")),
    shown = C(region, "IsShown") and true or false,
    w = D.Num(C(region, "GetWidth")),
    h = D.Num(C(region, "GetHeight")),
    alpha = D.Num(C(region, "GetAlpha")),
  }
  if entry.type == "Texture" then
    entry.path = D.Str(C(region, "GetTexture"))
    local l, r, t, b = C(region, "GetTexCoord")
    if l then
      entry.coord = string.format("%.2f,%.2f,%.2f,%.2f",
        tonumber(l) or 0, tonumber(r) or 0, tonumber(t) or 0, tonumber(b) or 0)
    end
    local cr, cg, cb = C(region, "GetVertexColor")
    if cr then
      entry.color = string.format("%.2f,%.2f,%.2f",
        tonumber(cr) or 0, tonumber(cg) or 0, tonumber(cb) or 0)
    end
  elseif entry.type == "FontString" then
    entry.text = D.Str(C(region, "GetText"))
  end
  return entry
end

-- The macro whose name equals the slot's action text.
function D.MacroOf(text)
  if not text or text == "" or type(GetMacroInfo) ~= "function" then return nil end
  local i
  for i = 1, D.MAX_MACROS do
    local ok, name, icon, body = pcall(GetMacroInfo, i)
    if ok and name and name == text then
      return {
        index = i,
        icon = D.Str(icon),
        iconType = type(icon),
        bodyStart = D.Str(body and string.sub(tostring(body), 1, 40)),
      }
    end
  end
  return { index = false }
end

-- What the client says is in the slot.
function D.Action(slot)
  local out = { slot = slot }
  if not slot then return out end
  local text = D.Fn("GetActionText", slot)
  local tex = D.Fn("GetActionTexture", slot)
  out.has = D.Fn("HasAction", slot) and true or false
  out.text = D.Str(text)
  out.texture = D.Str(tex)
  out.textureType = type(tex)
  out.consumable = D.Fn("IsConsumableAction", slot) and true or false
  out.usable = D.Fn("IsUsableAction", slot) and true or false
  out.macro = D.MacroOf(text)
  return out
end

-- roundbuttons.lua's state for one button.
function D.Round(name)
  local round = M.roundButtons
  local out = { roundButtons = type(round) == "table" }
  if not out.roundButtons then return out end
  out.indexed = round.index and round.index[name] or false
  local st = round.state and round.state[name]
  out.built = st and true or false
  local bar = M.hudBar
  if type(bar) == "table" and bar.ButtonStyle then
    local ok, spec = pcall(bar.ButtonStyle, name)
    if ok and type(spec) == "table" then
      out.style = "square slotBackground=" .. tostring(spec.slotBackground)
        .. " border=" .. tostring(spec.border)
    elseif ok then
      out.style = "round (no square spec)"
    else
      out.style = "error"
    end
  else
    out.style = "no hudBar"
  end
  if not st then return out end
  out.stripPath = D.Str(st.stripPath)
  out.stripPass, out.pass = st.stripPass, st.pass
  out.size, out.scale = D.Num(st.size), D.Num(st.scale)
  out.tint, out.view, out.disc = st.tint, st.view, st.disc
  local shown, n = 0, 0
  for n = 1, table.getn(st.strips or {}) do
    if D.Call(st.strips[n], "IsShown") then shown = shown + 1 end
  end
  out.stripsShown, out.stripsTotal = shown, table.getn(st.strips or {})
  if st.strips and st.strips[1] then out.strip1 = D.Region(st.strips[1]) end
  if st.ring then out.ring = D.Region(st.ring) end
  local sq = st.square
  out.squareOn = sq and sq.on and true or false
  if sq then
    out.squareInset = D.Num(sq.inset)
    if sq.icon then out.squareIcon = D.Region(sq.icon) end
    if sq.face then out.squareFace = D.Region(sq.face) end
    if sq.ring then out.squareRing = D.Region(sq.ring) end
  end
  return out
end

-- Everything about one named button; nil when it does not exist.
function D.Button(name, detail)
  local C = D.Call
  local button = D.Global(name)
  if type(button) ~= "table" then return nil end
  local out = {
    name = name,
    type = D.Str(C(button, "GetObjectType")),
    shown = C(button, "IsShown") and true or false,
    visible = C(button, "IsVisible") and true or false,
    w = D.Num(C(button, "GetWidth")),
    h = D.Num(C(button, "GetHeight")),
    scale = D.Num(C(button, "GetEffectiveScale")),
    alpha = D.Num(C(button, "GetAlpha")),
    parent = D.Str(C(C(button, "GetParent"), "GetName")),
    strata = D.Str(C(button, "GetFrameStrata")),
    level = C(button, "GetFrameLevel"),
    id = C(button, "GetID"),
    uuiSlot = button.uuiSlot,
    action = button.action,
  }
  local slot = button.uuiSlot
  if not slot and type(ActionButton_GetPagedID) == "function" then
    local ok, id = pcall(ActionButton_GetPagedID, button)
    if ok then slot = id end
  end
  out.act = D.Action(slot or out.id)
  out.round = D.Round(name)
  local icon = D.Global(name .. "Icon")
  if icon then out.nativeIcon = D.Region(icon) end

  if detail then
    out.regions = {}
    local ok, list = pcall(function() return { button:GetRegions() } end)
    if ok then
      local count, i = table.getn(list), 1
      out.regionCount = count
      for i = 1, math.min(count, D.MAX_REGIONS) do
        table.insert(out.regions, D.Region(list[i]))
      end
    end
    out.state = {}
    local getters = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture",
      "GetCheckedTexture", "GetDisabledTexture" }
    local g
    for g = 1, table.getn(getters) do
      local tex = C(button, getters[g])
      out.state[getters[g]] = tex and D.Region(tex) or false
    end
  end
  return out
end

function D.Names()
  local names = {}
  local p, i, b
  for p = 1, table.getn(D.PREFIXES) do
    for i = 1, D.PER_PREFIX do table.insert(names, D.PREFIXES[p] .. i) end
  end
  for b = 1, table.getn(D.BARS) do
    for i = 1, D.PER_PREFIX do
      table.insert(names, "UnrealUIMobileBar" .. D.BARS[b] .. "Button" .. i)
    end
  end
  return names
end

function D.Environment()
  local env = {
    android = D.Fn("IsAndroidClient") and true or false,
    screenW = D.Num(D.Call(UIParent, "GetWidth")),
    screenH = D.Num(D.Call(UIParent, "GetHeight")),
    uiScale = D.Num(D.Call(UIParent, "GetEffectiveScale")),
  }
  if type(GetBuildInfo) == "function" then
    local ok, version, build = pcall(GetBuildInfo)
    if ok then env.build = D.Str(tostring(version) .. " " .. tostring(build)) end
  end
  if type(GetAddOnMetadata) == "function" then
    local ok, v = pcall(GetAddOnMetadata, "unrealUI", "Version")
    if ok then env.unrealUIVersion = D.Str(v) end
  end
  -- Enabled addons, which could restyle or hook action buttons.
  env.addons = {}
  if type(GetNumAddOns) == "function" and type(GetAddOnInfo) == "function" then
    local i
    for i = 1, math.min(GetNumAddOns() or 0, 60) do
      local ok, name, _, _, enabled = pcall(GetAddOnInfo, i)
      if ok and name and enabled then table.insert(env.addons, D.Str(name)) end
    end
  end
  if type(M.hudBar) == "table" and M.hudBar.Styled then
    local ok, styled = pcall(M.hudBar.Styled)
    if ok then env.barStyled = styled and true or false end
  end
  return env
end

function D.Line(b)
  local act, r = b.act or {}, b.round or {}
  local mark = "-"
  if act.text and act.text ~= "" then mark = "M:" .. act.text end
  local look = "not-rounded"
  if r.squareOn then
    look = "SQUARE-style"
  elseif r.built then
    look = "round " .. tostring(r.stripsShown) .. "/" .. tostring(r.stripsTotal)
  end
  local macroIcon = act.macro and act.macro.icon and D.Short(act.macro.icon) or "-"
  local short = string.gsub(b.name, "UnrealUIMobile", "UUI")
  return string.format("%s s=%s %s %s tex=%s mIcon=%s nat=%s %sx%s",
    short, tostring(act.slot), mark, look, D.Short(act.texture), macroIcon,
    (b.nativeIcon and b.nativeIcon.shown) and "ON" or "off",
    tostring(b.w), tostring(b.h))
end

function D.Run()
  local env = D.Environment()
  local buttons, lines = {}, {}
  local detailed = 0
  local names = D.Names()
  local i
  for i = 1, table.getn(names) do
    local frame = D.Global(names[i])
    if type(frame) == "table" then
      -- Full detail for what is on screen or holds a macro; the rest is brief.
      local shown = D.Call(frame, "IsShown") and true or false
      local text = frame.uuiSlot and D.Fn("GetActionText", frame.uuiSlot) or nil
      local macro = text and text ~= ""
      local detail = (shown or macro) and detailed < D.MAX_DETAIL
      local entry = D.Button(names[i], detail)
      if entry then
        if detail then detailed = detailed + 1 end
        table.insert(buttons, entry)
        -- Chat gets macro buttons only; the rest is in the file.
        local act = entry.act or {}
        if act.text and act.text ~= "" then table.insert(lines, D.Line(entry)) end
      end
    end
  end

  U.SaveDiagnostic("slotDump", { version = "v1", environment = env, buttons = buttons })

  U.Print(string.format("slotdump: %d buttons, %d with a macro, unrealUI %s",
    table.getn(buttons), table.getn(lines), tostring(env.unrealUIVersion)))
  local shownLines = math.min(table.getn(lines), D.MAX_CHAT)
  for i = 1, shownLines do U.Print(lines[i]) end
  if table.getn(lines) > shownLines then
    U.Print("+" .. (table.getn(lines) - shownLines) .. " more macro buttons in the file")
  end
  -- Azeroth writes SavedVariables on demand.
  local written = type(SaveVariablesNow) == "function" and pcall(SaveVariablesNow)
  U.Print(written and "slotdump: saved to file." or
    "slotdump: saved -- /reload to write " .. U.SavedVariablesHint())
end
