# Scan optimization audit

The audit was run on 19 December 2026.

The audit covers the three user-facing scan paths in `ForeverFlip`.

## Backup

The pre-audit source snapshot is `D:\Projects\ForeverFlip Back\capital-audit-20261219-005639` outside the workspace.
Its `backup-manifest.json` records the source revisions, modified files, and file counts for the
addon, Sync, site, and Studio repositories. The backup was taken before the audit. The later
user-requested local addon installation is recorded separately in the work log and did not alter
the source backup.

## Runtime paths reviewed

| Path | Entry point | Work that must stay complete |
| --- | --- | --- |
| Full Scan | `Scan.start` → `Scan.step` | Every readable replicated row, per-item grouping, lot order, sales history, and deal evaluation |
| Quick Scan | `Sniper.startQuick` → `Sniper.step` | Every browse page, lowest-price rows, candidate thresholds, and exact checks before a buy |
| Check All | `Deals.startBatch` → `Deals.step` | Distinct visible keys, browse precheck, exact recovery for survivors, and retry/timeout state |

All three paths remain incremental. The scan reader, recovery pass, finishing evaluation, browse
row processing, and batch checks use frame budgets. A server request is never replaced by a local
shortcut, and a provisional result is never marked verified.

## Changes applied

- Full Scan reuses the already-read replicate count when creating the list mark. Polling no longer
  performs a second count API call for the same response.
- Full Scan caches a vendor price once per item ID for the duration of a finishing pass. Gear
  endings still receive independent deal evaluation while merchant lookups are reduced.
- Full Scan recovery reuses the link cache from the initial read, so deferred commodity rows make
  one item-link lookup instead of one lookup for every recovered lot.
- Legacy recovery of deferred row indexes is sliced by the same recovery budget as current scans.
  The cursor continues until every legacy row is converted, including when `defer` creates the
  per-item index during an earlier slice.
- Raw scan hashing evaluates four bytes per polynomial step with the same modulo arithmetic and
  output as the byte-wise implementation.
- Quick Scan filters cached gear endings in place. This removes the quadratic shifts caused by
  repeatedly calling `table.remove` while preserving the original ordering of valid endings.
- Quick Scan keeps the resolved item kind in its backlog context and passes it to the market's
  low-price learner. Repeated commodity rows therefore do not re-query item-key metadata.
- Check All retains its bulk browse precheck, bounded survivor queue, and pause rules for player
  input, Selling pages, and the native auction-house frame.
- Selling's two-route `Sells at` cell uses the compact table currency rendering, keeping both
  prices within the fixed column while retaining the full values in the row tooltip.

## Synthetic harness measurements

These are repeatable Lua-harness measurements on the current working tree. They measure CPU time
in the Python harness, not network latency in the game client.

| Scenario | Data | Result |
| --- | --- | --- |
| Full Scan | 20,000 replicated rows across 3,000 items | 0.378 s harness time, 3,000 evaluated items |
| Quick Scan | 1,000 browse rows, 100 rows per page | 0.862 s harness time, 1,000 rows and one complete round |
| Check All, bulk | 277 deals, 30 gear endings | 0.066–0.084 s harness time, 10 exact checks and 1,375 provisional candidates |
| Check All, exact | 277 deals, 16–30 gear endings | 0.850–1.093 s harness time, all eligible checks completed |

The raw-line hash microbenchmark measured 0.115 s for 100,000 lines after the grouped polynomial
update versus 0.137 s for the previous byte-wise loop. Both produced the same digest.

The existing speed suites also verify that large browse replies are processed across frames,
unloaded item data does not cause a second full-row pass, and a Check All batch pauses while the
player is actively selling. The quality checks cover lot order, sales tracking, foreign-language
gear filtering, partial replies, timeouts, and exact verification.

## Verification commands

Run the focused scan and optimization suites.

```text
python tests/test_optimization.py
python tests/test_quick_pipeline.py
python tests/test_scan_recovery.py
python tests/test_scan_reading.py
python tests/test_ah_calls.py
python tests/bench_check_all.py
```

The full regression command remains `python tools/devflow.py test` from the addon repository.
The live client checklist is still required for final confirmation of server response timing,
replicate completeness, and the actual WoW frame budget.

## Verification at audit time

At the time of this audit, the addon suite passed 2,440 tests in 207 modules. The synthetic Check All benchmark
continues to finish the bulk path in about 0.03–0.04 seconds and the exact path in about
0.8–0.95 seconds on this PC. The read-only saved-data audit passes with a 1,005 ms file read,
151 ms login and an 18 ms slowest shared-import frame.

## Stable release verification

The published `v3.6.0` release record reports 2,476 addon tests in 211 modules. The audit
measurements above remain the optimization-specific evidence, while the complete release
evidence is in [release-3.6.0.md](release-3.6.0.md).

The remaining evidence is live-client evidence. The harness does not reproduce the server's
replicate timing, browse throttle, protected-action rules or third-party tab headers.

## Remaining live measurements

The harness cannot measure the live server's replicate wait, browse throttle, item-cache latency,
or protected-action restrictions. Those need one fresh game session with `/ff trace` enabled while
running one Full Scan, one Quick Scan, and one Check All. The trace already records queue, server,
read, evaluation, and batch pause timings without changing the result data.
