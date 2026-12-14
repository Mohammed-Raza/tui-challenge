# TUI Mobility Hub · Flutter Trip Planner

**Goal.** A traveller can browse destinations, choose any two cities, and see the cheapest available journey, its price breakdown and every leg on a map. A disconnected pair gets a clear answer. All routes are calculated in Dart on the device.

**Priority.** Prove route correctness and parsing first. Drive the screen with BLoC, design the travel experience around the supplied illustrations and test how each feature recovers from failure. Include autocomplete, visual polish and pull-to-refresh in the acceptance checks.

## 1. Establish a safe starting point

- [ ] Check the working tree before scaffolding. In this workspace, Git has staged copies of `trip_planner_app/` and `api/` that are absent from the working folder. Preserve that work separately before deciding what to reuse. Avoid creating a project over those paths or committing the entire index.
- [ ] Review the staged Flutter code as a starting point. Run the existing parsing and routing tests and record baseline failures. Capture selection, swap, carousel and refresh behavior in tests before migrating the existing ChangeNotifier classes to BLoC.
- [ ] Use the latest stable Flutter SDK and its bundled Dart. Record `flutter --version` and `dart --version`, check `flutter doctor -v`, then run `flutter pub get` in the app directory. Keep the app's lockfile.
- [ ] Extract the supplied API separately from the app. Run the following from the extracted directory containing `api/`. Leave the service and dataset unchanged.

```sh
cd api
python3 simple_server.py
```

In a second terminal, verify `GET /health`, `GET /connections`, `GET /cities` and one image URL returned by the service. The supplied FastAPI server is an alternative.

| Target | Value of `API_BASE_URL` |
| --- | --- |
| iOS simulator, desktop or web | `http://localhost:8000` (default) |
| Android emulator | `http://10.0.2.2:8000` |
| Physical device on the same Wi-Fi | `http://<computer-LAN-IP>:8000` |

Read the value once with `String.fromEnvironment`. Use it for both JSON requests and images. Check Android network permission and scope any local HTTP exception to debug builds. With the Android emulator selected, run this command from the app directory.

