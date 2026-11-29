# Second audit de Minglezy, bugs et sécurité

> **État du produit au 29 novembre 2026.** Le produit est livré. La version **1.0.1** est en production sur l'App Store et a été testée sur iPhone. Ce document décrit l'état audité les 16 et 17 novembre 2026 ; ses constats et ses lots proposés sont historiques.

*Audit fait dans la nuit du 16 au 17 novembre 2026, sur `main` au commit `dca2870`, en suivant `docs/PROMPT-AUDIT.md`. Il part du premier audit (`docs/AUDIT.md`, commit `5abf451`) et vise surtout le code écrit depuis, soit 57 commits. Les constats décrivent l'app à ce commit. Les corrections qui ont suivi le 17 novembre (D180) sont dans la section suivante.*

*Les constats sont numérotés N1 à N13, pour ne pas les confondre avec ceux d'AUDIT.md (A1 à A43, et B-1, F-1… dans son annexe). Dans le compte rendu de la conversation, ils s'appelaient F1 à F13, dans le même ordre.*

## En bref

- **Fuite (N1, critique).** Le texte d'une note qu'on vient de verrouiller reste en clair dans le journal de la base, `minglezy.sqlite-wal`. Ce fichier part dans les sauvegardes. Le fichier principal est propre : la correction d'A3 tient.
- **Revue d'Apple (N2, élevée).** « 12 x 3 = » ne calcule rien. C'est pourtant l'exemple que les notes de revue et les remarques des deux abonnements donnent aux relecteurs.
- **Export (N3).** Dans Excel en français, le CSV des tâches tient dans une seule colonne, et un « ; » dans un titre y fait passer une formule.
- **Perte de données (N4, A33 toujours ouvert).** Une horloge avancée vide la corbeille pour de bon, sur tous les appareils.
- **Configuration (N5, N6).** Les builds Debug parlent à CloudKit Production, `xcodegen generate` retire la clé qui le décide, et l'IPA de `build/export` ne contient pas D176.
- **Rien trouvé** du côté des arguments de test dans le build Release, du manifeste de confidentialité, des liens `minglezy://`, des documents reçus et du site. Thread Sanitizer et Address Sanitizer ne signalent rien.

## Corrections du 17 novembre 2026 (D180)

Faites dans l'arbre de travail, chacune avec d'abord un test qui échoue, puis passe. Le détail est dans D180 (`docs/DECISIONS.md`).

- **Corrigés :**
  - N1 : le journal de la base est vidé après un verrouillage, l'effacement du texte des images, un changement de mot de passe, chaque effacement définitif, et à l'ouverture. Le changement de mot de passe s'est ajouté en cours de route : l'ancien trousseau restait lui aussi dans le journal.
  - N2 : « x » multiplie entre deux nombres.
  - N3 : le séparateur suit la région, comme Numbers, et « , » ou « ; » mettent un champ entre guillemets. Vérifié dans Excel.
  - N4 : la purge et la liste de la corbeille ne dépassent pas l'heure d'iCloud.
  - N5 : la clé d'environnement est retirée des droits.
  - N8 : `Launch` attend lui-même que la base devienne lisible.
  - N9, N10 : le test périmé suit D178, chaque test a son dossier d'export, les attentes après un mot de passe sont plus longues.
  - N11 : l'analyseur refuse plus de 300 niveaux d'imbrication.
  - N12 : la largeur des pictogrammes suit la taille du texte.
- **À corriger plus tard :** N6, N13 et N7, dans l'ordre de la liste « À corriger » ci-dessous. N7 est laissé et documenté, à vérifier sur deux iPhone (choix de Jeff).
- **Sans test possible ici :** N8, et l'heure du serveur que lit la synchronisation (N4) : le faux iCloud des tests ne date pas les éléments.
- **Pas relancé :** la suite d'interface complète, environ 250 tests et 5 heures.

## À corriger

Les bugs connus qui restent après D180, du plus urgent au moins urgent. Aucun ne bloque la sortie. Seul N6 doit être fait avant le prochain envoi à Apple.

1. **N6, le numéro de build. Avant la prochaine archive.**
   - Passer `CURRENT_PROJECT_VERSION` (`project.yml:20`, encore 1) au numéro suivant d'App Store Connect. Un nouvel envoi numéroté 1 sera refusé (plausible, non essayé).
   - L'IPA de `build/export` date du 12 novembre. Elle n'a ni D176, ni D178, ni D179, ni D180. Si c'est ce build qui est en revue, les notes de revue et les remarques des deux abonnements doivent dire « 12 * 3 = » et non « 12 x 3 = ».
   - Avant d'archiver, relancer la suite d'interface complète.
