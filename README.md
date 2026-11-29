# Minglezy

> Tout organiser. Sans complication.

App iPhone native (Swift 6, SwiftUI) pour les notes, les tâches et les dossiers. Local-first, synchronisée avec iCloud, sans compte, en quinze langues.

- Brief produit et technique (le point de départ) : [docs/BRIEF.md](docs/BRIEF.md)
- Décisions techniques, D1 à D181, qui priment sur le brief : [docs/DECISIONS.md](docs/DECISIONS.md)
- Fiche App Store et publication : [docs/APPSTORE.md](docs/APPSTORE.md)
- Site de la politique de confidentialité et de l'aide : [docs/SITE.md](docs/SITE.md)
- Audit avant la soumission, conservé comme historique : [docs/AUDIT.md](docs/AUDIT.md)
- Second audit, bugs et sécurité (16 et 17 novembre 2026) : [docs/AUDIT-2.md](docs/AUDIT-2.md)

## Où en est l'app

*Au 29 novembre 2026.* Le produit est **livré**. La version **1.0.1** est en production sur l'App Store, testée sur iPhone. Les jalons 0 à 8 du brief sont faits, puis les demandes de Jeff qui ont suivi (D57 et suivantes).

**Gratuit, sans limite.** Quatre onglets : Dossiers, Notes, Tâches et Recherche.
- Éditeur de notes riche (titres, listes, cases à cocher, tableaux, couleurs, liens entre notes), pièces jointes (photos, vidéos, sons, fichiers, lieux, scans, dessins, PDF annotés), étiquettes, notes épinglées, galerie.
- Tâches avec échéance, rappel, priorité sur la case, liste d'éléments, répétition, calendrier qui montre aussi les événements du Calendrier.
- Dossiers sur un niveau, suppressions récentes gardées trente jours, recherche plein texte hors ligne dans les quinze langues.
- Synchronisation iCloud par `CKSyncEngine`, avec fusion sans perte, export complet (Markdown, CSV, PDF), Siri et Raccourcis.
- Mode sombre, texte agrandi, VoiceOver.

**Minglezy Plus** (abonnement, D127 à D129 et D145) : notes verrouillées, dossiers intelligents, recherche dans les images et les PDF, plusieurs rappels, listes intelligentes de tâches, blocs de temps, répétitions personnalisées, calculs, graphiques, transcription des sons.

