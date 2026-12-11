import db
from datetime import datetime, timezone, timedelta

def risque(noeud=None, heures=24):
    maintenant = datetime.now(timezone.utc)
    depuis = (maintenant - timedelta(hours=heures)).strftime("%Y-%m-%dT%H:%M:%SZ")
    h = db.history(noeud, depuis, 100000)
    genere = maintenant.strftime("%Y-%m-%dT%H:%M:%SZ")
    if not h:
        return {"niveau": "faible", "score": 0.0, "heures_conditions_favorables": 0,
                "facteurs": ["Pas assez de mesures"], "conseils": [], "genere_le": genere}
    fav = sum(1 for m in h if (m["humidite_air"] or 0) >= 85 and 10 <= (m["temperature_air"] or 0) <= 25)
    score = round(fav / len(h), 2)
    niveau = "eleve" if score >= 0.5 else "moyen" if score >= 0.2 else "faible"
    conseils = {"faible": [], "moyen": ["Éviter d'irriguer le soir", "Surveiller l'apparition de taches sur les feuilles"],
                "eleve": ["Ne pas irriguer le soir", "Aérer la culture", "Inspecter les feuilles aujourd'hui"]}[niveau]
    return {"niveau": niveau, "score": score, "heures_conditions_favorables": round(score * heures, 1),
            "facteurs": [f"Humidité de l'air ≥ 85 % et 10-25 °C pendant {round(score*100)} % des {heures} dernières heures"],
            "conseils": conseils, "genere_le": genere}