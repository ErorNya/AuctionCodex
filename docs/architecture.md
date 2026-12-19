# Architecture

This document is for developers. It describes the modules, how they talk to each other, and the
rules that keep the addon testable.

## Repository layout

```
ForeverFlip/            the addon, exactly as it is installed in Interface/AddOns
  ForeverFlip.toc       metadata and load order
  Bindings.xml          key bindings (loaded by the game automatically)
  Core/                 the base: Util, Compat, Log, Data, Raw, Report, and Core (the wiring, loaded last)
  Data/                 generated game tables and hand-written welcome notes in Changes.lua
  Locale/               Locale.lua, the Ukrainian translation
  Modules/              the maths and the services: Market, AH, Scan, Deals, Trade, ...
  UI/                   the window, its pages and the tooltip
  Media/                the logo
tests/                  automated tests (Python + lupa running Lua 5.1)
  mock.lua              simulated WoW client and WoW Forever auction house
  test_*.py             test suites
tools/                  developer tools (Python)
  devflow.py            local version preparation, commit hooks, installation and publication
  preview_release.py    offline preview of release notes and the bilingual Discord card
  build.py              checks and packages a release archive into dist/ (with LICENSE, README, CHANGELOG)
  release_notes.py      the release notes of one version, from CHANGELOG.md (used by CI)
  catalog_stage.py      prepares the zip for CurseForge, Wago and WoWInterface (used by CI)
  promo.py              release post drafts and download numbers
  savedata.py           copies and restores the game's saved data
  check_savedata.py     holds your real saved data to rules and time budgets (reads only)
  backtest.py           replays the buying strategies on saved full scans
  calibrate.py          compares the sales estimates with TradeSkillMaster's region data
  make_static.py        generates ForeverFlip/Data/*.lua (never edit those by hand)
  make_icon.py          draws ForeverFlip/Media/Logo.tga
  probe_official.py     tries Blizzard's web API for official auction data
.githooks/              the git hooks that call tools/devflow.py (git config core.hooksPath .githooks)
docs/                   documentation
.github/                CI, release workflow, issue and PR templates, README images (assets/)
```

## Modules and load order

The TOC loads the files in this order (it writes their folders with the game's `\`,
for example `Core\Util.lua`). Every module adds a table to the global `ForeverFlip`
namespace, here written as `F`.

