# GarageIQ

GarageIQ is a native iOS vehicle maintenance tracker developed for CPSC 411 Mobile Application Development. Drivers can organize multiple vehicles, record service history, follow maintenance reminders, review spending, and ask an AI assistant for general vehicle-care guidance.

## Features

- **Garage:** add, edit, and delete vehicles; track confirmed odometer readings; store optional VIN and license plate locally. Deleting a vehicle also removes its service records and reminders after confirmation.
- **Home:** select a vehicle, update mileage, review recent services and upcoming or overdue reminders, and open vehicle analysis. Vehicle Insights contains mileage forecasts, spending summaries, and a maintenance calendar.
- **Maintenance:** add, view, search, filter, edit, and delete service records. Attach, replace, or remove a locally stored, downsampled receipt image from service details. Blank cost means unknown; a zero cost is a recorded free service. Historical service mileage does not overwrite the confirmed odometer.
- **Reminders:** create and edit date, mileage, or combined deadlines, optionally with repeat intervals and local alerts. Completing a reminder records the actual service; a recurring reminder advances to its next deadline.
- **Assistant:** chat with selected-vehicle context or request structured analysis. Supported typed changes are shown for review before the app saves them.

**Sample data:** open Settings and select **Add Sample Vehicle** to populate a clearly labeled vehicle with mileage history, service records, and reminders. Sample reminders do not enable notifications. Selecting it again does not create a duplicate; remove it from Garage when finished.

## Technology and architecture

The iOS 17+ app uses Swift, SwiftUI, SwiftData, Charts, UserNotifications, URLSession, and Swift concurrency. It has no third-party iOS package dependencies. Navigation uses a `TabView` with `NavigationStack` destinations and native forms and sheets.

```text
GarageIQ/
  App/             App entry point and persistent container
  Models/          Vehicle, maintenance record, reminder, conversation and AI proposals
  ViewModels/      Form validation, cost summaries and mileage forecasts
  Services/        Networking, anonymous sessions and local notifications
  Views/           Dashboard, Garage, Maintenance, Reminders, Assistant and Settings
  Resources/       Launch screen and assets
Tests/             Standalone Swift checks
Backend/           Older local backend; not the current production API
```

SwiftData stores vehicles, maintenance records, reminders, and conversations on the device. Receipt images are stored separately in the app’s local Application Support directory, keyed by service-record ID. Vehicle relationships cascade to records and reminders; conversations are retained. `GarageIQSchemaV1` and `GarageIQMigrationPlan` define the existing schema. Do not remove an existing store to resolve an error. The selected vehicle is stored as a preference, while each saved record and reminder remains associated with its own vehicle.

Mileage predictions are local estimates based on the driving profile and eligible historical readings. They are not live odometer measurements. Changing a reading or service history can change projections and estimated mileage deadlines. Combined reminders use whichever deadline comes first; GarageIQ does not continuously monitor a vehicle in the background.

## Setup and build

1. Open `GarageIQ.xcodeproj` in Xcode with the iOS 17 or newer SDK.
2. Select the **GarageIQ** scheme and an available iPhone simulator.
3. Build and run using Command-B and Command-R.
4. To explore the app with prepared data, open Settings and choose **Add Sample Vehicle**.
5. For a physical device, configure your own signing team and an appropriate unique bundle identifier. The checked-in identifier is `com.example.GarageIQ`.

From the repository root with full Xcode selected:

