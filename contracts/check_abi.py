"""Compile-time contract surface check.

Fails when the compiled AnchorRegistry artifact is absent or its ABI does not
expose the functions and event that the Django backend calls.
"""

import json
import sys
from pathlib import Path

ARTIFACT = Path(__file__).parent / "out/AnchorRegistry.sol/AnchorRegistry.json"

REQUIRED_FUNCTIONS = {"anchor", "isAnchored", "anchorBlock"}
REQUIRED_EVENTS = {"Anchored"}


def main() -> int:
    if not ARTIFACT.exists():
        print(f"FAIL: missing artifact {ARTIFACT}")
        return 1

    artifact = json.loads(ARTIFACT.read_text(encoding="utf-8"))
    abi = artifact.get("abi", [])
    functions = {entry.get("name") for entry in abi if entry.get("type") == "function"}
    events = {entry.get("name") for entry in abi if entry.get("type") == "event"}

    missing_functions = REQUIRED_FUNCTIONS - functions
    missing_events = REQUIRED_EVENTS - events
    if missing_functions or missing_events:
        print(f"FAIL: missing functions {sorted(missing_functions)} events {sorted(missing_events)}")
        return 1

    print("PASS: AnchorRegistry ABI exposes anchor, isAnchored, anchorBlock, Anchored")
    return 0


if __name__ == "__main__":
    sys.exit(main())
