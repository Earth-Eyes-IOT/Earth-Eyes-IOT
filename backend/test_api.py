import os
os.environ["DB_PATH"] = "test_api.db"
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