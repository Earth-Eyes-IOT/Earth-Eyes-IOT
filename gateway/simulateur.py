import json, math, os, random, time
from datetime import datetime, timezone
import paho.mqtt.client as mqtt

BROKER = os.getenv("MQTT_HOST", "localhost")
PORT = int(os.getenv("MQTT_PORT", "1883"))
USER, PWD = os.getenv("MQTT_USER", "gateway"), os.getenv("MQTT_PASS", "")
PARCELLE, NOEUDS, INTERVALLE = "p1", ["noeud2", "noeud3"], 5

etat = {n: {"sol1": random.uniform(30, 40), "sol2": random.uniform(30, 40),
            "cuve": random.uniform(60, 90), "pompe": "OFF"} for n in NOEUDS}

# Un seul Last Will par connexion : une connexion par nœud simulé
clients = {}
for n in NOEUDS:
    c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    c.username_pw_set(USER, PWD)
    c.will_set(f"ferme/{PARCELLE}/{n}/statut", "offline", qos=1, retain=True)
    c.connect(BROKER, PORT); c.loop_start()
    c.publish(f"ferme/{PARCELLE}/{n}/statut", "online", qos=1, retain=True)
    clients[n] = c

t0 = time.time()
while True:
    heure = (time.time() - t0) / 60.0
    for n in NOEUDS:
        e = etat[n]
        temp = 22 + 6 * math.sin(heure / 10) + random.gauss(0, 0.3)
        hum_air = max(20, min(95, 60 - 15 * math.sin(heure / 10) + random.gauss(0, 1)))
        pluie = 1.0 if random.random() < 0.02 else 0.0
        for k in ("sol1", "sol2"):
            e[k] = max(5, min(60, e[k] - random.uniform(0.1, 0.4) + pluie * 8))
        if e["sol1"] < 20: e["pompe"] = "ON"
        if e["pompe"] == "ON":
            e["sol1"] += 3; e["sol2"] += 3; e["cuve"] = max(0, e["cuve"] - 0.5)
            if e["sol1"] > 35: e["pompe"] = "OFF"
        mesure = {"noeud": n, "parcelle": PARCELLE, "humidite_sol_1": round(e["sol1"], 1),
                  "humidite_sol_2": round(e["sol2"], 1), "temperature_air": round(temp, 1),
                  "humidite_air": round(hum_air), "pluie": pluie, "niveau_cuve_pct": round(e["cuve"]),
                  "pompe": e["pompe"],
                  "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
        clients[n].publish(f"ferme/{PARCELLE}/{n}/mesures", json.dumps(mesure), qos=1)
        print(mesure)
    time.sleep(INTERVALLE)