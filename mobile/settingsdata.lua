-- unrealUI :: mobile/settingsdata.lua
--
-- Mobile client: what the touch settings window (mobile/settingswindow.lua)
-- shows, as data (user request, 2026-12-03: a dedicated touch-first settings
-- interface on the shared settings logic).
--
-- Nothing here stores a setting of its own: every row reads and writes
-- through the logic the desktop window uses -- U.GetLanguage / U.SetLanguage
-- (core/locale.lua), U.GetThemeStyle / U.SetThemeStyle (core/theme.lua), the
-- profile calls of core/config.lua -- or through the saved value the mobile
-- feature's own control uses (bags, talent advice, minimap, camera trail,
-- HUD places). So the desktop window, the feature windows and this one
-- always agree.
--
-- A category is { id, label, sub, icon, coords, Items(), live }; `live` has
-- nothing to Apply. One with `pages` = { { id, label, Items, live }, ... }
-- has a button per page in its band instead of `sub` and Items. Items()
-- returns the rows in order:
--   section  { kind = "section", text }
--   toggle   { kind = "toggle", key, title, desc, get, set, reload }
--   choice   { kind = "choice", style = "segments" | "cards", key, title,
--              desc, options = { { value, text, sub, icon, swatch, disabled,
--              run } }, get, set, reload }; an option with run() acts at
--              once when tapped instead of being staged
--   option   { kind = "option", key, value, title, desc, get, set, reload }
--            one row of a list choice (the profiles); rows sharing a key are
--            one choice; `buttons` = action items drawn on the selected row
--   action   { kind = "action", title, desc, button, run, enabled, danger,
--            selects }; `prompt` = { text, detail, value } asks for a
--            line of text given to run(); `selects` = an input key whose whole text is
--            selected after run() succeeds; run() may return a second
--            value, a message shown in the footer until the next tap
--   info     { kind = "info", title, desc, status, color }, nothing to tap
--   input    { kind = "input", key, title, hint, get, set, selectAll,
--            button, run }, a text field whose set() runs as it is typed
--            in; `selectAll` selects its whole text when tapped; `button`
--            draws a button left of it that runs run() then selects it all
--            (unless run() returns false)
--   pager    { kind = "pager", title, min, max, step, get, set, immediate },
--            centred arrows around the page text
-- A stepper is { kind = "stepper", min, max, step, ... }. A toggle with
-- `needs` = another toggle row is greyed out while that one is off; segments
-- with `columns` wrap onto more lines.
-- toggle / choice / option values are staged by the window and written by
-- set() on Apply (at once with `immediate`); `reload` marks a value that
-- only shows after a reload. An action runs at once, behind a confirm.
-- `external` categories open the shared settings window on a sibling addon's
-- pages instead.
--
-- One top-level table (rules/unreal-ui.md, Lua local budget).

if not UnrealUIMobile or not UnrealUI then return end

local SD = {
  M = UnrealUIMobile,
  U = UnrealUI,
  MOBILE = "Interface\\AddOns\\unrealUI\\media\\Textures\\Mobile\\",
}
UnrealUIMobile.settingsData = SD

function SD.L(key, a, b)
  local text = SD.M.L(key)
  if a ~= nil then
    local ok, value = pcall(string.format, text, a, b)
    if ok then text = value end
  end
  return text
end

