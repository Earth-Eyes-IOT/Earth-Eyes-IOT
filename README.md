# Earth-Eyes-IOT

Parcelle agricole connectée : capteurs IoT, passerelle Raspberry Pi, machine learning et application mobile.
Le projet est présenté sur une maquette à petite échelle.

## Équipe

| Membre | Partie | Dossier |
|---|---|---|
| Youssra | Application mobile (Flutter) | `mobile/` |
| Ikram Ech-charqy | Réseau Cisco (Packet Tracer), maquette, script des capteurs | `packet-tracer/`, `hardware/`, `iot/` |
| Fatima Zahra | Passerelle, backend, machine learning, agent IA | `gateway/`, `backend/` |

## Structure du dépôt

```
Earth-Eyes-IOT/
├── mobile/          Application mobile Flutter (Android)
├── backend/         Serveur FastAPI : API, base de données, modèles ML, agent IA
├── gateway/         Passerelle Raspberry Pi : pont MQTT → API, ML edge
├── packet-tracer/   Topologie réseau Cisco (.pkt) et configurations
├── hardware/        Schéma Cirkit Designer, câblage et étalonnage
├── iot/             Capteurs du Pi, simulateur et broker sécurisé
└── docs/            Plan du projet, contrats et essais
```

## Architecture

```
Maquette : capteurs → Raspberry Pi (nœud réel n°1) → relais → pompe
Nœuds virtuels 2 et 3 (simulateur MQTT) ─┐
                                         ▼
          Raspberry Pi : Mosquitto + pont MQTT → API + ML edge
                                         ▼
          Serveur FastAPI : API, base de données, ML, agent IA
                                         ▼  REST / WebSocket
                         Application mobile Flutter
```

Le plan complet est dans [le planning v4](docs/Plan-projet-IoT-v4.pdf), le travail détaillé du backend dans [le pipeline backend](docs/pipeline-backend.md) et les conventions communes dans [les contrats d’intégration](docs/contrats.md).

## Réseau et maquette IoT

| Documentation | Contenu |
|---|---|
| [Réseau Cisco](packet-tracer/README.md) | Topologie, VLAN, adressage et vérifications Packet Tracer |
| [Maquette électronique](hardware/README.md) | Schéma, matériel, câblage GPIO et étalonnage |
| [MQTT, simulateur et Raspberry Pi](iot/README.md) | Installation, broker TLS, messages, sécurité de la pompe et intégration |
| [Résultats des essais IoT](docs/iot-tests.md) | Essais effectués et validations restantes |

## Règles de travail

- Chacune travaille sur sa propre branche et ouvre une Pull Request vers `main`. La branche d’Ikram est `feature/iot-network`.
- Toute modification d'un contrat (`docs/contrats.md`) est discutée avec les autres avant d'être fusionnée.
- Aucune clé ni mot de passe dans le code : utiliser un fichier `.env` (ignoré par Git).
