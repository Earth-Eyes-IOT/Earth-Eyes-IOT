import json, os, threading, time
import paho.mqtt.client as mqtt
import requests

API = os.getenv("API_URL", "http://127.0.0.1:8000")
USER = os.getenv("MQTT_USER", "earth_eyes")
PWD = os.getenv("MQTT_PASSWORD") or os.getenv("MQTT_PASS", "")
PORT = int(os.getenv("MQTT_PORT", "8883"))          # 8883 : broker TLS d'Ikram ; 1883 : broker de test
CA = os.getenv("MQTT_CA_CERT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "iot", "ca.crt"))
# Clé partagée avec le serveur (CLE_PONT) : seules les mesures du pont sont acceptées.
ENTETES = {"X-Cle-Pont": os.getenv("CLE_PONT", "")}
TAMPON = os.getenv("TAMPON", "tampon.jsonl")
verrou = threading.Lock()

def envoyer(path, data):
    try:
        r = requests.post(API + path, json=data, headers=ENTETES, timeout=5)
        if r.status_code == 401:
            print("Le serveur refuse le pont : vérifier CLE_PONT des deux côtés.")
        return r.ok
    except requests.RequestException:
        return False

def poster_ou_garder(path, data):
    if not envoyer(path, data):
        with verrou, open(TAMPON, "a") as f:
            f.write(json.dumps({"path": path, "data": data}) + "\n")

def vider_tampon():
    while True:
        time.sleep(10)
        with verrou:
            if not os.path.exists(TAMPON): continue
            lignes = open(TAMPON).read().splitlines()
            restes = []
            for l in lignes:
                o = json.loads(l)
                if not envoyer(o["path"], o["data"]):
                    restes.append(l)
            open(TAMPON, "w").write("\n".join(restes) + ("\n" if restes else ""))

def on_message(client, userdata, msg):
    parts = msg.topic.split("/")          # ferme/p1/noeud2/mesures
    if len(parts) != 4: return
    noeud, type_ = parts[2], parts[3]
    payload = msg.payload.decode()
    if type_ == "mesures":
        poster_ou_garder("/sensors", json.loads(payload))
    elif type_ == "statut":
        poster_ou_garder("/nodes/statut", {"noeud": noeud, "statut": payload})

def on_connect(client, userdata, flags, rc, props=None):
    client.subscribe([("ferme/+/+/mesures", 1), ("ferme/+/+/statut", 1)])

c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="pont-api")
c.username_pw_set(USER, PWD)
if PORT != 1883:
    c.tls_set(ca_certs=CA)
    if os.getenv("MQTT_TLS_VERIFIER_NOM", "true").lower() == "false":
        c.tls_insecure_set(True)      # entre conteneurs Docker uniquement
c.on_connect, c.on_message = on_connect, on_message
threading.Thread(target=vider_tampon, daemon=True).start()
c.connect(os.getenv("MQTT_HOST", "localhost"), PORT)
c.loop_forever()