```sh
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

## 2. Keep responsibilities clear

Use the existing feature split for destinations and route planning. Keep dependencies flowing toward the domain and construct concrete dependencies at app startup.

| Layer | Responsibility | Verification |
| --- | --- | --- |
| Data | HTTP calls, timeouts, status checks, decoding, image URL resolution and repository implementations | Test with fixture responses and a fake transport |
| Domain | Immutable city, coordinate, flight and itinerary values, repository contracts and a pure Dart route finder | Test without Flutter widgets or a server |
| Presentation | `TripPlannerBloc` owns data snapshots, selections, route results and recovery. Widgets render state and dispatch events | Verify state sequences with `bloc_test` and visible behavior with widget tests |

Keep Dio as the single API client. Use `flutter_bloc` for event-driven state management, `bloc_test` as a development dependency, `collection` for the priority queue, `flutter_svg` for API illustrations, and `flutter_map` with `latlong2` for map geometry. Use Flutter's own `PageView`, `Autocomplete` and `RefreshIndicator`. Remove the direct `provider` dependency once migration is complete. Explain each retained package in the submission note.

### BLoC design

Use one screen-scoped `TripPlannerBloc` because the carousel, search fields, itinerary and map must agree on the selected destination. Inject both repositories and the route finder through its constructor. Create it with `BlocProvider` when the screen opens. Keep focus, text editing, page scrolling and map camera controllers local to widgets.

| Event | Expected behavior |
| --- | --- |
| `PlannerStarted` | Load flights and city images independently. Enable search as soon as flight data is ready. |
| `DepartureChanged`, `DestinationChanged` | Accept a selected city or clear an invalid selection. Card taps and autocomplete use the same destination event. |
| `CitiesSwapped` | Swap both selections in one state change, then calculate the new directed route once. |
| `RefreshRequested` | Reload both sources, reconcile the latest selections and recompute against the new graph. |
| `RetryRequested(target)` | Retry only the failed operation and preserve unaffected content. |

Use immutable `TripPlannerState` with separate flight and catalog load states, current selections, refresh status and a route outcome such as `incomplete`, `sameCity`, `found`, `unreachable` or `failed`. Only `found` carries an itinerary. Derive the total, timeline and map from it. Use `BlocSelector` for independent sections and `BlocListener` for one-time notices. Never dispatch a search from a widget's build method.

Track a request generation per source. Ignore late responses from superseded requests, merge completions into the latest state and cancel outstanding work when the BLoC closes. Prevent duplicate retries while a request is active. Complete pull-to-refresh when both requests finish, even on failure.

## 3. Implement in test-first increments

For every change, write a failing test, run it, implement the smallest fix and rerun before refactoring. For existing behavior, capture a baseline and add regression tests for uncovered cases. Keep a short test log or focused commits showing actual failures and fixes.

### A. Parse the real API contract

- [ ] Fetch both endpoints independently. Decode the top-level `connections` and `cities` arrays from their respective JSON objects.
- [ ] Read each flight's `from`, `to`, `price`, `coordinates.from.{lat,long}` and `coordinates.to.{lat,long}`. Preserve both coordinate pairs and flight direction. Validate nonblank names, finite nonnegative fares, latitude within ±90 and longitude within ±180.
- [ ] Read each city's `name` and `imageUrl`. Resolve the returned relative SVG path against the configured base URI. Accept the service's default illustration. Never derive filenames from city names.
- [ ] Build the same sorted, deduplicated choices for both fields from all departure and arrival names, supplemented by the city catalog. Include cities with no outgoing flights. Never restrict the second list to direct neighbours.
- [ ] Keep a valid empty list distinct from invalid data. Reject malformed flight data so dropping a bad leg cannot silently change the cheapest result. A failed city request should leave flight search usable.

**Tests.** Cover both response envelopes, integer and fractional prices, negative longitude, zero coordinates, whitespace, missing fields, wrong types, out-of-range coordinates, negative prices, empty arrays, malformed JSON, non-success responses, timeout and relative image paths on a non-default host.

### B. Prove the cheapest route

Use **Dijkstra's algorithm** on a directed graph with nonnegative fares. The optimization target is the sum of fares. The number of stops and geographic distance do not determine the winner.

1. Build an adjacency list from the flights once per dataset. Keep parallel flights as separate edges. Add no implicit return flights.
2. Start the origin at cost zero in a min-heap. Track the best known cost and the actual incoming flight for every improved city.
3. Pop the cheapest entry, skipping stale entries. For each outgoing flight, enqueue the new cost only if it improves the recorded fare. Keep the first equal-cost result using a stable queue tie-breaker.
4. Stop when the destination is removed from the heap at its current best cost. With nonnegative fares, no remaining path can lower that cost. Discovering a direct flight alone is insufficient.
5. Follow predecessor flights back to the origin and reverse them. Return one itinerary with ordered legs and the total. If the queue empties without reaching the destination, return an explicit unreachable result.

With **V** cities and **E** flights, graph construction takes O(V + E). A binary heap allowing stale entries gives O(V + E log(E + 1)) worst-case time per search including initialization and O(V + E) total space. The extra heap entries simplify updates. Reject negative fares at the data boundary.

**Decisions where the brief is silent.** Ask for different cities on identical selections. Display numeric fares without assuming a currency, since the API supplies none. Use exact decimal fare arithmetic or a common integer scale derived from the input prices. Compare before display rounding and test fractional totals.

| Test fixture | Expected result |
| --- | --- |
| A → C costs 100, A → B costs 20, B → C costs 30 | A → B → C costs 50 even if the direct edge appears first |
| Change the direct fare to 40 | A → C wins at 40 |
| A → B costs 1, B → D costs 100, A → C costs 5, C → D costs 5 | A → C → D wins at 10 despite the cheaper first flight to B |
| Parallel flights, a zero-cost cycle and equal-cost alternatives | Correct minimum, valid legs, stable result and termination |
| One-way edges, isolated groups, arrival-only origin | No invented reverse flight or reachable path |
| Different names, coordinates, fares and reordered data | Correct itinerary and map without code changes |

For stronger coverage, compare every ordered pair on small seeded graphs with an independent exhaustive search over simple paths in tests. Assert continuity, endpoints, membership of each leg in the input and equality of the leg sum and returned total.

### C. Design a polished, responsive trip planner

**Visual direction.** Use a light Material 3 theme with a pale sky background (`#F2F8FC`), white cards, deep navy text (`#092C48`) and ocean blue actions (`#00689D`). Reserve a warm accent for small decorative details. Give the API illustrations the most visual space. Define colors, type and spacing once in the theme.

