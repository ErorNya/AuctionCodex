# Security policy

## Supported versions

| Version | Supported |
|---|---|
| The latest release | Yes |
| The latest beta (pre-release) | Yes, while it is the newest version |
| Older versions | No: update first |

## What counts as a security problem

- The **Auction Codex Sync** helper (`AuctionCodexSync.exe`, [its repository](https://github.com/ErorNya/AuctionCodexSync)) leaking or misusing your GitHub
  token; writing outside the game's `Interface/AddOns`, `%APPDATA%\AuctionCodexSync`, its own
  executable (when you accept its update) and its own startup entry (**Start with Windows**); or
  running anything it downloads other than that update, checked against the SHA-256 GitHub publishes.
- The community data pipeline ([AuctionCodex-Data](https://github.com/ErorNya/AuctionCodex-Data))
  accepting a scan it should refuse, or letting an upload change other players' data.
- The addon sending your data anywhere except the addon messages you chose (guild, group, whisper,
  the realm channel), or trading without a click or key press.
- A release file that does not match the SHA-256 shown on the release page.

A bug that only gives wrong prices or deals is not a security problem: open a normal
[issue](https://github.com/ErorNya/AuctionCodex/issues/new/choose).

## Reporting

Please **do not open a public issue**. Report it privately on GitHub:
[Security → Report a vulnerability](https://github.com/ErorNya/AuctionCodex/security/advisories/new).

Include what you found, how to reproduce it and which version you used. You get an answer within a
week. Once a fix is released, the advisory is published, with credit to you if you want it.

## Good to know

- Download Auction Codex only from the
  [releases page](https://github.com/ErorNya/AuctionCodex/releases) and compare the SHA-256 GitHub
  shows there.
- The Sync helper needs a GitHub sign-in only to upload scans (see
  [community scans](docs/community.md#contributing-your-scans)). Downloading community data needs none. Never give your token to anyone.
