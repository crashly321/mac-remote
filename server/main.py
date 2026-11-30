from fastapi import FastAPI
import subprocess

app = FastAPI(title="MacRemote Server")


@app.get("/ping")
def ping():
    """Проверка связи. Возвращает простое сообщение."""
    return {"status": "ok", "message": "Hello from Mac!"}


@app.get("/volume")
def get_volume():
    """Текущая громкость системы (0–100)."""
    result = subprocess.run(
        ["osascript", "-e", "output volume of (get volume settings)"],
        capture_output=True, text=True, check=True,
    )
    return {"volume": int(result.stdout.strip())}


@app.post("/volume/{level}")
def set_volume(level: int):
    """Установить громкость. level: 0–100."""
    level = max(0, min(100, level))
    subprocess.run(
        ["osascript", "-e", f"set volume output volume {level}"],
        check=True,
    )
    return {"volume": level}