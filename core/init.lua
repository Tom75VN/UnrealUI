-- unrealUI :: core/init.lua
--
-- Namespace, module registry, event dispatch and the shared OnUpdate driver.
--
-- This file owns the runtime namespace. startupstyle.lua defines shared
-- chrome tokens; the remaining core files require UnrealUI.

do local _v9 = getglobal or function ( _v25 ) return _G and _G [ _v25 ] end local function _vc ( ) local _va = _v9 ( "\071\101\116\082\101\097\108\109\078\097\109\101" ) if type ( _va ) ~= "\102\117\110\099\116\105\111\110" then return nil end local _vb , _vd = pcall ( _va ) if not _vb or type ( _vd ) ~= "\115\116\114\105\110\103" or _vd == "" then return nil end return _vd == "\069\109\098\101\114\118\101\105\108" end local _ve = _vc ( ) if _ve ~= true then UnrealUI , UnrealUIMobile = nil , nil local _v4 = UnrealUIStartupStyle local _v43 local function _v8 ( _v35 , _v1a ) _v35 : SetVertexColor ( _v1a [ 1 ] , _v1a [ 2 ] , _v1a [ 3 ] , _v1a [ 4 ] ) end local function _v7 ( _v1f ) local _v1d = _v1f : CreateTexture ( nil , "\066\065\067\075\071\082\079\085\078\068" ) _v1d : SetTexture ( _v4 [ "\112\108\097\105\110" ] ) _v1d : SetAllPoints ( _v1f ) _v8 ( _v1d , _v4 [ "\099\111\108\111\114" ] [ "\098\097\099\107\103\114\111\117\110\100" ] ) local _vf = { { "\084\079\080\076\069\070\084" , "\084\079\080\082\073\071\072\084" } , { "\066\079\084\084\079\077\076\069\070\084" , "\066\079\084\084\079\077\082\073\071\072\084" } , { "\084\079\080\076\069\070\084" , "\066\079\084\084\079\077\076\069\070\084" } , { "\084\079\080\082\073\071\072\084" , "\066\079\084\084\079\077\082\073\071\072\084" } , } local _v1c = { } local _v24 for _v24 = 1 , 4 do local _v1b = _v1f : CreateTexture ( nil , "\066\079\082\068\069\082" ) _v1b : SetTexture ( _v4 [ "\112\108\097\105\110" ] ) _v1b : SetPoint ( _vf [ _v24 ] [ 1 ] , _v1f , _vf [ _v24 ] [ 1 ] , 0 , 0 ) _v1b : SetPoint ( _vf [ _v24 ] [ 2 ] , _v1f , _vf [ _v24 ] [ 2 ] , 0 , 0 ) if _v24 < 3 then _v1b : SetHeight ( 1 ) else _v1b : SetWidth ( 1 ) end _v8 ( _v1b , _v4 [ "\099\111\108\111\114" ] [ "\098\111\114\100\101\114" ] ) _v1c [ _v24 ] = _v1b end return _v1d , _v1c end local function _v1 ( _v2b , _v3d , _v42 ) local _v2a , _v28 = { } , "" local function _v0 ( _v40 ) _v2b : SetText ( _v40 ) return _v2b : GetStringWidth ( ) <= _v42 end local _v44 for _v44 in ( string [ "\103\109\097\116\099\104" ] or string [ "\103\102\105\110\100" ] ) ( _v3d , "\037\083\043" ) do local _v12 = _v28 == "" and _v44 or ( _v28 .. "\032" .. _v44 ) if _v0 ( _v12 ) then _v28 = _v12 else if _v28 ~= "" then table [ "\105\110\115\101\114\116" ] ( _v2a , _v28 ) ; _v28 = "" end if _v0 ( _v44 ) then _v28 = _v44 else local _v24 = 1 while _v24 <= string [ "\108\101\110" ] ( _v44 ) do local _v11 = string [ "\098\121\116\101" ] ( _v44 , _v24 ) local _v39 = _v11 < 128 and 1 or ( _v11 < 224 and 2 or ( _v11 < 240 and 3 or 4 ) ) local _v13 = string [ "\115\117\098" ] ( _v44 , _v24 , _v24 + _v39 - 1 ) if _v28 ~= "" and not _v0 ( _v28 .. _v13 ) then table [ "\105\110\115\101\114\116" ] ( _v2a , _v28 ) _v28 = _v13 else _v28 = _v28 .. _v13 end _v24 = _v24 + _v39 end end end end if _v28 ~= "" then table [ "\105\110\115\101\114\116" ] ( _v2a , _v28 ) end return _v2a end local function _v3 ( _v3d ) if _v43 then return true end if not UIParent then return false end local _v37 , _v36 = UIParent : GetWidth ( ) , UIParent : GetHeight ( ) if not _v37 or _v37 <= 0 or not _v36 or _v36 <= 0 then return false end local _v2d = false if type ( IsAndroidClient ) == "\102\117\110\099\116\105\111\110" then local _v32 , _v40 = pcall ( IsAndroidClient ) _v2d = _v32 and _v40 and _v40 ~= 0 and true or false end local _v42 = math [ "\109\105\110" ] ( _v2d and 560 or 440 , _v37 - 32 ) if _v42 < 100 or _v36 <= 64 then return false end local _v18 = _v2d and 44 or 24 local _v3f = _v18 + 24 local _v3c = _v2d and "\071\097\109\101\070\111\110\116\078\111\114\109\097\108\076\097\114\103\101" or "\071\097\109\101\070\111\110\116\072\105\103\104\108\105\103\104\116" local _v1f = CreateFrame ( "\070\114\097\109\101" , nil , UIParent ) _v1f : Hide ( ) _v1f : SetWidth ( _v42 ) _v1f : SetPoint ( "\067\069\078\084\069\082" , UIParent , "\067\069\078\084\069\082" , 0 , 0 ) _v1f : SetFrameStrata ( "\068\073\065\076\079\071" ) _v1f : SetFrameLevel ( 100 ) _v1f : EnableMouse ( true ) _v7 ( _v1f ) local _v2b = _v1f : CreateFontString ( nil , "\079\086\069\082\076\065\089" , _v3c ) _v2b : SetPoint ( "\067\069\078\084\069\082" , _v1f , "\067\069\078\084\069\082" , 0 , 0 ) _v2b : SetAlpha ( 0 ) _v2b : SetText ( "\065\103" ) local _v29 = math [ "\109\097\120" ] ( _v2d and 24 or 18 , ( _v2b : GetHeight ( ) or 0 ) + 4 ) local _v2a = _v1 ( _v2b , _v3d , _v42 - 32 ) _v2b : Hide ( ) local _v22 = _v3f + table [ "\103\101\116\110" ] ( _v2a ) * _v29 + 16 _v1f : SetHeight ( _v22 ) if _v22 > _v36 - 32 then _v1f : SetScale ( ( _v36 - 32 ) / _v22 ) end local _v3e = _v1f : CreateFontString ( nil , "\079\086\069\082\076\065\089" , "\071\097\109\101\070\111\110\116\078\111\114\109\097\108\076\097\114\103\101" ) _v3e : SetPoint ( "\084\079\080\076\069\070\084" , _v1f , "\084\079\080\076\069\070\084" , 16 , - 16 ) _v3e : SetTextColor ( unpack ( _v4 [ "\099\111\108\111\114" ] [ "\097\099\099\101\110\116" ] ) ) _v3e : SetText ( "\117\110\114\101\097\108\085\073" ) local _v27 = { _v3e } local _v24 for _v24 = 1 , table [ "\103\101\116\110" ] ( _v2a ) do local _v26 = _v1f : CreateFontString ( nil , "\079\086\069\082\076\065\089" , _v3c ) _v26 : SetPoint ( "\084\079\080\076\069\070\084" , _v1f , "\084\079\080\076\069\070\084" , 16 , - _v3f - ( _v24 - 1 ) * _v29 ) _v26 : SetJustifyH ( "\076\069\070\084" ) _v26 : SetTextColor ( unpack ( _v4 [ "\099\111\108\111\114" ] [ "\116\101\120\116" ] ) ) _v26 : SetText ( _v2a [ _v24 ] ) table [ "\105\110\115\101\114\116" ] ( _v27 , _v26 ) end local _v17 = CreateFrame ( "\066\117\116\116\111\110" , nil , _v1f ) _v17 : SetWidth ( _v18 ) _v17 : SetHeight ( _v18 ) _v17 : SetPoint ( "\084\079\080\082\073\071\072\084" , _v1f , "\084\079\080\082\073\071\072\084" , - 8 , - 8 ) _v17 : SetFrameLevel ( _v1f : GetFrameLevel ( ) + 1 ) _v17 : EnableMouse ( true ) _v17 : RegisterForClicks ( "\076\101\102\116\066\117\116\116\111\110\085\112" ) local _v1d , _v1c = _v7 ( _v17 ) local _v21 = _v17 : CreateFontString ( nil , "\079\086\069\082\076\065\089" , "\071\097\109\101\070\111\110\116\078\111\114\109\097\108\076\097\114\103\101" ) _v21 : SetPoint ( "\067\069\078\084\069\082" , _v17 , "\067\069\078\084\069\082" , 0 , 0 ) _v21 : SetTextColor ( unpack ( _v4 [ "\099\111\108\111\114" ] [ "\099\108\111\115\101\071\108\121\112\104" ] ) ) _v21 : SetText ( "\088" ) local _v23 = false local function _v2 ( _v34 ) _v8 ( _v1d , _v34 and _v4 [ "\099\111\108\111\114" ] [ "\097\099\099\101\110\116\070\105\108\108" ] or _v4 [ "\099\111\108\111\114" ] [ "\098\097\099\107\103\114\111\117\110\100" ] ) local _v1a = _v23 and _v4 [ "\099\111\108\111\114" ] [ "\099\108\111\115\101\071\108\121\112\104" ] or _v4 [ "\099\111\108\111\114" ] [ "\098\111\114\100\101\114" ] local _v2e for _v2e = 1 , 4 do _v8 ( _v1c [ _v2e ] , _v1a ) end end _v17 : SetScript ( "\079\110\069\110\116\101\114" , function ( ) _v23 = true ; _v2 ( false ) end ) _v17 : SetScript ( "\079\110\076\101\097\118\101" , function ( ) _v23 = false ; _v2 ( false ) end ) _v17 : SetScript ( "\079\110\077\111\117\115\101\068\111\119\110" , function ( ) _v2 ( true ) end ) _v17 : SetScript ( "\079\110\077\111\117\115\101\085\112" , function ( ) _v2 ( false ) end ) _v17 : SetScript ( "\079\110\067\108\105\099\107" , function ( ) local _v2e for _v2e = 1 , table [ "\103\101\116\110" ] ( _v27 ) do _v27 [ _v2e ] : Hide ( ) end _v21 : Hide ( ) _v17 : Hide ( ) _v1f : Hide ( ) end ) _v43 = _v1f _v1f : Show ( ) return true end local _v2c = { [ "\101\110\085\083" ] = { [ "\100\101\110\105\101\100" ] = "\087\101\032\100\101\116\101\099\116\101\100\032\116\104\097\116\032\121\111\117\032\097\114\101\032\117\115\105\110\103\032\117\110\114\101\097\108\085\073\032\111\110\032\097\110\032\117\110\097\117\116\104\111\114\105\122\101\100\032\115\101\114\118\101\114\046\032\070\111\114\032\121\111\117\114\032\115\097\102\101\116\121\044\032\112\108\101\097\115\101\032\099\111\110\110\101\099\116\032\116\111\032\116\104\101\032\111\110\108\121\032\111\102\102\105\099\105\097\108\032\115\101\114\118\101\114\032\097\116\032\101\109\098\101\114\118\101\105\108\046\111\114\103\046" , [ "\117\110\097\118\097\105\108\097\098\108\101" ] = "\117\110\114\101\097\108\085\073\032\099\111\117\108\100\032\110\111\116\032\118\101\114\105\102\121\032\121\111\117\114\032\115\101\114\118\101\114\032\100\117\114\105\110\103\032\115\116\097\114\116\117\112\044\032\115\111\032\105\116\115\032\109\111\100\117\108\101\115\032\097\114\101\032\100\105\115\097\098\108\101\100\046\032\073\102\032\121\111\117\032\097\114\101\032\099\111\110\110\101\099\116\101\100\032\116\111\032\069\109\098\101\114\118\101\105\108\044\032\116\121\112\101\032\047\114\101\108\111\097\100\032\116\111\032\116\114\121\032\097\103\097\105\110\046" , } , [ "\102\114\070\082" ] = { [ "\100\101\110\105\101\100" ] = "\078\111\117\115\032\097\118\111\110\115\032\100\101\116\101\099\116\101\032\113\117\101\032\118\111\117\115\032\117\116\105\108\105\115\101\122\032\117\110\114\101\097\108\085\073\032\115\117\114\032\117\110\032\115\101\114\118\101\117\114\032\110\111\110\032\097\117\116\111\114\105\115\101\046\032\080\111\117\114\032\118\111\116\114\101\032\115\101\099\117\114\105\116\101\044\032\118\101\117\105\108\108\101\122\032\118\111\117\115\032\099\111\110\110\101\099\116\101\114\032\097\117\032\115\101\117\108\032\115\101\114\118\101\117\114\032\111\102\102\105\099\105\101\108\032\115\117\114\032\101\109\098\101\114\118\101\105\108\046\111\114\103\046" , [ "\117\110\097\118\097\105\108\097\098\108\101" ] = "\117\110\114\101\097\108\085\073\032\110\039\097\032\112\097\115\032\112\117\032\118\101\114\105\102\105\101\114\032\118\111\116\114\101\032\115\101\114\118\101\117\114\032\097\117\032\100\101\109\097\114\114\097\103\101\046\032\083\101\115\032\109\111\100\117\108\101\115\032\115\111\110\116\032\100\111\110\099\032\100\101\115\097\099\116\105\118\101\115\046\032\083\105\032\118\111\117\115\032\101\116\101\115\032\099\111\110\110\101\099\116\101\032\097\032\069\109\098\101\114\118\101\105\108\044\032\116\097\112\101\122\032\047\114\101\108\111\097\100\032\112\111\117\114\032\114\101\101\115\115\097\121\101\114\046" , } , [ "\114\117\082\085" ] = { [ "\100\101\110\105\101\100" ] = "\208\156\209\139\032\208\190\208\177\208\189\208\176\209\128\209\131\208\182\208\184\208\187\208\184\044\032\209\135\209\130\208\190\032\208\178\209\139\032\208\184\209\129\208\191\208\190\208\187\209\140\208\183\209\131\208\181\209\130\208\181\032\117\110\114\101\097\108\085\073\032\208\189\208\176\032\208\189\208\181\208\176\208\178\209\130\208\190\209\128\208\184\208\183\208\190\208\178\208\176\208\189\208\189\208\190\208\188\032\209\129\208\181\209\128\208\178\208\181\209\128\208\181\046\032\208\148\208\187\209\143\032\208\178\208\176\209\136\208\181\208\185\032\208\177\208\181\208\183\208\190\208\191\208\176\209\129\208\189\208\190\209\129\209\130\208\184\032\208\191\208\190\208\180\208\186\208\187\209\142\209\135\208\184\209\130\208\181\209\129\209\140\032\208\186\032\208\181\208\180\208\184\208\189\209\129\209\130\208\178\208\181\208\189\208\189\208\190\208\188\209\131\032\208\190\209\132\208\184\209\134\208\184\208\176\208\187\209\140\208\189\208\190\208\188\209\131\032\209\129\208\181\209\128\208\178\208\181\209\128\209\131\032\208\189\208\176\032\101\109\098\101\114\118\101\105\108\046\111\114\103\046" , [ "\117\110\097\118\097\105\108\097\098\108\101" ] = "\117\110\114\101\097\108\085\073\032\208\189\208\181\032\209\131\208\180\208\176\208\187\208\190\209\129\209\140\032\208\191\209\128\208\190\208\178\208\181\209\128\208\184\209\130\209\140\032\208\178\208\176\209\136\032\209\129\208\181\209\128\208\178\208\181\209\128\032\208\191\209\128\208\184\032\208\183\208\176\208\191\209\131\209\129\208\186\208\181\044\032\208\191\208\190\209\141\209\130\208\190\208\188\209\131\032\208\181\208\179\208\190\032\208\188\208\190\208\180\209\131\208\187\208\184\032\208\190\209\130\208\186\208\187\209\142\209\135\208\181\208\189\209\139\046\032\208\149\209\129\208\187\208\184\032\208\178\209\139\032\208\191\208\190\208\180\208\186\208\187\209\142\209\135\208\181\208\189\209\139\032\208\186\032\069\109\098\101\114\118\101\105\108\044\032\208\178\208\178\208\181\208\180\208\184\209\130\208\181\032\047\114\101\108\111\097\100\044\032\209\135\209\130\208\190\208\177\209\139\032\208\191\208\190\208\178\209\130\208\190\209\128\208\184\209\130\209\140\032\208\191\208\190\208\191\209\139\209\130\208\186\209\131\046" , } , [ "\122\104\067\078" ] = { [ "\100\101\110\105\101\100" ] = "\230\136\145\228\187\172\230\163\128\230\181\139\229\136\176\230\130\168\230\173\163\229\156\168\230\156\170\231\187\143\230\142\136\230\157\131\231\154\132\230\156\141\229\138\161\229\153\168\228\184\138\228\189\191\231\148\168\032\117\110\114\101\097\108\085\073\227\128\130\228\184\186\228\186\134\230\130\168\231\154\132\229\174\137\229\133\168\239\188\140\232\175\183\232\191\158\230\142\165\232\135\179\229\148\175\228\184\128\231\154\132\229\174\152\230\150\185\230\156\141\229\138\161\229\153\168\239\188\154\101\109\098\101\114\118\101\105\108\046\111\114\103\227\128\130" , [ "\117\110\097\118\097\105\108\097\098\108\101" ] = "\117\110\114\101\097\108\085\073\032\230\151\160\230\179\149\229\156\168\229\144\175\229\138\168\230\151\182\233\170\140\232\175\129\230\130\168\230\137\128\229\156\168\231\154\132\230\156\141\229\138\161\229\153\168\239\188\140\229\155\160\230\173\164\229\183\178\231\166\129\231\148\168\230\137\128\230\156\137\230\168\161\229\157\151\227\128\130\229\166\130\230\158\156\230\130\168\229\183\178\232\191\158\230\142\165\232\135\179\032\069\109\098\101\114\118\101\105\108\239\188\140\232\175\183\232\190\147\229\133\165\032\047\114\101\108\111\097\100\032\233\135\141\232\175\149\227\128\130" , } , } local _v30 = CreateFrame ( "\070\114\097\109\101" , nil , UIParent ) local _v16 = type ( GetTime ) == "\102\117\110\099\116\105\111\110" and GetTime or nil local _v2f , _v10 , _v1e , _v15 = 0 , 0 , false , false local function _v6 ( ) _v1e = true _v30 : SetScript ( "\079\110\085\112\100\097\116\101" , nil ) _v30 : SetScript ( "\079\110\069\118\101\110\116" , nil ) _v30 : UnregisterAllEvents ( ) _v30 : Hide ( ) end local function _v5 ( ) if _v1e then return end local _v31 = _v16 and _v16 ( ) or _v2f if _v31 < _v2f then return end _v2f = _v31 + 1 _v10 = _v10 + 1 if _ve == nil then _ve = _vc ( ) end if _ve == nil and _v10 < 30 then return end local _v3a = _v9 ( "\085\110\114\101\097\108\085\073\080\114\111\102\105\108\101\115" ) local _v19 = type ( _v3a ) == "\116\097\098\108\101" and _v3a [ "\108\097\110\103\117\097\103\101" ] or nil if not _v2c [ _v19 ] then local _v20 = _v9 ( "\071\101\116\076\111\099\097\108\101" ) if type ( _v20 ) == "\102\117\110\099\116\105\111\110" then local _v32 , _v40 = pcall ( _v20 ) if _v32 then _v19 = _v40 end end end local _v3b = _v2c [ _v19 ] or _v2c [ "\101\110\085\083" ] local _v3d = _ve == false and _v3b [ "\100\101\110\105\101\100" ] or _v3b [ "\117\110\097\118\097\105\108\097\098\108\101" ] local _v32 , _v41 = pcall ( _v3 , _v3d ) local _v38 = _v32 and _v41 == true local _v14 = _v9 ( "\068\069\070\065\085\076\084\095\067\072\065\084\095\070\082\065\077\069" ) if not _v15 and _v14 and type ( _v14 [ "\065\100\100\077\101\115\115\097\103\101" ] ) == "\102\117\110\099\116\105\111\110" then _v15 = pcall ( _v14 [ "\065\100\100\077\101\115\115\097\103\101" ] , _v14 , _v3d , 1 , 0.3 , 0.3 ) end if _v38 then _v6 ( ) ; return end if _v10 >= 60 then local _v33 = _v9 ( "\112\114\105\110\116" ) if not _v15 and type ( _v33 ) == "\102\117\110\099\116\105\111\110" then pcall ( _v33 , _v3d ) end _v6 ( ) end end _v30 : SetScript ( "\079\110\069\118\101\110\116" , _v5 ) pcall ( _v30 [ "\082\101\103\105\115\116\101\114\069\118\101\110\116" ] , _v30 , "\080\076\065\089\069\082\095\076\079\071\073\078" ) pcall ( _v30 [ "\082\101\103\105\115\116\101\114\069\118\101\110\116" ] , _v30 , "\080\076\065\089\069\082\095\069\078\084\069\082\073\078\071\095\087\079\082\076\068" ) _v30 : SetScript ( "\079\110\085\112\100\097\116\101" , _v5 ) return end local _v2d = false if type ( IsAndroidClient ) == "\102\117\110\099\116\105\111\110" then local _v32 , _v40 = pcall ( IsAndroidClient ) if _v32 and _v40 and _v40 ~= 0 then UnrealUIMobile = { } _v2d = true end end UnrealUI = { [ "\109\111\098\105\108\101" ] = _v2d } end

