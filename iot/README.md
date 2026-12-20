# MQTT et nœuds Earth Eyes

## Architecture

`noeud1` mesure le sol, l’air, la pluie et la cuve. Il contrôle la pompe et publie son état. Le simulateur représente les trois nœuds avant le montage. Avec le Raspberry Pi, il ne publie que pour `noeud2` et `noeud3`.

Les nœuds publient toutes les cinq secondes vers Mosquitto sur MQTT/TLS. La passerelle s’abonne, puis transmet les mesures à FastAPI. Flutter interroge l’API et écoute le WebSocket. La commande suit le flux inverse via `POST /pump` et le topic MQTT de la pompe. Le [contrat d’intégration](../docs/contrats.md) définit les messages.

## Installation et démarrage sous Windows

Prérequis : Python 3.11 ou plus récent, PowerShell 7 et Docker Desktop en mode conteneurs Linux. Depuis la racine du dépôt, dans un terminal interactif :

```powershell
Set-Location iot
./install.ps1
./start-broker.ps1
./run-simulator.ps1
```

`install.ps1` prépare l’environnement virtuel local et crée `.env` à partir de `.env.example`. Au premier lancement, le script du broker utilise `eclipse-mosquitto:2`, demande le mot de passe utilisateur et produit un certificat serveur signé par une autorité de certification locale. Il utilise la configuration [Mosquitto](mqtt-config/mosquitto.conf), les volumes `earth-eyes-auth` et `earth-eyes-tls-v2`, puis copie uniquement `ca.crt` côté client. Il réutilise un conteneur `earth-eyes-mqtt` préexistant avec ses montages et ses ports actuels.

Le port TCP 8883 est publié sur `127.0.0.1` par défaut. Pour servir le Raspberry Pi ou un pont distant, créer le conteneur avec `-BindIp <IP-LAN-du-PC> -BrokerHost <IP-LAN-du-PC>` ou un nom DNS cohérent avec `MQTT_HOST`. Réserver l’adresse IP côté routeur et limiter le trafic entrant au réseau de la maquette. Si le conteneur de test local existe déjà, utiliser un nom et un port hôte distincts pour le conteneur LAN. Pour un nouveau nom DNS ou une nouvelle IP absente du certificat, utiliser un volume TLS neuf et redistribuer le nouveau `ca.crt`.

### Configuration Python

| Variable | Valeur par défaut | Usage |
| --- | --- | --- |
| `MQTT_HOST` | `127.0.0.1` | Nom DNS ou IP figurant dans le certificat serveur |
| `MQTT_PORT` | `8883` | Port TLS publié |
| `MQTT_USER` | `earth_eyes` | Compte MQTT |
| `MQTT_PASSWORD` | vide | Saisi de façon masquée au lancement si absent |
| `MQTT_CA_CERT` | `ca.crt` | Certificat CA, chemin absolu ou relatif à `iot/` |
| `SERVER_URL` | `http://127.0.0.1:8765` | Adresse du serveur. Par défaut la sonde interroge sa racine |
| `HEALTH_URL` | dérivée de `SERVER_URL` | URL de sonde complète facultative, par exemple `http://192.168.1.20:8000/sante` |
| `HUMIDITY_MIN`, `HUMIDITY_MAX` | `25`, `35` | Seuils provisoires du mode dégradé |
| `HUMIDITY_FILE` | `humidite.txt` | Valeur d’humidité locale du simulateur, entre 0 et 100 |

Les variables de processus priment sur le fichier `iot/.env`. Sans script PowerShell, installer les dépendances dans un environnement virtuel avec `python -m pip install -r requirements.txt`, puis lancer `python simulate_nodes.py` depuis `iot/`. Pendant le montage du Pi, utiliser `python simulate_nodes.py --virtuels-seuls` ou `./run-simulator.ps1 -VirtuelsSeuls` pour éviter deux clients nommés `noeud1`.

### Comptes MQTT et certificats TLS

Le fichier de mots de passe se trouve dans le volume d’authentification. Pour ajouter un compte au volume existant, utiliser la saisie interactive de Mosquitto. La commande suivante conserve les autres comptes :

```powershell
docker run --rm -it --mount type=volume,source=earth-eyes-auth,target=/auth eclipse-mosquitto:2 mosquitto_passwd /auth/passwd passerelle
docker exec earth-eyes-mqtt kill -HUP 1
```

Sur un volume d’authentification neuf, le script de démarrage initialise le fichier avec `mosquitto_passwd -c`, puis applique le propriétaire `mosquitto` et le mode `600`. Réserver `-c` à la création du fichier. Le broker refuse les connexions anonymes. Les clients valident le certificat et le nom du serveur, puis s’authentifient avec leur compte MQTT. TLS et l’autorisation réseau par VLAN couvrent des périmètres distincts. Le fichier Mosquitto livré ne définit pas d’autorisations par compte et par topic.

