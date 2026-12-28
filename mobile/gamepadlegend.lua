-- unrealUI :: mobile/gamepadlegend.lua
--
-- Both clients (desktop: modules/gamepadhost.lua): button glyphs on the client's own gamepad texts. User rule:
-- in gamepad mode a pad button is always shown as its glyph, never as a
-- letter.
--
-- Found with debug hooks (emulator 2026-12-05): the cursor strip ("A Select
-- B Back" under a tip or window) is GamepadLegendFrame (TOOLTIP strata, made
-- on its first update), one FontString GamepadLegendFrameText, filled by the
-- global GamepadLegend_Update from GamepadLegend_Entries ({ glyph, label }
-- pairs; the glyph is GamepadGlyph_GetText's colored letter, "|cff6fd66fA|r").
-- All in Interface/FrameXMLShared/Gamepad.lua, called through globals.
-- GetText returns that text without its color codes ("A Select    B Back"),
-- so the line is rebuilt from the entries (GamepadLegend_Entries is wrapped),
-- not parsed from the text.
-- A FontString does not draw "|T...|t" here (raw text, measured), so the
-- letters cannot be swapped inside the text: the client's text is hidden and
-- the same line is drawn beside it with the pad bar's glyph art.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUI or not (UnrealUIMobile or UnrealUI.padHost) then return end

local G = {
  M = UnrealUIMobile or UnrealUI.padHost,
  U = UnrealUI,
  glyph = 1.35,       -- glyph size over the font height
  settle = 0.25,      -- seconds the strip must stay before it is drawn
  -- The client's texts that write pad letters. scale: the drawn line's size
  -- over the client's (user, 2026-12-05: larger for the small phone screen).
  -- background: the client's backdrop, hidden and drawn again around the
  -- larger line, top edge kept (a taller client frame grows into the window
  -- above it).
  targets = {
    -- glyph: 50% over the shared size (user: strip glyphs larger).
    { name = "GamepadLegendFrameText", entries = true, scale = 1.5,
      glyph = 2.025, background = "GamepadLegendFrameBg" },
    -- The HUD interact button's hint (InteractFrame), from
    -- GamepadHint_UpdateInteract; its buttons are caught as it asks for them.
    -- corner: centred this far inside the parent's top right corner instead,
    -- over the icon (InteractFrame and InteractButton share size and centre;
    -- user 2026-12-05).
    { name = "InteractGamepadHint", capture = "GamepadHint_UpdateInteract", scale = 2,
      corner = 2, owner = "InteractButton" },
    { name = "GamepadCursorHighlightHint", scale = 1.5 },
  },
  ids = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS",
    "BACK", "START", "DU", "DD", "DL", "DR" },
}
G.M.gamepadLegend = G

function G.Get(object, method, a)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, r1, r2, r3 = pcall(fn, object, a)
  if ok then return r1, r2, r3 end
  return nil
end

-- Exact arguments only: explicit trailing nils are not "no argument" on
-- this client (mobile-client.md, "Explicit trailing nils"; SetTextColor with
-- padded nils drew nothing, emulator 2026-12-05).
function G.Set(object, method, a, b, c)
  local fn = object and object[method]
  if not fn then return end
  if c ~= nil then pcall(fn, object, a, b, c)
  elseif b ~= nil then pcall(fn, object, a, b)
  elseif a ~= nil then pcall(fn, object, a)
  else pcall(fn, object) end
end

-- Tokens ------------------------------------------------------------------------

-- What the client writes for each button, in its current glyph style.
function G.Tokens()
  local fn = G.original or G.U.G("GamepadGlyph_GetText")
  if type(fn) ~= "function" then return nil end
  local list = {}
  local n
  for n = 1, table.getn(G.ids) do
    local ok, text = pcall(fn, G.ids[n])
    if ok and type(text) == "string" and text ~= "" then
      local token = { id = G.ids[n], text = text, name = G.Plain(text),
        colored = string.find(text, "|c", 1, true) == 1 }
      local _, _, r, g, b = string.find(text, "^|c%x%x(%x%x)(%x%x)(%x%x)")
      if r then
        token.r, token.g, token.b = tonumber(r, 16) / 255,
          tonumber(g, 16) / 255, tonumber(b, 16) / 255
      end
      table.insert(list, token)
    end
  end
  return list
