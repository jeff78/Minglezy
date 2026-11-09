# Fiche App Store et passage en TestFlight

Textes à copier dans App Store Connect, écrits au tutoiement comme l'app (décision D6). Les longueurs respectent les limites d'Apple. Rien ici n'a été soumis : il faut un compte Apple Developer.

## Fiche

| Champ | Texte | Limite |
|---|---|---|
| Nom | Minglezy | 30 |
| Sous-titre | Notes, tâches et dossiers | 30 (25 utilisés) |
| Texte promotionnel | Écris tout de suite. Minglezy range avec toi tes notes, tes tâches et tes dossiers, retrouve tout en un instant et marche sans connexion. | 170 (137 utilisés) |
| Mots-clés | `notes,tâches,projets,organiser,rappels,dossiers,markdown,hors ligne,icloud,idées,étudiant,todo,photo` | 100 (100 utilisés) |
| Catégorie principale | Productivité | |
| Catégorie secondaire | Professionnel | |
| Classification d'âge | 4+ (aucun contenu sensible, aucun accès web libre) | |
| Prix | Gratuit | |
| Langue principale | Français | |

### Description

> Minglezy, c'est l'endroit où tu écris tout ce qui te passe par la tête, sans te demander où le mettre.
>
> **Écris tout de suite.** Tu ouvres l'app, tu tapes. Pas de compte, pas de réglage, pas de modèle à choisir. Ta note s'enregistre toute seule.
>
> **Range sans te prendre la tête.** Mets tes notes et tes tâches dans des dossiers, avec les tâches ouvertes en haut et les notes dessous. Minglezy te propose parfois un rangement, et tu peux toujours l'ignorer.
>
> **Passe à l'action.** Transforme une note, ou juste une case à cocher, en tâche d'un geste. Une tâche a une échéance, une priorité et un rappel qui sonne même sans connexion.
>
> **Retrouve tout en un instant.** La recherche parcourt le titre et le contenu de tes notes et de tes tâches, sans tenir compte des accents ni des majuscules.
>
> **Disponible partout, même sans réseau.** Tout est sur ton iPhone. Avec iCloud, tes notes se retrouvent sur tes autres appareils, et si deux versions d'une même note se croisent, Minglezy garde les deux au lieu d'en perdre une.
>
> **Tes données t'appartiennent.** Tes notes sont chiffrées dans ton espace iCloud privé, personne d'autre que toi ne peut les lire, pas même nous. À tout moment, tu les exportes en Markdown, avec tes images, tes tâches comprises en CSV.
>
> Au programme
> • Notes avec titres, listes, cases à cocher, photos et liens
> • Tâches avec échéance, priorité et rappel
> • Dossiers, notes épinglées, tâches signalées, suppressions récentes gardées trente jours
> • Recherche plein texte instantanée
> • Synchronisation iCloud, sans compte Minglezy
> • Export complet en Markdown et en CSV
> • Mode sombre, texte agrandi et VoiceOver
>
> Minglezy est gratuit, sans publicité, sans limite de notes. La synchronisation et l'export le restent toujours.

### Nouveautés de la version 1.0.0

> Première version de Minglezy. Écris, range, retrouve.

## Confidentialité

- **Étiquette de confidentialité** : « Données non collectées ». Minglezy n'a aucun serveur et aucune analytique. Le partage (D113) ne change rien : il passe par CloudKit, les noms des personnes viennent d'iCloud et restent dans la base de l'iPhone, rien n'est envoyé au développeur. Les données de l'utilisateur ne vont que dans son propre iCloud, que le développeur ne peut pas lire (CloudKit, base privée, champs de texte chiffrés de bout en bout).
- **Suivi** : aucun. `PrivacyInfo.xcprivacy` le déclare, avec l'accès à `UserDefaults` pour le seul usage de l'app (raison `CA92.1`, mémoriser que la bienvenue a été vue et les suggestions ignorées).
- **Permissions** : notifications (demandées au premier rappel seulement) et appareil photo (à la première photo). Textes dans `project.yml`.
- **URL de politique de confidentialité** : à héberger. Un brouillon est dans [PRIVACY.md](PRIVACY.md).

## Notes pour l'équipe de relecture

> Minglezy fonctionne sans compte et sans réseau, il n'y a rien à saisir pour le tester. Ouvre l'app, appuie sur le crayon en haut à droite et écris.
> La synchronisation utilise le compte iCloud de l'appareil. Sans compte iCloud, l'app fonctionne en local et l'explique dans Réglages (dernière ligne du menu « … » de l'onglet Notes).
> Les notifications ne sont demandées que lorsqu'on ajoute un rappel à une tâche. L'appareil photo n'est demandé que pour ajouter une photo à une note.

