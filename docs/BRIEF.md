# Minglezy — Brief produit et technique

> **Tout organiser. Sans complication.**
> Une seule application iPhone pour les notes, idées, projets, tâches et documents.

---

> **État au 29 novembre 2026.** Ce brief est le point de départ, il n'est plus mis à jour ligne par ligne. Les décisions de `docs/DECISIONS.md` priment, et l'état actuel de l'app est résumé dans le [README](../README.md). Les jalons 0 à 8 sont faits. La version **1.0.1 est en production sur l'App Store**, testée sur iPhone. Principaux écarts avec ce qui est écrit plus bas :
>
> | Le brief dit | L'app, aujourd'hui | Décision |
> |---|---|---|
> | iOS 18 minimum | iOS 26 minimum, iPhone seul | D1, D130 |
> | Dossiers **et** projets | Des dossiers seulement, un seul niveau | D4, D56 |
> | Onglets Accueil, Tâches, Espaces, Recherche | Dossiers, Notes, Tâches, Recherche | D64 |
> | Bouton (+) flottant | Un bouton dans la barre du haut de chaque onglet | D131 |
> | Interface en français, anglais plus tard | Quinze langues, l'anglais américain en repli | D140 à D143 |
> | Suggestion de dossier ou de projet | Retirée. Restent « Transformer en tâches » et l'échéance détectée | D126 |
> | Pièces jointes limitées aux images, notes vocales, scan, PDF en phase 2 | Faits : photos, vidéos, sons, fichiers, lieux, scans, dessins, PDF annotés, transcription (Plus) | D83 à D87, D123 |
> | Siri et Raccourcis en phase 2 | Faits, avec Spotlight | D122 |
> | Export Markdown et CSV | Aussi le PDF d'une note | D120 |
> | Fonctions Plus : IA, notes vocales, scan, tâches récurrentes, historique… | Dix fonctions : notes verrouillées, dossiers intelligents, recherche dans les images et les PDF, plusieurs rappels, listes intelligentes, blocs de temps, répétitions personnalisées, calculs, graphiques, transcription. Pas d'IA | D127 à D129, D145 |
> | Collaboration hors périmètre | Écrite puis fermée par un interrupteur, hors de la V1 | D113 à D118, D151 |

---

## 0. Ton rôle et ta façon de travailler

Tu es le développeur principal de Minglezy. Tu construis le MVP décrit ci-dessous, étape par étape, en **Swift natif pour iPhone**.

Règles de travail :

1. **Avant d'écrire du code**, lis tout ce brief, puis réponds aux points de la section 14 « Questions ouvertes » avec tes recommandations, et attends ma validation.
2. **Avance jalon par jalon** (section 13). Ne commence pas le jalon suivant tant que le précédent n'est pas démontrable, testé et validé par moi.
3. **Ne développe rien qui figure dans « Hors périmètre »** (section 5), même si c'est simple. Si une idée te semble indispensable, propose-la au lieu de l'implémenter.
4. **Petits commits** clairs, un sujet par commit.
5. Quand un choix technique n'est pas tranché ici, choisis l'option la plus simple qui respecte les principes de la section 3, et explique-la en une phrase.
6. Privilégie les frameworks Apple ; n'ajoute une dépendance tierce que si elle apporte un gain net, et justifie-la dans `docs/DECISIONS.md`.
7. Tiens à jour un `README.md` (prérequis Xcode, lancement, tests) et un fichier `docs/DECISIONS.md` (décisions techniques prises et pourquoi).

---

## 1. Vision

La promesse faite à l'utilisateur :

- J'ouvre l'application et **j'écris immédiatement**.
- Mes informations **s'organisent simplement**, sans que je doive construire un système.
- Je **retrouve tout** en quelques secondes.
- Je **transforme une idée** en tâche ou en projet en un geste.
- Mes données sont **disponibles hors ligne** et **exportables**.

### Positionnement face à Notion

Minglezy ne concurrence pas Notion sur le nombre de fonctionnalités. Sa boucle centrale est :

**Capturer → Organiser → Agir**

