# Minglezy

> Tout organiser. Sans complication.

App iPhone native (Swift 6, SwiftUI) pour les notes, idées, projets, tâches et documents. Local-first, synchronisée avec iCloud.

- Brief produit et technique : [docs/BRIEF.md](docs/BRIEF.md)
- Décisions techniques : [docs/DECISIONS.md](docs/DECISIONS.md)

## Prérequis

- macOS avec **Xcode 26** ou plus récent (iOS 26 minimum, Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) et [SwiftLint](https://github.com/realm/SwiftLint) :

  ```sh
  brew install xcodegen swiftlint
  ```

## Lancer l'app

```sh
open Minglezy.xcodeproj
```

Choisir le schéma **Minglezy** et un simulateur iPhone, puis ⌘R.

Le projet Xcode est généré depuis `project.yml`. Après avoir ajouté un fichier dans le dossier `Minglezy/` ou modifié `project.yml` :

```sh
xcodegen generate
```

Les fichiers ajoutés dans `Packages/MinglezyKit` sont pris en compte automatiquement.

## Tests

Tests unitaires (Swift Testing), tests hébergés par l'app (achats StoreKit) et tests d'interface (XCUITest) :

```sh
xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Dans Xcode : ⌘U. Les tests du package seuls se lancent aussi depuis `Packages/MinglezyKit` avec le schéma `MinglezyKit-Package`.

> Ne pas placer le DerivedData dans `~/Documents` (option `-derivedDataPath`) : le simulateur n'a pas le droit d'y lire les tests unitaires.

Les tests d'interface lancent l'app avec `-reset-data`, qui repart d'une base vide, sans iCloud et sans bienvenue. Leurs captures d'écran sont jointes au résultat de test (`-resultBundlePath`).

| Cible de tests | Contenu |
|---|---|
| `MinglezyCoreTests` | Base, notes, tâches, dossiers, recherche, suggestions, modèles de départ, export, liens entre notes, notes rapides (Siri), transcriptions, calculateur, graphiques, fichiers chiffrés des notes verrouillées, historique des versions |
| `MinglezySyncTests` | Fusion, file d'envoi, correspondance CloudKit, scénarios à deux appareils avec un faux iCloud |
| `MinglezyEditorTests` | Éditeur de notes et mesures de fluidité |
| `MinglezyFeaturesTests` | Enregistrement automatique de l'éditeur de notes (rien n'est perdu à la fermeture, pas de fausse copie en conflit) |
| `MinglezyStoreTests` | Abonnement Minglezy Plus avec `StoreKit/Minglezy.storekit`, sans compte sandbox ; intentions Siri et Raccourcis (tests hébergés par l'app) |
| `MinglezyUITests` | Parcours de bout en bout, pièces jointes, audits d'accessibilité, captures de la fiche App Store |

Arguments de lancement réservés aux tests : `-reset-data`, `-first-launch`, `-demo-data`, `-fake-plus`, `-fake-plus-off`, `-demo-attachments`, `-demo-shared`, `-demo-shared-folder`, `-fake-biometrics`, `-fake-transcriber`, `-fake-calendar` (décisions D41, D84, D99, D114 à D118, D123 et D128). Ils ne sont lus que dans la configuration Debug : l'app publiée (Release) les ignore tous (décision D47).

Les captures de la fiche App Store se produisent avec `ScreenshotTests` (voir [docs/APPSTORE.md](docs/APPSTORE.md)).

## Synchronisation iCloud

L'app se synchronise avec la base privée CloudKit de l'utilisateur, sans compte Minglezy. Pour l'essayer sur un appareil :

1. Dans Xcode, choisir ton équipe dans *Signing & Capabilities* de la cible Minglezy.
2. Vérifier que le conteneur `iCloud.com.minglezy.app` est coché (il est déclaré dans `project.yml`, à créer dans le portail Apple Developer).
3. Lancer sur deux iPhone connectés au même compte iCloud, écrire sur l'un, retrouver sur l'autre.

Sans compte iCloud, ou sur le simulateur, l'app fonctionne en local et les réglages l'expliquent. Les tests de synchronisation n'ont pas besoin d'iCloud : un faux iCloud en mémoire simule deux appareils (décisions D28 à D33).

## Publication

La fiche App Store, la liste de ce qui demande un compte Apple Developer et le passage en TestFlight sont dans [docs/APPSTORE.md](docs/APPSTORE.md). Le brouillon de politique de confidentialité est dans [docs/PRIVACY.md](docs/PRIVACY.md).

## Qualité du code

- SwiftLint tourne à chaque build (règles dans `.swiftlint.yml`), ou à la main avec `swiftlint lint`.
- Formatage : `xcrun swift-format format -i -r Minglezy Packages/MinglezyKit/Sources Packages/MinglezyKit/Tests`

## Organisation

| Dossier | Rôle |
|---|---|
| `Minglezy/` | Cible app : point d'entrée, onglets, ressources |
| `Packages/MinglezyKit/Sources/MinglezyCore` | Modèles, base GRDB, migrations, requêtes, recherche FTS5, suggestions, export |
| `Packages/MinglezyKit/Sources/MinglezySync` | Synchronisation iCloud : fusion, file d'envoi, moteur `CKSyncEngine` |
| `Packages/MinglezyKit/Sources/MinglezyEditor` | Éditeur de notes TextKit 2 (jalon 1) |
| `Packages/MinglezyKit/Sources/MinglezyFeatures` | Écrans par domaine : NotesList, Notes, Tasks, Spaces, Search, Settings, Onboarding, Plus |
| `Packages/MinglezyKit/Sources/MinglezyUI` | Composants et constantes partagés |
| `Packages/MinglezyKit/Sources/MinglezyStore` | Abonnement Minglezy Plus : StoreKit 2, écran d'abonnement |
| `StoreKit/` | Produits de Minglezy Plus pour le simulateur et les tests |
| `MinglezyUITests/` | Parcours de bout en bout |
| `ci_scripts/` | Scripts Xcode Cloud |

## Intégration continue (Xcode Cloud)

Xcode Cloud se configure depuis Xcode (menu Integrate › Create Workflow) en connectant le dépôt GitLab. Il nécessite un compte Apple Developer. Le script `ci_scripts/ci_post_clone.sh` installe SwiftLint avant chaque build.

## Textes de l'app

Tous les textes visibles par l'utilisateur sont en français naturel, sans tirets, deux-points ni points-virgules inutiles (décision D6).