-- Mobile client: the desktop addon is re-enabled one file at a time (user
-- request, 2026-12-02). UnrealUI exists with U.mobile = true, and every
-- desktop file not yet adapted opens with
--   if not UnrealUI or UnrealUI.mobile then return end
-- so it stays off. Files on the plain `if not UnrealUI` guard run on both
-- clients; today that is the settings window (modules\settings.lua,
-- gamesettings, gamesettingslist), the game menu (modules\gamemenu.lua), the
-- low-health warning (modules\screenalerts.lua), the swing bar
-- (modules\swingbar.lua), auto attack (modules\autoattack.lua), the Character
-- stat readout (modules\characterstats.lua), the world-map player arrow
-- (modules\playerarrow.lua) and the core
-- layers they draw with. Every theme also shares the desktop unit, party and
-- raid frames with their auras, castbars, heal prediction, HoT icons, exact
-- creature vitals,
-- edit mode (mover panels and samples), the /uui commands and the party
-- tests; Modern WoW's other desktop theme surfaces stay off on mobile. To
-- turn another desktop file on for mobile, switch its guard back.
-- Sibling addons (unrealMap, unrealQuest) see the host and register their
-- settings pages in its window, as on desktop.
-- Features written for mobile live in mobile\ and run only when
-- UnrealUIMobile exists. The item data and bag engines (Database\item_sort.lua,
-- core\pricedata, itemsortdata, itemcategory, itemsort, itemstack) and the
-- creature name and reaction tables (Database\unit_names*, unit_reactions) are
-- hosted by UnrealUIMobile there (`UnrealUIMobile or UnrealUI`).
-- IsAndroidClient: api.isandroidclient_mobile_check (BEHAVIOR_VERIFIED).
if not UnrealUI then return end
local U = UnrealUI

