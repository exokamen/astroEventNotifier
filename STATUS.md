# StarGAZER — Project Status

> Last updated: 4 March 2026

## Overall Progress

| Phase | Scope | Status |
|-------|-------|--------|
| **Phase 1** | Project scaffold, location feature, settings feature | ✅ Complete |
| **Phase 2** | Deterministic events (ephemeris, lunar, meteors, planet rise/set, ISS, eclipses, timeline UI) | ✅ Complete |
| **Phase 3** | Notification scheduling, background refresh | ✅ Complete |
| **Phase 4** | Semi-dynamic catalog events (comets, asteroids, exoplanets, variable stars) | ✅ Complete |
| **Phase 5** | Online catalog updates (WiFi-only auto-update, mobile data toggle, staleness indicators) | ✅ Complete |
| **Phase 6** | Real-time transients (GitHub Actions backend, FCM, solar flares) | 🔧 In progress |
| **Phase 7** | Polish & advanced features (sky map, observatory mode, observability scoring) | ❌ Not started |

## Phase 1 — What's Implemented

### Project Infrastructure
- Flutter 3.38.5 / Dart 3.10.4, Android-only
- MIT license, open source
- Feature-first folder structure under `lib/src/features/`
- Dark theme (deep indigo, Material 3)
- GoRouter with bottom NavigationBar shell (Events, Settings)
- Riverpod v3 (`Notifier` API) for state management
- Hive for local persistence
- Static analysis: **0 issues**
- Unit tests: **5/5 passing**

### Location Feature (`features/location/`)
- `GeoLocation` domain model with JSON serialization and equality
- `LocationService` wrapping `geolocator` with permission handling
- Hive persistence of last-known location
- `LocationNotifier` (Riverpod) — loads saved, supports GPS fetch and manual entry
- `LocationScreen` UI — GPS button, manual lat/lon/alt/name entry with validation

### Settings Feature (`features/settings/`)
- `EventCategory` enum (10 categories: lunar phases → transients)
- `UserSettings` model — enabled categories, notification lead times, min altitude, limiting magnitude
- `SettingsRepository` persisting to Hive as JSON
- `SettingsNotifier` (Riverpod) — toggle categories, adjust thresholds
- `SettingsScreen` UI — category switches, altitude/magnitude sliders, about section

### Events Feature (`features/events/`) — Scaffold Only
- `AstroEvent` domain model (id, title, category, datetime, altitude, azimuth, magnitude) with full JSON serialization
- `EventCacheRepository` — persists computed event list to Hive so background worker can read it without Riverpod/Flutter engine
- `UpcomingEventsNotifier` — **aggregates events** from lunar, meteor, planet, ISS, and eclipse providers; filters by user-enabled categories; sorts chronologically; **caches results** to Hive on every successful computation
- `EventsScreen` UI with location banner, category icons (🌙 lunar, 🌍 planet, ✦ meteor, 🛰 ISS, 🔭 eclipse), date formatting, and expandable detail rows (altitude, azimuth, magnitude)

### Ephemeris Feature (`features/ephemeris/`) — Phase 2 Steps 5-7
- **`EphemerisService`** — full wrapper around `sweph` (Swiss Ephemeris):
  - Initialization with bundled `.se1` data files via Flutter rootBundle
  - Julian Day ↔ DateTime conversion
  - Ecliptic, equatorial, and horizontal (alt/az) position computation
  - Rise/set/upper-meridian transit times for any celestial body
  - Lunar illumination and elongation
  - Upcoming lunar phase search via bisection (New, 1st Q, Full, Last Q)
  - Apparent magnitude for planets
- **`ephemerisProvider`** — Riverpod singleton + `FutureProvider` for lazy init
- **`LunarPhasesNotifier`** — produces `AstroEvent` list for next 8 lunar phases
- **`MeteorShowerEventsNotifier`** — parses bundled JSON (14 major IMO showers), generates `AstroEvent` list for current + next year peaks
- **`PlanetEventsNotifier`** — computes rise/set/transit for Sun, Moon, Mercury, Venus, Mars, Jupiter, Saturn over a 7-day window from user location
- **`MeteorShower`** domain model with `fromJson` parser
- **`meteor_showers.json`** — bundled static calendar (Quadrantids through Ursids)

