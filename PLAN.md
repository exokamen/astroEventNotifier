## Plan: Flutter Astronomy App — Phased Implementation

A notification-first astronomy app built in Flutter for **Android**, phased from easiest (local-only, deterministic computation) to hardest (real-time transient alerts requiring backend infrastructure). Uses `sweph` for ephemeris, `sgp4_sdp4` for satellites, Riverpod for state management, and a feature-first architecture.

**Open source on GitHub under the MIT license.**

---

### Phase 1 — Project Scaffold & Core Infrastructure
1. Initialize Flutter project in `astro_app/` with `flutter create` (Android only), add core dependencies: `flutter_riverpod`, `go_router`, `flutter_local_notifications`, `sweph`, `sgp4_sdp4`, `geolocator`, `dio`, `hive` (local storage).
2. Set up **feature-first folder structure** under `lib/src/features/` with features: `location`, `ephemeris`, `events`, `notifications`, `settings` — each containing `data/`, `domain/`, `application/`, and `presentation/` layers.
3. Implement the **location feature** — GPS permission flow, user location provider (Riverpod), manual location override.
4. Implement the **settings feature** — notification preferences model, event category toggles, magnitude thresholds, persisted via Hive.

### Phase 2 — Deterministic Events (Local Computation, No Backend)
5. Wrap `sweph` in an **ephemeris service** (`features/ephemeris/data/`) that initialises Swiss Ephemeris with bundled data files and exposes clean Dart methods for: Sun/Moon/planet positions, rise/set/transit times, and lunar phase computation.
6. Implement **lunar phases & meteor showers** as the first two event types — lunar phases computed locally via `sweph`, meteor shower peaks from a bundled static JSON calendar (sourced from IMO). These are the simplest events: no network, no real-time data.
7. Implement **planet rise/set/transit** events using iterative root-finding on altitude computed via `sweph`, filtered by the user's location and time window.
8. Implement **ISS pass predictions** — fetch TLEs from CelesTrak (simple HTTP GET, no auth), propagate orbits with `sgp4_sdp4`, compute visible passes (altitude + sunlit check) for the user's location.
9. Implement **eclipse predictions** — compute solar/lunar eclipses via `sweph` (search for eclipse events in a date range), determine local visibility using the user's coordinates.
10. Build the **event timeline UI** — a scrollable list of upcoming events sorted chronologically, with category icons, observability indicators (altitude, direction), and countdown timers.

### Phase 3 — Notifications & Background Scheduling
11. Implement **notification scheduling service** (`features/notifications/`) using `flutter_local_notifications` with timezone-aware scheduling — when the event list updates, schedule/cancel notifications based on user preferences (e.g., 1 hour before, 15 min before).
12. Add **background refresh** via `workmanager` — periodically recompute upcoming events and reschedule notifications, even when the app is closed. Handle ISS TLE refresh (every ~12 hours).

### Phase 4 — Semi-Dynamic Catalog Events
13. Add **comet & bright asteroid tracking** — fetch orbital elements from MPC JSON endpoint (daily background refresh via `workmanager`), compute positions and observability with `sweph`, surface new/bright objects as events.
14. Add **known exoplanet transits** — query NASA Exoplanet Archive TAP API for systems with known transit parameters, compute next transit mid-times visible from the user's location, targeted at amateur observers with larger scopes.

### Phase 5 — Real-Time Transients (Backend Required)
15. Build a **lightweight backend relay** (e.g., Python/FastAPI on Cloud Run) that subscribes to GCN Kafka streams and TNS feeds, filters by magnitude/type, and sends FCM push notifications to subscribed Android devices.
16. Integrate **Firebase Cloud Messaging** in the app to receive transient alerts (supernovae, GRBs, gravitational wave events), display them in a dedicated "Alerts" feed, and compute whether the source is above the user's horizon.
17. Add **solar flare / space weather alerts** — poll NOAA SWPC JSON API (`services.swpc.noaa.gov/json/`) from the background worker, notify on X-class flares or geomagnetic storm warnings. This can be client-side (no backend) since the API is free and simple.

### Phase 6 — Polish & Advanced Features
18. Add an **interactive sky map** (custom painter or `flutter_map` with celestial tile layer) showing current event positions relative to the user's horizon.
19. Implement **observability scoring** — combine altitude, Moon proximity, twilight phase, and optionally weather (OpenWeatherMap API) into a quality score per event.
20. Add **user experience tiers** — "Casual" mode (Moon, meteor showers, ISS, eclipses only) vs "Advanced" mode (exoplanet transits, comets, transient alerts) controlled from settings.
21. Implement **Observatory Mode** — a night-vision-safe theme toggled from settings (or quick-action in the app bar) that replaces all UI colors with deep red on near-black to preserve dark adaptation. Specifics:
    - Background: true black (`#000000`)
    - Primary text & icons: deep red (`#CC0000`) at full opacity
    - Secondary text: dim red (`#880000`)
    - Cards/surfaces: very dark gray (`#0A0A0A`) with subtle dark-red borders
    - Accent/interactive elements: muted red (`#AA0000`)
    - No white, blue, or bright colors anywhere — including splash effects, scrollbars, and the system navigation bar
    - Screen brightness auto-reduced (via `screen_brightness` plugin or Android `WindowManager`) when Observatory Mode is active
    - All charts, icons, and the future sky map must respect the red-only palette
    - Persisted in `UserSettings` via Hive; quick-toggle accessible without leaving the current screen

---

### Further Considerations
1. **`sweph` licensing** — `sweph` is AGPL-3.0. Since this project is open source, AGPL compliance is straightforward (source is public). However, AGPL is incompatible with MIT for combined works. Options: (a) dual-license the project as MIT for your own code but document the AGPL dependency clearly, or (b) license the whole project as AGPL-3.0. Alternatively, consider replacing `sweph` with pure-Dart astronomy routines in the future to stay fully MIT.
2. **Android only** — No iOS development. This is a hobby project and iOS development requires an Apple Developer account ($99/year) plus a Mac for building. Targeting Android keeps costs at zero.
3. **Offline-first priority** — Phases 1–3 work entirely offline after initial TLE fetch, which is a strong differentiator.
