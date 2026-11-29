# Site de Minglezy

> **État au 29 novembre 2026.** Le site public accompagne la version 1.0.1 livrée sur l'App Store. Après toute modification de `site/`, republier le dossier puis contrôler l'URL publique avec `Scripts/check_site.py`.

Le site ne contient que la **politique de confidentialité** et la **page d'aide** (l'URL d'assistance exigée par l'App Store), dans les quinze langues de l'app. Il est statique : des fichiers HTML et un fichier de style, sans JavaScript de suivi, sans cookie, sans police ni image venues d'ailleurs. Une politique de sécurité (`Content-Security-Policy`) interdit tout chargement extérieur.

## Où est-il

- `site/` : le site prêt à publier. **C'est ce dossier qu'on envoie à l'hébergeur**, rien d'autre.
- `Scripts/build_site.py` : le générateur. Il n'est pas dans `site/`, donc il n'est pas publié.

## Langue par défaut

La langue par défaut du site est l'**anglais américain** : la racine (`/`) est la politique en anglais, étiquetée « English (US) », et rien n'envoie un visiteur vers une autre langue selon son navigateur. Pour lire une autre langue, on utilise le sélecteur, ou l'adresse de la langue (`/fr/`, `/ja/`, …). L'anglais britannique est une langue à part (`/en-gb/`).

## La page d'aide (URL d'assistance)

`/<langue>/support/` est une vraie page d'aide, pas la politique. Elle contient :

- l'adresse de contact, et un bouton **« Écrire un e-mail »** qui ouvre un message déjà adressé, avec un sujet et un modèle à remplir (modèle d'iPhone, version d'iOS, version de Minglezy, ce qui s'est passé), dans la langue de la page ;
- sept questions fréquentes, repliables : gérer ou arrêter l'abonnement, restaurer les achats, exporter ses notes, supprimer ses données, une synchronisation qui ne marche pas, retrouver une note supprimée (« Suppressions récentes », 30 jours), un mot de passe oublié sur une note verrouillée ;
- les liens vers la politique de confidentialité et les conditions d'utilisation d'Apple.

Les pages de la politique renvoient vers l'aide par un lien en bas de page, dans la langue de la page.

Les noms de l'app (« Réglages », « Exporter mes notes et mes tâches », « Restaurer les achats », « Supprimer mes données iCloud », « Synchroniser avec iCloud », « Suppressions récentes » et les onglets « Notes » et « Dossiers ») sont lus dans les catalogues de l'app, dans la langue de la page : la page dit ce que l'utilisateur voit à l'écran. Elle ne promet aucun délai de réponse. Pour le mot de passe oublié, elle dit seulement ce qui est établi : sans le mot de passe, personne ne peut lire la note, et Face ID ou Touch ID l'ouvre s'il a été activé.

**Le texte est écrit dans l'app**, pas dans le site (D157). L'écran « Aide et contact de Minglezy » des réglages (`SupportView`) le porte, avec ses quinze langues, dans le catalogue de `MinglezyFeatures`. `Scripts/build_site.py` l'y lit, comme il lit la politique : modifier l'aide, c'est modifier le catalogue de l'app puis relancer `python3 Scripts/build_site.py`. `Scripts/site_support.py` ne garde que les clés à lire et l'ordre des noms insérés dans chaque réponse. Une langue incomplète ou un nombre de repères inattendu arrête le générateur.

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
python3 Scripts/build_site.py --base-url https://minglezy.pages.dev
```

Puis commiter `site/` avec le changement de texte.

## Ce que l'App Store contrôle, et ce que le site fait

| Exigence | Comment le site y répond |
|---|---|
| L'adresse de la politique doit montrer la politique, sans identification | La racine (`/`) **est** la politique en anglais, avec le sélecteur de langue. Une page par langue existe aussi (`/fr/`, `/ja/`, …). Aucun mur, aucun cookie. |
| Politique dans la langue de la fiche | Une adresse par langue, à saisir dans chaque localisation. |
| Liens vers la politique **et** les conditions dans la fiche (3.1.2, abonnement) | Voir ci-dessous : un bloc de deux lignes en fin de description. |
| URL d'assistance avec un contact | Une **page d'aide et de contact** par langue (`/<langue>/support/`, et `/support/` en anglais), avec l'adresse e-mail et sept questions fréquentes (abonnement, restauration, export, suppression, synchronisation, suppressions récentes, mot de passe oublié). |
| Page stable, en HTTPS | À l'hébergeur : certificat valide, pas de blocage par pays ni par `robots.txt`. `check_site.py` le contrôle. |

Le site **n'est pas mis en avant** : la description ne contient que le lien de la politique et celui des conditions, jamais l'adresse du site seule.

## Les liens à coller dans la fiche

```
python3 Scripts/appstore_links.py https://minglezy.pages.dev
```

Le script écrit, pour chacune des quinze langues, l'adresse de la politique, l'adresse d'assistance et le bloc à coller **en fin de description** :

```
POLITIQUE DE CONFIDENTIALITÉ

