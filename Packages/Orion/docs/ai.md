# Orion

## What it does

Orion is the in-house analytics SDK for the HEHA iOS app. It collects behavioural events (page loads, clicks, captures, errors, customer state changes) and submits them to the Orion analytics API. Events are cached locally via Core Data when offline and synchronized automatically when connectivity is restored or a periodic timer fires.

## Why it exists

Centralises all analytics instrumentation behind a single Swift package so the app target only needs to call `OrionEngine.shared.logEvent(...)`. The package owns session/visitor identity, offline queuing, API serialisation, and agent-code management.

## Key public types

| Type | Role |
|---|---|
| `OrionEngine` | Static namespace. Call `configure(_:)` at launch, then access `shared` for the engine instance. `setSessionAgentCode(_:)` safely overrides the agent code from a raw string (no-ops when unconfigured/invalid). |
| `OrionAnalyticsEngine` | Protocol defining the public API -- log events, identify users, submit feedback, read session/visitor IDs. Isolated to `@OrionActor`. |
| `OrionConfig` | Configuration passed to `configure` -- environment, app group, logging flags. |
| `OrionEnvironment` | `.production`, `.staging`, `.test`, `.development`. |
| `OrionEvent` | Enum of event types: `.load`, `.click(...)`, `.capture(...)`, `.focus(...)`, `.error(...)`, `.customerState(...)`, `.autoCapture(...)`. |
| `OrionEventPageInfo` | Page context attached to every event -- page type, system, resource, optional product type. Each instance generates its own UUID. |
| `OrionEventPageInfoProvider` | Protocol the app implements to supply current page info. Assigned to `engine.pageInfoProvider`. |
| `OrionEventActionObject` | Payload for click/capture/focus events -- name plus optional id, type, text, location, href, value. |
| `OrionEventPageType` | Extensible `RawRepresentable<String>` with static constants (`.home`, `.viewBookings`, `.tripDetails`, etc.). |
| `OrionEventPageSystem` | Enum: `.account`, `.landing`, `.manageBooking`, `.information`, `.heha`, `.easterEgg`. |
| `OrionEventProductType` | Extensible `RawRepresentable<String>` with constants like `.hotel`, `.spa`. |
| `AgentCode` | Validated 3-5 character alphanumeric code. Defaults differ for authenticated (`.defaultAuth` / `MBDS1`) vs unauthenticated (`.defaultUnauth` / `MBAP1`). |
| `OrionError` | `.pageInfoNotProvided`, `.apiRequest(raw:)`, `.addingToCache(raw:)`. |
| `@OrionActor` | Global actor that serialises all engine operations. |

## How to use it

```swift
// 1. Configure once at app launch (e.g. in AppDelegate)
await OrionEngine.configure(
    OrionConfig(
        environment: .production,
        appGroup: "group.com.example.app",
        loggingFlags: .default,
        initialSessionId: sharedAppSessionId
    )
)

// 2. Set a page info provider so the engine knows the current screen
OrionEngine.shared.pageInfoProvider = myProvider

// 3. Identify the user after login
await OrionEngine.shared.identify(userId)

// 4. Log events
await OrionEngine.shared.logEvent(.load)
await OrionEngine.shared.logEvent(
    .click(.init(name: "book_now_button", location: "home"))
)

// 5. Log with explicit page info (bypasses the provider)
await OrionEngine.shared.logEvent(.load, pageInfo: customPageInfo)
```

## Gotchas and constraints

- **Must call `OrionEngine.configure(_:)` before accessing `shared`** -- accessing `shared` without configuring triggers a `fatalError`.
- **`@OrionActor` isolation** -- all engine methods run on the `OrionActor` global actor. Call them from an `@OrionActor`-isolated context or use `await`.
- **Page info for `.load` events** -- load events always use freshly provided page info (either passed explicitly or fetched from `pageInfoProvider`). Non-load events reuse the most recent `currentPageInfo` to keep the page ID stable across interactions on the same screen.
- **`pageInfoProvider` must be set** -- if no provider is assigned and no explicit page info is passed, logging will fail with `OrionError.pageInfoNotProvided`.
- **Session ID expires after 24 hours** and is regenerated when the app returns to the foreground after expiry.
- **Initial session ID is configurable** via `OrionConfig.initialSessionId` so the app can share one session id with non-Orion integrations such as WebView cookies.
- **Offline resilience** -- events are cached to Core Data (in the app group container) and synced when the network comes back or every 5 seconds while online.
- **Dependencies** -- depends on sibling local packages `HXFoundation` and `HXNetworking`, plus the external `AnyCodable` (0.6.7).

- `OrionEngine.setContextAgentCode(_:)` — screen-scoped agent code (e.g. current trip); takes precedence over the session override while set, else MBDS1/MBAP1 auth defaults; nil clears.
