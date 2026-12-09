# Implementation Plan — Rider App (Ride-Hailing)

## 1. Goals
A production-style Flutter prototype for the rider side of a ride-hailing platform. It covers
the full booking and live-tracking lifecycle, uses Clean Architecture with Riverpod, talks REST
and WebSocket, posts local notifications for ride events, and handles the reliability edge cases
listed in the brief.

## 2. Key technical decisions
| Concern | Choice | Why |
|---|---|---|
| State management / DI | `flutter_riverpod` 3.x (`Notifier`, `AsyncNotifier`, `Provider`) | One tool for DI and state; easy to override in tests |
| Navigation | `go_router` | Declarative routes; ride status drives navigation |
| HTTP | `dio` + interceptors (auth, retry, idempotency, logging) | Interceptor pipeline, timeouts, pluggable adapter |
| Realtime | `web_socket_channel` behind a `SocketConnector` abstraction | The same protocol code runs against the real server and the in-app mock |
| Notifications | `flutter_local_notifications` | Ride status alerts (driver assigned, arrived, trip started/completed, driver cancelled) |
| Storage | `flutter_secure_storage` (token), `shared_preferences` (active ride id, settings) | Secrets kept apart from plain preferences |
| Connectivity | `connectivity_plus` + simulated network conditions | Offline banner, graceful failures |
| Maps | Custom-painted vector **mock map** | No API keys in the repo; works offline and in tests |
| Models | Hand-written DTOs with strict validation | Bad payloads raise `BadResponseException`, which becomes `UnexpectedResponseFailure` |
| Backend | `packages/ride_mock_backend` (pure Dart): one engine used by an **in-app Dio adapter** and a **standalone shelf HTTP+WS server** | Works without any setup, and can also run end-to-end over real sockets |

## 3. Layering (`lib/`)
```
app/            bootstrap, App widget, router, ride-flow coordinator
core/
  config/       AppConfig + Environment (dart-define / define-from-file)
  error/        AppException (data) -> Failure (domain) mapping
  network/      ApiClient, interceptors, retry policy, connectivity
  realtime/     socket connector, reconnecting WS client
  storage/      token storage, preferences
  notifications/ NotificationService (local notifications)
  lifecycle/    AppLifecycle stream abstraction
  theme/        design tokens + ThemeData
  widgets/      reusable design-system components
  utils/        Result type, formatters, geo helpers
features/
  auth/         mock token auth (login / refresh)
  location/     places search, pickup & destination selection
  ride/
    domain/     entities, RideStatus state machine, event reducer, repositories (abstract), use cases
    data/       DTOs, remote + realtime data sources, repository impl
    presentation/ controllers (Notifiers) + screens + widgets
  splash/       app initialization
```
Dependency rule: presentation → domain ← data. Domain is pure Dart with no Flutter or Dio imports.

## 4. Screens
Splash → Home (map + nearby drivers) → Location search (pickup/destination) → Ride options
(categories with fare + ETA) → Booking confirmation → Searching for driver → Driver assigned
(details + approaching driver) → Live trip tracking → Ride summary (fare breakdown + rating).
Every async screen has loading, empty and error states. `PopScope` handles back navigation on
the ride screens.

## 5. API contract (mock + real server)
`POST /api/auth/login`, `POST /api/auth/refresh`,
`POST /api/rides/estimate`, `POST /api/rides`, `GET /api/rides/{id}`,
`POST /api/rides/{id}/cancel`, `GET /api/drivers/nearby`, `WS /ws`.

## 6. Reliability design
- **Duplicate bookings:** the button is disabled while busy, the controller has an in-flight guard, an `Idempotency-Key` is created per booking attempt and reused on retry, and the server allows one active ride per rider (409 → resume that ride).
- **Inconsistent states:** a single source of truth (`ActiveRideController`). Events carry a monotonically increasing ride `version`. The pure `RideEventReducer` drops stale or duplicate events, rejects illegal transitions with the `RideStateMachine`, and triggers a REST resync when it sees a version gap.
- **Connection loss:** retries with exponential backoff and jitter (idempotent requests only), a reconnecting WebSocket with resubscribe and snapshot, an offline banner, and a retry path that keeps the same idempotency key.
- **Driver cancels after accepting:** the ride goes back to `searching`; the user gets a notification and an in-app notice.
- **Location updates stop:** a staleness watchdog shows a "location delayed" banner, falls back to REST polling, and reconnects the socket.
- **Background / foreground:** on resume the app resyncs over REST and reconnects; local notifications cover the time spent in the background; the active ride id is persisted so a cold start restores the ride.
- **Unexpected responses:** strict DTO parsing produces a typed failure and the UI shows an error state; unknown socket events are ignored.
- **Cancelling a completed ride:** a client-side `canCancel` guard, plus the server's 409 → resync and an explanatory message.

## 7. Mock scenarios (developer menu)
happy path · driver cancels after accepting · location updates stall · no drivers found ·
flaky network (503 then success) · lost response on create (idempotency demo) ·
malformed response · offline toggle · simulation speed.

## 8. Testing
Unit: fare calculator, fare-estimate use case, state machine, event reducer, retry policy and
error mapping, booking controller (duplicate taps, idempotent retry), cancellation (including
already completed). Widget: ride options screen states, booking button double-tap, searching
screen and driver-assigned UI reacting to realtime events.

## 9. Execution order
1. Scaffold, dependencies, lints, platform config (Android desugaring, notification permissions)
2. Mock backend package (engine, pricing, simulation, scenarios, shelf server)
3. Core (config, errors, network, realtime, storage, notifications, theme, widgets)
4. Domain → data → presentation for auth, location and ride
5. Router and ride-flow coordinator
6. Tests
7. README, architecture and API docs, screenshots
