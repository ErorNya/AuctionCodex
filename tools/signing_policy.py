"""Select one explicit Windows signing policy before building a tagged release."""
import os
import re
import sys


def select(mode: str, tag: str) -> str:
    if mode in ("signpath", "azure"):
        return mode
    if mode == "unsigned-beta" and re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+", tag):
        return mode
    if mode == "unsigned-v3.6.0" and tag == "v3.6.0":
        return mode
    raise ValueError("Missing or invalid SYNC_SIGNING policy for this tag. See CONTRIBUTING.md.")


if __name__ == "__main__":
    try:
        mode = select(os.environ.get("MODE", ""), os.environ["GITHUB_REF_NAME"])
    except ValueError as error:
        sys.exit(str(error))
    unsigned = mode in ("unsigned-beta", "unsigned-v3.6.0")
    if unsigned:
        print(f"::warning::Unsigned Sync for {os.environ['GITHUB_REF_NAME']}. Windows cannot verify the publisher.")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
        print(f"mode={mode}", file=output)
        print("artifact=helper-build" if unsigned else "artifact=helper-signed", file=output)
