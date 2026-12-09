# API contract

This is the contract between the rider app and the backend. The mock backend in `packages/ride_mock_backend` implements it, both inside the app and as a standalone server (`dart run bin/server.dart`).

## Conventions

- **Base URL** comes from `API_BASE_URL`, and the **WebSocket URL** from `WS_URL`.
- **Auth:** every endpoint except `/api/auth/*` needs `Authorization: Bearer <accessToken>`. On a 401 the client refreshes the token once and replays the request.
- **Money** is always an integer in **minor units**, with a `currency` field; for example, `6750` with `"AED"` means AED 67.50.
- **Times** are ISO-8601 UTC strings. Durations are integers in seconds, in fields ending in `Seconds`.
- **Coordinates** are `{"lat": number, "lng": number}`.
- **Idempotency:** `POST /api/rides` and `POST /api/rides/{id}/cancel` **require** an `Idempotency-Key` header. Repeating a request with the same key returns the original result. The client reuses one key for every retry of the same booking.
- **Versioning:** every ride has a monotonically increasing `version`, and every realtime event carries the version it produced. Clients ignore anything with `version <= current`.

### Error shape

```json
{ "error": { "code": "ACTIVE_RIDE_EXISTS", "message": "You already have an active ride", "details": { "rideId": "ride_123" } } }
```

| HTTP | Code | When |
|---|---|---|
| 400 | `VALIDATION_ERROR`, `IDEMPOTENCY_KEY_REQUIRED` | The request is malformed or the key is missing |
| 401 | `UNAUTHORIZED`, `INVALID_REFRESH_TOKEN` | The token is missing, expired or invalid |
| 404 | `RIDE_NOT_FOUND`, `NOT_FOUND` | Unknown ride or endpoint |
| 409 | `ACTIVE_RIDE_EXISTS` | The rider already has a non-terminal ride; `details.rideId` identifies it |
| 409 | `RIDE_ALREADY_COMPLETED`, `RIDE_IN_PROGRESS` | The ride can no longer be cancelled; `details.status` gives its status |
| 410 | `ESTIMATE_EXPIRED` | The estimate is older than its `expiresAt` (5 minutes) |
| 422 | `TRIP_TOO_SHORT`, `OUT_OF_SERVICE_AREA`, `CATEGORY_UNAVAILABLE` | Business-rule violation |
| 503 | `SERVICE_UNAVAILABLE` | Temporary; the client retries with backoff |

Client-side retry policy: GET requests, POSTs with an `Idempotency-Key`, and the side-effect-free estimate POST are retried on timeouts, connection errors, 408, 429, 502, 503 and 504. The client makes up to 3 retries with exponential backoff and jitter, and honours `Retry-After`.

---

## Auth (mock)

### `POST /api/auth/login`
```json
// request
{ "phone": "+971500000000" }
// 200
{ "accessToken": "…", "refreshToken": "…", "expiresIn": 1800,
  "user": { "id": "rider_…", "name": "Demo Rider", "phone": "+971500000000" } }
```

### `POST /api/auth/refresh`
```json
{ "refreshToken": "…" }   // → same shape as login
```

---

## Rides

### `POST /api/rides/estimate`

```json
// request
{ "pickup": { "lat": 25.1972, "lng": 55.2744 }, "destination": { "lat": 25.0780, "lng": 55.1340 } }

// 200
{
  "estimateId": "est_…",
  "expiresAt": "2026-12-09T10:05:00.000Z",
  "distanceMeters": 26000,
  "durationSeconds": 3120,
  "currency": "AED",
  "route": [ { "lat": 25.19, "lng": 55.27 }, … ],
  "options": [
    {
      "category": "economy",            // economy | comfort | xl | premium
      "displayName": "Economy",
      "description": "Affordable everyday rides",
      "capacity": 4,
      "available": true,
      "nearbyDrivers": 5,
      "surgeMultiplier": 1.0,
      "pickupEtaSeconds": 60,
      "fare": { "minAmount": 6750, "maxAmount": 8150, "currency": "AED" }
    }
  ]
}
```

A fare is `base + perKm × km + perMin × min`, multiplied by the surge multiplier and adjusted up to the category minimum, plus the booking fee. Results are rounded to 50 minor units. The quoted range runs from 95% to 115% of that value, to allow for traffic and route variance.

### `POST /api/rides`

Headers: `Idempotency-Key: <uuid>` (required).

```json
// request
{
  "estimateId": "est_…",
  "category": "economy",
  "paymentMethod": "cash",
  "pickup":      { "lat": 25.1972, "lng": 55.2744, "name": "Current location", "address": "…" },
  "destination": { "lat": 25.0780, "lng": 55.1340, "name": "Dubai Marina Walk", "address": "…" }
}
// 201 → Ride
```

### `GET /api/rides/{id}` → `Ride`

### `POST /api/rides/{id}/cancel`

Headers: `Idempotency-Key` (required). Body: `{ "reason": "Changed my plans" }`, which is optional.

