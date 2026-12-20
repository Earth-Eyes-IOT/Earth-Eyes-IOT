import json, os, sqlite3
from datetime import datetime, timezone, timedelta

DB_PATH = os.getenv("DB_PATH", os.path.join(os.path.dirname(os.path.abspath(__file__)), "ferme.db"))

SCHEMA = """
CREATE TABLE IF NOT EXISTS mesures(
  id INTEGER PRIMARY KEY AUTOINCREMENT, parcelle TEXT, noeud TEXT, ts TEXT,
  humidite_sol_1 REAL, humidite_sol_2 REAL, temperature_air REAL, humidite_air REAL,
  pluie REAL, niveau_cuve_pct REAL, pompe TEXT);
CREATE INDEX IF NOT EXISTS idx_mes ON mesures(noeud, ts);
CREATE TABLE IF NOT EXISTS commandes_pompe(
  id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT, parcelle TEXT, action TEXT, source TEXT);
CREATE TABLE IF NOT EXISTS reglages(cle TEXT PRIMARY KEY, valeur TEXT);
CREATE TABLE IF NOT EXISTS anomalies(
  id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT, noeud TEXT, type TEXT,
  capteur TEXT, message TEXT, gravite TEXT);
CREATE TABLE IF NOT EXISTS statuts(noeud TEXT PRIMARY KEY, statut TEXT, ts TEXT);
CREATE TABLE IF NOT EXISTS parcelles(parcelle TEXT PRIMARY KEY, donnees TEXT, ts TEXT);
"""
DEFAUTS = {"seuil_min": "25", "seuil_max": "40", "mode_auto": "true"}
COLS = ["parcelle", "noeud", "ts", "humidite_sol_1", "humidite_sol_2", "temperature_air",
        "humidite_air", "pluie", "niveau_cuve_pct", "pompe"]

def now_iso():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def conn():
    c = sqlite3.connect(DB_PATH)
    c.row_factory = sqlite3.Row
    return c

def init():
    with conn() as c:
        c.executescript(SCHEMA)
        for k, v in DEFAUTS.items():
            c.execute("INSERT OR IGNORE INTO reglages VALUES(?,?)", (k, v))

def _row(d):
    d = dict(d)
    d["ts"] = d.get("timestamp") or d.get("ts") or now_iso()
    d.setdefault("parcelle", "p1")
    return tuple(d.get(k) for k in COLS)

def insert_many(lst):
    with conn() as c:
        c.executemany(f"INSERT INTO mesures({','.join(COLS)}) VALUES({','.join('?'*len(COLS))})",
                      [_row(d) for d in lst])

def insert_mesure(d):
    insert_many([d])

def latest(noeud=None):
    q = ("SELECT m.* FROM mesures m JOIN (SELECT noeud, MAX(id) mid FROM mesures GROUP BY noeud) x "
         "ON m.id = x.mid")
    args = ()
    if noeud:
        q += " WHERE m.noeud=?"; args = (noeud,)
    with conn() as c:
        return [dict(r) for r in c.execute(q + " ORDER BY m.noeud", args)]

def history(noeud=None, depuis=None, limit=5000, fin=None):
    q, args = "SELECT * FROM mesures WHERE 1=1", []
    if noeud: q += " AND noeud=?"; args.append(noeud)
    if depuis: q += " AND ts>=?"; args.append(depuis)
    if fin: q += " AND ts<=?"; args.append(fin)
    q += " ORDER BY ts DESC LIMIT ?"; args.append(limit)
    with conn() as c:
        return [dict(r) for r in c.execute(q, args)][::-1]

def set_statut(noeud, statut):
    with conn() as c:
        c.execute("INSERT OR REPLACE INTO statuts VALUES(?,?,?)", (noeud, statut, now_iso()))

def get_statuts():
    with conn() as c:
        return {r["noeud"]: r["statut"] for r in c.execute("SELECT * FROM statuts")}

def log_pompe(action, source, parcelle="p1"):
    with conn() as c:
        c.execute("INSERT INTO commandes_pompe(ts,parcelle,action,source) VALUES(?,?,?,?)",
                  (now_iso(), parcelle, action, source))

def last_pompe(parcelle="p1"):
    with conn() as c:
        r = c.execute("SELECT * FROM commandes_pompe WHERE parcelle=? ORDER BY id DESC LIMIT 1",
                      (parcelle,)).fetchone()
        return dict(r) if r else None

def get_reglages():
    with conn() as c:
        return {r["cle"]: r["valeur"] for r in c.execute("SELECT * FROM reglages")}

def set_reglage(cle, valeur):
    with conn() as c:
        c.execute("INSERT OR REPLACE INTO reglages VALUES(?,?)", (cle, str(valeur)))

def add_anomalie(noeud, type_, capteur="", message="", gravite="alerte", ts=None):
    limite = (datetime.now(timezone.utc) - timedelta(minutes=10)).strftime("%Y-%m-%dT%H:%M:%SZ")
    with conn() as c:   # pas de doublon pendant 10 minutes
        if c.execute("SELECT 1 FROM anomalies WHERE noeud=? AND type=? AND capteur=? AND ts>=?",
                     (noeud, type_, capteur, limite)).fetchone():
            return
        c.execute("INSERT INTO anomalies(ts,noeud,type,capteur,message,gravite) VALUES(?,?,?,?,?,?)",
                  (ts or now_iso(), noeud, type_, capteur, message, gravite))

def list_anomalies(limit=50):
    with conn() as c:
        rows = c.execute("SELECT * FROM anomalies ORDER BY id DESC LIMIT ?", (limit,))
        return [{"id": f"a-{r['id']}", "noeud": r["noeud"], "type": r["type"], "capteur": r["capteur"],
                 "message": r["message"], "gravite": r["gravite"], "timestamp": r["ts"]} for r in rows]

# --- Description de la parcelle (écran « Ma parcelle » de l'application) ---

PARCELLE_VIDE = {"nom": "Ma parcelle", "culture": None, "surface_totale_m2": None,
                 "surface_irriguee_m2": None, "type_sol": None, "latitude": None,
                 "longitude": None, "adresse": None}

def get_parcelle(parcelle="p1"):
    with conn() as c:
        r = c.execute("SELECT donnees FROM parcelles WHERE parcelle=?", (parcelle,)).fetchone()
    d = {**PARCELLE_VIDE, **(json.loads(r["donnees"]) if r else {})}
    d["parcelle"] = parcelle
    return d

def set_parcelle(d):
    d = dict(d)
    parcelle = d.pop("parcelle", "p1") or "p1"
    with conn() as c:
        c.execute("INSERT OR REPLACE INTO parcelles VALUES(?,?,?)",
                  (parcelle, json.dumps(d, ensure_ascii=False), now_iso()))

def position(parcelle="p1"):
    """Position de la parcelle saisie dans l'application, sinon FARM_LAT / FARM_LON."""
    try:
        p = get_parcelle(parcelle)
        if p["latitude"] is not None and p["longitude"] is not None:
            return float(p["latitude"]), float(p["longitude"])
    except sqlite3.Error:
        pass
    return float(os.getenv("FARM_LAT", "33.89")), float(os.getenv("FARM_LON", "-5.55"))
