# Audit historique de Minglezy avant la soumission à l'App Store

> **État du produit au 29 novembre 2026.** Le produit est livré. La version **1.0.1** est en production sur l'App Store et a été testée sur iPhone. Ce document décrit un audit réalisé avant la livraison ; ses listes « à faire » et « non couvert » ne constituent pas le statut actuel de la version publiée.

*Audit fait les 10 et 11 novembre 2026, sur `main` au commit `5abf451`. Les corrections ont suivi le 11 novembre (D147), et le dernier état est dans « État au 12 novembre 2026 » plus bas. Le résumé et le tableau des constats décrivent l'app avant ces corrections.*

*Un second audit, fait les 16 et 17 novembre 2026 au commit `dca2870`, est dans [AUDIT-2.md](AUDIT-2.md).*

## En bref

- **Bloquant pour l'envoi.** Le manifeste de confidentialité oublie deux API (A2). App Store Connect refusera le build.
- **Partage.** Le partage entre comptes n'envoie jamais rien vers l'autre personne (A1). D'autres défauts aggravent ce problème : verrou, copie de trousseau, fichiers écrasés.
- **Perte de données.** Plusieurs chemins font perdre du texte en silence. Les plus probables sont un lien touché juste après la frappe, une version remise et un rangement refusé.
- **Fuite.** Les mots d'une note verrouillée restent lisibles dans le fichier de l'index de recherche (A3).
- **Langues.** La recherche ne trouve pas un mot au milieu d'une phrase en japonais ou en chinois, et l'export plante avec le calendrier bouddhiste.
- **Fiche App Store.** L'identifiant du groupe d'abonnement est faux en production, et la fiche est périmée et incomplète.

**Référence avant l'audit.**
- Le build Release réussit avec 5 avertissements du compilateur et 233 de SwiftLint, tous de style.
- Les 921 tests Swift Testing réussissent.
- Deux tests d'interface échouaient déjà : `AccessibilityTests.testEmptyNotes` (contraste de « Tout commence ici ») et `testNoteEditor` (élément sans description).
- La suite d'interface complète a été interrompue par le redémarrage du Mac. Elle tourne de nouveau, et son résultat sera ajouté ici.

**Méthode.**
- Dix lots ont été lus en entier par des sous-agents.
- J'ai relu moi-même le code de chaque constat critique ou haut.
- Statut des constats :
  - « **confirmé** » : prouvé par une exécution (sqlite3, script Swift) ou par le binaire ;
  - « **code relu** » : le chemin est certain à la lecture, mais aucun test ne l'a encore prouvé ;
  - « **soupçonné** » : lecture seulement, confiance moyenne ou faible.

Les numéros de la colonne « Lots » renvoient aux notes détaillées en annexe.

## État au 12 novembre 2026

Ce qui a changé depuis les corrections de D147, dans l'ordre où cela compte pour la soumission.

**Dans le code.**
- **La collaboration est sortie de la V1** (D151). Les constats propres au partage (A1, A17, A19, A30) restent corrigés dans le code, mais n'ont plus d'effet visible : le second moteur n'est pas lancé, les menus de partage sont cachés. A16 (un dessin ou un PDF modifié sur deux appareils) reste ouvert et concerne aussi deux appareils d'un même compte.
- **Dernier passage sur le code** (D152). Rien de bloquant : build Release réussi, 925 tests unitaires, aucun `try!`, `as!`, `print` ni `TODO`, manifeste de confidentialité cohérent avec les API utilisées. Le code de démonstration n'est plus compilé dans l'app publiée.
- **Suite d'interface** (D152). 250 tests passent, 3 échouent : `NotesTests.testAnyColorCanBePickedFromTheSystemPicker` (instable), et deux autres qui ont ensuite passé 3 fois sur 3 sans changement de code. `SpacesTests.testDraggingATaskInAFolderKeepsItsPlace` est aussi instable (D148). Cause non établie.
- **Toujours pas faits** : A16, A18, A25, A28 en partie, A31 (échéance en jour sans heure), A33, A37, A39 et les basses non cochées plus haut.

**Hors code, fait depuis l'audit.**
- Politique hébergée, avec sa date et son contact (A42, D152, D153, D159) : `https://minglezy.pages.dev`.
- URL d'assistance avec contact : une vraie page d'aide dans chacune des quinze langues, et le même texte dans l'app (D156, D157).
- Liens vers la politique et vers le contrat de licence d'Apple dans la description, liste de ce que contient Plus, notes de relecture, schéma CloudKit complet (D147, `docs/APPSTORE.md`).
- Captures refaites : dix images en anglais américain, 1320 × 2868 (D158, D161). Elles ne sont pas en 1206 × 2622, parce que D158 a retenu la seule taille qu'App Store Connect exige.

**Hors code, toujours à faire** : les points 1, 2, 4 et 6 à 9 de la liste « Hors code » plus bas, soit les contrats (dont le Paid Apps Agreement), le statut de commerçant UE, Small Business, les abonnements dans App Store Connect, la classification d'âge, le schéma CloudKit en Production, les essais sur iPhone, les simulateurs iPad et iPhone Duo, et l'avis sur les lois américaines. Le site en ligne doit aussi être republié (D160).

**Questions de la section « À trancher par Jeff ».**
1. Règle 1.2 : pas de bouton « Signaler » (D147), et le partage n'est de toute façon plus dans la V1.
2. « Shared Location » : sans partage, aucun lieu n'est envoyé à quelqu'un d'autre. À confirmer au moment de remplir le questionnaire.
3. Échéances en jour sans heure : ouvert.
4. Japonais et chinois : tranché, découpage caractère par caractère (D147).
5. Titre d'une note verrouillée sans titre : ouvert.
6. Collaboration : tranché, hors de la V1 (D151).

## Corrections du 11 novembre 2026 (D147)

Faites en un seul lot, sur `main`. Les 934 tests unitaires passent, et le build Release compile.

