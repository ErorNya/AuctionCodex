"""tools/backtest.py: lots read from raw scan lines, the two strategies, and what later scans count
as sold."""

import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "tools"))
import backtest  # noqa: E402


class BacktestTests(unittest.TestCase):
    def test_rows_skip_own_lots_gear_and_bids(self):
        lots = backtest.parse_rows("10,5,500,0,0,2,0,c,\n10,1,90,0,0,2,1,c,\n20,1,0,50,0,2,0,i,\n30,1,900,0,0,2,0,g,Sword")
        self.assertEqual(lots, {"c:10": [(100.0, 5)]})

    def test_resale_sells_under_the_next_lot(self):
        rows = [(50, 2), (100, 10), (110, 10)]
        units, cost, sell = backtest.resale(rows, 0.2, 0.05)
        self.assertEqual((units, cost), (2, 100))
        self.assertAlmostEqual(sell, 99)
        self.assertIsNone(backtest.resale([(100, 5), (101, 5)], 0.2, 0.05), "no gap: nothing")

    def test_reset_buys_everything_under_the_usual_price(self):
        rows = [(50, 2), (60, 2), (100, 10), (110, 10)]
        units, cost, sell = backtest.reset(rows, 0.2, 0.05)
        self.assertEqual(units, 4)
        self.assertEqual(sell, 99)

    def test_units_gone_later_count_as_sold(self):
        first = {"c:10": [(50, 2), (100, 10), (110, 10)]}
        later = {"c:10": [(100, 6), (110, 10)]}
        r = backtest.replay([(0, first), (3600, later)], backtest.resale, 0.2, 0.05, 24)
        self.assertEqual(r["deals"], 1)
        self.assertAlmostEqual(r["left"], 0)
        self.assertAlmostEqual(r["sold"], (99 * 0.95 - 50) * 2)
        none = backtest.replay([(0, first), (3600, first)], backtest.resale, 0.2, 0.05, 24)
        self.assertAlmostEqual(none["sold"], 0)
        self.assertEqual(none["deals"], 2, "each scan buys the same cheap lots")
        self.assertAlmostEqual(none["left"], 200)


if __name__ == "__main__":
    unittest.main()
