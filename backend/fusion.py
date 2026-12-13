import os
from datetime import datetime, timezone, timedelta
import db
from openmeteo_weather import prevision

LAT, LON = float(os.getenv("FARM_LAT", "33.89")), float(os.getenv("FARM_LON", "-5.55"))
TBASE = 10.0

def _smap(lat, lon):
    """Humidité de surface issue du profil SMAP existant (step2_soil), en % ou None."""
    try:
        from step2_soil.smap_soil import get_smap_moisture
        return get_smap_moisture(lat, lon).get("surface_soil_moisture_pct")
    except Exception:
        return None

def _age_min(ts):
    t = datetime.fromisoformat(ts.replace("Z", "+00:00"))
    return (datetime.now(timezone.utc) - t).total_seconds() / 60

def humidite_sol():
    recents = [m for m in db.latest() if _age_min(m["ts"]) < 30]
    vals = [v for m in recents for v in (m["humidite_sol_1"], m["humidite_sol_2"]) if v is not None]
    if vals:
        return {"valeur": round(sum(vals) / len(vals), 1), "source": "capteur"}
    v = _smap(LAT, LON)
    return {"valeur": v, "source": "SMAP" if v is not None else "indisponible"}

def degres_jours(jours=30):
    depuis = (datetime.now(timezone.utc) - timedelta(days=jours)).strftime("%Y-%m-%dT%H:%M:%SZ")
    par_jour = {}
    for m in db.history(depuis=depuis, limit=200000):
        if m["temperature_air"] is not None:
            par_jour.setdefault(m["ts"][:10], []).append(m["temperature_air"])
    if len(par_jour) >= 2:
        dd = sum(max(0, (max(v) + min(v)) / 2 - TBASE) for v in par_jour.values())
        return {"valeur": round(dd, 1), "source": "capteur"}
    try:
        p = prevision(LAT, LON, 3)
        dd = sum(max(0, (j["tmax"] + j["tmin"]) / 2 - TBASE) for j in p)
        return {"valeur": round(dd, 1), "source": "Open-Meteo"}
    except Exception:
        return {"valeur": None, "source": "indisponible"}

def entrees_rendement():
    h, d = humidite_sol(), degres_jours()
    return {"humidite_sol_pct": h["valeur"], "source_humidite": h["source"],
            "degres_jours": d["valeur"], "source_temperature": d["source"]}