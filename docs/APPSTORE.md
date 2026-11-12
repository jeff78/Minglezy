# Fiche App Store et passage en TestFlight

Textes à copier dans App Store Connect, écrits au tutoiement comme l'app (décision D6). Les longueurs respectent les limites d'Apple. Rien ici n'a été soumis : il faut un compte Apple Developer. Mis à jour le 12 novembre 2026, avec la collaboration sortie de la V1 (D151), le site publié (D159), les captures en anglais américain (D161) et les deux vidéos d'aperçu (D166). Descriptions relues contre l'app le 12 novembre (D169).

## Fiche

| Champ | Texte | Limite |
|---|---|---|
| Nom | Minglezy | 30 |
| Sous-titre | Notes, tâches et dossiers | 30 (25 utilisés) |
| Texte promotionnel | Écris d'abord, organise ensuite. Notes, tâches et calendrier dans un espace serein qui marche hors connexion, se synchronise avec iCloud et n'exige aucun compte. | 170 (161 utilisés) |
| Mots-clés | `calendrier,agenda,rappels,todo,liste,bloc-notes,organiser,journal,markdown,icloud,étudiant,scanner` | 100 (98 utilisés) |
| Catégorie principale | Productivité | |
| Catégorie secondaire | Professionnel | |
| Classification d'âge | 4+ probable, à refaire avec le questionnaire actuel, dont « Shared Location » à partir du 16 novembre 2026 (voir `docs/AUDIT.md`). Le partage étant sorti de la V1, aucun lieu n'est partagé avec quelqu'un | |
| Prix | Gratuit, avec achats intégrés (Minglezy Plus) | |
| Langue principale | Français | |

### Description

**Mise en page.** App Store Connect affiche la description en **texte brut** : ni gras ni Markdown. Les titres sont donc en majuscules, seuls sur leur ligne, suivis d'une ligne vide puis de leur texte, avec une ligne vide entre les blocs, et les puces sont des « - ». Chaque description est dans un **bloc de code** : copie-la depuis le bloc (bouton de copie ou sélection), **pas depuis l'aperçu Markdown rendu**, qui transforme les « - » en puces dessinées et ne les copie pas. Les liens sont en fin de description, la politique d'abord, puis les conditions standard d'Apple (règle 3.1.2). `python3 Scripts/appstore_links.py https://minglezy.pages.dev` écrit ce bloc, titres en majuscules, pour chacune des quinze langues.

