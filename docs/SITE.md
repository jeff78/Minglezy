# Site de Minglezy

Le site ne contient **que la politique de confidentialité**, dans les quinze langues de l'app. Il est statique : des fichiers HTML et un fichier de style, sans JavaScript de suivi, sans cookie, sans police ni image venues d'ailleurs. Une politique de sécurité (`Content-Security-Policy`) interdit tout chargement extérieur.

## Où est-il

- `site/` : le site prêt à publier. **C'est ce dossier qu'on envoie à l'hébergeur**, rien d'autre.
- `Scripts/build_site.py` : le générateur. Il n'est pas dans `site/`, donc il n'est pas publié.

## Changer de langue

Chaque page a, en haut à droite, un bouton avec le globe et le nom de la langue courante. Il déroule la liste des quinze langues, chacune écrite dans sa langue, avec une coche sur celle qu'on lit. Il repose sur `<details>` : il marche sans JavaScript, et `assets/lang.js` le referme en touchant ailleurs ou avec Échap.

## Une seule source de texte

Le texte vient de l'app. `docs/PRIVACY.md` donne l'ordre et le français, et chaque phrase est cherchée mot pour mot dans le catalogue `MinglezyStore/Resources/Localizable.xcstrings` pour y lire ses quatorze autres traductions. Si une phrase ou une traduction manque, le script s'arrête avec un message : le site ne peut pas dire autre chose que l'app.

Seul le titre de la page (« Politique de confidentialité de Minglezy ») est écrit dans le script, parce que l'app n'affiche que « Confidentialité ».

## Régénérer

À faire **chaque fois que la politique change** (`docs/PRIVACY.md`, son écran dans l'app ou ses traductions) :

```
python3 Scripts/build_site.py
```

Avec l'adresse publique, pour ajouter les adresses complètes (`canonical`, `hreflang`, `sitemap.xml`) :

```
python3 Scripts/build_site.py --base-url https://exemple.fr/minglezy
```

Puis commiter `site/` avec le changement de texte.

## Adresses à donner à App Store Connect

- **Politique de confidentialité** : la racine du site (`/`). Elle ouvre la langue du navigateur et, sans JavaScript, montre la liste des langues. On peut aussi saisir l'adresse d'une langue précise dans chaque localisation de la fiche (`/fr/`, `/en/`, `/ja/`, …).
- **URL d'assistance** : elle est obligatoire et le site n'a pas de page d'assistance. La politique porte l'adresse de contact, mais Apple peut demander une page d'assistance à part.

## Publier

Aucun hébergement n'est choisi ni payé. N'importe quel hébergeur de fichiers statiques convient. Il suffit de lui indiquer `site` comme dossier à publier (Cloudflare Pages, Netlify). GitHub Pages ne publie que la racine ou `docs/` : il faut alors une action qui publie `site/`.

## Ce qui n'est pas vérifié

Le rendu a été vu dans Safari du simulateur (français, japonais, hindi, clair et sombre), les liens et la structure des seize pages ont été contrôlés par script, et la redirection par langue a été testée sur 22 cas. Le site n'a pas été essayé sur un vrai hébergeur.