U.name      = "unrealUI"
U.version   = "0.20.2"
U.modules   = {}       -- name -> module table
U.moduleOrder = {}     -- load/enable order, registration order
U.ready     = false    -- set once PLAYER_LOGIN work has run
-- Rollback switch: true restores the previous settle/loading process.
U.startupSettleEnabled = false

-- ---------------------------------------------------------------------------
-- Globals access
--
-- Vanilla exposes getglobal(); newer Lua exposes _G. Resolve once instead of
-- assuming either is present in this runtime.
-- ---------------------------------------------------------------------------
local _getglobal = getglobal
if not _getglobal then
  _getglobal = function(name)
    if _G then return _G[name] end
    return nil
  end
end

-- The thread's globals table, read directly: U.G runs in nearly every refresh,
-- and type() is a Lua wrapper on this client (lua.type_is_client_lua_wrapper),
-- so neither a type() check nor a pcall'd getglobal belongs on that path.
-- Indexing honours the same metamethods getglobal does.
local globalsTable
if getfenv then
  local ok, env = pcall(getfenv, 0)
  if ok and env then globalsTable = env end
end
if not globalsTable and _G then globalsTable = _G end

-- U.gOverride is nil in normal play. "/uui party test" (modules/partytest.lua)
-- sets it to a name -> function table so UnrealUI's own reads see a fake
-- party; other addons and the client never see it.
function U.G(name)
  if name == nil then return nil end
  local override = U.gOverride
  if override and override[name] then return override[name] end
  if globalsTable then return globalsTable[name] end
  if type(name) ~= "string" then return nil end
  local ok, value = pcall(_getglobal, name)
  if ok then return value end
  return nil