### ISS Feature (`features/iss/`) — Phase 2 Step 8
- **`IssPass`** domain model — startUtc, endUtc, maxUtc, maxElevationDeg, maxAzimuthDeg, `duration` getter
- **`IssService`** — fetches ISS TLE from CelesTrak (`stations.txt`), computes visible passes via SGP4 orbit propagation with configurable min-elevation threshold
- **`IssPassesNotifier`** — Riverpod provider that fetches TLE, computes passes over 72-hour window, filters for sunlit visibility (sun altitude < -6° at max elevation), produces `List<AstroEvent>` with `EventCategory.issPasses`

### Eclipse Feature (`features/ephemeris/application/`) — Phase 2 Step 9
- **`EclipseEventsNotifier`** — searches for next 3 solar eclipses and next 3 lunar eclipses visible from user location using `Sweph.swe_sol_eclipse_when_loc()` and `Sweph.swe_lun_eclipse_when_loc()`
- Eclipse type classification: Total/Annular/Hybrid/Partial Solar; Total/Partial/Penumbral Lunar
- Includes sun/moon altitude and azimuth at maximum eclipse

### Stubs for Future Phases
- `EphemerisService` — empty, 5 Phase 2 TODOs

### Notification Feature (`features/notifications/`) — Phase 3 Step 11
- **`NotificationService`** — full implementation of `flutter_local_notifications`:
  - Initializes timezone database + `FlutterLocalNotificationsPlugin`
  - `scheduleAll()` — cancels existing notifications, reschedules for every upcoming event × every lead time, respecting enabled categories and `notificationsEnabled` toggle
  - Per-category Android notification channels (e.g., `astro_lunarPhases`, `astro_issPasses`)
  - Caps at 490 pending alarms (Android limit ≈ 500)
  - `AndroidScheduleMode.inexactAllowWhileIdle` for battery-friendly scheduling
- **`notificationServiceProvider`** — Riverpod `Provider`, overridden in `main.dart` with pre-initialized instance
- **`notificationSchedulerProvider`** — Riverpod `Provider<void>` that watches `upcomingEventsProvider` + `settingsProvider`, calls `scheduleAll()` on every change; eagerly activated by `StarGazerApp`
- **Settings integration** — `notificationsEnabled` toggle + lead-time chip picker in SettingsScreen
- **Android manifest** — `SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED` permissions + boot/scheduled notification receivers

### Background Refresh Feature (`features/background/`) — Phase 3 Step 12
- **`background_refresh_service.dart`** — top-level `callbackDispatcher()` for WorkManager:
  - Runs in a headless isolate without Flutter engine / Riverpod
  - Re-opens Hive boxes, reads cached events + settings
  - Reschedules local notifications via `NotificationService.scheduleAll()`
  - `registerBackgroundRefresh(intervalHours)` / `cancelBackgroundRefresh()` helpers
- **`backgroundRefreshProvider`** — Riverpod `Provider<void>` that watches settings and registers/cancels the periodic WorkManager task; eagerly activated in `StarGazerApp`
- **Settings integration** — `backgroundRefreshHours` field in `UserSettings` (default 6h), radio-button picker in SettingsScreen (Disabled, 1h, 3h, 6h, 12h, 24h)
- **Architecture note** — full ephemeris recomputation (sweph FFI + assets) only runs in-app; background worker uses the last cached event list to keep notifications aligned

## Dependencies

