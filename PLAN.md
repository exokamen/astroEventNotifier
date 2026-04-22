## Plan: StarGAZER — Phased Implementation

StarGAZER (GCN Alerts, Zenith Events & Reminders) — a notification-first astronomy app built in Flutter for **Android**, phased from easiest (local-only, deterministic computation) to hardest (real-time transient alerts requiring backend infrastructure). Uses `sweph` for ephemeris, `sgp4_sdp4` for satellites, Riverpod for state management, and a feature-first architecture.

**Open source on GitHub under the MIT license.**

---

### Phase 1 — Project Scaffold & Core Infrastructure

1.  Initialize Flutter project with `flutter create` (Android only), add core dependencies: `flutter_riverpod`, `go_router`, `flutter_local_notifications`, `sweph`, `sgp4_sdp4`, `geolocator`, `dio`, `hive` (local storage).
2.  Set up **feature-first folder structure** under `lib/src/features/` with features: `location`, `ephemeris`, `events`, `notifications`, `settings` — each containing `data/`, `domain/`, `application/`, and `presentation/` layers.
3.  Implement the **location feature** — GPS permission flow, user location provider (Riverpod), manual location override.
4.  Implement the **settings feature** — notification preferences model, event category toggles, magnitude thresholds, persisted via Hive.

### Phase 2 — Deterministic Events (Local Computation, No Backend)

5.  Wrap `sweph` in an **ephemeris service** (`features/ephemeris/data/`) that initialises Swiss Ephemeris with bundled data files and exposes clean Dart methods for: Sun/Moon/planet positions, rise/set/transit times, and lunar phase computation.
6.  Implement **lunar phases & meteor showers** as the first two event types — lunar phases computed locally via `sweph`, meteor shower peaks from a bundled static JSON calendar (sourced from IMO). These are the simplest events: no network, no real-time data.
7.  Implement **planet rise/set/transit** events using iterative root-finding on altitude computed via `sweph`, filtered by the user's location and time window.
8.  Implement **ISS pass predictions** — fetch TLEs from CelesTrak (simple HTTP GET, no auth), propagate orbits with `sgp4_sdp4`, compute visible passes (altitude + sunlit check) for the user's location.
9.  Implement **eclipse predictions** — compute solar/lunar eclipses via `sweph` (search for eclipse events in a date range), determine local visibility using the user's coordinates.
10.  Build the **event timeline UI** — a scrollable list of upcoming events sorted chronologically, with category icons, observability indicators (altitude, direction), and countdown timers.

### Phase 3 — Notifications & Background Scheduling

11.  Implement **notification scheduling service** (`features/notifications/`) using `flutter_local_notifications` with timezone-aware scheduling — when the event list updates, schedule/cancel notifications based on user preferences (e.g., 1 hour before, 15 min before).
12.  Add **background refresh** via `workmanager` — periodically recompute upcoming events and reschedule notifications, even when the app is closed. Handle ISS TLE refresh (every ~12 hours).

### Phase 4 — Semi-Dynamic Catalog Events

13.  Add **comet & bright asteroid tracking** — fetch orbital elements from MPC JSON endpoint (daily background refresh via `workmanager`), compute positions and observability with `sweph`, surface new/bright objects as events. ✅ **Done** — bundled catalog of 4 bright asteroids (Ceres, Pallas, Juno, Vesta via `seas_18.se1`) and 7 notable comets (Halley, Encke, Giacobini-Zinner, Wirtanen, 67P, Pons-Brooks, Tsuchinshan-ATLAS) with full Keplerian orbit solver. Online catalog refresh deferred to Phase 5.
     -   Also added **Uranus & Neptune** to tracked planets. ✅
14.  Add **known exoplanet transits** — query NASA Exoplanet Archive TAP API for systems with known transit parameters, compute next transit mid-times visible from the user's location, targeted at amateur observers with larger scopes.
15.  Add **variable star maxima** — predict brightness peaks for RR Lyrae, Cepheids, and other bright periodic variables from a bundled/fetched catalog of epochs + periods.

### Phase 5 — Online Catalog Updates

16.  **WiFi-only auto-update (default)** — On app launch / background refresh, fetch updated catalogs (MPC orbital elements, new comets, ISS TLE, etc.) silently over WiFi. No user interaction needed.
     