```
Minglezy, c'est l'endroit où tu poses tes idées, tes notes et tes tâches. Tout au même endroit, sans te demander où les ranger.

ÉCRIS LIBREMENT

Un toucher sur le crayon et tu peux écrire. Aucun compte à créer. Au premier lancement, choisis un modèle adapté à tes besoins, que ce soit pour ta vie personnelle, tes études, ton travail ou tes projets, ou commence avec une page vierge. Tes notes s'enregistrent automatiquement.

ORGANISE À TA FAÇON

Regroupe tes notes et tes tâches dans des dossiers pour garder tes idées bien organisées. Tes tâches en cours restent toujours accessibles en haut de chaque dossier, suivies de tes notes.

PASSE DE L'IDÉE À L'ACTION

Crée une tâche en un instant. Ajoute une échéance, une priorité, un rappel qui fonctionne même sans connexion et une répétition. Retrouve tes tâches datées dans un calendrier, avec tes événements à côté si tu l'autorises.

RETROUVE CE QUE TU CHERCHES

La recherche explore instantanément les titres et le contenu de tes notes et de tes tâches, même hors connexion. Elle reconnaît les mots sans tenir compte des accents ni des majuscules.

EMPORTE TOUT AVEC TOI

Tes données restent sur ton iPhone et sont accessibles même sans réseau. Active iCloud pour retrouver tes notes sur tes autres iPhone. Si tu modifies la même note sur deux iPhone avant leur synchronisation, Minglezy conserve les deux versions.

TES DONNÉES RESTENT PRIVÉES

Le texte de tes notes et de tes tâches est chiffré de bout en bout dans ton espace iCloud privé. Toi seul peux le lire, pas même nous. Tu peux exporter tes notes en Markdown avec leurs images et tes tâches au format CSV. Tu peux aussi exporter une note individuelle en PDF.

TOUTES LES FONCTIONNALITÉS

- Notes avec titres, listes, cases à cocher, tableaux, photos, dessins, sons, PDF et liens.
- Tâches avec échéances, priorités, rappels et répétitions.
- Calendrier des tâches et intégration de tes événements si tu l'autorises.
- Dossiers, notes épinglées et suppression récente avec conservation pendant 30 jours.
- Recherche instantanée dans tes notes et tes tâches.
- Synchronisation iCloud sans compte Minglezy.
- Export en Markdown, CSV et PDF.
- 15 langues, mode sombre et texte agrandi.

GRATUIT, SANS COMPROMIS

Minglezy est gratuit, sans publicité et sans limite de notes. La synchronisation iCloud et l'export restent gratuits, même sans abonnement.

MINGLEZY PLUS

Envie d'aller plus loin ? Minglezy Plus débloque des fonctionnalités avancées pour une organisation encore plus poussée.

- Notes verrouillées dont seul le titre reste accessible à la recherche.
- Dossiers intelligents.
- Recherche dans les images et les PDF.
- Plusieurs rappels par tâche.
- Listes intelligentes de tâches.
- Blocs de temps.
- Répétitions personnalisées.
- Calculs intégrés.
- Graphiques.
- Transcription audio.

Choisis entre un abonnement mensuel ou annuel. Les tarifs sont affichés dans l'App Store dans ta devise locale. L'abonnement se renouvelle automatiquement et peut être géré ou annulé depuis les réglages de ton compte Apple.

Même après la résiliation, tes contenus créés avec Plus restent accessibles.

POLITIQUE DE CONFIDENTIALITÉ

https://minglezy.pages.dev/fr/

CONDITIONS D'UTILISATION (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

### Nouveautés de la version 1.0.0

> Première version de Minglezy. Écris, range, retrouve.

## Fiche en anglais américain (English, U.S.)

À ajouter comme localisation dans App Store Connect (la langue principale reste le français). Pour la recherche, le nom, le sous-titre et les mots-clés ne répètent aucun mot : Apple n'indexe chaque mot qu'une fois, et la catégorie (« Productivity ») est déjà indexée. Pas de deux-points dans le nom (choix de Jeff).

| Champ | Texte | Limite |
|---|---|---|
| Name | Minglezy Notes & Tasks | 30 (22 utilisés) |
| Subtitle | To-Do List, Calendar, Folders | 30 (29 utilisés) |
| Promotional Text | Write first, organize later. Notes, tasks and a calendar in one calm place that works offline, syncs with iCloud and never asks you to create an account. | 170 (153 utilisés) |
| Keywords | `notepad,reminders,checklist,planner,organizer,journal,markdown,offline,icloud,todo,transcribe,scan` | 100 (98 utilisés) |

### Description (en-US)

```
Minglezy is where you capture your ideas, notes, and tasks. Everything in one place, without having to figure out where it belongs.

WRITE FREELY

Tap the pencil and start writing. No account required. When you first open the app, choose a template that fits your needs, whether it's for personal life, school, work, or your projects. Or simply start with a blank page. Your notes are saved automatically.

ORGANIZE YOUR WAY

Group your notes and tasks into folders to keep everything organized. Active tasks always stay at the top of each folder, followed by your notes.

TURN IDEAS INTO ACTION

Create a task in seconds. Add a due date, priority, an offline-capable reminder, and a repeat schedule. See all your dated tasks in a calendar, alongside your events if you choose to allow calendar access.

FIND WHAT YOU NEED

Search instantly across the titles and contents of your notes and tasks, even offline. Search recognizes words regardless of accents or capitalization.

TAKE IT WITH YOU

Your data stays on your iPhone and is always available, even without an internet connection. Turn on iCloud to access your notes on your other iPhones, too. If you edit the same note on two iPhones before they sync, Minglezy keeps both versions.

YOUR DATA STAYS PRIVATE

The text in your notes and tasks is end-to-end encrypted in your private iCloud space. Only you can read it, not even us.

Export your notes as Markdown files, including their images, and your tasks as CSV files. You can also export individual notes as PDFs.

ALL FEATURES

- Notes with titles, lists, checklists, tables, photos, drawings, audio recordings, PDFs, and links.
- Tasks with due dates, priorities, reminders, and repeat schedules.
- Task calendar with optional integration of your events.
- Folders, pinned notes, and Recently Deleted with 30-day retention.
- Instant search across notes and tasks.
- iCloud sync with no Minglezy account required.
- Markdown, CSV, and PDF exports.
- 15 languages, Dark Mode, and larger text support.

