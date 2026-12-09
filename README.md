# Ryde — Ride-hailing rider app (Flutter)

A rider app for booking a ride, covering every step from choosing a destination to the trip summary. It is built with **Flutter**, **Riverpod**, **clean architecture**, a **REST + WebSocket** backend contract, and **local notifications** for ride updates.

It runs without any setup or API keys. A realistic mock backend runs inside the app by default. The same backend can also run as a standalone HTTP + WebSocket server, so the real networking stack can be exercised end to end.

<p>
<img src="docs/screenshots/02_home.png" width="160"/>
<img src="docs/screenshots/04_ride_options.png" width="160"/>
<img src="docs/screenshots/07_driver_assigned.png" width="160"/>
<img src="docs/screenshots/09_live_tracking.png" width="160"/>
<img src="docs/screenshots/10_ride_summary.png" width="160"/>
</p>

---

## Contents

1. [Quick start](#1-quick-start)
2. [Features](#2-features)
3. [Architecture](#3-architecture)
4. [API integration and mock backend](#4-api-integration-and-mock-backend)
5. [Reliability: duplicate and inconsistent ride states](#5-reliability-duplicate-and-inconsistent-ride-states)
6. [Edge cases](#6-edge-cases)
7. [Testing](#7-testing)
8. [Screenshots](#8-screenshots)
9. [Known limitations](#9-known-limitations)
10. [Future improvements](#10-future-improvements)
11. [AI tools disclosure](#11-ai-tools-disclosure)

---

## 1. Quick start

**Requirements:** Flutter 3.50+ (Dart 3.14+), and Xcode or Android Studio for a simulator or emulator.

```sh
flutter pub get
flutter run --dart-define-from-file=config/dev.json
```

### Environments

The configuration is injected at build time with `--dart-define-from-file`, so no URLs or credentials appear in the source code.

| File | Backend | Use it for |
|---|---|---|
| `config/dev.json` | Mock backend inside the app (default) | Day-to-day development and demos. Needs no network. |
| `config/local.json` | Real HTTP and WebSocket calls to the standalone mock server | Exercising the real Dio and WebSocket stack |
| `config/prod.json.example` | A real API | Template only. Copy it to `config/prod.json`, which is git-ignored. |

Keys: `APP_ENV`, `USE_MOCK_BACKEND`, `API_BASE_URL`, `WS_URL`, `ENABLE_DEV_TOOLS`, `ENABLE_HTTP_LOGS`.

`USE_MOCK_BACKEND` is a compile-time constant. Because of that, the in-app mock is tree-shaken out of builds that talk to a real server.

### Running against the standalone mock server

```sh
cd packages/ride_mock_backend
dart pub get
dart run bin/server.dart --port 8080 --speed 1.0     # --speed 5 = lifecycle 5× faster
```

Then, from the project root:

```sh
flutter run --dart-define-from-file=config/local.json
```

`config/local.json` points at `10.0.2.2`, which is how the Android emulator reaches the host. For the iOS simulator, change both URLs to `localhost`. Cleartext HTTP is allowed only for those two hosts: Android uses `network_security_config.xml` and iOS uses `NSAllowsLocalNetworking`.

To try the server with curl:

```sh
TOKEN=$(curl -s -X POST localhost:8080/api/auth/login -H 'content-type: application/json' \
  -d '{"phone":"+971500000000"}' | sed -E 's/.*"accessToken":"([^"]+)".*/\1/')
curl -s -X POST localhost:8080/api/rides/estimate -H "authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' \
  -d '{"pickup":{"lat":25.1972,"lng":55.2744},"destination":{"lat":25.0780,"lng":55.1340}}'
```

### Developer menu

Builds with `ENABLE_DEV_TOOLS=true` show a tune button on the map screens. It opens a menu with these controls:

- **Scenario** for the next booking: happy path, driver cancels, location stall, no drivers, flaky network, lost booking response, or malformed responses.
- **Simulation speed**: 1×, 2× or 4×.
- **Offline mode**, which makes every request and the socket fail the way a dropped connection would.
- **Slow network**, which makes responses exceed the receive timeout.
- **Expire the access token**, to exercise token refresh.

---

## 2. Features

| Requirement | Where it is implemented |
|---|---|
| Splash | `features/splash`. It bootstraps the session, then restores any ride that is still active. |
| Home with map | `HomeScreen`. A custom-painted map with nearby drivers refreshed every 8 seconds. |
| Pickup and destination selection | `LocationSearchScreen`. Debounced, race-safe search with recent and popular places. |
| Ride categories | `RideOptionsScreen`: Economy, Comfort, XL and Premium, with capacity and surge badges. |
| Fare and ETA | Fare range, pickup ETA, trip distance and duration (`POST /api/rides/estimate`). |
| Booking confirmation | `BookingConfirmationScreen`. Duplicate-safe confirm button. |
| Searching for a driver | `SearchingDriverScreen`. A pulse animation and a cancel action. |
| Driver assigned | `DriverAssignedScreen`. Driver card, vehicle, plate and live ETA badge. |
| Live tracking | `RideTrackingScreen`. Animated driver marker, route, progress and arrival time. |
| Summary | `RideSummaryScreen`. Final fare breakdown and rating. |
| Local notifications | `flutter_local_notifications` for driver assigned, arrived, trip started, completed, driver cancelled, and ride cancelled by the system. Tapping a notification deep-links to the right screen. |
| Responsive | `MapPanelLayout` uses a bottom sheet on phones and a side panel at 840 dp and wider. Content width is capped on large screens. |
| Design system | `core/theme` (tokens, theme) and `core/widgets` (buttons, panels, state views, banners, map). |
| Loading, empty and error states | Skeletons, `EmptyView`, `ErrorView` with retry, and offline or realtime-health banners. |
| Back button | Routes the user can't leave (searching, live ride) intercept back and ask for confirmation. The router's redirect stops deep links from reaching screens that don't match the current ride state. |

---

## 3. Architecture

Each feature folder follows **clean architecture**, and dependencies point inward:

```
presentation  ──▶  domain  ◀──  data
(widgets,          (entities,       (DTOs, remote/realtime/local
 Riverpod           repository       data sources, repository
 controllers)       contracts,       implementations)
                    use cases,
                    pure logic)
```

- **Domain** is pure Dart, with no Flutter, Dio or JSON. It holds immutable entities (`Ride`, `FareEstimate`, `Money` in minor units, and others), repository interfaces, use cases (`GetFareEstimate`, `RequestRide`, `CancelRide`, `GetRide`, `WatchRide`, `GetNearbyDrivers`), and the two pieces of logic that keep ride state correct: `RideStateMachine` and `RideEventReducer`.
- **Data** implements the repositories. DTOs parse JSON strictly through `JsonReader`, which throws `BadResponseException` instead of failing with a `TypeError` deep in the UI. Repositories return `Result<T>` (`Ok` / `Err(Failure)`), so callers never handle raw exceptions.
- **Presentation** uses Riverpod 3 `Notifier` and `AsyncNotifier` controllers. Widgets only render state and dispatch intents.
- **Dependency injection** is done with Riverpod providers (`core/di/core_providers.dart` plus one `*_providers.dart` per feature). Tests swap implementations with `overrides`.

```
lib/
├── app/                 # App widget, bootstrap, go_router, RideFlowCoordinator
├── core/
│   ├── config/          # AppConfig from --dart-define
│   ├── di/              # Core providers (Dio, socket, storage, notifications…)
│   ├── error/           # Sealed AppException (data) and Failure (domain)
│   ├── network/         # ApiClient, interceptors (auth, retry, logging), JsonReader
│   ├── realtime/        # Reconnecting WebSocket client
│   ├── notifications/   # LocalNotificationService
│   ├── lifecycle/       # Foreground/background stream
│   ├── storage/         # Secure token storage
│   ├── mock/            # Adapters that plug the mock backend into Dio/socket
│   ├── theme/ widgets/  # Design system
│   └── utils/           # Result, formatters
├── features/
│   ├── auth/            # Mock token auth with single-flight refresh
│   ├── location/        # Place search, recent places
│   ├── ride/            # Estimate, booking, realtime, tracking, summary
│   ├── splash/
│   └── dev_tools/
packages/ride_mock_backend/   # Pure-Dart mock server (used in-app and standalone)
```

### Main flow

`ActiveRideController` is the single source of truth for the current ride. It is the only object that books, cancels, resyncs or applies realtime events.

`RideFlowCoordinator`, at the app level, watches the ride's status, derives the route it should be on, and navigates only when that derived route changes. Screens therefore never push each other based on events; the ride state drives navigation. This removes a whole class of bugs such as double navigation and stale screens after a resync.

### Networking stack (Dio)

`AuthInterceptor` attaches the bearer token. On a 401 it refreshes the token once (single-flight, so concurrent 401s share one refresh) and replays the request.

`RetryInterceptor` uses exponential backoff with jitter and honours `Retry-After`. It only retries requests that are safe to repeat:

- GET requests
- POSTs that carry an `Idempotency-Key`
- POSTs explicitly marked side-effect free, such as the fare estimate

It retries on timeouts, connection errors, 408, 429, 502, 503 and 504.

`DioErrorMapper` converts errors to `AppException`, and `mapExceptionToFailure` converts those to user-facing `Failure`s. The timeouts are 8 s to connect and 10 s for sending and receiving.

### Realtime (WebSocket)

`RealtimeClient` keeps a single connection open and sends a heartbeat (ping every 15 s, with an 8 s timeout). When the connection drops it reconnects with exponential backoff and jitter (1 s up to 15 s) and re-subscribes to the active ride. On every subscribe the server sends a `ride.snapshot`, so a reconnect always converges to the server's truth.

---

## 4. API integration and mock backend

The full contract is in **[docs/API.md](docs/API.md)**. In summary:

| Method | Path | Notes |
|---|---|---|
| POST | `/api/auth/login` | Mock auth. `{phone}` → `{accessToken, refreshToken, expiresIn, user}` |
| POST | `/api/auth/refresh` | `{refreshToken}` → new tokens |
| POST | `/api/rides/estimate` | `{pickup, destination}` → an estimate with a quote per category. The estimate expires after a few minutes. |
| POST | `/api/rides` | **Requires `Idempotency-Key`.** `{estimateId, category, paymentMethod, pickup, destination}` → `Ride` (201) |
| GET | `/api/rides/{id}` | The authoritative ride state, including its `version` |
| POST | `/api/rides/{id}/cancel` | **Requires `Idempotency-Key`.** Returns 409 `RIDE_ALREADY_COMPLETED` or `RIDE_IN_PROGRESS` when the ride can't be cancelled |
| GET | `/api/drivers/nearby?lat&lng&radius&category` | `{drivers: [...]}` |
| WS | `/ws?token=…` | Messages: `subscribe`, `unsubscribe`, `ping`. Events: `ride.snapshot`, `driver.assigned`, `driver.location`, `ride.status_changed`, `driver.cancelled`, `ride.completed`, `ride.cancelled` |

Errors use a single shape: `{"error": {"code", "message", "details"?}}`.

**Mock backend (`packages/ride_mock_backend`).** This is pure Dart with deterministic pricing, a driver fleet, and a ride lifecycle simulation: searching → assigned → arriving (with location ticks) → arrived → in progress → completed with a final fare. It runs in two ways:

- **Inside the app:** `MockBackendAdapter` is a Dio `HttpClientAdapter` and `MockSocketConnector` an in-memory channel. Requests still go through every interceptor, serialization step and error-mapping path, exactly as they would against a real server.
- **As a standalone server:** `bin/server.dart` serves real HTTP and WebSocket traffic using shelf.

You choose a scenario per request with the `X-Mock-Scenario` header and the simulation speed with `X-Mock-Speed`. The developer menu sets both.

---

## 5. Reliability: duplicate and inconsistent ride states

These are the guarantees the app enforces, and where each one lives.

**1. One booking per user intent (client side).**

- `ActiveRideController.requestRide` has a synchronous in-flight guard, so repeated taps are no-ops.
- The confirm button also shows a loading state and disables itself.
- *Test:* rapid taps produce exactly one `requestRide` call. There is a widget test and a controller test for this.

**2. One ride per idempotency key (server side).**

- Every booking carries an `Idempotency-Key`. The key is generated once per **booking signature** (estimate id, category and payment method; the estimate already fixes the pickup and destination). Retrying the same booking, whether automatically or through "Try again", reuses the same key.
- If the first response was lost (a timeout after the server had already created the ride), the retry returns **the same ride** instead of creating a second one.
- Changing the booking produces a new key.
- *Test:* the lost-response scenario creates exactly one ride.

**3. At most one active ride.** The server rejects a second booking with 409 `ACTIVE_RIDE_EXISTS` and includes the existing ride's id. The client then **restores that ride** instead of showing an error.

**4. Versioned, ordered state.** Every ride carries a monotonically increasing `version`, and every realtime event carries the version it produced. `RideEventReducer` is a pure function with these rules:

- It drops events with `version <= current`, so duplicates, replays after a reconnect, and out-of-order delivery do nothing.
- It rejects status changes that `RideStateMachine` doesn't allow; for example, nothing can follow `completed` except a snapshot.
- When it detects a **gap** (`version > current + 1`), it applies the event if it is legal and requests a REST **resync**. A resync is single-flight and takes `GET /api/rides/{id}`, the authoritative state.
- REST responses and snapshots go through the same version comparison. A slow `GET` can therefore never overwrite a newer realtime update.

**5. Terminal states are final.**

- **Cancelling a completed ride:** the cancel button is hidden once the trip starts. If a race still happens, the server's 409 (`RIDE_ALREADY_COMPLETED` or `RIDE_IN_PROGRESS`) triggers a resync, and the UI moves to the true state (the summary, for example) instead of showing a generic error.
- **Late events after cancel or complete** are ignored by the reducer.

**6. Navigation is derived from state.** `RideFlowCoordinator` maps the ride status to a route. The router's redirect blocks navigation that doesn't match the state, so the screen can never disagree with the ride.

**7. Survives an app restart.** The active ride id is saved locally. On launch the splash screen restores it from `GET /api/rides/{id}` and reconnects realtime.

---

## 6. Edge cases

| Scenario | Behaviour |
|---|---|
| **Internet lost during booking** | The request is retried with the same idempotency key. If it still fails, the confirmation screen shows "You're offline" with **Try again**, which reuses the same key, so there is no duplicate. An offline banner appears, and when connectivity returns the realtime socket reconnects and the ride resyncs. |
| **Multiple taps on Book** | The in-flight guard, the disabled loading button and the idempotency key ensure exactly one booking. |
| **Driver cancels after accepting** | `driver.cancelled` arrives, the ride goes back to `searching` (re-dispatch), and the rider sees a snackbar and a notification ("Your driver cancelled"). Navigation returns to the searching screen. Dev scenario: *Driver cancels*. |
| **Location updates stop** | A watchdog marks the location stale after 6 s without an update. The rider sees "Driver location delayed — reconnecting…", the socket reconnects, and the app polls `GET /api/rides/{id}` every 3 s until fresh data arrives. The marker stays at the last known position. Dev scenario: *Location stall*. |
| **App backgrounded or foregrounded** | Local notifications report status changes while the app is in the background. On resume the controller resyncs over REST and reconnects the socket, so anything missed is applied with the version rules. |
| **Unexpected API response** | Strict DTO parsing returns `UnexpectedResponseFailure`, which shows a friendly error with retry; the app doesn't crash. Unknown realtime event types are ignored for forward compatibility. Dev scenario: *Malformed responses*. |
| **Cancelling a completed ride** | The UI doesn't offer it. A 409 from a race is resolved by a resync to the true state (see §5.5). |
| **No drivers available** | The search times out on the server, and the ride is cancelled by the system with a reason. The rider sees an explanation and can book again. |
| **Token expiry** | A 401 triggers a single-flight refresh and the request is replayed. Being offline during a refresh doesn't sign the user out. |
| **Flaky network (503s)** | Requests that are safe to repeat are retried with backoff. Dev scenario: *Flaky network*. |

---

## 7. Testing

```sh
flutter analyze
flutter test                      # unit, widget and integration tests (~90)
```

| Area | File |
|---|---|
| Fare estimation (pricing, surge, rounding, DTO → domain) | `test/features/ride/domain/fare_estimation_test.dart` |
| Status transitions and the reducer (duplicates, stale events, gaps, terminal states) | `test/features/ride/domain/ride_status_transitions_test.dart` |
| API errors (mapping, retry, idempotency, 401 refresh, timeouts, malformed bodies) | `test/core/network/api_error_handling_test.dart` |
| Booking flow and cancellation (controller: guard, key reuse, conflicts, resync, staleness) | `test/features/ride/presentation/active_ride_controller_test.dart` |
| DTO parsing | `test/features/ride/data/ride_dtos_test.dart` |
| Full booking flow through the real stack against the mock backend (all scenarios) | `test/integration/booking_flow_test.dart` |
| **Widget tests** (ride options loading/error/empty, rapid-tap booking, booking error, live driver UI, stale-location banner, summary) | `test/widget/ride_screens_test.dart` |

To run a single suite, for example: `flutter test test/widget`.

### End-to-end run on a device (also produces the screenshots)

```sh
open -a Simulator    # or start an Android emulator
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/app_flow_test.dart \
  --dart-define-from-file=config/dev.json
```

This drives the real app from splash to summary, opens the developer menu, simulates going offline, and writes `docs/screenshots/*.png`.

---

## 8. Screenshots

| | | | |
|---|---|---|---|
| ![](docs/screenshots/01_splash.png) Splash | ![](docs/screenshots/02_home.png) Home | ![](docs/screenshots/03_location_search.png) Location search | ![](docs/screenshots/04_ride_options.png) Categories, fare and ETA |
| ![](docs/screenshots/05_booking_confirmation.png) Confirmation | ![](docs/screenshots/06_searching_driver.png) Searching | ![](docs/screenshots/07_driver_assigned.png) Driver assigned | ![](docs/screenshots/08_driver_arrived.png) Driver arrived |
| ![](docs/screenshots/09_live_tracking.png) Live tracking | ![](docs/screenshots/10_ride_summary.png) Summary | ![](docs/screenshots/11_developer_menu.png) Developer menu | ![](docs/screenshots/12_offline_error_state.png) Offline error state |

---

## 9. Known limitations

- **Mock map.** The map is a custom-painted stylised grid, not Google Maps or Mapbox, so the project needs no API keys. Routes are synthetic paths rather than road-snapped directions.
- **Fixed current location.** The app doesn't use GPS or location permissions; the rider's location is a fixed point in Dubai.
- **Offline place catalogue.** Search covers a built-in list of Dubai places, not a geocoding API.
- **The idempotency key lives in memory.** If the app is killed mid-booking, the next attempt uses a new key. This is mitigated by the server's one-active-ride rule and by restoring the ride on launch, but persisting the pending key would close the gap fully.
- **Background updates.** While the app is backgrounded, the OS may suspend the socket. Updates resume on foreground; there is no push (FCM/APNs) in this scope.
- **Payments and rating.** Payment is cash only, and the rating isn't sent to a backend.
- **Auth** is a mock phone-based token. There is no OTP or registration UI.
- **English only, light theme only.**

## 10. Future improvements

- Real maps SDK with road routing, and a geocoding or places API.
- Push notifications (FCM/APNs) for reliable background updates; a foreground service or Live Activity during trips.
- Persist pending booking intents (idempotency key and request) so a kill-and-relaunch resumes exactly.
- Real payment methods, receipts, ride history, scheduled rides and promo codes.
- Code generation for models (`freezed`/`json_serializable`) as the API surface grows. The DTOs are hand-written here to keep parsing strict and explicit.
- Localization (`intl` ARB), dark theme, and a wider accessibility audit.
- Observability: crash reporting, structured logs, and metrics on retries and resyncs.
- Golden tests for the design system, and running integration tests in CI on emulators.

---

## 11. AI tools disclosure

This project was developed with the help of **Claude Code** (Anthropic's AI coding assistant, Claude Opus model). It helped plan the architecture (see `docs/PLAN.md`), generate and refactor code, write tests and documentation, and run the analyzer, tests and simulator-driven screenshot capture. I reviewed and directed the output, and I'm responsible for the submitted code.

No API keys, passwords or production credentials are committed. `config/prod.json` and other local secrets are git-ignored.
