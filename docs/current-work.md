# Current development status

Updated 19 December 2026.

## Releases

The latest stable release is [Forever Flip 0x36](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.6.0).
The TOC and `Core/Util.lua` both declare `3.6.0`, as does Sync's `VERSION`.

**Forever Flip 0x36 + Sync 0xAD** is the stable pair for `v3.6.0`. The two downloads are
`ForeverFlip-3.6.0.zip` and the public `ForeverFlipSync.exe`. The [changelog](../CHANGELOG.md)
covers the changes since 0x34. The [English and Ukrainian announcement](../.github/announcements/3.6.0.md)
uses the same names as the welcome page and the Windows app.

- [Upgrade from 0x34](saved-data.md#upgrading-from-0x34) with the game closed. Confirm the
  journal, stock and price history after the first login. The old craft queue and per-item
  posting rules are removed by migrations 9 and 11.
- Public Sync downloads **seven daily slots** per item from `/api/sync/free`. Its weekly limit
  applies to site downloads. Local scans still populate the 24 H, 7 D and 30 D charts.
  The private account, journal, listings, plans and hourly packs require the maintainer build.
- The [release procedure](../CONTRIBUTING.md#releasing) keeps the public release links on
  the published version while the local package is being tested. Verify both repositories'
  CI and the Windows signing policy before tagging. The maintainer approved
  [unsigned Sync 0xAD](../CONTRIBUTING.md#unsigned-sync-0xad) for `v3.6.0` only. Other
  stable releases require SignPath or Azure. The one-time exception was removed after publication.
- [In-game checks](testing.md#in-game-checklist) were deliberately left open for this release.
  The addon was installed and the saved-data backup was verified, but no live auction-house
  actions were performed. Record the build, language, layout, test IDs and any skipped steps
  when the client checks are eventually run.

## Published release record

The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/50532536185) completed
successfully. It built the public Sync helper, verified its frozen runtime and published the
release with two assets. The [addon CI run](https://github.com/ErorNya/ForeverFlip/actions/runs/50532528700)
passed on Windows and Linux. The [matching Sync CI run](https://github.com/ErorNya/ForeverFlipSync/actions/runs/50532350049)
also passed on both systems.

The published ZIP has SHA-256 `168d3c005cb89c143cc9a751336db3211e3b26a43bc8f9e91e33c57a7132b634`.
The public Sync EXE has SHA-256 `18069ee39cf1c94455bd510cca21ac53b452fa9ef64c909f2e1d23580378ab07`.
The EXE is unsigned by the approved one-time exception. Its packaged self-test reports
`edition=public`, `site_history_days=7` and `site_account=false`.

The [release verification record](release-3.6.0.md) contains the catalog results, Discord result,
backup location and the remaining live-client checks.

## Post-release integration checks

The working copies implement A1–A7 and C1–C4. The live client checks remain the only release
verification area that was not run on the real auction house.
Use the [in-game checklist](testing.md) with a fresh start of the updated Forever client.

| Area | Evidence and remaining checks |
|---|---|
| A1 | [Sales calibration](how-it-works.md#sales-calibration-on-14-december-2026) compares historical hourly data, the official pack and confirmed invoices. One resolved post is insufficient to change Est./day or Sure. |
| A2–A4 | `test_auctionator.py` and `test_bid_seller_identity.py` cover local prices, seller exclusions and reviewed imports. Check faction keys, mixed sellers and neutral houses in game. |
| A5–A7 | `test_realm_tools.py` checks both character scopes, row totals and the broker. Confirm the display in Titan Panel or ElvUI. |
| C1–C2 | In the site checkout, `test_reports.py` exercises the private Sync path and deliveries to a local outbox. Upgrade the account service and worker before Sync, following `site/DEPLOYMENT.md`. |
| C3–C4 | The site tests Discord sign-in with a simulated provider. Public guides cover six professions on three houses. Missing fees or prices leave a labelled subtotal. |

Community price summaries still flow through the data repository. Only the maintainer build
can send private journal entries and opted-in listings to the account service. Auctionator and TSM stay local.

The [scan audit](scan-optimization-audit.md) records the changes to full scans, recovery,
lookup costs and Check all. Your own scans, shared scans and the site have separate histories.
FF3 keeps the daily records and supports optional forecasts (`fc`), hourly sales (`sh`) and
hour-of-day price profiles (`hp`) in the linked pack. Public packs have no hourly section.

## Checks for 0x36

- **Known tooltip limitations.** `UISettings.lua` stores `tooltipCompact`, but `UITooltip.lua`
  never reads it. The character mode buttons call optional `F.Tooltip` methods that the
  shipped addon does not define. Test these separately from the working Shift and line
  switches when implementing them. See the [player workaround](user-guide.md#item-tooltips).
- Open the merchant's **Game window** after moving the panels. The frame should return at its
  normal size, with prices and both tabs visible.
- In Crafting and Levelling, change quantities, price allowance and order. Stop and resume.
  Compare the confirmed quantity and cost with the Journal.
- Check **Est./day**, **Sure** and Sales separately. The chart can be empty even when the
  price panel shows estimated demand. A two-hour price window requires an hourly profile.
- Compare a visible sale invoice with the Journal before and after collecting the money.
  Check that a material worth more in a learned recipe stays out of the merchant sale.
- For a linked build only, compare Advisor stock with the site's journal. Removing an imported
  plan or row should survive a refresh and leave the site and local prices intact.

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
  Sell has the Quick / Patient switch and gold, silver and copper boxes. Modern has
  [ten Settings pages](user-guide.md#settings), including Developer for scan timings,
  deal diagnostics and trace controls. `test_settings_merged.py` opens each one.
- Simple mode is the model's small window. The merchant has a window of our own (`UI/UIMerchant.lua`);
  the game's merchant frame waits off screen at its normal size.
- The game's category list and column headers are restyled through post-hooks, at the maintainer's
  choice and risk: watch for "blocked action" or "interface action failed" after a buy or a post.

Decided with the maintainer: the merchant window has no border and no game window shows beside it; count
badges keep cut corners; 24 H / 7 D / 30 D stand to the left of the chart, the history window starts on 30 D; the bag view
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
  the login report and the global limits on My items. The holidays need `C_Calendar` on WoW Forever.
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

Live checks include Full scan, Quick scan and Check all with `/ff trace`, a purchase confirmation,
a bid, a post and the protected actions in the game's merchant and auction frames.

## Facts to keep in mind

- Gear keys hold the ending's number. Sync and the aggregator send names; the addon maps them on import.
- The game client is 1.60.1.71542 (verified on 19 December 2026); the Blizzard UI mirror in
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