17.  **"Allow mobile data" toggle** — Off by default in Settings. When enabled, updates proceed on any connection, subject to the size guard below.
     
18.  **Large-download prompt** — If a pending update exceeds a configurable threshold (default ~10 MB), show a dialog on app open:
     
     > *"A 12 MB catalog update is available. Download over mobile data?"***[Not Now]** · **[Download]**
     
     Applies only when on mobile data. WiFi downloads always proceed silently.
     
19.  **"Last updated" indicator** — Display the timestamp of the last successful catalog sync in Settings, so the user knows how fresh their data is.
     
20.  **Graceful staleness** — If updates fail (no connectivity, server down), the app continues with the bundled/cached catalog. Show a subtle banner: *"Catalog data is X days old."*
     

### Phase 6 — Real-Time Transients (Backend Required)

21.  Build a **GitHub Actions polling backend** (`scripts/backend/`) that runs every 5 minutes (two cycles per run for ~2.5 min effective latency), consuming GCN Notices (via `gcn-kafka`), polling TNS, and NOAA SWPC for new transient events. State is persisted in a private GitHub Gist (GCN offsets are managed by Kafka consumer groups). **No pre-filtering** — all events are classified by type and forwarded via FCM topic messages. The backend is 100% free on public repos.
     -   **GCN event types** (user toggles each independently): Gamma-Ray Bursts, Gravitational Waves, Neutrinos, X-ray Transients, Fast Radio Bursts, Supernovae, Optical Transients, Other.
     -   **TNS** (optional, requires free bot API key): newly classified transients.
     -   **NOAA SWPC**: solar flares (all classes) and geomagnetic storms (Kp index).
22.  Integrate **Firebase Cloud Messaging** in the app — subscribe to per-type FCM topics (`astro_gcn_grb`, `astro_gcn_gw`, etc.) based on user settings. Display alerts in a dedicated "Alerts" feed and compute whether the source is above the user's horizon.
     -   User can **enable/disable each GCN event type** individually (all-on / all-off supported).
     -   User sets a **magnitude threshold** — the app filters incoming alerts client-side.
23.  **Testing & validation** for Phase 6:
     -   **Unit tests**: `TransientAlert.fromFcmData()` with GCN / NOAA / TNS payloads, `AlertType.fromEventType()` mapping, `AlertRepository` add/dedup/markRead/cap, `UserSettings` round-trip with `enabledAlertTypes` / `alertMagnitudeThreshold`, magnitude-filter logic.
     -   **Backend integration** (local Python): `python poll_all.py --once` without FCM credentials logs "would send" for each alert — verifies polling + classification.
     -   **FCM end-to-end** (device): Create Firebase project, register Android app, download `google-services.json`, send test topic message from Firebase Console, verify alert appears in Alerts tab.
     -   **Topic subscription verification**: Toggle types on/off in Settings, confirm subscribe/unsubscribe in logcat, verify persistence across restarts.
     -   **Edge cases**: 500+ alert cap trimming, first-launch default settings migration, background notification tap opens alert, graceful degradation without `google-services.json`.
24.  Add **solar flare / space weather alerts** — NOAA SWPC data is polled by the same GitHub Actions backend. Solar flare class and Kp index are included in FCM payloads for client-side filtering.

> **TODO**: TNS account (wis-tns.org) is awaiting moderator approval. Once approved, add `TNS_API_KEY`, `TNS_BOT_ID`, and `TNS_BOT_NAME` to the GitHub Actions secrets.

### Phase 7 — Polish & Advanced Features