end

-- Read again when the pad family may have changed; the glyph art follows.
function G.Refresh()
  local bar = G.M.gamepadBar
  if bar then bar.SetFamily(G.U.Gamepad.Detect()) end
  G.tokens = G.Tokens()
  local n
  for n = 1, table.getn(G.lines) do G.lines[n].text = nil end
end

function G.NameOf(id)
  local n
  for n = 1, table.getn(G.tokens or {}) do
    if G.tokens[n].id == id then return G.tokens[n].name end
  end
  return nil
end

-- Without color codes and outer spaces.
function G.Plain(text)
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text
end

-- The button of a text that is its letter alone, drawn in the token's color.
function G.Letter(region, text)
  local plain = G.Plain(text)
  local n
  for n = 1, table.getn(G.tokens) do
    local token = G.tokens[n]
    if token.r and token.name == plain then
      local r, g, b = G.Get(region, "GetTextColor")
      if r and math.abs(r - token.r) < 0.08 and math.abs(g - token.g) < 0.08
        and math.abs(b - token.b) < 0.08 then
        return token.id
      end
    end
  end
  return nil
end

-- Only a colored letter marks a text as naming a button.
function G.Marked(text)
  local n
  for n = 1, table.getn(G.tokens) do
    local token = G.tokens[n]
    if token.colored and string.find(text, token.text, 1, true) then return true end
  end
  return false
end

-- A plain name ("RT", "VIEW") counts only as a word of its own; a single
-- plain letter never does.
function G.Next(text, from)
  local best, bestEnd, bestId
  local n
  for n = 1, table.getn(G.tokens) do
    local token = G.tokens[n]
    local at = from
    while token.colored or string.len(token.text) > 1 do
      local first, last = string.find(text, token.text, at, true)
      if not first then break end
      local before = first > 1 and string.sub(text, first - 1, first - 1) or " "
      local after = last < string.len(text) and string.sub(text, last + 1, last + 1) or " "
      if token.colored or (before == " " and after == " ") then
        if not best or first < best then best, bestEnd, bestId = first, last, token.id end
        break
      end
      at = last + 1
    end
  end
  return best, bestEnd, bestId
end

function G.Parse(text)
  local parts = {}
  local function Words(value)
    value = string.gsub(value, "|c%x%x%x%x%x%x%x%x", "")
    value = string.gsub(value, "|r", "")
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    -- A combination's "+" between two glyphs stays as text.
    if value ~= "" then table.insert(parts, { text = value }) end
  end
  local from = 1
  while true do
    local first, last, id = G.Next(text, from)
    if not first then break end
    Words(string.sub(text, from, first - 1))
    table.insert(parts, { id = id })
    from = last + 1
  end
  Words(string.sub(text, from))
  return parts
end

