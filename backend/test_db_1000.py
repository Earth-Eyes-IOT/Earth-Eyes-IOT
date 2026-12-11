import os, random
os.environ["DB_PATH"] = "test.db"
import db
db.init()
db.insert_many([{"noeud": "noeud2", "humidite_sol_1": random.uniform(20, 40), "humidite_sol_2": 30,
                 "temperature_air": 22, "humidite_air": 60, "pluie": 0, "niveau_cuve_pct": 80,
                 "pompe": "OFF"} for _ in range(1000)])
assert len(db.history("noeud2", limit=5000)) == 1000
print("OK 1000 mesures")