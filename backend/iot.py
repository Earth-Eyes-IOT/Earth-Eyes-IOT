import json, os
from typing import Optional
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, HTTPException
from pydantic import BaseModel
import db, notifications
from datetime import datetime, timezone, timedelta
from openmeteo_weather import prevision, pluie_prevue_mm
from ml import moisture, disease, anomaly


router = APIRouter()
LAT, LON = float(os.getenv("FARM_LAT", "33.89")), float(os.getenv("FARM_LON", "-5.55"))

class Mesure(BaseModel):          # un champ absent = le nœud n'a pas ce capteur
    noeud: str
    parcelle: str = "p1"
    humidite_sol_1: Optional[float] = None
    humidite_sol_2: Optional[float] = None
    temperature_air: Optional[float] = None
    humidite_air: Optional[float] = None
    pluie: Optional[float] = None
    niveau_cuve_pct: Optional[float] = None
    pompe: Optional[str] = None
    timestamp: Optional[str] = None

class Statut(BaseModel):
    noeud: str
    statut: str

class Pompe(BaseModel):
    action: str
    parcelle: str = "p1"

class Seuils(BaseModel):
    seuil_min: Optional[float] = None
    seuil_max: Optional[float] = None
    mode_auto: Optional[bool] = None

class Manager:
    def __init__(self): self.conns = set()
    async def connect(self, ws): await ws.accept(); self.conns.add(ws)
    def disconnect(self, ws): self.conns.discard(ws)
    async def broadcast(self, data):
        for ws in list(self.conns):
            try: await ws.send_json(data)
            except Exception: self.disconnect(ws)
manager = Manager()

def _out(r):                      # format du contrat : timestamp, sans id
    r = dict(r); r["timestamp"] = r.pop("ts", None); r.pop("id", None)
    return r

def _age_s(ts):
    t = datetime.fromisoformat(ts.replace("Z", "+00:00"))
    return (datetime.now(timezone.utc) - t).total_seconds()

def publier_pompe(action, parcelle="p1"):
    try:
        import paho.mqtt.client as mqtt
        c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
        c.username_pw_set(os.getenv("MQTT_USER", "gateway"), os.getenv("MQTT_PASS", ""))
        c.connect(os.getenv("MQTT_HOST", "localhost"), 1883, 5)
        c.loop_start()
        info = c.publish(f"ferme/{parcelle}/pompe/cmd", json.dumps({"action": action}), qos=1)
        info.wait_for_publish(3)
        c.loop_stop(); c.disconnect()
        return True
    except Exception:
        return False

@router.post("/sensors")
async def post_sensor(m: Mesure):
    d = m.model_dump()
    d["timestamp"] = d["timestamp"] or db.now_iso()
    db.insert_mesure(d)
    notifications.apres_mesure(d)
    await manager.broadcast(d)    # même JSON qu'en MQTT
    return {"ok": True}

@router.post("/nodes/statut")      # utilisé par le pont (Last Will)
def post_statut(s: Statut):
    db.set_statut(s.noeud, s.statut)
    return {"ok": True}

@router.get("/sensors/latest")
def sensors_latest(noeud: Optional[str] = None):
    return [_out(m) for m in db.latest(noeud)]

@router.get("/sensors/history")
def sensors_history(noeud: Optional[str] = None, debut: Optional[str] = None,
                    fin: Optional[str] = None, limit: int = 5000):
    return [_out(m) for m in db.history(noeud, debut, limit, fin)]

@router.get("/nodes")
def nodes():
    st, out = db.get_statuts(), []
    for m in db.latest():
        m = _out(m); age = _age_s(m["timestamp"])
        out.append({"noeud": m["noeud"], "en_ligne": st.get(m["noeud"]) != "offline" and age < 60,
                    "statut": st.get(m["noeud"], "inconnu"), "derniere_mesure_il_y_a_s": round(age),
                    "derniere_mesure": m})
    return out

@router.post("/pump")
def pump(p: Pompe):
    if p.action not in ("ON", "OFF"):
        raise HTTPException(400, "action doit être ON ou OFF")
    db.log_pompe(p.action, "app", p.parcelle)
    return {"ok": True, "action": p.action, "mqtt": publier_pompe(p.action, p.parcelle)}

