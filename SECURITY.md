# Security policy

## Supported versions

| Version | Supported |
|---|---|
| The latest release | Yes |
| The latest beta (pre-release) | Yes, while it is the newest version |
| Older versions | No: update first |

## What counts as a security problem

- The **Forever Flip Sync** helper ([source](https://github.com/ErorNya/ForeverFlipSync)) leaking
  or misusing your GitHub token, uploading scans without permission or sending private journals
  or listings from the public edition.
- Sync writing outside the selected installation, the game's `Interface/AddOns`, its
  [profile](docs/community.md#installation-and-profiles) or a destination you explicitly chose.
  Expected Windows changes include the Full installation shortcut and optional **Start in tray
  with Windows** entry. Report unexpected execution of downloaded files or updates that skip
  verification against the digest GitHub publishes.
- The community data pipeline ([ForeverFlip-Data](https://github.com/ErorNya/ForeverFlip-Data))
  accepting a scan it should refuse, or letting an upload change other players' data.
- The addon sending your data anywhere except the addon messages you chose (guild, group, whisper,
  the realm channel), or trading without a click or key press.
- A release file that does not match the SHA-256 shown on the release page.

A bug that only gives wrong prices or deals is not a security problem: open a normal
[issue](https://github.com/ErorNya/ForeverFlip/issues/new/choose).

## Reporting

Please **do not open a public issue**. Report it privately on GitHub:
[Security → Report a vulnerability](https://github.com/ErorNya/ForeverFlip/security/advisories/new).

Include what you found, how to reproduce it and which version you used. You get an answer within a
week. Once a fix is released, the advisory is published, with credit to you if you want it.

## Good to know

- Download Forever Flip only from the
  [releases page](https://github.com/ErorNya/ForeverFlip/releases) and compare the SHA-256 GitHub
  shows there. **Sync 0xAD for v3.6.0 is unsigned.** Windows cannot verify the publisher.
  Check `Get-FileHash .\ForeverFlipSync.exe -Algorithm SHA256` before launch. If the values
  differ, do not run the file. Report the download URL and the two hashes privately.
- The Sync helper needs a GitHub sign-in only to upload scans (see
  [community scans](docs/community.md#contributing-your-scans)). Downloading community data needs none. Never give your token to anyone.
