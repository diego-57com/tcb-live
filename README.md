# TCB Live 2.0

An Android app for the **TCB — Transportes Coletivos do Barreiro** and **Carris Metropolitana** (Lisbon metropolitan area) bus networks: stops, routes, timetables, next-departure boards, and a live map of vehicles on OpenStreetMap.

> **2.0.0-rc.1** — reformulated interface, global search, service alerts, selectable theme and persistent map layers.

> Independent project, not affiliated with TCB or Carris Metropolitana.

## Features

- Map (OpenStreetMap, no API key) with all stops and live vehicle positions.
- Search stops by name/number, mark favourites, and see nearby stops.
- Next departures per stop, computed from the timetable with a countdown.
- Routes: one entry per line, with variant selection and the route drawn on the map.
- Live vehicles on each route map, and per-stop filtering of running vehicles.
- Tap a bus to highlight its route (all variants) and the path it follows.
- User location shown as a blue dot, with optional continuous tracking.
- Direction selector on a route: show only the buses going the way you want.
- Configurable refresh interval and a configurable JSON realtime source.
- **Two networks at the same time**: TCB (Barreiro) and Carris Metropolitana are both loaded and shown together. Each map layer can be toggled independently and the choice is persisted.
- **Global search**: one field on the map searches stops and lines from both networks at once.
- **Service alerts** for Carris: a dedicated tab lists active disruptions, filterable by line.
- **Theme selector**: system / light / dark.
- **Vehicle details**: speed, heading, direction and last position time.
- **Manual refresh** and a "last updated" indicator on the map.

## Data and licensing

- Static GTFS (stops, routes, timetables, shapes): TCB, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
  Official URL: `https://backend.tcbarreiro.pt/download-gtfs` — the app downloads and caches it.
- Map tiles: © OpenStreetMap contributors.
- Carris Metropolitana data is read from the [public Carris Metropolitana API](https://github.com/carrismetropolitana/api)
  (`https://api.carrismetropolitana.pt/v2`). The official GTFS is ~1 GB (`stop_times.txt` alone is
  955 MB), so the app uses the lightweight JSON endpoints instead.
- Live positions for TCB are not part of the open dataset. The app exposes a configurable JSON source
  that the user can point at any compatible endpoint; no third-party endpoint is bundled or published.
  Carris live positions come directly from its public `/vehicles` endpoint.

## Project structure

```
lib/
  main.dart                 # entry point
  app.dart                  # MaterialApp + theme
  theme/app_theme.dart      # design system (light/dark)
  models/
    gtfs_models.dart        # Stop, Route, Trip, StopTime, ServiceCalendar, GtfsFeed
    carris_models.dart      # CarrisPattern, CarrisPathStop, CarrisArrival
    vehicle.dart            # LiveVehicle (+ directionId)
  services/
    csv.dart                # RFC 4180 CSV parser
    gtfs_parser.dart        # GTFS ZIP -> GtfsFeed
    gtfs_repository.dart    # download + cache (TCB)
    carris_api.dart         # Carris Metropolitana JSON API client
    departure_engine.dart   # next departures
    realtime_source.dart    # JSON realtime source
    location_service.dart   # GPS + distances
    settings_store.dart     # persisted preferences (favourites, realtime, tracking)
  state/app_state.dart      # global state (provider)
  screens/                  # map, stops, routes, details, settings
  widgets/                  # markers, badges, tiles, empty states
```

## Architecture notes

- `GtfsFeed` indexes stops, routes, trips, stop times and shapes for O(1) lookups.
- `DepartureEngine` resolves the active service calendar for the current day and sorts upcoming
  departures; it handles trips that run past midnight.
- `JsonVehiclesSource` maps an arbitrary JSON payload into `LiveVehicle` objects. The array path and
  the field paths are configurable at runtime; defaults target a generic flat schema.
- State is centralised in `AppState` (ChangeNotifier) and consumed through `provider`.
- `AppState` keeps one `NetworkState` per network (TCB and Carris), both loaded at startup. Static
  data and vehicle positions are fetched in parallel; a failure in one network does not break the other.
- Each screen carries the network explicitly (`StopDetailScreen(network:)`,
  `RouteDetailScreen(network:)`), so identical stop/line IDs from different networks never collide.
  Favourites are namespaced as `tcb:<id>` or `carris:<id>`.
- The map has independent layer toggles per network; Carris stops are capped at 800 markers.
- Carris patterns, shapes and arrivals are fetched on demand (`/patterns/:id`, `/shapes/:id`,
  `/arrivals/by_stop/:id`) and cached in memory. The pattern is converted into `Trip`/`StopTime`
  objects so the existing route screen works for both networks.
- `LiveVehicle.directionId` (from the Carris `direction_id` field) powers the direction filter;
  the TCB fallback matches the trip headsign.

## Building

**Without installing anything locally** — the included GitHub Actions workflow builds the APK in CI:

1. Push the project to a GitHub repository (the default branch must be `main` or `master`).
2. The `Build Android APK` workflow runs automatically (or manually from the Actions tab).
3. Download the `tcb-live-apk` artifact and install `app-release.apk` on the device.

The workflow generates the Android scaffolding (`flutter create`) and adds the required manifest
permissions before building.

**Locally** (requires Flutter 3.27+ and Android Studio):

```bash
flutter create --platforms=android --org=com.example --project-name tcb_live .
flutter pub get
flutter run
```

### Updating without uninstalling

The CI workflow pins `applicationId` to `com.example.tcb_live` and signs every release with the
Flutter SDK's standard debug keystore. Both stay identical across builds, so a new APK installs over
the previous version and keeps app data (favourites and settings). If you build locally, use the same
`--org com.example --project-name tcb_live` flags and do not change the signing configuration.

### Android permissions

- `INTERNET` — required for tiles and the GTFS download (added by the workflow for release builds).
- `ACCESS_COARSE_LOCATION` / `ACCESS_FINE_LOCATION` — optional, used for the user position and
  nearest stops. The app still works without them.

## Realtime configuration

For TCB, the Settings screen lets the user enter the endpoint URL, the array path, and the field paths
(latitude, longitude, bearing, headsign, colour). Values are stored on the device only. Nothing is
committed to the repository.

For Carris Metropolitana no configuration is needed: the app automatically uses
`https://api.carrismetropolitana.pt/v2/vehicles` with the matching field mapping.

## Troubleshooting

- `flutter pub get` fails to resolve: update the versions in `pubspec.yaml`; run `flutter pub outdated`.
- Blank map: check the internet connection and the `INTERNET` permission.
- No location: check the Android location permissions and that GPS is enabled.