Pour générer manuellement les certificats dans un volume neuf depuis `iot/`, utiliser :

```powershell
docker volume create earth-eyes-tls-exemple
docker run --rm --mount type=volume,source=earth-eyes-tls-exemple,target=/certs --mount "type=bind,source=$((Resolve-Path ./generate-tls.sh).Path),target=/generate-tls.sh,readonly" eclipse-mosquitto:2 sh /generate-tls.sh localhost
```

`generate-tls.sh` produit une CA, un certificat serveur valable un an avec les SAN `localhost`, `127.0.0.1` et l’hôte demandé, et une clé serveur réservée au broker. La clé de signature temporaire est effacée. Le renouvellement se fait dans un nouveau volume avec une nouvelle CA distribuée aux clients. Ne versionner ni les clés, ni `passwd`, ni un `.env` renseigné.

## Topics et mesures

| Topic | Sens | Payload | QoS | Retenu |
| --- | --- | --- | --- | --- |
| `ferme/p1/noeud1/mesures` | nœud → broker | JSON, maquette ou simulation | 1 | Non |
| `ferme/p1/noeud2/mesures` | nœud → broker | JSON, simulation | 1 | Non |
| `ferme/p1/noeud3/mesures` | nœud → broker | JSON, simulation | 1 | Non |
| `ferme/p1/pompe/cmd` | serveur → nœud 1 | `{"action":"ON"}` ou `{"action":"OFF"}` | 1 | Non |
| `ferme/p1/pompe/etat` | nœud 1 → broker | `ON` ou `OFF` | 1 | Oui |
| `ferme/p1/<noeud>/statut` | nœud → broker | `online` et `offline` | 1 | Oui |
| `ferme/p1/simulation/cuve` | test → simulateur | Valeur numérique en % | 1 | Non |

Le topic de cuve est un outil de test local hors du contrat d’intégration. Le nœud physique n’y souscrit pas. Le nœud publie `online` après connexion et `offline` lors d’un arrêt propre. Le broker publie le Last Will `offline` en cas de perte de connexion imprévue. Après une perte brutale, consulter le statut du nœud avant d’utiliser l’état retenu de la pompe.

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

Les humidités et le niveau sont en %, la température en °C, la pluie entre 0 et 1 et la date en UTC ISO 8601. Un champ de capteur non disponible est omis.

## Essais manuels avec MQTT/TLS

Pour ces commandes, installer les clients natifs `mosquitto_pub` et `mosquitto_sub`, ou les exécuter dans le conteneur avec `docker exec` en utilisant `--cafile /certs/ca.crt` et le port conteneur 8883. Exemple PowerShell 7 depuis `iot/` avec le client natif :

```powershell
$secret = Read-Host 'Mot de passe MQTT' -MaskInput
$mqtt = @('-h', '127.0.0.1', '-p', '8883', '--cafile', './ca.crt', '-u', 'earth_eyes', '-P', $secret)
mosquitto_sub @mqtt -v -t 'ferme/p1/+/mesures' -t 'ferme/p1/+/statut' -t 'ferme/p1/pompe/etat'
```

Dans un deuxième terminal, recréer `$mqtt` avec le même compte. Démarrer le serveur HTTP de test dans un troisième terminal, dans un dossier vide, avec `python -m http.server 8765 --bind 127.0.0.1` et attendre `MODE NORMAL`.

```powershell
'{"action":"ON"}'  | mosquitto_pub @mqtt -q 1 -t 'ferme/p1/pompe/cmd' -s
'{"action":"OFF"}' | mosquitto_pub @mqtt -q 1 -t 'ferme/p1/pompe/cmd' -s
mosquitto_pub @mqtt -q 1 -t 'ferme/p1/simulation/cuve' -m '5'
'{"action":"ON"}'  | mosquitto_pub @mqtt -q 1 -t 'ferme/p1/pompe/cmd' -s
mosquitto_pub @mqtt -q 1 -t 'ferme/p1/simulation/cuve' -m '80'
```

