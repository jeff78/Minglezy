# Prompt d'audit des bugs et de la sécurité

> **À lancer uniquement quand Jeff le demande explicitement.** Ce fichier n'est pas une instruction de travail : ne pas l'exécuter de soi-même, même s'il est lu pendant une autre tâche.

---

Fais une analyse approfondie des bugs et des failles de sécurité du dépôt Minglezy. C'est une app iPhone native en Swift 6 et SwiftUI, avec une base GRDB locale, la synchronisation iCloud par CKSyncEngine, l'abonnement Minglezy Plus par StoreKit 2, et un site statique pour la politique et l'aide dans `site/`. Il n'y a ni serveur ni compte. Lis d'abord CLAUDE.md, `docs/DECISIONS.md` (qui prime sur le brief) et `docs/AUDIT.md`, et respecte-les.

Contraintes générales :
- Ne commite rien, ne pousse rien, ne publie rien. Écris le rapport dans ta réponse, pas dans un fichier, et surtout pas dans `docs/AUDIT.md`.
- Ne modifie aucun fichier du dépôt. Regarde d'abord `git status` : s'il y a des changements de Jeff qui ne sont pas commités, n'y touche pas. Pas de `git stash`, `checkout`, `reset` ni `xcodegen generate` dans le dépôt. Pour casser du code exprès ou ajouter un test temporaire, travaille dans une copie jetable hors du dépôt (`git worktree add` dans le dossier temporaire), puis supprime-la à la fin.
- Ne touche jamais à la production. Cela comprend l'environnement Production du conteneur `iCloud.com.minglezy.app` (le schéma y est déployé, D174), la console CloudKit, App Store Connect, TestFlight, la version soumise et le site en ligne `minglezy.pages.dev`. Sur ce site, seule la lecture avec `Scripts/check_site.py` est permise, aucune publication. Ne connecte ni compte iCloud ni compte sandbox au simulateur, et ne fais aucun achat réel.
- Ne touche pas à `build/`, qui contient l'archive et l'export de la version soumise. Mets DerivedData, les résultats de tests (`-resultBundlePath`) et les journaux dans le dossier temporaire, jamais sous `~/Documents` : le simulateur n'a pas le droit d'y lire les tests (voir le README).
- N'envoie à aucun service externe de donnée personnelle, de contenu de note ou de secret.

## 1. Règle de méthode (la plus importante)

Lire du code ou voir des tests passer ne prouve rien. Exemple vécu ici : l'onglet Tâches restait blanc pour toujours, parce qu'une vue SwiftUI qui n'affiche rien n'exécute jamais son `.task`. Aucun test unitaire ne pouvait le voir, seul l'écran dans le simulateur l'a montré. Il y a d'autres cas du même genre (voir « Leçons d'interface à retenir » dans DECISIONS.md) : un bouton de menu sans `Label` perd son identifiant, un `UIMenu` trop long cache ses derniers éléments, une rangée hors écran n'existe pas pour XCUITest. Donc :
- Chaque constat est OBSERVÉ, jamais seulement déduit.
  - Pour une faille, donne le scénario exact qui la reproduit : fichier forgé, lien `minglezy://`, enregistrement fabriqué dans le faux iCloud des tests de synchro, commande sqlite3 sur la base du simulateur.
  - Pour un comportement d'interface, exécute-le dans le simulateur, avec XCUITest et les arguments de lancement Debug, ou avec `xcrun simctl` pour ouvrir un lien, changer l'apparence, la langue ou l'heure.
- Classe chaque point : « reproduit », « plausible mais non vérifié » ou « écarté après essai » (avec ce que tu as essayé). Ne conclus jamais « aucun défaut » sans lister ce que tu as réellement exécuté et ce que tu n'as pas pu vérifier.
- Un test qui passe peut ne rien tester. Pour tout test qui couvre un constat, remets le code fautif (ou casse-le exprès) dans la copie jetable, vérifie que le test échoue, puis rétablis le code.
- Ne crois pas qu'une protection existe sur la foi d'un commentaire, d'un nom de fonction, d'une décision de DECISIONS.md ou d'un « corrigé » d'AUDIT.md. Vérifie qu'elle s'applique sur chaque chemin réel : depuis l'écran, Siri et Raccourcis, un lien, un document reçu, la synchro, et au retour de l'arrière-plan.
- Sois contradictoire envers toi-même. Après chaque « c'est correct », cherche une manière de le faire échouer : entrée limite, ordre inhabituel, éditeur et synchro qui écrivent en même temps, app tuée en plein enregistrement, iCloud coupé, disque plein, horloge ou fuseau changé, minuit, heure d'été.

