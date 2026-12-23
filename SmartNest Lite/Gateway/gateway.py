"""SmartNest gateway: Arduino (USB) <-> Firebase Realtime Database.

Setup once:  python -m pip install pyserial
             fill in config.json
Run:         python gateway.py
Close the Arduino IDE Serial Monitor first: only one program can use the port.
"""
import getpass
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

import serial
from serial.tools import list_ports

HERE = Path(__file__).resolve().parent
TOKEN_FILE = HERE / "login_token.txt"      # private: never upload or share this file
STATE_EVERY = 2        # seconds between live updates
READING_EVERY = 30     # seconds between saved history points
LOG = open(HERE / "gateway_log.txt", "w", encoding="utf-8", buffering=1)


def print(*args):                          # screen + log file (never logs what you type)
    line = " ".join(str(a) for a in args)
    sys.stdout.write(line + "\n")
    sys.stdout.flush()
    LOG.write(line + "\n")


DEFAULTS = {"lightMode": "A", "fanMode": "A", "fanTemp": 30, "fireTemp": 50}
COMMAND = {"lightMode": "L", "fanMode": "F", "fanTemp": "T", "fireTemp": "A"}


def http(method, url, body=None, form=False):
    data = None
    headers = {}
    if body is not None:
        data = (urllib.parse.urlencode(body) if form else json.dumps(body)).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
    req = urllib.request.Request(url, data, headers, method=method)
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.loads(r.read() or b"null")


class Cloud:
    def __init__(self, cfg):
        self.key = cfg["apiKey"]
        self.db = cfg["databaseUrl"].rstrip("/")
        self.auth_url = cfg.get("authUrl", "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword")
        self.token_url = cfg.get("tokenUrl", "https://securetoken.googleapis.com/v1/token")
        self.root = "devices/" + cfg.get("deviceId", "smartnest1")
        self.token = None
        self.expires = 0
        self.refresh = TOKEN_FILE.read_text().strip() if TOKEN_FILE.exists() else None

    def sign_in(self, email, password):
        r = http("POST", f"{self.auth_url}?key={self.key}",
                 {"email": email, "password": password, "returnSecureToken": True})
        self._store(r["idToken"], r["refreshToken"], r["expiresIn"])

    def _store(self, token, refresh, seconds):
        self.token, self.refresh = token, refresh
        self.expires = time.time() + int(seconds) - 120
        TOKEN_FILE.write_text(refresh)

    def renew(self):
        r = http("POST", f"{self.token_url}?key={self.key}",
                 {"grant_type": "refresh_token", "refresh_token": self.refresh}, form=True)
        self._store(r["id_token"], r["refresh_token"], r["expires_in"])

    def call(self, method, path, body=None):
        if time.time() >= self.expires:
            self.renew()
        return http(method, f"{self.db}/{self.root}{path}.json?auth={self.token}", body)


class Stats:
    """Daily totals the app shows: average, min, max and how often each device was triggered."""

    def __init__(self):
        self.day, self.data, self.previous = None, None, None

    def add(self, day, s, load):
        if day != self.day:
            self.data = load(day) or {"sum": 0, "count": 0, "min": s["temp"], "max": s["temp"],
                                      "lightCount": 0, "fanCount": 0, "alarmCount": 0, "motionCount": 0}
            self.day = day
        d = self.data
        d["sum"] = round(d["sum"] + s["temp"], 1)
        d["count"] += 1
        d["min"], d["max"] = min(d["min"], s["temp"]), max(d["max"], s["temp"])
        fired = [k for k in ("light", "fan", "alarm", "motion")
                 if self.previous and s[k] and not self.previous[k]]
        for k in fired:
            d[k + "Count"] += 1
        self.previous = s
        return fired


def find_port(cfg):
    if cfg.get("port"):
        return cfg["port"]
    ports = list(list_ports.comports())
    for p in ports:
        if p.vid in (0x2341, 0x2A03, 0x1A86, 0x10C4, 0x0403):   # Arduino and common USB-serial chips
            return p.device
    raise serial.SerialException("Arduino not found. Check the USB cable, or set \"port\" in config.json")


