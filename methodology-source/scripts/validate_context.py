#!/usr/bin/env python3
"""Validate the generated context bundle before it is deployed.

The bundle is a cross-repo contract: the Planet Diagnostics dashboard looks up
entries by `key`. Prose may be rewritten at will, but a key that disappears or
is renamed silently removes help from the dashboard. This check turns that into
a failed build instead.

Usage: python3 scripts/validate_context.py _site/context.json
"""

import json
import pathlib
import sys

# Keys the dashboard requests. Mirrors CPF_CONTEXT_KEYS in cpf-report/R/methodology.R.
# Adding a key here before the app uses it is safe; removing one is a breaking change.
REQUIRED_KEYS = {
    "overview",
    "score",
    "direction",
    "income-group-benchmark",
    "region-benchmark",
    "peer-comparison",
    "sector-average",
    "reference-year",
    "coverage-window",
    "data-availability",
}

MAX_SHORT_CHARS = 180


def main(path: str) -> int:
    bundle = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    errors: list[str] = []

    if bundle.get("schema_version") != 1:
        errors.append(f"unexpected schema_version: {bundle.get('schema_version')!r}")

    entries = bundle.get("entries") or []
    keys = {e.get("key") for e in entries}

    for missing in sorted(REQUIRED_KEYS - keys):
        errors.append(f"missing required key: {missing!r}")

    for extra in sorted(keys - REQUIRED_KEYS):
        print(f"note: key {extra!r} is published but not yet used by the dashboard")

    for entry in entries:
        key = entry.get("key")
        short = (entry.get("short") or "").strip()
        if not short:
            errors.append(f"{key!r}: empty `short`")
        elif len(short) > MAX_SHORT_CHARS:
            # The short text is a one-line tooltip. Past this length it stops
            # being scannable and belongs in the body instead.
            errors.append(
                f"{key!r}: `short` is {len(short)} chars, limit is {MAX_SHORT_CHARS}"
            )
        if not (entry.get("html") or "").strip():
            errors.append(f"{key!r}: empty body")
        if not (entry.get("anchor") or "").strip():
            errors.append(f"{key!r}: no section anchor — is the block under a heading?")

    if errors:
        print("context bundle validation FAILED:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1

    print(f"context bundle OK: {len(entries)} entries, all required keys present")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "_site/context.json"))
