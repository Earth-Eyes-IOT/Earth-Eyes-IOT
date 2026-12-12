import os
from datetime import datetime, timezone
import joblib, pandas as pd
from sklearn.ensemble import IsolationForest
import db

CHEMIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "anomaly.joblib")
F = ["humidite_sol_1", "humidite_sol_2", "temperature_air", "humidite_air", "niveau_cuve_pct"]

def _age_s(ts):
    t = datetime.fromisoformat(ts.replace("Z", "+00:00"))
    return (datetime.now(timezone.utc) - t).total_seconds()

def entrainer():
    d = pd.DataFrame(db.history(limit=200000))[F].dropna()
    joblib.dump(IsolationForest(contamination=0.01, random_state=0).fit(d), CHEMIN)
    return {"n": len(d)}

def detecter(n=20):
    m = joblib.load(CHEMIN)
    for noeud in {x["noeud"] for x in db.latest()}:
        h = pd.DataFrame(db.history(noeud, limit=n))
        if h.empty: continue
        ts = h["ts"].iloc[-1]
        hh = h.dropna(subset=F)
        if not hh.empty and (m.predict(hh[F]) == -1).any():
            db.add_anomalie(noeud, "valeur_aberrante", "", "Valeurs inhabituelles sur les dernières mesures", "info", ts)
        a, b = h["humidite_sol_1"].iloc[-1], h["humidite_sol_2"].iloc[-1]
        if a is not None and b is not None and abs(a - b) > 15:
            db.add_anomalie(noeud, "capteur_defaillant", "humidite_sol_2",
                            "Les deux sondes d'humidité du sol divergent fortement : une sonde est peut-être débranchée", "alerte", ts)

    # Nœud sans mesure depuis plus de 60 s
    for x in db.latest():
        if _age_s(x["ts"]) > 60:
            db.add_anomalie(x["noeud"], "noeud_hors_ligne", "", "Aucune mesure depuis plus de 60 secondes", "alerte")

    # Pompe en marche depuis plus de 3 min sans hausse de l'humidité du sol
    p = db.last_pompe()
    if p and p["action"] == "ON" and _age_s(p["ts"]) > 180:
        for x in db.latest():
            hist = db.history(x["noeud"], depuis=p["ts"], limit=2000)
            v = [r["humidite_sol_1"] for r in hist if r["humidite_sol_1"] is not None]
            if len(v) >= 5 and v[-1] - v[0] < 1:
                db.add_anomalie(x["noeud"], "pompe_sans_effet", "humidite_sol_1",
                                "La pompe est allumée depuis plus de 3 minutes mais l'humidité du sol n'augmente pas", "critique")
    return db.list_anomalies(20)