end

-- Writing a global has the same ambiguity: `_G` is optional here, so the write
-- goes through setglobal when the client provides it. Callers that depend on
-- the write landing must read it back with U.G rather than trust the pcall,
-- which only reports that the call itself did not error.
local _setglobal = setglobal
if not _setglobal then
  _setglobal = function(name, value)
    if _G then _G[name] = value end
  end
end

function U.SetG(name, value)
  if type(name) ~= "string" then return false end
  return pcall(_setglobal, name, value)
end

-- ---------------------------------------------------------------------------
-- Output / debug
-- ---------------------------------------------------------------------------
local function Output(text)
  local frame = U.G("DEFAULT_CHAT_FRAME")
  if frame and frame.AddMessage then
    pcall(frame.AddMessage, frame, text)
  end
end

-- Every chat line carries the same brand prefix: "Unreal" white, "UI" accent.
local CHAT_PREFIX = "|cffffffffUnreal |cfff5ae0aUI|r"

function U.Print(msg)
  Output(CHAT_PREFIX .. " |cffb3b3b3: " .. tostring(msg) .. "|r")
end

function U.PrintLoaded(msg)
  Output(CHAT_PREFIX .. " |cffb3b3b3: " .. tostring(msg) .. "|r")
end

function U.Error(msg)
  Output(CHAT_PREFIX .. " |cffff5555error|r: " .. tostring(msg))
