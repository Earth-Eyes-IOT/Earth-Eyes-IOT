import requests

def prevision(lat: float, lon: float, jours: int = 3):
    r = requests.get(
        "https://api.open-meteo.com/v1/forecast",
        params={"latitude": lat, "longitude": lon, "forecast_days": jours,
                "daily": "precipitation_sum,temperature_2m_max,temperature_2m_min",
                "timezone": "auto"},
        timeout=10,
    )
    r.raise_for_status()
    d = r.json()["daily"]
    return [{"date": d["time"][i], "pluie_mm": d["precipitation_sum"][i] or 0.0,
             "tmax": d["temperature_2m_max"][i], "tmin": d["temperature_2m_min"][i]}
            for i in range(len(d["time"]))]

def pluie_prevue_mm(lat: float, lon: float, jours: int = 2) -> float:
    return sum(j["pluie_mm"] for j in prevision(lat, lon, jours))
