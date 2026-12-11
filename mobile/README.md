# Application mobile – Earth-Eyes IoT

Application Flutter (Android) de la parcelle connectée.

## Fonctionnalités

| Écran | État |
|---|---|
| Capteurs en direct (3 nœuds, en ligne / hors ligne) | ✅ |
| Irrigation : pompe, mode automatique, seuils, niveau de la cuve | ✅ |
| Historique (graphiques sur 1 h, 24 h, 7 j) : toucher la carte d'un nœud | ✅ |
| Prévisions : irrigation (modèle 1), risque de maladies (modèle 2), anomalies (modèle 3) | ✅ |
| Notifications push (Firebase) | à faire |
| Assistant : chat avec l'agent IA, outils utilisés, confirmation avant de démarrer la pompe | ✅ |

## Installation

Prérequis : [Flutter](https://docs.flutter.dev/get-started/install) 3.22 ou plus récent, Android Studio ou un téléphone Android.

Tests : `flutter test` (depuis le dossier `mobile`).

Le dépôt contient seulement le code (`lib/`, `pubspec.yaml`). Les dossiers de plateforme se génèrent une seule fois :

```bash
cd mobile
flutter create . --platforms=android --org ma.eartheyes --project-name earth_eyes_iot
flutter pub get
flutter run
```

Ensuite, dans `android/app/src/main/AndroidManifest.xml`, ajouter :

- avant la balise `<application>` : `<uses-permission android:name="android.permission.INTERNET"/>`
- dans la balise `<application ...>` : `android:usesCleartextTraffic="true"` (le serveur de la maquette est en HTTP)

## Données simulées ou vrai serveur

Dans `lib/config.dart` :

- `donneesSimulees = true` : l'application fonctionne seule, avec des mesures simulées (le sol sèche, la pompe l'humidifie, la cuve se vide).
- `donneesSimulees = false` : l'application se connecte au serveur FastAPI. Mettre l'adresse IP du PC serveur dans `apiBaseUrl` et `wsUrl`.

Les endpoints et le format des mesures suivent `docs/contrats.md`.

## Structure

```
lib/
├── main.dart                  Point d'entrée, thème
├── config.dart                Adresse du serveur, mode simulation
├── models/                    Mesure, réglages d'irrigation
├── services/                  ApiService (interface), version simulée, version HTTP/WebSocket
├── screens/                   Écrans
└── widgets/                   Composants réutilisables
```

## Générer l'APK

```bash
flutter build apk --release
```

Le fichier se trouve dans `build/app/outputs/flutter-apk/app-release.apk`.