https://minglezy.pages.dev/fr/

CONDITIONS D'UTILISATION (EULA)

https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

Les conditions sont celles, standard, d'Apple : l'app les utilise déjà (`PlusLinks.termsOfService`). Si Apple n'affiche pas ces adresses comme des liens cliquables dans la description, le champ « Contrat de licence » d'App Store Connect peut porter le texte des conditions à la place : à vérifier au moment de la saisie.

## Sécurité

Le site n'a ni formulaire, ni compte, ni base de données, ni script venu d'ailleurs : il n'y a presque rien à attaquer. Les en-têtes ferment le reste (D160). Ils sont écrits dans `site/_headers` par `build_site.py` (`SECURITY_HEADERS`), que Cloudflare Pages et Netlify lisent.

| En-tête | Ce qu'il fait |
|---|---|
| `Content-Security-Policy` | Rien ne se charge que de ce site (aucune image, police, script ou connexion extérieurs), pas de formulaire, pas de `<base>`, aucune page ne peut être mise dans un cadre, et tout passe en HTTPS. La balise `meta` des pages porte la même politique pour un hébergeur qui ignore `_headers`, sans `frame-ancestors` (que `meta` ne sait pas porter). |
| `Strict-Transport-Security` | Le navigateur n'ouvre plus le site qu'en HTTPS pendant un an. Sans `includeSubDomains` ni `preload`, tant que le nom de domaine n'est pas choisi. |
| `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy` | Pas de devinette du type de fichier, pas de cadre, aucune adresse d'origine transmise. |
| `Cross-Origin-Opener-Policy`, `-Resource-Policy`, `-Embedder-Policy` | La page est isolée : aucun autre site ne peut l'ouvrir en gardant un lien avec elle, ni la charger comme ressource. |
| `Permissions-Policy` | Douze fonctions du navigateur coupées (appareil photo, micro, position, paiement, USB, capteurs…). |
| `X-Permitted-Cross-Domain-Policies` | Aucune règle Flash ou PDF d'un autre domaine. |
| `! Access-Control-Allow-Origin` | Retire l'en-tête `*` que Cloudflare Pages ajoute : le script d'un autre site ne lit pas nos pages. |

Le lien vers les conditions d'Apple porte `rel="noopener noreferrer"`.

`check_site.py` vérifie ces en-têtes de deux façons : dans `site/_headers` (toujours), et sur le site en ligne, sur la page d'accueil, une page de langue, l'aide et la feuille de style (sauf avec `--allow-http`). **Après un changement d'en-têtes, il faut redéployer** : le site en ligne garde les anciens tant que `site/` n'est pas republié.

## Contrôler le site en ligne

```
python3 Scripts/check_site.py https://minglezy.pages.dev
```

Pour la racine, les quinze pages de langue et leurs pages d'aide : réponse 200, HTTPS, aucune redirection, type `text/html`, pas de `noindex`, langue de la page, titre, les huit sections avec l'ancre `#contact`, adresse e-mail, neuf paragraphes, et identité avec le fichier de `site/` (une version périmée est signalée). Il vérifie aussi `robots.txt` et que les conditions d'Apple répondent. Code de sortie 1 au moindre échec. `--allow-http` sert à un essai local seulement.

## Publier

Le site est sur **Cloudflare Pages**, à `https://minglezy.pages.dev` (D159), sans nom de domaine propre pour l'instant. On lui indique `site` comme dossier à publier. N'importe quel hébergeur de fichiers statiques conviendrait aussi (Netlify lit le même fichier `_headers`). GitHub Pages ne publie que la racine ou `docs/` : il faudrait une action qui publie `site/`.

**Après chaque changement de `site/`, il faut republier.** Le site public accompagne la version 1.0.1. Contrôler ensuite avec `python3 Scripts/check_site.py https://minglezy.pages.dev`.

## Ce qui n'est pas vérifié

Le rendu a été vu dans Safari du simulateur (français, japonais, hindi, clair et sombre), les liens et la structure des seize pages ont été contrôlés par script, et la racine reste en anglais américain même avec un navigateur en français (essayé dans le simulateur). `check_site.py` passe sur le build local ; sur le site en ligne il a seulement servi à constater les en-têtes manquants avant D160. Pas vérifié non plus : que Cloudflare applique la ligne `! Access-Control-Allow-Origin`, qu'un client de messagerie ouvre le message prérempli, et la relecture d'Apple. Les traductions de l'aide et de la politique n'ont pas été relues par un locuteur natif.
