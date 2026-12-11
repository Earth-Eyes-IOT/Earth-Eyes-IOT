import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from datetime import datetime, timezone, timedelta
import db, fusion
from ml import moisture, disease
from openmeteo_weather import pluie_prevue_mm

def lire_capteurs(noeud: str = "") -> dict:
    """Dernières mesures des capteurs (tous les nœuds, ou un nœud précis comme 'noeud2')."""
    return {"mesures": db.latest(noeud or None), "statuts": db.get_statuts()}

def historique_capteurs(noeud: str, heures: int = 24) -> dict:
    """Historique d'un nœud sur les dernières heures."""
    d = (datetime.now(timezone.utc) - timedelta(hours=heures)).strftime("%Y-%m-%dT%H:%M:%SZ")
    return {"mesures": db.history(noeud, d, 500)}

def prevoir_humidite(noeud: str = "noeud2") -> dict:
    """Prévision d'humidité du sol à 30 minutes et délai avant la prochaine irrigation."""
    return moisture.predire(noeud)

def risque_maladies(noeud: str = "") -> dict:
    """Risque de maladies fongiques calculé sur les dernières 24 h."""
    return disease.risque(noeud or None)

def lister_anomalies() -> dict:
    """Anomalies récentes détectées sur les capteurs."""
    return {"anomalies": db.list_anomalies(20)}

def decider_irrigation() -> dict:
    """Décide s'il faut arroser maintenant, d'après l'humidité, la cuve, la pluie prévue et les seuils."""
    r, h = db.get_reglages(), fusion.humidite_sol()
    cuve = min((m["niveau_cuve_pct"] for m in db.latest() if m["niveau_cuve_pct"] is not None), default=0)
    try: pluie = pluie_prevue_mm(fusion.LAT, fusion.LON, 1)
    except Exception: pluie = 0.0
    seuil = float(r["seuil_min"])
    if h["valeur"] is None: d, why = "inconnu", "aucune mesure d'humidité disponible"
    elif cuve < 10: d, why = "non", "cuve presque vide"
    elif h["valeur"] >= seuil: d, why = "non", f"sol à {h['valeur']}% (seuil {seuil}%)"
    elif pluie >= 5: d, why = "non", f"{pluie} mm de pluie prévus"
    else: d, why = "oui", f"sol à {h['valeur']}% sous le seuil de {seuil}%"
    return {"arroser": d, "raison": why, "source_humidite": h["source"], "niveau_cuve_pct": cuve}

def proposer_pompe(action: str) -> dict:
    """Propose d'allumer (ON) ou d'éteindre (OFF) la pompe. N'agit pas : l'utilisateur doit confirmer dans l'application."""
    if action not in ("ON", "OFF"): return {"erreur": "action invalide"}
    return {"ui_action": "confirmer_pompe", "ui_payload": {"action": action}}

OUTILS_IOT = [lire_capteurs, historique_capteurs, prevoir_humidite, risque_maladies,
              lister_anomalies, decider_irrigation, proposer_pompe]