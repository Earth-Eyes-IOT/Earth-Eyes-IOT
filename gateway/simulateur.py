import json, math, os, random, time
from datetime import datetime, timezone
import paho.mqtt.client as mqtt

BROKER = os.getenv("MQTT_HOST", "localhost")
PORT = int(os.getenv("MQTT_PORT", "8883"))          # 8883 : broker TLS d'Ikram ; 1883 : broker de test
USER = os.getenv("MQTT_USER", "earth_eyes")
PWD = os.getenv("MQTT_PASSWORD") or os.getenv("MQTT_PASS", "")
CA = os.getenv("MQTT_CA_CERT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "iot", "ca.crt"))
PARCELLE, NOEUDS, INTERVALLE = "p1", ["noeud2", "noeud3"], 5

etat = {n: {"sol1": random.uniform(30, 40), "sol2": random.uniform(30, 40),
            "cuve": random.uniform(60, 90), "pompe": "OFF"} for n in NOEUDS}

# Un seul Last Will par connexion : une connexion par nœud simulé
commande = {"valeur": None}

def on_message(client, userdata, msg):
    try:
        commande["valeur"] = json.loads(msg.payload.decode()).get("action")
    except Exception:
        pass

def on_connect(client, userdata, flags, rc, props=None):
    client.subscribe("ferme/p1/pompe/cmd", qos=1)

clients = {}
for n in NOEUDS:
    c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=f"simulateur-{n}")
    c.username_pw_set(USER, PWD)
    if PORT != 1883:
        c.tls_set(ca_certs=CA)
        if os.getenv("MQTT_TLS_VERIFIER_NOM", "true").lower() == "false":
            c.tls_insecure_set(True)
    c.will_set(f"ferme/{PARCELLE}/{n}/statut", "offline", qos=1, retain=True)
    c.on_connect, c.on_message = on_connect, on_message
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
        if commande["valeur"] in ("ON", "OFF"):
            e["pompe"] = commande["valeur"]
        if e["pompe"] == "ON":
            e["sol1"] += 3; e["sol2"] += 3; e["cuve"] = max(0, e["cuve"] - 0.5)
            
        mesure = {"noeud": n, "parcelle": PARCELLE, "humidite_sol_1": round(e["sol1"], 1),
                  "humidite_sol_2": round(e["sol2"], 1), "temperature_air": round(temp, 1),
                  "humidite_air": round(hum_air), "pluie": pluie, "niveau_cuve_pct": round(e["cuve"]),
                  "pompe": e["pompe"],
                  "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
        clients[n].publish(f"ferme/{PARCELLE}/{n}/mesures", json.dumps(mesure), qos=1)
        print(mesure)
    clients[NOEUDS[0]].publish(f"ferme/{PARCELLE}/pompe/etat", e["pompe"], qos=1, retain=True)    
    time.sleep(INTERVALLE)