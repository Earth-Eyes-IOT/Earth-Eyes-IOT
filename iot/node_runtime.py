"""Boucle commune aux nœuds de la maquette et aux nœuds simulés."""
import json
import logging
import math
import os
import signal
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from getpass import getpass
from pathlib import Path
from queue import Empty, Full, Queue
from threading import Event
from urllib.parse import urlsplit
from urllib.request import urlopen

import paho.mqtt.client as mqtt
from dotenv import load_dotenv

BASE = "ferme/p1"
COMMAND = f"{BASE}/pompe/cmd"
PUMP_STATE = f"{BASE}/pompe/etat"
SIM_TANK = f"{BASE}/simulation/cuve"
TANK_MINIMUM = 5
CONNECT_GRACE = 3
LOG = logging.getLogger("earth-eyes")


@dataclass(frozen=True)
class Settings:
    broker: str
    port: int
    user: str
    password: str = field(repr=False)
    ca: Path
    health_url: str
    humidity_min: float
    humidity_max: float

    @classmethod
    def from_env(cls):
        directory = Path(__file__).resolve().parent
        load_dotenv(directory / ".env", interpolate=False)
        broker = os.getenv("MQTT_HOST", "127.0.0.1")
        port = int(os.getenv("MQTT_PORT", "8883"))
        user = os.getenv("MQTT_USER", "earth_eyes")
        ca = directory / os.getenv("MQTT_CA_CERT", "ca.crt")
        server = os.getenv("SERVER_URL", "http://127.0.0.1:8765")
        health_url = os.getenv("HEALTH_URL") or f"{server.rstrip('/')}/"
        humidity_min = float(os.getenv("HUMIDITY_MIN", "25"))
        humidity_max = float(os.getenv("HUMIDITY_MAX", "35"))
        if not broker or not user or not 1 <= port <= 65535:
            raise ValueError("Hôte MQTT, utilisateur ou port invalide")
        if not ca.is_file():
            raise ValueError(f"Certificat d'autorité introuvable : {ca}")
        parsed = urlsplit(health_url)
        if parsed.scheme not in ("http", "https") or not parsed.hostname:
            raise ValueError("URL HTTP(S) du serveur invalide")
        if not 0 <= humidity_min < humidity_max <= 100:
            raise ValueError("Les seuils doivent vérifier 0 ≤ min < max ≤ 100")
        password = os.getenv("MQTT_PASSWORD") or getpass("Mot de passe MQTT : ")
        if not password:
            raise ValueError("Le mot de passe MQTT est obligatoire")
        return cls(broker, port, user, password, ca, health_url, humidity_min, humidity_max)


def pump_action(payload):
    try:
        value = json.loads(payload)
    except (ValueError, UnicodeError):
        return None
    if isinstance(value, dict) and value.get("action") in ("ON", "OFF"):
        return value["action"]
    return None


class MqttNodes:
    def __init__(self, settings, names, simulate_tank=False):
        self.settings = settings
        self.incoming = Queue(maxsize=128)
        self.overflow = Event()
        self.clients = {}
        self.simulate_tank = simulate_tank
        for name in names:
            client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=name,
                                 userdata=name, protocol=mqtt.MQTTv5)
            client.username_pw_set(settings.user, settings.password)
            client.tls_set(ca_certs=str(settings.ca))
            client.will_set(f"{BASE}/{name}/statut", "offline", qos=1, retain=True)
            client.reconnect_delay_set(1, 10)
            client.on_connect = self.on_connect
            client.on_message = self.on_message
            self.clients[name] = client

    def start(self):
        for client in self.clients.values():
            client.connect_async(self.settings.broker, self.settings.port,
                                 keepalive=15, clean_start=True)
            client.loop_start()

    def on_connect(self, client, name, flags, reason, properties):
        if reason.is_failure:
            LOG.error("%s : connexion MQTT refusée (%s)", name, reason)
            return
        if name == "noeud1":
            options = mqtt.SubscribeOptions(qos=1, retainAsPublished=True, retainHandling=2)
            client.subscribe(COMMAND, options=options)
            if self.simulate_tank:
                client.subscribe(SIM_TANK, options=options)
        client.publish(f"{BASE}/{name}/statut", "online", qos=1, retain=True)
        LOG.info("%s connecté au broker", name)

    def on_message(self, client, name, message):
        if message.retain:
            return
        # Une file pleine invalide les commandes en attente. La boucle remet la pompe à OFF.
        try:
            self.incoming.put_nowait((message.topic, message.payload))
        except Full:
            self.overflow.set()

    def publish(self, name, topic, payload, retain=False):
        client = self.clients[name]
        if client.is_connected():
            return client.publish(topic, payload, qos=1, retain=retain)
        return None

    @staticmethod
    def wait_for_publish(info):
        if info is not None:
            try:
                info.wait_for_publish(timeout=2)
            except (RuntimeError, ValueError):
                LOG.warning("Publication MQTT interrompue pendant l'arrêt")

    def close(self):
        if "noeud1" in self.clients:
            self.wait_for_publish(self.publish("noeud1", PUMP_STATE, "OFF", retain=True))
        for name, client in self.clients.items():
            self.wait_for_publish(self.publish(name, f"{BASE}/{name}/statut", "offline", retain=True))
            client.disconnect()
            client.loop_stop()


