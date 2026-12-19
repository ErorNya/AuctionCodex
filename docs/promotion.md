# Promotion

How Forever Flip reaches players: where it is listed, what is posted with each release, and how
to tell whether it works. The addon sends nothing anywhere; every number here is public.

## Community link

Use the permanent invitation https://discord.gg/4GCQkCXE2S on GitHub, CurseForge, Wago and WoWInterface.

**EN**

[Join the Forever Flip Discord](https://discord.gg/4GCQkCXE2S) for help, auction strategies, shared scans and beta feedback.

**UA**

[Приєднуйся до Discord Forever Flip](https://discord.gg/4GCQkCXE2S), щоб отримати допомогу, обговорити стратегії аукціону, спільні скани й бета-тестування.

## Addon sites (one-time setup, by the maintainer)

Every tagged release uploads to CurseForge, Wago and WoWInterface once the site is set up
(`.github/workflows/release.yml`, the BigWigs packager; CI packages it without uploading on every
push). For each site:

1. Create the project by hand with the description in `.github/catalog/` (`description.md` for
   CurseForge and Wago, `description.bbcode` for WoWInterface; keep both in step with the README), the logo
   (`.github/assets/logo.svg`, `social-preview.png` as the banner) and the screenshots of the shot list below.
2. GitHub → **Settings → Secrets and variables → Actions**:

   | Site        | Secret (token)    | Variable (project ID) | Where to get them                                  |
   |-------------|-------------------|-----------------------|----------------------------------------------------|
   | CurseForge  | `CF_API_KEY`      | `CF_PROJECT_ID`       | authors.curseforge.com → API tokens; the project's About box |
   | Wago        | `WAGO_API_TOKEN`  | `WAGO_PROJECT_ID`     | addons.wago.io → account → API keys; the project URL |
   | WoWInterface| `WOWI_API_TOKEN`  | `WOWI_PROJECT_ID`     | wowinterface.com → Author Portal → API tokens; the addon ID |

Where it stands (19 December 2026): all three projects exist and accepted the stable 3.6.0 upload:
CurseForge [1814511](https://authors.curseforge.com/#/projects/1814511) (`CF_PROJECT_ID`),
WoWInterface 27314 (`WOWI_PROJECT_ID`) and Wago `qGYBxzNg` (`WAGO_PROJECT_ID`). The 3.6.0
workflow uploaded the `Forever Flip 0x36` package to CurseForge, Wago and WoWInterface. WoWInterface
has no Forever game type, so its successful upload is listed under Retail 12.1.5. A refused token shows as `Error fetching game version info`
(CurseForge), `Incorrect api key` (WoWInterface) or `401` (Wago); one refused site stops the
others, so upload them one at a time through the workflow below.

A release reads the project IDs when its tag is pushed. A site set up later gets a future released version
through **Actions → Upload to the addon sites → Run workflow** (`.github/workflows/catalogs.yml`),
which sends the zip from the GitHub release:

```powershell
gh workflow run catalogs.yml -f version=X.Y.Z -f sites="wago"
```

A site without its token or ID is skipped, not failed. The packager maps `## Interface: 16001` to
the *Forever* game version and `120105` to Retail; WoWInterface has no Forever version and gets
the Retail one only.

## With every release

The stable `v3.6.0` release used **Forever Flip 0x36 + Sync 0xAD**. Its GitHub release notes,
bilingual Discord card and download links are already published. The release workflow sent the
Discord card once with HTTP 204. For a future release, preview the card before tagging and use the
commands below only after the new dated changelog section is ready.

```powershell
python tools\promo.py post --version X.Y.Z --channel reddit
python tools\promo.py post --version X.Y.Z --channel discord
python tools\promo.py post --version X.Y.Z --channel telegram
```

The drafts come from the changelog's bold headlines; read and edit before posting by hand. The
Telegram draft frames them in Ukrainian, the headlines stay English until translated.

| Channel | When | Note |
|---------|------|------|
| WoW Forever Discord (addons channel) | every stable release | the Discord draft; one post, no repeats |
| r/woweconomy | major releases only (x.y.0 with a new feature) | the Reddit draft; answer comments the same day |
| Ukrainian WoW Telegram/Discord groups | every stable release | the Telegram draft; the translation is the hook |
| GitHub Discussions → Announcements | every release | the full release notes |
| YouTube/Twitch gold-making creators | once, then on big features | the letter below |

## Letter to creators

> Subject: A free flipping addon for WoW Forever, if it fits a video
>
> Hi! I make Forever Flip, a free and open-source auction-house addon for WoW Forever. Before you
> buy it shows what a flip should earn after the cut, how many sell a day and how likely it sells
> at that price, and it checks the live price before every purchase. Players who run its helper
> share their scans, so prices are there even on a quiet server.
>
> If it suits a gold-making video, I'm glad to answer questions or set up a test with you.
> [Download Forever Flip](https://github.com/ErorNya/ForeverFlip/releases/latest)

Send it personally, one creator at a time, and only to those who cover WoW Forever or flipping.

## Shot list (recorded in game)

Short, without other addons' frames, UI scale 1. In `.github/assets/screenshots/` and the README,
drawn from the 0x36 simulator (`tools/render/render.py`) on 17 December 2026:

- [x] Deals (`deals.png`), Crafting (`professions.png`), Selling → For sale (`selling.png`),
      Settings → Deals (`settings.png`), the Shopping list and the Journal in English and Ukrainian,
      the item tooltip and the Sync helper window.

Still to record (GIFs under 5 MB so GitHub shows them):

1. GIF, 10 s: a scan finishing and the Deals tab filling, sorted by Profit.
2. GIF, 8 s: **Check all** striking out a stale deal, then a buy with the live check.
3. Screenshot: Analytics → By strategy after a week of play.
4. Screenshot: Settings → Sharing with "N players share scans of this house" (after the next
   release).
5. Screenshot: Professions with a profitable recipe on top, and Selling with a Sure above 0%: the
   current ones show mostly losses and 0%, honest but not the best first impression.

GIF 1 goes to the top of the README in place of `deals.png`. The addon sites take the PNGs as
they are.

## Measuring

```powershell
python tools\promo.py metrics
```

Downloads per release (GitHub) and, per auction house, how many players' scans the community
prices rest on. Note them in a line after each post: a post that moved neither number is not
worth repeating. The addon sites show their own download counts once uploads run.