2. **N13, Plus relit l'App Store à chaque geste réservé.** C'est le seul des trois points de Plus qui touche les abonnés.
   - `hasActiveSubscription()` (`MinglezyStore/EntitlementService.swift:76-88`) demande d'abord les produits, puis l'état de l'abonnement, avant de lire les droits gardés sur l'iPhone. Hors ligne, chaque calcul, graphique ou transcription peut attendre.
   - Piste : répondre avec le dernier état connu et relire en arrière-plan.
3. **N13, un achat en attente reste muet.**
   - `onInAppPurchaseCompletion` (`MinglezyStore/PlusSubscriptionView.swift:40-46`) ne traite que `.success`. Avec « Demander à acheter », l'écran ne dit rien. Quand le parent accepte, l'achat arrive quand même par `Transaction.updates`.
   - Piste : une phrase qui dit que la demande est partie. Texte nouveau, à traduire dans les quinze langues.
4. **N13, une ligne calculée copiée calculerait sans abonnement.**
   - Un résultat déjà écrit se recalcule toujours, même sans Plus (D129). Copier une telle ligne puis changer ses nombres donnerait probablement des calculs gratuits. Non essayé.
   - Au pire, un manque à gagner. Aucun risque pour les données.
   - Piste : d'abord le reproduire, puis ne recalculer sans Plus que les résultats déjà présents à l'ouverture de la note.
5. **N7, une suppression d'iCloud annulée par l'allumage de la synchronisation.**
   - Rare : il faut un appareil qui rallume la synchronisation sans réseau pendant qu'un autre supprime les données iCloud. Les données reviennent dans iCloud, rien n'est perdu.
   - D'abord le vérifier sur deux iPhone avec un vrai compte iCloud (voir « Non couvert »).
   - Piste : garder une trace de la suppression qui a arrêté la synchronisation, et ne pardonner que celle-là.

## Méthode

- Statuts :
  - « **reproduit** » : vu à l'exécution (test, simulateur, Excel, binaire) ;
  - « **plausible** » : chemin lu et scénario crédible, sans essai possible ici ;
  - « **lu** » : lecture seule, confiance moyenne ;
  - « **écarté après essai** » : essayé sans trouver de défaut (ce qui a été tenté est plus bas).
- Les essais ont tourné dans des copies jetables du dépôt (`git worktree` dans un dossier temporaire), supprimées ensuite. Aucun fichier du dépôt n'a changé.
- Rien n'a touché iCloud Production, App Store Connect ni le site en ligne, lu seulement par `Scripts/check_site.py`. Les simulateurs n'avaient aucun compte iCloud.

## État de départ

- **Tests unitaires :** 944 verts. Le paquet en compte 565, 163, 135 et 68, et `MinglezyStoreTests` 13.
- **Thread Sanitizer et Address Sanitizer** sur les tests du paquet, pour la première fois : aucun rapport. Sous Thread Sanitizer, deux échecs sans lien avec une course :
  - « Une liste de 1 000 puces et cases s'ouvre vite », une mesure de vitesse ralentie par l'outil ;
  - « Deux exports de la même note ne s'écrasent pas », expliqué en N10.
