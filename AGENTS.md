# Repository instructions

GarageIQ is a CPSC 411 iOS application. Prefer the existing SwiftUI, SwiftData, Charts, UserNotifications, and URLSession stack. Make focused changes; preserve working behavior and keep code understandable to a student. Keep views, model validation, networking, and persistence responsibilities in their existing folders unless a move solves a real problem.

## Builds and tests

- With full Xcode selected, build the GarageIQ scheme:
  `xcodebuild -project GarageIQ.xcodeproj -scheme GarageIQ -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`
- Run `sh Tests/MileageForecast/run.sh` and `sh Tests/VehicleMileagePersistence/run.sh`, and `sh Tests/Networking/run.sh`.
- For the separate `GarageIQ-API` repository, use Node 22+ and `node --test src/*.test.*`. The legacy `Backend/` tests can be run with `node --test Backend/*.test.mjs`.
- Verify UI and notifications on an available simulator or device. Do not claim live backend behavior or a device test from mocked or compile-only checks.
- In restricted agent environments where SwiftData macro subprocess sandboxing fails, the local build may require `OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'`. This is a build-environment workaround, not a substitute for an ordinary Xcode build.

## Persistence and UI

- Keep the existing SwiftData schema and stored data safe. Do not delete the user's store or silently fall back to an empty store to resolve migration errors. Add and verify an explicit migration for incompatible model changes.
- Preserve vehicle-to-record/reminder relationships, confirmed odometer history, local receipt files, and reviewed proposal status. Historical service mileage does not silently replace the current odometer.
- Treat saved edits and associated status changes as one transaction; validate before mutation and roll back when saves fail. Reconcile local notifications after a saved change.
- The shared selected vehicle preference uses `selectedVehicleID` as a UUID string. Handle missing/deleted selections and keep each vehicle's data isolated.
- Use native controls, accessible labels, clear empty states, and user-friendly errors. Keep normal mileage updates nondecreasing and require an explicit correction flow for downward edits.

## Security and backend

- Never embed OpenAI keys, Discord webhook URLs, signing secrets, or private credentials in the iOS app or Git. Keep `.env` files out of commits.
- Use the separate GarageIQ-API server, not the legacy `Backend/` implementation, for current app chat and analysis. The base URL and session, chat, and analysis routes are centralized in `APIConfig`; use HTTPS except explicitly permitted Debug localhost.
- Send only necessary vehicle context and preserve explicit user consent for external AI sharing. Do not put VIN, plate, receipts, saved private notes, or individual service costs in the default AI snapshot. Conversation text and reviewed proposal details may contain user-provided sensitive information.
- Validate all external responses and typed proposals independently. Never commit state-changing AI proposals without user confirmation. Do not add autonomous deletion.
- Keep monitoring on the server and exclude credentials, full prompts/responses, VINs, plates, and private notes from monitoring.
- Do not push, deploy, alter billing/signing credentials, or submit to an app store without explicit authorization.
