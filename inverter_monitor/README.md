# Inverter Monitor — Flutter App

Mobile app for the solar inverter monitor. Live **Dashboard**, **History** charts,
and a **Settings & Control** screen that sends PI30 commands through the backend.

- State management: `flutter_bloc` (Cubit)
- DI: `get_it` (manual registration — no `injectable`/`build_runner`)
- Networking: `dio` (REST) + `web_socket_channel` (live feed, auto-reconnect)
- Charts: `fl_chart`

## Project layout

```
lib/
├── main.dart                     app entry (init DI, runApp)
├── app.dart                      MaterialApp + theme
├── core/
│   ├── config/                   AppConfig + ConfigService (SharedPreferences)
│   ├── di/injection.dart         get_it registration
│   ├── models/                   InverterReading
│   ├── network/                  ApiClient (Dio) + WsClient (WebSocket)
│   ├── router/home_shell.dart    bottom-nav shell
│   └── theme/app_theme.dart      teal theme + status colours
└── features/
    ├── dashboard/                live cards (battery/solar/load/grid/temp/mode)
    ├── history/                  Today/7d/30d line charts
    └── settings/                 server config + inverter control
```

## First-time setup

This repo contains `lib/` and `pubspec.yaml` but **not** the platform runner
folders (`android/`, `ios/`, …). Generate them once without touching `lib/`:

```bash
cd inverter_monitor
flutter create .          # adds android/ios/etc, keeps lib & pubspec
flutter pub get
flutter analyze           # should be clean
flutter run               # on a connected device / emulator
```

## Point it at your backend

Open **Settings** in the app and set:

- **Backend URL** — your deployed server, e.g. `https://inverter.example.com`
  (Android emulator talking to a backend on the same PC: `http://10.0.2.2:3000`)
- **API key** — must match the backend's `API_KEY`.

Tap **Save & reconnect**. The WebSocket reconnects to the new server immediately.
Defaults live in `lib/core/config/app_config.dart` if you prefer to hard-code them.

## Screens

- **Dashboard** — subscribes to `/ws`; six cards with the handoff colour coding
  (battery >60 green / 30–60 orange / <30 red, PV active yellow, grid blue/grey).
  A live/connecting/offline badge sits in the app bar; pull to refresh.
- **History** — Today / 7 days / 30 days; line charts for Battery SOC, PV power,
  and Load power from `GET /history`.
- **Settings & Control** — edit the server connection; send output-priority,
  charger-priority, and max-charge-current commands (each behind a confirm
  dialog). Recent commands show their ACK/NAK/PENDING status.

## Notes

- The control commands are **queued** on the backend; the ESP8266 pulls them on
  its next cycle, sends them to the inverter, and reports ACK/NAK — which shows
  up in the Settings "Recent commands" list. This path is fully wired end-to-end.
- I could not run `flutter analyze`/`flutter test` in the environment this was
  written in (no Flutter SDK), so run them once on your machine — the code was
  written against the versions pinned in `pubspec.yaml`.
