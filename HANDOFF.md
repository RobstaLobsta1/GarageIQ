# GarageIQ development handoff

## Current status

`finalrevision` is the local working branch. The original application already included a SwiftUI/SwiftData garage, maintenance records, mileage forecasting, date and mileage reminders, AI chat with reviewed proposals, and an older local backend alongside the separate GarageIQ-API server. This revision adds or improves selected-vehicle dashboard behavior, maintenance search/details, reminder editing and notification management, structured AI analysis access, centralized backend configuration, and clearer error handling. Consult `git status` and the current source for the exact uncommitted changes.

On December 13, 2026, a Debug simulator-target build succeeded with `OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'` in this restricted environment. GarageIQ was observed running in the iPhone simulator, and Dashboard, Garage, Reminders, Add Service, and Add Vehicle navigation were checked without changing saved data. Forecast, SwiftData store-reopen/CRUD, networking, and 33 backend tests passed. Live sample chat, structured analysis, and a reminder proposal succeeded. The backend `finalrevision` at `89b9f50` was deployed to Render; check the app branch and Git status before publishing. Verify full interactive save/edit/delete flows and notification delivery before the demo.

## Architecture and important files

- `GarageIQ/App/GarageIQApp.swift` creates the versioned SwiftData container and shows a recovery message if it cannot open the store; it does not erase the store.
- `GarageIQ/Models/GarageIQSchema.swift` defines the schema and migration plan. `Vehicle`, `MaintenanceRecord`, `MaintenanceReminder`, and `ChatConversation` are persisted locally. Vehicle deletion cascades to records and reminders.
- `GarageIQ/Views/Dashboard/` owns selected-vehicle summaries, calendar, and mileage chart. `GarageIQ/ViewModels/MileageForecast.swift` calculates projections from the profile and valid local readings. Forecasts do not represent a live odometer.
- `GarageIQ/Views/Maintenance/` contains the service history, search, category filtering, details, and record form. A historical record does not replace the confirmed odometer.
- `GarageIQ/Views/Reminders/` and `GarageIQ/Services/ReminderNotificationService.swift` manage date/mileage schedules, recurrence and optional alerts. Verify notification delivery and rescheduling on a device.
- `GarageIQ/Services/AIService.swift` contains `APIConfig`, session handling, and analysis networking; `ChatService.swift` handles streamed chat. The assistant views disclose data sharing and request consent before an AI request. Typed state changes require review.

## Backend and configuration

The current app uses the separate `GarageIQ-API` repository, not the legacy `Backend/` folder. It defaults to `https://garageiq-api.onrender.com`; override the HTTPS base through the app target Info property `GarageIQBackendURL`, or, for Debug only, the Xcode Run scheme environment variable `GARAGEIQ_BACKEND_URL`. Debug may use localhost HTTP; a physical phone cannot use the Mac's localhost address.

The API requires Node.js 22+, `OPENAI_API_KEY`, `OPENAI_MODEL`, and a private `GARAGEIQ_ACCESS_TOKEN` of at least 32 characters; Render supplies `PORT`. Optional server-only `DISCORD_WEBHOOK_URL` enables best-effort operational monitoring. Keep values out of Git and the app. Check the deployed `/health` endpoint and test an actual session, analysis, and chat request before presenting. A health response alone does not verify the provider configuration or answer quality. The deployed URL/model/settings and any backend changes are not confirmed by the app build.

## Outstanding checks and limitations

- Perform a clean Xcode build, run the app on a simulator or device, and exercise all CRUD, cross-vehicle selection, empty states, cancellation, relaunch persistence, and destructive confirmations.
- Test date-only, mileage-only, combined and recurring reminders; test disabled notifications, actual delivery, and recalculation after changes.
- Test live analysis/chat, consent, selected-vehicle scoping, confirmation/dismissal of proposals, failed requests, and a backend cold start. A local/mock success is not evidence of deployed AI behavior.
- Verify migration from an installation with real existing data, using a safe copy. Do not silently delete the original store.
- Receipt photos are stored in Application Support without a schema change; test attaching, replacing, deleting and relaunch on a device. Vehicle photos, manufacturer-reference retrieval, and continuous odometer monitoring are not implemented. Dashboard costs derive from known recorded amounts and exclude missing costs.
- System, light, and dark appearance options are implemented. Test Dynamic Type, VoiceOver, small screens, and contrast. Review privacy disclosures, production backend abuse controls, signing, bundle identifier, and App Store requirements before release.

## Resume on another Mac

1. Clone or open the iOS repository and the separate API repository; check out the intended branch and inspect `git status` before editing. Preserve uncommitted work.
2. Install/select full Xcode, open `GarageIQ.xcodeproj`, select GarageIQ and an available iOS 17+ simulator. Configure a personal signing team and unique bundle ID only when running on a physical device.
3. Run the build and standalone test commands in `AGENTS.md`, then test workflows in `DEMO.md`.
4. Configure an accessible HTTPS backend or Debug localhost server. Store API secrets in the server environment only. Never copy production secrets into source, demo documents, or chat.
5. Confirm results and remaining limitations before committing. Push or deploy only with explicit authorization.
