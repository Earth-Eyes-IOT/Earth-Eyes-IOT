# Earth-Eyes IoT

**Une parcelle agricole connectée qui mesure son sol, prévoit ses besoins en eau et s'irrigue toute seule.**

Earth-Eyes IoT relie des capteurs posés dans la terre, une passerelle Raspberry Pi, un serveur d'intelligence artificielle
et une application mobile. Le système surveille l'humidité du sol, l'air, la pluie et la réserve d'eau, prévoit le moment
où les plantes auront besoin d'être arrosées, estime le risque de maladies, détecte les capteurs défaillants et pilote
une pompe d'irrigation, en automatique ou depuis le téléphone.

Le projet est présenté sur une **maquette à petite échelle** : un bac de terre planté, une cuve d'eau et une mini-pompe.

---

## Sommaire

1. [Fonctionnalités](#fonctionnalités)
2. [Architecture](#architecture)
3. [Fusion satellite et terrain](#fusion-satellite-et-terrain)
4. [Structure du dépôt](#structure-du-dépôt)
5. [Démarrage rapide](#démarrage-rapide)
6. [Application mobile](#application-mobile)
7. [Serveur et intelligence artificielle](#serveur-et-intelligence-artificielle)
8. [Capteurs, MQTT et maquette](#capteurs-mqtt-et-maquette)
9. [Réseau Cisco](#réseau-cisco)
10. [Sécurité](#sécurité)
11. [Limites connues](#limites-connues)
12. [Documentation](#documentation)
13. [Équipe](#équipe)

---

## Fonctionnalités

| Domaine | Ce que fait le système |
|---|---|
| **Mesure** | Humidité du sol à deux profondeurs, température et humidité de l'air, pluie, niveau de la cuve, état de la pompe, toutes les 5 secondes |
| **Irrigation** | Mode automatique par seuils, commande manuelle depuis l'application, arrêt de sécurité si la cuve est vide, mode dégradé si le serveur est injoignable |
| **Prévision** | Humidité du sol prévue sur 6 heures et heure de la prochaine irrigation, en tenant compte de la météo |
| **Santé des plantes** | Score de risque de maladies fongiques à partir de l'humidité de l'air et de la température |
| **Surveillance** | Détection d'anomalies : sonde débranchée, valeur aberrante, pompe sans effet, nœud hors ligne |
| **Récolte** | Rendement estimé par un modèle existant, alimenté par les capteurs et les données NASA |
| **Assistant** | Agent conversationnel (Gemini) qui répond à partir des mesures réelles ; il propose d'arroser, l'utilisateur confirme |
| **Alertes** | Notifications push sur le téléphone, même application fermée |

---

## Architecture

```
  Maquette                                   Réseau de la maquette (Wi-Fi 2,4 GHz)
 ┌──────────────────────────┐
 │ Capteurs : sol ×2, air,  │
 │ pluie, niveau de cuve    │      MQTT / TLS (port 8883)       ┌──────────────────────┐
 │        Raspberry Pi      │ ────────────────────────────────▶ │  Broker Mosquitto    │
 │   (nœud 1 + relais pompe)│ ◀──────── commande pompe ──────── │  (comptes + TLS)     │
 └──────────────────────────┘                                   └──────────┬───────────┘
   Nœuds virtuels 2 et 3 (simulateur) ──── MQTT / TLS ──────────────────────┤
                                                                           │ pont MQTT → HTTP
                                                                           ▼
                        ┌──────────────────────────────────────────────────────────────┐
                        │  Serveur FastAPI                                             │
                        │  base SQLite · modèles ML · agent Gemini · données NASA      │
                        │  Open-Meteo · notifications Firebase                         │
                        └───────────────┬──────────────────────────────┬───────────────┘
                                        │ REST + WebSocket             │ Firebase Cloud Messaging
                                        ▼                              ▼
                        ┌──────────────────────────────────────────────────────────────┐
                        │  Application mobile Flutter (Android)                        │
                        └──────────────────────────────────────────────────────────────┘

  Le réseau complet (VLAN, ACL, NAT, Wi-Fi) est modélisé dans Cisco Packet Tracer.
```

**Trois niveaux de décision**, une notion centrale de l'IoT :

| Niveau | Où | Rôle |
|---|---|---|
| Appareil | Raspberry Pi | Sécurité immédiate : la pompe s'arrête si la cuve est vide, même sans réseau |
| Passerelle (edge) | Raspberry Pi / pont | Mode dégradé par seuils si le serveur ne répond plus, détection d'anomalies |
| Serveur | FastAPI | Prévisions, décisions optimisées, agent conversationnel, notifications |

---

## Fusion satellite et terrain

Le projet part de **EarthEyes**, une plateforme d'aide à la décision agricole fondée sur les données NASA.
Earth-Eyes IoT conserve ses modèles et ses données, et les **enrichit avec des mesures locales en temps réel**.

| Grandeur | Source satellite / régionale | Source IoT | Règle |
|---|---|---|---|
| Humidité du sol | NASA SMAP (maille de 9 km) | 2 capteurs capacitifs | Capteur si la mesure a moins de 15 min, sinon SMAP |
| Température | NASA POWER | DHT22 | Capteur pour les jours mesurés, NASA pour le reste |
| Pluie | Open-Meteo, NASA POWER (mm) | Capteur YL-83 (oui / non) | Le capteur dit « il pleut », la météo donne les quantités |
| Sol, pente, climat | SoilGrids, SRTM, NASA POWER 42 ans | — | Inchangé |

L'application affiche les deux valeurs côte à côte et indique la source retenue.

---

## Structure du dépôt

```
Earth-Eyes-IOT/
├── mobile/          Application mobile Flutter (Android)
├── backend/         Serveur FastAPI : API, base de données, modèles ML, agent IA, notifications
├── gateway/         Pont MQTT → API, génération d'historique, simulateur côté serveur
├── iot/             Broker Mosquitto sécurisé, script du Raspberry Pi, simulateur des nœuds
├── hardware/        Schéma électronique, câblage GPIO, étalonnage des capteurs
├── packet-tracer/   Topologie réseau Cisco (.pkt) et configurations
└── docs/            Plan du projet, contrats d'intégration, pipeline backend, essais IoT
```

---

## Démarrage rapide

Les commandes ci-dessous sont pour Windows (PowerShell). Chaque partie a son propre README avec tous les détails.

### 1. Broker MQTT sécurisé

Prérequis : Python 3.11+, PowerShell 7, Docker Desktop.

```powershell
cd iot
./install.ps1
./start-broker.ps1
```

### 2. Serveur

```powershell
cd backend
conda create -n earth-eyes python=3.12 -y
conda activate earth-eyes
pip install -r requirements.txt
python app.py
```

Documentation interactive de l'API : `http://127.0.0.1:8000/docs`.
Créer `backend/.env` avec `GEMINI_API_KEY=…` pour l'assistant, et placer la clé Firebase du serveur dans
`backend/secrets/` pour les notifications.

### 3. Pont MQTT → API

```powershell
cd gateway
python bridge.py
```

Avec `MQTT_USER` et `MQTT_PASS` définis (voir [backend/README.md](backend/README.md)).

### 4. Capteurs

Sans matériel, le simulateur joue les trois nœuds :

```powershell
cd iot
./run-simulator.ps1
```

Avec la maquette, le Raspberry Pi lance `raspberry_pi.py` (voir [iot/README.md](iot/README.md)) et le simulateur
ne joue plus que les nœuds 2 et 3 (`./run-simulator.ps1 -VirtuelsSeuls`).

### 5. Application mobile

```powershell
cd mobile
flutter pub get
flutter run --release
```

Dans l'application : **⚙ Réglages** → désactiver « Données simulées » → saisir l'adresse du serveur
(par exemple `http://192.168.1.20:8000`) → **Tester la connexion** → **Enregistrer**.

> Le téléphone, le PC du serveur et le Raspberry Pi doivent être sur le **même réseau Wi-Fi**.
> Pour une démonstration, le partage de connexion d'un téléphone est le plus fiable.

---

## Application mobile

Application **Flutter** pour Android, dans [`mobile/`](mobile/).

| Écran | Contenu |
|---|---|
| **Ma parcelle** | Jauge d'humidité du sol avec seuil, état et conseil d'arrosage, jauges de la cuve et de l'air, courbe des 24 h, état des capteurs connectés |
| **Irrigation** | Niveau de la cuve, état de la pompe, commande manuelle, mode automatique et seuils |
| **Prévisions** | Résumé en quatre cases, prochaine irrigation, comparaison capteur / satellite, risque de maladies, anomalies, rendement estimé |
| **Assistant** | Conversation avec l'agent IA, outils utilisés affichés, confirmation obligatoire avant toute action sur la pompe |
| **Historique** | Graphiques sur 1 h, 24 h ou 7 jours pour chaque nœud |
| **Réglages** | Mode simulation, adresse du serveur avec test de connexion, apparence claire ou sombre |

Points notables :

- **Mode simulation intégré** : l'application fonctionne seule, sans serveur ni capteurs, pour le développement et
  comme solution de secours en démonstration.
- **Notifications** : push Firebase (sujet `alertes-p1`) et alertes locales (cuve presque vide, sol très sec,
  risque élevé, anomalie critique, nœud hors ligne).
- **Identité visuelle** : thème clair aux couleurs de la terre et de l'eau, police Figtree intégrée, icône dédiée.

Installation sur un téléphone : `flutter build apk --release`, puis copier
`mobile/build/app/outputs/flutter-apk/app-release.apk` sur le téléphone.
Détails : [mobile/README.md](mobile/README.md).

---

## Serveur et intelligence artificielle

Serveur **FastAPI** dans [`backend/`](backend/), base **SQLite**, agent **Gemini**.

### Principales routes

| Route | Rôle |
|---|---|
| `POST /sensors` | Réception d'une mesure (depuis le pont MQTT) |
| `GET /sensors/latest`, `GET /sensors/history` | Dernières mesures, historique |
| `GET /nodes` | État de chaque nœud |
| `POST /pump` | Commande de la pompe (publiée en MQTT) |
| `GET` / `POST /settings/thresholds` | Seuils d'irrigation et mode automatique |
| `GET /predictions/irrigation` | Prévision de l'humidité du sol |
| `GET /disease-risk` | Risque de maladies |
| `GET /anomalies` | Anomalies détectées |
| `GET /weather/forecast` | Prévision météo |
| `POST /chat` | Agent conversationnel |
| `WS /ws/live` | Mesures en temps réel |

Les formats exacts sont définis dans les [contrats d'intégration](docs/contrats.md).

### Modèles

| Modèle | Entrées | Méthode | Résultat |
|---|---|---|---|
| Humidité du sol | Humidité passée, air, pluie, heure, pompe, météo prévue | Random Forest | Prévision sur 6 h, prochaine irrigation |
| Risque de maladies | Durée d'air humide entre 15 et 25 °C, feuilles mouillées | Score agronomique | Faible / moyen / élevé, facteurs, conseils |
| Anomalies | Fenêtres de mesures et état de la pompe | Règles + Isolation Forest | Type d'anomalie et gravité |
| Rendement (existant) | Capteurs et données NASA fusionnés, sol | Random Forest | Rendement estimé et intervalle |
| Rotation et climat (existants) | NASA POWER 42 ans, SRTM | Simulation | Culture conseillée, tendance climatique |

Entraînement, variables d'environnement et tests : [backend/README.md](backend/README.md).

---

## Capteurs, MQTT et maquette

Dans [`iot/`](iot/) et [`hardware/`](hardware/).

| Matériel | Mesure |
|---|---|
| Raspberry Pi 4 + convertisseur ADS1115 | Nœud réel et lecture des capteurs analogiques |
| 2 capteurs d'humidité du sol capacitifs | Humidité du sol |
| DHT22 | Température et humidité de l'air |
| Capteur de pluie YL-83 | Pluie, feuilles mouillées |
| HC-SR04 | Niveau de la cuve |
| Relais + mini-pompe 5 V | Irrigation |
| Buzzer et LED | Alarme sur la maquette |

Topics MQTT :

| Topic | Sens |
|---|---|
| `ferme/p1/<nœud>/mesures` | Mesures de chaque nœud |
| `ferme/p1/pompe/cmd` | Commande de la pompe (`ON` / `OFF`) |
| `ferme/p1/pompe/etat` | État de la pompe (message retenu) |
| `ferme/p1/<nœud>/statut` | `online` / `offline` (Last Will) |

Schéma, câblage GPIO et étalonnage : [hardware/README.md](hardware/README.md).
Broker, simulateur, Raspberry Pi et essais manuels : [iot/README.md](iot/README.md).

---

## Réseau Cisco

La topologie du projet est modélisée dans **Cisco Packet Tracer** ([`packet-tracer/`](packet-tracer/)) :
VLAN séparés pour les capteurs, les serveurs, les mobiles et l'administration, routage inter-VLAN, DHCP,
point d'accès Wi-Fi, NAT et listes de contrôle d'accès qui limitent les capteurs au broker MQTT.

Topologie, adressage et vérifications : [packet-tracer/README.md](packet-tracer/README.md).

---

## Sécurité

- **MQTT chiffré** : le broker n'accepte que des clients authentifiés, en TLS, avec un certificat vérifié.
- **Pompe protégée** : l'agent IA ne commande jamais la pompe lui-même ; il propose, l'utilisateur confirme.
  Le Raspberry Pi refuse de pomper si la cuve est vide.
- **Secrets hors du dépôt** : clés Gemini et Firebase du serveur, mots de passe MQTT, fichiers `.env` et
  certificats privés sont exclus par `.gitignore`.
- **Réseau** : l'API n'a pas d'authentification et doit rester sur le réseau local de la maquette.

---

## Limites connues

- Les modèles de machine learning sont entraînés sur des données simulées ; ils doivent être réentraînés après
  une à deux semaines de vraies mesures.
- Le risque de maladies est un score agronomique, sans données de maladies réellement observées.
- La valeur « SMAP » de repli est un profil saisonnier moyen, pas une mesure satellite en temps réel.
- Le rendement utilise des valeurs par défaut là où la simulation de culture a été retirée.
- Sur certains téléphones (notamment Oppo), l'économie d'énergie retarde les notifications quand l'application
  est fermée : autoriser son activité en arrière-plan.

---

## Documentation

| Document | Contenu |
|---|---|
| [Plan du projet v4](docs/Plan-projet-IoT-v4.pdf) | Objectifs, matériel, architecture, répartition, planning |
| [Contrats d'intégration](docs/contrats.md) | Topics MQTT, format des mesures, routes et réponses de l'API |
| [Pipeline backend](docs/pipeline-backend.md) | Étapes détaillées du serveur et des modèles |
| [Essais IoT](docs/iot-tests.md) | Essais réalisés et validations restantes |
| [Application mobile](mobile/README.md) | Installation, écrans, simulation, notifications |
| [Serveur](backend/README.md) | Lancement, variables, entraînement, tests |
| [MQTT et Raspberry Pi](iot/README.md) | Broker sécurisé, simulateur, maquette |
| [Maquette électronique](hardware/README.md) | Schéma, câblage, étalonnage |
| [Réseau Cisco](packet-tracer/README.md) | Topologie Packet Tracer |

---

## Équipe

| Membre | Rôle |
|---|---|
| **Youssra Haddouch** | Application mobile Flutter : écrans, simulation, notifications, design |
| **Fatima Zahra Azzi** | Serveur FastAPI, base de données, modèles de machine learning, agent IA, notifications serveur |
| **Ikram Ech-charqy** | Réseau Cisco, broker MQTT sécurisé, Raspberry Pi, maquette électronique |

### Règles de travail

- Une branche par partie, fusionnée dans `main` par Pull Request.
- Toute modification des [contrats](docs/contrats.md) est discutée en équipe avant d'être fusionnée.
- Aucun secret dans le code : utiliser des fichiers `.env` et le dossier `secrets/`, exclus de Git.