- **Tests d'interface**, sur iPhone 17 :
  - les 35 premiers (accessibilité, pièces jointes, dessin, lancement, deux audits d'affichage en portugais du Brésil) : tous verts ;
  - les tests fonctionnels (verrou, notes, bienvenue, organisation, Plus, recherche, réglages, partage, dossiers, tâches Plus, tâches) : 138 verts, 5 rouges. Quatre passent seuls sur une machine calme (N10), le cinquième est périmé (N9).
- **Audits d'affichage** en français, en allemand et en japonais, aux trois tailles de texte, sur iPhone 17e : 9 sur 9.
- **iPad Air 11 pouces, en compatibilité :** 8 parcours sur 8. L'app s'y montre dans une fenêtre au format téléphone, entière.
- **Build Release :** aucune erreur, un seul type d'avertissement du compilateur (un `try` sans appel qui lève), 272 avertissements de style de SwiftLint (233 au premier audit).
- **Pas lancés, faute de temps** (environ 4 h) : les audits d'affichage des 12 autres langues, `ScreenshotTests` et `PreviewVideoTests`.

## Constats

| Id | Gravité | Où | Ce qui se passe | Piste | Statut | Lien |
|---|---|---|---|---|---|---|
| N1 | critique | `Database/AppDatabase.swift:44,59` | Après le verrouillage, `minglezy.sqlite-wal` garde le texte en clair (16 copies), même après un point de contrôle et une fin brutale. Il ne disparaît qu'après environ 300 enregistrements. | `PRAGMA wal_checkpoint(TRUNCATE)` après un verrouillage, une purge, une suppression définitive, et au lancement. | reproduit | nouveau, A3 ne couvrait que le fichier principal |
| N2 | élevée | `Math/MathExpression.swift:126-128`, `docs/APPSTORE.md:227,276,353,377` | « 12 x 3 = » ne donne rien, au moteur comme au clavier avec Plus. Seuls « × » et « * » multiplient, et le clavier n'a pas de « × ». | D'abord le texte donné à Apple (« 12 * 3 = »), puis accepter « x » entre deux nombres. | reproduit | nouveau |
| N3 | moyenne | `Export/TaskExport.swift:129-137` | Excel en français découpe au « ; » : une tâche tient dans la colonne A, et `Courses;=1+1;` donne la formule `=1+1` en B2. | Guillemets autour de tout champ qui contient « ; ». Séparateur à trancher (D140). | reproduit dans Excel | D-14, en plus grave |
| N4 | moyenne | `Services/TrashRepository.swift:58-60,205-208`, `Database/Migrations.swift:450-452` | Une horloge avancée de 31 jours efface ce qui a été mis à la corbeille la veille, et la suppression part vers les autres appareils. | Ne pas purger quand `now` dépasse de beaucoup la date la plus récente de la base. | reproduit | A33 |
| N5 | moyenne | `Minglezy/Minglezy.entitlements`, `project.yml:45-54` | La clé `icloud-container-environment = Production` vaut aussi pour les builds Debug, et `xcodegen generate` la retire. | Décider, puis la déclarer dans `project.yml` ou la retirer. | reproduit pour xcodegen, plausible pour l'écriture en Production | nouveau |
| N6 | moyenne | `build/export/Minglezy.ipa`, `project.yml:20` | L'IPA (build 1, le 12 novembre à 19 h 44) n'a ni D176, ni D178, ni D179, et le numéro de build est encore 1. | Numéro de build 2 avant la prochaine archive. | reproduit sur le binaire | nouveau |
| N7 | moyenne | `MinglezySync/CloudKitSyncService.swift:92`, `CloudKitSyncService+Events.swift:150` | Pendant `recreatesZone`, une vraie suppression d'iCloud faite ailleurs est prise pour l'ancienne : la zone est recréée et tout est renvoyé. | Ne pardonner que la suppression qui avait arrêté la synchronisation. | plausible | nouveau, D168 |
| N8 | moyenne | `Minglezy/App/MinglezyApp.swift:180-187` | Le nouvel essai d'ouverture de la base dépend de `DatabaseErrorView`. Lancée sans fenêtre avant le premier déverrouillage, l'app laisse Siri sur « Minglezy n'est pas prête ». | Écouter `protectedDataDidBecomeAvailableNotification` dans `Launch`. | plausible | A6 |
| N9 | basse | `MinglezyUITests/TasksTests.swift:1123` | `testCompletingARecurringTaskMovesItToTomorrow` affirme encore qu'il n'y a pas de « Terminées ». Il est rouge depuis D178. | Le mettre à jour selon D178. | reproduit, 2 fois sur 2 | nouveau |
| N10 | basse | `Services/AttachmentStore.swift:190-196`, `Export/ExportService.swift:73` | `tmp/Exports` est commun à toutes les instances et vidé à chaque reverrouillage : un test d'export échoue au hasard. Quatre tests d'interface cèdent sous la charge. | Un dossier d'export par instance dans les tests, des attentes plus longues après la création du mot de passe. | reproduit | D148, D152 |
| N11 | basse | `Math/MathExpression.swift:173` | 3 000 parenthèses imbriquées puis « = » : la pile déborde et l'app plante. 2 000 passent. | Refuser au-delà de 200 niveaux. | reproduit | C-7 |
| N12 | basse | `MinglezyStore/PlusSubscriptionView.swift:118-121` | En très grand texte, l'icône f(x) touche son titre : sa largeur est fixée à 30 points. | `@ScaledMetric`. | reproduit sur capture | nouveau |
| N13 | basse | `Editor/BlockEditorEngine+Calc.swift:62-67`, `MinglezyStore/EntitlementService.swift:49-51`, `MinglezyStore/PlusSubscriptionView.swift:40-46` | Une ligne calculée copiée donnerait sans doute des calculs sans abonnement. Chaque geste Plus relit l'App Store. Un achat en attente reste muet. | Voir le détail. | lu | I-10 |

**Repris d'AUDIT.md sans nouvel essai :** A16, A18, A28, A31, A37, A39. A25 a été relu : le voile du sélecteur d'apps couvre toujours l'éditeur seul (`Locking/NoteLockPresentations.swift:51-56`).

## Détails

### N1. Le texte d'une note verrouillée reste dans le journal de la base

- **Cause.** La base est un `DatabasePool`, donc en mode WAL. `secure_delete` efface les pages libérées du fichier principal, mais pas les copies de pages gardées dans `minglezy.sqlite-wal`. Le commentaire de `AppDatabase.swift:59` promet que le texte d'une note qu'on verrouille ne survit pas : c'est vrai pour le fichier principal seulement.
- **Essais**, sur une base écrite sur disque comme dans l'app :
  - P1 : après le verrouillage, le WAL contient 16 copies du texte, et toujours 16 après un point de contrôle passif. Le fichier principal en contient 0.
  - P1d : les fichiers copiés en l'état (comme après un arrêt forcé par iOS, ou pendant une sauvegarde), puis rouverts et réécrits, gardent le texte.
  - P1b : le texte disparaît après 300 enregistrements suivants, quand le WAL a été réécrit.
  - P1c : un point de contrôle `TRUNCATE` juste après le verrouillage efface le texte des trois fichiers.
- **Impact.** Qui lit les fichiers de l'app ou une sauvegarde peu après un verrouillage lit la note sans le mot de passe : sauvegarde Finder non chiffrée, sauvegarde iCloud sans protection avancée des données, outil d'analyse sur un iPhone déverrouillé. Pour quelqu'un qui écrit peu, la fenêtre dure des jours.
- **Correction proposée.** Lancer `wal_checkpoint(TRUNCATE)` dans ces cas :
  - après l'enregistrement chiffré d'une note qui ne l'était pas ;
  - après une purge de la corbeille ou une suppression définitive ;
  - une fois au lancement, pour ce qu'une session précédente a laissé.
  - Le même défaut touche tout ce que `secure_delete` est censé effacer, dont le texte lu dans les images.

### N2. L'exemple de calcul donné à Apple ne marche pas

- **Cause.** Le moteur ne prend comme signe de multiplication que `*`, `×`, `·` et `⋅`. Un `x` est lu comme une variable (`2x` est une multiplication implicite), donc « 12 x 3 » est une erreur de syntaxe.
- **Essais.**
  - P4 : « 12 x 3 = », « 12x3 = », « 12 X 3 = » et « 2 x 3,5 = » ne donnent rien. « 12 × 3 = » et « 12 * 3 = » donnent 36.
  - Au clavier du simulateur, avec `-fake-plus` : la note reste « 12 x 3 = », sans résultat.
- **Où la phrase apparaît.**
  - `docs/APPSTORE.md`, ligne 227 (notes de revue, section 3), ligne 276 (sa traduction), lignes 353 et 377 (remarques des abonnements mensuel et annuel). D177 dit que la partie « Testing Minglezy Plus » est déjà saisie dans App Store Connect.
  - L'écran d'abonnement de l'app écrit « 12 × 3 = » (`MinglezyStore/Resources/Localizable.xcstrings:944`), avec un signe que le clavier de l'iPhone n'a pas.
- **Impact.** Un relecteur qui suit les notes voit la fonction ne rien faire : motif plausible de refus (règle 2.1). Un utilisateur qui suit l'écran d'abonnement tape « x » et n'obtient rien non plus.
- **Correction proposée.** Tout de suite, écrire « 12 * 3 = » dans les notes et les remarques d'App Store Connect. Ensuite, accepter `x` et `X` entre deux nombres séparés par des espaces, sans toucher à `2x`.

### N3. Le CSV des tâches dans Excel en français

- **Cause.** Le fichier est séparé par des virgules (D140), mais Excel en français découpe au « ; ». `quote()` ne met pas entre guillemets un champ qui contient « ; », et `neutralized()` ne regarde que le premier caractère du champ.
- **Essais**, dans Microsoft Excel sur ce Mac (région `fr_FR`), par AppleScript :
  - une tâche ordinaire : tout l'en-tête est en A1, toute la ligne en A2, et B1 et B2 sont vides ;
  - le titre `Courses;=1+1;`, tel que l'écrit `TaskExport.csv` : A2 contient « Courses » et B2 la formule `=1+1`, affichée 2. `@SUM(1+1)` reste du texte.
- **Impact.** Ouvert d'un double clic, l'export CSV ne sert à rien aux personnes dont Excel prend « ; » comme séparateur, et la France en fait partie. La protection contre les formules est contournée. Un titre comme `x;=HYPERLINK(C1;D1);https://…;Clique ici;` donnerait un lien cliquable, ce qui n'a pas été essayé.
- **Correction proposée.** Mettre entre guillemets tout champ qui contient « ; », ce qui règle l'injection. Le séparateur est à trancher (voir plus bas).

### N4. La purge de la corbeille suit l'horloge

- **Essais.**
  - P3 : une note mise à la corbeille la veille est effacée par `purgeExpired(now: +31 jours)`.
  - Le test existant `DeletionScenarioTests.trashThenPurge` montre cette suppression arriver sur le second appareil, par le déclencheur de `Migrations.swift:450-452`.
- **Impact.** Un iPhone à l'horloge avancée, par un réglage manuel ou une panne, efface au lancement toutes les « Suppressions récentes », sur tous les appareils et sans retour.
- **Correction proposée.** Ne pas purger quand `now` dépasse de beaucoup la date la plus récente vue dans la base (un `updatedAt`, par exemple), ou ne purger que ce que cet appareil a supprimé lui-même.

### N5. L'environnement iCloud de Production dans les droits

- **Constat.** Le commit `e8420d8` a ajouté `com.apple.developer.icloud-container-environment = Production` à `Minglezy.entitlements`, sans l'ajouter à `project.yml` ni noter de décision.
- **Essai.** `xcodegen generate`, dans une copie, retire la clé du fichier.
- **Impact.**
  - Tant que la clé est là, elle vaut pour tous les builds. Lancer l'app depuis Xcode sur un iPhone connecté à iCloud écrit dans la base de Production : avec `-demo-data`, avec `-demo-schema`, ou avec un test d'interface qui relance sans `-reset-data` (`TasksTests.swift:401` et `:916`, `PlusTests.swift:190`, les captures).
  - La prochaine régénération du projet changera les droits sans prévenir.
- **Correction proposée.** Décider. L'archive du 12 novembre avait déjà Production, et l'export pour l'App Store la pose. Si la clé reste, la déclarer dans `project.yml` et l'écrire dans DECISIONS.md.

### N6. Le build exporté n'est pas le code actuel

- **Essai.** `build/export/Minglezy.ipa` (build 1, `CFBundleVersion` 1, archive du 12 novembre à 19 h 43) :
  - `strings` ne trouve pas `preferredLocalizations`, qui vient de D176 (0 fois, contre 2 dans un build Release de HEAD) ;
  - D176 a été commité le 12 novembre à 23 h 27, D178 et D179 le 16 novembre ;
  - les conditions d'utilisation de D172 sont bien dans l'IPA.
- **Impact.** Si c'est ce build qui est en revue, D176 n'y est pas. L'effet se voit surtout avec un compte App Store d'un autre pays que la langue de l'iPhone. `project.yml:20` a toujours `CURRENT_PROJECT_VERSION: "1"`, et un nouvel envoi avec le même numéro sera refusé par App Store Connect (plausible, non essayé).
- **Correction proposée.** Passer le numéro de build à 2 avant la prochaine archive.

### N7. Une suppression d'iCloud peut être annulée par l'allumage de la synchronisation

- **Scénario** (plausible, non vérifié) :
  1. L'appareil A rallume la synchronisation à la main, sans réseau. `recreatesZone` passe à vrai.
  2. Pendant ce temps, l'appareil B fait « Supprimer mes données iCloud ».
  3. A revient en ligne, prend la suppression signalée pour l'ancienne, recrée la zone et renvoie tout.
- **Impact.** Des données que la personne voulait retirer d'iCloud y reviennent.
- **Pourquoi non vérifié.** Le faux iCloud des tests ne simule pas les événements de zone de `CKSyncEngine`.
- **Correction proposée.** Garder une trace de la suppression qui a arrêté la synchronisation, et ne pardonner que celle-là.

### N8. Siri après un lancement avant le premier déverrouillage

- **Chemin lu.** `Launch.retry()` n'est appelé que depuis `DatabaseErrorView` : à la notification `protectedDataDidBecomeAvailable` et au passage en `.active`. Si iOS lance l'app en arrière-plan avant le premier déverrouillage (notification silencieuse d'iCloud), la base ne s'ouvre pas et aucune fenêtre n'est affichée. Rien ne relance alors l'ouverture.
- **Impact.** Siri attend 5 secondes (`IntentServices.ready()`) et répond « Minglezy n'est pas prête », jusqu'à ce qu'on ouvre l'app.
- **Correction proposée.** Faire écouter la notification par `Launch` lui-même, sans dépendre d'une vue.

### N9 à N13

- **N9.** Le test vérifie encore le comportement d'avant D178 (`XCTAssertFalse(app.staticTexts["Terminées"].exists)`). Il échoue sur HEAD, seul comme dans la série.
- **N10.**
  - `forgetOpenedFiles()` efface tout `tmp/Exports` et `tmp/Annotations`, des chemins communs à tout le processus. Dans les tests, `LockedAttachmentTests` et `NoteLockSyncTests` reverrouillent pendant que `NoteExportTests` écrit dans ce dossier.
  - Dans l'app, l'effet est presque nul : l'export complet passe par un partage qui couvre l'écran.
  - Sous forte charge, `LockTests.testLockAndReopenANote`, `LockTests.testFaceIDOpensANoteWithoutThePassword`, `NotesTests.testNoteCanBeExportedAsPDFAndMarkdown` et `NotesTests.testAnyColorCanBePickedFromTheSystemPicker` ont échoué, puis passé seuls. La création du mot de passe fait 600 000 tours de PBKDF2.
- **N11.** P7, sur le fil principal comme dans l'éditeur : 1 000 et 2 000 niveaux passent, 3 000 font planter le processus (SIGSEGV dans la zone de garde de la pile, `MathParser.primary`). Les graphiques passent à 2 000.
- **N12.** Capture de l'écran d'abonnement sur iPhone 17e, en anglais, en sombre et en taille `AccessibilityL` : le symbole « function » dépasse le cadre de 30 points et touche « Calculate in Your Notes ».
- **N13.**
  - Une ligne déjà calculée se recalcule toujours (voulu par D129). La copier puis changer ses nombres donnerait probablement des calculs sans abonnement, ce qui n'a pas été essayé.
  - `isPlusActive()` relit les produits et l'état de l'abonnement à chaque geste réservé. Hors ligne, chaque toucher peut attendre.
  - `onInAppPurchaseCompletion` ne traite pas `.pending` : avec « Demander à acheter », rien ne s'affiche.

## Écarté après essai

| Conclusion | Ce qui a été tenté | Ce qui ferait changer d'avis |
|---|---|---|
| Le build Release ignore les arguments de test | Les chaînes sont encore dans le binaire (`-fake-biometrics`). Lancé en Release avec `-reset-data -fake-plus`, le build plante dans `CKContainer` (build non signé, sans droit iCloud), donc l'argument n'a pas été lu. Seul `DemoData` lit aussi les arguments, et il n'est pas dans l'app publiée (D152). | Un autre lecteur des arguments compilé en Release. |
| Le manifeste de confidentialité est complet | Chaînes du binaire Release de HEAD : UserDefaults, FileTimestamp et SystemBootTime, les trois déclarés. | Une API d'espace disque ou de clavier ajoutée plus tard. |
| A3 tient dans le fichier principal | P1 n'y trouve aucune copie. Mutation : sans `secure-delete`, « Un mot retiré de l'index ne reste pas dans ses segments » échoue. « Le contenu n'entre ni dans la base en clair, ni dans la recherche » passe encore : seul le premier test garde A3. | Une note assez longue pour déborder sur plusieurs pages. |
| Les liens `minglezy://` ne plantent pas | Six liens mal formés, app ouverte : identifiant faux, vide, sans chemin, inconnu, avec un suffixe et `%00`, autre hôte. | Un lien vers une note verrouillée ou à la corbeille, app fermée. |
| Les documents reçus sont sans risque | Six fichiers par `createNote(importing:)` : PNG vide, faux PNG, PDF tronqué, nom de 120 « é », nom avec `..%2F`, sans extension. Tous deviennent une note, rangés sous un nom tiré d'un UUID. | Un fichier de plusieurs Go par la vraie feuille de partage. |
| Un double toucher ne termine qu'une fois une tâche qui se répète | `doubleTap()` de XCUITest : la série revient « Demain », avec une seule copie terminée. | Deux touchers plus espacés, non essayés. |
| Le site en ligne est conforme | `check_site.py` : tous les contrôles passent, pages identiques à `site/`. Aucun script ni style écrit dans les pages. | Des en-têtes différents sur `/assets`. |
| Les sanitizers ne trouvent rien | Thread Sanitizer et Address Sanitizer sur les tests du paquet. | L'app et les tests d'interface sous sanitizer, non faits. |
| Les champs envoyés à CloudKit suivent le schéma de Production | `SyncCodec.swift` n'a pas changé depuis le 10 novembre, avant D170 et D174. | Une migration qui ajoute un champ synchronisé. |
| L'écran d'abonnement est correct en anglais | Simulateur en anglais, sombre, taille `AccessibilityL`, fichier StoreKit local : tous les textes en anglais. | La vraie boutique : D176 note que les boutons de StoreKit restent dans la langue du compte. |
| Petit écran | iPhone 17e, sombre, taille `AccessibilityL`, données d'exemple : Notes, Tâches, Dossiers et Réglages sans texte coupé. | D'autres écrans, non capturés. |
| iPad en compatibilité | 8 parcours existants verts, captures en portrait correctes. | Le paysage : les captures de XCUITest y sont tronquées, pas de conclusion. |
| Journaux et caches | Les journaux publics n'écrivent que des identifiants (UUID). Les caches sont en mémoire (`NSCache`). | Une copie d'image écrite dans `Caches`. |
| Textes | Les six clés d'usage de `Info.plist` ont leurs quinze langues. Aucun « vous », « votre » ou « vos » dans les textes français. | Un texte ajouté après ce commit. |

Lus et jugés corrects, sans essai :
- l'export laisse de côté les pièces jointes des notes verrouillées ;
- les graphiques écartent les valeurs non finies ;
- le renommage d'un enregistrement (D165) passe par `markDirty()` et n'est pas perdu ;
- la transcription et les autres fonctions Plus passent par `PlusGate.perform` ;
- un achat réussi est terminé par `finish()`.

## Annexe : tests qui échouent avec le code actuel

Pas encore dans le dépôt. Ils ont tourné dans les copies jetables.

```swift
// N1, dans MinglezyCoreTests (@testable import MinglezyCore, import GRDB)
@Test("Après le verrouillage, aucun fichier de la base ne garde le texte en clair")
func lockLeavesNoPlaintextOnDisk() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let pool = try DatabasePool(path: folder.appending(path: "minglezy.sqlite").path(percentEncoded: false),
                                configuration: AppDatabase.makeConfiguration())
    let services = AppServices(database: try AppDatabase(pool),
                               attachments: AttachmentStore(directory: folder.appending(path: "Attachments")),
                               lockIterations: 1_000)
    var note = Note(title: "Coffre")
    note.setBlocks([NoteBlock(text: "code zorglub4821secret")])
    try await services.notes.save(note)
    try await services.noteLock.createPassword("un mot de passe")
    try await services.notes.save(note.sealed(with: try #require(services.noteLock.key)))
    for name in ["minglezy.sqlite", "minglezy.sqlite-wal"] {
        let data = try Data(contentsOf: folder.appending(path: name))
        #expect(data.range(of: Data("zorglub4821secret".utf8)) == nil, "\(name) garde le texte")
    }
}

// N2
@Test("« 12 x 3 = » donne 36, et « 2x » reste une multiplication implicite")
func letterXMultiplies() {
    #expect(NoteMath.result(after: "12 x 3 =") == "36")
    #expect(NoteMath.result(after: "2x =", variables: ["x": 5]) == "10")
}

// N3
@Test("Un « ; » met le champ entre guillemets")
func semicolonIsQuoted() {
    let csv = TaskExport.csv([TaskItem(title: "Courses;=1+1;")], spaceName: { _ in nil }, noteTitle: { _ in nil })
    #expect(csv.components(separatedBy: "\r\n")[1].hasPrefix("\"Courses;=1+1;\""))
}

// N4. `trashThenPurge` simule le temps de la même façon : il faudra l'adapter avec la correction.
@Test("Une horloge avancée n'efface pas ce qui vient d'être mis à la corbeille")
func futureClockKeepsRecentTrash() async throws {
    let services = try AppServices.inMemory()
    var note = Note(title: "Hier")
    note.setBlocks([NoteBlock(text: "important")])
    note.deletedAt = .now.addingTimeInterval(-86_400)
    try await services.notes.save(note)
    _ = try await services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))
    #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 1)
}

// N11. Aujourd'hui, ce test fait planter tout le processus de test.
@Test("Une expression très imbriquée est refusée sans planter")
@MainActor
func deepNestingIsRejected() {
    let line = String(repeating: "(", count: 3_000) + "1" + String(repeating: ")", count: 3_000) + " ="
    #expect(NoteMath.result(after: line) == nil)
}
```

```swift
// N2 au clavier, dans NotesTests (MinglezyUITests)
@MainActor
func testReviewerCalculationFromTheReviewNotes() {
    let app = launch(reset: true, extra: ["-fake-plus"])
    let body = openNewNote(in: app)
    body.typeText("12 x 3 =")
    XCTAssertTrue((body.value as? String ?? "").contains("36"), "Les notes de revue promettent 36")
}
```

Les autres constats se prouvent par une commande :
- **N5 :** `xcodegen generate`, puis `git diff Minglezy/Minglezy.entitlements`.
- **N6 :** `strings -a Payload/Minglezy.app/Minglezy | grep -c '^preferredLocalizations$'` donne 0 pour l'IPA et 2 pour un build de HEAD.
- **N9 :** `-only-testing:MinglezyUITests/TasksTests/testCompletingARecurringTaskMovesItToTomorrow`.

## À trancher par Jeff

1. **Notes de revue (N2).** Corriger dès maintenant « 12 x 3 = » en « 12 * 3 = » dans App Store Connect (notes de revue et remarques des deux abonnements), sans attendre la correction du moteur ?
2. **Séparateur du CSV (N3).** Garder la virgule (D140) et seulement mettre les « ; » entre guillemets, ou choisir le séparateur selon la région, ou ajouter une ligne `sep=,` (Excel lit alors mal les accents), ou passer en TSV ?
3. **Environnement iCloud (N5).** Garder Production pour tous les builds, la limiter à Release, ou retirer la clé et laisser l'export la poser ?
4. **Purge de la corbeille (N4).** Quelle référence de temps prendre à la place de l'horloge de l'iPhone ?
5. **Allumage de la synchronisation (N7).** Comment reconnaître la suppression d'avant l'allumage, pour ne pas en pardonner une nouvelle ?

## Non couvert

- **Sur un vrai iPhone seulement**, avec le scénario à jouer :
  - **N1 :** verrouiller une note, faire une sauvegarde Finder non chiffrée, puis chercher le texte dans `Library/Application Support/Database/minglezy.sqlite-wal` de la sauvegarde ;
  - **N8 et A6 :** redémarrer l'iPhone, attendre une notification silencieuse sans le déverrouiller, puis le déverrouiller et dicter une note à Siri sans ouvrir l'app ;
  - **N7 et A16 :** deux appareils sur un vrai compte iCloud ;
  - Face ID, un achat sandbox, un appel pendant un enregistrement (A15), les rappels app fermée, le sélecteur d'apps (A25), « Enregistrer l'image » (A21).
- **Avec App Store Connect :** savoir quel build est en revue, et le refus d'un nouvel envoi numéroté 1 (N6).
- **Faute de simulateur :** l'iPhone Duo.
- **Faute de temps :** les audits d'affichage des 12 autres langues, `ScreenshotTests`, `PreviewVideoTests`, et les sanitizers sur l'app elle-même.
- **Par choix :** la formule `HYPERLINK` dans Excel. Seul un calcul sans danger a été essayé.

## Zones sans test automatisé, par ordre de risque

1. Le contenu brut des fichiers de la base après un verrouillage, une purge ou une suppression (N1). Tous les tests travaillent sur une base en mémoire.
2. Les exemples cités dans la fiche, les notes de revue et l'écran d'abonnement (N2) : chacun mériterait un test qui l'exécute.
3. Le build Release : arguments ignorés, démo absente, manifeste. Aujourd'hui, seul un contrôle à la main le vérifie.
4. Les événements de zone de `CKSyncEngine` : `deleted`, `purged`, `recreatesZone` (N7, D168).
5. Les sauts d'horloge, pour la purge de la corbeille (N4).
6. Le CSV ouvert dans un tableur qui sépare par « ; » (N3).
7. Le nouvel essai d'ouverture de la base quand l'app tourne sans fenêtre (N8).
8. La profondeur des expressions de calcul (N11).

## Lots de corrections proposés

Un sujet par lot, chacun avec d'abord un test qui échoue :

1. **Notes de revue** (N2, hors code), puis **« x » dans les calculs** (N2).
2. **Journal de la base effacé après un verrouillage** (N1).
3. **Numéro de build** avant la prochaine archive (N6), après la réponse sur N5.
4. **Tests verts et stables** (N9, N10).
5. **CSV** (N3), après la réponse sur le séparateur.
6. **Purge selon une autre horloge** (N4).
7. **Siri après un lancement en arrière-plan** (N8).
8. **Allumage de la synchronisation** (N7).
9. **Le reste** (N11, N12, N13).
