# AstroApp — Project Status

> Last updated: 12 February 2026

## Overall Progress

| Phase | Scope | Status |
|-------|-------|--------|
| **Phase 1** | Project scaffold, location feature, settings feature | ✅ Complete |
| **Phase 2** | Deterministic events (ephemeris, lunar, meteors, planet rise/set) | 🟡 Steps 5-7 complete (ISS & eclipses remain) |
| **Phase 3** | Notification scheduling, background refresh | ❌ Not started |
| **Phase 4** | Semi-dynamic catalog events (comets, asteroids, exoplanets) | ❌ Not started |
| **Phase 5** | Real-time transients (backend relay, FCM, solar flares) | ❌ Not started |
| **Phase 6** | Sky map, observability scoring, UX tiers | ❌ Not started |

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
- `AstroEvent` domain model (id, title, category, datetime, altitude, azimuth, magnitude)
- `UpcomingEventsNotifier` — **aggregates events** from lunar, meteor, and planet providers; filters by user-enabled categories; sorts chronologically
- `EventsScreen` UI with location banner, category icons (🌙 lunar, 🌍 planet, ✦ meteor), improved date formatting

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

### Stubs for Future Phases
- `EphemerisService` — empty, 5 Phase 2 TODOs
- `NotificationService` — empty, 4 Phase 3 TODOs

## Dependencies

| Category | Package | Version | Used in code? |
|----------|---------|---------|---------------|
| State | `flutter_riverpod` | ^3.2.1 | ✅ Yes |
| Routing | `go_router` | ^17.1.0 | ✅ Yes |
| Astronomy | `sweph` | ^3.2.1+2.10.3 | ❌ Declared, not yet used |
| Astronomy | `sgp4_sdp4` | ^0.1.0 | ❌ Declared, not yet used |
| Notifications | `flutter_local_notifications` | ^20.0.0 | ❌ Declared, not yet used |
| Location | `geolocator` | ^14.0.2 | ✅ Yes |
| Location | `permission_handler` | ^12.0.1 | ❌ Declared, not yet used directly |
| Network | `dio` | ^5.9.1 | ❌ Declared, not yet used |
| Storage | `hive` / `hive_flutter` | ^2.2.3 | ✅ Yes |
| Storage | `path_provider` | ^2.1.5 | ✅ Yes (via hive_flutter) |
| Utils | `intl` | ^0.20.2 | ❌ Declared, not yet used |

## Test Coverage

- **5 unit tests** covering `GeoLocation` and `UserSettings` domain models
- No widget tests, provider tests, or integration tests yet
- Test file: `test/widget_test.dart`

## Open TODOs in Code

| Tag | Count | Location |
|-----|-------|----------|
| `TODO(phase2)` | 6 | `ephemeris_service.dart`, `events_provider.dart` |
| `TODO(phase3)` | 4 | `notification_service.dart` |

## Known Issues & Technical Debt

1. **`sweph` AGPL-3.0 vs MIT license** — `sweph` is AGPL-licensed. The project is MIT. Since this is open source the AGPL obligation (source availability) is met, but the licenses are technically incompatible for combined distribution. Options: dual-license, switch project to AGPL, or replace `sweph` with pure-Dart routines long-term.
2. **No sweph asset files bundled** — the `flutter:` assets section in `pubspec.yaml` is empty. Ephemeris data files must be bundled before `EphemerisService` can work in Phase 2.
3. **Code generation unavailable** — `freezed`, `riverpod_generator`, `json_serializable`, and `riverpod_lint` have unresolvable version conflicts with the current SDK + `sweph` combination. All models and providers are hand-written.
4. **`LocationScreen` routing inconsistency** — pushed via `Navigator.push()` from Settings rather than being a named GoRouter route.
5. **README not customized** — still the default Flutter template.
6. **No CI/CD** — no GitHub Actions workflows configured.

## Next Up: Phase 2

Phase 2 will implement deterministic astronomical event computation:
1. Initialize `sweph` with bundled ephemeris data files
2. Implement lunar phase computation
3. Bundle a static meteor shower calendar (IMO data)
4. Compute planet rise/set/transit times
5. ISS pass predictions via `sgp4_sdp4` + CelesTrak TLEs
6. Eclipse search
7. Wire all event sources into `UpcomingEventsNotifier`
8. Populate the event timeline UI
