# Changelog

Player-visible UnrealUI changes, newest first. Keep every bullet short, clear and focused on what changes for the player.

## [Unreleased]

## [0.20.2] - 2026-12-30

### Added

#### Desktop

- World map: on Unreal Map's seamless map, point at any zone to see its name and level range. Update Unreal Map too.

#### Mobile

- "Try on": preview mounts and pets in 3D, from chat links and your bags.

### Changed

#### Mobile

- Item links: linking an item closes the window, so you see the chat right away.
- Item links: "Paste into chat" now looks like the other buttons.

### Fixed

- Chat: clicking the same item link again repeated its "Item Level" line.

#### Desktop

- World map: the cursor coordinates were cut off.

#### Mobile

- Chat: available default channels, including LookingForGroup, join automatically.
- Chat: "Try on" covered the "Paste into chat" button of a clicked item link.

## [0.20.1] - 2026-12-29

### Added

- Character: your average item level, above your stats, and each worn item's level on its slot.
- Item tooltips: gear shows its item level.
- Inspect: see the average item level of the player you inspect.

#### Mobile

- Game Settings: "Start auto attack when targeting" option (off).
- Reputation: tap a faction to read about it, declare war, make it inactive or track it.
- Merchant: "Try on" shows a piece of gear on your character before you buy it.
- Chat: tap a gear link, then "Try on" to see it on your character.
- Game Settings: turn each Unreal Map data pack on or off.
- Game Settings: turn Unreal Map's seamless map on or off.

### Changed

- Hunter pet: automatic feeding now starts as soon as your pet is no longer happy.

### Fixed

- Zone name: entering a zone showed its name twice, the second time in dark blue.

#### Desktop

- World map: dragging a zoomed map sometimes jumped to another zone.
- Hunter: auto attack did not shoot distant targets with the bow or gun.
- Quick Binding: mouse buttons 4, 5 and the wheel click could not be bound.

#### Mobile

- Bags: tapping gear only showed the comparison with your equipped item at a merchant.
- World map: "find me" put you near the bottom edge instead of the middle of the screen.

## [0.20.0] - 2026-12-28

### Added

- A window tells you to update when a guild or group member has a newer UnrealUI.
- A window presents Unreal Homefront while missing or off, together with Warfront when both are.
- General settings: the Unreal addons list now includes Unreal Homefront.

#### Desktop

- Game Settings: Homefront has its own category, like Warfront.
- Game Settings: flags stand before the languages in the Warfront and Homefront menus.

#### Mobile

- Flight map: Chinese place names with unrealMap's Chinese World Maps pack.

#### Gamepad

- PC: the controller action bar from mobile, replacing the action bars while you play with a pad.
- PC: move through windows with the D-pad, change tabs, scroll, use items and close them.
- PC: Start opens the Game Menu, or the radial menu when held; Back opens bags or the map.
- PC: a Gamepad page in Game Settings turns the bar off and changes its buttons.

### Changed

- The Warfront window is clearer: each promise has its icon, and the button says where it leads.
- Game Settings: Warfront and Homefront each have a card at the top while missing or off.
- Party and raid frames: members too far to heal (40 yd) get darker, name included.
- Warfront: the welcome window and Settings banner also show when it is disabled.

#### Desktop

- The window asking for a like is easier to read, and its button opens UnrealUI's page.
- Like reminders: only one Unreal addon asks per login, each in turn.
- Like reminder: a close button at the top right, to decide later.

#### Mobile

- Stable master: new window to swap, stable or take out a pet with one tap.
- Unit frames: player and target buffs and debuffs now show their time left.
- Spellbook: many tabs now spread over two rows, so their names stay readable.
- Bags: using your Hearthstone closes them, so you see the cast.
- Merchant: the "Sell" button now shows coins, like "Buy".

### Fixed

- Party frames: with Modern WoW, the health value was too large for its bar.
- Bags and bank: sorting could swap the same two items back and forth, then stop.
- General settings: a disabled Unreal addon still showed as "Installed".

#### Desktop

- Tooltips: they sometimes flickered and switched to another style while shown.
- Tooltips: a creature's health bar could show the last player's health.
- Minimap: after a /reload, the icons you moved could go back to their first place.
- Bags: after a /reload, an item kept in your backpack could move to a special bag on its own.
- Game Settings: opening an addon's settings did not scroll the left menu to it.

#### Mobile

- Auto-run: on some phones, swiping turned neither the camera nor your character.
- Merchant: the "Sell" button was sometimes missing from your items.
- Hunter aspect bar: Aspect of the Monkey was missing when the game is not in English.
- Professions: the progress bar could disappear before your item was finished.
- Bags: the "Try on" window and the "..." menu could open under your items, for example after a merchant.
- Bags: the "Equip in which hand?" window opened behind your bags.
- Quick Menu: the Addons tab missed the minimap icons of some addons.
- Edit mode: the buffs frame ran off the screen and did not fit your icons.
- Game Settings: Unreal Quest's "Background opacity" did nothing, and "Nearest quests first" was missing.

#### Gamepad

- Action bar: a spell or wand on the left or right stick press did nothing while holding the left trigger.
- D-pad Up: after a /reload, your mount could replace the action you had put there.

## [0.19.0] - 2026-12-24

### Added

#### Mobile

- Player frame menu: "Clear Focus" removes your focus.

### Changed

- Busy fights: buffs, health bars and nameplates are lighter on performance.
- Action bars: lighter on performance during long cooldowns and while looting.

#### Desktop

- Tooltips following the cursor sit further away, so creatures stay visible.
- Tooltips: the health bar is red, yellow or green for hostile, neutral or friendly creatures.

### Fixed

- Radial menu: its animation and cooldowns could stall for a moment.
- Bag bar: its edit mode panel showed a code name instead of a help text.

#### Desktop

- Quest Log: the details pane you reopened closed again by itself.
- AddOns window: its title and counter showed the text of another list.
- Nameplates: some creatures showed the wrong reaction color until you hovered them.
- Action bars: the cooldown sweep sat off its slot. It now fits the icon.

#### Mobile

- Spellbook: the "Clear Slot" button looked disabled even when the slot held a spell.

#### Gamepad

- Button hints and menus could stop updating for a moment.

## [0.18.1] - 2026-12-21

### Added

- Tooltips: set items now show their set pieces and set bonuses.

#### Mobile

- Trade: enchanters can "Enchant" the other player's item from the trade window.
- World map: pinch to zoom in and out. An on-map hint shows the gesture.

#### Gamepad

- Stances, forms and hunter aspects: hold LB + RT, then press a button to take one.

### Changed

#### Mobile

- Merchant: an item's panel shows what you pay for the chosen quantity, not its sell price.
- Bags: an item's buttons sit side by side when they fit, leaving more room for its stats.
- Swipe slots fan above and left with wider gaps. They match the button’s size and style, and the hint is gone.
- Hidden nameplates use less processing power in crowded areas.
- Game Settings: "Compact quest tracker" off now means a scrolling list of the zone's quests.

### Fixed

- Unit frames: invite, promote, remove and other group actions did nothing from the target menu.

#### Desktop

- World map: opening it with the right button held zoomed out on release.
- Action bars: potions and other consumables you ran out of are now greyed out, showing 0.

#### Mobile

- Merchant: a typed quantity was ignored and only one was bought.
- Merchant: reopening an item's panel reset the quantity, so its "Buy" took only one.
- Bags: the hidden inventory could take taps meant for armor kit targets.
- Bags: the inventory covered Enchanting when opened from an item.
- Empty round swipe slots could turn grey.
- Bags: "Add to action bar" could ignore your tap on a spell slot.
- Popups: questions such as confirming an item drop no longer open behind the bag.
- Chat: the page buttons beside the movement stick covered its text.
- Chat: the channel list could open behind the message box.
- The XP bar could leave a visible strip at level 60.

### Removed

#### Desktop

- Minimap: the second arrow to your corpse; the game's own arrow still leads you back.

#### Mobile

- Game Settings: Unreal Quest's "Fullscreen quest journal" switch; its journal is always on.

## [0.18.0] - 2026-12-20

### Added

- Mailbox: tick several bag items and send them all, with the total cost shown first.
- Mailbox: type the start of a name in "To" and pick it from the suggestions.
- Warfront: a window presents Unreal Warfront now and then until you install it.
- Game Settings: a button to get Unreal Warfront, hidden once it is installed.
- Game Settings: the General page lists the Unreal addons and which are installed.
- Party frames: "Show party frames horizontally" option lines them up side by side (off).
- Minimap: "Player coordinates on the minimap" option shows where you are (off).
- Nameplates: "Also hide name and level" option where health bars are hidden (off).
- Unit frames: "Keep tick when the bar is full" option for mana and energy (off).

#### Mobile

- Guild bank: new window in the bank's style, with search, Sort, Stack, logs and your Inventory beside it.
- Spell buttons: slide from a spell to open four more around it, release to cast.
- Camera stick: "Reverse camera stick" option makes pushing down move the camera down (off).
- Chat tabs: tap "Channels" to choose which channels a tab shows, like Trade only.
- Quick Menu: new buttons to focus or unfocus your target, and to mount or dismount.
- Swimming: the Dive button sits beside Jump in the same round style, instead of over Target.
- Bags and bank: tap gear, then "Try on" to see your character wearing it in 3D.

#### Gamepad

- Settings: "Left stick" option runs where you point, like the touch stick (Strafe).

