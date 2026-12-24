-- unrealUI :: mobile/widgetread.lua
--
-- M.Method(object, name): a widget's method, read without garbage. The HUD's
-- timers go through it; the reader cache is shared with desktop (U.Method,
-- core/compat.lua, which explains what may be held). For lasting widgets only.

if not UnrealUIMobile then return end

UnrealUIMobile.Method = UnrealUI and UnrealUI.Method or
                        function(object, name) return object[name] end
