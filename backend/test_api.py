import os
os.environ["DB_PATH"] = "test_api.db"
os.environ["AUTH_OBLIGATOIRE"] = "false"     # chaque test de sécurité l'active lui-même
os.environ.pop("CLE_PONT", None)
if os.path.exists("test_api.db"): os.remove("test_api.db")
from fastapi.testclient import TestClient
from app import app
c = TestClient(app)

MES = {"noeud": "noeud2", "humidite_sol_1": 30, "humidite_sol_2": 31, "temperature_air": 22,
       "humidite_air": 60, "pluie": 0, "niveau_cuve_pct": 80, "pompe": "OFF"}

def test_post_et_latest():
    assert c.post("/sensors", json=MES).status_code == 200
    r = c.get("/sensors/latest").json()[0]
    assert r["noeud"] == "noeud2" and "timestamp" in r and "id" not in r

def test_nodes_et_pompe():
    assert c.get("/nodes").status_code == 200
    assert c.post("/pump", json={"action": "ON"}).json()["ok"]
    assert c.post("/pump", json={"action": "X"}).status_code == 400

def test_seuils():
    assert c.post("/settings/thresholds", json={"seuil_min": 28}).json()["seuil_min"] == 28.0

def test_websocket():
    with c.websocket_connect("/ws/live") as ws:
        c.post("/sensors", json=MES)
        assert ws.receive_json()["noeud"] == "noeud2"

PARC = {"nom": "Champ du nord", "culture": "Blé", "surface_totale_m2": 500, "surface_irriguee_m2": 120,
        "type_sol": "limoneux", "latitude": 34.0, "longitude": -6.8, "adresse": "Témara, Maroc"}

def test_parcelle():
    vide = c.get("/settings/parcel").json()
    assert vide["parcelle"] == "p1" and vide["culture"] is None
    r = c.post("/settings/parcel", json=PARC).json()
    assert r["culture"] == "Blé" and r["surface_irriguee_m2"] == 120
    assert c.get("/settings/parcel").json()["latitude"] == 34.0
    import db
    assert db.position() == (34.0, -6.8)          # la météo et SMAP suivent la parcelle

def test_parcelle_invalide():
    assert c.post("/settings/parcel", json={**PARC, "surface_irriguee_m2": 900}).status_code == 400
    assert c.post("/settings/parcel", json={**PARC, "type_sol": "rocheux"}).status_code == 422
    assert c.post("/settings/parcel", json={**PARC, "longitude": None}).status_code == 400

def test_fusion_et_rendement():
    c.post("/sensors", json=MES)
    f = c.get("/fusion/soil-moisture").json()
    assert f["capteur"] == 30.5 and f["source_retenue"] == "capteur" and isinstance(f["smap"], float)
    y = c.get("/predictions/yield").json()
    assert y["rendement_q_ha"] > 0 and len(y["intervalle_q_ha"]) == 2 and y["entrees"]

def test_securite(monkeypatch):
    import securite
    monkeypatch.setenv("AUTH_OBLIGATOIRE", "true")
    monkeypatch.setattr(securite, "verifier_jeton", lambda j: {"uid": "u1"} if j == "bon" else None)
    assert c.get("/sensors/latest").status_code == 401
    assert c.get("/sensors/latest", headers={"Authorization": "Bearer mauvais"}).status_code == 401
    assert c.get("/sensors/latest", headers={"Authorization": "Bearer bon"}).status_code == 200
    assert c.get("/sante").status_code == 200               # sonde publique
    assert c.post("/sensors", json=MES).status_code == 200  # pont : pas de jeton Firebase

def test_cle_pont(monkeypatch):
    monkeypatch.setenv("CLE_PONT", "secret-pont")
    assert c.post("/sensors", json=MES).status_code == 401
    assert c.post("/sensors", json=MES, headers={"X-Cle-Pont": "secret-pont"}).status_code == 200

def test_websocket_protege(monkeypatch):
    import pytest, securite
    from starlette.websockets import WebSocketDisconnect
    monkeypatch.setenv("AUTH_OBLIGATOIRE", "true")
    monkeypatch.setattr(securite, "verifier_jeton", lambda j: {"uid": "u1"} if j == "bon" else None)
    with pytest.raises(WebSocketDisconnect):
        with c.websocket_connect("/ws/live") as ws:
            ws.receive_json()
    with c.websocket_connect("/ws/live?token=bon") as ws:
        c.post("/sensors", json=MES)
        assert ws.receive_json()["noeud"] == "noeud2"

def test_chat_photo_et_vocal(monkeypatch):
    from step5_llm import multimodal
    monkeypatch.setattr(multimodal, "gemini", lambda parts, timeout=45: "**Diagnostic** oïdium"
                        if "Diagnostic" in parts[0]["text"] else "quand arroser ?")
    r = c.post("/chat", json={"question": "", "image": {"mime_type": "image/jpeg", "data": "AAAA"}}).json()
    assert "oïdium" in r["response"] and r["tools_executed"][0]["tool_name"] == "analyser_photo"
    assert c.post("/chat", json={"image": {"mime_type": "text/plain", "data": "AAAA"}}).status_code == 415
    monkeypatch.setattr("main.run_agronomic_agent", lambda message, history, context:
                        {"response": f"Réponse à : {message}", "tools_executed": []})
    r = c.post("/chat", json={"question": "", "audio": {"mime_type": "audio/wav", "data": "AAAA"}}).json()
    assert r["transcription"] == "quand arroser ?" and "Réponse à : quand arroser ?" in r["response"]