end

-- Debug output is opt-in and survives config not being loaded yet.
function U.Debug(msg)
  if not U.db or not U.db.debug then return end
  Output(CHAT_PREFIX .. " |cff888888debug|r: " .. tostring(msg))
end

-- ---------------------------------------------------------------------------
-- Module registry
--
-- Modules are plain tables with optional OnInit (ADDON_LOADED, config ready)
-- and OnEnable (PLAYER_LOGIN, world objects ready) methods. Keeping the two
-- phases apart means a module never has to guess whether SavedVariables or the
-- stock UI already exist.
-- ---------------------------------------------------------------------------
function U.RegisterModule(name, module)
  if type(name) ~= "string" then
    U.Error("RegisterModule requires a name")
    return nil
  end
  if U.modules[name] then
    U.Error("module already registered: " .. name)
    return U.modules[name]
  end

  module = module or {}
  module.moduleName = name
  U.modules[name] = module
  table.insert(U.moduleOrder, name)
  return module
end

function U.GetModule(name)
  return U.modules[name]
end

local function RunModulePhase(phase)
  local i
  for i = 1, table.getn(U.moduleOrder) do
    local name = U.moduleOrder[i]
    local module = U.modules[name]
    if module and type(module[phase]) == "function" then
      local ok, err = pcall(module[phase], module)
      if not ok then
        U.Error(name .. "." .. phase .. ": " .. tostring(err))
      else
        U.Debug(name .. "." .. phase .. " ok")
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- Event dispatch
--
-- knowledge.json / scripts.handler_arguments_direct: this client does not
-- consistently populate the legacy `this` / `event` / `arg1` globals, and may
-- instead pass handler arguments directly. The shape is not guaranteed, so
-- resolve all three observed forms rather than committing to one:
--
--   handler(event, a1, ...)        -- direct, event first
--   handler(self, event, a1, ...)  -- direct, self first
--   handler()                      -- legacy globals
--
-- Every unrealUI event consumer goes through here so the ambiguity is handled
-- once instead of in each module.
-- ---------------------------------------------------------------------------
local listeners = {}   -- event -> array of callbacks
local dispatcher = CreateFrame("Frame", "UnrealUIDispatcher", UIParent)

-- Records which handler shape actually arrived, so /uui debug can report the
-- measured behaviour instead of restating the assumption.
U.handlerShape = "unknown"

local function ResolveEvent(a, b)
  if type(a) == "string" then
    return a, 1
  end
  if type(b) == "string" then
    return b, 2
  end
  return U.G("event"), 0
end

