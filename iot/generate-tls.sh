#!/bin/sh
set -eu

# À exécuter dans l'image Mosquitto ou sur Linux avec openssl et le compte mosquitto.
host=${1:-localhost}
case "$host" in
  ''|*[!a-zA-Z0-9.-]*) echo "Indiquer un nom DNS ou une adresse IPv4" >&2; exit 2 ;;
esac
cd /certs
for file in ca.crt server.crt server.key; do
  if [ -e "$file" ]; then
    echo "Le fichier $file existe déjà. Choisir un volume TLS neuf pour renouveler." >&2
    exit 2
  fi
done
if ! command -v openssl >/dev/null 2>&1; then
  apk add --no-cache openssl
fi
umask 077
tmp=$(mktemp -d /certs/.tls.XXXXXX)
trap 'rm -f "$tmp/ca.crt" "$tmp/ca.key" "$tmp/ca.srl" "$tmp/server.crt" "$tmp/server.csr" "$tmp/server.ext" "$tmp/server.key"; rmdir "$tmp"' EXIT
cd "$tmp"
case "$host" in
  localhost|127.0.0.1) san="DNS:localhost,IP:127.0.0.1" ;;
  *[!0-9.]*) san="DNS:localhost,IP:127.0.0.1,DNS:$host" ;;
  *) san="DNS:localhost,IP:127.0.0.1,IP:$host" ;;
esac

openssl req -quiet -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout ca.key -out ca.crt -subj "/CN=Earth Eyes CA" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -quiet -new -newkey rsa:2048 -nodes \
  -keyout server.key -out server.csr -subj "/CN=$host"
printf 'subjectAltName=%s\nextendedKeyUsage=serverAuth\nbasicConstraints=critical,CA:FALSE\n' "$san" > server.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 365 -extfile server.ext
openssl verify -CAfile ca.crt server.crt
chown mosquitto:mosquitto ca.crt server.crt server.key
chmod 644 ca.crt server.crt
chmod 600 server.key
mv ca.crt server.crt server.key /certs/
