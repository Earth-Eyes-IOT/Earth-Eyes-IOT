# Contrats entre les parties

Ces conventions permettent à chacune de travailler en parallèle. Toute modification doit être validée par l'équipe.

## 1. Topics MQTT

| Topic | Sens | Remarque |
|---|---|---|
| `ferme/p1/noeud1/mesures` | nœud → broker | Nœud réel (Raspberry Pi de la maquette) |
| `ferme/p1/noeud2/mesures` | nœud → broker | Nœud virtuel (simulateur) |
| `ferme/p1/noeud3/mesures` | nœud → broker | Nœud virtuel (simulateur) |
| `ferme/p1/pompe/cmd` | serveur → nœud | `{"action": "ON"}` ou `{"action": "OFF"}`, QoS 1 |
| `ferme/p1/pompe/etat` | nœud → broker | `ON` / `OFF`, message retenu |
| `ferme/p1/<noeud>/statut` | nœud → broker | `online` / `offline` (Last Will) |

## 2. Format d'une mesure

Tous les nœuds (réels et virtuels) publient le même format. Un champ absent signifie que le nœud n'a pas ce capteur.

```json
{
  "noeud": "noeud1",
  "parcelle": "p1",
  "humidite_sol_1": 23.5,
  "humidite_sol_2": 27.9,
  "temperature_air": 24.1,
  "humidite_air": 55,
  "pluie": 0.0,
  "niveau_cuve_pct": 68,
  "pompe": "OFF",
  "timestamp": "2026-12-11T15:30:00Z"
}
```

Unités : humidités en %, température en °C, `pluie` entre 0 (sec) et 1 (très mouillé), `timestamp` en UTC (ISO 8601).

## 3. Endpoints de l'API

| Méthode | Chemin | Rôle |
|---|---|---|
| POST | `/sensors` | Le pont de la passerelle envoie une mesure |
| GET | `/sensors/latest` | Dernière mesure de chaque nœud |
| GET | `/sensors/history?noeud=&debut=&fin=` | Historique d'un nœud |
| GET | `/nodes` | État des nœuds (en ligne, dernière mesure) |
| POST | `/pump` | `{"action": "ON" \| "OFF"}` |
| GET | `/predictions/irrigation` | Prévision du modèle 1 |
| GET | `/weather/forecast` | Prévision météo (Open-Meteo) |
| GET | `/disease-risk` | Risque de maladies (modèle 2) |
| GET | `/anomalies` | Anomalies détectées (modèle 3) |
| POST | `/settings/thresholds` | Seuils d'irrigation et mode automatique |
| POST | `/chat` | Question à l'agent IA |
| WS | `/ws/live` | Mesures en temps réel (même format JSON qu'en MQTT) |

## 4. Adressage

**Packet Tracer** : VLAN 10 capteurs `192.168.10.0/24`, VLAN 20 serveurs `192.168.20.0/24`,
VLAN 30 mobiles `192.168.30.0/24`, VLAN 99 administration.

**Maquette réelle** : Raspberry Pi, PC serveur et téléphone sur le même routeur Wi-Fi (2,4 GHz),
avec une adresse fixe pour le Pi et pour le PC serveur.
