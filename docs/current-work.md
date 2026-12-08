# Current development status

Updated: 8 December 2026. The latest published stable release is
[ForeverFlip 3.3.0](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.3.0).
The TOC and `Core/Util.lua` both declare `3.3.0`, and so does the Sync helper's `VERSION`
(a release writes all three). Players see 3.4.0 as **0x34**, Sync as **0xAB**.

## Current priorities

- Check 3.4.0 in game (released without these checks): the shopping list by name and Shift-click,
  Sniper ignores equipment, the data under "EU Normal" ([testing](testing.md)).
- Check the Advisor in game: every page fits in English and Ukrainian; Plan's rows lead to their
  pages; the sniper's catch counts after 10 minutes; Rivals fill after Check prices; Warehouse counts
  a bank tab once; Crafting → Queue; the login report; a group rule on My items. The holidays need
  C_Calendar on WoW Forever: not checked.
- Reply to discussions #8 and #9 and close issues #3 and #4 once players confirm.
- Official prices: run `python tools/probe_official.py` with a develop.battle.net client, then
  build the converter from what it saves (third parties report hourly Forever auction data).
- Verify Retail 12.x capability-dependent features in a live client before claiming
  comprehensive compatibility.
- Reproduce or resolve the earlier report of `That action is currently restricted`
  while posting outside combat; simulated tests alone do not establish a fix.
- The CAMWOW beta records stay apart from the "EU Normal" history.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behavior and full release history.
- [Architecture](architecture.md): current modules, game API boundaries and runtime flow.
- [How it works](how-it-works.md): formulas and business rules.
- [Testing](testing.md): the current release's manual checks, and the archived 2.3.0-beta.1 cards
  with their workbook.
- [Release verification](release-3.1.0-validation.md): remaining checks for 3.1.0.

Completed development notes and superseded proposals are available in Git history rather
than maintained as live work status.
