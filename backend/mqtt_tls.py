"""Connexion au broker Mosquitto d'Ikram : TLS sur le port 8883, compte et mot de passe.

Variables : MQTT_HOST, MQTT_PORT (8883 ; 1883 = broker de test sans TLS), MQTT_USER,
MQTT_PASSWORD (ou MQTT_PASS), MQTT_CA_CERT (certificat public de l'autorité, par défaut iot/ca.crt),
MQTT_TLS_VERIFIER_NOM (false seulement entre conteneurs Docker, la chaîne de certificats reste vérifiée).
"""
import os

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def parametres():
    return {
        "hote": os.getenv("MQTT_HOST", "localhost"),
        "port": int(os.getenv("MQTT_PORT", "8883")),
        "utilisateur": os.getenv("MQTT_USER", "earth_eyes"),
        "mot_de_passe": os.getenv("MQTT_PASSWORD") or os.getenv("MQTT_PASS", ""),
        "ca": os.getenv("MQTT_CA_CERT", os.path.join(RACINE, "iot", "ca.crt")),
    }


def client(identifiant=None):
    """Client paho configuré (compte + TLS), pas encore connecté. Renvoie (client, hote, port)."""
    import paho.mqtt.client as mqtt
    p = parametres()
    c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=identifiant or "")
    c.username_pw_set(p["utilisateur"], p["mot_de_passe"])
    if p["port"] != 1883:
        c.tls_set(ca_certs=p["ca"])
        if os.getenv("MQTT_TLS_VERIFIER_NOM", "true").lower() == "false":
            c.tls_insecure_set(True)
    return c, p["hote"], p["port"]