FREE, WITHOUT COMPROMISE

Minglezy is free, with no ads and no limit on the number of notes you can create. iCloud sync and export features are also free, even without a subscription.

MINGLEZY PLUS

Want to take your organization further? Minglezy Plus unlocks advanced features to help you get even more out of your notes and tasks.

- Locked notes, with titles still visible in search.
- Smart folders.
- Search inside images and PDFs.
- Multiple reminders per task.
- Smart task lists.
- Time blocking.
- Custom repeat schedules.
- Built-in calculations.
- Function graphs.
- Audio transcription.

Choose a monthly or yearly subscription. Prices are displayed in the App Store in your local currency. Subscriptions automatically renew unless canceled and can be managed or canceled in your Apple Account settings.

Even after your subscription ends, everything you created with Plus remains available.

PRIVACY POLICY

https://minglezy.pages.dev/en/

TERMS OF USE (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Prix.** Aucun prix n'est écrit dans les descriptions, ni en français ni en anglais : ils varient selon le pays et l'App Store les affiche lui-même, dans la monnaie de chacun, avec les achats intégrés. Les montants de référence sont 2,99 € par mois et 24,99 € par an (`StoreKit/Minglezy.storekit`), à choisir dans App Store Connect pour chaque pays. La règle 3.1.2 demande les liens vers la politique et les conditions, présents en fin de description, et le détail du prix dans l'écran d'achat de l'app, qui l'a.

### What's New in 1.0.0 (en-US)

> The first version of Minglezy. Write, organize, find.

## Confidentialité

- **Étiquette de confidentialité** : « Données non collectées ». Minglezy n'a aucun serveur et aucune analytique. Les données de l'utilisateur ne vont que dans son propre iCloud, que le développeur ne peut pas lire (CloudKit, base privée, champs de texte chiffrés de bout en bout).
- **Suivi** : aucun. `PrivacyInfo.xcprivacy` le déclare, avec l'accès à `UserDefaults` pour le seul usage de l'app (raison `CA92.1`, mémoriser que la bienvenue a été vue et les suggestions ignorées).
- **Permissions**, chacune demandée au moment où elle sert : notifications (premier rappel), appareil photo, micro, position (« Ma position » dans un lieu), Calendrier en lecture (« Afficher mes événements »), Face ID (notes verrouillées), ajout à Photos (« Enregistrer l'image »). Textes dans `project.yml` et `Minglezy/Resources/InfoPlist.xcstrings`.
- **Liens dans la description** (règle 3.1.2, abonnement) : la politique de confidentialité **et** les conditions d'utilisation, en fin de description, dans chaque langue. Seuls ces deux liens y figurent : le site n'est pas mis en avant. `python3 Scripts/appstore_links.py https://minglezy.pages.dev` écrit le bloc de chaque langue. Les conditions sont celles, standard, d'Apple (`PlusLinks.termsOfService` dans l'app, sur l'écran d'abonnement et dans les Réglages, D172). Les treize autres langues de la fiche sont dans [APPSTORE-LANGUES.md](APPSTORE-LANGUES.md) (D173).
- **URL de politique de confidentialité** : la page de la langue de la fiche (`https://minglezy.pages.dev/fr/`, `/en/`, …), ou la racine (la politique en anglais). Le site est dans `site/` (D153, D154, [SITE.md](SITE.md)).
- **URL d'assistance** (champ obligatoire) : `https://minglezy.pages.dev/fr/support/`, la page d'aide et de contact de la langue (D156). Elle n'est pas la page de la politique : elle donne l'adresse e-mail et répond aux questions fréquentes.
- **Avant de saisir ces adresses** : `python3 Scripts/check_site.py https://minglezy.pages.dev` doit tout passer. Le site en ligne doit d'abord être republié depuis `site/` : il garde les anciens en-têtes de sécurité tant que D160 n'est pas déployé.

## Notes pour l'équipe de relecture

> Minglezy fonctionne sans compte et sans réseau, il n'y a rien à saisir pour le tester. Ouvre l'app, appuie sur le crayon en haut à droite et écris.
> La synchronisation utilise le compte iCloud de l'appareil. Sans compte iCloud, l'app fonctionne en local et l'explique dans Réglages (dernière ligne du menu « … » de l'onglet Notes).
> Les notifications ne sont demandées que lorsqu'on ajoute un rappel à une tâche. L'appareil photo, le micro, la position, le Calendrier et Face ID ne sont demandés qu'au moment où l'on s'en sert.
> Minglezy Plus se découvre dans Réglages, ligne « Découvrir Minglezy Plus », ou en touchant une fonction réservée, par exemple « Verrouiller la note » dans le menu d'une note.