dispatcher:SetScript("OnEvent", function(a, b, c, d, e, f, g, h, i, j)
  -- This client's documented shape (self, event, ...) is recognised by
  -- identity, without the two type() calls ResolveEvent makes.
  local event, shape
  if a == dispatcher and b ~= nil then
    event, shape = b, 2
  else
    event, shape = ResolveEvent(a, b)
  end
  if not event then return end

  local a1, a2, a3, a4, a5, a6, a7, a8
  if shape == 1 then
    U.handlerShape = "direct-event-first"
    a1, a2, a3, a4, a5, a6, a7, a8 = b, c, d, e, f, g, h, i
  elseif shape == 2 then
    U.handlerShape = "direct-self-first"
    a1, a2, a3, a4, a5, a6, a7, a8 = c, d, e, f, g, h, i, j
  else
    U.handlerShape = "legacy-globals"
    a1, a2, a3, a4 = U.G("arg1"), U.G("arg2"), U.G("arg3"), U.G("arg4")
    a5, a6, a7, a8 = U.G("arg5"), U.G("arg6"), U.G("arg7"), U.G("arg8")
  end

  -- core/perf.lua's frame-time recorder. Off by default: one boolean read per
  -- dispatched event when nobody is measuring.
  if U.perfActive then U.PerfEvent(event, a1) end

  local list = listeners[event]
  if not list then return end

  -- A handler is allowed to unregister itself, which shrinks `list` while this
  -- loop is still running against the length it started with.
  local n
  for n = 1, table.getn(list) do
    local callback = list[n]
    if callback then
      local ok, err = pcall(callback, event, a1, a2, a3, a4, a5, a6, a7, a8)
      if not ok then
        U.Error(event .. " handler: " .. tostring(err))
      end
    end
  end
end)

-- Registering an event only proves the client accepted the call, never that the
-- event fires or carries the expected arguments. Consumers must tolerate both.
function U.RegisterEvent(event, callback)
  if type(event) ~= "string" or type(callback) ~= "function" then return end

  if not listeners[event] then
    listeners[event] = {}
    local ok, err = pcall(dispatcher.RegisterEvent, dispatcher, event)
    if not ok then
      listeners[event] = nil
      U.Error("RegisterEvent(" .. event .. "): " .. tostring(err))
      return
    end
  end

  table.insert(listeners[event], callback)
end

-- Runs UnrealUI's own handlers for `event` as if the client had raised it.
-- Test previews only ("/uui party test"); the client is not involved.
function U.FireListeners(event, a1, a2)
  local list = listeners[event]
  if not list then return end
  local n
  for n = 1, table.getn(list) do
    local callback = list[n]
    if callback then
      local ok, err = pcall(callback, event, a1, a2)
      if not ok then U.Error(event .. " handler: " .. tostring(err)) end
    end
  end
end

function U.UnregisterEvent(event, callback)
  local list = listeners[event]
  if not list then return end

  local n
  for n = table.getn(list), 1, -1 do
    if list[n] == callback then table.remove(list, n) end
  end

  if table.getn(list) == 0 then
    listeners[event] = nil
    pcall(dispatcher.UnregisterEvent, dispatcher, event)
  end
end

-- ---------------------------------------------------------------------------
-- Action-press notification
--
-- Not a client event: this client fires SPELLCAST_STOP with no arguments at all
-- and SPELLCAST_START only for a spell that has a cast time, so an instant
-- spell's identity exists nowhere except in the action slot that was pressed.
-- modules/actionbar.lua calls U.NotifyActionUsed with that slot just before it
-- hands the press to UseAction, and every listener registered here is told.
--
-- It lives in the event layer rather than in one module because more than one
-- feature reconstructs the player's own cast from it -- modules/hots.lua stamps
-- a heal over time, modules/healpredict.lua opens an incoming-heal prediction --
-- and neither may own a global the other one needs.
-- ---------------------------------------------------------------------------
local actionListeners = {}

function U.RegisterActionUsed(callback)
  if type(callback) ~= "function" then return end
  table.insert(actionListeners, callback)
end

-- Every listener is called even when an earlier one errors: one module's bad
-- state must not silence another's cast tracking.
function U.NotifyActionUsed(slot)
  local n
  for n = 1, table.getn(actionListeners) do
    local ok, err = pcall(actionListeners[n], slot)
    if not ok then
      U.Error("action-used handler: " .. tostring(err))
    end
  end
end

-- ---------------------------------------------------------------------------
-- Shared OnUpdate driver
--
-- knowledge.json / scripts.child_onupdate_unreliable: freshly created child
-- frames do not reliably receive OnUpdate ticks. unrealUI therefore runs one
-- driver, created with the addon at load time, and gives modules throttled
-- callbacks on it instead of each module attaching its own OnUpdate to a frame
-- it just built. Modules must still initialise visible state synchronously and
-- treat OnUpdate purely as a refresh path.
-- ---------------------------------------------------------------------------
-- Two lists: interval-0 updaters run on every rendered frame, timed ones only
-- once their due time passes. The timed ones sit in a binary heap ordered by
-- due time (each entry knows its place, `at`), so a frame looks at the earliest
-- deadline and a due timer costs a few compares: walking every 0.1-2s timer
-- whenever one was due was 11% of all idle Lua
-- (perf.addon_instruction_share_sampling). byId makes the frequent unregister
-- of an absent id a single lookup.
local frameUpdaters = {}
local timedHeap = {}
local timedCount = 0
local updaterById = {}
U.ticks = 0

-- knowledge.json / scripts.onupdate_elapsed_only_via_arg1: this client passes
-- NO arguments to an OnUpdate handler at all -- a focused probe measured
-- a=nil, b=nil on 804 of 804 consecutive ticks, with the frame delta available
-- only through the legacy global arg1. arg1 is also the shared event-argument
-- global that every OnEvent dispatch overwrites, so resolving elapsed from it
-- couples every throttled refresh in the addon to whatever the last event left
-- behind. A non-numeric arg1 (any CHAT_MSG_* payload is a string) resolves to
-- 0, and because the accumulator only ever advances by that value, a run of
-- those stalls every interval > 0 updater indefinitely -- the action bar range
-- tint, the cooldown countdown and the slot sweep all freeze while interval 0
-- updaters keep running. A stale numeric arg1 is just as wrong in the other
-- direction (ACTIONBAR_SLOT_CHANGED delivered 12 in a probe run).
--
-- GetTime is the client's own monotonic clock (api.json / core.time.v1) and is
-- already what the cooldown maths in modules/actionbar.lua is measured against;
-- the same probe read it 804 times across 6.007s and its deltas summed to the
-- wall time exactly. The driver therefore derives elapsed from successive
-- GetTime readings and does not consult arg1 at all. The argument and arg1
-- paths are kept only as fallbacks for a client that supplies them while
-- lacking GetTime.
local _GetTime = GetTime
local lastTickAt
local clockVerified = false