-- Desktop strings (locales/*.lua run on mobile too).
function SD.UL(key, a, b)
  if type(SD.U.L) ~= "function" then return key end
  return SD.U.L(key, a, b)
end

function SD.Call(name, a, b)
  local fn = getglobal(name)
  if type(fn) ~= "function" then return false end
  return pcall(fn, a, b)
end

-- Saved values ---------------------------------------------------------------------

function SD.Store(key)
  if type(UnrealUIMobileDB) ~= "table" then UnrealUIMobileDB = {} end
  if type(UnrealUIMobileDB[key]) ~= "table" then UnrealUIMobileDB[key] = {} end
  return UnrealUIMobileDB[key]
end

function SD.Bags()
  local bw = SD.M.bags
  if bw and type(bw.Saved) == "function" then return bw.Saved() end
  return SD.Store("bags")
end

function SD.Talents()
  local TL = SD.M.talents
  if TL and type(TL.Saved) == "function" then return TL.Saved() end
  return SD.Store("talents")
end

-- Every place set by holding a HUD button is forgotten. The window buttons
-- go back on their next layout pass (quickhud.lua, every quarter second); a
-- quick action slot goes back when the client lays its HUD out again, hence
-- the /reload in the confirm text.
function SD.ResetHud()
  if type(UnrealUIMobileDB) == "table" then UnrealUIMobileDB.quickMove = nil end
  local qa = SD.M.quickActions
  if qa and qa.hud and type(qa.hud.Update) == "function" then pcall(qa.hud.Update) end
end

-- Icons ----------------------------------------------------------------------------

-- A cell of the Quick Menu's icon sheet (mobile/quickmicrobar.lua: 128 px
-- cells, 8 columns, normal then dark per icon).
function SD.MicroCoords(cell)
  local index = cell * 2
  local row = math.floor(index / 8)
  local x, y = (index - row * 8) * 128, row * 128
  return { x / 1024, (x + 128) / 1024, y / 512, (y + 128) / 512 }
end

SD.MICRO = SD.MOBILE .. "micro-icons"

-- Unreal addons ----------------------------------------------------------------------

-- The General page's list of the Unreal addons (modules/addonlist.lua), installed
-- or not, then how to install them.
function SD.AddonItems(items)
  local list = SD.U.addonList
  if not list then return end
  local known = list.Installed(list.LIST[1].folder) ~= nil
  table.insert(items, { kind = "section", text = SD.UL("ADDONS_LIST_TITLE"),
    note = known and list.CountText() or nil })
  local n
  for n = 1, table.getn(list.LIST) do
    local addon = list.LIST[n]
    local key, color, icon = list.Status(addon.folder)
    local row = { kind = "info", title = addon.name, desc = SD.UL(addon.note) }
    if key then
      row.status = SD.UL(key)
      row.color = color
      row.icon = icon
    end
    table.insert(items, row)
  end
  table.insert(items, { kind = "info", title = SD.UL("ADDONS_HOWTO"),
    desc = SD.UL("ADDONS_NOTE") })
end

-- Categories -----------------------------------------------------------------------

function SD.GeneralItems()
  local U = SD.U
  local items = {}

  table.insert(items, { kind = "section", text = SD.L("SET_SEC_LANGUAGE") })
  local languages = {}
  local list = type(U.GetLanguages) == "function" and U.GetLanguages() or {}
  local n
  for n = 1, table.getn(list) do
    local entry = list[n]
    local flags = U.media and U.media.languageFlag
    table.insert(languages, {
      value = entry.code,
      text = entry.label or entry.code,
      icon = flags and flags[entry.code] or nil,
    })
  end
  table.insert(items, {
    kind = "choice", style = "segments", key = "language", reload = true,
    title = SD.L("SET_LANGUAGE"), desc = SD.L("SET_LANGUAGE_DESC"),
    options = languages,
    get = function() return U.GetLanguage() end,
    set = function(value) U.SetLanguage(value) end,
  })

  table.insert(items, { kind = "section", text = SD.UL("SETTINGS_THEME_STYLE") })
  local themes = {}
  local styles = type(U.GetThemeStyles) == "function" and U.GetThemeStyles() or {}
  for n = 1, table.getn(styles) do
    local style = styles[n]
    local subKey = "SET_THEME_SUB_" .. string.upper(string.gsub(style.id or "", "-", "_"))
    local sub = SD.L(subKey)
    if sub == subKey then sub = nil end
    if not style.available then
      sub = SD.L("SET_UNAVAILABLE")
    elseif style.wip then
      sub = (sub and (sub .. " ") or "") .. SD.UL("SETTINGS_THEME_WIP")
    end
    table.insert(themes, {
      value = style.id, text = style.label or style.id, sub = sub,
      disabled = not style.available,
    })
  end
  table.insert(items, {
    kind = "choice", style = "cards", key = "theme", reload = true,
    title = SD.L("SET_THEME"), desc = SD.L("SET_THEME_DESC"),
    options = themes,
    get = function() return U.GetThemeStyle() end,
    set = function(value) U.SetThemeStyle(value) end,
  })
  SD.AddonItems(items)
  return items
end

function SD.InterfaceItems()
  local items = {}
  table.insert(items, { kind = "section", text = SD.UL("SETTINGS_PAGE_MINIMAP") })
  table.insert(items, {
    kind = "toggle", key = "minimap",
    title = SD.L("SET_SHOW_MINIMAP"), desc = SD.L("SET_SHOW_MINIMAP_HINT"),
    get = function() return not SD.Store("minimap").hidden end,
    set = function(value)
      SD.Store("minimap").hidden = (not value) and true or nil
      local mm = SD.M.minimap
      if mm and type(mm.Apply) == "function" then pcall(mm.Apply, true) end
    end,
  })
  if SD.M.minimap and SD.M.minimap.Coords then
    table.insert(items, {
      kind = "toggle", key = "minimapCoords",
      title = SD.L("SET_MINIMAP_COORDS"), desc = SD.L("SET_MINIMAP_COORDS_HINT"),
      get = function() return SD.M.minimap.Coords() end,
      set = function(value) SD.M.minimap.SetCoords(value) end,
    })
  end
  if SD.M.minimap and SD.M.minimap.Use24 then
    table.insert(items, {
      kind = "choice", style = "segments", key = "clockFormat",
      title = SD.L("SET_CLOCK_FORMAT"), desc = SD.L("SET_CLOCK_FORMAT_HINT"),
      options = {
        { value = "24", text = SD.L("SET_CLOCK_24") },
        { value = "12", text = SD.L("SET_CLOCK_12") },
      },
      get = function() return SD.M.minimap.Use24() and "24" or "12" end,
      set = function(value) SD.M.minimap.SetUse24(value == "24") end,
    })
  end
  -- The same saved value as the desktop checkbox (modules/screenalerts.lua).
  table.insert(items, { kind = "section", text = SD.UL("SCREEN_ALERTS_PAGE") })
  table.insert(items, {
    kind = "toggle", key = "lowHealth",
    title = SD.UL("SCREEN_ALERTS_LOW_HEALTH"), desc = SD.UL("SCREEN_ALERTS_LOW_HEALTH_HINT"),
    get = function()
      return SD.U.ModuleConfig("screenalerts", { lowHealth = true }).lowHealth and true or false
    end,
    set = function(value)
      SD.U.ModuleConfig("screenalerts", { lowHealth = true }).lowHealth = value and true or false
      if type(SD.U.ApplyScreenAlerts) == "function" then SD.U.ApplyScreenAlerts() end
    end,
  })
  table.insert(items, { kind = "section", text = SD.L("SET_HUD") })
  local mover = SD.M.quickActions and SD.M.quickActions.mover
  if mover then
    table.insert(items, {
      kind = "toggle", key = "hudLock",
      title = SD.L("SET_HUD_LOCK"), desc = SD.L("SET_HUD_LOCK_HINT"),
      get = function() return mover.Locked() end,
      set = function(value) mover.SetLocked(value) end,
    })
  end
  -- The same saved value as the desktop checkbox (modules/settings.lua).
  table.insert(items, {
    kind = "toggle", key = "autoAttack",
    title = SD.UL("SETTINGS_AUTO_ATTACK"), desc = SD.L("SET_AUTO_ATTACK_HINT"),
    get = function()
      return SD.U.ModuleConfig("autoattack", { enabled = false }).enabled and true or false
    end,
    set = function(value)
      SD.U.ModuleConfig("autoattack", { enabled = false }).enabled = value and true or false
    end,
  })
  -- The same saved value as the desktop checkbox (modules/settings.lua).
  -- Width and height are on the bar's own Edit Mode panel (modules/swingbar.lua).
  table.insert(items, {
    kind = "toggle", key = "swingBar",
    title = SD.UL("SETTINGS_SWING_BAR"), desc = SD.L("SET_SWING_BAR_HINT"),
    get = function()
      return SD.U.ModuleConfig("swingbar", { enabled = true }).enabled and true or false
    end,
    set = function(value)
      SD.U.ModuleConfig("swingbar", { enabled = true }).enabled = value and true or false
      if type(SD.U.ApplySwingBar) == "function" then SD.U.ApplySwingBar() end
    end,
  })
  if SD.M.hudCooldown then
    table.insert(items, {
      kind = "toggle", key = "hudCooldownText",
      title = SD.L("SET_COOLDOWN_TEXT"), desc = SD.L("SET_COOLDOWN_TEXT_HINT"),
      get = function() return SD.M.hudCooldown.TextEnabled() end,
      set = function(value) SD.M.hudCooldown.SetTextEnabled(value) end,
    })
  end
  if SD.M.hudLatency then
    table.insert(items, {
      kind = "toggle", key = "hudLatency",
      title = SD.L("SET_LATENCY"), desc = SD.L("SET_LATENCY_HINT"),
      get = function() return SD.M.hudLatency.Enabled() end,
      set = function(value) SD.M.hudLatency.SetEnabled(value) end,
    })
  end
  -- Hunters only (core/petfeed.lua).
  local feed = SD.U.petFeed
  if feed and SD.U.petFood and SD.U.petFood.IsHunter() then
    table.insert(items, {
      kind = "toggle", key = "autoFeedPet",
      title = SD.L("SET_AUTO_FEED"), desc = SD.L("SET_AUTO_FEED_HINT"),
      get = function() return feed.AutoEnabled() end,
      set = function(value) feed.SetAutoEnabled(value) end,
    })
  end
  -- The same saved value as the desktop checkbox (core/autorank.lua).
  table.insert(items, {
    kind = "toggle", key = "autoRank",
    title = SD.UL("ABC_AUTO_RANK"), desc = SD.UL("ABC_AUTO_RANK_HINT"),
    get = function() return SD.U.AutoRankEnabled() end,
    set = function(value) SD.U.SetAutoRankEnabled(value) end,
  })
  table.insert(items, {
    kind = "toggle", key = "spellPageTap",
    title = SD.L("SET_SPELL_PAGE_TAP"), desc = SD.L("SET_SPELL_PAGE_TAP_HINT"),
    get = function() return SD.M.pageButtons.TapMode() end,
    set = function(value) SD.M.pageButtons.SetTapMode(value) end,
  })
  if SD.M.swipeSlots then
    table.insert(items, {
      kind = "toggle", key = "swipeSlots",
      title = SD.L("SET_SWIPE_SLOTS"), desc = SD.L("SET_SWIPE_SLOTS_HINT"),
      get = function() return SD.M.swipeSlots.Enabled() end,
      set = function(value) SD.M.swipeSlots.SetEnabled(value) end,
    })
  end
  if SD.M.chat and SD.M.chat.FullEnabled then
    table.insert(items, {
      kind = "toggle", key = "chatFullScreen",
      title = SD.L("SET_CHAT_FULL"), desc = SD.L("SET_CHAT_FULL_HINT"),
      get = function() return SD.M.chat.FullEnabled() end,
      set = function(value) SD.M.chat.SetFullEnabled(value) end,
    })
  end
  local history = SD.U.chatHistory
  if history then
    table.insert(items, {
      kind = "toggle", key = "chatHistory",
      title = SD.L("SET_CHAT_HISTORY"), desc = SD.L("SET_CHAT_HISTORY_HINT"),
      get = function() return history.Enabled() end,
      set = function(value) history.SetEnabled(value) end,
    })
    table.insert(items, {
      kind = "action", title = SD.L("SET_CHAT_HISTORY_CLEAR"),
      desc = SD.L("SET_CHAT_HISTORY_CLEAR_HINT"), button = SD.L("SET_CHAT_HISTORY_CLEAR_BUTTON"),
      confirm = { text = SD.L("SET_CHAT_HISTORY_CLEAR_ASK"), detail = SD.UL("COMMON_CANNOT_BE_UNDONE") },
      run = SD.U.ClearChatHistory,
    })
  end
  if SD.M.gamepadBar then
    table.insert(items, {
      kind = "toggle", key = "gamepadBar",
      title = SD.L("SET_GAMEPAD_BAR"), desc = SD.L("SET_GAMEPAD_BAR_HINT"),
      get = function() return SD.M.gamepadBar.Enabled() end,
      set = function(value) SD.M.gamepadBar.SetEnabled(value) end,
    })
    table.insert(items, {
      kind = "choice", style = "segments", key = "padGlyphs",
      title = SD.L("SET_PAD_GLYPHS"), desc = SD.L("SET_PAD_GLYPHS_HINT"),
      options = {
        { value = "auto", text = SD.L("SET_PAD_GLYPHS_AUTO") },
        { value = "playstation", text = "PlayStation" },
        { value = "xbox", text = "Xbox" },
        { value = "switch", text = "Nintendo Switch" },
      },
      get = function() return SD.M.gamepadBar.GlyphStyle() or "auto" end,
      set = function(value) SD.M.gamepadBar.SetGlyphStyle(value) end,
    })
    -- Where jump, interact, the target menu and cancel live (gamepadbinds.lua
    -- binds.Basic). The buttons are glyphs, never named in text.
    table.insert(items, {
      kind = "choice", style = "segments", key = "padMain",
      title = SD.L("SET_PAD_MAIN"), desc = SD.L("SET_PAD_MAIN_HINT"),
      options = {
        { value = "main", text = SD.L("SET_PAD_MAIN_NONE") },
        { value = "LT", glyphs = { "LT" } },
        { value = "RT", glyphs = { "RT" } },
        { value = "RB", glyphs = { "RB" } },
        { value = "LT+RT", glyphs = { "LT", "RT" } },
      },
      get = function() return SD.M.gamepadBar.MainPage() or "main" end,
      set = function(value)
        SD.M.gamepadBar.SetMainPage(value ~= "main" and value or nil)
      end,
    })
    -- Left stick: strafe (keyboard scheme) or free, as the touch stick
    -- (gamepadbinds.lua binds.cvars).
    local padBinds = SD.M.gamepadBinds
    if padBinds and padBinds.SetStickFree then
      table.insert(items, {
        kind = "choice", style = "segments", key = "padStick",
        title = SD.L("SET_PAD_STICK"), desc = SD.L("SET_PAD_STICK_HINT"),
        options = {
          { value = "keys", text = SD.L("SET_PAD_STICK_KEYS") },
          { value = "free", text = SD.L("SET_PAD_STICK_FREE") },
        },
        get = function() return padBinds.StickFree() and "free" or "keys" end,
        set = function(value) padBinds.SetStickFree(value == "free") end,
      })
    end
  end
  if SD.M.cameraStick then
    table.insert(items, {
      kind = "toggle", key = "cameraStick",
      title = SD.L("SET_CAMERA_STICK"), desc = SD.L("SET_CAMERA_STICK_HINT"),
      get = function() return SD.M.cameraStick.Enabled() end,
      set = function(value)
        SD.Store("minimap")   -- makes sure UnrealUIMobileDB exists
        SD.M.cameraStick.SetEnabled(value)
      end,
    })
    table.insert(items, {
      kind = "toggle", key = "cameraStickReverse", needs = "cameraStick",
      title = SD.L("SET_CAMERA_STICK_REVERSE"), desc = SD.L("SET_CAMERA_STICK_REVERSE_HINT"),
      get = function() return SD.M.cameraStick.Reversed() end,
      set = function(value)
        SD.Store("minimap")   -- makes sure UnrealUIMobileDB exists
        SD.M.cameraStick.SetReversed(value)
      end,
    })
  end
  table.insert(items, {
    kind = "toggle", key = "cameraTrail",
    title = SD.L("SET_CAMERA_TRAIL"), desc = SD.L("SET_CAMERA_TRAIL_HINT"),
    get = function()
      return not (type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.noCameraTrail)
    end,
    set = function(value)
      SD.Store("minimap")   -- makes sure UnrealUIMobileDB exists
      UnrealUIMobileDB.noCameraTrail = (not value) and true or nil
    end,
  })
  table.insert(items, {
    kind = "toggle", key = "cameraTrailRgb",
    title = SD.L("SET_CAMERA_TRAIL_RGB"), desc = SD.L("SET_CAMERA_TRAIL_RGB_HINT"),
    get = function()
      return type(UnrealUIMobileDB) == "table" and UnrealUIMobileDB.rgbCameraTrail == true
    end,
    set = function(value)
      SD.Store("minimap")   -- makes sure UnrealUIMobileDB exists
      UnrealUIMobileDB.rgbCameraTrail = value and true or nil
    end,
  })
  -- The same value as the tip window's checkbox (mobile/tutorial.lua).
  table.insert(items, {
    kind = "toggle", key = "tipsAtLogin",
    title = SD.L("SET_TIPS_LOGIN"), desc = SD.L("SET_TIPS_LOGIN_HINT"),
    get = function()
      local tips = SD.M.tutorial
      return not tips or tips.ShowAtLogin()
    end,
    set = function(value)
      local tips = SD.M.tutorial
      if tips then tips.SetShowAtLogin(value) end
    end,
  })
  table.insert(items, {
    kind = "stepper", key = "tooltipFade", min = 100, max = 1000, step = 100,
    scale = 1000, suffix = " ms",
    title = SD.L("SET_TOOLTIP_FADE"), desc = SD.L("SET_TOOLTIP_FADE_HINT"),
    get = function() return SD.M.tooltip.FadeSeconds() end,
    set = function(value) SD.M.tooltip.SetFadeSeconds(value) end,
  })
  table.insert(items, {
    kind = "action", title = SD.L("SET_RESET_HUD"), desc = SD.L("SET_RESET_HUD_HINT"),
    button = SD.L("SET_RESET"),
    confirm = { text = SD.L("SET_RESET_HUD_ASK"), detail = SD.L("SET_RESET_HUD_DETAIL") },
    run = SD.ResetHud,
  })
  -- The radial menu (core/radial.lua): its HUD icon and its segments.
  local radial = SD.U.Radial
  if radial and radial.hud then
    table.insert(items, { kind = "section", text = SD.L("RADIAL_SET_TAB") })
    local hud = {
      kind = "toggle", key = "radialHud",
      title = SD.L("RADIAL_SET_HUD"), desc = SD.L("RADIAL_SET_HUD_HINT"),
      get = radial.hud.Enabled, set = radial.hud.SetEnabled,
    }
    table.insert(items, {
      kind = "toggle", key = "radialMenuHold", blockedBy = hud,
      title = SD.L("RADIAL_SET_HOLD"), desc = SD.L("RADIAL_SET_HOLD_HINT"),
      get = radial.MenuHoldEnabled,
      set = function(value) radial.SetOption("menuHold", value) end,
    })
    table.insert(items, hud)
    table.insert(items, {
      kind = "toggle", key = "radialQuestHud",
      title = SD.L("RADIAL_SET_QUEST_HUD"), desc = SD.L("RADIAL_SET_QUEST_HUD_HINT"),
      get = function() return radial.hud.QuestEnabled() end,
      set = function(value) radial.hud.SetQuestEnabled(value) end,
    })
    if SD.M.radialTap then
      table.insert(items, {
        kind = "toggle", key = "radialTap",
        title = SD.L("RADIAL_SET_TAP"), desc = SD.L("RADIAL_SET_TAP_HINT"),
        get = function() return SD.M.radialTap.Enabled() end,
        set = function(value)
          radial.SetOption("tripleTap", value and true or false)
          radial.hud.Refresh()
        end,
      })
    end
    table.insert(items, {
      kind = "action", title = SD.L("RADIAL_SET_CUSTOMIZE"),
      desc = SD.L("RADIAL_SET_CUSTOMIZE_HINT"), button = SD.L("RADIAL_CUSTOMIZE_BUTTON"),
      run = function()
        if type(SD.U.CloseSettings) == "function" then pcall(SD.U.CloseSettings) end
        radial.Customize()
      end,
    })
    table.insert(items, {
      kind = "action", title = SD.L("RADIAL_SET_RESET"), button = SD.L("RADIAL_RESET"),
      run = function() radial.Reset() end,
    })
    -- OPie's interaction options (R.Option); "Open at the mouse" is desktop only.
    table.insert(items, {
      kind = "toggle", key = "radialRelease",
      title = SD.L("RADIAL_SET_RELEASE"), desc = SD.L("RADIAL_SET_RELEASE_HINT"),
      glyph = "START",
      get = function() return radial.Option("release") and true or false end,
      set = function(value) radial.SetOption("release", value and true or false) end,
    })
    table.insert(items, {
      kind = "toggle", key = "radialCentre",
      title = SD.L("RADIAL_SET_CENTRE"), desc = SD.L("RADIAL_SET_CENTRE_HINT"),
      get = function() return radial.Option("centre") and true or false end,
      set = function(value) radial.SetOption("centre", value and true or false) end,
    })
    table.insert(items, {
      kind = "toggle", key = "radialLight",
      title = SD.L("RADIAL_SET_LIGHT"), desc = SD.L("RADIAL_SET_LIGHT_HINT"),
      get = function() return radial.Option("light") and true or false end,
      set = function(value) radial.SetOption("light", value and true or false) end,
    })
    table.insert(items, {
      kind = "toggle", key = "radialLabels",
      title = SD.L("RADIAL_SET_LABELS"),
      get = function() return radial.Option("labels") and true or false end,
      set = function(value) radial.SetOption("labels", value and true or false) end,
    })
    table.insert(items, {
      kind = "toggle", key = "radialTips",
      title = SD.L("RADIAL_SET_TIPS"),
      get = function() return radial.Option("tips") and true or false end,
      set = function(value) radial.SetOption("tips", value and true or false) end,
    })
    table.insert(items, {
      kind = "stepper", key = "radialScale", min = radial.scaleMin, max = radial.scaleMax,
      step = radial.scaleStep, suffix = "%",
      title = SD.L("RADIAL_SET_SCALE"),
      get = function() return radial.UserScale() * 100 end,
      set = function(value)
        value = tonumber(value) or radial.scaleMax
        -- Through its anchor, so a moved wheel stays where it is.
        if radial.RegisterLayout and radial.RegisterLayout() then
          SD.U.SetMoverScale(radial.layoutId, value)
        else
          radial.SetOption("scale", value)
        end
      end,
    })
  end
  return items
end

function SD.BagItems()
  local items = {}
  table.insert(items, { kind = "section", text = SD.L("BAGS_SETTINGS") })
  table.insert(items, {
    kind = "toggle", key = "bagsLeft",
    title = SD.L("BAGS_SET_LEFT"), desc = SD.L("SET_BAGS_LEFT_DESC"),
    get = function() return SD.Bags().left and true or false end,
    set = function(value)
      SD.Bags().left = value and true or nil
      local bw = SD.M.bags
      if bw and bw.frame and type(bw.Anchor) == "function" then pcall(bw.Anchor) end
    end,
  })
  table.insert(items, {
    kind = "toggle", key = "bagsRims",
    title = SD.L("BAGS_SET_RIMS"), desc = SD.L("SET_BAGS_RIMS_DESC"),
    get = function() return not SD.Bags().noRims end,
    set = function(value)
      SD.Bags().noRims = (not value) and true or nil
      local bw = SD.M.bags
      if bw and type(bw.Refresh) == "function" then pcall(bw.Refresh) end
    end,
  })
  -- The player's own categories (mobile/settingsbagcategories.lua).
  if type(SD.CustomCategoryRows) == "function" then SD.CustomCategoryRows(items) end
  return items
end

function SD.TalentItems()
  local items = {}
  table.insert(items, { kind = "section", text = SD.L("SET_SEC_ADVISOR") })
  table.insert(items, {
    kind = "toggle", key = "advice",
    title = SD.L("TA_SHOW_ADVICE"), desc = SD.L("SET_ADVICE_HINT"),
    get = function() return not SD.Talents().off end,
    set = function(value)
      SD.Talents().off = (not value) and true or nil
      local TL = SD.M.talents
      if TL and TL.built and type(TL.Refresh) == "function" then pcall(TL.Refresh, TL) end
    end,
  })
  return items
end

-- Nameplates (mobile/nameplates.lua): the desktop's option set (user request
-- 2026-12-03), with the desktop pages' own strings (modules/
-- nameplatesettings.lua), read and written through np.Setting /
-- np.SetSetting. Keys carry "np." so they never meet another category's.
-- Numbers are steppers (min/max/step in shown units, `scale` from stored),
-- the outline colour a row of swatches.
SD.NP_COLORS = {
  { 0.96, 0.68, 0.04 },
  { 1.00, 1.00, 1.00 },
  { 0.90, 0.20, 0.20 },
  { 0.30, 0.85, 0.35 },
  { 0.25, 0.55, 1.00 },
  { 0.70, 0.35, 1.00 },
}

function SD.NpSetting(key)
  local np = SD.M.nameplates
  if not np then return nil end
  return np.Setting(key)
end

function SD.NpSet(key, value)
  local np = SD.M.nameplates
  if np then np.SetSetting(key, value) end
end

function SD.NpRow(kind, key, title, row)
  row = row or {}
  row.kind = kind
  row.key = "np." .. key
  row.title = SD.UL(title)
  row.get = function() return SD.NpSetting(key) end
  row.set = function(value) SD.NpSet(key, value) end
  return row
end

function SD.NpToggle(items, key, title, desc)
  table.insert(items, SD.NpRow("toggle", key, title, { desc = desc and SD.UL(desc) or nil }))
end

function SD.NpStepper(items, key, title, min, max, step, scale, suffix)
  table.insert(items, SD.NpRow("stepper", key, title, {
    min = min, max = max, step = step, scale = scale, suffix = suffix,
  }))
end

-- choices: { value, locale key } pairs.
function SD.NpChoice(items, key, title, choices)
  local options = {}
  local n
  for n = 1, table.getn(choices) do
    table.insert(options, { value = choices[n][1], text = SD.UL(choices[n][2]) })
  end
  table.insert(items, SD.NpRow("choice", key, title, { style = "segments", options = options }))
end

-- The outline colour: the swatch matching the saved colour, if any.
function SD.NpColorItem()
  local options = {}
  local n
  for n = 1, table.getn(SD.NP_COLORS) do
    table.insert(options, { value = n, text = "", swatch = SD.NP_COLORS[n] })
  end
  return {
    kind = "choice", style = "segments", key = "np.highlight",
    title = SD.UL("NP_HIGHLIGHT_COLOR"), options = options,
    get = function()
      local r, g, b = SD.NpSetting("highlightR"), SD.NpSetting("highlightG"), SD.NpSetting("highlightB")
      local i
      for i = 1, table.getn(SD.NP_COLORS) do
        local c = SD.NP_COLORS[i]
        if r and g and b and math.abs(c[1] - r) < 0.01 and math.abs(c[2] - g) < 0.01 and
           math.abs(c[3] - b) < 0.01 then
          return i
        end
      end
      return nil
    end,
    set = function(value)
      local c = SD.NP_COLORS[value]
      if not c then return end
      SD.NpSet("highlightR", c[1])
      SD.NpSet("highlightG", c[2])
      SD.NpSet("highlightB", c[3])
    end,
  }
end

-- The preview's option values: the saved ones with the staged ones over them.
function SD.NpPreviewConfig(pending)
  local np = SD.M and SD.M.nameplates
  if not np or not np.DEFAULTS then return nil end
  local cfg = {}
  local key, default
  for key, default in pairs(np.DEFAULTS) do
    local staged = pending and pending["np." .. key]
    if staged then cfg[key] = staged.value else cfg[key] = np.Setting(key) end
    if cfg[key] == nil then cfg[key] = default end
  end
  local hl = pending and pending["np.highlight"]
  local c = hl and SD.NP_COLORS[hl.value]
  if c then cfg.highlightR, cfg.highlightG, cfg.highlightB = c[1], c[2], c[3] end
  return cfg
end

SD.NP_CORNERS = {
  { "TOPLEFT", "NP_POS_TOP_LEFT" }, { "TOPRIGHT", "NP_POS_TOP_RIGHT" },
  { "BOTTOMLEFT", "NP_POS_BOTTOM_LEFT" }, { "BOTTOMRIGHT", "NP_POS_BOTTOM_RIGHT" },
}
SD.NP_FORMATS = {
  { "percent", "NP_FORMAT_PERCENT" }, { "current", "NP_FORMAT_CURRENT" },
  { "curmax", "NP_FORMAT_CURMAX" }, { "curperc", "NP_FORMAT_CURPERC" },
  { "deficit", "NP_FORMAT_DEFICIT" },
}
SD.NP_TEXT_POS = { { "LEFT", "NP_POS_LEFT" }, { "CENTER", "NP_POS_CENTER" }, { "RIGHT", "NP_POS_RIGHT" } }
SD.NP_RAID_POS = { { "LEFT", "NP_POS_LEFT" }, { "TOP", "NP_POS_TOP" }, { "RIGHT", "NP_POS_RIGHT" } }
SD.NP_DISTANCE_POS = {
  { "TOP", "NP_POS_TOP" }, { "BOTTOM", "NP_POS_BOTTOM" }, { "LEFT", "NP_POS_LEFT" },
  { "RIGHT", "NP_POS_RIGHT" }, { "CENTER", "NP_POS_CENTER" },
}

function SD.NameplateItems()
  local items = {}
  local function Section(key) table.insert(items, { kind = "section", text = SD.UL(key) }) end

  Section("NP_HEADER_DISPLAY")
  table.insert(items, SD.NpRow("toggle", "enabled", "SETTINGS_NAMEPLATES", { reload = true }))
  table.insert(items, SD.NpRow("toggle", "showHostile", "NP_SHOW_HOSTILE",
    { desc = SD.L("SET_NP_VISIBILITY_HINT") }))
  table.insert(items, SD.NpRow("toggle", "showFriendly", "NP_SHOW_FRIENDLY",
    { desc = SD.L("SET_NP_VISIBILITY_HINT") }))
  SD.NpToggle(items, "showName", "NP_SHOW_NAME")
  SD.NpToggle(items, "abbrevNames", "NP_ABBREV_NAMES")
  SD.NpToggle(items, "showAuras", "SETTINGS_NAMEPLATE_AURAS")
  SD.NpToggle(items, "onlyMyAuras", "NP_ONLY_MY_AURAS")
  SD.NpChoice(items, "auraPosition", "NP_AURA_POSITION", SD.NP_CORNERS)
  SD.NpStepper(items, "auraGap", "NP_AURA_GAP", 0, 60, 1)
  SD.NpToggle(items, "attachTargetCast", "SETTINGS_NAMEPLATE_CASTBAR")

  Section("NP_HEADER_CLASS")
  SD.NpToggle(items, "classColorEnemy", "NP_CLASS_ENEMY", "NP_CLASS_HINT")
  SD.NpToggle(items, "classColorFriendly", "NP_CLASS_FRIENDLY")
  SD.NpToggle(items, "classColorFriendlyName", "NP_CLASS_FRIENDLY_NAME")
  SD.NpToggle(items, "showGuild", "NP_SHOW_GUILD")

  Section("NP_HEADER_SIZE")
  SD.NpStepper(items, "width", "NP_WIDTH", 80, 240, 5)
  local modernWow = not SD.M.theme or SD.M.theme.Style() == "modern-wow"
  if modernWow then
    SD.NpStepper(items, "artHealthHeight", "NP_HEALTH_HEIGHT", 10, 40, 1)
  else
    SD.NpStepper(items, "healthHeight", "NP_HEALTH_HEIGHT", 6, 30, 1)
  end
  SD.NpStepper(items, "verticalOffset", "NP_VERTICAL_OFFSET", -40, 40, 1)
  SD.NpStepper(items, "nameSize", "NP_NAME_SIZE", 8, 18, 1)
  SD.NpChoice(items, "nameAlign", "NP_NAME_ALIGN", SD.NP_TEXT_POS)
  SD.NpStepper(items, "healthTextSize", "NP_HEALTH_TEXT_SIZE", 8, 16, 1)

  Section("NP_HEADER_HEALTH_TEXT")
  SD.NpToggle(items, "showHealthText", "NP_SHOW_HEALTH_TEXT")
  SD.NpToggle(items, "abbrevNumbers", "NP_ABBREV_NUMBERS")
  SD.NpChoice(items, "healthFormat", "NP_HEALTH_FORMAT", SD.NP_FORMATS)
  SD.NpChoice(items, "healthTextPos", "NP_HEALTH_POS", SD.NP_TEXT_POS)

  Section("NP_HEADER_HIDE_HEALTH")
  SD.NpToggle(items, "hideEnemyNpc", "NP_HIDE_ENEMY_NPC")
  SD.NpToggle(items, "hideEnemyPlayer", "NP_HIDE_ENEMY_PLAYER", "NP_HIDE_HINT")
  SD.NpToggle(items, "hideNeutralNpc", "NP_HIDE_NEUTRAL_NPC")
  SD.NpToggle(items, "hideCritterHealth", "NP_HIDE_CRITTER")
  SD.NpToggle(items, "hideFriendlyNpc", "NP_HIDE_FRIENDLY_NPC")
  SD.NpToggle(items, "hideFriendlyPlayer", "NP_HIDE_FRIENDLY_PLAYER")
  SD.NpToggle(items, "keepHealthTarget", "NP_KEEP_TARGET")
  SD.NpToggle(items, "keepHealthDamaged", "NP_KEEP_DAMAGED")
  SD.NpToggle(items, "hideNameLevel", "NP_HIDE_NAME_LEVEL")

  Section("NP_HEADER_TOTEMS")
  SD.NpToggle(items, "hideTotemHealth", "NP_HIDE_TOTEM_HEALTH")
  SD.NpToggle(items, "totemIcons", "NP_TOTEM_ICONS", "NP_TOTEM_HINT")
  SD.NpStepper(items, "totemSize", "NP_TOTEM_SIZE", 12, 48, 1)

  Section("NP_HEADER_TARGET")
  SD.NpToggle(items, "fadeOthers", "NP_FADE_OTHERS")
  SD.NpStepper(items, "otherAlpha", "NP_OTHER_ALPHA", 10, 100, 5, 100, "%")
  SD.NpToggle(items, "targetZoom", "NP_TARGET_ZOOM")
  SD.NpStepper(items, "targetZoomPercent", "NP_TARGET_ZOOM_VALUE", 5, 60, 5, nil, "%")
  SD.NpToggle(items, "targetOutline", "NP_TARGET_OUTLINE")
  table.insert(items, SD.NpColorItem())

  Section("NP_HEADER_DISTANCE")
  SD.NpToggle(items, "showDistance", "NP_SHOW_DISTANCE", "NP_DISTANCE_HINT")
  SD.NpChoice(items, "distancePos", "NP_DISTANCE_POS", SD.NP_DISTANCE_POS)
  SD.NpStepper(items, "distanceX", "NP_RAID_ICON_X", -150, 150, 1)
  SD.NpStepper(items, "distanceY", "NP_RAID_ICON_Y", -60, 60, 1)
  SD.NpChoice(items, "frameDistancePos", "NP_FRAME_DISTANCE_POS", SD.NP_DISTANCE_POS)
  SD.NpStepper(items, "frameDistanceX", "NP_RAID_ICON_X", -150, 150, 1)
  SD.NpStepper(items, "frameDistanceY", "NP_RAID_ICON_Y", -60, 60, 1)

  Section("NP_HEADER_OUTLINES")
  SD.NpToggle(items, "outlineEnemy", "NP_OUTLINE_ENEMY")
  SD.NpToggle(items, "outlineNeutral", "NP_OUTLINE_NEUTRAL")
  SD.NpToggle(items, "outlineFriendlyNpc", "NP_OUTLINE_FRIENDLY_NPC")
  SD.NpToggle(items, "outlineFriendlyPlayer", "NP_OUTLINE_FRIENDLY_PLAYER")

  local np = SD.M and SD.M.nameplates
  if np and np.HasCombo and np.HasCombo() then
    Section("NP_HEADER_COMBO")
    SD.NpToggle(items, "comboPoints", "NP_COMBO_POINTS")
    SD.NpStepper(items, "comboSize", "NP_COMBO_SIZE", 4, 20, 1)
  end

  Section("NP_HEADER_RAIDICON")
  SD.NpToggle(items, "raidIcon", "NP_RAID_ICON", "NP_RAID_ICON_HINT")
  SD.NpChoice(items, "raidIconPos", "NP_RAID_ICON_POS", SD.NP_RAID_POS)
  SD.NpStepper(items, "raidIconSize", "NP_RAID_ICON_SIZE", 8, 40, 1)
  SD.NpStepper(items, "raidIconX", "NP_RAID_ICON_X", -40, 40, 1)
  SD.NpStepper(items, "raidIconY", "NP_RAID_ICON_Y", -40, 40, 1)
  return items
end

-- Profiles: the list is one staged choice ("profile"); the window passes the
-- row picked (`selected`, the staged value) to the actions that need one.
function SD.ProfileNotice(key, a, b)
  SD.U.Print(SD.UL("PROFILE_RELOAD_NOTICE", SD.UL(key, a, b)))
end

-- The selected profile row's own buttons; each is an action item. A profile a
-- character uses (the current one included) cannot be deleted; `blocked` says who.
function SD.ProfileButtons(name, deletable, blocked)
  local U = SD.U
  return {
    {
      kind = "action", button = SD.UL("PROFILE_RENAME"),
      prompt = { text = SD.UL("PROFILE_RENAME_ASK", name), detail = SD.UL("PROFILE_RENAME_RULE"), value = name },
      run = function(input)
        local newName = string.gsub(type(input) == "string" and input or "", "^%s*(.-)%s*$", "%1")
        if newName == name then return false end
        local ok, reason = U.RenameProfile(name, newName)
        if not ok then
          return false, SD.UL(reason == "exists" and "PROFILE_RENAME_EXISTS" or "PROFILE_RENAME_RULE")
        end
        U.Print(SD.UL("PROFILE_RENAMED", name, newName))
        return true
      end,
    },
    {
      kind = "action", button = SD.UL("COMMON_DELETE"), danger = true,
      enabled = deletable and true or false, blocked = blocked,
      confirm = { text = SD.L("SET_PROFILE_DELETE_DESC", name), detail = SD.UL("COMMON_CANNOT_BE_UNDONE") },
      run = function()
        if U.DeleteProfile(name) then
          SD.ProfileNotice("PROFILE_DELETED", name)
          return true
        end
        return false
      end,
    },
  }
end

function SD.ProfileItems(selected)
  local U = SD.U
  local items = {}
  local current = U.GetCurrentProfileName()
  selected = selected or current

  local deletable = {}
  local list = U.GetDeletableProfileNames() or {}
  local i
  for i = 1, table.getn(list) do deletable[list[i]] = true end

  table.insert(items, { kind = "section", text = SD.UL("PROFILE_SELECT") })
  local names = U.GetProfileNames(false) or {}
  local n
  for n = 1, table.getn(names) do
    local name = names[n]
    local desc = name == current and SD.L("SET_PROFILE_IN_USE") or nil
    local blocked = nil
    if not deletable[name] then
      local users = U.GetProfileUsers(name)
      if table.getn(users) > 0 then
        blocked = SD.UL("PROFILE_DELETE_BLOCKED", table.concat(users, ", "))
        -- Named under the selected row, whose Delete is greyed.
        if name == selected then desc = blocked end
      end
    end
    table.insert(items, {
      kind = "option", key = "profile", value = name, reload = true,
      title = name, desc = desc,
      buttons = SD.ProfileButtons(name, deletable[name], blocked),
      get = function() return U.GetCurrentProfileName() end,
      set = function(value)
        if value ~= U.GetCurrentProfileName() and U.SelectProfile(value) then
          SD.ProfileNotice("PROFILE_SELECTED", value)
        end
      end,
    })
  end

  local other = selected ~= current

  table.insert(items, { kind = "section", text = SD.L("SET_SEC_MANAGE") })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_CREATE_COPY"), desc = SD.UL("PROFILE_CREATE_HINT"),
    button = SD.L("SET_CREATE"), reload = true,
    run = function()
      local name = U.NextProfileName()
      if not name then
        U.Print(SD.UL("PROFILE_NO_NAME_FREE"))
        return false
      end
      if U.CreateProfile(name) then
        SD.ProfileNotice("PROFILE_CREATED", name)
        return true
      end
      return false
    end,
  })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_COPY_SETTINGS"),
    desc = other and SD.L("SET_PROFILE_COPY_DESC", selected, current) or SD.L("SET_PROFILE_PICK"),
    button = SD.L("SET_COPY"), reload = true, enabled = other,
    confirm = { text = SD.UL("COMMON_ARE_YOU_SURE"), detail = SD.L("SET_PROFILE_COPY_DESC", selected, current) },
    run = function()
      if U.CopyProfile(selected) then
        SD.ProfileNotice("PROFILE_COPIED", selected, U.GetCurrentProfileName())
        return true
      end
      return false
    end,
  })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_RESET"), desc = SD.UL("PROFILE_RESET_HINT"),
    button = SD.L("SET_RESET"), danger = true, reload = true,
    confirm = { text = SD.UL("COMMON_ARE_YOU_SURE"), detail = SD.UL("COMMON_CANNOT_BE_UNDONE") },
    run = function()
      local name = U.GetCurrentProfileName()
      if U.ResetCurrentProfile() then
        SD.ProfileNotice("PROFILE_WAS_RESET", name)
        return true
      end
      return false
    end,
  })

  -- Share (core/profileshare.lua): one field holds the exported string or the
  -- pasted one; SD.shareText lives only while the game runs. Mobile only: no
  -- Lua call reaches the clipboard (ui.system_clipboard_unavailable), but the
  -- phone keyboard copies and pastes a field's text. The field is a plain one,
  -- tapped directly like the chat input, so no selectAll, button or selects.
  table.insert(items, { kind = "section", text = SD.UL("PROFILE_SHARE_SECTION") })
  -- In-game send to a party or raid member by name (core/profilesend.lua);
  -- SD.sendName lives only while the game runs.
  table.insert(items, {
    kind = "input", key = "profile.sendName", title = SD.UL("PROFILE_SEND_NAME"),
    hint = SD.UL("PROFILE_SEND_NAME_HINT"),
    get = function() return SD.sendName or "" end,
    set = function(value) SD.sendName = value end,
  })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_SEND_TITLE"), desc = SD.UL("PROFILE_SEND_HINT"),
    button = SD.UL("PROFILE_SEND_BUTTON"),
    run = function()
      if type(U.SendProfileTo) ~= "function" then
        return false, SD.UL("PROFILE_SEND_UNAVAILABLE")
      end
      local ok, message = U.SendProfileTo(SD.sendName)
      if ok then SD.sendName = "" end
      return ok, message
    end,
  })
  table.insert(items, {
    kind = "input", key = "profile.share", title = SD.UL("PROFILE_SHARE_FIELD"),
    hint = SD.UL("PROFILE_SHARE_PASTE_HINT"),
    get = function() return SD.shareText or "" end,
    set = function(value) SD.shareText = value end,
  })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_SHARE_EXPORT"), desc = SD.UL("PROFILE_SHARE_TOUCH_HINT"),
    button = SD.UL("PROFILE_SHARE_EXPORT_BUTTON"),
    run = function()
      local text = U.ExportProfileString and U.ExportProfileString()
      if not text then
        return false, SD.UL("PROFILE_SHARE_EXPORT_FAILED")
      end
      SD.shareText = text
      return true, SD.UL("PROFILE_SHARE_TOUCH_EXPORTED")
    end,
  })
  table.insert(items, {
    kind = "action", title = SD.UL("PROFILE_SHARE_IMPORT"), desc = SD.UL("PROFILE_SHARE_IMPORT_HINT"),
    button = SD.UL("PROFILE_SHARE_IMPORT_BUTTON"), reload = true,
    run = function()
      if not U.ImportProfileString then return false end
      local ok, result = U.ImportProfileString(SD.shareText)
      if not ok then
        U.Print(SD.UL(result == "empty" and "PROFILE_SHARE_EMPTY" or "PROFILE_SHARE_INVALID"))
        return false
      end
      SD.shareText = ""
      SD.ProfileNotice("PROFILE_SHARE_IMPORTED", result)
      return true
    end,
  })
  return items
end

-- Sibling addons whose pages are registered in the shared settings window
-- (modules/settings.lua). Here they are categories of their own rows
-- (mobile/settingsaddons.lua); one that file cannot read keeps its
-- desktop-built pages, opened there (fullscreen on mobile,
-- modules/gamesettings.lua).
SD.EXTERNAL = {
  { scope = "unrealquest", label = "GAMESETTINGS_UNREALQUEST" },
  { scope = "unrealmap", label = "GAMESETTINGS_UNREALMAP" },
  { scope = "warfront", label = "GAMESETTINGS_WARFRONT" },
}

function SD.Categories()
  local U = SD.U
  local list = {
    { id = "general", label = SD.UL("SETTINGS_PAGE_GENERAL"), sub = SD.L("SET_CAT_GENERAL_SUB"),
      icon = SD.MOBILE .. "quick-drawer-gear", Items = SD.GeneralItems },
    { id = "interface", label = SD.L("SET_CAT_INTERFACE"), sub = SD.L("SET_CAT_INTERFACE_SUB"),
      icon = SD.MOBILE .. "hud-quick-menu", Items = SD.InterfaceItems },
    { id = "bags", label = SD.L("BAGS"), sub = SD.L("SET_CAT_BAGS_SUB"),
      icon = SD.MICRO, coords = SD.MicroCoords(8), Items = SD.BagItems },
    { id = "talents", label = SD.L("TALENTS"), sub = SD.L("SET_CAT_TALENTS_SUB"),
      icon = SD.MICRO, coords = SD.MicroCoords(3), Items = SD.TalentItems },
    { id = "nameplates", label = SD.UL("SETTINGS_PAGE_NAMEPLATES"), sub = SD.L("SET_CAT_NAMEPLATES_SUB"),
      icon = SD.MOBILE .. "quick-drawer-icon-enemy-plates", Items = SD.NameplateItems },
    -- mobile/settingsunitframes.lua.
    { id = "unitframes", label = SD.UL("UF_PAGE"), sub = SD.L("SET_CAT_UNITFRAMES_SUB"),
      icon = SD.MOBILE .. "quick-drawer-icon-friend-plates", Items = SD.UnitFrameItems },
    { id = "partyraid", label = SD.L("SET_CAT_PARTY_RAID"), sub = SD.L("SET_CAT_PARTY_RAID_SUB"),
      icon = SD.MICRO, coords = SD.MicroCoords(6), Items = SD.PartyRaidItems },
    { id = "profiles", label = SD.UL("SETTINGS_PAGE_PROFILES"), sub = SD.L("SET_CAT_PROFILES_SUB"),
      icon = SD.MICRO, coords = SD.MicroCoords(0), Items = SD.ProfileItems },
  }
  local n
  for n = 1, table.getn(SD.EXTERNAL) do
    local ext = SD.EXTERNAL[n]
    if type(U.HasIntegratedSettingsScope) == "function" and U.HasIntegratedSettingsScope(ext.scope) then
      local icon = type(U.GetIntegratedSettingsIcon) == "function" and U.GetIntegratedSettingsIcon(ext.scope)
      icon = icon or (U.media and U.media.texture and U.media.texture.addonLogo)
      local native = SD.AddonCategories and SD.AddonCategories(ext.scope, icon)
      if native then
        local i
        for i = 1, table.getn(native) do table.insert(list, native[i]) end
      else
        table.insert(list, {
          id = ext.scope, label = SD.UL(ext.label), external = ext.scope, icon = icon,
        })
      end
    end
  end
  return list
end

-- The listed category with rows of its own that `id` names, or that holds
-- the page `id` names (then the page's id too); nil when there is none.
function SD.FindCategory(id)
  if not id then return nil end
  local list = SD.Categories()
  local n, p
  for n = 1, table.getn(list) do
    local category = list[n]
    if not category.external then
      if category.id == id then return category end
      for p = 1, table.getn(category.pages or {}) do
        if category.pages[p].id == id then return category, id end
      end
    end
  end
  return nil
end

-- Desktop page ids (U.OpenSettingsPage) -> category.
SD.PAGE_CATEGORY = { general = "general", profiles = "profiles", mobile = "interface",
                     nameplates = "nameplates",
                     ["unitframes.general"] = "unitframes", ["unitframes.auras"] = "unitframes",
                     ["unitframes.colors"] = "unitframes", ["classic-modules"] = "unitframes",
                     ["unitframes.party"] = "partyraid", ["raidframes.general"] = "partyraid" }