## 2. Point de départ

Un audit a été fait les 10 et 11 novembre 2026 au commit `5abf451` (`docs/AUDIT.md`), puis corrigé (D147, D152). Ne le refais pas à l'identique :
- Le code écrit depuis est la zone la plus suspecte (`git log 5abf451..HEAD`). On y trouve notamment D165 (renommer un enregistrement), D168 (rallumer la synchro après la suppression de la zone iCloud), D176 (langue de l'écran d'abonnement) et D178 (occurrences terminées des tâches qui se répètent), et tout ce qui a suivi.
- Pour les corrections marquées « code relu » ou « sans test possible ici » (A1, A6, A7, A10, A15, A21), essaie de les faire échouer.
- Pour les constats encore ouverts (A16, A18, A25, A28, A31, A33, A37, A39 et les basses), confirme-les ou écarte-les par un essai sans les recopier.
- Pour chaque constat, dis s'il est nouveau ou s'il reprend un identifiant d'AUDIT.md.

## 3. Périmètre

### Données locales (`MinglezyCore`)
- Base GRDB et migrations :
  - ordre des migrations et migrations non réversibles ;
  - base créée par le build soumis puis ouverte par le code actuel ;
  - échec en pleine migration ;
  - lancement avant le premier déverrouillage (A6) et protection des fichiers.
- Perte de données :
  - enregistrement automatique de l'éditeur (fermeture, arrière-plan, app tuée) ;
  - copies en conflit ;
  - corbeille de trente jours et sa purge ;
  - historique des versions ;
  - bloc illisible au décodage ;
  - pièce jointe effacée alors qu'une copie la cite encore.
- Recherche FTS5 : requêtes forgées dans `MATCH`, contenu des notes verrouillées dans l'index, quinze langues.

### Notes verrouillées et confidentialité
- Chiffrement (`NoteLockService`, `AttachmentCipher`, `NoteKeyRing`, `BiometricKeyStore`, trousseau) :
  - nonces et dérivation ;
  - clé gardée en mémoire après le reverrouillage ;
  - Face ID refusé ou changé ;
  - mauvais mot de passe ;
  - `iterations` hors bornes.
- Tous les endroits où le texte en clair peut fuir :
  - index de recherche, `tmp` (exports, annotations, aperçus), versions, titre, vignettes ;
  - Coup d'œil et capture du sélecteur d'apps ;
  - rappels et notifications ;
  - Siri et Raccourcis iPhone verrouillé ;
  - presse-papiers, journaux, sauvegardes, Spotlight ;
  - champs envoyés à CloudKit hors de `encryptedValues`.
- Compare ce que fait le code avec la politique (`docs/PRIVACY.md`, `PrivacyPolicyView`) et avec l'étiquette « Données non collectées ».

### Synchronisation iCloud (`MinglezySync`)
- Fusion, file d'envoi et correspondance CloudKit.
- Erreurs : `quotaExceeded`, `limitExceeded`, `zoneNotFound`, changement ou déconnexion du compte iCloud, zone supprimée (D168).
- Enregistrements reçus malformés ou trop gros, horloges différentes entre deux appareils.
- Forge ces cas avec le faux iCloud à deux appareils de `MinglezySyncTests`, jamais avec le vrai conteneur.
- Collaboration fermée (D151) : vérifie qu'aucun chemin du build Release ne la rouvre (invitation CloudKit, lien, argument de lancement, `Collaboration.isEnabled`). Vérifie aussi qu'un enregistrement de partage reçu ne casse rien.

