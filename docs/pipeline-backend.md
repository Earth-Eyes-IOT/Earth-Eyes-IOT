# Pipeline du backend et du machine learning

Responsable : Fatima Zahra. Ce document détaille la partie de Fatima Zahra du plan v4 (section 9). Point essentiel :
**les modèles et les données NASA déjà en place sont conservés**. Les capteurs IoT viennent les enrichir
(mesure locale en temps réel) au lieu de les remplacer.

## Principe : fusion satellite + terrain

| Grandeur | Source NASA / régionale (conservée) | Source IoT (nouvelle) | Règle de fusion |
|---|---|---|---|
| Humidité du sol | SMAP (maille de 9 km) | 2 capteurs capacitifs | Mesure du capteur si elle date de moins de 15 min, sinon SMAP |
| Température | NASA POWER (historique) | DHT22 | DHT22 pour les jours mesurés, NASA POWER pour le reste de la saison |
| Humidité de l'air | — | DHT22 | Capteur uniquement |
| Pluie | NASA POWER / Open-Meteo (en mm) | YL-83 (pluie oui / non) | Le capteur dit « il pleut maintenant », les millimètres viennent de la météo |
| Sol (argile, sable, pH) | SoilGrids | — | Inchangé |
| Pente, rotation, tendance climatique | SRTM, NASA POWER 42 ans | — | Inchangé |

Chaque réponse qui utilise une valeur fusionnée indique sa source (`"source": "capteur"` ou `"source": "smap"`).
C'est ce qui permet de montrer au jury la comparaison satellite / terrain.

## Compatibilité avec le matériel de la maquette

Le pipeline n'utilise **que** le matériel de la liste de matériel (`docs/Plan-projet-IoT-v4.pdf`, section 3) :

| Matériel | Champ du JSON | Utilisé par |
|---|---|---|
| 2 capteurs d'humidité du sol capacitifs (via ADS1115) | `humidite_sol_1`, `humidite_sol_2` | Fusion avec SMAP, modèle 1, modèle 3, mode automatique |
| DHT22 | `temperature_air`, `humidite_air` | Modèle 2, modèle 1, degrés-jours du modèle de rendement |
| Capteur de pluie YL-83 (via ADS1115) | `pluie` | Modèles 1 et 2, report de l'irrigation |
| HC-SR04 | `niveau_cuve_pct` | Sécurité de la pompe, mode automatique, alertes |
| Relais + mini-pompe 5 V | `pompe` | Irrigation, anomalie `pompe_sans_effet` |
| Buzzer + LED | — | Alarme locale (script des capteurs d'Ikram) |
| Raspberry Pi 4 | — | Lecture des capteurs, Mosquitto, pont MQTT, modèle 3 (léger) |
| PC portable | — | Serveur FastAPI, base SQLite, modèles 1 et 2, agent Gemini |

- Aucun capteur hors liste n'est nécessaire : pas de débitmètre (la pompe sans effet se détecte par l'humidité du sol
  qui ne remonte pas), pas de luminosité ni de pression. Si les options BH1750 ou BMP280 sont achetées, leurs
  valeurs s'ajoutent simplement comme entrées du modèle 1.
- Rien de lourd ne tourne sur le Raspberry Pi : le serveur, les modèles 1 et 2 et l'agent restent sur le PC.
  Isolation Forest (modèle 3) est assez léger pour le Pi.
- La pluie n'est mesurée qu'en oui / non par le YL-83 : les quantités en millimètres viennent toujours de la météo.

## Étape 0 – Préparer l'espace de travail

1. Accepter l'invitation de l'organisation GitHub Earth-Eyes-IOT, cloner le dépôt et créer la branche `backend`.
2. Copier dans `backend/` les éléments conservés du dépôt EarthEyes (voir étape 1). On ne travaille plus dans l'ancien dépôt.
3. Créer un environnement Python (3.11 conseillé) et un fichier `backend/.env` avec `GEMINI_API_KEY=...` (jamais commité).
4. Vérifier que le serveur démarre : `uvicorn app:app --reload`, puis ouvrir `http://localhost:8000/docs`.

**Terminé quand** : la page `/docs` s'affiche et `/chat` répond.

## Étape 1 – Nettoyer : supprimer seulement ce qui est lourd ou hors sujet

À supprimer :

| Élément | Raison |
|---|---|
| `step1_disease/` (modèles .h5, TensorFlow) | Diagnostic par photo remplacé par le risque calculé avec les capteurs |
| `step3_satellite/` (Earth Engine) | Demande un compte Google Earth Engine ; NDVI remplacé par une valeur par défaut |
| `step4_simulation/wofost_simulation.py`, `simulation_runner.py` (PCSE) | Trop lourd ; le modèle de rendement a déjà une valeur par défaut pour `wofost_yield` |
| `templates/index.html`, routes `/`, `/presentation`, `/predict`, `/agent-upload-photo` | Remplacés par l'application mobile |
| Dans `requirements.txt` : `tensorflow`, `earthengine-api`, `pcse`, `Pillow` | Plus utilisés |
| Dans l'agent : `diagnose_leaf_with_vision`, `tool_check_satellite_ndvi`, `tool_diagnose_crop_pathology` | Dépendent des éléments supprimés |

