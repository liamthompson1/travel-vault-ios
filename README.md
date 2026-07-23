# Countdown for iOS

A native iOS 26 countdown app designed around holidays, with support for any event.

## Included

- SwiftUI-only app UI using iOS 26 Liquid Glass, system navigation, controls, typography, and SF Symbols
- Guided holiday wizard inspired by HEHA's progressive trip wizard
- Production Traveller API flight search with recent-flight cards and outbound/return selection
- Holiday Extras email and one-time-code account creation during holiday setup
- Optional public Holiday Extras transfer-destination lookup for resorts, hotels, and attractions
- Offline local countdown creation for holidays, birthdays, weddings, festivals, milestones, and other events
- Optional yearly repeats for birthdays, anniversaries, and annual trips
- Photo-backed or gradient event artwork
- A custom iOS 26 app icon with default, dark, and tinted appearances
- Story (9:16), post (4:5), and square social cards rendered with `ImageRenderer` and shared with the native share sheet
- Configurable Home Screen and Lock Screen widgets using WidgetKit and App Intents
- Fully on-device reminders: milestones, weekly, daily, or every N days at a chosen time
- App Group persistence shared by the app and widget
- Deep links from widgets back to the selected event
- Notification taps route directly to the matching countdown

Photos are resized and compressed on-device, then stored in the shared App Group container so the widget and social card renderer can reuse them without uploading anything. Reminders use local `UserNotifications`; there is no push token or notification server.

## Build

Requirements: Xcode 26 and XcodeGen.

Create local configuration files before generating the project:

```sh
cp CountdownApp/Config/Staging.xcconfig.example CountdownApp/Config/Staging.xcconfig
cp CountdownApp/Config/Prod.xcconfig.example CountdownApp/Config/Prod.xcconfig
```

Add the appropriate Traveller and Firebase API keys to both local files. The populated `.xcconfig` files are deliberately ignored by Git.

```sh
make build
```

Open the generated `Countdown.xcodeproj` to run the app and widget.

## Signing

The sample uses these identifiers:

- App: `com.holidayextras.countdown`
- Widget: `com.holidayextras.countdown.widget`
- App Group: `group.com.holidayextras.countdown`

Select an Apple Development team for both targets and create/enable the matching App Group before installing on a physical device. Change the identifiers in `project.yml` and `Shared/SharedEventStorage.swift` if your provisioning setup uses different values.

## API notes

The checked-in example configs contain no credentials. `Debug-Prod` and `Release` use the production Traveller endpoint; tests use `Debug-Staging`.