- Vérifier la succession `ON` puis `OFF`. À 5 %, la pompe reste à l’arrêt même après une commande d’activation. Un nouvel abonné reçoit la dernière valeur de `pompe/etat`.
- Arrêter uniquement le serveur HTTP et vérifier le passage au mode dégradé, sondé toutes les trois secondes. Avec une cuve au-dessus de 5 %, saisir successivement `20`, `30` et `35` dans `humidite.txt`. La pompe démarre à 20 %, reste active à 30 % et s’arrête à partir de 35 %. Saisir à nouveau 20 %, redémarrer le serveur et vérifier l’arrêt de la pompe au retour en mode normal. Une nouvelle commande JSON est alors nécessaire pour la redémarrer.
- En cas de perte MQTT, le mode dégradé assure la décision locale. Si la cuve est à 5 % ou moins, ou si son niveau n’est pas disponible, l’arrêt est prioritaire dans les deux modes. En mode dégradé, les deux valeurs d’humidité sont requises.
- Vérifier `offline` lors d’un arrêt par Ctrl+C. Pour vérifier le Last Will, démarrer à nouveau le simulateur, attendre les trois statuts `online`, puis terminer brusquement le **processus du simulateur** dans le Gestionnaire des tâches. Observer les trois statuts `offline`, au plus tard après la détection de la perte par le broker selon le keepalive de 15 secondes.
- Tester le refus d’une connexion sans identifiants avec `mosquitto_sub -h 127.0.0.1 -p 8883 --cafile ./ca.crt -t 'ferme/p1/+/statut'`. Retirer les variables de test après usage avec `Remove-Variable mqtt,secret`.

## Raspberry Pi

1. Contrôler le [câblage](../hardware/wiring.md), laisser la pompe débranchée et [étalonner les capteurs](../hardware/calibration.md). Reporter les tensions et les distances dans `.env`.
2. Dans Raspberry Pi OS, activer I²C et installer `python3-venv`, `i2c-tools` et `python3-lgpio`. Le compte de service doit pouvoir accéder au bus I²C et aux GPIO.
3. Dans `iot/`, exécuter `python3 -m venv --system-site-packages .venv`, puis `.venv/bin/python -m pip install -r requirements-pi.txt`. Copier la CA publique du broker et configurer les adresses dans `.env`.
4. Lancer `.venv/bin/python raspberry_pi.py` pour relever les capteurs et vérifier les sorties d’état, avec GPIO17 libre. Une fois vérifiés le montage réel, la polarité et l’arrêt au repos, saisir `RELAY_ACTIVE_LOW=true` ou `false` et lancer avec `--activer-relais`.

Le script sépare la lecture via `Sensors`, le transport via `MqttNodes` et la décision via `Pump`. La LED verte indique un niveau de cuve exploitable, la LED rouge et le buzzer signalent un niveau critique ou inconnu. Le statut pompe reflète la sortie commandée du relais. La branche n’inclut aucun essai sur un Raspberry Pi physique.

## Intégration avec FastAPI et Flutter

1. Configurer le pont avec le même hôte MQTT, le port 8883, le certificat CA et son compte. Il s’abonne à `ferme/p1/+/mesures` et relaie chaque mesure vers `POST /sensors`. Les topics de statut et d’état alimentent le suivi.
2. Configurer `POST /pump` pour publier l’objet JSON contractuel avec QoS 1 et sans indicateur retained. S’abonner à `pompe/etat` pour constater l’état du contrôleur. Orienter `HEALTH_URL` sur une route FastAPI joignable qui renvoie HTTP 200.
3. Dans les réglages Flutter, désactiver les données simulées et renseigner l’URL du serveur FastAPI, par exemple `http://192.168.1.20:8000`. Vérifier `GET /sensors/latest`, le temps réel sur `/ws/live` et le parcours ON/OFF avec confirmation dans l’application.
4. En maquette, connecter Pi, PC et téléphone au même réseau Wi-Fi 2,4 GHz. Le PC et le Pi ont des adresses stables. Si le Pi et le backend se trouvent derrière l’ACL stricte de Packet Tracer, l’équipe doit choisir le service de supervision autorisé, car la sonde fait un accès HTTP et l’ACL capteurs du plan réserve l’accès inter-VLAN au MQTT.

Le backend et le pont du présent dépôt sont documentés. Les points d’intégration restant à vérifier figurent dans le [bilan des essais](../docs/iot-tests.md).

## Dépannage

| Symptôme | Vérification |
| --- | --- |
| CA introuvable | Copier le certificat public avec `start-broker.ps1` ou renseigner `MQTT_CA_CERT` |
| Nom d’hôte TLS invalide | Faire correspondre `MQTT_HOST` à un SAN du certificat. Vérifier aussi l’horloge du client |
| Connexion MQTT refusée | Vérifier le port publié, le compte, le volume d’authentification et `docker logs earth-eyes-mqtt --tail 30` |
| Mode dégradé inattendu | Vérifier depuis le même hôte la réponse 200 sur `HEALTH_URL` et l’état de la connexion MQTT |
| Commande ignorée ou pompe à l’arrêt | Vérifier le JSON, l’absence de rétention sur la commande, le mode courant et le niveau de cuve |
| Connexions qui se coupent à répétition | Éviter deux programmes avec le même identifiant MQTT. Utiliser le mode deux nœuds lorsque le Pi émet pour `noeud1` |
| Conteneur existant sur un autre port | Consulter `docker port earth-eyes-mqtt`, puis aligner `MQTT_PORT` et le SAN du certificat |