### Entrées venues de l'extérieur
- Liens `minglezy://note/<identifiant>` : identifiant mal formé, note supprimée, verrouillée ou à la corbeille, app froide ou déjà ouverte.
- Documents reçus (« Ouvrir dans », feuille de partage) : PDF abîmé, image géante, fichier de plusieurs Go, nom avec `/`, `..` ou des caractères spéciaux, type mensonger.
- Collage dans l'éditeur : texte riche, HTML, texte très long, images.
- Intentions Siri et Raccourcis (`Minglezy/App/NoteIntents.swift`), rappel touché app fermée.
- Arguments de lancement réservés aux tests (`-fake-plus`, `-reset-data`, etc.) : vérifie sur le binaire Release (`strings`, `nm`) que ces arguments et le code de démonstration en sont vraiment absents.

### Minglezy Plus (`MinglezyStore`)
- `EntitlementService` :
  - transactions non vérifiées ;
  - remboursement, révocation, expiration, période de grâce ;
  - hors ligne, changement de compte App Store, Partage familial ;
  - achat en attente, `finish()`.
- Contournement : chaque fonction Plus est-elle refusée sur tous les chemins ? Écran, Siri, Recherche, « Lier une note », données venues d'un appareil abonné, abonnement fini alors que des données Plus existent déjà.
- Écran d'abonnement :
  - produits chargés sans l'identifiant de groupe du fichier local (A7) ;
  - langue de l'app (D176) ;
  - pas d'essai gratuit (D171) ;
  - liens vers les conditions et la confidentialité (D172).
- Teste avec `StoreKit/Minglezy.storekit` et `MinglezyStoreTests` : achat, remboursement, expiration accélérée, échec forcé.

### Export
- ZIP, Markdown, CSV et PDF :
  - injection de formules et `;` dans le CSV ;
  - noms de fichiers et cellules très longues ;
  - calendriers non grégoriens ;
  - notes verrouillées incluses ou non ;
  - fichiers laissés dans `tmp`.

