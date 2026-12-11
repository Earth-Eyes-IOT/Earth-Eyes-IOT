import os
import joblib, pandas as pd
from sklearn.ensemble import GradientBoostingRegressor
import db

CHEMIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "moisture.joblib")
HORIZON = 30    # pas de 1 minute

def _df(noeud):
    df = pd.DataFrame(db.history(noeud, limit=200000))
    df["ts"] = pd.to_datetime(df["ts"])
    df = df.set_index("ts").select_dtypes("number").drop(columns=["id"]).resample("1min").mean().ffill()
    df["d5"] = df["humidite_sol_1"].diff(5)
    df["pluie_1h"] = df["pluie"].rolling(60, min_periods=1).sum()
    return df.dropna()

FEATS = ["humidite_sol_1", "humidite_sol_2", "temperature_air", "humidite_air",
         "pluie_1h", "d5", "niveau_cuve_pct"]

def entrainer():
    frames = []
    for n in {m["noeud"] for m in db.latest()}:
        df = _df(n)
        df["cible"] = df["humidite_sol_1"].shift(-HORIZON)
        frames.append(df.dropna())
    d = pd.concat(frames)
    cut = int(len(d) * 0.8)
    X, y = d[FEATS], d["cible"]
    m = GradientBoostingRegressor().fit(X[:cut], y[:cut])
    mae = float((abs(m.predict(X[cut:]) - y[cut:])).mean())
    joblib.dump(m, CHEMIN)
    return {"mae_test": round(mae, 2), "n": len(d)}

def predire(noeud="noeud2"):
    if not os.path.exists(CHEMIN):
        raise RuntimeError("Modèle absent : lance python -m ml.train")
    df = _df(noeud)
    x = df[FEATS].iloc[[-1]]
    m = joblib.load(CHEMIN)
    prevu = float(m.predict(x)[0])
    actuel = float(x["humidite_sol_1"].iloc[0])
    pente = (prevu - actuel) / HORIZON
    seuil = float(db.get_reglages()["seuil_min"])
    mins = None if pente >= 0 or actuel <= seuil else round((actuel - seuil) / -pente)
    return {"noeud": noeud, "humidite_actuelle": round(actuel, 1),
            f"humidite_prevue_{HORIZON}min": round(prevu, 1), "prochaine_irrigation_dans_min": mins}