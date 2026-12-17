# Application mobile – Earth-Eyes IoT

Application Flutter (Android) de la parcelle connectée.

## Fonctionnalités

| Écran | État |
|---|---|
| Connexion obligatoire : e-mail et mot de passe, ou compte Google (Firebase Authentication) | ✅ |
| Déverrouillage par empreinte (ou code du téléphone), activable dans les Réglages | ✅ |
| Ma parcelle : nom, culture, type de sol, surfaces, position GPS (carte à toucher, adresse trouvée automatiquement) | ✅ |
| Accueil : carte de la parcelle avec l'adresse et un bouton Itinéraire (OpenStreetMap, sans clé) | ✅ |
| Bandeau « Données d'exemple » bien visible en mode simulation | ✅ |
| Aide « Comment ça marche ? » (icône ?) et explication de chaque valeur en la touchant | ✅ |
| Capteurs en direct (3 nœuds, en ligne / hors ligne) | ✅ |
| Irrigation : pompe, mode automatique, seuils, niveau de la cuve | ✅ |
| Historique (graphiques sur 1 h, 24 h, 7 j) : toucher la carte d'un nœud | ✅ |
| Prévisions : irrigation (modèle 1), comparaison capteur / SMAP, risque de maladies (modèle 2), anomalies (modèle 3), rendement estimé | ✅ |
| Réglages : mode simulation et adresse du serveur modifiables dans l'application (icône ⚙ du tableau de bord) | ✅ |
| Notifications : push Firebase (application fermée) + alertes locales (cuve, sol sec, risque, anomalies, nœud hors ligne) | ✅ |
| Assistant : chat avec l'agent IA, outils utilisés, confirmation avant de démarrer la pompe | ✅ |
| Assistant : photo d'une feuille (diagnostic des maladies) et messages vocaux | ✅ |

## Identité visuelle

- Thème clair par défaut (vert olive, brun pour le sol, bleu pour l'eau), définis dans `lib/theme.dart`.
- Police **Figtree** intégrée à l'application (`assets/fonts/`, licence SIL Open Font License).
- Icône personnalisée (feuille et signal) : `android/app/src/main/res/mipmap-*`, icône adaptative
  dans `mipmap-anydpi-v26`, icône de notification monochrome dans `drawable-*`.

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

## Connexion (Firebase Authentication)

À faire une seule fois dans la [console Firebase](https://console.firebase.google.com/), projet `earth-eyes-iot` :

1. **Authentication** → **Commencer** → onglet **Mode de connexion** : activer **Adresse e-mail/Mot de passe**
   et **Google**.
2. Récupérer l'empreinte SHA-1 du PC qui compile l'application :
   ```powershell
   cd mobile\android
   .\gradlew signingReport
   ```
   Copier la ligne `SHA1` de la variante `debug`.
3. **Paramètres du projet** → application Android → **Ajouter une empreinte** → coller la SHA-1.
4. Retélécharger `google-services.json` et remplacer `android/app/google-services.json`.

Chaque PC qui compile l'application doit ajouter sa propre SHA-1, sinon la connexion Google échoue
(la connexion par e-mail fonctionne quand même).

Le serveur reçoit le jeton de l'utilisateur dans l'en-tête `Authorization` (voir `docs/contrats.md`, section 9).

## Notifications (Firebase)

Les notifications ne fonctionnent que sur Android (pas dans Chrome).

1. Sur https://console.firebase.google.com, ouvrir le projet Firebase de l'équipe.
2. Télécharger `google-services.json` (Paramètres du projet → Vos applications → application Android
   `ma.eartheyes.earth_eyes_iot`) et le placer dans `mobile/android/app/`.
3. `flutter pub get` puis `flutter run` sur un téléphone ou un émulateur Android.

L'application s'abonne au sujet `alertes-p1`. Pour tester sans serveur : console Firebase → Messaging →
« Nouvelle campagne » → Notification → cible « Sujet » `alertes-p1`.

Les alertes locales (cuve presque vide, sol très sec, risque élevé, anomalie critique, nœud hors ligne)
fonctionnent même sans Firebase, y compris en mode simulation.

## Données simulées ou vrai serveur

Dans l'application : tableau de bord → icône ⚙ **Réglages**.

- **Données simulées** activées : l'application fonctionne seule (le sol sèche, la pompe l'humidifie, la cuve se vide).
- **Données simulées** désactivées : l'application se connecte au serveur FastAPI. Saisir l'adresse du PC serveur
  (par exemple `http://192.168.1.20:8000`), utiliser **Tester la connexion**, puis **Enregistrer et reconnecter**.

Les réglages sont conservés sur le téléphone. Valeurs par défaut dans `lib/config.dart`.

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
