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
- **À prévoir :** pour la fusion « par champ » au jalon 5, conserver la dernière version synchronisée de chaque enregistrement (ancêtre commun). La colonne est prévue dès le schéma initial.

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
