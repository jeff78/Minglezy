"""Ce que la page d'aide du site emprunte à l'app (D157).

Le texte de l'aide est écrit dans l'app, dans le catalogue de `MinglezyFeatures` (écran `SupportView`), avec ses quinze langues.
`build_site.py` l'y lit : l'app est la source, le site la copie. Ce fichier ne dit que ce qu'il faut pour lire ce catalogue.

Les noms qui s'affichent dans l'app (les réglages, « Exporter mes notes et mes tâches », …) sont des chaînes du même catalogue,
insérées dans les réponses à la place des variables `%@`. `ARGS` donne, pour chaque réponse, les noms dans l'ordre où `SupportView`
les passe au texte français (les traductions peuvent les placer autrement, avec `%1$@`, `%2$@`, …).

Ce que la page promet est vrai dans l'app : un abonnement géré par Apple, des achats restaurables et un export en ZIP depuis les
réglages, la suppression des données iCloud depuis les réglages. Elle ne promet aucun délai de réponse.
"""

# Les noms affichés dans l'app : la clé française dans le catalogue de `MinglezyFeatures`.
LABELS = {
    "settings": "Réglages",
    "restore": "Restaurer les achats",
    "export": "Exporter mes notes et mes tâches",
    "icloud_delete": "Supprimer mes données iCloud",
    "notes": "Notes",
    "folders": "Dossiers",
    "sync": "Synchroniser avec iCloud",
    "trash": "Suppressions récentes",
}

# Les textes de l'écran : le texte français, qui sert de clé dans le catalogue. `%@` marque un nom de `LABELS`,
# dans l'ordre de `ARGS`. L'adresse e-mail est écrite telle quelle dans le texte.
KEYS = {
    "title": "Aide et contact de Minglezy",
    "intro": "Une question, un problème ou une idée sur Minglezy ? Écris à app.jeff75080@gmail.com.",
    "cta": "Écrire un e-mail",
    "mail_subject": "Aide pour Minglezy",
    "mail_body": "Modèle de mon iPhone\n\nVersion d'iOS\n\nVersion de Minglezy\n\nCe que j'ai vu à l'écran\n\n",
    "h_help": "Pour t'aider plus vite",
    "help": "Dis-moi le modèle de ton iPhone, ta version d'iOS, la version de Minglezy et ce que tu as vu à l'écran.",
    "h_faq": "Questions fréquentes",
    "q1": "Comment gérer ou arrêter mon abonnement ?",
    "a1": "Ouvre %@ sur ton iPhone, touche ton nom, puis Abonnements, et choisis Minglezy Plus. C'est Apple qui gère l'abonnement, et rien de ce que tu as créé ne disparaît si tu l'arrêtes.",
    "q2": "Comment restaurer mes achats ?",
    "a2": "Dans Minglezy, ouvre %@ depuis le menu … de l'onglet %@, puis touche %@.",
    "q3": "Comment exporter mes notes ?",
    "a3": "Ouvre %@ depuis le menu … de l'onglet %@, puis choisis %@. Tu reçois un fichier ZIP avec tes notes en Markdown et tes tâches en CSV.",
    "q4": "Comment supprimer mes données ?",
    "a4": "Supprimer l'app efface ses données de ton iPhone. Pour effacer aussi celles d'iCloud, ouvre %@ depuis le menu … de l'onglet %@, puis choisis %@.",
    "q5": "Mes notes ne se synchronisent pas, que faire ?",
    "a5": "Vérifie que tu es connecté à iCloud sur ton iPhone. Ouvre %@ depuis le menu … de l'onglet %@ et vérifie que %@ est allumé. Sans réseau, tout reste sur ton iPhone et part dès que la connexion revient.",
    "q6": "Comment retrouver une note supprimée ?",
    "a6": "Ouvre l'onglet %@, descends tout en bas de la liste et touche %@. Les notes, les tâches et les dossiers supprimés depuis moins de 30 jours y sont, et tu peux les restaurer.",
    "q7": "Que faire si j'oublie le mot de passe d'une note verrouillée ?",
    "a7": "Personne ne peut lire une note verrouillée sans son mot de passe, pas même moi, et c'est ce qui la protège. Si tu as activé Face ID ou Touch ID pour tes notes verrouillées, utilise-le, il ouvre la note sans taper le mot de passe.",
}

ARGS = {
    "a1": ["settings"],
    "a2": ["settings", "notes", "restore"],
    "a3": ["settings", "notes", "export"],
    "a4": ["settings", "notes", "icloud_delete"],
    "a5": ["settings", "notes", "sync"],
    "a6": ["folders", "trash"],
}

QUESTIONS = "1234567"
