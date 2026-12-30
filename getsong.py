#!/usr/bin/env python3
"""Ask the gbs.fm web app for the next song and print its file path.

Note: each call ADVANCES the gbs.fm playlist (the web app marks the returned
entry as now playing). Call it exactly once per track.

Environment:
  NEXT_URL       base URL of the next-song view (default https://gbs.fm/next/)
  NEXT_PASSWORD  shared secret appended to NEXT_URL
"""
import os
import sys
import urllib.parse
import urllib.request


def main() -> int:
    base = os.environ.get("NEXT_URL", "https://gbs.fm/next/")
    if not base.endswith("/"):
        base += "/"
    url = base + urllib.parse.quote(os.environ["NEXT_PASSWORD"], safe="")
    try:
        with urllib.request.urlopen(url, timeout=5) as response:
            body = response.read().decode("utf-8")
    except Exception as exc:  # noqa: BLE001 - report any failure to Liquidsoap's log
        print(f"getsong: request failed: {exc.__class__.__name__}: {exc}", file=sys.stderr)
        return 1
    lines = body.splitlines()
    print(lines[0] if lines else "")
    return 0


if __name__ == "__main__":
    sys.exit(main())