**Hors de la V1.** La collaboration (partage de notes et de dossiers, D113 à D118) est écrite et testée, mais fermée par l'interrupteur `Collaboration.isEnabled` (D151). L'iPad viendra dans la v2 (D130).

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
| `MinglezyCoreTests` | Base, notes, tâches, dossiers, recherche dans les quinze langues, suggestions, modèles de départ, export, liens entre notes, notes rapides (Siri), transcriptions, calculateur, graphiques, fichiers chiffrés des notes verrouillées, historique des versions, langues et ponctuation des textes |
| `MinglezySyncTests` | Fusion, file d'envoi, correspondance CloudKit, scénarios à deux appareils avec un faux iCloud, partage (fermé en V1 mais toujours testé) |
| `MinglezyEditorTests` | Éditeur de notes et mesures de fluidité |
| `MinglezyFeaturesTests` | Enregistrement automatique de l'éditeur de notes (rien n'est perdu à la fermeture, pas de fausse copie en conflit) |
| `MinglezyStoreTests` | Abonnement Minglezy Plus avec `StoreKit/Minglezy.storekit`, sans compte sandbox ; intentions Siri et Raccourcis (tests hébergés par l'app) |
| `MinglezyUITests` | Parcours de bout en bout, pièces jointes, audits d'accessibilité et d'affichage dans les quinze langues, aide et contact, captures de la fiche App Store |

Dernier inventaire automatisé documenté au 17 novembre 2026 : environ 925 tests unitaires et 250 tests d'interface. Deux tests d'interface sont instables dans la suite complète (`NotesTests.testAnyColorCanBePickedFromTheSystemPicker`, `SpacesTests.testDraggingATaskInAFolderKeepsItsPlace`), voir D148 et D152.

Arguments de lancement réservés aux tests : `-reset-data`, `-first-launch`, `-demo-data`, `-demo-english`, `-demo-no-video`, `-many-folders`, `-many-tags`, `-fake-plus`, `-fake-plus-off`, `-fake-sync`, `-fake-biometrics`, `-fake-transcriber`, `-fake-calendar`, `-force-dark`, `-demo-attachments`, `-demo-schema`, `-demo-shared`, `-demo-shared-folder`, `-show-touches` (un rond à chaque appui, pour les vidéos) et `-enable-collaboration` (décisions D41, D47, D84, D99, D114 à D118, D123, D128, D151, D152, D158, D161, D166 et D170). Ils ne sont lus que dans la configuration Debug : l'app publiée (Release) les ignore tous, et le code de démonstration n'y est même pas compilé.

Les captures de la fiche App Store se produisent avec `ScreenshotTests`, et ses deux vidéos d'aperçu avec `Scripts/record_preview.sh a|b` (voir [docs/APPSTORE.md](docs/APPSTORE.md)).

## Synchronisation iCloud

L'app se synchronise avec la base privée CloudKit de l'utilisateur, sans compte Minglezy. Pour l'essayer sur un appareil :

1. Dans Xcode, choisir ton équipe dans *Signing & Capabilities* de la cible Minglezy.
2. Vérifier que le conteneur `iCloud.com.minglezy.app` est coché (il est déclaré dans `project.yml`, à créer dans le portail Apple Developer).
3. Lancer sur deux iPhone connectés au même compte iCloud, écrire sur l'un, retrouver sur l'autre.

Sans compte iCloud, ou sur le simulateur, l'app fonctionne en local et les réglages l'expliquent. Les tests de synchronisation n'ont pas besoin d'iCloud : un faux iCloud en mémoire simule deux appareils (décisions D28 à D33).

## Publication

La version 1.0.1 est publiée sur l'App Store et a été testée sur iPhone. La fiche, l'historique de soumission et les contrôles à refaire pour une prochaine version sont dans [docs/APPSTORE.md](docs/APPSTORE.md). La politique de confidentialité (texte de référence, identique à l'écran de l'app) est dans [docs/PRIVACY.md](docs/PRIVACY.md). Elle est publiée avec la page d'aide sur [minglezy.pages.dev](https://minglezy.pages.dev), voir ci-dessous.

## Site (politique et aide)

Le dossier `site/` est un site statique, en quinze langues, qui ne contient que la politique de confidentialité et la page d'aide (l'URL d'assistance de l'App Store). Il est généré depuis les catalogues de l'app :

```sh
python3 Scripts/build_site.py --base-url https://minglezy.pages.dev   # régénère site/
python3 Scripts/check_site.py https://minglezy.pages.dev              # contrôle le site en ligne
python3 Scripts/appstore_links.py https://minglezy.pages.dev          # adresses à saisir dans App Store Connect
```

À refaire chaque fois que la politique ou l'aide change, puis republier `site/`. Détails dans [docs/SITE.md](docs/SITE.md).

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
| `Packages/MinglezyKit/Sources/MinglezyFeatures` | Écrans par domaine : NotesList, Notes, Attachments, Locking, Tasks, Spaces, Search, Suggestions, Settings (dont l'aide et le contact), Onboarding, Plus |
| `Packages/MinglezyKit/Sources/MinglezyUI` | Composants et constantes partagés |
| `Packages/MinglezyKit/Sources/MinglezyStore` | Abonnement Minglezy Plus : StoreKit 2, écran d'abonnement |
| `StoreKit/` | Produits de Minglezy Plus pour le simulateur et les tests |
| `MinglezyUITests/` | Parcours de bout en bout |
| `site/` | Site statique de la politique et de l'aide, prêt à publier |
| `Scripts/` | Génération et contrôle du site, adresses de la fiche App Store |
| `docs/` | Brief, décisions, fiche App Store, site, audit, captures de la fiche |
| `ci_scripts/` | Scripts Xcode Cloud |

## Intégration continue (Xcode Cloud)

Xcode Cloud se configure depuis Xcode (menu Integrate › Create Workflow) en connectant le dépôt GitLab. Il nécessite un compte Apple Developer. Le script `ci_scripts/ci_post_clone.sh` installe SwiftLint avant chaque build.

## Textes de l'app

Le français est la langue d'écriture : tutoiement, phrases simples, sans tirets, deux-points ni points-virgules inutiles (décision D6). L'app est traduite en quinze langues (D140 à D143), la même règle de ponctuation s'y applique, et l'anglais américain sert de repli. Les traductions sont de Claude, sans relecture par un locuteur natif.
