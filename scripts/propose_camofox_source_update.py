#!/usr/bin/env python3
"""Prepare a review-only IR update from an immutable approved Camofox fork commit.

This script never merges, builds, deploys or touches a running browser.
The GitHub Actions workflow owns network lookups, git and PR creation.
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PIN = ROOT / "runtime" / "camofox" / "fork.json"
SYNC = ROOT / "tiktok_camofox_sync.py"
TEST = ROOT / "test_camofox_container_runtime.py"
README = ROOT / "runtime" / "camofox" / "README.md"
FORK_REPOSITORY = "LurigeLars/camofox-browser"


def _replace_pinned_sha(path: Path, old: str, new: str) -> None:
    data = path.read_text(encoding="utf-8")
    if old not in data:
        raise ValueError(f"Reviewed pin is not present: {path.relative_to(ROOT)}")
    path.write_text(data.replace(old, new), encoding="utf-8")


def update_pin(new: str) -> bool:
    if not re.fullmatch("[0-9a-f]{40}", new):
        raise ValueError("Upstream pin must be a full, lowercase SHA-1 commit id")
    pin = json.loads(PIN.read_text(encoding="utf-8"))
    if pin.get("repository") != FORK_REPOSITORY:
        raise ValueError("Camofox pin does not name the approved fork")
    previous = str(pin.get("commit") or "")
    if not re.fullmatch("[0-9a-f]{40}", previous):
        raise ValueError("Camofox pin is not an immutable fork commit")
    if previous == new:
        return False

    # Validate EVERY expected occurrence before writing any file.
    for path in (SYNC, TEST, README):
        if previous not in path.read_text(encoding="utf-8"):
            raise ValueError(f"Cannot locate old pin in {path.relative_to(ROOT)}")

    pin["commit"] = new
    PIN.write_text(json.dumps(pin, indent=2) + "\n", encoding="utf-8")
    for path in (SYNC, TEST, README):
        _replace_pinned_sha(path, previous, new)
    # The fork's own package-lock.json is installed at build time; IR keeps no
    # separate dependency graph to regenerate.
    return True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate-sha", required=True)
    args = parser.parse_args()
    changed = update_pin(args.candidate_sha)
    print("changed" if changed else "current")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
