"""Assistant : photo d'une plante et message vocal (docs/contrats.md, section 6).

L'image et l'audio arrivent en base64 depuis l'application et sont envoyés tels quels à Gemini
(« inline_data »), qui sait lire les photos (JPEG, PNG) et le son (WAV).
"""
import os
from typing import Any, Dict, List, Optional

import requests

from step5_llm.agronomic_agent import GEMINI_MODELS


def _cle() -> Optional[str]:
    return os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")


def gemini(parts: List[Dict[str, Any]], timeout: int = 45) -> str:
    """Envoie texte + pièces jointes à Gemini, avec basculement entre modèles. Renvoie "" en cas d'échec."""
    cle = _cle()
    if not cle:
        return ""
    for modele in GEMINI_MODELS:
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{modele}:generateContent"
        try:
            r = requests.post(url, params={"key": cle}, json={"contents": [{"role": "user", "parts": parts}]},
                              timeout=timeout)
            if r.status_code != 200:
                print(f"[multimodal] {modele} -> HTTP {r.status_code} : {r.text[:200]}")
                continue
            candidats = r.json().get("candidates", [])
            if candidats:
                morceaux = candidats[0].get("content", {}).get("parts", [])
                texte = "".join(p.get("text", "") for p in morceaux).strip()
                if texte:
                    return texte
        except Exception as e:
            print(f"[multimodal] {modele} -> {e}")
    return ""


def transcrire_audio(data_b64: str, mime: str) -> str:
    consigne = ("Transcris exactement ce message vocal d'un agriculteur (français, darija marocaine ou anglais). "
                "Réponds uniquement par la transcription, sans guillemets ni commentaire. "
                "Si le message est vide ou incompréhensible, réponds seulement : ?")
    texte = gemini([{"text": consigne}, {"inline_data": {"mime_type": mime, "data": data_b64}}], timeout=40)
    texte = texte.strip().strip('"«» ').strip()
    return "" if texte in ("", "?") else texte


def _outil(nom: str, libelle: str, ok: bool, resume: str) -> Dict[str, str]:
    return {"tool_name": nom, "label": libelle, "status": "success" if ok else "error", "summary": resume}


def repondre_photo(data_b64: str, mime: str, question: str, contexte: Dict[str, Any]) -> Dict[str, Any]:
    """Diagnostic d'une photo de feuille ou de plante, complété par le risque mesuré par les capteurs."""
    from ml import disease
    try:
        risque = disease.risque()
    except Exception:
        risque = {"niveau": "inconnu", "score": 0.0, "facteurs": []}
    niveau = {"faible": "faible", "moyen": "moyen", "eleve": "élevé"}.get(risque["niveau"], "inconnu")
    culture = contexte.get("crop_type") or "non précisée"

    consigne = f"""Tu es un agronome qui aide un agriculteur marocain à partir d'une photo prise avec son téléphone.
Culture déclarée : {culture}.
Risque de maladies fongiques mesuré par les capteurs de la parcelle : {niveau} ({round(risque['score'] * 100)} %).
Question de l'agriculteur : {question or "Y a-t-il une maladie sur cette plante ?"}

Réponds en français simple, sans jargon, en markdown court, avec exactement cette structure :
**Diagnostic**
- **Problème probable :** nom courant (confiance : faible, moyenne ou élevée)
- **Autres possibilités :** une ou deux
**Ce que je vois :** une phrase sur les symptômes visibles.
**Conseils :**
- trois conseils concrets au maximum, du plus urgent au moins urgent

Si la photo ne montre pas une plante ou est trop floue, dis-le simplement et demande une autre photo.
Si la plante paraît saine, dis-le. N'invente pas de certitude : une photo ne remplace pas un examen sur place."""

    texte = gemini([{"text": consigne}, {"inline_data": {"mime_type": mime, "data": data_b64}}])
    outils = [
        _outil("analyser_photo", "📷 Analyse de la photo", bool(texte), "Vision Gemini" if texte else "Indisponible"),
        _outil("risque_maladies", "🌡️ Risque mesuré par les capteurs", True, f"{niveau} ({round(risque['score'] * 100)} %)"),
    ]
    if not texte:
        texte = ("**Analyse de la photo indisponible pour le moment** (clé Gemini absente ou service saturé).\n\n"
                 f"Risque de maladies mesuré par les capteurs : **{niveau}** ({round(risque['score'] * 100)} %).")
        for c in risque.get("conseils", []):
            texte += f"\n- {c}"
    return {"status": "success", "response": texte, "tools_executed": outils, "ui_action": None, "ui_payload": None}