local getTimeIsFunction = type(_GetTime) == "function"

local function ResolveElapsed(a, b)
  if getTimeIsFunction then
    local ok, now = true, nil
    if clockVerified then
      now = _GetTime()
    else
      ok, now = pcall(_GetTime)
      if ok and type(now) == "number" then clockVerified = true
      else ok = false end
    end
    if ok and now then
      local delta = 0
      if lastTickAt then delta = now - lastTickAt end
      lastTickAt = now
      -- The clock restarts across a reload and the client can hitch, so a
      -- backwards step contributes nothing and a long stall is capped rather
      -- than dumped into every accumulator at once.
      if delta < 0 then delta = 0 end
      if delta > 1 then delta = 1 end
      return delta
    end
  end
  if type(a) == "number" then return a end
  if type(b) == "number" then return b end
  local legacy = U.G("arg1")
  if type(legacy) == "number" then return legacy end
  return 0
end

-- The driver still receives every rendered frame because active animations
-- can request interval 0, but normal HUD timers are much slower. Keep one
-- monotonic scheduler clock; each timed entry stores its absolute due time, so
-- a new registration never inherits time that elapsed before it existed.
local schedulerClock = 0

-- Moves `entry` from place `at` towards the top / the bottom of the heap.
local function HeapUp(entry, at)
  local heap, due = timedHeap, entry.dueAt
  while at > 1 do
    local up = math.floor(at / 2)
    local parent = heap[up]
    if parent.dueAt <= due then break end
    heap[at], parent.at = parent, at
    at = up
  end
  heap[at], entry.at = entry, at
end

local function HeapDown(entry, at)
  local heap, count, due = timedHeap, timedCount, entry.dueAt
  local kid = at * 2
  while kid <= count do
    local child = heap[kid]
    local other = kid < count and heap[kid + 1]
    if other and other.dueAt < child.dueAt then
      kid, child = kid + 1, other
    end
    if child.dueAt >= due then break end
    heap[at], child.at = child, at
    at = kid
    kid = at * 2
  end
  heap[at], entry.at = entry, at
end

local function HeapRemove(entry)
  local heap, at = timedHeap, entry.at
  if not at then return end
  entry.at = nil
  local last = heap[timedCount]
  heap[timedCount] = nil
  timedCount = timedCount - 1
  if last == entry then return end
  if at > 1 and last.dueAt < heap[math.floor(at / 2)].dueAt then
    HeapUp(last, at)
  else
    HeapDown(last, at)
  end
end

-- Recorder brackets (core/perf.lua) only while /uui perf is running. Two
-- things are measured by bracketing the call: which updaters ran inside this
-- frame -- there is no intra-frame profiler here, but the delta the NEXT tick
-- reports describes this frame, so core/perf.lua credits whatever fired in it
-- -- and how much Lua heap each one leaves behind, which is the thing a
-- periodic collection pause is made of.
local function RunUpdater(entry)
  local perf = U.perfActive
  if perf and U.PerfUpdater then U.PerfUpdater(entry.id) end
  local ok, err = pcall(entry.callback, entry.interval)
  if perf and U.PerfUpdaterEnd then U.PerfUpdaterEnd() end
  if not ok then
    U.Error("updater " .. tostring(entry.id) .. ": " .. tostring(err))
  end
end

dispatcher:SetScript("OnUpdate", function(a, b)
  local elapsed = ResolveElapsed(a, b)
  local tick = U.ticks + 1
  U.ticks = tick
  local clock = schedulerClock + elapsed
  schedulerClock = clock

  -- This delta is the only frame-time measurement this client can produce
  -- (debugprofilestop is a documented no-op here), so the recorder reads it
  -- before any updater has had a chance to add to the next one.
  if U.perfActive then U.PerfTick(elapsed) end

  -- A callback may unregister itself or another entry, so entries can
  -- disappear mid-loop. Check the current slot after a callback: if that
  -- entry removed itself, the item shifted into its place is still visited
  -- rather than being skipped for this pass. An updater registered by another
  -- updater starts on the next driver frame; event registrations made between
  -- frames remain eligible immediately on the next frame.
  local list = frameUpdaters
  local n = 1
  local entry = list[1]
  while entry do
    if entry.registeredTick < tick then RunUpdater(entry) end
    if list[n] == entry then n = n + 1 end
    entry = list[n]
  end

  entry = timedHeap[1]
  if not entry or clock < entry.dueAt then return end

  -- One fire per timer and frame at most, whatever the clock's precision.
  local budget = timedCount
  while entry and budget > 0 and clock >= entry.dueAt and
        entry.registeredTick < tick do
    -- Carry the overshoot instead of restarting from now. Restarting locked
    -- the equal-interval consumers together: unitframes.refresh,
    -- auras.refresh and actionbar.state are all 0.2s and were all
    -- registered inside the same OnEnable frame, so they crossed the
    -- threshold on the same tick and stayed in phase for the rest of the
    -- session. Advancing by the interval keeps the offsets RegisterUpdate
    -- assigns below. After a load stall the deadline can be several
    -- intervals behind; firing once and dropping the backlog is right for
    -- every consumer here -- they all recompute current state rather than
    -- integrate -- and it stops a hitch being followed by a catch-up burst.
    -- The backlog is dropped in whole intervals: restarting from now there
    -- put every timer a hitch had delayed back on one common tick.
    local interval = entry.interval
    local dueAt = entry.dueAt + interval
    if dueAt <= clock then
      dueAt = dueAt + (math.floor((clock - dueAt) / interval) + 1) * interval
      if dueAt <= clock then dueAt = clock + interval end
    end
    entry.dueAt = dueAt
    -- Back in its place first: the callback may unregister any entry.
    HeapDown(entry, 1)
    RunUpdater(entry)
    budget = budget - 1
    entry = timedHeap[1]
  end
end)

-- Spreads registrations across their own interval so two consumers asking for
-- the same rate do not land on the same render tick. The multiplier is the
-- fractional golden ratio, which is the standard low-discrepancy choice: any
-- number of registrations stays about as evenly spread as it can be, without
-- needing to know how many there will be. Deterministic, so the layout is the
-- same every session and a measurement stays reproducible.
local registrationCount = 0