-- The pieces of a line: glyph ids and words. Nil when it names no button.
function G.Parts(line, text)
  local parts
  if line.entries then
    local list = G.entries
    if type(list) ~= "table" then return nil end
    parts = {}
    local n
    for n = 1, table.getn(list) do
      local entry = list[n]
      if type(entry) == "table" and type(entry[1]) == "string" then
        local glyphs = G.Parse(entry[1])
        local i
        for i = 1, table.getn(glyphs) do table.insert(parts, glyphs[i]) end
        if type(entry[2]) == "string" and entry[2] ~= "" then
          table.insert(parts, { text = entry[2] })
        end
      end
    end
  elseif line.capture then
    -- The plain text with each asked-for button's letter in turn as a glyph.
    local ids = G.captured[line.capture]
    if type(ids) ~= "table" then return nil end
    parts = {}
    local from = 1
    local n
    for n = 1, table.getn(ids) do
      local name = G.NameOf(ids[n])
      local first, last
      if name then first, last = string.find(text, name, from, true) end
      if first then
        local words = string.gsub(string.sub(text, from, first - 1), "^%s*(.-)%s*$", "%1")
        if words ~= "" then table.insert(parts, { text = words }) end
        table.insert(parts, { id = ids[n] })
        from = last + 1
      end
    end
    local rest = string.gsub(string.sub(text, from), "^%s*(.-)%s*$", "%1")
    if rest ~= "" then table.insert(parts, { text = rest }) end
  else
    local letter = not G.Marked(text) and G.Letter(line.source, text)
    parts = letter and { { id = letter } } or G.Parse(text)
  end
  local n
  for n = 1, table.getn(parts) do
    if parts[n].id then return parts end
  end
  return nil
end

-- Only A and B: every window has those, so the strip says nothing and is left
-- out (user, 2026-12-13).
function G.Basic(parts)
  local n
  for n = 1, table.getn(parts) do
    local id = parts[n].id
    if id and id ~= "A" and id ~= "B" then return false end
  end
  return true
end

-- The pad keyboard labels its own keys, so its strip is left out too (user,
-- 2026-12-13).
function G.Typing()
  local keyboard = G.U.G("GamepadKeyboardFrame")
  local shown = keyboard and G.Get(keyboard, "IsVisible")
  return shown and shown ~= 0
end

-- Drawing -----------------------------------------------------------------------

G.lines = {}

-- Whether the button a text belongs to is gone. The client hides InteractButton
-- when there is nothing to interact with but leaves InteractFrame shown
-- (emulator probe 2026-12-05), so the glyph has to follow the button.
function G.Gone(line)
  local owner = line.owner and G.U.G(line.owner)
  if not owner then return false end
  local up = G.Get(owner, "IsVisible")
  return not up or up == 0
end

-- Hide() is used, not SetAlpha(0): alpha set on a client region is not
-- always honoured (widgets.region_walk_wrapper_hide_honoured_setalpha_ignored).
function G.Restore(line)
  if line.hidden then
    line.hidden = false
    if not G.Gone(line) then G.Set(line.source, "Show") end
    G.Set(line.background, "Show")
  end
  if line.row then line.row:Hide() end
  line.text = nil
  line.since = nil
end

function G.Piece(line, kind, index)
  local pool = line[kind]
  if not pool[index] then
    if kind == "textures" then
      pool[index] = line.row:CreateTexture(nil, "OVERLAY")
    else
      pool[index] = line.row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    end
  end
  return pool[index]
end