- Cancelling an already-cancelled ride returns `200` with the same ride.
- Cancelling a `completed` ride returns `409 RIDE_ALREADY_COMPLETED`.
- Cancelling an `in_progress` ride returns `409 RIDE_IN_PROGRESS`.
- Cancelling after the driver has arrived charges a cancellation fee, which appears in `finalFare`.

### `Ride`

```json
{
  "id": "ride_…",
  "status": "driver_arriving",
  "version": 5,
  "category": "economy",
  "paymentMethod": "cash",
  "pickup":      { "lat": …, "lng": …, "name": "…", "address": "…" },
  "destination": { "lat": …, "lng": …, "name": "…", "address": "…" },
  "route": [ { "lat": …, "lng": … } ],
  "distanceMeters": 26000,
  "durationSeconds": 3120,
  "fareEstimate": { "minAmount": 6750, "maxAmount": 8150, "currency": "AED" },
  "driver": {
    "id": "drv_…", "name": "Fatima K.", "rating": 4.8, "phone": "+9715…", "photoUrl": null,
    "category": "economy",
    "vehicle": { "make": "Nissan", "model": "Sunny", "color": "Black", "plate": "V 82420" }
  },
  "driverLocation": { "lat": …, "lng": …, "heading": 135.0 },
  "etaSeconds": 120,
  "finalFare": null,
  "cancellation": null,
  "createdAt": "…",
  "updatedAt": "…"
}
```

`status` is one of `requested`, `searching`, `driver_assigned`, `driver_arriving`, `driver_arrived`, `in_progress`, `completed` or `cancelled`.

The allowed transitions are listed in `lib/features/ride/domain/logic/ride_state_machine.dart`. `completed` and `cancelled` are terminal. The only backwards transition allowed is from an assigned state back to `searching`, which happens when the driver cancels and the ride is re-dispatched.

`finalFare` is set when the ride is completed, or when a cancellation incurs a fee:

```json
{ "currency": "AED", "baseFare": 500, "distanceFare": 4750, "timeFare": 1553, "surgeAmount": 0,
  "minimumFareAdjustment": 0, "bookingFee": 300, "cancellationFee": 0, "total": 7100,
  "surgeMultiplier": 1.0, "distanceMeters": 26000, "durationSeconds": 3120 }
```

`cancellation`: `{ "by": "rider" | "driver" | "system", "reason": "…", "fee": 0 }`

---

## Drivers

### `GET /api/drivers/nearby?lat=…&lng=…&radius=4000&category=economy`

`radius` and `category` are optional.

```json
{ "drivers": [ { "id": "drv_…", "category": "economy", "location": { "lat": …, "lng": … },
                 "heading": 90.0, "etaSeconds": 180 } ] }
```

---

## Realtime (WebSocket)

Connect to `WS_URL?token=<accessToken>`. Frames are JSON text.

**Client → server**

```json
{ "type": "subscribe",   "rideId": "ride_…" }
{ "type": "unsubscribe", "rideId": "ride_…" }
{ "type": "ping" }
```

**Server → client**

```json
{ "type": "subscribed", "rideId": "ride_…" }
{ "type": "pong" }
{ "type": "error", "code": "UNAUTHORIZED", "message": "…" }
{ "type": "event", "event": {
    "id": "evt_42", "rideId": "ride_…", "type": "driver.location", "version": 9,
    "occurredAt": "…", "data": { … } } }
```

| Event `type` | `data` |
|---|---|
| `ride.snapshot` | `{ "ride": Ride }`. Sent right after every `subscribe`, so a reconnect always converges to the server's state. |
| `driver.assigned` | `{ "status", "driver", "driverLocation", "etaSeconds" }` |
| `driver.location` | `{ "location": { "lat", "lng", "heading" }, "etaSeconds" }` |
| `ride.status_changed` | `{ "status", "etaSeconds"? }` |
| `driver.cancelled` | `{ "status": "searching", "driverId", "reason" }`. The ride is re-dispatched. |
| `ride.completed` | `{ "status": "completed", "finalFare" }` |
| `ride.cancelled` | `{ "status": "cancelled", "cancellation", "finalFare"? }` |

Delivery is **at least once**, and order is not guaranteed across reconnects. The client therefore follows these rules:

1. It drops events whose `version` is not greater than the ride's current version.
2. It drops status changes that the state machine doesn't allow.
3. On a version gap, it applies the event if it is legal and then fetches `GET /api/rides/{id}`.
4. It ignores unknown event types, for forward compatibility.

Heartbeat: the client sends `ping` every 15 s and reconnects if it gets no `pong` within 8 s. Reconnects use exponential backoff from 1 s to 15 s with jitter, and the client re-subscribes after each one.

---

## Mock-only controls

| Header | Values | Effect |
|---|---|---|
| `X-Mock-Scenario` | `happy_path`, `driver_cancels`, `location_stall`, `no_drivers`, `flaky_network`, `lost_response`, `malformed_response` | Applies to rides created with this header |
| `X-Mock-Speed` | e.g. `1`, `4`, `20` | Speeds up the ride lifecycle simulation |

The in-app developer menu sets both headers.
