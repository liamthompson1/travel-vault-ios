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
customer-state events are queued and flushed in order after configuration. Safe
to call tracking methods before boot completes.

## Boot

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

## Public API

All methods are `@MainActor` static on `HEHAAnalytics`. Tracking methods do not
accept routing levels or tags; every event is sent to every configured handler.

### Configuration

- `configure(handlers: [any AnalyticsHandler])` - register handlers; call once at startup.
- `sessionId` - universal app session id; Orion attaches it to analytics events and app WebViews inject it into HX session cookies.

### Tracking

- `trackPageLoad(path:pageType:)`
- `trackClick(name:value:)`
- `trackCapture(name:value:)`
- `trackAutoCapture(name:value:)`
- `trackError(message:code:source:severity:customerFacing:recoverable:component:supplier:)`
- `trackCustomerState(_:)` - queued before configuration so launch-time auth
  state is not dropped
- `identify(_:)`
- `setSessionAgentCode(_:)` - overrides the session agent code from a raw string (e.g. an affiliate `agentCode` on a deep link). Forwards to `OrionEngine.setSessionAgentCode`; no-ops when unconfigured or the value is `nil`/invalid, so a missing value can't wipe an earlier agent code.
- `pageTypeString(path:pageType:) -> String` - resolves page type without tracking.
- `currentPageType: String` - most recently tracked page type.

## ConsoleAnalyticsHandler

Prints every event it receives to the Xcode console. It has no tag filtering and
is only active when explicitly registered in `configure(handlers:)`.

Output format:

```
[Analytics] identify sessionId=abc123 id=user-123
[Analytics] error sessionId=abc123 code=socket-error severity=error ...
```

## AnalyticsHandler Protocol

Implement to provide a custom backend. Register via `configure(handlers:)`.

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

## OrionAnalyticsHandler

Wraps the Orion engine. Create via the async factory; do not use `init` directly.

- Fires `app_launch_time` auto-capture on first home page load.
- Fires device context (device model, app version, font scale, jailbreak, ATT status) once on first home load.
- Updates `CurrentPageTracker` on every page load so Orion attaches correct page context to all subsequent events.

## Types

- `CustomerState` - `.authenticated`, `.unrecognised`, `.recognisedWithEmail`, `.recognisedWithAccount`.
- `StruggleHandler` - `@Observable @MainActor` class accumulating struggle signals per screen. Properties: `hadRageTap`, `hadDeadTap`, `reachedScrollDepth25`, `lastTappedElement`. Call `reset()` on each new story show.
- `computeStruggleScore(rageTap:deadTap:uTurn:shallowScroll:quickExit:) -> Int` - returns 0-100 struggle score.

## Behavioural Tracking View Modifiers

- `View.trackRageTap(handler:)` - detects 3+ taps within 1.5 s and logs `rage_click`.
- `View.trackScrollDepth(resetID:handler:)` - tracks 25/50/75/100 percent scroll milestones.
- `EnvironmentValues.struggleHandler: StruggleHandler?` - injects a `StruggleHandler` into the view hierarchy.

```swift
ScrollView { ... }
    .trackScrollDepth(resetID: scrollDepthResetKey, handler: struggle)
    .trackRageTap(handler: struggle)
    .environment(\.struggleHandler, struggle)
```

## Error Codes

The `code` parameter on `trackError` is validated by the collector schema.
Violations are silently rejected, and the event never appears in the analytics
tables.

Rules:

- Lowercase letters, digits, and hyphens only; no underscores, spaces, or other characters.
- 3-20 characters.
- Use hyphens as word separators: `"otp-verify-failed"` not `"otp_verify_failed"`.

Pattern: `^[\da-z\-]{3,20}$`

```swift
// Correct
HEHAAnalytics.trackError(..., code: "identify-failed", ...)
HEHAAnalytics.trackError(..., code: "socket-error", ...)

// Wrong - underscore, rejected by schema
HEHAAnalytics.trackError(..., code: "identify_failed", ...)

// Wrong - too long (> 20 chars)
HEHAAnalytics.trackError(..., code: "complete-profile-failed", ...)
```

Do not pass dynamic or user-generated strings as the `code`; it must be a fixed
string literal or a local variable holding one of a known set of fixed literals.

## Notes

- All public API is `@MainActor`.
- `OrionAnalyticsHandler` dispatches all Orion calls onto `@OrionActor` via `Task`; calls are non-blocking.
- `trackScrollDepth` must be applied directly to a `ScrollView` because it uses `onScrollGeometryChange`.
- Customer-state events are queued until configuration, then flushed to the
  configured handlers in call order.
- Adding a new handler type: implement `AnalyticsHandler`, pass an instance to `configure(handlers:)`.
- Dependencies: `Orion`, `HXFoundation` (both local packages).

- `setContextAgentCode(_:)` — screen-scoped (trip) agent code carried on subsequent events; above session override while set, else defaults; nil clears.
