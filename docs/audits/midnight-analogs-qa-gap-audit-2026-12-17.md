# Forever Flip: Midnight S1–S2 analogues and QA-gap audit

**Date:** 17 December 2026
**Scope:** WoW Midnight Season 1 and Season 2, the WoW Forever 1.60.x client, Forever Flip, and comparable auction, ledger, crafting, tooltip and mail addons.
**Deliverable:** a prioritised fix list, primary evidence links, regression cases and an in-game QA plan.

## Executive summary

This audit combines the local addon mirrors in `references/addons/`, public GitHub issue/PR/discussion records, Blizzard API documentation and a fresh Lua 5.1 mock run. It does not claim that every addon in the ecosystem was exhaustively reviewed. It covers the locally mirrored Forever addons and the public repositories that repeatedly expose the same API, auction-state, tooltip, mail and accounting failure modes.

The new diagnostic runner is [`tools/midnight_qa_probes.py`](../../tools/midnight_qa_probes.py). It runs each case in a fresh mocked client and deliberately reports unsafe current behaviour instead of treating it as a passing test.

| Result | Meaning | Count |
|---|---|---:|
| **RISK** | Reproduced in the current Forever Flip mock | 14 |
| **REVIEW** | Requires a live-client or policy decision before changing behaviour | 4 |
| **CLEAR** | No case in this probe set | 0 |
| **ERROR** | Probe could not run | 0 |

The highest-risk work is operation ownership and identity. A global dropped-throttle event can close a Forever Flip purchase or full scan started by the player when another addon caused the dropped request. A stale bag row can post or sell a different item after a move. A secure disenchant click can select a bound copy. Forever character state is keyed by `Realm-Name`, which collides when the same first name has different surnames. These are safety and money-accounting issues and should be fixed before adding more strategy features.

The current working tree contains changes outside this audit. The report does not reset or overwrite them. Existing focused tests that completed successfully are listed at the end. The settings fixture now covers all nine pages exposed by the working code.

## Evidence and time boundaries