25.  ✅ Add an **interactive sky map** (custom painter or `flutter_map` with celestial tile layer) showing current event positions relative to the user's horizon.
26.  ✅ Implement **observability scoring** — combine altitude, Moon proximity, twilight phase, and optionally weather (OpenWeatherMap API) into a quality score per event.
27.  ✅ Add an **observability graph** showing altitude over time with event markers — plot time on the x-axis and object altitude on the y-axis for the event duration, with markers for event start, middle, and end. **ENHANCED**: Added RA/Dec fallback so all events with known coordinates (exoplanets, variable stars, comets, asteroids) get the graph; added airmass mode toggle on the chart (Y-axis inverted, 1.0–2.5 range); replaced "Object" label with "Target" throughout.
28. ✅ **Google Crashlytics** — Added `firebase_crashlytics: ^5.1.0` dependency. Crashlytics Gradle plugin (`com.google.firebase.crashlytics` v3.0.4) applied in `android/settings.gradle.kts` and `android/app/build.gradle.kts`. In `main.dart`: `FlutterError.onError` forwards Flutter framework errors, `PlatformDispatcher.instance.onError` catches async fatal errors. Both wired inside the existing Firebase try/catch so it degrades gracefully without `google-services.json`. 
29. ✅ **Three themes** — Dark (default deep-indigo on black), Light (indigo seed, `Brightness.light`), and Observatory (deep red `#CC0000` on true black `#000000`) selectable from Settings. `AppThemeMode` enum persisted in Hive. All three themes reflected across: app bar, navigation bar, cards, switches, sliders, chips, scrollbars, expansion tiles, tab bar, system navigation bar. All charts (finder chart, altitude/airmass chart, transit light curve) have theme-aware `ChartColors` palettes. All detail screens (event, alert, references) use `colorScheme.*` instead of hardcoded `Colors.white*` / `Colors.cyanAccent`. Links and interactive text use `colorScheme.primary` (indigo in dark/light, red in observatory). Progress bars in observatory mode use the red palette. Observability bars turn fully red in observatory mode. Settings switching performance improved — downstream providers now use `.select()` to only rebuild when the fields they actually consume change, preventing heavy event recomputation on theme switches.
30. ✅ **Event Detail Screen** — Tap an event card to see a full-detail view with RA/Dec, precise alt/az, duration, time until/since meridian transit, object info, and more.
31.  **Better Visual Assets** — Custom icons / illustrations for planets, meteor showers, eclipses, ISS, comets, asteroids, and other event categories instead of generic Material icons.
32.  ✅ **Custom Targets & Events** — Allow users to create and add their own observation targets, comets, or events to the calendar via a user-friendly dialog. Triggered from a "+" FAB button in the bottom-right corner. Features: manual RA/Dec entry, optional name/description, event type selection, date/time scheduling, and persistence via Hive. Custom entries appear alongside built-in events in the calendar view. Name lookup via SIMBAD. 
33. ✅ **Exoplanet Transit Curve** — Modeled transit light curves in exoplanet transit event details using uniform-source occultation geometry with linear limb-darkening small-planet approximation (Mandel & Agol 2002 geometry, Claret & Bloemen 2011 LD table). Transit-curve parameters (planet radius, star radius, inclination, impact parameter, semi-major axis, eccentricity, stellar Teff) from local `exoplanet.eu_catalog_25-02-26_22_22_33.csv`. In event detail screen: (1) Interactive transit light curve chart with clock-time x-axis (UTC or local per settings), (2) Transit Parameters card with Rp/Rs, transit depth (ppm), a/Rs, inclination, impact parameter, eccentricity, planet radius, star radius, star Teff, (3) "View on NASA Exoplanet Archive" link. Data pipeline: `scripts/generate_exoplanet_transits.py` parses CSV, filters for confirmed transiting planets with `tzero_tr`, `orbital_period`, `mag_v ≤ 12.5` (expanded from 10.0). Catalog: 792 planets, 679 with full transit-curve params. Model: uniform-source occultation area × linear LD intensity (no elliptic integrals); impact-parameter clamping for 24 planets with inconsistent catalog incl.; eccentric-orbit phase from mean anomaly offset; flux clamp [0,1]; validation (rpRs ∈ (0,0.5), aRs > 1.5). Chart: millisecondsSinceEpoch x-axis convert to HH:MM labels. JSON asset: compact format, 269K → 164K (-39%). References: Mandel & Agol (2002, ApJ 580, L171), Claret & Bloemen (2011, A&A 529, A75), NASA Exoplanet Archive, exoplanet.eu (Schneider et al. 2011). 
34. ✅ **References** — Central `Reference` domain model (`references.dart`) with 19 named constants covering scientific papers (Mandel & Agol 2002, Claret & Bloemen 2011), data catalogues (Hipparcos, GCVS, AAVSO VSX, exoplanet.eu, NASA Exoplanet Archive), data services (SIMBAD, VizieR, CelesTrak, NASA JPL SSD, Open-Meteo, GCN, NOAA SWPC, ALeRCE, TNS), sky-map data (d3-celestial), and software (Swiss Ephemeris, SGP4). Category-aware `referencesForCategory()` and `referencesForAlertType()` mapping functions. `_ReferencesFooter` widget added to event detail screen (category refs + Swiss Ephemeris + Open-Meteo extras) and alert detail screen (alert-type refs). Dedicated `ReferencesScreen` accessible from Settings → About → "Data Sources & References" showing all references grouped by topic. Tappable links open URLs via url_launcher. 
35. ✅ **Visual consistency** Alerts and event details should be visually consistent - same format icons, same color scheme, etc. 
36. ✅ **Alerts details** - Should be similar to event details - coordinates, time of event, magnitude, observability, finder chart, altitude/airmass chart, etc. Also with a "More details" link to the GCN/NOAA website. 
37. ✅ **Finder chart constellation drawings** - currently, they are all wrong. Use the standard ones, e.g., from here: https://raw.githubusercontent.com/dieghernan/celestial_data/main/data/mw.min.geojson
38. ✅ **The GRB and FRB alerts from GCN** have some issues. The GRB alerts come from the circulars. Can they come from the notices? The FRB alerts are clickable, but they always go to a 404 web page. 
39. ✅ **Add way to remove custom event** from calendar — Delete button in EventDetailScreen AppBar (custom targets only) with confirmation dialog.
40. ✅ **All times should be either UTC or local time** controlled from Settings. Every time mentioned anywhere should be converted to either local or UTC, depending on choice made in settings. Default should be local. — Event detail and alert detail screens now respect the `useUtc` setting, showing a single time format.
41. ✅ **If FERMI alert** only trigger for FERMI_GBM_FIN_POS or FERMI_LAT_POS_UPD, because there are multiple alerts per event. — Removed 4 intermediate Fermi classic text topics; added JSON notice filter for intermediate Fermi topics.
42. ✅ **Finder Charts** are not very useable. Panning and zooming are difficult on a small screen since they are often mixed up with scrolling the event/alert details down. I want to ble able to expand the finder chart to (almost) full screen and pan/zoom as much as I want, then be able to reduce it again. Zooming and panning should be disabled outside of full screen mode. — Inline chart is now static (no gestures), tap opens near-fullscreen view with pan/zoom; fullscreen has close button and recenter.
43. ✅ **The GCN alerts** still lead to the generic mission page, not to the notice page. This is still useful, but there should also be a link to the actual Notice (or Circular, if we ever use those again). — Backend now sends both `url` (notice-specific: HEASARC archive page, light curve, skymap, or extracted URL from classic text) and `mission_url` (generic mission overview) as separate FCM fields. Alert detail screen shows both: "View notice / report" button for the specific URL and a second "Mission page" button for the generic link. `TransientAlert` model carries `missionUrl` field, persisted via Hive.
44. ✅ **Finder charts** should contain way more stars. The brightest stars (down to mag 5) should be visible at any magnification. Fainter stars (down to mag 7) should be only visible if magnification is between 1-5 degrees. If the scale is less than 1 degree, we should be able to see stars down to mag 10. The size of the star should be representative of its brightness. Max zoom should be 1'. — Hipparcos catalog: 2,848 bright (≤5.5, always shown), 12,689 medium (5.5–7, shown at FOV≤5°), 92,346 deep (7–10, shown at FOV≤1°). Max zoom now 1 arcminute. Star radii scaled by magnitude. RA/Dec bounding-box pre-filter for performance. Scale bar supports arcsecond labels.
45. ✅ **Weather in the event details** - where did it go? No longer visible? — Weather was showing on macOS but not Android emulator (no location → empty forecast). When weather is unavailable, cloud-cover score now returns -1 (sentinel) instead of defaulting to 5/10. Observability total is computed without weather (out of 90, scaled to 100). Cloud-cover row is grayed out with "N/A" label.
46. **Firebase security rules** — make sure your frontend only has read access to the alert data, and your backend uses a service account key (stored as a GitHub Actions secret) for write access. Don't expose write credentials in the frontend.
47. ✅ **Events calendar "Today" rollover** — "Today" is now defined using local or UTC time depending on the `useUtc` setting. A midnight timer auto-advances the date when the day rolls over (fires at local or UTC midnight accordingly). An `AppLifecycleListener` also ticks the date forward on app resume. Manual date navigation (chevrons, picker) pauses auto-tracking; "Back to today" re-enables it.
48. ✅ **Exoplanet catalog online update** — Migrated exoplanet data source from exoplanet.eu (offline CSV) to NASA Exoplanet Archive TAP API (`/TAP/sync`, `pscomppars` table, `format=json`). New `ExoplanetCatalogService` fetches confirmed transiting planets filtered by the user's max V-magnitude, caches in Hive, with 30-day staleness. `exoplanetCatalogProvider` prefers cached online data, falls back to bundled asset. Integrated into `CatalogUpdateService.updateAll()` (runs on app launch and manual "Update Now"). `CatalogFreshness` now tracks exoplanet timestamp, mag limit, and planet count. Settings UI: `_ExoplanetCatalogInfo` widget below the mag slider shows catalog status (planet count, mag range, age) with an "Update" button when the cached catalog doesn't cover the current mag setting. Removed all exoplanet.eu references from app code, references model, and transit chart attribution. Bundled `exoplanet_transits.json` (from exoplanet.eu CSV) retained as offline seed fallback only. 
49. ✅ **Remodel settings** — Refactored settings from a flat scrolling list into collapsible `ExpansionTile` accordion sections. Reordered: Observation Location → Notifications → Regular Event Subscriptions → Transient Event Subscriptions → Observation Thresholds → Data & Updates → Time Display → About. Embedded location form inline (GPS button, manual coordinate entry, observatory presets dropdown with 30 well-known sites including Paranal, ELT, Vera Rubin, Mauna Kea, Greenwich, Rozhen, etc.) — no more navigation to a separate screen. Renamed "Event Categories" → "Regular Event Subscriptions", "Transient Alerts" → "Transient Event Subscriptions". Removed spacer hacks from sub-widgets.
     - Each catalog should be update-able individually, and with its own limiting mag. 