def valid(settings):
    """Never trust cloud values blindly: fall back to safe defaults."""
    out = dict(DEFAULTS)
    settings = settings or {}
    for k in ("lightMode", "fanMode"):
        if str(settings.get(k)) in ("A", "0", "1"):
            out[k] = str(settings[k])
    for k, low, high in (("fanTemp", 10, 45), ("fireTemp", 35, 90)):
        v = settings.get(k)
        if isinstance(v, (int, float)) and low <= v <= high:
            out[k] = round(v, 1)
    return out


def run(cfg, cloud):
    stats, pending = Stats(), {}
    next_state = next_reading = next_poll = next_try = 0
    wanted = None
    with serial.Serial(find_port(cfg), 9600, timeout=0.2) as port:
        print(f"Arduino connected on {port.port}")
        last_line = time.time()
        while True:
            raw = port.readline().decode("ascii", "ignore").strip()
            now = time.time()
            state = None
            if raw.startswith("{"):
                try:
                    state = json.loads(raw)
                    last_line = now
                except ValueError:
                    pass                                  # half a line right after connecting
            elif raw:
                print("Arduino:", raw)
            if now - last_line > 15:
                raise serial.SerialException("No data from the Arduino. Is SmartNest_IoT uploaded?")

            try:
                if now >= next_poll and now >= next_try:
                    next_poll = now + 1
                    wanted = valid(cloud.call("GET", "/settings"))
                if state:
                    if wanted:                            # also restores settings after an Arduino reset
                        for k, letter in COMMAND.items():
                            if state[k] != wanted[k]:
                                port.write(f"{letter}:{wanted[k]}\n".encode())
                                time.sleep(0.05)
                    day = datetime.fromtimestamp(now).strftime("%Y-%m-%d")
                    if now >= next_try or stats.day == day:
                        fired = stats.add(day, state, lambda d: cloud.call("GET", f"/daily/{d}"))
                        ms = int(now * 1000)
                        for k in fired:
                            pending[f"events/{ms}_{k}"] = {"ts": ms, "type": "trigger", "device": k,
                                                           "value": state["temp"]}
                        if now >= next_reading:
                            next_reading = now + READING_EVERY
                            pending[f"readings/{day}/{ms}"] = {k: state[k] for k in
                                                               ("temp", "motion", "light", "fan", "alarm")}
                        pending[f"daily/{day}"] = dict(stats.data)
                        pending["state"] = {**state, "ts": ms}
                        if now >= next_try and (now >= next_state or fired):
                            next_state = now + STATE_EVERY
                            cloud.call("PATCH", "", pending)
                            pending = {}
                            print(f"{datetime.now():%H:%M:%S}  {state['temp']} C  light={state['light']} "
                                  f"fan={state['fan']} alarm={state['alarm']}  saved")
            except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
                next_try = time.time() + 5                # readings stay in memory until the internet is back
                print("Cloud problem, retrying in 5 s:", e)


def main():
    cfg = json.loads((HERE / "config.json").read_text(encoding="utf-8"))
    if "PUT_" in cfg["apiKey"] + cfg["databaseUrl"]:
        sys.exit("Open config.json and fill in apiKey and databaseUrl first.")
    cloud = Cloud(cfg)
    while True:
        try:
            if not cloud.refresh:
                print("Waiting for you to sign in here...")
                cloud.sign_in(input("Firebase email: ").strip(), getpass.getpass("Password (hidden): "))
            cloud.call("GET", "/settings")
            break
        except urllib.error.HTTPError as e:
            print("Login failed:", e.code, e.read().decode(errors="ignore")[:200])
            cloud.refresh = None
        except urllib.error.URLError as e:
            print("No internet, retrying in 5 s:", e.reason)
            time.sleep(5)
    print("Cloud connected. Press Ctrl+C to stop.")
    while True:
        try:
            run(cfg, cloud)
        except serial.SerialException as e:
            print("Arduino problem:", e, "- retrying in 3 s")
            time.sleep(3)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nStopped.")
