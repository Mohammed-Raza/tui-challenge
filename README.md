# TUI Mobility Hub

[Flutter app and submission notes](trip_planner_app/README.md) · [Submission ZIP](TripPlanner.zip)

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

For Android emulators add `--dart-define=API_BASE_URL=http://10.0.2.2:8000`. For a fresh checkout, use your own stable Flutter installation and extract the API from the original archive.
