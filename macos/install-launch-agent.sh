#!/bin/bash
# Installs (or removes) a launchd LaunchAgent so Pinyl starts when you log in on macOS.
#
#   ./macos/install-launch-agent.sh              # install on the default port (5050)
#   ./macos/install-launch-agent.sh --port 5051  # install on another port
#   ./macos/install-launch-agent.sh --silence-timeout 600 --silence-threshold -45
#   ./macos/install-launch-agent.sh --uninstall  # stop it and remove it
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
  echo "Run this as your normal user, not with sudo." >&2
  exit 1
fi

LABEL="com.pinyl"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/pinyl.log"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PINYL_PORT:-5050}"
SILENCE_TIMEOUT="${PINYL_SILENCE_TIMEOUT:-}"
SILENCE_THRESHOLD="${PINYL_SILENCE_THRESHOLD:-}"
DOMAIN="gui/$(id -u)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --port) PORT="$2"; shift 2 ;;
    --silence-timeout) SILENCE_TIMEOUT="$2"; shift 2 ;;
    --silence-threshold) SILENCE_THRESHOLD="$2"; shift 2 ;;
    --uninstall)
      launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
      rm -f "$PLIST"
      echo "Pinyl LaunchAgent removed."
      exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ -x "$REPO/.venv/bin/python" ]]; then
  PYTHON="$REPO/.venv/bin/python"
else
  PYTHON="$(command -v python3)"
fi

if ! command -v ffmpeg >/dev/null; then
  echo "ffmpeg not found. Install it with: brew install ffmpeg" >&2
  exit 1
fi
FFMPEG_DIR="$(dirname "$(command -v ffmpeg)")"

# Optional settings: only written to the plist when given, so app.py's defaults apply otherwise.
EXTRA_ENV=""
[[ -n "$SILENCE_TIMEOUT" ]] && EXTRA_ENV+="    <key>PINYL_SILENCE_TIMEOUT</key><string>$SILENCE_TIMEOUT</string>
"
[[ -n "$SILENCE_THRESHOLD" ]] && EXTRA_ENV+="    <key>PINYL_SILENCE_THRESHOLD</key><string>$SILENCE_THRESHOLD</string>
"

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PYTHON</string>
    <string>$REPO/app.py</string>
  </array>
  <key>WorkingDirectory</key><string>$REPO</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>$FFMPEG_DIR:/usr/bin:/bin</string>
    <key>PYTHONUNBUFFERED</key><string>1</string>
    <key>PINYL_PLATFORM</key><string>macos</string>
    <key>PINYL_PORT</key><string>$PORT</string>
$EXTRA_ENV  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
PLIST
# launchd refuses a plist that group or others can write to, which happens
# when the shell's umask is permissive.
chmod 644 "$PLIST"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
if ! launchctl bootstrap "$DOMAIN" "$PLIST" 2>/dev/null; then
  # Over SSH the login (gui) session isn't reachable directly; asuser can reach it.
  if ! sudo launchctl asuser "$(id -u)" launchctl bootstrap "$DOMAIN" "$PLIST"; then
    echo "Pinyl is installed but couldn't be started from this session." >&2
    echo "It will start the next time you log in on the Mac, or run this in Terminal on the Mac:" >&2
    echo "  launchctl bootstrap $DOMAIN $PLIST" >&2
    exit 1
  fi
fi

echo "Pinyl installed as a LaunchAgent and started."
echo "  Web UI: http://localhost:$PORT"
echo "  Logs:   tail -f $LOG"
