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

Tests unitaires (Swift Testing) et tests d'interface (XCUITest) :

```sh
xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Dans Xcode : ⌘U. Les tests du package seuls se lancent aussi depuis `Packages/MinglezyKit` avec le schéma `MinglezyKit-Package`.

> Ne pas placer le DerivedData dans `~/Documents` (option `-derivedDataPath`) : le simulateur n'a pas le droit d'y lire les tests unitaires.

Les tests d'interface lancent l'app avec `-reset-data`, qui repart d'une base vide. Leurs captures d'écran sont jointes au résultat de test (`-resultBundlePath`).

## Qualité du code

- SwiftLint tourne à chaque build (règles dans `.swiftlint.yml`), ou à la main avec `swiftlint lint`.
- Formatage : `xcrun swift-format format -i -r Minglezy Packages/MinglezyKit/Sources Packages/MinglezyKit/Tests`

## Organisation

| Dossier | Rôle |
|---|---|
| `Minglezy/` | Cible app : point d'entrée, onglets, ressources |
| `Packages/MinglezyKit/Sources/MinglezyCore` | Modèles, base GRDB, migrations, requêtes, recherche plein texte FTS5 |
| `Packages/MinglezyKit/Sources/MinglezySync` | Synchronisation CloudKit (jalon 5) |
| `Packages/MinglezyKit/Sources/MinglezyEditor` | Éditeur de notes TextKit 2 (jalon 1) |
| `Packages/MinglezyKit/Sources/MinglezyFeatures` | Écrans par domaine : Home, Tasks, Spaces, Search |
| `Packages/MinglezyKit/Sources/MinglezyUI` | Composants et constantes partagés |
| `MinglezyUITests/` | Parcours de bout en bout |
| `ci_scripts/` | Scripts Xcode Cloud |

## Intégration continue (Xcode Cloud)

Xcode Cloud se configure depuis Xcode (menu Integrate › Create Workflow) en connectant le dépôt GitLab. Il nécessite un compte Apple Developer. Le script `ci_scripts/ci_post_clone.sh` installe SwiftLint avant chaque build.

## Textes de l'app

Tous les textes visibles par l'utilisateur sont en français naturel, sans tirets, deux-points ni points-virgules inutiles (décision D6).
