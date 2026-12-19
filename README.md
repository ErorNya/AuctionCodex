<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark.svg" />
    <img alt="Forever Flip — auction house trading assistant for WoW Forever" src=".github/assets/hero-light.svg" width="900" />
  </picture>
</div>

<p align="center">
  <a href="https://github.com/ErorNya/ForeverFlip/releases/latest"><img src="https://img.shields.io/github/v/release/ErorNya/ForeverFlip?display_name=release&label=release&color=f5b52e" alt="Latest release" /></a>
  <a href="https://github.com/ErorNya/ForeverFlip/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/ErorNya/ForeverFlip/ci.yml?branch=main&label=tests" alt="Tests" /></a>
  <a href="https://github.com/ErorNya/ForeverFlip/releases"><img src="https://img.shields.io/github/downloads/ErorNya/ForeverFlip/total?color=2ea44f" alt="Downloads" /></a>
  <a href="https://www.wowhead.com/forever"><img src="https://img.shields.io/badge/WoW-Forever%201.60.1%20%2B%20Retail-8a2be2" alt="WoW Forever 1.60.1 and Retail" /></a>
  <a href="https://www.lua.org/manual/5.1/"><img src="https://img.shields.io/badge/Lua-5.1-000080?logo=lua&logoColor=white" alt="Lua 5.1" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="GNU GPL version 3 only" /></a>
</p>

The current stable release is [Forever Flip 0x36 + Sync 0xAD](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.6.0).
See the [release verification record](docs/release-3.6.0.md) for checksums, CI, public Sync limits,
catalog uploads and the live-client checks that remain open.

<p align="center">
  <a href="https://discord.gg/4GCQkCXE2S"><img src=".github/assets/discord.svg" alt="Join the Forever Flip Discord (EN / UA)" width="900" /></a>
</p>

<h3 align="center">
  Scan the whole auction house, find lots worth flipping, check them live and buy, post and track profit, all from one window.
</h3>

<p align="center">
  <a href="docs/user-guide.md">User guide</a> ·
  <a href="docs/how-it-works.md">How it works</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="https://github.com/ErorNya/ForeverFlip/releases/latest">Download</a>
</p>

> [!IMPORTANT]
> **Forever Flip never trades on its own.** Every purchase, bid, post and cancel starts with your click
> or key press. In the background it only reads the auction house, at the pace the server allows.

