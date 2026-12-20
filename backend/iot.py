import json, os
from typing import Literal, Optional
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, HTTPException
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool
import db, notifications, securite, mqtt_tls
from datetime import datetime, timezone, timedelta
from openmeteo_weather import prevision, pluie_prevue_mm
from ml import moisture, disease, anomaly


router = APIRouter()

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
        c, hote, port = mqtt_tls.client()
        c.connect(hote, port, 5)
        c.loop_start()
        info = c.publish(f"ferme/{parcelle}/pompe/cmd", json.dumps({"action": action}), qos=1)
        info.wait_for_publish(3)
        c.loop_stop(); c.disconnect()
        return info.is_published()
    except Exception as e:
        print("MQTT pompe :", e)
        return False

class Parcelle(BaseModel):         # écran « Ma parcelle » (contrats, section 10)
    parcelle: str = "p1"
    nom: str = Field("Ma parcelle", max_length=80)
    culture: Optional[str] = Field(None, max_length=60)
    surface_totale_m2: Optional[float] = Field(None, gt=0)
    surface_irriguee_m2: Optional[float] = Field(None, gt=0)
    type_sol: Optional[Literal["argileux", "limoneux", "sableux"]] = None
    latitude: Optional[float] = Field(None, ge=-90, le=90)
    longitude: Optional[float] = Field(None, ge=-180, le=180)
    adresse: Optional[str] = Field(None, max_length=300)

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

@router.get("/settings/parcel")
def get_parcelle(parcelle: str = "p1"):
    return db.get_parcelle(parcelle)

@router.post("/settings/parcel")
def post_parcelle(p: Parcelle):
    if p.surface_totale_m2 and p.surface_irriguee_m2 and p.surface_irriguee_m2 > p.surface_totale_m2:
        raise HTTPException(400, "La surface à arroser dépasse la surface totale.")
    if (p.latitude is None) != (p.longitude is None):
        raise HTTPException(400, "Indiquer la latitude et la longitude ensemble.")
    d = p.model_dump()
    d["nom"] = d["nom"].strip() or "Ma parcelle"
    db.set_parcelle(d)
    return db.get_parcelle(p.parcelle)

@router.get("/sante")                 # sonde du Raspberry Pi (HEALTH_URL) et de Docker
def sante():
    return {"ok": True, "heure": db.now_iso()}

@router.get("/weather/forecast")
def weather(jours: int = 3):
    try: return prevision(*db.position(), jours)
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
    try: pluie = pluie_prevue_mm(*db.position(), 1) >= 5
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
        try: pluie = pluie_prevue_mm(*db.position(), 1) >= 5
        except Exception: pluie = False
        if not pluie:
            db.log_pompe("ON", "auto")
            publier_pompe("ON")



@router.get("/fusion/soil-moisture")
def fusion_sol():
    """Capteur et SMAP côte à côte (contrats, section 8)."""
    import fusion
    vals, age = [], None
    for m in db.latest():
        v = [x for x in (m["humidite_sol_1"], m["humidite_sol_2"]) if x is not None]
        if v:
            vals += v
            a = _age_s(m["ts"])
            age = a if age is None else min(age, a)
    capteur = round(sum(vals) / len(vals), 1) if vals else None
    smap = fusion._smap(*db.position())
    if smap is None and capteur is None:
        raise HTTPException(503, "Ni mesure des capteurs ni valeur SMAP disponible.")
    recent = capteur is not None and age is not None and age < 15 * 60
    if smap is None:
        smap = capteur                     # l'application attend un nombre
    return {"capteur": capteur, "smap": round(float(smap), 1),
            "ecart": round(capteur - smap, 1) if capteur is not None else None,
            "source_retenue": "capteur" if recent else "smap",
            "age_mesure_s": round(age) if age is not None else None,
            "date_smap": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
            "genere_le": db.now_iso()}

@router.get("/predictions/yield")
def rendement():
    """Rendement estimé à partir des capteurs, du sol et du modèle existant (contrats, section 8)."""
    import fusion
    from step2_soil import soil_api
    from step6_ml.yield_predictor import predict_final_yield
    lat, lon = db.position()
    parc = db.get_parcelle()
    entrees = fusion.entrees_rendement()
    # Sol : cache SoilGrids si la position a déjà été interrogée, sinon valeur régionale (réponse immédiate).
    sol = soil_api.load_cache().get(f"{round(lat, 4)},{round(lon, 4)}")
    source_sol = "soilgrids" if sol else "defaut"
    sol = sol or soil_api.get_regional_default(lat, lon)
    argile, sable, ph = sol["clay"] / 10, sol["sand"] / 10, sol["phh2o"] / 10
    gravite = disease.risque()["score"] * 0.5
    y, bas, haut, conf = predict_final_yield(
        wofost_yield=3500.0, ndvi=0.45, clay_pct=argile, sand_pct=sable, soil_ph=ph,
        accumulated_temp=3000.0, disease_severity=gravite,
        soil_moisture_pct=entrees["humidite_sol_pct"],
        irrigation_level="moyen" if parc.get("surface_irriguee_m2") else None)
    if not y:
        raise HTTPException(503, "Modèle de rendement indisponible.")
    src_h = {"capteur": "capteur", "SMAP": "smap"}.get(entrees["source_humidite"], "defaut")
    src_t = {"capteur": "capteur", "Open-Meteo": "nasa_power"}.get(entrees["source_temperature"], "defaut")
    return {"culture": (parc.get("culture") or "blé").lower(),
            "rendement_q_ha": round(y / 100, 1),
            "intervalle_q_ha": [round(bas / 100, 1), round(haut / 100, 1)],
            "confiance": round(float(conf), 2),
            "entrees": [
                {"nom": "Humidité du sol", "valeur": entrees["humidite_sol_pct"] or 0, "unite": "%", "source": src_h},
                {"nom": "Degrés-jours (30 j)", "valeur": entrees["degres_jours"] or 0, "unite": "°C·j", "source": src_t},
                {"nom": "Argile", "valeur": round(argile), "unite": "%", "source": source_sol},
                {"nom": "pH du sol", "valeur": round(ph, 1), "unite": "", "source": source_sol},
                {"nom": "NDVI", "valeur": 0.45, "unite": "", "source": "defaut"},
            ],
            "genere_le": db.now_iso()}

@router.websocket("/ws/live")
async def ws_live(ws: WebSocket):
    # Le WebSocket ne passe pas par le middleware HTTP : jeton vérifié ici (?token=).
    if securite.auth_active():
        if await run_in_threadpool(securite.verifier_jeton, ws.query_params.get("token", "")) is None:
            await ws.close(code=1008)
            return
    await manager.connect(ws)
    try:
        while True: await ws.receive_text()
    except WebSocketDisconnect:
        manager.disconnect(ws)