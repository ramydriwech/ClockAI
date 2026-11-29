#!/usr/bin/env bash
# ClockAI demo: starts the backend (in-memory DB, demo accounts) and the app, with one command.
#
#   bash demo/run_demo.sh            # auto: running Android emulator, otherwise Chrome
#   bash demo/run_demo.sh chrome     # force Chrome
#   bash demo/run_demo.sh android    # running Android device/emulator (boots one if needed)
#   bash demo/run_demo.sh backend    # API only
#
# Quitting the app (press q, or Ctrl+C) also stops the backend.
set -euo pipefail

TARGET="${1:-auto}"
PORT="${PORT:-8000}"
DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$DEMO_DIR")"
BACKEND="$ROOT/backend"
MOBILE="$ROOT/mobile"
LOG_DIR="$DEMO_DIR/.logs"
mkdir -p "$LOG_DIR"

step() { printf '\n\033[36m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
fail() { printf '\n\033[31m[x] %s\033[0m\n' "$*"; exit 1; }
healthy() { curl -fsS "http://127.0.0.1:$PORT/health" 2>/dev/null | grep -q ClockAI; }

case "$TARGET" in auto|android|chrome|backend) ;; *) fail "unknown target '$TARGET' (auto|android|chrome|backend)";; esac

# ------------------------------------------------------------------ Python env
step "Backend environment"
PYTHON="$(command -v python3 || command -v python || true)"
[ -n "$PYTHON" ] || fail "Python 3.11+ is required."
"$PYTHON" -c 'import sys; sys.exit(sys.version_info < (3, 11))' || fail "Python 3.11+ is required (found $("$PYTHON" -V))."

VENV="$BACKEND/.venv"
if [ ! -d "$VENV" ]; then info "creating virtual environment"; "$PYTHON" -m venv "$VENV"; fi
if [ -x "$VENV/bin/python" ]; then PY="$VENV/bin/python"; else PY="$VENV/Scripts/python.exe"; fi

STAMP="$VENV/.clockai-requirements"
REQ_HASH="$("$PY" -c "import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest().upper())" "$BACKEND/requirements.txt")"
if [ "$(cat "$STAMP" 2>/dev/null || true)" != "$REQ_HASH" ]; then
  info "installing dependencies - first run takes a few minutes"
  "$PY" -m pip install --quiet --upgrade pip
  "$PY" -m pip install --quiet torch torchvision --index-url https://download.pytorch.org/whl/cpu
  "$PY" -m pip install --quiet -r "$BACKEND/requirements.txt"
  echo "$REQ_HASH" > "$STAMP"
else
  info "dependencies up to date"
fi
"$PY" -c "import torch, fastapi, shap" 2>/dev/null || fail "backend/.venv looks broken - delete it and run this script again."

# ------------------------------------------------------------------ Backend
BACKEND_PID=""
cleanup() {
  if [ -n "$BACKEND_PID" ] && kill -0 "$BACKEND_PID" 2>/dev/null; then
    step "Stopping backend"
    # Git Bash / MSYS: the API runs as a native Windows process that a POSIX kill does not reach.
    local winpid
    winpid="$(cat "/proc/$BACKEND_PID/winpid" 2>/dev/null || true)"
    if [ -n "$winpid" ] && command -v taskkill >/dev/null 2>&1; then
      taskkill //F //T //PID "$winpid" >/dev/null 2>&1 || true
    fi
    kill "$BACKEND_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

if healthy; then
  step "Backend already running on port $PORT - reusing it"
else
  step "Starting backend"
  (cd "$BACKEND" && exec "$PY" -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT" --env-file "$DEMO_DIR/.env.demo") \
    >"$LOG_DIR/backend.out.log" 2>"$LOG_DIR/backend.log" &
  BACKEND_PID=$!
  for _ in $(seq 1 150); do
    healthy && break
    kill -0 "$BACKEND_PID" 2>/dev/null || fail "Backend stopped during start-up. See $LOG_DIR/backend.log"
    sleep 2
  done
  healthy || fail "Backend did not become healthy. See $LOG_DIR/backend.log"
  info "API ready on http://localhost:$PORT  (docs: http://localhost:$PORT/docs)"
fi

printf '\n    Demo accounts (password Demo1234):\n      doctor@clockai.demo   user@clockai.demo   admin@clockai.demo\n'

if [ "$TARGET" = backend ]; then step "Backend only - press Ctrl+C to stop"; wait "$BACKEND_PID"; exit 0; fi

# ------------------------------------------------------------------ App
if ! command -v flutter >/dev/null 2>&1; then
  step "Flutter not found - running the backend only"
  info "Install Flutter (https://docs.flutter.dev/get-started/install) to launch the app."
  info "Meanwhile, try the API at http://localhost:$PORT/docs - press Ctrl+C to stop."
  wait "$BACKEND_PID"; exit 0
fi

cd "$MOBILE"
step "Preparing the app"
flutter pub get >/dev/null

# First Android device: "<id> <emulator:true|false> <name>"
android_device() {
  flutter devices --machine 2>/dev/null | "$PY" -c "
import json, sys
try: devices = json.load(sys.stdin)
except Exception: devices = []
for d in devices:
    if str(d.get('targetPlatform', '')).startswith('android'):
        print(d['id'], str(d.get('emulator', False)).lower(), d.get('name', d['id'])); break"
}

DEVICE=""
if [ "$TARGET" != chrome ]; then
  DEVICE="$(android_device)"
  if [ -z "$DEVICE" ] && [ "$TARGET" = android ]; then
    EMU="$(flutter emulators 2>/dev/null | awk '/android/ {print $1; exit}')"
    [ -n "$EMU" ] || fail "No Android emulator found. Create one in Android Studio (Device Manager) or use: bash demo/run_demo.sh chrome"
    info "booting emulator $EMU"; flutter emulators --launch "$EMU" >/dev/null
    for _ in $(seq 1 48); do sleep 5; DEVICE="$(android_device)"; [ -n "$DEVICE" ] && break; done
    [ -n "$DEVICE" ] || fail "The emulator did not come online."
  fi
fi

if [ -n "$DEVICE" ]; then
  read -r DEV_ID DEV_EMU DEV_NAME <<<"$DEVICE"
  if [ "$DEV_EMU" = true ]; then API="http://10.0.2.2:$PORT"; else
    IP="$("$PY" -c "import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.connect(('8.8.8.8', 80)); print(s.getsockname()[0])")"
    API="http://$IP:$PORT"
  fi
  step "Launching ClockAI on $DEV_NAME  (API: $API)"
  flutter run -d "$DEV_ID" --dart-define=API_BASE_URL="$API" --dart-define=DEMO_MODE=true
else
  step "Launching ClockAI in Chrome  (API: http://localhost:$PORT)"
  info "Tip: open DevTools (F12) and toggle the device toolbar for a phone-sized view."
  flutter run -d chrome --web-port 8080 --dart-define=API_BASE_URL="http://localhost:$PORT" --dart-define=DEMO_MODE=true
fi
