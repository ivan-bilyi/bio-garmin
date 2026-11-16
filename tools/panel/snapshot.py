#!/usr/bin/env python3
"""The real state for the faces panel, taken when the page is rebuilt (Ivan's choice: a snapshot,
not live data, since the page cannot reach the network or hold the token).

    python3 tools/panel/snapshot.py    -> local/panel/snapshot.json

  alert    our alert service, as the watch asks it (local/alert.conf: URL, TOKEN)
  weather  Open-Meteo, current temperature and weather code, mapped to the face's icon kinds
  sun      sunrise and sunset from two days back to two weeks ahead, for day and night on the faces
Place: local/panel.conf (LAT, LON), never committed. Only derived values reach the page.
"""
import json, os, time, urllib.parse, urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")


def conf(path):
    out = {}
    for line in open(os.path.join(ROOT, path)):
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.strip().split("=", 1)
            out[k] = v
    return out


def get(url, headers=None):
    req = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.load(r)


# WMO weather code -> the face's icon kinds: 0 clear day, 1 clear night, 2 partly day,
# 3 partly night, 4 cloudy, 5 rain, 6 snow, 7 thunder, 8 fog (BioFaceView.weatherKind)
def kind(code, day):
    if code == 0:
        return 0 if day else 1
    if code in (1, 2):
        return 2 if day else 3
    if code == 3:
        return 4
    if code in (45, 48):
        return 8
    if code in (71, 73, 75, 77, 85, 86):
        return 6
    if code >= 95:
        return 7
    if 51 <= code <= 67 or 80 <= code <= 82:
        return 5
    return 4


def main():
    place = conf("local/panel.conf")
    lat, lon = float(place["LAT"]), float(place["LON"])
    snap = {"takenAt": int(time.time())}
    try:
        a = conf("local/alert.conf")
        q = urllib.parse.urlencode({"lat": "%.2f" % lat, "lon": "%.2f" % lon})
        ans = get(a["URL"] + "?" + q, {"Authorization": "Bearer " + a["TOKEN"]})
        snap["alert"] = {k: ans[k] for k in ("s", "t", "k") if k in ans}
    except Exception as e:      # the page shows "no data", as the watch would
        snap["alert"] = None
        print("alert: failed (%s)" % type(e).__name__)
    w = get("https://api.open-meteo.com/v1/forecast?" + urllib.parse.urlencode({
        "latitude": "%.2f" % lat, "longitude": "%.2f" % lon,
        "current": "temperature_2m,weather_code,is_day", "daily": "sunrise,sunset",
        "timezone": "UTC", "timeformat": "unixtime", "past_days": 2, "forecast_days": 14}))
    cur = w["current"]
    snap["weather"] = {"temp": round(cur["temperature_2m"]), "kind": kind(cur["weather_code"], cur["is_day"] == 1),
                       "code": cur["weather_code"]}
    ev = [[t, True] for t in w["daily"]["sunrise"]] + [[t, False] for t in w["daily"]["sunset"]]
    snap["sun"] = sorted(ev)
    os.makedirs(os.path.join(ROOT, "local", "panel"), exist_ok=True)
    with open(os.path.join(ROOT, "local", "panel", "snapshot.json"), "w") as fh:
        json.dump(snap, fh)
    al = snap["alert"]
    print("snapshot %s: alert %s, weather %s°, kind %d (WMO %d), %d sun events" % (
        time.strftime("%H:%M", time.localtime(snap["takenAt"])),
        (al.get("s"), al.get("k")) if al else None, snap["weather"]["temp"], snap["weather"]["kind"],
        snap["weather"]["code"], len(ev)))


if __name__ == "__main__":
    main()