### Interface, dans le simulateur et pas seulement en tests unitaires
- Chaque bouton, entrée de menu (y compris un `UIMenu` long qu'il faut faire défiler), action de glissement, feuille et boîte de confirmation, au vrai toucher, pas seulement les parcours heureux.
- Clavier et focus : barre au-dessus du clavier, Retour dans un champ sur plusieurs lignes.
- Situations à essayer :
  - feuille fermée d'un glissement en pleine saisie ;
  - double toucher sur Enregistrer ;
  - arrière-plan puis retour, alerte mémoire ;
  - autorisations refusées puis accordées plus tard (appareil photo, micro, position, Photos, Calendrier, Face ID).
- Affichages :
  - iPhone 17 et iPhone 17e ;
  - grand texte, VoiceOver, sombre, paysage ;
  - iPad en compatibilité et iPhone Duo si leurs simulateurs sont installés ;
  - les quinze langues.
- Temps : minuit, heure d'été, changement de fuseau app ouverte (A31, A33, G-1).

### Conformité et cohérence
- Build Release :
  - `PrivacyInfo.xcprivacy` couvre-t-il les API présentes dans le binaire ?
  - les clés d'usage de `Info.plist` sont-elles traduites ?
  - entitlements (`aps-environment`, `icloud-container-environment`) ;
  - `ITSAppUsesNonExemptEncryption`.
- Ce que disent la fiche (`docs/APPSTORE.md`, `docs/APPSTORE-LANGUES.md`) et les notes de revue (D177), comparé à ce que fait l'app.
- Textes visibles dans les quinze langues et règle D6 : tutoiement, ni tiret, ni deux-points, ni point-virgule inutiles. Aucun texte ne doit rester en français dans une autre langue.
- Deux iPhone d'un même compte iCloud doivent montrer la même chose (avec le faux iCloud).
- Site `site/` : en-têtes de `_headers` (D160), liens, adresse de contact, et même texte que `PrivacyPolicyView`.

## 4. Méthode de travail

Phase 1, cartographie. Liste les points d'entrée de l'app (écrans, liens, documents reçus, Siri, rappels, synchro, achats). Liste aussi les endroits où une donnée de l'utilisateur est affichée, stockée, chiffrée, indexée, exportée ou envoyée à iCloud, et chaque fonction Plus avec son contrôle. Annonce ce que tu comptes tester avant de le faire.

Phase 2, état de départ. Compile en Release, lance `swiftlint lint`, puis les suites existantes comme dans le README :
`xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath <dossier temporaire> -resultBundlePath <dossier temporaire>`
Note ce qui est rouge, ignoré ou instable. Deux tests sont déjà connus pour être instables : `NotesTests.testAnyColorCanBePickedFromTheSystemPicker` et `SpacesTests.testDraggingATaskInAFolderKeepsItsPlace` (D148, D152). Lance aussi les tests unitaires une fois avec Thread Sanitizer, puis une fois avec Address Sanitizer : ni l'un ni l'autre n'avait tourné lors de l'audit précédent. Les zones sans test sont les premières suspectes.

Phase 3, attaque. Cherche activement par essais :
- fichiers et liens forgés ;
- base SQLite modifiée à la main dans le conteneur du simulateur (`xcrun simctl get_app_container booted com.minglezy.app data`) ;
- enregistrements forgés dans le faux iCloud ;
- transactions StoreKit de test ;
- valeurs limites, écritures simultanées de l'éditeur et de la synchro, app tuée au mauvais moment, horloge déplacée.
Pour chaque protection, essaie de la contourner avant de la déclarer solide.

Phase 4, simulateur. Parcours les écrans principaux : accueil, Notes et éditeur, pièces jointes, notes verrouillées, Tâches et calendrier, Dossiers, Recherche, Réglages, export, abonnement. Fais-le en clair et en sombre, en grand texte, en français, en japonais et dans une langue aux mots longs (allemand ou russe). Garde les captures dans le résultat de test.

Phase 5, preuves. Pour chaque constat confirmé, écris dans ta réponse le test qui échoue avec le code actuel : Swift Testing dans la bonne cible de `Packages/MinglezyKit/Tests`, test hébergé dans `MinglezyStoreTests`, ou XCUITest pour un comportement d'interface. N'écris pas ce test dans le dépôt sans mon accord.

Phase 6, relecture critique. Reprends tes conclusions « écarté » et « correct ». Pour chacune, dis ce qui te ferait changer d'avis et ce que tu as tenté pour la faire échouer.

## 5. Barème de gravité

- Critique : lecture du contenu d'une note verrouillée sans le mot de passe, perte de données silencieuse dans un usage courant, plantage au lancement ou base corrompue, contournement du paiement, motif certain de refus par Apple.
- Élevée :
  - perte de données dans un cas plausible ;
  - plantage reproductible, par exemple un fichier, un lien ou un enregistrement reçu qui fait planter l'app à chaque ouverture ;
  - texte envoyé en clair à iCloud contre la politique ;
  - synchro bloquée ;
  - fonction Plus ouverte sans abonnement ou refusée à un abonné.
- Moyenne : fonction cassée pour une partie des utilisateurs (une langue, un fuseau, un petit écran), fuite d'information limitée, écart entre l'app, la politique et la fiche.
- Faible : défaut cosmétique, durcissement souhaitable, dette technique sans effet visible.

## 6. Format du rapport

Pour chaque constat, donne :
- un titre, la gravité et le statut (« reproduit » ou « plausible mais non vérifié ») ;
- « nouveau » ou l'identifiant d'AUDIT.md qu'il reprend ;
- le fichier et la ligne ;
- ce qui se passe et comment le reproduire (scénario, commande ou test) ;
- l'impact concret : données perdues ou exposées, argent, utilisateurs touchés, risque de refus ;
- la cause et une piste de correction.
Classe les constats du plus grave au moins grave.

Termine par quatre listes courtes :
1. Ce que j'ai vérifié par exécution (avec les commandes).
2. Ce que j'ai seulement lu.
3. Ce que je n'ai pas pu tester et pourquoi, avec pour chaque point le scénario à jouer sur un vrai iPhone. Exemples : iPhone réel, Face ID réel, vrai iCloud sur deux appareils, achat sandbox, rappels app tuée, appel pendant un enregistrement.
4. Les zones sans test automatisé qui mériteraient d'en avoir, par ordre de risque.

N'écris jamais « tout est correct » sans cette dernière partie.

Concentre-toi essentiellement sur la version 1.0 de l'app iPhone soumise à Apple (D177). Cherche d'abord ce qui peut faire perdre des données, faire fuir une note verrouillée, contourner Plus ou faire refuser la version.