### Changed

#### Mobile

- World map: the Layers menu groups its options by addon, with each addon's icon.
- Quick Menu: Social & System buttons are reordered, with Main Menu and Edit Mode higher up.
- Edit Mode: buffs and debuffs now move and scale separately.

### Fixed

- Character: gear sets and slot arrows could not fill the second trinket or ring slot.
- Experience bar: an empty bar stayed on screen at level 60.
- Professions: rogues had no button to open Poisons and craft them.
- Pet frame: warlock pets showed a happiness face they don't have.

#### Desktop

- Chat: the chat flickered between its default and saved place as new messages arrived.
- Character: an error popup appeared when opening the pet tab.
- Character: the pet tab showed a happiness face for warlock pets.
- Merchant: an "Error moneyType not set" popup appeared when opening a vendor.
- Action bars: AZERTY keys & é " ' ( - è _ ç à did nothing on a new character.

#### Mobile

- Edit mode: the world tooltip ignored its moved anchor and stayed in place.
- World map: the back arrow sometimes failed to leave the displayed map.
- Merchant: a typed quantity was added after the "1" instead of replacing it.
- Merchant: item names and prices flashed on the left when selling or buying back.
- Bags: the tooltip of a world unit covered the bag window.
- Bags and bank: quest items had no colored border.
- Merchant: the quantity number was not centered in its box.

## [0.17.2] - 2026-12-16

### Added

- Action bars: "Auto-fill skills and ranks" option adds new abilities and higher ranks (on).
- Chat: each tab now types into its own channel: Raid, then Party, then Guild.
- Chat: history is kept across reloads and relogs, with a setting to turn it off or clear it.
- Game Settings: Warfront has its own category, like Unreal Quest and Unreal Map.
- Nameplates: "Name alignment" option to put the name left, center or right (left).

#### Mobile

- Character: "Gear Sets" button to save and swap outfits, with arrows on each slot to change one piece from your bags.
- Emotes: "Customize HUD" button to put emotes on screen, moved by holding their icon.
- Edit mode: move the world tooltip with its own anchor.
- Quick Menu: "Emotes" button in the Game Menu tab opens the Emotes window.

### Changed

- Minimap: the grouped icons menu opens when you hover the button, no click needed.

#### Desktop

- World map: the "Zoom" hint sits at the left of the header, no longer over the buttons.

### Fixed

- Edit mode: the cast bar's width and height went back to default after a reload.
- Minimap: the grouped icons button reacted poorly to the mouse and stayed highlighted after a drag.
- Edit mode: arrow key bindings could stay off after a crash while moving a frame.

#### Desktop

- Loot: the window could open darkened, with no item or close button clickable.

#### Mobile

- Aspect bar: an aspect could show the wrong icon again after a reload.
- Chat: a technical "unrealUI gamepad connected=false" line appeared at login.

## [0.17.1] - 2026-12-15

### Added

- Hunter pet: "Feed the pet automatically" option (off) feeds an unhappy pet until happy and warns when food runs out.

#### Mobile

- Action bar: cooldown timer on spell buttons. "Show cooldown timer" option (on), also in Edit mode.
- Radial menu: "Hold the Quick Menu button" switch (on). "Show a HUD icon" turns it off.

#### Gamepad

- Action bar: "Main actions page" moves jump, interact, target menu and cancel to LT, RT, RB or LT+RT, freeing A, X, Y and B for your spells (Main).
- Pet: with a pet out, the button hints show that LB + LT opens its bar.

### Changed

#### Mobile

- Merchant: tap the quantity and type the number to buy, instead of pressing + many times.

#### Gamepad

- Action bar: the pet and stance buttons are hidden, as the gamepad bar replaces them.

### Fixed

- Item tooltips: weapon and armor types stayed in English in translated games.
- Quest rewards: some reward tooltips showed no sell price.

#### Desktop

- Raid frames: the game's own raid frames also showed, duplicating them.

#### Mobile

- Flight map: unrealMap's HD map was missing on the Eastern Kingdoms.
- Merchant: stray item names and prices appeared on the left while selling.
- Quest window: reward details showed no vendor price.
- Character: the quantity of thrown weapons was not shown on the ranged slot.
- Action bar: the page "1" button blinked while the HUD was hidden.

## [0.17.0] - 2026-12-14

### Added

- Radial menu: "Minimap zoom" on the left page zooms your minimap in and out.

#### Desktop

- Game Settings: "Cursor trail" and "RGB cursor trail" options add a glow behind your mouse (off).

#### Mobile

- Radial menu: move and resize it with "Move & size" on the Customize screen.

#### Gamepad

- Spells, macros and items: press Y, pick a page with the D-pad, then the button to assign them.
- D-pad Up starts with your mount, or your Hearthstone until you have one.
- Spellbook: see a spell's controller shortcut, browse every button page and clear shortcuts.
- Spellbook: LB/RB switch tabs, or button pages once you choose a spell.
- Talents: read talents as you move, A learns, X opens Build Advisor.
- Quest Log: browse, search, follow and map your quests, with button icons on each action.
- Auction House: LB/RB switch tabs, LT/RT jump between panels, Right goes to Bid.
- Auction House: X searches or creates an auction, Y buys out, shown on the gold buttons.
- Bags: LB/RB switch tabs, even with only your bags open.
- Bags and bank: the "..." menu has its own button.
- Windows: the right stick scrolls the section you are in; scrollbars are never selected.
- Yes-or-no questions: press A or B, with no highlight to move.
- Game menu: the highlighted button now shows the A glyph.
- Game Settings: "Controller buttons" shows PlayStation, Xbox or Switch icons (Auto).
- Radial menu: point the right stick at any segment, diagonals included, for an exact pick.
- Radial menu: D-pad left and right step to the neighbouring segment.
- Radial menu: hints under the wheel show the right stick and D-pad controls.
- Radial menu: customize its segments, from the wheel or the emotes page.
- Radial menu: on "Minimap zoom", push the right stick up or down.
- Merchant: move into your Inventory and sell items.
- Bank, mailbox and trade: LB/RB switch the tabs of the side you are on.
- Merchant, bank, mailbox and trade: LT/RT jump to the left or right panel.
- World map: pan, center on yourself, zoom in with RT and out with LT.
- World map: press Y, highlight a layer and press A to toggle it.
- World map: press R3 for a free cursor, and R3 again to pan.
- World map: press RB, then move left or right between columns.
- World map: press X to browse unrealQuest quests with the D-pad.
- World map: Y opens the Quest Journal; on a quest card, X follows and Y opens it.
- Camera: the look-back icon marks R3. Tap to flip the camera, hold to zoom.
- Windows: every close button now shows the B glyph.
- Character: press X to transmogrify and B to close, shown on the buttons.
- Character: Up on a top equipment slot now jumps to the bottom one.

### Changed

#### Mobile

- World map: a larger player arrow that grows as you zoom in.
- Chat: a gold gem replaces the small yellow square on tabs with unread messages.
- Flight map: new design, using unrealMap's HD world map when installed.
- Flight master: a clearer flight confirmation with fare and a picture of the destination.
- Bags, bank, merchant, mail, trade, NPC and item text: Modern WoW scrollbars.
- Edit mode: Warriors and Druids now get bar 3 only, without bars 4 and 5.
- Gamepad bar: B uses a round icon matching the other action slots.
- Gamepad bar: the jump icon is centered within its disc.
- Gamepad bar: B and jump icons now use cleaner high-resolution artwork.
- Gamepad bar: the B icon is thicker and matches the gold HUD icon style.
- Character: Quick View has a centred title, without the hint beside it.

#### Gamepad

- Quick Menu: Start no longer opens it over an open window.
- Flight confirmation: just press A to fly or B to cancel.
- Popups: the left stick moves between buttons, like the D-pad.
- Bank, mailbox and trade: the controller starts on your items, not the tabs.
- LB + Y: a new raid marker no longer takes one you just placed on another enemy.
- Button bar: holding LB greys out targets and markers you cannot use.
- Button bar: B is greyed out when there is nothing to cancel.
- Gamepad bar hints: LB targets an ally, RB an enemy, holding Start opens the radial menu; auto-run, target menu and cancel hints removed.
- Button bar: more space around L3 and R3, in the Spellbook too.
- Radial menu: the left stick no longer picks segments; use the right stick.
- Button hints: the box is hidden when it only shows A and B.
- On-screen keyboard: removed the button hints shown under it.
- Camera: while holding R3, push up to zoom in and down to zoom out.
- Button bar: spell slots sit a little higher, clear of the button hints.

### Fixed

- Rogue: main-hand and off-hand poison charges were shown on each other's icons.
- Edit mode: a switched-off pet or target cast bar kept blinking.

#### Mobile

- Interaction icons: mining, herbs, skinning, locks and repairs were blurry.
- Chat: the chat box flickered and jumped around as new messages arrived.
- Chat: a chat moved in Edit mode jumped back to its old place while typing.
- Edit mode: bars 3-5 no longer share spells with spell pages; set their spells again.
- Bags and other windows: tapping them could open the Quick Menu hidden behind.
- Auto-run: after opening the map or a menu, swipes could stop steering your character.
- Trainer: your Available, Unavailable and Learned filters were forgotten between visits.
- Enchants and item use: tapping an item that refused it left its icon stuck under your finger.
- Pet bar: spell cooldowns drew a dark square over the round buttons.
- Chat: the "+" button that adds a tab was barely visible.