| Étape | Ce que fait l'utilisateur | Ce que fait Minglezy |
|---|---|---|
| Capturer | Note, tâche, photo, lien | Ouvre directement un écran de saisie, sans choix préalable |
| Organiser | Accepte ou ignore une suggestion | Suggère un dossier ou un projet, sans jamais l'imposer |
| Agir | Retrouve, transforme une note en tâche | Recherche rapide, conversion note ↔ tâche |

Avantage hors ligne : il ne s'agit pas d'offrir « un mode hors ligne » (Notion en propose un partiel), mais de garantir que **tout l'espace de l'utilisateur est en permanence lisible et modifiable sans réseau**, parce que l'application est local-first.

Avantage natif : une app Swift pure, rapide, qui respecte les conventions iOS (gestes, Dynamic Type, mode sombre, feuille de partage) et donne une impression de « vraie app Apple ».

---

## 2. Utilisateurs cibles

Le produit est généraliste ; les modèles de départ permettent de l'adapter. Priorité au MVP : **étudiants, salariés, freelances**.

| Public | Besoin principal | Modèle de départ associé |
|---|---|---|
| Étudiants | Cours, notes, révisions | « Études » |
| Salariés | Tâches, réunions, documents | « Travail » |
| Freelances / entrepreneurs | Clients, projets, idées | « Projets » |
| Grand public | Vie perso, listes | « Personnel » |

---

## 3. Principes produit (non négociables)

Chaque fonctionnalité doit respecter ces principes. En cas de doute, ils priment sur le reste du brief.

| Principe | Critère vérifiable |
|---|---|
| Ouverture instantanée | Depuis un démarrage à froid, on peut taper du texte dans une nouvelle note en moins de 1 s sur un iPhone de 3 ans |
| Zéro configuration obligatoire | Aucun écran bloquant (compte, modèle, permissions) avant la première note |
| Interface sans surcharge | Au maximum 4 onglets ; aucune option avancée visible par défaut |
| Navigation au pouce | Toutes les actions principales sont dans la moitié basse de l'écran |
| Local-first | Toute action (créer, modifier, supprimer, rechercher) fonctionne sans réseau, sans indicateur de chargement |
| Recherche rapide | Résultats en moins de 200 ms pour 10 000 éléments |
| Pas d'enfermement | Export complet possible à tout moment |
| Aucune perte de données | Un conflit de synchronisation ne doit jamais effacer silencieusement du contenu |
| Conforme iOS | Respect des Human Interface Guidelines d'Apple ; aucune interface qui imite Android ou le web |
| Gratuit vraiment utile | Aucun écran payant avant la première note ; tout le MVP reste gratuit et sans limite (voir section 12) |

---

## 4. Périmètre du MVP