- **Hierarchy.** Open with a compact “TUI Mobility Hub” label and a 28 px “Plan your trip” heading. Use 20 px section titles, 16 px body text and a 32 px bold total with aligned fare digits. Use an 8 px spacing grid, 16 px phone margins and rounded 16 px cards with subtle borders.
- **Destination cards.** Show a full illustration with a solid caption area and a glimpse of the next card. Mark the selected city with a blue outline, checkmark and accessible selected label. Keep card dimensions stable while images load.
- **Search and results.** Group the fields in a white card with departure and arrival icons and a clearly labelled swap button. Place the fare and stop count above a vertical journey timeline. Align each leg price to the right and match numbered map markers to the itinerary.
- **Responsive layout.** Stack the sections on phones. At 840 logical pixels and above, keep the carousel across the top and place search and itinerary beside the map. Allow wrapping, respect safe areas and keep suggestions visible above the keyboard.
- **Feedback and accessibility.** Use static placeholders during initial loading, a small refresh indicator for updates and short fades for selection and result changes. Respect reduced motion. Provide 48 × 48 logical pixel touch targets, keyboard navigation, screen-reader labels, readable contrast and text alternatives for map information. Never rely on color alone.

### D. Connect the interactions

1. **Browse.** Show a horizontal `PageView.builder` with each city's name and rendered API image. Swiping browses. Tapping selects the card, fills **To**, preserves **From** and updates the highlight.
2. **Choose.** Offer labelled **From** and **To** autocomplete fields with case-insensitive suggestions, clear controls and a swap action. Recalculate when both values are valid and distinct. Editing away from a valid choice clears the previous route immediately.
3. **Read.** Show a prominent total and numbered rows with origin, destination and fare for each leg on the same scrollable screen. Include a direct-flight label or stop count. Keep long names readable on small screens.
4. **Map.** Use the very same itinerary for the map. Draw each leg between its supplied endpoints, mark the origin, transfers and destination, and fit all points with padding. Refit when coordinates change even if the names stay the same. Check a Pacific crossing and coincident points.

The staged map has a malformed tile URL. Configure a working tile source, show its required attribution and verify actual tile loading on a device. Keep itinerary details visible if tiles fail. Use a fake tile provider in widget tests.

### E. Handle exceptions and recovery

Map transport and decoding exceptions to typed failures at the repository boundary. Include the affected operation, failure category and retry eligibility. Keep Dio exceptions out of the domain and translate failures into plain user messages in presentation. Give each request finite connection, send and receive timeouts. Use explicit retries and avoid automatic retry loops.

| Case | User experience and recovery |
| --- | --- |
| Missing API override or invalid URL | Use the default when omitted. For an invalid scheme or host, show setup guidance before issuing requests. |
| Offline, DNS failure, connection refused or unreachable server | “Can’t reach the flight service.” Offer Retry and a hint to check the local server and device address. |
| Connection, send or receive timeout | “The service took too long to respond.” Stop the loader and allow Retry. |
| Certificate failure or blocked local HTTP | Show a connection configuration message. Check the target and debug settings without bypassing certificate validation. |
| HTTP 400, 401, 403, 404 or other permanent 4xx | Distinguish invalid request, denied access and missing endpoint. Provide relevant setup guidance and avoid repeated requests. |
| HTTP 408, 429 or 5xx | Show timeout, rate-limit or temporary service feedback. Honor a valid `Retry-After` value before enabling Retry. |
| Cancelled, superseded or disposed request | Ignore the old completion silently. Never overwrite newer results or emit after closing. |
| Empty response body, malformed JSON, missing envelope or invalid field types | Show “Flight data couldn’t be read.” Allow a manual reload after correction. A valid empty array has its own state. |
| Blank endpoints, negative or nonfinite fares, missing or invalid coordinates | Reject the invalid flight snapshot and report the offending record and field in diagnostics. Never calculate a misleading fare from partial data. |
| Valid empty connections | Clear any previous itinerary, show “No flights available” and offer refresh. |
| Empty, failed or partially invalid city catalog | Use names from flights, render available artwork or fallback cards and offer inline catalog reload. Keep search enabled. |
| Missing image URL, SVG download or decoding failure | Keep the city name, placeholder artwork and tap action. Allow image retry without reloading flights. |
| Incomplete, unknown or identical cities | Clear stale results. Prompt for a suggestion, show “No matching cities” or ask for two different cities as appropriate. |
| Valid pair with no path | Show “No route found from [origin] to [destination]” and offer swap or edit. This is a normal search outcome. |
| Route calculation exception or inconsistent result | Clear the fare and map, preserve the inputs and offer recalculation. Record the cause separately from an unreachable pair. |
| Map initialization, camera or tile failure | Keep the full text itinerary visible. Use a bounded zoom for coincident points, show a map fallback and offer map-only retry. |
| Refresh failure with previously valid data | Keep the last valid snapshot with a visible warning that prices may be outdated. Allow retry. A successful refresh must discard removed cities and obsolete routes. |
| Unexpected framework, asynchronous or BLoC error | Capture a sanitized stack trace with the appropriate Flutter error hook or `BlocObserver`. For recoverable failures, show a safe fallback and a way to reload. Surface programming errors during development. |