```sh
xcodebuild -project GarageIQ.xcodeproj -scheme GarageIQ -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

The app's vehicle, history, and reminder data are local and can be used without the backend. Live chat and analysis need an internet connection and a working API deployment.

## AI and backend

The separate [GarageIQ-API repository](https://github.com/RobstaLobsta1/GarageIQ-API) provides `/session`, `/chat`, `/analyze`, and `/health`. The production base URL defaults to `https://garageiq-api.onrender.com`. To change it, add `GarageIQBackendURL` to the app target's Info properties with the desired HTTPS base URL. For Debug builds, set `GARAGEIQ_BACKEND_URL` in the Xcode scheme's Run environment; this overrides the Info property. Debug permits localhost HTTP for local development. The app derives all endpoint URLs from this single configuration, requests an anonymous session, and stores the token in Keychain. The backend alone holds its OpenAI key and session-signing secret. Optional Discord monitoring is configured only in the API using `DISCORD_WEBHOOK_URL`; it sends limited operational metadata and never sends request content or vehicle details.

The active backend needs Node.js 22 or newer and the server-only environment variables `OPENAI_API_KEY`, `OPENAI_MODEL`, and `GARAGEIQ_ACCESS_TOKEN` (a random signing secret of at least 32 characters). `PORT` is optional locally and provided by Render. See the API repository for local setup and deployment. `Backend/` in this repository is a legacy development implementation with a different authentication flow; use the separate API for current chat and analysis.

Analysis requests vehicle specifications, confirmed and estimated mileage, driving profile, service dates/types/mileages, and active reminder deadlines as applicable. Chat sends the conversation, selected-vehicle context, and aggregate spending totals, including counts of costs not entered. Saved VIN, plate, individual service costs, shops, and notes are excluded from the standard vehicle snapshot; text users enter into chat and previous proposal fields may still contain personal information. Review the in-app sharing notice before sending. Do not put secrets in messages. The provider receives information through the backend; a provider's retention policy may apply.

Recommendations are general guidance based on available context, not a mechanical inspection or a verified manufacturer schedule. Confirm supported changes in the review interface before they are saved. Vehicle and service records, reminders, and conversation history remain local to the app.

## Local notifications

GarageIQ asks for notification permission only when an alert is enabled. Requests use the reminder ID to replace existing alerts. The app schedules a date-based notification, or an estimated date for a mileage deadline when a forecast is available, and refreshes relevant alerts when data changes. Alerts depend on system settings and device behavior; denied permission does not remove the in-app reminder. Mileage forecasts are estimates, and the app does not read the vehicle odometer in the background.

## Tests and verification

With full Xcode selected:

```sh
sh Tests/MileageForecast/run.sh
sh Tests/VehicleMileagePersistence/run.sh
sh Tests/Networking/run.sh
```

From the separate API repository, run `node --test src/*.test.*` using Node.js 22 or newer. The backend tests mock provider calls and do not establish live AI answer quality or deployment health.

On December 13, 2026, the Debug simulator-target build succeeded with the compiler sandbox workaround in `AGENTS.md`. The app was observed running in the iPhone simulator; Dashboard, Garage, Reminders, and the Add Service and Add Vehicle forms were opened without modifying saved data. Forecast, persistence, networking, and backend tests passed. Live sample chat, structured analysis, and a reminder proposal completed successfully against the hosted API. Verify the full save/edit/delete workflows, notification delivery, receipt operations, light/dark layout, and migration from an existing store on a simulator or device.

## Privacy, security, and limitations

- Do not commit OpenAI or Discord secrets, `.env` files, signing credentials, or private keys.
- Anonymous sessions and in-memory backend rate limits are not a substitute for authenticated users, persistent quotas, or abuse protection for a public service.
- Receipt photos are stored locally; vehicle photos and manufacturer manual retrieval are not implemented. The assistant cannot establish roadworthiness.
- Notification permission, system scheduling, Render availability, live provider behavior, and existing-store migration require device or deployed-service verification.
- Settings supports system, light, and dark appearances. Accessibility, contrast, and small-screen behavior should be checked with Dynamic Type and VoiceOver before release.
- TestFlight or App Store distribution still requires production signing, a unique bundle ID, privacy disclosures, device testing, and an independent release review.

See [DEMO.md](DEMO.md) for a presentation walkthrough and [HANDOFF.md](HANDOFF.md) for the development handoff.
