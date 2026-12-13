# Brochage de la maquette Raspberry Pi 4B

Les numéros GPIO suivent la convention BCM du [plan v4, section 4](../docs/Plan-projet-IoT-v4.pdf). Les numéros physiques correspondent au connecteur à 40 broches.

| Composant / signal | GPIO BCM | Broche physique | Connexion |
| --- | --- | --- | --- |
| Rail 3,3 V | — | 1 | VDD ADS1115, VCC des deux sondes, du YL-83 et du DHT22 |
| Rail 5 V logique | — | 2 | HC-SR04, VCC du module relais et buzzer 5 V si confirmé |
| Masse logique | — | 6 | Masses des capteurs, ADC, relais logique et transistor, cathodes des LED, pied du diviseur |
| ADS1115 SDA | 2 | 3 | SDA du bus I²C |
| ADS1115 SCL | 3 | 5 | SCL du bus I²C |
| ADS1115 ADDR | — | — | GND si le module ne laisse pas l’adresse à 0x48 par défaut |
| Humidité sol 1, sortie analogique | — | — | Entrée A0 de l’ADS1115 |
| Humidité sol 2, sortie analogique | — | — | Entrée A1 de l’ADS1115 |
| YL-83 AO | — | — | Entrée A2 de l’ADS1115. Plaque branchée sur le module YL-83 |
| DHT22 DATA | 4 | 7 | Rappel 10 kΩ vers 3,3 V si absent du module |
| HC-SR04 TRIG | 23 | 16 | Entrée TRIG |
| HC-SR04 ECHO | 24 | 18 | ECHO → 1 kΩ → prise GPIO24 → 2 kΩ → GND |
| Relais IN | 17 | 11 | Entrée du module, à valider à 3,3 V |
| Buzzer | 27 | 13 | GPIO → 1 kΩ → base du BC547, émetteur à GND, collecteur sur buzzer −, buzzer + sur alimentation adaptée |
| LED verte | 22 | 15 | GPIO → 220 Ω → anode, cathode à GND |
| LED rouge | 5 | 29 | GPIO → 220 Ω → anode, cathode à GND |
| Pompe du plan, 5 V | — | — | +5 V de l’alimentation pompe → COM, NO → pompe +, pompe − → retour de son alimentation |

## Écarts à corriger ou à vérifier avant le montage

- Le schéma Cirkit emploie un symbole de pompe et d’alimentation **12 V**. Le plan v4 prescrit une pompe **5 V** et une alimentation séparée 5 V / 2 A. Vérifier l’étiquette des composants avant câblage et reporter les références retenues dans le schéma.
- Dans le fichier source Cirkit, VDD et GND de l’ADS1115 rejoignent deux segments de rails distincts des segments alimentés par le Pi. Relier VDD et GND aux rails correspondants et contrôler leur continuité. L’adresse attendue est 0x48.
- Le relais Cirkit est déclaré actif à l’état haut. Mesurer la polarité du module réel et son état lorsque GPIO17 est flottant. Vérifier que son entrée ne renvoie pas 5 V vers le Pi. Prévoir une interface compatible 3,3 V et une polarisation de repos qui maintient le relais ouvert.
- Les GPIO tolèrent 3,3 V. Le diviseur 1 kΩ / 2 kΩ du plan fournit environ 3,33 V pour un Echo nominal de 5 V. Mesurer le maximum réel avant connexion. Si la marge est insuffisante, utiliser un diviseur offrant une marge sous 3,3 V ou un adaptateur de niveau validé. Mesurer également les sorties analogiques. Elles doivent rester entre GND et VDD de l’ADS1115 lorsque celui-ci est alimenté à 3,3 V.
- Placer la diode de roue libre en parallèle de la pompe DC, cathode vers le positif commuté et anode vers le retour de son alimentation. Dimensionner le relais et la diode pour le courant de démarrage. Garder la pompe sur son alimentation séparée. Éloigner l’eau des alimentations et des connexions.

Références électriques. [Documentation GPIO Raspberry Pi](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html) · [Fiche ADS1115 Texas Instruments](https://www.ti.com/lit/ds/symlink/ads1115.pdf)
