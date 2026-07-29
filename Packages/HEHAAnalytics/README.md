# HEHAAnalytics

Analytics wrapper for HEHA. Dispatches events to one or more pluggable
`AnalyticsHandler` backends. Ships with an Orion backend
(`OrionAnalyticsHandler`) and an optional console logger
(`ConsoleAnalyticsHandler`). Also provides behavioural tracking SwiftUI
modifiers and the `StruggleHandler` observable type.

## Architecture

```
HEHAAnalytics (static dispatcher)
    -> [any AnalyticsHandler]
        -> OrionAnalyticsHandler
        -> ConsoleAnalyticsHandler
```

`HEHAAnalytics` is a no-op until `configure(handlers:)` is called, except
customer-state events are queued and flushed after configuration. Safe to call
tracking methods before boot completes.

## Setup

```swift
let orion = await OrionAnalyticsHandler.create(
    appGroup: "group.com.example.heha",
    launchTimestamp: AppDelegate.launchTimestamp,
    isProduction: BuildConfig.isProduction,
    authStateProvider: { authService.isAuthenticated }
)
HEHAAnalytics.configure(handlers: [orion])
```

Register `ConsoleAnalyticsHandler()` only when local console logging is wanted:

```swift
HEHAAnalytics.configure(handlers: [orion, ConsoleAnalyticsHandler()])
```

## Tracking Events

All methods are `@MainActor` static on `HEHAAnalytics`. Tracking methods do not
accept routing levels or tags; every event is sent to every configured handler.
`HEHAAnalytics.sessionId` is the universal app session id used by Orion events
and WebView cookies.

```swift
let sessionId = HEHAAnalytics.sessionId
HEHAAnalytics.trackPageLoad(path: "/trips", pageType: "your_trips")
HEHAAnalytics.trackClick(name: "book_now", value: "PMI")
HEHAAnalytics.trackError(message: "API timeout", code: "api-timeout", source: "TripService")
HEHAAnalytics.trackCustomerState(.authenticated)
HEHAAnalytics.identify("user-123")
```

## Behavioural Tracking

| Type / Extension | Purpose |
|---|---|
| `StruggleHandler` | `@Observable @MainActor` class accumulating struggle signals per screen. Call `reset()` on each new screen show. |
| `computeStruggleScore(rageTap:deadTap:uTurn:shallowScroll:quickExit:)` | Returns 0-100 struggle score from boolean signals. |
| `View.trackRageTap(handler:)` | Detects 3+ taps within 1.5 s and logs `rage_click`. |
| `View.trackScrollDepth(resetID:handler:)` | Tracks 25/50/75/100 percent scroll milestones. |
| `EnvironmentValues.struggleHandler` | Environment key to inject a `StruggleHandler` into a view hierarchy. |

```swift
ScrollView { ... }
    .trackScrollDepth(resetID: scrollDepthResetKey, handler: struggle)
    .trackRageTap(handler: struggle)
    .environment(\.struggleHandler, struggle)
```

## Custom Backends

Implement `AnalyticsHandler` to add a custom backend and register it via
`configure(handlers:)`.

```swift
@MainActor
public protocol AnalyticsHandler: AnyObject {
    func trackPageLoad(path: String, pageType: String?)
    func trackClick(name: String, value: String?)
    func trackCapture(name: String, value: String?)
    func trackAutoCapture(name: String, value: String?)
    func trackError(message: String, code: String, source: String, severity: String, customerFacing: Bool, recoverable: Bool, component: String, supplier: String?)
    func identify(_ id: String?)
    func trackCustomerState(_ state: CustomerState)
}
```

## Constraints

- All public API is `@MainActor`; call from the main thread.
- Every tracking method except customer-state silently no-ops until `configure(handlers:)` has been called.
- Customer-state events are queued until configuration, then flushed to configured handlers in call order.
- `trackScrollDepth` must be applied directly to a `ScrollView` because it uses `onScrollGeometryChange`.
- `OrionAnalyticsHandler` must be created via the async `create(...)` factory.
- Swift 6 strict concurrency is enforced.