| Category | Package | Version | Used in code? |
|----------|---------|---------|---------------|
| State | `flutter_riverpod` | ^3.2.1 | ✅ Yes |
| Routing | `go_router` | ^17.1.0 | ✅ Yes |
| Astronomy | `sweph` | ^3.2.1+2.10.3 | ✅ Yes — EphemerisService |
| Astronomy | `sgp4_sdp4` | ^0.1.0 | ✅ Yes — IssService (ISS pass prediction) |
| Notifications | `flutter_local_notifications` | ^20.0.0 | ✅ Yes — NotificationService (scheduled alarms) |
| Timezone | `timezone` | ^0.10.1 | ✅ Yes — TZDateTime for scheduled notifications |
| Background | `workmanager` | ^0.9.0+3 | ✅ Yes — periodic background notification refresh |
| Location | `geolocator` | ^14.0.2 | ✅ Yes |
| Location | `permission_handler` | ^12.0.1 | ❌ Declared, not yet used directly |
| Network | `dio` | ^5.9.1 | ✅ Yes — IssService (CelesTrak TLE fetch) |
| Storage | `hive` / `hive_flutter` | ^2.2.3 | ✅ Yes |
| Storage | `path_provider` | ^2.1.5 | ✅ Yes (hive_flutter, EphemerisService) |
| Utils | `intl` | ^0.20.2 | ❌ Declared, not yet used |

## Test Coverage

- **20 unit tests** passing
  - `test/widget_test.dart` — GeoLocation and UserSettings domain models (5 tests)
  - `test/phase2_test.dart` — MeteorShower model, AstroEvent model, JSON parsing, IssPass model, EventCategory display names (15 tests)
- No widget tests, provider tests, or integration tests yet
- EphemerisService / IssService tested indirectly (require FFI / network for full integration)

## Open TODOs in Code

| Tag | Count | Location |
|-----|-------|----------|
| `TODO(phase2)` | 0 | Steps 5-7 completed |
| `TODO(phase3)` | 0 | Steps 11-12 completed |

## Known Issues & Technical Debt

1. **`sweph` AGPL-3.0 vs MIT license** — `sweph` is AGPL-licensed. The project is MIT. Since this is open source the AGPL obligation (source availability) is met, but the licenses are technically incompatible for combined distribution.
2. **Code generation unavailable** — `freezed`, `riverpod_generator`, `json_serializable`, and `riverpod_lint` have unresolvable version conflicts. All models and providers are hand-written.
3. **`LocationScreen` routing inconsistency** — pushed via `Navigator.push()` from Settings rather than being a named GoRouter route.
4. **README not customized** — still the default Flutter template.
5. **No CI/CD** — no build/test GitHub Actions workflows configured (transient polling workflow added in Phase 6).
6. **EphemerisService not testable in `flutter test`** — requires FFI native library; needs integration tests or an on-device test runner.

## Next Up: Phase 4

Phase 3 (complete):
1. ~~Schedule local notifications for upcoming events using `flutter_local_notifications`~~ ✅
2. ~~Background refresh via WorkManager~~ ✅
3. ~~Notification lead-time preferences integration from UserSettings~~ ✅
4. ~~Notification channel/category management (per EventCategory)~~ ✅

Phase 4 (Semi-dynamic catalog events):
1. ~~Comet ephemeris computation and event generation~~ ✅
2. ~~Asteroid near-Earth approach predictions~~ ✅
3. ~~Uranus & Neptune added to tracked planets~~ ✅
4. ~~Exoplanet transit predictions~~ ✅
5. ~~Variable star maxima — predict brightness peaks for RR Lyrae, Cepheids, Miras, eclipsing binaries, and 2,659 other periodic variables from bundled GCVS catalog~~ ✅
6. ~~Catalog data fetching and caching~~ ✅ (see Phase 5)

## Phase 5 — Online Catalog Updates ✅

Daily catalog updates to keep comet discoveries, asteroid orbital elements, and TLE data fresh.