* Midnight Season 1 began 17 March 2026 according to [Blizzard's season announcement](https://news.blizzard.com/en-us/article/24267937/wow-weekly-midnighttm-now-live-season-1-begins-march-17-new-pvp-challenges-and-more).
* Season 2 began 18 August 2026 in [Blizzard's announcement](https://news.blizzard.com/en-us/article/24294369/midnight-season-2-is-now-live).
* The public WoW Forever REST auction endpoint was reported live on 6 November 2026, after both season launches, in the [Blizzard forum API probe](https://us.forums.blizzard.com/en/blizzard/t/wow-forever-api-what-works-so-far-plus-a-ts-client/60334). It requires a trailing slash, nests commodities under a house, omits `auctions` for empty houses and has incomplete static item coverage. Do not attribute a S1/S2 addon defect to a Blizzard Forever REST endpoint without evidence from the client build in question.
* The addon itself has no HTTP client. It consumes `C_AuctionHouse` and local `ForeverFlip_Official` data. The server-side collector and developer probe are separate surfaces.
* “Confirmed” below means a primary issue, PR, discussion, Blizzard forum, or local reproduction. “Live verify” means the mock cannot establish protected-call, secret-value, server-timing or taint behaviour.

### Blizzard ABI anchors used in the review

The checked-in client API mirror is [Gethe/wow-ui-source at the reviewed commit](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/). Relevant anchors are [IsSellItemValid](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L809-L822), [GetItemKeyFromItem](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L311-L323), the full item key fields including species, item level and suffix [AuctionHouseDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L1644-L1651), the payload-less dropped event [AuctionHouseDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L1284-L1299), and the two-price `COMMODITY_PRICE_UPDATED` event [AuctionHouseDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua#L1369-L1377). Mail success/failure payloads are limited in [MailInfoDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/MailInfoDocumentation.lua#L99-L112), and the result event fields and limits are in [TradeSkillUIDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/ff5f9e75ada8a1114ee161bf83b6ae7dcf80dd32/Interface/AddOns/Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua#L1368-L1375). These anchors explain why request ownership, identity checks and settlement reconciliation cannot rely on event names alone.

### Analogue inventory

The local evidence set includes `aux-forever`, `AuctionMin`, `AuctionHouseForever-v2.4.4-forever`, `ForeverAuctionMaster-1.1.0`, `ForeverForge`, `ForeverSell`, `PriceScanner`, `TheWoWDB_Forever`, `AuctioneerSuite`, `WOW4E_AH_Trader`, `AuctionatorPlus`, `PointBlankSniper`, `AnS`, `Journalator` and related market addons under [`references/addons`](../../../references/addons). The public search pass also inspected selected records from Better AH, Flipside, ForeverAuctionatorLedger, Gold Advisor Midnight, ShoppingConverter, BestCraft, CraftSim, BagBrother, Rarity, TipTac, Krowi, HandyNotes, Stockist, Goonberg, VendorFloor, DisenchantBuddy, Mailworthy and other adjacent addons. The GitHub API corpus used for triage contained 5,444 issue/PR records, then narrowed to the primary records linked below.

The date filter covered 1 January–17 December 2026 for Midnight-era records. Examples anchoring the two seasons are ShoppingConverter #43 on 21 November, Gold Advisor Midnight #19 on 20 October and PR #22 on 3 December, Journalator #112 on 24 January and #123 on 23 March, and Forever Flip's own 2026 issue/PR/discussion records. Older PointBlankSniper and Auctionator compatibility issues are retained only when the same failure mode remains relevant to the current API.

## P0 — fix before normal money-moving use

| Finding and evidence | Current code | Required change | Regression and live QA |
|---|---|---|---|
| **Dropped-event ownership is global.** `AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED` has no request payload. The current dispatcher calls every consumer (`Core.lua:705–713`). A foreign `SendSearchQuery` can clear a player purchase (`Trade.lua:1943–1971`) or full scan (`Scan.lua:458–483`). This is the same class as [Better AH #96](https://github.com/chsko/better-ah/issues/96), [#161](https://github.com/chsko/better-ah/issues/161) and [#162](https://github.com/chsko/better-ah/issues/162). | `ForeverFlip/Core/Core.lua:705–713`, `ForeverFlip/Modules/Trade.lua:1943–1971`, `ForeverFlip/Modules/Scan.lua:244,458–483` | Assign a monotonic operation token and expected request kind before each call. Correlate any event that has an identity. For payload-less dropped events, mark the operation **ambiguous** and reconcile or retry only after an owned result or timeout. Never clear another operation merely because it is recent. | Add `foreign_buy_drop` and `foreign_scan_drop` tests. In game, run FF buy/full scan while Auctionator, Sniper and the Blizzard AH make concurrent searches. Verify no journal, position, cooldown or warning is lost. |
| **A stale bag location can post the wrong item.** The selected item is recorded, then a different item occupies its old slot before `PostItem` or `ConfirmPostItem`. The mock sent ID 20 while the intended ID was 30. [auxForever PR #45](https://github.com/TylerHampton/aux-forever/pull/45) fixed a related multi-item posting/bag-sync race. [Flipside PR #239](https://github.com/linus-skold/Flipside/pull/239) and [Better AH #84](https://github.com/chsko/better-ah/pull/84) document re-reading the bag and sellability at the action boundary. | `ForeverFlip/Modules/Trade.lua:1828–1860`, `ForeverFlip/Modules/AH.lua:2285–2305`, `ForeverFlip/UI/UISelling.lua:494–500`, `ForeverFlip/Classic/ClassicSelling.lua:446` | Before **both** initial post and confirmation, re-read bag location and compare item ID, hyperlink/GUID, suffix/level, count, bound/locked state and the intended key. Re-run `IsSellItemValid`. Abort on any mismatch. Do not trust a cached row after `BAG_UPDATE_DELAYED`. | Existing probe `post_slot`, `confirm_slot`. Add a protected-action test for a moved stack, split stack, sold stack, and changed random suffix. Live test with two identical IDs and two different gear links. |
| **Vendor sell can act on a moved or bound item.** The queue checks ID/count, then the slot changes. The mock sold a bound replacement. | `ForeverFlip/Modules/Trade.lua:4240–4450` | Queue an immutable item identity. At each `UseContainerItem` re-read the slot and require matching link/GUID, suffix/level, count, locked/bound and keep rules. Treat a move as a failed action, never as a sale. | Existing `vendor_swap`. Add split-stack and bank-slot movement. Live test with a bound and BoE copy of the same item ID. |
| **Disenchant may select a bound copy instead of the purchased copy.** When two slots share an item ID, the secure target selected slot 2, which was bound. | `ForeverFlip/Modules/Disenchant.lua:428–457`, `ForeverFlip/UI/UICrafting.lua:537–551`, `ForeverFlip/Classic/ClassicCrafting.lua:401–406` | Carry item location plus link/GUID from purchase settlement. If identity is ambiguous, keep the secure button disabled and require an explicit slot choice. Never use item ID alone for a destructive action. | Existing `disenchant_bound`. Live test with two same-ID items, one bound, while bags update. |
| **Forever character owner key collides.** A mock with `UnitName() = Me` and two surnames produced `Realm-Me` for both characters. [Flipside PR #365](https://github.com/linus-skold/Flipside/pull/365) switched Forever ledger identity to `UnitGUID("player")`. | `ForeverFlip/Core/Core.lua:270–280` and all `E.owner()` consumers | Use a stable GUID key when available. Store display name, surname and realm as metadata. Add an additive SavedVariables migration and a collision recovery report before merging old blocks. | Existing `forever_name_collision`. Test two surnames, `/reload`, Sync import and old saved data. |
| **Official Forever price history can overstate sales after a temporary disappearance.** The local reproduction of `site/prices.py:202–232,262–279` returned 11 proven sales where the sequence A `10→9→missing→9` and B `8→8→7→7` supports only two. The [Forever EU forum report](https://us.forums.blizzard.com/en/blizzard/t/wow-forever-eu-partially-sold-commodity-auctions-disappear/61182) describes the triggering partial-sale disappearance. This forum report is independent and not Blizzard-confirmed. | `site/prices.py:202–232,262–279`, `site/collector.py:140–160,289–291` | Treat a missing observation as unknown until the same key and price reappear or a later complete snapshot confirms a reduction. Separate `missing`, `partial`, `relisted` and `sold` transitions. Never emit `proven` from a single empty/404-like response. | Add the A/B sequence as a deterministic test. Live replay a captured feed with 404, omitted `auctions`, partial commodity and restored listing. |

## P1 — fix next, or gate behind an explicit warning

| Finding | Evidence and current path | Required change and test |
|---|---|---|
| **Battle-pet keys can be ambiguous.** Two species sharing item ID 82800 produced `i:82800` twice. `AH` already guards some species fields but the key path still permits a zero/unknown species. | `Modules/AH.lua:22–43,75–128,1539–1610,1761–1790`; Blizzard `AuctionHouseDocumentation.lua` reports species separately. | Include `battlePetSpeciesID` in the key when known. If it is unknown and multiple species exist, refuse automatic merge and display “ambiguous”. Test two species and delayed item links. |
| **Gear variants can merge on display name.** Different item levels produced the same `g:20:northern shortsword` in the probe. | `Modules/AH.lua:75–128,1845–1897`; related [ForeverAuctionatorLedger PR #473](https://github.com/ttik3r/ForeverAuctionatorLedger/pull/473) and [PR #478](https://github.com/ttik3r/ForeverAuctionatorLedger/pull/478). | Preserve `itemLevel`, `itemSuffix`, item key and link through scan, deal, journal, posting and mail. Keep the existing Forever plain-name compatibility only where the client truly lacks the variant field. Add Retail-specific separation tests. |
| **Mail failure can be booked twice after a refused take and `MAIL_CLOSED`.** | `Modules/Mail.lua:260–283,303–342`; [ForeverAuctionatorLedger PR #544](https://github.com/ttik3r/ForeverAuctionatorLedger/pull/544). | Keep a pending take idempotency record until the inbox item or money actually changes. Settle on `MAIL_INBOX_UPDATE`, not merely on the click or close. Test refused take, full bags, stale inbox and duplicate event. |
| **Money can be booked before the invoice changes.** `TakeInboxMoney` may have no effect, while the code immediately records a seller invoice. | `Modules/Mail.lua:303–338`; [Journalator #123](https://github.com/TheMouseNest/Journalator/issues/123). | Record `pending_settlement`, then reconcile money/invoice/link and only mark sold after the mail changed. Test a delayed gold pickup and a mail containing both money and item. |
| **Sender and subject are insufficient to identify auction mail.** A player can send an item with an auction-looking subject. | `Modules/Mail.lua:20–38,160–190`; [auxForever #55](https://github.com/TylerHampton/aux-forever/issues/55) also exposes multi-stack mail accounting. | Require invoice identity or trusted auction sender/fields. Keep ordinary player mail out of expired/sold counters. Allocate one invoice total across partial stacks and dedupe by character/content/time. |
| **Craft schematic drops alternate reagent choices and output range.** Only `reagents[1]` is retained and `quantityMax` is ignored. | `Modules/Crafting.lua:88–145`; [Journalator #121](https://github.com/TheMouseNest/Journalator/issues/121), [#109](https://github.com/TheMouseNest/Journalator/issues/109), [BestCraft #31](https://github.com/Tharavol/BestCraft/issues/31). | Model each reagent slot and alternatives, `quantityMin/Max`, multicraft and returned resources. Distinguish forecast from actual result. Add recipes with 2 alternatives and output 1–4. |
| **Craft accounting spends planned materials on `UNIT_SPELLCAST_SUCCEEDED`.** | `Modules/Crafting.lua:562–588`; Blizzard `TRADE_SKILL_ITEM_CRAFTED_RESULT` exposes result quantity and resources returned, but not a complete authoritative spent-reagent list. | Keep planned and actual ledgers separate. Reconcile bag/resource delta and result event. Defer callback work out of secure context as in [CraftSim PR #1299](https://github.com/derfloh205/CraftSim/pull/1299). |
| **Hard-coded total 1024 scan heuristic is unsafe across clients.** | `Modules/Scan.lua:321–356,527–572`; probe `scan_1024` is REVIEW. | Apply Forever-only semantics after capability detection. Use explicit client strategy and page/completeness fields on Retail. Test a real 1024-item Retail snapshot. |
| **Retail throttle profile needs live calibration.** The mock allowed 4 forced sends while readiness stayed false. | `Modules/AH.lua:534–561`; probe `retail_throttle`; [ShoppingConverter #43](https://github.com/Tharavol/ShoppingConverter/issues/43). | Use per-client backoff and an owner queue. Wait for `IsThrottledMessageSystemReady()` after AH open. Never label an unready API as “item not found”. |
| **Synchronous quote callback can arrive before `T.op` is assigned.** | `Modules/Trade.lua:238–290`; probe `sync_quote` is REVIEW. | Set operation/token before the API call, or use a next-frame callback and accept only the matching token. Verify whether this timing occurs on each supported build. |
| **Bank readiness can erase a good snapshot.** A zero-slot opening replaced a prior bank snapshot. | `ForeverFlip/Modules/Advisor.lua:832–850`; probe `bank_empty`. | Ignore zero/unknown slot counts and retain the last good snapshot. Test cold bank open, delayed `BAG_UPDATE`, reload and bank close. |
| **`IsSellItemValid` can be temporarily false for an uncached item.** | `Modules/AH.lua:2240–2260`; [Better AH #84](https://github.com/chsko/better-ah/issues/84), [GoldCap PR #41](https://github.com/goldcap-gg/goldcap-addon/pull/41). | Treat false as “not ready” when item info is pending, then re-read. Treat a confirmed false as a hard refusal. Never post from a cached true result. |
| **Forever tooltip/API compatibility remains incomplete.** | `Core/Compat.lua:379–410,535–560,667–680`; [Journalator #110](https://github.com/TheMouseNest/Journalator/issues/110), [CraftSim #1533](https://github.com/derfloh205/CraftSim/issues/1533). | Keep all globals behind capability wrappers. Prefer `C_Item.GetItemInfo` and `C_MerchantFrame.GetItemInfo`. Add cold-load tests where each API is absent or returns nil. |
| **Merchant identity and calendar fields can be secret or invalid.** | `Core/Compat.lua:535–560`, `Modules/Merchant.lua:431`, `Core/Core.lua:32–37`; [Rarity #957](https://github.com/WowRarity/Rarity/pull/957), [HandyNotes #546](https://github.com/zarillion/handynotes-plugins/issues/546), [Krowi #75](https://github.com/TheKrowi/Krowi_ExtendedVendorUI/issues/75). | Use one safe `C.secret` wrapper with `pcall`, validate string/table-key types before comparison, and ignore calendar data during chat lockdown. Guard `UnitName` and `UnitFactionGroup`. |
| **Settings and protected UI hooks need a Midnight taint pass.** | `UI/UILauncher.lua:20–38,205–220`, `UI/UITheme.lua:1790–1820,3250–3270`, `UI/UIWindow.lua:1078–1095`; [Rarity #949](https://github.com/WowRarity/Rarity/pull/949), [GSE #2206](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/issues/2206), [Stockist PR #72](https://github.com/JamiePoole/Stockist/pull/72), [#73](https://github.com/JamiePoole/Stockist/pull/73), [#74](https://github.com/JamiePoole/Stockist/pull/74). | Use numeric settings category IDs where required, own frames/tooltips, never replace Blizzard close handlers or shared `UISpecialFrames`, and defer protected mutations to `PLAYER_REGEN_ENABLED`. |
| **Tooltip secret geometry and hover cost need measurement.** | `UI/UITooltip.lua:180–250,1500–1530`; [CraftSim #1283](https://github.com/derfloh205/CraftSim/issues/1283), [BagBrother PR #88](https://github.com/Jaliborc/BagBrother/pull/88), [TipTac #478](https://github.com/frozn/TipTac/issues/478), [TipTac #474](https://github.com/frozn/TipTac/issues/474). | Guard width, height, font and money values with `C.secret`/finite checks. Prefer structured `GetTooltipData`. Benchmark rapid hover of gear, enchants, gems, consumables and chat links on 12.0.1/12.0.7. |
| **Chat payloads can be secret.** | `Modules/Share.lua:917–1035`; [Journalator #112](https://github.com/TheMouseNest/Journalator/issues/112), [Goonberg #10](https://github.com/gusnino123/goonberg/issues/10). | Validate event payloads before `sub`, `match`, concatenation, indexing or table keys. Fail closed and log a bounded diagnostic. |
| **The utility secret check itself is not exception-safe.** `Core/Util.lua` calls `issecretvalue` directly, while `Core/Compat.lua` uses `pcall`. A changed/missing implementation can turn a defensive check into the error. | `Core/Util.lua:50–57`, `Core/Compat.lua:81–104`; [Rarity PR #941](https://github.com/WowRarity/Rarity/pull/941). | Make one `pcall`-based helper the only secret check. Add nil, throwing, boolean-secret and non-boolean fixtures. |
| **Unit identity comparisons lack a consistent secret guard.** | `Modules/AH.lua:1981,2038`, `Modules/Merchant.lua:431`, `Core/Core.lua:32–37`; [TargetNameplateIndicator #12](https://github.com/Choonster-WoW-AddOns/TargetNameplateIndicator/issues/12), [Rarity PR #955](https://github.com/WowRarity/Rarity/pull/955). | Read `UnitGUID`, `UnitName` and faction through safe wrappers and compare only known scalar types. Unknown identity means “not owned”, never “owned”. |

## P1 server/collector work

The REST path is outside the in-game addon but affects the official packs used by it.

1. `tools/probe_official.py:75–86` and `site/collector.py:98–115` select the first ruleset/house. Map the intended Normal house explicitly instead of assuming ordering. Test every ruleset because the public probe reports duplicate listings across rulesets.
2. Handle trailing-slash 404, 429, 5xx, an empty body, a missing `auctions` field, nested commodities, bid-only lots and static item IDs that return 404. Keep the last good pack and mark the new response unavailable.
3. Enforce and document the Blizzard API retention policy rather than relying on `KEEP_DAYS=None` in `site/collector.py:39,180–189,412–414`. Verify the [Blizzard Developer API Terms](https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use) with the deployment owner before changing retention.
4. Add a price classification fixture for temporary missing data, including the reproduced A/B sequence above. `proven` must require a stable key and price transition.

## Recurring analogue findings by source

These are the primary repositories used to derive the matrix. Their fixes are evidence of recurring failure modes, not proof that the same bug is already present in Forever Flip.

### Forever Flip itself

* [Issue #15](https://github.com/ErorNya/ForeverFlip/issues/15) — recipe/manual tooltip showed the crafted item price.
* [Issue #14](https://github.com/ErorNya/ForeverFlip/issues/14) — Linux/Wine Sync import showed `0 scans ready`.
* [PR #10](https://github.com/ErorNya/ForeverFlip/pull/10) and [PR #6](https://github.com/ErorNya/ForeverFlip/pull/6) — secret numeric values and Sell Price needed `issecretvalue`/finite guards.
* [PR #11](https://github.com/ErorNya/ForeverFlip/pull/11) — chat channel number changed after login/reload.
* [PR #5](https://github.com/ErorNya/ForeverFlip/pull/5) — ruRU separator glyph was not present.
* [Discussion #8](https://github.com/ErorNya/ForeverFlip/discussions/8) — localized and Shift-click shopping list lookup needed item IDs and AH lookup.
* [Discussion #9](https://github.com/ErorNya/ForeverFlip/discussions/9) — equipment filter for sniper.
* [Discussion #13](https://github.com/ErorNya/ForeverFlip/discussions/13) — per-character expanded-tooltip setting.

### WoW Forever analogues

* [auxForever #55](https://github.com/TylerHampton/aux-forever/issues/55) — multi-stack purchase mail counted a full price once per stack.
* [auxForever PR #45](https://github.com/TylerHampton/aux-forever/pull/45) — multi-item post completion waited for all units and bag updates.
* [auxForever PR #53](https://github.com/TylerHampton/aux-forever/pull/53) — bank taint, full-scan throttle/retry/cancel, sniper and slot fixes.
* [Better AH #120](https://github.com/chsko/better-ah/issues/120) — a click path was blocked while a key path worked.
* [Better AH #169](https://github.com/chsko/better-ah/issues/169) — deposits shifted to the wrong post when errors and confirmations were not represented in state.
* [Better AH #171](https://github.com/chsko/better-ah/issues/171) — a slow cancel could be retried while the first request was still in flight.
* [Better AH #179](https://github.com/chsko/better-ah/issues/179) and [PR #180](https://github.com/chsko/better-ah/pull/180) — quoted quantity must be compared with the quantity at quote time.
* [Better AH #204](https://github.com/chsko/better-ah/issues/204) — a busy AH left the bids page spinning without retrying.
* [ShoppingConverter #24](https://github.com/Tharavol/ShoppingConverter/issues/24) — substring search, stale results after timeout, throttle errors and AH close required exact-name verification and generation tokens.
* [ShoppingConverter #40](https://github.com/Tharavol/ShoppingConverter/issues/40) — use public Auctionator API.v1 instead of fragile internals.
* [ShoppingConverter #43](https://github.com/Tharavol/ShoppingConverter/issues/43) — API existence did not imply usable data. Forever readiness was false immediately after AH open and reagent quality could be nil.
* [Gold Advisor Midnight #19](https://github.com/crystaltech/GoldAdvisorMidnight/issues/19) — unhandled AH errors stalled a long scan and froze the UI.
* [Gold Advisor PR #17](https://github.com/crystaltech/GoldAdvisorMidnight/pull/17) and [PR #22](https://github.com/crystaltech/GoldAdvisorMidnight/pull/22) — quote/cancel state and UI redraw ordering caused internal errors in Quick Buy.
* [TheWoWDB Forever changelog](../../../references/addons/forever-2026-11/src/TheWoWDB_Forever-0.12.3-forever/TheWoWDB_Forever/CHANGELOG.md) — a wrong event name, quote event and confirmation handling had previously made buying and posting no-ops.

### Midnight API, taint and UI analogues

* [Rarity #932](https://github.com/WowRarity/Rarity/issues/932), [PR #941](https://github.com/WowRarity/Rarity/pull/941), [PR #949](https://github.com/WowRarity/Rarity/pull/949), [PR #955](https://github.com/WowRarity/Rarity/pull/955), [PR #957](https://github.com/WowRarity/Rarity/pull/957) — removed combat events, secret GUID/name/calendar values, numeric Settings categories, encounter-ID fallback and broad nil guards.
* [CraftSim #1283](https://github.com/derfloh205/CraftSim/issues/1283), [PR #1299](https://github.com/derfloh205/CraftSim/pull/1299), [#1533](https://github.com/derfloh205/CraftSim/issues/1533) — MoneyFrame secret numbers, synchronous secure callbacks and removal of global `GetItemInfo`.
* [BagBrother PR #88](https://github.com/Jaliborc/BagBrother/pull/88) — tooltip width and currency text operations tainted protected Blizzard tooltips.
* [TipTac #478](https://github.com/frozn/TipTac/issues/478), [#474](https://github.com/frozn/TipTac/issues/474) — removed recipe API and hover-time FPS cost.
* [HandyNotes #546](https://github.com/zarillion/handynotes-plugins/issues/546) — secret Calendar table index on dungeon/battleground reload.
* [Krowi #75](https://github.com/TheKrowi/Krowi_ExtendedVendorUI/issues/75) and [#26](https://github.com/TheKrowi/Krowi_ExtendedVendorUI/issues/26) — merchant API changes and invalid slots after filtering.
* [Journalator #110](https://github.com/TheMouseNest/Journalator/issues/110), [#112](https://github.com/TheMouseNest/Journalator/issues/112), [#121](https://github.com/TheMouseNest/Journalator/issues/121), [#123](https://github.com/TheMouseNest/Journalator/issues/123), [#134](https://github.com/TheMouseNest/Journalator/issues/134) — global API removal, secret chat, nil recipe fields, delayed purchase settlement and Forever phantom invoices.
* [Stockist PR #72](https://github.com/JamiePoole/Stockist/pull/72), [#73](https://github.com/JamiePoole/Stockist/pull/73), [#74](https://github.com/JamiePoole/Stockist/pull/74) — do not replace Blizzard close handlers, use an addon-owned tooltip, and do not modify shared UI lists.
* [GSE #2206](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/issues/2206), [TargetNameplateIndicator #12](https://github.com/Choonster-WoW-AddOns/TargetNameplateIndicator/issues/12), [Who Taunted #77](https://github.com/Davie3/who-taunted/issues/77) — global hooks, secret unit identity and Midnight combat-log restrictions.

## Risks already covered or closed

The existing [`forever-flip-addon-risk-audit-2026-12-17.md`](../../../docs/audits/forever-flip-addon-risk-audit-2026-12-17.md) has useful controls for stale auction events, duplicate auction IDs, accidental second post, malformed/secret throttle values, partial scans, Check All, route coverage, vendor rows, official packs, delayed names, combat lockdown, formula injection, bounded caches, corrupt state and private Sync boundaries. The Forever Flip PRs and discussions above also document the already closed secret-tooltip, channel-order, separator-glyph and localized shopping-list risks.

Those controls do **not** close the new cases in this report. In particular, existing stale-event tests do not establish ownership for a payload-less dropped event, and existing item-key tests do not protect a live bag slot from being replaced after the UI snapshot. Keep the controls and add the identity tests listed above.

| Closed or covered risk | Evidence to retain as a regression guard |
|---|---|
| Secret numeric values in item tooltips and secret Sell Price | [Forever Flip PR #6](https://github.com/ErorNya/ForeverFlip/pull/6), [PR #10](https://github.com/ErorNya/ForeverFlip/pull/10), `test_forever12`, `test_audit` |
| ForeverFlipPrices channel moved after login/reload | [Forever Flip PR #11](https://github.com/ErorNya/ForeverFlip/pull/11), `Modules/Share.lua` channel discovery and ordering |
| ruRU separator glyph | [Forever Flip PR #5](https://github.com/ErorNya/ForeverFlip/pull/5), locale checks |
| Localised and Shift-click shopping-list item resolution | [Forever Flip Discussion #8](https://github.com/ErorNya/ForeverFlip/discussions/8), `test_shopping`, `test_auctionator` |
| Stale auction callbacks, duplicate IDs, accidental second post, partial scans and malformed throttle values | [`forever-flip-addon-risk-audit-2026-12-17.md`](../../../docs/audits/forever-flip-addon-risk-audit-2026-12-17.md), `test_house_actions`, `test_scan_queue`, `test_scan_pipeline`, `test_forever12` |
| Old official packs replacing newer or valid house data | `test_official_data`, `test_price_bridge`, `test_sync_pipeline` in the workspace audit set |

“Covered” means the named scenario has a current control or test. It does not mean the surrounding operation is safe under the new identity and concurrency cases.

## QA matrix and release gate

### Automated probes now in the repository

Run from the repository root:

```powershell
cd addon
..\.tools\python.cmd -B tools\midnight_qa_probes.py --list
..\.tools\python.cmd -B tools\midnight_qa_probes.py
..\.tools\python.cmd -B tools\midnight_qa_probes.py post_slot confirm_slot forever_name_collision --strict
```

The current output is 14 RISK, 4 REVIEW, 0 CLEAR, 0 ERROR. The probe is intentionally diagnostic. It should become a regression gate only after each RISK is fixed and its expected safe behaviour is encoded.

### Live matrix

1. Start a clean Forever client and a Retail Midnight client on the declared builds. Record `GetBuildInfo()`, project ID, locale and TOC load status.
2. Open AH cold, after `/reload`, after closing/reopening, and while another AH addon is scanning. Verify readiness, request tokens, cancellation, quote and result ownership.
3. Move, split, lock, bind and replace an item between selection and post, confirm, vendor sell and disenchant. Verify the action aborts on identity mismatch.
4. Run full, browse, exact and sniper scans through timeout, dropped event, 404, empty response, missing item data, an omitted `auctions` field and a 1024-item response. Verify progress can be cancelled and the last complete snapshot remains.
5. Test commodity quote and purchase with a second addon request, AH close, UI redraw, typed quantity greater than available, delayed quote and late success.
6. Test mailbox with auction sale, expired item, cancelled item, ordinary player mail, multiple stacks, full bags, delayed money and duplicate inbox updates.
7. Test recipes with alternate reagents, optional quality, min/max output, multicraft, returned reagents, missing quality API and a synchronous callback mock. Compare planned versus actual accounting.
8. Test Midnight secrets in combat, dungeon/battleground reload, chat faction messages, merchant identity, calendar events, unit GUIDs, tooltip width/height/font and MoneyFrame/currency lines.
9. Test localization and integrations with Auctionator API.v1, TSM, Plumber, TipTac, BagBrother, ElvUI and Blizzard's native UI. No private-internal API should be required.
10. Test Sync on Linux/Wine, channel reorder after login/reload, partial transfer, sender identity, timeout and resumed import. Confirm zero-scan diagnostics are actionable.
11. Test official packs with stale, duplicate, cross-faction, neutral-house, 404, 429, 5xx and retention-policy fixtures. Never replace a last-good pack with an untrusted empty response.
12. Run CPU/taint profiling while rapidly hovering item, gear, gem and recipe tooltips. Record addon CPU, BugGrabber errors and protected-action errors over five minutes.

## Verification run

Completed successfully in this working tree: `test_house_actions` (21), `test_trade_accounting` (24), `test_scan_queue` (24), `test_scan_pipeline` (20), `test_forever12` (67), `test_crafting` (47), `test_invoices` (11), `test_auctionator` (34), `test_unusable_gear_retail` (5), `test_official_data` (15). The sibling site repository also passed `test_price_bridge` and `test_forecasts` (8 tests total), and the sibling Sync repository passed `test_sync_pipeline` (22 tests) through unittest discovery. Those modules are not importable from the addon checkout itself. `test_audit` ran 79 tests and has one failure in `SettingsMenuTests.test_settings_pages_open_from_the_menu`: the fixture expects eight settings pages while the current working code exposes nine. The full addon suite is therefore not presented as green.

The diagnostic tool was syntax-checked and run after correcting an indentation defect in the newly added exception-reporting branch. It produced the 18-case result above. No live WoW calls were made.

## Recommended implementation order

1. Operation tokens and ambiguous dropped-event handling.
2. Re-read-and-verify identity at every protected action, including post confirmation, vendor and disenchant.
3. GUID-based Forever character migration and mail/invoice idempotency.
4. Price-history disappearance state machine and official-pack selection/retention guards.
5. Craft actual-versus-planned accounting and complete schematic model.
6. Midnight secret/API/taint wrappers, settings IDs, tooltip performance and merchant/calendar guards.
7. Client-specific scan/throttle strategy, then live matrix and release packaging metadata (`## Interface` currently declares `16001, 120105`; verify against the deployed 12.x build before release).



