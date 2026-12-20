"""Sécurité de l'API (docs/contrats.md, section 9).

- L'application mobile envoie le jeton Firebase de l'utilisateur : « Authorization: Bearer <jeton> »
  (et « ?token=<jeton> » pour le WebSocket). Le jeton est vérifié avec firebase_admin.
- Le pont MQTT (POST /sensors, POST /nodes/statut) s'identifie avec une clé partagée :
  en-tête « X-Cle-Pont », comparé à la variable CLE_PONT du .env.

Variables d'environnement :
  AUTH_OBLIGATOIRE = true | false   (par défaut : true si la clé Firebase est présente)
  CLE_PONT         = chaîne secrète (vide : routes du pont ouvertes, avec un avertissement)
"""
import hmac
import os

from fastapi import Request
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

# Accessibles sans connexion : documentation, page web d'accueil et sonde de santé.
ROUTES_PUBLIQUES = {"/", "/sante", "/docs", "/docs/oauth2-redirect", "/redoc", "/openapi.json", "/presentation"}

# Appelées par le pont MQTT, pas par l'application.
ROUTES_PONT = {("POST", "/sensors"), ("POST", "/nodes/statut"), ("POST", "/anomalies")}


def firebase_pret() -> bool:
    try:
        import firebase_admin
        return bool(firebase_admin._apps)
    except ImportError:
        return False


def auth_active() -> bool:
    valeur = os.getenv("AUTH_OBLIGATOIRE", "").strip().lower()
    if valeur in ("true", "1", "oui"):
        return True
    if valeur in ("false", "0", "non"):
        return False
    return firebase_pret()


def verifier_jeton(jeton: str):
    """Renvoie les informations de l'utilisateur (uid, email…) ou None si le jeton est invalide."""
    if not jeton or not firebase_pret():
        return None
    try:
        from firebase_admin import auth
        return auth.verify_id_token(jeton)
    except Exception:
        return None


def verifier_cle_pont(cle) -> bool:
    attendue = os.getenv("CLE_PONT", "")
    if not attendue:
        return True
    return hmac.compare_digest((cle or "").encode(), attendue.encode())


def _refus(message: str, code: int = 401):
    return JSONResponse({"detail": message}, status_code=code)


async def middleware(request: Request, call_next):
    chemin, methode = request.url.path, request.method
    if methode == "OPTIONS" or chemin in ROUTES_PUBLIQUES:
        return await call_next(request)
    if (methode, chemin) in ROUTES_PONT:
        if not verifier_cle_pont(request.headers.get("X-Cle-Pont")):
            return _refus("Clé du pont invalide.")
        return await call_next(request)
    if not auth_active():
        return await call_next(request)
    entete = request.headers.get("Authorization", "")
    if not entete.startswith("Bearer "):
        return _refus("Connexion requise.")
    utilisateur = await run_in_threadpool(verifier_jeton, entete[7:].strip())
    if utilisateur is None:
        return _refus("Jeton invalide ou expiré : reconnectez-vous.")
    request.state.utilisateur = utilisateur
    return await call_next(request)


def annoncer():
    """Résumé affiché au démarrage du serveur."""
    if auth_active():
        print("[sécurité] Connexion Firebase obligatoire pour l'application.")
        if not firebase_pret():
            print("[sécurité] ATTENTION : clé Firebase absente, toutes les requêtes de l'application seront refusées.")
    else:
        print("[sécurité] Connexion désactivée (AUTH_OBLIGATOIRE=false ou clé Firebase absente).")
    if not os.getenv("CLE_PONT"):
        print("[sécurité] CLE_PONT vide : les routes du pont MQTT sont ouvertes.")
