# ClockAI app (Flutter)

Client for the ClockAI platform. It runs on Android, iOS and the web.

## Features

- Email/password sign-in and sign-up with three roles: patient, doctor and administrator. One-tap demo accounts appear in demo builds.
- **New screening:** full-screen camera with a framing guide, or upload from the gallery.
- **Analysis view:** live progress while the backend scores and explains the drawing.
- **Result:**
  - 0–5 CDT score gauge, colour-coded by severity, with its clinical meaning and the model's confidence;
  - a **Drawing / AI attention** switch showing the SHAP overlay (red supports the score, blue argues against it);
  - probabilities for all six scores, and a plain-language "Why this score?" explanation.
- **Clinician review** (doctor/admin): approve, or correct the score with a written justification. Corrections feed the next model update.
- **History** grouped by day, with filters (all · awaiting review · approved · corrected).
- **Team database:** screenings shared with the team (doctor/admin).
- **Model updates:** administrators approve or reject fine-tuning runs from the home screen.
- Light and dark themes. JWT kept in secure storage, with an offline cache of recent history.

## Architecture

| Concern | Package |
|---|---|
| Navigation | `go_router` (stateful shell with bottom navigation) |
| State | `flutter_riverpod` |
| Networking | `dio` |
| Secure storage / cache | `flutter_secure_storage`, `shared_preferences` |
| Camera / gallery | `camera`, `image_picker`, `permission_handler` |

```
lib/
├── app/          router + app root
├── core/         config, theme (colours, typography), network, storage, shared widgets
└── features/     auth · home · camera · result · history · notifications
```

## Run

The easiest way is the one-command launcher at the repository root: `demo/run_demo.ps1` or `demo/run_demo.sh`. It starts the backend too.

To run the app manually against a backend:

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000                    # Android emulator
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000          # web
flutter run --dart-define=API_BASE_URL=http://<your-LAN-IP>:8000                # physical device
```

| `--dart-define` | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `http://10.0.2.2:8000` on Android, `http://localhost:8000` elsewhere | backend URL |
| `DEMO_MODE` | `false` | show one-tap demo accounts on the login screen |

## Permissions

Camera, photo library and internet. Plain HTTP is allowed for local development (`usesCleartextTraffic`), so use HTTPS in production.
