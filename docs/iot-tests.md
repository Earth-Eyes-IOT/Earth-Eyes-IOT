# Validation de la partie IoT

Responsable : Ikram Ech-charqy. Vérifications du 12 décembre 2026.

## Essais logiciels exécutés

Environnement : Windows, Python 3.13, Paho MQTT 2.1.0 et Mosquitto 2.1.4 dans Docker. Les essais ont utilisé un conteneur et des volumes dédiés sur `127.0.0.1:18883`, avec un compte éphémère, une CA de test et une sonde HTTP contrôlée. Le broker préexistant a aussi été détecté et sa CA publique copiée par le script de démarrage. La copie correspondait à la CA déjà présente sur le poste.

| Essai | Résultat observé |
| --- | --- |
| Installation Windows | `install.ps1` a créé l’environnement virtuel et installé les dépendances. Les trois scripts PowerShell ont été analysés par le parseur. |
| Syntaxe Python | `compileall` a analysé `simulate_nodes.py`, `node_runtime.py` et `raspberry_pi.py` sans erreur. |
| Démarrage du broker | `start-broker.ps1` a monté la configuration et les volumes de test, généré la paire serveur et la CA, puis exporté la CA publique. Le compte éphémère avait été préparé avec `mosquitto_passwd` avant le lancement automatisé. |
| MQTT sécurisé | Connexion authentifiée avec la CA exportée. Un nom d’hôte absent du certificat a causé un échec de vérification TLS. |
| Connexion anonyme | Refus du broker avec `Not authorized`. |
| Télémétrie | Deux messages successifs par nœud ont été capturés à environ cinq secondes d’intervalle. Identifiants, unités contrôlées, JSON et date UTC conformes aux exemples contractuels. |
| Commandes | Les objets JSON ON et OFF ont changé l’état. Les commandes texte et les messages retained ont été ignorés. |
| État retained | Un client abonné après émission a reçu ON, puis OFF dans un nouvel essai après l’arrêt propre. |
| Protection cuve | À exactement 5 %, une pompe simulée en marche est passée à OFF et une nouvelle demande ON a été refusée. À 4 %, la protection a également agi en mode dégradé. |
| Mode dégradé | Après HTTP 503, activation avec sol à 20 %, maintien à 30 %, arrêt à 35 %, maintien à OFF à 25 %, reprise à 24 %. OFF distant ignoré pendant le mode dégradé. |
| Retour au mode normal | Après HTTP 200, la pompe s’est arrêtée malgré la mesure sèche. La commande JSON suivante l’a remise en marche. |
| Statut et Last Will | Les trois statuts sont passés à `online`. `offline` a été reçu après un arrêt propre puis après un arrêt forcé, sur les trois topics. |
| Coexistence | Avec `--virtuels-seuls`, seuls les nœuds 2 et 3 sont passés `online`. Le nœud 1 est resté `offline` en l’absence du Pi. |

Les procédures reproductibles et les commandes de publication et d’abonnement sont dans [le README IoT](../iot/README.md#essais-manuels-avec-mqtttls). L’essai de bout en bout utilise une sonde HTTP de test.

## Intégration et validations restantes

| Point | Constat et suite |
| --- | --- |
| FastAPI et pont MQTT | Sur la branche auditée, `backend/` et `gateway/` contiennent leur documentation et un dossier réservé aux capteurs. Intégrer le pont et vérifier l’ingestion, l’abonnement aux statuts, `POST /pump` et le passage à TLS côté passerelle. |
| Flutter | L’application utilise par défaut des données simulées. Tester l’adresse FastAPI réelle et le parcours complet jusqu’au relais. |
| Conventions de supervision | Le contrat indique un délai de 60 s pour `/nodes`. Le pipeline et les réglages de l’application mentionnent 30 s. Harmoniser en groupe. La supervision HTTP du nœud nécessite un chemin compatible avec l’ACL capteurs si le réseau Packet Tracer est transposé en production. |
| Seuils | Les 25 % et 35 % sont des seuils locaux provisoires. Le contrat montre 25 % et 40 % pour les réglages du backend. Valider les valeurs en groupe après étalonnage. |
| Packet Tracer | Les observations de configuration et les preuves existantes sont détaillées dans [la documentation réseau](../packet-tracer/README.md#état-des-vérifications). |
| Montage physique | Validation électrique, étalonnage, vérification des GPIO, tests avec les capteurs et essais hydrauliques à réaliser en groupe. |
