#!/usr/bin/env python3
"""Create a confirmed event on the signed-in user's primary Google calendar."""

import argparse
from datetime import datetime
from getpass import getpass
import json
import os
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


EVENTS_URL = "https://www.googleapis.com/calendar/v3/calendars/primary/events"


def event_time(value):
    if value.endswith("Z"):
        value = value[:-1] + "+00:00"
    try:
        timestamp = datetime.fromisoformat(value)
    except ValueError as error:
        raise argparse.ArgumentTypeError("Use an ISO 8601 timestamp with a time zone.") from error
    if timestamp.utcoffset() is None:
        raise argparse.ArgumentTypeError("Include a UTC offset or Z in each timestamp.")
    return timestamp.replace(microsecond=0)


def create_event(token, title, start, end, location=None):
    event = {
        "summary": title,
        "start": {"dateTime": start.isoformat(timespec="seconds")},
        "end": {"dateTime": end.isoformat(timespec="seconds")},
    }
    if location:
        event["location"] = location

    request = Request(
        EVENTS_URL,
        data=json.dumps(event).encode("utf-8"),
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
        method="POST",
    )
    with urlopen(request, timeout=15) as response:
        return json.load(response)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--title", required=True)
    parser.add_argument("--start", required=True, type=event_time)
    parser.add_argument("--end", required=True, type=event_time)
    parser.add_argument("--location", help="An optional place or existing meeting URL.")
    args = parser.parse_args()

    title = args.title.strip()
    if not title:
        parser.error("--title must contain text.")
    if args.end <= args.start:
        parser.error("--end must be after --start.")

    try:
        token = os.environ.get("GOOGLE_CALENDAR_ACCESS_TOKEN") or getpass("Google OAuth access token: ")
    except (EOFError, KeyboardInterrupt):
        parser.exit(1, "\nNo access token supplied.\n")
    token = token.strip()
    if not token:
        parser.error("A Google OAuth access token is required.")

    try:
        event = create_event(token, title, args.start, args.end, args.location)
    except HTTPError as error:
        parser.exit(1, f"Google Calendar rejected the request (HTTP {error.code}).\n")
    except (URLError, TimeoutError, ValueError):
        parser.exit(1, "Could not verify the result. Check Google Calendar before trying again.\n")

    print(event.get("htmlLink") or "Created the event in Google Calendar.")


if __name__ == "__main__":
    main()
