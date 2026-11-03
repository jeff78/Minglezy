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

*Validée le 3 novembre 2026. Remplace le modèle de la section 8 du brief.*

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