| File | Namespace | Responsibility |
|---|---|---|
| `Util.lua` | `F.Util` | Creates `ForeverFlip`, `F.version`, item keys, legal price steps, money formatting and parsing, safe `itemInfo`. |
| `Data/*.lua` | `F.Static` | Generated tables: item suffixes, items that never disenchant, what merchants sell, recipes and recipe items. |
| `Compat.lua` | `F.Compat` | **Client capabilities:** `caps` (fullScan, commodities, replicateCooldown, spellBook, item, container, tradeSkill, merchantFrame, addonMessages; read live) and the wrappers whose calls differ between clients (spells, item info, item count and icon, bags and the bag and bank numbers of the client, merchant items, calendar holidays). The documented `C_*` function first, the bare deprecated global only when its namespace is missing. Never calls `C_AuctionHouse`, only asks whether its functions exist. |
| `Locale.lua` | `F.Locale` | English is the code text; Ukrainian translation table; language selection. |
| `Log.lua` | `F.Log` | Messages in the Forever Flip chat tab, and the **trace** (`Log.trace`, `Log.stat`, `Log.action`): searches, checks, slow frames and actions with their times and reasons, kept in `ForeverFlipData.trace` / `traceStats` / `traceSlow` (`/ff trace`). DEV mode (`settings.dev`, `/ff dev`) also traces every click, check box, page and event. |
| `Market.lua` | `F.Market` | **Pure maths:** price histogram, usual price, sales between scans, demand, time-of-week pattern, deposit, cut, break-even, deal evaluation, the Sure maths (`saleChances`, `expectedSold`; `Trade` keeps the names as aliases). Calls no game API and no game-facing module: what it needs from them (item kind, vendor price, deposit, sale rate, durations, disenchant value, clock) comes through `M.env`, which `Core` sets with `M.use` (`Engine.wireMarket`). Unwired, it answers with defaults. |
| `Data.lua` | `F.Data` | SavedVariables layout, ordered migrations in `Data.open`, positions, journal and item statistics. At logout `D.fitSave` packs day records and rounds history estimates while counting Lua constants. |
| `Shopping.lua` | `F.Shopping` | Shopping list, ignored items, shopping deals. Looks an item up by link, ID or name, the last through an auction house search. |
| `AH.lua` | `F.AH` | **The only file that calls the auction house API** (`C_AuctionHouse`: full scan, browse and key queries, exact searches, buying, bidding, posting, deposits, own auctions; bags; item data). It also notes every auction house request, whoever sent it (`AH.hookRequests`, secure hooks), so a refused full scan can be told from a request of another add-on. Everything else goes through it. |
| `Scan.lua` | `F.Scan` | Full scan job: request, paced reading, grouping, lot sequences, evaluation, sales tracking, history update, save and restore, hot list. |
| `Deals.lua` | `F.Deals` | The deal list, the exact-search queue, live verification, automatic checks, learning from the player's searches, trust factor, alerts, batch checks. |
| `Sniper.lua` | `F.Sniper` | Fast sniper: browse rounds, key batches, candidate thresholds and queue. |
| `Trade.lua` | `F.Trade` | Buying (quotes, confirmations, outcomes), posting rules and queues, durations, own auctions, undercut checks and cancelling, invoices and sale rate, vendor selling, journal summary. |
| `Mail.lua` | `F.Mail` | Paced looting of auction house mail; reading every auction mail once for the books. |
| `Analytics.lua` | `F.Analytics` | Own results, market lists (cached per scan), realm gold and stock, CSV export. |
| `Merchant.lua` | `F.Merchant` | Merchant → auction house offers, buying from a merchant, what merchants really pay (buyback list). |
| `Disenchant.lua` | `F.Disenchant` | Disenchanting table, own disenchant results, material value (essence forms), disenchant deals. |
| `Crafting.lua` | `F.Crafting` | Recipes from profession windows, merchant prices, recipe profits, materials to the shopping list. |
| `Levelling.lua` | `F.Levelling` | The profession levelling plan: which recipes to craft from the current skill to a target, ranks, what to learn and buy. |
| `Bids.lua` | `F.Bids` | Bid candidates, checks, placing bids, won and outbid bids. |
| `Share.lua` | `F.Share` | Shared scans: snapshot, text form, addon messages, the realm channel (ask / have / request), receiving and merging. |
| `Advisor.lua` | `F.Advisor` | What to do next: the plan (gold a minute), turnover of deals, the stock review (sell now / wait / hold), the sniper's catch (`sniperStats`), prices that learn from sell-through, what to gather, other houses of the realm, rivals named by price checks, every character's stock, limited merchants, the craft queue, the login report. Calls no game API but `Compat`'s. |
| `Raw.lua` | `F.Raw` | Full scans auction by auction for the Sync helper; import of community data, a slice a frame at login. |
| `Report.lua` | `F.Report` | The bug report text: versions, house, changed settings, errors, last requests and messages; no character or account name. |
| `Transfer.lua` | `F.Transfer` | Between houses: the trip from the faction's auction house to the neutral one and back (plan within money and bag slots, shopping entries at the buying house, stock held out of the posting queues until the selling house). |
| `Core.lua` | `F.Engine` | Wiring (`wireMarket`), events between services and UI (`emit`/`listen`, the `screen()` reader), event frame, event dispatch, the per-frame update loop, scope and cut, error reporting, key binding actions, `ForeverFlipAPI`, slash commands. |
| `UI.lua` | `F.UI` | The window: widgets (`text`, `button`, `table_`, ...), main frame, menu, page switching, status messages; `UI.shared` holds the locals the page files use. |
| `UITheme.lua` | `F.UI.theme` | The Forever Flip look: palette, fonts, flat buttons, boxes, windows and the side menu, and the recolouring of the game's auction house (textures and fonts only). `UI.skin` falls back to it. |
| `UISkin.lua` | `F.UI` | Hands our own widgets to ElvUI or EllesmereUI when one runs (`UI.skin`). |
| `UIGamepad.lua` | `F.UI` | Controller support: our windows in the game's window list, list scrolling and number boxes with the D-pad. |
| `UIDeals.lua` | `F.UI` | Deals, Shopping list, Bids and My bids pages. |
| `UISelling.lua` | `F.UI` | Sell, My auctions and Undercuts pages. |
| `UIAnalytics.lua` | `F.UI` | Statistics, Analytics and KPI pages. |
| `UICrafting.lua` | `F.UI` | Crafting page. |
| `UILevelling.lua` | `F.UI` | Professions → Levelling page. |
| `UIJournal.lua` | `F.UI` | Journal page. |
| `UIAdvisor.lua` | `F.UI` | Advisor pages: Plan, Stock review, Gathering, Houses, Rivals, Warehouse. |
| `UISettings.lua` | `F.UI` | Settings pages. |
| `UIStatus.lua` | `F.UI` | Status line, `UI.refresh`, Buy tab marks, price history window. |
| `UITab.lua` | `F.UI` | Auction house tab and attach (through the embedded LibAHTab), best-price text, mailbox button, age text. |
| `UITooltip.lua` | `F.UI` | Item tooltips and the post price reasons. |
| `UIMerchant.lua` | `F.UI` | The Forever Flip tab of the merchant window. |
| `UILauncher.lua` | `F.UI` | Add-on compartment and minimap button, the page in the game's Options, bug report window. |
| `UITransfer.lua` | `F.UI` | The Between houses page. |
| `UISimple.lua` | `F.UI` | Simple mode's window and the welcome window (setup, and the notes of `Data/Changes.lua` after an update); `Engine.screen` reports it (`simple`) while it is the window in use. |

