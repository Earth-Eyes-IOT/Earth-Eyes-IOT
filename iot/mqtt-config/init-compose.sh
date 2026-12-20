#!/bin/sh
# Préparation du broker pour docker compose (exécuté une seule fois par le service mqtt-init).
# - Compte MQTT créé à partir de MQTT_USER / MQTT_PASSWORD du fichier .env.
# - Certificats TLS créés avec generate-tls.sh si le volume est vide.
set -eu
: "${MQTT_USER:?MQTT_USER manquant dans .env}"
: "${MQTT_PASSWORD:?MQTT_PASSWORD manquant dans .env}"

if [ ! -s /auth/passwd ]; then
  mosquitto_passwd -b -c /auth/passwd "$MQTT_USER" "$MQTT_PASSWORD"
  chown mosquitto:mosquitto /auth/passwd
  chmod 600 /auth/passwd
  echo "Compte MQTT $MQTT_USER créé."
else
  echo "Fichier de comptes existant conservé."
fi

if [ ! -s /certs/ca.crt ]; then
  sh /generate-tls.sh "${BROKER_HOST:-localhost}"
  echo "Certificats TLS créés pour ${BROKER_HOST:-localhost}."
else
  echo "Certificats TLS existants conservés."
fi
