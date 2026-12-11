import os
import joblib, pandas as pd
from sklearn.ensemble import IsolationForest
import db

CHEMIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "anomaly.joblib")
F = ["humidite_sol_1", "humidite_sol_2", "temperature_air", "humidite_air", "niveau_cuve_pct"]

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
    return db.list_anomalies(20)