`Core.lua` and the UI files load last, because they wire the other modules together. The UI page
files load after `UI.lua` in the order above: each starts with `local S = UI.shared` and takes the
locals it uses from earlier UI files (`local button = S.button`). Every public name stays on `F.UI`.
A new UI file needs a game restart, not a `/reload`, to be loaded.

The Classic 3.5 window loads after the Modern files. `Classic.lua` removes the Modern page copies that
read only shared state and keeps the shared implementations in `UI.common`. Helpers that read Classic's
own tables stay local to Classic. Both layouts therefore use the same pricing, demand, Sure, tooltip and
key-binding rules while keeping their own frame geometry.

### Layers

1. **Pure:** `Util`, `Locale`, `Market`. No game API, no game-facing module.
2. **Storage:** `Data` (layout, schema version, migrations), `Raw`.
3. **Adapters:** `AH` (auction house) and `Compat` (client capabilities).
4. **Services:** `Scan`, `Deals`, `Sniper`, `Trade`, `Bids`, `Mail`, `Crafting`, `Disenchant`,
   `Merchant`, `Analytics`, `Share`, `Advisor`. They never use `F.UI`: they read what the window shows through
   `F.Engine.screen()` (frame, shown, section, filter, selected, selectedAt, buyHoverKey,
   vendorOrder) and ask it to act through `F.Engine.emit` (`"select"`, key). `Core` still calls
   `F.UI` as the wiring layer.
5. **UI:** `UI.lua` and the page files.

## Runtime flow