def _seuils():
    r = db.get_reglages()
    return {"seuil_min": float(r["seuil_min"]), "seuil_max": float(r["seuil_max"]),
            "mode_auto": r["mode_auto"] == "true"}

@router.get("/settings/thresholds")
def get_seuils(): return _seuils()

@router.post("/settings/thresholds")
def post_seuils(s: Seuils):
    for k, v in s.model_dump(exclude_none=True).items():
        db.set_reglage(k, str(v).lower() if isinstance(v, bool) else v)
    return _seuils()

@router.get("/weather/forecast")
def weather(jours: int = 3):
    try: return prevision(LAT, LON, jours)
    except Exception as e: raise HTTPException(502, f"Open-Meteo indisponible : {e}")

@router.get("/anomalies")
def anomalies(limit: int = 50):
    return db.list_anomalies(limit)



ISO = "%Y-%m-%dT%H:%M:%SZ"

@router.get("/predictions/irrigation")
def pred_irrigation(noeud: str = "noeud2"):
    if len(db.history(noeud, limit=30)) < 30:
        raise HTTPException(404, f"Pas assez de mesures pour {noeud} : au moins 30 sont nécessaires.")
    try:
        p = moisture.predire(noeud)
    except RuntimeError as e:
        raise HTTPException(503, str(e))
    except (KeyError, IndexError, ValueError):
        raise HTTPException(404, f"Historique de {noeud} insuffisant pour une prévision.")
    now = datetime.now(timezone.utc)
    act, prevu = p["humidite_actuelle"], p[f"humidite_prevue_{moisture.HORIZON}min"]
    pente = (prevu - act) / moisture.HORIZON
    seuil = _seuils()["seuil_min"]
    try: pluie = pluie_prevue_mm(LAT, LON, 1) >= 5
    except Exception: pluie = False
    mins = p["prochaine_irrigation_dans_min"]
    if act <= seuil: heure = now
    elif mins is not None: heure = now + timedelta(minutes=mins)
    else: heure = None
    reco = heure is not None and (heure - now) <= timedelta(hours=2) and not pluie
    if heure is None: expl = f"Le sol restera au-dessus du seuil de {seuil:.0f} %."
    elif pluie: expl = "De la pluie est prévue : pas d'irrigation nécessaire."
    else: expl = f"Le sol est ou sera sous le seuil de {seuil:.0f} % vers {heure.strftime('%H h %M')} (UTC) et aucune pluie n'est prévue."
    return {"noeud": noeud, "humidite_actuelle": act,
            "prevision": [{"timestamp": (now + timedelta(minutes=k)).strftime(ISO),
                           "humidite_sol": round(act + pente * k, 1)} for k in (30, 60, 90)],
            "irrigation_recommandee": reco,
            "heure_prochaine_irrigation": heure.strftime(ISO) if heure else None,
            "duree_minutes": 5, "pluie_prevue": pluie, "explication": expl,
            "genere_le": now.strftime(ISO)}

@router.get("/disease-risk")
def disease_risk(noeud: Optional[str] = None):
    return disease.risque(noeud)

@router.post("/anomalies/detect")
def a_detect():
    try: return anomaly.detecter()
    except FileNotFoundError: raise HTTPException(503, "Modèle absent : lance python -m ml.train")


def irrigation_auto():
    r = _seuils()
    if not r["mode_auto"]:
        return
    import fusion
    h = fusion.humidite_sol()
    if h["source"] != "capteur" or h["valeur"] is None:
        return
    cuve = min((m["niveau_cuve_pct"] for m in db.latest() if m["niveau_cuve_pct"] is not None), default=0)
    dernier = db.last_pompe()
    etat = dernier["action"] if dernier else "OFF"
    if etat == "ON" and (h["valeur"] >= r["seuil_max"] or cuve < 10):
        db.log_pompe("OFF", "auto")
        publier_pompe("OFF")
    elif etat != "ON" and h["valeur"] < r["seuil_min"] and cuve >= 10:
        try: pluie = pluie_prevue_mm(LAT, LON, 1) >= 5
        except Exception: pluie = False
        if not pluie:
            db.log_pompe("ON", "auto")
            publier_pompe("ON")



@router.websocket("/ws/live")
async def ws_live(ws: WebSocket):
    await manager.connect(ws)
    try:
        while True: await ws.receive_text()
    except WebSocketDisconnect:
        manager.disconnect(ws)