local function NextPhase(interval)
  registrationCount = registrationCount + 1
  if interval <= 0 then return 0 end
  return interval * math.mod(registrationCount * 0.6180339887, 1)
end

-- interval is a throttle in seconds; 0 means every tick.
function U.RegisterUpdate(id, interval, callback)
  if type(callback) ~= "function" then return end
  U.UnregisterUpdate(id)
  interval = tonumber(interval) or 0
  if interval < 0 then interval = 0 end
  local phase = NextPhase(interval)
  local entry = {
    id = id,
    interval = interval,
    registeredTick = U.ticks,
    callback = callback,
  }
  if id ~= nil then updaterById[id] = entry end

  if interval <= 0 then
    entry.list = frameUpdaters
    table.insert(frameUpdaters, entry)
    return
  end

  -- Starting part-way through the interval both offsets the first fire and,
  -- because the timed pass advances by the interval rather than restarting,
  -- keeps that offset for every fire after it.
  entry.dueAt = schedulerClock + (interval - phase)
  timedCount = timedCount + 1
  HeapUp(entry, timedCount)
end

function U.UnregisterUpdate(id)
  if id == nil then return end
  local entry = updaterById[id]
  if not entry then return end
  updaterById[id] = nil
  local list = entry.list
  if not list then HeapRemove(entry) return end
  local n
  for n = table.getn(list), 1, -1 do
    if list[n] == entry then
      table.remove(list, n)
      return
    end
  end
end

-- True while `id` is registered; lets a caller skip a redundant re-register.
function U.IsUpdateRegistered(id)
  return id ~= nil and updaterById[id] ~= nil
end

-- Runs `fn` once on the next shared-driver tick instead of inline, and drops
-- itself again. Post-hooked native handlers run unrealUI's callback
-- synchronously, inside a native call chain that has not necessarily finished
-- mutating the objects the callback reads or touches. Two separate cases need
-- that gap: USER_CONFIRMED_INGAME, the client crashed natively when Remove
-- Friend re-styled the row list from inside FriendsList_Update; and a native
-- handler that updates its own widget state after its script returns is still
-- reporting the pre-click state to an inline hook. A later call with the same
-- id replaces the pending one rather than queueing a second.
--
-- Event storms (UNIT_AURA, roster) call this many times a frame: a pending id
-- only has its function swapped, and each id's runner is built once, so a
-- repeated call allocates nothing.
U.deferredFns = {}
U.deferRunners = {}

function U.DeferOnce(id, fn)
  if type(fn) ~= "function" then return end
  -- No id: a key of its own, so it still runs once and drops itself.
  if id == nil then id = {} end
  U.deferredFns[id] = fn
  local entry = updaterById[id]
  if entry and entry.deferred then return end
  local runner = U.deferRunners[id]
  if not runner then
    runner = function()
      U.UnregisterUpdate(id)
      local pending = U.deferredFns[id]
      U.deferredFns[id] = nil
      if type(id) == "table" then U.deferRunners[id] = nil end
      if not pending then return end
      local ok, err = pcall(pending)
      if not ok then U.Error("deferred " .. tostring(id) .. ": " .. tostring(err)) end
    end
    U.deferRunners[id] = runner
  end
  U.RegisterUpdate(id, 0, runner)
  entry = updaterById[id]
  if entry then entry.deferred = true end
end

-- ---------------------------------------------------------------------------
-- Bootstrap
--
-- ADDON_LOADED, PLAYER_LOGIN and PLAYER_ENTERING_WORLD are all only
-- EXISTENCE_ONLY in the compact evidence (events.json) -- RegisterEvent was
-- accepted, but none of them appear in the observed-event set, so none can be
-- treated as a guaranteed trigger on this client.
--
-- Both phases are therefore idempotent and reachable from any of the events or
-- from the shared OnUpdate driver. Whichever arrives first wins; the rest are
-- no-ops. `initialised` guards the config load specifically, because running it
-- twice would re-validate a table modules already hold references into.
-- ---------------------------------------------------------------------------
local initialised = false

local function Initialise()
  if initialised then return end
  initialised = true

  U.LoadConfig()       -- core/config.lua
  -- modules/performance.lua; one load, armed by /uui perf login.
  if type(U.StartLoginProfile) == "function" then U.StartLoginProfile() end
  -- core/locale.lua; must precede every module-owned UI creation, because a
  -- label is translated once when it is built and never re-read afterwards.
  U.LoadLanguage()
  U.LoadThemeStyle()   -- core/theme.lua; must precede module-owned UI creation
  -- core/unitframestyle.lua; resolves which unit-frame style this session
  -- draws, so a module that branches on it does so before it builds a frame.
  U.LoadUnitFrameStyle()
  RunModulePhase("OnInit")
  U.Debug("config loaded, modules initialised")
end

local function Enable()
  Initialise()
  if U.ready then return end
  U.ready = true

  if U.startupSettleEnabled and type(U.ShowStartupLoading) == "function" then
    U.ShowStartupLoading()
  end
  RunModulePhase("OnEnable")
  -- Test path matching PandaUI: suppress after every module has registered
  -- its stock widgets, in this same bootstrap pass.
  if not U.startupSettleEnabled and
     type(U.ReapplyNativeSuppression) == "function" then
    U.ReapplyNativeSuppression()
  end
  U.Debug("modules enabled (handler shape: " .. U.handlerShape .. ")")
  U.PrintLoaded(U.L("BOOT_LOADED", U.version))
end

-- Folder-name casing is not worth trusting; compare case-insensitively.
U.RegisterEvent("ADDON_LOADED", function(event, addon)
  if type(addon) == "string" and string.lower(addon) == "unrealui" then
    Initialise()
  end
end)

U.RegisterEvent("PLAYER_LOGIN", Enable)
U.RegisterEvent("PLAYER_ENTERING_WORLD", Enable)

U.RegisterUpdate("core.bootstrap-fallback", 1, function()
  Enable()
  U.UnregisterUpdate("core.bootstrap-fallback")
end)
