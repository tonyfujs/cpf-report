#!/usr/bin/env python3
"""Validate the generated context bundle before it is deployed.

The bundle is a cross-repo contract: the Planet Diagnostics dashboard looks up
entries by `key`. Prose may be rewritten at will, but a key that disappears or
is renamed silently removes help from the dashboard. This check turns that into
a failed build instead.

Posit Connect serves the rendered document but not sidecar files beside it, so
the dashboard reads the copy embedded in index.html. When that file is present
this checks it too, and that the two copies agree — validating context.json
alone would leave the artifact that is actually consumed unchecked.

Usage: python3 scripts/validate_context.py _site/context.json
"""

import json
import pathlib
import re
import sys
from html.parser import HTMLParser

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

# Elements a body may use. Mirrors SAFE_TAGS in cpf-report/R/methodology_assets.R,
# where the dashboard rebuilds each body from this list before showing it.
# Failing here means an author finds out in CI, not by seeing their table or
# image silently vanish in the dashboard.
ALLOWED_TAGS = {"p", "strong", "em", "b", "i", "code", "a", "ul", "ol", "li", "br"}
ALLOWED_ATTRS = {"a": {"href"}}


class BodyChecker(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.problems: list[str] = []

    def handle_starttag(self, tag, attrs):
        if tag not in ALLOWED_TAGS:
            self.problems.append(f"<{tag}> is not allowed in a context body")
            return
        for name, value in attrs:
            if name not in ALLOWED_ATTRS.get(tag, set()):
                self.problems.append(f"<{tag} {name}=...> attribute is not allowed")
            elif tag == "a" and not re.match(r"^https?://", value or "", re.I):
                self.problems.append(f"<a href={value!r}> must be an absolute http(s) URL")

    handle_startendtag = handle_starttag


def body_problems(html: str) -> list[str]:
    checker = BodyChecker()
    checker.feed(html)
    return checker.problems

EMBED_RE = re.compile(
    r'<script[^>]*id="cpf-methodology-context"[^>]*>(.*?)</script>', re.S
)


def embedded_bundle(html_path: pathlib.Path, errors: list[str]):
    """Return the bundle embedded in the rendered page, or None."""
    match = EMBED_RE.search(html_path.read_text(encoding="utf-8"))
    if not match:
        errors.append(
            f"{html_path.name}: no cpf-methodology-context block "
            "— did context.lua run?"
        )
        return None
    try:
        # The filter escapes "</" so that a literal </script> in the prose
        # cannot close the tag early; undo that before parsing.
        return json.loads(match.group(1).replace(r"<\/", "</"))
    except json.JSONDecodeError as exc:
        errors.append(f"{html_path.name}: embedded bundle is not valid JSON ({exc})")
        return None


def main(path: str) -> int:
    bundle = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    errors: list[str] = []

    # The embedded copy is what the dashboard reads, so it is the one that
    # must be right; context.json is validated as its stand-in.
    html_path = pathlib.Path(path).with_name("index.html")
    if html_path.exists():
        embedded = embedded_bundle(html_path, errors)
        if embedded is not None and embedded != bundle:
            errors.append(
                "index.html carries a different bundle from context.json"
            )
    else:
        errors.append(f"{html_path} not found — the page the dashboard reads is missing")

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
        for problem in body_problems(entry.get("html") or ""):
            errors.append(f"{key!r}: {problem}")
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