## Captures d'écran

Générées par `MinglezyUITests/ScreenshotTests` à partir des données d'exemple (`-demo-data`), au format 6,9 pouces (1320 × 2868). Les fichiers sont dans [appstore/screenshots](appstore/screenshots).

```sh
TEST_RUNNER_SHOTS_DIR=docs/appstore/screenshots xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' -only-testing:MinglezyUITests/ScreenshotTests
```

| Fichier | Légende proposée |
|---|---|
| 1-notes.png | Tes notes, dès l'ouverture |
| 2-taches.png | Tes tâches, de la plus urgente à la plus tranquille |
| 3-espaces.png | Des dossiers, sans complication |
| 4-dossier.png | Les tâches en haut, les notes dessous |
| 5-note.png | Écris, coche, ajoute une photo |
| 6-recherche.png | Retrouve tout en quelques lettres |

Les captures sont faites sur un simulateur, avec des données d'exemple. Elles ne montrent pas le bandeau de suggestion ni la synchronisation. À refaire si l'interface change. App Store Connect exige aussi une taille 6,5 pouces si le 6,9 pouces n'est pas accepté seul : relancer la commande sur un simulateur de cette taille.

## Icône

`Minglezy/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, 1024 × 1024 sans transparence : une page de note avec une case cochée sur le dégradé de l'accent. Elle a été dessinée par script pour avoir une première icône cohérente. À remplacer par une création de designer avant le lancement public si tu le souhaites, le reste n'en dépend pas.

## Passage en TestFlight

Ce qui est prêt dans le dépôt : version 1.0.0, identifiant `com.minglezy.app`, manifeste de confidentialité, icône, `ITSAppUsesNonExemptEncryption` à faux, entitlements iCloud et notifications, script Xcode Cloud (`ci_scripts/ci_post_clone.sh`). Le build de diffusion (configuration Release, plateforme iPhone) compile sans signature.

Ce qui demande ton compte Apple Developer, dans cet ordre :

1. **Équipe de signature** : dans Xcode, cible Minglezy, *Signing & Capabilities*, choisir l'équipe. Le dépôt n'en contient pas volontairement.
2. **Conteneur iCloud** : cocher `iCloud.com.minglezy.app` (CloudKit). Il est déclaré dans `project.yml`, il doit exister dans le portail.
3. **Essai sur deux iPhone** connectés au même compte iCloud (voir D33) : c'est la première fois que la synchronisation parle à CloudKit.
4. **Schéma CloudKit** : après l'essai, dans la console CloudKit, *Deploy Schema Changes* de Development vers Production. Sans cela, la synchronisation ne marche pas pour les testeurs TestFlight. Vérifie avant que le type `Note` a bien le champ `blocksPacked` : synchronise une fois une note de plus de 200 Ko, ou crée-le à la main (voir D52). Vérifie aussi le type `NoteLock` et son champ `keys` (texte) : crée un mot de passe de notes verrouillées sur un appareil de développement, ou ajoute-les à la main (voir D97). Vérifie enfin que le type `Task` a le champ `sortOrder` (nombre à virgule) : déplace une tâche sur un appareil de développement et synchronise, ou ajoute-le à la main (voir D101).
5. **App Store Connect** : créer l'app (identifiant `com.minglezy.app`), remplir la fiche ci-dessus, l'étiquette de confidentialité et l'adresse de la politique de confidentialité. Héberge le texte de `docs/PRIVACY.md` sur un domaine qui t'appartient : `minglezy.app` n'était enregistré par personne au 4 novembre 2026. L'app, elle, affiche sa propre copie (voir D54).
6. **Xcode Cloud** : *Integrate, Create Workflow*, relier le dépôt GitLab, action Archive puis distribution TestFlight interne. Xcode Cloud incrémente le numéro de build.
7. **Minglezy Plus** : créer les deux abonnements dans App Store Connect avec les identifiants de `StoreKit/Minglezy.storekit`, puis **remplacer `PlusProducts.groupID`** par l'identifiant numérique du groupe donné par App Store Connect (voir D43).
8. **Programme App Store Small Business** : à demander pour la commission de 15 %.

Ce que la bêta TestFlight doit vérifier, car le simulateur ne le dit pas : le démarrage à froid sur un iPhone de trois ans (principe « ouverture instantanée », moins d'une seconde jusqu'à la saisie), la synchronisation entre deux appareils, les rappels qui sonnent app fermée, la prise de photo avec l'appareil photo, l'ouverture d'une très longue note.