#### Gamepad

- Social, Spellbook and other full-screen windows: B did not close them.
- Bags: pressing A on some items did nothing.
- Bags: pressing B while moving an item left the move unfinished.
- Button bar: a quick tap on LB flashed the ally buttons.
- Button bar: the X icon at auctioneers, chests, signs and meeting stones was blurry.
- Gamepad bar: greyed-out buttons no longer animate when pressed.
- Chat: the on-screen keyboard showed only its button hints, without any keys.
- Text boxes: the on-screen keyboard could stay hidden behind screens like the trainer.
- Radial menu: the right stick could flip pages by accident.
- Merchant: "Buy Back" and "Buy" in an item's popup could not be reached.
- Merchant: hidden buttons could be pressed, and Y could show an error.
- On-screen keyboard: using it no longer moves the highlight or closes the window behind it.
- Menus and item panels: while one is open, you stay in it, and B closes it.
- Targeting buttons: LB and RB on screen looked blurry and jagged.
- Text boxes: the highlight now lines up with the box.
- Windows: pressing the D-pad at an edge no longer flashes the button hints.
- NPC and quest windows: the Goodbye button now shows the B glyph.
- Controller button icons were too small in menus, windows and the world map.

### Removed

#### Mobile

- Options: the "HUD Layout" button is gone; use unrealUI's Edit mode to move your HUD.

## [0.16.1] - 2026-12-12

### Added

- Item tooltips: the cheapest auction price you have seen shows under the sell price.
- Gamepad: during auto-run, move the camera to steer your character.

#### Mobile

- Gamepad: move through every window's buttons with the D-pad, A to press, B to close, LB/RB for tabs.
- Bags: a tapped item glows and is framed in its quality color.

### Changed

#### Mobile

- Auction house: a new full screen window to search, bid and sell by touch.
- Auction house: an item you sell is priced 1 copper under the cheapest one on sale.
- Radial menu: with a controller, point the left stick at a segment to pick it.
- Radial menu: controller buttons show as icons, in the wheel and its settings.
- Quick Menu: the controller D-pad now loops from one edge to the other.
- Spell buttons: round icons and cooldowns are much lighter, for smoother play and sound on your phone.
- HUD and nameplates: less constant background work for your phone.
- Hunter: the aspect icon no longer shows on screen while using a controller.

### Fixed

#### Mobile

- Bags: some players saw no quality colors on their gear.
- Radial menu: tapping three times on an open window no longer opens it.
- Gamepad: "The controller bindings could not be changed." showed at every login for some players.

### Removed

#### Mobile

- Gamepad: the item ring that opened when moving the right stick is gone.
- Radial menu: custom rings are gone; the main wheel and emotes stay.

## [0.16.0] - 2026-12-11

### Added

- Bags: green or red arrow on gear shows whether it beats what you wear.
- Settings: send your interface profile to a party or raid member by name, once every 5 minutes; they just accept to get it.
- Pet: one-tap "Feed pet" button appears when your pet is unhappy; move or hide it in Edit mode.
- Bags: while using Feed Pet, only food your pet eats stays lit.
- Bags: empty slots of quivers, ammo pouches and profession bags show a faded grey picture of the bag.
- Target frame and nameplate: "Only my debuffs" options (off) to track your own DoTs.
- Edit mode: set raid frame width and height from the Raid or Party anchor.
- Nameplates: "Show target distance" option (off), on the plate and on the target frame past its range, placed where you like.
- Radial menu: make your own rings of items, spells and menus, up to three pages each.
- Radial menu: "Ring options" to rename a ring, limit who and when, or give it a screen icon.
- Radial menu: put your macros on any segment from the new "Macros" tab.
- Radial menu: "Quest Items" shows cooldowns, and "Customize" there hides items you don't want.
- Radial menu: "Quest Items HUD icon" option (off), a button when you have a quest item to use.
- Radial menu: /uui radial quest opens your quest items directly.
- Radial menu: "Light the last segment used" option (off) to repeat it quickly.
- Radial menu: "Show segment names" and "Show tooltips" options (on) for a cleaner wheel.
- Radial menu: the lit segment grows, and the wheel fades out as it closes.
- Radial menu: /uui radial 1 opens your first ring directly.

#### Desktop

- Radial menu: choose its key in the radial menu settings.

#### Mobile

- Bags: "Feed pet" button on food your pet eats.
- Chat: tabs like on PC while typing, each showing only the messages you pick; tap the open tab to choose.
- Edit mode: "Add bar" in free mode mixes spell bars with your free buttons.
- Edit mode: spell bars can be an arc or full circle, with radius and rotation.
- Combat: red screen edges warn you when attacked behind a full screen window or map.
- Action buttons: dim with a red rim when your target is out of the spell's range.
- Settings: copy your interface profile as text to share it, or paste one to import.
- Settings: rename or delete a profile straight from the profile list.
- Settings: "Show low-health screen edges" option (on) turns the red warning off.
- Gamepad: controller action bar, button hints and navigation through menus.
- World map: shows your coordinates and those of the spot you touch.
- HUD: "Camera stick on HUD" option (off) adds a right camera stick that fades while you stand still.
- Radial menu: "3 taps to open" option (off) opens it without a HUD button.
- Radial menu: hold the Quick Menu button to open it.

### Changed

- Performance: smoother frame rate, and less memory used over long sessions.
- Bags: item slots and quality borders now look like WoW Forever's (Modern WoW and mobile).

#### Desktop

- Radial menu: the "Choose a segment" window has the Modern WoW look.

#### Mobile

- Breath bar: new look with time left; move or resize it in Edit mode.
- Logout, quit and resurrect popups now match the other mobile windows.
- Buffs and debuffs: icons beside the minimap sit closer together.
- Item details: bonus stats like "+1 Spirit" are now green.
- Transmogrify: redesigned to match the other windows.
- Edit mode: turn "Full screen chat" on or off from the chat's panel.
- Bags: gray items always show their coin icon, not only at a merchant.
- Radial menu: swipe anywhere on the screen to change page, not only on its title.
- Quick Menu: the panel's bottom border now reaches the edge.
- Pet frame: bigger happiness icon.
- Edit mode: the hunter's "Stance bar" anchor is now named "Aspect bar".

### Fixed

- Radial menu: "Sit / Stand" only sat you down; it now stands you up too.
- Radial menu: long names like "Hearthstone" broke in the middle of the word.
- Radial menu: the middle did not show your last segment's cooldown.
- Radial menu: names were hard to read at small wheel sizes.
- Radial menu: the "Spells" choices also listed food, drink and other items from your bars.
- Party frames: stayed on screen in a raid when UnrealUI's raid frames were off.
- Unit frames: a black box appeared at the top of the screen while in a party.
- Unit frames: with the level color on the portrait ring, the target's name and level were black.
- Item comparison: stat differences were missing on Chinese and Russian games.

#### Desktop

- Radial menu: clicking a page dot did nothing.
- Radial menu: the HUD button showed a question mark instead of its icon.
- Merchant: after a buyback, the last sold item slot could show or buy back the wrong item.

#### Mobile

- Add to action bar: you could not switch spell pages while choosing the slot.
- HUD: a Lua error could appear and stop the extra spell buttons from updating.
- Bags: raw pet food now goes on the action bar, as a macro that feeds your pet.
- Bags: no "Use" button on items that cannot be used.
- Bags: "Add to action bar" no longer shows on items that cannot go there.
- Item details: stats and bonuses were cut off; long ones now scroll with your finger.
- Item comparison: the equipped item covered confirmation popups, like the one before binding.
- Bags: gray items showed no coin icon while talking to a merchant.
- Merchant: buying an item back could remove a second item from the Buyback list.
- Low health: the red flash stayed hidden behind the world map and other windows.
- Nameplates: debuffs on your target showed no radial timer.
- Auto-run: after a camera swipe started on a spell button, swipes stopped steering your character.
- Character window: the Transmog button was missing.
- HUD: a round button overlapping a spell bar showed only its ring (radial icon, Quick Menu buttons, jump, target and others); it now draws fully on top.
- Minimap: tapping it during auto-run did not open the world map.
- Spellbook: choosing a spell for a HUD button in Edit Mode opened on page 1, not your kept page.
- Action bar: round spell icons flashed square when leaving Stealth or a stance.
- Stance and pet buttons: their round icons flashed square for a moment when tapped.
- Chat: in full or half screen, the input sat mid-screen above a black box.
- Chat: text from an open window, like Settings, showed through the full screen chat.
- Edit mode: the "Aspect bar" anchor sat beside the aspect button instead of on it.

### Removed

#### Desktop

- Radial menu: the "Hold, release to use" option; click the HUD button, then a segment.

#### Mobile

- Radial menu: "Hold, release to use" on the HUD icon, which never worked by touch; it stays for Start on a controller.

## [0.15.2] - 2026-12-09

### Added

- Radial menu: a wheel to open your windows, from a key binding or /uui radial on PC, and the Game tab of the Quick Menu on mobile.
- Radial menu: choose what each segment and emote opens ("Customize"), and show a HUD icon (off) you can move in Edit Mode.
- Radial menu: a "Quest Items" page to use your quest items without opening your bags.
- Radial menu: put bag items, action bar spells and forms on any segment, with their cooldowns.
- Radial menu: a "Travel" page with your Hearthstone and teleport spells.
- Radial menu: segments use the same icons as the Quick Menu.
- Radial menu: hold the HUD icon or Start, let go on a segment ("Hold, release to use", off).
- Radial menu: the middle can repeat your last segment ("Middle repeats the last segment", off).
- Radial menu: "Wheel size" setting, and "Open at the mouse" on PC (off).

