# Forever Flip user guide

This guide covers everything you see in game: the auction house tab and its pages, the mailbox,
merchant and profession window, tooltips, alerts, key bindings, settings and slash commands. To learn
how the numbers are calculated, read [How it works](how-it-works.md).

- [The Forever Flip tab](#the-forever-flip-tab)
- [Top bar](#top-bar)
- [Deals pages](#deals-pages) (Deals)
- [Buying](#buying)
- [Shopping list and ignored items](#shopping-list-and-ignored-items)
- [Bids](#bids) (Deals → Bids)
- [Sell my items](#sell-my-items) (Selling → My items)
- [My auctions](#my-auctions) (Selling → My auctions)
- [Statistics by item](#statistics-by-item) (Analytics → By item)
- [Analytics](#analytics) (Analytics → Overview)
- [Crafting](#crafting)
- [Journal and profit](#journal-and-profit) (Analytics → Journal and profit)
- [Price history window](#price-history-window)
- [Settings](#settings)
- [Sharing scans](#sharing-scans)
- [Outside the auction house](#outside-the-auction-house)
- [Key bindings](#key-bindings)
- [Slash commands](#slash-commands)
- [Messages](#messages)
- [Troubleshooting](#troubleshooting)
- [A typical session](#a-typical-session)

---

## Version names

**Forever Flip 0x36 + Sync 0xAD** is release `3.6.0`. The archive is `ForeverFlip-3.6.0.zip`,
the Windows app is `ForeverFlipSync.exe` and both source tags are `v3.6.0`. A **b** marks a beta.
Check the number the game loaded with `/ff diag`.

If you are [upgrading from 0x34](saved-data.md#upgrading-from-0x34), close WoW and Sync, back up
your files, update Sync first if you use it, then replace the addon folder. Start WoW again.
If you see a restart message after `/reload`, the game still has the previous file list.

## The Forever Flip tab

The auction house opens in Forever Flip's own window, dragged by its header and kept where you
leave it. The header holds the house's **Buy**, **Sell** and **Auctions** pages, **Forever Flip**
with the pages below, and **More** for the tabs other addons add (hidden when none do). On the right
are the house, your gold, the Simple mode switch and close. On the first visit, choose a mode or
dismiss the welcome panel to continue in Expert mode. To use the game's own auction window for one
visit, press **Open standard auction** under **Settings → Interface → Opening**; its **Forever Flip**
tab brings you back. **Settings → Interface** also switches every window between **Modern** and
**Classic 3.5** after `/reload`.

The top bar shows scan controls and the current task. The left menu includes the scan summary.
Use the tabs above the table to choose a strategy. Scroll a long table with the wheel.
Shift-click an item to put its link in chat.

| Entry | Tabs |
|---|---|
| **Deals** | All · Resale · Market reset · Bids · To vendor · Between houses · Disenchant · Crafting · Levelling |
| **Shopping list** | My list · My bids · Hidden |
| **Selling** | For sale · Hidden · My auctions · Undercuts |
| **Advisor** | Plan · Stock review · Gathering · Houses · Rivals · Warehouse |
| **Analytics** | Overview · By item · Journal and profit |
| **Settings** | Presets · Deals · Trading · Interface · Tooltips · Alerts · Keys · Sharing · Data · Developer |

Forever Flip remembers the last page you opened, and each entry opens the tab you used last.

- **Sort any table** by clicking a column header. Click it again to reverse the order; an arrow marks
  the column. Names sort A to Z first, numbers largest first, and empty values always go last.
- **Right-click any item row** in any table to open its
[price history](#price-history-window).

At a neutral auction house (Booty Bay, Gadgetzan, Everlook) Forever Flip keeps a separate price
history, because the listings are separate, and counts the 15% cut.

## Simple and expert mode

The first time you open the auction house, the welcome window walks through a short setup before
the auction window shows, in five steps: **Welcome** (what is new), **Look** (Modern or Classic 3.5, simple or expert mode, window size or Pixel Perfect),
**Trading** (one of the five presets), **Limits** (gold per visit and the share one deal may use) and
**Helpers** (sniper, deal banner and sound, prices in tooltips, automatic scan). A preset, limit or
helper applies at once; the mode on **Finish**, and Classic 3.5 after a reload. **Skip setup** keeps
the defaults. After an update the window opens once on what is new. You can switch at any time, and
open the window again from the launcher's **Welcome window** button.

- **Simple mode** puts a compact window beside Forever Flip Buy. It has
  **Full scan**, a progress bar (it fills while the next full scan recharges), and three tabs, **Buy**, **Sell** and **My auctions**, each with one big button. Pick a deal and press
  **Buy**; on **Sell** the prices are read as the tab opens, and each click posts the next item the auction
  house pays more for than a vendor. The game allows one post per press, so to get through a bag
  quickly roll the mouse wheel over that button: one item per notch;
  on **My auctions** each click cancels one undercut auction. **Expert mode** at the bottom switches.
  **Shift-click** an item to search for it in the game's **Buy** tab (while you are typing in chat, it
  puts the link there instead).
- **Expert mode** gives you access to all pages. Set the mode, starting tab and preferred
  page under **Settings → Interface**.

## Between houses

**Deals → Between houses** plans what to buy at your faction's auction house and sell at a neutral
one, or back. The footer shows the route, scan ages and required bag slots. Use
**Other direction** to reverse the route before starting a trip. Scan both houses first,
unless shared data newer than your scans covers them.

1. **Take this trip.** Its items become shopping deals at the house you buy in.
2. There, press **Check prices** and buy the deals.
3. Walk to the other house and post from **Selling**. Until you are there, **Post next** and
   **Post all** leave these items alone.
4. **End the trip** when done. Ending it earlier makes the bought items ordinary stock again.

## Top bar

| Control | What it does |
|---|---|
| **Full scan** | Requests all auctions as soon as the house is ready. The button shows the remaining cooldown between requests. |
| **Sniper: ON / OFF** | Turns the [sniper](#sniper) on or off. |
| **Check all** | Checks prices across the list and verifies leading offers. **Shift-click** for exact checks of every offer. |
| Auction house (bottom bar, beside the money display) | Which auction house is open: **Alliance AH** (blue), **Horde AH** (red) or **Neutral AH, 15% cut** (gold, at Booty Bay, Gadgetzan or Everlook). Each house keeps its own scans, prices and deals; the window title says it too. |
| Status line | Active purchases/posts and single-item checks take precedence over bulk progress. Otherwise it shows the scan (`Reading auctions 12000 / 231000`), batch, last message or deal counts. The sniper's figures are in the summary on the left. |

### Full scan

1. **Request.** A click sends the request immediately when the house is ready. If another query
   is finishing, the request can stay queued for up to 20 seconds. You can cancel it while queued.
2. **Waiting for the server.** The timer now counts time since the request went out. A complete
   reply starts reading immediately. If the server stays silent, the usual timeout is 10 minutes.
3. **Reading auctions and loading items.** The addon reads small batches between frames and
   requests missing item information. Incomplete items keep their last reliable history.
4. **Evaluating items.** Each strategy checks the same listings independently. Sales estimates
   use the changes since the last complete scan.

The server allows **one full scan per 15 minutes per account**. Forever Flip adds 20 seconds
to that interval and extends it after unanswered requests. **Repeat full scans while the auction house is open**
in **Settings → Deals** starts the next eligible scan while the auction house is open. It is off by default.

If another addon (Auctionator, TSM, auxForever, ...) requests a full scan, Forever Flip reads the
result too and says so in the status line.

The last scan and its deals are saved. After a `/reload` or a new login they are shown again until
the next scan, but every deal has to be checked again before you can buy it.

### Check all

**Check all** follows the current table from top to bottom, including rows below the scroll area.
It takes the filter and order at the click, so changing the filter later leaves the running check alone.
On Crafting, **Learned recipes only** limits the check to those recipes, their products and ingredients.
On Levelling, **Route** checks products and ingredients for the plan. **Materials** checks just its
materials. A material that appears several times gets one price check.

With **40 or more distinct offers** on a Deals list, supported clients check prices in groups
of up to 100 auction keys. The addon then checks the actual listings for up to 10 leading
offers and for items whose price it could not establish. A failed group can trigger one broader
browse to recover missing prices.

**Verified** means the live listings still support an offer. **Price only** means the quantity
and profit are estimates from the earlier scan. Select an offer to check live lots before
buying. **Shift-click Check all** for exact verification of the
entire list. Smaller lists and clients without group queries do this automatically.

On other pages, Check all checks shopping entries, bids, bag items, your auctions or crafting
materials and products. Crafting uses those prices for five minutes. Some searches receive no
answer if you are the only seller. The status shows progress and the number left unanswered.

In public Sync, choose **Auction prices → Get 7 day prices [Beta]**. No sign-in is needed.
**7-day prices** and **GitHub** show site and community data separately.
Restart WoW after the first download so it discovers the price addon. Use `/reload` for later
downloads. Sync detects your characters' markets, including the matching neutral auction house.
The [public site download](community.md#site-prices) covers up to seven dates per item.
**Site · 7/30 days** means the site has prices for seven dates in the selected 30-day window.
Choose **7 D** for the last week or **24 H** for hourly prices. Local scans take priority where
the times overlap. An empty stretch means there was no recorded price for those dates.

Hover over the item name for the website quote and its age. The large price is the latest local
scan low when available, otherwise the market median when enough data exists. The preview shows
the first item until you select a row. Forever Flip still checks the live auction house
before it allows a purchase or post. `Sure` is the two-day probability at the proposed sale price and
`Est./day` is the measured unit rate at that price. Thin or approximate histories are labelled in the row
and in the details panel.

### Sniper

Between full scans, the sniper watches the whole auction house:

1. **A round** reads the lowest price of every item on the auction house, page by page. On WoW
   Forever this takes a few seconds. The rounds repeat with a pause of 2.5 seconds.
2. **During the pause,** the items most often near a deal and the items of your shopping list are
   read again, 100 items per request.
3. **A candidate** is an item whose lowest price is low enough to hold a deal: below the vendor
   price, far below the usual price of an item that sells, below the price on your shopping list, or
   below the disenchant value. Each candidate is read with an exact search and evaluated with the
   full deal rules. A deal that holds is listed as **ready** and raises an [alert](#alerts).

The sniper pauses during purchases, posts and manual checks. It skips an unchanged lowest
price for two minutes.

### Quick scan

Quick scan reads the house once, including during the Full scan cooldown. It can fetch the next
page while processing the current one. It checks up to 200 leading candidates against live lots.
A partial scan keeps usable results and reports missing data. With several gear endings, the
cheapest price may belong to another version. A resale needs the exact version check.

To leave weapons and armor out of the sniper and the quick scan, switch on **Sniper ignores
equipment** under **Settings → Deals**. Equipment on your shopping list is still watched.

If the game client does not offer the browse queries the sniper needs, it falls back to re-reading
the 150 items most often near a deal, one per second.

## Deals pages

An item can appear in **every strategy it qualifies for**. Each page shows its own quantity,
cost and profit. Buying uses the strategy on the selected row. For example, buying a vendor deal
leaves a separate shopping order for the same item open.

- **All** shows each item once, using a qualifying alternative if a filter hides the first choice.
- **Market reset** targets the listings below a relist price. With limited sales history the
  strategy may accept a single speculative unit. Ordinary Resale requires evidence of demand.
- **To vendor:** lots priced below what a vendor pays. You buy them and sell them to any merchant.
  Profit is certain as long as the lot is still there and the vendor price is confirmed (a yellow
  `*` marks a vendor price not yet seen at a merchant, see [Vendor safeguards](#limits)). Item data
  prices some items a merchant refuses (a rogue's poisons, Blinding Powder). An item whose own game
  tooltip has no sell price is treated as not bought by merchants. A refusal is also
  learned from your own right-click that the merchant
  answers with "doesn't want that item", or from a stack **Sell to vendor** cannot sell (three
  tries, with the merchant open). From then on the item has no vendor price anywhere and no scan puts
  its deals back, also after a reload; a later sale to any merchant takes the refusal back. `/ff refused` lists what has been learned and `/ff refused clear` forgets it,
  for the rare case of a sale the server was too busy to take.
- **Resale:** lots priced well below the next seller, for items that are measured to sell at the
  resale price. You buy them and post them again on the auction house.
- **Shopping list deals** (with the list itself): lots at or below the price on your [shopping list](#shopping-list-and-ignored-items).
- **Bids:** see [Bids](#bids).

**Disenchant** shows eligible gear for characters who know the profession. Its value comes from
the expected materials. [Between houses](#between-houses) has its own planning page.

**Show leads for review** in **Settings → Deals** adds two types of rows below the qualifying
deals. **No sales** indicates a possible resale based on competing listings while sales data
is still missing. **Below limits** indicates a positive vendor margin that passes the per-unit
minimum but misses your total profit or return. Review rows contribute to the strategy's tab
count. Check all includes the review rows you see. They stay out of profit totals and need
a live check before you can buy. Use **Vendor limits** to inspect your thresholds.

**Settings → Developer** shows the last scan's rejection counts. When no rows are available,
the strategy page explains common exclusions.

### Columns

| Column | Meaning |
|---|---|
| Item | Icon and name. Hover for the game tooltip; right-click for the price history. |
| Qty | Units to buy. |
| Buy at | The price of one unit (the average when the deal buys lots of different prices). Qty × Buy at is the whole cost; the total of the page is in the line under the table. |
| Sells at | The price to sell one unit at: list it at this price (a vendor deal: what a merchant pays for one). For a resale it is worked out from the market: just below the next other seller, at most the usual price and at most what a quarter of the sales seen reached; only as many units are bought as sell in a day at that price, and your own unsold stock of the item lowers the estimate. `*` when no sales were seen yet (the price is then only the asking price), or for a vendor deal when the safety margin is set. |
| Profit | The whole deal's profit: what selling all the units brings after the 5% cut and the deposits, minus what buying them costs. For a shopping deal: the saving against your price. For a disenchant deal: the material value minus the cost. |
| Est./day | For a resale: units per day that disappear near the Sells at price (how popular it is at that price). For other deals: the kind of deal. Hover the header for what it counts. |
| Sure | How sure its Sells at price is: the chance that real buyers take a lot listed at that price within 2 days. It depends on the price alone, not on how many you hold or buy (see Est./day for that), and a higher price is never surer than a lower one. Few sales give a low number even when they came fast; lots that vanished whole (often other resellers), shelves cleared in one go, a rival who undercuts often and old data lower it. Green from 70%, yellow from 40%, red below; vendor deals 100%. Select a deal to see what the number is made of. |
| Status | See below. |

Click a column header to sort by it, and click it again to reverse the order. Use **<** and **>** to
change pages.

### Statuses

| Status | Meaning |
|---|---|
| **ready** (green) | Checked on the auction house in the last 5 minutes. You can buy it. |
| **price only** | Group screening kept the offer. Select it to verify the current listings. |
| **checking...** | The exact search for this item is running now. |
| **queued** | Waiting for its turn to be checked. |
| **check again** | It was checked more than 5 minutes ago. Click it to check it again. |
| **from scan** | Found by the full scan and not checked yet. |
| **old scan** | Found by a scan more than 20 minutes ago. The lots may be gone. |
| **not enough money** (red) | The deal costs more than you carry. |

Unchecked deals remain leads until refreshed or removed. A deal that no longer holds when checked
disappears from the list; buying always requires a fresh check.

### Details of the selected deal

Under the table, the selected deal is explained in one or two sentences:

- For a vendor deal: its return. It is sold to a vendor at once, with no risk.
- For a resale: its return and roughly how many days the units take to sell at the measured rate.
  The sentence also says when the sales data is old.
- For a shopping or disenchant deal: what it is based on.
- When the [time-of-week pattern](how-it-works.md#time-of-week-pattern) of the item is known, it says
  when prices are usually higher, which is the better time to post.

**Ignore item** puts the selected item on the ignore list: it never becomes a deal again until you
remove it on the Shopping list page.

With **Check deals automatically** on (Settings), Forever Flip checks the best unchecked deals
by itself.

## Buying

1. Click a deal. If its price is stale or an item/gear deal is no longer the server's current
   search, Forever Flip prepares it now. Wait for **Buy** to become enabled.
2. Click **Buy** (or press the [Buy key](#key-bindings)).
   - **Stackable goods (commodities)** are bought by quantity. The game first quotes the total price.
     The button reads **Buy (2 clicks)**: the first click asks the price, the same button then
     shows **Confirm** and the total, and the second click buys.
     - If the quoted price is higher than the checked deal, the purchase is cancelled and the deal is
       checked again.
     - If the quote is about to expire when you confirm, Forever Flip asks for a new quote instead,
       because a stale quote fails with an error on WoW Forever. Click **Confirm** again when it
       arrives.
     - Use **Cancel** to drop the quote.
   - **Items and gear** are bought one auction per click, because the server sells one lot per
     purchase. After a purchase the deal is worked out again from the lots its check read, without
     the lot just bought: the next click buys the next lot at once, with no new search, while the
     check is fresh (5 minutes).
   - Selection briefly pauses background searches. Keeping the pointer on **Buy** extends that
     pause and also defers periodic owned-auction refreshes. Hovering restores the selected item's
     search if needed, and the button waits for any already-sent search to finish. Once enabled,
     one click sends the purchase of one item/gear auction. Preparing never buys by itself.
3. When the purchase goes through, the status line shows *Purchase recorded*. The units are added to
   your stock at their real cost and logged in the journal.

If someone was faster, the purchase fails and costs nothing. The deal is checked again.

Units of a vendor deal bought while you hold the item for resale join the resale stock. **Sell
vendor deals** never sells an item whose average cost is above the vendor price.

If the game does not answer within 30 seconds, the purchase is kept as **unknown**. Settle it on the
[Journal](#journal-and-profit) page with **It was bought** or **Not bought**. The chat line *You won
an auction for ...* tells you which one is right; Forever Flip also reads that line and settles the
purchase by itself when it appears.

**Check price** next to Buy runs an exact search for the selected item without buying.

Searching an item yourself in the game's **Buy** tab counts as a check too: if its listings hold a
deal, the deal is listed as **ready** at once.

### Buy first

On **Deals → To vendor**, **Buy first (N)** buys the top row of the table as you have it sorted
now — never a row further down while an upper one can be bought. Sort by Profit, Cost or any other
column first and the button follows that order. The first click checks that deal's lot on the
auction house; then the button reads **Buy next (N left)** and each click buys one lot of the row
now on top. For stackable goods one click asks the price and the next confirms it
(**Confirm**). The next deal is checked while you click, just before its turn: the server sells an
item only right after a search of that same item, so deals cannot all be checked in advance. While
the run goes on, Check all and the sniper wait. A deal that cannot be confirmed after two checks
is skipped. **Stop** ends the run. Sell what you bought at any merchant with **Sell all**.

## Shopping list and ignored items

The **Shopping list** page holds items you want to buy and the most you pay for one.

- **Add an entry:** Shift-click an item (in your bags or a chat link) into the **Item** field, or
  type its name or item ID. A name the game does not know yet is looked up on the auction house; an
  item nobody is selling needs a link or its ID. Enter **Up to, each** and, optionally, a **Quantity**, then click **Add**.
- **What it does:** the full scan, the sniper and your own searches find lots at or below that price.
  They appear under **Shopping list → Deals from the list** and are bought like any other deal.
- **Which deal wins:** if the same item also has a vendor deal or a resale with more profit, that
  deal is shown instead.
- **What you buy:** items bought from the shopping list are for your own use. They are kept out of
  Post next bought.

**Ignore item** next to the Item field puts that item on the ignore list at once.

**Up to, each** also takes a share of the usual price (`80%`), which then follows the market.
**Export** gives the list as one line of text and **Import** reads such a line (Goldwright's lists
too). A few seconds after login a chat line says which items of the list are listed cheap enough.

The table shows each entry's price, quantity, the cheapest price seen today and its status
(**watching** or **for sale now**). **Ignored items** are listed on the same page. Select a row and
click **Remove** to delete an entry or to stop ignoring an item.

## Bids

Items (not stackable goods) can carry a bid. **Deals → Bids** lists auctions found by the last full
scan that end within 2 hours and whose next bid is well below what the item is worth. An item's
worth is its vendor price, or its usual auction price after the cut if it sells.

1. Click a row. The auction is read with an exact search (**Check price**), and the status turns
   **ready** when a bid is still worth placing.
2. Click **Place bid**. Forever Flip bids the minimum the game accepts.
3. If you win, the item arrives by mail. The chat line or the "Auction won" mail books it as stock.
   If you are outbid, the money comes back by mail at once, while the auction still runs.

### My bids

**Shopping list → My bids** lists every bid of yours: those placed here and those placed in the
game's own window. While the auction house is open, Forever Flip reads the game's bids list every
minute (and at once after you are outbid).

| Column | Meaning |
| --- | --- |
| My bid | What you bid. |
| Next bid | The lowest bid the auction house accepts now. |
| Worth | What the item brings you: the vendor price, or its usual price after the cut and deposit. |
| Status | **leading**, **outbid**, **ended** (you led when it was last seen, or the bids list never showed the bid; the mail tells, and a bid the list never showed is forgotten an hour after its auction's latest end), **won** or **lost**. |
| Advice | **bid X**, **buy out X**, **keep**, **let it go** or **not enough money**. |

The advice comes from one rule. A bid that is outbid costs nothing, because the money comes back.
So bidding again pays whenever winning at that price would. The most worth bidding is

    worth - minimum profit,  and at most  worth / (1 + minimum return)

using **Minimum profit** and **Minimum return** from Settings. An outbid bid gets **bid X** while the
next bid is within that, and **let it go** past it. When the auction has hours left (more than
2 hours) and its buyout is within that limit too, the advice is **buy out**. Other bidders have
time to come back, and the buyout ends the auction now.

Select a row to see the numbers, then click **Bid again** or **Buy out**. Won and lost bids stay
listed for two days. Bids without news for two days are closed.

## Sell my items

This page lists the items in your bags that can be sold on the auction house. Bound items are left
out.

| Column | Meaning |
|---|---|
| Qty | Units in the bags. |
| Cost each | What you paid per unit, if it was bought through Forever Flip. |
| Listed | Units you already have on the auction house. |
| Best | Where one unit brings the most, and how much: **Vendor** (a merchant pays at least what the auction house leaves after the cut and the deposits), **AH** (the auction house pays more), **Disenchant** (a character who can disenchant), or *AH: no price yet* when no scan priced the item. It is the same comparison as the item tooltip. |
| Note | Whether the item was bought for resale or as a vendor deal. |

Under the table:

- **For sale (N)** and **Hidden (N)** switch between the items for sale and the items you hid.
- **Hide** takes the selected item out of the list for sale. Post all and Post next bought skip it
  from then on. Use it for items you want to keep, such as consumables, tools or keepsakes.
- In the **Hidden** view, **Return to sale** puts the selected item back. Hidden items that are no
  longer in your bags stay listed there, so you can still return them.

At the bottom:

- **Selecting an item** reads its current listings at once and fills in the quantity.
- **Price each**, **Quantity** and **Duration** fields, and **Post** to create the auction for the
  selected item.
  - The price field accepts `1g 20s 5c`, `20s`, `1.5g` or a bare number of silver.
  - Choose 2, 8 or 24 hours on WoW Forever. Hover **Auto** to see how long the selected
    item will be listed. Auto compares expected deposit losses, allowing a slightly longer
    post when the cost difference is small. It chooses 24 hours without a sales estimate.
- The text above the fields says what buyers paid lately (the middle of the sales seen between full
  scans) and how many units a day sell at the suggested price.
- The small **refresh** button right of the price reads the current listings of the selected item
  again (**Check price**). A price stays fresh for 5 minutes.
- Selling uses the global price floor, maximum-price and stock-protection settings. They apply
  consistently to every item, so there is no per-item Rule window to maintain.
- **Post next bought (N)** handles purchased items directed to the auction house, oldest first.
  N counts the items still in your bags and waiting to be listed.
- **Post all (N)** also handles other sellable bag items. Both queues protect shopping stock,
  items directed to a merchant and active transfers. Disenchant
  purchases require an explicit auction choice before posting.
- **Post AH-worthy (N)** is Post all without the items whose Best is **Vendor**: only what the
  auction house pays more for is posted, and the rest stays in the bags for a merchant. Items with no
  auction price yet are posted (nothing says a vendor pays more).

How the two posting queues work:

- **Each click:** posts all available units of the first ready item across bag stacks, within the
  client's posting limit and global stock-protection settings, at the suggested price, using a fresh local scan
  price immediately when available. Checks of unrelated items do not occupy the connection first.
- **When no item is ready:** the click prepares missing prices as a bulk queue (*Reading the current
  prices of the items to post*). A single-item Check price takes priority over remaining bulk work.
  Click again when a price is ready; the game allows one post per hardware click.
- Opening Selling alone does not start a bag-wide price search. Use Check price, Check all or one
  of the posting queues when you want that work.
- **Below the floor:** the item is posted at the floor, or skipped with **Keep items in the bags
  when the market is below their floor** (Settings).

Selling remembers why you bought a deal. When the returns are close, the original strategy
wins. A fresh price check can favor another option if the original sale stops paying or the
alternative pays substantially more. Choose **AH** or **Vendor** to override the suggestion.
Use **Reset** to return to automatic recommendations.

The **Best** route compares vendor proceeds with auction proceeds at observed market prices.
Raising a suggested post to your minimum profit or global floor does not prove buyers will pay it.
When the market is below that minimum, the tooltip shows market proceeds separately. The
explanation above the posting controls shows three lines; use its scrollbar or mouse wheel to
read the remaining warnings without covering the price and quantity fields.

The **suggested price** is one legal step below the cheapest other seller, or the **Undercut %**
from Settings. Prices go to the copper on WoW Forever, gear too.

- **No other seller,** or the cheapest one asks more than the configured maximum-price share: the
  usual price from the scans is used.
- **Never above what buyers paid:** once sales were seen, the price is at most the price a quarter
  of them reached. Asking prices above that rarely sell.
  Resale on Deals and the tooltip's recommendation use this same price, and each says why.
- **No other seller and no price history** (an item that is never on the auction house), in this
  order:
  1. your last posting price of the item;
  2. auxForever's usual price;
  3. your cost plus 25%;
  4. 1.5 × the vendor price, the game's own default.

  This also happens without waiting for a check when the item was not on the auction house at the
  last full scan (up to 20 minutes old), or when the auction house did not answer the check: on WoW
  Forever a search for an item without any lot gets no answer.

  The last two are guesses: they are shown in yellow and Post next bought / Post all skip them.
  Check the price, change it if needed and press **Post**. Every price you post is remembered for
  the next time.
- **The floor** is the highest of:
  - your break-even price for stock bought through Forever Flip;
  - the global minimum-price setting;
  - the **Never post below** percent of the usual price.
- **A confirmation from the game** (for example, the price is far from the market): the status line
  says so and the next **Post** click confirms.

## My auctions

Your active auctions, with:

| Column | Meaning |
|---|---|
| Qty | Units in the auction. |
| My price | Your unit price. |
| Cheapest other | The cheapest listing of another seller, after a check. |
| Status | **cheapest**, **undercut**, **only yours** (nobody else sells the item), **sold, gold in the mail**, or **no answer** (the check got no answer). |
| Time left | The game's remaining time band. |

Buttons:

- **Check prices** checks your listed items one after another, one search per second. An item a
  full scan of the last 20 minutes saw only as many units of as you have listed is marked **only
  yours** without a search: WoW Forever does not answer a search for an item that nobody else sells.
- **Refresh** reloads your auctions from the server.
- **Cancel auction** cancels the selected auction. The item comes back by mail. **The deposit is
  lost**, and the game may charge more for cancelling. The loss is booked in the journal once the
  cancel is confirmed (the next list of your auctions, about 2 seconds later, or the "Auction
  cancelled" mail), once per auction; a cancel the server refused costs nothing.
- **Cancel undercut (N)** cancels the next undercut auction on each click. It only counts auctions
  whose repost price would still reach the item's floor; an auction that could only be reposted
  below its floor is left alone. Each cancel still costs the deposit. When the items are back from
  the mail, post them again with **Post next bought** or **Post all**.

When an auction is marked sold, the sale is booked once with its real quantity and price. The
profit is calculated against the average cost of your stock. The mail invoice later confirms it
without booking it twice.

## Undercuts (anti-undercut)

When another seller lists your item cheaper than your auction, this page prices every way out and
advises the one that brings the most money. You choose.

Each undercut auction is listed with your price, the cheaper price, the units ahead of yours, and
the advice. Click a row: every option is shown with its numbers, the advice marked with `>`.

| Option | What it does | How it is valued |
|---|---|---|
| **wait** | Keep the auction. | The units of yours expected to sell before it ends, behind the cheaper units and your own cheaper lots of the item, at your price after the cut, with the deposit back; unsold units come back and are worth posting again. |
| **undercut** | Cancel (the deposit is lost, and the game may charge more) and post again one step below the cheaper seller. The item comes back by mail; post it from My items. | The units expected to sell at the new price while yours stays first, and behind the rival's next lot once a rival answers, less what cancelling costs and the new deposit. Not offered below the item's floor. |
| **buy out** | Buy the cheaper units, so yours is the cheapest again, and sell them at your price too. They go on the shopping list and are bought from Shopping list → Deals from the list. | Yours and the bought units sold at your price (rivals may answer here too), less what they cost. Not offered for more than 50 units or more money than one deal may use. |
| **raise** | Buy every other seller's lot below a higher target (the next seller above you less a step, at most the price sales reach), cancel yours and post everything at the target. The lots go on the shopping list; once they are bought, posting again lands just below the next seller. | The units expected to sell at the target in a day, less the lots' cost, what cancelling costs and the new deposit. Offered only when the target is above your price; same limits as buy out. |
| **to a vendor** | Cancel and sell to a merchant (the item joins the merchant's Sell all). | The merchant's price less what cancelling costs. |

The chances come from the item's measured sales at the price of each option: buyers take the
cheapest lots first, and the units sold in a time follow the sales seen in the full scans. With few
sales seen the rate is uncertain, and the chances are kept wide on purpose: four units seen in one
hour do not make a sale "97% sure". A stack can sell in part, and the page says how many units of
it are expected to sell. Without measured sales the chances are unknown: waiting stays the advice
unless a merchant pays more.

**Rivals.** Some sellers answer every undercut. How often the item is undercut between full scans
(new lots posted below the cheapest) and how often you answered it in the last day give the rivals'
answer rate; the page shows it when it is notable. A step down only lasts until the next answer, so
undercutting is worth less on such items, and buying out or raising may be worth more.

- **Answer next (N)** answers the next auction whose advice is to act (undercut or to a vendor), one
  auction per click.
- A **!** after the advice marks a price war: you answered three times in a day, or rivals answer
  every 4 hours or sooner. Each round costs a deposit.
- After each full scan your auctions are checked against it without searches (when the scan names
  the owners), and the chat says how many are worth answering.

## Statistics by item

One row per item you have traded through Forever Flip:

| Column | Meaning |
|---|---|
| Bought | Units bought through Forever Flip. |
| Sold | Units sold (auction house and vendor). |
| Stock | Units bought and not sold yet. **Red** when they have been held for 3 days or more without a sale. |
| Profit | Money received minus the cost of the units sold. `-` while nothing has sold. |
| Days | Average days between buying and selling a unit; only for units bought through Forever Flip. |
| Sell % | Share of your posts that sold, from auction mail (sold against expired and cancelled). Shown after 3 posts. |

`-` means "nothing yet". Each ending of a gear item ("of the Bear", "of the Wolf") has its own row;
hover a row to see its full name.

When your own results for an item are poor, Forever Flip trusts the scan estimate for that item less,
so fewer resale deals are suggested for it:

- **Unsold stock:** half after a day without a sale, a quarter after three days.
- **Low sale rate:** a sale rate below 50% scales the estimate down by the same proportion, no lower
  than a quarter.

## Analytics

**Deals expected** forecasts the current offers. **Earned** measures completed sales during
the selected period. Hover over **Deals expected** here or **Expected** in Deals to see which
estimates count and how much the profitable and losing deals contribute. Click the Analytics
tile to open All deals.

For example, a resale with a 10s profit, a 1s deposit and a 3% chance of selling has an expected
return of **−67c**. The sale contributes 30c on average, while expired auctions cost 97c in
deposits on average. A low chance of selling can make the forecast negative even when a sale
would be profitable. Review rows and deals without an estimate are excluded.

The page answers three questions, for the last 7 or 30 days.

**Did I earn?** The big line on top: **Earned** (green) or **Lost** (red), and how much a day.

**How?** In plain words below it:

- what you spent on purchases, and how many times you sold (and how many of those with a profit);
- what each 1g you spent brought back;
- what is still to sell (at what it cost; shopping-list and disenchant purchases are not counted) and how long items take to sell;
- the gold of all your characters of the realm, when you have more than one;
- the items that earned and lost the most.

**What to do now?** One line, in gold: stock that has not sold for 3 days, a loss, no purchases
yet, or "all good". The bar chart shows each day's profit (green earned, red lost; today on the
right).

**The market** of the current auction house, from the saved scans. Each tab says under the table
what to do with it:

| Tab | Shows |
|---|---|
| Bargains | Items selling today far below their usual price. Click one to check it and buy. |
| Popular | Items bought the most every day: the easiest to resell. |
| Cheaper | Items whose price is dropping: wait before buying, sell yours soon. |
| Dearer | Items whose price is rising: a good time to sell what you hold. |
| Buy now | Items usually cheapest at this time of the week: buy now, sell at the time shown. |
| Sell now | Items you hold that are usually dearest at this time of the week. |

Columns: usual price, cheapest today (the best time of the week on the two time-of-week tabs), change, and how many sell a day. The lists fill in after a
few full scans; price changes need scans on two different days, and the time-of-week tabs scans on
at least four weekdays.

## Crafting

Open each of your own profession windows and let the recipe list finish loading.
Forever Flip saves the recipes automatically for this character. Open **Deals → Crafting** and
hover **?** for the import steps and saved count. Run a full scan for material and product
prices. Switch to **All recipes** to include recipes this character cannot craft yet.

| Column | Meaning |
|---|---|
| Materials | Cost of the materials. Each material costs the cheapest of its usual auction price, a merchant's price and making it with a recipe you have learned. |
| Product | What one craft brings: the usual auction price of the product after the cut and the deposit, or its vendor price, whichever is higher. |
| Profit | Product minus materials. |
| Est./day | Measured sales of the product per day. |
| Sell to | Auction or vendor. |

A merchant's price is the one you saw in a merchant window. Profession supplies sold in any quantity
(threads, vials, flux, dyes) have the game's price built in; other merchant reagents not seen yet are
estimated and marked so. Transmutes and Mooncloth are never
counted as a way to get a material: their cooldown cannot supply a run of crafts.

Item and recipe tooltips warn when the market is flooded (twice the usual units listed), has more
sellers than usual, or fell 15% since the scan before. The warnings come from your own full scans of
the last day.

If a material has no price yet, the row shows `?`: it needs a full scan or a merchant that sells it.
If auxForever is installed, its prices fill in materials Forever Flip has not seen.

Select a learned recipe and enter the number of **Products**. **Buy materials** also opens for
a recipe that loses gold. Hover over a disabled button to see which requirement is missing.

1. Compare what you have in your bags with the **Buy** amount. Change the quantity or turn off
   materials you intend to get elsewhere. Raise **Products** if your bags already cover the plan.
2. Set **Pay up to** to the plan price, **+10%** or **+25%**. Set **Buy order** to plan order,
   cheapest first or dearest first. The window remembers both choices.
3. Check the total against your gold. Click **Buy** for each material. If the quote changes,
   check the new price and quantity. For commodities, review the total and click **Confirm purchase**.
   **Stop** keeps your quantities and switches. The shopping list stays unchanged.

## Levelling a profession

In **Deals → Levelling**, choose the profession, a route (cheapest, balanced or fastest) and a
target skill, then **Plan**. It lists what to craft for each stretch of skill, what to learn on the
way and what the materials cost at today's prices. **Materials** shows what you need.
**Buy materials** opens the same [purchase window](#crafting) for the whole plan.
Crafts are averages. The number in brackets is enough 49 times in 50.
Scan the auction house first.

## Journal and profit

The third-level menu under **Analytics → Journal and profit** offers **All**, **Resale**,
**To vendor** and **Bids**. The selected view is remembered. Won bids have their own view even
when the item can later be sold to a merchant; purchases using different strategies are not
merged into one purchase lot.

- A summary of the last 7 days: money spent, money received, profit of closed sales (from the daily
  totals, so a busy week is not cut short by the 500-entry journal), and stock bought and not sold yet.
- **Unknown purchases**, if any, with **It was bought** and **Not bought** to settle them.
- The latest entries of the journal: purchases, auction sales, vendor sales, posts that came back
  unsold and failed purchases.
- **Export CSV** opens the whole journal as CSV text. Press Ctrl+A, then Ctrl+C, and paste it into a
  spreadsheet. `/ff export` does the same.

The journal keeps the latest 500 entries per character.

## Price history window

Right-click an item in a Forever Flip table, including Deals, to open its price history.
On Crafting and Levelling, right-click a recipe for its product or a material for its own
prices. In Modern, left-click a material in the detail panel to open the shopping list.
An existing entry keeps its settings. New materials open as drafts with a suggested quantity.
Drag the title bar to move the window and order book together.

In both Modern and Classic, the window starts on **30 D**. Choose **7 D** for the past week
or **24 H** for hourly prices. Hours use local time and calendar days use UTC. The market
reference under the title keeps its 14-day window.

Hover over a blue dot for the lowest price or a yellow point for the usual price.
Individual scans also show the scan time and total units listed. The green band marks
the normal price range. Gaps show where observations are missing.

- **Yellow bars** show the usual price for each hour or day.
- **Blue bars** show the lowest price seen in that hour or day.
- **Green bars** below the daily chart show units sold that day.
- **Purple bars** in Modern show Auctionator daily lows when Forever Flip lacks a price.
  Auctionator can fill up to 14 days of gaps.

**Best time to buy** and **Best time to sell** show when the usual price was lowest and highest
in the selected period. If only lows are available, the window compares those and labels the
source. With one price or no variation, it says so.

**Best time to post** is a separate forecast based on recurring price patterns. When your own
scans are sparse, Sync can supply enough history for a preliminary **Site estimate**. Changing
the chart period leaves this forecast unchanged.

The summary below the chart shows the usual price, estimated selling price, estimated units
sold per day and the top of the chart. The sales rate stays daily even in **24 H**. On the
right, click a price in the order book to add all units up to that price to your shopping list.
Close the window with **X**.

## Advisor

The Advisor says what to do next with your money, your stock and your time. It buys, posts and
cancels nothing: it shows where to do it.

- **Plan.** What to do now, the most gold a minute first: buy the deals found, post your items, sell
  junk to a merchant, repost undercut auctions, sell stock that loses value and craft profitable
  products. **Gold**
  is what doing it gains: the profit of a purchase; for posting and losing stock, what the auction
  house pays above a merchant; for junk, what the merchant pays less what it cost. Hover a line to
  see its largest items, click it to go there. **Good day to sell** names items that usually sell dearer at this time of the week. Under them,
  **Best buys for your gold**: the deals with the most expected money per day that your gold covers,
  leaving out items that have lost you money before. The plan opens the relevant page for each action.
  Sniper and price-learning controls are in Settings, where their current values and explanations are
  kept with the other scan and posting rules. On a hardcore realm, the plan also offers the Hardcore
  limits preset.
- **Stock review.** Every unit you bought and still hold, against the market now: where it sells
  (the price My items would post; orange when
  the market is below your minimum), what that brings or loses, the days the market needs to take it,
  and what to do: **Sell now** (below its cost and slow, or nothing sold for 3 days), **To a
  merchant**, **Slow: price lower**, **Wait** or **Hold**. A click on a line opens the item on My
  items. Stock bought from the shopping list or to disenchant is
  not listed.
- **Gathering.** The materials of mining, herbalism, skinning and cloth: price, units the market
  takes a day and the gold a day that is, what you have, and the long price. Under it, your recipes
  made of them against selling the materials.
- **Houses.** Items cheap in one auction house of your realm and selling in another by 20% or more,
  after the cut of the house you sell in. Scan the neutral house of a goblin town too to fill it.
  **Seen** says how old the buy price is; one older than a day is grey and listed last.
- **Rivals.** Sellers who were the cheapest when you checked the price of your items, on which item,
  and how often they were under your last price in the last 7 days (**Watch** from the first time).
  Hover a seller for all their items; click to open the item on My items. One who did it 5 times or more is marked
  **Do not fight**, and My items and Undercuts warn you while that seller is the cheapest.
- **Warehouse.** What all your characters of the realm hold (bags as they change, the bank when it
  opens), and merchants that sell an item a few at a time with what a visit brings. Bound items are left out. A
  deal on an item that has lost you money before says so under the Deals list.

After a login, the first mailbox visit ends with a line on the Forever Flip chat tab: what sold and
came back while you were away.

Crafting no longer uses a separate Advisor queue. Enter the number of **Products** on Crafting and
press **Buy materials** there. Levelling has the same in-place action for the whole plan. Selling
settings apply globally to all items.

If you already have plans from an account-enabled build, remove them one at a time. Right-click
the plan header or an item row and confirm **Remove**. This hides the row locally and survives Sync
refreshes. Right-click a `site` row in Stock review to hide that stale stock entry. These actions do
not delete prices, sales or journal history, and they do not change the plan on the website.

## Settings

In the Modern interface, open **Forever Flip → Settings** and choose a page.

- **Presets** sets the trading profile, resale and vendor thresholds, spending shares and minimum
  profit for alerts. You can edit the eight values individually.
- **Deals** controls scanning, checks, review rows and the strategies and filters used in All.
- **Trading** holds the [per-visit limit and vendor safeguards](#limits), Market reset budgets,
  sale prices and posting options.
- **Interface** controls appearance, opening behaviour and window scale. **Pixel Perfect**
  uses one screen pixel per design pixel when the window fits. It scales down for a smaller
  display. **Manual** retains the last percentage you set. If you tuck the window behind a
  screen edge, right-click its header to bring it back.
- **Tooltips** controls [item details](#item-tooltips) and whether you need to hold Shift.
- **Alerts** controls the [deal banner](#alerts), sounds and messages in the Forever Flip and general chat tabs.
- **Keys** lets you assign [shortcuts](#key-bindings).
- **Sharing** controls [scan sharing](#sharing-scans), export and import.
- **Data** shows learned prices, ignored items and sellers, and reset options.
- **Developer** shows Full scan timings for the queue, server response, reading and evaluation,
  plus the rejection counts. Use **Slow searches** to see what delayed a check. Turn on **DEV**
  to trace clicks, game events and frame timings while reproducing a problem. The trace keeps the
  last 2,000 lines. Turn DEV off afterwards. **Show trace** and **Clear trace** let you review
  and clear the log.

**Keys**

- click the button next to an action, then press the key, with Shift, Ctrl or Alt if you like;
- right-click a button to clear its key, Escape to cancel;
- the keys are saved in the game's own key bindings and also appear in the game's Key Bindings window
  under AddOns;
- keys cannot be changed in combat.

**Common settings on a new profile**

| Setting | Default | Meaning |
|---|---|---|
| Minimum profit of a vendor deal, per unit | 15c | Lots that earn less on each unit are not listed. |
| Minimum profit of a resale | 5s | Smaller resale deals are not listed. Also the minimum profit of disenchant deals and bids. |
| Minimum resale return, % | 35 | Profit divided by cost, for resale deals. |
| Money one deal may use, % | 50 | The share of the gold you carry that one deal may spend. |
| Money one item may hold (stock and new resale), % | 15 | The share of your gold one item may hold, counting stock already bought plus the new resale. |
| Smallest profit with a sound notice | 1s | Smaller deals are listed without an alert. |
| Undercut, % | 0 | How far below the cheapest other seller to post. 0 means one legal price step. |
| Never post below, % | 0 | A floor for every post. 0 turns it off. |
| Ignore sellers above, % | 200 | A cheapest seller above this is ignored, and the item is posted at its usual price. |
| Check deals automatically | off | Checks the best unchecked deals by itself when enabled; saved between logins. |
| Full scan every 15 minutes | off | Starts a full scan whenever the cooldown ends and the auction house is open. |
| Sniper | on | See [Sniper](#sniper). |
| Sound and screen notice | on | See [Alerts](#alerts). |
| Forever Flip lines in item tooltips | on | See [Item tooltips](#item-tooltips). |
| Keep items in the bags when the market is below their floor | off | Off: such items are posted at the floor. On: they are skipped. |
| Learn prices and deals from my own searches | on | Your searches in the game's Buy tab update prices and check deals. |
| Mark deals in the game's Buy tab | on | See [Marks in the Buy tab](#marks-in-the-buy-tab). |
| Disenchant deals | on | Only for a character who knows Disenchant. There is no switch; **Settings → Deals → Strategies in All → Disenchant** decides whether they also show in All. |
| Language | client | English or Ukrainian. Ukrainian clients start in Ukrainian; other clients start in English. Takes effect after `/reload`. |

### Trading presets

New profiles start on **Careful**. Under **Settings → Presets**, **Per deal** limits how much
of your available gold one deal can use. **Per item** includes stock you already hold.

| Preset | Resale return | Resale profit | Vendor per unit | Vendor total | Vendor return | Per deal | Per item | Alert from |
|---|---|---|---|---|---|---|---|---|
| Careful | 35% | 5s | 15c | 10s | 5% | 50% | 15% | 1s |
| Balanced | 20% | 1s | 10c | 1s | 2% | 80% | 30% | 50c |
| Aggressive | 10% | 50c | 5c | 5c | 0% | 95% | 50% | 20c |
| Hardcore | 30% | 2s | 15c | 10s | 5% | 40% | 15% | 1s |
| Vendor hunter | 15% | 75c | 1c | 1c | 0% | 65% | 35% | 15c |

Choosing a preset applies all values immediately. Existing profiles keep their current
limits on upgrade. Changing a trading limit cancels any pending purchase quote. The addon
recalculates recent scan results when possible. A fresh check is required before buying.

Money fields accept `1g 20s 5c`, `20s`, `1.5g` or a bare number of silver. Click **Save** to apply
them. **Save** is off while no box was changed (check boxes and presets are saved at once).

### Limits

Open **Settings → Trading**. **Purchase limits** sets the gold cap for a visit.
**Vendor safeguards** sets the price margin and how many units to leave for others.
To change profit or return thresholds, use [Presets](#trading-presets).

| Setting | Default | Meaning |
|---|---|---|
| Vendor prices of deals count less by this safety margin, % | 0 | A safety margin for vendor deals. The game's Sell Price is what merchants pay (113 of 115 items sold by hand matched it; the other two were worn gear), so it is off. Set it if **Data** lists items a merchant paid less for. A vendor deal on a price with the margin shows a yellow `*`. |
| Gold one auction house visit may spend on deals | 0 | 0 = no limit. Otherwise buying stops for the visit once this much gold was spent. |
| Cheap units of a vendor deal left for other buyers | 0 | The priciest of the cheap units stay listed, so you do not empty the market. |

The **Data** tab lists the vendor prices learned at merchants that differ from the game's data, how many
of your own disenchants were recorded, what you spent this visit, and how often the auction house
throttle got stuck.

## Sharing scans

Each Forever Flip user sees only their own full scans, at most one per 15 minutes. Sharing scans pools
them:

- **More days of history**, and a time-of-week pattern that fills in faster.
- **A fresh usual price** when your own scan is older, or while your scan is on cooldown. Tooltips
  then say who shared it, for example `(5 min ago, shared by Friend)`.

A shared scan carries, for every item seen, its usual price, cheapest price and units listed. It never
creates deals by itself: deals still come from your own scans and live checks.

On the **Settings → Sharing** tab:

| Control | What it does |
|---|---|
| Accept scans from guild and group | On by default. Scans from other Forever Flip users of your realm are added to your history. |
| Send my scans to the guild | Off by default. Each of your full scans is sent to the guild in the background. |
| Send my price history: Guild / Group | Sends your price history once: per item the daily records of the last 7 days (cheapest and usual price, units listed, units seen sold), which hold every full scan of those days, and the prices of your last scan. Sending each scan would not fit: an addon message holds 255 characters and one scan already takes minutes. |
| Player + Send | Sends it to one player (whisper channel; they need Forever Flip and must accept shared scans). |
| Export as text / Import text | The price history as a text you can send anywhere, for example in Discord, and import on another account or by a friend. |
| Keep scans for Forever Flip Sync | On by default. Keeps every full scan auction by auction for the [community sharing](community.md) through GitHub: up to 3 scans (45 minutes) until the helper has uploaded them; uploaded older scans are dropped. The game writes them only at `/reload` or logout, so reload now and then in a long session. A partial answer is not kept. |
| Share with the whole realm | On by default. A hidden chat channel (`ForeverFlipPrices`, never shown in chat): after logging in Forever Flip asks who has a newer scan, one player answers and sends it, and everyone who is behind keeps it. Your new scans are offered the same way. |

The tab also shows the community data the Sync helper wrote, and how many full scans are kept for it.

How a scan is sent and received:

- **Hidden addon messages** carry the scan, not chat lines, one message a second. A scan of a
  thousand items with a week of daily records takes about ten minutes.
- **What is accepted:** scans of your own realm, at most 7 days old, each scan once, and never your
  own scan back. An item whose shared price is more than 10 times off the usual price you know is
  left out.
- **The list of received scans** is on the same tab.

## Outside the auction house

### Buttons, options and bug reports

The add-on compartment (or a minimap button) opens the Forever Flip tab at the auction house, else
the options; the game's **Options → AddOns → Forever Flip** page has the common switches. `/ff bug` gives one block of text to copy into a bug report.
Reading the mailbox ends with one chat line of what it brought.

### Controller and other interfaces

With the game's gamepad interface the price history, welcome and copy windows join the controller's
windows: B closes them, the D-pad scrolls lists past the last row, and A on a number or price box
lets left and right change it (A keeps, B undoes). With ElvUI or EllesmereUI, Forever Flip's own
windows and buttons take their look.

### Saved data that was not read

If the game hands Forever Flip no saved data at login, a window asks what to do. On a first install
press **Continue**. If you used Forever Flip before, the game did not read the file: press **Reload**.
Playing on would replace your history with an empty one at logout.

### Alerts

When a checked deal is available and meets **Settings → Presets → Trade alerts**, the addon
logs it in Forever Flip chat. By default a banner appears at the bottom for four seconds.
Under **Settings → Alerts → Auction notices**, choose a side, top or bottom and a duration
of 2, 4 or 8 seconds. Turn off **Sound and taskbar flash** for a silent banner, or turn off
**Deal banner** for chat only. An item can trigger another alert after ten minutes or when
profit rises by more than 20% over the previous alert.

### Item tooltips

Under **Settings → Tooltips**, choose the lines you want under **Prices and advice** and
**Market and stock**. Turn on **Only while holding Shift** to hide the extra lines until
you press Shift. In 0x36, **Compact tooltip** saves a preference but does not shorten the
tooltip, and **Character tooltip mode** has no effect. Use the individual switches instead.

Item tooltips get a **Forever Flip** block, headed with the auction house its prices belong to
(for example `Forever Flip: Alliance AH`; outside the auction house, your faction's house). Each line
appears only when there is something to show, so items you only hold or could sell to a vendor get
a block too.

The block needs auction scan data of the house from the last 24 hours. Either way of getting them
is enough: a complete **Full scan** in the game, or a scan brought by Forever Flip Sync (optional).
When the newest data are 24 hours old or more, or there are none, the block is replaced by a
warning with their age. Run a Full scan, or Sync and then `/reload`. The addon hides stale prices,
sales estimates and recommendations. An independent **Auctionator median low** can still appear
if available and enabled. Running Sync
counts only when it brings a newer scan of the house. The game's own lines and other addons' lines
stay.

| Line | Meaning |
|---|---|
| **Usual price** (age, shared by) | The typical asking price of the last scan (yours, or a newer shared one) and how old it is. |
| **Cheapest today** (N listed) | The lowest price seen today, and how many units the last scan listed. |
| **Sold per day** … at … | Units measured sold per day between scans, and the median price of the sales seen. Until two scans measured it: *Sales: not measured yet*. |
| **cheapest / dearest time** | When the time-of-week pattern is known. |
| **You hold** | Stock you bought (through Forever Flip, a bid, or elsewhere) and what it cost each. |
| **On sale by you** | Your auctions of the item now, and the lowest price among them. |
| **Deal lots, price each** | What one unit of the lots in the item's current deal costs (the average, and the dearest when it differs). The count and the profit are on the deal's row. |
| **Vendor pays** | What a merchant pays: the game's Sell Price, marked `*` only when the safety margin is set. |
| **Auction house, after the cut and N deposits** | One unit's money from the auction house: the usual (or sale) price after the cut, less the deposits of the posts expected to expire first: (1 − s) / s, s = the chance one post sells (your own share of posts that sold, else from the units sold a day over the post's duration; at most 20). Commodities pay the deposit of a stack of 20, per unit. The deposit is for the duration the item's post would go for (the Duration setting, or Auto's choice for the item). |
| **Disenchant** | The materials' value after the cut, for a character who can disenchant. |
| **Best: …** | Which of these pays the most. |
| **30-day price** | The item's long price (its usual price averaged over about a month) and how far today's usual price is from it, once a week of scans kept it. 30% or more above it, the tooltip warns of a **peak** (buying to resell is riskier, and resales count that); 25% or more below it, a **dip** (cheap to buy, sell without hurry). |

### Marks in the Buy tab

In the game's own Buy tab, rows get a green stripe on the left when their price is low enough to
hold a deal: below the vendor price, far below the usual price of an item that sells, at or below
your shopping list price, or below the disenchant value.

- **List of items:** a row is also marked when the item has a deal now.
- **Auctions of one item and price tiers of a commodity:** each row is judged by its own price.

The marks follow the list as you scroll. An item sold at exactly its vendor price, for example,
gets no mark: there is no profit in it.

### Mailbox

At a mailbox, **Take auction mail (N)** takes everything from auction house mail: gold from sales,
won items, and expired or cancelled items.

- It takes one mail every 0.4 seconds, because faster looting causes errors.
- It skips player mail and any mail with cash on delivery.
- It stops when the mailbox closes, your bags are full or no auction mail is left, and prints a
  summary in chat.

Every auction mail is read for the books as it appears in the mailbox, whether you take it with this
button, with the game's own mailbox or with another mail addon:

- **Sale invoices** give the real sale price and cut. They are booked as soon as the invoice is visible,
  including an item you posted with the game's own Sell tab.
- **Expired and cancelled mails** count against the item's sale rate when their items are taken.
- **Won and outbid mails** settle [bids](#bids) when their money or items are taken.
- **The cut** of each auction house is learned from the invoices.

### Merchant

In Modern, the merchant opens in a window with **Merchant**, **Buyback** and **Forever Flip** tabs.
Use **Game window** to see the game's own merchant window. Click **Forever Flip** to return.

- **Sell to vendor** sells, in one click, everything a merchant
  pays the most for: every bag item whose **Best** on Selling → My items is **Vendor**, and the
  stock bought as vendor deals (never at a loss; those sales are booked in the journal). Left out:
  **Hidden** items, items without an auction price yet, stock bought
  for resale (it goes to the auction house), and items a merchant has been seen to refuse (a
  rogue's poisons) — the tab says how many were left out for that reason.
- **Gear I can't use (N): total** (below it) sells the equipment in your bags your class can never
  wear or wield (a druid's axes, a mage's mail): bound pieces, which never go on the list above, and
  unbound ones the auction house would not pay more for. Cloaks, rings, necks, trinkets and off-hand
  items fit every class and are kept; so are hidden items and stock bought for resale.
- The **Forever Flip** tab lists the same items under **Sell to this merchant**, each with what the
  merchant pays; **Sell all** and **Gear I can't use** sell them.
- Below, **Buy here, sell on the auction house** lists the items this merchant sells for less than
  they fetch on the auction house. Each row shows the item (hover it for its tooltip), **Vendor** (the
  price here) and **AH** (the expected auction price), the profit each after the cut and deposit, the
  measured sales per day, and on the right **Buy N** with the cost of the purchase under it. Four
  rows show at a time, best first; with more offers the title shows which (for example `1-4 / 9`)
  and the mouse wheel over the list scrolls it. **Buy N** purchases the suggested
  quantity (no more than about one day of sales, within your budget and what your bags hold), one
  stack per purchase, so items that do not stack are bought one by one. They are booked as stock for
  resale once they reach your bags: units the merchant did not sell (no room, sold out) are not
  booked.
- While a sale to the merchant runs, **Sell all** and both gear buttons show **Selling...** and wait;
  the chat tells what really sold when it ends.

The merchant's prices are remembered for the [Crafting](#crafting) page.

### Profession window

Opening a profession window saves its recipes for the Crafting page. Nothing is shown in the window
itself.

## Key bindings

Set them on **Settings → Keys** in the Forever Flip tab, or in the game's **Key Bindings**
window under **AddOns → Forever Flip**:

| Binding | Action |
|---|---|
| Buy or confirm the selected deal | Confirms a quoted purchase, otherwise buys the selected deal (or checks it first). |
| Buy the next best deal | Each press moves on: selects the best deal you can afford (and checks it), buys it, confirms a commodity price. |
| Post next bought (then Post all) | One step of Post next bought; when nothing is left, one step of Post all. |
| Cancel the next undercut auction | One step of Cancel undercut. |
| Full scan | Starts a full scan. |

A key press is an action of yours, like a click, so it may buy, post and cancel.

## Slash commands

| Command | Action |
|---|---|
| `/ff`, `/foreverflip` | Version and a short hint. |
| `/ff dump` | How the auction house window is built, frame by frame (sizes, anchors, textures, fonts, colours), in a box to copy: for rebuilding Forever Flip's look. Open it on the Buy tab. |
| `/ff bug` | One block of text to copy into a bug report: the version and game build, the last full scan, changed settings, other addons, recent errors, blocked actions and the newest requests and messages. |
| `/ff probe` | After a full scan, saves item links for work on language-independent gear prices. |
| `/ff diag` | Statistics of the last full scan: auctions total, read, skipped and your own; items; items with a known vendor price; items below vendor price; items still collecting sales data; deals; then how the last 5 full scan requests ended (read, no answer, list kept changing, dropped by the server, closed while waiting) and how many auctions the server had sent. |
| `/ff rescan` | Clears the scan cooldown. Use it when the server did not answer a scan and you do not want to wait 15 minutes. The server may still refuse. |
| `/ff bags` | Lists bag items that are not on the Sell page, with the reason: `bound`, `not_sellable` (the auction house refuses it) or `unknown_kind` (the game has not told what it is yet). Open the auction house first. |
| `/ff refused` | Lists the items a merchant refused (saved; left off **Sell to vendor** and **To vendor**). `/ff refused clear` forgets them, for a sale the server was too busy to take. |
| `/ff export` | Opens the journal as CSV. |
| `/ff log` | Opens Forever Flip's own message window. |
| `/ff trace` | Prints timing statistics, ten slowest searches and the last 20 trace lines. |
| `/ff trace stats` · `/ff trace slow` · `/ff trace N` | Prints timing totals, slow searches or the last `N` trace entries. |
| `/ff trace on` · `/ff trace off` · `/ff trace clear` | Enables/disables diagnostics or erases the stored trace and measurements. |
| `/ff dev` | Toggles detailed developer traces for actions and events; the basic trace remains separate. |
| `/ff stats rollback` | Restores the prior derived sales statistics for the current house, if a rebuild backup exists and is not still rebuilding. |
| `/ff reset` | Opens a confirmation to clear saved addon data while preserving settings. |
| `/ff look` | Prints UI layer/anchor diagnostics for the auction house category button. |
| `/ff lang en`, `/ff lang uk` | Sets the language. Type `/reload` afterwards. |

## Messages

| Message | Meaning |
|---|---|
| A full scan is allowed once per 15 minutes. | Wait for the countdown on the Full scan button. |
| The server sent no full scan in 10 minutes ... | It is busy, or another addon or character of the account used the 15-minute window. Each unanswered call makes the next try wait 5 minutes longer; do not press Full scan sooner. |
| The auction house returned an empty scan. | Try again later. |
| The auction house is busy. | The server is throttling requests. Try again in a moment. |
| Checking the current price first... | Buy was clicked on a deal that is not freshly checked. It is being checked now. |
| The price changed. The deal is checked again. | The quote for a commodity was higher than the checked price. |
| The price offer was about to expire; a new one was asked. | Click Confirm when the new quote arrives. |
| The price offer expired. Press Buy again. | A new quote could not be asked for. |
| The purchase failed (someone was faster). | The lot was sold to someone else. Nothing was spent. |
| No answer from the auction house. Settle the purchase in the Journal. | See [Buying](#buying). |
| The game asks for a confirmation: press Post again. | The game warns about the posting price. |
| No undercut auction worth reposting. | Run **Check prices** on My auctions first, or nothing would be reposted above its floor. |
| Unknown item. | The shopping list needs a link (Shift-click) or the exact name of an item the game has loaded. |
| Bid placed. / Auction won. | See [Bids](#bids). |
| Not enough money. | The deal costs more than you carry. |
| Wait for the current action. | A purchase or post is still running. |
| The spending limit of this auction house visit is reached. | Check **Settings → Trading → Purchase limits** or close and reopen the auction house for a new visit. |
| No deal to buy right now. | The Buy next key found no deal you can afford. |

Errors inside the addon are printed once in chat, as `Forever Flip error: ...`. The latest 20 are
saved in the SavedVariables file (see [Troubleshooting](#troubleshooting)).

## Troubleshooting

- **The auction house is named "EU Normal" instead of a realm:** the WoW Forever client no longer
  gives a realm name, so the house is named after the region and ruleset. Prices saved before under
  "?" or an empty name move there by themselves.

**No deals after a scan.**
- Vendor deals depend on the market at that moment; often there are none.
- Two scans can measure partial purchases; whole lots that disappear need a later scan to rule
  out reposting. Scan count alone never guarantees a profitable offer.
- The Sales data figure counts items with measured observations, including observed zero sales;
  it is not the number of missing-data rejections or the number of resale offers.
- An empty Resale page shows the current spending budget and per-item limit. For example, with
  6s 6c, an 80% spending share allows 4s 84c and a 30% item share allows at most 1s 81c per item
  before existing stock. Sales history can be present while no purchase fits those limits.
- Money gains re-evaluate local scan rows while the five-minute cache is still available. Leads
  still need a fresh live check before buying; this does not launch another full scan.
- `/ff diag` shows how many items are still collecting data.

**The scan never starts, or waits forever.** Another addon may have used the account's
15-minute window. Wait for the countdown, or use `/ff rescan` if the server did not answer.

**Buy stays disabled.** The deal must be **ready** (checked in the last 5 minutes) and no other
search or purchase may be running. Click the deal to check it again.

**Resale estimates look too optimistic.** On a client that reports each auction's time left, sales
are tracked lot by lot, and expired or cancelled auctions are not counted. Otherwise they look like
sales between two scans. Either way, Forever Flip limits each purchase to about one day of sales (two
units while only one pair of scans exists), caps the resale price at what real sales reached, and
lowers its trust when your own stock does not sell. Raise **Minimum resale return** or use the
Careful preset to be more careful.

**Crafting page is empty.** Open your own profession windows, wait for the recipe lists to load and check **?** for the saved count.

**Reporting a bug.** Type `/ff trace` for timing diagnostics and `/ff diag` for scan results.
If you need an extended trace, reproduce the problem with `/ff dev` enabled, then turn it off
again. Diagnostic entries are saved in `ForeverFlipData` and may include item keys, search names
and timestamps; review them before sharing publicly. Type `/reload`, then open
`WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua` and copy the `errors` section into an issue.
The result of `/ff diag` helps too.

## A typical session

1. Open the auction house and start a full scan. If enabled in Settings, automatic scans start when
   the cooldown allows, and the sniper watches the house between scans.
2. Buy the **ready** vendor deals and react to alerts (bind the Buy key to be quick).
3. Check the **Resale** page after a few scans. Buy deals with a good return and a good Est./day.
4. Use **Selling → My items → Post next bought** (or Post all) to list your purchases.
5. Every so often, run **Selling → My auctions → Check prices**, then **Cancel undercut**, and repost
   when the items are back.
6. At a mailbox, **Take auction mail**. At a merchant, **Sell to vendor**.
7. Look at **Analytics** (Overview, and By item for the Sell %) and **Crafting** to see what actually
   makes money, and drop or ignore what does not.

## Background work and click priority

A single-item check goes before the rest of a batch. Clicking a key already
queued promotes the same request; it does not duplicate it. A gear batch can pause between its
unsent versions and resume with the results already read. Purchases and posts have priority in
the status line; click feedback is painted on the next frame.

A request already sent to the auction house must still receive its answer or time out before the
connection can be reused. The same applies to a full scan waiting for its reply. Independent local
processing continues in small slices while the server answers; there are no extra Lua threads.
Purchases, bids, posts and cancels are never replayed automatically after a delay: when the way is
busy, wait for it to clear and press again. The server's throttle and required price/context checks
remain in effect.
