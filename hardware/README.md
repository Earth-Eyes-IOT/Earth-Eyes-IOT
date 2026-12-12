# Maquette d’irrigation intelligente

Responsable : Ikram Ech-charqy. Le [schéma Cirkit Designer](earth-eyes-iot-smart-irrigation.png) représente le câblage du Raspberry Pi 4B. Cirkit Designer fournit ici un schéma de câblage. La maquette Raspberry Pi ne dispose pas d’une simulation électronique exécutable dans cet outil.

![Schéma de câblage de la maquette Earth Eyes dans Cirkit Designer](earth-eyes-iot-smart-irrigation.png)

## Matériel du plan v4

| Quantité | Matériel | Fonction |
| --- | --- | --- |
| 1 | Raspberry Pi 4B, microSD 32 Go, alimentation officielle 5 V / 3 A | Acquisition, MQTT et contrôle local |
| 1 | ADS1115 | Convertit trois tensions analogiques et les transmet sur l’I²C |
| 2 | Sondes capacitives d’humidité du sol v1.2 | Mesurent l’humidité à deux endroits du bac |
| 1 | DHT22 | Mesure la température et l’humidité relative de l’air |
| 1 | YL-83, plaque et module | Mesure la mouillure de la plaque par sa sortie analogique |
| 1 | HC-SR04 | Mesure la distance entre le capteur et la surface de l’eau |
| 1 | Relais 5 V à un canal avec entrée compatible 3,3 V | Ferme le circuit de puissance via COM et NO |
| 1 | Mini-pompe submersible **5 V**, alimentation séparée 5 V / 2 A et tuyau silicone | Irrigue le bac |
| 1 lot | LED verte, LED rouge, deux résistances 220 Ω, buzzer actif, BC547, résistance 1 kΩ, diode de roue libre | Indication et alarme locale |
| 1 lot | Résistances 1 kΩ et 2 kΩ pour Echo, 10 kΩ pour DHT22 si nécessaire, plaque d’essai, fils, boîtier | Adaptation électrique et montage |
| 1 lot | Bac, cuve, plantes, routeur Wi-Fi 2,4 GHz, PC et téléphone Android | Intégration et démonstration |

Les modules BH1750 et BMP280 sont optionnels. Le script n’en dépend pas.

## Montage physique en groupe

1. Comparer les composants réels avec le [plan v4](../docs/Plan-projet-IoT-v4.pdf), le [tableau de câblage](wiring.md) et la tension inscrite sur la pompe.
2. Hors tension, câbler les masses, les rails et les capteurs. Contrôler les liaisons, l’alimentation ADC, le diviseur Echo et l’entrée du relais au multimètre.
3. Mettre sous tension le Pi et les capteurs avec la pompe débranchée. Activer I²C, vérifier l’adresse de l’ADS1115 et [étalonner les capteurs](calibration.md).
4. Tester les mesures MQTT, les LED et le buzzer. Vérifier la polarité du relais ainsi que son état au démarrage, à l’arrêt du programme et après perte réseau. Tester d’abord les contacts du relais sans charge.
5. Fixer les capteurs et protéger l’électronique de l’eau. Brancher l’alimentation séparée de la pompe après la validation électrique. Vérifier l’arrêt à cuve basse, l’absence d’écho et le retour au mode normal.

Le montage, l’étalonnage et la validation électrique restent à réaliser en groupe. Le [script Raspberry Pi](../iot/raspberry_pi.py) est préparé pour ces essais. Il laisse GPIO17 libre par défaut. La [procédure de lancement](../iot/README.md#raspberry-pi) décrit l’activation explicite du relais.
