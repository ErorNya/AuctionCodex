# Current development status

Updated: 10 December 2026. The latest published stable release is
[Auction Codex 0x34](https://github.com/ErorNya/AuctionCodex/releases/tag/v3.4.0).
Players see 3.4.0 as **0x34**, Sync as **0xAB**. 3.4.0 is on GitHub, CurseForge, Wago and
WoWInterface.

The TOC and `Core/Util.lua` both declare `3.5.0-beta.1`, and so does the Sync helper's `VERSION`
(a release writes all three), shown as **0x35b**: see its [changelog section](../CHANGELOG.md). Work
on `main` after it is under Unreleased there.

The next release will be **0x36b** (3.6.0-beta.1) with Sync **0xADb**. Not released yet: wait for
the maintainer to say so. It ships the rename to Auction Codex and the `AuctionCodexSync.exe` helper.

## Windows of our own (2026-12-12, not yet checked in game)

- The auction house always opens on our window, on the Auction Codex page. Simple mode (the header's
  split-window button) keeps our window on its Buy tab and opens the small window beside it; Expert
  mode in the small window goes back to the Auction Codex page. The game's own window never shows.
- More in the header lists only other addons' tabs (LibAHTab ones and tabs not named
  AuctionHouseFrame...); it is hidden when no such addon runs.
- The Sell at / Check / Sure / Reset bar is hidden on every page; its code is still there, to delete.
- The merchant has its own window (`UI/UIMerchant.lua`, `UI.merchantWin`): Merchant (goods, ten to a
  page, click buys one, Shift-click a stack), Buyback and Auction Codex tabs, repair and gold in the
  foot. The game's merchant frame is no longer restyled: it stays shown but see-through and shrunk;
  the Game window button gives it back, with a small Auction Codex button over it to come back.
  Every visit opens on ours; closing ours (or Escape) ends the talk with the merchant.
- Still to do: the item tooltip to the model, Settings in three tabs, Analytics overview, the small
  window's rows and post bar in the model's look, animations.

## UI rewrite on one texture kit

The maintainer asked for the whole UI to be rewritten from zero to the concept, with as few
pictures as possible. The look now comes from four files in `Media/`: `Codex-round.tga` (a rounded
fill, sliced by the client with `SetTextureSliceMargins`), `Codex-ring.tga` (its outline),
`Codex-glow.tga` (a soft line) and `Codex-icons.tga` (an 8×8 sheet of 32 px Lucide icons, made by
`tools/icons/render.mjs`, cells listed in `UI/UIIcons.lua`), plus `Logo.tga`. Every surface is a
style in `UITheme.lua`'s `STYLE` table (fill colour, alpha, outline). `tools/make_kit.py` draws the
first three; the 60 old pictures and `tools/make_textures.py` are gone.

Phase 1, done (not yet checked in game): the kit, the theme on it, and the expert window's shell to
the concept: the open group's arrow and the unfilled group row, the summary box with its green dot,
the Simple mode chevron, a coloured dot before every deal status, sort chevrons, the red Sell at
outline. To check in game first: that `SetTextureSliceMargins` keeps the corners round at every
size (a box drawn square means the client ignores it; then the corners need their own pieces).

Next phases, one commit each, every page built on `T.box` and the icon sheet only:

1. The expert window's remaining pieces: the toolbar status box, the insight chart's filled area,
   the metrics card and the header's glow line, measured against the concept in game.
2. Deals pages (Resale, Market reset, Bids, To vendor, Between houses) and the Shopping list.
3. Selling, My auctions, Undercuts and Professions.
4. Analytics (Overview, Journal and its eight views) and the Advisor.
5. Settings, the welcome page, simple mode, the Sync window, tooltips and dialogs.

Each phase replaces the page's layout code in `UI/`, keeps its behaviour tests and adds a render test
of the page through `tools/render/render.py`.

### Terminal retheme (12 December 2026; colours in 2d85a67, layout not committed, not checked in game)