1. ~~**WiFi-only auto-update (default)**~~ ✅ — Silent catalog refresh on app launch via `CatalogUpdateService` + `ConnectivityService` (`connectivity_plus`). Updates MPC comet elements and ISS TLE.
2. ~~**"Allow mobile data" toggle**~~ ✅ — `allowMobileData` field in `UserSettings`, toggle in Settings > Data & Updates. Background WorkManager task uses `NetworkType.unmetered` (WiFi) or `NetworkType.connected` (any) based on this setting.
3. ~~**Large-download prompt**~~ N/A — Current catalogs are <1 MB each. Infrastructure supports it via `CatalogUpdateResult.skipped` when on mobile without permission.
4. ~~**"Last updated" indicator**~~ ✅ — Settings > Data & Updates shows freshness summary + per-catalog detail sheet. "Update Now" button forces a refresh with snackbar feedback.
5. ~~**Graceful staleness**~~ ✅ — Staleness banner on events screen ("Catalog data is X days old") shown when oldest catalog > 7 days. All services fall back to bundled/cached data on network failure.

## Phase 6 — Real-Time Transients 🔧

GitHub Actions polling backend + FCM push notifications for transient alerts.

### Backend (`scripts/backend/`) ✅
- **`poll_all.py`** — main entry point, runs two poll cycles per GitHub Actions invocation (~2.5 min effective latency)
- **`poll_gcn.py`** — consumes GCN Notices via `gcn-kafka` (Kafka stream) from two topic families: `gcn.notices.*` (JSON) and `gcn.classic.text.*` (Swift BAT, Fermi GBM). Classifies by topic name (GRB, GW, FRB, supernova). Enhanced coordinate extraction from multiple field names and nested objects. Alert URLs link to GCN mission pages (individual notice URLs 404). Offsets managed by Kafka consumer group.
- **`poll_tns.py`** — polls IAU Transient Name Server for newly classified transients (optional, requires free bot API key)
- **`poll_noaa.py`** — polls NOAA SWPC for solar flares (all classes) and planetary Kp index (geomagnetic storms). No API key needed.
- **`send_fcm.py`** — sends per-type FCM topic messages with full event metadata in the data payload
- **`state.py`** — persists last-seen watermarks in a private GitHub Gist
- **`event_types.py`** — shared event type definitions and FCM topic names
- **`requirements.txt`** — `requests`, `beautifulsoup4`, `firebase-admin`, `gcn-kafka`

### GitHub Actions Workflow ✅
- **`.github/workflows/poll_transients.yml`** — runs every 5 min on `schedule`, manual trigger via `workflow_dispatch`
- Secrets needed: `FCM_SERVICE_ACCOUNT`, `STATE_GIST_ID`, `GIST_TOKEN`, `GCN_CLIENT_ID` / `GCN_CLIENT_SECRET` (from gcn.nasa.gov), optionally `TNS_API_KEY` / `TNS_BOT_ID` / `TNS_BOT_NAME`

### GCN Event Types (all user-selectable)
| Type key | FCM Topic | Description |
|----------|-----------|-------------|
| `grb` | `astro_gcn_grb` | Gamma-Ray Bursts |
| `gw` | `astro_gcn_gw` | Gravitational Waves |
| `neutrino` | `astro_gcn_neutrino` | Neutrinos |
| `xray` | `astro_gcn_xray` | X-ray Transients |
| `frb` | `astro_gcn_frb` | Fast Radio Bursts |
| `supernova` | `astro_gcn_supernova` | Supernovae |
| `optical` | `astro_gcn_optical` | Optical Transients |
| `other` | `astro_gcn_other` | Other Transients |

### Still TODO
- [ ] Firebase project setup (Android `google-services.json`, FCM service account)
- [ ] Flutter `firebase_messaging` + `firebase_core` integration
- [ ] FCM topic subscription based on user settings (per GCN type toggle)
- [ ] Magnitude threshold setting — client-side filtering of incoming alerts
- [ ] Alerts feature screen (`lib/src/features/alerts/`)
- [ ] Settings UI — GCN type toggles + magnitude slider
- [ ] GitHub Gist creation for state persistence
- [ ] GitHub repo secrets configuration

## Planned UX Improvements

1. **Event Detail Screen** — Tap an event card to see a full-detail view with RA/Dec, precise alt/az, duration, time until/since meridian transit, object info, and more (details TBD).
2. **Better Visual Assets** — Custom icons / illustrations for planets, meteor showers, eclipses, ISS, and other event categories instead of generic Material icons.