> [!CAUTION]
> Download Forever Flip only from the [Releases](https://github.com/ErorNya/ForeverFlip/releases) page
> of this repository. GitHub shows the SHA-256 of every file on the release page; compare it with
> `certutil -hashfile ForeverFlip-<version>.zip SHA256` (Windows) or `sha256sum` (Linux, macOS).
> **Sync 0xAD for 3.6.0 is unsigned.** Windows cannot verify its publisher. Before you run it,
> compare `Get-FileHash .\ForeverFlipSync.exe -Algorithm SHA256` in PowerShell with the
> SHA-256 shown beside the EXE on GitHub.

## Why Forever Flip

- **Choose your interface.** In **Settings → Interface**, select **Modern** or **Classic 3.5**
  and reload to apply the style to all windows. To switch back from Classic, use **Settings → Display**.
- **Compare prices over time.** Price history and the buy and sell timing panels offer 24 hourly
  slots, 7 days or 30 days. Gaps mean no observation. Public Sync adds up to seven daily prices
  per item from the site, including neutral auctions. Your scans can cover a longer period.
- **Free and on its own.** No subscription, no desktop app required, no other addon needed.
- **Tells you what a deal is worth before you buy.** Profit after the auction cut and deposits,
  how many sell a day (**Est./day**) and the chance it sells at your price (**Sure**), learned from
  the sales on your own realm.
- **Checks every deal live.** Nothing can be bought from an old scan: an exact search confirms the
  price first.
- **Gets better with every player.** Scans shared through [Forever Flip Sync](docs/community.md) fill
  in the prices of items you have not seen sell yet; **Settings → Sharing** shows how many players
  share scans of your auction house.
- **Shows what really paid.** **Analytics → Overview → By strategy** books every sale against what it cost.

## Screenshots

The addon windows below show the 0x36 simulator with sample data.

<p align="center">
  <img src=".github/assets/screenshots/deals.png" width="800"
       alt="Deals → Resale: buy price, sell price, profit, sales a day and the chance to sell for each deal" />
  <br /><sub><b>Deals.</b> What each lot costs, what it sells for, the profit after the cut, how many sell a day and how sure the sale is.</sub>
</p>

<table>
  <tr>
    <td width="50%"><img src=".github/assets/screenshots/tooltip.png" alt="Item tooltip with vendor and auction prices, demand and inventory" /><br />
      <sub><b>Tooltip.</b> Vendor and auction prices, sales a day, the two-week trend and what you paid.</sub></td>
    <td width="50%"><img src=".github/assets/screenshots/professions.png" alt="Deals → Crafting with the cost and profit of each recipe" /><br />
      <sub><b>Professions.</b> Each recipe you know: materials against the product, and where to sell it.</sub></td>
  </tr>
  <tr>
    <td><img src=".github/assets/screenshots/selling.png" alt="Selling → For sale: best place to sell each item from the bags" /><br />
      <sub><b>Selling.</b> Auction or vendor for each item in the bags, with price, quantity and duration.</sub></td>
    <td><img src=".github/assets/screenshots/settings.png" alt="Settings → Deals: scanning, strategies in All, resale limits and filters" /><br />
      <sub><b>Settings.</b> When to scan, which strategies show in All and how strict the resale limits are.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src=".github/assets/screenshots/sync-helper.png" width="380" alt="Forever Flip Sync window: game, sharing, updater and community prices" /><br />
      <sub><b>Forever Flip Sync</b> (optional). Community prices, shared scans and automatic updates.</sub></td>
  </tr>
</table>

### Beta preview

Open the [shopping list in Ukrainian](.github/assets/screenshots/shopping-uk.png)
or the [journal in Ukrainian](.github/assets/screenshots/journal-uk.png).

| Shopping list | Journal and profit |
|---|---|
| ![Shopping list with quantity and maximum unit price](.github/assets/screenshots/shopping-en.png) | ![Journal with three sales and profit after costs](.github/assets/screenshots/journal-en.png) |

## Feature highlights

**Finding deals**

- **Auctionator 359:** see local price history while building your own, or review shopping
  lists from **From Auctionator**, pasted exports and `i:ID` rows. Shopping imports keep
  minimum and maximum unit prices. The chart skips the neutral
  house and ambiguous gear. Imported price history stays local and leaves Est./day and Sure unchanged.
- **Ignore seller:** hide offers in Deals, Sniper and Bids when every owner is ignored.
  Restore sellers in Settings. Their prices still count when listing your own goods.
- **Full scans:** every auction of the house, often more than 200 000, read in small portions so
  the game never freezes. One per 15 minutes, optionally automatic while the auction house is open, and scans
  of other addons are read too.
- **Fast sniper:** browse rounds read the lowest price of every item in seconds; hot items and your
  shopping list are re-read 100 at a time; every suspicious price is checked at once. Equipment can
  be left out.
- **Vendor deals:** lots below what a vendor pays. Buy, sell to any merchant, keep the difference,
  with no market risk. The real price a merchant pays is learned from the buyback list, because
  WoW Forever's server pays less than the game's item data for some items.
- **Resale:** lots far below the next seller, for items that really sell at the resale price.
  - Sales are tracked auction by auction.
  - Profit counts the auction cut and the deposit risk.
- **Shopping list:** your items and your price; cheaper lots become deals. Add by Shift-click, name or item ID.
- **Advisor:** what to do next with your gold, stock and time: a ranked plan, stock review, gathering,
  other auction houses, rivals and every character's stock.
- **Disenchant deals** for enchanters.
- **Bids** on auctions about to end.
- **Crafting and Levelling.** Price a recipe or plan, check your bags and choose which materials
  to buy, how many and in what order. Set **Pay up to** before confirming purchases.
- **Live check:** nothing can be bought until an exact search confirms the deal in the last 5 minutes.
- **Alerts:** a sound, a screen message and a green mark in the game's Buy tab.

**Selling**

- **Selling safeguards:** undercut by a step or a percent, global minimum and maximum price limits,
  hold below the minimum when selected, and never post below your break-even.
- **Post next bought / Post all:** all available units across bag stacks, one click per item, at the right price and the selected duration
  (24 hours by default, or **Auto**).
- **Cancel undercut:** cancels undercut auctions one by one, only when the repost still pays.
- **One-click chores:** take all auction mail, sell all vendor deals at a merchant.

**Accounting and analytics**

- **Books from auction mail:** the real sale amounts, the learned cut, and the sale rate of every item.
- **Analytics:**
  - profit per day, return and hit rate;
  - best and worst items;
  - gold and stock of all your characters;
  - market lists and the time-of-week price pattern.
- **History.** Right-click an item to compare hourly prices over 24 hours or daily prices over
  7 or 30 days. Item tooltips show prices and how old they are.
- **Shared scans:** pool full scans with every Forever Flip user of your realm over a hidden channel,
  with your guild, group or friends, or with the whole community through GitHub ([Forever Flip Sync](docs/community.md)); full scans are archived unchanged
  in [Forever Flip community data](https://github.com/ErorNya/ForeverFlip-Data).
- Use **This character / All characters** in Analytics or the Journal to see one character or
  everyone on this realm. The combined Journal is read-only. **Next character** filters it further.
  Today uses local time. Seven and thirty days use UTC daily totals. The CSV includes the owner,
  house and retained interval for each character, up to 500 events each. A purchase can be filtered
  by its house. An invoice without a recorded house stays under **Unknown**.
- Ctrl-click rows to toggle them and Shift-click to select a range in the Journal, Selling or
  Analytics. The footer totals the selected rows without placing orders or changing stock.
- A LibDataBroker display can show wallet gold, deal count and scan age. Click the entry to open
  Forever Flip at the auction house or its options elsewhere.
- **Safety:** a spending limit per visit, cheap lots left for others, and tooltip advice: vendor,
  disenchant or auction house.
- **Comfort:** key bindings (including "buy the next best deal"), Careful / Balanced / Aggressive
  presets, `ForeverFlipAPI` for other addons, English and Ukrainian.

## Installation

**Current stable release: [0x36](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.6.0)**.
See the [changelog](CHANGELOG.md) for what changed in each version.

### Forever Flip 0x36 + Sync 0xAD

The two files share version `3.6.0`. The Windows app is optional.

1. Download the addon ZIP and, if you use it, `ForeverFlipSync.exe` from the same
   [release](https://github.com/ErorNya/ForeverFlip/releases/latest).
2. Exit WoW and quit Sync from the tray. Back up `Interface/AddOns/ForeverFlip` and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder. Keep a copy of your Sync profile too.
3. Update Sync first if you use it. Let Sync install the addon or replace the `ForeverFlip` folder
   under `Interface/AddOns/` with the one from the archive. Start WoW again so it reads the new files.
4. Open the auction house to choose a layout, trading profile and limits. Open each profession
   once to load your recipes. Set shortcuts under **Key Bindings → AddOns → Forever Flip**.

> [!IMPORTANT]
> **Upgrading from 0x34 to 0x36** keeps your journal, stock and price history. Posting limits
> now apply to all items. The craft queue and per-item posting rules are gone. Keep your
> [backup](docs/saved-data.md#upgrading-from-0x34) because 0x34 cannot read the new history layout.
> If you installed while playing, exit the game completely. A `/reload` alone misses the new files.

> [!TIP]
> To update, replace the `ForeverFlip` folder or let the
> [Forever Flip Sync helper](docs/community.md#addon-updates-and-beta-testing) do it: it installs new
> releases by itself, and new betas too if you tick **Beta versions**. Your data lives in
> `WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`; Forever Flip Sync keeps its own settings
> in `%APPDATA%\ForeverFlipSync` or the portable copy's `data` folder.
> [Get seven days of site prices](docs/community.md#site-prices) without signing in.

| Requirement | |
|---|---|
| Game | WoW Forever 1.60.1 (Interface `16001`). Retail 12.0.5 (`120105`) still needs in-game verification. |
| Dependencies | LibStub, [LibAHTab](https://www.curseforge.com/wow/addons/libahtab), CallbackHandler and LibDataBroker are bundled. The optional Windows helper shares the addon's version number. |
| Optional | [auxForever](https://github.com/TylerHampton/aux-forever) prices fill in materials Forever Flip has not seen yet |
| Works next to | Auctionator, TradeSkillMaster and other auction addons |

## Quick start

1. Open the auction house. Choose **Expert mode** in Forever Flip for the full list of strategies.
2. Click **Full scan** and let the progress bar finish. Automatic scans and the sniper can be enabled in Settings.
3. Open **Deals → To vendor** and select a qualifying deal. After a live check shows **ready**,
   click **Buy**. For stackable goods, also click **Confirm purchase** once the game quotes the price.
4. Sell vendor deals, and everything else a merchant pays the most for, at any merchant with
   **Sell to vendor**. Post resale purchases with
   **Selling → For sale → Post next bought**.

**Resale** can show asking prices for review after the first scan. Run **Full scan** again
when the cooldown ends to start measuring sales. Check **To vendor** for positive margins
below your limits. Review rows stay out of purchases, Check all and profit totals.

## Commands and key bindings

| Command | Action |
|---|---|
| `/ff`, `/foreverflip` | Version and a short hint |
| `/ff diag` | Statistics of the last full scan |
| `/ff probe` | After a full scan: save item links for work on language-independent gear prices |
| `/ff rescan` | Allow a full scan right away after the server did not answer |
| `/ff export` | The journal as CSV, ready to copy |
| `/ff trace` | Show the recent trace and slow-operation diagnostics |
| `/ff dev` | Toggle DEV mode (off by default). Open **Settings → Developer** for scan timings, deal diagnostics and trace controls. |
| `/ff lang en` · `/ff lang uk` | Switch the language (after `/reload`) |

The Key Bindings window has five bindings (also set on **Settings → Keys**):

- Buy or confirm the selected deal
- Buy the next best deal (each press: check, buy, confirm)
- Post next bought (then Post all)
- Cancel the next undercut auction
- Full scan

## Documentation

| Document | What is inside |
|---|---|
| [User guide](docs/user-guide.md) | Every page, button, status, setting and message |
| [How it works](docs/how-it-works.md) | Scans, the sniper, sales tracking, deal maths, limits and safety rules |
| [Sales model](docs/analytics-model.md) | What **Sure** and **Est./day** are made of |
| [Architecture](docs/architecture.md) | Modules, load order, events and data flow |
| [Saved data](docs/saved-data.md) | Layout of the `ForeverFlipData` SavedVariables file |
| [Community scans](docs/community.md) | The Forever Flip Sync helper and the community data repository |
| [Promotion](docs/promotion.md) | Addon-site uploads, release posts, the shot list and the public numbers |
| [API](docs/api.md) | `ForeverFlipAPI` for other addons |
| [Testing](docs/testing.md) | The in-game checks and the automated tests (Ukrainian) |

## Questions and answers

### Why do I see mostly Market reset?

A reset can qualify for one speculative unit before there are measured sales. Resale needs
evidence of demand. **To vendor** checks profit per unit, total profit and return separately.
See **Settings → Developer** for the rejection counts. **Settings → Deals** controls review
rows. Check the minimum profit and return under **Settings → Presets → Vendor limits**.
The vendor price margin is under **Settings → Trading → Vendor safeguards**.

### The Buy button stays grey

A deal can be bought only when it is **ready**, checked in the last 5 minutes, while no other search
or purchase runs. Use **Check price** to refresh a listing. Rows marked **no sales** or
**below limits** are for review until they qualify.

### The scan does not start

The server allows one full scan per 15 minutes **per account**, and another addon may have used the
window. Wait for the countdown on the button, or use `/ff rescan` if the server did not answer.

### Is the profit guaranteed?

No. Other players see the same lots, and sales are an estimate. Several safeguards limit the risk:

- each resale buys at most about one day of sales;
- the resale price is capped at what real sales reached;
- items whose stock does not sell, or keeps coming back unsold, are trusted less;
- a purchase that fails because someone was faster costs nothing.

### What has not been confirmed on WoW Forever yet?

These are taken from Classic and checked in a simulated client only:

- the 15% cut of neutral auction houses, which is corrected from your sale invoices;
- the disenchanting table.

The [in-game checklist](docs/testing.md#in-game-checklist) lists what to try.

### Can someone spoil the community prices with a fake scan?

Not easily. Anyone with a GitHub account can share scans, but:

- every scan is sealed by the addon while it reads it, so a scan edited afterwards is refused;
- a scan reaches the community prices only when another player's scan confirms it, and only with the
  items whose prices agree;
- deals always come from your own scans and live checks.

See [Safeguards](docs/community.md#safeguards).

### How do I report a bug?

1. Type `/reload`.
2. Copy the `errors` section of `WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`, plus the
   output of `/ff diag`.
3. Paste both into a [bug report](https://github.com/ErorNya/ForeverFlip/issues/new/choose).

Questions go to [Discussions](https://github.com/ErorNya/ForeverFlip/discussions). A security
problem is reported privately: see the [security policy](SECURITY.md).

## Local development

You need Python 3.12 and [StyLua](https://github.com/JohnnyMorganz/StyLua). The tests run the real
addon code in Lua 5.1 through [lupa](https://github.com/scoder/lupa), against a simulated WoW client
and auction house.

```bash
python -m pip install -r requirements-dev.txt
python tools/devflow.py test          # one process per module; `test <word>` narrows it
stylua --check ForeverFlip
python -m pyflakes tools tests
python tools/build.py
python tools/savedata.py backup       # copy the saved data out of the game (`list`, `restore <name>`)
```

`tools/build.py` checks the TOC and the version, runs the tests, writes `dist/ForeverFlip-<version>.zip`
and prints its SHA-256.

## Community Discord

**EN**

Join the [Forever Flip Discord](https://discord.gg/4GCQkCXE2S) for help, auction strategies, shared scans and beta feedback.

**UA**

Приєднуйся до [Discord Forever Flip](https://discord.gg/4GCQkCXE2S), щоб отримати допомогу, обговорити стратегії аукціону, спільні скани й бета-тестування.

## Contributing

Bug reports, observations of how the WoW Forever server behaves, ideas and pull requests are welcome.

- [Contributing guide](CONTRIBUTING.md): the code style, tests, the local flow and releases.
- [Code of conduct](CODE_OF_CONDUCT.md): how we talk to each other.
- [Security policy](SECURITY.md): how to report a security problem privately.
- [Discussions](https://github.com/ErorNya/ForeverFlip/discussions): questions, ideas and beta
  feedback that is not a bug.

## License

This version of the original addon code uses [GNU GPL version 3 only](LICENSE).
Read [NOTICE.md](NOTICE.md) for the additional permission to use the WoW interfaces and
LibDataBroker, the earlier MIT grants and the separate icon, font and data terms.
If you redistribute a modified version, identify the changes and their dates, preserve
the notices and provide the corresponding source under the GPL. Do not imply endorsement.

The addon embeds LibStub (public domain) and LibAHTab
(MIT, [its licence](ForeverFlip/Libs/LibAHTab/LICENSE)), plus unchanged copies of
[CallbackHandler-1.0](ForeverFlip/Libs/CallbackHandler-1.0/LICENSE.txt) (BSD) and
[LibDataBroker-1.1](ForeverFlip/Libs/LibDataBroker-1.1/NOTICE.txt) (all rights reserved,
embedded per the [author's instructions](https://www.wowace.com/projects/libdatabroker-1-1)).

<sub>World of Warcraft is a trademark of Blizzard Entertainment. Forever Flip is a fan-made addon and
is not affiliated with or endorsed by Blizzard Entertainment.</sub>
