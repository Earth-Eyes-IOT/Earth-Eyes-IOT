# Earth-Eyes-IOT

Parcelle agricole connectée : capteurs IoT, passerelle Raspberry Pi, machine learning et application mobile.
Le projet est présenté sur une maquette à petite échelle.

## Équipe

| Membre | Partie | Dossier |
|---|---|---|
| Youssra | Application mobile (Flutter) | `mobile/` |
| Ikram | Réseau Cisco (Packet Tracer), maquette, script des capteurs | `packet-tracer/`, `gateway/sensors/` |
| Fatima Zahra | Passerelle, backend, machine learning, agent IA | `gateway/`, `backend/` |

## Structure du dépôt

```
Earth-Eyes-IOT/
├── mobile/          Application mobile Flutter (Android)
├── backend/         Serveur FastAPI : API, base de données, modèles ML, agent IA
├── gateway/         Raspberry Pi : lecture des capteurs, Mosquitto, pont MQTT → API, ML edge
├── packet-tracer/   Topologie réseau Cisco (.pkt) et configurations
└── docs/            Plan du projet et contrats entre les parties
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

Le plan complet est dans [`docs/Plan-projet-IoT-v4.pdf`](docs/Plan-projet-IoT-v4.pdf), le travail détaillé du backend dans [`docs/pipeline-backend.md`](docs/pipeline-backend.md) et les conventions communes
(topics MQTT, format JSON, endpoints, adressage) dans [`docs/contrats.md`](docs/contrats.md).

## Règles de travail

- Chacune travaille sur sa propre branche (`mobile`, `backend`, `gateway`, `reseau`) et ouvre une Pull Request vers `main`.
- Toute modification d'un contrat (`docs/contrats.md`) est discutée avec les autres avant d'être fusionnée.
- Aucune clé ni mot de passe dans le code : utiliser un fichier `.env` (ignoré par Git).