function G.Draw(line, parts)
  local bar = G.M.gamepadBar
  local source = line.source
  local path, size, flags = G.Get(source, "GetFont")
  if not bar or not path or type(size) ~= "number" or size <= 0 then return false end
  local parent = G.Get(source, "GetParent")
  if not parent then return false end
  if not line.row then
    -- A child of the client's frame: shown and hidden with it.
    line.row = CreateFrame("Frame", nil, parent)
    line.textures, line.strings = {}, {}
    local level = G.Get(parent, "GetFrameLevel")
    -- A corner glyph lies over the client's button, itself a child.
    if level then G.Set(line.row, "SetFrameLevel", level + (line.corner and 5 or 1)) end
    if line.background then
      line.bg = line.row:CreateTexture(nil, "BACKGROUND")
      line.bg:SetAllPoints(line.row)
      line.bg:SetTexture(0, 0, 0, 0.6)
    end
  end
  G.Set(line.row, "SetScale", line.scale or 1)

  local glyph = math.floor(math.max(size * (line.glyph or G.glyph),
    bar.GlyphSide(line.row)) + 0.5)
  -- The client colors its words inline; its base color is not theirs.
  local r, g, b = 1, 1, 1
  if not line.entries then r, g, b = G.Get(source, "GetTextColor") end
  -- Margins inside the drawn backdrop.
  local padX = line.background and math.floor(size * 0.6 + 0.5) or 0
  local padY = line.background and math.floor(size * 0.3 + 0.5) or 0
  local x, textures, strings, previous = 0, 0, 0, nil
  local n
  for n = 1, table.getn(parts) do
    local part, piece, width = parts[n], nil, glyph
    if part.id then
      textures = textures + 1
      piece = G.Piece(line, "textures", textures)
      bar.Glyph(piece, part.id)
      piece:SetWidth(glyph)
      piece:SetHeight(glyph)
      -- Wide gap between entries, narrow one after a "+".
      if previous == "text" then x = x + size * 0.9 end
    else
      strings = strings + 1
      piece = G.Piece(line, "strings", strings)
      if r then G.Set(piece, "SetTextColor", r, g, b) end
      piece:SetText(part.text)
      width = G.Get(piece, "GetStringWidth") or 0
      if previous then x = x + size * 0.25 end
    end
    piece:ClearAllPoints()
    piece:SetPoint("LEFT", line.row, "LEFT", padX + x, 0)
    piece:Show()
    x = x + width
    previous = part.id and "glyph" or "text"
  end
  for n = textures + 1, table.getn(line.textures) do line.textures[n]:Hide() end
  for n = strings + 1, table.getn(line.strings) do line.strings[n]:Hide() end

  line.row:SetWidth(math.max(x + padX * 2, 1))
  line.row:SetHeight(glyph + padY * 2)
  line.row:ClearAllPoints()
  if line.corner then
    -- Offsets are in the row's own scaled units.
    local inset = line.corner / (line.scale or 1)
    line.row:SetPoint("CENTER", parent, "TOPRIGHT", -inset, -inset)
  elseif line.background then
    -- Hangs from the client frame's top edge, centred on it.
    line.row:SetPoint("TOP", parent, "TOP", 0, 0)
  else
    local justify = G.Get(source, "GetJustifyH")
    local anchor = (justify == "LEFT" or justify == "RIGHT") and justify or "CENTER"
    line.row:SetPoint(anchor, source, anchor, 0, 0)
  end
  return true
end

-- Follows the client's text: redrawn when it changes, given back when it no
-- longer names a button.
function G.Update(line)
  local source = line.source
  local text = G.Get(source, "GetText")
  local parent = G.Get(source, "GetParent")
  local visible = G.Get(parent, "IsVisible")
  -- A hidden frame keeps the state: its text stays hidden for the next show.
  if not visible or visible == 0 then
    if line.row then line.row:Hide() end
    line.since = nil
    return
  end
  if G.Gone(line) then
    if line.row then line.row:Hide() end
    local shown = G.Get(source, "IsShown")
    if shown and shown ~= 0 then
      line.hidden = true
      G.Set(source, "Hide")
    end
    return
  end
  local parts = type(text) == "string" and text ~= "" and G.Parts(line, text)
  if not parts then
    if line.hidden or (line.row and line.row:IsShown()) then G.Restore(line) end
    return
  end
  if line.entries and (G.Basic(parts) or G.Typing()) then
    if line.row then line.row:Hide() end
    line.hidden = true
    line.text = nil
    line.since = nil
    G.Set(source, "Hide")
    G.Set(line.background, "Hide")
    return
  end
  -- The strip appears only once it has stayed: a D-pad press at a window's
  -- edge takes the client's cursor elsewhere until windowpad.lua brings it
  -- back, and its strip flashed for that moment (screenrecord 2026-12-13).
  -- One already up changes at once.
  local up = line.row and G.Get(line.row, "IsShown")
  if line.entries and (not up or up == 0) then
    local now = GetTime()
    line.since = line.since or now
    if now - line.since < G.settle then
      line.hidden = true
      line.text = nil
      G.Set(source, "Hide")
      G.Set(line.background, "Hide")
      return
    end
  end
  if text ~= line.text then
    local ok, drawn = pcall(G.Draw, line, parts)
    if not ok or not drawn then
      G.Restore(line)
      return
    end
    line.text = text
  end
  -- Every time: the client shows its text again on its own updates (seen on
  -- the interact hint, emulator 2026-12-05).
  line.hidden = true
  G.Set(source, "Hide")
  G.Set(line.background, "Hide")
  line.row:Show()
