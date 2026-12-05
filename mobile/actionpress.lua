-- unrealUI :: mobile/actionpress.lua
--
-- Mobile client: tells core/init.lua's action-press listeners which action
-- slot the player just used. On desktop modules/actionbar.lua does this from
-- its own buttons (U.NotifyActionUsed); mobile keeps the client's own action
-- buttons (mobile/hudarc.lua), so the press is taken from UseAction instead.
-- modules/hots.lua, healpredict.lua and castbar.lua read it to know which
-- spell an instant cast was (core/compat.lua U.ActionSlotSpellName).
--
-- The wrapper only reports the slot and passes every argument and return
-- through. Calling UseAction from addon code is what desktop's own action bar
-- does (modules/actionbar.lua, WORKING_SOURCE). That the mobile client's
-- native buttons reach UseAction through the Lua global (stock FrameXML
-- ActionButton_OnClick) is NOT VERIFIED on mobile; if they do not, the
-- wrapper is simply never called and those features see no presses.

if not UnrealUIMobile or not UnrealUI then return end

local U = UnrealUI

if type(UseAction) == "function" and type(U.NotifyActionUsed) == "function" then
  local original = UseAction
  UseAction = function(slot, a2, a3, a4)
    -- Before UseAction, as desktop does: SPELLCAST_START may fire inside it.
    pcall(U.NotifyActionUsed, slot)
    return original(slot, a2, a3, a4)
  end
end