#### Mobile

- HUD: a latency icon at the bottom left with its value in ms under it, green when low and red when high; hide it in the settings (on) and move it in Edit mode.
- Character: tap a worn item to unequip it, swap it from your bags, add it to a bar or enchant it.
- Character: the worn item you tap is highlighted while its details are open.
- One-handed weapons: choose main hand or off hand when equipping from your bags, and move a worn weapon to the other hand from the Character window.
- Edit mode: "Collapse spell buttons" adds a HUD button, with the same gold ring as the other HUD buttons, that hides or shows all your spells (off by default).
- Spell pages 5 and 6: hold or tap them like pages 2-4; turn each on beside the movement stick in Edit mode (off by default).
- Bags: tap a piece of gear, then "Enchant" to open Enchanting on it (needs the profession).
- Enchanting: shows the item to enchant; pick it from your worn gear or your bags.
- Edit mode: "Page buttons angle" turns the spell page buttons around the movement stick, always on screen.
- Edit mode: move and resize your stance bar, or hide it with "Show stance bar" (on).
- Hunter: your aspects join the stance bar, opened and moved like other classes' stances; turn it off in Edit mode (on).
- Edit mode: choose a "Square" or "Round" minimap (Square by default).
- Edit mode: the "Magnet" button is back (off by default).
- Quick Menu button: if it ends up off screen, too small or invisible, it returns to its default place by itself.

### Changed

#### Mobile

- Spell pages: without the page 1 button, the other page buttons move down into its place.
- Character: "Swap from bags" now uses opposing arrows for clearer recognition.
- Edit mode: "Clear slot" sits beside the spell button on spell bar panels, so less scrolling.
- Stance bar: with a single stance, like a rogue's Stealth, one tap casts it.
- Stance bar: the stance button now shows its cooldown, like Stealth's.

### Fixed

- Nameplates: some creatures kept the game's default nameplate instead of the UnrealUI one.

#### Mobile

- Auto-run: on some phones, the right of the screen stopped turning the camera and did not steer.
- Pet bar: sparkle effects showed in the middle of the screen on some devices.
- Enchanting: "Enchant" did nothing without the rod or reagents; it now tells you what is missing.
- Bags: an item picked up by holding dropped by itself; it now follows your finger and drops where you lift it.
- Nameplates: allied players showed red like enemies; they are now blue, as in the game.
- World map: the map now fits below the header and only goes under it when you zoom in.
- HUD spell buttons: a dark square cooldown could show over the round icon.
- Bags and bank: scrolling up or down from an item no longer picks it up; drag it sideways or hold it to move it.
- Spellbook: Aspect of the Monkey showed the wrong icon.

## [0.15.1] - 2026-12-09

### Added

- Mobile Macros: tap "Add to action bar", then tap the HUD slot it goes in.
- Mobile: using an armor kit, stone, oil or enchant opens your gear to tap where it goes.
- Mobile bags: tap a stack, choose how many, and "Split" it off.
- Mobile bags: tap an item, "Add to action bar", then tap the HUD slot it goes in.
- Mobile bags: tap an item, then "Drop" to destroy it, after a confirmation.
- Mobile Edit Mode: "Clear slot" empties a selected spell button that holds something.
- Mobile Spellbook: new "Pet" tab with your pet's spells and autocast on/off.
- Mobile Unit frames: see your pet's buffs under its power bar.
- Mobile Edit Mode: move and resize the XP bar, and add a "Reputation bar" (off).
- Mobile Edit Mode: move and resize the minimap.
- Mobile Edit Mode: move and resize your pet bar, or each pet button with "Free mode".
- Mobile Edit Mode: move and resize your buffs and debuffs.
- Mobile Edit Mode: drag the toolbar out of your way.
- Mobile Edit Mode: move and resize the Quick Menu button.
- Mobile Reputation page: tap a faction to track it on the reputation bar.
- Mobile Edit Mode: move and resize the interaction button.
- Mobile minimap: local time between the zoom buttons, in 24-hour or AM/PM ("Clock format").
- Mobile: while auto-running, dragging on the right of the screen steers your character, without stopping.

### Changed

- Mobile: text on gold buttons is flat and dark, without shadow, in every window.
- Mobile Macros: new touch window, with a name and icon page you scroll with your finger.
- Mobile quest menu: abandon uses the standard trash icon.
- Mobile buttons: smoother dark backgrounds retain their original subtle borders and shading.
- Mobile bags: "Add to action bar" now has a dedicated action-bar icon.
- Chat: friend and guild online/offline messages are hidden.
- Mobile Spellbook: when tab names do not fit, tabs show their icon and a short name.
- Mobile Character window: the Pet tab now has its own mobile-style page.
- Mobile Edit Mode: "Add button" is greyed out and says when all 12 extra buttons are added.
- Mobile: round spell buttons show around 20% more of each spell icon.
- Mobile Nameplates: combo point options only show for Rogues and Druids.
- Mobile Unit Frames: Rogues can now put combo points on the player or target frame.
- Mobile pet bar: the button that opens more pet actions now flashes when tapped.
- Pet bar: less work in the background while a pet is out, on mobile and PC.

### Fixed

- Mobile NPC dialogue: an empty window could block the conversation.
- Mobile HUD: macros on slots 9-10, extra buttons and extra bars showed no name.
- Mobile bags: the "..." menu could open behind your items, hiding its text.
- Mobile: the Character window had no Pet tab when you had a pet.
- Mobile Social: friends showed as "Unknown" and always offline instead of their names.
- Mobile: the game stuttered when talking to an NPC, opening a quest or closing the window.
- Classic WoW tooltips: item sell prices showed coin icons without the amounts.
- With a ranged weapon equipped, a brief stutter could repeat every second.
- Mobile: switching to spell page 2, 3 or 4 made the game stutter.
- Unit frames: the target's name and level could turn black on mobile.
- Mobile merchant: "Buy" looked usable on sold-out items; it is now greyed and says "Sold out."
- Mobile: round spell icons could sit off-centre or show jagged edges inside their rings.
- Mobile pet bar: a square frame and a dark rectangle showed around the round buttons.
- Mobile, Modern WoW: your portrait sat off-centre, leaving a gap inside its ring.

### Removed

- Mobile Edit Mode: the "Magnet" button; red guides still help you line things up.

## [0.15.0] - 2026-12-07

### Added

- Mobile Quick Menu: "Edit Mode" button in the Game Menu tab.
- Mobile: move and resize the chat in Edit Mode, and pick its text size.
- Mobile: move, scale or reset the movement stick (with its page buttons) and the spell buttons in Edit Mode.
- Mobile Edit Mode: "Free mode" (off) places and sizes each spell button on its own, with alignment guides; "Choose spell" sets its spell.
- Mobile Edit Mode: "Add button" puts up to 12 extra spell buttons on screen; each keeps its spell on every page.
- Mobile Edit Mode: in free mode, "Bar layout" (off) gives action bars 1-5 set as on desktop, sharing its spells.
- Mobile Edit Mode: Bar layout's "Desktop bar style" (off) gives your bars the desktop Modern WoW look.
- Mobile Edit Mode: in free mode, turn off "Page buttons" (on) to hide the page buttons beside the stick.
- Mobile Edit Mode: "Tap to keep spell page" can now be set from the movement stick's settings.
- Mobile Settings: "Lock HUD buttons" option (off) so holding a HUD button or panel never moves it by mistake.
- Mobile: the focus frame now follows your theme (Modern, Modern WoW, Classic WoW) and can be moved and resized in Edit Mode.
- Mobile: HUD spells and the stance menu show a round cooldown sweep, global cooldown included.

### Changed

- Mobile: move, scale or reset the target and jump buttons in Edit Mode; holding them no longer moves them.
- Mobile chat: full screen typing is now the "Full screen chat" option in Settings (off).
- Mobile Edit Mode: Magnet is off by default; the desktop setting is kept separately.
- Mobile Edit Mode: with Magnet off, nothing pulls what you move; red guides show lines and equal gaps instead.

### Fixed

- Mobile: nameplates and unit frames showed creature health only as %, ignoring your health text format.
- Mobile: spell slots 9 and 10 on page 1 could vanish after closing a window.
- Mobile Spellbook: in a stance or form, page 1 looked empty and spells placed there did not show on the HUD.
- Mobile Spellbook: spells placed on pages 2-4 showed in the wrong HUD slots.
- Mobile Spellbook and trainer: long descriptions overlapped the section below; swipe to read them.
- Mobile Edit Mode: touching the options panel could press or start moving a HUD button behind it.
- Mobile Unit Frames settings: the live frame preview was missing with the Classic WoW theme.
- Unit frames: in Modern, power text set on the player's left or target's right side never showed.
- Unit frames: health and power percentages or values chosen in settings lagged behind the bars.
- Unit frames: with Classic WoW, the target's auras showed twice.
- Mobile Unit frames: with Classic WoW, the target's buffs sat far below the frame.
- Unit frames: a moved target-of-target frame took the target's auras with it.

### Removed

- The "gamepad support is coming" message no longer appears when you connect a gamepad.