## Captures d'écran

Dix captures **en anglais américain** (D161), avec des **photos libres de droit** dans les notes et les notes **en galerie** (D164), une par fonction mise en avant (D158). Elles sont générées par `MinglezyUITests/ScreenshotTests` avec les données d'exemple anglaises (`-demo-data -demo-english -demo-photos`) dans un simulateur dont la barre d'état est réglée (9:41, batterie pleine). Une seule taille : [appstore/screenshots/en-US](appstore/screenshots/en-US). **Les captures commitées sont en 1206 × 2622** (iPhone 6,3 pouces, iPhone 18 Pro, commit `2c075b6`). App Store Connect demande la série 6,9 pouces (1320 × 2868, iPhone 18 Pro Max), ou 6,5 pouces à défaut, et la réduit pour les autres iPhone : **à refaire sur l'iPhone 18 Pro Max avant la soumission**, avec la commande ci-dessous.

| Fichier | Ce qu'on y voit | Légende proposée (anglais américain) | Plus |
|---|---|---|---|
| 01-gallery.png | Les notes en galerie, une photo par note | All your notes, at a glance | |
| 02-write.png | Une note avec une photo, des listes et des cases | Write it down, with photos | |
| 03-tasks.png | Tâches avec échéance, priorité et rappel | From most urgent to most relaxed | |
| 04-folder.png | Un dossier : tâches en haut, notes dessous | Tasks on top, notes below | |
| 05-search.png | Recherche dans les notes et les tâches | Find anything in a few letters | |
| 06-calendar.png | Tâches et événements du Calendrier | Your month at a glance | |
| 07-lock.png | Galerie avec une note verrouillée (cadenas) | Your secrets stay yours | oui |
| 08-calculations.png | Calculs, équation et graphique dans une note | Calculate and graph right in your notes | oui |
| 09-transcription.png | Transcrire un son, au-dessus d'une note avec photo | Talk, and Minglezy writes it down | oui |
| 10-dark.png | La galerie en mode sombre | Day and night | |

La capture des réglages (iCloud, export) de D158 n'est plus dans la série : la galerie vend mieux l'app. Si tu veux dire « chiffré, exportable, sans compte », c'est le rôle de la description.

Les photos viennent de Wikimedia Commons, toutes en **CC0** (aucune attribution exigée) : sources dans [appstore/IMAGE-CREDITS.md](appstore/IMAGE-CREDITS.md). Elles sont dans `Minglezy/DemoImages` et **exclues de l'app publiée** (`EXCLUDED_SOURCE_FILE_NAMES` en Release, vérifié par une compilation Release : aucun fichier `demo-*` dans l'app).

Pour les refaire (environ cinq minutes) :

```sh
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3
TEST_RUNNER_SHOTS_DIR=docs/appstore/screenshots/en-US xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' -only-testing:MinglezyUITests/ScreenshotTests
```

