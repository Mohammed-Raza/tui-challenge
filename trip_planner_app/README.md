# TUI Mobility Hub

Browse the destination cards or type a city into either field and choose a suggestion. The planner compares direct and connecting flights as soon as both cities are selected. The numbered stops in the timeline match the map. Pinch the map or use the − and + buttons beside **Route map** to zoom out and in. The total and each leg show the API amounts in dollars without currency conversion.

## Run

Use Flutter 3.50.3 stable with its bundled Dart 3.14.3. Start the unchanged challenge API in a separate terminal from the extracted challenge folder. Python 3.9 or later works without pip.

```sh
cd api
python3 simple_server.py
```

Run the following commands in this project. Choose a target from `flutter devices`.

```sh
flutter pub get
flutter run
```

Android defaults to `http://10.0.2.2:8000`, which reaches the computer's localhost from the Android emulator. The iOS simulator, desktop and web default to `http://localhost:8000`. To check connectivity, open the corresponding address with `/health` appended in the device browser.

On a physical device, use the computer's LAN address on the same Wi-Fi, for example `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000`. The override controls JSON and relative SVG URLs. Android allows local HTTP in debug builds. Use HTTPS for deployment. OpenStreetMap tiles need internet access. If they fail, the complete text itinerary remains available.

## Design

- The destinations and route planner features each have data, domain and presentation code. Startup injects Dio-backed repositories and a pure Dart route finder into a screen-scoped `TripPlannerBloc`. Widgets own editing, focus, paging and map controls.
- `PlannerStarted` fetches flights and artwork metadata independently. Both fields use the sorted union of all endpoints and catalog names. A card tap sends the same destination event as autocomplete. Edits invalidate the previous route. Swap computes the reverse search once.
- Each source tracks a request generation and cancels superseded requests. Pull-to-refresh waits for both sources and reconciles the latest inputs. A failed refresh retains the last valid graph with a warning. Retry targets the affected operation and respects server delays. Invalid flights reject the whole snapshot with the record and field in diagnostics. Missing artwork gets a fallback.
- The graph keeps directed, parallel edges. Dijkstra starts at zero, skips stale heap entries and updates predecessors only on strict improvement. An insertion counter resolves ties consistently. Once the destination leaves the heap at its best known cost, nonnegative prices rule out any cheaper remaining path. Reversing the predecessor flights yields the itinerary. An exhausted queue means there is no path. The same itinerary drives the fare, rows and map.
- Building adjacency lists costs O(V + E) per snapshot. Search takes O(V + E log(E + 1)) time and O(V + E) space for V cities and E flights, counting fare operations as constant cost. Preserving the original JSON numeric tokens avoids rounding before decimal addition and comparison.

## Packages and trade-offs

Flutter and material_ui supply Material 3 controls, autocomplete, paging and pull-to-refresh. flutter_bloc coordinates state and collection provides the heap. decimal handles fares. Dio handles API and artwork transport, http_parser reads HTTP retry dates and flutter_svg renders the illustrations. flutter_map and latlong2 plot the route. url_launcher opens map attribution. flutter_test, bloc_test and integration_test cover widgets, event sequences and a live device. flutter_lints provides static checks.

The graph is in memory and searches run synchronously for this small dataset. For larger networks, profile parsing and routing in an isolate and consider versioned offline snapshots. The map connects endpoints schematically. Before production, provision a tile service sized for expected traffic and configure production bundle IDs and signing.

## Verification

```sh
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
# Optional, with the supplied service and an emulator or simulator running
flutter test integration_test/live_test.dart -d <device-id>
```

On macOS with Flutter 3.50.3 and Dart 3.14.3, formatting passed, the analyzer found no issues and **49 offline tests passed**. These include platform-specific API defaults, 900 seeded ordered-pair comparisons against exhaustive search, fake API responses, delayed requests, retries, fake SVGs and tiles, keyboard submission, labeled touch targets, zoom buttons and gestures, coordinate-only camera refits, 320/390/900 px layouts at double text size and four screenshot comparisons. Goldens load Roboto and Material Icons from the Flutter SDK.

The live test passed on the Pixel 10 Pro XL emulator and iPhone 17 Pro Max simulator using their respective default URLs. It exercises connection refusal and Retry, artwork, a decoded map tile, 36 reachable pairs out of 42, and the five reference searches. London to Cape Town totals $520 via Tokyo and Sydney. Porto to London is unreachable.

### Test log

The staged parser and routing suite had five passes and one failure caused by mixed package and relative imports for an exception. A pre-migration widget test captured card selection, fare refresh and swap. New regression tests exposed a tablet overflow, an image retry returning a Future from setState, and a fare of 0.300000000000000001 rounded to 0.3 by JSON decoding. Fixed with bounded dividers, a synchronous state update and raw decimal token preservation. A Pixel emulator also exposed zero-width startup constraints. A regression test now covers deferring the carousel until the first usable viewport.

The Android build uses Gradle 9.5.0 and Android Gradle Plugin 9.3.1 with built-in Kotlin.

The iOS build uses Swift Package Manager for all Flutter plugins. Run `flutter pub get` before opening `ios/Runner.xcworkspace` in Xcode.