## [0.14.1] - 2026-12-06

### Added

- Game menu: an AddOns button opens a window to search, enable or disable AddOns, with a Reload UI button.
- Mobile chat: a button next to the close X shrinks the chat to half the screen (remembered); tap the game side to close it. The shade is lighter.
- Mobile bags: gray items show a coin icon while a merchant is open, as on desktop.
- Mobile: hold the target or jump button for a second to move it; a tap still works as before.

### Fixed

- Mobile bags: an item's stats panel at a merchant could show behind the Inventory tabs; it now always lies on top.
- Mobile: the Character window showed a giant character on wide phone screens.
- Mobile: holding spell page 2, 3 or 4 jumped back to page 1, so no spell could be cast.
- Chat: the channel name in the chat input could be unreadable black.
- Chat: a tall chat window could push its tab off the top of the screen.

## [0.14.0] - 2026-12-06

### Added

- Mobile: unit frames in every theme, with auras below them, cast bars, heal prediction, HoT icons and raid-style party.
- Mobile: ready-made HUD layout, Edit Mode panel, nameplates and unit frame text; your own changes always win.
- Mobile: a touch Edit Mode: drag frames without holding, tap one for its options in a large side panel you can move across.
- Mobile: Unit Frames and Party & Raid settings pages, with a live frame preview, colour pickers and Edit Mode.
- Mobile: "Tap to keep spell page" option (off), with page 1 beside movement.
- Mobile: a new Inventory window with categories, search, Sort and Stack; tap an item for its details and actions, like Equip for gear.
- Mobile: make your own Inventory categories in Settings, shared with desktop.
- Mobile: item details show what you have equipped and what changes if you swap.
- Mobile: bankers open a Bank window beside your Inventory, with Deposit, Withdraw, Sort and Stack.
- Mobile: hold an item, then drag it to another slot, even between your Inventory and bank.
- Mobile: a new mailbox window beside your Inventory: read, Open All, reply, and send items or money.
- Mobile: a new trade window beside your Inventory; tap an item, then Offer, and see what each side gives.
- Mobile: in a trade, tap your "Will not be traded" slot to pick equipped or bag gear for an enchant.
- Mobile: the trade window shows the latest chat message; tap it to read the chat and reply.
- Mobile: equip or remove bags from the Bag Slots tab; items in a removed bag move for you.
- Mobile: a fullscreen Spellbook; place spells on any action bar slot, missing ones glow.
- Mobile: a new crafting window with profession switching, filters, search, item stats and a movable tracked-recipe list.
- Mobile: a fullscreen Character window with your gear, stats and a 3D model you drag to turn.
- Mobile: the Stats tab shows all desktop stats, like crit and spell power; tap one for details.
- Mobile: Reputation, Skills and Honor pages inside the Character window, with progress bars and foldable groups.
- Mobile: inspecting a player opens a fullscreen window with gear, guild and honor, kept until closed.
- Mobile: a fullscreen Social window for friends, ignores, Who and guild; tap a name to whisper or invite, a column to sort.
- Mobile: the Group Finder opens full screen in the same look as the Spellbook and Quest Log.
- Mobile: a new fullscreen Emotes window to find emotes by category or search and keep favorites.
- Connecting a gamepad shows a message: gamepad support is coming in the next version (on mobile it repeats every minute until you disconnect it).
- Mobile: character gear slots use the new transparent gold equipment border.
- Mobile: large Character previews fill their space and stand on race-themed pedestals with soft shadows.
- Mobile: Modern WoW talent trees with full artwork and a slide-in Build Advisor that marks your next talent ("Show advice" on).
- Mobile: a full-screen touch settings window with large switches, Apply and Cancel; tap the unrealUI icon by the minimap.
- Mobile: lists, bags, quest pages and menus scroll smoothly under your finger and glide after a flick.
- Mobile: swipe the settings menu to scroll smoothly through its buttons when they don't all fit.
- Mobile: bag, talent advice, minimap and camera trail options in the settings, plus a HUD button reset.
- Mobile: Unreal Quest and Unreal Map options sit in the same touch settings, with large switches.
- Mobile: the Quick Menu's Addons tab opens Unreal Quest and Unreal Map settings.
- Mobile: the settings language flags now also change the language of the mobile windows.
- Mobile: tip windows in the Unreal UI look, with a "Don't show tips at login" box; "Show tips at login" option (on).
- Mobile: the Main Menu wears the desktop Modern WoW look, full screen height with large buttons to tap, including Edit Mode.
- Mobile: a new loot window with large rows to tap, item quality colours, big page buttons and the looted item sliding out.
- Mobile: new group loot roll cards with large Need, Greed and Pass buttons and a time bar.
- Mobile: the damaged armour figure is larger, fully on screen and movable in Edit Mode.
- Mobile: a new merchant window to buy, buy back, repair and sell junk, with your Inventory beside it.
- Mobile: a new fullscreen trainer window in the Spellbook look, with filters, search, requirements and cost.
- Mobile: a new NPC dialogue window with large, easy-to-tap quests and choices.
- Mobile: new quest accept and turn-in windows; tap a reward to see its details.
- Mobile: at a merchant, tap an item to see its details over your Inventory and buy it there.
- Mobile: the Inventory's "..." menu shows your saved bank, deletes grey items and opens Bag Settings.
- Mobile: new, 25% larger movement stick, moved a little away from the screen edge.
- Mobile: the Shop icon around the minimap now lives in the Quick Menu with the other addon icons.
- Mobile: the minimap now sits at the right edge of the screen, with your buffs, a bit smaller, right beside it.
- Mobile: Rogues see the remaining charges on their weapon poison icons.
- Mobile: Rogues tap a poison in the Inventory, then "Main hand" or "Off hand" to apply it.
- Mobile: round spell bar page buttons on an arc around the movement stick, with chat kept above them.
- Mobile: taller, clearer chat without the combat log; typing opens it full screen without the HUD.
- Mobile: swipe the full screen chat to scroll smoothly back through older messages.
- Mobile: drag to turn the camera, with a long glowing trail behind your finger anywhere on screen.
- Mobile: "RGB camera trail" option (off) turns your camera trail rainbow.
- Mobile: round spell, jump and target buttons with a gold rim on the bottom-right action wheel, in stances and forms too.
- Mobile: a shorter XP bar with the Modern WoW look now sits at the top of the screen.
- Mobile: a Quick Menu bounces in from the right with quick actions and game windows; its tabs glide.
- Mobile: the Quick Menu sorts game windows into Character, Adventure and Social & System, with plain dividers.
- Mobile: the Quick Menu's Addons page lists your minimap icons; addon icons leave the minimap.
- Mobile: the unrealUI icon joins the other addon icons in the Quick Menu's Addons page.
- Mobile: put quick actions on the HUD and hold one to move it.
- Mobile: pick a quick action's shortcut from a list beside the Quick Menu, with a slider on small screens.
- Mobile: "Customize HUD" in the Quick Menu's Game tab puts window buttons on your screen; hold one to move it.
- Mobile: the Quick Menu button sits under the minimap.
- Mobile: square minimap in the top right corner; tap the zone name above it to close or open it.
- Mobile: the Quick Menu's Professions button opens a launcher with skill bars and Craft, Fish or Cook buttons.
- Mobile: the group finder icon moved from the minimap to the Quick Menu.
- Mobile: spells sit on two rings around a large main attack button, your key spells larger and closest, on a soft dark arc; 10 slots on every bar.
- Mobile: a larger target button right beside the attack button, with jump below it, also on bars 2-4.
- Mobile: a golden flash around a spell button shows it went off.
- Mobile: round pet and stance buttons on an arc around the movement stick, clear of the bar buttons.
- Mobile: full-screen Quest Log with zone artwork, search, rewards and Track, even without Unreal Quest.
- Mobile: full-screen World Map with zoom, drag, locate and a zone picker, even without Unreal Map.
- Mobile: nameplates in your theme's look, with target debuffs, cast bar, combo points and raid marks; all options in the settings, with a live preview.
- Mobile: Modern WoW aligns player and target health/power bars top-left, with party below and smaller text.
- Mobile: swing bar for your attack timing, movable in Edit Mode; "Show auto attack swing bar" option (on).
- Edit mode: turn the swing bar off from its own panel with "Enable".
- Mobile: screen edges flash red at 35% health or below; "Show low-health screen edges" option (on).
- Mobile: sharper icons on the interact button and NPC marker, also when out of range.
- Quest log: the quest page shows its zone, capital, dungeon, raid, class or profession artwork (Modern WoW look).
- Talents: "Show advice" in the Build Advisor hides its talent highlights when you want to choose alone (on).
- Quest log: without Unreal Quest, same look: quest levels, difficulty colours and coloured objective progress.

### Changed

- Nameplates: in Modern WoW, the level now sits to the right of the health bar.
- Nameplates: new defaults with a wider bar, smaller name and closer debuffs. Saved choices are kept.
- Nameplates: "Abbreviate long names" is now on by default. Saved choices are kept.
- Nameplates: "Show combo points on the target" is now off by default. Saved choices are kept.
- Mobile: after this update, and on a new profile, no quick action or window button starts on your HUD.
- Mobile: the Quick Menu now opens on Game Menu, with Actions as the second tab.
- Mobile: spell button rings have smoother circular edges.
- Mobile: item and spell tooltips now use the bronze frame of the mobile windows.
- Mobile: the chat channel menus use the bronze frame of the mobile windows.
- Mobile: tooltips fade out faster, with a new "Tooltip fade-out" setting (500 ms).
- Quick Menu: renamed the Minimap tab to Addons.
- Quick Menu: shorter footers with vertically centered labels and icons.
- Edit mode: elements and windows keep their place (edge, corner or centre) when the resolution or UI scale changes.
- Game menu: the Donation Rewards button is always clickable and red like the others in Modern WoW.

