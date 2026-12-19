# Current development status

Updated 18 December 2026. The round-by-round notes of 10–12 December are in Git history (b6e3b0f).

## Releases

The latest stable release is [Forever Flip 0x34](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.4.0)
(3.4.0, Sync 0xAB), on GitHub, CurseForge, Wago and WoWInterface.

The TOC and `Core/Util.lua` both declare `3.6.0-beta.2`, as does Sync's `VERSION`.
This is the local candidate for **0x36b2 with Sync 0xADb2**. It ships the rename to Forever Flip
and `ForeverFlipSync.exe`. Its [release notes](../CHANGELOG.md#unreleased) stay under Unreleased
until publication. Both repositories use the same version tag when the maintainer approves release.

## December plan and integration checks

The working copies implement A1–A7 and C1–C4. The live client checks in item 0 are still open.
Use the [in-game checklist](testing.md) with a fresh start of the updated Forever client.

| Area | Evidence and remaining checks |
|---|---|
| A1 | [Sales calibration](how-it-works.md#sales-calibration-on-14-december-2026) compares historical hourly data, the official pack and confirmed invoices. One resolved post is insufficient to change Est./day or Sure. |
| A2–A4 | `test_auctionator.py` and `test_bid_seller_identity.py` cover local prices, seller exclusions and reviewed imports. Check faction keys, mixed sellers and neutral houses in game. |
| A5–A7 | `test_realm_tools.py` checks both character scopes, row totals and the broker. Confirm the display in Titan Panel or ElvUI. |
| C1–C2 | In the site checkout, `test_reports.py` exercises the private Sync path and deliveries to a local outbox. Upgrade the account service and worker before Sync, following `site/DEPLOYMENT.md`. |
| C3–C4 | The site tests Discord sign-in with a simulated provider. Public guides cover six professions on three houses. Missing fees or prices leave a labelled subtotal. |

Community price summaries still flow through the data repository. The account service receives
private journal entries and opted-in listings directly from Sync. Auctionator and TSM stay local.

The 18 December cleanup round is implemented in the four working repositories. The current issue pass
also combines the 30-day positive daily sales history with local and site demand evidence, fixes sales
chart slot aggregation, colours estimated Sure values consistently in Modern and Classic tooltips and
tables, adds selling-house Est./day and Sure to Classic Between houses, and places compact scan ages
under both route labels. Sync now reports upload/download progress, preserves newer companion site
snapshots, and exposes automatic site-price downloads by default with an explicit opt-out. The capital
scan audit adds bounded legacy recovery, replicate-count reuse, cached vendor and item-kind lookups,
link reuse during deferred recovery, linear gear filtering, and a wire-compatible batched raw hash.
Check All keeps its bulk precheck and verified/provisional separation. The audit and measured harness
results are recorded in [scan-optimization-audit.md](scan-optimization-audit.md).
The Modern and Classic
renders were compared across the main pages, and the 3.6.0-beta.2 archive contains every TOC path.
The follow-up cleanup shares the remaining safe Classic advisor, analytics and tooltip helpers, extracts
Classic status, simple-mode rows/actions, journal event lines, analytics chart drawing, crafting rows
and selection, settings numeric fields and compact Bids/My bids/Undercuts table setup into local helpers, and keeps the LuaLS adapter signatures
honest, and makes the site's and Studio's text and external-delivery failures observable. The addon
suite passes 2,390 tests, Sync passes 347, the site passes 305 Python and 82 Node tests, and
Studio passes 20. StyLua, pyflakes, the package checks, and the temporary slop analyzers pass.
The verified package is `ForeverFlip-3.6.0-beta.2.zip`, 165 entries, SHA-256
`D4903826EBF5BB7B51E536033B5AF35F9ECED7A6B22760DCBBB7BD97292E2998`.
The temporary PyPI and GitHub analyzers and luacheck were run without adding project dependencies.

## 19 December issue round

- Merchant: Game window restores the game frame's anchor. The panel layout had re-anchored it with
  offsets divided by the 0.001 scale, so it came back far off screen.
- Buy materials: when the planned price is gone the run warns, shows the current price and buys at it on
  the next click; fewer units than planned are bought as listed (`request.partial`).
- Est./day and Sure: a last fallback, `Deals.churnEstimate`, uses the falls of an item's daily listed
  count (`Market.listingFalls`) times the share of falls that were sales on low-volume commodities
  (`Deals.churnShare`, 0.5 without 20 of them). On the real data 177 of 179 resale deals now have both.
- Sales chart 24 H: the deployed site sends no `sh` records yet, so the import adds the growth of
  today's units sold between site updates as that hour's sales (`Market.ringAdd`). Deploying the
  site's estimates build gives the real hourly records.
- Undercuts: without scan pairs the plan prices its options on `Trade.estimatedDemand` (the Est./day
  above, kept wide) and rivals' answers on hourly price cuts (`Market.hourlyCuts`).
- Advisor → Stock review also lists the stock the site's journal counts for the account: the site feed
  sends `sells`, Sync writes them into `Plans.lua`, `Plans.held` reads them. Needs the site deployed.
- Classic Settings → Display: window size, language and interface each on their own row.

## UI verification

The maintainer asked for the whole UI to look and work like `studio/addon/sketches/forever_flip_web.html`.
Studio renders the pages against the model. Start the game from a full shutdown after upgrading
so it loads all new files. The [in-game checklist and simulation results](testing.md) identify
the checks still open on the current client.

- Our own window (`UI/UIWindow.lua`, `UI.win`), dragged by its header, the spot kept in
  `settings.windowPos`. The header holds Buy, Sell, Auctions, Forever Flip and More (other addons'
  tabs, hidden when none run), the house, the gold, simple mode and close.
- Buy, Sell and Auctions are pages of our own (`UI/UIHouse.lua`; Buy's categories in
  `UI/UIBrowseCategories.lua`, after the game's `Blizzard_AuctionData.lua`), sharing the addon's search
  queue, purchase confirmation and posting rules.
- The game's auction house frame stays open off screen at a scale of at least 0.5 so Auctionator can
  create its tabs. More updates when addons register tabs and brings the selected page into our window.
- The look comes from `UITheme.lua` (the model's palette and cut corners), pictures drawn by
  `tools/make_kit.py` (window light, hatch, shadow, button fills, tile glow), the 512 px icon sheet from
  `tools/icons/render.mjs` (cells in `UI/UIIcons.lua`), Inter for text and Cascadia Mono for labels on
  Latin clients.
- Every page follows the model: the side menu lists groups with counts, a group's pages are chips, tiles
  sit on top, Sure has a bar, the chart has History 24 H / 7 D / 30 D and the best times to buy and sell.
  Sell has the Quick / Patient switch and gold, silver and copper boxes. Settings has eight pages,
  including Developer for scan timing, deal diagnostics and trace controls.
- Simple mode is the model's small window. The merchant has a window of our own (`UI/UIMerchant.lua`);
  the game's merchant frame stays open behind it, see-through.
- The game's category list and column headers are restyled through post-hooks, at the maintainer's
  choice and risk: watch for "blocked action" or "interface action failed" after a buy or a post.

Decided with the maintainer: the merchant window has no border and no game window shows beside it; count
badges keep cut corners; 24 H / 7 D / 30 D stand to the left of the chart, 7 D chosen first; the bag view
in the Studio is a Studio helper and does not go into the addon.

The item tooltip layout, the Sync window layout, and the hidden legacy Sell at / Check Sure / Reset
controls are covered by the current implementation and automated UI checks. The legacy controls stay
hidden because the current pages expose price checks in their selected-item actions. The user guide,
README and screenshots show the current window.

Modern and Classic Advisor use the same compact Plan layout. Sniper, Learning prices and Reset figures
are controlled from their dedicated settings and scan controls rather than from the Plan footer.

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
  10 minutes, Rivals after Check prices, the Warehouse counting a bank tab once, Crafting → Buy materials,
  the login report and a group rule on My items. The holidays need `C_Calendar` on WoW Forever.
- Full scan, Quick scan, Check all and a paused quick scan on Selling; login and `/reload` without freezes.
- The ForeverTrading audit (checks T33–T36), the Goldwright audit (T37–T44), simple mode, the welcome page
  and Between houses (T45, T46).
- Official prices (`ForeverFlip_Official`, written on the maintainer's PC by `..\site`): the prices, the
  "Blizzard" labels and Between houses, which needs 12 hours of sales.
- Retail 12.x features, before calling Retail supported.
- `That action is currently restricted` while posting outside combat was reported once. If it recurs,
  run `/ff diag` or copy `/ff bug` before reloading. The session records combat lockdown and
  client restriction flags at send and reply separately from blocked addon actions. A question mark
  means the client did not supply a readable value.

The source pass has been installed into the configured WoW Forever client after the read-only saved
data check passed. The automated addon suite passes 2,441 tests in 207 modules. Site and Sync suites
pass 314 and 350 tests. Live checks that need the game server remain open, including one real Full
Scan, Quick Scan and Check All with `/ff trace`, a purchase confirmation, a bid, a post, and the
protected actions in the native merchant and auction frames.

The site pack now keeps the original FF3 daily records and adds optional `fc` forecast and `sh`
hourly-sale records in the hourly tail. Older FF3 packs remain readable. Sync requests the optional
records with `estimates=1`; an older deployed site or Sync still works with the legacy fields.

## Facts to keep in mind

- Gear keys hold the ending's number. Sync and the aggregator send names; the addon maps them on import.
- The game client is 1.60.1.71542 (verified on 18 December 2026); the Blizzard UI mirror in
  `references/wow-ui-source` in the workspace is 1.60.1.70938.
- The CAMWOW beta records stay apart from the "EU Normal" history.
- `python tools/check_savedata.py` holds the real saved data to rules and time budgets: run it after
  changes to scans, keys or saved data.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behaviour and release history.
- [Architecture](architecture.md): modules, game API boundaries and the runtime flow.
- [How it works](how-it-works.md) and the [sales model](analytics-model.md): formulas and rules.
- [Testing](testing.md): the in-game checks and the automated tests.
- The Sync helper and the aggregator are in `..\sync`; the collector and the site in `..\site`.