Log the operation, error category and status code when available. Avoid exposing raw exceptions, payloads or stack traces in the UI. Every recoverable failure must stop the relevant loader, keep unaffected sections usable and clear the error after a successful retry.

### F. Test the experience

- [ ] **Failure tests.** Use fake responses and injected exceptions for each applicable row above. Assert the mapped failure, visible message, allowed recovery, loader completion and successful recovery. Check that cancellation stays silent.
- [ ] **BLoC tests.** Verify initial loading in either completion order, partial success, validation, card selection, swap, unreachable routes, retry, duplicate taps, refresh during editing, stale responses and disposal. Change prices, names and coordinates independently.
- [ ] **Widget tests.** Replace the staged counter test. Swipe and tap a card, select an origin, check ordered rows, total, markers and segments, then swap to an unreachable pair. Confirm editing removes old results and retry preserves valid input.
- [ ] **Visual checks.** Use fixed fixtures and fake images and tiles for screenshot comparisons of loading, success, empty and error states. Check a 320 px phone, a typical phone and a tablet with long city names and 200% text scaling. Verify no overflow, clipped totals or inaccessible actions. Run automated tests without live services.

## 4. Verify against the supplied data

These reference results come from enumerating simple routes in the ZIP's `connections.json`. Use them only for manual checks or fixed test fixtures. The sample contains 7 cities, 9 directed flights and 42 ordered pairs of distinct cities. Of those pairs, 36 are reachable and 6 are unreachable.

| Search | Expected screen |
| --- | --- |
| London → Tokyo and reverse | Direct at 220 outbound and 200 on return |
| London → Cape Town | London → Tokyo → Sydney → Cape Town, 220 + 100 + 200 = **520**, two transfers, three map segments and four city markers |
| New York → Porto | New York → Los Angeles → Tokyo → London → Porto, 120 + 150 + 200 + 50 = **520** |
| Porto → London | Porto is selectable as origin. No route exists |

No direct flight in this sample has a cheaper indirect alternative. Keep the synthetic 100 versus 50 test even if every manual check passes.

## 5. Release checklist

- [ ] Run the app against the supplied service. Verify the carousel images, actual map tiles, every reference search, a network failure followed by Retry and a narrow screen. Repeat with different data through a fake repository.
- [ ] Run these checks from the Flutter project root. Record actual tool versions, target, base URL, analyzer result and passing test count. Resolve failures before claiming success.

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

- [ ] Verify all screen state flows through BLoC. Review the responsive UI, accessibility checks and failure recovery matrix before submission.
- [ ] Write a concise README with setup, API startup, launch commands, any non-default URL, architecture, BLoC event flow, failure handling, dependencies, Dijkstra's correctness and complexity, test strategy, trade-offs and future improvements. Include the final analysis and test results.
- [ ] Submit the complete Flutter project with platform files, source, tests, assets, manifests, lockfile and README as a ZIP or GitHub repository. Exclude the supplied API, original archive, virtual environments, IDE files, caches and build outputs. Review the submission contents separately from the current Git index.
- [ ] Unpack or clone the deliverable into a clean directory and repeat dependency installation, analysis, tests and one end-to-end search before handing it over.