- **Plateforme** : iPhone uniquement (pas d'iPad, de Mac, d'Android ni de web pour l'instant).
- **Version minimale** : iOS 18 (à confirmer, voir section 13).
- **Langue** : interface en français, chaînes dans un String Catalog (`Localizable.xcstrings`) pour pouvoir ajouter l'anglais ensuite.

| Fonctionnalité | Contenu du MVP | Critère d'acceptation |
|---|---|---|
| Accueil | Notes récentes, tâches du jour / en retard, favoris | S'affiche instantanément depuis la base locale |
| Création rapide | Bouton (+) toujours visible : note (par défaut), tâche ou photo | Un appui ouvre une note vide avec le clavier actif |
| Notes | Titre, texte, titres, listes à puces, cases à cocher, images, liens | Sauvegarde automatique, sans bouton « Enregistrer » |
| Tâches | Titre, date d'échéance, priorité (3 niveaux), statut (à faire / fait), rappel | Le rappel déclenche une notification locale, même hors ligne |
| Conversion | Note → tâche, ligne cochable → tâche, élément → projet | Le contenu d'origine est conservé et relié |
| Dossiers | Créer, renommer, supprimer, déplacer un élément (un niveau d'imbrication max au MVP) | Déplacement en 2 gestes maximum |
| Projets | Espace qui regroupe notes et tâches, avec un statut (actif / terminé) | Vue projet : tâches ouvertes en haut, notes en dessous |
| Favoris | Épingler n'importe quel élément | Visibles sur l'accueil |
| Recherche | Titres et contenu des notes et tâches, plein texte | Fonctionne hors ligne, insensible aux accents (« ecole » trouve « école ») |
| Corbeille | Suppression récupérable pendant 30 jours | Restauration en un geste |
| Synchronisation | Via le compte iCloud de l'utilisateur, **sans compte Minglezy à créer** | Après réinstallation ou sur un nouvel iPhone, toutes les données reviennent |
| Hors ligne | Lecture et modification de tout le contenu | Modifications envoyées automatiquement au retour du réseau |
| Export | Toutes les notes en Markdown (+ images) dans une archive `.zip` ; tâches en Markdown ou CSV | Fichier proposé via la feuille de partage iOS (`ShareLink`) |
| Thème | Clair / sombre selon le système | — |

### Organisation assistée (version MVP)

Au MVP, les suggestions sont **locales et basées sur des règles simples**, sans IA ni appel réseau :

- mots-clés du titre qui correspondent à un nom de dossier ou de projet existant ;
- dossier ou projet utilisé le plus récemment ;
- présence de cases à cocher → proposer « Transformer en tâches » ;
- présence d'une date dans le texte (détectée avec `NSDataDetector`) → proposer « Créer une tâche avec échéance ».

La suggestion s'affiche discrètement (bandeau ou puce), une seule à la fois, et peut être ignorée sans conséquence. Prévois un protocole `SuggestionProvider` pour pouvoir brancher plus tard une IA embarquée (par exemple le framework Foundation Models d'Apple).

---

## 5. Hors périmètre (ne pas développer)

- Collaboration et partage (temps réel ou non), listes partagées
- Bases de données relationnelles, propriétés personnalisées, formules
- Automatisations
- Tableaux de bord personnalisables
- API publique, marketplace de modèles
- iPad, Mac, Apple Watch, Android, web
- Widgets, raccourcis Siri / App Intents, extension de partage : **phase 2** (très alignés avec la capture rapide, donc à prévoir dans l'architecture)
- Notes vocales, scan de documents, pièces jointes autres qu'images (PDF, etc.) : **phase 2**
- IA : **phase 2**
- Abonnement Minglezy Plus et ses fonctions : **jalon 8, après le MVP** (voir section 12). L'architecture du MVP doit cependant permettre de l'ajouter sans refonte.

---

## 6. Parcours de premier lancement

1. **Bienvenue** : un seul écran, une phrase, un bouton « Commencer ». Pas de formulaire, pas de compte.
2. **Modèle (facultatif)** : Personnel, Études, Travail, Projets, ou « Espace vide ». Un modèle crée seulement quelques dossiers et une note d'exemple ; il peut être ignoré.
3. **Première note** : l'utilisateur arrive directement dans une note vide, clavier ouvert.
4. **Première suggestion** : à la sortie de la note, Minglezy propose de la classer ou de la transformer en tâche.
5. **Permission de notifications** : demandée uniquement au moment où l'utilisateur ajoute son premier rappel, jamais au lancement.
6. **Synchronisation** : automatique si l'utilisateur est connecté à iCloud. Sinon, l'app fonctionne normalement en local, et un message discret dans les réglages explique comment activer la sauvegarde iCloud.

Objectif : l'utilisateur obtient de la valeur **avant** d'avoir configuré quoi que ce soit.

---

## 7. Architecture technique

Architecture **local-first** : l'application lit et écrit uniquement dans une base locale ; la synchronisation iCloud tourne en arrière-plan.

### Stack recommandée

| Couche | Choix | Raison |
|---|---|---|
| Langage | **Swift 6**, concurrence stricte activée | Sécurité des threads vérifiée à la compilation |
| Interface | **SwiftUI** + Observation (`@Observable`) ; UIKit seulement si nécessaire (éditeur) | Standard Apple actuel |
| Base locale | **SQLite via GRDB.swift** (migrations versionnées) | Contrôle total du schéma, FTS5, performances, testable |
| Recherche | **SQLite FTS5** avec normalisation des accents (tokenizer `unicode61 remove_diacritics`) | Plein texte rapide et hors ligne, ce que SwiftData ne fournit pas |
| Synchronisation | **CloudKit** (base privée) via **`CKSyncEngine`** | Gratuit, pas de serveur ni de compte à gérer, file d'attente hors ligne gérée par le système |
| Éditeur de notes | `UITextView` (TextKit 2) intégré dans SwiftUI, sur un modèle de blocs ; à valider au jalon 1 | Titres, listes, cases à cocher et images avec un contrôle fin |
| Notifications | `UserNotifications` (notifications locales programmées) | Rappels sans réseau |
| Achats | **StoreKit 2** (`SubscriptionStoreView`) — jalon 8 | Abonnements natifs, sans serveur |
| Images | `PhotosPicker` + appareil photo ; fichiers dans le conteneur de l'app ; synchronisées comme `CKAsset` | Disponibles hors ligne |
| Tests | **Swift Testing** pour la logique ; **XCUITest** pour quelques parcours de bout en bout | — |
| Qualité | SwiftLint + swift-format ; CI avec **Xcode Cloud** (le dépôt est sur GitLab, Xcode Cloud s'y connecte) | Builds et TestFlight automatisés |

### Pourquoi GRDB plutôt que SwiftData

SwiftData avec la synchronisation CloudKit automatique est plus rapide à démarrer, mais il n'offre pas de recherche plein texte, il impose des contraintes au schéma (pas de contraintes d'unicité, toutes les relations optionnelles) et laisse peu de contrôle sur les conflits. Or la recherche et l'absence de perte de données sont des principes non négociables. Si tu juges que SwiftData suffit, argumente-le dans ta réponse à la section 14.

### Organisation du code

Un projet Xcode `Minglezy` avec des packages Swift locaux :

- `MinglezyApp` (cible app) : point d'entrée, navigation, écrans ;
- `MinglezyCore` : modèles, base GRDB, migrations, requêtes, recherche ;
- `MinglezySync` : moteur `CKSyncEngine`, isolé derrière un protocole et testable sans réseau ;
- `MinglezyEditor` : éditeur de notes ;
- `MinglezyFeatures` : un dossier par domaine (`Notes`, `Tasks`, `Folders`, `Projects`, `Search`, `Onboarding`) ;
- `MinglezyUI` : composants partagés, couleurs, typographie ;
- `MinglezyStore` (jalon 8) : StoreKit 2 et droits d'accès Minglezy Plus.

Les vues ne touchent jamais au réseau : elles lisent et écrivent en local uniquement (observation de la base via `ValueObservation` de GRDB).

---

## 8. Modèle de données (point de départ)

Toutes les tables synchronisées ont :
`id` (UUID généré sur l'appareil), `createdAt`, `updatedAt`, `deletedAt` (suppression logique), plus les métadonnées CloudKit nécessaires (`ckSystemFields` pour l'enregistrement encodé).

| Table | Champs principaux |
|---|---|
| `folder` | `name`, `parentId` (nul ou un dossier), `sortOrder` |
| `project` | `name`, `status` (active / done), `folderId`, `color` |
| `note` | `title`, `blocks` (JSON du modèle de blocs : paragraphe, titre, puce, case à cocher, image), `plainText` (pour la recherche et l'export), `folderId`, `projectId`, `isFavorite` |
| `task` | `title`, `details`, `dueAt`, `reminderAt`, `priority` (1–3), `status`, `completedAt`, `folderId`, `projectId`, `sourceNoteId`, `isFavorite` |
| `attachment` | `noteId`, `localFileName`, `mimeType`, `width`, `height` |
| `searchIndex` | table virtuelle FTS5 alimentée par des triggers sur `note` et `task` |

Règle : un élément appartient à **au plus un dossier et au plus un projet**.

---

## 9. Synchronisation et conflits

- Mono-utilisateur, plusieurs appareils du même compte iCloud.
- Toute écriture locale est signalée à `CKSyncEngine` (changements en attente), qui les envoie dès que le réseau est disponible.
- Conflits (`serverRecordChanged`) :
  - **tâches, dossiers, projets** : dernière écriture gagnante **par champ** ;
  - **notes** : si le même contenu a été modifié sur deux appareils hors ligne, conserver les deux versions (« Note (copie en conflit) ») plutôt que d'en perdre une.
- Gérer les cas : pas de compte iCloud, compte changé, quota iCloud plein. L'app doit continuer à fonctionner en local dans tous ces cas.
- Le moteur de synchronisation doit être couvert par des tests automatisés via un faux `CKSyncEngine` (hors ligne → modifications → reconnexion, conflits, suppressions).

---

## 10. UX et interface

- `TabView` à 4 onglets : **Accueil · Tâches · Espaces** (dossiers + projets) **· Recherche** (onglet avec le rôle `.search`).
- Bouton de création (+) flottant, toujours accessible au pouce ; un appui long propose note, tâche ou photo.
- Gestes natifs : balayer une tâche pour la terminer (`swipeActions`), balayer un élément pour le déplacer ou le supprimer, menus contextuels par appui long.
- Retours haptiques légers sur les actions clés (tâche terminée, élément déplacé).
- Accessibilité : Dynamic Type, VoiceOver (labels sur tous les contrôles), contrastes suffisants, zones tactiles d'au moins 44 pt.
- Style sobre et natif : matériaux et typographie système, une couleur d'accent, aucune décoration inutile.

---

## 11. Sécurité, confidentialité et App Store

- Données stockées avec la protection de fichiers iOS (`completeUntilFirstUserAuthentication`, pour permettre la synchronisation en arrière-plan).
- Données synchronisées uniquement dans la base **privée** CloudKit de l'utilisateur ; Minglezy n'a aucun serveur.
- Réglage « Supprimer mes données iCloud » qui efface la zone CloudKit de l'utilisateur.
- Manifeste de confidentialité (`PrivacyInfo.xcprivacy`) et étiquettes de confidentialité App Store à jour.
- Aucune analytique au MVP, ou seulement des événements anonymes, désactivables.
- Prévoir l'icône, l'écran de lancement, les captures d'écran et la fiche App Store au jalon 7.

---

## 12. Monétisation

### Principes

- **Tout le MVP reste gratuit, sans limite** de nombre de notes, tâches, dossiers ou projets. Limiter l'usage de base contredirait la promesse « tout organiser sans complication ».
- **La synchronisation iCloud et l'export restent gratuits.** CloudKit ne coûte rien à Minglezy (le stockage utilise le quota iCloud de l'utilisateur), et faire payer l'accès à ses propres données contredirait le principe « pas d'enfermement ». C'est aussi un argument face aux concurrents qui font payer la synchronisation.
- **Aucun écran payant** pendant le premier lancement ni avant la première note. L'écran d'abonnement n'apparaît que lorsque l'utilisateur touche une fonction Plus, ou depuis les réglages.
- **Fin d'abonnement sans perte** : l'utilisateur garde la lecture et l'export de tout ce qu'il a créé avec les fonctions Plus ; seules les nouvelles actions Plus sont bloquées.

### Modèle : freemium + abonnement « Minglezy Plus »

| Offre | Contenu |
|---|---|
| **Minglezy** (gratuit) | Toutes les fonctionnalités du MVP (section 4), synchronisation iCloud et export compris |
| **Minglezy Plus** (abonnement) | Fonctions avancées, ajoutées progressivement après le MVP |

Fonctions candidates pour Minglezy Plus (à prioriser avec moi) :

- organisation par IA embarquée : classement automatique, résumé, extraction des tâches d'une note (framework Foundation Models, sur l'appareil, donc sans coût serveur) ;
- notes vocales avec transcription ;
- scan de documents et pièces jointes PDF ;
- tâches récurrentes et rappels avancés ;
- historique des versions d'une note ;
- widgets avancés, thèmes et icônes d'app personnalisées.

### Prix (hypothèses à tester)

| Formule | Prix indicatif |
|---|---|
| Mensuel | 2,99 € |
| Annuel | 24,99 € (environ 30 % d'économie) |
| Essai | 7 jours gratuits sur l'annuel (offre d'introduction App Store) |
| Achat à vie | À tester plus tard, éventuellement |

Adhérer au **App Store Small Business Program** (commission Apple réduite à 15 %).

### Implémentation

- **StoreKit 2** avec les vues natives `SubscriptionStoreView` / `StoreView`.
- Un service `EntitlementService` (package `MinglezyStore`) est la seule source de vérité sur le statut Plus. Les fonctionnalités l'interrogent, jamais StoreKit directement.
- Vérification des droits sur l'appareil (`Transaction.currentEntitlements`, écoute de `Transaction.updates`), sans serveur au départ.
- Fichier de configuration StoreKit (`.storekit`) pour tester les achats dans le simulateur et dans les tests automatisés, sans compte sandbox.
- Exigences App Store (règle 3.1.2) : bouton « Restaurer les achats », accès à la gestion de l'abonnement, prix et durée clairement affichés, liens vers les CGU et la politique de confidentialité sur l'écran d'abonnement.
- Mesure : sans analytique personnelle, suivre les conversions, essais et renouvellements dans App Store Connect.

### Calendrier

- La bêta TestFlight est entièrement gratuite.
- Minglezy Plus est lancé au jalon 8, quand au moins une fonction Plus à forte valeur est prête.

---

## 13. Jalons de livraison

Chaque jalon se termine par : une démo sur simulateur ou iPhone, des tests qui passent, une mise à jour du README et de `docs/DECISIONS.md`.

| # | Jalon | Résultat démontrable |
|---|---|---|
| 0 | Socle | Projet Xcode + packages locaux, Swift 6, SwiftLint, tests, Xcode Cloud, `TabView`, GRDB + migrations |
| 1 | Notes locales | Créer / éditer / supprimer une note riche, sauvegarde automatique, accueil avec récents |
| 2 | Tâches | Tâches avec échéance, priorité, rappel (notification locale), conversion note → tâche |
| 3 | Organisation | Dossiers, projets, favoris, déplacement, corbeille |
| 4 | Recherche | Recherche plein texte FTS5, insensible aux accents |
| 5 | Synchronisation iCloud | `CKSyncEngine`, images en `CKAsset`, conflits, cas sans iCloud |
| 6 | Premier lancement | Onboarding, modèles, suggestions locales |
| 7 | Export et publication | Export Markdown / CSV, accessibilité, performances, fiche App Store, version diffusée |
| 8 | Minglezy Plus (après le MVP) | StoreKit 2, `EntitlementService`, écran d'abonnement, première fonction Plus, tests avec le fichier `.storekit` |

---

## 14. Questions ouvertes (à traiter avant de coder)

Donne ta recommandation argumentée pour chacune :

1. **Version minimale d'iOS** : iOS 18 ou plus récente ? Quelle part d'utilisateurs perd-on, et quelles API gagne-t-on ?
2. **Persistance** : GRDB + `CKSyncEngine` (recommandé ici) ou SwiftData + CloudKit ? Tiens compte du risque d'une future version Android ou web, qui ne pourrait pas utiliser CloudKit.
3. **Éditeur riche** : `UITextView` / TextKit 2 sur un modèle de blocs, `TextEditor` SwiftUI avec `AttributedString`, ou une bibliothèque tierce ? Critères : cases à cocher, images, performances, fiabilité.
4. **Dossier vs projet** : deux concepts distincts, ou un projet est-il simplement un dossier « avec objectif et tâches » ? Lequel est le plus simple à comprendre pour l'utilisateur ?
5. **Lancement public** : publier le MVP gratuitement sur l'App Store dès le jalon 7, ou attendre que Minglezy Plus soit prêt (jalon 8) ? Quelle première fonction Plus offre le meilleur rapport valeur perçue / effort ?

---

## 15. Définition de « MVP terminé »

- Tous les critères d'acceptation de la section 4 sont vérifiés.
- Les principes de la section 3 sont mesurés et respectés.
- Un utilisateur peut : installer l'app depuis l'App Store, écrire une note sans rien configurer, créer une tâche avec rappel, ranger dans un dossier, retrouver par recherche, travailler en mode avion, supprimer puis réinstaller l'app et retrouver toutes ses données via iCloud, et tout exporter.
- Le produit est livré. La version 1.0.1 est en production sur l'App Store et a été testée sur iPhone.
- Les fonctions sont découpées de façon à pouvoir réserver une fonction à Minglezy Plus sans refonte.
