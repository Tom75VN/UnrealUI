-- unrealUI :: mobile/gamepadbinds.lua
--
-- Both clients (desktop: modules/gamepadhost.lua, binds.WantedDesktop): the
-- controller bindings of the gamepad action bar (user
-- decision 2026-12-05, .claude/reference/gamepad.md section 12).
--
-- Nothing held, as WoW Forever's default bar: A jumps, X interacts, B cancels,
-- the D-pad holds four spells of its own and Y opens the target menu (the last
-- two are run by gamepadbar.lua from the press event, so they stay unbound
-- here). L3 is auto-run (from the press too, binds.AutoRun), R3 keeps the
-- player's (when that is the camera zoom,
-- a short press also turns the camera around, gamepadbar.lua).
-- B and X follow the context (`ctx`, gamepadbar.lua): B is the client's
-- Escape only while there is a cast, a targeting cursor or a window to
-- cancel; otherwise it is unbound and gamepadbar.lua clears the target, so it
-- never opens the Game Menu. X is unbound on an attackable target and
-- gamepadbar.lua starts the attack; otherwise it is the client's interact.
-- "Main actions page" (binds.Basic): one of the held pages may carry those four
-- instead; A / X / Y / B with nothing held are then action slots 53-56, fired
-- from the press. See .claude/reference/gamepad-buttons.md.
-- Four spell pages are held: LT, RT, RB and LT + RT, each A, D-pad, X, Y, B
-- plus L3 / R3 as action buttons 1-10 of the held page. L3 / R3 (slots 9 and
-- 10) are fired from the press on every page: page 1 has no such buttons in
-- the client, so LT + L3 as ACTIONBUTTON9 did nothing (player report
-- 2026-12-27, a wand; cause inferred, not traced in game).
--
-- Of those, only LT is a layer of the client (GetGamepadLayers: LT, LB, LB+LT;
-- emulator 2026-12-05). The LT layer therefore stays written; while RT or RB
-- is held the base slot buttons are unbound and gamepadbar.lua fires the page's
-- slots itself (binds.byPress). LT + RT rides on the LT layer with only the
-- page turned, so it rewrites nothing.
--
-- Tapping a bumper targets, as in Forever: LB a friend (the client's own LB tap,
-- LBTAP, is bound to it), RB an enemy (the client has no RB tap, so
-- gamepadbar.lua sees it). Held, LB is Forever's friendly targeting bar
-- (FriendlyTargetingActionBar.lua): D-pad Up / Right / Down / Left party 1-4,
-- A self, X pet, B target of target, written to the client's LB layer; its Y
-- is cleared (gamepadbar.lua sets the raid marker from the release, as
-- Forever). With RB held too (Forever's HUD modifier) LB's A sits or stands.
-- Its L3 / R3 are left as the client has them.
-- LB + LT (the client's third layer) is the pet bar while a pet has actions:
-- its ten slot buttons are BONUSACTIONBUTTON1-10 (attack, follow, stay, the
-- pet's spells, aggressive, defensive, passive). Without a pet it repeats the
-- LT layer, so holding both changes nothing. The layer is optional: when the
-- client refuses to read it, it is left alone and the pet bar is off.
-- With RT held too (ctx.auto) every button is unbound, as with the Quick Menu,
-- and gamepadbar.lua toggles the pet action's autocast from the press.
-- LB + RT with stances (ctx.stance) is the stance bar: LB's layer is cleared
-- and no slot button is bound; gamepadbar.lua casts from the press.
-- Start is unbound (the client's is the Game Menu): gamepadbar.lua opens the
-- quick menu from the press (user 2026-12-05). While that menu is open every
-- button and layer is unbound (ctx.menu): quickpad.lua drives the menu.
-- Back is unbound too (the client's is OPENALLBAGS): gamepadbar.lua opens the
-- bags on a tap and the world map on a hold (user 2026-12-06).
--
-- The player's own bindings are saved first, account-wide like the
-- client's, and written back when the bar is turned off or the controller
-- leaves.
--
-- SetGamepadButtonBinding was seen to work on Android (emulator 2026-12-05);
-- every write is still read back.

if not UnrealUI or not UnrealUI.Gamepad then return end

local M = UnrealUIMobile or UnrealUI.padHost
if not M then return end
local U = UnrealUI
local binds = { retry = 1, nextTry = 0, version = 9 }
M.gamepadBinds = binds

-- Button of each action slot of a held page.
binds.slots = { "A", "DD", "X", "Y", "B", "DL", "DU", "DR", "LS", "RS" }
binds.base = { "A", "DD", "X", "Y", "B", "DL", "DU", "DR", "LS", "RS",
  "RB", "RT", "LBTAP", "START", "BACK" }
binds.layers = { "LT", "LB", "LB+LT" }
-- Layers whose failure to read or write never holds the others back.
binds.optional = { ["LB+LT"] = true }
-- The friendly targeting bar while LB is held (Forever's mapping; ASSISTTARGET
-- targets the target's target).
binds.friendly = {
  DU = "TARGETPARTYMEMBER1", DR = "TARGETPARTYMEMBER2",
  DD = "TARGETPARTYMEMBER3", DL = "TARGETPARTYMEMBER4",
  A = "TARGETSELF", X = "TARGETPET", B = "ASSISTTARGET",
}
-- Buttons each layer writes (and saves).
binds.layerIds = {
  LT = binds.slots,
  LB = { "DU", "DR", "DD", "DL", "A", "X", "B", "Y" },
  ["LB+LT"] = binds.slots,
}
-- LB's layer while RB is held too: A sits or stands (Forever: sit / descend).
binds.hud = {}
do
  local id, command
  for id, command in pairs(binds.friendly) do binds.hud[id] = command end
  binds.hud.A = "SITORSTAND"
end
-- Action slots of the D-pad with nothing held: action page 5, which no held
-- page uses.
binds.dpad = { DL = 49, DU = 50, DR = 51, DD = 52 }
-- "Main actions page": the held page (LT, RT, RB, LT + RT) that takes the main
-- actions (A jump, X interact / attack, Y target menu, B cancel) off the
-- nothing-held buttons, which then hold spells of their own in these four
-- slots. Not 61-64: those are the touch HUD's extra buttons (hudpins.lua).
-- 53-56 lie in the touch HUD's optional page 6, as the D-pad's 49-52 lie in 5-6.
binds.main = { A = 53, X = 54, Y = 55, B = 56 }
binds.pageOk = { LT = true, RT = true, RB = true, ["LT+RT"] = true }

-- The hold that carries the main actions: "" (nothing held, the default), or
-- one of binds.pageOk. Kept beside `glyphs` / `off`.
function binds.Basic()
  local value = binds.Store().mainPage
  if binds.pageOk[value] then return value end
  return ""
end

function binds.SetBasic(value)
  if not binds.pageOk[value] then value = nil end
  binds.Store().mainPage = value
end

-- Action slot of a button with nothing held, or nil: the D-pad's, and A / X /
-- Y / B's while the main actions are on a page.
function binds.MainSlot(id)
  return binds.dpad[id] or (binds.Basic() ~= "" and binds.main[id]) or nil
end

-- A / X / Y / B of the basic page are the main actions, not slots.
function binds.Moved(id)
  return binds.main[id] ~= nil
end

function binds.Store()
  if type(UnrealUIGamepadDB) ~= "table" then UnrealUIGamepadDB = {} end
  return UnrealUIGamepadDB
end

local function Call(name, a, b, c)
  local fn = U.G(name)
  if type(fn) ~= "function" then return false end
  if c ~= nil then return pcall(fn, a, b, c) end
  if b ~= nil then return pcall(fn, a, b) end
  return pcall(fn, a)
end

-- The client reports some unbound layer buttons as "None" and refuses that name
-- in a write: saved as a command, the restore failed and ran again every
-- second for good (emulator 2026-12-12, LT layer, RS).
local function Command(value)
  if type(value) == "string" and value ~= "" and value ~= "None" then return value end
  return nil
end

-- ok, command or nil. `kind` is "Binding" or "Default".
function binds.Read(layer, id, kind)
  local ok, value
  if layer then
    ok, value = Call("GetGamepadLayer" .. (kind or "Binding"), layer, id)
  else
    ok, value = Call("GetGamepadButton" .. (kind or "Binding"), id)
  end
  if not ok then return false end
  return true, Command(value)
end

function binds.Write(layer, id, command)
  local ok, current = binds.Read(layer, id)
  if not ok then return false end
  if current == command then return true end
  if not layer then
    Call("SetGamepadButtonBinding", id, command or "")
  else
    -- A nil third argument clears the layer's own binding.
    local fn = U.G("SetGamepadLayerBinding")
    if type(fn) ~= "function" then return false end
    pcall(fn, layer, id, command)
  end
  ok, current = binds.Read(layer, id)
  return ok and current == command
end

-- Saves the player's bindings once. When ours are already in place with
-- nothing saved (a crash before SavedVariables were written), the client's
-- defaults are saved instead.
function binds.Save()
  local store = binds.Store()
  -- An older layout is undone first, so the player's own bindings are read.
  if store.original and store.original.version ~= binds.version then
    if not binds.Restore() then return false end
  end
  if store.original then return true end
  local okA, a = binds.Read(nil, "A")
  if not okA or not a then return false end
  local _, rb = binds.Read(nil, "RB")
  local _, ls = binds.Read(nil, "LS")
  local _, held = binds.Read("LT", "A")
  -- Desktop leaves the LT layer empty (binds.WantedDesktop).
  local kind = (not rb and (not ls or ls == "TOGGLEAUTORUN")
    and (held == "ACTIONBUTTON1" or (M.desktop and not held)))
    and "Default" or "Binding"
  local original = { version = binds.version, base = {}, layers = {} }
  local function Keep(layer, ids, into)
    local n
    for n = 1, table.getn(ids) do
      local ok, command = binds.Read(layer, ids[n], kind)
      if not ok then return false end
      into[ids[n]] = command or false
    end
    return true
  end
  if not Keep(nil, binds.base, original.base) then return false end
  local n
  for n = 1, table.getn(binds.layers) do
    local layer = binds.layers[n]
    original.layers[layer] = {}
    if not Keep(layer, binds.layerIds[layer], original.layers[layer]) then
      if not binds.optional[layer] then return false end
      original.layers[layer] = nil
    end
  end
  store.original = original
  return true
end

-- Base and per-layer commands while `hold` ("", "LT", "RT", "RB" or "LT+RT")
-- is held.
-- RT and RB pages leave every slot button unbound: gamepadbar.lua fires the
-- held page's slot from the press event, as it does the D-pad. That is five
-- writes (A, X, B, L3, R3) and no client page change (user: the RB page
-- appeared with a hitch, 2026-12-05).
binds.byPress = { RT = true, RB = true }
if M.desktop then binds.byPress.LT, binds.byPress["LT+RT"] = true, true end

-- The LT layer in "main actions" form: A, X, Y and B are the basic actions,
-- the other slots stay the page's. It is the layer of the hold that carries
-- them: LT, or LT + RT (which share the client's LT layer and differ only by
-- the client page). Every other hold keeps the layer of the page LT alone has.
function binds.LayerBasic(hold, basic)
  if hold == "LT+RT" then return basic == "LT+RT" end
  return basic == "LT"
end

-- A, X, Y, B as the basic actions into `into` (a layer or the base).
-- B is the client's Escape only while there is something to cancel (`esc`).
function binds.FillBasic(into, ctx, esc)
  into.A = "Jump"
  into.X = not (ctx and ctx.attack) and "INTERACT" or nil
  into.Y = nil
  into.B = (not ctx or esc) and "TOGGLEGAMEMENU" or nil
end

-- The client's auto-run quick action, or nil. Its run() works from addon code
-- (shared/mobile-client.md), so L3 needs no binding: a button left empty on the
-- LT layer runs its base binding, and LT + L3 would also start the run.
function binds.AutoRun()
  local ok, action = Call("HUD_QuickActionByKey", "autorun")
  if ok and type(action) == "table" and type(action.run) == "function" then return action end
  return nil
end

-- The player's own R3 is the camera zoom or nothing: harmless under a slot.
function binds.ZoomRS()
  local original = binds.Store().original
  local own = original and original.base.RS
  return not own or own == "CAMERAZOOM"
end

-- Desktop: every held page is fired from the press. The client's ACTIONBUTTON
-- commands follow the desktop bars' own page there, 12 slots each, not the pad
-- bar's pages of ten. So the LT layer stays empty, and an empty layer button
-- runs its base binding, which is unbound while a page is held. LB's layer is
-- off with LT too: LB + LT is the pet bar, or the plain page without a pet, as
-- on mobile.
function binds.WantedDesktop(hold, ctx)
  local basic = binds.Basic()
  local stance = ctx and ctx.stance
  local base, pet = {}, {}
  local n
  if ctx and ctx.pet then
    for n = 1, table.getn(binds.slots) do
      pet[binds.slots[n]] = "BONUSACTIONBUTTON" .. n
    end
  end
  if stance then
    -- Nothing under the press that casts.
  elseif hold == "" then
    base.LS = not binds.AutoRun() and "TOGGLEAUTORUN" or nil
    base.RS = binds.Store().original.base.RS or nil
    if basic == "" then
      binds.FillBasic(base, ctx, ctx and ctx.esc)
    else
      base.B = (not ctx or ctx.escMain) and "TOGGLEGAMEMENU" or nil
    end
  elseif hold == basic then
    binds.FillBasic(base, ctx, ctx and ctx.esc)
  end
  base.LBTAP = "TARGETNEARESTFRIEND"
  local lb = (ctx and ctx.sit) and binds.hud or binds.friendly
  if stance or hold == "LT" or hold == "LT+RT" then lb = {} end
  return base, { LT = {}, LB = lb, ["LB+LT"] = pet }
end

-- `ctx` (gamepadbar.lua, may be nil): esc = something for Escape to cancel,
-- escMain = the same without a cast or channel (the main B is a spell then),
-- attack = an attackable target, sit = LB and RB held.
function binds.Wanted(hold, ctx)
  -- Quick Menu open: every base and layer button unbound; gamepadbar.lua
  -- hands the presses to quickpad.lua (A must not jump, LB not target).
  if ctx and (ctx.menu or ctx.auto) then
    return {}, { LT = {}, LB = {}, ["LB+LT"] = {} }
  end
  if M.desktop then return binds.WantedDesktop(hold, ctx) end
  local original = binds.Store().original
  local basic = binds.Basic()
  -- Stance bar: RT's presses cast, so nothing else may be bound under them.
  local stance = ctx and ctx.stance
  local rewrite = binds.byPress[hold]
  local base, lt, pet = {}, {}, {}
  local n
  for n = 1, table.getn(binds.slots) do
    lt[binds.slots[n]] = "ACTIONBUTTON" .. n
  end
  -- Fired from the press (bar.PressSlot), unless the base would act under it.
  local autoRun = binds.AutoRun()
  if autoRun then lt.LS = nil end
  if binds.ZoomRS() then lt.RS = nil end
  if binds.LayerBasic(hold, basic) then
    binds.FillBasic(lt, ctx, ctx and ctx.esc)
  end
  for n = 1, table.getn(binds.slots) do
    local id = binds.slots[n]
    -- Without a pet LB + LT repeats the LT layer, whatever it holds.
    pet[id] = (ctx and ctx.pet) and ("BONUSACTIONBUTTON" .. n) or lt[id]
  end
  if rewrite and not stance then
    -- RT / RB: slot buttons unbound, the bar fires them. On the page that
    -- carries the main actions A, X and B are those instead; L3 / R3 stay
    -- slots.
    if hold == basic then binds.FillBasic(base, ctx, ctx and ctx.esc) end
  elseif not stance then
    base.LS, base.RS = not autoRun and "TOGGLEAUTORUN" or nil, original.base.RS or nil
    if basic == "" then
      binds.FillBasic(base, ctx, ctx and ctx.esc)
    else
      -- A, X and Y are slots fired from the press. B is Escape only for what
      -- is not a cast or channel: it must not replace the spell then.
      base.B = (not ctx or ctx.escMain) and "TOGGLEGAMEMENU" or nil
    end
  end
  base.LBTAP = "TARGETNEARESTFRIEND"
  -- LT + RT: the LT layer covers every slot, whatever the base holds.
  if hold == "LT+RT" then base = nil end
  local lb = (ctx and ctx.sit) and binds.hud or binds.friendly
  if stance then lb = {} end
  return base, { LT = lt, LB = lb, ["LB+LT"] = pet }
end

-- Stick CVars held while the bar is bound (user 2026-12-05).
-- Left stick in the keyboard scheme: gamepadFreeMovement 0 = eight directions,
-- strafe and backpedal; the client's -1 turns its camera-relative free
-- movement on with the mobile UI (exe help string).
-- Camera stick: gamepadInvertY 1 reverses its Y axis.
-- The player's values are saved apart from the bindings (under `key`) and
-- written back with them. A CVar the client does not expose is left alone,
-- and never holds the bindings back.
-- "Left stick" setting (user 2026-12-17): free = 1, the client's touch stick
-- style (runs where the stick points, camera relative, body turns; exe help
-- string, not seen in game).
binds.cvars = {
  { name = "gamepadFreeMovement", key = "freeMovement", value = "0",
    Value = function() return binds.StickFree() and "1" or "0" end },
  { name = "gamepadInvertY", key = "invertY", value = "1" },
}

-- Left stick scheme, saved in UnrealUIGamepadDB.stickFree (nil = keyboard).
function binds.StickFree()
  return binds.Store().stickFree == true
end

-- While the bar is bound the CVar follows at once; otherwise on the next bind.
function binds.SetStickFree(value)
  local store = binds.Store()
  store.stickFree = value and true or nil
  if store.original then binds.CVars(true) end
end

function binds.CVars(on)
  local store = binds.Store()
  local n
  for n = 1, table.getn(binds.cvars) do
    local cvar = binds.cvars[n]
    local ok, current = Call("GetCVar", cvar.name)
    if ok and current ~= nil then
      current = tostring(current)
      if on then
        local want = cvar.Value and cvar.Value() or cvar.value
        if store[cvar.key] == nil then store[cvar.key] = current end
        if current ~= want then Call("SetCVar", cvar.name, want) end
      elseif store[cvar.key] ~= nil then
        if current ~= store[cvar.key] then
          Call("SetCVar", cvar.name, store[cvar.key])
        end
        store[cvar.key] = nil
      end
    end
  end
end

-- R3 camera distance (user 2026-12-13: stick up = closer, down = farther).
-- The client's CAMERAZOOM calls CameraZoomOut(1) for up and CameraZoomIn(1)
-- for down (MuMu 2026-12-13), so the two are swapped while R3 is held.
-- `zoomed`: this press moved the camera, so gamepadbar.lua does not turn it.
function binds.Zoom(down)
  binds.zooming = down or nil
  if down then binds.zoomed = nil end
end

do
  local zoomIn, zoomOut = U.G("CameraZoomIn"), U.G("CameraZoomOut")
  if type(zoomIn) == "function" and type(zoomOut) == "function" then
    U.SetG("CameraZoomIn", function(...)
      if binds.zooming then
        binds.zoomed = true
        return zoomOut(...)
      end
      return zoomIn(...)
    end)
    U.SetG("CameraZoomOut", function(...)
      if binds.zooming then
        binds.zoomed = true
        return zoomIn(...)
      end
      return zoomOut(...)
    end)
  end
end

function binds.Apply(hold, ctx)
  if not binds.Save() then return false end
  binds.CVars(true)
  local base, layers = binds.Wanted(hold, ctx)
  local done = true
  local n, i
  for i = 1, table.getn(binds.layers) do
    local layer = binds.layers[i]
    local ids = binds.layerIds[layer]
    local optional = binds.optional[layer]
    if not optional or binds.Store().original.layers[layer] then
      for n = 1, table.getn(ids) do
        local id = ids[n]
        if not binds.Write(layer, id, layers[layer][id]) and not optional then
          done = false
        end
      end
    end
  end
  for n = 1, base and table.getn(binds.base) or 0 do
    local id = binds.base[n]
    if not binds.Write(nil, id, base[id]) then done = false end
  end
  return done
end

-- Writes back whatever was saved, in this layout or the older one (which kept
-- its one layer as `layer`).
function binds.Restore()
  binds.zooming = nil
  binds.CVars(false)
  local store = binds.Store()
  local original = store.original
  if not original then return true end
  local done = true
  local id, command, layer, list
  for id, command in pairs(original.base) do
    if not binds.Write(nil, id, Command(command)) then done = false end
  end
  for layer, list in pairs(original.layers or { LT = original.layer or {} }) do
    for id, command in pairs(list) do
      if not binds.Write(layer, id, Command(command)) then done = false end
    end
  end
  if done then store.original = nil end
  return done
end

-- Called often: writes only when the wanted state changes, and retries a
-- refused write once a second.
-- Holds that want the same bindings share one state, so moving between them
-- (an LT tap targets) writes and reads nothing.
-- "": nothing held and LT (the base is the same, the LT layer is written for
-- both). "LT+RT" has its own: with the main actions on LT or LT + RT the two
-- differ in their LT layer. RT and RB share "R" (A X B L3 R3 unbound), except
-- the one that carries the main actions, which is a group of its own.
-- Desktop: LT and LT + RT share "T" (their LB layer is off), RT and RB "R".
function binds.Group(hold, basic)
  if M.desktop and (hold == "LT" or hold == "LT+RT") then
    return hold == basic and hold or "T"
  end
  if hold == "RT" or hold == "RB" then
    if hold == basic then return hold end
    return "R"
  end
  if hold == "LT+RT" then return "LT+RT" end
  return ""
end

-- Only the context buttons changed (same hold group): B, X, the LT layer's own
-- B and X when it carries the main actions, LB's A and the pet bar layer.
function binds.ApplyContext(hold, ctx)
  local base, layers = binds.Wanted(hold, ctx)
  local done = true
  if base then
    if not binds.Write(nil, "B", base.B) then done = false end
    if not binds.Write(nil, "X", base.X) then done = false end
  end
  if not M.desktop and binds.LayerBasic(hold, binds.Basic()) then
    if not binds.Write("LT", "B", layers.LT.B) then done = false end
    if not binds.Write("LT", "X", layers.LT.X) then done = false end
  end
  if not binds.Write("LB", "A", layers.LB.A) then done = false end
  -- The pet bar layer: written only when it was saved, failures ignored.
  local original = binds.Store().original
  if original and original.layers["LB+LT"] then
    local n
    for n = 1, table.getn(binds.slots) do
      binds.Write("LB+LT", binds.slots[n], layers["LB+LT"][binds.slots[n]])
    end
  end
  return done
end

-- The state key of the context: what B and X (base or LT layer) and the pet
-- bar layer (LB + LT) follow in this hold's group, sitting only with RB held.
function binds.ContextKey(hold, ctx)
  if not ctx then return "" end
  local basic = binds.Basic()
  local key = ""
  if M.desktop and hold ~= "" then
    -- Every held page is alike: the main actions when it carries them, the pet
    -- bar with LT.
    if hold == basic then key = (ctx.esc and "e" or "") .. (ctx.attack and "a" or "") end
    if hold == "RB" and ctx.sit then key = key .. "s" end
    if ctx.pet and hold ~= "RB" and hold ~= "RT" then key = key .. "p" end
    return key
  end
  if hold == "" or hold == "LT" then
    if basic == "" then
      key = (ctx.esc and "e" or "") .. (ctx.attack and "a" or "")
    else
      -- The main B follows escMain; LT's own layer the full context.
      key = ctx.escMain and "m" or ""
      if basic == "LT" then
        key = key .. (ctx.esc and "e" or "") .. (ctx.attack and "a" or "")
      end
    end
    return key .. (ctx.pet and "p" or "")
  end
  if hold == basic then key = (ctx.esc and "e" or "") .. (ctx.attack and "a" or "") end
  if hold == "RB" and ctx.sit then key = key .. "s" end
  return key
end

function binds.Sync(bound, hold, ctx)
  local basic = binds.Basic()
  -- The main actions page is part of the group: changing it rewrites all.
  local group = binds.Group(hold, basic) .. "@" .. basic
  -- The Quick Menu is a group of its own: entering or leaving it rewrites all.
  if ctx and ctx.menu then
    group = "menu"
  elseif ctx and ctx.auto then
    group = "auto"
  elseif ctx and ctx.stance then
    group = "stance"
  end
  local want = bound and ("on" .. group .. ":" .. binds.ContextKey(hold, ctx)) or "off"
  if want == binds.done then return end
  local now = GetTime()
  if want == binds.tried and now < binds.nextTry then return end
  binds.tried, binds.nextTry = want, now + binds.retry
  local ok
  if not bound then
    ok = binds.Restore()
  elseif binds.done and binds.doneGroup == group then
    ok = binds.ApplyContext(hold, ctx)
  else
    ok = binds.Apply(hold, ctx)
  end
  if ok then
    binds.done, binds.doneGroup = want, bound and group or nil
    binds.failures = 0
    return
  end
  binds.done, binds.doneGroup = nil, nil
  binds.failures = (binds.failures or 0) + 1
  if binds.failures == 3 then U.Print(M.L("GAMEPAD_BIND_FAILED")) end
end
