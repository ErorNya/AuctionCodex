"""The probe of Blizzard's API keeps samples only, and never the secret."""
import contextlib
import io
import json
import pathlib
import sys
import unittest
import urllib.error
from unittest.mock import patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'tools'))
import probe_official as probe  # noqa: E402


class Answer(io.BytesIO):
    headers = {}


def opener(req, timeout=None):
    url = req.full_url.split('?')[0]
    if url.endswith('/ruleset/index'):
        body = {'rulesets': [{'id': 1, 'name': 'PvP'}, {'id': 2, 'name': 'Normal'}]}
    elif url.endswith('/ruleset/2/auctions/'):
        body = {'auctions': [{'id': 7}]}
    elif url.endswith('/commodities'):
        raise urllib.error.HTTPError(url, 404, 'Not Found', {}, None)
    else:
        body = {'auctions': [{'id': i} for i in range(20)], '_links': {}}
    return contextlib.closing(Answer(json.dumps(body).encode()))


class ProbeTests(unittest.TestCase):
    def test_it_follows_the_normal_ruleset_and_keeps_samples(self):
        with patch('builtins.print'):
            found = probe.probe('eu', 'bearer-secret', opener)
        house = found['/data/wow/ruleset/2/auctions/7']
        self.assertEqual(len(house['body']['auctions']), probe.SAMPLES + 1)
        self.assertEqual(house['body']['auctions'][-1], '... 20 in all')
        self.assertEqual(found['/data/wow/ruleset/2/auctions/7/commodities']['status'], 404)
        self.assertNotIn('bearer-secret', json.dumps(found))


if __name__ == '__main__':
    unittest.main()
