#!/bin/bash
# Smoke-tests a built "Rank Checker.app" on a Mac (run by .github/workflows/smoke-test.yml).
#   1. The bundled Python server starts and answers /api/state.
#   2. A check can open Chrome, and Safari (WebKit, downloaded on first use), from inside
#      the bundle. Only the browser launch is tested; Google's answer doesn't matter.
#   3. The app itself starts and launches its server.
# Usage: scripts/smoke-test-mac.sh "path/to/Rank Checker.app"
set -uo pipefail

APP="$1"
SERVER="$APP/Contents/Resources/server/rank-checker-server"
WORK="$(mktemp -d)"
export RANK_CHECKER_DATA_DIR="$WORK/data"
FAILED=0

fail() { echo "::error::$1"; FAILED=1; }

[ -x "$SERVER" ] || { echo "::error::The bundled server is missing or not executable: $SERVER"; exit 1; }
file "$SERVER"

# Starts the server with stdin held open (it exits when stdin closes). Sets URL.
start_server() {
  rm -f "$WORK/in" "$WORK/server.log"
  mkfifo "$WORK/in"
  "$SERVER" --app < "$WORK/in" > "$WORK/server.log" 2>&1 &
  SERVER_PID=$!
  exec 3> "$WORK/in"
  URL=""
  for _ in $(seq 90); do
    URL=$(sed -n 's/^RANK_CHECKER_URL //p' "$WORK/server.log" | head -1)
    [ -n "$URL" ] && return 0
    kill -0 "$SERVER_PID" 2>/dev/null || break
    sleep 1
  done
  echo "--- server.log"; cat "$WORK/server.log"
  return 1
}

stop_server() {
  exec 3>&-
  for _ in $(seq 20); do kill -0 "$SERVER_PID" 2>/dev/null || break; sleep 0.5; done
  kill "$SERVER_PID" 2>/dev/null
  # Browsers the check opened.
  pkill -f "Google Chrome for Testing|Google Chrome.app|ms-playwright/webkit" 2>/dev/null
  sleep 1
}

# Starts a one-keyword check in the given browser and waits until the server reports
# which browser it opened (or an error).
check_browser() {
  local browser="$1" expected="$2"
  echo "== Browser: $browser"
  start_server || { fail "The server didn't start for the $browser test."; return; }
  curl -fsS -X POST "${URL}api/run" -H 'Content-Type: application/json' \
    -d "{\"keywords\":\"harting connector\",\"domain\":\"\",\"pause_min\":0,\"pause_max\":0,\"browser\":\"$browser\"}" >/dev/null \
    || { fail "Couldn't start a $browser check."; stop_server; return; }
  local result=""
  for _ in $(seq 240); do
    result=$(curl -fsS "${URL}api/state" | python3 -c '
import json, sys
job = json.load(sys.stdin)["job"]
if job.get("browser"):
    print("ok " + job["browser"])
elif job.get("phase") == "error" or (not job.get("running") and job.get("error")):
    print("error " + str(job.get("error")))
elif not job.get("running") and job.get("phase") not in ("starting", "idle"):
    print("error The check ended without opening a browser.")
')
    [ -n "$result" ] && break
    sleep 1
  done
  case "$result" in
    "ok $expected") echo "Opened $expected." ;;
    ok*) fail "Asked for $browser but got: ${result#ok }" ;;
    error*) fail "$browser: ${result#error }" ;;
    *) fail "$browser didn't open within 4 minutes." ;;
  esac
  [ "$FAILED" = 1 ] && { echo "--- server.log"; cat "$WORK/server.log"; }
  stop_server
}

echo "== Server"
if start_server; then
  curl -fsS "${URL}api/state" | python3 -c 'import json, sys; d = json.load(sys.stdin); assert "history" in d and "job" in d' \
    && echo "Server answered at $URL" || fail "The server started but /api/state didn't answer properly."
  stop_server
else
  fail "The bundled server didn't start."
fi

check_browser chrome Chrome
check_browser safari Safari

echo "== App"
EXE="$APP/Contents/MacOS/$(defaults read "$PWD/$APP/Contents/Info" CFBundleExecutable 2>/dev/null || ls "$APP/Contents/MacOS" | head -1)"
"$EXE" > "$WORK/app.log" 2>&1 &
APP_PID=$!
started=0
for _ in $(seq 60); do
  if pgrep -f "Contents/Resources/server/rank-checker-server" >/dev/null; then started=1; break; fi
  kill -0 "$APP_PID" 2>/dev/null || break
  sleep 1
done
if [ "$started" = 1 ]; then
  echo "The app started its server."
  sleep 5
  kill -0 "$APP_PID" 2>/dev/null || fail "The app quit shortly after starting."
else
  fail "The app didn't start its server within a minute."
  cat "$WORK/app.log"
fi
LOG="$HOME/Library/Logs/uk.co.paramountdigital.rank-checker/server.log"
[ -f "$LOG" ] && { echo "--- app server.log"; cat "$LOG"; }
kill "$APP_PID" 2>/dev/null
pkill -f "rank-checker-server" 2>/dev/null

exit "$FAILED"
