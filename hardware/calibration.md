# Fiche d’étalonnage

À compléter lors des essais de groupe, pompe débranchée. Noter la date, le composant, les relevés bruts et les conditions de mesure. Chaque borne doit provenir d’une mesure réelle.

## Sondes de sol et YL-83

1. Dans Raspberry Pi OS, activer I²C avec `sudo raspi-config`. Avec le bus câblé et alimenté, vérifier `i2cdetect -y 1` et l’adresse `48`.
2. Relever les tensions entre chaque sortie analogique et GND au multimètre. Pour chaque sonde de sol, prendre plusieurs lectures stables dans le substrat sec, puis dans le même substrat saturé à profondeur identique. Utiliser la médiane de chaque série.
3. Relever A2 avec la plaque YL-83 sèche puis uniformément mouillée. Sécher la plaque et refaire une mesure sèche. L’indicateur transmis va de 0 à 1 et représente la mouillure.
4. Renseigner les six variables du tableau dans `iot/.env`. Les tensions restent entre 0 et 3,3 V. Chaque paire doit être distincte. La formule `(V − Vsec) / (Vmouillé − Vsec)` est bornée entre 0 et 1. Le résultat est multiplié par 100 pour les sondes de sol.

| Canal | Variable borne sèche | Variable borne humide |
| --- | --- | --- |
| A0, sol 1 | `SOIL_1_DRY_V` | `SOIL_1_WET_V` |
| A1, sol 2 | `SOIL_2_DRY_V` | `SOIL_2_WET_V` |
| A2, pluie | `RAIN_DRY_V` | `RAIN_WET_V` |

Comparer le DHT22 à un thermo-hygromètre stabilisé. Relever la température en °C et l’humidité relative en % à plusieurs instants espacés d’au moins 2,5 s.

## Cuve

1. Fixer le HC-SR04 perpendiculairement à la surface. Choisir un niveau haut qui laisse au moins 2 cm entre l’eau et le capteur. Définir le niveau bas utile de façon à conserver une réserve avant que la pompe puisse aspirer de l’air.
2. Mesurer en centimètres la distance pour ces deux niveaux, puis saisir `TANK_EMPTY_CM` et `TANK_FULL_CM` dans `iot/.env`. La cuve pleine correspond à la distance la plus courte.
3. Tester à plusieurs hauteurs dont le voisinage de 5 %. Le calcul utilise `100 × (distance_vide − distance_lue) / (distance_vide − distance_pleine)`, entre 0 et 100. Pour une cuve de section variable, ce résultat décrit un pourcentage de hauteur utile.
4. Comparer la distance calculée aux mesures à la règle. Obstruer ou débrancher le capteur pour vérifier que la mesure disparaît et que la pompe reste à l’arrêt. Observer la LED rouge et le buzzer. Vérifier enfin les bascules à 25 % et 35 % d’humidité moyenne en mode dégradé, puis ajuster les seuils avec le groupe.

| Grandeur | Borne basse | Borne haute | Mesures intermédiaires / écart |
| --- | --- | --- | --- |
| Sol 1 (V) | À relever | À relever | À relever |
| Sol 2 (V) | À relever | À relever | À relever |
| Pluie (V) | À relever | À relever | À relever |
| Cuve (cm) | À relever | À relever | À relever |
| Air (°C / % HR) | À comparer | À comparer | À relever |
