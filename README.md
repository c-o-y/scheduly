# FindTime / Scheduly

FindTime helps friends choose an opening and draft a text without sharing their calendar. Scheduly is the Xcode project name.

## Run

Open `Scheduly/Scheduly.xcodeproj`, choose the **Scheduly** scheme and an iPhone simulator, then press **⌘R**. Both app and extension schemes are checked in. The simulator starts with a labeled sample calendar and needs no account or calendar permission.

Choose 30, 60, or 90 minutes, pick a day, and tap an opening. Copy or share the proposal. After your friend confirms, save it to the demo calendar. The saved interval is removed from the suggested openings, including after relaunch.

For Messages, choose **SchedulyMessages**, run with Messages as the host, open a conversation, and select **+ → More → FindTime**. A tap inserts a text draft; the user taps Send. Reopen FindTime to review or save the pending proposal.

## Working features

- Seven-day availability, all time slots accessible through a day picker.
- In-person and video-call drafts, preview, copy, and native sharing.
- Calendar access requested explicitly; denied access links to Settings and offers a separate demo mode.
- EventKit integration for calendars already synced to the iPhone; calendar selection, busy all-day events, free/canceled-event handling, and change notifications.
- Preferred hours and a 0–30 minute buffer after events.
- Confirmed event creation with an optional place or existing video link and writable-calendar selection.
- Conflict recheck and duplicate-save protection. Sending a proposal never books an event.
- App Group preferences, demo bookings, and the latest pending proposal shared between app and extension.
- One scheduling engine compiled into both targets and tested by the Swift package. Local wall-clock hours work across daylight saving and time zones with quarter-hour offsets.

## Scope and remaining setup

Automatic Google Meet creation is not connected: it requires a Google OAuth client and consent flow. Existing meeting links can be pasted into the event form. Google, Outlook, and iCloud availability works through accounts synced in iOS Calendar settings.

For a physical iPhone, select your Apple Developer team for both targets and register/enable `group.com.avihanjain.scheduly` for both bundle IDs. Real calendar access and the Messages extension still need a physical-device end-to-end check. No app-store submission, OAuth provisioning, or network backend is included.

## Google Calendar API demo

After confirming a time, you can save it directly to your primary Google calendar with the Python 3.9+ companion command. The iPhone app uses EventKit for its calendar access.

1. In [Google’s OAuth 2.0 Playground](https://developers.google.com/oauthplayground/), authorize `https://www.googleapis.com/auth/calendar.events.owned` and exchange the authorization code for an **access token**. Use a test calendar account if you are trying the demo.
2. Run the command below with your own meeting details and enter the short-lived access token when prompted. The command prints the link to the saved event.

```sh
python3 scripts/create_google_calendar_event.py \
  --title 'Coffee' \
  --start '2027-01-08T14:00:00-05:00' \
  --end '2027-01-08T14:30:00-05:00' \
  --location 'Campus café'
```

The command creates one event per successful run. It uses Google Calendar’s [Events: insert endpoint](https://developers.google.com/workspace/calendar/api/v3/reference/events/insert).

## Checks

Use the installed Xcode toolchain if `xcode-select` points at Command Line Tools:

```sh
export DEVELOPER_DIR=/Users/avihanjain/Downloads/Xcode.app/Contents/Developer
swift test
```

The package has 13 tests for overlap, duration, buffers, lead time, invalid inputs, overnight boundaries, DST, local time grids, and proposal persistence/drafts.

The 11 store checks exercise the actual shared app/extension model with in-memory defaults and a sample calendar, without requesting access or reading/writing personal calendars:

```sh
xcrun swiftc -parse-as-library Sources/SchedulyCore/*.swift \
  Scheduly/Shared/CalendarAvailabilityStore.swift \
  Checks/AvailabilityStoreChecks.swift -o /tmp/scheduly-store-checks
/tmp/scheduly-store-checks
```

Validation on December 6, 2026: all 13 package tests and 11 store checks passed. The final Xcode simulator build succeeded with no issues and launched the Scheduly app on iPhone 17 Pro. Direct Simulator UI interaction was denied by the computer-control tool, so a manual tap-through and Messages insertion were not verified in this session.
