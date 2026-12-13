"""Nœud physique : ADS1115, DHT22, HC-SR04 et sorties GPIO du plan v4."""
import argparse
import logging
import math
import os
import time
from contextlib import ExitStack
from threading import Event

from node_runtime import LOG, Pump, Settings, run


def calibration(first, second, lower, upper, ascending=False):
    values = tuple(float(os.environ[key]) if key in os.environ else math.nan
                   for key in (first, second))
    if (not all(lower <= value <= upper for value in values)
            or values[0] == values[1] or (ascending and values[0] > values[1])):
        raise ValueError(f"À étalonner : {first} et {second} (voir hardware/calibration.md)")
    return values


def fraction(value, zero, full):
    return max(0.0, min(1.0, (value - zero) / (full - zero)))


class Ultrasonic:
    def __init__(self, trigger, echo):
        self.trigger = trigger
        self.echo = echo
        self.finished = Event()
        self.start = self.duration = None
        echo.when_activated = self.rising
        echo.when_deactivated = self.falling

    def rising(self):
        self.start = time.monotonic()

    def falling(self):
        if self.start is not None:
            self.duration = time.monotonic() - self.start
            self.finished.set()

    def distance_cm(self):
        if self.echo.is_active:
            return None
        self.start = self.duration = None
        self.finished.clear()
        self.trigger.on()
        time.sleep(0.00001)
        self.trigger.off()
        if self.finished.wait(0.035) and self.duration is not None:
            distance = self.duration * 17150
            if 2 <= distance <= 400:
                return distance
        return None


class Sensors:
    def __init__(self, analog_channels, climate, ultrasonic, voltage_ranges, tank_range):
        self.analog_channels = analog_channels
        self.climate = climate
        self.ultrasonic = ultrasonic
        self.voltage_ranges = voltage_ranges
        self.tank_range = tank_range
        self.next_climate = 0.0
        self.climate_fields = {}

    def read(self):
        data = {}
        distance = self.ultrasonic.distance_cm()
        if distance is not None:
            full, empty = self.tank_range
            # Une distance nettement hors de la géométrie étalonnée est un défaut d'écho.
            if full - 2 <= distance <= empty + 2:
                data["niveau_cuve_pct"] = round(100 * fraction(distance, empty, full), 1)

        for key, channel, limits in zip(
            ("humidite_sol_1", "humidite_sol_2", "pluie"),
            self.analog_channels, self.voltage_ranges,
        ):
            try:
                voltage = channel.voltage
            except (RuntimeError, OSError):
                continue
            if math.isfinite(voltage) and 0 <= voltage <= 3.3:
                scale = 1 if key == "pluie" else 100
                data[key] = round(scale * fraction(voltage, *limits), 2)

        now = time.monotonic()
        if now >= self.next_climate:
            self.next_climate = now + 2.5
            try:
                self.climate_fields = {"temperature_air": self.climate.temperature,
                                       "humidite_air": self.climate.humidity}
            except (RuntimeError, OSError):
                self.climate_fields = {}
        return {**data, **self.climate_fields}


def run_hardware(settings, enable_relay):
    import adafruit_dht
    import board
    from adafruit_ads1x15.ads1115 import ADS1115
    from adafruit_ads1x15.ads1x15 import Pin
    from adafruit_ads1x15.analog_in import AnalogIn
    from gpiozero import DigitalInputDevice, OutputDevice

    voltage_ranges = [calibration(f"{key}_DRY_V", f"{key}_WET_V", 0, 3.3)
                      for key in ("SOIL_1", "SOIL_2", "RAIN")]
    tank_range = calibration("TANK_FULL_CM", "TANK_EMPTY_CM", 2, 400, ascending=True)
    polarity = os.getenv("RELAY_ACTIVE_LOW", "").lower()
    if enable_relay and polarity not in ("true", "false"):
        raise ValueError("Vérifier la polarité du module et renseigner RELAY_ACTIVE_LOW=true ou false")

    with ExitStack() as stack:
        relay = None
        if enable_relay:
            relay = stack.enter_context(OutputDevice(17, active_high=polarity == "false",
                                                     initial_value=False))
            stack.callback(relay.off)
        else:
            LOG.info("Sortie relais désactivée. GPIO17 reste libre.")

        green = stack.enter_context(OutputDevice(22, initial_value=False))
        red = stack.enter_context(OutputDevice(5, initial_value=False))
        buzzer = stack.enter_context(OutputDevice(27, initial_value=False))

        def signal_alarm(alarm):
            green.value = not alarm
            red.value = alarm
            buzzer.value = alarm

        def set_pump(active):
            if relay is None:
                return False
            relay.value = active
            return active

        bus = board.I2C()
        stack.callback(bus.deinit)
        adc = ADS1115(bus, address=0x48, gain=1)
        channels = [AnalogIn(adc, pin) for pin in (Pin.A0, Pin.A1, Pin.A2)]
        climate = adafruit_dht.DHT22(board.D4, use_pulseio=False)
        stack.callback(climate.exit)
        trigger = stack.enter_context(OutputDevice(23, initial_value=False))
        echo = stack.enter_context(DigitalInputDevice(24, pull_up=False))
        sensors = Sensors(channels, climate, Ultrasonic(trigger, echo), voltage_ranges, tank_range)
        run(settings, {"noeud1": sensors.read}, pump=Pump(settings, set_pump),
            signal_tank_alarm=signal_alarm)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--activer-relais", action="store_true",
                        help="Pilote le relais après la validation électrique en groupe")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    try:
        run_hardware(Settings.from_env(), args.activer_relais)
    except (ModuleNotFoundError, OSError, ValueError) as error:
        parser.exit(2, f"{error}\n")


if __name__ == "__main__":
    main()
