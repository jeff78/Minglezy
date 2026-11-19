# Short YouTube de présentation de Minglezy (9:16, en-US)

Demande de Jeff le 18 novembre 2026 : un Short qui donne envie de télécharger l'app, dans le style du Short Kivoform
(`kivoform/Video/Presentation Short/kivoform-short-4k final.mp4`), sans adresse de site. Le montage reprend l'outil de ce
Short (`kivoform/ios/build/video/tools/short4k.swift`) et sa note de style (`presentation/style.md`).

## Décisions

- 2160 x 3840, 24 i/s, H.264 en qualité constante élevée, 43,5 s, piste audio muette. La musique s'ajoute à la publication.
  Pas de sous-titres, le texte à l'écran porte le message sans le son.
- Texte à l'écran en anglais américain. Pas de site internet. Le seul appel est le badge officiel « Download on the App
  Store », fixe sur la carte de fin.
- Deux fonds comme chez Kivoform. Un fond blanc avec un grand arc indigo très pâle (`#F1F2FC`), et le dégradé de l'icône
  (`#2A8FF2`, `#6560EE`, `#9255EC`, un peu assombris pour que le texte blanc se lise). Surligneur `#7068FA`, pastille Plus à
  l'indigo de l'app (`#4F5BD5`). Police SF Pro, comme l'app.
- iPhone 18 Pro officiel (cadre d'Apple), droit, entier, en fondu, rien ne le chevauche. Écran filmé dans le simulateur
  « iPhone 18 Pro » (1206 x 2622, la taille de l'écran du cadre), montré à 920 de haut sur la base 1080 x 1920, donc réduit,
  jamais agrandi.
- Zone sûre de Kivoform : base 1080 x 1920, 220 en haut, 520 en bas, 170 à droite, 60 à gauche.
- Une seule fonction Plus montrée (les calculs), avec la pastille « Minglezy Plus ». Le graphique n'y est pas, il prenait
  trop de temps à créer pour les quatre secondes du plan.
- Le simulateur filme avec le clavier de l'iPhone en anglais américain (`film.py` règle ses préférences de clavier avant la
  prise). Chaque plan filmé garde son dernier état à l'écran 0,3 s de plus (`hold`).
- Calage de la prise sur deux passages de l'heure de la barre d'état (9:40 à 9:41 avant le test, 9:41 à 9:42 après).
  Le second contrôle le premier : un repère mal lu avait décalé tout le film de deux secondes.
- Le monteur compte la frappe comme du mouvement (20 points changés au moins, au lieu de 40 chez Kivoform), sinon elle
  filait par à-coups. Rien de simulé à
  l'écran (pas de faux Face ID, pas de fausse transcription), comme pour les aperçus de la fiche (D166).
- Rien de ce qui est hors de la V1 (collaboration, iPad).

## Storyboard

| # | Temps | Fond, entrée | Texte à l'écran | Ce qu'on voit | Repères de la prise |
|---|---|---|---|---|---|
| 1 | 0 à 2,5 s | Clair | Notes and tasks all over the place? | Quatre bouts de notes et de rappels éparpillés qui s'empilent | |
| 2 | 2,5 à 5 s | Dégradé, arche | Minglezy, Write first. Organize later. | Icône et nom | |
| 3 | 5 à 9,5 s | Clair, arche | Just start writing | Nouvelle note « Packing list » tapée | write à tasks |
| 4 | 9,5 à 13,5 s | Clair, fondu | Turn ideas into tasks | Cases à cocher, puis la suggestion acceptée | tasks à calendar |
| 5 | 13,5 à 17,5 s | Clair, fondu | Tasks and events in one calendar | Calendrier avec les événements | calendar à attachments |
| 6 | 17,5 à 21,5 s | Clair, fondu | Photos, scans and PDFs | La note de pièces jointes, qu'on fait défiler | attachments à search |
| 7 | 21,5 à 25,5 s | Clair, fondu | Find anything, even offline | Recherche de « plan » | search à folders |
| 8 | 25,5 à 28,5 s | Dégradé, arche | No account. Syncs with iCloud. | Pastilles Works offline, 15 languages, Dark mode | |
| 9 | 28,5 à 32 s | Clair, arche | Keep it tidy with folders | iPhone à gauche, dossier « Lisbon trip », cartes Lisbon trip (3 tasks, 3 notes) et Tasks on top | folders à calculate |
| 10 | 32 à 36,5 s | Clair, fondu | Calculate in your notes | iPhone à gauche, note « Budget » (rent × 12, 2x + 3 = 11), cartes 10,200 et x = 4, pastille Minglezy Plus | calculate à end |
| 11 | 36,5 à 38,5 s | Dégradé, arche | Free to start. No ads. No tracking. | Texte seul | |
| 12 | 38,5 à 43,5 s | Dégradé, fondu | Minglezy, Write first. Organize later., Free on iPhone | Carte de fin, badge officiel fixe | |

L'iPhone reste en place des plans 3 à 7, puis à gauche des plans 9 et 10 : seul l'écran change, et la prise continue d'un
plan à l'autre. Il ne s'efface que devant une arche. Le monteur garde
les mouvements à vitesse réelle et raccourcit les moments où rien ne bouge (au plus huit fois), puis accélère le tout si
cela ne suffit pas.

## Refaire la vidéo

```sh
Scripts/short/make.sh --film              # nouvelle prise (test PreviewVideoTests/testShortPresentation), vidéo et couverture
Scripts/short/make.sh                     # remontage depuis la dernière prise (build/short/take)
Scripts/short/make.sh --stills 1.4,7,12   # images de contrôle, zone sûre en rouge (build/short/stills)
```

Fichiers : `Scripts/short/film.py` (prise), `Scripts/short/framedump.swift` (écart entre deux images),
`Scripts/short/short4k.swift` (montage, storyboard dans `plans`), `docs/video/short/assets` (cadre de l'iPhone 18 Pro et
badge d'Apple, repris du dépôt Kivoform).