50. ✅ **Add Moon and horizon to finder chart** — Moon is rendered at its computed RA/Dec position at event start time (Swiss Ephemeris `swe_calc_ut`), as a white disc (alpha 0.5) with realistic angular size (`swe_pheno_ut` apparent diameter). Real lunar phase is shown via a shadow overlay driven by the bright-limb position angle (computed from Sun–Moon geometry) and illuminated fraction — correctly depicts crescent, quarter, gibbous, and full phases with proper orientation on the sky chart. Horizon is now a true computed line: `swe_azalt_rev` converts az 0°–358° at alt 0° → RA/Dec points at event time from the user's location; drawn as a green polyline with semi-transparent fill below. Added `MoonChartData` class and `equatorialFromHorizontal()`, `horizonPoints()`, `moonChartData()` methods to `EphemerisService`. Replaced the old approximate Dec-circle horizon with the proper computed horizon.
51. ✅ **Single-day event view with past/in-progress styling and event-date picker** — Events list now shows only events for the selected date (single-day filter in `events_provider.dart`), including events in progress that span midnight. Past events are dimmed (45% opacity). In-progress events show a "LIVE" chip. A "Now · HH:MM" separator line is inserted between past and upcoming events on today's view, with auto-scroll to that line. Time display is time-only (HH:MM:SS TZ) since all events share the same date. Date picker replaced with a custom month-grid dialog that shows colored dots on dates with events (from `eventDatesProvider`). Added `isPast` and `isInProgress` getters to `AstroEvent`. Removed the old `isUpcoming`-only filter that hid past events on today's view.
52. ✅ **NOAA alerts** — Fixed notification titles for NOAA alerts (solar flares, geomagnetic storms). Both foreground and background FCM handlers were falling back to `'StarGAZER Alert'` because NOAA payloads lack a `subject` key. Added `_alertTitle()` helper in `fcm_service.dart` that mirrors the `TransientAlert.fromFcmData()` fallback chain: `subject` → `flare_class` ("Solar Flare: X1.5-class") → `name` → `kp_index` ("Geomagnetic Storm: Kp 7") → `title` → fallback.
53. ✅ **Rethink date picker dots for rare events** — Fixed fundamental issue: dots only covered ~7 days forward and were computed relative to selectedDate (causing empty past when picker showed a future date). Implemented hybrid solution: (1) All 8 event providers now compute from today, not selectedDate, while retaining selectedDateProvider dependency for midnight rebuilds. (2) `eventDatesProvider` now returns `Map<DateTime, int>` (event counts per date) instead of a set, enabling count badges. (3) Date picker cells display event counts as small numbers instead of dots. (4) Added `nextEventPerCategoryProvider` exposing the earliest upcoming event per enabled category. (5) Date picker UI includes a "Jump to next…" section with `ActionChip` buttons per category (e.g., "Meteor Showers · 15/8") for quick discovery of rare events like lunar eclipses. ISS passes remain at 72 hours (API limit); meteor showers and eclipses already extend further. All providers now have consistent "today-relative" behavior with proper midnight responsiveness. 
54. ✅ **Time calculator** — Added a new bottom-bar tab between Alerts and Settings called **Time**. The new screen accepts a calendar date, clock time, and IANA time zone, plus target coordinates (RA in decimal hours, Dec in decimal degrees) required for heliocentric/barycentric timing. It computes UTC, TAI, TT, geocentric JD (UTC), MJD (UTC), HJD (TT), JD (TDB), and BJD (TDB). Implementation uses a new `TimeCalculatorService` built on Swiss Ephemeris: leap-second based UTC→TAI, fixed TAI→TT, periodic TT→TDB correction, and heliocentric/barycentric light-time projections using Earth vectors from Swiss Ephemeris plus the saved observer location when available (geocenter fallback otherwise). Added Jason Eastman, Robert Siverd, and Scott Gaudi (2010, PASP 122, 935) to the app’s About/Data Sources & References list.
55. ✅ **Catalog staleness warning deep-link** — The stale-catalog banner now appears only when data is older than 10 days, is clickable, and deep-links from Events to Settings with the Data & Updates accordion auto-expanded. Implemented via a new `expandDataUpdatesProvider` flag in settings state, consumed by `SettingsScreen` to auto-expand and scroll to the section after navigation.
---

