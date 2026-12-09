"""Version names: the addon is 0x34 upwards, Auction Codex Sync 0xAB upwards; numbers underneath."""
import pathlib
import sys
import unittest

from test_addon import run

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'sync'))
import addon_update  # noqa: E402

NAMES = (('3.4.0', '0x34', '0xAB'), ('3.5.0', '0x35', '0xAC'), ('3.4.1', '0x34.1', '0xAB.1'),
         ('4.0.0-beta.2', '0x40b2', '0xAHb2'),
         ('3.5.0-beta.1', '0x35b', '0xACb'), ('9.9.0', '0x99', '0xCO'), ('3.3.0', '3.3.0', '3.3.0'))


class BrandTests(unittest.TestCase):
    def test_names_in_the_helper(self):
        for number, addon, helper in NAMES:
            self.assertEqual((addon_update.brand(number), addon_update.sync_brand(number)), (addon, helper))

    def test_the_addon_names_versions_the_same_way(self):
        for number, addon, _ in NAMES:
            run("assert(AuctionCodex.Util.brand('%s') == '%s')" % (number, addon))


if __name__ == '__main__':
    unittest.main()
