from fastapi import FastAPI
import subprocess
import json
import base64
import re
import time

app = FastAPI(title="MacRemote Server")

# Индекс внешнего дисплея из `m1ddc display list`
# У вас это [1] DELL U2724D
M1DDC_DISPLAY = "1"


def run(cmd: list[str]) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout.strip()


# ---------- Ping ----------
@app.get("/ping")
def ping():
    return {"status": "ok", "message": "Hello from Mac!"}


# ---------- Громкость ----------
@app.get("/volume")
def get_volume():
    out = run(["osascript", "-e", "output volume of (get volume settings)"])
    return {"volume": int(out)}


@app.post("/volume/{level}")
def set_volume(level: int):
    level = max(0, min(100, level))
    run(["osascript", "-e", f"set volume output volume {level}"])
    return {"volume": level}


# ---------- Яркость (внешний через m1ddc + встроенный через AppleScript) ----------

_builtin_brightness = {"value": 50}  # приблизительное состояние встроенного дисплея


def _set_builtin_brightness(target: int):
    """Меняет яркость встроенного дисплея через эмуляцию F1/F2."""
    target = max(0, min(100, target))
    delta = target - _builtin_brightness["value"]
    if abs(delta) < 3:
        return None  # разница слишком мала — шаг всё равно будет больше

    # Одна "ступень" ≈ 6.25% (16 шагов от 0 до 100)
    steps = min(abs(round(delta / 6.25)), 16)
    key_code = "144" if delta > 0 else "145"  # 144 = ярче, 145 = тусклее

    for _ in range(steps):
        try:
            run(["osascript", "-e", f'tell application "System Events" to key code {key_code}'])
        except subprocess.CalledProcessError as e:
            return f"osascript: {e.stderr or e.stdout or 'exit ' + str(e.returncode)}"
        time.sleep(0.03)

    _builtin_brightness["value"] = target
    return None


@app.get("/brightness")
def get_brightness():
    debug = []
    external = 50
    try:
        out = run(["m1ddc", "get", "luminance"])
        match = re.search(r"\d+", out)
        if match:
            external = int(match.group())
        else:
            debug.append(f"no digits in m1ddc output {out!r}")
    except subprocess.CalledProcessError as e:
        debug.append(f"m1ddc exit {e.returncode}: {e.stderr!r}")
    except FileNotFoundError:
        debug.append("m1ddc not found in PATH")

    result = {"brightness": external, "builtin": _builtin_brightness["value"]}
    if debug:
        result["debug"] = "; ".join(debug)
    return result


@app.post("/brightness/{level}")
def set_brightness(level: int):
    level = max(0, min(100, level))
    debug = []

    try:
        run(["m1ddc", "set", "luminance", str(level)])
    except subprocess.CalledProcessError as e:
        debug.append(f"m1ddc exit {e.returncode}: {e.stderr!r}")
    except FileNotFoundError:
        debug.append("m1ddc not found in PATH")

    err = _set_builtin_brightness(level)
    if err:
        debug.append(f"builtin: {err}")

    result = {"brightness": level, "builtin": _builtin_brightness["value"]}
    if debug:
        result["debug"] = "; ".join(debug)
    return result


# ---------- Медиа ----------
@app.post("/media/{action}")
def media_action(action: str):
    allowed = {
        "playpause": "togglePlayPause",
        "next": "next",
        "previous": "previous",
    }
    if action not in allowed:
        return {"error": f"unknown action: {action}"}
    run(["nowplaying-cli", allowed[action]])
    return {"action": action}


@app.get("/media/nowplaying")
def nowplaying():
    try:
        raw = run(["nowplaying-cli", "get-raw"])
    except subprocess.CalledProcessError:
        return {"playing": False}

    if not raw:
        return {"playing": False}

    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        return {"playing": False}

    artwork_b64 = None
    artwork = data.get("kMRMediaRemoteNowPlayingInfoArtworkData")
    if artwork:
        try:
            # artwork уже приходит как base64-строка — просто прогоняем через decode+encode,
            # чтобы отдать клиенту валидный base64 на всякий случай
            artwork_b64 = base64.b64encode(base64.b64decode(artwork)).decode()
        except Exception:
            artwork_b64 = artwork

    return {
        "playing": data.get("kMRMediaRemoteNowPlayingInfoPlaybackRate", 0) == 1,
        "title": data.get("kMRMediaRemoteNowPlayingInfoTitle"),
        "artist": data.get("kMRMediaRemoteNowPlayingInfoArtist"),
        "album": data.get("kMRMediaRemoteNowPlayingInfoAlbum"),
        "artwork": artwork_b64,  # base64 PNG/JPEG или None
    }