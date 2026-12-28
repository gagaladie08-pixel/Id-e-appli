# 📱 Sonothèque — application mobile native (Flutter)

Version **native Android / iOS** de Sonothèque : elle scanne **toute seule** la bibliothèque
musicale de l'appareil (aucun choix fichier par fichier), écarte les sons de moins de **1 min 30**,
lit leurs métadonnées **telles quelles** (tags communs + balises brutes) et les partage en
**PDF, CSV, Excel, JSON ou TXT**.

Tout est local : aucun fichier audio n'est envoyé sur un serveur, seules les métadonnées sont
conservées (SharedPreferences + pochettes copiées dans le dossier de l'application).

---

## ✨ Fonctionnalités

- **Scan automatique** de la bibliothèque musicale au lancement (MediaStore sur Android,
  bibliothèque Musique sur iOS) : l'utilisateur n'a rien à sélectionner, il autorise simplement
  l'accès à sa musique une fois
- **Filtre de durée : les fichiers de moins de 1 min 30 sont exclus** (jingles, sons courts,
  notifications) — le nombre de titres ignorés est affiché après chaque scan
- Scan incrémental : les nouveaux fichiers apparaissent au prochain lancement, les pistes déjà
  connues sont mises à jour, et une piste retirée à la main ne revient pas
- Ajout manuel possible en complément (sélecteur natif) pour les fichiers non indexés
  (MP3, FLAC, M4A, OGG, OPUS, WAV, AIFF, APE…)
- Lecture des tags **100 % Dart** via [`audio_metadata_reader`](https://pub.dev/packages/audio_metadata_reader)
  (ID3v1/v2, Vorbis comments, ilst iTunes, RIFF, APEv2) → aucune dépendance native
- Métadonnées : titre, artiste, artiste album, album, piste/disque, année, genre, compositeur,
  ISRC, durée, débit, échantillonnage + **balises brutes** (TIT2, TPE1, TITLE, ©nam…)
- Pochettes extraites et sauvegardées localement
- Recherche instantanée, statistiques (pistes, durée, taille)
- Exports PDF / CSV / Excel (2 feuilles) / JSON / TXT, avec **partage natif** (WhatsApp, mail…)
- Bouton **Enregistrer** : le fichier exporté arrive dans **`Téléchargements/Sonotheque/`** du
  téléphone (visible dans l'application Fichiers), sur iOS dans le dossier `Sonothèque` de
  l'app Fichiers (`UIFileSharingEnabled`)
- Thème sombre Material 3, interface en français

## 🚀 Lancer le projet

Prérequis : [Flutter SDK](https://docs.flutter.dev/get-started/install) ≥ 3.24 (stable).

```bash
cd mobile

# 1) Générer les dossiers natifs (android/ et ios/) — une seule fois
flutter create --org com.sonotheque --project-name sonotheque --platforms=android,ios .
#    (si « flutter create » signale des fichiers existants, c'est normal : ils sont conservés)

# 2) Dépendances
flutter pub get

# 3) Lancer sur un appareil branché ou un émulateur
flutter run
```

> Le dépôt ne contient volontairement **pas** les dossiers `android/` et `ios/` :
> ils sont générés par `flutter create` (en local ou automatiquement par la CI),
> ce qui évite de versionner des fichiers de build dépendants de la version de Flutter.

## 🤖 APK prêt à installer (GitHub Actions)

Le workflow [`.github/workflows/flutter.yml`](../.github/workflows/flutter.yml) construit
automatiquement, à chaque push :

| Artefact | Usage |
| --- | --- |
| `sonotheque-apk` | `app-release.apk` — à installer directement sur un téléphone Android |
| `sonotheque-aab` | `app-release.aab` — pour le Play Store |
| `sonotheque-ios-unsigned` | `Runner.app` (build macOS, non signé) |

Pour récupérer l'APK :

1. Ouvrir <https://github.com/gagaladie08-pixel/Id-e-appli/actions>
2. Cliquer sur la dernière exécution **« Flutter — APK & AAB »** (cercle vert)
3. En bas de la page, section **Artifacts** → télécharger **`sonotheque-apk`**
4. Dézipper : vous obtenez `app-release.apk`
5. Sur le téléphone Android, ouvrir le fichier et autoriser l'installation
   (« Installer des applications inconnues » pour le navigateur / gestionnaire de fichiers)

L'APK est signé avec la clé de debug : parfait pour installer et tester,
mais il faut une **clé de signature** pour publier sur le Play Store (voir plus bas).

> Le workflow tourne à chaque push touchant `mobile/`. On peut aussi le lancer à la main
> depuis l'onglet Actions (**Run workflow**).

## 🏬 Préparer la publication sur les stores

### Android (Play Store)

1. Créer une clé de signature :
   ```bash
   keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA \
     -keysize 2048 -validity 10000 -alias upload
   ```
2. Créer `mobile/android/key.properties` (à **ne pas** versionner) :
   ```properties
   storePassword=***
   keyPassword=***
   keyAlias=upload
   storeFile=/chemin/vers/upload-keystore.jks
   ```
3. Ajouter dans `mobile/android/app/build.gradle.kts` :
   ```kotlin
   val keystoreProperties = java.util.Properties()
   rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use {
       keystoreProperties.load(it)
   }

   android {
       signingConfigs {
           create("release") {
               keyAlias = keystoreProperties["keyAlias"] as String?
               keyPassword = keystoreProperties["keyPassword"] as String?
               storeFile = keystoreProperties["storeFile"]?.let { file(it) }
               storePassword = keystoreProperties["storePassword"] as String?
           }
       }
       buildTypes {
           getByName("release") { signingConfig = signingConfigs.getByName("release") }
       }
   }
   ```
4. Construire l'App Bundle signé : `flutter build appbundle --release`
   → `build/app/outputs/bundle/release/app-release.aab`
5. Téléverser l'AAB dans la **Play Console** (compte développeur requis, 25 $ une fois).

> Sans clé de signature, `flutter build apk --release` produit un APK signé avec la clé de
> debug : il s'installe très bien pour tester, mais **pas** pour publier sur le Play Store.

### iOS (App Store)

Nécessite un Mac + Xcode + un compte Apple Developer (99 $/an) :
`flutter build ipa --release` après avoir configuré la signature dans Xcode
(`ios/Runner.xcworkspace`), puis envoi via Transporter / Xcode Organizer.

## 🧰 Dépendances principales

| Paquet | Rôle |
| --- | --- |
| `audio_metadata_reader` | lecture des tags (pur Dart, aucun code natif) |
| `on_audio_query` | scan automatique de la bibliothèque musicale (MediaStore / MPMediaQuery) |
| `file_selector` | sélecteur de fichiers natif, pour l'ajout manuel (paquet officiel Flutter) |
| `share_plus` | feuille de partage Android / iOS |
| `pdf` | génération des PDF |
| `excel` | génération des classeurs `.xlsx` |
| `path_provider` | dossiers temporaires / documents |
| `shared_preferences` | sauvegarde locale de la bibliothèque |

## 🧱 Structure

```
mobile/
├── lib/
│   ├── main.dart                    # point d'entrée
│   ├── theme.dart                   # thème sombre Material 3
│   ├── models/track.dart            # modèle + sérialisation JSON
│   ├── services/
│   │   ├── metadata_service.dart    # lecture des tags (isolate) + pochettes
│   │   ├── storage_service.dart     # persistance locale
│   │   └── export_service.dart      # PDF / CSV / Excel / JSON / TXT + partage
│   ├── screens/
│   │   ├── library_screen.dart      # bibliothèque, recherche, import
│   │   └── track_detail_screen.dart # fiche piste + balises brutes
│   ├── widgets/
│   │   ├── track_tile.dart
│   │   └── export_sheet.dart
│   └── utils/formatters.dart
├── test/formatters_test.dart
└── pubspec.yaml
```

## 🧪 Tests

```bash
cd mobile && flutter test
```
