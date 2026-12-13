import os, threading, time
import db

CLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "secrets", "firebase-adminsdk.json")
_ok = False
try:
    import firebase_admin
    from firebase_admin import credentials, messaging
    if os.path.exists(CLE):
        firebase_admin.initialize_app(credentials.Certificate(CLE)); _ok = True
except ImportError:
    pass

_etat, _pompe = {}, {}
_critiques = set()

def envoyer_alerte(titre, texte, parcelle="p1"):
    if not _ok:
        print("[push désactivé]", titre, "-", texte); return
    messaging.send(messaging.Message(
        topic=f"alertes-{parcelle}",
        notification=messaging.Notification(title=titre, body=texte),
        android=messaging.AndroidConfig(priority="high",
            notification=messaging.AndroidNotification(channel_id="alertes"))))

def une_fois(cle, condition, titre, texte):
    if condition and not _etat.get(cle):
        _etat[cle] = True; envoyer_alerte(titre, texte)
    elif not condition:
        _etat[cle] = False

def apres_mesure(m):
    n = m["noeud"]
    if m.get("niveau_cuve_pct") is not None:
        une_fois(f"cuve-{n}", m["niveau_cuve_pct"] <= 10, "Cuve presque vide", f"{n} : cuve à {m['niveau_cuve_pct']:.0f} %")
    p = m.get("pompe")
    if p and _pompe.get(n) not in (None, p):
        envoyer_alerte("Irrigation démarrée" if p == "ON" else "Irrigation arrêtée", n)
    if p: _pompe[n] = p

def _boucle():
    from ml import disease, anomaly
    from iot import _age_s, irrigation_auto
    _critiques.update(a["id"] for a in db.list_anomalies(50) if a["gravite"] == "critique")
    i = 0
    while True:
        time.sleep(15); i += 1
        try:
            for m in db.latest():
                une_fois(f"off-{m['noeud']}", _age_s(m["ts"]) > 60, "Nœud hors ligne", f"{m['noeud']} ne répond plus")
            irrigation_auto()
            if i % 4 == 0:
                anomaly.detecter()
                for a in db.list_anomalies(20):
                    if a["gravite"] == "critique" and a["id"] not in _critiques:
                        _critiques.add(a["id"])
                        envoyer_alerte(f"Anomalie critique : {a['type']}", f"{a['noeud']} : {a['message']}")
            if i % 20 == 0:
                une_fois("maladie", disease.risque()["niveau"] == "eleve", "Risque de maladies élevé", "Conditions favorables aux maladies fongiques")
        except Exception as e:
            print("notifications:", e)

def demarrer():
    threading.Thread(target=_boucle, daemon=True).start()