```
ADDON_LOADED ──► Data.open(ForeverFlipData) ─► Locale.apply (UI.noSavedData when nothing was read)
             ─► Engine.hookReplicate ─► AH.hookBrowse/hookRequests ─► Engine.rehome/applyCut
             ─► Mail.hook ─► Merchant.hook ─► Share.register
             ─► Raw.startImport (ForeverFlip_Shared, a slice per frame) ─► Raw.announceUpdate/prune
             ─► Bids.prune ─► UI.tooltips
PLAYER_ENTERING_WORLD ──► Share.join (realm channel, 8 seconds later)
AUCTION_HOUSE_SHOW ──► Engine.detectHouse ─► Engine.applyCut ─► Scan.restore(scope) ─► UI.attach

OnUpdate (every frame, Engine.update)
  UI.refresh         urgent input feedback when requested
  AH.pump            up to 100 item requests per 0.1 s, 4 ms budget, 400 outstanding slots
  AH.ready(peek)     watch the throttle, so a stuck "not ready" is noticed
  Scan.auto          start a full scan when allowed
  Scan.step          poll and prefetch / read and capture / recover / evaluate
  Shopping.step      imports and item lookups
  Deals.step         batch prechecks, timeouts, queued requests, retries and background checks
  Sniper.step        process browse rows, advance Quick Scan, browse rounds and key batches
  Trade.step         purchase timeouts and own-auction price checks (Trade.stepChecks)
  Mail.step          paced mail looting
  Share.step         delayed realm-channel answers, one shared-scan message a second, the scan text built in slices
  Raw.step           import shared data
  Analytics.step     calculate market lists
  Advisor.tick       refresh bag advice when due
  Crafting.learn     scheduled recipe updates
  UI.highlightBrowse marks in the game's Buy tab, twice a second
  UI.refresh         regular dirty refresh, at most 4 times a second

Events ──► Engine.handle ──► Scan / Deals / Sniper / Trade / Mail / Share / Crafting / Merchant /
                              Disenchant / UI handlers
  browse results ─► AH.browseAnswer ─► first handler to claim the reply
                    Shopping.onBrowse / Deals.onPreBrowse / Deals.onBrowse
                    otherwise Engine.emit("houseBrowse") and Sniper.onResults
  MERCHANT_SHOW / MERCHANT_UPDATE: Merchant.learnBuyback (what merchants really pay)
  UNIT_SPELLCAST_START / LOOT_OPENED: Disenchant.onCast / onLoot (own disenchant results)
C_AuctionHouse.ReplicateItems (hooked): Scan.onOtherScan when another addon starts a full scan
```

`F.Engine.changed()` marks the UI dirty. `F.Engine.notify(key)` sets the status message, which the
UI translates through `MESSAGES` and `F.Locale`. `F.Engine.emit(event, ...)` calls every function
given to `F.Engine.listen(event, fn)`, in order, at once (the name `notify` was already the status
message).

`Data.open` fills defaults, then runs `D.migrate`: `db.schemaVersion` counts the applied
`D.MIGRATIONS`; each runs once, in order, and is idempotent. A fresh file gets the current version;
a file from a newer Forever Flip keeps its data and version, with a warning in the log. The sales
statistics keep their own `D.STATS_VERSION`. A change to the saved layout adds a migration at the
end of the list; never edit or reorder the existing ones.

`Engine.input()` marks a hardware callback for feedback on the next frame and holds new automatic
queries for half a second. It never replays the protected action later. `Engine.workSlice(ms, soft)`
caps local jobs at 2 ms during trades. Input and foreground checks use the job's soft limit
(2 ms by default). Full Scan reads for 12 ms normally or 6 ms during input and foreground checks.
Recovery gets 4 ms and evaluation gets 6 ms. Browse processing gets 3 ms. Jobs check their time
between work units and use count limits when the profiler is unavailable.

### Scope and owner

