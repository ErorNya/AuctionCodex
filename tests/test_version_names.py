"""Version names: the addon is 0x34 upwards, Forever Flip Sync 0xAB upwards; numbers underneath."""
import importlib.util
import unittest

from test_addon import HERE, run

spec = importlib.util.spec_from_file_location('version_names', HERE.parent / 'tools' / 'version_names.py')
names = importlib.util.module_from_spec(spec)
spec.loader.exec_module(names)

NAMES = (('3.4.0', '0x34', '0xAB'), ('3.5.0', '0x35', '0xAC'), ('3.4.1', '0x34.1', '0xAB.1'),
         ('3.6.0', '0x36', '0xAD'), ('3.6.0-beta.1', '0x36b', '0xADb'), ('4.0.0-beta.2', '0x40b2', '0xAHb2'),
         ('3.5.0-beta.1', '0x35b', '0xACb'), ('9.9.0', '0x99', '0xCO'), ('3.3.0', '3.3.0', '3.3.0'))


class VersionNameTests(unittest.TestCase):
    def test_names_in_the_release_tools(self):
        for number, addon, helper in NAMES:
            self.assertEqual((names.brand(number), names.sync_brand(number)), (addon, helper))

    def test_the_addon_names_versions_the_same_way(self):
        for number, addon, _ in NAMES:
            run("assert(ForeverFlip.Util.brand('%s') == '%s')" % (number, addon))


if __name__ == '__main__':
    unittest.main()