### Fixed

- Loot: after moving the loot window, it could open faded and impossible to loot from.
- Edit mode: in Classic WoW, unit frame anchors now cover the whole frame.
- Nameplates: raid marks stayed visible after turning off "Show raid marks".
- Nameplates: in Modern WoW, the health text sat low inside the bar.
- Nameplates: some neutral creatures and NPCs showed red instead of yellow.
- Nameplates: a second level number could appear below the health bar.
- Nameplates: the level showed in a washed-out colour instead of its difficulty colour.
- Quest log: dragging the window dropped the framerate sharply.
- Edit mode: the micro bar, buffs, pet bar and other elements could end up off screen after changing the UI scale.
- Unit frames: power text size was ignored on player and pet in Modern WoW; "Default" needed a reload.

## [0.13.1] - 2026-11-27

### Added

- World map: minimize it to a small window you can move and resize while you keep playing.
- World map: smooth zoom with + and - or the mouse wheel, with a "Zoom" hint; drag and fling to look around the zone, which stays centred.

### Changed

- World map: zone and area names on hover are smaller.
- World map: with Unreal Map installed, its zoom and minimize are used instead.

### Fixed

- World map: hovering a zone's map showed other zones' names instead of its areas.
- Game Settings: menu names sat slightly low in their rows.

## [0.13.0] - 2026-11-27

### Added

- Minimap: "Group minimap icons" option tucks the icons behind one button you slide around the edge (off).
- Minimap: "Minimap shape" option, in settings and edit mode, for a round or square map (Round).
- Nameplates: a live preview, always in view atop the settings pages, shows your changes as you make them.
- Chat: type /rl as a shortcut for /reload.
- Login: a reminder to like UnrealUI in the launcher; "I already liked it" stops it for good.
- Action bars: "Show Bar Background" option to hide Bar 1's background in Modern WoW (on).

### Changed

- Unit frames: aura countdowns are smaller, white, and easier to read.
- Login: UnrealUI now loads immediately without its startup loading bar.
- Minimap: the settings button is now the round UnrealUI logo, sliding around the minimap's edge; a moved button returns there.
- Edit mode: anchors move freely, snap to nearby grid lines, and only pull each other with "Magnet elements" on; grid size reset to 100.
- Edit mode: anchors snap to screen edges with a red guide, and show their name on hover.
- Edit mode: the grid can now be made much finer, down to 5.
- Nameplates: critters with a hidden health bar no longer show a name or level.
- Unit frames: outlined names and levels; player text sits higher; target-of-target text is smaller.
- Game Settings: all text in the settings windows is slightly smaller.
- Tooltips: Modern WoW and Classic WoW now frame tooltips with the game's own tooltip border.
- Tooltips: tooltips now fade out instead of vanishing, after the "Tooltip mouse-out delay".
- Character: the Transmog button now sits at the bottom of the stats panel.
- Party frames: HoT icons and heal prediction now see heals cast from macros, keybinds or other bars.
- Unit frames: your own buffs and debuffs on targets and party members now show exact countdowns.
- Pet cast bar: shows every pet cast and channel with its real timing.

### Fixed

- Nameplates and Unit frames: a fleeing mob could show 0 health while still alive.
- Game Settings: dragging the window or scrolling a page dropped the framerate sharply.
- Tooltips: with "World tooltips follow the cursor", hovering a creature sometimes showed no tooltip.
- Logout: button text now sits vertically centred.
- Unit frames: the Modern WoW player portrait did not fit its ring.
- Tooltips: "Tooltip mouse-out delay" now applies to cursor-following tooltips, down to 0.05 seconds.
- Tooltips: the background sometimes turned dark blue instead of black.
- Unit frames: hovering a player on the player or target frame made its tooltip blink.
- Tooltips: pets and some creatures showed a differently styled health bar outside the tooltip.
- Nameplates: in Modern WoW, a taller health bar stretched and blurred its frame's rounded ends.
- Edit mode: the target-of-target anchor stuck to the screen's bottom edge and could not be moved.
- Chat: some messages from other addons and channels showed in black text.
- Quests and trainer: reward names and list labels sat off-centre in their rows.
- Game menu: button text sat too low on the buttons in Modern WoW.
- Edit mode: text on the red buttons sat too low.
- Game Settings: the Interface > Gamepad controller diagram was broken apart into a list of buttons.
- Game Settings: text in the category list, buttons and search box sat off-centre.
- Game Settings: addon page dropdown menus hid their border behind boxed rows.
- Unit frames: health and mana text sat too low on player and target bars in Modern WoW.
- Cast bars: the target's cast bar did not show when it cast a spell.
- Cast bars: your channelled spells showed no name or icon, and pushback was not shown.
- Social: in Modern WoW, the divider above the bottom buttons stopped short of the window's sides.

## [0.12.0] - 2026-10-31

### Added

- Bag and bank items that begin a quest show a small quest mark.
- Nameplate aura icons can use any plate corner with an adjustable gap.
- Edit mode has a Scale (%) slider for unit frames, trackers, cast bars and more.
- Unit frames can show health and power as percentage, value or nothing on each bar side, from the Unit Frames settings and edit mode.
- Font size of the unit frame health and power text can be chosen.
- Unit frame health and power text can be limited to when the cursor is over the frame.
- Unit frames have an "Abbreviate numbers" option (4200 -> 4.2k), on by default.
- New option to show or hide the target-of-target frame.
- The pet frame has its own 2D/3D portrait option.
- Classic-wow and modern-wow action bars have a "Slot background" option.
- Party frames have one icon size option in percent for buffs, debuffs and HoTs.
- New raid frames: Retail-style cells by raid group with class health, power, heals, HoTs, debuffs, dispel highlights and a settings page.
- Party frames have a "Raid-style frames" option, in every theme, that draws the party with the same cells.
- `/uui raid` previews the raid frames (`/uui raid test` with 40 random members) and `/uui party test` shows a fake party with auras, HoTs and incoming heals.
- The status and online-count overlays can be switched off in edit mode or on a new Status overlay settings page, which also picks each readout.
- In edit mode, anchors snap to the screen centre and to other anchors' edges and centres, with a red guide line, even with Magnet off.
- The bags, bank and saved bank have a Scale (%) slider on the Bags settings page.
- The bag header has a gear button that opens the Bags settings page.
- The bag, bank and saved bank can be resized from their bottom-right corner (the two banks share one size); `/uui reset` restores the default size.
- Custom bag and bank categories on the Bags settings page, with priority, all/any item rules and a manual item list.
- New Chat settings page with its own background switch and idle and hover background opacity.
- New Minimap settings page with a scale slider and options to hide the zone panel and zoom buttons.
- The Inspect window has arrows to step through your target and nearby party members, and shows its Honor tab again.

### Changed

- The micro bar and Tracked Bars "Size" sliders are now "Scale (%)", like the other anchors; your size is kept.
- Edit mode windows and their confirmation popups use the metal frame, red close button and game settings controls in every theme.
- Closing an anchor's settings panel in edit mode keeps the anchor selected; click it to reopen the panel.
- The action bar "Hide Slot Background" option is now "Slot border" (ticked shows the border).
- The font dropdown shows each font name in its own font.
- Game Settings search now looks inside every Unreal UI page and lists only the pages with a match.
- The modern-wow minimap zone name background is now one text line tall.
- The modern-wow pet frame text is smaller and stays inside its bars.
- The minimap button and chat text-shadow options moved from General to the new Minimap and Chat pages.
- Modern-wow unit frame right-click menus use the Retail-style menu background.

### Fixed

- Modern WoW red buttons (game menu and others) no longer show a 1px gap near their right end.
- The Game Settings window keeps the same size at any UI scale, so its text stays readable at the minimum scale.
- Dragging the Game Settings window or scrolling its Bags page no longer freezes the game.
- Unit frames now draw above the action bars where they overlap.
- The nameplate Name and Health text font size sliders now change the text with the default font too.
- In edit mode, cast bar anchors no longer cover the edit and anchor settings panels.
- All sliders, including Game Settings and the colour picker, follow the mouse as soon as you press them.
- The durability readout now also updates on the client's inventory alert event.
- Modern WoW unit frames draw the power bar text above the frame border.

## [0.11.1] - 2026-10-22

### Changed

- The Key Bindings settings page is adapted to the latest client version.

### Fixed

- Fixed a crash when changing settings menu page.

## [0.11.0] - 2026-10-20

### Added

- New Nameplates settings pages: General, Health, Target and Raid Marks; every option works in every theme.
- Nameplates: width, height and vertical offset sliders, plus name and health text font sizes.
- Nameplates: show or hide hostile and friendly plates.
- Nameplates: health text format, position and number abbreviation.
- Nameplates: hide health bars by unit type, or keep them on the target and damaged units.
- Nameplates: fade opacity for non-targets, target zoom and a target outline with a custom colour.
- Nameplates: reaction outlines, and raid mark position, size and offset.
- Nameplates: long name abbreviation, and the target plate drawn above the others.
- Nameplates: combo points on the target plate.
- Nameplates: class-coloured player bars and names, and a guild name line (your own guild in green).
- Nameplates: totems can hide their health or show an icon; critters can hide their health.

