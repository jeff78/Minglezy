#!/usr/bin/env python3
"""Écrit, pour chaque langue de la fiche App Store, les liens à coller dans App Store Connect.

Pour un abonnement, la règle 3.1.2 de l'App Store demande des liens fonctionnels vers la politique de confidentialité et vers les
conditions d'utilisation, dans l'app (déjà le cas) **et dans la fiche**. On ne met en avant que ces deux liens, pas le site.

Usage :
    python3 Scripts/appstore_links.py https://exemple.fr/minglezy
    python3 Scripts/appstore_links.py https://exemple.fr/minglezy > liens.md      # pour garder le résultat

Sans dépendance : Python 3 seulement.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_site import LANGUAGES, PRIVACY_LABEL, TERMS_LABEL, TERMS_URL  # noqa: E402  (mêmes langues et libellés que le site)

# Le code de langue de la fiche dans App Store Connect, quand il diffère de celui de l'app.
CONNECT_LOCALE = {
    "en": "English (U.S.)", "en-GB": "English (U.K.)", "fr": "French", "de": "German", "es": "Spanish (Spain)",
    "es-419": "Spanish (Mexico)", "it": "Italian", "pt-BR": "Portuguese (Brazil)", "pt-PT": "Portuguese (Portugal)",
    "ru": "Russian", "ja": "Japanese", "ko": "Korean", "hi": "Hindi", "zh-Hans": "Chinese (Simplified)",
    "zh-Hant": "Chinese (Traditional)",
}

def main():
    if len(sys.argv) != 2 or not sys.argv[1].startswith("https://"):
        raise SystemExit(__doc__)
    base = sys.argv[1].rstrip("/")
    print("# Liens de la fiche App Store\n")
    print("À coller **à la fin de la description** de chaque langue, et dans les deux champs d'adresse de la page « Informations sur l'app ».\n")
    for code, folder, _ in LANGUAGES:
        print(f"## {CONNECT_LOCALE[code]}\n")
        print(f"- **URL de la politique de confidentialité** : `{base}/{folder}/`")
        print(f"- **URL d'assistance** : `{base}/{folder}/support/`\n")
        print("Fin de la description :\n")
        print("```")
        # Les titres de la description sont en majuscules, comme les autres (texte brut, D169) : sans effet sur le japonais, le chinois, le coréen et l'hindi.
        print(f"{PRIVACY_LABEL[code].upper()}\n\n{base}/{folder}/\n\n{TERMS_LABEL[code].upper()} (EULA)\n\n{TERMS_URL}")
        print("```\n")


if __name__ == "__main__":
    main()
