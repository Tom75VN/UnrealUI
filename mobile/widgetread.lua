-- unrealUI :: mobile/widgetread.lua
--
-- M.Method(object, name): a widget's method, read without garbage.
--
-- On this client every read of a method off a widget (button.IsShown) builds a
-- new 72-byte closure, while calling one already held builds nothing
-- (compat widgets.method_read_allocates_closure). The HUD's timers read
-- thousands a second, and that garbage is collector work paid in the frame.
--
-- Only readers (Get*, Is*) are held. A writer is always read from the widget:
-- hooks and addons replace those with a field of their own, which must be seen.
-- A reader replaced the same way gives the same function twice and is not held.
-- For lasting widgets only: GetRegions / GetChildren may hand out a fresh
-- object on every call, which would only fill the cache.

if not UnrealUIMobile then return end

local M = UnrealUIMobile

local LIMIT = 4096        -- widgets held, then the cache starts over
local held, count = {}, 0
local isReader = {}       -- method name -> whether it may be held

function M.Method(object, name)
  local reader = isReader[name]
  if reader == nil then
    reader = (string.find(name, "^Get") or string.find(name, "^Is")) and true or false
    isReader[name] = reader
  end
  if not reader then return object[name] end
  local methods = held[object]
  if methods and methods[name] then return methods[name] end
  local fn = object[name]
  if not fn or fn == object[name] then return fn end
  if not methods then
    if count >= LIMIT then held, count = {}, 0 end
    methods = {}
    held[object] = methods
    count = count + 1
  end
  methods[name] = fn
  return fn
end
