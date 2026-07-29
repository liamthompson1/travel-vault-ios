# Orion

Orion is the analytics SDK used by the HEHA iOS app. It captures behavioural events (page loads, clicks, captures, errors, customer state transitions) and delivers them to the Orion analytics API with automatic offline queuing and retry.

## Integration

Orion is a local Swift package included in the project via `project.yml`:

```yaml
packages:
  Orion:
    path: Packages/Orion
```

It depends on two sibling local packages (`HXFoundation`, `HXNetworking`) and one external package (`AnyCodable` 0.6.7). These are declared in `Package.swift` and resolved automatically.

## Setup

Configure the engine once at app launch before logging any events:

```swift
await OrionEngine.configure(
    OrionConfig(
        environment: .production,
        appGroup: "group.com.example.app",
        loggingFlags: .default,
        initialSessionId: sharedAppSessionId
    )
)
```

After configuration, the singleton is available via `OrionEngine.shared`.

## Public API overview

### OrionAnalyticsEngine (protocol)

The main interface, accessed through `OrionEngine.shared`. All methods are isolated to `@OrionActor`.

```swift
// Identify the current user (pass nil on logout)
engine.identify("user-id-123")

// Log a page load (uses pageInfoProvider for context)
engine.logEvent(.load)

// Log a click event
engine.logEvent(.click(.init(name: "cta_button", location: "home_hero")))

// Log a capture event with a value
engine.logEvent(.capture(.init(name: "search_query", value: "Paris hotels")))

// Log with explicit page info
engine.logEvent(.load, pageInfo: OrionEventPageInfo(
    type: .home,
    system: .landing,
    resource: OrionResource(
        protocol: "app",
        domain: "heha",
        path: "/home",
        search: "",
        hash: "",
        params: []
    )
))

// Submit user feedback
try await engine.submitFeedback("Great app!", url: someURL)

// Override the agent code for the current session
engine.setSessionAgentCode(AgentCode(rawValue: "ABCD1"))
```

### Event types

`OrionEvent` is an enum with the following cases:

| Case | Payload | Purpose |
|---|---|---|
| `.load` | None | Page/screen appeared |
| `.click(OrionEventActionObject)` | Action details | User tapped a UI element |
| `.capture(OrionEventActionObject)` | Action details | Value captured (form input, search term) |
| `.focus(OrionEventActionObject)` | Action details | Field received focus |
| `.autoCapture(OrionEventActionObject)` | Action details | Automatically captured interaction |
| `.error(OrionErrorEvent)` | Error details | Client or server error |
| `.customerState(OrionCustomerState)` | State enum | Auth state transition |

### Page info

Every event is tagged with an `OrionEventPageInfo` describing the current screen. You can either:

1. **Set a `pageInfoProvider`** on the engine -- it will be called automatically for each event.
2. **Pass page info explicitly** via `logEvent(_:pageInfo:)`.

Page info includes a `type` (`OrionEventPageType`), a `system` (`OrionEventPageSystem`), a `resource` (`OrionResource`), and an optional `productType` (`OrionEventProductType`).

### Agent codes

`AgentCode` represents a validated 3-5 character alphanumeric identifier used for attribution. Defaults are applied automatically based on authentication state (`MBDS1` for authenticated, `MBAP1` for unauthenticated). Override with `setSessionAgentCode(_:)` when a deep link or campaign provides one.

## Architecture notes

- **Offline-first**: events are persisted to Core Data in the shared app group container. A sync timer (5s) and network-reachability observer handle delivery.
- **Session management**: session IDs are UUIDs that expire after 24 hours. A new session is created on first launch and regenerated when the app foregrounds after expiry. Pass `initialSessionId` when another integration, such as WebView cookies, must share the same initial analytics session id.
- **Visitor identity**: a stable visitor ID is generated once and stored in the Keychain.
- **Concurrency**: all engine state is serialised on `@OrionActor`, a custom global actor.
