# FindTime / Scheduly prototype

FindTime (project name: Scheduly) is an iMessage scheduling helper prototype. It finds open blocks on calendars already synced to an iPhone, lets the user choose in-person or virtual, applies an optional after-event buffer, and drafts a natural-language proposal.

## V1 boundary

- Native iPhone app plus iMessage extension
- On-device calendar access through EventKit
- 30, 60, or 90-minute duration
- Search the next seven days from 9 AM to 9 PM
- In-person or virtual proposal mode
- Configurable 0–30 minute buffer after existing events
- Tap a free slot to insert a draft into Messages
- No chat reading, automatic sending, mutual-calendar matching, backend, or machine learning

## Architecture

1. The containing iOS app requests calendar permission.
2. EventKit events are converted to anonymous busy intervals on the device.
3. `SchedulyCore` calculates valid time slots without knowing event names or attendees.
4. The iMessage extension displays the slots and calls `MSConversation.insertText` after a tap.
5. After confirmation, the containing app can add an in-person event. Google Calendar and Meet integration remain future work.

## Current state

The native project is at `Scheduly/Scheduly.xcodeproj` and contains:

- A SwiftUI onboarding app that requests EventKit access and displays the next seven days of openings
- An embedded iMessage extension with duration, meeting-mode, and after-event buffer controls
- Tap-to-draft behavior using `MSConversation.insertText`; nothing is sent automatically
- A remembered proposal with an explicit “Add event” action for confirmed in-person meetings
- A Google Calendar connection explainer, visibly disabled until OAuth credentials are configured
- On-device processing only; no backend or account system

Google event and Meet creation are intentionally not active yet. They require a Google Cloud project, Calendar API enablement, an iOS OAuth client, and a user consent flow. The correct product flow is to create the event only after the other person confirms the proposed time, so declined proposals do not create calendar clutter.

This is a source snapshot of the prototype. Builds, calendar permissions and the Messages flow were not rerun while preparing this archive; runtime behavior remains to be checked in the current Xcode environment.

Run the current tests with:

```sh
swift test
```

If Xcode is installed at `~/Downloads/Xcode.app`, command-line builds can select it with:

```sh
export DEVELOPER_DIR="$HOME/Downloads/Xcode.app/Contents/Developer"
```

## Open the project

Open `Scheduly/Scheduly.xcodeproj` in Xcode. The project targets iOS 17.0. Use the containing app to request calendar access before checking the Messages extension. The standalone Swift package holds the scheduling logic and its tests.

This private source snapshot excludes local build files, personal chat history and unrelated assets.
