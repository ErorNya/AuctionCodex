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
