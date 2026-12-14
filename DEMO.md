# GarageIQ final presentation demo

## Before presenting

Open `GarageIQ.xcodeproj` in Xcode, choose the GarageIQ scheme and an available iOS 17+ iPhone simulator, and run the app. Open Settings and choose **Add Sample Vehicle** to create and select a labeled vehicle with realistic mileage history, service records, and reminders; your existing data stays in place. For AI, verify internet access and warm up the deployed Render backend in advance; a free instance can take about a minute to start. Live sample chat, analysis, and reminder proposals succeeded on December 13, 2026. Notification permission is optional.

## Walkthrough

1. **Introduce the problem.** GarageIQ helps vehicle owners track service history, upcoming work, mileage, and spending across vehicles.
2. **Garage.** Open Garage from the Home screen. Add a vehicle with year, make, model, current mileage, vehicle use, and expected weekly or monthly driving mileage. Edit a field, then add or select another vehicle. Explain that deletion requires confirmation and also removes that vehicle's records and reminders.
3. **Dashboard and mileage.** Select a vehicle and show its specifications, confirmed mileage, recent services, and due reminders. Open **Vehicle Insights** to show monthly spending and the mileage graph. Explain that the graph is a local projection, not a live reading or a vehicle-health score.
4. **Maintenance.** Add a service with date, mileage, and optional cost and shop. Open the details, search or filter the history, edit it, optionally attach a receipt from Photos, and show its effect on spending. A past service mileage does not automatically replace the current odometer.
5. **Reminders.** Add a date or mileage reminder, optionally enable an alert, and show it on the Dashboard. Edit the reminder, then use Complete & Record to enter the actual service. Explain that mileage alert dates depend on a forecast and that reminders remain in the app when notifications are denied.
6. **Persistence.** Close and relaunch the app, then show that the vehicle, history, and reminder are still present. Identify SwiftData as local persistence; the assistant session is stored separately in Keychain.
7. **AI analysis and chat.** From the Dashboard select **Analyze My Vehicle**, review the sharing notice, and request an analysis. Show the structured recommendations and explain their limitations. In Chat, select the vehicle and ask, “When was my last oil change?”
8. **Reviewed action.** Ask the assistant to propose a reminder or record for the selected vehicle. Show the review card, then save or dismiss it. Explain that the app validates proposals and requires user confirmation before making a change.
9. **Architecture.** Explain the flow: SwiftUI app → HTTPS GarageIQ API → OpenAI. The API holds the OpenAI key; saved vehicle data stays on the device. The assistant sends disclosed context only after consent. Explain NavigationStack/TabView, SwiftData relationships, Swift Charts, URLSession, and UserNotifications.
10. **Offline fallback.** If AI is unavailable, show the connection message and continue with local vehicle, service, and reminder screens. Do not claim that an AI reply was successful if the backend is offline.

Finish by mentioning next steps: device and migration testing, vehicle photos, broader accessibility review, backend abuse protections, and release signing/privacy work.