### Changed

- Improved the pet interface.
- Nameplate colour is now based on the unit's reaction (hostile, neutral or friendly).
- Party, raid and guild members show as friendly on nameplates.
- Modern WoW nameplates now show names.

## [0.10.4] - 2026-10-19

### Added

- Add custom nameplate.
- Add debuff and castbar on nameplate.

### Changed

- Nameplate show the metrics.
- Pet interface show loyalty icon and available skill points.

## [0.10.3] - 2026-10-17

### Added

- Add more Fonts you can change from the addon settings.

### Changed

- When increasing the UI scale, UI anchor won't get outside the screen.

### Fixed

- Fix the UI for the new client update 2432.

## [0.10.2] - 2026-10-05

### Added

- Added performance monitoring page in the settings.

### Fixed

- Fixed persistent cursor when changing map zone.

### Removed

- Removed black background on each side of the worldmap.

## [0.10.1] - 2026-09-30

### Added

- Added tracked bars for player auras.
- Added a new HD minimap arrow.
- Added a 3D portrait option for the Classic WoW theme.

### Changed

- Optimised crafting interface size.
- Reworked reputation interface for Modern WoW.
- Improved 3D preview offset with the Modern WoW theme.
- Bag windows now stay above all HUD elements after the last client update.
- Modern theme can now disable the portrait or choose between 2D and 3D.

### Fixed

- Fixed Micro Bar background.
- Fixed portrait after the last client update.
- Fixed the social interface close button with Modern WoW and Classic WoW themes after the last client update.
- Fixed addon game settings flickering when moving windows.

## [0.10.0] - 2026-09-29

### Added

- New character interface with a side panel showing all stats.
- Added the Equipment Manager.
- Added HUD effects for low health and loss of control.
- Added a gold coin icon to junk items in bags when talking to a merchant.
- Added profession icons to the microbar.
- New minimap for the modern-WoW theme.
- Added reagent search to the crafting interface.
- New HD rare/elite unit frame textures for the modern-WoW theme.
- New HD party frame textures for the modern-WoW theme.

### Changed

- Improved the microbar.
- Special bags in unified bags are now split.
- Items related to special bags now appear in those bags with a category-based side view.
- Improved interface textures for the modern-WoW theme.
- Buffs and debuffs are now split in Edit Mode.
- Improved the bag bar for modern-WoW with some fixes.
- Improved Edit Mode with size options for more anchors.
- Trainer entries now use colored names for available, unavailable, and already known.

### Fixed

- Fixed class-colored health bars on the player frame.
- Fixed item name alignment on the merchant interface in the modern theme.

### Removed

- Removed slot backgrounds from the extra action bar and added a border to Bar 1.

## [0.9.2] - 2026-09-25

### Added

- Added crafting filters for difficulty and having all reagents.
- Added a recipe search bar to the crafting interface.
- Added charges to the Rogue poison buff (need a test).
- Added a search bar to bags and the bank.
- Added an empty slot in bags category-based view.
- Added more detailed categories to bags category-based view.

### Changed

- Redesigned the trainer interface for the modern WoW theme.
- Redesigned the merchant interface for the modern WoW theme.
- Bags category-based view now also applies to the bank.
- Improved category columns to reduce the overall window size.
- Special bags now show separately in their own bag slot in category-based view.
- Modern WoW theme now uses the native pet happiness icon.

### Fixed

- Fixed a client freeze when collapsing crafting recipes.
- Fixed the pet spellbook tab.

## [0.9.1] - 2026-09-23

### Added

- New unified game settings interface.

### Changed

- Target frame level and name colors now change based on level difference.
- Keeps bag icons on the HUD in modern WoW when the Bags module is enabled.

## [0.9.0] - 2026-09-21

### Added

- Added Talent Build Advisor.
- Added a new crafting interface for the modern WoW theme.
- Added a Professions tab for the modern WoW theme.
- Added options in Move UI to change the swing bar width and height.
- Added target reaction status to the modern WoW target frame.
- Added an animated icon near the minimap when you have unread letters.
- Added new spell borders to the spellbook for the modern WoW theme.

### Changed

- Deeply reworked the social interface for the modern WoW theme.
- The swing bar now uses WoW Forever textures.
- Redesigned the quest giver interface for the modern WoW theme.
- Action bar spells that require reagents now show how many casts are available based on the reagents in your bags.
- The classic WoW theme talent window now displays all 3 talent panes.
- Improved Move UI edit mode with a new border design.
- Improved the pulse effect for highlighted action bar spells in the modern WoW theme.

### Fixed

- Fixed quest log item rewards sometimes appearing in the wrong position in the classic WoW theme.
- Fixed mouse wheel scrolling in the crafting interface.
- Fixed missing spell highlights sometimes appearing on the wrong action bar tab and position.

## [0.8.0] - 2026-09-19

### Added

- Watch your bank contents from a distance.

### Changed

- Redesigned the combined bag and bank for Classic WoW and modern WoW.
- Redesigned the loot panel with an easing effect when looting items, with loot moving right and fading out.
- Classic WoW theme now uses the modern WoW quest log.
- Improved bag sorting, automatically applied to the category-based view.
- For the Classic WoW theme, Bar 1 now matches the native UI, with an option to disable it in Move UI settings when clicking Bar 1.
- When Bar 1 on the Classic WoW theme is not set as the original UI, the XP bar now uses the modern WoW design.
- Improved 3D portrait loading to avoid textures not yet being loaded.

### Fixed

- Fixed a modern WoW interface bug when switching between the Buyback and Merchant tabs.
- Fixed Highlight Slot accumulating when related to an extra bag.

## [0.7.4] - 2026-09-18

### Added

- Added an option to customize the Classic WoW theme by enabling different modules from Modern WoW.
- Added new talent windows for the Modern theme.
- Added item border colors based on gear rarity in the Inspect interface.
- Added compare tooltips for roll items in parties.

### Changed

- Target of Target in the Classic WoW theme now uses a Classic-style design.
- Gear rarity borders in the Classic WoW theme now display in a Modern WoW style instead of flat borders.
- The Inspect interface design now changes based on your selected theme.
- The Classic WoW theme now includes the Professions tab in the Spellbook.
- The merchant Buyback interface now shows item rarity colors.

### Fixed

- Fixed the interface appearing outside the screen after the latest client update.

## [0.7.3] - 2026-09-17

### Added

- Added merge stacks for bags and bank.
- Added craft item stats to the crafting interface for the modern WoW theme.
- Added item compare tooltips in the crafting interface when available.
- Added a Track Recipe option to the crafting interface for the modern WoW theme, showing reagents on your HUD.

### Changed

- Optimised bags to prevent freezing when moving items.
- Improved the recipes list in the crafting interface for the modern WoW theme, adding colors and better positioning.
- Improved the category-based bag view to add columns when possible.
- Improved bag sorting and category-based view to keep same items beside each other.

### Fixed

- Fixed Shift + Click not linking items from the crafting interface in chat.
- Fixed the UI moving when opening a different interface while Talents were open.

## [0.7.2] - 2026-09-16

### Added

- Added pet frames to the Modern-WoW party frames.

### Changed

- Hunter Auto Shot now works with Auto Attack without needing the Shot spell on the action bar.
- Hunter Auto Attack now switches between melee and ranged attacks more smoothly; if the target is lost, it automatically re-targets the mob.
- Bank bag sorting works again.
- The Modern-WoW Quest Log now shows the quest count.
- Replaced the scrollbar on the skill interface for the Modern-WoW theme.
- The Modern-WoW target frame now shows 3D portraits on the right.
- Extended rare mob/NPC target borders when 3D portraits are enabled.

### Fixed

- Fixed bag sorting, which a previous update had broken while excluding special bags (ammo, herbs, etc.).
- Fixed the Modern-WoW Quest Log going out of view when UnrealQuest is not installed.
- Fixed talent numbers not scrolling with the talent list.
- Fixed a rare issue with incorrect buff timers (needs more testing).

## [0.7.1] - 2026-09-15

### Added

- Added 3D portraits for the Modern and Modern-WoW themes.
- Added a profession interface with the Spellbook.
- Added a new talent interface for the Modern-WoW theme.
- Added an option to hide the Gryphon on Bar 1 for the Modern-WoW theme.

### Changed

- Redesigned the Resurrect Now and Logout interfaces for the Modern-WoW theme.

## [0.7.0] - 2026-09-14

### Added

- New modern WoW theme.

### Changed

- Bag sorting no longer sorts Carquois, and likely other special bags such as Warlock bags.

## [0.6.0] - 2026-09-11

### Added

- Added settings on each highlighted anchor.
- Added an option to change the grid size.
- Added magnet anchors.
- Added a setting to enable or disable anchors.
- Added a fadeout duration setting for tooltips when Follow Cursor is enabled.

### Changed

- Improved Move UI edit mode.
- Connected anchors now move together.
- Improved tooltip behavior.
- Increased tooltip offset when following the cursor to avoid overlapping with mob/NPC tooltips.
- Increased chat background opacity when text shadow is disabled.

## [0.5.1] - 2026-09-07

### Added