end

-- Driver ------------------------------------------------------------------------

-- The client makes its texts late (the strip on its first update).
function G.Resolve()
  local n
  for n = 1, table.getn(G.targets) do
    local target = G.targets[n]
    if not target.line then
      local source = G.U.G(target.name)
      if source then
        target.line = { source = source, entries = target.entries,
          capture = target.capture, scale = target.scale, glyph = target.glyph,
          corner = target.corner, owner = target.owner,
          background = target.background and G.U.G(target.background) }
        table.insert(G.lines, target.line)
      end
    end
  end
end

function G.Sync()
  local pad = G.M.gamepad
  if not pad or not pad.IsOn() then
    if G.on then
      G.on = false
      local n
      for n = 1, table.getn(G.lines) do G.Restore(G.lines[n]) end
    end
    return
  end
  if not G.on then
    G.on = true
    G.Refresh()
  end
  if not G.tokens then return end
  G.Resolve()
  local n
  for n = 1, table.getn(G.lines) do G.Update(G.lines[n]) end
end

-- Right after the client fills its text, so the letters never show; the
-- per-frame check covers updates that come another way.
function G.PostHook(name)
  local original = G.U.G(name)
  if type(original) ~= "function" then return end
  -- Arguments passed through as given (lua.posthook_global_fixed_arity_breaks_vararg_frameXML).
  G.U.SetG(name, function(...)
    local r1, r2, r3 = original(...)
    pcall(G.Sync)
    return r1, r2, r3
  end)
end

G.original = G.U.G("GamepadGlyph_GetText")
G.PostHook("GamepadLegend_Update")

-- The buttons a client function asks glyph text for, while it runs.
G.captured = {}
function G.Capture(name)
  local original = G.U.G(name)
  if type(original) ~= "function" then return end
  G.U.SetG(name, function(...)
    local ids = {}
    G.capturing = ids
    local ok, r1, r2, r3 = pcall(original, ...)
    G.capturing = nil
    G.captured[name] = ids
    pcall(G.Sync)
    if not ok then error(r1, 0) end
    return r1, r2, r3
  end)
end

if type(G.original) == "function" then
  G.U.SetG("GamepadGlyph_GetText", function(id, ...)
    if G.capturing and type(id) == "string" then table.insert(G.capturing, id) end
    return G.original(id, ...)
  end)
end
do
  local n
  for n = 1, table.getn(G.targets) do
    if G.targets[n].capture then G.Capture(G.targets[n].capture) end
  end
end

-- The strip's entries as the client last built them.
G.entriesFn = G.U.G("GamepadLegend_Entries")
if type(G.entriesFn) == "function" then
  G.U.SetG("GamepadLegend_Entries", function(...)
    local list, r2, r3 = G.entriesFn(...)
    G.entries = list
    return list, r2, r3
  end)
end

G.driver = CreateFrame("Frame")
G.lastTick = 0
-- Off the clock: arg1 can hold the last event's text, an error to add
-- (scripts.onupdate_elapsed_only_via_arg1).
G.driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - G.lastTick < 0.05 then return end
  G.lastTick = now
  G.Sync()
end)
G.driver:RegisterEvent("GAMEPAD_FAMILY_CHANGED")
G.driver:RegisterEvent("GAMEPAD_CONNECTED")
G.driver:SetScript("OnEvent", function()
  if G.on then G.Refresh() end
end)
