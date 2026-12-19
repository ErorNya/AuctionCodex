# Saved data

Forever Flip stores settings and accounting in `ForeverFlipData`, and raw scans in `ForeverFlipRaw`, in
`WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`. The game writes this file at logout and on
`/reload`.

## Upgrading from 0x34

Exit WoW before copying or restoring data. Keep the old addon folder and a copy of each account's
`SavedVariables` folder together. The addon's own update backup covers its files only.

Start WoW with 0x36 and check your journal, stock and price history on each character. Selling uses
global limits. Per-item posting rules, posting groups and the craft queue are removed on migration.
You can buy materials directly from Crafting and Levelling.

Going back to 0x34 with a newer save can make the history look empty. Return to 0x36 to read it.
If you must restore an older backup, first copy your current files somewhere safe, then restore the
matching addon and save together with WoW closed. Trades since the backup will be absent from it.

## File format

All money values are in **copper**. All times are Unix timestamps in seconds (`time()`).

## Top level

| Field | Type | Meaning |
|---|---|---|
| `schemaVersion` | number | Number of completed migrations (`11`). Migration 9 removes per-item posting rules and groups, 10 records character identity and 11 removes the craft queue. A file from a newer schema is left as it is. |
| `salesModel` | number | Sales-estimation model (`4`). Older derived sales/flow/pending values and daily sold counts are reset once; prices, positions and journals are retained. |
| `vendorMarginReset` | boolean | The one-time default vendor-margin migration has run. |
| `settings` | table | User settings, see below. |
| `vendor` | table | `vendor[itemID]` = the client's vendor sell price; `0` means vendors do not buy the item. Shared by all characters. |
| `vendorSeen` | table | `vendorSeen[itemID]` = what a merchant really paid, from the buyback list: `{ p = copper each, t = when, c = the client's price then }`. Preferred over `vendor`. |
| `sellable` | table | Item IDs previously accepted for auction posting; fallback when the client's current sellability check is inconclusive. |
| `itemKeys` | table | Cached non-commodity key versions, learned from owned auctions and browse results: `itemKeys[itemID] = { at, list = { { l, s, n }, ... } }` (level, suffix, optional lower-case name). Entries not seen for 14 days are removed. |
| `deSeen` | table | `deSeen[band]` = your own disenchant results per item band (`"2:w:25"` = green weapons up to item level 25): `{ n = disenchants, [itemID] = units }`. |
| `lastScan` | number | Time of the last full-scan request (the 15-minute cooldown is per account). |
| `scanPending` | table | The full-scan request still waiting for (or in the middle of) its answer: `{ at, scope, base, baseMark, other, answered }`. Kept over closing the auction house and `/reload`; cleared when the scan is read or given up. |
| `scanLog` | list | The last 20 full-scan requests: `{ at, ended, outcome, count, other }`; outcome is read, no answer, list kept changing, dropped by the server, empty list, closed while waiting or closed while reading. |
| `markets` | table | `markets[scope]`, one per auction house, where scope = `<realm>-Alliance`, `<realm>-Horde`, `<realm>-Neutral` (WoW Forever), or `<realm>-Server` (Retail). Hardcore realms add ` (HC)` to the realm. Connected realms resolve to the player's house scope. |
| `chars` | table | `chars[owner]`, one per character, where owner = `<realm>-<character>`. |
| `ui` | table | `ui.section`: the last opened page. |
| `cuts` | table | `cuts[scope]` = the auction cut learned from invoices (for example `0.05` or `0.15`). |
| `deposits` | table | `deposits[itemID][duration]` = deposit per unit the game charged for the last post of an item; `deposits[itemID].neutral[duration]` the same at a neutral house. |
| `sharedSeen` | table | `sharedSeen["<scope>@<time>"]` = when a shared scan was merged, so each one is merged once (kept 7 days). |
| `hiddenSell` | table | `hiddenSell[key]` = name of an item hidden from the Sell page and the posting queues. |
| `routeChoice` | table, made when first needed | `routeChoice[key]` = `"auction"` or `"vendor"`: the route the player chose for an item both routes pay for (Best "AH / V"). Without one the item stays off the merchant's list. |
| `lastPosted` | table | `lastPosted[key]` = the last unit price the player posted the item at. |
| `fights` | table | Per-item undercut/repost observations used by selling advice. |
| `toVendor` | table | `toVendor[key]` = time an item was marked by the anti-undercut plan for a merchant sale. A mark counts for 3 days and is cleared when the item is sold or posted. |
| `shopping` | table | `shopping[key]` contains `name`, a unit price cap (`max` in copper or `percent` of the usual price), optional lower limit `min` in copper, remaining quantity `qty` and optional resale target `resell`. Both ends of the price range are inclusive. Absent `qty` allows any quantity. Per-item selling rules are no longer stored. |
| `hiddenShopping` | table | Saved rules for ignored items. Restoring a rule keeps its price range, quantity and resale target if no newer rule exists. |
| `ignored` | table | Ignored items: `ignored[key]` = name. |
| `ignoredSellers` | table | `ignoredSellers[scope][normalizedNameRealm]` holds the display name `Character-Realm`. Only buying suggestions are filtered. A group with multiple owners is excluded only when every owner is known and ignored. |
| `refused` | table | `refused[itemID]` = true: a merchant did not take it in three tries. `/ff refused clear` empties it. |
| `blockedActions` | list | The last game reports of "Forever Flip has been blocked from an action" (time, version, event, function, what the addon was doing), newest first, bounded. `/ff diag` shows them. Until schema 5 both lived in one `blocked` table; migration 5 split it. |
| `merchantPrices` | table | `merchantPrices[itemID]` = price per unit a merchant asked. |
| `gold` | table | `gold[owner][day]` = the character's money on that day (day = Unix time / 86400), kept 60 days. |
| `errors` | array | The latest 20 addon errors, newest first: `{ at, version, message }`. |
| `diag` | table | The last `/ff diag` result. |
| `gearEndings`, `gearPending`, `gearLocale`, `gearSeeded` | table, table, string, boolean | The ending numbers of gear names learned from lots (`gearLocale` = the client language of the names), pairs waiting for the next login to rekey saved tables, and whether `itemKeys` was already read for them. |
| `trip` | table, while a trip is under way | `{ direction = "out" \| "back", from, to, at, items = { [key] = { name, qty, bought, max, sell, net } } }` (Between houses). |
| `carried` | table | `carried[key]` = the auction house scope stock of a trip was bought for; cleared when the trip ends. |
| `characterIdentity`, `identityCollisions` | tables | Character GUID and full name for older owner keys, plus records of names shared by different characters. |
| `introSeen` | boolean | The welcome page of the first opening was shown. |
| `seenVersion` | string | The version whose notes the welcome window last showed; another version opens it on what is new. |
| `trace` | array of strings | Diagnostic timeline from `Log.trace` (last 2,000 entries, with short repeated events coalesced). Turn off with `/ff trace off`. |
| `traceStats` | table | Measurements by kind: `{ [kind] = { n, total, max, maxAt } }`; values are milliseconds unless the kind specifies seconds. |
| `traceSlow` | array | Up to 25 slowest searches, sorted by duration: `{ ms, key, name, why, at }`. |
| `tipSkew` | table | Per-font tooltip width correction (`tipSkew[font]`), learned from rendered tooltips; observations are bounded to ±20 pixels. |
| `realmName` | string | The last realm name the client gave; it stands in when the client answers an empty name, so the house and the character keep their data. A realmless client gives none: the house is then named after the region and ruleset (such as `EU Normal`), and records saved under `?` or an empty name move there. |
| `sniperStats` | table | Advisor: `{ since, seconds, found, foundProfit, bought, boughtProfit }`, what became buyable while the sniper ran and what of it was bought. |
| `rivals` | table | Advisor: `rivals[scope][seller] = { cheapest, items = { key = the lot last counted }, hits = { times undercut, last 7 days }, last = item key, at }`, from price checks of the player's items. |
| `limited` | table | Advisor: `limited[itemID] = { name, npc, zone, price, avail, at, full, fullAt }`, merchants that sell an item a few at a time. |