- Added target frames for rare, elite, and boss enemies.
- Added actual HP/Power values for mobs and NPCs.
- Added an option to stick the world tooltip near the cursor.
- Added a Target of Target frame for Classic WoW theme.
- Added an option to remove text shadows from chat texts.
- Added more information when hovering over the XP bar.

### Changed

- Move UI now has an anchor for the world tooltip.
- Pet Bar customization is back in settings, with options for slot size and gap.
- The bag sort button now sorts all bags instead of only the main bag.
- Changed favorite item shortcut from Shift + Click to Alt + Click.
- Chat windows now save their position after a reload.

### Fixed

- Fixed item stack numbers in the bank main bag.
- Fixed bank bag sorting.
- Fixed the Pet tab on the character interface.

## [0.5.0] - 2026-09-05

### Added

- Added heal prediction.
- Added HoTs to party frames.
- Added a favorite system for items in bags.
- Added the target castbar for the Classic theme.
- Added local time display to the status overlay.

### Changed

- Party member frames are now grey when the player is offline.
- Party member frames now get darker when out of range.
- Bags can now be moved freely without using UI Move Edit Mode.
- Improved the range slider so the thumb cannot move outside the slider, and clicking the slider moves the thumb to that position.
- Increased player name color contrast on party frames based on class.
- Sellprice and itemCompare now show on loot tooltips.
- Rogue and Druid auras at the top of the player frame no longer overlap with the combo frame.

### Fixed

- Fixed aura timers using a spell's max-rank duration instead of the known rank.
- Fixed aura durations from same-named creature abilities using the player spell duration.
- Fixed the position of unitframe auras for the Classic theme so they now stay at the top of the unitframe.

## [0.4.0] - 2026-09-04

### Added

- Added an option to use category-based filter bags.
- Added bank and bag sorting. (need a test for bank)
- Added a bag sorting button.
- Added an option to disable the bags UI module.
- Added an anchor in UI edit mode, to move the target-of-target frame.
- Added itemCompare and sellPrice to the loot interface. (need a test)

### Changed

- Auto Attack now only starts when in range, allowing ranged attacks to cast normally.
- Hunter Auto Attack is now progressive: it starts at range, then continues in melee.
- Quest items now have a colored border in bags.
- Unit frame auras now place buffs toward the frame edge and stack debuffs outward.

### Fixed

- Fixed on the spellbook the highest rank option sometimes showing a lower spell rank.

## [0.3.1] - 2026-09-01

### Added

- Added a modern design for talent windows.

### Changed

- Optimization done, ~30% more FPS (need test on different configurations).

### Fixed

- Fixed interface dragging disabling interaction at the top of interfaces.

## [0.3.0] - 2026-08-31

### Added

- Added target castbar.
- Added Auto Attack swing bar.
- Added Mana / Energy tick.
- Added spell pushback on the cast bar.
- Added an option in the spellbook to show only the last rank of a spell.
- Added the gossip icon for quest giver dialogs.
- Added a new combo points design for Rogue and Druid Cat Form.

### Changed

- Spellbook now highlights spells that are not on your action bars.
- Few optimisations done.
- Increased health bar contrast on the target frame.
- Rogue and Druid Cat Form can now choose to display combo points on the player frame or target frame.
- Item name color is now displayed with the color of its rarity.
- ItemCompare no longer overlaps with item tooltips, especially near screen edges.
- Improved windows mover, making interface windows easier to move.

## [0.2.3] - 2026-08-30

### Added

- Added color to item comparisons to show whether stats are better or not.
- Added a Move UI anchor for the original buff/debuff near the minimap.

### Changed

- Loading windows now only show a small loading bar at the top of the screen.
- Improved the EquipCompare visuals.
- Classic-WoW theme now uses the modern theme tooltip to avoid bugs.
- Buffs and debuffs now also appear at the top of your player frame.
- Buffs and debuffs can now be shown or hidden on unit frames and in their native position.

### Fixed

- Fixed bank bags not allowing items to be moved between extra bags.

## [0.2.2] - 2026-08-29

### Added

- Added sell price and itemCompare to quest rewards.
- Added an Auto Attack setting for Rogue and Druid Cat Form while stealthed.
- Added a UI loading bar when logging in due to client limitations; it will be removed with a future client update.
- Added rarity border colors to items in the character and bag frames for the Classic WoW theme.
- Added a new Rogue setting for poison Shift-clicks, disabled by default. (Need test)
- Added the Rogue stance bar, compatible with the Quick Binding tool.

### Changed

- Huge fixes for the Classic WoW theme: main menu, action bars, and unitframes.
- Party leaders now have a star on their frame.
- Increased the party frame font size slightly.
- Quick Binding no longer casts a spell when binding a slot.
- Redesigned the breath bar for the modern theme.
- Redesigned the Release Spirit and Resurrect windows for the modern theme.
- The Pick Lock icon now appears in the bag header when the Rogue knows the skill.

### Fixed

- Fixed interface elements overlapping.
- Fixed the cooldown timer on action bars.

## [0.2.1] - 2026-08-27

### Added

- Added an option to show the pet frame in the party frame.
- Added map coordinates based on your cursor position.
- Added item rarity-colored borders to items in the character panel: green / blue / purple etc. (need a test)
- Added Classic slot borders to bags in the Classic WoW theme.
- Added Quick Binding and an UnrealUI button to the main menu for the Classic WoW theme.

### Changed

- Zone levels are now shown on the map.
- Addon now available in EN / CN / RU / FR.
- Show item prices in tooltips.
- Setting icon is now movable.
- Improved bag windows for the Classic WoW theme.

### Fixed

- Fixed action bar highlight for the Classic WoW theme.
- Fixed overlap in the Guild interface. (need a test)
- Fixed changing items in the unified bank sometimes causing an error when moving items between bags. (need a test)
- Fixed the mail interface calling action bar keybinds.
- Fixed Curse of Agony not showing on the target. (need a test)
- Fixed Rend and Hamstring not showing in the Classic theme. (need a test)

## [0.2.0] - 2026-08-25

### Added

- Added an option to select the theme style: Modern, Classic WoW, or Modern WoW.
- Added Classic WoW theme style. (still early and need test)
- Added item comparison tooltips on mouseover.
- Added an option to set the unit frame color based on class.
- Added profile management to keep UI settings separate per character on the same account, with profiles that can be applied to any character. (need a test)

### Changed

- UI Edit improvement: magnet elements together and move them pixel by pixel for better grip.
- Improved Party Frame buff/debuff display.
- Improved Unit Frame design.
- Party Frame colors are now based on class.
- Highlighting an extra bag now also highlights its corresponding slot.
- Food and drink no longer trigger the global cooldown.
- Debuffs shown below the Target Bar no longer overlap Target of Target.
- Opening or closing an additional bag now also opens or closes the main player bag. Also fixed for the bank.
- Bandages, potions, and other stackable items now show their quantity on the Action Bar, including items in the bank. (need a test)
- Assigning "-" now shows the panel call "6" on Russian keyboards.
- Improved keybind mapping for AZERTY and QWERTY keyboards.

### Fixed

- Fixed quest reward cells sometimes overlapping.
- Fixed incorrect grey item counts; items without a valid count no longer show a number, including in chat.
- Fixed the sort arrow overlapping the Guild panel. (need a test)

## [0.1.2] - 2026-08-22

### Added

- Added effect durations to buffs and debuffs on the target frame.
- Added tooltip (mousehover) to buffs and debuffs on the target frame.
- Added the Warrior stance bar (need a test).
- Added the happiness/hunger icon to the pet frame. (Need test and screenshot report).
- Added icons and tooltips for resistances in the character interface.
- Added the missing icon to unlearn a profession.
- Added icon on gossip dialog with NPC.

### Changed

- Resting status now shows on the player frame.
- Bank windows now use the same design as player bag windows (fixed the additional bank bags opening player bag).
- Changed the party frame design to match the player and target frames.
- Re-design in modern style the inbox interface.
- Better hides the native UI health bar and level without reintroducing target-change stuttering.

### Fixed

- Fixed a major FPS drop when in a party.
- Fixed Auction House interactions with the action bar.
- Fixed the dropdown component.

## [0.1.1] - 2026-08-21

### Added

- Added a radial effect for Global Cooldown (GCD) visual feedback.
- Added online and zone player counts using a /who scan.
- Added the pet frame (need a test, please report).

### Changed

- Opening chat to type no longer casts the action bar.
- Hearthstone and quest item casts no longer show an icon on the cast bar.

### Fixed

- Fixed stuttering when changing targets.
- Fixed action bar overlapping the interface.
- Fixed Rogue combo points sometimes appearing incorrectly.
- Fixed native Rogue combo points still appearing on the UI (need a test, please report).
- Fixed the cast bar not appearing while fishing.

## [0.1.0] - 2026-08-21

### Changed

- Quick Binding - Assign keybinds by hovering action bar buttons.
- MoveAnything - Move Quest, Character, Social, and other windows freely.
- All interfaces have a modern design, except Bank, Auction House, and Mail.
- Hide action bar backgrounds for a cleaner look.
- Access Bear, Cat, and Travel forms from the Druid bar.
- See rested XP directly on the XP bar.
- Customize Unit Frame health and power colors.
- Keep long names from overflowing Unit Frames.
- Tooltips no longer blink when appearing.
- Unit Frames no longer cover other interfaces.
- Re-sort bar numbers - check all bars in case some spells are missing.
