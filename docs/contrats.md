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
| GET / POST | `/settings/thresholds` | Seuils d'irrigation et mode automatique (corps ci-dessous) |
| POST | `/chat` | Question à l'agent IA |
| WS | `/ws/live` | Mesures en temps réel (même format JSON qu'en MQTT) |

### Précisions validées (choix du backend)

**`/settings/thresholds`** : même corps en lecture (GET) et en écriture (POST). En POST, un champ absent n'est pas modifié.

```json
{"seuil_min": 25.0, "seuil_max": 40.0, "mode_auto": true}
```

**`/nodes`** : une entrée par nœud ; `en_ligne` est faux si le nœud a envoyé `offline` ou si sa dernière mesure date de plus de 60 s.

```json
[{"noeud": "noeud1", "en_ligne": true, "statut": "online", "derniere_mesure_il_y_a_s": 4,
  "derniere_mesure": {"noeud": "noeud1", "humidite_sol_1": 31.2, "timestamp": "2026-12-11T15:30:00Z"}}]
```

**`/predictions/irrigation`** : paramètre optionnel `?noeud=` ; sans paramètre, `noeud1` (la maquette).

**`/sensors/latest`** : une liste de mesures (une par nœud). L'application accepte aussi un objet indexé par nœud.

## 4. Adressage

**Packet Tracer** : VLAN 10 capteurs `192.168.10.0/24`, VLAN 20 serveurs `192.168.20.0/24`,
VLAN 30 mobiles `192.168.30.0/24`, VLAN 99 administration.

**Maquette réelle** : Raspberry Pi, PC serveur et téléphone sur le même routeur Wi-Fi (2,4 GHz),
avec une adresse fixe pour le Pi et pour le PC serveur.

## 5. Réponses des endpoints de prévision

Proposition à valider avec Fatima Zahra. Les dates sont en UTC (ISO 8601).

### `GET /predictions/irrigation` (modèle 1)

```json
{
  "noeud": "noeud1",
  "humidite_actuelle": 32.5,
  "prevision": [
    {"timestamp": "2026-12-11T16:00:00Z", "humidite_sol": 31.8},
    {"timestamp": "2026-12-11T16:30:00Z", "humidite_sol": 30.9}
  ],
  "irrigation_recommandee": true,
  "heure_prochaine_irrigation": "2026-12-11T17:30:00Z",
  "duree_minutes": 5,
  "pluie_prevue": false,
  "explication": "Le sol passera sous le seuil de 30 % vers 17 h 30 et aucune pluie n'est prévue.",
  "genere_le": "2026-12-11T15:30:00Z"
}
```

`heure_prochaine_irrigation` vaut `null` si aucune irrigation n'est nécessaire dans la période prévue.

### `GET /disease-risk` (modèle 2)

```json
{
  "niveau": "moyen",
  "score": 0.55,
  "heures_conditions_favorables": 4,
  "facteurs": ["Humidité de l'air supérieure à 85 % depuis 4 h", "Température entre 15 et 25 °C"],
  "conseils": ["Éviter d'irriguer le soir", "Surveiller l'apparition de taches sur les feuilles"],
  "genere_le": "2026-12-11T15:30:00Z"
}
```

`niveau` : `faible`, `moyen` ou `eleve`. `score` : entre 0 et 1.

### `GET /anomalies` (modèle 3)

```json
[
  {
    "id": "a-42",
    "noeud": "noeud1",
    "type": "valeur_aberrante",
    "capteur": "humidite_sol_2",
    "message": "Humidité du sol 2 passée de 35 % à 0 % en 3 secondes : sonde débranchée ?",
    "gravite": "alerte",
    "timestamp": "2026-12-11T15:28:00Z"
  }
]
```

`type` : `capteur_defaillant`, `valeur_aberrante`, `pompe_sans_effet` ou `noeud_hors_ligne`.
`gravite` : `info`, `alerte` ou `critique`. Liste vide s'il n'y a aucune anomalie.

## 6. Chat avec l'agent : `POST /chat`

Format déjà utilisé par le serveur EarthEyes, conservé tel quel.

Requête :

```json
{
  "question": "Est-ce que je dois arroser ?",
  "history": [
    {"role": "user", "content": "Bonjour"},
    {"role": "assistant", "content": "Bonjour, que puis-je faire pour vous ?"}
  ],
  "context": {"parcelle": "p1", "source": "application_mobile"}
}
```

Réponse :

```json
{
  "status": "success",
  "response": "**Humidité du sol : 27 %.** Pas besoin d'arroser pour le moment.",
  "tools_executed": [
    {"tool_name": "decider_irrigation", "label": "Décision d'irrigation", "status": "success", "summary": "Seuil non atteint"}
  ],
  "ui_action": null,
  "ui_payload": null
}
```

### Photo et message vocal (champs facultatifs)

L'application peut joindre une photo (diagnostic des maladies) ou un message vocal :

```json
{
  "question": "Analyse cette photo de ma plante : y a-t-il une maladie, un ravageur ou une carence ? Que dois-je faire ?",
  "history": [],
  "context": {"parcelle": "p1", "source": "application_mobile"},
  "image": {"mime_type": "image/jpeg", "data": "<base64>"},
  "audio": {"mime_type": "audio/wav", "data": "<base64>"}
}
```

- `image` : JPEG ou PNG, 1280 px maximum (quelques centaines de Ko).
- `audio` : WAV mono 16 kHz, 60 s maximum. Avec un message vocal, `question` est vide : la question est dans l'audio.
- Les deux formats sont lus directement par Gemini (`inline_data` avec `mime_type` et `data`).
- La réponse garde le même format.

- `response` peut contenir du **gras** (`**texte**`) et des listes (`- élément`), affichés par l'application.
- Pour démarrer ou arrêter la pompe, l'agent **ne commande jamais directement** : il renvoie
  `"ui_action": "confirmer_pompe"` et `"ui_payload": {"action": "ON"}` (ou `"OFF"`).
  L'application affiche alors les boutons Confirmer / Annuler, et c'est elle qui appelle `POST /pump`.

## 7. Notifications push (Firebase Cloud Messaging)

L'application s'abonne au sujet **`alertes-p1`** (`alertes-<parcelle>`). Le serveur n'a donc pas besoin de connaître
les téléphones : il envoie au sujet, tous les téléphones abonnés reçoivent l'alerte.

Côté serveur (Python, bibliothèque `firebase-admin`) :

```python
import firebase_admin
from firebase_admin import credentials, messaging

# Clé du compte de service : console Firebase → Paramètres du projet → Comptes de service
# → « Générer une nouvelle clé privée ». Fichier SECRET : jamais dans Git (déjà ignoré).
firebase_admin.initialize_app(credentials.Certificate("backend/secrets/firebase-adminsdk.json"))

def envoyer_alerte(titre: str, texte: str, parcelle: str = "p1") -> None:
    messaging.send(messaging.Message(
        topic=f"alertes-{parcelle}",
        notification=messaging.Notification(title=titre, body=texte),
        android=messaging.AndroidConfig(priority="high",
                                        notification=messaging.AndroidNotification(channel_id="alertes")),
    ))
```

Quand envoyer (une seule fois par événement, pas à chaque mesure) :

| Événement | Titre | Gravité |
|---|---|---|
| Cuve ≤ 10 % | Cuve presque vide | critique |
| Anomalie `critique` détectée | Anomalie critique : … | critique |
| Risque de maladies qui passe à `eleve` | Risque de maladies élevé | alerte |
| Nœud sans mesure depuis plus de 60 s | Nœud hors ligne | alerte |
| Irrigation automatique démarrée ou arrêtée | Irrigation démarrée / arrêtée | info |

## 8. Fusion satellite + terrain et rendement

Correspond à l'étape 5 de `docs/pipeline-backend.md`.

### `GET /fusion/soil-moisture`

```json
{
  "capteur": 27.4,
  "smap": 18.2,
  "ecart": 9.2,
  "source_retenue": "capteur",
  "age_mesure_s": 12,
  "date_smap": "2026-12-10",
  "genere_le": "2026-12-11T15:30:00Z"
}
```

`source_retenue` : `capteur` si la mesure date de moins de 15 min, sinon `smap`. `capteur` vaut `null` si aucune mesure.

### `GET /predictions/yield`

```json
{
  "culture": "blé",
  "rendement_q_ha": 32.4,
  "intervalle_q_ha": [27.1, 37.8],
  "confiance": 0.78,
  "entrees": [
    {"nom": "Humidité du sol", "valeur": 27.4, "unite": "%", "source": "capteur"},
    {"nom": "Degrés-jours cumulés", "valeur": 1450, "unite": "°C·j", "source": "capteur+nasa_power"},
    {"nom": "Argile", "valeur": 36, "unite": "%", "source": "soilgrids"},
    {"nom": "NDVI", "valeur": 0.5, "unite": "", "source": "defaut"}
  ],
  "genere_le": "2026-12-11T15:30:00Z"
}
```

`source` : `capteur`, `smap`, `nasa_power`, `capteur+nasa_power`, `soilgrids` ou `defaut`.
L'application affiche chaque entrée avec une couleur selon sa source.

## 9. Authentification

L'application oblige l'utilisateur à se connecter (e-mail et mot de passe, ou compte Google) avec
**Firebase Authentication**, dans le projet Firebase `earth-eyes-iot`.

Chaque requête de l'application porte le jeton Firebase de l'utilisateur :

```
Authorization: Bearer <jeton Firebase>
```

Le WebSocket ne permet pas d'en-tête : le jeton est passé dans l'adresse, `/ws/live?token=<jeton Firebase>`.

Le serveur vérifie le jeton avec `firebase_admin.auth.verify_id_token(jeton)` (même clé de compte de service
que pour les notifications) et répond **401** si le jeton est absent ou invalide. Le jeton expire au bout d'une
heure ; l'application le renouvelle automatiquement.

Les routes appelées par le pont MQTT (`POST /sensors`, `POST /nodes/statut`) ne viennent pas de l'application :
elles exigent l'en-tête `X-Cle-Pont`, égal à la variable `CLE_PONT` du `.env` (même valeur pour le pont et le serveur).

`GET /sante` reste publique : sonde du Raspberry Pi (`HEALTH_URL`) et de Docker.

## 10. Description de la parcelle : `GET` / `POST /settings/parcel`

Remplie par l'utilisateur dans l'application (écran « Ma parcelle »).

```json
{
  "parcelle": "p1",
  "nom": "Champ du nord",
  "culture": "Blé",
  "surface_totale_m2": 500,
  "surface_irriguee_m2": 120,
  "type_sol": "limoneux",
  "latitude": 33.89,
  "longitude": -5.55,
  "adresse": "Place El Hedim, Témara, Maroc"
}
```

- `adresse` est trouvée par l'application à partir du GPS (OpenStreetMap) ; elle sert seulement à l'affichage.
- Tous les champs sauf `parcelle` et `nom` peuvent être `null` (pas encore renseignés).
- `type_sol` : `argileux`, `limoneux` ou `sableux`.
- `latitude` / `longitude` remplacent `FARM_LAT` / `FARM_LON` pour la météo et les données NASA.
- `surface_irriguee_m2` permet de convertir un apport en litres (1 mm = 1 L/m²).
- `GET` renvoie le même objet. Tant que la route n'existe pas, l'application garde la parcelle sur le téléphone.