### Completion Status

Phase

Status

Phase 1 — Scaffold & Core

✅ Complete

Phase 2 — Deterministic Events

✅ Complete

Phase 3 — Notifications & Background

✅ Complete

Phase 4 — Semi-Dynamic Catalog

✅ Complete (comets ✅, asteroids ✅, exoplanets ✅, variable stars ✅)

Phase 5 — Online Catalog Updates

✅ Complete

Phase 6 — Real-Time Transients

✅ Complete

Phase 7 — Polish & Advanced

⬜ In progress

---

### Further Considerations

1.  **`sweph` licensing** — `sweph` is AGPL-3.0. Since this project is open source, AGPL compliance is straightforward (source is public). However, AGPL is incompatible with MIT for combined works. Options: (a) dual-license the project as MIT for your own code but document the AGPL dependency clearly, or (b) license the whole project as AGPL-3.0. Alternatively, consider replacing `sweph` with pure-Dart astronomy routines in the future to stay fully MIT.
2.  **Android only** — No iOS development. This is a hobby project and iOS development requires an Apple Developer account ($99/year) plus a Mac for building. Targeting Android keeps costs at zero.
3.  **Offline-first priority** — Phases 1–3 work entirely offline after initial TLE fetch, which is a strong differentiator.
4.  **Settings toggle latency** — The event-category toggles in Settings are slow because each toggle triggers a full recomputation of the events list. Fix: make the toggle write to `UserSettings` (Hive) instantly and return to the UI immediately; the events provider should recompute in the background and show a loading spinner on the calendar if the user navigates back before it finishes.
5.  ✅ **Finder chart improvements** — (a) The finder chart now fills the entire dark pane (full width × available height) instead of being confined to a small circle. (b) Pan gesture directions fixed: dragging up now properly pans north (sky-view convention).