**À conserver, contrairement au plan v3** :

| Élément | Pourquoi |
|---|---|
| `step6_ml/` (modèle de rendement Random Forest) | Déjà entraîné, ne dépend que de numpy ; il recevra les mesures des capteurs |
| `step7_rotation/` (rotation, NASA POWER 42 ans, SRTM) | Déjà fonctionnel, léger ; sert de conseil de saison |
| `step2_soil/` (SMAP, SoilGrids) | Comparaison satellite / capteur |
| `step5_llm/` (agent Gemini, RAG) | On change seulement sa liste d'outils |
| `step4_simulation/nasa_power_weather.py` | Ne dépend que de `requests` |

À adapter :

- `step4_simulation/openmeteo_weather.py` : retirer la partie PCSE et garder une fonction simple
  `prevision_meteo(lat, lon) -> liste horaire (pluie mm, température)`.
- `tool_predict_crop_yield_ai` : remplacer l'appel à `get_ndvi` par une valeur par défaut (0.5) et brancher
  la fusion (étape 5) pour `soil_moisture_pct` et les températures.
- `main.py` : retirer les imports de `step1`, `step3` et `simulation_runner`.

**Terminé quand** : `pip install -r requirements.txt` ne télécharge plus TensorFlow, le serveur démarre,
et l'outil de rendement répond encore dans `/chat`.

## Étape 2 – Base de données des mesures

SQLite suffit pour la maquette (fichier `backend/data/earth_eyes.db`, ignoré par Git).

| Table | Colonnes |
|---|---|
| `mesures` | id, noeud, parcelle, timestamp, humidite_sol_1, humidite_sol_2, temperature_air, humidite_air, pluie, niveau_cuve_pct, pompe |
| `commandes_pompe` | id, timestamp, action (ON / OFF), source (application, automatique, agent) |
| `reglages` | cle, valeur (mode_automatique, seuil_bas, seuil_haut) |
| `anomalies` | id, noeud, type, capteur, message, gravite, timestamp |

Index sur `(noeud, timestamp)` pour l'historique.

**Terminé quand** : un script de test insère et relit 1 000 mesures.

## Étape 3 – Simulateur et pont MQTT (dossier `gateway/`)

