import json, os, threading, time
import paho.mqtt.client as mqtt
import requests

API = os.getenv("API_URL", "http://127.0.0.1:8000")
USER, PWD = os.getenv("MQTT_USER", "gateway"), os.getenv("MQTT_PASS", "")
TAMPON = "tampon.jsonl"
verrou = threading.Lock()

def envoyer(path, data):
    try:
        return requests.post(API + path, json=data, timeout=5).ok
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

c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
c.username_pw_set(USER, PWD)
c.on_connect, c.on_message = on_connect, on_message
threading.Thread(target=vider_tampon, daemon=True).start()
c.connect(os.getenv("MQTT_HOST", "localhost"), 1883)
c.loop_forever()