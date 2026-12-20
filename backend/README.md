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
| `AUTH_OBLIGATOIRE` | Jeton Firebase exigé pour l'application | `true` si la clé Firebase est présente |
| `CLE_PONT` | Clé partagée avec le pont MQTT (en-tête `X-Cle-Pont`) | vide : routes du pont ouvertes |
| `DB_PATH` | Chemin de la base SQLite | `backend/ferme.db` |
| `MQTT_HOST` / `MQTT_PORT` | Broker d'Ikram (TLS) ; `1883` pour un broker de test sans TLS | `localhost` / `8883` |
| `MQTT_USER` / `MQTT_PASSWORD` | Compte MQTT (`MQTT_PASS` accepté aussi) | `earth_eyes` / vide |
| `MQTT_CA_CERT` | Certificat public du broker | `iot/ca.crt` |
| `FARM_LAT` / `FARM_LON` | Position par défaut, remplacée par « Ma parcelle » | `33.89` / `-5.55` |

Notifications push : placer la clé Firebase dans `backend/secrets/firebase-adminsdk.json` (jamais commitée). Sans clé, les alertes s'affichent dans le terminal.

## Routes principales

`POST /sensors`, `GET /sensors/latest`, `GET /sensors/history`, `GET /nodes`, `POST /nodes/statut`, `POST /pump`, `GET|POST /settings/thresholds`, `GET|POST /settings/parcel`, `GET /weather/forecast`, `GET /predictions/irrigation`, `GET /predictions/yield`, `GET /fusion/soil-moisture`, `GET /disease-risk`, `GET /anomalies`, `POST /anomalies/detect`, `WS /ws/live`, `POST /chat` (texte, photo ou message vocal), `GET /sante`.

## Sécurité

- **Application** : chaque requête porte `Authorization: Bearer <jeton Firebase>` (et `?token=` pour `/ws/live`). Le jeton est vérifié avec `firebase_admin` ; sans jeton valide, réponse 401.
- **Pont MQTT** : `POST /sensors` et `POST /nodes/statut` exigent l'en-tête `X-Cle-Pont` égal à `CLE_PONT`.
- **Publiques** : `/`, `/sante`, `/docs`. La page web `/` utilise des routes protégées : pour s'en servir, lancer avec `AUTH_OBLIGATOIRE=false`.
- **MQTT** : le serveur et le pont se connectent au broker d'Ikram en TLS (port 8883) avec un compte.

## Assistant : photo et message vocal

`POST /chat` accepte `image` ou `audio` (`{"mime_type": "...", "data": "<base64>"}`). La photo est analysée par Gemini (vision) avec le risque mesuré par les capteurs ; le message vocal est transcrit par Gemini puis traité comme une question écrite. La culture, la surface et la position de « Ma parcelle » sont ajoutées au contexte de l'agent.

## Docker

Depuis la racine du dépôt :

```powershell
Copy-Item .env.example .env      # puis remplir le fichier
docker compose up -d --build
docker compose --profile simulation up -d   # ajoute les nœuds 2 et 3 simulés
```

Services : `mqtt` (broker TLS, port 8883), `backend` (port 8000), `pont`, et `simulateur` (facultatif). La base SQLite reste dans le volume `donnees`, la clé Firebase est lue dans `backend/secrets/` sans être copiée dans l'image. Pour le Raspberry Pi ou le simulateur d'Ikram lancé hors Docker : `docker compose cp mqtt:/certs/ca.crt iot/ca.crt`.

## Entraînement des modèles

```powershell
cd ..\gateway
python generer_historique.py
cd ..\backend
python -m ml.train
```

## Lancer l'ensemble

Broker Mosquitto d'Ikram (`iot/start-broker.ps1`), puis `python app.py` (backend), `python bridge.py` et `python simulateur.py` (gateway), avec `MQTT_USER`, `MQTT_PASSWORD` et `CLE_PONT` définis. Ou tout en une commande avec Docker (ci-dessus).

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
- L'API autorise toutes les origines (CORS) et passe en HTTP simple : garder le serveur sur le réseau local de la maquette.
- La pompe n'est jamais commandée directement par l'agent : il propose, l'utilisateur confirme dans l'application.