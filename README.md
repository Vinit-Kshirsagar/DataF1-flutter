# DataF1 — Flutter app

iOS and Android client for DataF1. You pick a race, a session, and a driver, then read throttle, brake, speed, lap time, or top speed as a graph, with a short insight under it.

The API is [DataF1-backend](https://github.com/Vinit-Kshirsagar/DataF1-backend). Point this app at a running copy of that service.

## What you can do

- Walk the season calendar. The next race is called out at the top. Back moves one step: graph, metric, driver, session, race.
- Open a lap graph. Tap the line and the distance and value stay on screen. The axis marks corners as T1, T2, and so on when the track map has loaded.
- Drag the lap slider, or tap a corner on the circuit outline, to inspect a short stretch. That stretch is requested again so the line stays detailed.
- Export the graph you are looking at as a PNG, including a comparison of two drivers.
- Open race and qualifying results from a race card.
- Read the current drivers' and constructors' championships on separate tabs.
- Sign in to open Profile. The rest of the app works without an account.

## Stack

| Concern | Library |
|---|---|
| UI | Flutter, Dart `>=3.3.0 <4.0.0` |
| State | flutter_bloc |
| HTTP | Dio |
| Routes | go_router |
| On-device cache | shared_preferences |
| Tokens | flutter_secure_storage |
| Graph | Custom-painted chart in `telemetry_chart.dart` |
| Share | share_plus |

`fl_chart` is still listed in `pubspec.yaml`. The telemetry screen draws with its own painter.

## Layout

```
lib/
  main.dart                     orientation and .env
  app.dart                      theme, router, startup preload
  core/
    constants/app_colors.dart   colors and team colors
    theme/app_theme.dart
    network/dio_client.dart     base URL, auth header, errors
    cache/                      on-device TTL cache and startup preload
    router/app_router.dart
    widgets/                    bottom navigation, loading skeletons
  features/
    auth/                       login, register, JWT
    home/                       race → session → driver → metric
    telemetry/                  graph, track map, comparison, export
    results/                    race and qualifying classification
    predictions/                championship tables
    profile/                    signed-in account
```

A feature is split into `bloc/`, `data/`, and `view/` when it has all three. Predictions and results call their repositories from the screen.

## Run it locally

You need a Flutter SDK that satisfies the Dart constraint above, and the backend listening on port 8000.

```bash
git clone https://github.com/Vinit-Kshirsagar/DataF1-flutter.git
cd DataF1-flutter
flutter pub get
```

Create `.env` in the project root:

```bash
# iOS Simulator can use the Mac directly
API_BASE_URL=http://127.0.0.1:8000

# Android emulator reaches the host at 10.0.2.2
# API_BASE_URL=http://10.0.2.2:8000

# A physical phone needs your computer's LAN address
# API_BASE_URL=http://192.168.1.6:8000
```

`lib/core/network/dio_client.dart` falls back to the hosted API if `API_BASE_URL` is missing. For local work, set the variable.

```bash
flutter run
```

iOS needs local networking permission, which is already set in `ios/Runner/Info.plist`.

## Screens

| Route | What it is | Sign-in |
|---|---|---|
| `/home` | Calendar and the four-step picker | No |
| `/telemetry` | One driver's graph | No |
| `/explore` | Telemetry tab: picker, graph, and comparison | No |
| `/results` | Classification for one round | No |
| `/predictions` | Drivers and constructors tabs | No |
| `/profile` | Account | Yes. Otherwise the router sends you to `/login` |
| `/login`, `/register` | Account forms | No |

Home opens `/telemetry` with `context.push`, so the system back button returns to the metric list rather than resetting the season.

## How the graph stays quick

The phone keeps a telemetry series in memory and in SharedPreferences for 12 hours. A hit draws immediately. The statistical line is on screen first. The Groq paragraph replaces it when `POST /telemetry/summary` returns.

At launch, `PreloadService` asks for throttle, lap time, and top speed for a few drivers from the last three completed races. Choosing a session calls `POST /telemetry/warm` so the server starts loading that session before a driver is picked.

Throttle, brake, and speed share one response. The app stores the other two channels, so switching among them after they have been fetched does not wait on another download. The metric itself is chosen before the graph screen opens.

## Checks

```bash
flutter analyze
flutter test
```

## Design

The app is dark. `AppColors` in `lib/core/constants/app_colors.dart` is the palette: background `#0F0F0F`, cards `#1A1A1A`, accent `#FF1500`. Headlines use Barlow Condensed italic. Body text uses Barlow. Team colors on driver rows and graph lines come from `AppColors.teamColor`.
