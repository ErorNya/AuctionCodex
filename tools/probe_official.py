"""Asks Blizzard's own API what it serves for WoW Forever's auction houses, and saves samples.

    python tools/probe_official.py [region]

It needs a client made at https://develop.battle.net/access/clients. The ID and secret are read
from BNET_CLIENT_ID and BNET_CLIENT_SECRET, or typed when asked; they are sent to Blizzard only
and never written anywhere. The answers go to dist/official-probe.json.
"""

from __future__ import annotations

import base64
import getpass
import json
import os
import pathlib
import sys
import urllib.error
import urllib.parse
import urllib.request

TOKEN_URL = "https://oauth.battle.net/token"
OUT = pathlib.Path(__file__).resolve().parent.parent / "dist" / "official-probe.json"
SAMPLES = 5


def token(client: str, secret: str, opener=urllib.request.urlopen) -> str:
    basic = base64.b64encode(f"{client}:{secret}".encode()).decode()
    req = urllib.request.Request(TOKEN_URL, data=b"grant_type=client_credentials",
                                 headers={"Authorization": f"Basic {basic}"})
    with opener(req, timeout=60) as resp:
        return json.loads(resp.read())["access_token"]


def shrink(value):
    """The shape of an answer: long lists keep their first records and their length."""
    if isinstance(value, dict):
        return {k: shrink(v) for k, v in value.items() if k != "_links"}
    if isinstance(value, list):
        head = [shrink(v) for v in value[:SAMPLES]]
        return head if len(value) <= SAMPLES else head + [f"... {len(value)} in all"]
    return value


def get(region: str, bearer: str, path: str, opener=urllib.request.urlopen) -> dict:
    query = urllib.parse.urlencode({"namespace": f"dynamic-forever-{region}", "locale": "en_US"})
    req = urllib.request.Request(f"https://{region}.api.blizzard.com{path}?{query}",
                                 headers={"Authorization": f"Bearer {bearer}"})
    try:
        with opener(req, timeout=300) as resp:
            body = resp.read()
            return {"status": 200, "bytes": len(body), "modified": resp.headers.get("Last-Modified"),
                    "body": json.loads(body)}
    except urllib.error.HTTPError as exc:
        return {"status": exc.code, "reason": str(exc.reason)}


def first_id(answer: dict, *names: str):
    for name in names:
        for entry in (answer.get("body") or {}).get(name) or []:
            if isinstance(entry, dict) and "id" in entry:
                return entry["id"]
    return None


def probe(region: str, bearer: str, opener=urllib.request.urlopen) -> dict:
    found = {}

    def ask(path):
        answer = get(region, bearer, path, opener)
        print(f"{answer['status']} {path} ({answer.get('bytes', 0)} bytes)")
        found[path] = dict(answer, body=shrink(answer.get("body")))
        return answer

    rulesets = ask("/data/wow/ruleset/index")
    ruleset = first_id(rulesets, "rulesets")
    for entry in (rulesets.get("body") or {}).get("rulesets") or []:
        if str(entry.get("name", "")).lower() == "normal":
            ruleset = entry.get("id", ruleset)
    if ruleset is None:
        return found
    houses = ask(f"/data/wow/ruleset/{ruleset}/auctions/")
    house = first_id(houses, "auctions", "auction_houses", "houses")
    if house is not None:
        ask(f"/data/wow/ruleset/{ruleset}/auctions/{house}")
        ask(f"/data/wow/ruleset/{ruleset}/auctions/{house}/commodities")
    return found


def main() -> int:
    region = (sys.argv[1] if len(sys.argv) > 1 else "eu").lower()
    client = os.environ.get("BNET_CLIENT_ID") or input("Client ID: ").strip()
    secret = os.environ.get("BNET_CLIENT_SECRET") or getpass.getpass("Client secret (not shown): ").strip()
    try:
        found = probe(region, token(client, secret))
    except (urllib.error.URLError, OSError, ValueError, KeyError) as exc:
        print(f"Failed: {exc}")
        return 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(found, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