- `Engine.scope()` = `<realm>-<side>` identifies an auction house (` (HC)` follows the realm on
  hardcore realms). The side is `Alliance`, `Horde`, `Neutral` (a goblin town's house, 15% cut) on
  WoW Forever, `Server` on Retail, where one house serves both factions (`Compat.caps.factionHouses`
  off). Connected realms share a house (`Engine.sameHouseRealm`): Share files their scans under the
  player's own realm. Scan history and deals are stored per scope.
- `Engine.owner()` = `<realm>-<character>` identifies a character. Positions, journal and
  statistics are stored per owner.

### Exact-search scheduling

Only one exact search is in flight at a time (`F.Deals.search`). `Deals.step` gives individual
clicks priority over batches. Requests normally remain FIFO within each priority class. Clicking
a queued batch key promotes it and shares its result across distinct callbacks. Once queued work
clears, `D.backgroundRetry` gets the next slot. An active Quick Scan then takes precedence over
the idle stale-list check, optional automatic verification and regular sniper candidates.

`D.sent` limits new search starts to 200 per rolling minute. The minimum interval is 0.2 s for
manual or fast work, 0.4 s for new sniper candidates and 1 s for ordinary background work.
Non-commodity searches reuse keys learned from owned auctions or browse results. Gear without
cached keys starts with a name browse. Recent version prices or a price query can narrow the
set of keys searched. If prices do not arrive in 3 s, all candidate versions remain eligible.
UPDATED and ADDED events advance pagination. Unanswered search steps time out after 5 s for
fast checks or 10 s otherwise. The cumulative reply budget is 30 s per request
(12 s for bag batches), excluding intentional waits between versions. A dropped search can
retry after 2 s, up to three attempts.

Deal selection and Buy hover call `Trade.prepareBuy` to restore an item/gear's search context
before its hardware purchase callback. `Trade.readyToBuy` gates the button on actual connection
availability. Hovering extends the brief selection hold; owned-auction refreshes also yield.
`AH.available` observes readiness (including the existing stuck-throttle allowance) without
consuming it during rendering. Preparation callbacks never replay protected purchase actions.

An already sent query cannot be cancelled by clearing a Lua field: its reply must still be
drained, or time out, before another request owns the connection. Only an unsent gear-version
step (`waitKey`) can be parked in the queue; it resumes with the same keys and accumulated rows.
Sniper pagination also waits for manual work and pending trades. Merely rendering Selling no
longer starts price requests for bag contents; explicit checks and posting queues do that work.

### Scan coordination

- **Full Scan.** `Scan.window` starts at 920 s from the last call, adding 300 s per unanswered
  call up to 1,800 s. A click behind an active background query expires after 20 s.
  `Scan.last.stats.timing` separates queue, server, reading and evaluation times. Only the
  server wait sets `Scan.blocking()`. During that wait, new exact
  searches require a direct player click. Local reading and evaluation can overlap searches.
  Recovery keeps a cursor over item IDs and a row position per ID to preserve lot order. Its
  idle limit is 30 s, reduced to 5 s for at most 100 remaining rows, with a 300 s absolute cap.
  Live scans and raw replay skip sales updates for incomplete items. Saved scans retain unread
  IDs so a reload cannot turn missing data into a claim of absence. Each slice can reuse journal data
  for purchase totals and posting durations. `Bids.rank` resumes across frames and restarts if
  exclusions or profit thresholds change. `Bids.finish` publishes the result in one step.
- **Check all.** `Deals.startBatch` snapshots distinct keys. `UI.checkBatch` requests price
  screening on supported Deals lists of 40 or more keys unless Shift is down. `groupBatch`
  groups variants by item ID after the UI prioritizes profitable estimates. `startPre` sends
  up to 100 auction keys. `preStep` accepts complete replies for the active house and query.
  Rejected rows keep their item IDs so other results remain usable. Oversized groups split
  after five extra pages. Large failures trigger one broader browse. `bulkResults` never sets
  `verified`. `startLive` queues remaining unresolved keys and up to ten leading survivors for
  listing checks. An exact result for a selected offer takes priority.
  In exact mode, unresolved keys proceed to individual checks. `shareSweep` can apply a complete
  gear search to later variants. Eligible failures retry once ahead of the remaining batch.
- **Deals.** `Deals.evaluate` attaches eligible alternatives to a single item. `eachRoute` visits
  all strategies. `route` resolves a filter and `forPurchase` requires the chosen strategy to
  survive verification. Live listings and provisional prices stay out of saved deal summaries.
- **Quick Scan.** `Sniper.query` tracks browse ownership by serial. A displaced query yields
  without completing the round. `pageStart` allows one page of prefetch while processing the
  current page. `quick.done` means every page arrived. `Deals.snipe` waits for the local backlog
  to drain before checking the best 200 candidates. Completion also waits for queued and active
  searches and the background retry slot. If a page contained unreadable rows, the valid
  results stay available and the scan reports `quick_partial`.

Analytics builds bounded top-50 heaps alongside its incremental rows and sorts only those small
heaps at completion.

## Design rules

1. **One gateway to the game.** Only `AH.lua` calls `C_AuctionHouse` (Core adds a passive hook on
   `ReplicateItems`). Calls that differ between clients go through `Compat.lua`, which also says
   what the client can do (`F.Compat.caps`); the UI touches only frames. Tests replace these APIs
   with `tests/mock.lua`. `tests/test_architecture.py` checks the layer rules.
2. **Pure maths in `Market.lua`.** Deal rules are plain functions of their inputs, so they can be
   tested exhaustively. Market reaches other modules only through `M.env`.
3. **Nothing heavy in a single frame.** Scans are read and evaluated under a per-frame time budget
   (`debugprofilestop`); deal pages prepare lazily.
4. **No automatic trading.** Every hardware-protected action (buy, quote and confirm, bid, post,
   cancel) is sent only inside a click handler or a key binding. Selling to a merchant and taking
   auction mail are not hardware-protected: a click starts them as paced jobs, `Trade.stepVendor`
   and `Mail.step` continue them from OnUpdate, and they stop when the merchant or mailbox closes.
5. **Fail soft.** Every event and frame handler runs under `xpcall`. API calls that may be missing
   on WoW Forever are guarded in `Compat.lua` (`C_Item.GetItemInfo` vs `GetItemInfo`,
   `C_Container` bag access, and `C_MerchantFrame.GetItemInfo` vs `GetMerchantItemInfo`) or
   `AH.lua` (`SendSellSearchQuery`); a missing full scan shows "No full scan" instead of an error.
   When a caller must continue after an error in our own code, `Engine.try(name, fn, ...)`
   reports it once in the saved Errors log and returns whether the call ran successfully.
6. **Bounded event history.** Transient records have caps or expiry; user catalogues such as shopping
   lists, posting rules, recipes and lifetime item statistics remain until explicitly changed.
   Do not discard accounting or settings as cache data.

   | Data | Limit |
   |---|---|
   | Journal | 500 entries |
   | Errors | 20 |
   | Invoices | 200 |
   | Scan history | pruned after 14 days without the item |
   | Daily records | 14 days |
   | Purchase lots | 300 per character; open lots are never dropped |
   | Waiting pool | 6000 items |
   | Cheapest rows per item | 40 |
   | Bid candidates | 100 |
   | Gold records | 60 days |
   | Bids | 2 days |
   | Raw full scans | 3; uploaded older scans removed |
   | Item-key versions | 14 days without the item |
   | Rivals (Advisor) | 30 days without seeing the seller |
   | Time at the auction house (Advisor) | 30 days |

Full-scan working groups expire after five minutes; the lightweight listed-unit snapshot remains
available for its twenty-minute no-seller check. Market analytics refreshes its cache each minute.

7. **Bulk actions start with the visible sort order.** Tables keep their sorted rows (`t.sorted`).
   Services read the rank through `Engine.screen().order` and sort with `U.inOrder`. Price
   screening groups repeated item IDs to avoid requesting the same gear variants twice.
8. **Every hang leaves a trace.** A batch that stops making progress gives up its item after
   `Deals.STALL_GIVEUP` seconds (`Deals.unstick`) and says what held it in the trace; a slow frame
   or action is traced with its time whether or not DEV mode is on.

## Adding a feature

- Put calculations in `Market.lua` (or a new pure module) and test them directly.
- Put new auction house calls in `AH.lua`, other calls that differ between clients in
  `Compat.lua`, and add matching fakes to `tests/mock.lua`.
- A service that must change the window emits an event (`F.Engine.emit`); the UI listens.
- A page goes into its own `UI*.lua` file, listed in the TOC after `UI.lua`.
- Every visible string goes through `L(...)`; add the Ukrainian text to `Locale.lua`.
  `tests/test_locale.py` fails when a string written as `L("...")` has no translation.
- For a release, see [CONTRIBUTING.md](../CONTRIBUTING.md#releasing).