class Pump:
    def __init__(self, settings, output):
        self.settings = settings
        self.output = output
        self.running = False
        self.normal = None

    def update(self, normal, data, command, interrupted=False):
        if self.normal != normal:
            self.normal = normal
            self.stop()
            command = None
            LOG.info("MODE %s", "NORMAL" if normal else "DÉGRADÉ")
        tank = data.get("niveau_cuve_pct")
        humidity = [data[key] for key in ("humidite_sol_1", "humidite_sol_2") if key in data]
        if interrupted or tank is None or tank <= TANK_MINIMUM:
            requested = False
        elif normal:
            requested = self.running if command is None else command == "ON"
        elif len(humidity) < 2:
            requested = False
        else:
            average = sum(humidity) / len(humidity)
            requested = (average < self.settings.humidity_max if self.running
                         else average < self.settings.humidity_min)
        if requested != self.running:
            self.running = self.output(requested)
        return "ON" if self.running else "OFF"

    def stop(self):
        self.output(False)
        self.running = False


def server_available(url):
    try:
        with urlopen(url, timeout=0.5) as response:
            return response.status == 200
    except OSError:
        return False


def valid_fields(fields):
    return {key: value for key, value in fields.items()
            if isinstance(value, (int, float)) and math.isfinite(value)}


def run(settings, sensors, pump=None, set_tank=None, signal_tank_alarm=None):
    stop = Event()
    signal.signal(signal.SIGINT, lambda *_: stop.set())
    signal.signal(signal.SIGTERM, lambda *_: stop.set())
    transport = MqttNodes(settings, sensors, simulate_tank=set_tank is not None)
    connect_deadline = time.monotonic() + CONNECT_GRACE
    next_measure = next_health = next_sample = 0.0
    data = {}
    server_ok = False
    previous_state = None
    connected_once = False
    try:
        transport.start()
        while not stop.is_set():
            now = time.monotonic()
            if pump is not None:
                command = None
                interrupted = transport.overflow.is_set()
                transport.overflow.clear()
                if now >= next_health:
                    server_ok = server_available(settings.health_url)
                    next_health = now + 3
                for _ in range(128):
                    try:
                        topic, payload = transport.incoming.get_nowait()
                    except Empty:
                        break
                    if topic == SIM_TANK and set_tank is not None:
                        set_tank(payload)
                        next_sample = 0.0
                    elif topic == COMMAND:
                        action = pump_action(payload)
                        if action is not None:
                            command = action
                if now >= next_sample:
                    data = valid_fields(sensors["noeud1"]())
                    next_sample = now + 0.5

                tank = data.get("niveau_cuve_pct")
                if signal_tank_alarm is not None:
                    signal_tank_alarm(tank is None or tank <= TANK_MINIMUM)
                connected = transport.clients["noeud1"].is_connected()
                connected_once = connected_once or connected
                connecting = not connected_once and now < connect_deadline
                state = pump.update(server_ok and (connected or connecting),
                                    data, command if connected else None, interrupted)
                if state != previous_state or now >= next_measure:
                    transport.publish("noeud1", PUMP_STATE, state, retain=True)
                if state != previous_state:
                    LOG.info("Pompe %s", state)
                    previous_state = state

            if now >= next_measure:
                timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
                for name, read in sensors.items():
                    fields = (
                        {**data, "pompe": previous_state} if name == "noeud1"
                        else {**valid_fields(read()), "pompe": "OFF"}
                    )
                    measurement = {"noeud": name, "parcelle": "p1", **fields, "timestamp": timestamp}
                    transport.publish(name, f"{BASE}/{name}/mesures",
                                      json.dumps(measurement, allow_nan=False))
                    LOG.info("%s", measurement)
                next_measure = now + 5
            stop.wait(0.1)
    finally:
        try:
            if pump is not None:
                pump.stop()
        finally:
            transport.close()