- **Corrigés :**
  - A1 à A15, A17, A19 à A24, A26, A27, A29, A30, A32, A34 à A36, A38, A40 à A43.
  - A8 et A42 pour la partie dans le dépôt seulement : les captures, le contact et la date de la politique restent à faire hors code.
  - Les basses B-10, B-11, D-11, E-10, G-1, H-12, H-13, I-9, I-10 (sauf le message de l'achat en attente), I-11.
- **En partie :**
  - A28 : les envois orphelins sont retirés du moteur, mais `limitExceeded` est encore renvoyé sans fin.
  - A31 : le calendrier suit minuit, mais l'échéance reste un instant, ce qui demande une migration.
- **Pas faits, à trancher ou à reprendre :**
  - A16 et A18, qui demandent une copie en conflit pour les fichiers.
  - A25, le voile du sélecteur d'apps.
  - A33, la purge de la corbeille selon l'horloge.
  - A37, le coût par frappe.
  - A39, les 5 000 tâches.
  - Les autres basses.
- **Prouvé par un test nouveau :** A3, A4, A5, A12, A13, A19, A20, A22, A34, A35, et les liens de Siri au-delà de 50 notes (test existant).
- **Sans test possible ici :** A1, A6, A10, A15, A21 (iCloud réel, iPhone ou autorisation système). Ces corrections suivent le code relu et restent à vérifier sur appareil.

## Constats

| Id | Gravité | Axe | Où | Ce qui se passe | Correction proposée | Statut | Lots |
|---|---|---|---|---|---|---|---|
| A1 | critique | données | `MinglezySync/CloudKitSyncService+Events.swift:62` | `guard syncEngine === engine` : le moteur de la base partagée (même délégué) reçoit `nil`. Rien de ce qu'un invité ou un propriétaire écrit dans un partage n'arrive chez l'autre, et l'état n'est jamais « À jour ». | Accepter aussi `sharedEngine`. Test par le vrai délégué, pas par `FakeDevice.syncShared`. | code relu | A-1 |
| A2 | critique | App Store | `Minglezy/PrivacyInfo.xcprivacy` | `contentModificationDateKey` (AttachmentStore:255, AttachmentCards:127) et `systemUptime` (DrawingEditorView:121) non déclarés. Refus à l'envoi (ITMS-91053). | Ajouter FileTimestamp C617.1 et SystemBootTime 35F9.1. | confirmé (symboles dans le binaire) | D-2, I-1, J |
| A3 | critique | sécurité | `Database/Migrations.swift:80-84` | Après le verrouillage, les mots restent dans `searchIndex_data`. `secure_delete` ne touche pas les segments FTS5. On les lit dans une sauvegarde non chiffrée. | Migration `secure-delete` FTS5 puis `rebuild`. | confirmé (sqlite3, deux agents) | D-1, C-3 |
| A4 | haute | plantage | `Export/ZipWriter.swift:185-187`, `ExportDates.swift:6-8` | Calendrier bouddhiste (Thaïlande) ou hébreu : `UInt16(year << 9)` plante à l'export. Japonais, persan ou hégirien : dates fausses dans les noms et le CSV. | `Calendar(identifier: .gregorian)`, année bornée. | confirmé (script Swift) | D-3 |
| A5 | haute | cas limite | `Migrations.swift:82`, `SearchRepository.swift:179-183` | Japonais et chinois : chaque proposition est un seul mot pour `unicode61`, donc « タワー » ou « 北京 » au milieu d'une phrase n'est jamais trouvé. | Index `trigram` en plus pour les écritures sans espaces, ou découpage avec `CFStringTokenizer` (migration). | confirmé (sqlite3) | C-1 |
| A6 | haute | données | `Minglezy/App/MinglezyApp.swift:42,134-135` | Lancée avant le premier déverrouillage (préchauffage, notification silencieuse), la base est illisible. Les services sont figés en `.failure` et l'app reste sur `DatabaseErrorView` jusqu'à ce qu'on la tue, Siri compris. | Services dans un `@State`, nouvel essai à `protectedDataDidBecomeAvailable` et au passage en `.active`. | code relu | A-2, H-2 |
| A7 | haute | StoreKit | `MinglezyStore/EntitlementService.swift:12,76`, `PlusSubscriptionView.swift:30,206` | `groupID = "21482910"` vient du `.storekit` local. En production, l'écran d'abonnement ne montre aucune formule et le statut se lit mal. | `SubscriptionStoreView(productIDs:)`, statut par `Product.subscription?.status`, feuille de gestion sans groupe. | code relu, confirmé par la doc Apple | I-2, J |
| A8 | haute | App Store | `docs/APPSTORE.md` | Manquent : le lien vers les conditions d'utilisation (3.1.2), l'URL d'assistance, l'URL de la politique, ce qui demande Plus (2.3.2). La fiche cite trois fonctions retirées (tâches signalées, rangement proposé, projets). Les captures datent du 4 novembre. La description annuelle fait 73 caractères pour 45 permis. | Réécrire la fiche et refaire les captures (voir « Hors code »). | confirmé | I-3, I-7, J |
| A9 | haute | données | `Tasks/TaskEditorModel.swift:306-308`, `Notes/NoteEditorModel.swift:269-272`, `SpacePickerSheet.swift:24` | Ranger un élément à soi dans un dossier reçu est refusé, mais `spaceId` garde la valeur interdite. Tout ce qu'on écrit ensuite échoue et se perd sans message (`saveFailed` n'est lu par aucune vue). | Revenir au dossier d'avant sur ce refus, retirer les dossiers reçus du sélecteur, afficher l'échec. | code relu | B-1, H-9 |
| A10 | haute | données | `Editor/BlockEditorEngine+Content.swift:55`, `NoteEditorModel.swift:109-115` | Une version reçue pendant une composition (japonais, chinois, coréen, dictée) n'est pas appliquée, mais `known` avance. L'enregistrement suivant efface le paragraphe de l'autre personne. | Garder les blocs en attente et les appliquer à la fin de la composition. | code relu | E-1 |
| A11 | haute | données | `Notes/NoteEditorContent+Links.swift:18` | Toucher un lien moins de 0,5 s après la frappe : `flush()` sans `captureContent()`, puis `isDirty = false`. La dernière phrase est perdue. | `captureContent()` avant `flush()`. | code relu | E-2 |
| A12 | haute | données | `Models/NoteContent.swift:16` | Un seul bloc illisible donne `[]`. La note s'ouvre vide, la première frappe écrase tout, et une note sans titre ouverte puis fermée part à la corbeille. | Décoder bloc par bloc, ou ouvrir en lecture seule si `blocks != "[]"` et que le décodage donne vide. | code relu | E-3, B-15 |
| A13 | haute | données | `Sharing/NoteVersion.swift:118-125` | Remettre une version moins de 10 minutes après avoir écrit met à jour la dernière version au lieu d'en créer une. Le texte d'avant la remise est perdu, contre D129. | Une remise ferme la séance et insère une version. | code relu | F-1 |
| A14 | haute | données | `NoteEditorContent+Attachments.swift:295-303`, `PDFAnnotationView.swift:96-104` | En lecture seule, on peut modifier un dessin, annoter un PDF ou changer un graphique. C'est gardé sur l'iPhone, puis refusé par iCloud sans message. | Aperçu seul en lecture seule, refus dans `updateDrawing` et `markAttachmentUpdated`. | code relu | F-2 |
| A15 | haute | données | `Attachments/AudioRecorderSheet.swift:211-212,246-252` | Un appel met l'enregistreur en pause. « Arrêter » ne fait rien (`isRecording` faux), et la seule sortie, « Annuler », efface tout. Il n'y a pas d'observateur d'interruption. | `stop()` selon `phase`, et observer `interruptionNotification`. | code relu, à confirmer sur iPhone | F-3 |
| A16 | haute | données | `MinglezySync/SyncStore.swift:157-164,215` | Un dessin ou un PDF annoté modifié sur deux appareils : le fichier reçu écrase le local sans copie. Un fichier chiffré peut ainsi être remplacé par un clair. | Copie en conflit si un envoi local est en attente. | code relu | A-3 |
| A17 | haute | sécurité | `Notes/NoteEditorContent+Menu.swift:20` | Le propriétaire peut verrouiller une note qu'il partage (seule la note reçue est protégée), contre D113. Les invités ne la lisent plus, et des versions en clair restent chez lui. | Refuser le verrou quand `share != nil`. | code relu | D-4 |
| A18 | haute | données | `Services/NoteRepository.swift:101-104`, `TrashRepository.swift:188-189` | La copie en conflit d'une note verrouillée partage les fichiers de l'original. Purger l'original efface ses photos et PDF partout. | Ne pas effacer un fichier encore cité, ou dupliquer les fichiers chiffrés. | code relu | D-5, B-6 |
| A19 | haute | sécurité | `MinglezySync/CloudKitMapping.swift:222`, `SyncStore.swift:188-230`, `NoteLockService.swift:303` | Un partage reçu peut injecter un `NoteLock` (numéro fixe), une note ou un dossier intelligent qui remplace l'élément local. Un `iterations` énorme fait planter `UInt32(iterations)`. | Depuis une zone partagée, n'accepter que note, tâche, dossier et pièce jointe, et aucun identifiant déjà local d'une autre origine. Borner `iterations`. | code relu | A-6, D-6 |
| A20 | haute | plantage | `Models/NoteBlock.swift:272` | `span.location + span.length` déborde avec une plage forgée dans une note partagée. L'app plante à chaque ouverture et à l'export. | Addition protégée et bornes avant l'addition. | code relu | E-5 |
| A21 | haute | plantage | `project.yml` | Il n'y a pas de `NSPhotoLibraryAddUsageDescription`. « Enregistrer l'image » depuis Coup d'œil peut faire planter l'app. | Ajouter la clé dans les 15 langues, après un essai sur simulateur. | soupçonné | I-4 |
| A22 | moyenne | sécurité | `MinglezySync/SyncTypes.swift:39` | La liste d'éléments des tâches (`checklist`) part en clair dans CloudKit, alors que la politique dit « chiffré de bout en bout ». | Ajouter `checklist` aux champs chiffrés **avant** de déployer le schéma en Production. | code relu | A-5 |
| A23 | moyenne | App Store | `Settings/SettingsView.swift` | La politique de confidentialité ne s'ouvre que depuis l'écran d'abonnement, donc jamais pour un abonné (5.1.1). | Ligne « Confidentialité » dans les Réglages. | code relu | H-4, I-6 |
| A24 | moyenne | sécurité | `Minglezy/App/NoteIntents.swift:113-168` | Siri et Raccourcis lisent les titres et écrivent dans les notes, iPhone verrouillé. | `authenticationPolicy = .requiresAuthentication`. | code relu | D-8 |
| A25 | moyenne | sécurité | `Locking/NoteLockPresentations.swift:51-56` | Le voile du sélecteur d'apps ne couvre ni Coup d'œil, ni le PDF, ni le dessin, ni les feuilles d'une note verrouillée. | Fenêtre de confidentialité posée par la scène. | soupçonné | D-7 |
| A26 | moyenne | sécurité | `NoteEditorContent+Export.swift:92`, `Export/NoteExport.swift:36-44` | Les exports déchiffrés (`tmp/Exports`) et `tmp/Annotations` restent après le reverrouillage. | Les écrire sous `tmp/Ouvertes` ou les effacer dans `lockNotes()`. | code relu | D-9 |
| A27 | moyenne | performances | `Models/NoteSort.swift:24`, `NoteCollectionModel.swift:35-36,79-83` | Avec 10 000 notes, le tri par titre prend 0,8 à 1,5 s sur le fil principal, et deux fois par changement. La requête de la liste prend 0,5 s (`instr`), et le mauvais index est choisi sans `ANALYZE`. | Titre de tri calculé une fois, `didSet` avec test d'égalité, index partiel `note(updatedAt) WHERE deletedAt IS NULL`. | confirmé (mesures sur Mac M1) | H-1, B-8, B-9 |
| A28 | moyenne | données | `CloudKitSyncService.swift:302-316`, `CloudKitMapping.swift:330-338` | La file du moteur et `syncPending` divergent, ce qui peut bloquer l'envoi. `limitExceeded` est renvoyé sans fin. | Retirer du moteur ce qui n'est pas construit, et traiter `limitExceeded` comme trop gros. | soupçonné | A-7, A-9 |
| A29 | moyenne | performances | `CloudKitSyncService.swift:280-288` | Chaque écriture locale balaie toute la file dans une transaction (environ 95 ms pour 10 000 lignes sur Mac). | Seulement s'il existe un partage reçu, avec un tampon `.bufferingNewest(1)`. | confirmé (mesure sur Mac) | A-8 |
| A30 | moyenne | cas limite | `ShareInvitations.swift:62-66` | Une invitation ouverte app fermée échoue la première fois (« allume la synchronisation »). | Accepter sans attendre le second moteur. | code relu | A-4 |
| A31 | moyenne | données | `Tasks/TaskEditorView.swift:56`, `TaskCalendarView.swift:73` | L'échéance est un instant. Elle change de jour dans un autre fuseau, y compris entre deux personnes d'un dossier partagé. Le calendrier reste aussi sur hier après minuit. | Jour sans heure (migration), et observer `significantTimeChangeNotification`. | confirmé (script de l'agent) | B-3, G-1, G-2 |
| A32 | moyenne | données | `Tasks/TaskEditorModel.swift:285-287` | « Le dernier vendredi » devient « le quatrième » à chaque enregistrement, contre D145. | Recalculer seulement si l'échéance change. | code relu | B-2 |
| A33 | moyenne | données | `TrashRepository.swift:58-60,205-208` | La purge suit l'horloge de l'iPhone. Une horloge avancée efface toute la corbeille, sur tous les appareils. | Ignorer les dates futures et les sauts d'horloge. | code relu | B-4, H-11 |
| A34 | moyenne | cas limite | `Models/SpaceTree.swift:19-25,40-44`, `SpaceEditorModel.swift:51-55` | Un cycle de dossiers ou un troisième niveau (restauration, deux appareils) fait disparaître des dossiers de l'onglet. Ouvrir « Modifier » sur un sous-dossier dont le parent est à la corbeille le détache pour de bon. | Un enfant n'est accepté que sous une vraie racine, et `update` ne touche pas `parentId`. | code relu | A-10, B-5, H-6, H-3 |
| A35 | moyenne | cas limite | `Migrations.swift:82` | En hindi, les voyelles servent de séparateurs, ce qui donne de faux résultats. | `categories 'L* N* Co M*'` (avec A5). | confirmé (sqlite3) | C-2 |
| A36 | moyenne | mémoire | `Notes/NoteEditorContent.swift:323-328` | Les fermetures du contrôleur retiennent le modèle. Une note fermée reste en mémoire avec sa clé de verrou. | Remettre ces fermetures à `nil` à la fermeture, puis mesurer avec Instruments. | soupçonné | E-6 |
| A37 | moyenne | performances | `Editor/BlockEditorEngine.swift:373`, `+Delegate.swift:21`, `+Calc.swift:79` | Chaque frappe dans une longue note copie le texte par paragraphe, restyle tout à chaque mot composé et recalcule dès qu'un « = » existe. | Lire le texte une fois, retenir la plage touchée, recalcul ciblé. | soupçonné | E-8 |
| A38 | moyenne | données | `Models/NoteBlock.swift:331` | Un genre de bloc inconnu (version future) est perdu au premier enregistrement, avec son fichier. | Genre `.unsupported` qui garde son JSON. | code relu | E-4 |
| A39 | moyenne | performances | `Tasks/TasksView.swift:72-76`, `TaskRepository.swift:310-314` | Avec 5 000 tâches, les filtres et les tris tournent dans `body`, et toutes les tâches terminées sont lues. | Calcul dans le modèle, terminées limitées. | soupçonné | G-6 |
| A40 | moyenne | cas limite | `NoteRepository.swift:178`, `NoteIntents.swift:95-99` | Les liens vers une note et Siri ne voient que les 500 notes récentes, et un raccourci perd sa note au-delà de 50. | Lecture légère sans limite, recherche par identifiant. | code relu | B-7, D-13 |
| A41 | moyenne | données | `AudioRecorderSheet.swift:81-84` | Un enregistrement fini mais pas encore ajouté est perdu si iOS tue l'app. | Le ranger au passage en arrière-plan. | soupçonné | F-5 |
| A42 | moyenne | App Store | `docs/PRIVACY.md`, `PrivacyPolicyView.swift` | La date et le contact sont « à compléter », et la politique ne parle ni du Calendrier ni de Face ID. | Compléter les deux textes à l'identique. | confirmé | I-8 |
| A43 | moyenne | cas limite | `Attachments/CameraPicker.swift:25-31` | Une vidéo filmée dans l'app est en qualité moyenne par défaut. | `videoQuality = .typeHigh`. | soupçonné | F-4 |

**Basses**, à traiter avec le lot le plus proche :
- Synchro : A-11, A-12, A-13, A-14.
- Rappels et tâches :
  - B-10 : une tâche qui n'a que des rappels en plus est exclue au lancement ;
  - B-11 : le déclencheur n'a pas de fuseau ;
  - B-12 : un rappel à 2 h 30 dérive pour de bon le jour de l'heure d'été ;
  - B-13 : l'ordre des tâches n'est pas transitif ;
  - G-3 : le premier rappel gratuit est bloqué ;
  - G-4 : couper l'échéance efface la règle ;
  - G-5 ;
  - G-7 : le Calendrier n'est jamais relu.
- Recherche et calcul :
  - C-4 : un échec de Vision est enregistré pour de bon ;
  - C-5 ;
  - C-6 : les nombres indiens et suisses sont refusés ;
  - C-7 : la profondeur de récursion n'a pas de limite.
- Sécurité :
  - D-11 : une clé reste ouverte quand le mot de passe ne correspond pas ;
  - D-12 : Siri vérifie le verrou hors de la transaction ;
  - D-14 : CSV et `;`.
- Éditeur : E-9 (annulation après un lien renommé), E-10, E-11, E-12.
- Pièces jointes : F-6 (lieu ajouté après « Annuler »), et les cas de faible confiance de F.
- Listes et dossiers :
  - H-5 ;
  - H-7 ;
  - H-8 ;
  - H-10 : le cache des vignettes n'a pas de limite ;
  - H-12 : le titre de l'export reste en français ;
  - H-13 : « Supprimer de iCloud ».
- StoreKit :
  - I-9 : la période de grâce est refusée hors ligne ;
  - I-10 : pas de `finish()` après l'achat, et `.pending` reste muet ;
  - I-11 : la recherche dans les médias est gratuite depuis « Lier une note » ;
  - I-12.

**Levé.** I-5, la transcription : d'après la documentation d'Apple, `SpeechTranscriber` ne demande pas d'autorisation de reconnaissance vocale. La clé est facultative. Il reste à le confirmer sur un iPhone.

## Hors code

À faire dans App Store Connect, le portail ou la console :

1. **Contrats et comptes.**
   - Accepter le contrat de licence développeur révisé le 13 octobre 2026.
   - Signer le Paid Apps Agreement (banque, fiscalité). Sans lui, les abonnements ne se chargent pas, même en sandbox.
   - Demander le statut de commerçant UE (DSA) : adresse, téléphone et e-mail, **publiés sur la fiche**.
   - Demander le programme Small Business.
2. **Abonnements.**
   - Créer le groupe et les deux produits.
   - Saisir des descriptions de 45 caractères au plus et le nom du groupe dans chaque langue.
   - Ajouter une capture de relecture de l'achat.
   - Soumettre les abonnements avec la version 1.0.
3. **Fiche.**
   - URL de la politique hébergée.
   - URL d'assistance avec un contact.
   - Lien vers le contrat de licence standard d'Apple dans la description.
   - Liste de ce que contient Plus.
   - Captures refaites en 1320 × 2868 et en 1206 × 2622.
   - Notes de relecture : où trouver Plus, partage seulement entre personnes invitées, micro, position, calendrier et Face ID.
4. **Classification d'âge** (questions nouvelles à partir du 16 novembre, avant le 12 janvier 2027). 4+ probable : contenu généré non, messagerie oui par prudence, « Shared Location » à trancher.
5. **Chiffrement.** `ITSAppUsesNonExemptEncryption = NO` est correct, car l'app n'utilise que le chiffrement d'iOS. Aucune déclaration française n'est demandée.
6. **CloudKit.**
   - Après l'essai, déployer le schéma en Production.
   - Ajouter les champs absents d'APPSTORE.md :
     - `SmartTaskList` (`name`, `rules`, `sortOrder`) ;
     - `Task` : `extraReminders`, `startMinute`, `durationMinutes`, `recurrenceRule`, `recurrence`, `checklist` (chiffré, voir A22) ;
     - `Space.isPinned`, `Attachment.localFileName`, `SmartFolder`, `cloudkit.share` ;
     - `createdAt`, `updatedAt` et `deletedAt` partout.
   - Aucun index n'est nécessaire.
7. **Sur un vrai iPhone**, avec TestFlight :
   - démarrage à froid en moins d'une seconde ;
   - partage entre deux comptes (A1 corrigé d'abord) ;
   - lancement après un redémarrage, avant déverrouillage (A6) ;
   - Face ID ;
   - transcription réelle ;
   - appel pendant un enregistrement (A15) ;
   - « Enregistrer l'image » (A21) ;
   - mémoire avec Instruments ;
   - rappels app fermée.
8. **Simulateurs.**
   - iPad en mode compatibilité (2.4.1 : les relecteurs y testent).
   - iPhone Duo : avec le SDK iOS 27.1, la barre d'onglets devient verticale, et les captures seront exigées en avril 2027.
9. **Lois sur l'âge aux États-Unis** (Texas, Utah, Louisiane, puis Californie le 1er janvier 2027). L'API Declared Age Range est attendue juridiquement, sans effet sur la relecture. Avis juridique conseillé, ou lancement hors des États-Unis.

## À trancher par Jeff

1. **Règle 1.2 et le partage.** Faut-il ajouter « Signaler » (un e-mail au développeur), et présenter « Quitter le partage » et « Retirer la personne » comme un blocage ? Apple ne prévoit aucune exception pour un partage privé.
2. **« Shared Location ».** Un lieu ajouté à une note partagée compte-t-il ? Répondre oui donne A16 au Brésil.
3. **Échéances en jour sans heure (A31).** Il faut une migration des tâches existantes. Faut-il le faire avant la v1 ?
4. **Japonais et chinois (A5).** Choisir entre un second index `trigram` (simple, plus gros) et un découpage avec `CFStringTokenizer` (plus fin, plus de code).
5. **Titre d'une note verrouillée sans titre (D-10).** Aujourd'hui, la première ligne devient le titre en clair (D96). Faut-il demander un titre au verrouillage ?
6. **Collaboration dans Plus.** Elle n'a jamais été essayée (D127) et A1 la casse. Faut-il garder le partage dans la v1, ou le cacher jusqu'à l'essai à deux comptes ?

## Non couvert

- **Aucune exécution sur un iPhone.** Face ID, CloudKit réel, partage, Siri, micro, appareil photo, notifications app fermée, démarrage à froid sur un iPhone de trois ans.
- **Mémoire et fuites.** Pas de mesure avec Instruments, parce que le simulateur était occupé par la suite de référence, puis le Mac a redémarré. À faire avant et après les lots qui touchent la mémoire.
- **Sanitizers.** Thread et Address Sanitizer n'ont pas tourné. Ils sont prévus à l'étape 4.
- **Lu partiellement, faute de quota** (lot C) : `DemoData`, les suggestions, `AttachmentLibrary`, `MediaMatchesHint`, la plus grande partie de `SearchView`, `GraphFunction.plot()` (valeurs non finies).
- **Comportement réel de `CKSyncEngine`.** Un `nil` du fournisseur de lots, `cancelOperations` depuis un événement, `quotaExceeded`, la taille maximale d'un `CKAsset`.
- **Paysage et grand texte.** Seulement ce que le code rend probable. Le test d'affichage existant couvre les quinze langues.

## Lots de corrections proposés

Chaque lot traite un sujet et donne un commit, avec d'abord un test qui échoue, comme le veut la méthode de l'audit. Ordre proposé :

1. **Manifeste de confidentialité** (A2).
2. **Envoi du partage** (A1), avec un test qui passe par le délégué.
3. **Index de recherche sûr** (A3) : migration `secure-delete` et `rebuild`.
4. **Export avec tous les calendriers** (A4).
5. **Démarrage avant le premier déverrouillage** (A6).
6. **Abonnement sans identifiant de groupe** (A7, I-9 à I-12).
7. **Pertes de saisie dans l'éditeur** (A10, A11, A12, A38, A20).
8. **Versions et lecture seule** (A13, A14).
9. **Enregistreur audio** (A15, A41).
10. **Rangement refusé et échecs visibles** (A9).
11. **Partage sûr** (A16 à A19, A22). A22 doit passer avant le déploiement du schéma.
12. **Confidentialité du verrou** (A24 à A26, D-11, D-12).
13. **Réglages et textes** (A23, A21, H-12, H-13), puis **politique et fiche** (A8, A42, schéma CloudKit dans APPSTORE.md).
14. **Temps et rappels** (A31 à A33, B-10 à B-12, G-1 à G-4), après ta réponse sur le point 3.
15. **Dossiers** (A34, H-7, H-8).
16. **Recherche dans toutes les langues** (A5, A35), après ta réponse sur le point 4.
17. **Performances** (A27, A29, A37, A39), avec des mesures avant et après.
18. **Synchro, robustesse** (A28, A30, A40, A-11 à A-14).
19. **Le reste des basses.**

## Annexe : notes détaillées par lot

Ces notes sont celles des sous-agents, numérotées par lot : A-1 pour la synchro, D-1 pour la sécurité, et ainsi de suite.

### A, synchro et partage
A-1. CRITIQUE. Le moteur de la base partagée n'envoie jamais rien : `guard syncEngine === engine else { return nil }` (CloudKitSyncService+Events.swift:62). Les tests passent par FakeDevice.syncShared (Support.swift:287-315) sans le délégué. Correction : `|| syncEngine === sharedEngine`.
A-2. HAUTE. Avant le premier déverrouillage : Result figé, DatabaseErrorView pour toujours (MinglezyApp.swift:42,54,134-135 ; AppDatabase.swift:36-44). Même constat que H2.
A-3. HAUTE. Dessin ou PDF annoté modifié des deux côtés : le fichier reçu écrase le local sans copie (SyncStore.swift:157-164,215,245-247 ; SyncMerge.swift:19,91-94 ; NoteRepository+Attachments.swift:90-106). Variante : fichier chiffré remplacé par du clair.
A-4. MOYENNE. Invitation ouverte app fermée : sharedEngine nil, échec la première fois (ShareInvitations.swift:62-66 ; MinglezyApp.swift:75-82 ; CloudKitSyncService+Sharing.swift:105 ; RootView.swift:80-83).
A-5. MOYENNE. `checklist` des tâches en clair dans CloudKit (SyncTypes.swift:39 `case .task: ["title","details"]`), alors que la politique dit « texte des tâches chiffré ». À faire AVANT le déploiement du schéma en Production.
A-6. MOYENNE. Un partage reçu peut écraser des éléments locaux : NoteLock à numéro fixe, notes, SmartFolder, SmartTaskList (SyncStore.swift:188-230 applyOne ; CloudKitMapping.swift:222-223 ; NoteKeyRing.swift:94). Même constat que D6.
A-7. MOYENNE. File du moteur et syncPending divergent : envois englobés jamais retirés, `prefix(200)` bloqué par des éléments sans fichier, erreur `.other` qui reste dans `registered` (CloudKitSyncService.swift:302-316 ; +Events.swift:84-90,279-281 ; SyncStore.swift:69-70,245-247).
A-8. MOYENNE. dropUnchangedReceivedSaves balaie toute la file à chaque écriture (CloudKitSyncService.swift:280-288 ; SyncStore+Sharing.swift:241-261) : 92 à 95 ms par passage sur Mac avec 10 000 lignes.
A-9. MOYENNE. Renvois sans fin : limitExceeded classé .retry, conflit illisible remis en file (CloudKitMapping.swift:330-338,234-236 ; +Events.swift:235-241,275-276).
A-10. BASSE. Cycle de dossiers ou 3e niveau invisible (SpaceTree.swift:19-24,40-43). Même constat que H6.
A-11. BASSE. Dernier qui écrit gagne selon l'horloge pour un champ modifié des deux côtés (SyncMerge.swift:73-78,100-110) : checklist, details, trousseau. Voulu (D30, D97).
A-12. BASSE. cancelOperations attendu depuis handleEvent du même moteur (+Events.swift:117,134,161 ; CloudKitSyncService.swift:213-218).
A-13. BASSE. shareInfo du propriétaire gardé après changement de compte ou effacement iCloud (CloudKitSyncService.swift:225-230 ; SyncStore+Sharing.swift:92-96,227).
A-14. BASSE. try? setMeta(isEnabled) et markEverythingPending avalés (CloudKitSyncService.swift:128,226-229 ; +Events.swift:163).
Schéma CloudKit : aucun index requis (pas de CKQuery). Manquent dans APPSTORE.md étape 4 : SmartTaskList (name, rules chiffrés ; sortOrder), Task.extraReminders, startMinute, durationMinutes, recurrenceRule, recurrence, checklist, Space.isPinned, Attachment.localFileName, SmartFolder, cloudkit.share. Tous les types : createdAt, updatedAt, deletedAt.

### D, sécurité et confidentialité
D-1. CRITIQUE. Les mots d'une note verrouillée restent dans les segments FTS5 (searchIndex_data) : reproduit avec sqlite3 (secure_delete ne suffit pas). Migrations.swift:80-84, 452-460. Correction : migration `secure-delete` FTS5 + `rebuild`.
D-2. CRITIQUE. Manifeste de confidentialité : FileTimestamp (C617.1) et SystemBootTime (35F9.1) manquent. Même constat que I1.
D-3. HAUTE. Export : plantage avec un calendrier bouddhiste ou hébreu (UInt16 dans ZipWriter.swift:185-188), dates fausses avec japonais, persan, hégirien (ExportDates.swift:6-8). Reproduit avec swiftc. Correction : calendrier grégorien.
D-4. HAUTE. Le propriétaire peut verrouiller une note partagée (NoteEditorContent+Menu.swift:20 ; NoteEditorModel.swift:183-184), contre D113. Versions en clair gardées (NoteVersion.swift:106), copie en conflit en clair possible.
D-5. HAUTE. Copie en conflit d'une note verrouillée : ses fichiers disparaissent avec la purge de l'original (NoteRepository.swift:101-104 ; TrashRepository.swift:188-189).
D-6. HAUTE. NoteLock reçu d'une zone partagée remplace le trousseau local ; `UInt32(iterations)` énorme fait planter (CloudKitMapping.swift:147,245 ; SyncStore.swift:200-228,422 ; NoteLockService.swift:303).
D-7. MOYENNE. Le voile du sélecteur d'apps ne couvre ni Coup d'œil, ni PDF, ni dessin, ni feuilles (NoteLockPresentations.swift:51-56 ; NoteEditorContent.swift:222,291,300).
D-8. MOYENNE. Siri et Raccourcis marchent iPhone verrouillé : pas d'authenticationPolicy (NoteIntents.swift:113-168).
D-9. MOYENNE. Exports déchiffrés (tmp/Exports) et tmp/Annotations pas effacés au reverrouillage (NoteEditorContent+Export.swift:92 ; NoteExport.swift:36-44 ; RootView.swift:42 ; PDFAnnotationView.swift:14-22).
D-10. MOYENNE. Sans titre, la première ligne devient un titre en clair au verrouillage (NoteEditorModel.swift:185-188). Voulu (D96).
D-11. BASSE. Clé ouverte gardée quand le mot de passe ouvre une autre clé (LockedNoteView.swift:78-95).
D-12. BASSE. Ajout Siri : verrou vérifié hors transaction (NoteRepository+Quick.swift:46-51).
D-13. BASSE. Raccourci perd sa note au-delà des 50 récentes (NoteIntents.swift:95-99 ; NoteRepository.swift:176-189).
D-14. BASSE. CSV : `;` non mis entre guillemets (TaskExport.swift:129-137).
Vérifié : nonces, PBKDF2, morceaux chiffrés, trousseau, chemins des pièces jointes, zip (noms, UTF-8, CRC, gardes), CSV formules, liens profonds, documents reçus, journaux, pas de Spotlight.

### I, StoreKit et conformité
I-1. CRITIQUE. Manifeste incomplet (= D2). Symboles vus dans le binaire Release.
I-2. HAUTE. groupID 21482910 en dur (EntitlementService.swift:12,76 ; PlusSubscriptionView.swift:30,206 ; test :59). Correction : SubscriptionStoreView(productIDs:), manageSubscriptionsSheet sans groupe, statut par Product.subscription?.status.
I-3. HAUTE. Fiche : pas de lien vers les conditions d'utilisation, pas d'URL d'assistance, URL de politique à héberger, étape 7 incomplète (abonnements joints à la version, captures de relecture, contrat Paid Apps), notes de relecture sans le chemin vers Plus.
I-4. HAUTE (confiance moyenne). NSPhotoLibraryAddUsageDescription absente : « Enregistrer l'image » depuis Coup d'œil (NoteEditorContent.swift:222). À essayer sur simulateur.
I-5. HAUTE (confiance faible). NSSpeechRecognitionUsageDescription peut-être requise (AudioTranscriber.swift:36-71).
I-6. MOYENNE. Politique introuvable hors écran d'abonnement (= H4).
I-7. MOYENNE. Fiche périmée : tâches signalées, proposition de rangement, mot-clé projets, captures du 4 novembre, liste des autorisations, phrase sur le chiffrement trop forte.
I-8. MOYENNE. Politique : date et contact à compléter, rien sur Calendrier ni Face ID.
I-9. BASSE. Repli hors ligne : période de grâce refusée (EntitlementService.swift:91-92).
I-10. BASSE. Achat depuis l'écran : pas de finish(), .pending muet, updates après refresh() (PlusSubscriptionView.swift:40-45 ; EntitlementService.swift:36-44).
I-11. BASSE. Recherche dans les médias gratuite dans « Lier une note » (TaskNotePickerSheet.swift:83).
I-12. BASSE. Abonné envoyé vers l'écran d'abonnement depuis la recherche au démarrage (MediaMatchesHint.swift:19).
Vérifié : Transaction.updates au lancement, vérification, révocation, restauration, 11 fonctions enforced gardées, clés d'usage traduites, CKSharingSupported, TestLaunch, catalogues sans texte provisoire, PRIVACY.md = PrivacyPolicyView, manifeste GRDB vide à juste titre.

### Restent
B (base) et C (recherche) interrompus en cours. J (web) interrompu. E (éditeur), F (pièces jointes), G (tâches) jamais repris.

### H, app, listes, dossiers, réglages
H-1. MOYENNE. Tri par titre : environ 1,5 s sur le fil principal à chaque mise à jour avec 10 000 notes (NoteSort.swift:24 ; NoteListItem.swift:65-67 ; NoteCollectionModel.swift:35-36,79-83). Aussi SpacesView.swift:196 (library.count(of:) dans body).
H-2. = A2 (écran d'erreur figé, IntentServices.current reste nil).
H-3. MOYENNE. SpaceEditorModel.update met parentId à nil quand le parent est à la corbeille, puis enregistre (SpaceEditorModel.swift:51-55) : contre D20.
H-4. = I6 (politique de confidentialité absente des Réglages).
H-5. MOYENNE (confiance faible). La ligne d'ajout rapide disparaît avec le focus (SpaceDetailView.swift:186,203-207) : assertion UICollectionView (D110).
H-6. = A10.
H-7. BASSE. Sous-dossier épinglé cochable mais jamais supprimé (SpacesView.swift:84-86,131,265).
H-8. BASSE. Écran d'étiquette : « Effacer » retire l'étiquette elle-même (NoteCollectionView.swift:44,261,268-270,291).
H-9. BASSE. « Ranger dans » échoue en silence avec la vibration de réussite (ItemActions.swift:38-46 ; NoteRepository.swift:265-268).
H-10. BASSE. NSCache des vignettes sans limite (NoteThumbnail.swift:29).
H-11. BASSE. Purge de la corbeille selon l'horloge de l'appareil qui supprime (TrashRepository.swift:205-208).
H-12. BASSE. SharePreview("Mes données Minglezy") reste en français (SettingsView.swift:292).
H-13. BASSE. « Supprimer de iCloud » au lieu de « d'iCloud » (SettingsView.swift:371).

### B, base, modèles, dépôts, rappels
B-1. HAUTE. Rangement refusé (dossier reçu) : chaque enregistrement suivant échoue, tout ce qui est écrit dans la séance est perdu sans message (TaskEditorModel.swift:306-308 ; NoteEditorModel.swift:269-272, saveFailed jamais affiché ; SpacePickerSheet.swift:24 ; ShareResolver.swift:94). Lié à H9.
B-2. MOYENNE. « Le dernier vendredi » devient « le quatrième » à chaque enregistrement (TaskEditorModel.swift:285-287), contre D145.
B-3. MOYENNE. Échéance « jour » stockée comme instant : elle change de jour dans un autre fuseau, dossier partagé entre fuseaux compris (TaskEditorView.swift:56 ; TaskSections.swift:38 ; TaskCalendar.swift:23 ; TaskFilter.swift:85). Migration nécessaire.
B-4. MOYENNE. Purge de la corbeille selon l'horloge (RootView.swift:34 ; TrashRepository.swift:58-60) : horloge avancée, tout part, sur tous les appareils. Avec H11.
B-5. MOYENNE. Un seul niveau d'imbrication pas revérifié à la restauration ni à la réception (SpaceTree.swift:13,19-24,52). Avec A10, H6.
B-6. = D5 (copie en conflit verrouillée, pièces jointes purgées).
B-7. MOYENNE. Liens vers une note et Siri ne cherchent que dans les 500 notes récentes (NoteRepository.swift:178). Avec D13.
B-8. MOYENNE. Liste avec 10 000 notes : requête 0,5 à 0,65 s (instr sur blocks), sections triées par titre 783 ms sur le fil principal, deux fois par changement (mesuré sur M1). Avec H1.
B-9. BASSE. Mauvais index sans ANALYZE : observeRecent 50 ms au lieu de 0,3 ms (index partiel note(updatedAt) WHERE deletedAt IS NULL, ou PRAGMA optimize).
B-10. BASSE. Tâche avec seulement des extraReminders exclue de refreshAll (TaskRepository.swift:138) : ses rappels ne sonnent plus.
B-11. BASSE. Déclencheur de rappel sans fuseau (ReminderScheduler.swift:184-185).
B-12. BASSE. Rappel à 2 h 30 dérive à 3 h 30 pour de bon après l'heure d'été (Recurrence.swift:51).
B-13. BASSE. Ordre des tâches non transitif (TaskSections.swift:91-98).
B-14. BASSE. Tâche neuve perdue si iOS tue l'app avant « Ajouter » (voulu, D131).
B-15. BASSE. Un bloc illisible vide la note, la première frappe écrase le JSON (NoteContent.decode).

### C, recherche, calcul, lecture du texte, transcription, calendrier
C-1. HAUTE. Japonais et chinois : un mot au milieu d'une phrase n'est jamais trouvé, chaque proposition est un seul mot pour unicode61 (Migrations.swift:82 ; SearchRepository.swift:179-183). Mesuré avec sqlite3 : "タワー"* donne 0. Le coréen marche.
C-2. MOYENNE. Hindi découpé en consonnes isolées, faux résultats (Migrations.swift:82, catégories sans M*). Mesuré.
C-3. = D1 (segments FTS5). Mesuré aussi.
C-4. BASSE. Échec passager de Vision enregistré comme texte vide pour de bon (TextRecognizer.swift:128-129 ; AttachmentTextIndexer.swift:67).
C-5. BASSE. PDF scanné de 30 pages lu sans autoreleasepool par page (TextRecognizer.swift:74-81).
C-6. BASSE. Calcul : nombres écrits en Inde (12,34,567) et en Suisse (1’234) refusés alors que MathFormat les écrit ainsi (MathExpression.swift:93,148).
C-7. BASSE (confiance faible). Récursion sans limite de profondeur sur le fil principal (MathExpression.swift:198-292).
Vérifié : MATCH protégé, NFC/NFD, 20 ms pour 10 000 notes sur Mac, recherche annulée et attendue 150 ms, texte des notes verrouillées exclu, calculs extrêmes sans plantage, OCR en vignette de 3000 px, calendrier et suggestions sans course, démo inaccessible en Release.
Non couvert : autorisation de SpeechAnalyzer ; DemoData, Suggestions, AttachmentLibrary, MediaMatchesHint pas lus en entier.

### J, exigences d'Apple vérifiées en ligne (10 et 11 novembre 2026)
- Transcription : SpeechAnalyzer et SpeechTranscriber ne demandent pas l'autorisation de reconnaissance vocale (page Apple « Asking permission to use speech recognition », exemple WWDC25 277). I5 est donc levé, la clé est facultative. À confirmer sur iPhone.
- Envoi : Xcode 26 et SDK iOS 26 exigés depuis le 28 avril 2026 ; SDK iOS 27 en avril 2027. Xcode 27.2 (27B52), sorti le 29 octobre 2026, convient.
- Manifeste : FileTimestamp C617.1 et SystemBootTime 35F9.1 obligatoires (ITMS-91053). Confirme D2 et I1.
- Abonnements : l'identifiant du groupe vient d'App Store Connect, le .storekit local ne monte pas. Description d'un abonnement 45 caractères au plus (l'annuelle en fait 73). Premier abonnement soumis avec la version. Capture de relecture de l'achat. Paid Apps Agreement.
- 3.1.2 : lien vers les conditions d'utilisation (EULA standard d'Apple) obligatoire dans la description ou le champ EULA.
- 2.3.2 : la description doit dire ce qui demande Plus.
- 5.1.1(i) : URL de politique obligatoire dans App Store Connect, accès facile dans l'app conseillé.
- 1.2 (révisée le 16 octobre 2026) : aucune exception pour un partage privé. Conseillé : « Signaler » qui écrit au développeur, quitter et retirer présentés comme blocage, contact publié, phrase dans les notes de relecture.
- 2.4.1 : les relecteurs testent sur iPad en compatibilité.
- Chiffrement : seulement celui d'iOS (CryptoKit, CommonCrypto), donc ITSAppUsesNonExemptEncryption = NO est correct. Aucune déclaration française.
- Âge : 4+ probable. Nouvelles questions à partir du 16 novembre 2026, à remplir avant le 12 janvier 2027 : « Shared Location » (un lieu dans une note partagée ?) et « Dating ». À trancher par Jeff.
- UE : statut de commerçant obligatoire (adresse, téléphone, e-mail publiés sur la fiche).
- Lois sur l'âge aux États-Unis (Texas, Utah, Louisiane ; Californie au 1er janvier 2027) : API Declared Age Range attendue juridiquement, sans effet sur la relecture. Avis juridique conseillé.
- CloudKit : déployer le schéma en Production avant la sortie. aps-environment development est remplacé à l'export. CKSharingSupported présent.
- Captures : au moins une taille iPhone avec Dynamic Island (1206 × 2622), en plus de 1320 × 2868 (page Apple contradictoire).
- iPhone Duo (sorti le 23 octobre 2026) : avec le SDK iOS 27.1 ou plus, la barre d'onglets devient verticale. Tester sur son simulateur. Captures obligatoires en avril 2027.
- Contrat de licence développeur révisé le 13 octobre 2026, à accepter.

### E, éditeur
E-1. HAUTE. Mise à jour reçue pendant une composition (japonais, chinois, coréen, dictée) : reloadKeepingCaret sort sans rien appliquer, mais known avance, et l'enregistrement suivant efface le paragraphe de l'autre (BlockEditorEngine+Content.swift:55 ; NoteEditorModel.swift:109-115 ; NoteEditorContent+Sharing.swift:263). D116.
E-2. HAUTE. Toucher un lien vers une note moins de 0,5 s après la frappe perd la dernière phrase : flush sans captureContent, puis isDirty = false (NoteEditorContent+Links.swift:18 ; NoteEditorModel.swift:242-249,313-316).
E-3. HAUTE. = B15 : décodage tout ou rien (NoteContent.swift:16) ; une note sans titre ouverte puis fermée part même à la corbeille.
E-4. MOYENNE. Genre ou champ de bloc inconnu perdu au premier enregistrement (NoteBlock.swift:331 ; BlockEditorEngine+Content.swift:226-227).
E-5. MOYENNE-HAUTE. Plantage par débordement avec une plage forgée dans une note partagée : span.location + span.length (NoteBlock.swift:272).
E-6. MOYENNE. Cycle de rétention modèle, controller, fermetures de la vue : le modèle d'une note fermée reste en mémoire avec sa clé de verrou (NoteEditorContent.swift:323-328 ; +Plus.swift:13).
E-7. MOYENNE. Images décodées en pleine taille dans l'éditeur et le PDF (NoteEditorContent.swift:140 ; BlockAttachments.swift:76 ; NotePDF.swift:286).
E-8. MOYENNE. Coût par frappe : storage.string copié par paragraphe (BlockEditorEngine.swift:373), restylage complet à chaque mot composé (+Delegate.swift:21), recalculate dès qu'un « = » existe dans la note (+Calc.swift:79).
E-9. BASSE. Texte des liens changé sans point d'annulation : annuler efface de mauvais caractères, ou sort du texte (+NoteLinks.swift:52 ; +Calc.swift:93).
E-10. BASSE. Curseur au milieu d'un emoji après une fusion (+Content.swift:83).
E-11. BASSE. Instantanés d'annulation complets et illimités (+Commands.swift:564-573).
E-12. BASSE. PDF : cellule plus haute qu'une page tronquée (NotePDF.swift:353).

### F, pièces jointes et feuilles de la note
F-1. HAUTE. Remettre une version moins de 10 min après avoir écrit écrase la dernière version au lieu d'en créer une : le texte d'avant est perdu (NoteVersion.swift:118-125 ; NoteEditorModel.swift:208), contre D129.
F-2. HAUTE. Lecture seule : dessin, PDF annoté et graphique modifiables, changements gardés en local et refusés par iCloud sans message (NoteEditorContent+Attachments.swift:295-303 ; PDFAnnotationView.swift:96-104 ; NoteRepository+Attachments.swift:90-106).
F-3. HAUTE. Appel pendant un enregistrement : AVAudioRecorder en pause, « Arrêter » ne fait rien, seule sortie « Annuler » qui efface (AudioRecorderSheet.swift:211-212,246-252). Pas d'observateur d'interruption.
F-4. MOYENNE. Vidéo filmée dans l'app en qualité moyenne par défaut (CameraPicker.swift:25-31).
F-5. MOYENNE. Enregistrement fini mais pas ajouté perdu si iOS tue l'app en arrière-plan (AudioRecorderSheet.swift:81-84).
F-6. BASSE. Lieu ajouté après « Annuler » (PlacePickerSheet.swift:23,102-111).
F-faibles : pièce jointe orpheline si l'image ne se relit pas (+Attachments.swift:196-197) ; double appui sur Enregistrer ; scan de 30 pages sans autoreleasepool (DocumentScanner.swift:35) ; micro accordé plus tard non vu.
Vérifié : images rangées réduites à 1 600 px à l'import (donc E7 et les UIImage(data:) sont bornés), vidéos par fichier, 100 Mo et 2 Go sans lecture en mémoire, PDF abîmé sans plantage, vignettes bornées, ShapeRecognizer sans NaN, Coordinator immuable.

### G, écrans des tâches
G-1. MOYENNE. Le calendrier reste sur hier après minuit : une tâche ajoutée le matin est datée d'hier, en retard (TaskCalendarView.swift:73,157,217). Aucune observation de significantTimeChange dans le dépôt.
G-2. BASSE. Changement de fuseau app ouverte : plus aucun jour choisi (TaskCalendarView.swift:73,117,359).
G-3. BASSE. Abonnement fini : « Ajouter un rappel avant » bloque même le premier rappel gratuit (TaskTimeBlockSection.swift:53-55).
G-4. BASSE. Couper l'échéance efface la règle personnalisée et l'heure, irrécupérables sans Plus (TaskEditorModel.swift:19-24,32).
G-5. BASSE. Liste intelligente supprimée avant l'ouverture : écran vide sans sortie (SmartTaskListView.swift:38,153-156).
G-6. MOYENNE. 5 000 tâches : filtres et tris dans body, terminées lues sans limite (TasksView.swift:72-76,132 ; TaskRepository.swift:310-314).
G-7. BASSE. Événements du Calendrier jamais relus (pas d'EKEventStoreChanged), rien après un refus (CalendarEventsSection.swift:35-66).