(La barre d'état se règle avant le test, sur le simulateur démarré. L'iPhone 18 Pro Max n'existe pas par défaut : le créer avec `xcrun simctl create`.)

**À savoir avant de les envoyer**
- Les captures 07, 08 et 09 montrent des fonctions de **Minglezy Plus** (D127, D129). Apple demande de le dire : mettre « Minglezy Plus » dans la légende ou la description de ces images, ou les placer en dernier.
- Elles sont en **anglais américain**. Pour la localisation française de la fiche, il faut une série en français : l'ancienne série est dans l'historique (commit `70b29ea`, dossier `docs/appstore/screenshots/6.9`, avec la version française de `ScreenshotTests`, sans photos). Sans `-demo-english`, les données d'exemple restent en français.
- Le mode sombre de la capture 10 vient de `-force-dark` (DEBUG seulement) : le simulateur iOS 27 ne suit pas son réglage d'apparence, ni `simctl ui appearance dark`, ni `XCUIDevice.appearance`.
- La transcription de la capture 09 est un texte fixé du faux moteur de parole (« Pick up the train tickets, then call Anna about Friday dinner. »). Le tramway de la capture 01 est à Lisbonne, comme le voyage des données d'exemple.
- Les heures dans les listes sont celles de l'exécution, pas 9:41. Les légendes ne sont pas dans les images : App Store Connect accepte les captures brutes.

## Vidéos d'aperçu

Deux vidéos **en anglais américain**, sans son ni musique, dans [appstore/previews/en-US](appstore/previews/en-US) (D166). Elles sont produites par `Scripts/record_preview.sh` : un test d'interface (`PreviewVideoTests`) conduit l'app dans le simulateur pendant que `simctl` le filme, puis `Scripts/make_preview.py` monte le résultat. Chaque appui de doigt est montré par un rond (`-show-touches`, DEBUG seulement). Les notes sont **en galerie** (pas en liste) dès la première image, et la note de pièces jointes n'a pas sa vidéo d'exemple, dont la vignette est un aplat bleu (`-demo-no-video`).

| Fichier | Durée | Légendes | Plus |
|---|---|---|---|
| preview-a.mp4 | 22 s | Write your notes, Turn ideas into tasks, Plan your days, Search notes and tasks, Organize with folders | non |
| preview-b.mp4 | 27 s | Add photos, PDFs, places and more, Calculate and graph in your notes, Lock your private notes | oui, badge « Subscription feature » sur les deux dernières |

Format : 886 × 1920, H.264 High niveau 4.0, 30 images par seconde, 11 Mbit/s, avec une piste audio stéréo AAC **muette**. Pour aucune piste du tout : `--no-audio-track`. Pour refaire une vidéo (environ cinq minutes) : `Scripts/record_preview.sh a` ou `b`. Il faut ffmpeg, Pillow (`python3 -m pip install pillow`) et un simulateur dont le nom contient « 18 Pro Max ».

**Règles d'Apple prises en compte** (pages « App preview specifications » et « App previews », lues le 12 novembre 2026) : 15 à 30 secondes, trois aperçus au plus par taille et par langue, texte et ronds de toucher permis, rien que l'app (pas de main, pas de personne, pas de prix, pas de carte de marque), signaler ce qui demande un achat. Les chiffres du format viennent d'un résumé de la page : App Store Connect les vérifie à l'envoi.

**Ce qui reste risqué, à savoir avant d'envoyer**
- Apple écrit « footage captured on device ». Ces vidéos viennent du **simulateur**, pas d'un iPhone. Si App Store Connect ou la relecture le refuse, refaire les parcours sur un vrai iPhone (QuickTime, câble) avec les mêmes légendes.
- La vidéo A montre des **dates** (calendrier de novembre 2026, échéances). Apple demande d'éviter les références qui font vieillir la vidéo. Le calendrier ne s'en passe pas : si la relecture insiste, retirer la scène « Plan your days ».
- Les heures des notes dans les listes sont celles de l'exécution, pas 9:41 comme la barre d'état.
- Sont simulés : l'abonnement (`-fake-plus`), la permission et les événements du Calendrier (`-fake-calendar`, vidéo A). La transcription d'un son n'est pas dans les vidéos, parce qu'elle passait par un faux moteur de parole dont le texte n'est pas celui d'un vrai iPhone. Le verrou s'ouvre par le mot de passe, sans faux Face ID.
- Les vidéos pèsent 29 et 38 Mo. Les garder dans le dépôt est un choix à faire.

## Icône

`Minglezy/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, 1024 × 1024 sans transparence et sans coins arrondis (iOS applique le masque) : le « M » en ruban, dégradé du bleu au violet, sur un fond presque noir (D163). Le logo d'origine est gardé dans `docs/appstore/Logo-source.png` (1254 × 1254, avec sa tuile arrondie et des marges noires, donc inutilisable tel quel). L'icône en est tirée par recadrage, le « M » occupant environ 68 % de la largeur.

À vérifier à l'œil : l'icône sur l'écran d'accueil du simulateur, en clair, sombre et teintée (iOS 26 applique ses propres variantes à partir de ce seul fichier). Le logo n'a pas de variante claire dessinée.

## Passage en TestFlight

Ce qui est prêt dans le dépôt : version 1.0.0, identifiant `com.minglezy.app`, manifeste de confidentialité, icône, `ITSAppUsesNonExemptEncryption` à faux, entitlements iCloud et notifications, script Xcode Cloud (`ci_scripts/ci_post_clone.sh`). Le build de diffusion (configuration Release, plateforme iPhone) compile sans signature.

Ce qui demande ton compte Apple Developer, dans cet ordre :

1. **Équipe de signature** : dans Xcode, cible Minglezy, *Signing & Capabilities*, choisir l'équipe. Le dépôt n'en contient pas volontairement.
2. **Conteneur iCloud** : cocher `iCloud.com.minglezy.app` (CloudKit). Il est déclaré dans `project.yml`, il doit exister dans le portail.
3. **Essai sur deux iPhone** connectés au même compte iCloud (voir D33) : c'est la première fois que la synchronisation parle à CloudKit.
4. **Schéma CloudKit** : après l'essai, dans la console CloudKit, *Deploy Schema Changes* de Development vers Production. Sans cela, la synchronisation ne marche pas pour les testeurs TestFlight. Vérifie avant que chaque type a tous ses champs (un champ absent de Production fait échouer l'envoi). Aucun index n'est nécessaire, l'app ne fait pas de requête. Tous les types ont `createdAt`, `updatedAt` et `deletedAt` (date). Champs chiffrés en *italique* :
   - `Note` : *`title`*, *`blocks`*, *`blocksPacked`* (octets, D52), `spaceId`, `isFavorite`.
   - `Task` : *`title`*, *`details`*, *`checklist`* (D147), `dueAt`, `reminderAt`, `completedAt`, `priority`, `status`, `spaceId`, `sourceNoteId`, `isFavorite`, `recurrence`, `recurrenceRule` (D145), `sortOrder` (nombre à virgule), `extraReminders`, `startMinute`, `durationMinutes` (D128).
   - `Space` : *`name`*, `parentId`, `color`, `sortOrder`, `isPinned`.
   - `SmartFolder` et `SmartTaskList` : *`name`*, *`rules`*, `sortOrder`.
   - `NoteLock` : *`keys`* (D97).
   - `Attachment` : `noteId`, `mimeType`, `localFileName`, `width`, `height`, `asset` (fichier).
   - `cloudkit.share`, créé au premier partage : **jamais en V1**, la collaboration est sortie (D151).
   - **Avant ce déploiement**, `Task.checklist` doit être chiffré (D147). S'il existe déjà en clair dans le schéma de Développement, supprime ce champ dans la console (ou réinitialise l'environnement de Développement) pour qu'il soit recréé chiffré.
   - **Fait le 12 novembre 2026 (D174).** Le schéma est en Production, relu champ par champ. Reste à vérifier un vrai envoi avec le build TestFlight : une note de plus de 200 Ko, une tâche avec rappels en plus, une liste intelligente de tâches. Un nouveau champ synchronisé se crée d'abord en Development puis se déploie, il ne se retire jamais de Production.
5. **App Store Connect** : créer l'app (identifiant `com.minglezy.app`), remplir la fiche ci-dessus, l'étiquette de confidentialité et l'adresse de la politique de confidentialité. Le site est publié sur `https://minglezy.pages.dev` (D159) : les adresses à saisir sont dans `python3 Scripts/appstore_links.py https://minglezy.pages.dev`. L'app, elle, affiche sa propre copie (voir D54).
6. **Xcode Cloud** : *Integrate, Create Workflow*, relier le dépôt GitLab, action Archive puis distribution TestFlight interne. Xcode Cloud incrémente le numéro de build.
7. **Minglezy Plus** : signer le contrat des apps payantes (banque et fiscalité). Créer le groupe et les deux abonnements, **sans offre d'introduction** (pas d'essai gratuit, D171) avec les identifiants de `StoreKit/Minglezy.storekit`, une description de 45 caractères au plus et le nom du groupe dans chaque langue (tableaux de `docs/APPSTORE-LANGUES.md`, D175, avec le nom et la description de chaque abonnement), puis une capture de l'écran d'achat pour la relecture. Soumettre les abonnements avec la version 1.0. L'app ne dépend plus de l'identifiant du groupe (D147).
8. **Programme App Store Small Business** : à demander pour la commission de 15 %.

Ce que la bêta TestFlight doit vérifier, car le simulateur ne le dit pas : le démarrage à froid sur un iPhone de trois ans (principe « ouverture instantanée », moins d'une seconde jusqu'à la saisie), la synchronisation entre deux appareils, les rappels qui sonnent app fermée, la prise de photo avec l'appareil photo, l'ouverture d'une très longue note.
