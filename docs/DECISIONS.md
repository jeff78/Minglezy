# Décisions techniques

Chaque décision indique sa date, ce qui a été choisi et pourquoi. Les décisions validées priment sur le brief (`docs/BRIEF.md`) quand elles le contredisent.

---

## D1. Version minimale : iOS 26

*Validée le 3 novembre 2026.*

- **Choix :** iOS 26 comme version minimale (le brief proposait iOS 18).
- **Pourquoi :** fin octobre 2026, iOS 26 et iOS 27 couvrent environ 91 % des iPhone actifs (TelemetryDeck), et iOS 18 environ 6,6 %. Un seul style visuel (Liquid Glass) à tester, et accès sans `#available` à Foundation Models, `SpeechAnalyzer` et `TextEditor` riche.
- **Ce qu'on perd :** surtout les iPhone XS et XR, qui ne peuvent pas installer iOS 26.

## D2. Persistance : GRDB + CKSyncEngine

*Validée le 3 novembre 2026.*

- **Choix :** SQLite via GRDB.swift (migrations versionnées, FTS5), synchronisation CloudKit via `CKSyncEngine`, isolée derrière un protocole dans `MinglezySync`.
- **Pourquoi pas SwiftData :** pas de recherche plein texte, pas de contrôle des conflits, pas de contraintes d'unicité, relations toutes facultatives avec CloudKit. Deux principes non négociables seraient compromis (recherche rapide, aucune perte de données).
- **Portabilité :** le schéma SQLite et les migrations se reprennent tels quels sur Android ou ailleurs ; le transport de synchronisation peut être remplacé sans toucher à l'app.
- **Dépendance tierce :** GRDB.swift (licence MIT, compatible concurrence stricte Swift 6). Aucune alternative Apple n'offre FTS5 et des migrations contrôlées.
- **À prévoir :** pour la fusion « par champ » au jalon 5, conserver la dernière version synchronisée de chaque enregistrement (ancêtre commun), avec les métadonnées CloudKit, dans une table dédiée. Ajouter cette table au jalon 5 est une migration simple, sans données à reprendre puisque l'app n'est pas encore publiée ; les modèles restent ainsi libres de tout détail CloudKit.

## D3. Éditeur : un seul UITextView (TextKit 2) sur un modèle de blocs

*Validée le 3 novembre 2026.*

- **Choix :** un `UITextView` TextKit 2 intégré dans SwiftUI. Chaque paragraphe correspond à un bloc (attribut personnalisé). Cases à cocher et images en `NSTextAttachment` avec fournisseur de vue.
- **Pourquoi :** sélection native sur plusieurs paragraphes, annulation, dictée, correction, VoiceOver et outils d'écriture d'Apple sans travail supplémentaire.
- **Validation :** essai de 1 à 2 jours au début du jalon 1. Critères : frappe fluide sur 5 000 mots, case cochable d'un toucher, insertion d'image, annuler / rétablir, Dynamic Type, VoiceOver, aller-retour blocs JSON ↔ texte sans perte.
- **Repli :** une vue par bloc si TextKit 2 bloque sur les pièces jointes.

## D4. Une seule notion de conteneur : l'espace, de deux types

*Validée le 3 novembre 2026. Remplace le modèle de la section 8 du brief. Les projets sont retirés par D56 : il ne reste que des dossiers.*

- **Choix :** une table `space` avec `kind` (`folder` ou `project`), `status` (pour les projets), `parentId` (un niveau d'imbrication maximum), `sortOrder`, `color`. Les notes et les tâches ont **un seul** `spaceId`. Les tables `folder` et `project` du brief disparaissent.
- **Pourquoi :** un élément ne peut plus être à la fois dans un dossier et dans un projet, ce qui évite la question « où est ma note ? ». Suggestions, déplacement, synchronisation et export (arborescence du `.zip`) deviennent plus simples.
- **Pour l'utilisateur :** un dossier sert à ranger ; un projet a un objectif, ses tâches ouvertes en haut et un statut actif ou terminé. Un dossier peut devenir un projet, et inversement.

## D5. Lancement public au jalon 7, puis Minglezy Plus

*Validée le 3 novembre 2026.*

- **Choix :** publier le MVP gratuitement sur l'App Store dès le jalon 7, avec l'engagement public que rien de gratuit ne deviendra payant.
- **Première offre Plus :** organisation par IA sur l'appareil (Foundation Models), à savoir extraction des tâches d'une note et classement automatique, via `SuggestionProvider`. Elle est accompagnée du scan de documents (VisionKit), disponible sur tous les iPhone. L'écran d'abonnement ne met l'IA en avant que sur les appareils compatibles Apple Intelligence.
- **Les tâches récurrentes restent gratuites**, puisque Rappels d'Apple les offre.

## D6. Rédaction des textes de l'application

*Demandée le 3 novembre 2026.*

- Tous les textes visibles dans l'app (interface, onboarding, suggestions, alertes, états vides, fiche App Store) sont écrits en phrases françaises naturelles.
- Pas de tirets, de deux-points ni de points-virgules inutiles. On écrit « Ta note est enregistrée sur cet iPhone. » plutôt que « Note : enregistrée localement ».
- Cette règle concerne les textes destinés aux utilisateurs, pas le code ni la documentation technique.
- L'app tutoie l'utilisateur (« Appuie sur le bouton plus pour écrire ta première note. »). Décision de Jeff, jalon 1.

## D7. Pas de clés étrangères sur les références synchronisées

*Jalon 0.*

- **Choix :** `spaceId`, `parentId`, `noteId` et `sourceNoteId` sont des colonnes indexées, sans contrainte de clé étrangère.
- **Pourquoi :** CloudKit ne garantit pas l'ordre d'arrivée des enregistrements. Une note peut arriver avant son espace, et une contrainte ferait échouer l'insertion. L'app traite une référence inconnue comme « pas d'espace » jusqu'à l'arrivée de l'espace. Couvert par un test.
- La règle « un seul niveau d'imbrication » est vérifiée par le code de `MinglezyCore`, pas par la base.

## D8. Dates stockées à la milliseconde

*Jalon 0.*

- GRDB stocke les dates en texte UTC à la milliseconde (format par défaut), ce qui permet des comparaisons SQL directes (`dueAt < maintenant`).
- Conséquence : un `Date.now` relu depuis la base peut différer de quelques microsecondes. L'app affiche toujours les valeurs relues depuis la base (observation GRDB), et les tests utilisent des dates fixes.

## D9. Outillage du projet

*Jalon 0.*

- **XcodeGen** génère `Minglezy.xcodeproj` à partir de `project.yml`. C'est un outil de développement, pas une dépendance de l'app. Le `.xcodeproj` généré est commité, car Xcode Cloud en a besoin dès le clonage.
- Un seul package local `Packages/MinglezyKit` regroupe les modules `MinglezyCore`, `MinglezySync`, `MinglezyEditor`, `MinglezyFeatures` et `MinglezyUI` (chacun est une cible distincte, donc les dépendances entre modules restent contrôlées). `MinglezyStore` s'y ajoutera au jalon 8.
- Les dossiers `Folders` et `Projects` du brief sont réunis dans `MinglezyFeatures/Spaces` (D4).
- **SwiftLint** (installé avec Homebrew, en local et dans `ci_scripts/ci_post_clone.sh` pour Xcode Cloud) tourne à chaque build. **swift-format** est fourni avec Xcode (`xcrun swift-format`).
- Chaque module de fonctionnalités a son propre `Localizable.xcstrings` (langue source français) et utilise `bundle: .module`.

---

## Jalon 1 : notes locales

### D3 (suite). Résultat de l'essai de l'éditeur TextKit 2

*Jalon 1.*

L'éditeur `UITextView` TextKit 2 sur modèle de blocs est **validé**. Critères testés sur le simulateur iPhone 17 :

| Critère | Résultat |
|---|---|
| Frappe fluide sur 5 000 mots | Pire frappe sur 30 : 13 ms, vue à l'écran |
| Case cochable d'un toucher | Oui, vérifié par capture (rond plein, texte barré) |
| Insertion d'image | Oui, réduite à la largeur de la ligne |
| Aller-retour blocs et texte sans perte | Oui, couvert par des tests |
| Dynamic Type | Rechargement à chaque changement de taille, non vérifié visuellement |
| VoiceOver | Non testé |
| Annuler et rétablir | Limité, voir ci-dessous |

Points à surveiller :

- **Ouverture d'une note de 5 000 mots : 0,8 s** sur le simulateur d'un Mac, ce qui est trop lent pour un iPhone de trois ans. À optimiser au jalon 7, par exemple en ne créant pas toutes les images de puces au chargement. Les notes courantes ne sont pas concernées.
- **Annuler** : les modifications faites directement dans le texte (Entrée dans une liste, boutons de la barre, case cochée, image) ne sont pas connues de l'historique de UIKit. Il est vidé après chacune pour ne jamais rejouer une action sur des positions fausses. Annuler la frappe de texte simple fonctionne.
- **Mesures sur simulateur** : à refaire sur un vrai iPhone avant la publication.

Règles découvertes pendant l'essai, toutes couvertes par des tests :

- le genre d'un paragraphe se déduit de son premier caractère (puce, case, image) ou de l'attribut d'intertitre ;
- après un changement de structure, le curseur est replacé explicitement après la puce, car UIKit n'envoie aucune notification quand la position ne change pas ;
- une puce qui se retrouve au milieu d'un texte, après une fusion de paragraphes, est retirée ;
- un texte collé à une image est conservé dans un paragraphe séparé à l'enregistrement.

### D10. Enregistrement automatique et notes vides

- Une note neuve n'existe qu'en mémoire. Elle entre en base à la première saisie, 0,5 s après la dernière frappe.
- Elle est aussi enregistrée quand l'app passe en arrière-plan et quand on quitte l'écran.
- Une note laissée vide n'est jamais gardée. Si elle avait déjà été enregistrée, elle part à la corbeille.
- Les notes vides sont aussi exclues de la liste des récentes, au cas où.

### D11. Suppression et corbeille

- Supprimer met `deletedAt` à la date du jour, la note reste en base. L'écran de la corbeille et la purge après 30 jours arrivent au jalon 3.
- En attendant, une note supprimée n'est plus visible dans l'app, mais elle n'est pas perdue.

### D12. Images

- Les images sont réduites à 1 600 pixels au plus grand côté et enregistrées en JPEG (qualité 0,8) dans `Application Support/Attachments`, sous le nom `identifiant.jpg`.
- Le JPEG n'a pas de transparence : une image transparente aura un fond noir. À revoir si le cas se présente.
- Les fichiers d'images supprimées de leur note restent sur le disque. Le nettoyage sera fait avec l'export au jalon 7.

### D13. Bouton de création et navigation

- Le bouton plus est posé sur l'écran racine de Accueil, Tâches et Espaces, pas sur la pile de navigation, pour ne pas flotter sur l'éditeur. Il est absent de l'onglet Recherche, où la barre de recherche occupe déjà le bas de l'écran.
- La création ouvre l'éditeur en plein écran avec le clavier actif. L'appui long qui propose tâche et photo viendra avec le jalon 2.
- La barre d'onglets est masquée dans l'éditeur d'une note.
- Les liens (adresses web, courriels) sont détectés automatiquement et soulignés. Dans l'éditeur, un appui long ouvre le lien, un appui simple place le curseur.

### D14. Tests d'interface

- L'argument de lancement `-reset-data` repart d'une base vide. Il n'est lu que par l'app, jamais par un utilisateur.
- Les captures des tests sont jointes au résultat de test. Pour les extraire : `xcrun xcresulttool export attachments --path <résultat.xcresult> --output-path <dossier>`.

---

## Jalon 2 : tâches et rappels

### D15. Tâches : échéance, priorité, regroupement

- L'**échéance** est une date sans heure, enregistrée au début du jour. Le **rappel** est séparé : une date et une heure précises, choisies librement (champ `reminderAt`).
- Les tâches ouvertes sont regroupées en **En retard, Aujourd'hui, À venir, Sans date**. Dans un groupe, la priorité haute passe d'abord, puis l'échéance la plus proche, puis la plus ancienne.
- La **priorité** a trois niveaux et peut être absente (retour de Jeff : basse et normale se ressemblaient). Dans la liste : drapeau **rouge** pour haute, **orange** pour moyenne, **bleu** pour basse, aucun drapeau sans priorité. C'est le choix par défaut.
- Valeurs enregistrées : 0 aucune, 1 basse, 2 moyenne, 3 haute. Ordre dans un groupe : haute, moyenne, sans priorité, basse. La migration `v2-priorite-aucune` passe les anciennes tâches « normales » (2) à « aucune » (0). La valeur par défaut de la colonne reste 2, sans effet, car l'app écrit toujours la priorité.
- Une tâche du jour dont l'heure est passée n'est pas en retard : seule la date compte.
- Les tâches terminées sont dans une section à part. *Elles étaient limitées aux 30 plus récentes, et le libellé de priorité était écrit : tous deux retirés par D100.*
- L'accueil montre les tâches en retard et celles du jour, au-dessus des notes récentes.
- Une tâche est terminée par la case, ou par balayage. Le balayage propose aussi de la supprimer. Comme pour les notes, la suppression est logique (D11).

### D16. Rappels et notifications locales

- La permission est demandée **la première fois qu'on active un rappel**, jamais au lancement. Si elle est refusée, l'interrupteur reste éteint et une alerte explique comment les réactiver dans les réglages.
- `ReminderScheduling` est un protocole : le vrai planificateur utilise `UNUserNotificationCenter`, les tests utilisent un faux. Chaque enregistrement, fin, réouverture ou suppression d'une tâche réaligne la notification (remplacée ou retirée).
- Aucune notification n'est programmée pour un rappel déjà passé, une tâche terminée ou supprimée. Cette règle est testée sans le système.
- L'app affiche aussi les rappels quand elle est ouverte, sinon ils passeraient inaperçus.
- **Limite connue** : iOS ne garde que 64 notifications locales programmées en même temps. Au-delà, il faudra reprogrammer les plus proches au lancement. À traiter si le cas se présente.
- **Non fait** : toucher une notification ouvre l'app, mais pas la tâche concernée.

### D17. Conversion et lien avec la note d'origine

- « Transformer en tâche » (menu de la note) crée une tâche dont le titre est celui de la note, ou sa première ligne si elle n'en a pas. Le reste du texte devient les détails.
- La note est conservée telle quelle. La tâche garde `sourceNoteId` et propose « Voir la note d'origine ». Si la note a été supprimée, un message le dit.
- Une tâche neuve déjà remplie, comme celle-ci, est enregistrée à la fermeture même si on n'y touche pas.
- La ligne cochable vers tâche et l'élément vers projet sont faits au jalon 3 (voir D23).
- *Retiré par D100 : « Transformer en tâche » et « Transformer la ligne en tâche » n'existent plus.*

### D18. Bouton de création et appareil photo

- Un appui crée ce que l'onglet appelle : une **note** sur Accueil, une **tâche** sur l'onglet Tâches (retour de Jeff : l'appui long seul n'était pas intuitif), et sur Espaces un menu **Dossier ou Projet** (voir D24). Un appui long propose **Note, Tâche ou Photo** sur Accueil et Tâches.
- L'écran vide de l'onglet Tâches a aussi un bouton « Ajouter une tâche ».
- « Photo » ouvre une note neuve avec l'**appareil photo**. S'il n'y en a pas, la photothèque s'ouvre à la place. Le menu de la note propose aussi « Prendre une photo ».
- La permission de l'appareil photo est demandée par le système à la première prise de vue. Le texte affiché est dans `project.yml` (`NSCameraUsageDescription`).
- **Vérifié** : l'appareil photo s'ouvre tout seul depuis le menu. **Non vérifié** : la prise de vue elle-même, car la caméra du simulateur ne produit pas de photo. À essayer sur un vrai iPhone.
- Sur le simulateur d'Xcode 26.6, `isSourceTypeAvailable(.camera)` est vrai : le repli sur la photothèque n'y est donc pas exercé.

---

## Jalon 3 : organisation

### D19. Dossiers et projets

*Les projets sont retirés par D56. Le reste vaut pour les dossiers.*

- Deux niveaux au plus (D4) : à la racine, des dossiers et des projets. Dans un **dossier racine**, d'autres dossiers et des projets. Un projet ne contient pas d'espaces.
- Un dossier qui contient déjà des espaces ne peut ni devenir un projet ni descendre dans un autre dossier. Le dépôt refuse ces rangements (`SpaceError`), et l'éditeur ne les propose pas.
- Les espaces sont classés par nom. Le champ `sortOrder` est réservé pour un classement à la main, qui n'est pas dans le MVP.
- Un projet est « actif » ou « terminé ». La liste des espaces sépare **Dossiers, Projets, Projets terminés**.
- Le contenu d'un espace s'affiche dans cet ordre : espaces qu'il contient, **tâches ouvertes**, **notes**, tâches terminées. Les tâches viennent donc avant les notes, comme le demande le brief.
- Les effectifs sous le nom comptent les notes non vides et les tâches ouvertes rangées directement dans l'espace, pas celles de ses sous-espaces.

### D20. Supprimer un espace ne supprime jamais son contenu

- L'espace part à la corbeille. Ses notes, ses tâches et ses sous-espaces gardent leur rattachement mais s'affichent sans espace (les sous-espaces remontent à la racine). Si l'espace est restauré, tout revient avec lui.
- Quand la purge efface définitivement un espace, ce qui pointait vers lui perd son `spaceId` : rien ne pointe vers un espace disparu.

### D21. Ranger, favoris

- **Ranger en deux gestes.** Depuis une liste : un balayage complet vers la droite, ou un appui long puis « Ranger dans », puis le choix de l'espace. Depuis une note ou une tâche ouverte : le bouton sous le titre (ou la ligne « Espace » d'une tâche), puis le choix.
- Le choix propose « Sans espace », puis tous les dossiers et projets, avec une coche sur l'espace actuel.
- Les **favoris** concernent les notes et les tâches. Le brief ne prévoit `isFavorite` que sur ces deux tables, donc pas sur les espaces. Ils sont dans la section **Favoris** de l'accueil, sous les tâches du jour.
- Ranger ou mettre en favori met `updatedAt` à jour, pour la synchronisation du jalon 5. Effet voulu mais visible : la note remonte dans les récentes.

### D22. Corbeille

- On y accède par l'icône de corbeille de l'onglet Espaces. Elle liste notes, tâches et espaces supprimés depuis moins de 30 jours, avec le nombre de jours restants. Les notes restées vides n'y apparaissent pas.
- **Restaurer en un geste** : le bouton « Restaurer » de la ligne, ou un balayage vers la droite. Une tâche restaurée reprogramme son rappel s'il est encore à venir.
- La **purge** s'exécute à chaque lancement de l'app : ce qui est supprimé depuis plus de 30 jours est effacé pour de bon, avec les images des notes concernées.
- **Pas fait, à décider** : « Supprimer définitivement » et « Vider la corbeille ». Avec la synchronisation (jalon 5), une suppression définitive devra aussi être envoyée aux autres appareils.

### D23. Conversions

*« Transformer en projet » est retiré par D56. La ligne cochable vers tâche reste.*

- **Ligne cochable vers tâche.** Le menu « … » de la note propose « Transformer la ligne en tâche » quand le curseur est dans une case non cochée qui contient du texte. La tâche reprend ce texte, l'espace de la note, et le lien vers la note d'origine.
- La ligne reste dans la note. Cocher la ligne ne termine pas la tâche, et inversement : il n'y a pas de synchronisation entre les deux.
- **Note ou tâche vers projet.** « Transformer en projet » crée un projet du même nom et y range l'élément, qui est conservé. Le projet est créé dans le dossier de l'élément si celui-ci était dans un dossier racine, sinon à la racine.
- Un dossier peut devenir un projet, et inversement, depuis l'éditeur d'espace tant qu'il ne contient pas d'espaces (D4).

### D24. Bouton plus et création dans un espace

*Le menu « Dossier ou Projet » est remplacé par D56 : un appui crée un dossier.*

- Sur l'onglet Espaces, le bouton plus ouvre un menu **Dossier ou Projet** d'un simple appui, puis un petit formulaire pour le nom.
- Dans un espace, le bouton « + » de la barre du haut propose Note, Tâche et Photo, rangées dans cet espace. Dans un dossier racine, il propose aussi Dossier et Projet.
- Le menu « … » d'un espace permet de le modifier, de terminer ou rouvrir un projet, et de le supprimer.

---

## Jalon 4 : recherche

### D25. Index plein texte

- Une table virtuelle FTS5 `searchIndex` (colonnes titre et texte) et une table `searchEntry` qui relie chaque ligne de l'index à son élément (type et identifiant). Les identifiants sont des UUID, alors qu'une table FTS5 veut un entier.
- Des **déclencheurs** SQL sur `note` et `task` tiennent l'index à jour (ajout, modification du titre, du texte ou de la date de suppression, effacement). L'index suit donc toute écriture, quelle que soit son origine : un écran, la synchronisation du jalon 5 ou la purge de la corbeille.
- Sont indexés les éléments **vivants** dont le titre ou le texte n'est pas vide : le titre et le texte brut pour une note, le titre et les détails pour une tâche, terminée ou non. Un élément mis à la corbeille sort de l'index et y revient s'il est restauré. Ranger un élément ou le mettre en favori ne change rien aux résultats.
- Le tokenizer est `unicode61 remove_diacritics 2`, avec des préfixes de 2 et 3 lettres indexés pour accélérer les débuts de mots. La casse et les accents sont ignorés : « ecole », « école » et « ÉCOLE » trouvent tous une note qui contient « École ».
- La migration `v3-recherche` indexe aussi les éléments déjà en base.

### D26. Requête, classement et extraits

- Chaque mot tapé est cherché comme **début de mot** (« dentis » trouve « dentiste »). **Tous les mots sont exigés**, dans n'importe quel ordre.
- Les mots sont mis entre guillemets avant d'être envoyés à FTS5. `AND`, `OR` et `NOT` tapés par l'utilisateur sont donc cherchés comme des mots ordinaires, et les guillemets, tirets, étoiles ou deux-points sont écartés. Aucune saisie ne fait d'erreur.
- Les mots d'une seule lettre sont ignorés, sauf s'il n'y a rien d'autre : « l'école » cherche « école », pas « l ». Une saisie sans mot ne donne aucun résultat.
- Les résultats sont classés par pertinence (`bm25`), le **titre comptant huit fois plus que le texte**. Il y en a 50 au plus.
- Chaque résultat a un extrait d'environ quatorze mots où les mots trouvés sont encadrés par deux caractères d'usage privé, que l'écran met en valeur. Ces caractères ne risquent pas de se trouver dans un vrai texte.
- **Vitesse.** Le brief demande moins de 200 ms pour 10 000 éléments. Un test crée 8 000 notes et 2 000 tâches et garde le meilleur de trois essais par requête, parce que les suites de tests tournent en parallèle et qu'une mesure unique dépend alors de la charge de la machine.

### D27. Écran de recherche

- Le champ de recherche est celui de l'onglet Recherche. Les résultats arrivent 150 ms après la dernière frappe, et une frappe de plus annule la recherche précédente.
- Les résultats sont en deux sections, **Notes** puis **Tâches**. Chaque ligne a une icône, le titre et un extrait de deux lignes au plus, avec les mots trouvés en couleur et en gras. Une note sans titre prend sa première ligne.
- Toucher une note l'ouvre dans l'éditeur. Toucher une tâche ouvre sa feuille, et la recherche est relancée à la fermeture, car la tâche a pu changer.
- Sans saisie, l'écran invite à chercher. Sans résultat, il affiche le message du système « Aucun résultat ».
- **Pas fait, à décider** : chercher le nom des dossiers et des projets, filtrer par type ou par espace, garder un historique des recherches. Le brief demande seulement le titre et le contenu des notes et des tâches.

## Jalon 5 : synchronisation iCloud

### D28. Trois couches, dont une seule parle à CloudKit

- **`SyncStore`** (module `MinglezySync`) dit quoi envoyer, retient ce que le serveur a accepté et applique ce qui vient d'ailleurs. Il ne connaît ni CloudKit ni le réseau, donc il est testé en entier.
- **`CloudKitSyncService`** est un acteur mince, délégué de `CKSyncEngine`. Il traduit les événements du moteur en appels au `SyncStore`. `CloudKitMapping` convertit nos enregistrements neutres (`SyncRecord`) en `CKRecord` et classe les erreurs.
- Les écrans ne voient que le protocole `SyncControlling` (dans `MinglezyCore`) : état affiché, interrupteur, « synchroniser maintenant », « supprimer mes données iCloud ». Les aperçus et les tests utilisent `NoSync`.
- Le brief demandait un faux `CKSyncEngine`. Cette classe ne peut pas être remplacée, donc le faux est un **faux iCloud** (`FakeCloud`, dans les tests) : un serveur en mémoire qui refuse un enregistrement périmé comme CloudKit, garde un journal des changements et peut être coupé du réseau. Chaque `FakeDevice` a sa propre base et fait ce que fait le moteur : envoyer la file puis récupérer les changements.

### D29. La file d'envoi est dans la base, alimentée par des déclencheurs

- La migration `v4-synchronisation` ajoute trois tables. `syncPending` est la file (type, identifiant, opération `save` ou `delete`). `syncRecord` garde la dernière version synchronisée de chaque élément et ses métadonnées CloudKit. `syncMeta` garde l'état du moteur et le réglage « synchroniser ».
- Des **déclencheurs SQL** sur `note`, `task`, `space` et `attachment` remplissent la file à chaque ajout, modification ou suppression. Aucun écran n'a à y penser, et la purge de la corbeille, le rangement ou les modifications en masse sont couverts comme les autres. Une suppression pour de bon devient une opération `delete`.
- Les éléments déjà en base au moment de la migration partent au premier envoi.
- Un élément est retiré de la file quand le serveur l'accepte **et** que sa version locale est toujours celle qui a été envoyée. Modifié pendant l'envoi, il reste dans la file.
- Appliquer un changement venu d'iCloud passe aussi par les déclencheurs, puis retire l'élément de la file dans la même transaction, pour ne pas le renvoyer en écho.
- Les longs textes de l'ancêtre commun sont gardés sous forme d'empreinte SHA-256 : on a seulement besoin de savoir s'ils ont changé.

### D30. Conflits

- Tâches, dossiers et projets : **fusion champ par champ** à partir de la dernière version synchronisée. Un champ modifié d'un seul côté suit ce côté. Un champ modifié des deux côtés prend la modification la plus récente (`updatedAt`). À égalité, on départage sur la valeur elle-même pour que tous les appareils choisissent pareil.
- Notes : le titre et le texte modifiés des deux côtés ne sont **jamais fusionnés**. La version du serveur garde l'identifiant, la version de cet appareil devient une nouvelle note « *titre* (copie en conflit) », ou « Note (copie en conflit) » sans titre. Ses images sont dupliquées pour qu'elle vive sa propre vie. Les autres champs d'une note (espace, favori, corbeille) se fusionnent comme ceux d'une tâche.
- Corbeille contre modification : la note reste à la corbeille avec le nouveau texte, donc récupérable.
- Supprimé sur le serveur mais modifié ici : on garde la version locale et on la renvoie. Un élément purgé ici n'est jamais ressuscité par un changement venu d'ailleurs.
- Sans ancêtre connu (après un changement de compte), toute différence compte comme un conflit. Rien n'est perdu, au pire une copie est créée.
- **L'éditeur ne peut pas écraser une note reçue pendant la frappe.** `NoteRepository.saveEdited` compare la base à la note telle que l'éditeur la connaissait : si la date a changé et que le contenu n'est plus le même, la frappe continue dans une copie en conflit. Un changement qui ne touche pas au contenu, comme un favori, n'est pas un conflit.
- Les tâches n'ont pas cette protection : l'écran d'une tâche réécrit tous ses champs, donc une modification venue d'ailleurs sur un champ que tu n'as pas touché peut être annulée si la feuille était ouverte au même moment. Cas rare, à reprendre si cela se voit.

### D31. Ce qui voyage, et comment

- Zone CloudKit « Minglezy » dans la base **privée**. Un enregistrement par élément, nommé par son UUID, avec le type `Note`, `Task`, `Space` ou `Attachment`.
- Les **textes de l'utilisateur** (titre et contenu d'une note, titre et détails d'une tâche, nom d'un espace) passent par `encryptedValues` : chiffrés de bout en bout, même Apple ne peut pas les lire. Les dates, états et liens restent des champs ordinaires.
- Le texte brut d'une note et le nom du fichier d'une image se déduisent du reste et ne voyagent pas.
- Les **images** voyagent en `CKAsset` dans l'enregistrement de la pièce jointe. Une image dont le fichier manque n'est pas envoyée. À la réception le fichier est copié dans le dossier des images avant d'écrire la ligne en base. Une note peut arriver avant ses images, qui apparaissent quand elles arrivent.
- Une note, une tâche ou un espace reçu déclenche les mêmes effets qu'une écriture locale : index de recherche tenu à jour, rappel reprogrammé.

### D32. Comptes, quota, réseau

- Le moteur ne démarre que si un compte iCloud est disponible. Sinon l'app fonctionne en local et les réglages disent pourquoi (pas de compte, iCloud limité). Elle écoute `CKAccountChanged` pour démarrer dès qu'un compte arrive.
- **Changement ou fin de compte : les données locales sont conservées, jamais effacées.** Le moteur oublie ce qu'il savait du serveur et remet tout en file ; tout part vers le nouveau compte et se fusionne avec ce qu'il contient. L'exemple d'Apple efface les données locales dans ce cas, ce qui contredit « aucune perte de données ». Contrepartie à connaître : sur un iPhone prêté ou revendu sans réinitialisation, les notes de l'ancien utilisateur partiraient vers le compte du nouveau.
- Stockage iCloud plein : message dans les réglages, les changements restent dans la file, l'app reste entièrement utilisable.
- Réseau : `NWPathMonitor` affiche « hors ligne ». Les erreurs passagères sont réessayées par `CKSyncEngine`.
- Erreurs d'envoi : conflit (fusion puis nouvel envoi), élément inconnu du serveur (renvoyé comme neuf), zone absente (créée puis nouvel envoi).
- **Supprimer mes données iCloud** efface la zone CloudKit, coupe la synchronisation et laisse les données sur l'iPhone. Les autres appareils s'arrêtent aussi (état « données iCloud supprimées depuis un autre appareil ») sans rien effacer. Réactiver l'interrupteur renvoie tout. Si l'effacement échoue, par exemple sans réseau, rien n'est changé et une alerte l'explique.

### D33. Réglages, tests et ce qui reste à vérifier

- Le bouton d'engrenage de l'accueil ouvre les **Réglages** : interrupteur, état en une phrase, « Synchroniser maintenant », « Supprimer mes données iCloud » avec confirmation. Il y avait au plus quatre onglets à garder, donc les réglages ne sont pas un onglet.
- Les tests d'interface (`-reset-data`) utilisent `NoSync` et ne touchent jamais iCloud. Un test relance l'app avec le vrai service sur un simulateur sans compte iCloud : l'app reste utilisable et le dit.
- 51 tests couvrent la fusion, la file, la correspondance CloudKit (dont le chiffrement et les erreurs) et vingt scénarios à deux appareils : premier échange et réinstallation, hors ligne puis retour du réseau, champs différents, même champ, conflit de contenu avec copie et images, corbeille contre modification, purge, élément perdu par le serveur, changement de compte. Casser volontairement la copie en conflit fait échouer trois d'entre eux.
- **Non vérifié, car cela demande iCloud et un compte développeur** : le comportement réel de `CKSyncEngine` (événements, nouvelles tentatives, notifications silencieuses), la création du schéma CloudKit et la zone, le chiffrement par `encryptedValues` côté serveur. Le code d'adaptation est écrit d'après les en-têtes du SDK mais n'a jamais parlé à iCloud.
- **À faire par Jeff avant l'essai sur appareil** : choisir l'équipe de signature dans Xcode, créer le conteneur `iCloud.com.minglezy.app` (Signing & Capabilities, iCloud, CloudKit), essayer avec deux iPhone connectés au même compte, puis déployer le schéma de Development vers Production dans la console CloudKit avant la première version TestFlight.

## Jalon 6 : premier lancement

### D34. Bienvenue, modèle, première note

- Au tout premier lancement, deux écrans : une **bienvenue** (une phrase et un bouton « Commencer »), puis le **choix d'un modèle** (Personnel, Études, Travail, Projets, Espace vide). L'espace vide est la façon d'ignorer le choix. Aucun compte, aucun formulaire, aucune permission.
- Le choix mène **directement dans une note vide, clavier ouvert**. Le modèle a créé en arrière-plan quelques dossiers (deux ou trois, plus un projet pour « Projets ») et une **note d'exemple** « Bienvenue dans Minglezy » qui montre titres, puces et case à cocher. Elle est sans espace, donc visible dans les récentes.
- La bienvenue ne revient jamais. Elle est sautée si l'iPhone a déjà des données (réinstallation avec iCloud, essais précédents). Si la synchronisation apporte des données après le premier lancement, la bienvenue a déjà été vue : elle reste un simple accueil, rien n'est écrasé.
- Principe « aucun écran bloquant avant la première note » : la bienvenue demande un seul toucher, et le choix d'un modèle est ignorable. Le brief décrit bien ces deux écrans (section 6), le principe est donc lu comme « rien d'obligatoire à configurer ».
- Les noms de dossiers des modèles sont des données de l'utilisateur, en français pour l'instant. Ils ne passent pas par le catalogue de chaînes.
- Tests d'interface : `-reset-data` saute la bienvenue pour garder les parcours existants, `-first-launch` la montre.

### D35. Suggestions locales

- `SuggestionProvider` est un protocole (une note et son contexte donnent au plus une suggestion). `RuleBasedSuggestionProvider` l'implémente sans IA ni réseau. Une IA embarquée s'y branchera plus tard (D5).
- Une seule suggestion à la fois, dans cet ordre : **date** dans le texte (tâche avec échéance), puis **cases à cocher** non cochées (une tâche par case). *Les propositions de rangement (mot du titre, espace récent) ont été retirées, voir D126.*
- La date est lue par `NSDataDetector`. Seules comptent les dates d'aujourd'hui ou à venir qui contiennent un chiffre (« 12 mars », « 2030-05-14 »). Les mots seuls, comme « mai », « dimanche » ou « demain », ne sont pas retenus : leur lecture dépend de la langue du système et n'a pas pu être vérifiée.
- Une note dont des tâches ont déjà été créées n'en reçoit plus de tâches.
- **Quand** : à la sortie d'une note **modifiée** pendant l'ouverture. Une note seulement lue ne déclenche rien. La suggestion s'affiche dans un bandeau sous forme de capsule de verre juste au-dessus du bouton plus, avec un bouton d'action et une croix.
- **Ignorer sans conséquence** : la croix, ou douze secondes sans réponse, ferment le bandeau. Une suggestion ignorée ne revient pas pour la même note et le même type (liste gardée sur l'appareil, 300 entrées au plus).
- Accepter crée les tâches avec le lien vers la note d'origine et l'espace de la note. La note est conservée.

## Jalon 7 : export et publication

### D36. Export

- Réglages, « Exporter mes notes et mes tâches » : un `ShareLink` propose un fichier ZIP dans la feuille de partage iOS. L'archive est construite **à ce moment-là** (`Transferable` avec `FileRepresentation`), sur l'appareil, sans réseau.
- Contenu : `Notes/` reprend l'arborescence des dossiers et des projets (deux niveaux, D19) avec un fichier `.md` par note, `Images/` garde les images, `Taches.md` et `Taches.csv` contiennent toutes les tâches. Les éléments à la corbeille et les notes vides n'y figurent pas.
- Une note en Markdown : métadonnées en tête (création, modification, favori) puis titre, intertitres `##`, puces `-`, cases `- [ ]` et `- [x]`, images `![](../Images/…)` avec le bon nombre de `../`. Un texte qui commence comme du Markdown (« - », « # », « 1. ») est protégé par une barre oblique inverse. Une image dont le fichier manque est omise sans casser la note. Sous-intertitres, listes numérotées, citations, blocs de texte, styles et tableaux : voir D73 à D75 et D77.
- Noms de fichiers : caractères interdits remplacés, points en tête retirés, 80 caractères au plus, doublons numérotés sans tenir compte de la casse (« Idée », « Idée 2 »). Une note dans un espace disparu va à la racine de `Notes/`.
- CSV selon la RFC 4180, en UTF-8 avec marque d'ordre des octets pour qu'Excel lise les accents. Dates en ISO 8601 en heure locale. Une échéance est un début de jour local : elle est écrite avec le calendrier local, pas en UTC, sinon elle glisserait d'un jour.
- **Écrivain ZIP maison** (`ZipWriter`, environ 150 lignes, aucune dépendance) : deflate par le framework Compression, stocké tel quel quand la compression ne gagne rien (JPEG), noms déclarés en UTF-8. Vérifié par un lecteur indépendant dans les tests, **et par `unzip -t` sur le Mac** (accents des noms compris).
- Limites du format ZIP classique : 65 535 entrées et 4 Go. Au-delà, l'export échoue au lieu de produire une archive illisible. Cela couvre largement 10 000 notes.
- Le nettoyage des images de notes supprimées, annoncé en D12, n'est pas fait : la purge de la corbeille efface déjà les images des notes purgées, et un fichier d'image retiré d'une note encore vivante reste sur le disque (sans effet sur l'export, qui part des blocs).

### D37. Accessibilité

- `AccessibilityTests` lance l'audit automatique d'Apple (`performAccessibilityAudit`) sur Accueil (vide, avec contenu, en très grand texte), Tâches, Espaces, Recherche, Réglages, éditeur, bienvenue et choix du modèle.
- **Corrigé** : le corps de la note n'avait aucune étiquette VoiceOver ; le texte secondaire en gris système (environ 3,3 pour 1) est remplacé dans mes vues par `.readableSecondary` (4,5 pour 1 au moins, clair et sombre) ; les titres de lignes étaient coupés en « Réunion d… » aux tailles d'accessibilité, `adaptiveLineLimit` les laisse s'étendre ; le bouton « Commencer » est plein et non en verre, car le verre faisait chuter le contraste du texte blanc.
- **Écarté, avec la raison dans le code du test** : « texte coupé » et « Dynamic Type » se déclenchent à tort sur des composants système (légendes de réglages, états vides) dont le texte passe en entier sur plusieurs lignes, vérifié sur capture. Les contrastes « presque réussis » (titres de section système), le bouton « Terminé » dessiné par le système sur du verre, les contrôles désactivés et la date relative qui change pendant l'audit sont ignorés. « Texte coupé » reste actif sur l'accueil.
- **Non vérifié** : VoiceOver avec un vrai lecteur d'écran, l'ordre de lecture, les très grandes tailles hors de l'accueil. Les zones tactiles d'au moins 44 pt sont couvertes par l'audit.
- Un test vérifie que le bouton plus reste en bas à droite : une capture avait montré qu'il se **centrait** quand le bandeau de suggestion était absent, car la pile qui les porte se réduisait à la largeur du bouton.

### D38. Performances mesurées

| Mesure | Résultat |
|---|---|
| Ouverture d'une note de 5 000 mots, à l'écran | 137 ms (le jalon 1 notait 0,8 s) |
| Liste de 1 000 puces et cases à l'écran | 154 ms |
| Pire frappe sur 30 dans une note de 5 000 mots | 2 ms |
| Recherche sur 10 000 éléments | voir D26 |

- Ces chiffres viennent d'un simulateur sur un Mac récent. **Le démarrage à froid jusqu'à la saisie en moins d'une seconde sur un iPhone de trois ans reste à mesurer sur l'appareil** (principe de la section 3 du brief). Architecturalement, rien n'attend le réseau au lancement : la base s'ouvre en local et la synchronisation démarre ensuite en tâche de fond.
- Les marqueurs de puces ne sont pas mis en cache : à 154 ms pour 1 000 lignes, ce n'est pas nécessaire.

### D39. Rappels : une file qui ne bloque jamais

- En montant les données d'exemple, l'appel système `removePendingNotificationRequests` a **bloqué un fil** sur un simulateur, et avec lui l'enregistrement de toutes les tâches suivantes. La base et la synchronisation ne doivent jamais dépendre de la réactivité du démon de notifications.
- `SystemReminderScheduler` passe donc par une **file séquentielle** (acteur) : l'appelant rend la main tout de suite, chaque demande est traitée dans l'ordre. Elle ne touche au système que si les notifications sont **autorisées** (D16 : la permission n'est demandée qu'au premier rappel choisi). Une tâche reçue d'iCloud ou installée par un modèle ne programme donc rien si l'utilisateur n'a pas encore accepté.
- **Limite** : si la permission est accordée plus tard, les tâches déjà présentes ne sont pas reprogrammées. À traiter avec la limite des 64 notifications (D16).

### D40. Préparation de la publication

- Version 1.0.0, clés de version de l'`Info.plist` branchées sur les réglages, `PrivacyInfo.xcprivacy` (aucun suivi, aucune donnée collectée, `UserDefaults` avec la raison `CA92.1`), icône 1024 px sans transparence (dessinée par script, voir `docs/APPSTORE.md`), fiche App Store et brouillon de politique de confidentialité dans `docs/`.
- **Captures d'écran** produites par `ScreenshotTests` à partir de données d'exemple (`DemoData`, argument `-demo-data`), au format 6,9 pouces. Elles sont dans `docs/appstore/screenshots`.
- **Archive Release pour appareil, sans signature : réussie** (`xcodebuild archive … CODE_SIGNING_ALLOWED=NO`). Elle n'a pas été signée ni envoyée : il faut l'équipe de signature (liste dans `docs/APPSTORE.md`).
- **Non fait** : l'icône n'est pas une création de designer, le texte de la fiche n'a pas été relu par toi, aucune version anglaise.

### D41. Arguments de lancement réservés aux tests

Jamais lus par un utilisateur : `-reset-data` (base vide, sans iCloud, sans bienvenue), `-first-launch` (montre la bienvenue), `-demo-data` (données d'exemple), `-fake-plus` et `-fake-plus-off` (Plus actif ou non, sans dépendre de l'état StoreKit du simulateur), `-fake-ai` et `-fake-ai-off` (IA aux réponses fixes, ou éteinte).

## Jalon 8 : Minglezy Plus

### D42. Où vit quoi

- `MinglezyStore` (StoreKit 2, écran d'abonnement) et `MinglezyAI` (Foundation Models) sont deux modules distincts du package. `MinglezyCore` ne connaît ni l'un ni l'autre : il porte seulement les ports `EntitlementProviding` et `TaskExtracting`, avec leurs versions neutres (`NoEntitlements`, `NoTaskExtractor`) et celles des tests (`ManualEntitlements`, `CannedTaskExtractor`).
- `EntitlementService` est la seule source de vérité sur Plus. Les écrans interrogent `services.entitlements`, jamais StoreKit. Seules les vues StoreKit (écran d'abonnement, gestion de l'abonnement) vivent dans `MinglezyStore`.

### D43. Produits et prix

- Groupe « Minglezy Plus », deux formules : `com.minglezy.plus.monthly` à 2,99 € par mois et `com.minglezy.plus.yearly` à 24,99 € par an avec **7 jours d'essai gratuit** (offre d'introduction). Ce sont les hypothèses du brief.
- Le fichier `StoreKit/Minglezy.storekit` décrit ces produits pour le simulateur et les tests, sans compte sandbox. Il est branché sur le schéma (lancement et tests). Je l'ai écrit à la main d'après le format d'Xcode (version 3.0) : il se charge et sert bien les produits. Tu peux l'ouvrir et le modifier dans Xcode.
- **À faire avant la publication** : créer ces deux abonnements dans App Store Connect avec ces identifiants, puis **remplacer `PlusProducts.groupID` par l'identifiant numérique réel du groupe** donné par App Store Connect. La valeur actuelle (`21482910`) est celle du fichier local et ne fonctionnera pas en production.

### D44. Droits d'accès

- L'accès est lu dans le **statut du groupe d'abonnement** : abonné ou en période de grâce de facturation donnent accès, expiré ou remboursé non. Sans réseau, on se rabat sur les transactions vérifiées gardées sur l'appareil. L'état est relu à chaque `Transaction.updates` (renouvellement, achat ailleurs, remboursement) et après un achat dans l'écran d'abonnement.
- « Restaurer les achats » appelle `AppStore.sync()`. Il est dans les réglages et sur l'écran d'abonnement.
- Sept tests (achat annuel et mensuel, expiration, remboursement, restauration, produits, prix, essai) tournent dans un **bundle de tests hébergé par l'app** : les tests de package sans application hôte ne reçoivent aucun produit de StoreKitTest. Chaque test vide ses transactions à la fin, sinon les tests d'interface verraient un vrai abonnement.
- Particularités de l'environnement de test : l'expiration met parfois jusqu'à 15 secondes à se refléter, et `Product.price` ressort tronqué (2 au lieu de 2,99) en locale française, alors que `displayPrice` est juste. Les tests attendent l'état voulu et vérifient le prix affiché.

### D45. Écran d'abonnement

- Il n'apparaît que sur demande : un toucher sur une fonction Plus sans abonnement, ou « Découvrir Minglezy Plus » dans les réglages. Jamais avant la première note, jamais au lancement.
- `SubscriptionStoreView` affiche les formules, le prix, la durée et l'essai gratuit venus de l'App Store, avec le bouton de restauration de StoreKit et les liens vers les conditions et la confidentialité, comme l'exige la règle 3.1.2.
- Les conditions pointent vers **le contrat de licence standard d'Apple**, utilisable tel quel. La **politique de confidentialité** doit être hébergée (brouillon dans `docs/PRIVACY.md`) et `PlusLinks.privacyPolicy` est à mettre à jour avec l'adresse réelle.
- L'IA n'est mise en avant que sur un iPhone compatible Apple Intelligence (D5). Le message « fin d'abonnement sans perte » figure sur l'écran et dans les réglages : on garde tout ce qu'on a créé, on peut le lire et l'exporter.

### D46. Les deux premières fonctions Plus

- **Extraire les tâches d'une note** (menu de la note) avec l'IA de l'iPhone (Foundation Models, aucune donnée ne quitte l'appareil). Le modèle répond par une structure guidée (`@Generable`) : titre court et date au format AAAA-MM-JJ, que le code relit et refuse si elle est impossible. L'utilisateur **coche ce qu'il garde** avant toute création, les tâches sont reliées à la note d'origine et rangées dans son espace, la note n'est pas modifiée.
- Elle passe par un protocole `TaskExtracting` et non par `SuggestionProvider` : elle se déclenche à la demande et propose plusieurs tâches, alors que `SuggestionProvider` rend au plus une suggestion automatique. C'est une précision de D5.
- **Mesuré avec le vrai modèle** (le simulateur utilise celui du Mac) : sur une note de test, il a trouvé « Envoyer le devis au client » et « Réserver la salle », mais **la première lecture a pris 28 secondes**. L'écran l'annonce (« Cela peut prendre une demi-minute la première fois ») et se ferme sans rien créer si on l'abandonne. Le modèle a attribué une tâche de Marie à l'auteur : c'est pour cela que tout se décoche.
- Sans IA (iPhone non compatible, Apple Intelligence éteint, modèle en préparation), une explication précise remplace l'écran, et la fonction ne coûte rien.
- **Scanner un document** (VisionKit) ajoute les pages à la note comme des images. D5 le place dans la première offre Plus, alors que le brief (section 5) le range en phase 2 : la décision validée prime. *Il est devenu gratuit avec D83.* **Non vérifié** : le scanner n'existe pas sur le simulateur, la fonction y est masquée, le code n'a jamais tourné.
- Plus ne réserve rien de ce qui existe déjà : notes, tâches, espaces, recherche, synchronisation iCloud, export, tâches récurrentes restent gratuits (D5).
- *L'extraction des tâches par IA est retirée par D100, avec le module `MinglezyAI`. Plus ne propose plus rien : voir D100.*

## Revue de sécurité et de fiabilité

*Proposées le 4 novembre 2026, à valider par Jeff. Elles précisent D10, D30, D32, D33, D36, D39, D41 et D44. D54 remplace le point de D45 sur l'adresse de la politique de confidentialité.*

### D47. Arguments de test absents de l'app publiée

- **Choix :** les arguments de D41 passent par `TestLaunch` (cible de l'app), qui ne les transmet qu'en configuration Debug. En Release, la liste est vide. `OnboardingState.shouldShow` ne lit plus `ProcessInfo` lui-même, l'app lui passe les arguments.
- **Pourquoi :** ils étaient lus dans l'app publiée. `-fake-plus` ouvrait Minglezy Plus sans payer, `-reset-data` effaçait la base et les images, `-demo-data` mêlait des données d'exemple à celles de l'utilisateur et les envoyait vers son iCloud. Une app iPhone peut être lancée avec des arguments sur un Mac à puce Apple (`open … --args`), ce que l'App Store autorise par défaut, ou sur un iPhone débridé.
- Les tests d'interface tournent en Debug : rien ne change pour eux.

### D48. Effacer ses données iCloud reste définitif

- « Supprimer mes données iCloud » arrête le moteur **avant** d'effacer la zone. Un envoi en cours tombait sur la zone effacée et la faisait recréer avec toutes les notes. Si l'effacement échoue, la synchronisation reprend comme avant.
- `userDeletedZone` (données effacées depuis les réglages iCloud de l'iPhone) arrête la synchronisation au lieu de recréer la zone, comme Apple le demande. Avant, cette erreur était traitée comme une zone à créer.
- `zoneNotFound` pour un élément que le serveur a déjà eu (sa dernière version synchronisée est connue) veut dire que la zone a été effacée depuis un autre appareil : même arrêt, état « données iCloud supprimées depuis un autre appareil » (D32). Sans version connue, au premier envoi ou après un changement de compte, la zone est créée comme avant.
- **Contrepartie :** après une remise à zéro de l'environnement de développement CloudKit, il faut rallumer la synchronisation à la main.

### D49. Synchronisation, deux trous bouchés

- Un élément modifié pendant son envoi restait dans la file sans être redonné au moteur, qui l'avait oublié avec l'envoi réussi. Il ne partait qu'à la prochaine écriture ou au prochain lancement, et la dernière frappe d'une note manquait sur les autres appareils. La file est maintenant redonnée au moteur à la fin de chaque envoi.
- Des changements reçus mais non appliqués (disque plein, erreur de la base) étaient perdus pour cet iPhone, car le moteur les croyait reçus. Son état n'est alors plus enregistré, et le prochain démarrage relit toute la zone. Les versions connues sont gardées, donc rien n'est dupliqué. **Limite :** une suppression manquée ne revient pas avec cette relecture.

### D50. Enregistrement automatique sans perte

- GRDB abandonne une écriture lancée dans une tâche annulée (`CancellationError`). Fermer une note, une tâche ou un espace annulait l'attente de l'enregistrement automatique, et avec elle l'écriture en cours : la dernière frappe pouvait être perdue. Les enregistrements passent maintenant par `SaveQueue` : un seul à la fois, chacun dans sa propre tâche que rien n'annule.
- Deux enregistrements simultanés d'une note partaient de la même version connue. Le second prenait le premier pour une modification venue d'ailleurs et créait une copie en conflit (D30). Ils se suivent désormais, et ce qui est saisi pendant une écriture n'est plus écrasé par la version que renvoie la base.
- Après une copie en conflit, le champ du titre affiche le titre de la copie. Avant, l'enregistrement suivant lui remettait l'ancien titre et plus rien ne la distinguait de l'original.
- `saveEdited` garde un favori ou un rangement fait ailleurs pendant l'édition, sauf si l'éditeur l'a changé lui aussi. D30 l'annonçait, mais l'enregistrement le défaisait.
- Supprimer une note neuve pendant son premier enregistrement la laissait en dehors de la corbeille : la suppression attend maintenant la fin de l'écriture.
- Couvert par la nouvelle cible `MinglezyFeaturesTests` : six tests, qui échouent tous sur l'ancienne version de `NoteEditorModel`.
- **Leçon :** ne jamais annuler une tâche qui écrit en base, seulement celle qui attend.

### D51. Export, rappels, abonnement

- **CSV :** un champ qui commence par `=`, `+`, `-`, `@`, une tabulation ou un retour chariot reçoit une apostrophe en tête. Sans elle, un tableur l'exécute comme une formule (injection de formule, par exemple un texte collé depuis un courriel ou un titre proposé par l'IA), et Excel transformait déjà « +33 6… » ou « - acheter du pain » en erreur. Excel masque l'apostrophe, Numbers peut l'afficher.
- **Noms de fichiers de l'archive :** 200 octets au plus, en plus des 80 caractères de D36. Un titre en hindi ou en emoji donnait un nom de plus de 255 octets, impossible à extraire sur macOS, Linux ou Windows.
- **Archives temporaires :** chaque export laissait une copie complète des notes et des images dans le dossier temporaire, y compris de ce qui a été supprimé depuis. Elles sont rangées dans `tmp/Exports` et effacées au lancement suivant.
- **Rappels :** la notification d'une tâche est aussi retirée quand les notifications ont été coupées depuis. iOS garde les rappels programmés, et une tâche terminée ou supprimée entre-temps sonnait le jour où elles étaient réautorisées. Seul l'état « jamais demandé » ne touche toujours pas au système (D16, D39).
- **Abonnement :** si l'App Store ne renvoie aucun état pour le groupe, par exemple tant que `PlusProducts.groupID` n'est pas l'identifiant réel (D43), l'accès se lit dans les transactions vérifiées au lieu d'être refusé à un abonné.
- **Extraction des tâches :** un second toucher sur « Créer » ne crée plus les tâches deux fois.

### D52. Longues notes vers iCloud

- Un enregistrement CloudKit ne peut pas dépasser 1 Mo, fichiers à part. Au-delà de 200 Ko, le contenu d'une note voyage donc **compressé** (LZFSE) dans le champ `blocksPacked`, chiffré de bout en bout comme le texte. Un `CKAsset` aurait été plus simple, mais il n'est pas chiffré de bout en bout pour tous les comptes. Une note raccourcie efface sa version compressée sur le serveur.
- Un élément qui dépasse encore 800 Ko une fois compressé (plusieurs millions de caractères) **ne part pas**. Avant, le serveur l'aurait refusé et il aurait pu être renvoyé sans fin. Il reste en attente sur l'iPhone, les réglages disent « Une note ou une tâche est trop longue pour iCloud », et il part dès qu'il a été raccourci. Une version déjà mesurée n'est pas recompressée à chaque envoi.
- Un contenu compressé illisible fait ignorer la note reçue au lieu de la vider, ce qui effacerait le texte gardé sur l'iPhone.
- Le champ `blocksPacked` (octets, chiffré) s'ajoute au schéma CloudKit. **Avant de déployer le schéma en Production (D33)**, il doit exister en Development : synchronise une fois une note de plus de 200 Ko, ou ajoute-le à la main dans la console CloudKit sur le type `Note`. Sinon, en Production, l'envoi d'une longue note échouerait.

### D53. Le message d'effacement dit d'où il vient

- L'état « données iCloud supprimées » précise sa source. « Depuis un autre appareil » quand Minglezy les a effacées ailleurs (zone supprimée, ou absente alors que le serveur avait déjà nos éléments). « Depuis les réglages d'iCloud » quand l'utilisateur les a effacées dans la gestion du stockage (`purged`, `userDeletedZone`), sur cet iPhone ou ailleurs. Avant, le premier message servait aux deux cas.

### D54. La politique de confidentialité s'affiche dans l'app

- **Constat :** au 4 novembre 2026, `minglezy.app` ne répond pas dans le DNS (NXDOMAIN). Le domaine n'est enregistré par personne, et quiconque l'achèterait choisirait ce qu'affiche le lien « Confidentialité » de l'écran d'abonnement.
- **Choix :** l'écran d'abonnement ouvre `PrivacyPolicyView` (StoreKit le permet avec `subscriptionStorePolicyDestination(for:destination:)`), qui reprend `docs/PRIVACY.md`. L'app ne dépend plus d'aucun domaine pour la confidentialité. `PlusLinks.privacyPolicy` disparaît, ce point de D45 est remplacé. Les conditions restent le contrat de licence d'Apple, sur apple.com.
- **Reste à faire :** App Store Connect demande quand même une adresse pour la politique, à héberger sur un domaine qui t'appartient. Les deux textes doivent rester identiques. La politique n'a pas encore d'adresse de contact : je n'ai pas mis ton adresse personnelle dans l'app.

### D55. Les tâches ont la protection des notes

- `TaskRepository.saveEdited` fait pour une tâche ce que D30 fait pour une note. Si la base a changé pendant l'édition, chaque champ que l'écran n'a pas modifié prend la valeur de la base, et un champ modifié des deux côtés garde la valeur de l'écran. Une tâche terminée sur un autre iPhone ne repasse plus « à faire » quand on change son titre ici, et ce qui a changé ailleurs s'affiche dans l'écran sans relancer d'enregistrement.
- Comme pour une note, la corbeille n'est pas reprise : une tâche qu'on est en train de modifier en ressort.
- La limite écrite dans D30 (« les tâches n'ont pas cette protection ») est levée.

### D56. Plus de projets : un seul type d'espace, le dossier

*Validée le 5 novembre 2026, sur retour de Jeff : il ne voit pas l'intérêt de créer des projets.*

- **Constat :** un projet ne se distinguait d'un dossier que par un statut actif ou terminé, une icône et l'interdiction de contenir des espaces. L'ordre « tâches ouvertes puis notes » valait déjà pour tous les espaces. Le choix Dossier ou Projet ajoutait une décision à chaque création pour presque rien.
- **Choix :** un espace est toujours un dossier. `Space.Kind` et `Space.Status` disparaissent, avec les sections « Projets » et « Projets terminés », « Terminer le projet » et « Transformer en projet » (D23). Le bouton plus de l'onglet Espaces crée directement un dossier (D24). Dans un dossier racine, le plus propose Note, Tâche, Photo et Dossier. Le modèle « Projets » du premier lancement crée les dossiers Clients, Idées et Projets.
- **Migration `v5-sans-projets` :** elle supprime les colonnes `kind` et `status` de la table `space`. Les anciens projets deviennent des dossiers, avec leur place et leur contenu. Un projet terminé redevient un dossier ordinaire.
- **Synchronisation :** `kind` et `status` ne sont plus lus ni écrits. Le serveur garde les anciennes valeurs sur les enregistrements existants, sans effet. Un appareil qui n'a pas encore la mise à jour lit un espace sans type comme un dossier. Les deux champs restent dans le schéma CloudKit, qui ne permet pas d'en retirer.
- **Ce qui est perdu :** marquer un ensemble comme terminé. Si le besoin revient, ce sera un « Archiver » sur les dossiers.
- **À décider :** l'onglet s'appelle toujours « Espaces » alors qu'il ne contient plus que des dossiers. Le renommer « Dossiers » touche au brief, aux textes et aux tests d'interface.

## Après les jalons : demandes de Jeff

### D57. Un calendrier dans l'onglet Tâches

*Demandé par Jeff le 5 novembre 2026, sur le modèle de TickTick.*

- **Choix :** un bouton de la barre de l'onglet Tâches passe de la liste au calendrier, et inversement. Le calendrier est un mois en grille, en semaines entières (le premier jour de la semaine suit la région de l'iPhone). Chaque jour montre jusqu'à trois points : bleu pour une tâche à faire, rouge si son jour est passé, gris si elle est faite. Toucher un jour affiche ses tâches sous la grille, les ouvertes avant les terminées. « Ajouter une tâche » sous la grille prend ce jour comme échéance. Les flèches ou un balayage horizontal changent de mois, et « Aujourd'hui » ramène au jour courant quand on s'en est éloigné.
- **Un mois et pas de vue par heures :** une échéance se règle au jour près, sans heure. Une vue semaine ou jour n'aurait rien à placer sur ses lignes horaires, la liste du jour sous la grille en tient lieu.
- **Données :** `TaskRepository.observeScheduled(from:to:)` donne les tâches ouvertes et terminées dont l'échéance tombe dans les jours affichés, jours voisins du mois compris. `TaskCalendar` (cœur) calcule la grille et groupe les tâches par jour. Aucun changement de base ni de synchronisation.
- **Pas fait, à décider :** le bouton plus flottant crée toujours une tâche sans date, même dans le calendrier. Les tâches sans date n'y apparaissent pas. Le choix liste ou calendrier ne se mémorise pas d'un lancement à l'autre. Pas de glisser-déposer pour changer l'échéance d'une tâche, pas de vue semaine.

### D58. Notes et tâches : un lien vivant, pas une fusion

*Validée par Jeff le 5 novembre 2026, pour que Minglezy combine Apple Notes et un gestionnaire de tâches comme TickTick.*

- **Choix :** les notes et les tâches restent deux types d'éléments, reliés plus solidement. Une case de note pourra pointer vers une vraie tâche (`taskId` facultatif dans le bloc). **Cocher la case termine la tâche, et terminer la tâche coche la case** (réponse de Jeff).
- **Pourquoi pas des tâches enfermées dans la note :** le calendrier, les retards et les rappels interrogent `dueAt` en SQL, ce que le JSON d'une note ne permet pas. Une note modifiée sur deux appareils crée une copie en conflit (D30), alors qu'une tâche se fusionne champ par champ.
- **Règle :** la tâche fait foi pour l'état fait ou à faire. La case de la note l'affiche. Le texte de la ligne reste indépendant de celui de la tâche au départ.
- **Risque connu :** un iPhone sans la mise à jour efface `taskId` en réenregistrant la note. Les tâches gardent `sourceNoteId`, donc le lien reste retrouvable.
- **Écartés :** les sous-tâches (une note dont les cases sont liées à des tâches joue ce rôle) et les tags (un seul espace par élément, D4).
- **Plan :** jalon A, puces de filtre et calendrier terminé (D59). Jalon B, le lien vivant entre case et tâche. Jalon C, les tâches récurrentes, déjà promises gratuites (D5), avec un nouveau champ à ajouter au codec, à la correspondance CloudKit et au schéma comme `blocksPacked` (D52).

### D59. Jalon A : puces de filtre, bouton plus dans le calendrier, affichage retenu

*Demandé par Jeff le 5 novembre 2026.*

- **Puces de filtre.** Au-dessus de la liste et du calendrier, une rangée : **Toutes**, une puce par dossier de premier niveau qui a des tâches ouvertes, puis **Sans espace** si des tâches ouvertes ne sont rangées nulle part. Le dossier choisi garde les tâches de ses sous-dossiers, qui n'ont pas de puce à part. Le vocabulaire « espace » reste celui de l'app tant que la question de D56 n'est pas tranchée.
- **Elles se font discrètes.** La rangée n'apparaît que si au moins une tâche ouverte est rangée dans un espace. Le choix en cours reste proposé même si sa dernière tâche vient d'être terminée, pour pouvoir revenir à Toutes. Un espace mis à la corbeille ne cache plus rien (retour à Toutes).
- **Le filtre ne se retient pas d'un lancement à l'autre.** Un filtre oublié cacherait des tâches sans que l'utilisateur sache pourquoi. Il s'applique à la liste, aux terminées (les 30 plus récentes, filtrées ensuite) et aux points du calendrier.
- **Le bouton plus crée la tâche là où on regarde.** Dans le calendrier, la tâche reçoit l'échéance du jour touché. Avec un espace choisi dans les puces, elle y est rangée : sinon elle disparaîtrait de la liste dès sa création. Cela ne concerne ni la note ni la photo, ni les autres onglets. `TasksContext` porte ces deux valeurs, lues au moment de l'appui.
- **Liste ou calendrier est retenu** (`UserDefaults`, clé `tasksShowsCalendar`, raison `CA92.1` déjà déclarée dans le manifeste de confidentialité). `-reset-data` repart de la liste.
- **Cadre de la logique :** `TaskFolderFilter` et `TaskFolderChips` sont dans `MinglezyCore`, sans vue, et testés avec les cas d'orphelins (D7, D20).
- **Tests :** 13 tests du cœur, sept parcours d'interface (filtre de la liste et du calendrier, tâche créée dans l'espace choisi, bouton plus au jour touché, retour à la liste, affichage retenu après relance, pas de puces sans tâche rangée) et un audit d'accessibilité de la rangée de puces. Cet audit ne regarde que la rangée : avec les données d'exemple, la liste est plus longue que l'écran et son bas passe sous le verre de la barre d'onglets, où le contraste est mesuré à travers le verre.
- **Corrigé au passage :** la date d'échéance d'une ligne de tâche était en gris système (environ 3,3 pour 1). Elle prend `.readableSecondary`, comme le veut D37. L'audit n'avait jamais vu de tâche datée.
- **Déjà cassé avant ce jalon, non corrigé :** `AccessibilityTests.testTaskCalendar` échoue sur le commit 154b3de (trois essais sur trois, mesuré dans une copie propre du dépôt). Le contraste de « Ajouter une tâche » et de la dernière ligne du jour est jugé insuffisant parce qu'elles sont collées à la barre d'onglets en verre. À traiter avec D57, par exemple en laissant plus de marge sous la liste du jour.
- **Tests d'interface lents :** sur cette machine, un test d'interface prend de 15 à 70 secondes, le premier d'une série le plus. Une vérification qui n'attend pas (`exists`) peut échouer à froid. Les parcours des puces attendent les données d'exemple avant de naviguer.
- **Pas fait :** puce par sous-dossier, plusieurs puces à la fois, nombre de tâches sur la puce. Les captures de `docs/appstore/screenshots` n'ont pas été refaites : avec les données d'exemple, l'onglet Tâches montre maintenant les puces.

### D60. Jalon B : une case de note liée à sa tâche

*Mise en œuvre de D58, sur la réponse de Jeff : cocher la case termine la tâche, et inversement.*

- **Le lien.** Une case porte un `taskId` facultatif (`NoteBlock`, écrit dans le JSON de la note). Il vit dans la **pièce jointe de la case** et non dans les attributs du texte : une nouvelle ligne créée avec Entrée reçoit une pièce jointe neuve et ne copie jamais le lien. Une ligne liée copiée et collée n'en garde qu'un exemplaire, le premier. Passer la ligne en puce, en intertitre ou en texte coupe le lien.
- **Où il naît.** « Transformer la ligne en tâche » lie la ligne **une fois la tâche enregistrée** (`TaskEditorScreen.onSaved`). Si l'utilisateur vide le titre et ferme, la tâche n'existe pas et rien n'est lié.
- **La tâche fait foi.** À l'ouverture de la note puis en continu, les cases liées prennent l'état de leur tâche (`NoteEditorModel.observeTasks`). Cela ne compte pas comme une modification de la note : rien n'est enregistré, `updatedAt` ne bouge pas, donc pas de conflit ni d'écho vers iCloud. Cocher ou décocher une case liée appelle `setDone` sur la tâche. Dans l'export Markdown, la case prend aussi l'état de la tâche.
- **Une tâche absente.** Si la tâche est à la corbeille ou pas encore arrivée (D7), la case devient ordinaire et garde son dernier état. Le lien reste dans la note : la tâche restaurée ou arrivée plus tard le retrouve.
- **Ce qu'on voit.** Une case liée à une tâche vivante garde la couleur d'accent, cochée ou non. Sur une telle ligne, le menu propose « Voir la tâche liée » à la place de « Transformer la ligne en tâche ». Sous le titre, une pastille donne le nombre de tâches ouvertes qui viennent de la note (toutes celles qui ont `sourceNoteId`, pas seulement les cases), « Tâches faites » quand il n'en reste aucune, et ouvre une feuille pour les cocher ou les ouvrir.
- **Dans les listes de tâches,** une ligne montre le titre de sa note d'origine (Tâches, calendrier, accueil). Une requête unique lit titre et début du texte (200 caractères) des notes concernées, sans relire les longues notes entières.
- **Le texte reste indépendant.** Le titre de la tâche et le texte de la ligne ne se suivent pas après la création.
- **Pas fait :** une pastille de date au bout de la ligne dans la note (le texte d'une ligne est enregistré tel quel, un ajout non modifiable risquait d'y entrer ou de gêner Entrée et retour arrière ; la date se voit dans la feuille des tâches et sur la tâche), détacher une tâche sans la supprimer, le titre d'origine dans le contenu d'un dossier.
- **Limite connue (D58) :** un iPhone sans la mise à jour efface `taskId` en réenregistrant la note. Les tâches gardent `sourceNoteId`.

### D61. Jalon C : tâches récurrentes

*Déjà promises gratuites en D5.*

- **Rythmes :** chaque jour, semaine, mois ou année. Pas d'intervalle personnalisé ni de jours choisis. Le choix « Répéter » apparaît sous l'échéance, et retirer l'échéance retire le rythme.
- **Terminer une tâche qui se répète ne la termine pas :** elle reste à faire et passe à sa prochaine échéance. Aucune ligne n'est ajoutée et il n'y a pas d'historique des occurrences. C'est ce qui garde le calendrier, la case liée (elle se coche puis se réarme) et la synchronisation simples, avec un seul enregistrement par tâche. Contrepartie : on ne peut pas annuler une occurrence faite, sauf en rechangeant la date à la main. *Complété par D178 : la fois faite est gardée dans « Terminées » par une copie.*
- **La règle** (`TaskItem.rolledForward`) : la prochaine échéance est la première de la série **après aujourd'hui**. Une tâche quotidienne en retard de trois jours, terminée aujourd'hui, revient demain. Terminée en avance, elle saute l'échéance prévue. Les échéances se calculent depuis l'échéance d'origine, donc un 31 du mois ne glisse pas pendant un calcul. **Limite :** l'échéance enregistrée devient le 28 février, puis le 28 mars : le 31 se perd d'une occurrence à l'autre.
- **Le rappel** avance du même nombre de périodes, à la même heure, et la notification est reprogrammée.
- **Sans échéance,** une tâche qui garde un rythme (par exemple reçue d'iCloud) se termine comme une tâche ordinaire.
- **Données :** migration `v6-recurrence`, colonne `recurrence` facultative. Synchronisation : champ `recurrence` dans `SyncCodec` et `CloudKitMapping`, fusion champ par champ comme les autres. Un rythme inconnu, venu d'une version plus récente, est lu comme « ne se répète pas ». Les tests qui écrivaient une tâche avec le modèle dans un ancien schéma passent maintenant par du SQL, car la colonne n'y existe pas encore.
- **À faire avant TestFlight, comme pour `blocksPacked` (D52) :** le champ `recurrence` (texte) doit exister sur le type `Task` du schéma CloudKit en Development, puis être déployé en Production. Synchronise une fois une tâche récurrente, ou ajoute-le à la main dans la console. Sans cela, l'envoi d'une tâche récurrente échouerait en Production.
- **Export :** « se répète chaque semaine » dans `Taches.md`, colonne `repetition` dans `Taches.csv` (quotidienne, hebdomadaire, mensuelle, annuelle).
- **Conflit :** une même occurrence terminée sur deux appareils hors ligne donne deux avances. La dernière écriture l'emporte champ par champ, la tâche peut donc sauter ou garder une occurrence.
- **Pas fait :** intervalle personnalisé, jours de la semaine, fin de série, répéter depuis la date de fin, historique des occurrences.

### D62. « Espace » devient « dossier » partout où l'utilisateur le lit

*Demandé par Jeff le 5 novembre 2026, « pour que tout le monde comprenne ». Ferme la question de vocabulaire laissée ouverte en D59.*

- **Textes changés :** l'onglet **Dossiers**, le titre de l'écran et de la corbeille, « Aucun dossier », « Ce dossier n'existe plus », « Sans dossier » (puce, feuille de rangement, éditeur de note et de tâche), le libellé « Dossier » de l'éditeur de tâche, les écrans vides de l'onglet Tâches et « onglet Dossiers » dans l'aide de la feuille de rangement.
- **Le modèle « Espace vide » devient « Sans modèle »,** car il ne crée aucun dossier. Dans l'accueil, « pars d'un espace vide » devient « pars de zéro ».
- **Exports :** `Taches.md` écrit « dossier Nom » et la colonne de `Taches.csv` s'appelle `dossier` au lieu de `espace`.
- **Ce qui ne change pas :** « espace iCloud » (le stockage d'Apple, un autre sens du mot), le code (`Space`, `spaceId`, `SpaceRepository`, colonnes de la base et champs CloudKit, pour ne pas toucher aux données ni à la synchronisation), les commentaires et les décisions plus anciennes, qui gardent le mot de leur époque. Les captures de `docs/appstore` montrent encore l'ancien nom d'onglet et sont à refaire.

### D63. Une liste de tâches, c'est un dossier avec saisie rapide

*Demandé par Jeff le 5 novembre 2026 : pouvoir créer une liste comme « Courses » avec les choses à acheter.*

- **Pas de nouveau type d'élément.** Une liste est un dossier (D56) qui contient des tâches. Cela évite un quatrième concept à expliquer, et les articles restent de vraies tâches : ils se cochent, se datent, ont un rappel, apparaissent dans l'onglet Tâches et se synchronisent comme les autres. C'est aussi pourquoi les sous-tâches restent écartées (D58).
- **Ce qui manquait :** ajouter dix articles obligeait à ouvrir dix fois l'éditeur complet. Le dossier a maintenant une ligne « Ajouter une tâche » à la fin de sa section Tâches (`QuickAddTaskRow`). On écrit, on valide avec Retour, la tâche est créée dans le dossier et le clavier reste ouvert pour la suivante. Valider une ligne vide ferme le clavier.
- **Ordre :** les tâches sans échéance et sans priorité restent dans l'ordre de saisie (les plus anciennes d'abord, règle de `TaskGrouping`), donc la liste se lit comme on l'a écrite.
- **Dossier vide :** il montre directement la ligne d'ajout, avec une courte explication en dessous, au lieu de l'ancien écran « Rien ici pour l'instant ».
- **Créer la liste :** onglet Dossiers, bouton plus, nom « Courses ». Aucun bouton « Nouvelle liste » à part pour l'instant.
- **Pas fait :** réordonner les articles à la main, « vider les articles cochés » en un geste, saisie rapide depuis l'onglet Tâches quand une puce de dossier est choisie, icône ou affichage propre aux listes dans l'onglet Dossiers.

### D64. L'accueil devient l'onglet Notes, et les dossiers passent en premier

*Demandé par Jeff le 5 novembre 2026. Remplace l'écran d'accueil du jalon 1 et l'ordre des onglets de la section 10 du brief.*

- **Ordre des onglets :** Dossiers, Notes, Tâches, Recherche.
- **L'app s'ouvre quand même sur Notes.** Le premier onglet n'est pas celui du lancement : écrire une note doit rester immédiat (principe du brief, section 3) et le bouton plus de cet onglet crée une note. Pour ouvrir sur Dossiers, il suffit de changer la valeur de départ de `selectedTab` dans `RootView`.
- **Notes ne montre que des notes :** les favorites, puis les récentes. Les tâches du jour et en retard n'y sont plus, elles restent en tête de l'onglet Tâches.
- **Favoris :** une tâche mise en favori n'a plus d'endroit où apparaître à part. L'étoile reste visible sur sa ligne. À reprendre si Jeff veut une vue des tâches favorites.
- **Réglages :** l'engrenage reste en haut à droite, maintenant dans l'onglet Notes (identifiant `notes.settings`).
- **Code :** `HomeView` devient `NotesView` (dossier `NotesList`), `HomeModel` devient `NotesListModel`. Les tests et la fiche App Store parlent de Notes (`1-notes.png`). Les captures sont à refaire.
- **Tests d'interface :** `testTaskDueTodayShowsOnHome` devient `testTaskDueTodayShowsInTasksTab` et regarde l'onglet Tâches.

### D65. Dans une tâche : une liste d'éléments et une note

*Demandé par Jeff le 5 novembre 2026, comme dans TickTick. Revient sur l'écart des sous-tâches de D58, pour la liste seulement.*

- **Une liste d'éléments, pas des sous-tâches.** Un élément a un texte et une case (`ChecklistItem`), rien d'autre : ni échéance, ni rappel, ni priorité. Il n'apparaît pas dans l'onglet Tâches, le calendrier, ni les puces. Une vraie sous-tâche (une tâche avec un parent) aurait demandé de filtrer chaque liste, chaque compteur et chaque rappel, et de trier ce qui compte comme « terminé » : trop pour ce que « Courses » demande. Si un élément doit avoir une date, la tâche liée à une note de D58 reste la voie.
- **Dans l'éditeur,** après l'échéance, la priorité et le rappel, une section **Liste** (plus haut, elle repoussait l'échéance sous le clavier, et l'échéance sert bien plus souvent) : on coche, on corrige le texte, on glisse vers la gauche pour retirer, et la ligne du bas ajoute l'élément suivant (Retour garde le clavier, une ligne vide le ferme). Un élément dont on efface le texte n'est pas gardé. L'en-tête dit « Liste, 2 sur 5 ».
- **Dans les listes,** une ligne de tâche montre « 2 sur 5 » avec une icône.
- **Terminer l'un ne termine pas l'autre.** Cocher tous les éléments ne termine pas la tâche, et terminer la tâche ne coche pas les éléments, comme dans TickTick. **Une tâche qui se répète (D61) repart avec tous ses éléments à refaire** : c'est ce qui fait de « Courses, chaque semaine » une liste réutilisable.
- **Une note liée,** juste sous la liste : « Ajouter une note » crée une note vide et l'ouvre. Si on n'y écrit rien, elle n'existe pas (une note vide n'est jamais gardée) et la tâche ne pointe vers rien. Une note liée s'ouvre depuis la tâche et se détache sans être supprimée. **C'est le champ `sourceNoteId` de D58 qui sert de lien** : une tâche née d'une note et une tâche à laquelle on a ajouté une note sont donc la même chose, ce qui garde la pastille de la note (« n tâches ouvertes ») juste dans les deux cas. Une tâche n'a qu'une note liée. Ajouter une note sur une tâche déjà liée à une autre demande de détacher la première.
- **Données :** migration `v7-liste`, colonne `checklist` (texte JSON, vide par défaut). Synchronisation : champ `checklist` dans `SyncCodec` et `CloudKitMapping`, non envoyé quand la liste est vide. **La liste est un seul champ :** si deux appareils la modifient hors ligne, la dernière écriture l'emporte pour toute la liste, éléments compris (même règle que `blocksPacked`, D52). Un texte illisible, venu d'une version plus récente, est lu comme une liste vide.
- **À faire avant TestFlight, comme pour `recurrence` (D61) :** le champ `checklist` (texte) doit exister sur le type `Task` du schéma CloudKit en Development, puis être déployé en Production. Sans cela, l'envoi d'une tâche qui a une liste échouerait en Production.
- **Export :** `Taches.md` écrit les éléments en cases imbriquées sous la tâche, `Taches.csv` ajoute une colonne `liste` (un élément par ligne, `[x]` ou `[ ]`).
- **Pas fait :** la recherche ne regarde pas le texte des éléments, réordonner les éléments à la main, cocher un élément depuis la liste de tâches sans ouvrir la tâche, transformer un élément en vraie tâche, lier une note qui existe déjà.

### D66. La saisie rapide du dossier aussi dans l'onglet Tâches

*Demandé par Jeff le 5 novembre 2026 : ajouter une tâche dans Tâches comme on le fait dans un dossier (D63).*

- **Même ligne, même geste.** La ligne « Ajouter une tâche » (`QuickAddTaskRow`) est dans l'onglet Tâches, en liste comme en calendrier. On écrit, on valide avec Retour, la tâche est créée et le clavier reste ouvert. Une ligne vide ferme le clavier.
- **Dans la liste :** la ligne est dans sa propre section, juste après les groupes d'échéance et avant les terminées. Une tâche ajoutée n'a pas d'échéance : elle tombe dans « Sans date », juste au-dessus de la ligne, dans l'ordre de saisie.
- **Dans le calendrier :** elle remplace le bouton « Ajouter une tâche », qui ouvrait l'éditeur complet. La tâche reçoit le jour touché.
- **Elle va là où on regarde (D59).** Avec une puce de dossier choisie, la tâche est rangée dans ce dossier, sinon elle disparaîtrait de la liste filtrée. Avec Toutes ou Sans dossier, elle n'est rangée nulle part.
- **L'écran vide change.** Il n'y a plus d'écran « Aucune tâche » avec un bouton : l'onglet montre toujours la liste et sa ligne d'ajout, avec l'explication en dessous tant qu'il n'y a rien. Un écran qui remplace la liste dès la première tâche fermerait le clavier au milieu d'une saisie.
- **Le bouton plus ne change pas.** Il ouvre toujours l'éditeur complet (échéance, rappel, liste, note) pour une tâche qui demande des détails.
- **Corrigé au passage :** `AccessibilityTests.testTaskCalendar` (cassé depuis D57, voir D59) passe de nouveau. Il ne portait plus sur le bouton qui touchait la barre d'onglets en verre. Je n'ai pas cherché à savoir si le contraste du bas de la liste du jour est devenu bon ou si l'audit ne le voit plus.
- **Pas fait :** choisir l'échéance depuis la ligne d'ajout de la liste (« demain » dans le texte, par exemple), et la saisie rapide sur l'écran des tâches d'une note.

### D67. Les puces de filtre quand il y a beaucoup de dossiers

*Demandé par Jeff le 5 novembre 2026 : gérer plus de 20 « tags » différents dans l'onglet Tâches. Jeff parle des puces de filtre par dossier (D59), qu'il appelle tags, et je les ai lues ainsi.*

- **La rangée se limite à six dossiers** (`TaskFolderChips.maxVisible`) dès que plus de six ont des tâches ouvertes : ceux qui en ont le plus (à égalité, l'ordre de l'arbre), affichés dans l'ordre de l'arbre. Le dossier choisi y reste toujours, même peu utilisé : il prend la place du moins utilisé. Avec six dossiers ou moins, rien ne change.
- **Une puce « n autres »** est épinglée à droite de la rangée, hors de la zone qui défile (au bout, elle serait introuvable avec vingt dossiers). Elle ouvre une feuille « Filtrer par dossier ».
- **La feuille** liste Toutes, Sans dossier, puis tous les dossiers qui ont des tâches ouvertes, avec leur nombre de tâches ouvertes et une coche sur le choix en cours. Un dossier compte ses sous-dossiers. Elle a une **recherche** par nom (sans tenir compte des accents ni des majuscules), qui liste alors à plat. Un appui choisit et ferme.
- **On peut y choisir un sous-dossier,** ce que les puces ne permettaient pas (D59). Il prend alors une puce choisie juste après son dossier, et le filtre ne garde que ses tâches.
- **Pas retenu d'un lancement à l'autre,** comme avant (D59).
- **« n autres »** compte les dossiers qui ont des tâches ouvertes mais pas de puce, jamais les dossiers vides.
- **Tests :** cinq tests du cœur (limite, choix conservé, sous-dossier, comptes) et un parcours d'interface avec 24 dossiers (argument de lancement `-many-folders`, comme `-demo-data`, réservé aux versions de développement) qui cherche « jardin » et le choisit.
- **Pas fait :** un tri autre que « les plus utilisés » (récents, alphabétique), épingler des dossiers favoris dans la rangée, choisir plusieurs dossiers à la fois, afficher le dossier sur la ligne de chaque tâche.

### D68. Des puces de filtre plus compactes et plus lisibles

*Demandé par Jeff le 5 novembre 2026, à partir d'une capture de l'onglet Tâches sur son iPhone : des puces grosses, une rangée coupée à droite sans indice qu'elle défile, et rien qui sépare « Toutes » des dossiers. Complète D67, pour pouvoir gérer « des dizaines » de dossiers proprement.*

- **Puces plus compactes :** 30 points de haut (la zone tactile reste de 44), texte en `footnote`. Le texte suit toujours la taille choisie dans les réglages de l'iPhone, plafonnée à `xxxLarge` pour que la rangée ne déborde pas. Choisie : fond de la couleur d'accent, texte blanc. Non choisie : fond gris léger.
- **« Toutes » fixée à gauche,** séparée des dossiers par un fin trait vertical. Les dossiers défilent à côté, et la puce « n autres » (D67) est fixée à droite : aucune des deux ne peut sortir de l'écran.
- **Bords estompés** de la zone qui défile, pour montrer qu'il y a une suite. Au repos, les puces ne sont pas dans les bords estompés.
- **Le choix en cours est recentré** quand il change, par exemple depuis la feuille de choix : un dossier choisi loin dans la rangée ne reste pas hors de l'écran.
- **Pas retenu, volontairement :** un nombre de tâches sur chaque puce. « Espace 2 » suivi de « 2 » se lirait « Espace 2 2 », et avec des dizaines de dossiers le compte encombre. Les nombres sont dans la feuille de choix. Pas de couleur par dossier non plus : `Space.color` existe mais rien dans l'app ne permet encore de la choisir.
- **Piège de mise en œuvre :** un `Color.clear` dans une rangée à hauteur libre s'étire et envoie la rangée au milieu de l'écran, et un `accessibilityIdentifier` posé sur le conteneur remplace celui des puces sans `accessibilityElement(children: .contain)`. Les deux ont été attrapés par les tests d'interface.

### D69. Lier une note existante à une tâche, mois et année du calendrier, dates à la taille du titre

*Demandé par Jeff le 5 novembre 2026. Complète D65 (note liée) et D57 (calendrier).*

- **Attacher une note qui existe déjà.** Sur une tâche sans note, « Ajouter une note » ouvre une feuille de choix : « Nouvelle note » (comme avant) ou « Choisir une note existante ». Ce second choix ouvre une liste des cent notes récentes, avec une recherche qui cherche dans toutes les notes (`SearchRepository`, mêmes règles que l'onglet Recherche). Un appui sur une note la lie à la tâche et ferme la feuille.
- **Détacher** existait déjà (D65) : « Détacher la note » retire le lien sans supprimer la note. On peut donc changer de note en détachant puis en rattachant. Le lien est toujours `sourceNoteId`, une tâche n'a qu'une note.
- **Une feuille de choix et non un menu.** Un `Menu` dans une ligne de formulaire ne s'ouvrait pas de façon fiable, une `confirmationDialog` si.
- **Calendrier : mois et année d'un geste.** Un appui sur le titre du mois (avec une petite flèche) ouvre une feuille : l'année avec ses deux flèches, puis les douze mois. Un appui sur un mois y va, en suivant la règle des flèches pour le jour choisi (aujourd'hui si c'est le mois courant, sinon le premier). Les flèches et le balayage restent pour passer au mois voisin.
- **Les dates ont la même taille.** Dans le calendrier, le mois et le jour choisi (« jeudi 5 novembre », avant en petit titre de section) prennent la même police, `title3` en gras. Dans les listes de tâches, l'échéance sous le titre (« Aujourd'hui », « Demain ») passe de `caption` à la taille du titre. **Interprétation :** Jeff n'a pas dit quelles dates, j'ai pris les deux endroits où l'écart se voyait. À corriger si c'était l'un des deux seulement, ou le sélecteur de date de l'éditeur de tâche.
- **Test d'accessibilité instable.** `AccessibilityTests.testTaskCalendar` (cassé depuis D57, passé de nouveau en D66) échoue environ une fois sur deux sur le contraste des lettres des jours (« J », « V ») et du titre du mois, **y compris sans aucun changement de cette décision** : mesuré en retirant temporairement mes changements du calendrier. Cause non trouvée : je n'ai pas pu regarder la capture de l'échec.

### D70. Le filtre par dossier devient une liste déroulante, et « Photo » quitte le bouton plus

*Demandé par Jeff le 5 novembre 2026 : préférer une liste déroulante pour choisir « Toutes » et les autres dossiers, et retirer « Photo » quand on appuie sur plus. Remplace la rangée de puces de D59, D67 et D68.*

- **Une liste déroulante au lieu des puces.** Un bouton en haut de l'onglet Tâches (et du calendrier) montre le choix en cours, « Toutes » au départ, avec une petite flèche. Un appui ouvre la liste : Toutes, Sans dossier, puis chaque dossier qui a des tâches ouvertes, avec une coche sur le choix en cours. Un sous-dossier se lit « Dossier › Sous-dossier ». Le bouton prend la couleur d'accent quand un dossier est choisi, pour qu'un filtre actif se voie.
- **Beaucoup de dossiers.** Au-delà de huit lignes, un premier choix « Chercher un dossier », en haut de la liste, ouvre la feuille de D67, avec sa recherche et les nombres de tâches. Les règles de D67 sur ce que la feuille liste et sur le choix d'un sous-dossier ne changent pas.
- **Ce qui disparaît :** la rangée de puces, « Toutes » fixée à gauche, les bords estompés, le recentrage et la puce « n autres ». La limite de six dossiers visibles (`TaskFolderChips.maxVisible`) n'a plus d'effet à l'écran, le type du cœur reste tel quel.
- **Le filtre ne s'affiche toujours que s'il y a quelque chose à choisir,** et il n'est toujours pas retenu d'un lancement à l'autre (D59).
- **« Photo » retiré** du bouton plus des onglets Notes et Tâches (l'appui long ne propose plus que Note et Tâche) et du plus d'un dossier. On ajoute encore une photo depuis le menu d'une note (D18).
- **Pas fait : les notes.** L'onglet Notes n'a pas de rangée de puces, donc rien n'y a été remplacé. Y ajouter le même filtre par dossier est une nouvelle fonction, à décider avec Jeff.

### D71. Dossier neuf sans section « Tâches », calendrier en agenda, réglages toujours en haut à droite

*Demandé par Jeff le 5 novembre 2026.*

- **Pas de section « Tâches » dans un dossier sans tâche.** Un dossier tout neuf, ou sans aucune tâche (ouverte ou terminée), n'affiche plus l'en-tête « Tâches » ni sa ligne d'ajout rapide. Un dossier entièrement vide montre un écran « Ce dossier est vide » qui renvoie au bouton plus. La section, avec sa ligne d'ajout rapide, apparaît à la première tâche créée avec le bouton plus. **Conséquence :** la première tâche d'un dossier passe par le bouton plus, plus par la ligne d'ajout.
- **Calendrier à la façon de TickTick.** Interprétation de Jeff « similaire à celui de TickTick », sans capture : la grille du mois prend toute la largeur, chaque case a un numéro de jour et le **titre des tâches du jour** sur de petites étiquettes (bleu à faire, rouge en retard, gris barré fait), trois lignes au plus, la dernière devenant « +n ». Aujourd'hui est un rond plein de la couleur d'accent, le jour choisi un rond clair avec une case légèrement teintée, des fines lignes séparent les semaines, les jours des mois voisins sont atténués. Le titre du mois, « Aujourd'hui », les flèches, le balayage, le choix du mois et la liste des tâches du jour sous la grille ne changent pas (D57, D69). **Pas fait :** vue semaine ou agenda, glisser une tâche d'un jour à l'autre, tâches sur plusieurs jours, couleurs par dossier.
- **Les réglages restent en haut à droite.** L'icône est maintenant sur les quatre onglets (Dossiers, Notes, Tâches, Recherche), toujours déclarée en dernier dans la barre du haut : elle reste tout à droite, les autres boutons (corbeille, calendrier) passent à sa gauche. Un seul composant (`SettingsToolbarItem`), identifiant d'accessibilité `settings.open` (avant `notes.settings`).

### D72. Le filtre par dossier défile avec la liste, sous le titre

*Demandé par Jeff le 5 novembre 2026, après deux malentendus de ma part. Il voulait d'abord « fixe », puis a précisé : « il ne doit pas avoir une position fixe, s'il n'est plus visible lors du coulissement de l'app, il ne faut plus l'afficher ». Complète D70.*

- **Le filtre est la première ligne de la liste,** sous le titre « Tâches », dans la vue liste comme dans le calendrier. Il défile avec le contenu et disparaît quand on descend : il n'est pas épinglé. Il revient en remontant.
- **Essayé et défait :** une barre fixe (`safeAreaBar`) sous le titre. Elle réglait la superposition avec les tâches qui défilent, mais ce n'est pas ce que voulait Jeff.
- **Fond transparent, sans séparateur ni marge de ligne,** pour que le bouton se pose directement sous le titre, comme avant.
- **Pas de ligne du tout** quand il n'y a aucun dossier à choisir (D59).
- **Pas fait :** le filtre sur l'onglet Notes.

## Fonctions d'Apple Notes : première liste

*À valider par Jeff. Demande du 5 novembre 2026 : création et rédaction de notes. Les trois jalons ont été faits d'affilée à sa demande, sans validation entre chaque.*

### D73. Sous-intertitre, liste numérotée, citation, bloc de texte

- **Quatre genres de bloc de plus :** `subheading`, `numbered`, `quote`, `monospaced`. Le titre de la note reste son propre champ, `heading` reste l'intertitre.
- **Le numéro n'est pas enregistré.** Il se déduit de la place dans la liste (1, 2, 3) et se recalcule après chaque modification. Un paragraphe d'un autre genre recommence la liste.
- **Entrée** continue une liste numérotée, une citation ou un bloc de texte. Sur une ligne vide, elle en sort. Un sous-intertitre suit la règle de l'intertitre : la ligne d'après est un paragraphe.
- **Dessin :** la barre de la citation et le fond du bloc de texte sont dessinés par un fragment de mise en page TextKit 2 (`BlockDecorationFragment`), sans pièce jointe ni vue en plus.
- **Anciennes versions de l'app :** un genre inconnu est lu comme un paragraphe (comportement existant, testé). Une note modifiée sur un appareil qui n'a pas cette version perdrait donc la mise en forme de ces blocs si elle y était réenregistrée.

### D74. Gras, italique, souligné

- **Dans le modèle :** chaque bloc de texte porte des plages (`spans`) : position et longueur en unités UTF-16, et un style (gras 1, italique 2, souligné 4). Les plages sont triées, sans trou ni chevauchement, et recoupées au texte à chaque lecture. Rien n'est écrit pour un bloc sans style.
- **Dans l'éditeur :** l'attribut `inlineStyle` de chaque caractère fait foi. La police et le soulignement se recalculent à partir de lui à chaque remise en forme, donc le style survit à un changement de genre de bloc.
- **Sans sélection,** le bouton choisit le style de la suite de la frappe. Sinon, le style de ce qu'on tape est celui du caractère avant le curseur, ou du premier caractère au début d'un paragraphe.
- **Où le trouver :** menu « Aa » de la barre du clavier, et menu d'édition qui s'ouvre sur un texte sélectionné.
- **Export Markdown :** `**gras**`, `*italique*`, `<u>souligné</u>`. Les espaces au bord d'une plage restent hors des marques. Un paragraphe qui commence comme du Markdown garde sa barre oblique inverse devant le style.
- **Ensuite :** le barré, les couleurs et les raccourcis clavier sont venus avec D77. Pas fait : les tailles de texte.

### D75. Tableaux

- **Un bloc `table`** avec ses `cells` (lignes de textes), dans son propre paragraphe, comme une image. On ne tape pas dedans, un retour arrière au début du paragraphe suivant le supprime, et un dernier tableau est toujours suivi d'un paragraphe.
- **Affichage :** une vue de grille (`NSTextAttachmentViewProvider`). Un menu « … » au-dessus ajoute ou retire une ligne ou une colonne (autour de la cellule active) ou supprime le tableau. Une grille plus large que l'écran défile de côté. Les cellules sont devenues des zones de texte sur plusieurs lignes avec D77, et Entrée y fait donc un retour à la ligne (Tab passe à la cellule suivante avec un clavier matériel).
- **Export Markdown :** tableau à barres, la première ligne en en-tête. Le texte brut (recherche) contient les cellules.
- **Pas fait :** redimensionner les colonnes, trier, fusionner des cellules.
- **À savoir :** modifier le texte d'une cellule se fait sur place et n'a pas son propre point d'annulation, contrairement à ajouter ou retirer une ligne ou une colonne.

### D76. Annuler et rétablir, épingler, dupliquer

- **Annuler et rétablir :** deux boutons dans la barre du clavier, actifs selon l'historique. UIKit ne retient que la frappe. Chaque autre modification (genre de bloc, style, case cochée, tableau, image) garde d'abord un **instantané** de tout le texte, que « Annuler » rétablit. L'ancien comportement vidait l'historique après chacune de ces modifications. Charger une note le vide.
- **Épingler :** c'est le favori existant, renommé pour les notes (« Épingler », « Désépingler », section « Épinglées », icône épingle). Aucune propriété ni migration de plus. Les tâches gardent « favori ».
- **Dupliquer :** dans le menu de la note, le menu contextuel de la liste. La copie garde le dossier, le contenu et ses images (dupliquées), s'appelle « *titre* (copie) », n'est pas épinglée, et ses cases ne sont pas liées aux tâches de l'original (une tâche n'a qu'une case).
- **Barre du clavier :** sept boutons (Aa, cases, listes, insérer, annuler, rétablir, fermer le clavier, état de D76, modifié par D79). Au-delà, iOS 26 range les derniers dans un menu « … » : constaté sur capture avec huit. Le style des blocs est donc dans le menu « Aa », et l'image et le tableau dans le menu « Insérer ».

### D77. Titre, barré, couleurs, alignement, raccourcis, cellules de tableau riches

*À valider par Jeff. Demande du 6 novembre 2026 : les formats de texte simples et ce qui manquait à la liste précédente.*

- **Trois niveaux de titre**, dans l'ordre d'Apple Notes : Titre (nouveau, genre `title`, le plus grand), Intertitre (`heading`, déjà là) et Sous-intertitre (`subheading`). Entrée au bout d'un titre ouvre un paragraphe normal. En Markdown, `# `, `## ` et `### `.
- **Barré :** un quatrième style (valeur 8) dans les plages, avec gras, italique et souligné. Une case cochée reste barrée à l'affichage, quel que soit le style du texte. En Markdown, `~~barré~~`.
- **Couleurs :** six teintes (rouge, orange, jaune, vert, bleu, violet) dans les plages, enregistrées par leur nom et non par leur valeur : la teinte exacte se règle à l'écran selon le mode clair ou sombre, et un nom inconnu (version plus récente) est ignoré. Elles n'ont pas d'équivalent en Markdown et n'y sont pas écrites.
- **Alignement :** à gauche (par défaut, non enregistré), centré, à droite, justifié, par paragraphe (champ `align`). Il suit le paragraphe quand son genre change et passe à la ligne suivante avec Entrée. Les images et les tableaux ne sont pas alignés. Pas d'équivalent en Markdown.
- **Raccourcis clavier :** ⌘B, ⌘I, ⌘U et ⇧⌘X (barré), pour les claviers matériels, dans l'éditeur et dans les cellules.
- **Cellules de tableau :** zones de texte sur plusieurs lignes, avec gras, italique, souligné, barré, couleur et liens repérés automatiquement. La mise en forme est dans `cellSpans`, rangée comme `cells`, et n'est écrite que si une cellule en a. La hauteur d'une rangée est celle de sa cellule la plus haute, et le tableau replace la suite de la note quand elle change. Un clavier propre aux cellules offre la mise en forme. En Markdown, `<br>` pour un retour à la ligne dans une cellule.
- **Menus :** le menu « Aa » garde les types de bloc, puis une ligne d'icônes pour le style et une autre pour l'alignement, puis « Couleur ». Il s'ouvre vers le haut et défile. Le tableau est passé dans un nouveau menu « Insérer » avec l'image.
- **Anciennes versions de l'app :** elles ignorent les champs `color`, `align` et `cellSpans`, et lisent un titre comme un paragraphe. Une note réenregistrée par elles perdrait cette mise en forme.
- **À savoir :** ⌘B, ⌘I et ⌘U sont branchés comme ⇧⌘X, mais l'envoi de ⌘B par les tests d'interface n'atteint pas l'éditeur dans le simulateur : ils n'ont donc pas été vus en action, contrairement à ⇧⌘X. Frapper dans une cellule n'a pas son propre point d'annulation. Un style collé depuis une autre app est ramené à nos styles.

### D78. Sous-titre, titre secondaire, tailles distinctes, onze couleurs

*À valider par Jeff. Demande du 6 novembre 2026. J'ai compris que « interligne » et « sous-interligne » désignaient « Intertitre » et « Sous-intertitre » : ces deux noms disparaissent.*

- **Noms :** Titre (`title`), **Sous-titre** (`heading`, avant « Intertitre ») et **Titre secondaire** (`subheading`, avant « Sous-intertitre »). Seuls les noms à l'écran changent, les genres enregistrés restent les mêmes : aucune note existante n'est touchée.
- **Tailles :** elles étaient trop proches (28, 22 et 20 points). Elles sont maintenant d'environ 34, 28 et 20 points, tous en gras, pour un texte courant de 17. Elles suivent la taille de texte choisie dans les réglages.
- **Couleurs :** onze au lieu de six (rouge, orange, jaune, vert, turquoise, bleu, indigo, violet, rose, marron, gris). Les nouvelles viennent des couleurs du système et suivent le mode sombre. Le menu les range en rangées de six pastilles. Les notes écrites avec les six premières couleurs ne changent pas, et une couleur inconnue d'une ancienne version est ignorée.
- Remplace les noms et la liste de couleurs de D77.

### D79. Image et tableau en boutons directs, couleur libre

*À valider par Jeff. Demande du 6 novembre 2026.*

- **Barre du clavier :** le bouton « + » (menu « Insérer ») disparaît. « Ajouter une image » et « Tableau » ont chacun leur bouton, un toucher suffit. La barre reste à sept boutons : Aa, cases, listes, image, tableau, annuler, fermer le clavier. **« Rétablir » n'y est plus** (choix de Claude, à confirmer) : il reste atteignable en secouant l'appareil, et le moteur garde `redo()`. Remplace la liste de D76 et le menu « Insérer » de D77.
- **Couleur libre :** le menu « Couleur » garde les onze pastilles et ajoute **« Autre couleur… »**, qui ouvre le sélecteur de couleurs du système (grille, spectre, curseurs, code hexadécimal, pipette). La couleur est appliquée à la fermeture du sélecteur, pas à chaque déplacement du doigt. Même chose dans la barre des cellules de tableau.
- **Enregistrement :** une couleur libre est écrite par sa valeur `#RRGGBB` (sRGB), une teinte nommée par son nom, dans le même champ `color`. Une valeur ni nommée ni hexadécimale est ignorée. Une couleur libre **ne change pas avec le mode sombre** : une teinte sombre choisie en mode clair reste sombre sur fond noir. Les anciennes versions de l'app ignorent ces couleurs.
- **Limite :** le sélecteur travaille en Display P3, la valeur enregistrée est ramenée au sRGB, donc une teinte très saturée peut être légèrement atténuée.

## Fonctions d'Apple Notes : deuxième liste

*À valider par Jeff. Demande du 6 novembre 2026 : « Organisation des notes ».*

### D80. Étiquettes, tri, filtre, galerie, sélection, dossiers épinglés, supprimées récemment

- **Déjà là, gardé :** ranger une note dans un dossier (menu, balayage, feuille de l'éditeur), la corbeille de 30 jours avec restauration (D11), épingler une note (D76).
- **Étiquettes (#hashtags).** Un mot précédé d'un dièse dans le titre ou le texte, comme `#voyage` ou `#idée_2027`. Le dièse doit être au début du texte ou après une espace, un retour à la ligne, une parenthèse ou un crochet ouvrants. Il faut au moins une lettre (`#1` et `# Titre` n'en sont pas). Les accents sont gardés, tout passe en minuscules. **Elles ne sont pas enregistrées à part** : elles se relisent dans le texte, donc jamais en retard sur la note, rien à migrer, rien à synchroniser. Un code d'exemple (bloc de texte) peut donc en produire par erreur.
- **Où les voir :** une section « Étiquettes » dans l'onglet Dossiers (des pastilles, la plus utilisée d'abord), qui ouvre la liste des notes de l'étiquette. Elles sont aussi sous la ligne de chaque note et dans le filtre.
- **Liste légère.** L'onglet Notes montre maintenant **toutes** les notes (il en montrait 30). Pour que cela reste rapide avec des milliers de notes, la liste ne lit pas les notes entières : une requête rend, par note, le début du texte (400 caractères), les drapeaux « a des cases », « a un tableau », la première image, et le texte entier seulement si une note contient un dièse. Ouvrir une note relit la note entière (`NoteRoute`).
- **Tri :** date de modification, date de création ou titre, dans les deux sens. Choisir un critère reprend son sens naturel (dates du plus récent, titres de A à Z). Retenu d'un lancement à l'autre (`notesSort`, `notesLayout` dans `UserDefaults`). Les notes épinglées restent en tête dans tous les cas. Par date, des groupes à la manière d'Apple Notes : aujourd'hui, 7 derniers jours, 30 derniers jours, puis un groupe par mois de l'année et par année. Par titre, un seul groupe.
- **Filtre :** étiquettes (toutes ou au moins une), dossier (avec ses sous-dossiers), épinglées, avec cases à cocher, avec images, avec tableaux, modifiées ou créées dans une période (aujourd'hui, 7 jours, 30 jours, 12 mois). Les critères se cumulent. **Il n'est pas retenu d'un lancement à l'autre**, comme D59 : un filtre oublié cacherait des notes. Tant qu'il est posé, un bandeau montre le nombre de notes et un bouton « Effacer ».
- **Affichage :** en liste ou en galerie. La galerie montre la première image de la note, sinon le début du texte. Les vignettes sont lues à 600 pixels et gardées en mémoire.
- **Sélection :** « Sélectionner » dans le menu Options, puis « Tout sélectionner », « Ranger dans », « Épingler » ou « Désépingler », « Supprimer » sur plusieurs notes à la fois. La barre d'onglets se cache pendant la sélection. Le bouton plus reste affiché.
- **Dossiers épinglés :** une colonne `isPinned` sur l'espace (migration v8, champ `isPinned` synchronisé). Un dossier épinglé apparaît dans une section « Épinglés » en tête **et reste aussi à sa place** dans la liste, qui garde son rangement. Balayage vers la droite ou menu contextuel.
- **Supprimées récemment :** « Corbeille » change de nom. Ce qu'elle contient et sa durée (30 jours) ne changent pas. En plus : balayer une note vers la gauche la supprime pour de bon, après confirmation, et « Tout supprimer » vide tout (notes, tâches, dossiers), après confirmation. Les images des notes supprimées pour de bon sont effacées.
- **Pas fait :** glisser une note sur un dossier, colorer les étiquettes dans la note, les proposer en tapant le dièse, renommer ou fusionner une étiquette, chercher par étiquette dans l'onglet Recherche, ranger les dossiers à la main, un tri propre à chaque dossier.
- **Anciennes versions de l'app :** elles ignorent `isPinned` et ne connaissent pas les dossiers intelligents.
- **À faire avant la publication :** le schéma CloudKit gagne le champ `isPinned` du type `Space` et le type `SmartFolder` (D81). En développement CloudKit les crée tout seul, **il faut les déployer vers la production** dans le tableau de bord CloudKit avant d'envoyer une version.

### D81. Dossiers intelligents

- **Un nom et des critères enregistrés.** Les critères sont ceux du filtre (D80), écrits en JSON dans `rules` (seuls les critères posés sont écrits, un champ inconnu ou illisible ne pose aucun critère). Un dossier intelligent ne contient rien : il montre les notes qui répondent aux critères, et sa liste se met à jour toute seule.
- **Table `smartFolder`** (migration v9), synchronisée comme le reste : cinquième type d'enregistrement `SmartFolder`, `name` et `rules` chiffrés de bout en bout. La suppression est logique (`deletedAt`) pour qu'elle parte vers iCloud, puis purgée au bout de 30 jours avec le reste. Elle n'est **pas montrée dans « Supprimées récemment »** : ce n'est qu'une règle, qu'on refait en quelques secondes.
- **Où le créer :** depuis le filtre d'une liste de notes (« Enregistrer comme dossier intelligent », qui demande un nom), ou depuis le menu Options de l'onglet Dossiers (« Nouveau dossier intelligent »). Il faut au moins un critère et un nom.
- **Où le trouver :** une section « Dossiers intelligents » dans l'onglet Dossiers, avec le nombre de notes.
- **Le modifier :** dans sa liste, le bouton de filtre change ses critères, **enregistrés à chaque changement**. Le menu Options le renomme ou le supprime (avec confirmation, les notes ne sont pas touchées). Supprimé sur un autre appareil, il se ferme.
- **Un dossier supprimé** qui servait de critère ne contient plus aucune note, et le filtre le montre comme « Dossier supprimé » pour qu'on puisse le retirer.
- **Pas fait :** critères de texte, de partage, de notes verrouillées ou rapides (Apple en a, pas nous), « au moins un critère parmi plusieurs » hors des étiquettes, ranger les dossiers intelligents dans des dossiers, les épingler.

### D82. Beaucoup d'étiquettes

*À valider par Jeff. Demande du 6 novembre 2026 : « que faire s'il y a une cinquantaine d'étiquettes ? »*

- **Seuil :** jusqu'à 12 étiquettes, toutes sont montrées en pastilles, comme avant. Au-delà, on montre les **8 plus utilisées** et une ligne « Toutes les étiquettes (N) ». La règle est dans le cœur (`TagCount.visible`), testée.
- **Liste complète** (`TagListView`) : toutes les étiquettes avec le nombre de notes de chacune, une barre de recherche (sans tenir compte des accents ni de la casse, le dièse tapé est ignoré), et un tri « les plus utilisées » ou « de A à Z ». Dans l'onglet Dossiers, un toucher ouvre les notes de l'étiquette. Dans le filtre, on y coche **plusieurs** étiquettes.
- **Le filtre** montre les 8 plus utilisées **et celles déjà choisies**, pour qu'un choix ne disparaisse jamais de l'écran, même peu utilisé.
- **Pas fait :** renommer ou fusionner des étiquettes, des étiquettes en sous-niveaux (`#projet/alpha`).
- **Argument de test `-many-tags`** (Debug seulement, comme D47) : cinquante notes, avec de une à cinquante étiquettes, pour essayer cet écran.

## Fonctions d'Apple Notes : troisième liste

*À valider par Jeff. Demande du 6 novembre 2026 : « Ajout de fichiers et de contenus multimédias ». Les quatre jalons ont été faits d'affilée, à sa demande. Il a choisi : tout gratuit, tout synchronisé avec une limite de 100 Mo par fichier.*

### D83. Tout gratuit, tout synchronisé, 100 Mo au plus par fichier

*Plus n'est plus vide depuis D127, qui réserve quatre fonctions. Le scan et les pièces jointes restent gratuits.*

- **Scanner un document sort de Plus.** Photos, vidéos, scan de documents et de textes, PDF, fichiers, sons, liens et lieux sont gratuits, comme Apple Notes. Cela contredit D5 et D46 pour le scan, et la ligne « Scanne un document » disparaît de l'écran d'abonnement. `PlusFeature.documentScan` est supprimé. **Conséquence à voir : Plus ne contient plus que l'extraction des tâches par IA** (D46), qui n'est montrée que sur un iPhone compatible. Sur un autre iPhone, l'écran d'abonnement n'a donc plus rien à proposer.
- **Synchronisation.** Les pièces jointes voyagent en `CKAsset`, comme les images (D31). Au-delà de **100 Mo** (`AttachmentLimits.maximumSyncBytes`), le fichier reste sur l'iPhone qui l'a ajouté : la fiche de la pièce jointe part, pas son contenu. Sur l'iPhone d'origine, la carte l'écrit (« Reste sur cet iPhone »), sur les autres elle dit « Ce fichier n'est pas sur cet iPhone ». Rien n'est perdu et rien n'est silencieux. Un fichier exactement à 100 Mo voyage. Ces fichiers comptent dans le stockage iCloud de l'utilisateur.
- **Nom du fichier.** Le nom `identifiant.extension` voyage dans le champ `localFileName` de la pièce jointe (ajouté au schéma CloudKit, **à déployer en production** comme `isPinned`, voir D80). À la réception, seule une extension de lettres et de chiffres (10 au plus) est gardée, tout autre nom devient `identifiant.jpg` : un nom venu d'ailleurs ne peut pas sortir du dossier des pièces jointes. Sans ce champ (fiche d'une ancienne version), le fichier est un `.jpg`.
- **Pas de migration.** Les colonnes existantes (`localFileName`, `mimeType`) suffisent.
- **Anciennes versions de l'app :** elles lisent un bloc de pièce jointe comme un paragraphe (son nom ou son titre), et recevraient un PDF sous le nom `.jpg`.

### D84. Pièces jointes dans une note

- **Le trombone.** Un bouton en haut à droite de la note, à côté du menu « … », ouvre : Photothèque, Prendre une photo ou une vidéo, Scanner un document, Scanner du texte, Joindre un fichier, Insérer un PDF, Enregistrer un son, Ajouter un lien, Ajouter un lieu. **Choix de Claude, à confirmer :** le bouton image du clavier reste direct (D79), le trombone est dans la barre du haut pour ne pas dépasser sept boutons au clavier. « Prendre une photo » et « Scanner un document » quittent le menu « … ».
- **Cinq genres de bloc de plus :** `video`, `audio`, `file`, `link`, `place`, chacun dans son paragraphe, comme une image ou un tableau (`NoteBlock.Kind.isAtomic`). Une vidéo, un son et un fichier portent un `attachmentId` et leur nom dans `text`. Un lien porte son titre dans `text` et son adresse dans `url`. Un lieu porte son nom dans `text` et `latitude` et `longitude`. Les images restent des images (D12).
- **Rangement.** `NoteRepository.addAttachment` range un fichier : une image est réduite en JPEG (une image illisible est gardée comme un fichier, jamais perdue), une vidéo, un son ou un fichier est gardé tel quel, sans être lu en mémoire. `AttachmentStore` retrouve le fichier d'un identifiant par une liste du dossier lue une fois (le nom se déduisait avant de l'identifiant seul, parce que tout était en `.jpg`).
- **Photos et vidéos.** La photothèque accepte plusieurs choix à la fois (20 au plus) et les vidéos. L'appareil photo prend photos et vidéos. Une vidéo de la photothèque n'est pas recompressée.
- **Cartes dans l'éditeur** (`CardAttachment`, vue par pièce jointe comme pour les tableaux). Une vidéo et un lieu ont un grand aperçu (image de la vidéo, plan centré sur le lieu), les autres tiennent sur une ligne. Un PDF montre sa première page, son nombre de pages et sa taille. Un son se lit sur place (bouton lecture, temps, jauge), un seul à la fois, même quand l'interrupteur de sonnerie est coupé. Un toucher ouvre : image, vidéo et fichier dans l'aperçu du système (QuickLook, qui lit aussi les sons et les vidéos et permet de partager), lien dans le navigateur, lieu dans Plans. Un appui long propose Ouvrir, Copier le lien et Supprimer, VoiceOver propose Supprimer. Retour arrière au début du paragraphe qui suit supprime aussi la carte, et « Annuler » la rend. Un toucher sur une image l'ouvre en grand (non essayé à l'écran).
- **Scanner du texte** passe par `captureTextFromCamera`, le Texte en direct du clavier d'Apple : le texte repéré s'insère au curseur. Il demande un iPhone compatible, rien ne se passe sinon.
- **Documents d'autres apps.** « Joindre un fichier » ouvre l'app Fichiers, qui montre iCloud Drive et les apps qui y proposent leurs documents. Dans l'autre sens, Minglezy se déclare lisible pour PDF, images, vidéos, sons, textes et données (`CFBundleDocumentTypes`, rang « alternatif », jamais ouvert sur place) : la feuille de partage d'une autre app peut proposer « Copier vers Minglezy », ce qui crée une note qui contient le fichier. **Non fait :** une extension de partage (phase 2 du brief) et le glisser-déposer entre apps.
- **Lien.** L'adresse est lue avec indulgence (« apple.com » devient `https://apple.com`) mais seuls `http` et `https` sont acceptés, sans nom d'utilisateur dans l'adresse (`mailto:a@b.fr` ne devient pas un lien vers b.fr). Le titre est demandé au site par le système, 4 secondes au plus, l'adresse en tient lieu sinon. C'est la seule requête réseau faite pour l'utilisateur, à son initiative.
- **Lieu.** Recherche par Plans d'Apple (`MKLocalSearch`) ou « Ma position » (le système demande l'autorisation à ce moment-là, 10 secondes au plus). Le nom enregistré est le nom du lieu puis son adresse. Le plan est un instantané de Plans, il demande le réseau : sans lui la carte garde son symbole.
- **Son.** L'enregistrement est en AAC (`.m4a`, mono, 44,1 kHz) dans un fichier temporaire, et n'entre dans la note qu'à « Ajouter ». L'app passée en arrière-plan arrête l'enregistrement en gardant ce qui est pris. **Pas fait :** la transcription (candidate Plus dans le brief) et la reprise d'un enregistrement en cours.
- **Permissions** (dans `project.yml`) : micro (au premier enregistrement ou à la première vidéo filmée) et position (« Ma position » seulement). Le texte de l'appareil photo mentionne maintenant les vidéos et le texte.
- **Recherche.** Le nom d'un fichier, le titre et l'adresse d'un lien et le nom d'un lieu sont dans le texte brut, donc trouvables. Le texte *dans* un PDF ou une image n'est pas indexé. Une note qui ne contient qu'un fichier prend son nom comme titre dans la liste.
- **Listes.** La vignette d'une note est sa première **image** : une vidéo ou un PDF ne servent plus de vignette (le filtre « avec images » ne les compte pas non plus).
- **Export (D36).** Les vidéos, sons et fichiers sont dans `Fichiers/` de l'archive, sous leur nom (doublons numérotés), avec un lien Markdown depuis la note. Un lien devient `[titre](adresse)`, un lieu `[nom](https://maps.apple.com/?ll=…)`. Les gros fichiers sont écrits par morceaux, sans compression et sans être lus en mémoire (`ZipWriter.add(path:fileAt:)`).
- **Copie d'une note** (duplication, copie en conflit) : toutes les pièces jointes sont copiées, avec leur extension. La purge de la corbeille efface les fichiers de toutes sortes.
- **Pas fait :** annoter un PDF, le texte reconnu dans les pages scannées, un filtre « avec pièces jointes », choisir un nom pour une pièce jointe, plusieurs lieux d'un coup.
- **Non vérifié, car cela demande un vrai iPhone :** la prise de vue, le scan de documents et de texte, l'enregistrement avec le micro, « Ma position », l'envoi réel vers iCloud d'un gros fichier, le dépôt d'un document depuis la feuille de partage d'une autre app. Vérifié sur simulateur : l'affichage de chaque carte, le menu, l'enregistreur, le choix de lieu, le refus d'une adresse fausse et l'ajout d'un lien, la suppression d'une carte, la lecture du plan et de l'image d'une vidéo.
- **Argument de test `-demo-attachments`** (Debug seulement, comme D47) : une note avec une vidéo, un son, un PDF de deux pages, un fichier texte, un lien et un lieu, fabriqués sur place.

### D85. Scan de documents : le scanner d'Apple, gardé

*Demandé par Jeff le 6 novembre 2026, après deux essais écartés.*

- **Gardé :** le scanner d'Apple (VisionKit), tel que D46 l'a livré. Les pages scannées entrent dans la note dès qu'il se referme, après son propre écran « Enregistrer ». Gratuit depuis D83.
- **Essai 1, écarté :** un écran « Vérifie ton scan » entre le scanner et la note (garder, retirer une page, refaire).
- **Essai 2, écarté :** un scanner maison (AVFoundation et Vision) à obturateur manuel par défaut, avec une prise automatique facultative et un cadre sur le document en direct. Jeff a préféré le scanner d'Apple. Le code a été supprimé, il reste dans l'historique de la conversation seulement.
- **À savoir :** le scanner d'Apple démarre en prise automatique et l'app ne peut pas imposer le mode manuel. L'utilisateur le règle lui-même avec le bouton de l'obturateur du scanner.

## Fonctions d'Apple Notes : quatrième liste

*À valider par Jeff. Demande du 6 novembre 2026 : « Écriture manuscrite et dessin ». Trois jalons : 1) le dessin (fait, D86), 2) annoter un PDF (fait, D87), 3) convertir l'écriture manuscrite en texte (abandonné, D90).*

### D86. Dessiner et écrire à la main dans une note (jalon 1)

- **Un genre de bloc `drawing`**, dans son propre paragraphe comme une image ou un tableau (`isAtomic`, `hasAttachmentFile`). Il ne porte que l'`attachmentId` du dessin. Gratuit (D83).
- **Enregistré en vectoriel.** Le fichier est `identifiant.drawing`, le `PKDrawing` de PencilKit tel quel, rangé dans le magasin des pièces jointes (`DrawingRenderer.fileExtension`, type `application/vnd.minglezy.drawing`). Un dessin reste donc modifiable, trait par trait. Il voyage vers iCloud comme les autres pièces jointes (D83), sans rien changer à la synchronisation.
- **Reprendre un dessin garde son identifiant.** `NoteRepository.updateDrawing` réécrit le fichier et change la date de la pièce jointe, ce qui la renvoie vers iCloud. Pas de nouveau fichier à chaque retouche. Contrepartie : l'annulation de la note ne défait pas une retouche de dessin (l'éditeur de dessin a la sienne). L'aperçu gardé en mémoire est valable tant que la date du fichier ne change pas.
- **Papier blanc en tout temps.** Le dessin est toujours rendu et édité en style clair, même en mode sombre (`overrideUserInterfaceStyle = .light`) : l'encre « noire » de PencilKit devient blanche en mode sombre, ce qui donnerait un dessin différent sur la carte, à l'écran et à l'export. **Choix de Claude, à confirmer** : Apple Notes, lui, inverse les couleurs en mode sombre.
- **L'éditeur de dessin** (`DrawingEditorView`) s'ouvre en plein écran depuis le trombone (« Dessiner ») ou en touchant la carte d'un dessin. **Choix de Claude, à confirmer :** Apple Notes dessine directement dans la note, ici le dessin a sa propre page, comme un tableau a sa grille. C'est le plus sûr avec un éditeur de texte TextKit, où une toile qui défile dans le texte se bat avec le défilement de la note.
  - Les outils sont la palette d'Apple (`PKToolPicker`) : stylo, feutre, crayon, gomme, lasso, **règle**, couleurs. Sur iPhone elle est repliée en un bouton crayon en bas à gauche, qu'on touche pour la déplier.
  - **Doigt ou Apple Pencil :** ~~un bouton en haut choisissait « Dessiner avec le doigt » ou « Apple Pencil seulement »~~. **Remplacé par D98** : l'éditeur suit le réglage du système.
  - Annuler et rétablir en haut à gauche. La toile est zoomable (1 à 4 fois) et s'agrandit quand le tracé approche du bord.
  - **Enregistrement :** 1,5 seconde après le dernier trait, à « Terminé » et quand l'app passe en arrière-plan. Un nouveau dessin sans trait n'entre pas dans la note. Le glissement vers le bas ne ferme pas l'éditeur (`interactiveDismissDisabled`), pour ne pas perdre un dessin par geste malheureux.
  - À la fermeture, la carte est refaite (`EditorController.reloadAttachment`, sans passer par l'historique d'annulation) et la note remonte dans les listes (`markDirty`).
- **La carte** montre le dessin rogné autour du tracé avec une marge, sur papier blanc (légende et hauteur : voir D89). Appui long : Ouvrir, Supprimer. Retour arrière au début du paragraphe suivant la supprime aussi. Un dessin vide n'a pas d'aperçu, seulement son symbole.
- **Export (D36).** Un dessin sort en **PNG sur fond blanc** dans `Images/`, lié en `![](…)` depuis la note, jamais en fichier `.drawing`. Un dessin vide ou illisible n'est ni écrit ni lié. Il compte dans `images` du résumé.
- **Recherche.** Rien : un dessin n'a pas de texte (voir le jalon 3).
- **Copie d'une note** (duplication, copie en conflit) : le dessin est copié sous un nouvel identifiant, comme les autres pièces jointes. La purge de la corbeille efface son fichier.
- **Anciennes versions de l'app :** un genre inconnu est lu comme un paragraphe vide (comportement existant, testé), donc le dessin n'y apparaît pas, et il disparaîtrait de la note si elle y était réenregistrée.
- **Fonctions de la liste couvertes :** écrire à la main, dessiner avec le doigt, dessiner avec Apple Pencil, différents pinceaux, différentes couleurs, tracer des lignes droites avec une règle. **Pas encore :** annoter un PDF (jalon 2), convertir l'écriture en texte (jalon 3). **Les formes** : PencilKit ne redresse pas un trait au doigt, contrairement à Markup et à Notes. Jeff l'a constaté sur iPhone, d'où D88.
- **Écrire à la main dans le texte d'une note** (Scribble, avec Apple Pencil) est fourni par le système dans toute zone de texte. L'éditeur ne le désactive pas, mais **il n'a pas été essayé**.
- **Non vérifié, car cela demande un iPhone ou un iPad avec Apple Pencil :** la pression et l'inclinaison, la règle, le redressement des formes, Scribble, le dépliage de la palette (le simulateur la montre repliée). Vérifié sur simulateur : le menu, la carte d'un dessin, l'ouverture de l'éditeur, un trait tracé au doigt qui entre dans la note, la fermeture sans trait, l'export en PNG, la copie, la purge.
- **Argument de test `-demo-attachments`** (D84) : la note d'exemple porte maintenant un dessin (une maison sous un soleil, en stylo, feutre et crayon).

### D87. Annoter un PDF (jalon 2)

- **Le Markup du système.** Toucher la carte d'un PDF ouvre l'aperçu de QuickLook en mode « mise à jour du contenu » (`QLPreviewItemEditingMode.updateContents`). Le bouton d'annotation (un stylo dans un cercle, en bas à gauche) donne ce que fournit Apple : stylo, feutre, crayon, couleurs, formes, règle, texte, signature, loupe. Rien n'est refait à la main. Gratuit (D83).
- **Une copie de travail.** Le système modifie une copie dans le dossier temporaire (`Annotations/<identifiant>/<nom du document>.pdf`), jamais le fichier de la note. Elle porte le nom du document, que le système affiche en titre. Elle est effacée à la fermeture.
- **Aperçu dans une pile de navigation.** QuickLook n'affiche sa barre d'outils (donc le Markup) que dans un `UINavigationController` : constaté sur capture, sans lui l'aperçu s'ouvre nu. Le bouton « Terminé » est le nôtre (`pdf.done`).
- **Reprendre sur place.** Chaque fois que le système enregistre des annotations (`didUpdateContentsOf`), le fichier de la note est remplacé : même identifiant, même extension, même carte. **Le système appelle ce rappel depuis un fil qui n'est pas le principal.** Une première version, dont le coordinateur était lié au fil principal, plantait à l'enregistrement (`EXC_BREAKPOINT`, vu sur iPhone par Jeff, puis reproduit par un test qui appelle le rappel depuis un fil d'arrière-plan). Le coordinateur n'est maintenant lié à aucun fil (`nonisolated`), remplace le fichier lui-même, puis prévient l'écran sur le fil principal. Le test d'arrière-plan reste comme garde. `AttachmentStore.replaceContents` copie d'abord à côté (fichier `.remplacement-…`, ignoré par la liste du dossier) puis échange d'un coup : une copie qui échoue ou une coupure laisse l'ancien PDF intact, et un identifiant sans fichier est refusé au lieu de créer une pièce jointe orpheline. La pièce jointe reçoit une nouvelle date (`markAttachmentUpdated`), ce qui l'envoie de nouveau vers iCloud, et la note remonte dans les listes.
- **La carte se refait** à la fermeture (taille, pages). L'aperçu gardé en mémoire dépend maintenant de la date du fichier, pour un PDF comme pour un dessin.
- **Les annotations sont dans le PDF.** Ce sont de vraies annotations PDF : elles se voient dans l'aperçu du système, dans Fichiers et dans l'export (`Fichiers/`). Toute autre app qui lit les PDF les montre.
- **Les images ne sont pas annotables** : seules les cartes de PDF ouvrent le Markup. Une image garde l'aperçu simple. Les ajouter demande de rafraîchir une image dans le texte de la note et ses vignettes de liste, ce que les cartes de fichier n'ont pas à faire. **À décider.**
- **Annulation :** les annotations sont enregistrées par le système, pas par l'historique d'annulation de la note.
- **Non vérifié :** l'annotation elle-même de bout en bout (tracer, valider, retrouver le trait dans la note). Le simulateur n'active pas le Markup par un toucher piloté par les tests. Vus séparément : l'aperçu avec le bouton d'annotation à l'écran, le rappel du système appelé depuis un fil d'arrière-plan (réussite et échec), et le remplacement de fichier (copie qui échoue, identifiant inconnu, reprise par un autre magasin). **À réessayer sur l'iPhone après la correction du plantage.**

### D88. Redresser les formes en gardant le doigt posé (jalon 1, correction)

*Demande de Jeff le 6 novembre 2026 : sur son iPhone, un cercle tracé au doigt dans le dessin restait de travers, alors qu'il se redressait dans l'aperçu d'AirDrop (Markup). Il a refusé un bouton « Formes » : il veut le geste d'Apple.*

- **Le geste.** Tracer la forme, puis garder le doigt immobile environ une demi-seconde à la fin du trait (moins de 5 points de mouvement), puis le lever. Le trait est alors remplacé par la forme propre. **Le redressement se fait au relevé du doigt**, pas pendant qu'on le tient comme dans Apple Notes : PencilKit ne laisse pas modifier un trait en cours.
- **Pourquoi à la main.** PencilKit (`PKCanvasView`) n'a aucune option pour redresser les formes, et le Markup d'Apple ne montre pas ce que fait sa reconnaissance. La reconnaissance est donc la nôtre (`ShapeRecognizer`), et **elle ne se comportera pas exactement comme celle d'Apple**.
- **Ce qui est reconnu :** une **ligne** (le trait reste à moins de 6 % de sa longueur de la droite, sans aller-retour), un **ovale** (trait presque fermé, qui remplit son rectangle), un **triangle** (trois sommets), un **rectangle** (quatre sommets : droit si les côtés sont à peu près horizontaux et verticaux, sinon le quadrilatère tel quel). Un cercle est un ovale. Les sommets viennent de Douglas-Peucker, et la forme à écart moyen le plus faible l'emporte (polygone ou ovale). Un arc, un zigzag, un gribouillis, un trait de moins de 40 points ou une boucle aplatie ne sont **pas** redressés et restent tels quels.
- **Ce qui n'est pas reconnu :** flèches, étoiles, losanges, pentagones, ovales penchés (l'ovale suit le rectangle du trait, pas son inclinaison), cercles à main levée trop irréguliers.
- **Détecter le doigt posé** (`StrokeHoldTracker`) : un observateur de touchers ajouté à la toile, qui ne reconnaît jamais rien, ne retient aucun toucher et laisse PencilKit tracer. Il note si le doigt était immobile à la fin. Un second doigt (zoom) annule le suivi.
- **Annuler** rend le trait tel qu'il a été tracé : le remplacement passe par l'historique d'annulation. Un retour tactile léger accompagne le redressement.
- **L'encre est gardée** : même outil, même couleur, même épaisseur moyenne. Avec la gomme ou le lasso, rien n'est redressé.
- **Lecture d'écran :** la toile annonce la forme reconnue (« ligne », « ovale », « triangle », « rectangle »), ce qui sert aussi aux tests (`drawing.canvas`).
- **Marche aussi au stylet** (même geste). Si PencilKit redresse déjà un trait au stylet sur iPad, notre passage le trouve déjà propre et le laisse à peu près inchangé.
- **Vérifié :** la reconnaissance sur des tracés fabriqués et tremblants (cercle, ovale, carré, rectangle, triangle, lignes dans trois directions, et sept cas qui ne doivent rien donner), le remplacement dans la toile, et de vrais touchers sur simulateur (un glissement suivi d'un doigt posé est redressé en « ligne », un glissement sans pause est laissé). **Non vérifié :** une vraie forme tracée à la main sur l'iPhone. Les seuils (0,5 seconde, 5 points, 6 %, 25 %, 7 %) sont des valeurs de départ à ajuster selon ce que Jeff constate.

### D89. Carte de dessin : papier seul, hauteur du dessin (jalon 1, correction)

*Demande de Jeff le 6 novembre 2026 : le bandeau gris « Dessin · Touche pour modifier » sous un dessin est moche. Il a choisi de le retirer et d'adapter la hauteur de la carte au dessin.*

- **Plus de légende.** La carte d'un dessin est le papier blanc seul, coins arrondis, avec un fin contour gris (`separator`, qui suit le mode clair ou sombre de la note). Sans contour, un papier blanc sur une note blanche n'avait pas de bord, et le bandeau gris avait l'air d'une barre détachée. Un toucher ouvre le dessin, un appui long propose Ouvrir ou Supprimer. VoiceOver dit toujours « Dessin, Touche pour modifier ».
- **Un dessin absent garde son texte.** Si le fichier n'est pas sur cet iPhone, la carte redevient une ligne avec « Ce dessin n'est pas sur cet iPhone » : sans cela, rien ne dirait pourquoi la carte est vide.
- **La hauteur suit le papier.** Le bloc `drawing` porte maintenant sa taille, `width` et `height` (clés JSON `w` et `h`, en points, tracé et marge compris), comme un lieu porte sa position. La carte a la hauteur du papier à la largeur de la note, **entre 96 et 400 points**. Un dessin très plat ou très haut a donc des bords blancs de chaque côté. Les anciennes versions de l'app ignorent ces champs.
- **Pourquoi dans le bloc.** La hauteur d'une carte doit être connue tout de suite, quand la note s'affiche, sans lire ni décoder le fichier du dessin. La taille est écrite à la fermeture de l'éditeur de dessin (`DrawingRenderer.size(of:)`), et à la création du dessin. **Un dessin d'avant D89, sans taille, garde l'ancienne forme presque carrée** (jusqu'à 280 points) jusqu'à sa prochaine retouche. Un dessin vidé perd sa taille et reprend cette forme.
- **Copie d'une note :** les blocs sont copiés tels quels, avec leur taille.
- **Pas fait :** colonnes `width` et `height` de la pièce jointe (elles existent dans la base, mais seule la note les lit ici, il n'y a pas de besoin d'une seconde source de vérité).

### D90. Convertir l'écriture à la main en texte : abandonné (jalon 3)

*Décision de Jeff le 6 novembre 2026, après l'avoir essayé sur son iPhone : les résultats ne sont pas fiables. Rien de ce jalon n'a été gardé, le code a été retiré avant d'être commité.*

- **Ce qui avait été essayé :** un bouton dans l'éditeur de dessin qui rendait le dessin en image sur papier blanc, le faisait lire par Vision (`VNRecognizeTextRequest`, français puis anglais) et proposait le texte, modifiable, à insérer sous le dessin.
- **Pourquoi c'est abandonné.** Vision est fait pour le texte imprimé. Il ne lit pas de façon fiable l'écriture à la main, surtout des lettres liées ou tracées au doigt avec un trait épais. Sur l'iPhone de Jeff, deux grosses lettres liées n'ont rien donné. Sur simulateur, avec des lettres de police propres, un mot de plusieurs lettres était lu, mais du texte qui remplit toute l'image ne l'était pas (« Je » et « Ae » à grande taille, « Sonjour » pour « Bonjour »), et les résultats variaient d'une taille d'image à l'autre. Quatre lectures avec un vote n'ont corrigé que mes lettres de test, pas de l'écriture à la main.
- **Il n'y a pas de meilleure voie publique.** PencilKit n'a pas d'API de lecture de l'écriture, et celle de Notes n'est pas appelable par une app. Scribble (écrire au stylet directement dans une zone de texte) est fourni par le système, sans rien à faire, mais ne marche qu'avec un Apple Pencil, donc pas sur iPhone.
- **Si l'on y revient :** il faudra un moteur de lecture de l'écriture, ou une approche différente (taper à côté du dessin, copier l'image), et un jeu d'essais d'écritures réelles, pas de lettres de police.
- **Ce qui reste :** le texte d'un dessin n'est pas cherchable, et le jalon 3 de la liste « Écriture manuscrite et dessin » n'est pas fait.

## Fonctions d'Apple Notes : cinquième liste

*À valider par Jeff. Demande du 6 novembre 2026 : « Recherche intelligente ». Quatre jalons : 1) étiquettes et mots-clés dans la recherche (fait, D91), 2) retrouver les pièces jointes (fait, D92), 3) lire le texte des images, des documents scannés et des PDF (fait, D93), 4) chercher dans les notes manuscrites (bloqué par D90, à décider).*

**Ce qui existait déjà et couvre une ligne de la liste :** chercher du texte dans les notes (D25 à D27), chercher par plusieurs mots à la fois, tous exigés, en début de mot (D26), filtrer les notes par étiquettes (D80 et D82).

### D91. Étiquettes et mots-clés dans la recherche (jalon 1)

- **`#voyage` dans le champ de recherche** cherche une étiquette (D80), pas le mot. Seules les notes qui portent l'étiquette sont renvoyées, y compris celles dont le mot n'apparaît qu'en étiquette. Une note qui écrit « voyage » sans dièse n'est pas trouvée par `#voyage`. Les tâches n'ont pas d'étiquettes, elles ne sortent donc pas.
- **Comme pour les mots, l'étiquette tapée est un début** (`#voy` trouve `#voyage`), sans tenir compte des accents ni de la casse. Plusieurs étiquettes sont toutes exigées. Les autres mots tapés restreignent encore le résultat (`#voyage grèce`). Un dièse seul ou suivi de chiffres (`#12`) n'est pas une étiquette : il est cherché comme du texte, comme avant.
- **L'extrait** d'une recherche d'étiquette montre les étiquettes de la note qui répondent, mises en valeur.
- **Quand le champ est vide,** l'onglet Recherche montre les étiquettes en pastilles (mêmes règles que D82 : toutes jusqu'à 12, sinon les 8 plus utilisées et « Toutes les étiquettes (N) » qui ouvre la liste complète). Un toucher écrit l'étiquette dans le champ. Sans aucune étiquette, l'écran garde son texte d'avant.
- **Quand on tape un dièse,** les étiquettes qui y ressemblent sont proposées sous le champ (`searchSuggestions`), et un toucher complète le mot.
- **Rien n'est enregistré à part,** ni migration, ni index de plus : une recherche d'étiquette seule lit les notes qui contiennent un dièse et vérifie leurs étiquettes avec `NoteTags`, comme D80. Avec des mots en plus, le texte est cherché dans l'index (1 000 résultats lus au plus) puis filtré par étiquettes. **Pas mesuré** sur 10 000 notes pour une recherche d'étiquette seule.
- **Le « mot-clé »** de la liste est couvert par ces étiquettes et par la recherche de plusieurs mots (D26). Il n'y a pas de champ « mots-clés » à part, pour la même raison que D80 : un seul endroit où écrire.
- **Code :** `SearchQuery` (lit ce qui est tapé), `SearchRepository.search`, `SearchView`. Tests : `SearchTagTests` (6) et deux parcours d'interface dans `SearchTests`.
- **Pas fait :** chercher les étiquettes d'une tâche (elles n'en ont pas), historique des recherches, filtrer les résultats par type ou par dossier (D27).

### D92. Retrouver les pièces jointes (jalon 2)

- **Un filtre « Avec des pièces jointes »** dans le filtre des notes (section « Contenu »), qui sert aussi aux dossiers intelligents (D81). Une note en a si elle contient un bloc image, vidéo, son, fichier, dessin, lien ou lieu (`NoteBlock.Kind.attachmentKinds`, `NoteListItem.hasAttachments`, `NoteFilter.hasAttachments`). Un dossier intelligent enregistré avant ce critère l'ignore, comme pour les autres critères de D81.
- **Les pièces jointes par rubrique, dans l'onglet Recherche.** Quand le champ est vide, une section « Pièces jointes » liste les rubriques qui en ont, avec leur nombre : Photos et vidéos, Dessins, Documents, Sons, Liens, Lieux (`AttachmentGroup`). Un toucher ouvre la rubrique : des **vignettes carrées** (trois par ligne) pour les photos, les vidéos et les dessins, des **lignes** (nom de la pièce jointe, titre de la note) pour le reste. Un toucher ouvre la note qui la contient. Les vignettes réutilisent les aperçus de l'éditeur (`AttachmentThumbnails`), un dessin est sur papier blanc avec un fin contour comme sa carte (D89).
- **D'où vient la liste.** Rien de nouveau en base : `AttachmentEntry.all` lit les blocs des notes vivantes qui contiennent une pièce jointe (les liens et les lieux n'ont pas de fiche en base, seulement un bloc) et les range de la plus récente à la plus ancienne selon la date de la note. Une pièce jointe retirée d'une note n'y est plus (son fichier reste, D83, mais elle n'est plus dans les blocs). Une note à la corbeille n'y est pas.
- **Les noms sont déjà cherchables** (D84) : un fichier, un lien ou un lieu se trouve en tapant son nom.
- **Choix de Claude, à confirmer : pas de rubrique « Scans ».** Apple Notes en a une. Ici une page scannée est une image comme une autre (D85) et rien ne la distingue d'une photo, donc les scans sont dans « Photos et vidéos ». Les distinguer demanderait un champ de plus sur le bloc image, ce qui touche la synchronisation.
- **Pas fait :** trier ou filtrer à l'intérieur d'une rubrique, chercher dans une rubrique, sélectionner plusieurs pièces jointes, ouvrir une pièce jointe sans passer par sa note, la même vue dans l'onglet Notes.
- **Code :** `AttachmentEntry`, `NoteRepository.observeAttachmentEntries`, `AttachmentLibrary` et `AttachmentGroupView` (dans `Search/`). Tests : `AttachmentBrowserTests` (4) et trois parcours d'interface dans `AttachmentsTests`.

### D93. Lire le texte des images, des scans et des PDF (jalon 3)

- **Ce qui est lu.** Les **images** (photos, captures, pages scannées de D85) et les **PDF**. Un dessin n'est jamais lu (D90). Un PDF qui a déjà du texte est lu par PDFKit, sans vision. Une page de PDF sans texte (un scan) est dessinée puis lue par la vision. 30 pages au plus par PDF, 200 000 caractères au plus par pièce jointe.
- **Comment.** Vision (`VNRecognizeTextRequest`, niveau précis, français et anglais, correction de langue), sur l'appareil, sans réseau. C'est du **texte imprimé ou tapé** : l'écriture à la main n'est pas lue de façon fiable (D90). Image lue à 3 000 pixels au plus sur son grand côté.
- **Une seule lecture à la fois, sur une file à part** (`TextRecognizer`). Vision bloque le fil qui l'appelle et a sa propre file à capacité limitée : huit lectures lancées ensemble depuis le réservoir de fils de Swift l'ont bloqué sans fin dans les tests. La file série règle cela et ne prend aucun fil à l'app.
- **Quand.** `AttachmentTextIndexer.run()` est lancé au démarrage de l'app (`RootView`, priorité « utilitaire »). Il lit tout ce qui manque, puis relit dès que les pièces jointes changent (ajout, PDF annoté, fichier reçu) et à chaque retour dans l'app. Les pièces jointes existantes sont donc lues au premier lancement après la mise à jour, **les plus récentes d'abord**, une à la fois. Un fichier lu n'est relu que si sa date change (PDF annoté, D87). Un fichier illisible ou sans texte est noté comme lu, avec un texte vide, pour ne pas le rouvrir à chaque fois. Un fichier **pas encore sur l'iPhone** (reçu d'iCloud sans son contenu, D83) est laissé pour plus tard.
- **Où le texte est gardé.** Une table locale `attachmentText` (migration `v10-texte-des-pieces-jointes`), **sans aucun déclencheur de synchronisation** : le texte ne voyage jamais vers iCloud et ne sort pas dans l'export. Chaque iPhone lit les fichiers qu'il a. Le texte entre dans l'index de recherche (D25) sous le genre `attachment`, tenu à jour par des déclencheurs. Effacer une pièce jointe pour de bon (purge de la corbeille, suppression reçue d'iCloud) efface aussi son texte.
- **Dans les résultats.** Une note est trouvée par le texte de sa pièce jointe, et la ligne de résultat dit **« Dans une image »** ou **« Dans un document »** avec un extrait où les mots trouvés sont en valeur. Une note déjà trouvée par son propre texte n'apparaît qu'une fois, avec son propre extrait. Le texte d'une pièce jointe ne compte que si la note est vivante **et montre encore** la pièce jointe : retirer une image d'une note n'efface pas son fichier (on peut annuler), son texte ne doit pas la faire trouver. Les étiquettes se combinent avec ce texte (`#papiers facture`). La recherche en cours se relance quand du texte est lu pendant qu'on cherche.
- **Confidentialité.** Rien ne quitte l'iPhone, donc `docs/PRIVACY.md` n'a pas besoin de changer. Une phrase pour le dire pourrait s'y ajouter, à ton choix.
- **Vérifié.** Lecture d'une image rendue avec du texte (accents et chiffres), d'une image blanche, d'un fichier illisible, d'un PDF avec texte, d'un PDF scanné ; trouver une note par le texte d'une image et d'un PDF ; une seule fois par note ; note à la corbeille puis restaurée, image retirée de la note ; purge ; PDF annoté relu ; dessin et fichier absent laissés. Un parcours d'interface sur simulateur : la note d'exemple (`-demo-attachments`) porte maintenant une photo de « Facture électricité », et chercher « electricite » la trouve avec « Dans une image ».
- **Non vérifié, car cela demande de vraies photos et un vrai iPhone :** la qualité de lecture sur des photos réelles (de travers, floues, mal éclairées, à la lumière), le temps et la batterie pour lire une grosse photothèque au premier lancement (le test d'interface le plus lent du lot a pris 136 s au lieu de 20 s, je ne sais pas si la lecture en est la cause), le comportement avec des fichiers reçus d'iCloud après coup. Les textes de test sont de grandes lettres de police propres, comme en D90 : **ils ne prouvent rien sur des photos réelles.**
- **Pas fait :** lire d'autres langues que le français et l'anglais, lire les documents Word ou texte joints (un fichier `.txt` n'est pas lu), un réglage pour couper la lecture, une jauge de progression, relancer toute la lecture à la demande.

### Jalon à venir (à valider par Jeff avant de commencer)

- **Jalon 4, notes manuscrites.** **Bloqué par D90.** Vision ne lit pas de façon fiable l'écriture à la main, et il n'existe pas d'API publique pour la lire. Chercher dans un dessin demanderait la même lecture.

## Fonctions d'Apple Notes : sixième liste

*À valider par Jeff. Demande du 6 novembre 2026 : « Sécurité et confidentialité ». Quatre jalons, plan validé (D95) : 1) mot de passe et notes verrouillées (fait, D96), 2) le même mot de passe sur tous les appareils (fait, D97), 3) Face ID et Touch ID (fait, D99), 4) pièces jointes et tâches des notes verrouillées.*

**Ce qui existait déjà et couvre deux lignes de la liste :** synchroniser les notes via iCloud et les retrouver sur plusieurs appareils (jalon 5, D32 et suivantes). Le texte des notes est déjà chiffré de bout en bout dans iCloud (`encryptedValues`). Ce que la liste ajoute, c'est de cacher une note **sur l'iPhone lui-même**, à quelqu'un qui tient l'appareil déverrouillé.

### D94. Verrouiller une note : les choix de Jeff

*Réponses de Jeff le 6 novembre 2026.*

- **Un seul mot de passe pour toutes les notes verrouillées**, comme Apple Notes. Il se crée la première fois qu'on verrouille une note et sert sur tous les appareils.
- **Titre visible, contenu caché.** Dans les listes, une note verrouillée montre son titre et un cadenas, sans aperçu, sans image, sans étiquettes ni pastilles. Le titre reste donc lisible sur l'iPhone et en clair dans la base : il faudra le dire à l'écran quand on verrouille (« ne mets rien de sensible dans le titre »).
- **Ni recherche ni export du contenu.** Une note verrouillée sort de l'index de recherche (son titre y reste) et de l'export, tant qu'elle est verrouillée. Le texte n'est jamais gardé en clair pour la retrouver.

### Ce que je propose pour la suite (à valider, rien n'est écrit en code)

- **Comment c'est protégé.** Le contenu de la note (`blocks`) est chiffré (AES-GCM, CryptoKit) avec une clé aléatoire. Cette clé est elle-même chiffrée avec une clé tirée du mot de passe (PBKDF2, sel aléatoire, beaucoup d'itérations). Changer le mot de passe ne rechiffre donc pas les notes. Le texte brut (`plainText`) d'une note verrouillée est vidé, et les déclencheurs de l'index (D25) ne la lisent plus.
- **Ce qui part vers iCloud** est le contenu chiffré, tel quel, donc rien de plus lisible qu'aujourd'hui.
- **Oubli du mot de passe.** Comme Apple Notes : aucun moyen de lire les anciennes notes verrouillées. On peut en créer un nouveau, qui ne vaut que pour les notes verrouillées après. Il n'y a pas d'autre porte, sinon le chiffrement ne protégerait rien.
- **Reverrouillage.** Une note déverrouillée se reverrouille quand on quitte la note, quand l'app passe en arrière-plan ou après un délai.

### D95. Plan validé par Jeff le 6 novembre 2026

*Le jalon 4 est fait en D129 : les fichiers des notes verrouillées sont chiffrés et le bouton « Verrouiller » est montré à tous.*

- **Le verrouillage n'est montré qu'après le jalon 4.** Les jalons 1 à 3 se construisent dans l'ordre, mais le bouton « Verrouiller » reste caché tant que les pièces jointes et les tâches ne sont pas traitées. Une version intermédiaire ferait croire à une protection qu'elle n'a pas (une photo d'une note verrouillée resterait lisible).
- **Une case liée à une tâche (D60) et le verrouillage s'excluent.** Une note qui contient des cases liées ne peut pas être verrouillée, et une note verrouillée ne peut pas en recevoir. Le message dit : « Cette note contient des tâches. Retire leur lien pour la verrouiller. » C'est une seule règle, au lieu de cacher les tâches dans le calendrier, les rappels et la synchronisation.
- **L'ordre change : le mot de passe commun avant la biométrie.** Sans lui, un deuxième appareil ne peut pas ouvrir les notes verrouillées.
- **Mot de passe : une longueur minimale** est imposée, car un code court reste devinable quel que soit le réglage.
- **Limites à garder en tête.** Le chiffrement protège contre quelqu'un qui tient l'iPhone déverrouillé ou qui lit une sauvegarde. Il ne protège pas contre un appareil déjà compromis ni contre un mot de passe faible.

### Jalons, dans l'ordre

1. **Mot de passe et notes verrouillées** (D96).
2. **Le même mot de passe sur tous les appareils** (D97). La clé enveloppée voyage vers iCloud dans un enregistrement à part : un champ de plus dans le schéma CloudKit, à déployer en Production avant TestFlight (comme D52 et D61). Changer le mot de passe, le réinitialiser.
3. **Face ID et Touch ID** (D99). La clé est gardée dans le Trousseau, protégée par la biométrie. Il faut `NSFaceIDUsageDescription` dans `Info.plist`. Le mot de passe reste le recours.
4. **Les trous autour de la note.** Fichiers des pièces jointes chiffrés, texte lu dans les images (D93), tâches liées, rappels, dossiers intelligents (D81), suggestions, corbeille, copies. Revue de sécurité de tous les endroits où le contenu d'une note est copié. Le bouton « Verrouiller » apparaît à la fin de ce jalon.

### D96. Mot de passe et notes verrouillées (jalon 1)

- **Où est le contenu.** Une note verrouillée garde son titre en clair. Son contenu (le JSON des blocs) est remplacé dans `blocks` par une enveloppe `locked:1:` suivie du texte chiffré en base 64 (AES-GCM, CryptoKit). Il n'y a **aucune colonne de plus** sur `note` : l'enveloppe n'est pas du JSON, donc tout le code qui lit les blocs voit une note sans bloc, et `SyncCodec` en tire un texte brut vide. La note voyage vers iCloud comme avant, sans changer le schéma CloudKit.
- **Le texte brut est vidé** (`plainText = ""`) à chaque chiffrement. Les déclencheurs de l'index (D25) n'y trouvent donc rien : le titre reste cherchable, le contenu non. Le filtre d'export laisse les notes verrouillées de côté (`isExportable`).
- **Le mot de passe et la clé** (`NoteLockService`). Une clé de 256 bits est tirée au hasard à la création. Elle est chiffrée par une clé que le mot de passe produit (PBKDF2 HMAC-SHA256, **600 000 tours**, sel de 16 octets), et la table `noteLock` (migration `v11-mot-de-passe-des-notes`, une seule ligne) garde le sel, le nombre de tours et la clé chiffrée. Le mot de passe n'est écrit nulle part. Changer le mot de passe ne rechiffrera donc pas les notes. La clé en clair n'existe qu'en mémoire (`lock()` l'oublie). Deux saisies équivalentes en Unicode donnent la même clé.
- **Choix de Claude, à confirmer : 8 caractères au moins.** C'est le seul contrôle de force. Un mot de passe court reste devinable quel que soit le réglage.
- **L'éditeur.** `NoteEditorView` garde son nom et son appel (cinq écrans l'utilisent). Il montre `LockedNoteView` (titre, cadenas, « Déverrouiller », mot de passe demandé tout de suite) tant que la note est verrouillée, puis `NoteEditorContent` (l'ancien éditeur, renommé). En mémoire la note est lisible, et `NoteEditorModel` ne l'écrit qu'**après l'avoir chiffrée** (`sealed(with:)`). Rien d'autre ne change dans la sauvegarde, la copie en conflit comprise (un test le vérifie).
- **Reverrouillage.** Quitter la note oublie la clé. Passer en arrière-plan enregistre, oublie la clé et ramène à l'écran du cadenas. Pendant que l'app n'est pas active, un voile cache la note, pour le sélecteur d'applications. **Non vérifié sur un appareil.**
- **Verrouiller depuis la note** (menu « Plus d'actions ») : « Verrouiller la note », « Verrouiller maintenant » et « Retirer le verrou ». La première fois, le mot de passe est créé (avec la phrase « si tu l'oublies, tes notes resteront illisibles » et celle sur le titre visible). Sans titre, la première ligne du texte en tient lieu au verrouillage, car le titre est tout ce qu'on voit de la note. **Pas fait :** verrouiller depuis la liste (appui long, balayage).
- **Case liée à une tâche (D95).** Le verrouillage est refusé avec « Cette note contient des tâches. Retire leur lien pour la verrouiller. ». Une note verrouillée ne propose plus « Transformer en tâche », « Transformer la ligne », « Extraire les tâches » ni « Dupliquer », ni le menu des pièces jointes : tout cela copierait le contenu ailleurs, en clair.
- **Dans les listes.** Un cadenas à côté du titre (`NoteRow`) ou au centre de la vignette (`NoteCard`), sans aperçu, sans image, sans pastille d'étiquette (`NoteListItem.isLocked`). Les étiquettes du titre restent, puisque le titre est en clair.
- **Un doublon ou une copie en conflit d'une note verrouillée** garde l'enveloppe telle quelle (`insertCopy`). Avant ce correctif, `setBlocks([])` aurait effacé le contenu. Ses pièces jointes restent celles de l'original : jalon 4.
- **Le bouton n'est pas montré aux utilisateurs.** `NoteLockFeature.isVisible` vaut `true` seulement en Debug (D95). Une note déjà verrouillée, elle, s'ouvre toujours.
- **Une note verrouillée sur un autre appareil** n'a pas la clé ici. L'écran dit « Elle a été verrouillée avec un autre mot de passe » et propose rien d'autre : créer un mot de passe ici ne l'ouvrirait pas. C'est le jalon 2.
- **Ce qui reste en clair, à traiter au jalon 4.** Les fichiers des pièces jointes et leur texte lu (`attachmentText`, qui reste dans l'index même si la recherche ne renvoie plus la note), les tâches liées (interdit à la source), les rappels, les dossiers intelligents, la corbeille et sa purge, les pièces jointes partagées avec une copie.
- **Vérifié.** Chiffrement et déchiffrement, mauvaise clé, enveloppe abîmée, deux chiffrements différents du même texte ; mot de passe créé, refusé trop court, jamais remplacé, mauvais mot de passe, clé absente de la base ; contenu hors de la base en clair et de l'index, titre cherchable ; liste, export, doublon et copie en conflit ; l'éditeur (verrouiller, modifier sans copie en conflit, retirer le verrou, case liée refusée). Un parcours d'interface sur simulateur : créer le mot de passe, verrouiller, verrouiller maintenant, la liste ne montre que le titre, mauvais mot de passe refusé, bon mot de passe qui rouvre le texte (`LockTests`). 553 tests du package passent.
- **Non vérifié.** Le temps de 600 000 tours sur un iPhone (attendu d'une demi-seconde environ, pas mesuré, et fait hors du fil principal), le voile du sélecteur d'applications, le reverrouillage en arrière-plan sur un appareil, le comportement avec VoiceOver et la saisie automatique des mots de passe d'iOS (le champ est déclaré « nouveau mot de passe » à la création).
- **Code.** `NoteCipher` et `Note.sealed/opened` (`NoteLock.swift`), `NoteLockService`, `Locking/` (`LockedNoteView`, `NoteLockPasswordSheet`, `NoteEditorContent+Lock`, `NoteLockFeature`). Tests : `NoteLockTests` (20), `NoteLockEditorTests` (7), `LockTests` (interface).

### D97. Le même mot de passe sur tous les appareils (jalon 2)

- **Un trousseau, pas une clé.** La table `noteLock` (migration `v12-trousseau-synchronise`, qui reprend le mot de passe de D96 s'il existe) a **une seule ligne**, de numéro fixe, qui porte `keys` : le texte JSON d'un `NoteKeyRing`, c'est-à-dire la liste des clés de notes chiffrées par un mot de passe (`WrappedNoteKey` : identifiant de clé, sel, tours, clé chiffrée, dates). Elle voyage vers iCloud comme les autres éléments : nouvelle sorte `SyncKind.noteLock`, type d'enregistrement `NoteLock`, champ `keys` dans `encryptedFields` (chiffré de bout en bout en plus de l'être par le mot de passe).
- **Pourquoi une liste.** Deux appareils qui créent chacun un mot de passe avant de se parler produisent **deux clés différentes**, et des notes déjà verrouillées avec chacune. Choisir un gagnant rendrait les notes de l'autre illisibles pour toujours. Le trousseau se fusionne donc **en gardant toutes les clés** (`NoteKeyRing.merged`, appelé par `SyncMerge` pour ce champ) : pour une même clé, la version dont le mot de passe a changé en dernier gagne, à égalité on départage sur la valeur. La fusion donne le même résultat dans les deux sens, sur tous les appareils. Une clé n'est jamais supprimée.
- **Ouvrir.** Saisir un mot de passe essaie toutes les clés du trousseau et garde en mémoire celles qu'il ouvre (`NoteLockService.unlock`). Une note s'ouvre avec la clé qui la déchiffre (`key(opening:)`). Une nouvelle note se verrouille avec la clé **la plus récente** parmi celles qui sont ouvertes. Si aucune clé ouverte n'ouvre une note, l'écran dit « Elle a été verrouillée avec un autre mot de passe ». Si le trousseau n'est pas encore arrivé d'iCloud : « Le mot de passe n'est pas encore arrivé… ».
- **Changer le mot de passe** (Réglages, section « Notes verrouillées », visible seulement quand un mot de passe existe). Il faut donner l'actuel. Il rechiffre **les mêmes clés** avec un nouveau sel : aucune note n'est touchée. Les autres appareils reçoivent le trousseau et demandent le nouveau mot de passe. **Le même mot de passe est refusé** (« Choisis un mot de passe différent de l'actuel. »), y compris deux saisies équivalentes en Unicode : il aurait seulement changé le sel, sans rien protéger de plus. Un mauvais mot de passe actuel est signalé avant. Demandé par Jeff le 6 novembre 2026. Ni changer ni réinitialiser ne laisse les notes ouvertes : les clés ouvertes pendant l'opération sont oubliées (un test d'interface a trouvé ce défaut).
- **Mot de passe oublié** (« J'ai oublié le mot de passe »). Une **nouvelle clé** avec un nouveau mot de passe, pour les notes verrouillées à partir de là. Les anciennes clés restent dans le trousseau : les anciennes notes s'ouvrent toujours avec l'ancien mot de passe, si on le retrouve, sur tous les appareils. Sans lui, elles restent fermées (D94). **Choix de Claude, à confirmer :** Apple Notes fait pareil, mais le texte l'explique plus brièvement.
- **Pas fait.** Supprimer une clé perdue (et ses notes), changer le mot de passe d'une clé que le mot de passe actuel n'ouvre pas, faire savoir à un appareil qui a déjà des notes ouvertes qu'un mot de passe vient d'être changé ailleurs (il garde la clé en mémoire jusqu'au reverrouillage, ce qui est sans danger puisque la clé ne change pas).
- **À faire par Jeff avant TestFlight, comme pour D52 et D61 :** le type d'enregistrement `NoteLock` avec son champ `keys` (texte) doit exister dans le schéma CloudKit en Development, puis être déployé en Production. Crée un mot de passe de notes verrouillées sur un appareil de développement, ou ajoute-les à la main dans la console. Sans cela, l'envoi du trousseau échouerait en Production et les notes verrouillées ne s'ouvriraient que sur l'appareil qui les a verrouillées. Ajouté à `docs/APPSTORE.md`.
- **Vérifié.** Fusion du trousseau (toutes les clés gardées, version la plus récente, même résultat dans les deux sens, texte stable, texte illisible) ; changement de mot de passe (les notes verrouillées avant restent lisibles, l'ancien est refusé, l'actuel est exigé, longueur minimale) ; réinitialisation (ancien mot de passe pour les anciennes notes, nouveau pour les récentes, notes pas ouvertes d'office) ; reprise du mot de passe de D96 par la migration ; mise en file d'envoi. **Scénarios à deux appareils avec le faux iCloud :** un deuxième appareil ouvre une note verrouillée sur le premier avec le même mot de passe ; le serveur ne voit ni le mot de passe ni la clé ; un changement arrive sur l'autre appareil ; deux mots de passe créés chacun de son côté sont **tous deux gardés** et chacun ouvre ses notes sur les deux appareils ; un mot de passe réinitialisé ailleurs laisse l'ancien ouvrir les anciennes notes ; pas de renvoi en boucle ; aller-retour CloudKit. Deux parcours d'interface (créer, verrouiller et rouvrir ; changer le mot de passe depuis les Réglages). 7 tests de synchronisation et 11 tests de plus dans le cœur.
- **Non vérifié, car cela demande iCloud et un compte développeur :** le vrai comportement de CloudKit pour ce type d'enregistrement (création du schéma, conflit `serverRecordChanged` sur l'élément de numéro fixe), exactement comme pour le jalon 5. Le faux iCloud se comporte comme CloudKit pour ce qui nous intéresse, mais il n'a jamais parlé au vrai.
- **Tests d'accessibilité.** `testEmptyNotes`, `testNoteEditor` et `testTasks` échouent déjà sur le commit d'avant le jalon 1 de cette liste (contraste de « Tout commence ici », éléments sans description). `testNotesAtLargestTextSize` est instable : contraste de « il y a 5 secondes », échoué puis réussi sur le même code. Aucun n'est lié au verrouillage.
- **Code.** `NoteKeyRing`, `WrappedNoteKey`, `NoteLockRecord` (`NoteKeyRing.swift`), `NoteLockService` (trousseau, changer, réinitialiser), `SyncKind.noteLock`, `SyncCodec`, `SyncStore`, `SyncMerge`, `CloudKitMapping`, `NoteLockPasswordSheet` (quatre modes), réglages. Tests : `NoteLockTests` (+11), `NoteLockSyncTests` (7), `LockTests` (+1, interface).

### D98. Dessin : le doigt et le Pencil suivent le réglage du système

*Demande de Jeff le 6 novembre 2026, après avoir demandé pourquoi l'éditeur distinguait le doigt et le Pencil et ce que fait Apple Notes.*

- **Le bouton du haut est retiré** (« Dessiner avec le doigt » / « Apple Pencil seulement ») avec son réglage retenu `drawingAllowsFinger`. Il doublait un réglage qu'Apple fournit déjà.
- **La toile suit le système** (`canvasView.drawingPolicy = .default`), comme Notes. Sur iPhone, sans Pencil, le doigt dessine. Sur iPad, le réglage « Dessiner uniquement avec l'Apple Pencil » (Réglages > Apple Pencil) décide : actif, le doigt fait défiler la toile, éteint, il dessine aussi.
- **Textes retirés** du catalogue : « Dessiner avec », « Dessiner avec le doigt », « Apple Pencil seulement », « Dessiner avec le doigt ou le stylet ».
- **Contrepartie.** Sur iPad, qui veut dessiner au doigt avec un Pencil associé doit éteindre le réglage dans les Réglages du système. Un ancien choix « Apple Pencil seulement » gardé par l'app est simplement ignoré.
- **Non vérifié, car cela demande un iPad avec Apple Pencil :** que `.default` se comporte comme décrit. C'est le comportement documenté de PencilKit, mais je ne l'ai pas essayé.

### D99. Face ID et Touch ID (jalon 3)

- **Où sont les clés.** Dans le **Trousseau de l'iPhone**, en **un seul élément** (une seule reconnaissance ouvre toutes les clés). `KeychainBiometricKeyStore` l'écrit avec la règle `biometryCurrentSet`, `WhenPasscodeSetThisDeviceOnly`, sans passer par le Trousseau iCloud. Si les visages ou les empreintes enregistrés **changent**, l'élément devient illisible et l'app repart du mot de passe : quelqu'un qui ajouterait son visage sur un iPhone déverrouillé n'ouvre rien. Un code d'accès réglé est nécessaire (condition d'Apple).
- **Qui choisit.** Rien n'est allumé d'office. Après la **création du premier mot de passe**, une fenêtre propose « Utiliser Face ID ? » (ou Touch ID, Optic ID, selon l'appareil). On peut aussi l'allumer ou l'éteindre dans **Réglages, Notes verrouillées, « Déverrouiller avec Face ID »**. L'allumer demande le mot de passe, car les clés ne sont ouvertes qu'avec lui. L'éteindre efface les clés du Trousseau. Sans biométrie sur l'appareil, rien n'est montré.
- **À l'ouverture d'une note verrouillée depuis une liste**, Face ID est demandé tout de suite. Annuler ou ne pas être reconnu ouvre la saisie du mot de passe, qui reste toujours le recours. **Après « Verrouiller maintenant »**, la note reste fermée et ne demande rien tant qu'on ne touche pas « Déverrouiller » (un test d'interface avait montré que Face ID la rouvrait aussitôt). Cela change aussi le comportement sans biométrie : le mot de passe n'est plus demandé tout seul à ce moment-là.
- **Une clé qui n'est plus dans le trousseau d'iCloud** n'ouvre rien : elle est écartée et, si plus aucune ne reste, la biométrie est éteinte. Les clés reçues d'un autre appareil sont ajoutées au Trousseau biométrique la prochaine fois qu'on tape le mot de passe. **Changer le mot de passe** garde la biométrie (les clés sont les mêmes). **Réinitialiser le mot de passe l'éteint** (la nouvelle clé n'y est pas, et on ne peut pas relire l'ancien contenu sans reconnaissance) : il faut la rallumer.
- **Pour les tests.** `ManualBiometrics`, une biométrie en mémoire qui reconnaît toujours la personne (ou échoue sur demande), et `-fake-biometrics` pour les tests d'interface (Debug seulement, D47). `NoBiometrics` par défaut dans les aperçus. `NSFaceIDUsageDescription` est dans `Info.plist` et `project.yml` : « Minglezy utilise Face ID pour ouvrir tes notes verrouillées. »
- **Choix de Claude, à confirmer :** Face ID est proposé une fois, à la création, puis seulement dans les Réglages. Il n'y a pas de bouton « Utiliser le mot de passe » à côté de Face ID : l'annulation y mène.
- **Vérifié.** Avec la biométrie simulée : allumer exige les notes ouvertes, refus sans matériel, ouverture après un nouveau lancement sans mot de passe, annulation (notes fermées, biométrie toujours allumée), clés périmées écartées et effacées, biométrie changée qui ramène au mot de passe, mot de passe qui ajoute les clés reçues, réinitialisation qui éteint, changement qui garde (10 tests). Un parcours d'interface : créer le mot de passe, accepter Face ID, verrouiller maintenant, la note reste fermée, « Déverrouiller » l'ouvre sans mot de passe, éteindre dans les Réglages, le mot de passe est de nouveau demandé.
- **Non vérifié, et c'est le gros point de ce jalon.** **`KeychainBiometricKeyStore` n'a jamais tourné avec une vraie biométrie** : ni l'écriture dans le Trousseau avec `biometryCurrentSet`, ni la lecture après reconnaissance, ni le comportement quand les visages changent, ni la fenêtre du système et son texte. J'ai essayé d'enregistrer un visage fictif sur le simulateur et de le faire reconnaître : l'enregistrement n'a pas pris (le Trousseau a répondu « indisponible »), et j'ai retiré ce test. **À essayer sur un iPhone avec Face ID avant de s'y fier :** allumer, verrouiller, rouvrir, annuler, puis ajouter un visage dans les réglages d'iOS et vérifier que le mot de passe est redemandé.
- **Code.** `BiometricKeyStore.swift` (protocole, `KeychainBiometricKeyStore`, `ManualBiometrics`, `NoBiometrics`), `NoteLockService` (allumer, éteindre, ouvrir par biométrie, mise à jour des clés), `LockedNoteView` (`opensAutomatically`), `NoteLockPresentations` (la fenêtre de proposition, sortie de l'éditeur pour sa taille), `SettingsView`. Tests : `NoteLockBiometricsTests` (10), `LockTests` (+1, interface).

### D100. Corbeille, conversions en tâches, priorités, terminées (« 1 bis », première partie)

*Demandé par Jeff le 6 novembre 2026, en cinq points. Les points 1 à 4 sont faits ici, le point 5 (tâches récurrentes) attend sa validation, voir plus bas.*

- **Corbeille (point 1).** « Supprimées récemment » permet maintenant de **supprimer pour de bon un élément, de tout genre** (note, tâche ou dossier), par un balayage vers la gauche avec confirmation. Le menu Options (trois points) propose **« Sélectionner »** et **« Tout supprimer »**. En mode sélection, la barre d'onglets se cache, comme dans les notes, et le menu Actions offre **« Tout sélectionner », « Restaurer » et « Supprimer pour de bon »** sur les éléments choisis, après confirmation (« Supprimer 3 éléments pour de bon »). La restauration en un geste (bouton ou balayage vers la droite) reste telle quelle. « Tout supprimer » passe du bouton de la barre au menu Options (`trash.empty` y est resté).
- **Côté cœur.** `TrashSelection` (notes, tâches, dossiers choisis), `TrashRepository.restore(_:)` et `deletePermanently(_:)`. La suppression définitive **ignore tout ce qui n'est pas à la corbeille** : un élément vivant glissé dans le choix n'est jamais effacé. Elle efface les images des notes, rend « sans dossier » ce que contenait un dossier effacé et passe, comme `emptyAll` et `purgeExpired`, par une seule fonction (`erase`), qui ne dupliquait plus trois fois le même code. Les suppressions partent vers les autres appareils par les déclencheurs de D29, comme la purge (testé à deux appareils).
- **Transformations en tâches retirées (point 2).** Disparus : « Transformer en tâche », « Transformer la ligne en tâche » et « Extraire les tâches », avec leur feuille (`TaskExtractionSheet`), `TaskExtracting` et ses versions de test, le module **`MinglezyAI`** entier (Foundation Models) et ses tests, les arguments `-fake-ai` et `-fake-ai-off`, `TaskItem(convertingFrom:)`, `PlusFeature`, `openCheckboxTextAtCaret`, `caretOnOpenCheckbox`, `linkCheckboxAtCaret`. Cela annule D17 (conversion d'une note), la partie « ligne cochable vers tâche » de D23 et D60 pour la naissance du lien, et D46 (extraction). Le test d'interface « la ligne liée suit sa tâche dans les deux sens » est retiré : plus rien ne crée de lien depuis l'interface.
- **Gardé, volontairement.** Le **lien d'une case vers sa tâche** déjà créé (D58, D60) : une note qui en porte un le suit encore, et le menu propose « Voir la tâche liée ». Les tâches gardent `sourceNoteId` (pastille de la note, « Voir la note d'origine »). La **suggestion** « Transformer ces cases à cocher en tâches ? » (D35) n'était pas dans la liste de Jeff et reste : **à confirmer** s'il faut la retirer aussi.
- **Conséquence pour Minglezy Plus, à décider.** L'extraction était **la seule fonction de Plus** (D83 l'avait signalé). L'écran d'abonnement n'a plus rien à proposer : sa ligne sur l'IA est retirée, mais le texte « Tout le reste reste gratuit pour toujours » et le bouton « Découvrir Minglezy Plus » des réglages sont toujours là. **Je n'ai rien touché d'autre** (StoreKit, produits, `EntitlementService`, réglages). Retirer Plus entièrement, ou lui trouver une nouvelle fonction, est une décision de Jeff, à prendre avant la soumission : aujourd'hui l'écran vendrait un abonnement qui ne donne rien.
- **Priorités (point 3).** Le libellé (« Haute », « Moyenne », « Basse ») n'est plus écrit dans les lignes de tâche (onglet Tâches, dossiers, calendrier, feuille des tâches d'une note). **Le drapeau coloré reste** : rouge pour haute, orange pour moyenne, bleu pour basse, rien sans priorité. VoiceOver continue de dire « Priorité haute ». La priorité reste aussi dans le modèle, l'éditeur de tâche, le classement (D15) et l'export. *Une première version avait retiré le drapeau avec le libellé, Jeff l'a corrigé.*
- **Tâches terminées (point 4).** La page Tâches avait déjà la section « Terminées » et le titre barré, comme les dossiers. Ce qui manquait : (1) **la limite de 30** (D15, D59) sur la page Tâches **et** sur les dossiers : une tâche terminée était alors introuvable. Elle est supprimée, toutes les terminées restent consultables, la plus récente d'abord. La liste est paresseuse, donc la lecture complète ne pèse pas à l'écran ; (2) **le calendrier** mélangeait les tâches du jour : les terminées passent maintenant sous une rubrique « Terminées », comme dans la liste. Rouvrir une tâche (case ou action « Rouvrir ») la remet parmi les ouvertes, avec son échéance, donc à sa place dans la liste, le calendrier et le dossier. Une tâche qui se répète n'est pas concernée, voir D61 et D178.
- **Limite connue.** Avec des milliers de tâches terminées, la page lit tout à chaque changement de la base. Si cela se mesure lent, la rubrique pourrait se replier et ne charger qu'à l'ouverture. Pas mesuré.
- **Non vérifié.** Aucun essai sur un iPhone réel. Le multi-sélection et les confirmations sont testés dans le simulateur (iPhone 18 Pro).
- **Tests.** Cœur : choix mêlé restauré ou supprimé, élément vivant ignoré, contenu d'un dossier gardé, 45 tâches terminées toutes présentes, 40 dans un dossier, rouvrir (7 tests, dont un remplace celui de la limite de 30). Synchronisation : suppression définitive propagée à un second appareil. Interface : choisir plusieurs éléments puis les supprimer pour de bon, terminer et rouvrir dans le calendrier et la liste. Retirés : 3 parcours d'interface de conversion, 2 d'extraction, les tests de `MinglezyAITests`, 3 tests du cœur et 2 de l'éditeur. Un parcours de l'écran d'abonnement s'ouvre maintenant depuis les réglages.

### Point 5, tâches récurrentes dans le calendrier : proposition à valider (rien n'est écrit en code)

Ce que Jeff demande contredit D61 : toutes les occurrences visibles dans le calendrier, un rythme avec jours choisis, une date de fin et des exceptions, et une occurrence modifiable ou supprimable seule. D61 avait choisi **une seule ligne par tâche qui avance à sa prochaine échéance**, sans fin, sans jours choisis ni historique. Les deux ne tiennent pas ensemble. Voici ce que je propose, et ce qu'il faut décider.

- **La règle.** `Recurrence` devient une règle : rythme (jour, semaine, mois, année), **intervalle** (« toutes les 2 semaines », facultatif), **jours de la semaine** (rythme hebdomadaire), **date de fin** facultative. La **date de début est l'échéance de la tâche**. Elle reste dans la colonne `recurrence`, en JSON ; l'ancienne valeur (`weekly`…) se lit toujours, donc pas de perte.
- **Les occurrences ne sont pas des lignes.** Elles sont **calculées** pour la période affichée (une grille de calendrier, 42 jours au plus). Une série illimitée ne remplit donc jamais la base, et **un doublon est impossible** : une occurrence se reconnaît à (tâche, date d'origine). Un seul enregistrement par série à synchroniser, comme aujourd'hui.
- **Ce qui est propre à une occurrence** vit dans une petite table `taskOccurrence` (tâche, date d'origine, état : faite, supprimée, ou modifiée avec son titre, sa date ou ses détails). Elle sert aussi d'**exception** : supprimer une occurrence, c'est écrire « supprimée » pour cette date. Chaque ligne se synchronise et se fusionne seule, donc modifier une occurrence sur un iPhone n'écrase pas les autres sur l'autre. Il faut ajouter un type `TaskOccurrence` au schéma CloudKit et le déployer en production, comme pour `isPinned` (D80).
- **Modifier une récurrence** demande « Cette occurrence » ou « Toutes les occurrences », comme Calendrier d'Apple. « Toutes » change la règle, « cette occurrence » écrit une ligne dans `taskOccurrence`. Les occurrences déjà faites ne bougent pas.
- **Terminer une occurrence** la coche seule : elle passe sous « Terminées » (point 4), barrée, avec sa date, et la série continue. **Cela remplace la règle « terminer fait avancer la tâche » de D61**, et permet d'annuler une occurrence faite, ce que D61 refusait.
- **La liste Tâches** montre, pour chaque série, **l'occurrence ouverte la plus proche** (pas des centaines de lignes) ; le calendrier montre toutes celles de la période. Le rappel suit la même règle : seule la prochaine occurrence de chaque série est programmée (iOS limite à 64 notifications), reprogrammée à chaque terminaison et à chaque lancement (D39).
- **À décider par Jeff.**
  1. Valider ce renversement de D61, surtout « terminer coche une occurrence au lieu de faire avancer la tâche ».
  2. Une occurrence **passée et jamais cochée** : en retard dans la liste (toutes, ou seulement la plus récente), ou ignorée ? Une tâche quotidienne oubliée un mois ferait trente lignes en retard. Je propose **la plus récente seulement**, les autres restent visibles dans le calendrier.
  3. **Intervalle** (« toutes les 2 semaines ») : dans la demande ? Je l'ai prévu car il ne coûte presque rien en plus, mais Jeff ne l'a pas écrit.
  4. **Fin de série** : seulement une date, ou aussi « après N fois » ?
  5. Les tâches reçues d'un iPhone sans la mise à jour liraient une règle nouvelle comme « ne se répète pas » (D61) : acceptable ?
- **Découpage proposé, un jalon à la fois.** A, la règle, le calcul des occurrences et leur affichage dans le calendrier (lecture seule), avec des tests de dates (fins de mois, années bissextiles, changement d'heure). B, terminer, modifier et supprimer une occurrence (`taskOccurrence`, les deux choix « cette occurrence » et « toutes »). C, synchronisation, rappels, export.

### D101. Glisser une tâche pour la placer où l'on veut

*Demandé par Jeff le 7 novembre 2026. Plan validé avec lui : dossiers et onglet Tâches, mode « Réorganiser ».*

- **Le geste : un appui long directement sur la ligne, sans mode** (comme TickTick). La tâche se soulève, la liste ouvre un espace sous le doigt, on la dépose où l'on veut. Cela marche dans la section « Tâches » d'un dossier et dans l'onglet Tâches. Les tâches terminées, le calendrier et les notes ne se glissent pas. Une première version passait par un bouton « Réorganiser » avec des poignées : Jeff l'a jugée peu limpide et n'a pas su glisser, elle est retirée (bouton, menu et textes).
- **L'onglet Tâches devient une seule liste, comme un dossier** (demande de Jeff, le même jour : « comme la page dossier »). Les titres de groupes **En retard, Aujourd'hui, À venir, Sans date disparaissent** et la tâche glisse n'importe où. Chaque ligne garde sa date écrite (« Aujourd'hui », « Demain », « Hier », en rouge si la tâche est en retard). Tant qu'on n'a rien déplacé, l'ordre est le même qu'avant, puisque les tâches se rangent dans l'ordre des anciens groupes (`TaskGrouping.folderOrder`). **Cela remplace le regroupement de D15 dans l'onglet** (la fonction `TaskGrouping.sections` reste pour l'accueil et la feuille des tâches d'une note). Glisser ne change jamais l'échéance. Une première version ne glissait qu'à l'intérieur d'un groupe, Jeff a demandé la liste unique. Revenir aux titres tient dans `TasksView`, mais ils ne peuvent pas coexister avec un ordre libre.
- **Comment.** `draggable` sur la ligne (`TaskDragItem`, l'identifiant de la tâche) et `dropDestination` sur la liste, qui donne l'endroit de dépôt et ouvre l'espace. `onMove` reste aussi, sans bouton : il ne sert plus qu'aux actions d'accessibilité de la liste. Le code est partagé dans `TaskReordering` (onglet et dossiers). **Le menu contextuel des tâches ouvertes est retiré** : il répétait les glissements latéraux (ranger, favori, supprimer) et se disputait l'appui long avec le glisser. Un test dans le calendrier l'a montré : l'appui long ouvrait le menu et le glissement tombait sur « Ranger dans ». Les tâches terminées, qui ne se glissent pas, gardent leur menu. **Le glisser marche aussi dans la liste du jour du calendrier** (une première version l'oubliait, Jeff l'a signalé : c'est là qu'il range ses tâches). On peut aussi la déposer sur un jour de la grille pour changer son échéance (D102). **Non vérifié au doigt** : jusqu'où il faut bouger pour que le glisser prenne sur un vrai iPhone.
- **Données.** `TaskItem.sortOrder`, un nombre **facultatif** (migration `v13-ordre-des-taches`, colonne vide au départ). `nil` veut dire « jamais déplacée » : l'ordre de D15 s'applique (échéance, priorité, ancienneté). **Une tâche placée à la main passe avant celles qui ne le sont pas**, et une place choisie l'emporte sur la priorité et la date. Une tâche neuve (sans place) arrive donc après les tâches placées, même en priorité haute.
- **Une seule ligne par déplacement.** `TaskRepository.reorder(orderedIds:moved:)` reçoit la liste telle qu'elle s'affiche après le geste. Si les voisins ont déjà une place, la tâche déplacée prend le **milieu** de leurs deux nombres : une seule ligne est écrite et envoyée. Au premier déplacement (voisins sans place), ou si l'écart tombe sous 1e-9, tout le groupe affiché reçoit 0, 1, 2... dans l'ordre. Deux iPhone qui déplacent des tâches différentes ne se contredisent donc pas (testé).
- **Synchronisation.** Champ `sortOrder` (réel) dans `SyncCodec` et `CloudKitMapping`, fusion champ par champ comme les autres, et suivi dans `TaskRepository.merge` : modifier une tâche dans son écran ne défait pas sa place. **À faire avant TestFlight :** le type `Task` du schéma CloudKit en Development doit avoir le champ `sortOrder` (nombre à virgule), puis être déployé en production. Synchronise une fois une tâche déplacée, ou ajoute-le à la main dans la console. Une version sans la mise à jour ignore la place et garde l'ordre de D15.
- **Limites.** (1) Les tâches récurrentes, quand elles auront des occurrences (point 5 de D100), devront décider si l'ordre porte sur la série. (2) Un filtre par dossier de l'onglet Tâches cache des tâches : l'ordre de celles qui restent visibles est bien enregistré, les cachées gardent leur place. (3) Une tâche placée à la main garde sa place même si son échéance change : elle ne remonte plus toute seule quand elle devient en retard. (4) Une tâche déplacée sur un autre iPhone peut mettre un instant à y apparaître.
- **Non vérifié :** l'essai au doigt sur un iPhone réel (le simulateur envoie un geste synthétique, et l'endroit exact du dépôt varie un peu), VoiceOver, et la fluidité avec de très longues listes.
- **Tests.** Cœur (7) : l'ordre automatique ne change pas, le déplacement tient, un seul enregistrement après le premier, une tâche neuve passe après, renumérotation sur un écart trop petit, ordre d'un dossier, modification qui garde la place. Synchronisation (1) : l'ordre voyage et deux déplacements hors ligne sont gardés des deux côtés. Interface (3) : glisser dans l'onglet Tâches, avec relance de l'app, dans la liste du jour du calendrier et dans un dossier. Cinq parcours d'interface qui cherchaient les titres de groupes cherchent maintenant la date écrite sur la ligne.

### D102. Déposer une tâche sur un jour du calendrier

*Demandé par Jeff le 7 novembre 2026, après avoir essayé D101 sur son iPhone (la ligne se soulève bien). Option 1 retenue : la grille fixe en haut, comme TickTick.*

- **Le geste.** Un appui long sur une tâche ouverte la soulève. On la dépose sur un jour de la grille : son échéance devient ce jour. La case survolée se teinte. Le dépôt est aussi un retour sensoriel de réussite.
- **Le calcul** (`TaskRepository.reschedule(id:to:)`, 5 tests du cœur). L'échéance devient le début du jour choisi. Le rappel avance ou recule du même nombre de jours, à la même heure, et la notification est reprogrammée. La place choisie à la main (D101) est effacée : la tâche prend sa place dans le nouveau jour comme une tâche qui y arrive. Déposer sur le jour où elle est déjà ne change rien, pas même la date de modification. Une tâche terminée ou à la corbeille n'est pas déplacée. **Une tâche qui se répète (D61) change d'échéance, donc la série suit : son prochain rythme part du nouveau jour.**
- **Ce qui a changé à l'écran.** **La grille du mois est fixe en haut et seule la liste du jour défile.** Avant, tout défilait ensemble dans une `List`. Le titre « Tâches » est petit (inline) en mode calendrier pour laisser de la place. Le filtre par dossier passe au-dessus de la grille. Les cases sont plus basses (64 points au lieu de 76) et montrent un titre et « +n » au lieu de deux titres et « +n ». **Contrepartie : la liste du jour est plus courte, surtout sur un petit iPhone** (trois lignes n'y tiennent plus toujours sans défiler).
- **Pourquoi la grille a dû sortir de la liste.** Essayé dans une `List` avec `dropDestination` sur la case, puis avec l'ancien `onDrop`, au niveau de la liste puis de chaque ligne : la ligne atteignait la case puis **revenait à sa place**. Dans une `List` SwiftUI, seul le dépôt posé sur un `ForEach` est pris en compte (c'est lui qui sert à ranger les tâches de D101) : celui d'une case ou d'une ligne ordinaire est ignoré. Hors de la liste, le dépôt sur la case marche.
- **Un piège à retenir.** Mémoriser « le jour survolé » dans l'état de la vue du calendrier redessinait toute la page pendant le glisser, et le système **annulait le glissement** dès la première case. Le survol vit dans la case (`DayDropTarget`, qui garde son propre état).
- **Pas fait.** Glisser vers un jour d'un autre mois que celui affiché (la grille ne défile pas pendant un glisser : on change de mois avant). Un dépôt sur un jour sans changer d'heure : le rappel garde son heure, c'est voulu. Une aide à l'écran qui explique le geste.
- **Non vérifié.** L'essai au doigt sur un iPhone, VoiceOver (les cases ne proposent pas d'action « déposer »), et l'aspect de la liste du jour sur un iPhone SE ou en grand texte.
- **Tests.** Cœur (5) : échéance et rappel, place effacée, même jour sans effet, terminée ou jetée ignorée, sans échéance. Interface (2) : déposer sur un autre jour de la grille et ranger les tâches du jour par glissement.

### D103. Le calendrier a trois styles : semaine puis mois, mois, feuille

*Le style « Feuille » a été retiré par D105. Les puces ci-dessous le concernant sont gardées pour mémoire.*

*Demandé par Jeff le 7 novembre 2026 : la liste du jour était écrasée sous la grille de D102 (trois maquettes, il a voulu les trois et un choix de l'utilisateur). Fait en deux jalons : A (semaine puis mois, mois), B (la feuille).*

- **Le choix.** Réglages, section « Calendrier », « Affichage » : **Semaine puis mois** (par défaut), **Mois** ou **Feuille**. Retenu d'un lancement à l'autre (`calendarStyle`), comme l'état ouvert ou fermé du mois (`calendarMonthExpanded`). `-reset-data` les remet à zéro.
- **Semaine puis mois.** La grille montre la semaine du jour touché, une seule ligne. Le bouton « Mois » sous la grille, ou un balayage vers le bas, ouvre le mois, « Semaine » ou un balayage vers le haut le referme. Les flèches avancent d'une semaine (d'un mois quand le mois est ouvert), un balayage horizontal aussi. La liste du jour garde alors presque tout l'écran.
- **Mois.** Le mois est toujours ouvert, sans bouton.
- **Cases compactes.** Hauteur 44 points au lieu de 64, et **un point par tâche** (trois au plus : bleu à faire, rouge en retard, gris fait) à la place des titres. **Cela annule D71 (les titres dans les cases) pour ces deux styles** ; le style Feuille les garde.
- **Le filtre par dossier passe dans la barre**, à gauche, quand le calendrier est affiché : 50 points de gagnés. Dans la liste des tâches, il reste en première ligne.
- **Le clavier referme le mois.** Tant que le clavier est ouvert (saisie rapide « Ajouter une tâche »), la grille se réduit à la semaine : sinon, avec le mois ouvert, le clavier cache toute la liste du jour (constaté sur une capture). Elle se rouvre à la fermeture du clavier.
- **Le dépôt sur un jour (D102) marche dans la semaine comme dans le mois.** Pour viser un jour d'une autre semaine, il faut ouvrir le mois avant de glisser.
- **Feuille (jalon B).** Le mois entier, toujours ouvert, avec les titres des tâches dans des cases de 60 points (un titre et « +n » au-delà de deux tâches). La liste du jour est dans un **panneau** en bas qu'on monte ou descend entre trois hauteurs : **réduite** (l'entête, le jour, avec la première tâche qui dépasse au-dessus de la barre d'onglets), **moyenne** (45 % de l'écran) et **haute** (tout l'écran moins 96 points, la grille réduite à son titre). Un toucher sur la poignée monte d'un cran, un glissement de la poignée la place où l'on veut et elle s'arrime à la hauteur la plus proche. VoiceOver : un élément réglable (monter, descendre) qui annonce « Réduite », « Moyenne » ou « Haute ». Quand le clavier s'ouvre, elle passe en haute, sinon la ligne d'ajout serait cachée.
- **La liste commande le panneau (demande de Jeff, comme TickTick).** Faire défiler la liste du jour vers le haut **monte le panneau en haut** ; la tirer vers le bas depuis son tout début **le descend d'un cran**. C'est le défilement lui-même qui décide (`onScrollGeometryChange` sur la position de la liste, avec une marge de 6 points pour monter et 40 pour descendre), et non un geste posé sur les lignes. **Deux essais ont échoué et sont à retenir :** (1) un `DragGesture` posé sur le panneau ne voit pas les touches qui commencent dans une ligne, car une `List` héberge chaque ligne dans sa propre vue ; (2) posé sur chaque ligne, il laisse le bouton de la ligne ouvrir la tâche pendant le glissement. La liste rebondit même courte (`scrollBounceBehavior(.always)`) pour que le geste soit reçu. **Non vérifié au doigt sur une ligne :** XCUITest fabrique sur un bouton un balayage trop court, lu comme un toucher qui ouvre la tâche, donc le test part d'une zone vide de la liste. Le défilement à partir d'une ligne est celui, natif, de la liste, mais je ne l'ai pas essayé.
- **Le panneau n'est pas une feuille du système.** Il doit rester au-dessus de la barre d'onglets, ne pas bloquer le reste de l'écran et ne jamais se fermer. Il est rogné à sa hauteur et réserve 90 points à la barre d'onglets, sous laquelle il continue. Constaté sur les captures : sans rognage, la liste débordait de la feuille basse, et sans cette réserve l'entête passait sous la barre.
- **Déposer sur un jour depuis la feuille** : fait à la hauteur moyenne pour les jours visibles au-dessus. À la hauteur haute les jours sont cachés, il faut descendre le panneau avant de déposer. **La feuille ne se baisse pas toute seule pendant un glissement** (changer la mise en page en plein glissement l'annule, voir D102).
- **Code.** `CalendarStyle` (le choix et sa section de réglages), `TaskCalendarView`, `TaskCalendarNavigation` (semaine, mois, jour), `TaskCalendarCells` (cases, points, titres), `TaskCalendarSheet` (le panneau et ses trois hauteurs).
- **Non vérifié.** L'essai au doigt (surtout le glissement de la poignée et son arrimage, que les tests ne font que par toucher), VoiceOver sur le bouton « Mois » et la poignée de la feuille (hauteur de 36 points, sous les 44 recommandés : un audit d'accessibilité peut s'en plaindre), l'aspect sur un petit iPhone et en grand texte.
- **Tests.** Interface (5) : le calendrier s'ouvre sur la semaine et le mois s'ouvre à la demande, le style « Mois » garde le mois ouvert sans bouton, la feuille monte et descend d'un cran par toucher (avec captures), la liste qui monte et descend la feuille en défilant, une tâche déposée sur un jour depuis la feuille. Les parcours existants ouvrent le mois d'abord (`openCalendar`).

### D104. Le doigt qui fait défiler la liste du jour replie le mois, ligne par ligne

*Demandé par Jeff le 7 novembre 2026, avec la vidéo d'un essai de TickTick (`IMG_1190.mov`) : faire défiler la liste referme le mois sur la semaine, la tirer vers le bas le rouvre, pour déposer facilement une tâche sur un jour. Il a choisi l'animation continue.*

- **Le mouvement.** Dans les styles « Semaine puis mois » et « Mois », la grille suit le doigt : le mois se resserre jusqu'à la ligne du jour touché pendant que les autres lignes s'effacent, et la liste monte avec la grille. Le doigt levé, elle finit repliée ou ouverte selon la moitié franchie et la vitesse (`ListFoldDriver`). Une fois la grille au bout, la liste défile normalement. Tirer la liste vers le bas depuis son début rouvre le mois. Cela marche aussi avec une liste courte ou vide, et quand le geste part d'une ligne.
- **Le style « Mois » n'est plus un mois fixe.** Il s'ouvre en grand à chaque lancement, mais le défilement peut le replier comme l'autre style. Le bouton « Mois » ou « Semaine » reste propre à « Semaine puis mois ». Un balayage vertical sur la grille agit dans les deux. Le style « Feuille » ne change pas.
- **Comment.** Un `UIPanGestureRecognizer` est posé sur le `UIScrollView` de la liste, qui mesure le doigt sans gêner le défilement. Un défilement SwiftUI (`onScrollGeometryChange`) ne convenait pas : il ne dit rien quand la liste est trop courte pour défiler, et il ne donne que la position de la liste, pas celle du doigt. La liste est retrouvée parmi les vues voisines du fond de la liste, au même haut et à la même largeur (elle peut être plus haute, car elle passe sous la barre d'onglets) : une première version prenait la liste plein écran d'un autre écran. Le geste est ignoré tant qu'une tâche est soulevée (`hasActiveDrag`), car changer la mise en page en plein glissement l'annule (D102). Au repos, la grille repliée n'affiche que la semaine : les autres jours n'existent plus pour VoiceOver.
- **Pas vérifié.** L'essai au doigt sur un iPhone, surtout le ressenti (le seuil de la moitié, le poids de la vitesse) et le défilement qui part d'une ligne (les tests partent d'une zone vide, car XCUITest fabrique sur un bouton un balayage trop court). L'état intermédiaire a été vu sur une capture du simulateur. VoiceOver n'a pas de geste pour replier le mois : le bouton « Mois » reste dans « Semaine puis mois », mais pas dans « Mois ».
- **Tests.** Interface (2) : le défilement referme puis rouvre le mois dans « Semaine puis mois » et dans « Mois ». Les 10 autres parcours du calendrier passent toujours.

### D105. Points ou titres dans les cases du calendrier, et fin du style « Feuille »

*Demandé par Jeff le 7 novembre 2026 : séparer ce que la Feuille mélangeait. Il a choisi de supprimer la Feuille et son panneau coulissant, et d'ajouter un réglage pour voir les tâches en points ou en texte.*

- **Le réglage.** Réglages, section « Calendrier » : « Affichage » (Semaine puis mois, Mois) et **« Tâches dans les cases » : Points ou Titres** (`calendarTaskDisplay`, points par défaut). Il vaut pour les deux styles, dans la semaine comme dans le mois. `-reset-data` le remet aux points.
- **Points.** Un point par tâche, trois au plus (bleu à faire, rouge en retard, gris fait), cases de 44 points.
- **Titres.** Le titre des tâches sur de petites étiquettes colorées, avec « +n » au-delà de deux, cases de **60 points**. Le repli du mois au doigt (D104) suit : sa distance se calcule sur la hauteur des cases.
- **Ce qui disparaît.** Le style « Feuille » : le panneau et ses trois hauteurs, la poignée, la liste qui monte et descend le panneau, et les trois tests qui le visaient. Un iPhone qui avait retenu « Feuille » retombe sur « Semaine puis mois » (valeur inconnue). Le mot « feuille » ne désigne plus que les fenêtres du système.
- **Contrepartie.** Avec les titres, le mois entier occupe 360 points au lieu de 264 : la liste du jour est plus courte tant que le mois est ouvert. Le repli au doigt sert à cela.
- **Code.** `CalendarTaskDisplay` (dans `CalendarStyle.swift`), `TaskCalendarView` (`cellHeight`, choix point ou titre dans la case), `TaskCalendarCells`. `TaskCalendarSheet.swift` est supprimé.
- **Non vérifié.** L'aspect des titres sur un petit iPhone et en grand texte (la taille du texte est plafonnée dans les cases), VoiceOver (les titres sont cachés, la case annonce le nombre de tâches comme avant).
- **Tests.** Interface (1) : les titres rendent les cases plus hautes, le mois se replie et se rouvre avec eux, et les points rendent leur hauteur aux cases.

### D106. Des lignes de tâche compactes, au choix dans les réglages

*Demandé par Jeff le 7 novembre 2026 : pouvoir réduire la place que prend une tâche.*

- **Le réglage.** Réglages, section « Tâches » : **« Taille des tâches » : Confortable ou Compact** (`TaskRowDensity`, confortable par défaut). Il vaut partout où `TaskRow` sert : onglet Tâches, dossiers, liste du jour du calendrier, tâches d'une note. `-reset-data` le remet à confortable.
- **Compact.** Le titre sur une seule ligne, l'échéance et l'avancement de la liste (« 2 sur 5 ») à sa droite, la note d'origine n'est plus écrite, et la zone de la case à cocher passe de 44 à 34 points de haut. Les drapeaux, l'étoile, le rappel et la répétition restent à droite.
- **En très grand texte, la ligne redevient confortable** : une seule ligne y serait illisible.
- **Contrepartie.** La zone de la case fait 34 points de haut au lieu des 44 recommandés par Apple (elle reste large de 44). À rouvrir si le doigt la rate.
- **Code.** `TaskRowDensity.swift` (le choix et sa section de réglages), `TaskRow` (`compactText` et `comfortableText`).
- **Non vérifié.** L'aspect sur un petit iPhone avec une échéance longue et plusieurs indicateurs (le titre se coupe d'abord), et au doigt la zone de la case.
- **Tests.** Interface (1) : en compact la ligne est plus courte et garde l'avancement, et le confortable lui rend sa hauteur.

### D107. Ranger les éléments d'une liste de tâche

*Demandé par Jeff le 7 novembre 2026 : changer l'ordre des « sous-tâches », comme celui des tâches. Ce sont les éléments de la liste de D65, pas de vraies sous-tâches.*

- **Le geste : une poignée à droite de chaque élément, on la glisse** (`draggable` sur la poignée, `dropDestination` sur la liste). Un appui long sur la ligne elle-même, comme pour les tâches (D101), n'est pas possible ici : il sert à placer le curseur dans le texte. L'aperçu qu'on porte est le titre de l'élément. `onMove` reste pour l'accessibilité.
- **Données.** Rien de nouveau : la liste est un tableau (D65), son ordre est celui du tableau et se synchronise avec la tâche. `TaskEditorModel.moveChecklistItems` et `dropChecklistItem`. Un élément qui n'est pas de la liste est ignoré.
- **La poignée est lue par VoiceOver** (« Déplacer l'élément ») plutôt que cachée, car le glisser-déposer s'y fait par une action.
- **Non vérifié.** L'essai au doigt, VoiceOver, et l'endroit exact du dépôt : dans le simulateur, l'élément lâché tout en haut ou tout en bas s'arrête une place avant, comme l'avait noté D101. Le test vérifie donc que l'élément quitte sa place et que l'ordre est gardé, pas la place précise.
- **Tests.** Cœur (2) : le déplacement et son enregistrement, un élément étranger ignoré. Interface (1) : glisser par la poignée change l'ordre et il est gardé à la réouverture.

### D108. Les choix de départ : mois, titres, compact, galerie, iCloud éteint

*Demandé par Jeff le 7 novembre 2026.*

- **Au premier lancement :** l'onglet Tâches s'ouvre **directement sur le calendrier**, en **Mois** (réglage « Affichage », D103), **Titres** dans les cases (D105), tâches **Compact** (D106), notes en **galerie** dans la page Notes (D80), et **iCloud éteint**.
- **Où c'est écrit.** `CalendarStyle.standard`, `CalendarTaskDisplay.standard`, `TaskRowDensity.standard`, `NoteListPreferences.standardLayout` : une seule valeur par réglage, lue par la vue et par les réglages. Pour iCloud, `CloudKitSyncService.isEnabled()` rend faux tant que l'interrupteur n'a jamais été allumé.
- **Ce que ça ne touche pas.** Un choix déjà fait n'est pas écrasé : celui qui a réglé l'affichage garde le sien. Jeff a précisé que l'onglet Tâches doit s'ouvrir sur le calendrier : `TasksViewMode.standardShowsCalendar`. Celui qui a déjà choisi la liste ou le calendrier garde son choix.
- **iCloud : un iPhone qui n'a jamais touché l'interrupteur s'éteint.** Avant, l'absence de choix voulait dire « allumé ». Un appareil de test qui synchronisait sans qu'on ait jamais touché l'interrupteur doit le rallumer dans Réglages, iCloud. Ses données restent sur l'iPhone, rien n'est effacé d'iCloud. Un appareil dont l'interrupteur a été allumé ou éteint garde son choix.
- **Tests.** Les tests d'interface lancés avec `-reset-data` repartent de l'ancien affichage (onglet Tâches en liste, semaine puis mois, points, confortable, notes en liste), écrit par `DisplayDefaults.resetForTests`, pour ne pas dépendre de ce que le simulateur a retenu. Avec `-reset-data -factory-settings`, ils repartent des vrais choix de départ. Cœur (3) : les choix, la galerie sans rien d'enregistré, la remise à zéro. Interface (1) : les réglages d'usine montrent Mois, Titres et Compact, et l'onglet Tâches s'ouvre sur le calendrier.
- **Non vérifié.** iCloud éteint au premier lancement : pas de test, car le service CloudKit ne se crée pas sans le droit iCloud de l'app. À essayer sur un iPhone neuf : l'interrupteur est éteint et rien n'est envoyé. La galerie par défaut n'est pas non plus vérifiée dans un parcours d'interface.

### D109. Trier les dossiers, et montrer les prochaines fois des tâches qui se répètent

*Demandé par Jeff le 7 novembre 2026, avec deux captures : le menu de tri des notes, et un calendrier où « Test récursif » (chaque semaine, le 9) ne revenait ni le 16 ni le 23.*

- **Tri des dossiers.** Page Dossiers, menu « Options » : **Trier par** Date de modification, Date de création ou **Nom**, puis **Ordre** (de A à Z ou de Z à A pour le nom, du plus récent ou du plus ancien pour les dates). Même modèle que `NoteSort` (D80) : `SpaceSort`, un sens naturel par critère (nom de A à Z, dates du plus récent), un ordre stable à égalité. Retenu d'un lancement à l'autre (`spacesSort`), remis à zéro par `-reset-data`. Il vaut pour la liste « Dossiers » et pour « Épinglés ». **Par défaut : par nom, de A à Z.** Avant, l'ordre était `sortOrder` puis le nom, et rien dans l'app ne change `sortOrder` : c'était déjà l'ordre par nom, sauf pour les données d'exemple.
- **Ce que le tri ne touche pas.** Les choix de dossier (feuille « Ranger dans », filtres) gardent l'ordre de `SpaceTree`. Pas de liste/galerie ici : les dossiers n'ont pas de vignette.
- **Les tâches qui se répètent dans le calendrier.** Une tâche qui se répète n'a qu'une échéance en base, celle de sa prochaine fois (D61) : le calendrier n'en montrait donc qu'une. `TaskCalendar.projectedOccurrences` calcule les suivantes, de la même façon que `rolledForward` (depuis l'échéance d'origine, un 31 ne glisse pas). Elles comptent dans les points et les titres des cases, et dans la liste du jour.
- **Seul l'avenir est montré.** Les prochaines fois d'une tâche qui se répète commencent **demain** au plus tôt. Une tâche quotidienne en retard de trois jours n'étale pas trois jours rouges dans le passé : elle reste une seule échéance en retard.
- **Une prochaine fois n'est pas une tâche.** Dans la liste du jour, elle est grisée, sans case à cocher active, sans balayage, sans glissement, et un toucher ouvre **la vraie tâche**. Terminer, déplacer ou supprimer agit donc toujours sur la série entière, jamais sur un seul jour. Pas d'exception à une seule date : ce serait un autre sujet (une vraie récurrence avec exceptions).
- **Code.** `observeScheduled` rend aussi les tâches ouvertes qui se répètent depuis plus tôt que la période. `TaskCalendarModel.projectedByDay`.
- **Non vérifié.** Le ressenti d'une longue série (une tâche quotidienne met un point dans chaque case du mois), VoiceOver sur la ligne grisée, l'aspect des titres de la liste du jour avec le grand texte.
- **Tests.** Cœur (11) : les 16, 23 et 30 pour une tâche hebdomadaire du 9, rien pour une tâche terminée, jetée, unique ou sans échéance, une tâche en retard qui repart de demain, la période qui commence après l'échéance, le 31 qui ne glisse pas, le rappel qui avance, le tri des dossiers (nom, création, modification, égalité, JSON). Interface (1) : une tâche quotidienne apparaît le lendemain dans la case et dans la liste, et s'ouvre.

### D110. Supprimer plusieurs tâches d'un coup

*Demandé par Jeff le 7 novembre 2026 : faciliter la suppression d'une ou de plusieurs tâches.*

- **Le geste.** Onglet Tâches, liste comme calendrier : le menu « Options » (les trois points, à droite de la barre) propose **Sélectionner**. Chaque ligne prend un rond, on touche les tâches voulues, **Tout sélectionner** (à gauche) les prend toutes, la **corbeille** en bas les supprime, **OK** sort du mode. La case à cocher de la tâche laisse sa place au rond pendant le choix, sinon il y en aurait deux.
- **Dans le calendrier, « toutes » veut dire celles du jour touché.** Changer de jour vide le choix, et on ne supprime jamais que ce qui est à l'écran (`TaskSelectionModel.chosen`). Les prochaines fois d'une tâche qui se répète ne sont pas choisissables : les supprimer supprimerait la série, ce qui se fait depuis la vraie tâche.
- **Corbeille, pas effacement.** Comme pour les notes, les tâches vont dans « Supprimées récemment » et leurs rappels s'éteignent. Pas de demande de confirmation : la corbeille la remplace.
- **Ce qui existait déjà et reste :** le balayage vers la gauche sur une ligne, et « Supprimer la tâche » au bas de la fiche.
- **La ligne d'ajout reste, grisée.** La retirer pendant que le clavier est dessus fait planter la liste (assertion de `UICollectionView` quand une cellule qui a le focus disparaît) : constaté, d'où le gris. Le clavier se ferme au début du choix.
- **Code.** `TaskRepository.trash(ids:)`. Le mécanisme de choix est partagé depuis D111 (`Shared/Selection.swift`).
- **Non vérifié.** VoiceOver (chaque ligne est un bouton « sélectionné » ou non, mais pas essayé), l'essai au doigt sur un iPhone. La corbeille du bas n'écrit pas « Supprimer (2) » à l'écran, seulement pour VoiceOver : c'est le comportement des boutons de la barre du bas.
- **Pas fait.** Un choix dans les dossiers (la liste des tâches d'un dossier) : la sélection n'existe que dans l'onglet Tâches.
- **Tests.** Cœur (1) : `trash(ids:)` ne touche que les tâches données et éteint leurs rappels. Interface (2) : choisir deux tâches sur trois et les supprimer, tout sélectionner puis supprimer.

### D111. Supprimer plusieurs dossiers, notes et tâches d'un coup dans l'onglet Dossiers

*Demandé par Jeff le 7 novembre 2026, dans le prolongement de D110.*

- **La liste des dossiers.** Menu « Options » (les trois points), **Sélectionner** : chaque dossier prend un rond, **Tout sélectionner** à gauche, **OK** à droite, la corbeille en bas supprime. Les étiquettes et les dossiers intelligents disparaissent pendant le choix, car un toucher dessus ouvrirait autre chose. Un dossier épinglé se coche aussi bien dans « Épinglés » que dans « Dossiers » (c'est le même).
- **Dans un dossier.** Menu « Plus d'actions », **Sélectionner** : les sous-dossiers, les tâches (ouvertes et terminées) et les notes se choisissent **ensemble**, et chacun part par son propre dépôt (`spaces`, `tasks`, `notes`). « Tout sélectionner » vide le dossier. Le choix n'est proposé que si le dossier n'est pas vide.
- **Supprimer un dossier ne supprime pas son contenu.** C'est la règle de toujours (`SpaceRepository.trash`) : les notes, tâches et sous-dossiers qu'il contient s'affichent sans dossier tant qu'il est à la corbeille, et reviennent avec lui s'il est restauré. Choisir un dossier **et** ce qu'il contient dans une même liste n'arrive pas (on ne voit pas le contenu d'un dossier dans la liste des dossiers), mais choisir un sous-dossier avec ses frères, oui.
- **Corbeille, sans confirmation**, comme D110 : tout se récupère dans « Supprimées récemment ».
- **Les dossiers intelligents ne sont pas dans le choix.** Leur suppression est définitive (`smartFolders.delete`, pas de corbeille) : le geste de masse serait trop risqué sans confirmation. Ils se suppriment toujours par un balayage.
- **Mécanisme partagé.** `SelectionModel`, `selectable(_:in:)` et `SelectionToolbar` (`Shared/Selection.swift`) servent l'onglet Tâches (D110), la liste des dossiers et le contenu d'un dossier. Un préfixe donne leurs identifiants aux tests (`tasks.`, `spaces.`, `space.`).
- **Piège rencontré.** Une ligne dont les touchers sont coupés (pour ne pas ouvrir son lien) n'est sensible que sur la largeur de son contenu : une ligne de dossier s'arrêtait après son texte et ne réagissait pas au milieu. La zone sensible prend maintenant toute la largeur (`frame(maxWidth: .infinity)`) et un bouton transparent est posé sur la ligne.
- **Non vérifié.** L'essai au doigt, VoiceOver, la liste « Notes » (l'onglet Notes avait déjà sa sélection, D80, et n'a pas changé), le contenu d'un dossier très rempli.
- **Tests.** Cœur (1) : `SpaceRepository.trash(ids:)` ne retire que les dossiers donnés et laisse leur contenu. Interface (2) : choisir deux dossiers sur trois et les supprimer, choisir une tâche puis tout le reste (note, sous-dossier) dans un dossier. Les deux parcours de D110 passent toujours.

### D112. L'appui long sur une tâche propose aussi un menu

*Demandé par Jeff le 7 novembre 2026 : l'appui long sur une tâche doit proposer la suppression, comme pour une tâche terminée.*

- **Le menu.** Un appui long sur n'importe quelle tâche (ouverte ou terminée) ouvre : **Terminer** (ou **Rouvrir**), **Ranger dans**, **Ajouter aux favoris** (ou **Retirer des favoris**) et **Supprimer**. Il vaut partout où `taskActions` sert : onglet Tâches, calendrier, dossiers. Avant, seules les tâches terminées l'avaient.
- **Cela corrige D101** (« l'appui long sert à glisser, le menu se disputerait le geste »). Les deux coexistent maintenant : on **lève la ligne et on bouge tout de suite** pour la glisser, on **la laisse en place** pour voir le menu. Dans le simulateur, la ligne se soulève avant le menu : un appui de 0,6 s suivi d'un glissement déplace la tâche, un appui de 1 s qui reste en place ouvre le menu. En tenant le doigt 1 s avant de bouger, le menu était déjà ouvert et le doigt lâché dessus choisissait une entrée (constaté : « Supprimer » supprimait la tâche déplacée).
- **Tests.** Les cinq parcours de glissement (liste, calendrier, dépôt sur un jour, dossier, et ceux déjà en place) appuient 0,6 s au lieu de 1 s. Interface (1) : l'appui long propose Supprimer et Terminer, et Supprimer supprime.
- **Non vérifié.** Le ressenti au doigt sur un iPhone : le délai entre la levée de la ligne et l'apparition du menu, et la facilité à ne pas ouvrir le menu quand on veut juste glisser. Si le menu s'ouvre trop souvent pendant un glissement, la piste est de ne le proposer que sur l'appui qui reste en place, ou de le déplacer dans les balayages seuls.

## Fonctions d'Apple Notes : septième liste

*À valider par Jeff. Demande du 7 novembre 2026 : « Partage et collaboration » (partager une note, lecture ou modification, temps réel, mentions, notifications, activité, dossiers entiers). Jalons, tous faits à la demande de Jeff le 7 novembre 2026, à valider : 1) partager une note (D114), 2) dossiers entiers (D115), 3) écrire à plusieurs (D116), 4) notifications, activité et surlignage (D117), 5) mentions (D118).*

**Ce qui existait : rien.** Le brief (section 5) classait la collaboration hors périmètre, et toute la synchronisation (D28 à D33) est faite pour **une seule personne** : une zone privée, un compte iCloud. Cette demande lève le hors-périmètre pour cette liste, et D113 prime sur le brief. C'est le plus gros chantier depuis le jalon 5, parce qu'il touche le moteur de synchronisation lui-même et pas seulement des écrans.

### D113. Le plan proposé (à valider)

**Principe.** Minglezy n'a pas de serveur (brief, section 11). Le partage passe donc par celui de CloudKit (`CKShare`), comme Apple Notes : l'invitation part par Messages, Mail ou un lien, la personne doit avoir un compte iCloud et Minglezy. La feuille de partage est celle du système (`UICloudSharingController`), qui gère elle-même qui est invité, la lecture seule ou la modification, et le retrait d'une personne.

**Ce que ça change dans le moteur.**
- **On partage un élément et ce qu'il contient, pas la zone.** La zone « Minglezy » contient tout, la partager donnerait tout. Une note partagée emporte ses pièces jointes. Un dossier partagé emporte ses sous-dossiers, ses notes, ses tâches et leurs pièces jointes. Chaque enregistrement reçoit une référence `parent` (champ de plus dans le schéma CloudKit, à déployer en Production avant TestFlight, comme D52 et D61).
- **Un élément n'appartient qu'à un partage** (règle de CloudKit). Une note rangée dans un dossier partagé est donc partagée avec lui et ne se partage pas à part. La ranger dans un dossier partagé la partage, la sortir du dossier la retire aux autres.
- **Un second `CKSyncEngine`**, sur la base partagée, à côté de celui de la base privée. Les éléments d'autres personnes arrivent dans la même base locale, marqués par leur propriétaire et par ce que tu as le droit d'en faire (`share` : propriétaire, rôle, participants). Le `SyncStore`, la fusion et la file sont réutilisés.
- **Exception à D32 (« les données locales ne sont jamais effacées »).** Quand quelqu'un te retire l'accès, ou supprime l'élément, la copie qui vient de lui disparaît de ton iPhone. Garder une copie sans propriétaire n'aurait pas de sens et contredirait le retrait. Ce qui est à toi n'est jamais touché.

**Ligne par ligne.**
1. **Partager une note avec d'autres personnes.** Bouton « Partager » dans la note et le menu de la liste, feuille système. Un petit pictogramme de personnes sur les notes et dossiers partagés.
2. **Consultation.** Une note en lecture seule s'ouvre sans clavier, avec un bandeau « Tu peux lire cette note, pas la modifier ». Le serveur refuse aussi l'écriture, l'écran n'est pas la seule protection.
3. **Modification.** Droits d'écriture complets sur le contenu. Seul le propriétaire peut ajouter ou retirer des personnes, ranger la note ailleurs que dans son dossier et la mettre à la corbeille pour tout le monde.
4. **Collaboration « en temps réel ».** Voir le choix A ci-dessous : ce n'est pas du caractère par caractère.
5. **Mentions.** Taper `@` propose les personnes du partage. La mention est un style de texte de plus dans le bloc (comme le gras), qui garde l'identité de la personne.
6. **Notifications de modifications.** Sans serveur, pas de notification envoyée par Minglezy. CloudKit réveille l'app en silence quand un élément partagé change, et **c'est l'iPhone de la personne qui affiche la notification** (« Alex a modifié Courses », « Alex t'a mentionné »). Limite à connaître : iOS ne garantit pas le réveil (économie d'énergie, app fermée de force), donc la notification peut arriver avec retard ou à l'ouverture de l'app. Un réglage par note : prévenir / ne pas prévenir. La demande de permission est celle des rappels (D16), pas de nouvelle fenêtre au premier lancement.
7. **Activité des collaborateurs.** Une page « Activité » dans la note : qui a modifié, quand, et la nature (texte, image, case cochée). Les passages modifiés par un autre depuis ta dernière lecture sont **surlignés** jusqu'à ce que tu les aies vus, comme Apple Notes.
8. **Partager des dossiers entiers.** Même feuille, depuis le menu d'un dossier. Les tâches d'un dossier partagé sont partagées, avec leur avancement.

**Ce qui ne se partage pas, comme pour D95.**
- **Une note verrouillée** (la clé est la tienne). Une note partagée ne peut pas être verrouillée, et le bouton le dit.
- **Une note avec des cases liées à des tâches (D60)**, tant que la tâche n'est pas dans le même dossier partagé. Même règle simple que D95 : « Cette note contient des tâches. Retire leur lien pour la partager. »
- **Les dossiers intelligents et les étiquettes** restent à chacun. La recherche lit la copie locale, donc elle trouve aussi les notes partagées.

### Choix de Claude, à confirmer

**A. Temps réel : c'est le point difficile.** Le contenu d'une note est un seul champ JSON de blocs, sans identifiant de bloc, avec la règle « copie en conflit » de D30. Deux personnes qui écrivent en même temps créeraient des copies en boucle. Trois niveaux possibles :
  1. **Fusion par blocs + écran mis à jour en direct (recommandé).** À partir de la dernière version commune (déjà conservée, D28), on fusionne les blocs ajoutés, retirés ou modifiés par chaque côté, et on fait un dernier recours à la copie en conflit seulement si le **même paragraphe** a changé des deux côtés. Les changements reçus apparaissent dans la note ouverte en quelques secondes, sans fermer le clavier. **Pas de curseurs des autres, pas de frappe caractère par caractère.** Chantier : fusion de séquences, mise à jour de l'éditeur pendant la frappe (le piège de D30 : l'éditeur ne doit jamais écraser ce qu'on tape).
  2. **Fusion au caractère** (CRDT, comme Apple Notes). Il faudrait remplacer le format de la note, l'éditeur TextKit et la synchronisation de tout le contenu. Plusieurs jalons de refonte, avec le risque de toucher à des notes existantes. Je le déconseille pour cette liste.
  3. **Sans fusion** : la dernière écriture gagne avec copie en conflit. Simple, mais ce n'est pas de la collaboration.

**B. Quitter, supprimer.** Pour un participant, « Supprimer » une note partagée **la retire de chez lui seulement** (« Quitter la note »), jamais pour les autres. Seul le propriétaire la met à la corbeille pour tout le monde, avec un avertissement qui dit combien de personnes la perdent. Apple Notes ne fait pas exactement ainsi, je préfère ne pas laisser un participant supprimer le travail des autres par un balayage.

**C. Tâches d'un dossier partagé.** Partagées, modifiables. Leurs **rappels** : chacun garde les siens, mais la date et l'heure de rappel sont un champ de la tâche, donc elles se verraient et sonneraient chez tout le monde. Je propose que le rappel soit **personnel** (non partagé, non synchronisé dans le partage). Cela ajoute un champ à ne pas envoyer et se règle dans le codec.

**D. Activité.** Journal **gardé sur chaque appareil**, construit à partir de ce qui arrive (qui a modifié, d'après CloudKit, `lastModifiedUserRecordID`). Il commence à l'installation et au partage : une personne qui installe l'app plus tard ne verra pas l'historique d'avant. Un journal synchronisé donnerait l'historique complet mais ajoute un type d'enregistrement et du poids. Je garde le local.

**E. Prix.** Gratuit, avec le reste (D83). Le stockage des notes partagées compte dans l'iCloud du propriétaire.

**F. Vie privée.** Les noms des participants viennent de iCloud et du carnet d'adresses via la feuille système, Minglezy n'en garde pas de copie hors de la base locale. À écrire dans `docs/PRIVACY.md` et `docs/APPSTORE.md` (étiquettes de confidentialité) quand ce sera fait.

**G. Android plus tard : validé par Jeff le 7 novembre 2026 (option 3).** Le partage CloudKit ne fonctionne qu'entre comptes iCloud. Une version Android demanderait de toute façon un serveur et des comptes, ce qui contredit « aucun serveur » (brief, section 11) et oblige à repenser le chiffrement de bout en bout (échange de clés entre personnes). On ne construit pas ce serveur maintenant, mais on ne s'enferme pas :
- **Indépendant du transport, dans `MinglezyCore` :** le modèle local (qui partage quoi, avec quels droits : table `shareInfo`), la lecture seule, les règles de non-partage, la fusion, l'activité, les mentions.
- **Propre à CloudKit, dans `MinglezySync` seulement :** le second moteur, la création du partage, l'invitation, l'acceptation, le départ. Les écrans passent par un protocole de `MinglezyCore` (`SharingControlling`) et **n'importent jamais `CloudKit`**.
- **Les personnes sont stockées sous une forme neutre** (identifiant opaque, nom d'affichage, rôle), jamais sous la forme d'un `CKShare.Participant`.
- **Contrepartie assumée :** un partage entre un iPhone et un Android n'existera pas tant qu'un autre transport n'est pas écrit. Le jour où Android arrive, seule la partie CloudKit est à remplacer ou à doubler.

### Jalons proposés

0. ~~Essai à deux comptes avant tout le reste~~ **Remplacé (Jeff, 7 novembre 2026) : tout l'essai sur appareil, partage compris, se fait à la fin du développement de toute l'application, avec TestFlight.** Le développement avance donc sur le seul « faux iCloud » (`FakeCloud`), et **rien du partage ne sera vérifié contre le vrai CloudKit avant cet essai.** Risque accepté : le comportement réel du second `CKSyncEngine`, de `encryptedValues` dans un partage, de l'invitation et des notifications silencieuses peut obliger à reprendre du code. En TestFlight, l'environnement est « Production » : le schéma (dont `parent`) doit y être déployé avant l'invitation (D33), et le testeur invité doit avoir Minglezy installé via la même voie.
1. **Partager une note, lecture ou modification** (lignes 1 à 3). Second moteur, `parent`, feuille système, acceptation de l'invitation (`CKSharingSupported` dans `Info.plist`, `userDidAcceptCloudKitShareWith`), lecture seule, quitter ou retirer l'accès.
2. **Partager un dossier entier** (ligne 8), avec les tâches et le choix C.
3. **Écrire à plusieurs** (ligne 4), selon le choix A.
4. **Notifications, activité et surlignage** (lignes 6 et 7).
5. **Mentions** (ligne 5), qui s'appuient sur les participants et sur les notifications.

**Tests prévus.** Le « faux iCloud » (`FakeCloud`, D28) apprend les partages : deux comptes, un propriétaire et des participants, des droits, le retrait d'accès. Les scénarios à deux comptes y sont automatisés (fusion par blocs, permissions, départ, dossier déplacé). **Non vérifiable sans deux vrais comptes :** l'invitation, l'acceptation, les notifications silencieuses et leur délai, le chiffrement dans un partage.

### D114. Partager une note, lecture ou modification (jalon 1 de D113)

*Fait le 7 novembre 2026, à valider par Jeff. Le jalon 1 est écrit et testé contre le faux iCloud. **Rien n'a parlé au vrai CloudKit** (essai à la fin du développement, voir le jalon 0 de D113).*

**Ce que l'utilisateur voit.**
- **Partager.** Dans une note, menu « Plus d'actions », **Partager** : l'écran de partage du système (invitations nominatives seulement, pas de lien public ; lecture seule ou modification par personne ; retrait d'une personne). Après un partage, la note porte un pictogramme de personnes dans les listes et un bouton « Partagée avec 2 personnes » sous son titre.
- **Note reçue.** Un bouton « Partagée par Camille » sous le titre ouvre l'écran du système, qui montre les personnes et permet de quitter. Le menu propose **Quitter la note** à la place de « Supprimer la note », et ne propose pas de verrouiller.
- **Lecture seule.** Le titre est grisé, le clavier ne s'ouvre pas, la barre de mise en forme et le trombone n'y sont pas, une phrase dit « Tu peux lire cette note, pas la modifier. » Les cellules de tableau ne se saisissent pas. Une modification du propriétaire apparaît dans la note ouverte sans la rouvrir.
- **Ce qui ne se partage pas, avec la raison dite à l'écran.** Note verrouillée, note avec des cases liées à des tâches, note reçue, note à la corbeille, note vide, synchronisation iCloud éteinte.
- **Supprimer une note.** Le propriétaire la met à la corbeille, elle disparaît chez tout le monde (la copie des autres est retirée, pas mise dans leur corbeille). Un invité qui « supprime » une note reçue la **quitte** : elle part de chez lui seulement (choix B). Partout : balayage, appui long, sélection multiple, menu de la note (`AppServices.discardNotes`).
- **Rangement et favori restent personnels** (choix C, étendu). Un invité qui range la note dans son dossier ou l'épingle ne change rien chez le propriétaire : ces deux champs ne sont ni envoyés ni écrasés par ce qui arrive. Une note reçue modifiée seulement dans ces deux champs n'envoie rien, pour ne pas faire croire aux autres qu'elle a changé.
- **Une invitation ouverte depuis un lien** est acceptée par l'app (`CKSharingSupported`, délégué de scène). Sans synchronisation iCloud allumée, une alerte l'explique.

**Comment c'est fait.**
- **Données.** Migration `v14-partage` : table `shareInfo` (note, rôle propriétaire, lecture ou modification, personnes sous forme neutre, `origin` et `shareToken` opaques) et colonne `origin` sur `syncRecord`. Rien de cette table ne part vers iCloud, elle se reconstruit à partir des partages. `ShareRepository`, `SharingControlling` / `NoSharing` dans `MinglezyCore` : les écrans n'importent pas CloudKit (G).
- **Droits.** `NoteRepository.save` et `saveEdited` refusent une note en lecture seule (`ReadOnlyError`). Le serveur la refuserait aussi (`permissionFailure`) : la modification est alors retirée de la file, elle reste sur l'iPhone jusqu'à l'arrivée de la version du propriétaire.
- **Synchronisation.** Un second `CKSyncEngine` sur la base partagée. Chaque élément sait de quelle zone il vient (`origin`) et part par le bon moteur : une note reçue ne va **jamais** dans la zone de l'utilisateur, même après un changement de compte (`markEverythingPending` l'exclut). Les pièces jointes ont leur note pour `parent`. L'enregistrement `CKShare` est lu en un état neutre (`ShareSnapshot`), reçu avant ou après la note. Un partage supprimé, une zone retirée, ou un changement de compte retire les notes reçues d'ici sans rien envoyer.
- **Création du partage** (`CloudKitSyncService+Sharing`) : renvoie d'abord la note et ses pièces jointes (pour qu'elles portent leur `parent`), puis enregistre la note et son `CKShare` ensemble.
- **Éditeur.** `EditorController.isReadOnly`, fixé avant le premier dessin.

**Limites connues, à reprendre.**
- **Écrire à deux n'est pas résolu** : une note ouverte en modification ne se met pas à jour quand l'autre personne écrit (jalon 3). La règle de D30 s'applique : si les deux modifient, une copie en conflit est créée. À ne pas laisser croire dans une version publiée avant le jalon 3.
- Le propriétaire n'est pas encore prévenu du nombre de personnes qui perdront la note quand il la supprime.
- Une note passée en lecture seule pendant qu'elle est ouverte garde ses tableaux modifiables jusqu'à sa réouverture.
- Les personnes affichées viennent de `CKShare.Participant` (nom, e-mail ou téléphone) : sans nom connu, « Invité ».
- Les textes nouveaux ne sont pas dans les catalogues de chaînes en anglais (il n'y en a pas, l'app est en français).

**Non vérifié (demande deux vrais comptes iCloud et TestFlight).** Création du `CKShare` et sa sauvegarde avec la note, `UICloudSharingController` dans une feuille SwiftUI, acceptation d'une invitation (lancement à froid et app ouverte), second `CKSyncEngine` (événements, états séparés, notifications silencieuses), `encryptedValues` dans un partage, `parent` sur les pièces jointes déjà envoyées avant cette version, départ d'un invité en supprimant le `CKShare`, noms des personnes.
**À faire avant TestFlight :** déployer le schéma CloudKit en Production (`parent` est un champ système, aucun champ à ajouter à la main).

**Tests.** Cœur (4) : règles de non-partage, droits, corbeille d'une note reçue. Synchronisation (16) : 12 scénarios à deux comptes avec le faux iCloud étendu (propriétaire, invités, droits, retrait, `saveShared` refusé sans droit d'écriture) et 4 de correspondance CloudKit (zone d'origine, `parent`, nom du partage, refus de permission). Interface (5, avec `-demo-shared`) : pictogramme dans la liste, lecture seule sans clavier ni barre, note modifiable, quitter au lieu de supprimer, explication sans iCloud. Deux protections ont été cassées exprès pour vérifier que les tests les attrapent (lecture seule, champs personnels).

**Suite complète de l'app :** tout passe sauf deux audits d'accessibilité (contraste de « Tout commence ici » sur l'écran des notes vides, et d'un texte des réglages), qui échouent **déjà sans ces changements** (vérifié sur une copie de l'état précédent) et restent à reprendre. Les tests qui relancent l'app avec la vraie synchronisation demandent la signature normale : lancés avec `CODE_SIGNING_ALLOWED=NO`, l'app perd son droit iCloud et plante à `CKContainer(identifier:)`.

### D115. Partager un dossier entier (jalon 2 de D113)

*Fait le 7 novembre 2026, à valider par Jeff. Testé contre le faux iCloud, jamais contre le vrai CloudKit.*

- **Le geste.** Dans un dossier, menu « Plus d'actions » : **Partager** (écran du système), **Activité**, et pour un dossier reçu **Quitter le dossier** à la place de « Supprimer ». Un bandeau en tête dit « Partagé par Camille » ou « Partagé avec 2 personnes ». Un pictogramme de personnes marque les dossiers partagés dans la liste.
- **Un partage par dossier, qui emporte tout ce qu'il contient** : sous-dossiers, notes, tâches et leurs pièces jointes. Ces éléments **n'ont pas de ligne `shareInfo` à eux** : ils héritent de celle de leur dossier (`ShareResolver`, qui remonte les dossiers). Chaque enregistrement a pour `parent` ce qui le contient (pièce jointe → note, note ou tâche → dossier, sous-dossier → dossier), ce qui le fait entrer dans le partage CloudKit. Avant de créer le partage, tout ce que le dossier contient est renvoyé pour porter son `parent`.
- **Un élément n'appartient qu'à un partage** (règle de CloudKit). Refusés, avec une phrase : partager un dossier qui contient une note ou un dossier déjà partagé à part, ou qui est dans un dossier partagé ; partager une note d'un dossier partagé ; ranger une note déjà partagée à part dans un dossier partagé (`ShareConflictError`).
- **Le rangement est au propriétaire.** Dans un dossier partagé, un invité ne déplace rien hors de lui et ne met pas ce qui est à lui dedans (`SharedStructureError`), il ne déplace pas un sous-dossier reçu et ne le supprime pas. Pour contribuer, il **crée** dans le dossier : une note, une tâche ou un sous-dossier neufs partent dans la zone du propriétaire.
- **Ce qui reste personnel.** Le favori, l'épingle d'un dossier et **le rappel d'une tâche** (choix C de D113, confirmé) : la date de rappel du propriétaire ne sonne pas chez l'invité, et celle de l'invité ne part pas. Le rangement l'est pour la **racine** du partage seulement (le dossier où le propriétaire l'a rangé ne dit rien chez l'invité), pas pour ce qui est dedans, qui est la structure partagée.
- **Supprimer.** Un invité qui peut modifier supprime les notes et tâches du dossier : elles vont dans la corbeille du propriétaire, disparaissent chez les autres et **ne restent pas dans la corbeille de l'invité** (elles reviendraient chez tout le monde en les restaurant). Lecture seule : rien ne se supprime. Une note reçue **à part** (pas dans un dossier) se quitte, comme avant (D114). Quitter un dossier reçu retire d'ici le dossier et tout son contenu, éteint les rappels de ses tâches, et n'envoie rien au serveur.
- **Lecture seule d'un dossier** : le bouton « + » et la ligne « Ajouter une tâche » disparaissent, « Modifier » aussi, une phrase le dit. Les notes et tâches du dossier sont en lecture seule (les écritures refusent avec `ReadOnlyError`).
- **Code.** `ShareResolver` (Core), `ShareInfo.kind` (`note` ou `space`), `SyncStore.personalFields(kind, structural:)`, `purgeReceivedRoot`, `queueHierarchy`, `CloudKitMapping.parentKey`, `DemoData.installSharedFolder` (`-demo-shared-folder`).
- **Limites.** Un invité qui déplace une note par « Ranger dans » dans l'éditeur reçoit une erreur d'enregistrement sans message précis. Un sous-dossier supprimé par le propriétaire est gardé en corbeille chez l'invité, où il peut apparaître dans « Supprimées récemment » (non vérifié, et le restaurer l'enverrait au propriétaire). Les tâches en lecture seule ont toujours leur case à cocher, qui ne fait rien (l'écriture est refusée sans message).
- **Tests.** Synchronisation (10) : réception d'un dossier avec sous-dossier, note et tâche ; l'invité modifie, crée, termine ; lecture seule partout ; rappel et favori personnels ; rangement refusé ; retrait de l'accès et départ avec le contenu ; suppression dans les deux sens ; règles de non-partage. Interface (2) : dossier reçu en lecture seule qu'on quitte, note d'un dossier reçu. Deux protections ont été cassées exprès pour vérifier que les tests les attrapent (rappel personnel, retrait du contenu).

### D116. Écrire à plusieurs sur la même note (jalon 3 de D113)

*Fait le 7 novembre 2026, à valider par Jeff. **Pas de curseurs des autres, pas de frappe caractère par caractère** (choix A1 de D113).*

- **Fusion à trois voies, bloc par bloc** (`NoteMerge`, `Diff3`) : version commune, version locale, version reçue. Deux personnes qui écrivent dans des paragraphes différents, même voisins, gardent chacune le leur. Dans le même paragraphe, le texte est fusionné **caractère par caractère** quand il n'a pas de mise en forme. Sinon, quand les deux ont modifié la même chose de façon différente, **les deux versions sont gardées** l'une après l'autre, dans un ordre qui ne dépend que de leur contenu : rien n'est jamais perdu, et les deux appareils obtiennent la même note (test aléatoire de symétrie sur 200 cas). Un paragraphe supprimé d'un côté et modifié de l'autre est gardé. Le titre : le plus récent l'emporte.
- **Plus de copie en conflit pour une note partagée.** La règle de D30 reste pour une note à soi. La version commune en entier est gardée pour les notes partagées seulement (migration `v15`, colonne `syncRecord.baseBlocks`), parce que `base` n'en garde que l'empreinte.
- **L'éditeur se met à jour en direct.** Ce que les autres écrivent arrive dans la note ouverte en quelques secondes (le temps de la synchronisation), fusionné avec la frappe en cours. Le curseur reste dans le même paragraphe, au même endroit, même si des paragraphes sont ajoutés avant lui (`reloadKeepingCaret`). Pas de remplacement pendant la composition d'un texte (accents, dictée). Si la fusion diffère de la version reçue, elle repart au prochain enregistrement. L'enregistrement lui-même fusionne si la base a changé entre-temps (`saveEdited`).
- **En lecture seule**, la nouvelle version remplace le contenu.
- **Limites.** L'historique d'annulation est vidé à chaque mise à jour reçue. Le curseur ne suit pas un paragraphe réécrit en entier (il reste à la même place). Fusion caractère par caractère seulement sans mise en forme dans le paragraphe : avec du gras ou une couleur, les deux versions sont gardées. Une table modifiée des deux côtés est gardée en double. Une note énorme (plus de 4 millions de comparaisons au milieu) n'est pas alignée finement : la zone est traitée d'un bloc.
- **Tests.** Cœur (11) : paragraphes voisins, ajouts et suppressions, même paragraphe, suppression contre modification, versions incompatibles, case cochée et texte, symétrie, rien de perdu, titre, 3 000 blocs en moins de 2 s. Synchronisation (5) : deux comptes qui écrivent hors connexion, dans des paragraphes différents, dans le même, ajout et suppression, titres, note à soi qui garde la copie. Éditeur (4) et interface du modèle (4).

### D117. Notifications, activité et surlignage (jalon 4 de D113)

*Fait le 7 novembre 2026, à valider par Jeff. Les notifications n'ont jamais été vues sur un vrai appareil.*

- **Qui a modifié.** `SyncRecord.modifiedBy`, tiré de `lastModifiedUserRecordID` (vide quand c'est l'utilisateur lui-même). C'est l'identifiant opaque d'une personne du partage.
- **Journal d'activité local** (`shareActivity`, migration `v16`) : chaque appareil le construit à partir de ce qu'il reçoit, il commence donc au premier partage reçu sur cet appareil (choix D de D113). Une ligne par changement d'une autre personne : a ajouté, modifié, terminé, rouvert, supprimé, mentionné. Rien n'est enregistré quand on ne sait pas qui est qui (la liste des personnes n'est pas encore arrivée) ni pour un simple favori ou rappel. **Ce qui arrive d'un coup à l'acceptation d'une invitation n'est pas de l'activité** : seuls comptent les éléments créés depuis moins de dix minutes.
- **Page Activité** (menu d'une note ou d'un dossier partagé) : « Camille a modifié Courses », avec la date. Pour un dossier, elle réunit l'activité de tout ce qu'il contient.
- **Surlignage.** Les paragraphes qu'une autre personne a modifiés ou ajoutés sont surlignés dans la note jusqu'à ce qu'on l'ait quittée (« vu »). **C'est un affichage seul, jamais enregistré dans la note.** Le surlignage suit le paragraphe après une mise à jour reçue.
- **Notifications.** Locales, affichées par l'iPhone de la personne : « Camille a modifié Courses ». **Sans serveur, elles dépendent du réveil que CloudKit donne à l'app (notification silencieuse)** : iOS ne le garantit pas (économie d'énergie, app fermée de force), la notification peut donc venir avec retard ou à l'ouverture. Une seule par élément (la suivante remplace la précédente), aucune pour ce qu'on est en train de lire, aucune si l'autorisation du système n'est pas accordée. **L'autorisation se demande au premier partage, à la première invitation acceptée ou au premier rappel (D16), jamais au lancement.**
- **Couper les notifications** d'une note ou d'un dossier : interrupteur « Me prévenir des changements » dans la page Activité (`shareMute`). Couper un dossier coupe ce qu'il contient. Une mention prévient toujours.
- **Politique de confidentialité** (`docs/PRIVACY.md` et `PrivacyPolicyView`, qui doivent rester identiques) : section « Quand tu partages », et la demande d'autorisation des notifications précisée. Étiquette de confidentialité inchangée (« Données non collectées »).
- **Tests.** Synchronisation (9) : rien à l'acceptation, la règle des dix minutes avec la liste des personnes connue, « Bob a modifié Courses » avec le paragraphe à surligner, surlignage effacé quand la note est vue, activité du propriétaire chez l'invité, tâche terminée, favori sans activité, notifications coupées, notes ouvertes. Éditeur (1) : le surlignage n'est pas dans la note. Interface (1) : surlignage et page Activité. La règle des dix minutes a été cassée exprès : un test l'a attrapée (le premier jeu de tests ne l'exerçait pas, parce que la liste des personnes arrive après la note).

### D118. Mentionner des personnes (jalon 5 de D113)

*Fait le 7 novembre 2026, à valider par Jeff.*

- **Le geste.** Dans une note partagée qu'on peut modifier, taper **@** au début d'un mot propose les personnes du partage (sauf soi). Choisir « Camille » remplace le « @ » par « @Camille » (en bleu et en gras) suivi d'une espace. Annuler laisse le « @ » tapé. Pas de proposition dans une note à soi, ni en lecture seule, ni au milieu d'un mot.
- **Une mention est une plage de texte** : `NoteBlock.Span.mention` (identifiant de la personne), le texte de la plage étant « @ » et son nom. **Elle reste intacte tant que ce texte ne change pas** : taper juste après, ou y insérer un caractère, ou en effacer un bout en fait un simple texte. Ce qu'on tape à côté n'en fait jamais partie.
- **Notification.** Quand une mention de l'utilisateur apparaît dans une note modifiée par quelqu'un d'autre, l'activité devient « Camille t'a mentionné dans Courses » et **prévient même si les notifications de la note sont coupées**. Une mention qui existait déjà, ou d'une autre personne, n'est qu'une modification.
- **Ce qui ne change pas.** Le texte brut de la note contient « @Camille » (recherche, export Markdown). Le format enregistré d'une note sans mention est identique à avant (le champ `mention` n'existe que s'il y en a).
- **Limites.** Mentions dans les notes seulement (pas dans les tâches, ni dans les cellules d'un tableau). L'identité d'une personne est celle de son compte iCloud : si elle quitte le partage, sa mention reste du texte. Le paragraphe qui contient une mention est fusionné « en gardant les deux versions » s'il est modifié des deux côtés (D116).
- **Tests.** Cœur (2) : enregistrement et nettoyage. Éditeur (7) : aller-retour, insertion, saisie juste après, nom modifié, nom en partie effacé, déclencheur, lecture seule. Synchronisation (2) : mention de l'utilisateur, de quelqu'un d'autre, et mention déjà là. Interface (3) : choisir une personne, annuler, rien en lecture seule.

### Ce qu'il reste à faire pour D113

- **L'essai à deux comptes (jalon 0), avec TestFlight, à la fin du développement de toute l'app** (décision de Jeff). Il couvre l'invitation, l'acceptation, le second moteur, `parent`, le chiffrement dans un partage, le délai réel des notifications, et la fusion en conditions réelles. **Tout D114 à D118 a été écrit et testé contre un faux iCloud seulement.**
- **Avant TestFlight** : déployer le schéma CloudKit en Production (D33). `parent` est un champ système, `lastModifiedUserRecordID` aussi, aucun champ à ajouter à la main.
- **À reprendre** : voir les limites de chaque décision. Les deux plus visibles : pas de message précis quand un invité tente de ranger un élément d'un dossier partagé depuis l'éditeur, et pas d'avertissement au propriétaire du nombre de personnes qui perdent une note qu'il supprime.

### D119. Fonctionnalités avancées d'Apple Notes : le plan proposé (à valider)

*Demande de Jeff du 7 novembre 2026 : « 11. Fonctionnalités avancées », première liste. Plan validé le 7 novembre (« vas y »), puis les six jalons ont été faits à la suite : D120 (export), D121 (liens), D122 (Siri), D123 (transcription), D124 (calculs), D125 (graphiques). **Tout est à valider par Jeff, et rien de ce qui touche à Siri ou à la parole n'a tourné sur un iPhone.***

**Ce qui existe déjà.** Enregistrer un son dans une note (D84, sans transcription). Export Markdown de **toutes** les notes en une archive (réglages, D51). Aucun export d'une seule note, aucun PDF, aucun lien d'une note à une autre (D58 ne lie qu'une note et une tâche), aucun calcul, aucun graphique, aucune intention Siri. iOS 26 est le minimum, donc les API de parole récentes sont disponibles.

**Ligne par ligne.**
1. **Enregistrer et transcrire un mémo audio** et **transcrire des enregistrements** (un seul chantier). La feuille d'enregistrement (D84) propose « Transcrire » : le texte apparaît pendant qu'on parle. Toute carte de son déjà dans une note (enregistrée ici ou jointe depuis Fichiers) a un bouton « Transcrire ». Le texte s'affiche sous la carte, repliable, avec « Insérer dans la note » et « Copier ».
2. **Résoudre des calculs** et **calculer directement dans une note**. On écrit `12 × 3 =` ou `(450 − 50) / 4 =` et le résultat apparaît juste après le `=`. Des variables (`loyer = 850`, puis `loyer × 12 =`), les pourcentages, les puissances, les racines, les fonctions courantes.
3. **Créer des graphiques mathématiques.** Une ligne comme `y = 2x + 1` ou `f(x) = x²` propose « Tracer ». La courbe devient une carte dans la note, avec les axes.
4. **Liens entre notes.** Taper `>>` propose les notes par leur titre. Le lien est du texte bleu qui ouvre l'autre note.
5. **Exporter une note en PDF** et **en Markdown**, depuis le menu « … » de la note : feuille de partage du système.
6. **Siri.** « Crée une note dans Minglezy » (et « Ajoute à ma note … ») via App Intents, aussi disponibles dans Raccourcis, Spotlight et le bouton Action.

**Choix de Claude, à confirmer.**
- **A. Calculs : résultat vivant ou figé.** Recommandé : le résultat est une plage de texte calculée (comme la mention de D118) qui **se recalcule quand un nombre change** au-dessus ou dans la ligne, et qui s'enregistre comme du texte simple (`= 36`) pour que l'export, la recherche et les anciennes versions le lisent. L'autre option, plus simple : le résultat est proposé en gris et devient du texte ordinaire quand on le touche, sans recalcul.
- **B. Un calculateur à nous, pas `NSExpression`.** `NSExpression` plante sur une saisie invalide et ne connaît pas la virgule décimale. Un petit analyseur dans `MinglezyCore`, en `Decimal` (0,1 + 0,2 = 0,3), avec la virgule française, les espaces entre milliers et un message court quand la ligne n'est pas un calcul (rien d'affiché, jamais d'erreur bruyante).
- **C. Résoudre une inconnue.** Première version : expressions et variables. Une équation à une inconnue (`2x + 3 = 11`, donc `x = 4`) viendrait juste après, pour le premier et le second degré seulement. À toi de dire si tu la veux dans ce lot.
- **D. Graphique.** Swift Charts, courbe d'une variable, plage choisie automatiquement puis réglable. Nouveau genre de bloc atomique `graph` (l'expression dans `text`), qui réutilise l'analyseur de B. Les anciennes versions de l'app le lisent comme un paragraphe (même limite que D84). Pas de graphique en 3D ni de plusieurs courbes dans la première version.
- **E. Transcription entièrement sur l'appareil**, sans serveur (brief, section 11). Moteur de parole du système d'iOS 26, langue de l'app par défaut avec un choix de langue dans la feuille. La première fois pour une langue, iOS peut devoir télécharger son modèle : la fenêtre le dit. Le texte est gardé **avec la pièce jointe** (cherchable comme le texte des images, D93) et synchronisé avec elle. Une note verrouillée (D96) chiffre aussi sa transcription. À vérifier à l'écriture : si une autorisation de reconnaissance vocale est demandée (texte dans `project.yml`, politique de confidentialité à mettre à jour dans `docs/PRIVACY.md` et `PrivacyPolicyView`, qui restent identiques).
- **F. Liens entre notes.** Une plage de texte `noteLink` qui garde l'identifiant de la note visée (même mécanique que la mention) : le texte affiché suit le titre de l'autre note quand il change, tant qu'on n'a pas modifié le lien à la main. Note visée à la corbeille ou supprimée : le lien est grisé avec « Note introuvable ». Note visée **verrouillée** : son titre n'est jamais montré dans un autre texte, le lien dit « Note verrouillée » et demande le mot de passe en s'ouvrant. Note visée **non partagée** vue par un invité : même chose, « Note introuvable ». Export Markdown : `[Titre](minglezy://note/<identifiant>)`, avec le schéma d'adresse déclaré dans l'app pour que le lien rouvre la note.
- **G. Export d'une note.** Markdown : le rendu de `NoteMarkdown` (D51), avec les images et fichiers dans une archive `.zip` quand la note en a, sinon un seul fichier `.md`. PDF : mise en page A4 à partir du texte mis en forme de l'éditeur (titres, listes, tableaux, couleurs, images, dessins, cartes de fichier réduites à leur nom), plusieurs pages. Une note verrouillée ne s'exporte qu'une fois ouverte. En lecture seule (partagée), l'export reste permis.
- **H. Siri.** Intentions sans ouverture de l'app quand c'est possible : « Créer une note » (texte dicté, dossier au choix, par défaut le dossier de saisie rapide) et « Ajouter à une note » (choisie par titre). Les phrases françaises et le nom de l'app sont déclarés dans un `AppShortcutsProvider`. Une note verrouillée n'est jamais proposée ni lue par Siri. **Siri ne se vérifie pas bien sur simulateur** : le test final se fait sur ton iPhone.
- **I. Prix.** Tout gratuit, comme le reste (D83).
- **J. Les textes** sont écrits au tutoiement et en phrases simples (D6).

**Jalons proposés** (un à la fois, avec ta validation entre chacun).
1. **Exporter une note en PDF et en Markdown** (ligne 5). Le plus indépendant, et il sert déjà à tout le reste.
2. **Liens entre notes** (ligne 4), choix F.
3. **Siri** (ligne 6), choix H.
4. **Enregistrer et transcrire** (ligne 1), choix E.
5. **Calculs dans une note** (ligne 2), choix A, B et C.
6. **Graphiques mathématiques** (ligne 3), choix D. Dépend du jalon 5.

**Tests prévus.** Cœur : analyseur de calcul (priorités, virgule, `Decimal`, divisions par zéro, variables, récursion refusée, entrées absurdes), liens (titre suivi, corbeille, verrou, partage), export Markdown d'une note. Éditeur : résultat vivant, lien, aller-retour d'enregistrement. Interface : export, lien, calcul, graphique. **Non vérifiable sans appareil :** Siri, le téléchargement du modèle de langue et la qualité de la transcription réelle.

### D120. Exporter une note en PDF et en Markdown (jalon 1 de D119)

*Fait le 7 novembre 2026, à valider par Jeff. Pas encore essayé sur un vrai iPhone.*

- **Le geste.** Menu « … » de la note, « Exporter », puis « PDF » ou « Markdown ». Un indicateur tourne pendant la fabrication, puis la feuille de partage du système s'ouvre (Fichiers, AirDrop, Messages, Mail, Imprimer). Le fichier porte le titre de la note (ou sa première ligne), nettoyé comme dans l'export complet (`ExportPaths`). L'export prend la note **telle qu'elle est à l'écran**, pas telle que la base la garde (`NoteEditorModel.exportSnapshot`).
- **Markdown** (`ExportService.makeNoteMarkdown`, `NoteExport.swift`). Même rendu que l'export complet (`NoteMarkdown`). Une note sans image, dessin ni fichier sort en **un seul `.md`**. Sinon en **`.zip`** : le `.md` à la racine, `Images/` (dessins en PNG sur papier blanc) et `Fichiers/`. Les chemins sont donc sans « ../ ». Une case liée prend l'état de sa tâche (D58). Un fichier absent de cet iPhone est omis sans casser la note et ne force pas l'archive. Les fichiers temporaires vont dans le dossier des exports, effacé au lancement (`removeLeftoverArchives`).
- **PDF** (`NotePDF`, dans `MinglezyEditor`). Une mise en page faite pour le papier, pas la copie de l'écran : A4, marges de 48 points, **texte noir sur fond blanc même en mode sombre**, tailles fixes (indépendantes de la taille de texte des réglages). Titre de la note, titres, gras, italique, souligné, barré, couleurs, alignement, puces, numéros, cases (état de la tâche liée), citation avec barre, bloc de texte sur fond gris, tableaux en grille, images et dessins à la largeur de la page (480 points de haut au plus). Une vidéo, un son, un fichier, un lien ou un lieu devient **une ligne avec son pictogramme, son nom et son détail**, sans aperçu. Les pages se coupent **entre deux lignes**, jamais au milieu, et un paragraphe plus long qu'une page continue sur la suivante. Une ligne de tableau ne se coupe pas.
- **Note verrouillée.** On ne peut l'exporter que lorsqu'elle est ouverte, et le fichier sort **en clair**, c'est le but de l'export. Le menu n'est pas caché pour elle. **À confirmer.**
- **Note reçue en lecture seule.** L'export reste permis.
- **Pas fait.** Aperçu des vidéos et des lieux dans le PDF. Liens cliquables dans le PDF. Numéros de page. Le texte reconnu dans les images (D93). L'export depuis le menu de la liste des notes (seulement depuis la note ouverte). Les mentions (D118) sont du texte ordinaire, en noir.
- **Limite.** Le PDF se fabrique sur le fil principal (UIKit) : une note avec beaucoup de grandes images peut figer l'écran un instant, l'indicateur est alors le seul signe de vie.
- **Textes.** « Exporter », « PDF », « Markdown », « Impossible d'exporter cette note » et « Essaie encore dans un instant. » : Xcode les ajoutera à `Localizable.xcstrings` à la prochaine compilation dans l'éditeur (le catalogue n'a pas été réécrit à la main).
- **Interface.** Les éléments d'un sous-menu perdent leur identifiant d'accessibilité : le test d'interface les trouve par leur libellé.
- **Tests.** Cœur (7) : un `.md` seul, noms de fichiers, archive avec image, fichier joint, image absente, case liée, deux exports sans collision. Éditeur (7) : chaque genre de bloc, 300 paragraphes sur plusieurs pages sans rien perdre ni déborder, un paragraphe de 3 000 mots coupé sans perdre un mot, image démesurée, fichier absent, couleurs indépendantes du mode sombre. Interface (1) : les deux exports ouvrent la feuille de partage. **La première version du PDF tenait toutes les lignes sur une seule page** (TextKit place toujours une première ligne, même hors de la page) : le test des 300 paragraphes l'a attrapé. Rendu vérifié à l'œil sur une page d'exemple, après avoir corrigé les pictogrammes qui sortaient en carrés gris (un symbole dessiné directement dans un PDF).
- **Vérifié à la main.** Rien sur appareil. La capture d'écran du simulateur ne montre pas la feuille de partage (processus système), seul son existence est testée.

### D121. Liens entre notes (jalon 2 de D119)

*Fait le 7 novembre 2026, à valider par Jeff.*

- **Le geste.** Taper **`>>`** au début d'un mot ouvre « Lier à une note » : une recherche par titre (sans tenir compte des accents ni de la casse), les plus récentes d'abord, 50 au plus. Choisir une note remplace les `>>` par son titre, en couleur d'accent et souligné, suivi d'une espace. Annuler laisse les `>>`. Aussi dans le trombone, « Lien vers une note », qui insère au curseur. Pas de proposition au milieu d'un mot ni en lecture seule. Un toucher sur le lien **ouvre l'autre note à la suite** de celle-ci (retour par la flèche).
- **Un lien est une plage de texte** (`NoteBlock.Span.noteLink`, champ `note` dans le JSON, absent quand il n'y a pas de lien : une note sans lien garde exactement son ancien format, et une ancienne version de l'app lit le texte sans le lien). Comme la mention (D118), il reste intact tant que son texte ne change pas : taper juste après, ou y toucher, en fait du texte simple. Le titre est dans le texte, donc la recherche et l'export le trouvent.
- **Le texte suit le titre de l'autre note** (`NoteRepository.linkStates`) : à l'ouverture de la note, et au retour d'une note ouverte par un lien. Le nouveau texte est affiché tout de suite et **n'est enregistré qu'avec la prochaine modification**, pour qu'ouvrir une note ne la remonte pas dans les listes ni ne l'envoie à iCloud. Un lien dont on a modifié le texte ne suit plus.
- **Note introuvable** (supprimée, à la corbeille, ou pas sur cet iPhone, par exemple jamais partagée avec un invité) : le lien garde son texte, **en gris**, et un toucher dit « Note introuvable ». Restaurée de la corbeille, elle redevient un lien normal.
- **Note verrouillée** (D94). Le lien affiche **« Note verrouillée »** à la place de son titre, qui n'apparaît jamais dans une autre note. Un toucher ouvre la note, qui demande son mot de passe comme d'habitude. Le sélecteur ne propose **pas** les notes verrouillées : on ne peut pas lier vers elles, seulement garder un lien déjà là quand on la verrouille ensuite. Le texte « Note verrouillée » est enregistré à la place du titre à la prochaine modification, et le titre revient si la note est déverrouillée (le lien le suit).
- **Adresse `minglezy://note/<identifiant>`** (`NoteLink`, déclarée dans `Info.plist` et `project.yml`, `CFBundleURLTypes`). L'export Markdown écrit `[Titre](minglezy://note/…)` (en gras : `[**Titre**](…)`), le PDF écrit le lien en bleu souligné. Ouvrir l'adresse depuis une autre app (Notes, Messages, Safari) ouvre la note dans une feuille avec « Terminé », si elle est sur cet iPhone et pas à la corbeille.
- **Partage (D113).** Les liens sont du texte de la note : ils se partagent et se fusionnent comme lui. Chez un invité, un lien vers une note qui ne lui est pas partagée est grisé.
- **Pas fait.** Les rétroliens (« quelles notes pointent vers celle-ci »). Les liens vers une tâche ou un dossier. Les liens dans les tâches et les cellules d'un tableau (comme les mentions). Une note ouverte par une adresse `minglezy://` pendant qu'une autre est ouverte s'ouvre par-dessus.
- **Limites.** Une note verrouillée qui a un lien : ouvrir la note visée quitte son écran, ce qui retire la clé (D94). Au retour la note reste affichée, mais son mot de passe sera redemandé à la prochaine ouverture (non vérifié sur l'écran). Un titre qui change pendant qu'on écrit la note qui le cite ne se met à jour qu'à la prochaine ouverture.
- **Tests.** Cœur (9) : enregistrement, nettoyage, adresses, Markdown, état des notes visées (titre, corbeille, verrou, absente, renommée, sans titre), notes proposées (exclusions, accents, ordre, limite de 50). Éditeur (11) : relecture à l'identique, couleur, insertion à la place des `>>`, saisie juste après, texte modifié, suivi du titre avec le curseur, note verrouillée, déclencheur. Interface (1) : créer le lien avec `>>` et l'ouvrir d'un toucher.

### D122. Siri, Raccourcis et Spotlight (jalon 3 de D119)

*Fait le 7 novembre 2026, à valider par Jeff. **Pas essayé avec Siri, ni sur un iPhone** : seules les intentions exécutées en test et la déclaration des phrases dans l'app sont vérifiées.*

- **Deux intentions** (App Intents, dans `Minglezy/App/NoteIntents.swift`, cible de l'app). **« Créer une note »** : un texte (obligatoire, Siri le demande : « Que veux-tu écrire dans la note ? »), un titre et un dossier (facultatifs). **« Ajouter à une note »** : une note à choisir par son titre, un texte. Elles tournent **sans ouvrir l'app** et répondent par une phrase (« C'est fait, la note « Courses » est créée. »). Elles se trouvent aussi dans Raccourcis, Spotlight et le bouton Action.
- **Phrases** (`MinglezyShortcuts`) : « Crée une note dans Minglezy », « Nouvelle note dans Minglezy », « Écris une note dans Minglezy », « Ajoute à une note dans Minglezy », « Complète une note dans Minglezy ». Apple exige le nom de l'app dans chaque phrase. Les phrases sont dans le catalogue de l'app, pas traduites : l'app n'existe qu'en français.
- **Une ligne du texte, un paragraphe de la note.** Les lignes vides sont ignorées. Sans titre, la première ligne en tient lieu (comme dans l'app). Le dossier par défaut est **« Sans dossier »** : il n'existe pas de « dossier de saisie rapide » pour les notes (la saisie rapide de D63 ne concerne que les tâches), **écart avec le plan D119, à confirmer**.
- **Ce que Siri ne fait jamais.** Il ne lit ni n'écrit une **note verrouillée** (« Cette note est verrouillée. Ouvre Minglezy pour l'écrire. », et elle n'est jamais proposée dans la liste). Il n'écrit pas dans ce qui est partagé **en lecture seule** : la note ou le dossier n'est pas proposé, et si on le force, il dit « Tu peux lire cet endroit, pas y écrire. ». Un dossier à la corbeille ou disparu donne une note sans dossier. Siri ne lit le contenu d'aucune note.
- **Cœur** (`NoteRepository+Quick.swift`) : `createQuickNote`, `appendQuickText`, `quickNoteTargets`, `SpaceRepository.quickFolders`. Les intentions ne contiennent aucune règle : elles appellent ces fonctions et traduisent les erreurs en phrases (`QuickNoteIntentError`, au tutoiement, D6).
- **Services.** Les intentions utilisent les mêmes services que l'app (`IntentServices.current`, posé dans `MinglezyApp.init`), donc la même base, la synchronisation iCloud et les rappels. Une intention lancée au démarrage attend jusqu'à 5 s que les services soient prêts.
- **Limites.** Une note **ouverte à l'écran** pendant qu'on lui ajoute du texte par Siri ne montre pas le texte ajouté tout de suite, et l'enregistrement suivant de l'éditeur le garde (la note de la base a changé : même règle de conflit que D30, une copie « en conflit » peut apparaître). Une note partagée modifiable est écrite sans fusion à trois voies (D116) : si quelqu'un l'écrit au même instant, c'est la règle habituelle de la dernière écriture. Pas de lecture de note ni de recherche par Siri. Pas d'intention pour les tâches (hors de cette liste).
- **Projet Xcode.** `NoteIntents.swift` et `NoteIntentTests.swift` sont ajoutés **à la main** dans `project.pbxproj` : `xcodegen generate` ajoutait un fichier parasite `IMG_1190.mov` aux ressources et retirait l'équipe de développement.
- **Tests.** Cœur (8) : création, titre et lignes, dossiers, dossier en lecture seule, ajout, refus (verrouillée, introuvable, corbeille, lecture seule), notes proposées, dossiers proposés. Dans l'app hôte (6) : les deux intentions exécutées, le dossier choisi, le texte vide, les refus avec la phrase de Siri, les entités proposées. **Non vérifiable sans iPhone :** la reconnaissance des phrases par Siri, l'ajout dans Raccourcis, le bouton Action.

### D123. Transcrire un son (jalon 4 de D119)

*Fait le 7 novembre 2026, à valider par Jeff. **La vraie transcription n'a jamais tourné** : le moteur de parole d'iOS (`SpeechTranscriber`) n'est pas disponible sur le simulateur (aucune langue prise en charge). Tout ce qui l'entoure est testé avec un faux moteur. À essayer sur un iPhone avant de s'y fier.*

- **Le moteur.** `SpeechAnalyzer` et `SpeechTranscriber` d'iOS 26 (`SystemAudioTranscriber`, `AudioTranscribing` pour pouvoir le remplacer en test). **Entièrement sur l'appareil**, sans serveur ni envoi (brief, section 11). La première fois pour une langue, iOS télécharge son modèle : la feuille le dit avec une jauge et un bouton « Annuler ». Une langue non prise en charge donne « Cette langue n'est pas prise en charge sur cet iPhone. Essaie-en une autre. »
- **Les gestes.** (1) **Menu d'un son** (appui long sur sa carte) : « Transcription ». (2) **Feuille d'enregistrement** : interrupteur **« Transcrire ensuite »**, retenu d'un enregistrement à l'autre (éteint au départ) : à « Ajouter », le son entre dans la note puis la feuille de transcription s'ouvre et commence toute seule. Fonctionne pour un son enregistré ici comme pour un son joint depuis Fichiers. Pas pour une vidéo.
- **La feuille « Transcription ».** Choix de la **langue** (celle de l'iPhone au départ, la dernière choisie ensuite), « Transcrire », progression, puis le texte (sélectionnable) avec **« Insérer dans la note »** (un paragraphe par ligne, juste après le son), **« Copier »**, **« Transcrire de nouveau »**, **« Effacer la transcription »**. Un son sans parole dit « Je n'ai reconnu aucune parole dans ce son. » Un son qui n'est pas sur cet iPhone (D83) le dit. Fermer la feuille annule une transcription en cours.
- **Écarts avec le plan D119, à confirmer.** (a) **Pas de texte en direct pendant qu'on parle** : la transcription se fait **après** l'enregistrement, sur le fichier. Un texte en direct demande de refaire l'enregistreur autour d'`AVAudioEngine` (le fichier et l'analyse se nourrissent du même micro), ce que je ne peux pas essayer sans micro ni iPhone. (b) **Le texte s'affiche dans une feuille, pas sous la carte** : une zone repliable sous la carte dans le texte de la note est lourde à tenir dans TextKit. (c) **La transcription reste sur l'iPhone** (voir ci-dessous) au lieu de voyager avec la pièce jointe.
- **Où le texte est gardé.** Dans la table `attachmentText` de D93 : locale, **sans synchronisation** ni export, cherchable. Un autre appareil ne la voit pas : il la refait, ou on l'**insère dans la note**, qui elle voyage. Elle part avec la pièce jointe quand celle-ci est effacée pour de bon. **Recherche** : une note est trouvée par la transcription de son son, avec « **Dans un enregistrement** » (`SearchResult.FoundIn.recording`). Le texte ne compte que si la note est vivante et montre encore le son, comme en D93.
- **Notes verrouillées (D94, D95).** Pas de « Transcription » dans le menu d'un son d'une note verrouillée, et `saveTranscript` refuse (`QuickNoteError.locked`). Une note verrouillée **après** avoir été transcrite garde la transcription en clair dans la base locale, hors des résultats de recherche (les identifiants de ses pièces jointes sont chiffrés avec elle). Même situation que le texte lu dans les images (D93) : à traiter avec le jalon « pièces jointes des notes verrouillées » de D95.
- **Lecture seule (D113).** La feuille s'ouvre, mais « Insérer dans la note » n'est pas proposé.
- **Confidentialité.** Rien ne quitte l'iPhone. **À vérifier sur appareil : si iOS demande une autorisation de reconnaissance vocale** (le micro est déjà demandé à l'enregistrement). Si oui, ajouter `NSSpeechRecognitionUsageDescription` dans `project.yml` et `Info.plist`, et une phrase dans `docs/PRIVACY.md` et `PrivacyPolicyView` (qui restent identiques). Aujourd'hui rien n'y est dit : `SpeechAnalyzer` n'en a pas besoin à ma connaissance, non vérifié.
- **Faux moteur.** `FakeAudioTranscriber` (langues, état, résultat, délai réglables) sert aux tests et à l'argument de lancement `-fake-transcriber` (comme `-fake-biometrics`, D99). `AppServices.inMemory` l'utilise par défaut.
- **Limites.** Pas de ponctuation ni de majuscules garanties : c'est ce que rend le moteur. Pas de découpage par locuteur ni de repères de temps. « Insérer dans la note » **vide l'historique d'annulation** de la note (le contenu est rechargé). Un son très long n'a pas été essayé.
- **Tests.** Cœur (6) : garder, relire, remplacer, effacer ; la recherche trouve la note avec « Dans un enregistrement » ; son retiré de la note ou note à la corbeille ; refus (note verrouillée, son disparu) ; assemblage des morceaux du moteur ; faux moteur. Interface (2) : menu du son, transcrire, insérer dans la note ; l'interrupteur dans la feuille d'enregistrement. **Non vérifiable ici :** le moteur réel, le téléchargement d'une langue, la qualité de la transcription, la durée.

### D124. Calculer dans une note (jalon 5 de D119)

*Fait le 7 novembre 2026, à valider par Jeff. Choix A, B et C de D119 suivis (résultat vivant, calculateur à nous, équations incluses).*

- **Le geste.** Taper **`=`** à la fin d'une ligne qui est un calcul écrit le résultat juste après : `12 × 3 =` devient `12 × 3 = 36`, le résultat en vert. Le curseur reste à la fin. Si la ligne n'est pas un calcul (« Rendez-vous demain = », une division par zéro, un nom sans valeur), rien n'est ajouté et le `=` reste ce qu'on a tapé. Au milieu d'une ligne, dans un bloc de texte (code) ou en lecture seule : rien.
- **Le résultat est vivant.** Il se recalcule **à chaque modification** : changer un nombre de la ligne, ou la valeur d'un nom défini plus haut, met le résultat à jour sans toucher au curseur. Il est **écrit comme du texte** dans la note (`12 × 3 = 36`), marqué par un attribut (`NoteBlock.Span.isCalculation`, champ `calc` dans le JSON, absent sinon) : l'export Markdown, le PDF, la recherche et une ancienne version de l'app le voient comme du texte. Ce qu'on tape juste après le résultat n'en fait pas partie. Un résultat périmé (par exemple après une fusion de deux appareils) se corrige à l'ouverture.
- **Variables.** Une ligne **`nom = valeur`** (`loyer = 850`, `annuel = loyer × 12`) donne sa valeur au nom, pour **les lignes qui suivent** seulement (jamais une ligne plus haute). Un nom commence par une lettre, `pi`, `π`, `e` et les noms de fonctions ne se redéfinissent pas.
- **Ce que sait le calculateur** (`MathExpression`, `MinglezyCore/Math`, pas `NSExpression` qui plante sur une saisie invalide et ne connaît pas la virgule). `+ − × ÷`, `* /`, `^`, `²`, `³`, `√`, parenthèses, moins unaire, `%`. **Nombres à la française** : virgule ou point décimal, espaces entre les milliers (`1 250 000`). **Exact en décimal** : `0,1 + 0,2 = 0,3`, `1/3 = 0,3333333333` (dix décimales au plus, sans zéros inutiles). Résultats écrits avec une **espace fine** entre les milliers à partir de 10 000 (`10 200`), en notation scientifique au-delà de 10^15. **Pourcentages** : `50 % = 0,5`, `200 × 15 % = 30`, et `200 + 10 % = 220` (un pourcentage ajouté ou retranché porte sur ce qui précède). **Multiplication sans signe** : `2x`, `3(a + b)`, `2π`, `(a)(b)`. **Fonctions** : `sqrt` ou `racine`, `sin cos tan asin acos atan` (**en radians**, ou avec `°` : `sin(30°) = 0,5`), `ln`, `log` (base 10), `exp`, `abs`, `round` ou `arrondi` (`round(2,567; 2)`), `floor` ou `plancher`, `ceil` ou `plafond`, `max`, `min`. **Les arguments se séparent par `;`** (la virgule est celle des nombres).
- **Équations (choix C).** Une équation à **une inconnue**, du **premier ou du second degré**, suivie de **`?`** écrit sa solution après une flèche : `2x + 3 = 11 ?` devient `2x + 3 = 11 → x = 4`, `x² − 4 = 0 ?` devient `… → x = -2 ou x = 2`. La solution se recalcule comme un résultat. Pas de solution (réelle), plusieurs inconnues, équation toujours vraie ou jamais vraie, degré 3 ou division par l'inconnue : le `?` reste un `?`. Un nom déjà défini plus haut n'est plus une inconnue.
- **Garde-fous.** Les nombres trop grands donnent « pas de résultat » au lieu d'un plantage (`2^1000`). Une note de plus de 200 000 caractères ne recalcule pas. Une note sans signe `=` ne coûte rien : le recalcul ne se lance pas. Mesuré en test : 3 000 lignes sans calcul, une frappe en moins de 1,5 s (simulateur) ; 300 définitions et un calcul en moins de 3 s.
- **Limites.** Les calculs sont dans les paragraphes, listes, titres et citations : **pas dans les cellules d'un tableau ni dans les tâches**. Une ligne « Total = 3 × 4 = » (un libellé avec `=`) n'est pas un calcul. La virgule des arguments est impossible (`;`). Les radians au départ peuvent surprendre : `sin(30)` n'est pas `0,5`. **Annuler** (⌘Z) après un résultat : non vérifié, le résultat est inséré comme un bloc de texte tapé. Pas d'aide à l'écran pour découvrir la fonction : à décider (une ligne dans le menu du trombone, ou dans les modèles de départ).
- **Tests.** Cœur (16) : opérations et priorités, nombres français, exactitude décimale, puissances et racines, pourcentages, multiplication sans signe, variables, fonctions, refus (25 entrées), nombres énormes, résultat, définitions, équations (12 solvables, 11 refusées), échantillons pour les courbes, enregistrement. Éditeur (13) : résultat après `=`, couleur, mise à jour en direct, rechargement, résultat périmé, variables et leur mise à jour, nom défini plus bas, non-calcul, `=` au milieu, équation et son `?`, listes, code, lecture seule, vitesse. Interface (1) : deux lignes avec un nom, puis l'équation. **Non vérifiable ici :** rien de particulier, le calcul n'a pas besoin d'iPhone ; à essayer à la main : la saisie avec le vrai clavier (les symboles `×` et `÷` se tapent mal au clavier français, `*` et `/` marchent), et le défilement d'une longue note de calculs.

### D125. Graphiques mathématiques (jalon 6 de D119)

*Fait le 7 novembre 2026, à valider par Jeff.*

- **Le geste.** Trombone, **« Graphique »** : une feuille avec un champ pour la fonction et **l'aperçu de la courbe en direct**. « Ajouter » dépose une **carte** dans la note, avec la courbe en grand et la fonction en légende. **Un toucher sur la carte rouvre la feuille** pour changer la fonction. Appui long : « Supprimer ». Une fonction qu'on ne sait pas tracer bloque « Ajouter » et le dit (« Je ne sais pas tracer ça. »).
- **Écart avec D119 : pas de « Tracer » proposé sous une ligne `y = …`** de la note. Le graphique se crée par le trombone. Proposer le tracé depuis une ligne de texte demande de repérer cette ligne et de la remplacer par une carte : à décider.
- **Les écritures lues** (`GraphFunction`, cœur, même analyseur que le calcul, D124) : `y = 2x + 1`, `f(x) = x²`, `g(t) = sin(t)`, ou l'expression seule (`x² − 3`, `√x`). **Une seule variable** (`x` ou celle de la parenthèse, ou la seule de l'expression) : `y = x + z`, `x + y` ou un signe `=` en trop sont refusés. Une constante (`y = 5`) se trace en droite. Les fonctions, la virgule des arguments, les radians et `°` sont ceux de D124.
- **Les axes se choisissent seuls.** En x : de −10 à 10, sinon de 0 à 20, de −100 à 100, de 0 à 100 : le premier où au moins **un tiers des points** existent (`√x` et `ln x` n'existent que d'un côté, `√(x − 50)` demande 0 à 100). En y : de la 2e à la 98e valeur avec 10 % de marge, **pour qu'une asymptote n'écrase pas la courbe** ; une constante garde ±1. 241 points par courbe. **Les axes ne se règlent pas** (ni zoom ni déplacement) : première version.
- **Les trous.** Un point impossible (`1/0`, `√−1`) ou un saut de presque toute la hauteur entre deux points voisins (`tan`, `1/x`) **coupe la courbe** en morceaux, sans trait au travers de l'asymptote. Une droite très pentue (`100x`) reste d'un seul morceau.
- **Dans la note.** Un nouveau genre de bloc, **`graph`** (`NoteBlock.Kind.graph`) : l'expression est son texte, **sans fichier** (`hasAttachmentFile` faux). Son `attachmentId` n'est qu'un **identifiant de bloc** pour le reprendre (comme un dessin), il ne désigne aucun fichier. La carte est large comme celle d'un dessin (aperçu 3 : 5, 260 points au plus), dessinée par **Swift Charts** (`ImageRenderer`), **sur fond blanc** quelle que soit l'apparence, comme le papier d'un dessin. L'aperçu est gardé en mémoire (D84).
- **Compatibilité.** Une ancienne version de l'app lit le bloc comme un paragraphe : elle montre le texte de la fonction (même limite que D84). Le graphique n'est pas dans la liste de toutes les pièces jointes (D92). Il est **cherchable** par sa fonction (le texte du bloc est dans le texte brut).
- **Export.** Markdown : `Graphique : ` suivi de la fonction en code (`y = 2x + 1`), pour la retracer ailleurs, **pas d'image**. PDF : la courbe en image (480 × 288 points), ou une ligne avec le nom de la fonction si elle ne se trace pas.
- **Partage et verrou.** Un graphique est du texte du bloc : il se partage et se fusionne comme le reste (D116) et reste dans une note verrouillée, sans fichier à chiffrer.
- **Pas fait.** Plusieurs courbes sur un même graphique. Zoom, déplacement, plage choisie. Graphiques en 3D, paramétriques ou polaires. Points d'intersection. Couleur au choix. Étiquettes de la courbe pour VoiceOver : la courbe est cachée à VoiceOver, **la fonction en légende est lue**.
- **Tests.** Cœur (13) : écritures acceptées et refusées, droite, parabole, constante, asymptote (`1/x`, `tan`), droite pentue, domaine à moitié défini et domaines de repli, fonction nulle part définie, domaine imposé, export Markdown et recherche, enregistrement. Éditeur (4) : rechargement, changement de fonction, insertion, taille de la carte. Interface (1) : saisie invalide signalée, courbe affichée, carte dans la note, changement de fonction.

### D126. Plus de proposition de rangement (retire une partie de D35)

- **Choix de Jeff :** à la sortie d'une note, l'app ne propose plus « Ranger cette note dans … ? ». Ni d'après un mot du titre, ni d'après le dossier utilisé récemment.
- **Ce qui reste de D35 :** les deux suggestions de tâches (date dans le texte, cases à cocher), avec le même bandeau.
- **Retiré du code :** le genre `moveToSpace`, les règles de dossier, la recherche du dossier récent, le texte du bandeau et leurs tests. Ranger reste possible à la main (D21).

### D127. Minglezy Plus : trois fonctions réservées, la collaboration ensuite (remplace en partie D83)

*Complété par D129 : le verrou est montré à tous, et les calculs, les graphiques, la transcription et l'historique des versions sont réservés à leur tour.*

*Fait le 8 novembre 2026, à valider par Jeff. Liste choisie par Jeff après comparaison avec les concurrents. Rien n'a été acheté pour de vrai : essais dans le simulateur, avec `-fake-plus` et `-fake-plus-off`.*

- **Pourquoi.** D83 avait tout rendu gratuit et D100 retiré l'IA : Plus ne contenait plus rien, et l'écran d'abonnement vendait un abonnement vide (règle 3.1.2 d'Apple). Les concurrents font payer la synchronisation (Bear, Obsidian), le chiffrement (Bear), la collaboration par siège et l'IA (Notion), ou limitent l'usage de base (Evernote, GoodNotes). Apple Notes offre presque tout gratuitement. Minglezy garde donc gratuit ce qui fait sa promesse (notes, tâches, synchronisation, export) et réserve des fonctions de confort et de puissance. Les prix des concurrents viennent de sites de comparaison qui se contredisent : à revérifier avant de communiquer dessus.
- **Ce que Plus réserve.** On bloque une **nouvelle action**, jamais l'accès à ce qui existe déjà (brief, section 12).

| Fonction | Réservé à Plus | Reste libre sans abonnement |
|---|---|---|
| **Verrou** (`noteLock`) | Verrouiller une nouvelle note | Ouvrir une note verrouillée, la reverrouiller, retirer son verrou, changer le mot de passe, Face ID et Touch ID |
| **Dossiers intelligents** (`smartFolders`) | En créer un (menu Options des dossiers, ou « Enregistrer comme dossier intelligent » dans le filtre), changer ses critères | L'ouvrir et voir ses notes, le renommer, le supprimer |
| **Recherche dans les images et les PDF** (`attachmentTextSearch`) | Retrouver une note par le texte lu dans une image, un scan ou un PDF | La recherche du texte des notes et des tâches, des étiquettes, et **des sons transcrits** |
| **Collaboration** (`collaboration`) | Commencer à partager une note ou un dossier | Voir un partage, y écrire, mentionner, l'activité, quitter. **Une personne invitée n'a jamais besoin de Plus.** |

- **La collaboration n'est pas encore réservée.** Elle n'a jamais été essayée avec deux iPhone (D113 à D118, « non vérifiable ici »), et on ne fait pas payer une fonction qu'on n'a pas vérifiée. Le code est prêt : `PlusFeature.enforced` ne contient que les trois autres. **Pour la réserver, ajouter `.collaboration` à `PlusFeature.enforced`.** Elle apparaît alors seule sur l'écran d'abonnement, et la garantie de fin d'abonnement ajoute « tes partages continuent ». Un test garde cet état (`collaborationIsNotYetEnforced`) : il échouera à ce moment, c'est voulu.
- **Fin d'abonnement sans perte.** Les fonctions se referment aussitôt, mais rien de ce qui a été créé ne disparaît : une note verrouillée s'ouvre avec son mot de passe, un dossier intelligent garde ses notes, un partage continue. Testé de bout en bout : une note est verrouillée avec Plus, l'app est relancée sans Plus, la note s'ouvre, son verrou se retire, et en verrouiller une autre ouvre l'écran d'abonnement.
- **Gratuit, toujours** : notes, tâches, rappels, récurrence, dossiers, étiquettes, recherche du texte, **synchronisation iCloud**, **export complet**, pièces jointes, scan, dessin, annotation de PDF, tableaux, liens entre notes, Siri et Raccourcis, transcription, calculs, graphiques. **Choix de ma part, à confirmer :** transcription, calculs et graphiques restent gratuits, car Apple Notes les offre. L'annotation de PDF avancée n'est pas réservée : il n'y a pas de frontière claire entre « simple » et « avancée ». Thèmes, icônes et widgets de Plus ne sont pas faits.
- **Comment c'est fait.**
  - `PlusFeature` et `PlusFeature.enforced` (`MinglezyCore`), `EntitlementProviding.canUse(_:)` : vrai si la fonction n'est pas réservée ou si Plus est actif. **Les droits sont demandés au moment du geste**, pas d'après un état en mémoire : un abonné qui touche un bouton juste après le lancement ne voit jamais l'écran d'abonnement par erreur.
  - `PlusGate` (`MinglezyFeatures/Plus`) : la porte d'un écran. `perform(_:)` fait l'action ou ouvre l'écran d'abonnement, et **refait l'action si l'utilisateur s'abonne** (à la fermeture de l'écran, pour ne pas empiler deux feuilles). `.plusGated(by:services:)` l'accroche à un écran. Posée sur la note (verrou, partage), le dossier (partage), la liste des dossiers, une liste de notes (filtre d'un dossier intelligent) et la recherche.
  - `SearchRepository.search(_:includingMediaText:)` : `false` laisse de côté le texte des images et des PDF, jamais celui des sons. **Le texte continue d'être lu et gardé sans Plus** (D93) : il sert aussitôt à l'abonnement, sans relecture, mais il coûte de la batterie à un utilisateur qui ne s'en sert pas. À décider si l'on préfère ne le lire qu'avec Plus.
  - **Indice dans la recherche.** Sans Plus, quand des notes seraient trouvées par une image ou un PDF, l'écran le dit (« Des notes contiennent ce mot dans une image ou dans un PDF. ») avec un bouton « Les retrouver avec Minglezy Plus ». Sans ces notes, rien n'est dit. Il coûte une deuxième recherche, sans Plus seulement.
  - **Écran d'abonnement** (`PlusSubscriptionView`) : la liste des fonctions vient de `PlusFeature.enforced`, avec un pictogramme, un titre et une phrase chacune, puis la garantie de fin d'abonnement. On ne vend donc jamais ce qui est encore gratuit. Les prix et l'essai restent ceux de D43.
- **Limites et à décider.**
  - **Le verrou n'est visible que dans les versions de développement** (`NoteLockFeature.isVisible`) tant que le jalon 4 de D95 (pièces jointes et tâches des notes verrouillées) n'est pas fait. Dans l'app publiée, on ne peut donc pas encore le tester ni le vendre : **ne pas annoncer le verrou dans la fiche App Store avant ce jalon.** L'écran d'abonnement le cite déjà.
  - **À faire avant la publication (D43)** : créer les deux abonnements dans App Store Connect et remplacer `PlusProducts.groupID`. Sans cela, personne ne peut s'abonner.
  - **Non vérifié :** un vrai achat, un abonnement qui expire sur un iPhone réel, l'état de l'abonnement sans réseau (repli sur les transactions gardées, D44), la collaboration (voir plus haut).
- **Tests.** Cœur (12) : fonctions fermées sans Plus et ouvertes avec, collaboration non réservée puis réservée, fonction non réservée, suivi de l'abonnement, pas de service. Recherche : image et PDF cachés sans Plus, texte de la note et étiquettes toujours cherchés, texte lu gardé pour l'abonnement, sons transcrits toujours cherchés. Interface (7) : l'écran d'abonnement liste les trois fonctions et la garantie, dossier intelligent créé depuis les dossiers et depuis le filtre (écran d'abonnement sans Plus, création avec), verrou puis fin d'abonnement, recherche avec indice et bouton, recherche du texte ordinaire sans indice. Les parcours existants du verrou, du dossier intelligent et de la recherche dans une image tournent avec `-fake-plus`.

### D128. Minglezy Plus pour les tâches : plusieurs rappels, listes intelligentes, blocs de temps

*Demande de Jeff du 8 novembre 2026, après comparaison avec TickTick. Les trois fonctions, le gratuit à 1 rappel, le plafond de 5 et la répartition des blocs de temps sont validés par Jeff, qui a demandé de faire les trois jalons à la suite (« développe l'ensemble des jalons en une fois »). **Tout est fait et testé sur simulateur, rien n'a tourné sur un iPhone réel : à valider par Jeff.** Ce qui est dit de TickTick vient de sources publiques non vérifiées sur l'application (2 rappels gratuits, 5 avec Premium, 9 listes et 99 tâches par liste en gratuit).*

- **Règle (D127).** On réserve une **nouvelle action**, jamais l'accès à ce qui existe. Aucune limite de notes, de tâches ni de dossiers (D5, D83). La récurrence simple reste gratuite (D5, D61) : la récurrence avancée n'est **pas** dans ce lot.
- **Trois nouvelles fonctions `PlusFeature`.** `extraReminders`, `smartTaskFilters`, `timeBlocks`, toutes dans `PlusFeature.enforced`.

| Fonction | Réservé à Plus | Reste libre sans abonnement |
|---|---|---|
| **Rappels multiples** (`extraReminders`) | Ajouter un 2e rappel et jusqu'à **5 par tâche** | **1 rappel par tâche**, comme avant. Les rappels déjà posés continuent de sonner, se modifient et se retirent si l'abonnement s'arrête |
| **Listes intelligentes de tâches** (`smartTaskFilters`) | En créer une, changer ses critères | L'ouvrir et voir ses tâches, la renommer, la supprimer |
| **Blocs de temps** (`timeBlocks`) | Donner à une tâche une **heure de début et une durée**, et poser un rappel « avant » (à l'heure, 10 minutes, 1 heure, 1 jour avant) | **Voir les événements du Calendrier d'Apple** dans l'agenda. Une tâche qui a déjà une heure la garde, la modifie et la retire |

- **Pourquoi 1 rappel gratuit.** C'est ce que fait l'app depuis le début (`reminderAt`) : le gratuit ne change pas. TickTick en offre 2, Minglezy en offre un de moins mais ne limite ni les listes ni les tâches par liste, ce qui est la limite la plus mal vécue chez TickTick.
- **Pourquoi 5 au plus.** C'est le plafond de TickTick Premium. Il protège aussi la limite de **64 notifications locales** d'iOS (D16) : cinq rappels sur chaque tâche l'atteindraient vite. On pourra le relever sans rien casser.
- **Lecture de « 2 ou plus ».** Le gratuit s'arrête à 1 rappel, Plus ouvre de 2 à 5.

**Écarté pour l'instant.**
- **Rappel par lieu** : il demande la permission de localisation « toujours », iOS limite les zones à 20 par iPhone, il pèse sur la confidentialité et ne se vérifie pas bien sur simulateur.
- **Relance (« Reporter de 10 minutes »)** : confort, à décider plus tard, plutôt gratuit.
- **Récurrence avancée** (toutes les 2 semaines, jours choisis, fin de série) : touche à D5, à décider à part.
- **Minuteur de concentration, habitudes, statistiques** : demandent un historique et des données qui n'existent pas.

**Jalon 1 : plusieurs rappels (`extraReminders`).**
- **Données.** `TaskItem.extraReminders` (liste de dates, quatre au plus) : migration `v17-rappels-supplementaires`, colonne JSON `extraReminders`, vide par défaut. Le premier rappel garde `reminderAt`, donc les anciennes versions de l'app et l'export le lisent toujours. `TaskItem.reminders` rend les deux ensemble, `maximumReminders` vaut 5 et `freeReminders` 1.
- **Synchronisation.** Champ `extraReminders` (texte, liste JSON de millisecondes) dans `SyncCodec` et `CloudKitMapping`, fusion champ par champ comme les autres. **C'est un champ personnel** : comme `reminderAt`, il ne va jamais chez le propriétaire d'une tâche partagée (`SyncStore.personalFields`). **Avant TestFlight, comme pour `recurrence` (D61) et `blocksPacked` (D52), les champs `extraReminders` (texte), `startMinute` et `durationMinutes` (entiers) doivent exister sur le type `Task` du schéma CloudKit en Development, puis être déployés en Production.** Synchronise une fois une tâche qui les a, ou ajoute-les à la main dans la console.
- **Notifications.** `ReminderPlan.fireDates` rend toutes les dates à venir, triées et sans doublon. Le premier rappel garde l'identifiant de la tâche (une notification déjà programmée est remplacée, pas doublée), les autres sont `identifiant#1` à `#4`. Programmer une tâche retire les cinq identifiants avant d'ajouter les nouveaux, donc un rappel supprimé ne sonne plus.
- **La limite des 64 notifications d'iOS (D16) est traitée.** `ReminderScheduling.refreshAll` remplace, **à chaque lancement** (`RootView`, via `TaskRepository.refreshReminders`), toutes les notifications de tâches par les 64 plus proches (`ReminderPlan.entries`). Les rappels des tâches terminées, supprimées ou passés n'y entrent pas. **Limite :** entre deux lancements, un rappel perdu parce qu'iOS était plein ne revient pas avant le lancement suivant.
- **Récurrence (D61), calendrier (D109) et dépôt sur un jour (D102).** Tous les rappels avancent du même nombre de périodes ou de jours, à la même heure.
- **Écran de la tâche.** `TaskRemindersSection` : le rappel, puis chaque rappel en plus avec un bouton pour le retirer, puis « Ajouter un rappel » (jusqu'à cinq). Ce bouton passe par `PlusGate` : sans abonnement, il ouvre l'écran d'abonnement et ajoute le rappel si l'utilisateur s'abonne. Une pastille « Plus » l'accompagne sans abonnement. **Couper « Rappel » coupe tous les rappels de la tâche**, pas seulement le premier. Des rappels en plus sans premier rappel (deux appareils qui se sont croisés) sont repris : le premier de la liste prend la tête.
- **Export.** « rappels en plus » dans `Taches.md`, colonne `rappels_en_plus` dans `Taches.csv`.

**Jalon 2 : listes intelligentes de tâches (`smartTaskFilters`).**
- **Pourquoi une table à part.** Réutiliser `smartFolder` avec un genre aurait fait lire à une ancienne version de l'app un critère de tâches comme un filtre de notes vide, donc « toutes les notes » sous un nom trompeur. `SmartTaskList` a sa table (`v19-listes-intelligentes-de-taches`), son type de synchronisation (`SyncKind.smartTaskList`, enregistrement CloudKit `SmartTaskList`, nom et critères chiffrés de bout en bout) et sa purge de la corbeille. Une ancienne version ignore ce type d'enregistrement. **Avant TestFlight, le type `SmartTaskList` (`name`, `rules`, `sortOrder`, dates) doit être créé dans le schéma CloudKit en Development puis déployé en Production**, comme `SmartFolder`.
- **Critères (`TaskFilter`).** L'état (ouvertes par défaut, terminées ou toutes), les priorités (plusieurs, « aucune » comprise), l'échéance (en retard, aujourd'hui, les sept jours qui viennent, sans date), le dossier avec ses sous-dossiers, les favorites, avec un rappel, avec une heure, qui se répètent. Ils se cumulent. Un champ absent ou inconnu vaut « pas de critère ». Un dossier supprimé ne garde aucune tâche. Les résultats suivent l'ordre d'une liste de tâches (D101), les terminées après, la plus récente d'abord.
- **Où.** Menu « … » de l'onglet Tâches : les listes existantes, puis « Nouvelle liste intelligente ». Une liste s'ouvre dans `SmartTaskListView`, avec un menu pour modifier les critères, la renommer et la supprimer. **Créer une liste et changer ses critères passe par `PlusGate`. L'ouvrir, la renommer et la supprimer restent libres**, et sa suppression ne touche aucune tâche. Une liste supprimée sur un autre appareil ferme l'écran.
- **Choix de ma part, à confirmer.** Une liste sans aucun critère ne s'enregistre pas (elle montrerait toutes les tâches ouvertes). Pas de compteur de tâches sur les listes dans le menu.

**Jalon 3 : blocs de temps (`timeBlocks`) et Calendrier d'Apple.**
- **Données.** `startMinute` (minutes depuis minuit **le jour de l'échéance**) et `durationMinutes` : migration `v18-blocs-de-temps`, deux entiers facultatifs. Comptée ainsi, l'heure suit l'échéance quand la tâche change de jour ou revient (D61) sans rien recalculer. Sans échéance, elle n'a pas de sens : l'écran la retire avec l'échéance. Synchronisation et export (`à 14:30 pendant 90 min`, colonnes `heure` et `duree_minutes`) comme les autres champs.
- **Écran de la tâche.** Sous l'échéance (`TaskTimeBlockSection`) : l'interrupteur « Heure », le début (9 h au départ), la durée (une heure au départ, de 15 minutes à 4 heures) et « Ajouter un rappel avant » (à l'heure, 10 minutes, 1 heure ou 1 jour avant). **Activer l'heure passe par `PlusGate`. Une tâche qui a déjà une heure la modifie et la retire sans abonnement.** Un rappel « avant » est posé à l'instant du clic : c'est une date ordinaire, **il ne suit pas** l'heure de la tâche si on la change ensuite. Un rappel déjà passé n'est pas proposé. Le plafond de cinq rappels s'applique. Il passe aussi par `PlusGate` (`timeBlocks`).
- **Liste et calendrier.** La ligne d'une tâche montre son heure (« 9:00 à 10:30 »), et un même jour les tâches avec une heure passent d'abord, dans l'ordre de l'heure, avant la priorité (`TaskGrouping`). Un rappel est signalé quand la tâche en a au moins un.
- **Calendrier d'Apple, en lecture seule et libre.** `CalendarEventsProviding` (`SystemCalendarEvents`, EventKit) rend les événements d'un jour, ceux de la journée entière d'abord. L'agenda des tâches ajoute une section « Calendrier » au jour touché. **L'accès n'est jamais demandé au lancement :** tant qu'il n'a pas été donné, la section propose « Afficher mes événements » ; refusé, elle disparaît. Minglezy ne demande que la lecture complète (`NSCalendarsFullAccessUsageDescription`, ajoutée à `project.yml` et à `Info.plist`) et n'écrit jamais dans le Calendrier. **Choix laissé ouvert dans ce plan :** écrire les blocs dans le Calendrier d'Apple n'est pas fait, car il demanderait une permission d'écriture et une synchronisation dans les deux sens.
- **Pas fait.** Une vue en frise horaire du jour, un événement qui recouvre plusieurs jours (il n'apparaît qu'avec son heure de début), et le rafraîchissement des événements quand le Calendrier change pendant que l'écran est ouvert (ils se relisent en changeant de jour).

**Abonnement.** L'écran d'abonnement annonce les trois fonctions (« Plusieurs rappels par tâche », « Listes de tâches intelligentes », « Blocs de temps ») et la garantie de fin d'abonnement ajoute « tes listes intelligents restent là, tes rappels sonnent encore ». `collaboration` reste la seule fonction non réservée.

**Tests.** Cœur : plafond et gratuit à un rappel, dates de notifications (à venir, triées, sans doublon, rien pour une tâche terminée), identifiants, limite des 64 gardant les plus proches, enregistrement et relecture, récurrence, calendrier et dépôt sur un jour, fusion avec un changement venu d'ailleurs, reprogrammation au lancement, texte de synchronisation, export, heure et durée (début, fin, tri, récurrence, dépôt), décalage des rappels « avant », critères de `TaskFilter` un par un et cumulés, JSON tolérant, dépôt, observation et purge des listes, Calendrier fixé à la main (accès demandé, refusé). Écran de la tâche : ajout, plafond, retrait, rappels orphelins, heure et durée, rappel « avant » (premier rappel, suivant, passé, plafond). Synchronisation : aller-retour CloudKit des champs et des listes, champ personnel, passage d'un appareil à l'autre. Abonnement : les trois fonctions sont réservées, fermées sans Plus, ouvertes avec. Interface (`TasksPlusTests`, `-fake-plus`, `-fake-plus-off`, `-fake-calendar`) : un deuxième rappel ouvre l'écran d'abonnement ou s'ajoute et se retire, une liste intelligente demande Plus puis ne montre que les tâches qui conviennent, l'heure demande Plus puis propose début, durée et rappel avant, les événements du Calendrier n'apparaissent qu'après la demande et sans Plus.

**Limites et à décider plus tard.**
- **Non vérifié :** rien de ce lot n'a tourné sur un iPhone réel. Les notifications se programment sur simulateur, mais leur fiabilité app fermée longtemps et l'ordre des 64 ne se vérifient pas ici. Le Calendrier d'Apple du simulateur est vide : les événements ne se voient qu'avec `-fake-calendar`.
- **À faire avant la publication (D43)** : créer les abonnements dans App Store Connect (inchangé).
- **Après la fin de l'abonnement :** une tâche qui a trois rappels en garde trois, mais on ne peut plus en ajouter, et retirer un rappel ne permet pas d'en remettre un deuxième.
- **Les textes** sont écrits au tutoiement (D6). Les catalogues `Localizable.xcstrings` se complètent des nouvelles clés au prochain build dans Xcode.

### D129. Le verrou fini, et quatre fonctions de notes dans Plus : calculs, graphiques, transcription, historique des versions

*Demande de Jeff du 9 novembre 2026 : finir le verrou pour le rendre payant, réserver graphiques, transcription et calculs, et un historique des versions des notes partagées pour Plus seulement. Choix de Jeff le même jour : chiffrer tous les fichiers, une phrase discrète pour les calculs, l'historique gardé sur chaque iPhone, les trois jalons à la suite. **Tout est fait et testé sur simulateur, rien n'a tourné sur un iPhone réel ni contre le vrai CloudKit : à valider par Jeff.***

**Jalon 1 : le verrou est fini (jalon 4 de D95) et montré à tous.**
- **Les fichiers d'une note verrouillée sont chiffrés** (`AttachmentCipher`) : photos, scans, dessins, PDF, sons, vidéos et autres fichiers. AES-GCM avec **la clé de la note** (celle du trousseau, D97), **par morceaux d'1 Mo** : une vidéo de plusieurs centaines de Mo se chiffre sans jamais tenir en mémoire. Un en-tête de 17 octets (`MZLA`, version, empreinte de la clé, taille des morceaux), puis chaque morceau lié à l'en-tête, à son rang et au fait d'être le dernier : un morceau déplacé, retiré ou ajouté fait échouer la lecture. L'empreinte (8 octets d'un SHA-256 de la clé) choisit la bonne clé sans essayer de déchiffrer.
- **Quand.** Un fichier ajouté à une note verrouillée ouverte est chiffré **avant** d'arriver dans le magasin (`sealedWith:` sur `addImage`, `addAttachment`, `addDrawing`, `updateDrawing`, `AttachmentStore.write` et `adopt`) : il n'est jamais sur le disque en clair. Verrouiller une note chiffre au premier enregistrement **tous** ses fichiers (`NoteRepository.protectAttachments`), y compris ceux d'un bloc retiré (on peut annuler) ou à la corbeille, et leur date change pour qu'ils repartent chiffrés vers iCloud. Le modèle de l'éditeur le refait après chaque enregistrement d'une note verrouillée, ce qui rattrape un fichier oublié. Retirer le verrou les remet en clair (`releaseAttachments`). Un dessin repris ou un PDF annoté reste chiffré avec la même clé, et sans clé ouverte rien n'est écrit en clair (l'écriture échoue).
- **Lire.** Le magasin reçoit les clés ouvertes du service du mot de passe (`NoteLockService` → `AttachmentStore.setOpenKeys`). `data(for:)` déchiffre en mémoire, `readableURL(for:)` donne une **copie déchiffrée** dans un dossier temporaire (`tmp/Ouvertes`, un dossier par magasin), faite au premier besoin pour Quick Look, la lecture d'un son ou d'une vidéo, l'aperçu d'un PDF et l'export d'une note. **Ces copies sont effacées dès que les notes se verrouillent** (quitter la note, passer en arrière-plan, « Verrouiller maintenant ») et à chaque lancement, et les aperçus gardés en mémoire sont oubliés. `fileURL(for:)` reste le fichier tel qu'il est rangé, pour la synchronisation.
- **iCloud.** Le fichier voyage chiffré dans le même `CKAsset`, sans champ nouveau dans le schéma. Un autre appareil le reçoit chiffré et l'ouvre avec le mot de passe. **La version en clair envoyée avant le verrou est remplacée** sur le serveur par la version chiffrée. Non vérifié : combien de temps CloudKit garde l'ancien fichier avant de l'effacer.
- **Texte lu dans les images (D93) et transcriptions (D123).** Effacés au verrouillage, et sur un appareil qui reçoit d'ailleurs une note verrouillée (au passage suivant d'`AttachmentTextIndexer`, qui se relance quand une note se verrouille). Le lecteur ne lit plus les fichiers d'une note verrouillée ni un fichier chiffré. **Une transcription est perdue en verrouillant la note** : l'insérer dans la note avant, si on veut la garder. Retirer le verrou relit les images et les PDF, pas les sons.
- **Effacement sûr de la base** : `PRAGMA secure_delete = ON` à l'ouverture. Ce qui est effacé (le texte d'une note qu'on verrouille, son texte lu) est écrasé de zéros au lieu de rester dans les pages libérées du fichier. **Limite :** le journal de la base (WAL) peut garder une ancienne page jusqu'à son prochain point de contrôle.
- **Le trombone revient dans une note verrouillée**, puisque ce qu'on y ajoute est chiffré. La transcription reste absente de ces notes, comme le reste de D96 (dupliquer, transformer en tâche).
- **Le bouton est montré à tous** : `NoteLockFeature` est supprimé. Verrouiller une nouvelle note demande toujours Plus (D127). **La fiche App Store peut maintenant annoncer le verrou** (D127 le déconseillait avant ce jalon).
- **Ce qui reste lisible sans le mot de passe** : le titre (D94), et dans la table `attachment` le nombre de pièces jointes, leur type, leur taille et les dimensions des images. Leur contenu et leur nom (dans les blocs) sont chiffrés.
- **Limites.** Un doublon ou une copie en conflit d'une note verrouillée garde toujours les fichiers de l'original (D96, inchangé). Deux appareils qui se croisent (l'un ajoute un fichier en clair pendant que l'autre verrouille la note) : le fichier n'est chiffré qu'au prochain enregistrement de la note ouverte avec le mot de passe. Un détecteur de fichier chiffré par son en-tête : un fichier ordinaire qui commencerait par les mêmes cinq octets passerait pour chiffré (très improbable).
- **Non vérifié.** Le temps de chiffrement d'une grosse vidéo sur un iPhone, la lecture d'une vidéo depuis sa copie déchiffrée sur un appareil, le remplacement du fichier par le vrai CloudKit.

**Jalon 2 : calculs, graphiques et transcription réservés** (remplace le « choix de ma part » de D127, qui les laissait gratuits). Même règle : on réserve une **nouvelle action**, jamais l'accès à ce qui existe.

| Fonction | Réservé à Plus | Reste libre sans abonnement |
|---|---|---|
| **Calculs** (`calculations`) | Écrire le résultat d'un nouveau « = » ou d'une nouvelle équation « ? » | Les résultats déjà écrits se recalculent quand les nombres changent, s'exportent et se cherchent |
| **Graphiques** (`graphs`) | Créer un graphique, changer sa fonction | Voir la carte, la supprimer, l'export Markdown et PDF, la recherche par sa fonction |
| **Transcription** (`transcription`) | « Transcrire », « Transcrire de nouveau », « Transcrire ensuite » | Ouvrir la feuille, lire, copier, insérer dans la note, effacer, et la recherche « Dans un enregistrement » |

- **Calculs, choix de Jeff : une phrase discrète.** Sans Plus, le signe reste ce qu'on a tapé et une phrase apparaît sous le titre, une fois par ouverture de la note : « Les calculs font partie de Minglezy Plus. », avec « Voir Minglezy Plus » et une croix pour la masquer. La frappe n'est jamais coupée. Après un abonnement, le calcul de la ligne du curseur s'écrit sans retaper le signe. Les droits sont relus au moment du refus : juste après le lancement, un abonné ne voit pas la phrase. Un texte qui n'est pas un calcul (« Rendez-vous = ») ne la montre pas. Code : `EditorController.allowsNewCalculations`, `onCalculationBlocked`, `completeCalculationAtCaret()`, `NoteEditorContent+Plus`.
- **Graphiques.** « Graphique » dans le trombone et le toucher sur une carte passent par `PlusGate`. **Choix de ma part, confirmé par Jeff le 9 novembre 2026 :** changer la fonction d'un graphique existant demande Plus, comme changer les critères d'un dossier intelligent.
- **Transcription.** La porte est dans la feuille (`TranscriptSheet`), avec une pastille « Plus » à côté de « Transcrire » sans abonnement. « Transcrire ensuite » ouvre la feuille sur l'écran d'abonnement à la place, et la transcription démarre si l'utilisateur s'abonne.
- **Écran d'abonnement** : quatre lignes de plus (« Calcule dans tes notes », « Graphiques », « Transcris tes enregistrements », « Historique des notes partagées »). La garantie est réécrite en trois phrases et dit que les calculs, les graphiques et les transcriptions restent là.
- **Toujours gratuits** : tout le reste de la liste de D127. La collaboration reste la seule fonction pas encore réservée.

**Jalon 3 : historique des versions d'une note partagée (`noteVersions`).**
- **Choix de Jeff : gardé sur chaque iPhone**, comme l'activité (D117). Table locale `noteVersion` (migration `v20-versions-des-notes`) : jamais synchronisée ni exportée, aucun changement du schéma CloudKit. Une note effacée pour de bon emporte ses versions (déclencheur).
- **Quand une version est gardée** (`NoteVersions.record`). À chaque enregistrement d'une note partagée par l'utilisateur (`NoteRepository.save` et `saveEdited`) et à chaque modification reçue (`SyncStore.recordVersion`), avec qui l'a écrite (`modifiedBy`, D117) et son nom à ce moment-là, pour qu'il reste lisible si la personne quitte le partage. Une modification faite sur un autre de ses propres appareils est « Toi ». Les notes d'un dossier partagé ont leur historique aussi, les tâches non. Une note à soi n'en garde aucun.
- **Une version par séance.** Les changements d'une même personne à moins de dix minutes d'écart forment une seule version, celle de la fin de la séance. Le premier changement vu ici garde aussi ce qu'il y avait avant (« Version de départ »). **Cinquante versions au plus par note**, les plus anciennes s'effacent. Un contenu identique, vide ou chiffré n'est pas gardé.
- **Gardées même sans Plus** (confirmé par Jeff le 9 novembre 2026), comme le texte des images (D127) : elles servent dès l'abonnement. Seule leur consultation est réservée.
- **L'écran.** Menu « … » d'une note partagée, « Historique des versions », par `PlusGate`. La liste montre qui (« Toi », le nom, « Version de départ »), quand, et le début du texte, la plus récente marquée « Actuelle ». Une version s'ouvre avec son titre et son texte (sélectionnable), et « Remettre cette version » après une confirmation. **Remettre est une modification comme une autre** : la note change pour toutes les personnes du partage, devient une version à son tour, et ce qu'elle contenait juste avant reste dans l'historique. En lecture seule, on lit les versions sans pouvoir les remettre.
- **Choix de ma part, confirmé par Jeff le 9 novembre 2026 :** c'est la personne qui ouvre l'historique qui a besoin de Plus, sur son iPhone. Une personne invitée abonnée voit l'historique de ce que son iPhone a vu, un propriétaire abonné ne l'ouvre pas pour ses invités.
- **Limites.** Une version se lit en texte seul (accepté par Jeff le 9 novembre 2026), sans mise en forme, images ni pièces jointes : elle les retrouve en la remettant, si leurs fichiers sont encore là. Pas de comparaison entre deux versions. L'historique commence au partage sur cet appareil : un iPhone qui reçoit la note plus tard n'a pas ce qui précède. Il pèse jusqu'à cinquante copies du texte par note partagée. Restaurer vide l'historique d'annulation de l'éditeur, comme une modification reçue (D116).
- **Non vérifié** avec deux vrais comptes iCloud, comme tout D113.

**Tests.** Cœur : chiffrement des fichiers (aller-retour sur 0 à 100 octets en morceaux de 16, en mémoire et sur disque, mauvaise clé, morceau retiré, morceaux échangés, empreinte), magasin (écrit chiffré, lu seulement avec la clé, copie lisible effacée au verrouillage, fichier en clair, chiffrer puis remettre en clair, adoption chiffrée sans copie en clair, réécriture et PDF annoté qui restent chiffrés, refus sans clé), note verrouillée (tous ses fichiers chiffrés et renvoyés, texte effacé, retrait du verrou, autres notes intactes, lecteur de texte qui les laisse et efface ce qu'il avait, clés données et reprises par le service, ajout chiffré, export déchiffré), historique (version de départ, séances, contenus écartés, cinquante au plus, enregistrement d'une note partagée et pas d'une note à soi, purge), fonctions Plus. Éditeur : verrouiller chiffre et retirer remet en clair, fichier ajouté à une note verrouillée, calcul refusé sans Plus puis écrit après l'abonnement, résultats existants recalculés, remettre une version. Synchronisation : un PDF part en clair puis chiffré après le verrou, l'autre appareil le reçoit chiffré et l'ouvre avec le mot de passe ; chez Alice la modification de Bob est une version à son nom, chez Bob elle est à lui. Interface (`PlusTests`) : l'écran d'abonnement annonce les quatre fonctions, calcul sans Plus (signe gardé, phrase, bouton vers l'abonnement), graphique et transcription qui demandent Plus, historique qui demande Plus, historique qui liste et remet une version. Les parcours existants du calcul, du graphique et de la transcription tournent avec `-fake-plus`.

**À faire avant la publication** : rien de nouveau dans le schéma CloudKit. Les abonnements d'App Store Connect restent à créer (D43).

## Revue « une app qu'on croirait faite par Apple »

*Audit du 9 novembre 2026 demandé par Jeff : cohérence et ergonomie, pour que Minglezy soit perçue comme une app conçue par Apple. Captures en clair, en sombre, en très grand texte et sur iPad, audit d'accessibilité complet et lecture de l'arbre VoiceOver. Jeff a validé tout le rapport le 9 novembre 2026, l'iPad passant à la v2.*

### D130. iPhone seul pour la v1, l'iPad dans la v2

- **Constat.** Le brief (section 4) dit « iPhone uniquement », mais xcodegen mettait iPhone **et** iPad sur la cible de l'app : l'app compilée déclarait `UIDeviceFamily [1, 2]`. Sur iPad, les listes s'étiraient sur tout l'écran, sans barre latérale, et l'App Store aurait demandé des captures iPad.
- **Décision de Jeff :** l'iPad aura sa vraie mise en page dans la v2. D'ici là, la cible est réglée sur l'iPhone seul : `TARGETED_DEVICE_FAMILY: "1"` dans les réglages de la cible de `project.yml`, et la même valeur dans `Minglezy.xcodeproj` (modifié à la main, sans `xcodegen generate`, pour garder `DEVELOPMENT_TEAM`).
- **Pour la v2 :** `TabView` en `.sidebarAdaptable`, `NavigationSplitView` pour Dossiers et Notes, largeur de lecture dans l'éditeur, captures iPad 13 pouces.

### D131. Créer sans bouton flottant (remplace D13, une partie de D18 et de D24, et le bouton flottant de la section 10 du brief)

- **Le bouton rond flottant disparaît.** C'est un motif d'Android (Material Design) qu'aucune app d'Apple n'utilise, et il couvrait des lignes de liste. Chaque écran racine a son bouton dans la barre du haut, à droite : **Notes** le crayon `square.and.pencil` (« Nouvelle note »), **Tâches** `plus` (« Nouvelle tâche »), **Dossiers** `folder.badge.plus` (« Nouveau dossier »). L'appui long sur les deux premiers propose toujours Note ou Tâche (D18). Un dossier garde son « + » (D24). **Exception assumée au principe « navigation au pouce » du brief**, choisie par Jeff pour coller aux apps d'Apple.
- **Une note neuve s'ouvre dans la pile**, comme une note existante, avec le bouton de retour et le clavier ouvert (`NoteOpening`, `noteOpening(_:services:)`). Le sélecteur de couleurs du menu « Aa » est donc présenté depuis la racine de la fenêtre (`CustomColorPicker`). L'écran plein écran avec « Terminé » (`NewNoteScreen`) est supprimé. La première note après la bienvenue, un lien `minglezy://note/…` et un document reçu passent par `NoteOpener` et l'onglet Notes, au lieu d'une feuille.
- **Une tâche ou un dossier neufs s'ouvrent en feuille avec « Annuler » et « Ajouter » (ou « Créer »)**, comme dans Rappels et Notes. Rien n'est écrit en base avant « Ajouter » : `TaskEditorModel` et `SpaceEditorModel` attendent (`defersSaving`). « Annuler » sur une tâche commencée demande confirmation (« Ne pas l'ajouter »), et la feuille ne se ferme pas d'un geste tant qu'elle a un titre. Une tâche ou un dossier existants s'enregistrent toujours tout seuls et se ferment par la coche.
- **Le bandeau de suggestion** se pose en bas de l'écran racine de chaque onglet (`suggestionBanner`), au-dessus de la barre d'onglets, à la place qu'il avait au-dessus du bouton flottant.
- **Tests.** Le test qui gardait le bouton « en bas à droite » vérifie maintenant qu'il est **en haut à droite**. Les tests quittent une note par le bouton de retour (`leaveNote()`).

### D132. Des barres du haut à deux boutons (remplace la partie « réglages » de D71, et l'emplacement des choix de D103, D105 et D106)

- **Deux boutons au plus** à droite de chaque onglet, comme dans Notes : le menu « … » et le bouton de création, séparés par un `ToolbarSpacer`.
- **Les réglages** sont la dernière ligne du menu « … » de Notes, Tâches et Dossiers (`SettingsMenuButton`, identifiant `settings.open`). L'onglet Recherche n'a plus d'engrenage.
- **Notes.** « Filtrer » entre dans le menu « … », avec « Trier par » en sous-menu qui montre le choix en cours. La bande « n notes · Effacer » reste sous le titre quand un filtre est posé.
- **Tâches.** Liste ou calendrier se choisit dans le menu (« Afficher en »). Les choix d'affichage quittent les réglages pour un sous-menu « Présentation » du même menu (`TasksDisplayMenu`) : lignes compactes ou confortables, et, dans le calendrier, le style (Mois, Semaine puis mois) et le contenu des jours (« Titres dans les jours », « Points dans les jours »). C'est là qu'on regarde les tâches, comme « Afficher en galerie » dans Notes.
- **Dossiers.** Dans l'ordre de Notes : les dossiers épinglés, les dossiers, puis **« Suppressions récentes »** en dernière ligne (le nom qu'Apple emploie en français, à la place de « Supprimées récemment »), les dossiers intelligents, et les étiquettes en bas. La corbeille quitte la barre du haut.
- **Réglages.** Dans l'ordre : iCloud, la suppression des données iCloud, les notes verrouillées, l'export, Minglezy Plus. Chaque explication tient en une phrase.
- **Symboles iOS 26.** `ellipsis` et `line.3.horizontal.decrease` remplacent `ellipsis.circle` et `line.3.horizontal.decrease.circle` : un bouton de verre est déjà rond.

### D133. Les boutons du système, et une seule façon de choisir

- **Fermer et valider.** Les feuilles qui se ferment simplement (Réglages, Activité, Tâches de la note, Historique des versions, Transcription, choix d'une note ou d'un dossier) ont la croix du système, `Button(role: .close)`. Les écrans qui valident (filtre, dessin, graphique modifié, tâche ou dossier existants) ont la coche, `Button(role: .confirm)`. Le PDF annoté garde le « Terminé » du système (`UIBarButtonItem(systemItem: .done)`). Il n'y a plus de « Terminé », « OK » ou « Fermer » écrits à la main dans les barres, seulement dans les alertes.
- **Choisir plusieurs éléments** se fait partout de la même façon (`SelectionToolbar`) : « Tout sélectionner » à gauche, la coche à droite, les actions dans la barre du bas. Les notes y gagnent « Ranger dans » et « Épingler » à côté de « Supprimer » (identifiants `notes.selection.move`, `.pin`, `.delete`), à la place de leur menu « Actions » en haut à gauche.
- **Pas fait :** la corbeille garde sa propre sélection (restaurer ou supprimer pour de bon).

### D134. L'éditeur de note

- **Le titre est le plus grand texte de la note** (`.largeTitle` en gras), au-dessus des titres du contenu, et passe à la ligne au lieu d'être coupé. Retour passe au contenu.
- **Sous le titre, une ligne discrète** au lieu des pastilles : le dossier, le partage et les tâches de la note, seulement quand il y a quelque chose à dire. Une note sans dossier n'affiche rien, « Ranger dans » reste dans le menu « … ».
- **Annuler et rétablir** sont en haut de l'écran pendant la saisie (`EditorController.canUndo`, `canRedo`, `isEditing`), comme dans Notes. « Rétablir », qui manquait, existe enfin. Ils quittent la barre du clavier.
- **Le menu « Aa »** se lit de haut en bas comme le panneau de Notes, « Titre » en tête : il s'ouvre vers le haut, et iOS y montre le premier élément en bas, donc ses éléments lui sont donnés à l'envers.
- **Pas fait, à décider :** que la première ligne du texte devienne le titre, comme dans Notes. Cela touche au modèle de données (le titre est un champ à part).

### D135. Les lignes de notes et de tâches (remplace les drapeaux de priorité de D100 et l'étoile des tâches favorites de D64)

- **Notes.** Le titre, puis l'heure (aujourd'hui), « Hier », le jour de la semaine (sept derniers jours) ou la date courte, suivie du début du texte sur la même ligne (`NoteDateText`). Plus de « il y a 2 secondes ». Pas de chevron, comme dans Notes. L'épingle n'est plus répétée dans la section « Épinglées ». VoiceOver lit le titre, l'état, la date en entier et les premiers mots, pas tout l'aperçu.
- **Tâches signalées.** L'étoile jaune « Favori » devient le drapeau orange **« Signalée »** de Rappels : dans la ligne, le balayage (« Signaler », « Retirer le signalement »), l'éditeur et le filtre des listes intelligentes (« Signalées »). Le champ reste `isFavorite` dans la base et l'export.
- **Priorité.** Les drapeaux colorés laissent la place aux points d'exclamation de Rappels devant le titre, couleur d'accent : « ! » basse, « !! » moyenne, « !!! » haute. Dans l'éditeur, la priorité a sa propre ligne, avec son nom et un menu, à côté de « Signalée », au lieu d'un contrôle segmenté sans libellé dans le groupe Échéance.
- **VoiceOver.** La ligne de tâche dit le titre d'abord, puis l'échéance en toutes lettres (« jeudi 12 novembre »), la priorité par son nom et les indicateurs. La case dit **quelle** tâche elle termine (« Terminer « Payer la facture » »), après la tâche. Identifiants de test : `task.complete` et `task.reopen`.
- **Liste des tâches.** « Ajouter une tâche » est la dernière ligne de la liste, comme « Nouveau rappel », et le grand vide sous le filtre est réduit (`listSectionSpacing(.compact)`).

### D136. Recherche : l'essai du champ sur la barre d'onglets est abandonné

- **Essayé :** poser `.searchable` sur la `TabView`, pour que le champ se place en bas comme iOS 26 le propose avec l'onglet `.search`. **Défait :** le champ apparaissait aussi en haut des onglets Tâches et Dossiers, et restait en haut dans Recherche. L'onglet Recherche reste comme avant (D27). À revoir sur un vrai iPhone.

### D137. Accessibilité et bienvenue (remplace la minuterie de D35)

- **Calendrier et Dynamic Type.** Les titres des tâches dans les jours suivent la taille du texte (`.caption2`) au lieu d'une taille fixe de 10 points, jusqu'à la limite de la case. Les initiales des jours ont la même limite que les numéros, et le mois s'arrête à `accessibility1` au lieu de se couper en « novemb… ».
- **Réduire les animations.** Le mois s'ouvre et se replie sans glisser, les écrans de bienvenue et le bandeau de suggestion apparaissent en fondu.
- **Bienvenue.** Comme l'accueil des apps d'Apple : le titre, trois atouts avec leur symbole (« Écris tout de suite », « Range sans effort », « Retrouve tout »), et « Commencer » en bas sur un fond plein. Le contenu défile aux plus grandes tailles au lieu de se couper. Le choix du modèle devient une liste groupée du système : le verre est réservé aux commandes qui flottent sur le contenu.
- **La suggestion reste** jusqu'à ce qu'on l'accepte ou la ferme. La disparition au bout de douze secondes est retirée : une action limitée dans le temps gêne qui lit lentement ou avec VoiceOver. Sa date suit la langue de l'iPhone au lieu d'être forcée en français.
- **Accent en mode sombre, non changé.** Le texte blanc sur l'accent sombre est à 3,2 pour 1. C'est assez pour les boutons en gras (le seuil des grands textes est de 3 pour 1), comme le bleu système d'Apple. Foncer l'accent pour atteindre 4,5 ferait tomber le texte coloré sur les cellules sombres (liens, étiquettes) de 5,4 à 3,7 pour 1. Seule la petite ligne de prix du bouton d'abonnement, dessinée par StoreKit, reste sous 4,5.

### D138. Minglezy Plus

- **Le texte de l'écran d'abonnement** : « Minglezy Plus ajoute des fonctions avancées. Tes notes, tes tâches, la synchronisation iCloud et l'export restent gratuits, pour toujours. » (au lieu de « Plus ajoute des fonctions en plus. Tout le reste reste gratuit… »).
- **Le symbole** `plus.circle.fill` remplace `sparkles`, que iOS associe à Apple Intelligence : Plus n'est pas une fonction d'IA.
- **Toutes les actions réservées le disent de la même façon** dans les menus, avec le sous-titre « Avec Minglezy Plus » tant qu'on n'est pas abonné (`PlusGate.menuLabel`) : verrouiller une note, historique des versions, graphique, nouveau dossier intelligent, nouvelle liste intelligente. Les pastilles « Plus » des feuilles (rappels en plus, heure, transcription) restent.

### D139. Les dessins suivent le mode sombre (remplace le papier blanc de D86 et D89)

- **Dans la note**, un dessin suit le mode clair ou sombre, comme dans Notes. La carte reçoit une image à deux versions (`DrawingRenderer.adaptiveImage`, un `UIImageAsset`) : papier blanc en clair, fond noir et encre inversée en sombre, et elle change d'elle-même avec le mode. La toile de dessin n'est plus forcée en clair. Le contour de la carte reste.
- **L'export** (Markdown, PDF, image) garde le papier blanc, quel que soit le mode : `DrawingRenderer.image` reste en clair par défaut.
- **Non vérifié** sur un vrai iPhone avec Apple Pencil : les couleurs d'encre autres que le noir, que PencilKit adapte lui-même.

**Tests des D130 à D139.** Les tests d'interface sont mis à jour : création en haut à droite, note quittée par le retour, menus « … » (`openSettings()`, `openNoteFilter()`, `showTasks(asCalendar:)`, `chooseTaskPresentation(_:)`), sélection des notes en bas, priorité par menu, cases `task.complete` et `task.reopen`, carte de graphique lue par son libellé. Un test du cœur vérifie le papier sombre et le papier blanc de l'export. **Résultat le 9 novembre 2026** : 881 tests du package passent. Deux tests d'interface échouaient déjà avant la revue, sur la même version du simulateur (iOS 27) : `testFactorySettingsStartWithTheCalendarInMonthTitlesAndCompactRows` (avec `-factory-settings`, l'onglet Tâches s'ouvre en liste) et `AccessibilityTests.testEmptyNotes` (contraste de « Tout commence ici », dessiné par le système). Ils restent à examiner à part.

## Langues

### D140. Quinze langues, l'anglais américain en repli (jalon L1)

*Fait le 10 novembre 2026, à valider par Jeff.* Le chantier se fait en quatre jalons avec ta validation entre chacun. **L1** pose les fondations et ajoute l'anglais. **L2** traduit l'allemand, l'espagnol, l'espagnol d'Amérique latine, l'italien, le portugais du Brésil, le portugais du Portugal et le russe. **L3** traduit le japonais, le coréen, le chinois simplifié, le chinois traditionnel et l'hindi. **L4** contrôle l'affichage dans chaque langue.

- **Le choix de la langue revient à iOS.** L'app prend la première langue de l'iPhone, dans l'ordre de ses réglages, qui est traduite. Une variante régionale prend la traduction la plus proche : le Mexique et l'Argentine prennent l'espagnol d'Amérique latine, l'Australie et l'Inde l'anglais britannique, Taïwan et Hong Kong le chinois traditionnel, l'Angola le portugais du Portugal. L'ukrainien et le suédois tombent sur l'anglais. Il n'y a pas de réglage de langue dans l'app, comme dans les apps d'Apple : on le change pour Minglezy dans les réglages de l'iPhone. Les tests vérifient ce comportement avec l'algorithme du système (`Bundle.preferredLocalizations`).
- **L'anglais américain est la langue de développement** de l'app (`developmentLanguage`, `CFBundleDevelopmentRegion`) et des modules (`defaultLocalization` du package). Xcode refuse une langue source de catalogue différente de la langue de développement : les 7 catalogues ont donc l'anglais comme langue source. **Leurs clés restent les textes français écrits dans le code**, rien n'est renommé dans le code, et le français y est une traduction explicite comme les autres.
- **Les langues prises en charge** sont listées dans `AppLanguages.supported` (Core). Une langue n'y entre que complète. Après L1 : `en`, `en-GB`, `fr`.
- **Ton.** Le français reste au tutoiement (D6). Dans les autres langues, la forme proche là où elle est naturelle : *du* en allemand, *tú* en espagnol, *tu* en italien, *você* au Brésil, *tu* au Portugal. La forme polie neutre des apps d'Apple en russe, japonais, coréen, chinois et hindi.
- **Ponctuation dans toutes les langues** : aucun deux-points, point-virgule ni tiret dans un texte de l'app, y compris leurs formes pleine chasse (`：`, `；`) et le tiret long. Un deux-points entre deux chiffres (une heure) et le trait d'union dans un mot restent permis. Le seul texte français fautif était dans la politique de confidentialité (« jusqu'à 100 Mo chacun. Un fichier plus gros… »), corrigé aussi dans `docs/PRIVACY.md`.
- **Textes sortis du code en dur.** Core a désormais son catalogue. Il contient les messages de partage et leurs erreurs, l'activité partagée et ses notifications, « Invité », les copies (« (copie) », « (copie en conflit) »), les dossiers et la note d'exemple de l'accueil, ainsi que l'export Markdown des tâches et les noms de l'archive d'export (`ExportWords`). Côté Features, les messages de partage de l'éditeur, le nom « Document » d'un PDF annoté et les noms de formes lus par VoiceOver. L'invitation de partage est aussi traduite dans l'app.
- **L'activité partagée** s'écrit en phrases entières (« %@ a ajouté une tâche ») au lieu de morceaux assemblés, pour que chaque langue accorde et ordonne les mots à sa façon. Seules les combinaisons possibles sont gardées, puisque seule une tâche se termine et seule une note contient des mentions.
- **Pluriels.** L'accord automatique forcé en français (`inflect` avec `Locale("fr")`) est remplacé par les variantes de pluriel du catalogue : « %lld notes », « %lld tâches », « Disparaît dans %lld jours », « Partagé avec %lld personnes », « Supprimer %lld éléments pour de bon », « Transformer ces %lld cases… », « Au moins %lld caractères », « %lld pages ». Les listes (« 2 notes, 3 tâches », « x = 1 ou x = 2 ») passent par le format de liste du système.
- **Le modèle d'accueil** crée ses dossiers et sa note d'exemple dans la langue de l'app au moment du choix. Ils deviennent ensuite des données de l'utilisateur et ne changent plus de langue.
- **Le calcul (D119) suit la région** au lieu d'être forcé en français. Les résultats s'écrivent avec le séparateur décimal et le séparateur de milliers de la région, par exemple « 12,346.5 » aux États-Unis et « 12.346,5 » en Allemagne. La virgule et le point sont toujours acceptés comme décimale. Quand la région sépare les milliers par une virgule ou un point, ce signe suivi d'exactement trois chiffres est lu comme un séparateur de milliers (« 1,250 » vaut 1 250 aux États-Unis et 1,25 en France). **Limite connue** : les groupes de deux chiffres de l'Inde (« 12,34,567 ») ne sont pas lus.
- **Lecture du texte des images (D93).** Elle ajoute les langues de l'iPhone que Vision sait lire au français et à l'anglais. Vision ne lit pas l'hindi. La transcription suivait déjà la langue de l'iPhone.
- **Restent en français, par choix** : la fiche App Store et les données de démonstration des captures (`-demo-data`). **Restent fixes, comme formats de données** : les colonnes et valeurs du CSV des tâches, les métadonnées Markdown (`created`, `updated`), les dates ISO de l'export.
- **Les tests du schéma tournent en français** (`language: fr`, `region: FR`), pour que les tests d'interface trouvent leurs libellés quelle que soit la langue du simulateur.
- **Les ressources de Core.** Avec ses ressources, Core est compilé en framework dynamique, et l'accès `Bundle.module` de SwiftPM s'arrête net (`fatalError`) dans les tests de package. `Bundle.minglezyCore` cherche aussi à côté du framework et dans les bundles chargés, et retombe sur l'app au pire.
- **Tests (11 nouveaux, suite « Langues »).** Ils vérifient qu'une langue prise en charge traduit toutes les chaînes des 7 catalogues, qu'une traduction garde les variables d'origine, et la règle de ponctuation dans toutes les langues et dans les clés. Ils contrôlent aussi qu'aucune langue en trop n'est présente, que les modules compilent l'anglais en repli, le choix de la langue (variante régionale, ordre des préférences, repli), le calcul selon la région et les langues de lecture des images. **Résultat le 10 novembre 2026** : 905 tests du package et de l'app passent. Vérifié sur le simulateur : l'iPhone en suédois ouvre l'accueil en anglais américain, en anglais britannique l'interface est en anglais.
- **Non fait dans L1** : les tests d'interface ne sont pas relancés (ils tournent en français), l'affichage dans chaque langue est pour L4. **Les traductions sont faites par Claude**, sans relecteur natif. Une relecture humaine avant la sortie est prudente, surtout pour l'hindi, le coréen et le chinois traditionnel.

### D141. Sept langues d'Europe (jalon L2)

*Fait le 10 novembre 2026, à valider par Jeff.* Allemand, espagnol, espagnol d'Amérique latine, italien, portugais du Brésil, portugais du Portugal et russe, complets dans les 7 catalogues (694 chaînes chacun, textes d'autorisation et phrases Siri compris). `AppLanguages.supported` compte maintenant 10 langues.

- **Ton (D140).** *du* en allemand, *tú* en espagnol, *tu* en italien, *você* au Brésil, *tu* au Portugal, *вы* en russe. Les tournures genrées sont évitées quand c'est possible (« Te damos la bienvenida », « Damos-te as boas-vindas »). En russe, le passé s'accorde avec la personne, dont l'app ne connaît pas le genre : « %@ добавил(а) », comme le font beaucoup d'apps russes.
- **Vocabulaire d'Apple dans chaque pays.** Réglages : *Einstellungen*, *Ajustes* en Espagne et au Brésil, *Configuración* en Amérique latine, *Impostazioni*, *Definições* au Portugal, *Настройки*. Suppressions récentes : *Zuletzt gelöscht*, *Eliminados recientemente*, *Eliminati di recente*, *Apagados Recentemente*, *Недавно удаленные*. Épingler : *Anheften*, *Fijar*, *Fissa*, *Fixar*, *Afixar*, *Закрепить*. Signaler une tâche : *Markieren*, *Marcar*, *Contrassegna*, *Sinalizar*, *Assinalar*, *Поставить флажок*. Verrouiller une note : *Sperren*, *Bloquear*, *Blocca*, *Bloquear*, *Заблокировать*.
- **Variantes régionales.** L'espagnol d'Amérique latine part de celui d'Espagne et prend les usages d'Apple dans la région : *Agregar* au lieu d'*Añadir*, *Toca* au lieu de *Pulsa*, *video* sans accent, *Configuración*, *Café* pour marron, passé simple au lieu du passé composé (« No se pudo… »), *Verifica*. Le portugais du Portugal est traduit à part : *tu*, *Guardar*, *Ficheiro*, *Palavra-passe*, *Partilhar*, *Ligação*, gérondif « A sincronizar ».
- **Guillemets** : „…“ en allemand, «…» en espagnol d'Espagne, au Portugal et en russe, “…” en Amérique latine, en italien et au Brésil.
- **Pluriels** : une et autres en allemand, espagnol, italien et portugais. Une, peu, beaucoup et autres en russe (« 1 заметка, 3 заметки, 5 заметок »). « Partagé avec %lld personnes » devient en russe « Общий доступ, %lld участник » pour que l'accord reste simple.
- **Plage horaire** sans tiret : « 10:00 bis 11:00 », « da 10:00 a 11:00 », « с 10:00 до 11:00 ».
- **Tests.** Les tests de la suite « Langues » couvrent les 10 langues. Ils vérifient les variantes (Autriche et Suisse vers l'allemand, Mexique, Argentine et États-Unis vers l'espagnol d'Amérique latine, Angola vers le portugais du Portugal) et l'ordre des préférences (suédois puis allemand donne l'allemand). **Résultat le 10 novembre 2026** : les 538 tests du cœur passent. Vérifié sur le simulateur : l'écran d'accueil en allemand et en russe, sans texte coupé.
- **Non fait dans L2** : les écrans denses (calendrier, menus, réglages) dans chaque langue sont pour L4. **Traductions faites par Claude**, sans relecteur natif. Les points à faire relire en priorité sont le russe (accords, « (а) ») et le portugais du Portugal.

### D142. Cinq langues d'Asie (jalon L3)

*Fait le 10 novembre 2026, à valider par Jeff.* Japonais, coréen, chinois simplifié, chinois traditionnel et hindi, complets dans les 7 catalogues. `AppLanguages.supported` compte les 15 langues demandées.

- **Ton.** Forme polie des apps d'Apple : です・ます en japonais, 합니다 et 하십시오 en coréen, 你 en chinois, आप en hindi. Les noms de personnes prennent さん en japonais et 님 en coréen (« %@さんがメモを追加しました »). En hindi, la construction en ने accorde le verbe avec l'objet et non avec la personne, ce qui évite de supposer son genre (« %@ ने एक नोट जोड़ा »).
- **Vocabulaire d'Apple dans chaque pays.** Japonais : メモ, フォルダ, タグ, 設定, 最近削除した項目, ピンで固定, フラグ. Coréen : 메모, 폴더, 할 일, 설정, 최근 삭제된 항목, 고정, 깃발. Chinois simplifié : 笔记, 文件夹, 标签, 任务, 设置, 最近删除, 置顶, 旗标, 视频, 存储. Chinois traditionnel, Taïwan : 筆記, 資料夾, 檔案, 影片, 設定, 搜尋, 釘選, 儲存, 行事曆. Hindi : les mots anglais translittérés qu'emploie Apple en Inde (नोट, फ़ोल्डर, टैग, सेटिंग्ज़) et कार्य pour les tâches.
- **Le chinois traditionnel est traduit à part**, pas converti depuis le simplifié : le vocabulaire de Taïwan diffère, pas seulement l'écriture. Une vérification automatique confirme qu'aucun caractère simplifié courant n'y figure.
- **Le nom de la biométrie** (« Face ID », « Touch ID », « Optic ID ») passe par le catalogue au lieu d'être écrit en dur. Il reste le même partout, sauf en chinois simplifié où Apple dit « 面容 ID » et « 触控 ID ».
- **Ponctuation.** Les deux-points et points-virgules pleine chasse (`：`, `；`) et le tiret long sont interdits comme ailleurs. Les plages horaires s'écrivent « 10:00から11:00まで », « 10:00부터 11:00까지 », « 10:00至11:00 », « 10:00 से 11:00 तक ». Guillemets : 「」 en japonais et au chinois traditionnel, “” en coréen, en chinois simplifié et en hindi.
- **Pluriels** : une seule forme en japonais, coréen et chinois. Une et autres en hindi.
- **Choix de la langue.** Chine vers le chinois simplifié. Taïwan, Hong Kong et le cantonais vers le chinois traditionnel. Un iPhone réglé en anglais de l'Inde puis en hindi reste en anglais britannique, l'ordre des réglages l'emporte.
- **Tests.** La suite « Langues » couvre les 15 langues. **Résultat le 10 novembre 2026** : les 538 tests du cœur et les 67 de Features passent. Vérifié sur le simulateur : l'écran d'accueil en japonais, chinois traditionnel et hindi, sans texte coupé. Une coupure malheureuse en hindi (« सेट अप ») a été corrigée.
- **Non fait dans L3** : les écrans denses dans chaque langue sont pour L4. Vision ne lit pas l'hindi dans les images (D140). **Traductions faites par Claude**, sans relecteur natif. À relire en priorité : l'hindi, le coréen et le chinois traditionnel.

### D143. Affichage contrôlé dans les quinze langues (jalon L4)

*Fait le 10 novembre 2026, à valider par Jeff.* Chaque langue a été parcourue sur le plus petit iPhone, à trois tailles de texte, écran par écran. Les défauts trouvés sont corrigés, sauf un que je propose de garder.

- **Le test.** `LayoutAuditTests` a une classe par langue, pour que les langues se partagent les simulateurs en parallèle. Il lance l'app dans la langue et la région de sa classe (`-AppleLanguages`, `-AppleLocale`, qui l'emportent sur le français du schéma) et à une taille de texte : celle par défaut, la plus grande du réglage normal (XXXL) et la plus grande des réglages d'accessibilité. Il navigue par identifiants, jamais par libellés. Le parcours couvre les écrans vides des notes, des dossiers et de la recherche, la bienvenue, le choix du modèle, une note avec son clavier, les notes, leur menu et leur filtre, les dossiers et leur menu, la recherche, tous les réglages, Plus, les tâches, leurs menus, l'éditeur de tâche, le calendrier en mois et en semaine et le choix du mois.
- **Ce qu'il relève.** Il garde une capture de chaque écran et note les textes coupés d'après l'audit d'Apple (`textClipped`), les textes qui sortent de l'écran et ceux qui en chevauchent un autre. Ces relevés ne font pas échouer le test. L'audit d'Apple se trompe sur les composants du système (D37) : il signale aussi en français des légendes de réglages et « Suppressions récentes », pourtant entiers sur la capture, et l'aperçu des notes, coupé à dessein. Un relevé se confirme donc sur la capture. Avec `TEST_RUNNER_LAYOUT_DIR`, captures et relevés sont écrits par langue et par taille.
- **L'appareil.** iPhone SE (3e génération), 375 × 667 points, le plus petit écran que le simulateur d'iOS 27 propose.
- **Corrigé.**
  - **Le titre du choix du modèle** était coupé à la taille par défaut dans presque toutes les langues, en français aussi (« Par où veux-tu com… »), et gris. C'était l'en-tête de la section, que la liste coupe sur une ligne et grise. Il devient une rangée sans fond au-dessus des modèles.
  - **L'en-tête du calendrier** se coupait en espagnol et en portugais aux grandes tailles (« noviembre de 2… »). Il passe d'abord un peu plus petit, puis au nom court du mois (« nov 2026 », « 11/2026 » au Portugal, selon le format du pays).
  - **Le choix du mois** coupait les noms de mois en très grand texte (« Janu… », « Nove… »), à des tailles inégales. Il passe à deux colonnes aux tailles d'accessibilité et défile si besoin. Quand un nom entier ne tient pas dans sa case, tous les mois prennent leur nom court (« janv. », « sept. »). VoiceOver dit toujours le nom entier.
  - **Les écrans vides** (recherche, notes, dossiers, contenu d'un dossier, Suppressions récentes, liste intelligente) passaient sous la barre d'onglets aux tailles d'accessibilité, sans défiler. Ils défilent maintenant quand ils ne tiennent plus (`scrollsWhenTooTall()` dans MinglezyUI) et restent centrés sinon. Sauf celui de la recherche : sur cet onglet, un contenu qui défile cache le champ de recherche (tous les tests de recherche l'ont montré). Son texte s'arrête à la première taille d'accessibilité, où il tient en entier, et son symbole disparaît aux tailles d'accessibilité. C'est une vue simple et non un `ContentUnavailableView` : borné ainsi, celui-ci figeait l'app en russe (un cœur à 98 % sans fin), parce qu'il cachait et remontrait son symbole en boucle. Les écrans « aucun résultat » de la recherche restent ceux du système, sans changement.
- **Gardé, à confirmer.** En allemand, à partir de la plus grande taille normale, le titre de l'éditeur de tâche se coupe en « Neue Aufga… » à côté du bouton « Hinzufügen ». C'est la barre du système qui coupe le titre, et le bouton dit ce qu'il fait. Le remplacer par une coche changerait le bouton dans toutes les langues.
- **Vu, sans rapport avec la langue.** Aux tailles d'accessibilité, une tâche avec priorité laisse une colonne étroite à son titre, coupé au milieu des mots. Les points d'exclamation pourraient passer dans le texte du titre. Non fait, à décider.
- **Résultat le 10 novembre 2026.** Les 45 parcours passent (15 langues, 3 tailles), en 1 h 40 sur cinq simulateurs. Après les corrections, le français, l'allemand, l'espagnol, le portugais du Portugal et le russe ont été repassés aux trois tailles, puis le russe, l'allemand, le français, l'hindi et le japonais à la plus grande, avec les écrans vides. Tests existants : le cœur et Features passent, ainsi que les parcours Bienvenue, Accessibilité, Recherche, Tâches, Dossiers et Notes, sauf six échecs qui ne viennent pas de L4. `testEmptyNotes` et `testFactorySettingsStartWithTheCalendarInMonthTitlesAndCompactRows` échouaient déjà (D139). Le choix d'une couleur et le glisser d'une tâche dans un dossier échouent aussi sur le commit d'avant L4. L'export d'une note et l'épinglage passent quand on les lance seuls, ils sont instables sous la charge de plusieurs simulateurs.
- **Non vérifié.** La feuille de Plus : StoreKit n'a pas servi l'offre aux copies du simulateur (« Subscription Unavailable »). Les écrans hors du parcours : pièces jointes, dessin, verrou, partage, filtres et listes intelligentes des tâches, Suppressions récentes pleine, versions d'une note. Le mode paysage. Les tâches d'exemple sont en français (D140), seuls les textes de l'app changent de langue. Les traductions restent à faire relire (D140 à D142).

### D144. La priorité sur la case, sans tâches signalées (remplace la priorité et les tâches signalées de D135)

*Fait le 10 novembre 2026, à la demande de Jeff.* Les « ! » de Rappels se lisaient mal. Jeff a choisi la case teintée parmi cinq propositions. Il a aussi retiré « Signaler », qui doublait la priorité haute sans avoir de place à lui : une tâche signalée n'apparaissait nulle part à part.

- **La case porte la priorité.** Le cercle d'une tâche ouverte est rouge pour haute, orange pour moyenne, couleur d'accent pour basse et gris sans priorité. Une tâche terminée garde la coche pleine de couleur d'accent. Les « ! » quittent le début du titre, qui garde toute la largeur : il ne se coupe plus au milieu des mots en très grand texte (D143).
- **Pas seulement la couleur.** Le trait du cercle s'épaissit avec la priorité, et VoiceOver dit toujours son nom avec la tâche. Limite connue : les règles d'accessibilité (WCAG 1.4.1) déconseillent de confier une information à la seule couleur, l'épaisseur n'y répond qu'en partie. Le rouge sert aussi aux échéances dépassées, l'orange n'a plus d'autre sens.
- **Où on apprend les couleurs.** Dans l'éditeur, la ligne « Priorité » montre le cercle de la priorité choisie. Dans le filtre des listes intelligentes, chaque priorité a son cercle.
- **En mode sélection,** la case laisse la place au rond de sélection et la priorité ne se voit pas.
- **« Signaler » est retiré partout.** Le drapeau de la ligne, le balayage, le menu de l'appui long, l'interrupteur de l'éditeur et le critère « Signalées » des listes intelligentes disparaissent. Une liste qui avait ce critère garde ses autres critères. Les quatre textes sont retirés des catalogues.
- **Les données ne changent pas.** Le champ `isFavorite` reste en base, dans la synchronisation et dans le CSV des tâches, dont les colonnes sont un format de données (D140). Une tâche déjà signalée le reste en base sans que ça se voie. Les notes gardent leur épinglage, qui passe par le même champ.
- **Résultat le 10 novembre 2026.** Les 538 tests du cœur, les 126 de la synchronisation et les 67 de Features passent. Un test vérifie qu'une liste intelligente qui avait « Signalées » garde ses autres critères. Parmi les parcours Tâches, Tâches Plus, Dossiers et Accessibilité, 62 passent. Cinq échouent sans venir de ce changement : trois échouaient déjà (D143), et le deuxième rappel ainsi que le glisser d'un élément de liste passent quand on les lance seuls. L'audit d'affichage (D143) a été repassé en français et en allemand, à la taille par défaut et à la plus grande.

### D145. Répétitions personnalisées, avec Minglezy Plus

*Fait le 10 novembre 2026, à la demande de Jeff.* Le menu « Répéter » de l'éditeur propose « Personnalisée » après les quatre rythmes simples, qui restent gratuits. La feuille ressemble à « Personnaliser » dans Rappels.

- **Ce qu'on peut régler.** Le rythme (jour, semaine, mois, année) et l'intervalle (« toutes les 2 semaines », jusqu'à 99). Pour la semaine, les jours où la tâche revient, dans l'ordre de la semaine de la région, un au moins. Pour le mois, le même quantième que l'échéance (« le 15 du mois ») ou le même jour de la semaine (« le deuxième mardi », et « le dernier » pour un cinquième, qui n'existe pas tous les mois). Une fin, jamais, à une date ou après un nombre de fois (jusqu'à 999).
- **Le nombre de fois compte celle de l'échéance actuelle** et baisse à chaque fois terminée. Les fois sautées parce qu'elles sont passées comptent aussi. Une série finie, à sa date ou à son nombre de fois, ne revient plus : la tâche se termine comme une autre.
- **Les rappels suivent l'échéance.** Une série régulière (tous les N jours, semaines, mois ou ans) les avance d'autant de périodes, comme avant (D61). Une série à jours choisis les avance d'autant de jours que l'échéance, à la même heure.
- **L'éditeur dit la répétition en une ligne** sous le menu (« Toutes les 2 semaines, lundi et jeudi, encore 5 fois »), qui rouvre la feuille. Le pied de la feuille montre la même ligne pendant qu'on règle. Les noms des jours et le format des dates viennent du système. Choisir un rythme simple ou « Jamais » retire la règle. « Le deuxième mardi » suit l'échéance si on la change.
- **Plus.** Créer ou changer une répétition personnalisée demande Minglezy Plus (`customRecurrence`), comme les autres fonctions de D128. Une règle déjà posée continue sans abonnement, et on la retire en choisissant un autre rythme. L'écran d'abonnement annonce « Répétitions personnalisées ».
- **Données.** La règle est un JSON dans une nouvelle colonne `recurrenceRule` (migration v21), à côté du rythme simple `recurrence`, qui ne change pas. Une ancienne version de l'app garde donc une tâche qui revient au rythme de base. La règle voyage dans iCloud sans chiffrement, comme le rythme. Une règle illisible ou venue d'une version plus récente se lit sans ce qu'elle ne comprend pas. Le calendrier montre les fois à venir de la règle (D109), et l'export Markdown dit la répétition en entier. La colonne du CSV garde le rythme de base, ses valeurs étant un format de données (D140).
- **Langues.** 31 textes nouveaux dans les 15 langues, traduits par Claude. Pour « le deuxième mardi », l'italien, le portugais et le russe disent « le mardi de la deuxième semaine », ce qui évite d'accorder l'ordinal au jour (« la seconda domenica », « вторая среда »). C'est exact quand la semaine du mois compte les jours 1 à 7, 8 à 14, et ainsi de suite. À faire relire.
- **Tests.** 14 tests du cœur : intervalles, jours de la semaine, deuxième mardi et dernier du mois, fin à une date et après un nombre de fois, fois manquées, rappels, calendrier, règle ramenée à la répétition simple, JSON tolérant, base, migration, ligne de résumé et export. 2 tests de synchronisation et 2 parcours d'interface (sans Plus, l'écran d'abonnement s'ouvre, et avec Plus, la règle s'enregistre). **Résultat le 10 novembre 2026** : les 552 tests du cœur, les 128 de la synchronisation, les 67 de Features et les 13 de la boutique passent. Parmi les parcours Tâches, Tâches Plus et Accessibilité, 55 passent, et les deux qui échouent échouaient déjà (D143). Vérifié sur capture : la feuille et la ligne de l'éditeur. **Non vérifié** : la feuille en très grand texte et dans les autres langues, le calendrier d'une vraie série à jours choisis à l'écran.

### D146. Le champ de recherche toujours visible

*Fait le 10 novembre 2026, à la demande de Jeff.* Quand l'onglet Recherche montre des étiquettes ou des pièces jointes à parcourir, iOS rangeait le champ sous le titre, et il fallait tirer la liste vers le bas pour le trouver. Il reste maintenant en haut, visible, même quand la liste défile (`navigationBarDrawer(displayMode: .always)`). Le clavier ne s'ouvre pas d'office, comme dans les apps d'Apple. Un parcours d'interface le vérifie avec beaucoup d'étiquettes.

### D147. Audit avant la soumission à l'App Store, et ses corrections

*Fait les 10 et 11 novembre 2026, à la demande de Jeff : audit complet (rapport dans `docs/AUDIT.md`), puis toutes les corrections en un seul commit, sur `main`. Jeff a choisi de ne pas ajouter de bouton « Signaler » et de garder le partage dans la v1.*

- **Envoi.** Le manifeste de confidentialité déclare les dates de fichiers (`C617.1`) et le temps depuis le démarrage (`35F9.1`), utilisés par les pièces jointes et le dessin. Sans eux, App Store Connect refusait le build.
- **Partage.** Le moteur de la base partagée recevait toujours un lot vide : rien de ce qu'on écrivait dans un partage ne partait. Il est servi comme celui de la base privée, et un envoi dont l'enregistrement ne se construit plus est retiré du moteur. Une zone partagée ne peut plus écrire qu'une note, une tâche, un dossier ou une pièce jointe, et jamais par-dessus un élément à soi qui porte le même numéro (trousseau, dossier intelligent ou note injectés). Le nombre de tours de PBKDF2 est borné. Une note partagée, reçue ou à soi, ne se verrouille plus (D113). Une invitation ouverte app fermée est acceptée sans attendre le moteur. La liste d'éléments des tâches est chiffrée comme leur titre, et se relit encore en clair sur un ancien enregistrement.
- **Recherche dans les quinze langues.** Un découpeur FTS5 (`SearchTokenizer`, migration v22) part de `unicode61` sans accents, garde les signes combinants (l'hindi n'est plus coupé à chaque voyelle) et découpe le japonais et le chinois caractère par caractère, à l'index comme à la recherche. Un mot au milieu d'une phrase est trouvé, même de deux caractères (« 北京 »). Un découpage par dictionnaire (`CFStringTokenizer`) a été essayé : il coupait « 東京 » différemment selon que la phrase avait des kana ou non. L'index a l'option `secure-delete`, et il est reconstruit : les mots d'une note verrouillée ou supprimée ne restent plus dans ses segments, ce que `PRAGMA secure_delete` ne faisait pas.
- **Plantages.** L'export écrit ses dates en grégorien : avec le calendrier bouddhiste, l'année 2569 dépassait le format zip et l'app plantait. Une plage de mise en forme forgée ne fait plus déborder l'addition.
- **Démarrage.** Si la base ne s'ouvre pas (app lancée avant le premier déverrouillage après un redémarrage), l'app réessaie quand les données deviennent lisibles ou qu'elle revient au premier plan, au lieu de rester sur l'écran d'erreur. Siri et Raccourcis demandent un iPhone déverrouillé.
- **Minglezy Plus.** Plus d'identifiant de groupe écrit dans le code : l'écran d'abonnement part des produits (`SubscriptionStoreView(productIDs:)`) et l'état se lit sur le produit. L'achat fait depuis l'écran est terminé (`finish()`). Hors ligne, la période de grâce garde Plus. La recherche dans les images reste réservée à Plus aussi depuis « Lier une note ».
- **Pertes de texte.**
  - Toucher un lien juste après avoir tapé enregistre la dernière phrase.
  - Une version reçue pendant une saisie composée (japonais, chinois, coréen, dictée) n'est plus perdue : la version connue n'avance pas, et le prochain enregistrement refait la fusion.
  - Un bloc illisible ou d'un genre inconnu ne vide plus la note. Elle s'ouvre en lecture seule et n'est jamais réécrite ni mise à la corbeille.
  - Remettre une version juste après avoir écrit garde le texte d'avant dans l'historique.
  - Ranger dans un dossier reçu n'est plus proposé. Un refus remet le dossier d'avant, au lieu de faire échouer tous les enregistrements suivants.
  - Un enregistrement fini entre dans la note au passage en arrière-plan. Un appel l'arrête en gardant ce qui a été pris.
  - En lecture seule, un PDF s'ouvre en aperçu, et ni le dessin ni le graphique ne s'ouvrent pour être modifiés.
  - Le curseur ne tombe plus au milieu d'un emoji après une fusion.
- **Confidentialité.** Les exports et les annotations en clair sont effacés avec les copies déchiffrées au verrouillage. Un mot de passe qui ouvre une autre clé ne laisse rien d'ouvert. Les rappels du contrôleur de l'éditeur sont défaits à la fermeture, pour que le modèle et la clé d'une note fermée soient libérés.
- **Réglages et textes.**
  - Une ligne « Confidentialité » ouvre la politique (règle 5.1.1), pour tout le monde.
  - Nouvelle clé `NSPhotoLibraryAddUsageDescription` (« Enregistrer l'image » depuis un aperçu), traduite dans les quinze langues.
  - La politique dit ce que deviennent le Calendrier, Face ID, la transcription et la lecture du texte des images. Ce paragraphe est traduit, et identique dans l'app et dans `docs/PRIVACY.md`.
  - « Supprimer d'iCloud ».
  - Le titre de l'export est traduit.
  - Une vidéo filmée dans l'app est en haute qualité.
- **Temps et tâches.**
  - « Le dernier vendredi » n'est plus réécrit à chaque enregistrement.
  - Le calendrier passe à aujourd'hui à minuit.
  - Une tâche qui n'a que des rappels en plus garde ses rappels au lancement.
  - Les rappels sont programmés avec leur fuseau.
- **Dossiers.** Un dossier n'est rangé que sous une vraie racine. Deux rangements croisés ou un troisième niveau ne cachent plus de dossiers. L'éditeur d'un sous-dossier dont le parent est à la corbeille ne le détache plus (D20).
- **Performances.** Le tri par titre calcule chaque titre une fois. La liste des notes ne refait pas son tri quand les dossiers n'ont pas changé. Un index partiel des notes vivantes par date (migration v23) sert la liste récente, les liens et Siri. La file d'envoi n'est plus parcourue à chaque écriture quand rien n'est reçu d'un partage. Les liens et Siri cherchent dans toutes les notes, pas seulement les 500 plus récentes, et un raccourci retrouve sa note par son identifiant.
- **Fiche App Store** (`docs/APPSTORE.md`).
  - Retiré : les fonctions disparues et le mot-clé « projets ».
  - Ajouté :
    - le contenu et le prix de Plus, et le lien vers le contrat de licence d'Apple ;
    - toutes les autorisations ;
    - les notes pour la relecture (Plus, partage) ;
    - le schéma CloudKit complet ;
    - l'étape des abonnements sans identifiant de groupe.
  - La description de l'abonnement annuel tient en 45 caractères.
- **Pas fait, à trancher par Jeff ou à reprendre.**
  - Une échéance gardée comme un jour sans heure, au lieu d'un instant qui change de jour avec le fuseau (migration).
  - La purge de la corbeille quand l'horloge de l'iPhone saute.
  - Les fichiers d'une copie en conflit d'une note verrouillée, et un dessin modifié des deux côtés : il faut une copie en conflit pour les fichiers.
  - Le voile du sélecteur d'apps sur Coup d'œil et les feuilles.
  - `limitExceeded` renvoyé sans fin.
  - Le coût par frappe dans une très longue note.
  - Le calcul des 5 000 tâches dans `body`.
  - Les constats de faible gravité listés dans `docs/AUDIT.md`.
- **Hors code, avant l'envoi.**
  - Supprimer `Task.checklist` du schéma de Développement s'il y existe en clair, puis déployer le schéma.
  - Remplir le contact et la date de la politique.
  - Refaire les captures.
  - Toutes les démarches d'App Store Connect listées dans `docs/AUDIT.md`.
- **Tests.** Nouveaux tests :
  - la recherche en japonais, chinois, coréen et hindi ;
  - l'index sans trace d'un mot retiré ;
  - l'année hors du format zip ;
  - les blocs illisibles et les plages forgées ;
  - la version remise juste après avoir écrit ;
  - ce qu'une zone partagée peut écrire, et la liste chiffrée ;
  - les dossiers croisés et le troisième niveau.

  **Résultat le 11 novembre 2026** : les 561 tests du cœur, les 131 de la synchronisation, les 161 de l'éditeur, les 68 de Features et les 13 de la boutique passent. Le build Release compile. Parmi 105 parcours d'interface (lancement, réglages, Plus, notes, verrou, recherche, partage, pièces jointes, dossiers, tâches Plus, accessibilité), seul `AccessibilityTests.testEmptyNotes` échouait, comme avant l'audit, et l'export d'une note avait échoué une fois. Les deux sont réglés. L'écran vide des notes est construit à la main, car `ContentUnavailableView` met l'icône dans l'élément du titre et l'audit de contraste échouait sur ce titre quelle que soit la couleur de l'icône. Le test d'export attend que « Plus d'actions » soit touchable : pendant que le clavier se ferme, XCTest le touchait hors de l'écran. L'audit d'affichage dans les quinze langues n'a pas été relancé.
- **Non vérifié.**
  - L'envoi réel du partage et l'acceptation à froid (deux comptes iCloud).
  - Le lancement avant le premier déverrouillage.
  - Un appel pendant un enregistrement.
  - « Enregistrer l'image ».
  - La recherche japonaise sur de vraies notes.
  - L'écran d'abonnement avec les produits d'App Store Connect.

### D148. L'écran de partage d'iCloud s'ouvre en UIKit

*Fait le 11 novembre 2026, après un retour de Jeff : l'écran était blanc quand il touchait « Partager » sur une note ou un dossier.*

- **Cause probable.** `UICloudSharingController` était enveloppé dans une feuille SwiftUI (`UIViewControllerRepresentable`). Ce contrôleur se présente lui-même, avec sa propre barre et son propre fond : dans une feuille SwiftUI, il restait blanc.
- **Correction.** `SystemSharingPresenter` le présente depuis le dernier écran présenté de la fenêtre active, comme le sélecteur de couleurs (D131). `SharePresentation`, `ShareControllerHost` et les deux feuilles qui l'enveloppaient sont retirés. Le partage d'une note, d'un dossier et l'écran des personnes d'une note reçue passent par là.
- **Non vérifié.** Aucun test ne peut ouvrir l'écran réel : il demande un compte iCloud, absent du simulateur. La correction suit le diagnostic, et reste à essayer sur un iPhone avec iCloud.
- **Test d'interface.** L'audit d'accessibilité de l'écran vide des notes passe (D147). `NotesTests.testAnyColorCanBePickedFromTheSystemPicker` est instable, avec ou sans l'audit : le sélecteur de couleurs du système ne s'ouvre pas toujours. Mesuré sur l'ancien code (avant l'audit) : 3 réussites sur 4. Un délai plus long, un réessai de la présentation et un autre choix de fenêtre n'ont pas aidé, et ont été retirés. À reprendre à part, avec un iPhone. `SpacesTests.testDraggingATaskInAFolderKeepsItsPlace` l'est aussi (1 réussite sur 2 quand on le lance seul), comme D144 le notait déjà.
- **Résultat le 11 novembre 2026.** Les 68 tests de Features, les parcours du partage et des dossiers, et l'audit de l'écran vide passent, hors ces deux tests instables.

### D149. Le partage passe par la feuille de partage ordinaire, sans « Copier le lien »

*Fait le 11 novembre 2026, après un essai de Jeff sur le simulateur (iOS 27.0, deux comptes iCloud) : le membre invité n'apparaissait jamais dans « Voir le partage ».*

- **Ce qui a été établi dans les logs.** « Accorder l'accès » ouvre l'écran d'ajout de personnes du système, et la personne est bien ajoutée au partage sur le serveur (2 personnes, dont le propriétaire). Chaque erreur « Impossible d'ajouter des personnes, aucun lien n'a pu être créé » (`CKErrorDomain` 1, « No optionsGroups provided to addToCloudKitSharing ») venait du bouton **« Copier le lien »** (et d'« Ouvrir dans Safari »), avec ou sans personne déjà invitée. Notre partage est nominatif (D114) : le système ne sait pas créer de lien à copier. La cause exacte n'est pas établie.
- **Feuille d'un premier partage.** `UICloudSharingController(preparationHandler:)` est déprécié depuis iOS 17. Un premier partage passe maintenant par `UIActivityViewController` et `NSItemProvider.registerCKShare`, avec `CKAllowedSharingOptions` (voir « Toutes les options » plus bas). **Ce changement n'a pas réglé l'erreur** : il suit la documentation d'Apple, et reste à confirmer sur un iPhone.
- **Gérer un partage qui existe.** Jeff demande de pouvoir changer les réglages du partage et l'arrêter (12 novembre 2026). Un partage existant s'ouvre dans `UICloudSharingController(share:container:)` : liste des personnes, droit de chacune, retrait, arrêt du partage. Je n'ai pas pu voir ce que la feuille ordinaire (`registerCKShare` d'un partage existant) offre au propriétaire, donc on garde l'écran connu. `ShareControllerDelegate` reste : il prévient la synchronisation après un changement, et retire le partage d'ici à l'arrêt.
- **Un vrai défaut trouvé grâce au journal (12 novembre 2026).** Partager un dossier neuf (« Clients ») échouait avec « Impossible d'ajouter des personnes » : `createShare` renvoyait d'abord le dossier au serveur, puis enregistrait **sa version locale** avec le `CKShare`. L'accusé du moteur n'était pas encore reçu, la version locale gardait l'ancien numéro de version, et le serveur refusait la racine (CKError 14, « client oplock error ») puis tout le lot (CKError 22, « Atomic failure »). La racine est maintenant **relue sur le serveur** juste avant l'enregistrement. Pas de test automatique possible : le faux iCloud ne connaît pas les numéros de version de CloudKit.
- **Partage nominatif, droit choisi par personne.** Jeff voulait seulement laisser aux personnes invitées le droit de modifier ou de lire (12 novembre 2026). Une première version avait ouvert aussi l'accès par lien public : c'était une mauvaise lecture de la demande, retirée. D114 reste vrai : invitations nominatives seulement. Le droit se choisit à l'invitation (« Accorder l'accès ») ou dans les détails de la personne ; le réglage « Autorisations des nouveaux membres » du système est grisé tant que l'accès n'est pas « Quiconque disposant du lien », et c'est voulu.
- **« Copier le lien » (12 novembre 2026).** Il avait été retiré de la feuille (`excludedActivityTypes`) parce qu'il échouait chaque fois **sur le simulateur** (« No optionsGroups provided »). Jeff constate que **sur iPhone le lien est bien généré** : l'échec est donc propre au simulateur, et le retrait était une erreur. Il est rétabli.
- **Journal.** Les échecs de partage ne sont plus avalés : l'écran du système, la création du `CKShare`, la relecture d'un partage connu et la liste des personnes reçue du serveur écrivent dans le journal (catégorie `sync`).
- **Tests.** `SharingInvitationTests` (4) : une invitation en attente apparaît chez la propriétaire, son acceptation remplace l'adresse par le nom, une modification de la note ne fait pas oublier les personnes, un deuxième appareil les reçoit. Contre le faux iCloud : ils ne disent rien du vrai CloudKit.
- **Non vérifié.** L'acceptation de l'invitation par le second compte, l'envoi de l'invitation par Mail ou Messages sur un iPhone, la feuille sur un iPhone (D148), le changement de droit, le retrait d'une personne et l'arrêt du partage avec de vrais comptes. « Copier le lien » reste visible dans l'écran de gestion d'un partage existant, et y échoue pareil : il n'est pas retirable de ce contrôleur.
- **À décider.** Un lien d'invitation à copier une fois la personne ajoutée (`CKShare.url`), à nous, dans l'interface.

### D150. « Envoyer le lien d'invitation », à nous

*Fait le 12 novembre 2026, à valider par Jeff : « je n'arrive pas à créer un lien ». « Copier le lien » de la feuille du système échoue chaque fois sur un partage nominatif (D149).*

- **Le geste.** Dans le menu « … » d'une note ou d'un dossier **déjà partagé et à soi**, « Envoyer le lien d'invitation » ouvre la feuille de partage ordinaire d'iOS avec l'adresse du partage (Messages, WhatsApp, Mail, copier). Absent pour une note ou un dossier reçu, et tant que rien n'est partagé.
- **Ce que le lien permet.** Il n'ouvre le partage qu'aux personnes **déjà invitées** (« Accorder l'accès », avec leur adresse), comme D114. Ce n'est pas un lien public. Le lien sert donc à faire parvenir l'invitation par le canal de son choix, sans compter sur Mail ou Messages.
- **Code.** `SharingControlling.invitationURL(forNote:)` et `invitationURL(forSpace:)` (`NoSharing` renvoie `nil`). `CloudKitSyncService` relit le `CKShare` sur le serveur et renvoie `share.url`, avec une ligne de journal si le serveur n'en donne pas. Sans adresse, l'écran dit : « Le lien d'invitation n'est pas disponible pour l'instant. »
- **Demande d'accès (`allowsAccessRequests`, iOS 26).** Une personne non invitée qui reçoit l'adresse peut demander à rejoindre, le propriétaire accepte, refuse ou bloque (`CKShare.requesters`, `denyRequesters`). Le partage reste nominatif. La feuille propose le réglage dans ses options (`CKAllowedSharingOptions.allowsAccessRequests`).
- **Le plantage `CKPreSharingContext` (simulateur, 12 novembre 2026).** Cause très probable, d'après le SDK : `share.allowsAccessRequests = true` posé sur un `CKShare` neuf dans `createShare`. Cette propriété « lève une exception » si le propriétaire n'est pas connu, et un partage pas encore enregistré n'en a pas. Le fil arrêté par Xcode est celui qui exécute notre création du partage. **Corrigé** : on ne la fixe plus sur le `CKShare` ; seule l'option de la feuille reste. Message exact de l'erreur non vu.
- **Reste à faire pour la demande d'accès.** Voir ce que le propriétaire reçoit : si le système n'affiche pas les demandes, un écran « Demandes d'accès » (accepter, refuser, bloquer) sera à écrire.
- **Non vérifié.** Que le serveur remplit `share.url` pour un partage nominatif, et que la personne invitée accepte bien l'invitation en ouvrant ce lien. **C'est le premier point à essayer.**

### D151. La collaboration est sortie de la V1

*Demande de Jeff le 12 novembre 2026 : « retire la partie collaboration pour la V1 ». Elle remplace, pour la V1, D113 à D118, D149 et D150 : ces décisions et leur code restent, mais rien n'en est visible ni actif.*

- **Un seul interrupteur.** `Collaboration.isEnabled` (`MinglezyCore`), fermé par défaut. Rien n'est supprimé : le code, les tests de la synchronisation (faux iCloud) et les migrations de base restent. Pour la remettre : passer l'interrupteur à `true`, rétablir `CKSharingSupported` et le texte de confidentialité ci-dessous.
- **Ce qui disparaît.**
  - Les menus « Partager », « Voir le partage », « Envoyer le lien d'invitation », « Activité » et « Historique des versions » d'une note et d'un dossier, et le bandeau « Partagé avec … ».
  - Le second `CKSyncEngine` (base partagée) : il n'est plus lancé.
  - L'ouverture d'une invitation : `InvitationCenter` n'est plus branché, et `CKSharingSupported` est retiré de `project.yml` et de `Info.plist`. Un lien d'invitation n'ouvre plus Minglezy.
  - La section « Quand tu partages » de la politique de confidentialité, dans l'app et dans `docs/PRIVACY.md`, qui doivent rester identiques.
  - **L'historique des notes partagées** n'est plus vendu sur l'écran Minglezy Plus : il ne s'ouvre que depuis une note partagée. `PlusFeature.enforced` ne contient `noteVersions` que si la collaboration est ouverte.
- **Ce qui ne change pas.** La synchronisation iCloud de l'utilisateur, ses notes, ses tâches et ses pièces jointes. Les rappels. Le champ `parent` des enregistrements, déjà envoyé, reste inoffensif.
- **Tests.** Les tests unitaires ne dépendent pas de l'interrupteur. Les tests d'interface du partage et de l'historique le rouvrent avec l'argument de lancement `-enable-collaboration` (DEBUG seulement). `PlusFeatureTests` dit la règle de la V1 : ni la collaboration ni l'historique ne sont réservés.
- **Texte de confidentialité à remettre avec la collaboration** (section « Quand tu partages », entre « Ce que Minglezy collecte… » et « Ce que Minglezy ne fait pas ») :

  > Tu peux partager une note ou un dossier avec d'autres personnes, depuis la feuille de partage d'iCloud. Ces personnes ont un compte iCloud et Minglezy. Elles voient ce que tu partages, et le modifient seulement si tu leur en donnes le droit. Leur nom vient d'iCloud, et Minglezy ne le garde que sur ton iPhone pour te dire qui a fait quoi. Les notifications de modification sont créées sur ton iPhone, jamais par un serveur. Tu peux retirer quelqu'un ou arrêter le partage à tout moment, ce qui retire le contenu partagé de l'iPhone de cette personne. Tes notes verrouillées ne se partagent pas.

- **Textes de la V1 (12 novembre 2026).**
  - Le paragraphe « Les autorisations » de la politique n'annonce plus que le rappel (« quand tu ajoutes ton premier rappel »). La version V1 est traduite en quinze langues, dans l'app et dans `docs/PRIVACY.md`. L'ancien texte reste, pour la collaboration : l'app choisit selon `Collaboration.isEnabled`.
  - `docs/APPSTORE.md` : la ligne « Partage d'une note ou d'un dossier » du programme, la phrase « avec les personnes avec qui tu partages » du texte sur les données, le partage de l'étiquette de confidentialité, la permission de notifications « premier partage » et la note de relecture sur le partage sont retirés. `cloudkit.share` n'est jamais créé en V1.
- **Reste à faire pour la V1.**
  - Un testeur qui a déjà reçu ou créé un partage garde ses données, sans interface pour les gérer.
  - Les captures d'écran de `docs/appstore/screenshots` n'ont pas été revues : aucune ne devrait montrer le partage, à confirmer à l'œil.

### D152. Dernier audit avant la soumission : code de démonstration et politique complétée

*Fait le 12 novembre 2026, à la demande de Jeff (« analyse une dernière fois le code source »). Constats détaillés dans la réponse de l'audit ; seuls les changements retenus sont ici.*

- **Rien de bloquant dans le code.** Build Release réussi, 925 tests unitaires, aucun `try!`, `as!`, `print` ni `TODO`, manifeste de confidentialité cohérent avec les API utilisées, permissions cohérentes avec le code, quinze langues complètes, abonnement conforme à 3.1.2 (`SubscriptionStoreView`, « Restaurer », conditions et confidentialité).
- **Code de démonstration hors de l'app publiée.** `DemoData`, `DemoShared` et `DemoAttachments` sont sous `#if DEBUG`, ainsi que les appels de `RootView` (`-demo-data`, `-demo-shared`, `-many-folders`, `-many-tags`, `-demo-attachments`) et la lecture de `-enable-collaboration`. Le binaire Release ne contient plus ces chaînes ni ce code. Les tests unitaires et d'interface tournent en Debug.
- **Politique de confidentialité complétée.** Date (« Mise à jour le 12 novembre 2026 », sans deux-points : règle des textes, D6) et contact (`jeff75080@gmail.com`, publié avec l'accord de Jeff), dans `docs/PRIVACY.md` et dans l'écran de l'app, à l'identique et en quinze langues. Le brouillon d'avertissement est retiré. Cela solde A42 de `docs/AUDIT.md`.
- **Reste hors code.** Héberger la politique sur une page web et saisir son adresse dans App Store Connect ; vérifier `aps-environment` (`production`) sur l'archive signée ; la reconnaissance vocale (`SpeechTranscriber`) ne demande aucune autorisation dans le code, à confirmer sur iPhone ; le reste de la liste de `docs/AUDIT.md` (contrats, abonnements, URL d'assistance, captures, classification d'âge).
- **Suite d'interface complète (12 novembre 2026).** 250 tests passent, 3 échouent : `NotesTests.testAnyColorCanBePickedFromTheSystemPicker` (instable, D148, passe 2 fois sur 2 seul), `NotesTests.testFormatMenuTurnsLinesIntoRichBlocks` (échoue à sa dernière ligne, qui cherche le texte « Détails » dans la liste après avoir quitté la note) et `TasksTests.testTaskCanGetANoteAndLoseIt` (échoue en ouvrant le menu du bouton plus). Ces deux derniers échouaient à chaque fois (4 fois sur 4), **aussi sur le commit D148**, puis passent 3 fois sur 3 plus tard, sans changement de code. Cause non établie : état du simulateur (levé depuis plus d'un jour) ou charge du Mac (moyenne de 10, suite très lente). Si un échec se répète à froid, garder la capture d'écran de l'échec (`-resultBundlePath`, puis `xcresulttool export attachments`) avant de chercher dans le code.
- **Cas limite connu.** Avec la collaboration fermée, une modification d'une note déjà reçue (partage de test) reste dans la file sans partir. Sans effet pour un utilisateur de la V1.

### D153. Un site statique pour la politique de confidentialité, dans les quinze langues

*Demande de Jeff le 12 novembre 2026 : un dossier pour héberger le site de l'app, qui ne contient que les politiques dans toutes les langues. Détails et mode d'emploi dans `docs/SITE.md`.*

- **Contenu.** Seulement la politique de confidentialité (huit sections, date, contact), en quinze langues, une page par langue (`site/fr/`, `site/ja/`, …) et une racine (voir D154).
- **Changement de langue.** Un sélecteur compact en haut à droite : un bouton avec le globe et la langue courante, qui déroule la liste des quinze langues, chacune écrite dans sa langue, avec une coche sur la langue active. Il repose sur `<details>`, donc il marche sans JavaScript ; un petit script le referme en touchant ailleurs ou avec Échap. Libellé lu par un lecteur d'écran dans la langue de la page, cibles de 44 points, mode sombre et impression gérés. (Une première version affichait quinze pastilles et prenait la moitié de l'écran d'un téléphone.)
- **Même texte que l'app.** `Scripts/build_site.py` lit `docs/PRIVACY.md` et cherche chaque phrase dans le catalogue de l'app pour ses traductions. Il s'arrête si une phrase ou une traduction manque. Le titre de page est écrit dans le script (l'app n'affiche que « Confidentialité »).
- **Fidèle à la politique.** Aucun suivi, aucun cookie, aucune ressource extérieure, `Content-Security-Policy` restrictive, `referrer` coupé. Une page qui contredirait « ne te suit pas » serait absurde.
- **Rien n'est hébergé.** Le dossier `site/` est prêt à publier sur n'importe quel hébergeur de fichiers statiques. Le choix de l'hébergeur et du nom de domaine reste à faire, ainsi que l'adresse à saisir dans App Store Connect.
- **Vérifié.** Structure et liens des seize pages par script, redirection par langue sur 22 cas, rendu dans Safari du simulateur (français, japonais, hindi, clair et sombre). Un défaut de style (liste des langues en puces) a été trouvé et corrigé.
- **Non vérifié.** Un vrai hébergeur ; la page d'assistance (URL obligatoire pour App Store Connect, que ce site ne fournit pas).
- **À refaire à chaque changement de la politique** : `python3 Scripts/build_site.py`, puis commiter `site/`.

### D154. Ce qu'il faut pour que l'App Store accepte le site, et le lien de la politique dans la description

*Demande de Jeff le 12 novembre 2026 : que le site soit validé par App Store Connect, avec pour but de mettre le lien de la politique dans la description, pas de mettre le site en avant.*

- **La racine est la politique.** `/` montre la politique en anglais américain (voir D155), avec le sélecteur de langue. Avant, la racine était une liste de langues : un relecteur qui ouvre l'adresse doit voir la politique elle-même.
- **Ancres stables.** Chaque section a le même `id` dans toutes les langues (`summary`, `device`, `icloud`, `not-doing`, `permissions`, `plus`, `rights`, `contact`). `#contact` ouvre la section Contact de la politique. Elle n'est plus l'URL d'assistance : voir D156.
- **Dans la description : seulement deux liens**, la politique et les conditions d'utilisation d'Apple (règle 3.1.2 pour un abonnement). Le site n'est pas cité seul. `Scripts/appstore_links.py` écrit le bloc de chacune des quinze langues, avec le code de langue de la fiche.
- **`Scripts/check_site.py`** contrôle le site en ligne (200, HTTPS, pas de redirection, `text/html`, pas de `noindex`, langue, titre, huit sections, contact, neuf paragraphes, identité avec `site/`, `robots.txt`, conditions d'Apple). Il échoue au moindre écart. Essayé en local : 210 contrôles passés sur le site, et les cas fautifs (mauvais chemin, page périmée, `http` sans option) sont bien refusés. Un premier essai a révélé deux défauts du contrôleur lui-même (casse des en-têtes, seuil de caractères inadapté au chinois), corrigés.
- **`site/_headers`** pour Cloudflare Pages et Netlify : en-têtes de sécurité, cache court. GitHub Pages l'ignore.
- **Non vérifié.** Un vrai hébergeur en HTTPS ; que les adresses de la description soient cliquables dans l'App Store (sinon, le champ « Contrat de licence » peut porter les conditions) ; la relecture d'Apple elle-même.

### D155. L'anglais américain est la langue par défaut du site

*Demande de Jeff le 12 novembre 2026 : « la langue par défaut du site est l'anglais US ». Elle remplace, pour le site, la redirection selon le navigateur décrite en D153 et D154.*

- **Comportement.** La racine (`/`) est la politique en anglais américain, quelle que soit la langue du navigateur. Une première version envoyait un visiteur vers sa langue avec un petit script (`redirect.js`) : c'est supprimé, avec son script. Les autres langues s'atteignent par le sélecteur ou par leur adresse (`/fr/`, `/ja/`, …).
- **Étiquette et balises.** « English (US) » dans le sélecteur (l'anglais britannique, `/en-gb/`, reste distinct) ; `lang="en-US"` et `hreflang="en-US"` pour la racine et `/en/` ; `x-default` pointe sur la racine. Le contrôleur (`check_site.py`) attend `en-US`.
- **Pourquoi c'est compatible avec App Store Connect.** Un relecteur ouvre l'adresse et voit la politique, en anglais, sans saut ni liste de langues. Chaque localisation de la fiche garde l'adresse de sa langue.
- **Contrepartie.** Un lecteur francophone qui ouvre la racine lit l'anglais jusqu'à ce qu'il choisisse sa langue. C'est un choix de Jeff ; si besoin, une redirection douce peut revenir (elle était testée sur 19 cas).
- **Vérifié.** Le site passe les 210 contrôles de `check_site.py` en local, et la racine reste en anglais dans un simulateur en français.

### D156. Une page d'aide et de contact pour l'URL d'assistance

*Demande de Jeff le 12 novembre 2026 : corriger le risque qu'Apple refuse une page de politique comme page d'assistance (D154).*

- **Le défaut.** L'URL d'assistance de la fiche était `/<langue>/#contact`, une section de la politique. Apple peut exiger une vraie page d'assistance. D154 le notait comme hypothèse non vérifiée.
- **La correction.** Une page dédiée par langue, `/<langue>/support/`, et `/support/` en anglais américain (langue par défaut, D155). Elle donne l'adresse e-mail, un bouton « Écrire un e-mail » (message adressé avec un sujet et un modèle dans la langue de la page), ce qu'il faut joindre à un message, et sept questions fréquentes repliables : gérer ou arrêter l'abonnement, restaurer les achats, exporter ses notes, supprimer ses données, une synchronisation qui ne marche pas, retrouver une note supprimée, un mot de passe oublié sur une note verrouillée. Des liens ramènent à la politique et aux conditions d'utilisation d'Apple. Les pages de la politique renvoient vers l'aide (lien en bas de page). Elle ne promet aucun délai de réponse.
- **Ce qu'elle affirme est vrai dans l'app** (relu dans le code) : l'abonnement est géré par Apple et rien de ce que l'utilisateur a créé ne disparaît s'il l'arrête ; « Restaurer les achats », « Exporter mes notes et mes tâches » (un fichier ZIP), « Synchroniser avec iCloud » et « Supprimer mes données iCloud » sont dans les Réglages, ouverts depuis le menu « … » de l'onglet Notes ; « Suppressions récentes » est la dernière ligne de l'onglet Dossiers (30 jours, restauration). Pour un mot de passe oublié, la page ne dit que ce qui est établi (D96, D97) : sans lui, personne ne lit la note ; Face ID ou Touch ID l'ouvre s'il est activé. Elle ne promet pas de nouveau mot de passe.
- **Mêmes mots que l'app.** Les noms des réglages et de l'onglet sont lus dans les catalogues de l'app, dans la langue de la page. Le contenu (`Scripts/site_support.py`) est en quinze langues ; le générateur s'arrête si une langue est incomplète ou si un repère n'est pas remplacé.
- **Le site contient donc deux sortes de pages** : la politique et l'aide. Rien d'autre (D153 reste vrai pour le reste : pas de page d'accueil, pas de présentation de l'app).
- **Outils.** `appstore_links.py` donne `/<langue>/support/` comme URL d'assistance. `check_site.py` contrôle aussi les 16 pages d'aide (200, HTTPS, langue, titre, e-mail, bouton d'e-mail prérempli, sept questions, liens vers la politique et les conditions, identité avec `site/`) : 450 contrôles passés en local.
- **Non vérifié.** Que la relecture d'Apple accepte cette page ; un vrai hébergeur ; qu'un client de messagerie ouvre bien le message prérempli (le simulateur n'a pas de messagerie) ; l'ouverture et la fermeture des questions au toucher (rendu vu fermé seulement). Les traductions des 15 langues sont de moi et n'ont pas été relues par un locuteur.

### D157. L'aide et le contact sont écrits dans l'app, le site les copie

*Demande de Jeff le 12 novembre 2026 : le site n'aura pas de nom de domaine au début, donc la page d'aide doit être dans l'app pour que l'app reste de qualité.*

- **Un écran dans les réglages.** « Aide et contact de Minglezy » (`SupportView`, module `MinglezyFeatures`), première ligne de la dernière section, au-dessus de « Confidentialité ». Il montre l'adresse (sélectionnable), un bouton « Écrire un e-mail », « Pour t'aider plus vite » et les sept questions fréquentes, qui se déplient. Rien ne dépend d'un site ni du réseau.
- **Le bouton écrit.** Il ouvre un message adressé, avec le sujet et le modèle de la page du site, dans la langue de l'app. Si rien ne peut ouvrir un `mailto:` (pas de messagerie), l'adresse est copiée et une alerte le dit, au lieu de ne rien faire.
- **L'app est la source, le site la copie.** Les 23 textes (22 de la page d'aide et le message d'alerte) sont dans le catalogue de `MinglezyFeatures`, en quinze langues, repris tels quels de `Scripts/site_support.py`. Les noms de réglages cités sont les chaînes de l'écran qui les affiche, passées en variables. `build_site.py` lit le catalogue : le site reconstruit est **identique octet pour octet** à l'ancien, et `check_site.py` passe. `site_support.py` ne garde que les clés et l'ordre des noms (`ARGS`). Une phrase modifiée dans l'app change le site au prochain `build_site.py`, sans seconde copie à tenir.
- **Ordre des variables.** Dans une réponse, les noms sont passés dans l'ordre du texte français (`ARGS`) ; les traductions les placent comme elles veulent avec `%1$@`, `%2$@`. Changer l'ordre dans `SupportView` demande de changer `ARGS`.
- **Ce qui ne change pas.** App Store Connect exige toujours une URL d'assistance : le site reste à publier avant la soumission (D153, D156), même sans nom de domaine propre. L'app, elle, n'en a plus besoin pour son aide.
- **Défaut assumé.** Les réponses disent « ouvre Réglages depuis le menu … de l'onglet Notes », alors que l'utilisateur est déjà dans les réglages. Garder le même texte que le site évite deux versions ; c'est exact, un peu redondant.
- **Vérifié.** Les tests de langues (quinze langues complètes, mêmes variables, pas de deux-points ni de tiret) passent. Un test d'interface ouvre l'écran depuis les réglages, déplie une question et garde une capture. Le rendu a été vu dans le simulateur en français.
- **Non vérifié.** L'alerte sans messagerie (le simulateur a une messagerie) ; le rendu dans les autres langues, en grand texte et en mode sombre ; un VoiceOver réel sur les questions repliables. Les textes sont de moi et n'ont pas été relus par un locuteur (comme D156).

### D158. Dix captures pour la fiche App Store, une par fonction

*Demande de Jeff le 12 novembre 2026 : dix fonctionnalités à montrer dans l'App Store, puis les captures pour App Store Connect.*

- **Les dix scènes.** Écrire (note), dossier (tâches en haut, notes dessous), tâches, recherche, calendrier des tâches avec les événements, note verrouillée dans la liste, calculs et graphique dans une note, transcription d'un son, réglages (iCloud, export), mode sombre. Légendes et fonctions Plus : voir `docs/APPSTORE.md`.
- **Une seule taille** : 6,9 pouces (1320 × 2868, la seule exigée par App Store Connect), dans `docs/appstore/screenshots/6.9`. Une première version avait aussi du 6,3 pouces : retiré, Apple ne le demande pas. Les anciennes captures du 4 novembre (six images, avant D130) sont retirées.
- **Générées par `ScreenshotTests`**, sept tests qui écrivent chaque image dans `SHOTS_DIR`. Les fonctions Plus passent par `-fake-plus`, comme dans les autres tests.
- **Deux ajouts de code pour de bonnes images.** `-fake-sync` (DEBUG seulement, `UpToDateSync` dans `MinglezyApp.swift`) donne une synchronisation à jour : sans lui, les réglages du simulateur affichent « La synchronisation n'est pas disponible dans cette version. », qui n'a pas sa place dans une fiche. Et la note « Idées pour le week-end » des données d'exemple est un peu plus longue, pour ne pas laisser la moitié de l'écran vide.
- **Reprises pendant le travail.** Première version : le verrou montrait un écran presque vide (maintenant la liste, avec le cadenas), le calcul était caché sous le clavier (maintenant le clavier est rangé), la recherche « lisbonne » ne donnait qu'un résultat (maintenant « plan », avec notes et tâche), les réglages disaient que la synchronisation n'existait pas.
- **Limites.** Français seulement ; heures des listes réelles alors que la barre d'état dit 9:41 ; texte de transcription du faux moteur ; pas de légendes dans l'image ; aucun regard d'un designer (voir D157 pour la même réserve sur les textes).

### D159. Nouvelle adresse de contact et adresse du site

*Demande de Jeff le 12 novembre 2026 : le contact devient `app.jeff75080@gmail.com`, le site est `https://minglezy.pages.dev/`.*

- **Contact.** Remplace l'adresse de D156 et du paragraphe « Politique de confidentialité complétée » plus haut, qui restent écrits tels quels pour l'histoire. Changée dans `docs/PRIVACY.md`, l'écran de confidentialité, l'aide et contact (`SupportView`), les deux catalogues de traductions (quinze langues) et `Scripts/build_site.py` / `site_support.py`.
- **Site.** Régénéré avec `--base-url https://minglezy.pages.dev` : les pages ont maintenant leurs adresses complètes (`canonical`, `hreflang`) et un `sitemap.xml`. `check_site.py` passe en local sur ce build. `appstore_links.py https://minglezy.pages.dev` donne les adresses pour App Store Connect (confidentialité et assistance, par langue).
- **Non vérifié.** Que `https://minglezy.pages.dev` serve bien le contenu de `site/` : lance `python3 Scripts/check_site.py https://minglezy.pages.dev` après le déploiement. La nouvelle boîte n'a pas reçu de message de test.

### D160. Des en-têtes de sécurité complets pour le site

*Demande de Jeff le 12 novembre 2026 : augmenter la sécurité du site.*

- **Constat.** Le site en ligne (`https://minglezy.pages.dev`, Cloudflare Pages) n'envoyait que quatre en-têtes (`nosniff`, `X-Frame-Options`, `Referrer-Policy`, une `Permissions-Policy` de trois fonctions). Sa politique de sécurité n'était que dans une balise `meta`, qui ignore `frame-ancestors`. Cloudflare ajoutait `Access-Control-Allow-Origin: *`. Pas de HTTPS imposé au navigateur.
- **Ajouts** dans `site/_headers` (voir `docs/SITE.md`, « Sécurité ») : `Content-Security-Policy` en en-tête avec `frame-ancestors 'none'` et `upgrade-insecure-requests` ; `Strict-Transport-Security` (un an, sans `includeSubDomains` ni `preload`) ; trois en-têtes `Cross-Origin-*` ; une `Permissions-Policy` de douze fonctions ; `X-Permitted-Cross-Domain-Policies` ; retrait de `Access-Control-Allow-Origin`. Le lien vers Apple a `rel="noopener noreferrer"`.
- **Une seule définition.** `SECURITY_HEADERS` dans `build_site.py` écrit le fichier et sert au contrôle : impossible de modifier l'un sans l'autre.
- **Contrôle.** `check_site.py` vérifie les en-têtes dans `site/_headers` et, sur le site en ligne, sur quatre adresses (une valeur différente ou un en-tête absent est un échec). Essayé : sur un serveur local qui envoie les en-têtes, 0 échec ; sur le site en ligne actuel, il signale bien les en-têtes manquants, la `Permissions-Policy` trop courte et l'`Access-Control-Allow-Origin: *`.
- **Choix écartés.** `security.txt` : il exige une date d'expiration à renouveler, une charge pour un site sans donnée. `includeSubDomains` et `preload` pour HSTS : à reconsidérer quand le nom de domaine sera choisi, car `preload` est presque irréversible.
- **Non vérifié.** Que Cloudflare applique la ligne `! Access-Control-Allow-Origin` (la syntaxe est celle de sa documentation, mais seul un déploiement le montre) ; l'affichage des pages dans un vrai navigateur avec ces en-têtes (le serveur local d'essai les envoie et le contrôleur lit la bonne réponse, mais les pages n'y ont pas été ouvertes). **Le site en ligne n'a pas été redéployé** : tant qu'il ne l'est pas, rien ne change pour les visiteurs.

### D161. Les captures de la fiche sont en anglais américain

*Demande de Jeff le 12 novembre 2026 : « les screen doivent être en anglais US ». Remplace la série française de D158.*

- **Les dix images** de D158, en anglais américain, dans `docs/appstore/screenshots/en-US` (1320 × 2868). Le dossier français `6.9` est retiré (il reste dans l'historique, commit `70b29ea`).
- **Comment.** L'app est lancée en anglais (`-AppleLanguages (en) -AppleLocale en_US`) avec `-demo-english` : les données d'exemple (`DemoData`, `DemoAttachments`) ont une version anglaise (`DemoData.tr(français, anglais)`), ainsi que les deux événements du faux calendrier et le texte du faux moteur de transcription (« Pick up the train tickets, then call Anna about Friday dinner. »). Sans l'argument, tout reste en français : les autres tests ne changent pas. `ScreenshotTests` n'existe plus qu'en anglais.
- **Une recherche qui marche en anglais** : « plan », dans « Chapter 3 plan », « Product meeting notes » et la tâche « Send the revised plan to the team ».
- **Erreur trouvée et corrigée : la capture « sombre » de D158 était claire.** Je ne l'avais pas regardée assez. `-AppleInterfaceStyle`, `XCUIDevice.appearance` et `simctl ui appearance dark` n'ont aucun effet sur le simulateur iOS 27 (même l'app Réglages d'Apple reste claire). Le mode sombre vient de `-force-dark` (`RootView`, `preferredColorScheme`, nul sans l'argument donc sans effet dans l'app publiée). Vérifié à l'œil : fond noir, cartes grises.
- **Autres correctifs de test.** L'aide `showTasks(asCalendar:)` accepte « Calendar » et « List » en plus des mots français (D161 a révélé qu'elle ne marchait qu'en français). Une capture ne montre plus la pastille de retour de l'app d'où l'on vient (« Réglages », « Safari ») : le simulateur doit avoir l'app au premier plan avant le test.
- **Limites** (celles de D158) : heures des listes réelles contre 9:41 de la barre d'état ; synchronisation et transcription simulées ; textes d'exemple anglais écrits par moi, sans relecture par un anglophone ; pas de légendes dans les images ; pas de série française.

### D162. Les documents sont remis à l'état de l'app

*Demande de Jeff le 12 novembre 2026 : « met à jour les .md avec l'état actuel de l'application ».*

- **README.** Section « Où en est l'app » (fonctions gratuites, Plus, hors V1), liste complète des arguments de lancement de test, nombre de tests, section « Site » avec les trois scripts, dossiers `site/`, `Scripts/` et `docs/`.
- **BRIEF.** Un encadré en tête avec les onze écarts entre le brief et l'app (iOS 26, dossiers seulement, onglets, quinze langues, Plus, collaboration). Le corps du brief n'est pas réécrit : c'est le point de départ.
- **APPSTORE.** L'adresse du site (`minglezy.pages.dev`) remplace les repères `ADRESSE-DU-SITE`. La description ne vend plus l'historique des versions, qui n'est pas réservé à Plus dans la V1 (D151), et cite le dessin, les sons, les PDF, le calendrier, Siri, l'export PDF et les quinze langues. Elle fait environ 2 700 caractères sur 4 000. Ces ajouts sont de moi : à relire avant de les coller dans App Store Connect.
- **SITE.** Sept questions fréquentes au lieu de quatre, hébergement sur Cloudflare Pages, rappel de republier après D160.
- **AUDIT.** Section « État au 12 novembre 2026 » : ce qui est fait depuis (D147 à D161), ce qui reste, et les six questions « à trancher » avec leur réponse.
- **PRIVACY.** Inchangé : la date et le contact sont déjà ceux de l'app (D159).

### D163. Nouvelle icône : le « M » en ruban

*Fournie par Jeff le 12 novembre 2026 (`Logo.png`). Remplace l'icône dessinée par script (page de note avec case cochée).*

- **Fichier d'origine.** 1254 × 1254, une tuile aux coins arrondis presque noire sur un fond noir. Apple veut un carré plein, sans transparence ni coins arrondis : il a fallu le recadrer. Le « M » est détouré par sa boîte englobante, remis à 68 % de la largeur, centré sur un fond uni de la couleur de la tuile (2, 2, 7). Aucune retouche du dessin lui-même. L'original est dans `docs/appstore/Logo-source.png` ; il était dans `MinglezyUITests/`, d'où il aurait été embarqué dans la cible de tests.
- **Non vérifié.** Le rendu sur un écran d'accueil réel et dans les variantes sombre et teintée d'iOS 26. Le fond presque noir se fond dans un fond d'écran sombre : à juger sur l'appareil. L'icône ne reprend pas la couleur d'accent de l'app (indigo `#4F5BD5`), le dégradé est plus bleu et plus violet.

### D164. Les captures montrent la galerie, avec des photos libres de droit

*Demande de Jeff le 12 novembre 2026 : « les screenshots ne donnent pas assez envie de télécharger l'application. Choisis plutôt le mode galerie pour les notes et ajoute des images libres de droit dans ses notes ». Remplace l'ordre et plusieurs scènes de D158 et D161.*

- **Nouvel ordre** : galerie, note avec photo, tâches, dossier, recherche, calendrier, galerie avec une note verrouillée (Plus), calculs et graphique (Plus), transcription (Plus), galerie en sombre. La capture des réglages est retirée (D161 : iCloud simulé, texte peu vendeur) ; `-fake-sync` disparaît avec elle.
- **Huit photos CC0** de Wikimedia Commons (pique-nique au coucher du soleil, tramway de Lisbonne, citrons et herbes, bureau avec livres, cafés, marché de tomates, randonnée en montagne, cake au citron), réduites à 1 100 pixels de large au plus (2 Mo au total). Choisies après comparaison de planches-contacts, dont les photos de marque ou de logos écartées. Sources et auteurs dans `docs/appstore/IMAGE-CREDITS.md`. CC0 n'exige aucune attribution.
- **`-demo-photos`** : cinq notes d'exemple reçoivent leur photo (la note de pièces jointes aussi, avec le son d'abord), trois notes de photo s'ajoutent (« Sunday hike », « Lemon loaf », « Saturday market »), et le dossier du voyage gagne deux notes et deux tâches. Sans l'argument, rien ne change : les autres tests gardent les mêmes données.
- **Les photos ne vont pas dans l'app publiée.** Elles sont dans `Minglezy/DemoImages/demo-*.jpg`, exclues en Release par `EXCLUDED_SOURCE_FILE_NAMES = "demo-*.jpg"` (`project.yml` et le projet Xcode). **Vérifié** : la compilation Release réussit et ne contient aucun fichier `demo-*`. Le projet Xcode a été édité à la main (41 lignes ajoutées) plutôt que régénéré : `xcodegen generate` réordonne des identifiants et ajoute `IMG_1190.mov` à la cible de tests d'interface.
- **Les calculs** de la capture sont plus longs (loyer, courses, reste, équation) pour remplir l'écran. Les galeries se chargent trois secondes avant la capture (vignettes asynchrones).
- **Corrigé au passage.** `UpToDateSync` (D161) avait été insérée entre le commentaire de `TestLaunch` et sa définition : retirée avec `-fake-sync`.
- **Limites.** Quelques visages de dos ou de loin (photos Unsplash en CC0, aucun portrait identifiable) ; le dossier et la recherche restent des listes (le choix de la galerie ne s'y applique pas, constaté sur les captures) ; la galerie coupe sa dernière rangée sous la barre d'onglets, comme le fait une liste qui défile ; pas de relecture d'un designer.

### D165. Renommer un enregistrement

*Demande de Jeff le 12 novembre 2026 : « ajoute la possibilité de renommer le nom du record Audio ».*

- **Où.** L'appui long sur la carte d'un son propose « Renommer », entre « Transcription » et « Supprimer ». Une alerte demande le nouveau nom, pré-rempli avec l'ancien. Un nom vide ou fait d'espaces laisse l'ancien.
- **Comment.** Le nom d'un son n'existe que dans le texte de son bloc (D84), donc rien ne change en base ni dans le fichier : `renameAttachment` refait la carte comme `reloadGraph`, et la note est marquée modifiée. Le nom suit la recherche, l'export (nom du fichier dans `Fichiers/`) et la transcription ouverte ensuite. Comme pour la transcription, le menu lit un `canRename` au moment de l'ouvrir, donc l'écran peut le brancher après l'affichage des cartes.
- **Lecture seule.** Une note partagée en lecture seule (D114) ne propose pas « Renommer ». Une note verrouillée le propose : le nom reste dans le bloc chiffré.
- **Limites.** Le renommage n'entre pas dans l'historique « Annuler » de l'éditeur, comme un graphique modifié. Seuls les sons ont ce menu : une vidéo ou un fichier garde le nom d'origine (D84 : « choisir un nom pour une pièce jointe » reste à faire pour eux).
- **Vérifié.** Deux tests (`AudioRenameTests`) et la compilation de l'app. **Non vérifié :** l'alerte à l'écran, sur simulateur comme sur iPhone.

### D166. Deux vidéos d'aperçu pour la fiche, avec un rond à chaque appui

*Demande de Jeff le 12 novembre 2026 : deux vidéos de présentation en anglais américain, avec le curseur visible à chaque appui. Les règles d'Apple ont été relues dans ses pages officielles. Détails et commande dans `docs/APPSTORE.md`.*

- **Les deux vidéos.** A (22 s) : écrire, transformer en tâches, planifier, chercher, ranger. B (27 s) : pièces jointes, calculs et graphique, note verrouillée (badge « Subscription feature »). Sans son. Résultats dans `docs/appstore/previews/en-US`.
- **Le rond de toucher** (`TouchIndicator`, argument `-show-touches`, DEBUG seulement, D47). Le simulateur ne filme que l'écran de l'appareil, sans marque de toucher : l'app dessine un rond à chaque appui, par un échange de `UIWindow.sendEvent`. Les appuis fabriqués par XCUITest passent par là comme de vrais doigts. Le clavier système n'est pas touché.
- **Corrections après le premier montage** (retours de Jeff). Plus de carte de fin ni d'icône, plus de nom de marque ni de mot sur le temps dans les légendes (« en un instant », « d'un coup d'œil »), un badge sans nom de marque pour ce qui demande un abonnement. Plus de scène de transcription ni de faux Face ID : ils montraient un comportement simulé.
- **Galerie et pièces jointes (retours de Jeff).** Les notes sont montrées en galerie, pas en liste : le choix se fait avant le début du film et l'app le retient (D108). La vidéo d'exemple « Walk in the park.mp4 » est retirée de la note de pièces jointes par `-demo-no-video` (DEBUG, `DemoData.hasNoVideo`), car sa vignette est un aplat bleu peu flatteur. Les autres arguments et les autres tests n'en dépendent pas.
- **Montage.** `simctl recordVideo` n'écrit pas d'image quand l'écran ne bouge pas : ni le début ni la fin du fichier ne donnent l'heure. Le script fait passer la barre d'état de 9:40 à 9:41 pendant l'enregistrement, détecte ce changement dans la vidéo et cale la chronologie du test dessus. Les attentes de XCUITest sont accélérées (`speed`), les appuis restent à vitesse normale. Le brut est d'abord mis à 30 images par seconde, sans quoi les passages immobiles disparaissaient.
- **Non vérifié.** L'acceptation par App Store Connect et par la relecture. Risques connus : enregistrement du simulateur et non d'un iPhone, dates visibles dans le calendrier de la vidéo A (voir `docs/APPSTORE.md`). Aucun designer n'a regardé les légendes.

### D167. Les cartes de pièce jointe gardent leur couleur sous une feuille

*Retour de Jeff le 12 novembre 2026 : sur la capture 09 de la fiche (transcription), le bouton de lecture de « Voice memo » est gris au lieu de l'indigo de l'app.*

- **Cause.** L'icône de la carte (`AttachmentCardView.symbolView`) prend `UIColor.tintColor`. Quand une feuille s'ouvre par-dessus, UIKit passe la teinte de ce qui est dessous en mode « grisé » (`tintAdjustmentMode = .dimmed`) : l'indigo devenait gris (104, 104, 105 sur la capture). Cela arrive aussi à l'écran, pour toute feuille ouverte depuis une note.
- **Correction.** `symbolView.tintAdjustmentMode = .normal` : le bouton de lecture et l'icône des fichiers gardent leur teinte. Capture 09 refaite (`docs/appstore/screenshots/en-US/09-transcription.png`) : le cercle est maintenant (63, 73, 170).
- **Ce qui reste.** Ce n'est pas tout à fait l'indigo de l'app (79, 91, 213) : la feuille assombrit toute la page de 20 % (le fond blanc de la page est à 204 au lieu de 255), et l'icône suit. Pour avoir l'indigo plein sur la capture, il faudrait que la feuille ne grise pas la page, ce qui change l'interface et n'a pas été fait.

### D168. Rallumer la synchronisation après une suppression de la zone iCloud

*Retour de Jeff le 12 novembre 2026 : après « Tes données iCloud ont été supprimées depuis un autre appareil », l'interrupteur « Synchroniser avec iCloud » ne reste pas allumé.*

- **Ce qui est établi.** La zone CloudKit avait disparu : l'app s'arrête exprès (D48) et garde tout sur l'iPhone. Une remise à zéro de l'environnement de développement CloudKit, ou « Supprimer mes données iCloud » sur un autre appareil du même compte, produit cet état.
- **Cause probable, non confirmée par un journal.** `stopAfterCloudDeletion` oubliait l'état du serveur, mais un dernier `stateUpdate` du moteur pouvait le réécrire juste après. En rallumant, le moteur repartait de ce jeton d'avant la suppression, CloudKit signalait de nouveau la zone supprimée, et l'app s'arrêtait aussitôt.
- **Correction.** `stopAfterCloudDeletion` met `discardsEngineState` à vrai avant d'arrêter le moteur, et `setEnabled(true)` repart toujours de zéro (`stopEngine`, `forgetServer`) : tout ce qui est sur l'iPhone est renvoyé et fusionné avec le compte, comme le promettait D48. Contrepartie : rallumer à la main renvoie tout, y compris les fichiers joints (jusqu'à 100 Mo chacun). Le démarrage de l'app, lui, reprend là où il en était.
- **Deuxième passe, après l'essai sur iPhone (12 novembre 2026).** La première correction ne suffisait pas : l'app s'arrêtait encore huit secondes après chaque rallumage. Le journal, rendu plus précis (messages distincts pour chaque chemin d'arrêt, code et type d'élément dans « Envoi refusé »), a montré « Arrêt demandé par le serveur : la zone est signalée supprimée (raison deleted) ». Le serveur rappelle donc la suppression d'origine à la première lecture qui suit un allumage. Les deux lignes avaient passé 8 arrêts du même chemin sans erreur d'envoi. `recreatesZone` (vrai de l'allumage à la main jusqu'à ce que la zone soit créée de nouveau, `sentDatabaseChanges.savedZones`) fait ignorer cette annonce : l'app redemande la zone et remet les envois dans la file (`restartZoneAfterStaleDeletion`). Une suppression signalée une fois la zone recréée arrête toujours la synchronisation. Cette explication est la meilleure que le journal permet, pas une certitude.
- **Cause finale (12 novembre 2026).** Une fois l'arrêt contourné, le journal a montré le vrai refus : « Envoi refusé (code 12, élément Task) : invalid attempt to set value type ENCRYPTED_STRING for field 'checklist' for type 'Task', defined to be: STRING ». Le schéma de développement avait `Task.checklist` en clair, l'app l'envoie chiffré depuis D147, et CloudKit refuse de changer le type d'un champ. Trois tâches ayant une liste d'éléments étaient refusées, ce qui affichait « La synchronisation a rencontré un problème ». Réglé en supprimant le champ dans la console CloudKit (Schema, Record Types, Task, `checklist`, puis **Save Changes** : la suppression marquée mais non enregistrée ne change rien). Le champ a été recréé chiffré, la synchronisation repart, et la console le montre `ENCRYPTED STRING`, comme Jeff l'a vérifié. Les deux corrections de code ci-dessus restent utiles : sans elles l'app s'arrêtait avant de laisser voir ce refus.
- **Avant le déploiement en Production.** Revérifier que `checklist` est bien chiffré dans le type `Task` (étape 4 de `docs/APPSTORE.md`).
- **Journal.** Messages ajoutés : « Allumage demandé », « Moteur lancé (état enregistré : aucun ou ancien) », un message par chemin d'arrêt.
- **Vérifié.** Les 135 tests de synchronisation passent. Ils n'exercent pas `CloudKitSyncService` (il faut CloudKit réel) : la correction n'est pas testée.
- **À vérifier sur l'iPhone.** Rallumer l'interrupteur doit donner « Synchronisation en cours » puis « Tout est à jour ». Si l'interrupteur se rééteint encore, il faut le journal `com.minglezy.app`, catégorie `sync`.

### D169. Descriptions de la fiche relues contre l'app, sans prix

*Demande de Jeff le 12 novembre 2026 : mettre à jour les descriptions pour App Store Connect.*

- **Relu contre l'app.** Chaque fonction citée dans la description française et dans la fiche en anglais américain existe : pièces jointes, tableaux, calendrier avec événements sur autorisation, répétitions, export PDF, Siri et Raccourcis, quinze langues, les dix fonctions de Plus (`PlusFeature.enforced`). Le chiffrement n'est annoncé que pour le texte (titre et contenu des notes, titre, détails et liste des tâches, noms de dossiers), pas pour les fichiers joints. Limites d'Apple respectées : descriptions de 2 902 et 2 400 caractères sur 4 000, sous-titres de 25 et 29 sur 30, mots-clés de 99 et 98 sur 100.
- **Plus de prix dans les descriptions.** Ils varient selon le pays, vieillissent, et l'App Store les affiche déjà avec les achats intégrés. La ligne « 2,99 € par mois ou 24,99 € par an » est remplacée par « mensuel ou annuel, avec une semaine d'essai gratuite sur l'annuel », et la ligne à compléter de la fiche anglaise est écrite. L'essai d'une semaine est celui de `StoreKit/Minglezy.storekit`. Les montants de référence restent dans `docs/APPSTORE.md`.
- **Mise en page (demande de Jeff).** App Store Connect affiche la description en texte brut : les `**` du gras y seraient restés visibles. Les titres sont en majuscules, seuls sur leur ligne, suivis de leur texte, avec une ligne vide entre les blocs. Les liens passent en fin de description (la politique, puis les conditions d'Apple), au lieu d'être répétés avant et après le paragraphe de Plus. `Scripts/appstore_links.py` met aussi les deux titres en majuscules dans les quinze langues (vérifié : français, allemand, portugais, russe, japonais).
- **Suggestion de tâches retirée de la description (retour de Jeff).** La phrase « Minglezy te propose d'en faire des tâches » promettait trop : le bandeau n'apparaît qu'à la sortie d'une note modifiée, pour des cases non cochées ou une date avec un chiffre, jamais si la note a déjà des tâches ni pour une suggestion ignorée. Elle est remplacée par la création d'une tâche avec le bouton plus, ses champs et le calendrier. **Pas vu à l'écran :** si le bandeau ne s'affiche pas dans un parcours réel, c'est à corriger dans l'app.
- **Deuxième relecture, dans le code (demande de Jeff).** Chaque affirmation des deux descriptions, des sous-titres et des textes promotionnels a été recoupée avec le code, pas seulement avec ces décisions. Une seule était fausse : « Tu ouvres l'app, tu tapes » (« Open it, start typing »). L'app s'ouvre sur l'onglet Notes, pas dans une note, sauf au tout premier lancement (D34). Remplacé par « Un toucher sur le bouton plus et tu écris » (« Tap plus, start typing »).
- **Pas fait.** L'app a quinze langues, la fiche n'en a que deux : dans les autres, App Store Connect montre la description française. Les textes anglais sont de moi et n'ont pas été relus par un anglophone.
- **Le bouton de création d'une note (retour de Jeff).** La description disait « bouton plus » (« Tap plus » en anglais) : depuis D131 il n'y a plus de bouton flottant, et créer une note se fait par le **crayon** de la barre du haut. Le plus ne sert qu'à créer une tâche. Corrigé en « crayon » / « pencil ». Le modèle de départ « Personnel » est aussi ajouté à la liste des modèles (personnel, études, travail, projets), comme dans l'écran de bienvenue.
- **« Tes autres appareils » et « garde les deux » précisés (question de Jeff).** L'app est iPhone seulement (D130) : « tes autres appareils » devient « tes autres iPhone » (« your other iPhones »). La copie en conflit n'existe que si le titre ou le texte d'une note a changé sur deux iPhone avant leur synchronisation (`SyncMerge`, `SyncStore.makeConflictCopy`) : la phrase le dit maintenant. Les autres champs suivent la modification la plus récente, une tâche se fusionne champ par champ, et une suppression l'emporte sur une modification. Vérifié par les tests de fusion avec le faux iCloud, pas avec deux vrais iPhone.
- **Essai gratuit retiré des descriptions (demande de Jeff).** « Avec une semaine d'essai gratuite sur l'abonnement annuel » (« with a one-week free trial on the yearly plan ») est retiré : il reste « mensuel ou annuel ». L'essai lui-même est supprimé, voir D171.
- **Nouvelle description française de Jeff (12 novembre 2026).** Reprise dans `docs/APPSTORE.md` (3 320 caractères sur 4 000), recoupée avec le code. **Trois corrections de ma part**, que Jeff peut refuser : « Consulte toutes tes tâches dans un calendrier » devient « Retrouve tes tâches datées » (le calendrier ne montre que les tâches avec une échéance, ou qui se répètent : `observeScheduled`) ; « Commence avec une page vierge ou choisis un modèle » devient « Au premier lancement, choisis un modèle… ou commence avec une page vierge » (les modèles ne sont proposés qu'à l'écran de bienvenue, D34) ; « pour éviter toute perte de contenu » est retiré, car une suppression l'emporte sur une modification et les champs autres que le texte suivent la plus récente (D169, « garde les deux »). Les puces sont des « - », comme dans sa version. **Pas vu :** « en haut de chaque dossier » reste vrai pour les tâches avant les notes, mais les sous-dossiers viennent avant les tâches. La fiche anglaise (US) garde l'ancienne structure : à aligner si Jeff le veut.
- **Siri retiré de la liste des fonctions française, EULA nommé (demande de Jeff).** La ligne « Compatibilité avec Siri et Raccourcis » est retirée de la description française (la fiche anglaise garde « Siri and Shortcuts » dans « Made for iPhone »). Le lien du contrat de licence y était déjà (le contrat standard d'Apple, `stdeula`), sous le titre « Conditions d'utilisation » : il s'appelle maintenant « Conditions d'utilisation (EULA) » dans les deux fiches, dans `Scripts/appstore_links.py` (les quinze langues) et dans `docs/SITE.md`. La règle 3.1.2 demande les liens vers la politique et vers les conditions pour un abonnement, dans la fiche ou dans le champ « Contrat de licence » d'App Store Connect : le lien en fin de description suffit, et ce champ peut rester sur le contrat standard d'Apple.
- **Nouvelle description anglaise (US) de Jeff, même jour.** Reprise dans `docs/APPSTORE.md` (3 056 caractères sur 4 000), avec la structure de la française, recoupée avec le code. **Quatre corrections de ma part :** « so nothing gets lost » retiré (une suppression l'emporte sur une modification et les autres champs suivent la plus récente) ; « Charts » devient « Function graphs » (la fonction trace une courbe `y = f(x)`, pas un diagramme) ; « remains available in read-only mode » devient « remains available » (une note verrouillée reste modifiable sans Plus, D127), et la française dit de même « restent accessibles » au lieu de « accessibles en lecture » ; l'adresse de la politique passe de la racine à `https://minglezy.pages.dev/en/`, celle que `Scripts/appstore_links.py` écrit (la racine sert la même page, la politique en anglais). Pas de mention de Siri dans cette version non plus : les deux fiches sont maintenant alignées.
- **Copier la description sans perdre les tirets (retour de Jeff).** Copiée depuis l'aperçu Markdown rendu, la description perdait ses « - » : l'aperçu les affiche comme des puces de liste dessinées par la mise en page, qui ne font pas partie du texte copié. Les deux descriptions de `docs/APPSTORE.md` sont maintenant dans des **blocs de code**, qui se copient tels quels (tirets, lignes vides, majuscules). Elles ne sont plus des citations « > ».
- **Texte promotionnel français aligné sur l'anglais (demande de Jeff).** « Écris d'abord, organise ensuite. Notes, tâches et calendrier dans un espace serein qui marche hors connexion, se synchronise avec iCloud et n'exige aucun compte. » (161 caractères sur 170), traduction de « Write first, organize later… ». Chaque affirmation est dans l'app : l'hors connexion (base locale), la synchronisation iCloud (facultative, éteinte au départ, D108) et l'absence de compte Minglezy.
- **Mots-clés français refaits (demande de Jeff).** `calendrier,agenda,rappels,todo,liste,bloc-notes,organiser,journal,markdown,icloud,étudiant,scanner` (98 caractères sur 100). Comme pour l'anglais, aucun mot ne répète le nom ou le sous-titre : « notes », « tâches » et « dossiers » (sous-titre « Notes, tâches et dossiers ») sortent de la liste, où ils étaient comptés deux fois. Entrent « calendrier », « liste », « bloc-notes », « journal » et « scanner ». Sortent « hors ligne » (deux mots pour peu de recherches), « photo » et « idées ». Le calendrier, le scan et l'export Markdown sont des fonctions de l'app.

### D170. Un jeu de données pour compléter le schéma CloudKit avant la production

*Demande de Jeff le 12 novembre 2026 : « crée une note avec tous les éléments », pour pouvoir déployer le schéma de développement en production.*

- **Constat.** En développement, CloudKit crée un type ou un champ à la première valeur enregistrée. En production il ne le fait plus et refuse l'envoi. Les captures de la console montraient un schéma incomplet : le type `SmartTaskList` absent, `Note.blocksPacked` et `Task.extraReminders` absents, et `deletedAt` absent de `SmartFolder` (un champ qui n'a jamais reçu de valeur n'existe pas). Les nombres de champs de `Attachment` et de `NoteLock` sont complets : leur `deletedAt` n'est jamais écrit.
- **Argument `-demo-schema`** (Debug seulement, comme D47) : `DemoData.installSchema` crée un dossier épinglé et coloré avec un sous-dossier, une note de plus de 200 000 octets (le seuil de `blocksPacked`, `CloudKitMapping.packingThreshold`) qui contient aussi un exemple de chaque genre de bloc sans fichier (titres, listes, cases, citation, code, lien, lieu, graphique, tableau), la note « Pièces jointes » de `-demo-attachments`, une tâche qui remplit chaque champ (rappels en plus, bloc de temps, liste d'éléments, répétition, lien vers la note, favori), une tâche à répétition personnalisée, une tâche terminée, un dossier intelligent et une liste intelligente de tâches. Un élément de chaque sorte est ensuite mis à la corbeille ou supprimé (dossier, note, tâche, dossier intelligent, liste intelligente) pour écrire `deletedAt`.
- **Comment l'utiliser.** Lancer l'app **une seule fois** avec cet argument sur un appareil connecté à iCloud, synchronisation allumée (le simulateur qui sert de deuxième appareil convient), attendre « Tout est à jour », puis relire les types dans la console CloudKit avant **Deploy Schema Changes**. Les données sont de vraies lignes dans la base et dans iCloud (environnement de développement) : les supprimer ensuite depuis l'app.
- **Ce que ça ne couvre pas.** Le type `cloudkit.share` et `Users`, créés par le système, et les anciens champs `kind` et `status` de `Space`, que le schéma ne permet pas de retirer. `NoteLock.deletedAt` et `Attachment.deletedAt` ne sont jamais écrits : ils n'ont pas besoin d'exister.
- **Vérifié.** Un test (`DemoDataTests`) contrôle la taille de la note (entre 200 000 et 800 000 octets), chaque champ des tâches et un élément à la corbeille de chaque sorte. **Non vérifié :** l'envoi réel vers CloudKit et le contenu du schéma après coup, ce qui demande la console.

### D171. Pas d'essai gratuit pour Minglezy Plus

*Demande de Jeff le 12 novembre 2026 : retirer complètement la période d'essai. Remplace l'essai de D43 et du brief (section 12, « 7 jours gratuits sur l'annuel »).*

- **Fait.** `StoreKit/Minglezy.storekit` n'a plus d'offre d'introduction sur l'abonnement annuel (`introductoryOffer` à `null`, comme le mensuel). Le test des produits (`EntitlementServiceTests`) vérifie maintenant qu'aucune des deux formules n'a d'offre. Les descriptions de la fiche n'en parlent plus (D169).
- **L'app n'a rien d'autre à changer.** L'écran d'abonnement (`PlusSubscriptionView`) n'écrit aucun texte sur l'essai : il montre ce que l'App Store lui donne. Sans offre, il ne propose que le prix.
- **À faire dans App Store Connect.** Créer les deux abonnements **sans offre d'introduction** (étape 7 de `docs/APPSTORE.md`). C'est là que se décide l'essai de l'app publiée : le fichier StoreKit ne sert qu'au simulateur et aux tests.

### D172. Les conditions d'utilisation dans les réglages, à côté de la confidentialité

*Demande de Jeff le 12 novembre 2026, après la question « y a-t-il un lien vers l'EULA dans l'app ? ».*

- **Avant.** Le lien vers le contrat de licence standard d'Apple (`PlusLinks.termsOfService`) n'était que sur l'écran d'abonnement, où `SubscriptionStoreView` l'affiche avec la politique de confidentialité. Un abonné ne revoit pas cet écran : il n'avait aucun moyen de relire les conditions. La confidentialité avait déjà sa ligne dans les réglages (D147, audit A23).
- **Fait.** `TermsOfServiceLink` (module `MinglezyStore`, dans `PrivacyPolicyView.swift`, à côté de `PrivacyPolicyLink`) est une ligne « Conditions d'utilisation » avec l'icône `doc.text`, juste après « Confidentialité » dans la dernière section des réglages. C'est un `Link` : il ouvre la page d'Apple dans Safari, puisque ce contrat est une page web et non un texte de l'app. Identifiant d'accessibilité `settings.terms`.
- **Textes.** « Conditions d'utilisation » est ajouté à `MinglezyStore/Resources/Localizable.xcstrings` dans les quinze langues, avec les libellés de `Scripts/build_site.py` (ceux du site et de la fiche App Store), pour que l'app, le site et la fiche disent la même chose. Le catalogue a été complété à la main, avec le format d'Xcode (même mise en forme, une ligne de fin).
- **Tests.** `SettingsTests.testTermsOfUseAreInSettingsNextToPrivacy` vérifie que la ligne existe, que son libellé est exact et qu'elle vient après la confidentialité. Elle n'est pas touchée dans le test, puisqu'elle ouvre Safari. **Résultat le 12 novembre 2026** : ce test passe, ainsi que `testSupportOpensInsideTheAppAndQuestionsUnfold` (même liste) et la suite « Langues » (11 tests : le catalogue est complet dans les quinze langues). Le reste des parcours d'interface n'a pas été relancé.
- **Non vérifié.** L'ouverture réelle de Safari sur la page d'Apple, qui demande le réseau. L'affichage de la ligne aux plus grandes tailles de texte et dans chaque langue (le libellé est plus long en russe et en allemand que « Confidentialité »).

### D173. La fiche App Store dans treize autres langues

*Demande de Jeff le 12 novembre 2026. Détails dans `docs/APPSTORE-LANGUES.md`.*

- **Fait.** Texte promotionnel, mots-clés et description traduits et adaptés pour `en-GB`, `de`, `es`, `es-419`, `it`, `pt-BR`, `pt-PT`, `ru`, `ja`, `ko`, `hi`, `zh-Hans` et `zh-Hant`, à partir de la description française (D169). Les noms de fonctions reprennent ceux de l'app dans chaque langue, le ton suit D140 et la ponctuation D6. Les liens de fin viennent de `Scripts/build_site.py`.
- **Contrôlé par script.** Aucun texte ne dépasse 170 caractères (promotionnel), 100 (mots-clés) ou 4 000 (description, liens compris), aucun deux-points, point-virgule ni tiret n'y figure, aucun mot-clé n'est en double.
- **Non fait.** Le nom et le sous-titre de chaque langue (obligatoires dans App Store Connect). **Traductions faites par Claude**, sans relecteur natif : à faire relire, surtout l'hindi, le coréen, le chinois traditionnel, le russe et le portugais du Portugal. Mots-clés choisis sans donnée de recherche réelle.

### D174. Le schéma CloudKit est déployé en Production

*Fait par Jeff le 12 novembre 2026, contrôlé avec lui dans la console CloudKit. Suite de D170.*

- **Fait.** *Deploy Schema Changes* de Development vers Production pour `iCloud.com.minglezy.app`. Production ne contenait que `Users`. Elle a maintenant `Attachment`, `Note`, `NoteLock`, `SmartFolder`, `SmartTaskList`, `Space`, `Task` et `cloudkit.share`.
- **Un premier essai incomplet.** La fenêtre « Confirm Deployment » a d'abord montré six types sans `SmartTaskList`, puis, après un premier passage de `-demo-schema`, sept types mais **cinq champs absents** de Development : `Note.blocksPacked`, `Task.extraReminders`, `Space.color`, `SmartFolder.deletedAt` et `SmartTaskList.deletedAt`. Rien n'a été déployé à ce stade. `Space.color` n'était pas dans la liste de D170. **La cause n'est pas établie** : le code de `-demo-schema` écrit bien une valeur dans ces champs, et la console Xcode n'a pas servi à chercher une erreur. Un second passage de `-demo-schema` a tout créé.
- **Contrôle avant déploiement.** Le *Diff View* (Production contre Development) a été relu champ par champ contre `CloudKitMapping.schema` : les 20 champs de `Task`, les 8 de `Note` et les autres types, avec les bons types (`sortOrder` en `DOUBLE`, `isFavorite` et `isPinned` en `INT64`, `blocksPacked` en `ENCRYPTED BYTES`) et le bon chiffrement (`title`, `blocks`, `blocksPacked`, `details`, `checklist`, `name`, `rules`, `keys`). `Task.checklist` est chiffré (D147). `NoteLock` et `Attachment` n'ont pas de `deletedAt`, comme prévu.
- **Contrôle après déploiement.** En Production, la console compte 14 champs pour `Attachment` et `Note`, 9 pour `NoteLock`, 12 pour `SmartFolder` et `SmartTaskList`, 16 pour `Space`, 26 pour `Task` (six champs système compris dans chaque nombre). Ils correspondent. Le détail n'a été ouvert que pour `Attachment`.
- **`cloudkit.share`** a été déployé parce qu'il existait déjà en Development, créé par les essais de partage. C'est un type système, sans effet tant que le partage n'est pas offert (D151). Les anciens champs `kind` et `status` de `Space` sont aussi partis en Production : ils ne se retirent pas (D56).
- **Non vérifié.** Un vrai envoi vers la Production : une note de plus de 200 Ko, une tâche avec rappels en plus, une liste intelligente de tâches. Il se fera avec le build TestFlight (`docs/APPSTORE.md`, étape 6). Le chiffrement n'a pas été relu dans la console de Production elle-même, seulement dans le diff de Development qui a été déployé.
- **À retenir.** Un champ de Production ne se retire plus et ne change plus de type. Tout nouveau champ synchronisé se crée d'abord en Development (lancer l'app, ou `-demo-schema` complété), se relit dans le *Diff View*, puis se déploie.
- **Reste à faire de ton côté.** Retirer `-demo-schema` du scheme Xcode (`Minglezy.xcscheme` est partagé et apparaît modifié dans `git status`), et supprimer depuis l'app les données de démonstration créées dans l'iCloud de développement.

### D175. Le groupe et les abonnements Minglezy Plus dans les quinze langues

*Demande de Jeff le 12 novembre 2026, à partir de sa saisie en anglais américain dans App Store Connect.*

- **Fait.** Pour chaque langue, le nom d'affichage du groupe et le nom de l'app de l'écran d'achat, dans `docs/APPSTORE-LANGUES.md`. Le groupe s'appelle « Minglezy Plus » partout. Le nom de l'app est « Minglezy » suivi de « Notes et tâches » dans la langue, avec les mots des onglets de l'app, et reprend la saisie de Jeff en anglais (« Minglezy Notes and Tasks »). Tous font 29 caractères ou moins, pour une limite de 30.
- **Les deux abonnements.** Nom d'affichage et description de `com.minglezy.plus.yearly` et `com.minglezy.plus.monthly` dans les quinze langues, à partir des textes français de `StoreKit/Minglezy.storekit`. La fenêtre d'App Store Connect annonce 35 caractères pour le nom et 55 pour la description. Les textes restent à 30 et 45 au plus, les limites habituelles.
- **Suite.** Jeff a saisi les quinze langues de l'abonnement mensuel dans App Store Connect (vérifié sur sa capture le 12 novembre 2026). Le groupe et l'abonnement annuel n'ont pas été vérifiés. Les deux abonnements ont aussi leurs quinze langues dans `StoreKit/Minglezy.storekit` depuis D176. Traductions faites par Claude, sans relecteur natif.

### D176. L'écran d'abonnement montrait ses textes en français sur un iPhone en anglais

*Signalé par Jeff le 12 novembre 2026 : après « Découvrir Minglezy Plus », le texte de l'écran était en français, l'iPhone étant réglé en anglais (anglais puis français) et les réglages de l'app en anglais.*

- **Cause.** `SubscriptionStoreView` donne au contenu qu'on lui confie (`marketing` : introduction, fonctions, promesse de fin d'abonnement) la langue de la boutique, et non celle de l'app. Le compte de Jeff est français : ces textes, pourtant traduits dans le catalogue de `MinglezyStore`, s'affichaient en français. Reproduit dans le simulateur (app en anglais, boutique `FRA`).
- **Fait.** `PlusSubscriptionView` pose la langue de l'app sur `marketing` (`appLocale`, tirée de `Bundle.main.preferredLocalizations`). Contrôlé dans le simulateur réglé en anglais puis français : l'introduction et la liste passent en anglais. Les 17 tests de `PlusTests` et ceux de `MinglezyStoreTests` passent. Une première série lancée ensemble a eu un échec que je n'ai pas identifié et qui ne s'est pas reproduit.
- **Non réglé.** Les textes du système sur cet écran restent en français : « S'abonner », « Rétablir l'abonnement » et la phrase de renouvellement avec le prix. Ils viennent de StoreKit. **Cause non établie** : ni la boutique américaine du fichier StoreKit, ni l'anglais ajouté au groupe d'abonnement ne les ont changés dans le simulateur (essais sans conclusion ferme, le chargement étant parfois long).
- **Pistes écartées.** Un VPN américain ne change rien (la boutique suit le compte Apple, pas l'adresse IP). Les traductions de l'app existent dans le build.
- **Fichier StoreKit.** Les deux abonnements y ont leurs quinze langues, reprises de `docs/APPSTORE-LANGUES.md` (D175), pour le simulateur et les tests. L'app publiée lit App Store Connect, où Jeff a saisi les quinze langues de l'abonnement mensuel. Le groupe garde sa ligne française dans le fichier.
- **À vérifier sur un vrai build TestFlight.** Le texte de l'app en anglais, et ce que montrent les noms et descriptions des formules sous le sélecteur.

### D177. Réponse à la règle 2.1 d'Apple : les notes de revue

*Message d'Apple à la première soumission, le 13 novembre 2026 : règle 2.1, « Information Needed ».*

- **Ce qu'Apple demande.** Six informations dans le champ Notes de *App Review Information* : un enregistrement d'écran sur un appareil réel, l'objectif et le public, la mise en route, les services externes, les différences régionales, les justificatifs d'un secteur réglementé. Puis le renvoi en revue.
- **Fait.** Un texte en anglais de 3 758 caractères (limite du champ : 4 000) dans `docs/APPSTORE.md`, section « Notes pour l'équipe de relecture », avec un tableau qui relie chaque demande à sa section. Il dit ce que le code établit : aucun compte, donc ni identifiants ni suppression de compte (le brief, section 6, et l'étiquette « Données non collectées ») ; aucun contenu partagé, donc ni signalement ni blocage (`Collaboration.isEnabled` à faux, D151) ; des services Apple seulement (CloudKit, StoreKit 2, MapKit, LinkPresentation, EventKit, Speech, Vision, Face ID) et la bibliothèque GRDB sur l'appareil ; aucune différence entre les régions.
- **Pourquoi en anglais.** Les relecteurs d'Apple lisent l'anglais. C'est un texte pour Apple, pas un texte de l'app : le tutoiement de D6 ne s'y applique pas.
- **Reste à faire par Jeff.** L'enregistrement d'écran **sur un iPhone réel** (les vidéos de la fiche viennent du simulateur et ne conviennent pas), puis son lien à coller à la place de `<LINK TO THE RECORDING>`. Le scénario conseillé est dans `docs/APPSTORE.md`.
- **Non vérifié.** Les chemins décrits aux relecteurs (crayon en haut à droite de l'onglet Notes, réglages dans le menu « … ») viennent de la fiche existante et du code, pas d'un passage sur un iPhone. L'accueil de l'app et un achat avec un compte sandbox n'ont pas été rejoués. Les abonnements doivent exister dans App Store Connect et être soumis avec la version (règle 3.1.1). Le type de fichier vidéo accepté par le champ *Attachment* n'est pas vérifié.

### D178. Les tâches qui se répètent apparaissent dans « Terminées » (complète D61)

*Demandé par Jeff le 16 novembre 2026 : une tâche récurrente terminée n'apparaissait jamais dans la liste des terminées. Choix de Jeff : la copie terminée, comme Rappels d'Apple.*

- **Le comportement.** Terminer une tâche qui se répète fait toujours avancer la série à sa prochaine échéance (D61, D145). En plus, la fois qui vient d'être faite s'écrit comme **une tâche terminée ordinaire** (`TaskItem.finishedOccurrence`, appelée par `TaskRepository.setDone`, dans la même écriture que l'avance). Elle apparaît donc dans « Terminées » de la page Tâches, des dossiers et du calendrier, barrée, la plus récente d'abord.
- **Ce que la copie garde :** le titre, les détails, le dossier, la priorité, l'échéance **de cette fois** (pas de la suivante), l'heure et la durée, et la liste telle qu'elle était cochée. La série, elle, repart d'une liste à refaire comme avant.
- **Ce qu'elle ne garde pas :** la répétition (sinon deux séries), les rappels (rien ne doit sonner), la note d'origine (sinon la note compterait deux tâches pour une case liée, D58). Les tâches terminées n'ont plus rien de personnel à synchroniser : la copie voyage comme n'importe quelle tâche, sans nouveau champ ni changement du schéma CloudKit.
- **La dernière fois d'une série qui finit** (D145) se termine comme une tâche ordinaire : pas de copie en plus, la série elle-même passe dans « Terminées ».
- **Limite, la même que dans Rappels.** Rouvrir une copie la remet parmi les tâches ouvertes comme une tâche à part, **sans faire reculer la série**. Cette copie n'a pas de répétition, et la série ne sait pas qu'elle existe. Les vraies occurrences (D100, point 5) ne sont pas faites.
- **Sans échéance** (une tâche qui garde un rythme reçu d'iCloud), la tâche se termine comme une tâche ordinaire, comme avant : pas de copie.
- **Deux appareils.** Une même fois terminée hors ligne sur deux appareils écrit deux copies, en plus des deux avances de D61. Accepté.
- **Les copies déjà passées ne sont pas créées après coup** : seules les fois terminées à partir de cette version apparaissent.
- **Tests.** Cœur (3 nouveaux, 1 changé) : la fois faite apparaît dans les terminées, la copie est ordinaire (champs gardés, répétition, rappels et note d'origine retirés, liste telle que cochée), une copie par fois, rouvrir une copie ne recule pas la série, la dernière fois d'une série qui finit ne laisse pas de copie en plus. Résultat le 16 novembre 2026 : les 565 tests du cœur passent, sauf « 10 000 éléments » (durée de recherche) qui dépasse 200 ms quand toute la suite tourne et passe seul, les 135 de la synchronisation et les 68 de Features passent. **Non vérifié :** l'affichage à l'écran, les parcours d'interface.

### D179. Glisser une tâche sur la ligne d'ajout la range en dernière (complète D101)

*Signalé par Jeff le 16 novembre 2026, avec une vidéo : « le glisser-déposer n'est pas fluide, voire ne marche pas », sur une tâche classique comme sur une tâche qui se répète. Dans la vidéo, la liste du jour du calendrier a quatre tâches, dont deux récurrentes. La tâche qu'on glisse jusqu'à « Ajouter une tâche » revient à sa place au lâcher.*

- **La cause.** Dans une `List`, une tâche ne se dépose que sur les lignes du `ForEach` qui porte `onMove` et `dropDestination` (D102 l'avait déjà vu pour les cases du calendrier). La ligne d'ajout, placée après ce `ForEach`, n'en faisait pas partie : lâchée sur elle ou juste au-dessus, la tâche était refusée et revenait. Seul le bas de la dernière tâche acceptait un dépôt « en dernier ». Ce n'est pas propre aux tâches qui se répètent : la tâche classique avait le même défaut, que les parcours de D101 ne voyaient pas, car ils lâchaient toujours vers le haut.
- **Le correctif.** La ligne d'ajout, et dans le calendrier les prochaines fois grisées d'une tâche qui se répète (D109), entrent dans le même `ForEach` que les tâches (`TaskReordering.Entry`, `TaskReordering.entries`). Déposer sur elles range la tâche en dernière : la position est bornée au nombre de tâches (`TaskReordering.move`). Fait dans les trois listes : liste du jour du calendrier, onglet Tâches, dossier.
- **Essais écartés, à ne pas refaire.** (1) Un `dropDestination` sur la `List` elle-même, ou sur la ligne d'ajout, ou sur un `ForEach` d'une seule ligne autour d'elle : aucun n'est appelé. (2) Changer le type transporté (`.json` en `.data`) pour que le champ de texte ne prenne pas le dépôt : sans effet. (3) `moveDisabled(true)` sur la ligne d'ajout et les prochaines fois : **une ligne qui ne peut pas bouger ne reçoit pas non plus de dépôt**, c'est ce qui bloquait. Elles ne portent donc pas `moveDisabled`.
- **Constaté pendant l'enquête.** Le déplacement dans la liste passe par `onMove`, pas par le `dropDestination` du `ForEach`, qui reste pour le dépôt venu d'ailleurs.
- **Ce que la vidéo montre encore et que ce correctif ne change pas.** La ligne soulevée laisse sa place grisée et les autres lignes ne s'écartent pas sous le doigt. La liste du jour, étroite quand le mois est ouvert, défile quand on approche de ses bords. Un glisser vers le bas qui dépasse la dernière ligne est lâché dans le vide. Sur le simulateur, rien de cela n'est mesurable : **la fluidité sur iPhone reste à juger par Jeff.**
- **Tests.** Interface (5 nouveaux) : lâcher la première tâche sur la ligne d'ajout, dans le calendrier (tâche classique, tâche qui se répète) et dans l'onglet Tâches, elle passe après la dernière. Une tâche qui se répète glissée sur un autre jour de la grille, et rangée dans la liste du jour. Les trois premiers échouent sans le correctif. Les parcours de D101 et D102 et celui du dossier passent toujours.

### D180. Corrections du second audit (précise D140, complète A6 et A33)

*Second audit des 16 et 17 novembre 2026 (`docs/AUDIT-2.md`), corrigé le 17 novembre à la demande de Jeff. Ses choix : pour le CSV, faire comme Apple ; pour la corbeille, l'heure d'iCloud ; pour les droits, retirer la clé d'environnement ; pour la synchronisation (N7), laisser et documenter.*

- **Journal de la base (N1).** `AppDatabase.eraseJournal()` recopie le journal dans la base et le vide (`PRAGMA wal_checkpoint(TRUNCATE)`, jusqu'à cinq essais si une lecture est en cours). Avant, `secure_delete` ne touchait que le fichier principal : le texte d'une note qu'on venait de verrouiller restait dans `minglezy.sqlite-wal`, qui part dans les sauvegardes. Le journal est vidé :
  - quand une note en clair est enregistrée chiffrée (`NoteRepository.save` et `saveEdited`, `seals(_:over:)`) ;
  - quand le texte lu dans ses images est effacé (`protectAttachments`) ;
  - après un changement de mot de passe : l'ancien trousseau restait lisible, et qui connaît l'ancien mot de passe pouvait encore ouvrir les notes avec une sauvegarde ;
  - après chaque effacement définitif de la corbeille (choix, tout, purge) ;
  - à l'ouverture de la base (`AppDatabase.open(at:)`), pour ce qu'une session arrêtée par iOS a laissé.
- **« x » dans les calculs (N2).** Un `x` ou `X` seul, entre ce qui finit un nombre ou un nom et un nombre, est le signe de la multiplication (`MathLexer.multiplicationSigns`). « 12 x 3 = » donne 36, « loyer x 12 = » aussi. `2x`, `x + 1` et `2x(3)` gardent la variable. Entre deux nombres, l'ancienne lecture était toujours une erreur : aucun calcul qui marchait ne change. L'exemple des notes de revue et des remarques des abonnements (`docs/APPSTORE.md`) devient juste avec un build qui contient ce changement. **Pour le build 1, celui qui est en revue, il faut écrire « 12 * 3 = » dans App Store Connect.**
- **Profondeur des calculs (N11).** L'analyseur refuse une expression de plus de 300 niveaux (`MathParser.maximumDepth`, une parenthèse en compte trois). 3 000 parenthèses, « - » ou « √ » imbriqués faisaient déborder la pile du fil principal et fermaient l'app.
- **CSV des tâches (N3), précise D140.** Apple Notes n'exporte pas de CSV. Numbers, sur ce Mac réglé en France, exporte avec « ; » et des décimales à virgule : on fait pareil. Le séparateur est « ; » quand la région écrit les décimales avec une virgule, « , » ailleurs (`TaskExport.separator(for:)`). Les noms des colonnes et les valeurs ne changent pas avec la langue, comme le voulait D140. Tout champ qui contient « , » ou « ; » est mis entre guillemets, quel que soit le séparateur : un « ; » laissé nu faisait passer une formule dans Excel en français. Vérifié dans Excel sur ce Mac : chaque valeur est dans sa colonne, `=1+1` et `HYPERLINK` restent du texte.
- **Corbeille et heure d'iCloud (N4, complète A33).**
  - La synchronisation retient la plus récente des dates que le serveur donne aux éléments reçus et envoyés (`ServerClock`, dans `syncMeta`). Elle l'oublie quand elle s'arrête ou repart de zéro.
  - La purge et la liste de la corbeille ne vont pas au-delà de cette heure plus un jour. Un iPhone à l'horloge avancée n'efface plus ce qui vient d'être supprimé, ni ici ni sur les autres appareils.
  - Sans synchronisation, l'horloge de l'iPhone compte, comme avant : rien ne part ailleurs.
  - Hors ligne longtemps, la corbeille attend le prochain échange pour se vider. Accepté.
- **Droits iCloud (N5).** La clé `com.apple.developer.icloud-container-environment`, ajoutée par le commit `e8420d8`, est retirée. Les builds lancés depuis Xcode utilisent l'environnement Development, TestFlight et l'App Store Production. `Minglezy.entitlements` redevient ce que produit `project.yml`.
- **Siri avant le premier déverrouillage (N8, complète A6).** `Launch` écoute lui-même `protectedDataDidBecomeAvailableNotification` tant que la base n'a pas pu s'ouvrir. Lancée sans fenêtre, l'app n'avait pas de `DatabaseErrorView` pour le faire, et Siri restait sur « Minglezy n'est pas prête ». Sans test possible ici : à essayer sur un iPhone redémarré.
- **Tests stables (N9, N10).**
  - `testCompletingARecurringTaskMovesItToTomorrow` suit D178 : la fois faite est dans « Terminées ».
  - `AppServices.inMemory` donne à chaque test son dossier d'export. Un reverrouillage dans un autre test vidait le dossier commun (`AttachmentStore.forgetOpenedFiles`), et l'export disparaissait. L'app garde le dossier commun.
  - Après la création d'un mot de passe (600 000 tours de PBKDF2), les attentes de `LockTests` passent de 5 à 15 secondes, et le test de Face ID attend la fin du défilement avant de toucher l'interrupteur. Le bouton « Fermer » de la feuille de partage est attendu avant d'être touché.
- **Pictogrammes de l'écran d'abonnement (N12).** Leur largeur suit la taille du texte (`@ScaledMetric`) : en très grand texte, « f(x) » touchait son titre.
- **Laissé tel quel, à vérifier sur deux iPhone (N7).** Un appareil qui rallume la synchronisation pendant qu'un autre supprime les données iCloud peut recréer la zone et tout renvoyer. Les deux demandes se contredisent, et recréer la zone respecte celle de l'appareil qui vient d'allumer.
- **À corriger plus tard** (liste, pistes et fichiers dans `docs/AUDIT-2.md`, section « À corriger »). Aucun ne bloque la sortie.
  1. N6 : le numéro de build (`CURRENT_PROJECT_VERSION`, encore 1) est à passer au suivant d'App Store Connect avant la prochaine archive. L'IPA de `build/export` n'a pas D176 à D180. Relancer la suite d'interface complète avant d'archiver.
  2. N13 : chaque geste réservé relit l'App Store, et hors ligne un abonné peut attendre.
  3. N13 : un achat en attente (« Demander à acheter ») ne montre aucun message.
  4. N13 : copier une ligne déjà calculée donnerait sans doute des calculs sans abonnement. Non essayé.
  5. N7 : voir le point précédent, à vérifier sur deux iPhone.
- **Tests.**
  - Cœur, 15 nouveaux : le journal sur une vraie base dans un fichier (6, dont un à trois chemins d'effacement), le « x » et la profondeur des calculs (2), le séparateur et les guillemets du CSV (2), la corbeille et l'heure d'iCloud (5). Synchronisation, 1 nouveau : l'heure du serveur retenue est la plus récente, et s'oublie.
  - Cinq appels changés : les tests qui vérifient la virgule du CSV fixent la région `en_US`.
  - Interface : 1 nouveau (« 12 x 3 = » tapé au clavier donne 36), 1 mis à jour (D178), 3 stabilisés.
  - Échouent sans la correction, vérifié en la retirant puis en la remettant : les 6 tests du journal (8 cas sur 8), les 2 tests de la corbeille qui comptent, le « x » (erreur de syntaxe). Avant la correction, la profondeur faisait planter le processus de test. Le CSV a été ouvert dans Excel avant et après.
- **Résultat le 17 novembre 2026.** Tests du paquet : 580, 163, 136 et 68, tous verts. `MinglezyStoreTests` : 13 sur 13. Interface : 33 sur 33 (lancement, verrou, notes, Plus, réglages, tâche qui se répète). Build Release sans erreur. La suite d'interface complète, environ 250 tests et 5 heures, n'a pas été relancée.

## Leçons d'interface à retenir

- Une pile `overlay(alignment: .bottom)` dont le contenu est `VStack(alignment: .trailing)` se réduit à la largeur de son contenu et se **centre** : donner `frame(maxWidth: .infinity, alignment: .trailing)`. Un test de position l'attrape, une capture l'a révélé.
- Une `UIToolbar` en accessoire de clavier range sous « … » tout ce qui dépasse sept boutons, sans avertir. Un menu `UIMenu` trop long sort de l'écran : ses derniers éléments existent mais restent hors de portée.
- UIKit ne reprend pas un attribut personnalisé de `typingAttributes` de façon fiable : le style de saisie se déduit du texte autour du curseur, et celui d'un paragraphe vide, du paragraphe d'avant. Dans une cellule de tableau, le style choisi sans sélection est gardé à part puis appliqué au texte tapé.
- Un `UIMenu` qui s'ouvre vers le haut montre son premier élément en bas. Ses éléments hors écran n'existent pas pour l'accessibilité tant qu'on ne l'a pas fait défiler : un test doit le faire défiler avant de les chercher.
- Un appel à `UNUserNotificationCenter` peut bloquer : jamais sur le chemin d'une écriture en base ou d'une synchronisation (D39).
- Une vue SwiftUI qui n'affiche rien n'exécute jamais son `.task`. Un écran qui attend son premier chargement avant d'afficher quoi que ce soit restait donc blanc pour toujours, on l'a vu sur l'onglet Tâches. Les écrans gardent toujours un contenu, même transparent, pendant le chargement.
- `xcodegen generate` réécrit le projet Xcode sans `DEVELOPMENT_TEAM`, que Jeff a réglé à la main dans Xcode, et change trois types de fichiers sans importance. Après une régénération, relire `git diff Minglezy.xcodeproj` et ne garder que l'ajout des nouveaux fichiers, ou ajouter l'équipe à `project.yml`.
- `.searchable` posé sur une `TabView` ne reste pas à l'onglet `.search` : le champ apparaît aussi en haut des autres onglets (D136).
- xcodegen met iPhone et iPad sur une cible d'app même si le projet dit iPhone : régler `TARGETED_DEVICE_FAMILY` dans les réglages de la cible (D130).
- Dans un `TextField` sur plusieurs lignes (`axis: .vertical`), Retour ajoute une ligne : filtrer le saut de ligne dans la liaison pour en faire « passer à la suite » (D134). XCUITest le voit toujours comme un `textField`.
- Un bouton de menu dont le libellé n'est pas un `Label` perd son identifiant d'accessibilité : garder `Label { titre; sous-titre } icon: { … }` (D138).
- Présenter un contrôleur UIKit depuis le premier contrôleur de la chaîne des répondeurs échoue sans bruit quand la vue est dans une pile SwiftUI : partir de la racine de la fenêtre et du dernier écran présenté (D131).
- Après `xcodegen generate`, `Info.plist` est aussi réécrit dans un autre ordre : le restaurer et ne changer que la ligne voulue (D140).
- Une langue de développement (`en`) différente de la langue source d'un catalogue (`fr`) bloque l'export des chaînes : « Project has development language en but .xcstrings has sourceLocale fr ». Un module de package passé en framework dynamique peut laisser un vieux `MinglezyCore.swiftmodule` dans `DerivedData/…/Products` qui masque le nouveau (« cannot find type ») : le supprimer, ou nettoyer le dossier de build (D140).
- Un en-tête de section de `List` (`Section { } header:`) peut se couper sur une ligne et se griser, même avec `.foregroundStyle(.primary)` : un grand titre va dans une rangée sans fond (`.listRowBackground(Color.clear)`). Cette rangée garde les coins arrondis de la carte, qui rognent la première lettre de sa dernière ligne sans marge en bas (D143).
- Dans une `List`, un dépôt n'est reçu que sur les lignes d'un `ForEach` qui porte `dropDestination`, et une ligne marquée `moveDisabled` n'est pas une destination. Pour qu'une zone (ligne d'ajout, prochaines fois) accepte le glisser « en dernier », elle fait partie du même `ForEach` que les tâches, sans `moveDisabled` (D179).
- `ViewThatFits` compare la taille idéale des vues : un texte avec `minimumScaleFactor` n'y tient jamais mieux. Pour proposer une version plus petite, borner sa taille de texte (`.dynamicTypeSize(...DynamicTypeSize.xLarge)`). Une rangée de liste hors écran n'existe pas pour XCUITest tant qu'on n'a pas fait défiler (D143).

### D181. Le produit est livré en version 1.0.1

*Statut communiqué par Jeff le 29 novembre 2026.*

- **Fait.** Le produit Minglezy est livré et la version **1.0.1** est en production sur l'App Store.
- **Validation terrain.** La version en production a été testée sur un iPhone.
- **Conséquence documentaire.** Les audits et les checklists de soumission antérieurs restent utiles comme historique et pour les prochaines versions, mais ils ne décrivent plus une version en attente de publication.
