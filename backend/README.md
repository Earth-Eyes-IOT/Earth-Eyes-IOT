# Backend EarthEyes IoT

API FastAPI qui reçoit les mesures de la parcelle (MQTT puis pont), les stocke en SQLite, prédit l'humidité, estime le risque de maladies, détecte les anomalies, pilote l'agent Gemini et envoie des notifications push.

## Lancement

```powershell
conda create -n earth-eyes python=3.12 -y
conda activate earth-eyes
pip install -r requirements.txt
python app.py
```

Documentation interactive : http://127.0.0.1:8000/docs

## Variables d'environnement

| Variable | Rôle | Défaut |
|---|---|---|
| `GEMINI_API_KEY` | Clé Gemini (fichier `.env`) | aucune |
| `DB_PATH` | Chemin de la base SQLite | `backend/ferme.db` |
| `MQTT_HOST` | Adresse du broker | `localhost` |
| `MQTT_USER` / `MQTT_PASS` | Identifiants MQTT | `gateway` / vide |
| `FARM_LAT` / `FARM_LON` | Position de la ferme | `33.89` / `-5.55` |

Notifications push : placer la clé Firebase dans `backend/secrets/firebase-adminsdk.json` (jamais commitée). Sans clé, les alertes s'affichent dans le terminal.

## Routes principales

`POST /sensors`, `GET /sensors/latest`, `GET /sensors/history`, `GET /nodes`, `POST /nodes/statut`, `POST /pump`, `GET|POST /settings/thresholds`, `GET /weather/forecast`, `GET /predictions/irrigation`, `GET /disease-risk`, `GET /anomalies`, `POST /anomalies/detect`, `WS /ws/live`, `POST /chat`.

## Entraînement des modèles

```powershell
cd ..\gateway
python generer_historique.py
cd ..\backend
python -m ml.train
```

## Lancer l'ensemble

Broker Mosquitto, puis `python app.py` (backend), `python bridge.py` et `python simulateur.py` (gateway), avec `MQTT_USER` et `MQTT_PASS` définis.

## Tests

```powershell
pytest -q test_api.py
```

## Limites connues

- Le repli « SMAP » est un profil saisonnier moyen, pas une mesure satellite en temps réel.
- Le modèle de maladies est un score agronomique (humidité de l'air et température), sans vraies étiquettes.
- Les modèles ML sont entraînés sur des données simulées : réentraîner après 1 à 2 semaines de vraies mesures.
- Le diagnostic par photo et la simulation WOFOST sont supprimés : le rendement utilise des valeurs par défaut (3500 kg/ha).
- `degres_jours` est affiché mais n'influence pas le rendement estimé.
- L'API n'a pas d'authentification et autorise toutes les origines (CORS) : ne pas l'exposer hors du réseau local.
- La pompe n'est jamais commandée directement par l'agent : il propose, l'utilisateur confirme dans l'application.