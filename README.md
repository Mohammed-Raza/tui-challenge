# TUI Mobility Hub

A Flutter trip planner that compares direct and connecting flights to find the lowest fare between two cities.

[Flutter app and submission notes](trip_planner_app/README.md) · [Submission ZIP](TripPlanner.zip)

## Screenshots

| Trip planner | Fare breakdown and route map |
| :---: | :---: |
| <img src="docs/screenshots/trip-planner.png" width="280" alt="New York to Cape Town selected, with a lowest fare of $570 and three stops"> | <img src="docs/screenshots/route-details.png" width="280" alt="Four flight legs via Los Angeles, Tokyo and Sydney, with individual fares and a numbered map"> |

## Architecture and key decisions

The destinations and route planner features each separate data access, domain logic and presentation. `TripPlannerBloc` loads flights and destination artwork independently, so missing artwork never blocks a search. A pure Dart route finder returns one itinerary that drives the fare, timeline and map. Fares use `Decimal` to avoid rounding errors when comparing routes.

## Cheapest route

The [route finder](trip_planner_app/lib/features/route_planner/domain/routes.dart) uses Dijkstra’s algorithm. Each city has a list of outgoing flights, including multiple flights to the same destination. A min-heap prioritizes the lowest total fare. The search skips outdated entries and records the incoming flight whenever it finds a cheaper way to reach a city.

Because fares are nonnegative, the destination’s fare is final when it comes off the heap at its best known price. Following the recorded flights backward and reversing them gives the itinerary. If the heap empties first, no route exists.

For **V** cities and **E** flights, building the graph takes **O(V + E)** time. Each search takes **O(V + E log(E + 1))** time and **O(V + E)** space, assuming constant-time fare arithmetic. The heap can hold multiple entries per city.

## Trade-offs and future improvements

- **Responsiveness.** Searching the in-memory graph synchronously keeps the code simple for this small dataset. Larger networks could stall the UI. I’d benchmark searches to decide when to move them to a background isolate.
- **Fare freshness.** If a refresh fails, the app warns users and keeps the last valid graph so they can still plan a trip. I’d add a timestamp so they can see how old the fares are.

## Run locally

The original challenge archive contains the API. In this workspace the extracted server and a separate Flutter 3.50.3 stable checkout are available in the ignored `.planner-work` folder.

Start the server from the repository root.

```sh
python3 ".planner-work/TUI Challenge/api/simple_server.py"
```

In another terminal, from the repository root, run the app.

```sh
export PATH="$PWD/.planner-work/flutter/bin:$PATH"
cd trip_planner_app
flutter pub get
flutter run
```

Select the Android emulator when prompted. The app uses `http://10.0.2.2:8000` automatically on Android. To check the server on your computer, open `http://localhost:8000/health`. For a fresh checkout, use your own stable Flutter installation and extract the API from the original archive.