The maintainer asked for the addon to take the look of the web model,
`studio/addon/sketches/auction_codex_web.html` (the site's Terminal look). Done in the theme layer:

- The palette in `UITheme.lua` is the model's: greys from #0E0E0E to #222222, lines #2B2B2B and
  #4A4A4A, accent #7775FF / #A5A3FF, green #85CA70, red #FF5A4F, amber #E3A008.
- Cut corners instead of round ones: `Codex-round`/`Codex-ring` cut 7 px at top-left and
  bottom-right; windows use `Codex-frame`, `Codex-frame-ring` (18 px cut, sliced at 20) and
  `Codex-frame-lit`, the two cut edges tinted in the accent. A STYLE entry's fifth field `"frame"`
  picks the window shape.
- `Media/CascadiaMono.ttf` (SIL OFL, `Cascadia-OFL.txt`) for section headings, labels and column
  heads (`T.monoFont`), on Latin clients only, as Inter is.
- The wordmark in Inter SemiBold without the tagline, an accent line fading out at both ends on the
  window's top edge, the violet header run removed; the open menu entry is a violet wash with a
  3 px accent bar; column heads are muted mono on #1E1E1E.

The maintainer then saw that the layout was still the old one, and asked for all of the model's
layout (not committed yet):

- Top bar: a small brand at the left, the game's tabs flat in the header row
  (`T.houseTabsUp`, `T.TABS_X`), the faction badge and the gold at the right; game pages drop 16 px
  (`HOUSE_DROP`).
- The side menu has only the groups, with count badges (`UI.menuBadges`: deals, undercut lots in
  red); a group's pages and a page's views are chip tabs above the page (`UI.chipBar`,
  `UI.layoutChips`, `T.chip`), so the menu no longer scrolls for Analytics' views.
- Deals: four KPI tiles (`T.kpis`: deals, cost, profit, expected), a Sure bar in front of the
  percentage (`UI.paintSureBar`), the detail panel with chart tabs History / Best buy / Best sell
  (the parts of the day from `Market.timing`'s scans) and a stat card beside it (Est./day, Profit,
  Sure, Best time to buy).
- The sidebar summary is a two-column scan card (name left, figure right).
- Footer: Ignore item left; Check price, Cancel, Buy right.

Left for later: column heads in capitals, the primary buttons' gradient, a progress bar in the scan
card. In game check: the game tabs in the header row (their own anchors are moved once), the gold
beside the close button, chip widths, the KPI row at narrow widths, the frame's slicing at 20 px,
and that Cascadia Mono loads.

### Own window and the CSS layers (12 December 2026; not committed, not checked in game)

The maintainer asked for a window of its own, as TSM has, with the game's Buy, Sell and Auctions tabs
kept in the top bar, and for the model's CSS split into layers and drawn as pictures.

- Window (2608eec) sized the game's frame as ours; dragging it did not work in game and its header
  overlapped our tabs. Replaced the same day, see "Standalone window" below.
- Layers (`tools/make_kit.py`): `Codex-window-light` (the two violet glows, the lit top edge, the
  inner top highlight and inner shade, cut to the window), `Codex-hatch` (the 135° hatch, tiled at
  1.3%), `Codex-shadow` (0 20px 60px at 45%), `Codex-btn` and `Codex-btn-primary` (the buttons'
  gradients, untinted, `T.FILL`), `Codex-orb` (a KPI tile's corner glow). `T.box` stacks a window
  as shadow, fill, hatch, light, header sheen, outline, lit corners.

In game check: the hatch tiling (`SetHorizTile`), the shadow not covering other windows, the buttons' fills.

### Standalone window (12 December 2026; not committed, not checked in game)

The maintainer asked for everything to be rewritten for the new UI, starting with a window that is
really ours and moves.

- `UI/UIWindow.lua` (`UI.win`): `AuctionCodexWindow` on UIParent, 1180 × 740 (never bigger than the
  screen), movable and clamped, dragged by its header; the spot is in `settings.windowPos`. The
  header is the model's: emblem, wordmark and tagline; BUY, SELL, AUCTIONS, AUCTION CODEX and MORE
  (other addons' tabs); the house with its dot; the gold; the simple-mode and close buttons (close
  calls `AH.close`, `C_AuctionHouse.CloseAuctionHouse`). `UI.frame` lives in the window's body.
- The game frame stays shown (the client opens it itself; hiding it closes the house). On our pages
  it is alpha 0, scale 0.001, under our window. On Buy, Sell, Auctions or another addon's tab its
  tab is clicked and the frame is drawn in our body (strata HIGH, its own header and our theme's
  pieces on it hidden). Simple mode gives it back as it was. A post-hook on `UpdateUIPanelPositions`
  and its OnShow put it back after the panel manager.
- The game frame keeps our Auction Codex tab (LibAHTab or the fallback) for simple mode; its page is
  an empty frame that opens our window.

In game check: dragging and the spot after a reload; the game frame never visible or clickable on our
pages; Buy, Sell and Auctions in the body (expect an empty strip at the top where the game's header
was); ESC closes the house and the window; the tab widths in Cascadia Mono; More with TSM or
Auctionator. Next: our own Buy, Sell and Auctions panes and each page rebuilt to the model.

### Every page after the model (12 December 2026; not committed, installed, not checked in game)

Sell, Shop, My bids, Auctions, Undercuts, Stats, Journal, Advisor, Analytics and all seven Settings
pages follow `studio/addon/sketches/auction_codex_web.html`: settings are cards (`UI.settingsCard`,
header band, label with a grey line under it, control at the right, `UI.SET_HEAD`/`UI.SET_ROW`),
check boxes are the model's switches (`T.check`). The item tooltip takes the model's colours: the
Auction Codex heading, its rules and the recommendation in coin gold, the section names in info blue;
the game's tooltip frame itself is left alone. The addon keeps its own data and columns.
Still to look at in game: every page at 1080p, the switches' clicks, the tooltip rules' width.

### Scan, chart and tooltip rules (12 December 2026, later; not committed, installed, not checked in game)

- The tooltip's rules are the 10 December ones again: Codex-tooltip-rule.tga, a thin pale-gold line
  fading at both ends, with the heading and section colours of that build.
- The scan looks like the model: the scan button stays violet (Stop scan) and fills from the left as
  the scan runs; a 3 px bar under the scan card shows the same, or the time left to the next full
  scan. The old strip over the window is hidden.
- The chart's History has 24 hours / 7 days / 31 days. Scan keeps two short strings per traded item,
  h.hr (24 hourly prices) and h.mo (31 daily prices), Market.ringPut / rangePrices. Hovering the chart
  shows a line and "when · price".
- The icon sheet is drawn with trilinear filtering, so the small icons keep smooth strokes.
- To check in game (a full restart, a texture was added): the hover tip, the range tabs, the scan
  fill during a full scan, the icons' sharpness.

### Pages closer to the HTML (12 December 2026, evening; not committed, installed, not checked in game)

- Tiles: the model's colour per tile, captions in capitals, a line under each figure (checked/ready,
  share of gold, return, what Expected means; Analytics: spent, auctions, cheapest, Sure).
- Toolbar status: plain soft text at the right, no box. Table headers in capitals (GetText keeps the
  header's own words). Chips carry counts (Deals pages, My list, My bids, My auctions, Undercuts);
  the menu counts the shopping list.
- Chart: PRICE HISTORY / BEST TIME TO BUY / BEST TIME TO SELL as pills, 24 H / 7 D / 31 D; the facts
  beside it open their view on a click.
- Scan card: SCAN and the age, the figures two to a row, the bar, the sniper's line.
- Analytics Overview: where your gold is, earned by item, when things sell (Analytics.results
  saleHours), profit of strategy. The market lists moved to By item, over the own-items table; the old
  results card and profit chart are built but hidden.

### Measured against the HTML (12 December 2026, night; not committed, installed, not checked in game)

The addon window is the model at 0.903 (1304 x 870 -> 1178 x 786); sizes below are the model's
measured in the browser times 0.903.
- Toolbar buttons: 16 px icon 8 before the caption, centred together; Sniper: ON is the plain button in
  a green edge with the icon green and turning (not violet); Stop is the plain one in an amber edge;
  hover turns the edge violet; a disabled button's icon at 42%.
- Menu: a hairline in a 14 px gap before Settings (.navsep).
- Scan card, tiles, the Deals action bar (a card: Ignore item 88, Check price 88, Cancel 62, a
  hairline, Buy 155, all 33 high), the deal columns (63/91/101/101/101/103/151), Sure as "93% ▬",
  the Shopping columns (status at the right), page buttons 8 apart, page gap 10.
- Selling's For sale / Hidden counts are chip counts, not "(n)".
- Analytics overview cards at the model's sizes; "Profit by strategy".
- tools/render: a button's font string takes the button's caption, so icons anchored to it land
  where they do in the game.
- Still different on purpose (the addon's own data and controls): Selling has no Patient column or
  Quick/Patient switch and one price field; Advisor shows Gold and the best buys; Settings keeps its
  seven tabs.

### Selling and Advisor after the HTML (12 December 2026, night; not committed, installed, not checked in game)

- Selling: a Patient column (UI.patientPrice: the 14-day median from Market.marketReference, at
  least a copper over the quick price); the post bar's Sale switch, Quick / Patient
  (settings.saleMode), sets which price is suggested and which column is white; the price is typed
  in three boxes, gold, silver and copper, the suggestion shown in their grey hints (the one price
  box behind them, UI.sellPrice, still holds the price the page works with). Duration and sale
  cells are the model's .cell / .cell.on; Auto names the hours it picks (Auto · 24).
- Advisor's chips count the rows each view had when last open (not the Plan).
- Settings keeps its seven tabs: the model's three could not hold the addon's settings without
  scrolling. Post next and Post all still post at the quick price.

### Last gaps to the HTML (12 December 2026, night; not committed, installed, not checked in game)

- Post next and Post all follow the Sale switch: Patient posts at Trade.patientPrice (the 14-day
  median, at least a copper over the quick price); Trade.clickPrice applies it before the floor.
- Settings has the model's three tabs: Interface (Display, Messages, Sharing, Key bindings), Deals
  and scanning (General, Automation), Tooltip and data (Data). Each tab scrolls its sections
  (UI.SETTING_TABS, UI.SETTING_HEIGHT); an old id (settings:keys) opens its tab at that section
  (UI.settingTabOf, UI.groupOf).
- Advisor's Plan chip counts its actions.

### Header, simple and merchant windows (12 December 2026, late; not committed, not checked in game)

- Header tabs carry the model's icons (cart, tag, gavel; the emblem on Auction Codex) and start at
  246; the wordmark is 19 px. The emblem path in the header tab had lost its backslashes and drew
  a grey square; the coin icons of the Sell page's price boxes had the same fault. Both fixed.
- Deal card: icon 34, name 15, price 21, the change in a tinted pill.
- Simple window rebuilt to the model's .swin: header with emblem, mode and close squares; the
  three tabs as one segmented bar; Full scan and Check all as plain buttons with icons; 7 rows of
  38 with name ×qty, cost and the deal's state (UI.dealStateText); the status line; a 50 px Buy.
  The progress bar and column captions are kept for the tests but drawn transparent.
- Merchant window: section titles with the emblem in violet capitals; Sell all is violet; the tabs
  are anchored right against the window's buttons.
- render.py: `simple` switches mode after the house opens (it opens on the big window now).

## Current priorities

- Check the Auction Codex look in game (it was only run against the simulated client): every window
  and page, the game's auction house window under it (tabs, search bar, lists, buttons), the nav
  selection, the table headers, and with ElvUI or EllesmereUI on. Not yet done: the Sync window's
  layout is the old rows under the new palette, not the concept's label column.
- Check in game what 3.4.0 was released without checking: the shopping list by name and
  Shift-click, Sniper ignores equipment, the data under "EU Normal"; and, before the next release,
  Ignore item ([in-game checks](testing.md#in-game-checklist)).
- Check the Advisor in game: every page fits in English and Ukrainian; Plan's rows lead to their
  pages; the sniper's catch counts after 10 minutes; Rivals fill after Check prices; Warehouse counts
  a bank tab once; Crafting → Queue; the login report; a group rule on My items. The holidays need
  C_Calendar on WoW Forever: not checked.
- Check in game, before the next release: Full scan, Quick scan, Check all, a paused quick scan on
  Selling, and that login and `/reload` no longer freeze.
- Check in game the new work from the ForeverTrading audit ([checks T33–T36](testing.md#in-game-checklist)):
  whether searches tell the time left, mail attachments are read, the merchant reagent estimates and
  the cooldown recipe IDs left out of crafted materials are right. None of this was tried in game.
- Check in game the work from the Goldwright audit ([checks T37–T44](testing.md#in-game-checklist)):
  copper prices, the new gear keys, shopping percent and import, levelling, the chart and order book,
  the buttons and options, the controller and ElvUI/EllesmereUI. None of it was tried in game.
- Check simple mode, the welcome page and Between houses in game (T45, T46), the layout above all:
  they were only drawn by the simulated client. The first Home page was rejected and removed.
- Gear keys now hold the ending's number. Sync and the aggregator are unchanged: the addon maps the
  names they send on import. The game client was 1.60.1.71309 on 8 December 2026.
- `python tools/check_savedata.py` holds the real saved data to rules and time budgets: run it
  after changes to scans, keys or saved data.
- Official prices: a collector outside this repository (`C:\AllProjects\ACX\site`) writes
  Blizzard's hourly data into a `AuctionCodex_Official` addon on the maintainer's PC only. Check in
  game: the prices, the "Blizzard" labels, and Between houses (it needs 12 hours of sales).
- Check the Retail 12.x features that depend on what the client offers in a live client before
  calling Retail supported.
- Reproduce or resolve the earlier report of `That action is currently restricted`
  while posting outside combat; simulated tests alone do not establish a fix.
- The CAMWOW beta records stay apart from the "EU Normal" history.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behavior and full release history.
- [Architecture](architecture.md): current modules, game API boundaries and runtime flow.
- [How it works](how-it-works.md) and the [sales model](analytics-model.md): formulas and business rules.
- [Testing](testing.md): the in-game checks and the automated tests.

Completed development notes and superseded documents are in Git history.

## Where things are

Since 10 December 2026 the Sync helper and the aggregator are their own repository
(`C:\AllProjects\ACX\sync`, to be pushed as ErorNya/AuctionCodexSync). `tools/devflow.py release`
writes the version there, commits and tags it and pushes it before the addon tag; the release workflow
builds the exe from it. The collector and the analytics site are in `C:\AllProjects\ACX\site`.
