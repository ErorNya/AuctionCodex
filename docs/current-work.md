# Current development status

Updated 14 December 2026. The round-by-round notes of 10–12 December are in Git history (b6e3b0f).

## Releases

The latest stable release is [Auction Codex 0x34](https://github.com/ErorNya/AuctionCodex/releases/tag/v3.4.0)
(3.4.0, Sync 0xAB), on GitHub, CurseForge, Wago and WoWInterface.

The TOC and `Core/Util.lua` both declare `3.5.0-beta.1`, and so does Sync's `VERSION` (a release writes
all three; players see 0x35b, see its [changelog section](../CHANGELOG.md)). Work after it is under
Unreleased there.

The next release is 0x36b (3.6.0-beta.1) with Sync 0xADb. It ships the rename to Auction Codex and
`AuctionCodexSync.exe`. Not released yet: wait for the maintainer to say so.

## The UI after the web model (not committed, not checked in game)

The maintainer asked for the whole UI to look and work like `studio/addon/sketches/auction_codex_web.html`.
It is built and installed, and the Studio renders every page against the model, but none of it has been
tried in the game.

- Our own window (`UI/UIWindow.lua`, `UI.win`), dragged by its header, the spot kept in
  `settings.windowPos`. The header holds Buy, Sell, Auctions, Auction Codex and More (other addons'
  tabs, hidden when none run), the house, the gold, simple mode and close.
- Buy, Sell and Auctions are pages of our own (`UI/UIHouse.lua`; Buy's categories in
  `UI/UIBrowseCategories.lua`, after the game's `Blizzard_AuctionData.lua`), sharing the addon's search
  queue, purchase confirmation and posting rules.
- The game's auction house frame stays shown, because hiding it closes the auction house: it is
  see-through and shrunk under our window, and drawn in our window's body only for another addon's tab
  (More).
- The look comes from `UITheme.lua` (the model's palette and cut corners), pictures drawn by
  `tools/make_kit.py` (window light, hatch, shadow, button fills, tile glow), the 512 px icon sheet from
  `tools/icons/render.mjs` (cells in `UI/UIIcons.lua`), Inter for text and Cascadia Mono for labels on
  Latin clients.
- Every page follows the model: the side menu lists groups with counts, a group's pages are chips, tiles
  sit on top, Sure has a bar, the chart has History 24 H / 7 D / 31 D and the best times to buy and sell.
  Sell has the Quick / Patient switch and gold, silver and copper boxes; Settings has three tabs.
- Simple mode is the model's small window. The merchant has a window of our own (`UI/UIMerchant.lua`);
  the game's merchant frame stays open behind it, see-through.
- The game's category list and column headers are restyled through post-hooks, at the maintainer's
  choice and risk: watch for "blocked action" or "interface action failed" after a buy or a post.

Decided with the maintainer: the merchant window has no border and no game window shows beside it; count
badges keep cut corners; 24 H / 7 D / 31 D stand to the left of the chart, 7 D chosen first; the bag view
in the Studio is a Studio helper and does not go into the addon.

Left to do: the item tooltip to the model, the Sync window (still the old rows in the new colours),
deleting the hidden Sell at / Check / Sure / Reset bar, whose code is still there, and the user guide,
README and screenshots, which still show the UI before the model (Settings → General and the like).

Check in game after a full restart (new pictures and fonts):

- the window: dragging, its spot after `/reload`, Escape, the game's frame never visible or clickable on
  our pages, More with TSM or Auctionator;
- our Buy, Sell and Auctions pages: browsing the categories, a search, a purchase with its confirmation,
  posting and cancelling;
- the pictures: round or cut corners at every size (`SetTextureSliceMargins`), the hatch tiling, the
  shadow not covering other windows, the icons' sharpness, that Cascadia Mono loads;
- the pages at 1080p in English and Ukrainian: the switches, the scan button's fill during a full scan,
  the chart's hover and range tabs, Simple mode's Sell bar, the merchant's offer cards, Bids' tiles,
  To vendor's Buy first and Stop, Levelling's input row;
- once seen, not reproduced: a gold bar across the screen on the Auctions page.

## Older checks still open

- What 3.4.0 shipped without a game check: the shopping list by name and Shift-click, Sniper skipping
  equipment, the data under "EU Normal", and Ignore item ([in-game checks](testing.md#in-game-checklist)).
- The Advisor: every page fits in both languages, Plan's rows lead to their pages, the sniper's count after
  10 minutes, Rivals after Check prices, the Warehouse counting a bank tab once, Crafting → Queue, the login
  report, a group rule on My items. The holidays need `C_Calendar` on WoW Forever.
- Full scan, Quick scan, Check all and a paused quick scan on Selling; login and `/reload` without freezes.
- The ForeverTrading audit (checks T33–T36), the Goldwright audit (T37–T44), simple mode, the welcome page
  and Between houses (T45, T46).
- Official prices (`AuctionCodex_Official`, written on the maintainer's PC by `..\site`): the prices, the
  "Blizzard" labels and Between houses, which needs 12 hours of sales.
- Retail 12.x features, before calling Retail supported.
- `That action is currently restricted` while posting outside combat: reported once, not reproduced.

## Facts to keep in mind

- Gear keys hold the ending's number. Sync and the aggregator send names; the addon maps them on import.
- The game client is 1.60.1.71346 (its `.build.info` on 14 December 2026); the Blizzard UI mirror in
  `references/wow-ui-source` in the ACX folder is 1.60.1.70938.
- The CAMWOW beta records stay apart from the "EU Normal" history.
- `python tools/check_savedata.py` holds the real saved data to rules and time budgets: run it after
  changes to scans, keys or saved data.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behaviour and release history.
- [Architecture](architecture.md): modules, game API boundaries and the runtime flow.
- [How it works](how-it-works.md) and the [sales model](analytics-model.md): formulas and rules.
- [Testing](testing.md): the in-game checks and the automated tests.
- The Sync helper and the aggregator are in `..\sync`; the collector and the site in `..\site`.
