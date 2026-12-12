"""Simule les trois nœuds ou uniquement les deux nœuds virtuels."""
import argparse
import logging
import math
import os
import random
from pathlib import Path

from node_runtime import Pump, Settings, run


def virtual_measurement():
    return {
        "humidite_sol_1": round(random.uniform(15, 60), 1),
        "humidite_sol_2": round(random.uniform(15, 60), 1),
        "temperature_air": round(random.uniform(18, 35), 1),
        "humidite_air": round(random.uniform(40, 85), 1),
        "pluie": random.choice((0.0, 0.0, 1.0)),
        "niveau_cuve_pct": random.randint(20, 100),
    }


class SimulatedPlot:
    def __init__(self, humidity_file):
        self.humidity_file = humidity_file
        self.tank = 80.0

    def set_tank(self, payload):
        try:
            value = float(payload)
        except ValueError:
            return
        if math.isfinite(value):
            self.tank = max(0.0, min(100.0, value))

    def read(self):
        values = virtual_measurement()
        del values["humidite_sol_1"], values["humidite_sol_2"]
        values["niveau_cuve_pct"] = self.tank
        try:
            humidity = float(self.humidity_file.read_text(encoding="utf-8-sig"))
        except (OSError, ValueError):
            return values
        if 0 <= humidity <= 100:
            values.update(humidite_sol_1=humidity, humidite_sol_2=humidity)
        return values


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--virtuels-seuls", action="store_true", help="Laisse noeud1 au Raspberry Pi")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    try:
        settings = Settings.from_env()
    except (OSError, ValueError) as error:
        parser.exit(2, f"{error}\n")

    sensors = {"noeud2": virtual_measurement, "noeud3": virtual_measurement}
    if args.virtuels_seuls:
        run(settings, sensors)
    else:
        humidity_file = Path(__file__).resolve().parent / os.getenv("HUMIDITY_FILE", "humidite.txt")
        plot = SimulatedPlot(humidity_file)
        run(settings, {"noeud1": plot.read, **sensors},
            pump=Pump(settings, bool), set_tank=plot.set_tank)


if __name__ == "__main__":
    main()
