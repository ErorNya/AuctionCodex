import pathlib
import sys
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tools"))
import discord_announce as announce  # noqa: E402

CHANGELOG = """## [Unreleased]

## [3.5.0] - 2026-12-20

### Added

- **A new page** for tests.

## [3.5.0-beta.1] - 2026-12-09

### Added

- **A beta thing** here.

## [3.4.0] - 2026-12-08

### Added

- **Old**.
"""


def buttons(payload):
    return {b["label"]: b["url"] for b in payload["components"][0]["components"]}


class DiscordAnnounceTest(unittest.TestCase):
    def test_stable_release_card(self):
        payload = announce.message(CHANGELOG, "3.5.0", {})
        embed = payload["embeds"][0]
        self.assertEqual(embed["title"], "Forever Flip 0x35 + Sync 0xAC")
        self.assertIn("• A new page", embed["description"])
        self.assertIn("UA · Стабільний реліз", embed["description"])
        self.assertIn("2026-12-20", embed["footer"]["text"])
        self.assertTrue(buttons(payload)["Download 0x35"].endswith("/v3.5.0/ForeverFlip-3.5.0.zip"))
        self.assertIn("Previous 0x34", buttons(payload))

    def test_beta_uses_written_highlights(self):
        written = announce.highlights("## EN\n- One\n## UA\n- Один\n")
        payload = announce.message(CHANGELOG, "3.5.0-beta.1", written)
        self.assertIn("• Один", payload["embeds"][0]["description"])
        self.assertEqual(payload["embeds"][0]["color"], announce.BETA_COLOR)
        self.assertIn("Previous 0x34", buttons(payload))
        self.assertEqual(payload["embeds"][0]["footer"]["text"], "Beta / Бета · 2026-12-09 · GitHub 0x35b")

    def test_only_a_discord_webhook_is_used(self):
        with self.assertRaises(ValueError):
            announce.send("https://example.com/api/webhooks/1/a", {})

    def test_new_posts_use_forever_flip_avatar(self):
        with mock.patch.dict("os.environ", {}, clear=True):
            payload = announce.post_payload({"content": "release"})
        self.assertEqual(payload["username"], "Forever Flip Releases")
        self.assertEqual(payload["avatar_url"], announce.DEFAULT_RELEASE_AVATAR_URL)

        with mock.patch.dict("os.environ", {"DISCORD_RELEASE_AVATAR_URL": "https://example.test/flip.png"}):
            self.assertEqual(
                announce.post_payload({})["avatar_url"],
                "https://example.test/flip.png",
            )


if __name__ == "__main__":
    unittest.main()
