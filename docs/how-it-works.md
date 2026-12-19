# How Forever Flip works

This document explains where the numbers come from: scanning, the usual price, sales estimates,
deal maths, the money limits and the safety rules. Constants are given with the file that defines
them, so you can check them in the code.

- [Item keys](#item-keys)
- [Full scan](#full-scan)
- [Auction houses and the cut](#auction-houses-and-the-cut)
- [Usual price](#usual-price)
- [Sales estimate](#sales-estimate)
- [Deal evaluation](#deal-evaluation)
- [Money limits](#money-limits)
- [Live verification](#live-verification)
  - [Check all](#check-all)
- [Sniper](#sniper)
  - [Quick Scan](#quick-scan)
- [Selling](#selling)
- [Accounting](#accounting)
- [Time-of-week pattern](#time-of-week-pattern)
- [Market analytics](#market-analytics)
- [Merchant offers](#merchant-offers)
- [Crafting](#crafting)
- [Bids](#bids)
- [Sharing scans](#sharing-scans)
- [Safety rules](#safety-rules)
- [Known facts about WoW Forever](#known-facts-about-wow-forever)

---

## Item keys

Every item is identified by a string key (`Util.lua`):

| Key | Kind | Bought |
|---|---|---|
| `c:<itemID>` | commodity (stackable goods) | by quantity, with a price quote and a confirmation |
| `i:<itemID>` | plain item (bags, recipes, ...) | one auction per purchase |
| `g:<itemID>:#<ending>` | gear | one auction per purchase |

On WoW Forever one gear item ID has several random endings ("of the Wolf", "of the Bear"). The key
holds the ending's number, which is the same in every client language. Where the number is not known
yet, the key is `g:<itemID>:<lower-case name>` as before; endings are learned from lots seen, and
saved data moves to the numbered keys at the next login.

Price steps: every item is priced to the copper on WoW Forever, and in **whole silver** on Retail
(`U.priceGrid`, read from the game).
`U.below(price, kind)` gives the highest legal price strictly below a price.

## Full scan

`Scan.lua` requests all auctions with `C_AuctionHouse.ReplicateItems`. The server allows one call
per account every 15 minutes. Forever Flip waits **15 minutes 20 seconds** from the last call
(`S.COOLDOWN = 920`). Each "no answer" adds 5 minutes, up to 30 minutes total (`S.window`).
A successful read or a confirmed empty list resets the extra delay.

1. **Request.** When the house is ready, a click sends the request immediately. If a background
   query is in flight, the click stays queued for up to 20 seconds and can be cancelled. The request
   goes out as soon as the query clears. The job starts before the API call so it can catch an
   immediate reply. The status shows elapsed time while waiting for the server, followed by the
   number of rows received, reading progress and evaluation progress. **Settings → Developer**
   shows how long each phase took in the last scan. While the server answers, bulk
   checks and background queries pause. A direct click can still request an individual check.
   The addon also preloads item data from this house's history, scanning up to 400 keys in 2 ms
   per frame. The item queue sends up to 100 requests every 0.1 seconds with a 4 ms budget and
   400 outstanding slots. These requests use the item cache, leaving the auction channel free.

   **Completeness.** A complete `REPLICATE_ITEM_LIST_UPDATE` starts reading immediately. WoW
   Forever sometimes omits the event, so the addon also polls once a second. Polling requires
   a changed list that has stayed stable for 5 seconds. An empty event gets 60 seconds for rows
   to arrive. Both paths reject multiples of 1,024 auctions and lists below 75% of the last
   complete scan within 3 hours. Without a recent scan the cutoff is half the largest complete
   list in the last 24 hours. The usual 10-minute wait extends to 15 minutes while the list
   keeps changing. An incomplete list leaves the last complete scan's deals and sales intact.
2. **Reading and recovery.** Reading gets 12 ms per frame, 6 ms during input or an individual
   check, and 2 ms during a trade. Without a profiler it reads up to 800 rows per frame. Buyout
   groups exclude your auctions and bid-only lots. When an item needs data, its remaining rows
   wait together in scan order. Recovery resumes from the saved item and row positions in 4 ms
   slices. A failed load for an ID that `C_Item.DoesItemExistByID` also rejects counts as unread
   immediately. The addon remembers that failure for 15 minutes.

   Recovery ends after 30 seconds without progress, or 5 seconds with at most 100 rows left,
   with a 5-minute overall limit. If any row for an item remains unread, the previous complete
   history stays in place. The partial result cannot establish sales, absence or a posting price.
   This also holds after a reload. If no new deal is found for that item, its previous deal
   keeps its original timestamp and still needs a live check before purchase.
3. **Grouping.** Rows are grouped per item key. For each item Forever Flip keeps:
   - the **40 cheapest auctions** (`S.ROWS`);
   - a **price histogram** of every listed unit;
   - when the client reports each auction's time left (`GetReplicateItemTimeLeft`), the **lot
     sequence** in scan order (up to 300 lots, `M.LOTS`) for [lot-by-lot sales](#sales-tracked-lot-by-lot).

   Auctions with a bid that end within 2 hours become [bid candidates](#bids).
4. **Evaluation.** The finishing pass uses 6 ms slices to calculate usual prices, sales between
   scans, daily records and time-of-week patterns. It then [evaluates deals](#deal-evaluation)
   for vendor sales, resale, shopping lists and disenchanting. Items with an unknown vendor price are kept aside
   (up to 6000) and evaluated again when their data loads. Items that vanished from the house since
   the last scan also go through lot comparison. Bid ranking shares the finishing budget and
   publishes the best 100 candidates together once the scan is complete.
5. **Saving.** The scan statistics, the deals, the items still waiting for a vendor price and the
   sniper list are put into the saved data on logout and `/reload` (when the game writes it) and
   when another auction house opens, so they survive a `/reload`.

The request itself is remembered too (`scanPending`) until its answer is read or given up: when the
auction house closes during the wait (or the UI reloads), the wait goes on when it opens again, and
an answer that came meanwhile is read from the client's list. Each request ends in `scanLog` (the
last 20): read, no answer (the list stayed empty), list kept changing, dropped by the server, or
closed while waiting.

Items that have not appeared in a full scan for 14 days are removed from the saved history. Like the
rest of the scan, this pass over the history (and the sweep of vanished items) runs a slice per
frame, so the end of a scan does not stall the game on a large history.

Other large passes work the same way: a scan another player shares is decoded and merged about
4 ms a frame (`Share.work`), and the Analytics market lists of a history of more than 2 000 items are
worked out a slice per frame (`Analytics.step`), showing the previous lists until the new ones are
ready.

If another addon requests a full scan, Forever Flip reads the same result and treats the 15-minute
window as used. The call itself is watched (`C_AuctionHouse.ReplicateItems` is hooked), because the
event that announces the answer is not always sent.

## Auction houses and the cut

`Core.lua`. Each auction house has its own history and deals, keyed by its scope:

- `<realm>-<faction>`: the faction house;
- `<realm>-Neutral`: the neutral house of Booty Bay, Gadgetzan or Everlook. Each of their zones
  (Stranglethorn Vale, Tanaris, Winterspring) holds only that one auction house, so the zone's map
  ID (`C_Map.GetBestMapForUnit`) identifies it in any client language. The English town names are a
  fallback.

The auction cut (`M.CUT`) is set when the auction house opens: 5% for a faction house, 15% for a
neutral one, unless a cut was [learned from invoices](#accounting).

## Usual price

`Market.bucketAdd`, `Market.bucketValue`. Every listed unit goes into a histogram with **2% wide
price buckets**. The histogram is stored as a flat array to save memory. The **usual price** of an
item is the cheapest price of the bucket that reaches **30% of the listed volume**:

- the few cheapest units (bargains) do not set it;
- the expensive tail never reaches it.

Resale prices never go above the usual price, nor above the **sale cap**: the price that a quarter of
the [sales seen](#sales-tracked-lot-by-lot) reached, at most three times their median (`M.saleCap`;
one confirmed sale already sets it). An item whose lots were watched for an hour or more without one
confirmed sale gets no resale at all (`M.watched`, reason "not selling"): its asking prices are not a
price anyone pays. The median of the sales seen (`M.salePrice`) is shown as "sells at" in tooltips.

Sales measured before 1.2.0-beta.4 counted reposts as sales; they are dropped once
(`Data.cleanSales`) and measured again.

## Sales estimate

`Market.recordFlow`, `Market.demandAt`. The auction house API does not report sales, so Forever Flip
measures them from the listings that disappear between two full scans.

For four price levels (60%, 75%, 90% and 105% of the usual price, `M.LEVELS`), each scan stores how
many units are listed at or above that level. At the next scan, if it comes no more than 3 hours
later, the units that disappeared at each level count as sold there. The totals and the observed
hours decay with a **2-day half-life**, so recent behaviour counts most.

- **Cheap lots do not inflate the estimate.** Lots taken by other resellers below a level do not
  count as sales at that level.
- **It is an upper bound for one reason and a lower bound for another.** Expired or cancelled
  auctions also disappear, so they count as sales. New listings hide sales.
- **Smoothing.** Units per day are computed as if 4 more hours had been watched with no sale
  (`M.PRIOR_HOURS`). One unit gone in a single 15-minute pair is about 5.6 a day, not 96. The prior
  fades as data accumulates.
- **Similar items.** The Est./day the pages show (`Deals.saleability`) lets a plain item or a
  commodity lean on similar items. These are items of the same key type, within a factor of 2 of its
  usual price and of its units listed (`Market.peerCell`). Their geometric mean (`Deals.peerRate`, at
  least 5 items) stands in for the prior's hours of no sale over 8 hours (`M.PEER_HOURS`). It counts
  less in proportion above the item's usual price. It never goes past the upper 80% limit of the
  item's own sales. A few hours of watching otherwise read one sale as several a day and no sale
  as 0. Against TSM's region sales (`tools/calibrate.py`) the typical error fell from x5.7 to x4.2.
  Gear leans on its other endings instead (`Deals.siblingEstimate`).

`demandAt(h, price)` returns the units per day sold at or above 85% of `price`, plus the number of
scan pairs. With 0 pairs there is no estimate yet: the item is still *collecting*. When lot-by-lot
data exists (below), it is used instead of the level method.

### Demand from Sync

Public Sync uses up to seven daily prices per item from the site. The sales estimate can also
use a summary of changes in listed units. A 30-day chart can include older scans already on
your computer. The linked maintainer build can also import hourly prices and sales.

Sync adds observations of **listed units** from the website. A decrease may be a purchase,
cancellation or expiry. New listings can hide purchases. After at least two observed hours,
the addon uses the following estimate in units per day (`Deals.communityRate`).

```
site = 0.5 × units lost × 24 / hours watched
at a price above the usual price, multiply site by usual price / asking price
```

For example, eight fewer units over 24 hours give an estimate of four units a day. At twice
the usual price the estimate is two. **Sells in** divides the selected quantity by that rate.
This measures how fast the market could absorb the units. Other sellers may be ahead in the queue.

- **Site** supplies an estimate when there is no usable local rate. The snapshot must match the
  item, auction house and timestamp. The same seven-day limit and ten-minute clock tolerance
  apply as for the price import. A missing or zero decline leaves demand unknown.
- **FF + Site** supplements a small local sample when no suitable peer estimate is available.
  The four smoothing hours contribute `site × 4 / (local hours + 4)` to the local smoothed rate.
  Both the site rate and the result are capped at the upper end of the local 80% interval
  (`Market.rateRange`). A reliable local sample takes precedence, including a measured zero.
  A site observation older than three hours cannot supplement a fresh local measurement.
- **Est./day** marks a site estimate with `~` in orange. Estimates over three hours old appear
  in grey. Hover over **Sells in** to check the source and age of a website observation.
  When local evidence is thin, a site estimate can also contribute to **Sure**. The tilde
  identifies an estimate. Only a live check can confirm the listing for purchase.

### Sales calibration on 14 December 2026

Use a trusted local SavedVariables file, the matching `ForeverFlip_Official/Data.lua` and a copy of
the collector's price database. The tool reads the pack as text, opens SQLite read-only and runs
the addon's own Lua in the test client. Keep these inputs and the CSV on this machine.

```sh
python tools/calibrate.py --save ForeverFlip.lua --scope "EU Normal-Alliance" --official Data.lua --prices prices.db --csv same-day.csv
python tools/calibrate.py --save ForeverFlip.lua --scope "EU Normal-Alliance" --prices prices.db --forward --csv following-day.csv
```

With no file arguments the tool looks for the first installed save and the official pack. If the
installation moved, set `FF_GAME` to the current `_forever_` folder for the terminal session before
running either `tools/calibrate.py` or `tools/check_savedata.py`. This overrides any old `ff.game` path.
The optional `--tsm AppData.lua` accepts only a matching UTC download date and region. The tool
infers the region from the auction house prefix and rejects a conflicting `--region`. The available
November download was excluded. TSM's regional averages do not identify a sale on this auction house.

**EU Normal, Alliance.** The 12 December archive had 2,052 dated plain items and commodities at
13:32 UTC. Of these, 879 had no estimate and one was stale. The same-day comparison uses only complete
intervals inside 12 December. The forward comparison uses observations after the forecast, from
13 December 00:37 through 14 December 00:04 UTC. Each series needs at least 23 hours, scaled to 24.
Hourly rows merge gear variants, so the comparison excludes gear and item IDs with bonus variants.
A missing estimate or missing reference is excluded. Zero observations stay in the sample.

The table reports **pairs / median absolute difference in units per day**. Each column groups by its
own reference volume. Net drops reconstruct the pack's sum of decreases in listed supply. The site's
`proven` column counts shrinking stacks and cheaper stacks that disappeared with them. Combined adds
inferred purchases. All three cover every price. Est./day at the usual price counts sales from 85%
of that price upwards. These different thresholds matter when interpreting the differences.

| Reference units/day | 12 Dec net drops | Following net drops | Following proven | Following combined |
|---|---:|---:|---:|---:|
| 0 to <0.5 | — | — | 630 / 0.095 | 56 / 0.095 |
| 0.5 to <2 | 2 / 1.014 | — | 5 / 0.575 | 12 / 0.976 |
| 2 to <10 | 35 / 6.165 | 18 / 7.102 | 24 / 5.259 | 128 / 5.922 |
| 10 to <50 | 264 / 27.45 | 279 / 27.57 | 44 / 16.25 | 333 / 24.31 |
| 50+ | 821 / 440.4 | 811 / 478.3 | 432 / 963.8 | 606 / 751.3 |

For the 1,135 fresh comparisons against the following combined series, median time watched was
1.794 hours and the decayed exposure was 1.720 hours. Decay affects earlier sales too. In 585 cases
no units qualified locally, and 126 had only whole-lot disappearances. Peer estimates contributed to
1,099 forecasts and community estimates to 22. Five displayed zero. The median absolute difference
was 57.25 units/day as displayed, 58.34 with local observations alone, 58.34 counting whole lots
in full instead of half and 55.27 without the four smoothing hours. Against the narrower proven
series the last three differences were 2.14, 3.64 and 3.15 respectively. This evidence does not
support changing both Est./day and Sure by a fixed factor.

**Direct pack check.** The installed 14 December pack at 20:04 UTC had 8,411 matching positive
records with enough hours. Only 2,067 had numeric estimates, all stale from 12 December. For reference,
the stale pairs and median absolute gaps were 48 / 0.618, 926 / 3.252, 680 / 12.56 and 413 / 266.46
in the four nonempty bands starting at 0.5. The pack omits zero movements. Its data can also
contribute to a forecast, so these rows are descriptive only.

**Seller invoices.** The tool checks all houses and dates for each character before assigning an
invoice to a post. Repeated observations of the same sale count once. Ambiguous matches are excluded.
The comparison uses a post's original forecast only if that post accounts for all confirmed units
of the item that day. One 11 December post had a unique same-character journal sale and invoice.
It sold eight units between 20:39 and 20:40 UTC. The invoice read at 23:04 confirmed 5,054 copper
net plus 266 cut. The two-hour post recorded 250.63/day. In the 2 to <10 band the gap to the personal
lower bound was 242.63 units/day (one observation, no other populated bands). For that day and item
the site had 23 hours of data with 307 proven and 1,112 inferred units. The corresponding daily
gaps were 69.72 against proven, 1,230.07 against combined and 2,078.41 against net drops.
The recorded one-unit Sure was zero and the post sold. One more post was unresolved. A player's
sales give a lower bound on market demand and a single short listing cannot validate a 48-hour
probability. Keep the existing formulas pending more resolved posts, including expiries.


### Sales tracked lot by lot

`Market.trackSales`, `Market.recordSales`, `Scan.trackLots`. A full scan lists an item's auctions in
the order they were created, each with a time-left band: under 30 minutes, up to 2 hours, up to 12
hours, longer. Two scans 5 minutes to 3 hours apart are compared lot by lot:

1. **Matching.** The old lots are walked in order, and each is matched to the next new lot with the
   same price, no more units and no more time left. New auctions are appended at the end, so they do
   not disturb the order. A second pass matches the remaining lots by price.
2. **Partial purchases.** A matched lot that got smaller was partly bought; the difference is a sale.
   An auction can only be cancelled as a whole.
3. **Vanished lots** count as sold only if both hold:
   - the lot could not have expired: its band guaranteed more time left than had passed;
   - no cheaper lot of the item survived, because buyers take the cheapest units first. A vanished
     lot above a surviving cheaper one was cancelled or reposted.

   A new lot of the same price and count in the same scan is a repost, not a sale.
4. **Confirmation.** A vanished lot is only a suspect (`h.pending`): a seller may cancel and post
   the same lot again later. The next scan of the item (up to 3 hours later) confirms it as sold
   when no new lot of that price and count appeared, or when the item is gone from the house
   altogether (`Market.confirmGone`). A suspect not checked within 3 hours is dropped. Partial
   purchases need no confirmation.

Only confirmed sales reach every figure built on them: sold per day, sale prices and the resale
cap, the daily history (`s`) and what is shared. When the lots cover the whole item (fewer than 300),
the flow model counts the confirmed sales above each level too, instead of the units that went
missing (which also counts cancelled, expired and repriced auctions).

The sold units go into a price histogram per item (`h.sales`), decayed with a **3-day half-life**,
together with the observed hours. Units per day at or above 85% of a price use the same smoothing
prior of 4 hours. This removes the main error of the level method: expired and cancelled auctions no
longer count as sales.

Forever Flip's [learning from searches](#learning-from-the-players-searches) also lowers today's
cheapest price of a commodity between scans (never from your own lots).

### Sales seen between searches

A search answers with units per price, not auction by auction. Two complete searches of a commodity
or item 5 minutes to 3 hours apart (`Scan.observeSearch`, `Market.lookSales`) count the units gone at
or below the cheapest price still listed, from lots that could not have expired, less every unit
newly listed and your own purchases. They are weighed as whole lots that vanished. A pair is dropped
when a full scan of the item is under 3 hours old (the next scan would count the same sales) or when
new listings hide as much as went. Gear is left out. The earlier search is kept for the session only.

### Market warnings

`Market.warnings`, from your own scans of the last 24 hours: **flooded** (units listed at least twice
the median of 3 or more earlier days, and 5 more), **crowded** (sellers at least half as many again,
and 3 more) and **fell** (the usual price at most 85% of the scan before).

## Deal evaluation

`Market.evaluate`. Input: an item's listings sorted cheapest first, its kind, the vendor price, the
usual price, the sales history and the money limits. Output: the best deal, or a reason why there is
none.

### Vendor deal

Take every unit priced below the vendor sell price, within budget. Profit is
`qty × vendor price − cost`. There is no auction cut, no deposit and no waiting: the units are sold
to any merchant right away. Every unit must meet the per-unit profit floor. The whole deal must
also meet **Total profit per deal** and **Minimum return, %** under **Settings → Presets → Vendor limits**. These default to 10 silver and 5% of cost. The **Below vendor** count
includes items that miss these thresholds. **Settings → Developer** shows the rejection counts.

The vendor price is the game's item data, the same figure as the game's own Sell Price line: of 115
items sold by hand and read back from the buyback list, 113 were paid exactly that, and the other two
were worn gear. For deals it is less the safety margin (Settings → Trading → Vendor safeguards) if you set one (0% by default; 20% removed
nearly all vendor deals). When a merchant pays a different price for a non-gear item (buyback list),
that price is used for it from then on; gear keeps the item data's price, since worn gear pays less.
With **Cheap units left for other buyers** set, the priciest of the cheap units are not bought.

### Resale

Try every prefix of the cheapest listings, up to 40 auctions. For a prefix that ends at listing *i*:

1. **Exit price** is the price the Sell page will suggest once the lots are bought
   (`Market.postPrice`, the one sell price of the tooltip, the Sell page and Resale): one undercut
   below the cheapest unit left after buying, unless that unit asks more than **Max price %** of the
   usual price (then one step below the usual price), and never above what buyers really paid
   (`Market.saleCap`). The reason (`exitWhy`: undercut, sales or usual) is shown on the Resale
   panel and under the tooltip's recommendation.
2. **Profit** = `net(exit, qty) − cost − deposit risk`.
   - `net` removes the [auction cut](#auction-houses-and-the-cut).
   - The deposit risk counts the deposits lost if the lots do not sell: one per auction for items and
     gear, one per stack for commodities.
   - **Deposit amounts** (`AH.depositFn`):
     - commodities: the game's own value from `CalculateCommodityDeposit`, read for 1 and 20 units
       once per auction house and session (a read that failed is tried again once the auction house
       is open, else after a minute);
     - items: the deposit per unit learned from their last post (`CalculateItemDeposit`), kept apart
       for neutral houses;
     - otherwise: the estimate `max(1 silver, 15% of the vendor price × units × 1, 2 or 4)` per
       auction, for the shortest, middle or longest duration.
   - Every deposit (deal advice, the sniper, merchant offers, crafting, bids, posts, cancels and the
     anti-undercut plan) comes from one function, `Market.postDeposit`, for the duration the item's
     post would go for: the Duration setting, or under Auto the item's own choice (the deposits
     expected lost before it sells, the longer duration when two are close, 24 hours while its
     sales are not known). A cancel of a post Forever Flip did not make counts it as an 8-hour post.
3. **Demand.** The sales estimate at the exit price, multiplied by the item's
   [trust factor](#accounting).
   - With no scan pair yet, the item is still collecting data and gets no resale.
   - At least **0.5 units per day** must sell.
   - The units bought plus the stock already held may not exceed **one day of sales**. While there
     is only one scan pair, the cap is **2 units**.
4. **Thresholds.** Profit ≥ **Minimum profit of a resale** and return (`profit / cost`) ≥
   **Minimum resale return**.
5. **Peak.** Every item with daily records keeps a long price (`h.lp`): its usual price averaged
   with a 30-day half-life. Once that is a week old (`h.lpAt`), `Market.longTrend` compares: the
   usual price 30% or more above it is a **peak**, 25% or more below it a **dip**. On a peak an exit
   above 1.3 × the long price counts as only 60% as sure (`M.PEAK_SURE`), and 1.3 × the long price is
   tried as an exit of its own (`exitWhy = "long"`); the exit expected to bring the most still
   wins. A peak passes, and the long price is where the market comes back to. A dip changes no
   deal: the tooltip only says so.

Each strategy keeps its own qualifying lots, quantity, costs and expected proceeds. The best
profitable prefix wins within that strategy. A single item can appear under Resale, To vendor,
Market reset, Shopping and Disenchant. **All** shows the item once, using an eligible alternative
when its filters exclude the first choice. Buying uses the strategy shown on the selected row.

If the deposit is unknown, the route waits for item data before verification. A late
deposit adjustment can remove one unprofitable route while keeping other routes for
the same item. A live check is still required before a purchase.

### Offers for review

A first scan can identify a resale lead with up to five units at the lowest price,
additional support near the next price, and a positive margin after the cut and deposit.
The lead must meet the spending, stock, price and return checks. It has no measured
sales rate or Sure score. A positive vendor offer that misses only the total profit
or return test can also appear for review. Disenchant shows a profitable piece of
gear for review when it misses the minimum profit, return or spending limit.

These rows are kept separately by strategy. A live price check can promote one to
a deal. Review rows stay out of spending, profit totals and Buy. When a recent older
scan has no review data, the addon can reconstruct leads from complete local lots.
It skips purchases, incomplete data and
unknown sellers if seller exclusions apply.

### Market reset

A reset buys every listing below the target so your relist can be the cheapest. An ordinary
resale needs evidence of demand. With too little sales history, a reset can still qualify for
one unit even if no sale has been measured. A reliable sample with zero demand rules it out.
This difference can produce many speculative resets for gear with rare endings.

**Profit** assumes every unit sells. **Expected** takes the chance of a sale and the loss on
failure into account. A `~` marks an estimate from other gear endings or similarly priced gear.
The coverage count shows how many deals had a usable estimate. Expected excludes the rest.
**Minimum Sure** and **Hide resales with limited data** narrow **All** while the
dedicated **Market reset** list keeps the full set.

### Sure: how sure a resale is to pay back

`Market.confidence`, shown as **Sure** on the Deals page (`Deals.sure`, live: it ages with the
data). A number from 0 to 100%: the chance that real buyers take a lot listed at its Sells at price
within 2 days (`M.SURE_HOURS`), discounted for speculation and old data.

| Part | What it is |
| --- | --- |
| n | Units seen bought at 95% of the price or more, in h hours of lot-tracked scans (decayed). |
| real | Real-buyer share: `(sure + lots / 2) / (sure + lots)`, from the sales at the price only (like n). A lot bought in part is a sure purchase; a lot that vanished whole may be another reseller (or a repost) and counts half. |
| trust | Own results of the item: stock that did not sell lowers it (`Deals.trust`). |
| m | Units per purchase at the price (sale log: units / buys, at least 1). Four units bought at once are one buyer. |
| ahead | Units listed below the price at the last scan (`M.listedBelow`): buyers take them first. |
| share | Buyers rivals take by undercutting later: c undercuts an hour (`M.undercutRate`) × the item's median lot (`M.medianLot`) against the units bought an hour, at most half (`M.RIVAL_SHARE`). Many undercuts are the same sellers reposting lower, not new stock. |
| P | `P(B >= ceil((1 + ahead) / m))`, B the purchases in 48 hours: negative binomial of a `Gamma(n·real·trust·(1 − share)/m + 0.1, (h + 24) / 24 days)` rate. A quiet day is assumed until the scans show sales. |
| sweep | `1 - min(1, sweeps / pairs) / 2`: shelves cleared in one go are speculation. Both counts decay with the sales (3-day half-life), so old sweeps fade. A pair is a sweep when its units an hour pass 3 × the median rate of the last 12 pairs (rates, not counts: pairs differ in length). |
| fresh | `0.5 ^ (max(0, age - 6 h) / 48 h)`: sales data loses half its weight every 2 days after 6 hours. |

`Sure = P × sweep × fresh`. A vendor deal is 100% (a merchant pays at once). An item has one Sure
for a price, whatever the quantity (`Deals.sureAt`), on the tooltip, Deals and Selling alike; a
higher price never reads surer than a lower one. A deal's expected money is still weighed on all its
units. The tooltip's
Recommendation ranks the auction house by net × Sure and never recommends it under 10%
(`M.SURE_UNLIKELY`): with no other route it says to hold. Before two full
scans have tracked the item's lots, only the older measure is there: units that disappeared near
the price (`h.flow`), which also counts expired, cancelled and reposted lots. Sure is then reckoned
from those with every unit counted as a whole lot (real = 1/2) and capped at 50%
(`M.FLOW_SURE_MAX`): a disappearance is no purchase seen. Examples (one unit
unless said): no sale seen at the price, 7%; one whole lot vanished in 1.5 hours, about 47%; one lot
bought in part, about 69%; ten sales in a day, about 91% or more. Green from 70%, yellow from 40%,
red below.

### Shopping deal

`Shopping.lua`. An item is added by link, item ID or name. The game turns a name into an item only
for items it has seen, so an unknown name is searched on the auction house: the item of exactly that
name, or the only one containing it.

Shopping evaluates the same listings independently. It takes units within the saved
price range, including both endpoints, up to the requested quantity and budget.
For items and gear it selects one eligible auction by ID. For commodities the
server fills orders from the cheapest stack, so a stack below the minimum stops
the order. A changed multi-unit quote requires a fresh check when a minimum applies.
Its "profit" is the saving against the maximum. Bought units are booked with mode
`shop` and are kept out of Post next bought.

**Import.** Review pasted Forever Flip, Goldwright and Auctionator lists or select a
list in **From Auctionator**. Text fields 9 and 10 hold the minimum and maximum in
gold. The API returns both prices in copper. Forever Flip exports a floor as
`min=5000` for 50 silver and a cap as `max=12500` for 1 gold 25 silver.
The review keeps exact variants, quantities and percentage rules.
Resolve unknown names with **Search**, choose a variant, or enter a missing maximum.
Invalid ranges are skipped. Unsupported filters stay in the review. **Drafts** reopens the
last review this session. Import leaves existing rules and ignored items alone.
The limits are 500 entries and 100,000 bytes of text.

**Ignored sellers.** In Deals or Rivals, choose **Ignore seller** and select a
name. **Settings → Data → Ignored sellers** lists and restores names for this auction
house. Ignoring every known owner excludes the lot when the list is complete.
With mixed or unknown owners the auction house may choose the seller. The list
includes sellers at the same price beyond the scan's 40 retained lots. Commodity
orders stop before the first excluded price. For five minutes Quick Scan hides
an anonymous low known to come only from ignored sellers, even when the browse
groups several gear variants. Exact searches still check for new sellers.
If My Bids identifies an anonymous auction, that owner applies only to the same
active auction ID in this house. Your own units do not count as another seller.
The original prices still count for market history, resale, posting and competition.

**Price context.** While local or shared history is sparse the chart may show up to
14 daily lows from the active Auctionator 359 database. Its labelled median
is a local display value. It never feeds sales estimates, purchase rules or
shared snapshots. Unknown gear variants and neutral houses skip this fallback.

### Disenchant deal

**Deals → Disenchant** looks for gear when the character knows Disenchant
(`C_SpellBook.IsSpellKnown(13262)`). A full scan prices the materials before it
evaluates the gear. If the client loads a piece's details later, the addon checks
the latest available lots for that piece while the scan is fresh.

1. **Expected materials.** The item's quality (green, blue or epic), item level and class (weapon or
   armor) select a row of the **Classic Era disenchanting table**.
   - Green armor gives dust 75% of the time (80% below level 16). Other outcomes
     include essence or a shard. Weapons give essence more often. Green weapons
     of item level 21–30 give Greater Magic Essence when they yield essence.
   - Blue items give one shard, with a 0.5% chance of a Nexus Crystal instead from level 56.
   - Epic items from level 40 yield shards or Nexus Crystals.
2. **Your own disenchants.** When a Disenchant cast starts, the addon records the target item
   and adds the loot to the item's band. After 15 disenchants of a band, their
   results replace the table for it (Settings → Data shows how many bands are learned).
3. **Value.** Each material is priced at its usual auction price after the cut. An essence is worth
   at most what its other form allows. Three lesser make one greater, and a greater splits into
   three lesser. Each material with an expected yield of at least 0.1 units needs a known price.
4. **Deal.** Each lot must meet both minimum profit and minimum return and fit the
   budget. With **Show leads for review** enabled, the cheapest profitable piece
   still appears for review if it misses a limit. A current price check must
   confirm a qualifying deal before the player can buy one piece per click.

The table has not been checked on WoW Forever item by item, so the values are estimates. Bought units
are booked with mode `disenchant` and are kept out of Post next bought.

### Ignored items

An ignored item (Ignore item, kept in `F.db.ignored`) never becomes a deal, a sniper candidate, a bid
candidate or part of Post all.

### Between houses

The faction's own auction house and the neutral one (goblin towns) have separate listings, so an item
can be bought at one and sold at the other. Both directions are planned from your own full scans of
both houses (the buying price seen within a day). A line needs at least 25% return after the selling
house's cut (neutral 15%) and deposit (neutral five times the faction's), and sales of at least one a
day there. Quantity is what that house sells in half a day, less what is already listed. A trip takes
lines by total profit, within the money one deal may use (`spendShare`, per item `itemShare`) and the
free bag slots. **The risk is the buyers:** a neutral house has few, and an unsold auction costs the
larger deposit.

## Money limits

`Deals.lua`, applied to every evaluation:

- **Money one deal may use** (default 80%): a deal may spend at most this share of the gold you
  carry.
- **Money one item may hold** (default 30%): for a resale, the cost of the stock already held of
  that item plus the new purchase may not exceed this share of your gold.

## Live verification

`Deals.lua`. A deal from the full scan is only a lead. Before it can be bought, an exact search
(`C_AuctionHouse.SendSearchQuery`) reads the item's current listings and the deal is evaluated again
with them, using the same rules.

- While the mouse is over a Selling page (My items, My auctions, Undercuts), or over the Deals page with a selected deal that is ready (its check is fresh, `D.FRESH`), the
  sniper and the automatic checks wait (`Deals.holding`): a purchase or a post sent while their
  messages are in flight is often thrown away by the server.
- Buy (and Post) is enabled only while no search waits for its answer and the server is ready: the
  game queues a message behind an unanswered one, and on WoW Forever some are never answered, so a
  purchase sent then would never leave. With no money spent 30 seconds after an item purchase, it
  is reported and the deal is checked again; the wallet is still watched 3 minutes (`T.late`), and
  a purchase the server takes that late is booked then: only when one change of the money equals the
  lot's price exactly and no other purchase is under way. A new purchase, bid or post ends the watch.
- An item purchase is confirmed by the first of: the purchase event, the chat line "You won an
  auction" (hidden from addons on newer clients) or its price leaving the wallet (`PLAYER_MONEY`). A
  purchase the server throws away (`AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED` right after it) is
  reported at once.
- A check is valid for **5 minutes** (`D.FRESH`). After that, Buy requires a new check. Background
  searches and Check all give you 3 seconds (`D.SELECTED_HOLD`) to buy a newly checked or selected
  deal. Hovering over Buy extends the pause. The selected item's own check can still proceed.
- Searches run **one at a time**. Individual clicks take priority over batches. Repeated requests
  for the same key share the search. New searches are limited to 200 starts per rolling minute.
  Minimum spacing is 0.2 seconds for manual and fast checks, 0.4 seconds for new sniper candidates
  and 1 second for ordinary background checks. The server throttle can delay any of them.
- An unanswered step times out after 10 seconds, or 5 seconds for fast checks such as Check all.
  A plain item may retry by name (`Deals.byName`). A later gear version can retry once while
  keeping the rows already read. A dropped search waits 2 seconds before retrying, up to three
  attempts. Total reply time is limited to 30 seconds per search, 12 seconds for bag batches.
  Deliberate pauses between versions do not use that budget.
- Searches reuse item keys learned from owned auctions and browse results. For gear with unknown
  keys, a browse by name lists its versions. The addon searches the relevant versions, merges
  their lots and filters by full name. Only a complete, uncontested browse can establish that
  nobody sells the item. A competing browse during the search or in the preceding 10 seconds
  can make the answer ambiguous. Without browse support the addon tries the sell search.
- **Each version learns its ending.** Gear with a random ending ("of the Owl") has one item-key
  version per ending and level, and a check searched every version of the item: 15 searches and
  more for one deal. The lots of each version searched name its ending (`AH.versionRows`, kept as
  `e` in `F.db.itemKeys`); the next check searches only the versions of its own ending and those
  not known yet. A version whose lots carry several endings teaches nothing.
- **One sweep answers every ending.** A search that went through every version of an item, each
  read to its end, answers the queued checks of the item's other endings from the same lots at once
  (`Deals.shareSweep`). An ending with no lot there keeps its own search: the versions remembered
  may be out of date.
- The throttle check (`IsThrottledMessageSystemReady`) can stay "not ready" for good after a message
  the server never answered. It is watched every frame; after 5 seconds of "not ready" one message
  goes through.
- **Automatic checks** (setting off by default): when nothing else runs, the best deal that has not
  been checked in 5 minutes is checked. The same deal is not retried within 2 minutes. Automatic
  checks pause while the selected deal is freshly checked, to leave you time to click Buy.
- A separate idle check (`D.quickCheck`) periodically removes stale deals using browse prices.
  It becomes due after 2 minutes and yields to [Quick Scan](#quick-scan).

When a check confirms a deal, it is re-added with the live numbers and may raise an
[alert](user-guide.md#alerts). When it no longer holds, the deal is removed.

### Check all

Check all captures the sorted list of distinct keys. Sorting or changing pages afterwards leaves
the batch intact. Only a complete reply for the requested items and auction house can prove absence.

**Price screening** runs on Deals lists of at least 40 distinct keys when the client supports
`SearchForItemKeys`. Each group requests up to 100 distinct auction keys. Numbered gear
endings use their cached item level or the item's known level when available. Oversized
groups split after five extra pages. An unavailable or malformed row with a known ID
leaves the other prices usable. A foreign reply, truncated page set or four seconds
without progress leaves the affected items unresolved.

For commodities, the lowest unit price can rule out individual strategies. A shopping
maximum is inclusive. A stack price cannot establish a unit price for ordinary items. A
missing or expensive gear version goes to a listing check because another level may still
qualify. If a group returns no usable prices with 40 or more offers remaining, or at least
40 offers still need prices at the end, one auction-house browse can recover prices in bulk.
Missing entries in that browse never prove that an item is unavailable.

The button then requests exact listings for unresolved offers and up to 10 leading
survivors. Offers with a positive expected return take priority over unknown or negative
estimates. The summary distinguishes verified offers, price-only results, removals and
unanswered searches. **Price only** retains the earlier quantity and profit estimates.
Selecting one requests exact listings. A price screen alone can never authorize a purchase.

**Shift-click Check all** to request exact verification for the whole list. Smaller lists and
clients without group searches use this mode automatically. Exact mode checks each surviving
offer, including groups where the preliminary reply failed. A complete search for one gear item
can also settle its other endings. Ambiguous versions require live item links. Eligible failed
checks get one retry. A direct player check takes priority and its result supersedes the batch.

## Sniper

`Sniper.lua`, `Deals.snipe`.

### Quick Scan

Quick Scan runs one full browse round, even during the Full Scan cooldown or on a client with
browse support alone. An existing sniper round can finish first. Quick Scan leaves the sniper
setting unchanged.

The addon can request one page ahead while evaluating the current page. Further requests wait
until processing reaches the prefetched page. The server throttle, player searches and trades
still take priority. Opening the game's Buy or Sell page pauses the scan. A displaced browse
restarts without counting the other query's reply as completion. If a page contains unreadable
results, Quick Scan keeps the usable prices and checks its candidates, then reports an incomplete scan.

Deals can show provisional finds immediately. If a gear price could belong to several endings,
only a vendor deal can appear before verification. Once the last page arrives and all rows have
been evaluated, the addon checks up to 200 highest-ranked candidates by exact search. A better
score moves a key up the queue without duplicating it. Buying still requires a fresh exact check.

The scan finishes when candidates, queued searches, active checks and background retries have
cleared. Browsing and verification each have a 3-minute limit, excluding player pauses shown in
the status line. Stopping early keeps the finds already listed.

### Fast sniper (browse rounds)

A browse query with an empty search (`C_AuctionHouse.SendBrowseQuery`) returns every item of the
house with its lowest price and total quantity, page by page; 7718 items took 8.5 seconds over 16
requests on WoW Forever. A key query (`SearchForItemKeys`) returns the same for up to 100 chosen items
in one request.

1. **Round.** A browse round reads every page (`RequestMoreBrowseResults`) and then waits 2.5 seconds
   (`S.PAUSE`).
2. **Pause.** During the pause, the hot items of the last scan (below) and the shopping list are read
   with key queries, 100 per request, one request per second.
3. **Candidates.** Each lowest price is compared with a **threshold**: the highest lowest-price at
   which the item can still hold a deal (`S.threshold`). The threshold is the highest of:
   - the vendor price − the minimum vendor profit;
   - for an item selling 0.5+ units a day at its exit price (usual price, sale cap):
     `(net(exit) − deposit) / (1 + minimum return)`;
   - the shopping list price;
   - for gear, when disenchant deals are on: the disenchant value − the minimum profit.

   With **Sniper ignores equipment** on, weapons and armor are not candidates unless the shopping list
   names them.

   A price at or below the threshold is a candidate, scored by how far below it is. An unchanged
   price is not judged again for 2 minutes (`S.REJUDGE`). A deal verified within 5 minutes
   stays ready unless the price drops.
4. **Exact check.** Between pages, eligible checks get up to 10 seconds before the next page
   takes priority. Checks needing their own browse, including gear, wait for the round to end.
   After 30 seconds between rounds, new checks yield to the next round. The current search can
   finish first.

Gear keys are told apart only by the exact search, so a cheap gear item ID makes every known ending
of that ID a candidate.

Browse results that come while the sniper has no query of its own, such as the player browsing the
game's Buy tab or another addon's search, are judged the same way. All browse rounds process new
rows in 3 ms slices, reduced to 2 ms during input, a single-item check or a trade. Without a
profiler the limit is 300 rows per frame.

### Fallback: the hot list

Without browse queries, the sniper re-reads the hot list one item per second. While evaluating a
scan, Forever Flip scores every item that is *near* a deal (`S.HOT = 150`):

- it has a deal;
- its cheapest lot is below 125% of the vendor price;
- its cheapest lot is below 70% of the usual price, with at least 3 units listed.

The score is a decaying count of how often the item was near a deal (×0.9 per scan), plus a bonus of
5 for a current deal. The 150 best items form the hot list. Items checked less than a minute ago are
skipped.

### Learning from the player's searches

`Deals.learn`. When the player searches an item in the game's Buy tab (`COMMODITY_SEARCH_RESULTS_UPDATED`,
`ITEM_SEARCH_RESULTS_UPDATED` for an item Forever Flip is not searching itself), the listings are
evaluated like an exact check: a deal is added as freshly checked, or a listed deal that no longer
holds is removed. Gear is evaluated for every known ending of the item ID.

## Selling

`Trade.lua`.

- **Price suggestion** (`T.suggest`), from an exact search that stays fresh for 5 minutes:
  - **the price that counts** (`Market.priceLevel`, commodities): listings that sell within an hour
    at the next price are passed over, here, in undercut detection and wherever a fresh check
    values the item; "cheapest" below means this price;
  - **undercut:** one legal step below the cheapest listing of another seller, or `undercutPercent`
    below it (never less than one step);
  - **normal price:** the usual price. It is used when nobody else sells, or when the cheapest
    other seller asks more than `maxPricePercent` × the usual price (200% by default);
  - **fallback** (`T.fallbackPrice`) when nobody else sells and there is no normal price, in this
    order:
    1. the last price the player posted the item at (`F.db.lastPosted`);
    2. auxForever's usual price;
    3. the stock's break-even + 25%;
    4. 1.5 × the vendor price.

    The last two are guesses (`T.GUESSES`) that the posting queues never post;
  - **minimum:** one price step (1 copper on WoW Forever).
- **Floor** (`T.floorFor`), the highest of:
  - the break-even price of the stock plus the selling margin (`sellMinReturn`, 5%): the price
    that returns the real unit cost × 1.05 after the cut (`Market.breakEven`). The real cost is the
    price paid plus the deposits lost on expired and cancelled posts and the cancel fees
    (`Data.addCost`), so reposts never hide a loss;
  - the global minimum-price setting;
  - `minPricePercent` × the usual price.
- **Selling preference.** Close decisions favor the original Deals strategy. A fresh, reliable
  market check can redirect a purchase when its intended sale no longer pays or the alternative
  has a clear advantage. Choosing **AH** or **Vendor** overrides that preference until **Reset**.
- **Posting queues** (`postFirst`)
  - **Post next bought** handles purchased stock directed to the auction house, oldest first.
  - **Post all** also considers other sellable bag items. Both queues respect shopping stock,
    vendor decisions, active transfers and hidden items.
    Disenchant stock needs an explicit auction choice before it can enter a posting queue.
  - Each click either reads a missing price or posts one item. Below the floor, an item is posted at
    the floor (`belowMin = "min"`) or skipped for the session (`"hold"`).
- **Duration** (`T.durationFor`): 2, 8 or 24 hours from the setting. With **Auto**, the expected
  time to sell is worked out, and the shortest duration of at least three times that is taken
  (`T.SAFETY`): within 40 minutes → 2 h; within 2.7 hours → 8 h; else 24 h. The time is the item's
  own: days from purchase to sale per unit sold, once 3 were sold (`stats`). Until then the
  market's: the units ahead of yours (other sellers' at or below your price from a fresh check,
  else all units of the last scan) plus yours, over the units sold per day near the price. Sales
  not measured, measured from one pair of scans only, or older than 3 hours: 24 h. Shorter posts
  cost smaller deposits; an expired post loses its deposit.
- **Posting** uses `PostCommodity` or `PostItem`. Before an item is posted, its deposit per unit is
  read from the game (`CalculateItemDeposit`) and kept for deal evaluation. If the game asks for a
  confirmation (`AUCTION_HOUSE_POST_WARNING`), the next click confirms.
- **Undercut detection:** **Check prices** on My auctions reads each listed item, one search per
  second, and compares your price with the cheapest other seller.
- **Cancel undercut** (`T.undercutList`, `T.cancelNextUndercut`): an undercut auction is offered for
  cancelling only if its repost price (the undercut of the cheapest other seller) still reaches the
  item's floor. Each click cancels one. The deposit and fee a cancel loses are booked once the next
  list of your auctions no longer shows it (or its mail comes); a cancel the server refused or dropped
  books nothing and the auction can be cancelled again. The list of your auctions is refreshed even
  while checks wait in the queue.
- **Anti-undercut** (`T.fightPlan`): every way out of an undercut is valued as expected money.
  Units sold in t hours at or above a price follow a negative binomial: the rate is a
  Gamma(n + 1/2, (h + `M.PRIOR_HOURS`) / 24) belief from n units seen sold in h hours
  (`T.saleChances`), so thin data gives wide chances. A lot behind k units sells
  E[min(max(N − k, 0), qty)] units (`T.expectedSold`); the demand is measured at the lot's own
  price. Deposits come back with a sale; unsold units are worth `T.quote` (at least the vendor
  price). Rivals answer at c per hour = max(own answers in a day / 24, `M.undercutRate`: new lots
  posted below the cheapest between full scans, decayed like the sales in `h.sales.cuts`); a lot
  first in line stays first for (1 − e^(−ct)) / c hours. Options: wait, undercut, buyout, raise (buy
  every lot below the next seller above less a step, at most `M.saleCap`, and post all there),
  vendor.
- **Sales:** when `OWNED_AUCTIONS_UPDATED` marks an auction as sold, the sale is booked once (per
  auction ID) with its real quantity and price. The chat line *A buyer has been found for your
  auction* triggers a refresh.

## Accounting

`Data.lua`, separately for each character:

- **Positions** track outstanding units at **average cost**, the purchase strategy, the planned
  exit price and the purchase time.
- **Sales** take units out of the position at average cost. Profit = money received after the cut
  − cost of those units.
- **Item statistics:** bought, spent, sold, earned, profit, unit-days held, last sale.
- **Sales to a merchant by hand** (`Merchant.watchBuyback`): the buyback list is compared each time
  it changes; a new entry of an item in stock is booked as a vendor sale at the price paid. Sales of
  the Sell to vendor button are booked by it and only matched. Purchases from a merchant are booked
  as their units reach the bags ([Merchant offers](#merchant-offers)).
- **Journal:** buy, post, sell, vendor, expired, cancel and return entries, the latest 500. Daily totals of it
  (`Data.daily`, 60 days) feed Analytics, so a busy week is not cut short by the 500-entry limit.
- **Invoices** (`Mail.record`, `Trade.onInvoice`). Seller invoices are read and booked as soon as the
  mailbox exposes them, before their gold is taken. Buyer, expired and cancelled mails wait for the
  money or items to be taken. Taking them happens through the Take auction mail button, or through
  the game's `TakeInboxMoney`, `AutoLootMailItem` and `TakeInboxItem`, which are hooked. The content
  is snapshotted at `MAIL_INBOX_UPDATE`, so a mail is never read twice.
  - **Seller invoice** (`GetInboxInvoiceInfo`): the sale price, the cut and the units.
    - The units are booked against an open listing of the item if one exists.
    - If no listing of the item was posted through Forever Flip in the last 3 days, the units are
      booked against the stock.
    - Units already booked from the own-auction list are not booked again: both paths reduce the
      same open quantity of the listing.
  - **Buyer invoice** (an item bought on the auction house): a won bid closes the bid; a purchase
    Forever Flip made is only matched (it was booked when bought); any other purchase, through the
    game's Buy tab or another addon, is booked as stock **bought elsewhere** at the price of the
    invoice. Such stock is counted in statistics but never posted by Post next bought.
  - **Expired and cancelled mails** count as failed posts.
  - **Sale rate** per item = sold / (sold + failed), shown after 3 posts.
  - **Cut learning:** cut / sale price above 10% belongs to the neutral house, otherwise to the
    faction house. Each invoice of 10 silver or more moves the scope's learned cut 20% of the way
    towards its ratio.
- **Trust factor** (`Deals.trust`) multiplies the item's sales estimate:
  - if you hold stock of an item and nothing has sold since it was bought: **0.5 after 1 day** and
    **0.25 after 3 days**;
  - with a sale rate below 50%: rate / 0.5, at least 0.25.

  Your own results thus correct the scan estimate.
- **Unknown purchases:** an item purchase with no answer for 30 seconds is recorded as unknown, and
  you settle it on the Journal page. The chat line *You won an auction for X* or the purchase's mail
  settles it automatically when the name and count match, so it is never booked twice.

## Time-of-week pattern

`Market.recordTiming`, `Market.timing`. For items with at least 10 listed units, each scan's usual
price is divided by the item's long-run baseline, an exponential average with weight 0.05. The ratio,
clamped to 0.2–5, is averaged in two independent sets:

- 7 factors, one per weekday;
- 4 factors, one per part of the day: night 0–6, morning 6–12, day 12–18, evening 18–24.

Each factor is a running mean over its last 20 observations. The expected price at a time is
`baseline × day factor × part factor`, so a few weeks of scans are enough. The pattern is reported
once 4 weekdays and 3 parts of the day have data. It gives the current factor, the cheapest and
dearest slot, and the spread between them.

## Market analytics

`Analytics.lua`, built from the saved history of the current auction house and cached per scan:

| List | Rule |
|---|---|
| Below usual | today's cheapest < 95% of the usual price; score = gap × min(units per day, 10) |
| Sells most | units per day near the usual price, highest first |
| Falling / Rising | usual price more than 5% below / above the average of the previous days (up to 5 daily records) |
| Cheap now | time-of-week factor now ≤ 0.93 and at least 0.5 units sold per day |
| Sell now | time-of-week factor now ≥ 1.07, only for items you hold in stock |

Each list shows at most 50 items. Except Sell now, the lists take only items the last full scan listed, and "today's cheapest" only from today's record.

Daily records are kept for **14 days** (`S.DAYS`), only for items that are traded often enough: 10 or
more units listed, or items that were near a deal. Each record holds:

- the lowest price of the day;
- the usual price;
- the units listed;
- the units sold, from lot-by-lot tracking.

The records feed the price history window and the analytics.

**Realm summary** (`A.realm`): the gold of each character is recorded once per day (kept 60 days) on
login, logout and money changes. The Analytics page adds up the characters of the realm, their gold
change over the period and their stock at cost.

## Merchant offers

`Merchant.lua`. When a merchant window opens, every item the merchant sells for gold (no special
currency) is compared with its auction history:

- **exit price:** one step below the lower of the usual price and today's cheapest;
- **profit per unit:** `net(exit) − merchant price − deposit per unit`;
- **quantity:** about one day of measured sales times the item's [trust factor](#accounting), less
  the units already held, limited by the merchant's stock and your [budget](#money-limits).

Only items with measured sales and a positive profit are listed, highest total profit first.

A purchase (**Buy N**) and a sale to the merchant (**Sell all**, **Gear I can't use**) are booked only
once the bags show them (`Merchant.track`, `Merchant.settle`): a purchase books the units that
arrived (the merchant may refuse a call: no room, sold out), a sale the stacks that left their
slot. A purchase waits 10 seconds for its units; a sale stack still in its slot after 2 seconds is
sent again, up to 3 tries. Closing the merchant ends the sales at once, while purchases keep
waiting for their units.

Every merchant price seen is remembered (`F.db.merchantPrices`) as a material price for crafting.

## Crafting

`Crafting.lua`.

1. **Learning.** When a profession window opens (`TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`: at
   once at most every 2 seconds, and half a second after the last event of a burst), every recipe is read through `C_TradeSkillUI.GetRecipeSchematic`: the
   product, units made and required materials. The recipes are saved per character.
2. **Material cost.** Each material costs the cheapest of:
   - its usual auction price (for a material Forever Flip has not seen, the usual price from
     `AuxForeverAPI` if auxForever is installed);
   - the price a merchant asked, or for listed reagents (`Crafting.VENDOR_REAGENTS`) not seen yet
     four times what a merchant pays;
   - making it with a learned recipe, three steps deep, recipes with a long cooldown left out.
3. **Product value.** The higher of:
   - `net(usual price, units) − deposit` on the auction house;
   - the vendor price × units.
4. **Profit** = value − materials, with the product's measured sales per day.

**Buy materials** on Crafting and Levelling uses a separate order for each material.
A material cheaper to make is replaced by its own materials. The addon checks live listings
against the planned quantity, unit price and cost before a click can buy. A commodity also
needs a click to confirm the quote. Changing pages or closing the auction house ends the run.
Saved shopping rules keep their prices and quantities.

## Bids

`Bids.lua`.

1. **Candidates.** During a full scan, auctions of items and gear (not commodities) with a bid, in the
   shortest time band (under 30 minutes), are collected. Each candidate's next bid is the current
   bid plus the increment, or the minimum bid.
2. **Worth** of a unit: the vendor price, or `net(usual price) − deposit` for an item that sells 0.5+
   units a day, whichever is higher.
3. **Selection.** Candidates whose worth exceeds the next bid by at least the minimum resale profit
   are kept, the best 100.
4. **Check.** An exact search reads the item's auctions with a bid (`minBid`) and keeps the most
   profitable one for 60 seconds.
5. **Place bid** calls `PlaceBid(auctionID, minBid)` from a click and records the bid.
6. **Result.**
   - The chat line *You won an auction for X* or the "Auction won" mail books the item as stock: mode
     `vendor` if the vendor pays at least its worth, else `flip`.
   - The "Outbid" mail closes the bid.
   - Bids older than two days are forgotten.

## Sharing scans

Scopes use the same side names as `Engine.SIDES`. Connected realms are normalized to the
player's own realm on import; prices from unrelated realms are rejected.

`Share.lua`.

- **Snapshot.** Every item seen in the player's last full scan, with its usual price, the day's
  cheapest price and the units listed (`S.snapshot`). Exports use the player's own prices and
  daily counts. They omit days observed only by the website or another player.
- **Text form.** `FF1|<scope>|<time>|key,usual,cheapest,units;...`, with numbers in base 36 and the
  separators `%`, `,`, `;`, `|` in item keys escaped as `%XX`. The same text is used for export and
  import. `FF3` adds the daily records `o.cheapest.usual.units.sold`; `FF2` has the same form, but
  its sales were counted before the repost protection, so only its prices are read.
- **Transport.**
  - Addon messages with the prefix `ForeverFlip` (shared by all compatible versions) (`C_ChatInfo.SendAddonMessage`) to GUILD, PARTY,
    RAID or WHISPER.
  - The text is cut into pieces of 240 characters, each sent as `id:part:total:payload`, one every
    second (`S.PACE`, the client's allowance per prefix). A part the client refuses for its throttle is
    sent again; any other refusal ends the transfer. The text of a scan is built once, in slices.
  - At most 5000 parts (`S.MAX_PARTS`): a larger scan is neither announced nor sent. On the realm
    channel one copy is sent at a time.
  - The receiver joins the parts and drops an incomplete scan when no part came for 5 minutes; a
    sender has one scan being received at a time.
- **Acceptance** (`S.merge`):
  - the scope must be a recognized house of the player's realm (or a connected realm):
    `<realm>-Alliance`, `<realm>-Horde`, `<realm>-Neutral` on WoW Forever, or
    `<realm>-Server` when the client has one shared Retail auction house; every item key must be canonical;
  - the scan must be at most 7 days old, and no more than 10 minutes in the future;
  - each scan is merged once (`F.db.sharedSeen`);
  - a scan within 2 minutes of the player's own scan is the same server scan, and is skipped.
- **Merging,** per item:
  1. `h.shared = { at, m, min, n, from }` when newer than the stored one;
  2. the record of that day: the lowest price wins, the usual price and units fill in what is missing,
     and the records stay in day order; a cheapest price or a usual price more than 10 times off the
     usual price known is dropped, and the units sold are capped at 96 times the units listed;
  3. the time-of-week pattern, for items with 10 or more units listed.
- **Overlapping sales.** A daily chart shows the larger of the local and shared counts.
  The addon tracks those counts separately when they overlap. If the site shows three units
  and two local scans each add two units, the displayed count progresses from three to three
  to four. Reimporting the snapshot, rebuilding local history or undoing a rebuild preserves
  the separation. Old mixed records with an unknown local share stay out of exported sales.
- **Usual price** (`Market.usual`): the newer of the player's own scan and the shared one. It is used
  for posting prices, crafting, disenchant values, bids, merchant offers, the sniper threshold,
  tooltips and `ForeverFlipAPI.GetPrice`. Lot tracking and the sales evidence for Sure require
  local scans. See [Demand from Sync](#demand-from-sync) for display estimates.
- **Retention:** history entries known only from shared scans are pruned like the others, 14 days
  after the item was last seen.

## Safety rules

- **No automatic trading.** Every purchase, bid, post, cancel, vendor sale and mail action starts with
  a click or a key binding. Background activity is limited to read-only queries.
- **Buy only on a fresh check.** The Buy button is enabled only for a deal checked in the last 5
  minutes, and the purchase uses the lots from that check.
- **Commodity quotes are compared.** If the server's quote is higher than the checked cost, the
  purchase is cancelled.
- **Stale quotes are refreshed.** A quote older than 25 seconds, or with less than 2 seconds left
  (`GetQuoteDurationRemaining`), is cancelled and asked again in the same click instead of being
  confirmed.
- **Requests are paced.**
  - Full Scan calls are spaced at least 15 minutes 20 seconds apart.
  - Exact searches run one at a time with at most 200 starts per rolling minute.
  - Sniper browse queries yield to manual requests, trades and the game's throttle.
  - Item data requests use 400 outstanding slots and start up to 100 every 0.1 seconds.
  - Mail actions run every 0.4 seconds.
- **Errors are isolated.** Event and frame handlers run under `xpcall`. An error is reported once
  per distinct message and saved (latest 20), and never repeats every frame.

## Known facts about WoW Forever

These facts were seen in game and the code depends on them:

- The client uses the modern engine: the global `GetItemInfo` is missing, so `C_Item.GetItemInfo`
  is used. Merchant item info is read through `C_MerchantFrame.GetItemInfo` when present.
- An exact-search row for an **item** is a bucket of identical auctions. Its price is per item,
  `quantity` is the number of auctions, and `PlaceBid` buys **one** auction.
- Gear links have an empty suffix field, and one ending is split over several item-key versions.
  The link text carries the full name with the ending.
- `REPLICATE_ITEM_LIST_UPDATE` is not always sent after a full scan request.

Facts other Forever addons recorded on the live server, used since 1.2 (sources in brackets):

- The server pays less than the client's item data says for some items: recipes listed at 2s sell for
  1s 50c, and a wand went from 15s to 1c in a patch (ForeverForge). What a merchant really paid is
  read from the buyback list.
- `SendSellSearchQuery` is never answered (ForeverForge). Gear is searched with a browse by name and
  a `SendSearchQuery` per item-key version.
- The throttle check can stay "not ready" for good after a message the server never answered
  (ForeverForge). After 5 seconds of "not ready" one message goes through.
- A full scan reply can take more than 5 minutes (auxForever). Forever Flip waits up to 10
  minutes, extended to 15 while the list changes. A full scan refused by the account limit is never
  answered (Price Scanner).
- Until mid-November 2026 gear and single items were listed in whole silver only (auxForever,
  ForeverForge); since then the server takes copper on them too: 78,145 of 119,769 gear buyouts in a
  full scan of 8 December had copper. A buyout equal to the starting bid gives "Internal auction error".
- Green weapons of item level 21-30 give Greater Magic Essence, never an astral one (ForeverForge,
  from logged disenchants).
- Hardcore realms are told apart with `C_GameRules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset)`
  (TSM).
- The client may not read an addon's saved data at login (ForeverSell, Forever Auction Master).
- The minimum deposit is 1 silver.
- A full scan on a busy realm returns more than 200 000 auctions.
- A browse of the whole house takes about 8.5 seconds over 16 requests.
- A purchase on a stale commodity quote ends with "Internal auction error".
- Posting durations are 2, 8 and 24 hours.

These are assumptions that have not been confirmed on Forever. The code is built so that it does
not depend on them strictly:

- the 15% cut of a neutral house; the actual cut is learned from invoices;
- a neutral house's deposit, five times a faction's (Advisor, Houses);
- the auction order of a full scan being creation order; lot matching has a second pass by price;
- the Classic disenchanting table; your own disenchants replace it band by band once 15 were seen.
