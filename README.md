# Earth-Eyes IoT

Projet IoT de parcelle agricole intelligente, réalisé sur une maquette à petite échelle (un bac de terre, une cuve d'eau et une mini-pompe).

Des capteurs mesurent l'humidité du sol, la température, l'humidité de l'air, la pluie et le niveau de la cuve. Les mesures passent par un Raspberry Pi et un broker MQTT, puis arrivent sur un serveur FastAPI qui les enregistre et les analyse avec des modèles de machine learning. Une application mobile permet de suivre la parcelle, de recevoir des alertes et de commander l'arrosage.

Le projet reprend nos modèles EarthEyes basés sur les données de la NASA (SMAP, POWER) et les complète avec les mesures des capteurs.

## Équipe

| Membre | Rôle |
|---|---|
| Youssra Haddouch | Application mobile en Flutter : les écrans (parcelle, irrigation, prévisions, assistant, historique, réglages), la connexion à l'API et au temps réel, la commande de la pompe, le mode simulation, les notifications et le design de l'application. |
| Fatima Zahra Azzi | Backend en FastAPI : la réception et le stockage des mesures, les routes de l'API, les modèles ML (prévision de l'humidité du sol, risque de maladies, anomalies), l'intégration des modèles NASA existants, l'agent Gemini et l'envoi des notifications Firebase. |
| Ikram Ech-charqy | Réseau et partie IoT : la topologie Cisco dans Packet Tracer (VLAN, DHCP, Wi-Fi, ACL, NAT), le broker MQTT sécurisé, le simulateur des nœuds, le script du Raspberry Pi, le câblage et l'étalonnage des capteurs de la maquette. |

## Fonctionnement

```
Capteurs + Raspberry Pi  --MQTT/TLS-->  Broker Mosquitto  -->  Pont  -->  API FastAPI  -->  Application mobile
       (pompe)          <--commande--                                     (SQLite, ML,      (REST, WebSocket,
                                                                           agent Gemini)      notifications)
```

- Le Raspberry Pi lit les capteurs, publie les mesures toutes les 5 secondes et commande la pompe. Il coupe la pompe si la cuve est vide, même sans réseau.
- Pendant le développement, un simulateur remplace les capteurs (3 nœuds).
- Le serveur reçoit les mesures, prévoit l'humidité du sol, estime le risque de maladies et détecte les anomalies.
- L'application affiche tout ça et envoie les commandes de la pompe. L'agent peut proposer d'arroser mais c'est l'utilisateur qui confirme.
- Le réseau complet (VLAN, DHCP, Wi-Fi, ACL, NAT) est modélisé dans Packet Tracer.

## Organisation du dépôt

| Dossier | Contenu |
|---|---|
| `mobile/` | Application Flutter |
| `backend/` | API FastAPI, base SQLite, modèles ML, agent, notifications Firebase |
| `gateway/` | Pont MQTT vers l'API, génération d'historique |
| `iot/` | Broker Mosquitto sécurisé, simulateur, script du Raspberry Pi |
| `hardware/` | Schéma, câblage et étalonnage des capteurs |
| `packet-tracer/` | Topologie réseau Cisco |
| `docs/` | Plan du projet, contrats d'intégration, pipeline backend, essais |

Chaque dossier a son propre README avec les détails.

## Lancer le projet

Le plus simple, avec Docker : copier `.env.example` en `.env`, le remplir, puis à la racine :

```
docker compose up -d --build
```

Ça lance le broker MQTT sécurisé, le backend et le pont. Ajouter `--profile simulation` pour les nœuds simulés. Détails dans [backend/README.md](backend/README.md).

Sans Docker, étape par étape :

1. Broker MQTT : dans `iot/`, lancer `./install.ps1` puis `./start-broker.ps1` (Docker nécessaire).
2. Backend : dans `backend/`, installer `requirements.txt` puis lancer `python app.py`. La doc de l'API est sur http://127.0.0.1:8000/docs.
3. Pont : dans `gateway/`, lancer `python bridge.py`.
4. Capteurs : avec la maquette, lancer `raspberry_pi.py` sur le Pi. Sans maquette, lancer `./run-simulator.ps1` dans `iot/`.
5. Application : dans `mobile/`, `flutter pub get` puis `flutter run`. Dans Réglages, désactiver les données simulées et mettre l'adresse du serveur (par exemple `http://192.168.1.20:8000`).

Le téléphone, le PC et le Raspberry Pi doivent être sur le même Wi-Fi.

L'application a aussi un mode simulation qui marche sans serveur, utile pour tester l'interface.

## Capteurs utilisés

Raspberry Pi 4 avec un ADS1115, deux capteurs d'humidité du sol capacitifs, un DHT22, un capteur de pluie YL-83, un HC-SR04 pour le niveau de la cuve, un relais avec une mini-pompe 5 V, un buzzer et des LED.

## Documents

- [Plan du projet](docs/Plan-projet-IoT-v4.pdf)
- [Contrats d'intégration](docs/contrats.md) : topics MQTT, format des mesures et des réponses de l'API
- [Pipeline backend](docs/pipeline-backend.md)
- [Essais IoT](docs/iot-tests.md)

## Limites

- Les modèles ML sont entraînés sur des données simulées, il faudra les réentraîner avec de vraies mesures.
- Le risque de maladies est un score calculé, on n'a pas de données de maladies réelles.
- L'API n'a pas d'authentification, elle doit rester sur le réseau local.

## À savoir pour l'équipe

On travaille chacune sur sa branche et on fusionne dans `main` par pull request. Les clés (Gemini, Firebase, MQTT) restent dans les fichiers `.env` et `secrets/` qui ne sont pas envoyés sur GitHub.
