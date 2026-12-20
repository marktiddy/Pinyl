# Pinyl 🎵

Stream audio from your turntable (or any analog input) to AirPlay speakers including HomePod, via a Raspberry Pi (or a Mac).

Pinyl captures audio from a USB audio interface, converts it, and streams it to one or more AirPlay 2 devices on your network. It includes a web UI for control and a REST API for Home Assistant integration.

If you find this useful, [buy me a coffee](https://buymeacoffee.com/marktiddy) ☕

---

## Hardware

- [Raspberry Pi 5](https://geni.us/CvALl) — or any Mac (e.g. a Mac mini), see [Running on macOS](#running-on-macos)
- [Behringer UCA-202](https://geni.us/oZM6) USB audio interface
- Turntable with built-in phono preamp (or a separate phono preamp)
- RCA to 3.5mm or RCA to XLR cable depending on your interface
- AirPlay 2 speaker (e.g. HomePod Mini)

---

## Requirements

**Raspberry Pi / Linux (default)**

- Raspberry Pi OS (Lite or Full, 64-bit)
- Python 3.9+
- ffmpeg
- avahi-daemon

**macOS**

- macOS on Apple silicon or Intel
- [Homebrew](https://brew.sh), Python 3.9+ and ffmpeg

---

## Configuration

Pinyl has four settings. Set them as environment variables, or pass them on the command line when running `app.py` by hand (command-line flags win).

| Setting  | Environment variable | Flag         | Values             | Default |
| -------- | -------------------- | ------------ | ------------------ | ------- |
| Platform | `PINYL_PLATFORM`     | `--platform` | `linux` or `macos` | `linux` |
| Port     | `PINYL_PORT`         | `--port`     | Any free port      | `5050`  |
| Silence timeout | `PINYL_SILENCE_TIMEOUT` | `--silence-timeout` | Seconds, `0` = off | `300` |
| Silence threshold | `PINYL_SILENCE_THRESHOLD` | `--silence-threshold` | dB | `-50` |

The platform decides how audio is captured: `linux` uses ALSA (`arecord` and `plughw:X,0` devices), `macos` uses AVFoundation. For example:

```bash
python3 app.py --platform macos --port 5051
```

The Linux service file (`pinyl.service`) and the macOS install script both set these for you.

### Auto-stop on silence

When the input stays below the silence threshold for the whole timeout (5 minutes by default), Pinyl stops the stream, so the speakers aren't left playing nothing after a record ends. `GET /api/status` then shows `"streaming": false` and `"stopped_reason": "silence"`, which Home Assistant picks up as the switch turning off.

The level is measured on the raw input, before Pinyl's 4× gain. If streams stop while a record is still playing, lower the threshold (e.g. `-60`). If they never stop, raise it (e.g. `-40`): the hiss and run-out groove clicks after a side finishes can sit above `-50` dB on some setups. Set the timeout to `0` to turn auto-stop off.

On macOS, pass the settings to the install script: `./macos/install-launch-agent.sh --port 5051 --silence-timeout 600 --silence-threshold -45`. The examples below use port `5050`; use your own port if you changed it.

---

## Installation (Raspberry Pi / Linux)

### 1. Install system dependencies

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y ffmpeg avahi-daemon avahi-utils python3-pip
```

### 2. Clone the repo

```bash
git clone https://github.com/yourusername/pinyl.git /opt/pinyl
cd /opt/pinyl
```

### 3. Install Python dependencies

```bash
pip3 install -r requirements.txt --break-system-packages
```

### 4. Check your audio interface is detected

Plug in your USB audio interface and run:

```bash
arecord -l
```

You should see your device listed with a card number (e.g. `card 2`).

### 5. Install and start the service

The repo includes `pinyl.service`, a systemd unit that starts Pinyl automatically on boot.

Open it and change the `User=` line to match your Pi username if it isn't `mark`. To use a different port, change `PINYL_PORT` in the same file:

```bash
nano /opt/pinyl/pinyl.service
```

Then install and enable it:

```bash
sudo cp /opt/pinyl/pinyl.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable pinyl
sudo systemctl start pinyl
```

Confirm it's running:

```bash
sudo systemctl status pinyl
```

### 6. Open the web UI

Navigate to:

```
http://<your-pi-ip>:5050
```

e.g. `http://192.168.68.108:5050`

---

## Running on macOS

Pinyl also runs on a Mac, which is handy if you already have one (e.g. a Mac mini) next to the turntable. macOS has Bonjour built in, so there's no need for avahi.

### 1. Install dependencies

```bash
brew install ffmpeg python git
```

### 2. Clone the repo and install Python dependencies

```bash
git clone https://github.com/yourusername/pinyl.git ~/pinyl
cd ~/pinyl
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

Homebrew's Python won't install packages globally, so Pinyl uses its own virtual environment (`.venv`).

### 3. Check your audio interface is detected

```bash
ffmpeg -hide_banner -f avfoundation -list_devices true -i ""
```

Your interface should appear under **AVFoundation audio devices** (the UCA-202 shows as `USB Audio CODEC`). The `Input/output error` at the end is normal.

### 4. Run it once by hand

```bash
.venv/bin/python app.py --platform macos
```

Open `http://localhost:5050`, pick your input and speakers, and start a stream. macOS will ask for **microphone access** for Terminal — click **Allow**, or Pinyl can't capture audio. If macOS asks whether Python may accept incoming network connections, click **Allow** too. Press **Ctrl+C** to stop.

### 5. Start it automatically at login

```bash
./macos/install-launch-agent.sh              # default port 5050
./macos/install-launch-agent.sh --port 5051  # or another port
```

This installs a LaunchAgent that sets `PINYL_PLATFORM=macos`, starts Pinyl now and every time you log in, and restarts it if it stops. It uses `.venv` if it exists. Run it as your normal user, not with `sudo`. If you run it over SSH it asks for your password once, so it can start Pinyl in your logged-in session.

| Task           | Command                                              |
| -------------- | ---------------------------------------------------- |
| View live logs | `tail -f ~/Library/Logs/pinyl.log`                   |
| Restart        | `launchctl kickstart -k gui/$(id -u)/com.pinyl`      |
| Uninstall      | `./macos/install-launch-agent.sh --uninstall`        |

Make sure the Mac doesn't go to sleep: in **System Settings → Energy**, turn on **Prevent automatic sleeping when the display is off**.

**If it works by hand but not at login:** if the log shows ffmpeg failing with `Input/output error`, macOS has blocked the background service from using the microphone. Run `./macos/install-launch-agent.sh --uninstall`, then make Pinyl start from Terminal instead, which already has microphone access:

```bash
printf '#!/bin/zsh\ncd ~/pinyl && .venv/bin/python app.py --platform macos\n' > ~/pinyl/start-pinyl.command
chmod +x ~/pinyl/start-pinyl.command
```

Add `start-pinyl.command` in **System Settings → General → Login Items → Open at Login**.

---

## Managing the Service

| Task            | Command                        |
| --------------- | ------------------------------ |
| Check status    | `sudo systemctl status pinyl`  |
| Start           | `sudo systemctl start pinyl`   |
| Stop            | `sudo systemctl stop pinyl`    |
| Restart         | `sudo systemctl restart pinyl` |
| View live logs  | `sudo journalctl -u pinyl -f`  |
| Enable on boot  | `sudo systemctl enable pinyl`  |
| Disable on boot | `sudo systemctl disable pinyl` |

These commands are for the Linux service; see [Running on macOS](#running-on-macos) for the Mac equivalents.

After editing `app.py` or any project file, restart the service for changes to take effect:

```bash
sudo systemctl restart pinyl
```

---

## Usage

1. Open the web UI
2. Click **↻ Scan** to discover AirPlay speakers on your network
3. Select your audio input from the dropdown
4. Click one or more speakers to select them
5. Press **▶ Start Stream**
6. Audio from your turntable will play on the selected speakers

---

## REST API

| Method | Endpoint                 | Description                    |
| ------ | ------------------------ | ------------------------------ |
| GET    | `/api/status`            | Current stream status (includes `stopped_reason`: `"silence"` after an auto-stop) |
| POST   | `/api/stream/start`      | Start streaming                |
| POST   | `/api/stream/stop`       | Stop streaming                 |
| POST   | `/api/discover/speakers` | Scan for AirPlay speakers      |
| POST   | `/api/discover/inputs`   | Scan for audio inputs          |
| POST   | `/api/volume`            | Set volume `{"volume": 0-100}` |
| POST   | `/on`                    | Home Assistant on toggle       |
| POST   | `/off`                   | Home Assistant off toggle      |

### Example: start stream via curl

```bash
curl -X POST http://192.168.68.108:5050/api/stream/start \
  -H "Content-Type: application/json" \
  -d '{"input_device": "plughw:2,0", "speakers": ["<device-id>"], "volume": 70}'
```

Device IDs are returned by `GET /api/status` or `POST /api/discover/speakers`. Input device IDs come from `POST /api/discover/inputs`: on Linux they look like `plughw:2,0`, on macOS like `:USB Audio CODEC`.

---

## Troubleshooting

**No audio devices found**
Run `arecord -l` (Linux) or `ffmpeg -f avfoundation -list_devices true -i ""` (macOS) to confirm your interface is detected. Try a different USB port or powered hub. On a Mac, check the log line `Discovered inputs (...)` says `macos` — if it says `linux`, set `PINYL_PLATFORM=macos` or pass `--platform macos`.

**`Bootstrap failed: 125: Domain does not support specified action`**
`launchctl` couldn't reach your logged-in session. This happens over SSH or with `sudo`. Run the install script as your normal user. If it still fails, log in on the Mac and run it in Terminal there, or just log out and back in: the LaunchAgent starts automatically at login.

**`Bootstrap failed: 5: Input/output error`**
Check launchd's reason with `log show --last 5m --style compact --predicate 'process == "launchd"' | grep -i pinyl`. If it says *bad ownership/permissions*, run `chmod 644 ~/Library/LaunchAgents/com.pinyl.plist` and try again. The install script does this for you.

**Port already in use**
Set `PINYL_PORT` (or pass `--port`) to a free port. On macOS, avoid port 5000, which the AirPlay Receiver uses.

**ffmpeg exits immediately**
Check the Pinyl logs (`sudo journalctl -u pinyl -f`, or `~/Library/Logs/pinyl.log` on macOS) for the ffmpeg error output. On macOS, an `Input/output error` usually means microphone access was denied — check **System Settings → Privacy & Security → Microphone**. Run `arecord -D plughw:X,0 -f S16_LE -r 48000 -c 2 /tmp/test.wav` (replace X with your card number) to confirm the device records correctly outside of Pinyl.

**No AirPlay speakers found**
Ensure your Pi (or Mac) and speakers are on the same network. Run `avahi-browse -a | grep AirPlay` to check.

**Pi appears as an AirPlay speaker on the network**
This is caused by `shairport-sync` running as a service. Pinyl doesn't need it — disable it:

```bash
sudo systemctl disable --now shairport-sync
```

**Service won't start**
Check logs with `sudo journalctl -u pinyl -f`

---

## Notes

- Audio is captured at 48 kHz stereo and streamed as FLAC (compression level 0) via the RAOP protocol
- ffmpeg's `silencedetect` filter watches the input for the auto-stop; it doesn't change the audio
- ffmpeg applies a 4× input gain boost to compensate for the low output level of phono preamps — adjust the `volume=4.0` filter in `app.py` if your input is too loud or too quiet
- Volume control via the UI adjusts the AirPlay receiver volume; the ffmpeg gain is a separate fixed boost
- On Linux, audio device IDs use the `plughw:X,0` format, which allows ALSA to handle sample-rate conversion automatically
- On macOS, audio devices are referenced by name (e.g. `:USB Audio CODEC`) rather than index, because AVFoundation indexes change when devices are plugged in or removed; ffmpeg resamples to 48 kHz

---

## Home Assistant Integration

Copy the contents of `ha-configuration.yaml` into your Home Assistant `configuration.yaml`, then restart HA. A **Turntable** switch will appear which you can assign to any room/area.

To start a stream to a specific speaker, add a `rest_command` entry:

```yaml
rest_command:
  turntable_on:
    url: "http://<your-pi-ip>:5050/api/stream/start"
    method: POST
    content_type: "application/json"
    payload: '{"input_device": "plughw:2,0", "speakers": ["AA:BB:CC:DD:EE:FF"], "volume": 70}'

  turntable_off:
    url: "http://<your-pi-ip>:5050/api/stream/stop"
    method: POST
```

Replace `AA:BB:CC:DD:EE:FF` with your speaker's device ID (found via `GET /api/status`). You can then call `service: rest_command.turntable_on` from any automation or script.

---

## Siri Shortcuts / Apple Home Integration

You can control Pinyl from an iPhone or trigger it via an Apple Home automation using the **Get contents of URL** Shortcuts action, which makes HTTP requests.

### Start streaming

1. Open the **Shortcuts** app and create a new shortcut
2. Add a **Get contents of URL** action
3. Set the URL to `http://<your-pi-ip>:5050/api/stream/start`
4. Tap the URL field to expand options:
   - **Method:** POST
   - **Request Body:** JSON
   - Add the following key/value pairs:
     - `input_device` → `plughw:2,0`
     - `speakers` → `["AA:BB:CC:DD:EE:FF"]`
     - `volume` → `70`
5. Name the shortcut (e.g. *Turntable On*) and add it to your Home Screen or ask Siri

### Stop streaming

Create a second shortcut with the same setup but point the URL to `/api/stream/stop` with Method: POST and no body.

### Use in an Apple Home automation

1. Open the **Home** app → Automations → add a new automation
2. Choose your trigger (e.g. a time of day, an NFC tag, or an accessory state)
3. Tap **Convert to Shortcut**
4. Add a **Get contents of URL** action as above

This lets you say *"Hey Siri, Turntable On"* or trigger the stream automatically when you arrive home.

---

## License

MIT
