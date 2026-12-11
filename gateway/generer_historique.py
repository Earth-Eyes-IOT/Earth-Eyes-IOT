import math, os, random, sys
from datetime import datetime, timedelta, timezone
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "backend"))
import db
db.init()
JOURS, rows = 14, []
debut = datetime.now(timezone.utc) - timedelta(days=JOURS)
for n in ["noeud2", "noeud3"]:
    sol, cuve, pompe = random.uniform(30, 40), 90.0, "OFF"
    for i in range(JOURS * 24 * 60):               # 1 mesure par minute
        t = debut + timedelta(minutes=i)
        h = t.hour + t.minute / 60
        temp = 18 + 8 * math.sin((h - 9) / 24 * 2 * math.pi) + random.gauss(0, .4)
        hum_air = max(25, min(98, 70 - 25 * math.sin((h - 9) / 24 * 2 * math.pi) + random.gauss(0, 2)))
        pluie = 1.0 if random.random() < 0.002 else 0.0
        sol = max(5, min(60, sol - random.uniform(0.01, 0.04) * (1 + max(temp - 20, 0) / 10) + pluie * 6))
        if sol < 22: pompe = "ON"
        if pompe == "ON":
            sol += 0.5; cuve = max(0, cuve - 0.05)
            if sol > 36: pompe = "OFF"
        if cuve < 15: cuve = 90.0
        rows.append({"noeud": n, "parcelle": "p1", "ts": t.strftime("%Y-%m-%dT%H:%M:%SZ"),
                     "humidite_sol_1": round(sol, 1), "humidite_sol_2": round(sol + random.gauss(0, 1), 1),
                     "temperature_air": round(temp, 1), "humidite_air": round(hum_air),
                     "pluie": pluie, "niveau_cuve_pct": round(cuve), "pompe": pompe})
db.insert_many(rows)
print(len(rows), "mesures insérées")