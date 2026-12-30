#!/usr/bin/env python3
"""Check a live DJ's password against the stream password stored in the database.

Prints "true" or "false". The entered password is read from the STREAM_PASSWORD
environment variable, never from the command line, so it is not passed through a shell.

Environment: STREAM_PASSWORD, DB_HOST, DB_NAME, DB_USER, DB_PASSWORD
"""
import hmac
import os
import sys

import pymysql


def stored_password() -> str | None:
    connection = pymysql.connect(
        host=os.environ["DB_HOST"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ["DB_NAME"],
        charset="utf8mb4",
        connect_timeout=5,
    )
    with connection, connection.cursor() as cursor:
        cursor.execute(
            "SELECT `value` FROM playlist_settings WHERE `key` = %s", ("stream_password",)
        )
        row = cursor.fetchone()
    return None if row is None else str(row[0])


def main() -> None:
    entered = os.environ.get("STREAM_PASSWORD", "")
    try:
        stored = stored_password()
    except Exception as exc:  # noqa: BLE001
        print(f"streampw: database error: {exc.__class__.__name__}: {exc}", file=sys.stderr)
        stored = None
    ok = bool(entered) and stored is not None and hmac.compare_digest(
        entered.encode("utf-8"), stored.encode("utf-8")
    )
    print("true" if ok else "false")


if __name__ == "__main__":
    main()