1. **Broker** : Mosquitto sur le PC pour commencer, puis sur le Raspberry Pi. Identifiants dans un fichier de mots de passe.
2. **Simulateur** `gateway/simulateur.py` : publie toutes les 5 s sur `ferme/p1/noeud2/mesures` et
   `ferme/p1/noeud3/mesures` (et `noeud1` tant que la maquette n'est pas montée), au format de `docs/contrats.md`.
   Modèle physique simple : le sol sèche selon la température, remonte quand la pompe tourne ou qu'il pleut ;
   l'humidité de l'air suit un cycle jour / nuit. Publie aussi `ferme/p1/<noeud>/statut` (online / offline, Last Will).
3. **Pont** `gateway/pont_mqtt.py` : s'abonne à `ferme/p1/+/mesures`, envoie chaque message à `POST /sensors`,
   et garde les messages dans un fichier local si le serveur ne répond pas (renvoi automatique).
4. **Commande de la pompe** : `POST /pump` publie `{"action": "ON"}` sur `ferme/p1/pompe/cmd` (QoS 1).

Bibliothèque : `paho-mqtt`.

**Terminé quand** : le simulateur tourne et les mesures arrivent dans la table `mesures`.

## Étape 4 – Endpoints IoT

Implémenter exactement les endpoints de `docs/contrats.md` (sections 3 et 5) :

| Endpoint | Rôle |
|---|---|
| `POST /sensors` | Enregistre une mesure, la diffuse sur le WebSocket, déclenche le mode automatique |
| `GET /sensors/latest`, `GET /sensors/history` | Dernières mesures, historique |
| `GET /nodes` | En ligne si dernière mesure < 30 s |
| `POST /pump` | Commande MQTT + enregistrement dans `commandes_pompe` |
| `POST /settings/thresholds` | Mode automatique et seuils |
| `WS /ws/live` | Diffuse chaque nouvelle mesure (même JSON qu'en MQTT) |
| `GET /predictions/irrigation`, `GET /disease-risk`, `GET /anomalies` | Étape 6 |
| `GET /weather/forecast` | Open-Meteo simplifié (étape 1) |
| `POST /chat` | Agent (étape 7) |
| `POST /anomalies` | Interne : la passerelle y envoie les anomalies détectées |

Le **mode automatique** (dans `POST /sensors`) : si humidité moyenne < seuil bas et cuve > 5 % → pompe ON ;
si humidité > seuil haut ou cuve ≤ 5 % → pompe OFF.

CORS ouvert pour le développement (l'application web de test tourne sur un autre port).

**Terminé quand** : l'application mobile, avec `donneesSimulees = false`, affiche les nœuds et commande la pompe.

## Étape 5 – Fusion satellite + terrain

Module `backend/fusion.py` :

- `humidite_sol(lat, lon)` → `{"valeur": 27.4, "source": "capteur", "smap": 18.2, "ecart": 9.2}`
- `temperatures_saison(lat, lon, date_semis)` → degrés-jours cumulés (NASA POWER avant les mesures, DHT22 ensuite)

Utilisée par le modèle de rendement, par la décision d'irrigation et par l'outil `check_smap_moisture`.

**Terminé quand** : l'outil de rendement indique dans sa réponse quelles entrées viennent des capteurs.

## Étape 6 – Les trois nouveaux modèles

Dossier `backend/ml/`, un fichier par modèle, chacun avec une fonction d'entraînement et une fonction de prédiction.
Modèles sauvegardés avec `joblib` dans `backend/ml/modeles/`.

### Modèle 1 – Prévision de l'humidité du sol

- **Entrées** : humidité du sol actuelle et il y a 30 min, 1 h, 3 h ; température ; humidité de l'air ; pluie ;
  heure de la journée ; état de la pompe ; pluie prévue par Open-Meteo.
- **Cible** : humidité du sol 30 min plus tard. Prévision sur 6 h en répétant 12 fois.
- **Algorithme** : `RandomForestRegressor`.
- **Données** : d'abord le simulateur (plusieurs jours simulés en accéléré), puis les vraies mesures de la maquette.
- **Évaluation** : MAE sur les derniers 20 % des données (découpage chronologique, pas aléatoire).
- **Sortie** : format `GET /predictions/irrigation` (heure de passage sous le seuil bas, durée conseillée).

### Modèle 2 – Risque de maladies fongiques

- **Version 1 (règles)** : nombre d'heures consécutives avec humidité de l'air > 85 % et température entre 15 et 25 °C,
  plus « feuilles mouillées » déduit du capteur de pluie YL-83 (un seul YL-83 dans la liste de matériel ;
  un second, posé dans le feuillage, est une option). Score = combinaison pondérée, niveau faible / moyen / élevé.
  Seuils à justifier par la littérature agronomique (le RAG peut fournir les références).
- **Version 2 (bonus)** : `DecisionTreeClassifier` entraîné sur des situations étiquetées, pour montrer un arbre lisible au jury.
- **Sortie** : format `GET /disease-risk`, avec facteurs et conseils.

### Modèle 3 – Détection d'anomalies

- **Règles** : nœud muet depuis plus de 30 s → `noeud_hors_ligne` ; saut brutal d'une valeur → `valeur_aberrante` ;
  pompe ON depuis 5 min sans hausse d'humidité → `pompe_sans_effet` ; valeur figée ou hors plage → `capteur_defaillant`.
- **Apprentissage** : `IsolationForest` sur des fenêtres de mesures (moyenne, écart-type, pente), entraîné sur des
  périodes normales ; ne demande aucune donnée étiquetée.
- **Où** : dans `gateway/` (exécuté sur le Raspberry Pi), résultats envoyés à `POST /anomalies`.

**Terminé quand** : les trois endpoints renvoient de vraies prédictions, et un notebook `backend/ml/evaluation.ipynb`
montre les métriques de chaque modèle.

## Étape 7 – Outils de l'agent

Liste finale des outils de l'agent Gemini :

| Outil | Statut |
|---|---|
| `lire_capteurs` | Nouveau |
| `prevoir_humidite_sol` | Nouveau (modèle 1) |
| `decider_irrigation` | Nouveau (modèle 1 + météo + cuve + comparaison SMAP) |
| `evaluer_risque_maladies` | Nouveau (modèle 2) |
| `detecter_anomalies` | Nouveau (modèle 3) |
| `etat_reseau` | Nouveau |
| `commander_pompe` | Nouveau, seulement après confirmation de l'utilisateur dans l'application |
| `check_smap_moisture` | Conservé, avec la comparaison capteur |
| `predict_crop_yield_ai` | Conservé, alimenté par la fusion |
| `recommend_crop_rotation`, `analyze_nasa_climate_trend`, `analyze_terrain_srtm`, `get_soil_physicochemistry` | Conservés (conseils de saison, données NASA) |
| `consult_rag_knowledge` | Conservé |

**Terminé quand** : à la question « Est-ce que je dois arroser ? », l'agent appelle `decider_irrigation`
et répond avec les mesures réelles.

## Étape 8 – Tests et livraison

- Tests `pytest` pour chaque endpoint et chaque modèle.
- `backend/README.md` : installation, lancement, variables d'environnement.
- Pull Request de `backend` vers `main`.

## Ordre conseillé

1 → 2 → 3 → 4 débloquent l'application mobile au plus vite. 5, 6 et 7 peuvent ensuite avancer en parallèle.
