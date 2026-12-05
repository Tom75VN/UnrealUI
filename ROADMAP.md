# UnrealUI roadmap

Nameplates have their own list: [NAMEPLATES_ROADMAP.md](NAMEPLATES_ROADMAP.md).

## Performance (mobile measurement, 2026-12-05)

Measured on MuMu at the Crossroads, standing still, after a 2-hour session.
The FPS loss that builds up over a session comes from the client (its memory
grows; `/reload` does not bring the FPS back). The items below are fixed costs
or low risks, not that build-up.

- [ ] Lua garbage: 2.3 MB/s for all Lua together (every addon plus the client
      UI). Find out how much of it is UnrealUI's, then cut allocations in hot
      paths.
- [ ] Lua CPU: UnrealUI runs 23% of all Lua instructions (`/urp probe
      addoncpu`). Find the top files and trim them.
- [ ] `U.PostHookScript` (`core/stockui.lua`): no duplicate check, so a
      second call stacks a hook. Add a guard. `U.StyleStockTabGroup` hooks
      OnClick even when the tab is already styled; the GameTooltip
      OnShow/OnHide hooks (`modules/tooltip.lua`) have no guard either.
- [ ] Item-link caches are never cleared: `IC.cache` (`core/itemcategory.lua`),
      `IS.familyCache` (`core/itemsort.lua`), `QS.cache` (`core/itemslot.lua`).
      Growth is slow; cap them or clear them on zone change.

## Mobile: chat improvements

- [ ] Improve the mobile chat (`mobile/chat.lua`) with tab management: add,
      rename and remove tabs.
- [ ] Per-tab channel filters: choose which channels and message types each
      tab shows.

## Mobile: emote shortcuts on the HUD

- [ ] Emotes screen (`mobile/emotes.lua`): put any emote on the HUD as its own
      shortcut button, and take it off, the way the Quick Menu's "Customize
      HUD" does for windows (`mobile/quickhud.lua`, `mobile/quickmove.lua`):
      tap runs the emote, hold moves the button, places are saved.

## Mobile: interfaces to design and optimise

Desktop interfaces with no mobile equivalent yet. Listed from file guards and
headers, not tested in game.

| Done | Interface | Desktop source (`modules/`) |
| --- | --- | --- |
| [ ] | Breath bar | `breathbar.lua` |
| [ ] | Armor durability figure | `durabilityframe.lua` |
| [ ] | Logout/disconnect popups | `logout.lua` |