## `settings`

These are the fallback values for missing fields in an existing profile. With no saved file,
`Data.open` first applies the [Careful preset](user-guide.md#trading-presets) and enables
the sniper. Upgrading preserves existing limits. Each of the five presets writes eight fields,
including the alert minimum and both thresholds for the whole vendor deal.

| Field | Fallback | Meaning |
|---|---|---|
| `language` | `nil` | `"en"`, `"uk"` or `nil` (follow the game client). |
| `vendorMinProfit` | `10` | Minimum profit of a vendor deal, per unit. |
| `minProfit` | `100` | Minimum profit of a resale. |
| `minROI` | `0.2` | Minimum resale return (profit / cost). |
| `spendShare` | `0.8` | Share of the gold on hand one deal may use. |
| `tellAuctions` | `true` | Chat lines when an auction is undercut or a cancelled one is back in the bags. |
| `sellMinReturn` | `0.05` | Minimum return on selling owned stock over actual cost, including lost deposits. |
| `itemShare` | `0.3` | Share of the gold one item may hold (stock plus the new resale). |
| `duration` | `0` | On Forever, `1` = 2 h, `2` = 8 h, `3` = 24 h, `0` = automatic. |
| `autoScan` | `false` | Automatic full scan every 15 minutes; enabled in Settings. |
| `sniper` | `false` | Watch for deals between scans. A fresh install sets this to `true`. |
| `autoVerify` | `false` | Check discovered deals in the background; enabled in Settings. |
| `reviewLeads` | `true` | Show review rows on Resale and To vendor. |
| `alerts` | `true` | Show the deal banner. When disabled, notices stay in Forever Flip chat. |
| `alertSound` | `true` | Play the deal sound and flash the taskbar icon when the banner is enabled. |
| `alertPosition` | `"BOTTOM"` | Banner position. Also accepts `"LEFT"`, `"TOP"` or `"RIGHT"`. |
| `alertDuration` | `4` | Banner duration in seconds. The menu offers 2, 4 and 8. |
| `alertMinProfit` | `50` | Minimum profit in copper for a deal notice in chat or on screen. |
| `tooltipPrices` | `true` | Price lines in item tooltips. |
| `tooltipShift` | `false` | Require Shift for the addon's item tooltip lines. |
| `tooltipCompact` | `false` | Saved compact preference. The 0x36 tooltip renderer ignores it. |
| `undercutPercent` | `0` | Undercut below the cheapest other seller; `0` = one legal price step. |
| `minPricePercent` | `0` | Floor as a share of the usual price; `0` = off. |
| `maxPricePercent` | `2` | A cheapest seller above this share of the usual price is ignored. |
| `belowMin` | `"min"` | Below the floor: `"min"` posts at the floor, `"hold"` keeps the item. |
| `learnBrowsing` | `true` | The player's own searches update prices and deals. |
| `highlight` | `true` | Marks in the game's Buy tab. |
| `disenchant` | `true` | Disenchant deals (only for a character who knows Disenchant). |
| `shareReceive` | `true` | Merge full scans shared by guild and group members. |
| `shareAuto` | `false` | Send each own full scan to the guild. |
| `rawScans` | `true` | Keep full scans for the Forever Flip Sync helper. |
| `sniperNoGear` | `false` | The sniper and the quick scan leave equipment out, except the shopping list's. |
| `shareChannel` | `true` | Share full scans with every Forever Flip user of the realm over a hidden channel. |
| `vendorMargin` | `0` | Percent off the client's vendor price while a merchant has not confirmed it (the old default of 20 is reset once, `vendorMarginReset`). |
| `spendLimit` | `0` | Gold one auction house visit may spend on deals; `0` = no limit. |
| `leaveLots` | `0` | Cheap units of a vendor deal left for other buyers. |
| `median` | `true` | Market reset strategy enabled internally; `medianShare = 0` effectively disables it. |
| `medianItemGold` | `50` | Gold limit per item for Market reset. |
| `medianDayGold` | `200` | Daily spending cap for Market reset. |
| `medianShare` | `0.5` | Share of available gold for Market reset (0 disables it). |
| `hideUnlearned` | `false` | Hide recipes that the current character has not learned. |
| `logEcho` | `{ error = true }` | Message categories echoed to the main chat. |
| `logSound` | `true` | Play an alert on an error. |
| `soundSold` | `true` | Play a sound on a confirmed sold auction. |
| `soundOutbid` | `true` | Play a sound when outbid. |
| `uiScalePercent` | `100` | Manual zoom relative to the fitted window, set under Settings → Interface. |
| `pixelPerfect` | `false` | Match physical pixels when the window fits. Retains the saved manual scale. |
| `windowEdgeDock` | `true` | Allow the main window to extend beyond the screen edge. Right-click its header to restore it. |
| `classicUI` | `false` | Use Classic 3.5 after the next UI reload. |
| `materialPricePad` | `0` | Buy materials price allowance as a fraction of the plan price. Choices are `0`, `0.1` and `0.25`. |
| `materialOrder` | `"list"` | Buy materials in plan order, cheapest first (`"cheap"`) or dearest first (`"dear"`). |
| `minimapButton` | `nil` | Minimap button on or off; `nil` shows it only where the client has no add-on compartment. |
| `mode` | `"expert"` | The current mode, expert or simple. |
| `openSimple` | `nil` | Open the small window alongside Forever Flip Buy. |
| `startTab` | `"codex"` | In expert mode, open Forever Flip or its Buy page. |
| `simpleAt` | `nil` | `{ x, y }` where the simple window was dragged to. |
| `minimapAngle` | `200` | Where on the minimap's edge the button sits, in degrees. |
| `logTabMade` | `false` | Whether the private chat tab has already been created. |
| `vendorMinDeal` | `1000` | The least a whole vendor deal must bring (copper). |
| `vendorMinROI` | `0.05` | The least return a whole vendor deal must bring. |
| `adaptivePrice` | `false` | Posts of an item that nearly always sells go up to 10% above the cheapest seller (Advisor -> Plan). |
| `trace` | enabled unless `false` | Collect bounded trace records. `/ff trace on` enables; `/ff trace off` disables. |
| `dev` | off unless `true` | Include detailed actions, events, pages and frame timings in the trace. `/ff dev` toggles this mode. |

The [tooltip controls](user-guide.md#item-tooltips) also save optional switches for individual
lines. `tooltipHeading`, `tooltipSelling`, `tooltipTimes`, `tooltipRecommendation`, `tooltipDemand`,
`tooltipReferences`, `tooltipChart`, `tooltipStock` and `tooltipWarnings` default to visible when absent.

## `markets[scope]`

| Field | Meaning |
|---|---|
| `history[key]` | Per-item history, see below. Items not seen in a full scan for 14 days are removed. |
| `peak` | Largest complete scan in the last day, `{ total, at }`, used to reject partial server answers. |
| `last` | The last scan, written on logout and when another house opens, kept until the next scan: `{ at, total, read, skipped, partial, unread, own, stats, deals, reviews, pool, hot, ownersKnown, ownUnits }`. `reviews` holds separate read-only vendor and resale candidates. `deals` are saved deals without their live rows, `pool` holds items still waiting for a vendor price (up to 6000), `hot` is the sniper list, `ownersKnown` whether the scan named sellers, `ownUnits[key]` the units of your own lots at the time of the scan. |

### `history[key]`

`key` is an [item key](how-it-works.md#item-keys) such as `c:2589` or `g:15210:#1182`.

The local Auctionator 359 fallback builds a separate series for the chart and tooltip on demand.
The daily lows and quantities stay out of these records, sales estimates, Sure, raw scans and
Sync. TSM is an optional input to the offline calibration tool only.

| Field | Meaning |
|---|---|
| `scan` | The last scan of the item: `{ at, market, above = {4}, low, was, wasAt }` (`was`/`wasAt`: the scan before). `market` is the usual price, `above[i]` the units listed at or above `LEVELS[i] × market`, `low` the cheapest unit of that scan (the market reference's "now"). |
| `flow` | Sales between scans: `{ hours, sold = {4}, pairs, at, market, watched }`. These are decayed sums with a 2-day half-life. `pairs` is capped at 99; `watched` counts the hours watched since the last sale, without decay. |
| `units` | Units listed in the last scan. |
| `hits` | Decaying count of scans in which the item was near a deal (sniper score). |
| `days` | Up to 14 daily records `{ d = day number, min = cheapest unit price, m = usual price, n = units listed, o = sellers named, s = units sold, lm, lmin, cm, cmin }`. `m`/`min` combine every source; `lm`/`lmin` come from own full scans only and `cm`/`cmin` from shared (community) scans only, for the market reference. A record whose prices came from one source alone is saved without that source's pair and with a number first in the list (`1`: `cm`/`cmin` equal `m`/`min`, `2`: `lm`/`lmin` do, `3`: both), so it takes half the memory; read the pairs with `Util.dayField` and open a record with `Util.dayOpen` before changing `m` or `min`. Present only for items traded often enough. |
| `hr`, `mo` | Chart prices from local scans for the last 24 hours and 30 days. Each string holds one price per slot and leaves missing slots empty. |
| `siteHours`, `sharedDays` | Additional hourly and daily chart prices from imports. These compact series can fill gaps without extending the 14-day market reference. |
| `lots` | The item's lots of the last scan as text, `"price:count:band,..."` in scan order (up to 300), for lot-by-lot sales tracking. |
| `lotsAt` | Time of the scan `lots` comes from. |
| `lotOwners` | Parallel comma-separated seller tags for `lots`; tags avoid storing seller names. |
| `pending`, `pendingAt` | Whole lots awaiting another scan to distinguish a sale from a repost; derived sales-model data. |
| `shared` | The newest shared scan of the item: `{ at, m = usual price, min = cheapest, n = units, from = sharer }`. |
| `community` | Units the community's scans saw leave the item's listings and the hours they covered, `{ s, h }` (scans at most 2 hours apart); half of it leans a thin Est./day. Kept only for items seen selling. |
| `lp` | The long price: the usual price averaged with a 30-day half-life (items with daily records only). |
| `lpAt` | Since when `lp` is kept; a peak or dip is told once it is a week old (`Market.longTrend`). |
| `sales` | Lot-tracked sales: `{ hours, pairs, at, b = price histogram of sold units, watched, soldAt }`, decayed with a 3-day half-life; `watched` counts the hours watched without decay and `soldAt` when units last sold at each price (up to 8). The histogram is flat: `b[2k]` = units, `b[2k+1]` = cheapest price of 2% bucket k. |
| `t` | Time-of-week pattern: `{ b = baseline, w = {7}, wn = {7}, p = {4}, pn = {4} }`, with factors and observation counts per weekday (`w`, Sunday first) and per part of the day (`p`); `ub`, `u`, `un` hold the same for the units listed. |

## `chars[owner]`

| Field | Meaning |
|---|---|
| `homeScope` | On WoW Forever, the region, ruleset (including ` (HC)` where applicable) and home faction saved on entering the world or opening an auction house. Sync uses it even if the last visit was to a neutral house. |
| `positions[key]` | Stock bought and not sold: `{ qty, cost, name, since, mode = "vendor" \| "flip" \| "shop" \| "disenchant", exit }`. `cost` is the total cost of the remaining units. |
| `journal` | Up to 500 entries, oldest first. Entries include `{ at, kind, key, name, qty, amount, profit }`. A buy or a post also keeps `mkt` (the usual price then) and `low` (the cheapest lot of the last scan), when that house has a record of the item. Buys, posts, cancels and sales with a known house carry `scope`. A sale by mail can lack a house if the original listing is ambiguous. Other kinds are `vendor`, `expired` and `return`. A return corrects a purchase that was actually a post coming back by mail. Expiries, cancels and returns record lost deposits and fees. A loss booked without stock has negative `profit`. |
| `stats[key]` | Item totals: `{ name, bought, spent, sold, earned, profit, days, lastSale }`. `days` is the sum of days held per unit sold. |
| `listings` | Auctions posted through Forever Flip: price, quantity, auction IDs and scope, used to book sales. After 3 days a listing no longer counts as on sale, but it is kept up to 31 days while a sale or cancel booked from it waits for its mail. |
| `ownedSnapshots[scope]` | Private buyouts for undercut alerts, one snapshot per character and house. Each update records `at` and increments `revision`. The table also holds `complete`, `rows`, optional `removed` and the last incremental cleanup time `pruned`. |
| `cancels` | `cancels[auctionID]` = a cancel made with Forever Flip `{ at, scope, key, name, qty, lost, estimated, listed, back, booked }`; its loss is booked once the next list of your auctions or its mail confirms it. |
| `booked[auctionID]` | Sold auctions already booked, so a sale is never counted twice. |
| `unknown` | Purchases without an answer from the server, waiting to be settled on the Journal page. |
| `awaitMail` | Per-item quantities already booked as purchases, awaiting matching buyer invoices so stock is not counted twice (kept 31 days, the life of auction mail). |
| `invoices` | The latest 200 sale invoices `{ at, item, qty, net, cut }`. |
| `rates` | `rates[lower-case item name]` = `{ sold, failed }` posts, from auction mail. |
| `profile` | `{ at, class, level, faction, profs = { { line, rank, max }, ... } }`, saved on entering the world and when a profession window is read. A client that answers no professions keeps the last list. Only a linked maintainer build sends it to the site. |
| `recipes` | `recipes[recipeID]` = `{ name, out = itemID, n = units made, r = { { itemID, count }, ... } }`, read from profession windows. |
| `stock` | Advisor: the character's `{ bags = { [itemID] = units }, bank = {...}, mail = {...}, at }` (the bank and the mailbox as seen last time they were open). |
| `reposts` | Cancelled auctions whose items are still to come back: `reposts[key] = { at, name, base = units in the bags, ids }` (kept 30 days). |
| `activity` | Advisor: seconds at the auction house by day, kept 30 days. |
| `lastSeen` | Advisor: the time of the last logout, for the report after the next visit to the mailbox. |
| `bids` | `bids[auctionID]` = open bid `{ key, name, qty, amount, value, at }`; a bid first seen in the game's own window may also keep `id` and `link` until its key is known, and `missed` marks a bid the game's bids list never showed. |

### Private listing updates

`rows[tostring(auctionID)]` contains `{ key, price, qty, expires }` with the unit price in copper,
remaining units and absolute expiry. A complete owned-auctions reply replaces that house, including
an empty reply. A partial reply keeps unseen rows. A confirmed post adds its ID. A confirmed
cancellation or sale can remove an ID explicitly via `removed[tostring(auctionID)] = at`.
Incremental cleanup runs at most once an hour and discards expired rows and removals older than
48 hours. A new complete reply replaces these removal records.

Public Sync 0xAD has no site account and uploads neither private listings nor journals.
After logout or `/reload`, the linked maintainer build uploads active buyouts only when the site's listing alerts
are enabled. It sends a pseudonymous character number, numeric item and auction identifiers,
the house, prices, quantities and snapshot metadata. Character and seller names stay local.
The site ignores older revisions and drops expired rows. Sync retries unacknowledged snapshots
separately from the private journal. The community feed contains neither of these private tables.

## `ForeverFlipRaw`

A second SavedVariables table in the same file, written only with **Keep scans for
Forever Flip Sync** on:

```lua
ForeverFlipRaw = {
    format = "FFR1",
    scans = { -- newest first, at most 3; uploaded older entries are removed
        { scope = "Realm-Alliance", realm = "Realm", faction = "Alliance", at = <time>, count = <auctions>,
          addon = "3.4.0", seal = <checksum>, rows = "<one line per auction>" },
    },
}
```

Each line of `rows` is `itemID,count,buyout,minBid,bid,timeLeftBand,own,kind,name`; see
[Community scans](community.md) and the data repository for the meaning of the fields.
When the client loads a missing item type or gear name during the scan, Forever Flip fills it
only if the original auction fields still match. Unresolved names stay blank. The `seal`
checksum covers the final lines, the realm, the time and the number of auctions. The Sync helper
and the data repository refuse a scan whose lines no longer match it.

## `ForeverFlipShared`

Not saved by the game: a global set by the **ForeverFlip_Shared** addon, which the Sync helper writes.
It contains `{ generated = <time>, scans = { "FF3|...", ... }, uploaded = {...}, status = {...}, latest = { version, beta, page } }` when those fields are provided by Sync. `FF1` and `FF2` remain readable as older summary formats; `latest` lets the addon announce a newer release without accessing the internet. Imported scans are merged at login.

## Compatibility

Data from the pre-release builds that already used `ForeverFlipData` is kept and used as is. The
older `ForeverFlipDB` and `ForeverFlipLegacyDB` tables are not read. If they are still in the file,
they disappear the next time the game writes it.
