#!/usr/bin/env python3
"""Contrôle le site **en ligne** avant de saisir son adresse dans App Store Connect.

Ce qu'un relecteur d'Apple ouvre : l'adresse doit répondre, en HTTPS, sans identification, avec la politique elle-même. Le script
ouvre la racine, les quinze pages de langue et leurs pages d'aide (l'URL d'assistance), et vérifie chacune. Il compare aussi la page en ligne au fichier de `site/` pour
repérer une version périmée.

Usage :
    python3 Scripts/check_site.py https://exemple.fr/minglezy
    python3 Scripts/check_site.py http://127.0.0.1:8000 --allow-http     # essai local seulement

Code de sortie 1 si un contrôle échoue. Sans dépendance : Python 3 seulement.
"""

import argparse
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_site import EMAIL, LANGUAGES, OUT, QUESTIONS, SECTION_IDS, SECURITY_HEADERS, TITLES, lang_attr, support_raw  # noqa: E402
from appstore_links import TERMS_URL  # noqa: E402

failures = 0


def report(ok, text, detail=""):
    global failures
    if not ok:
        failures += 1
    print(("  ✓ " if ok else "  ✗ ") + text + (f" ({detail})" if detail else ""))


def lowered(headers):
    """Les en-têtes HTTP n'ont pas de casse fixe : on les compare en minuscules."""
    return {name.lower(): value for name, value in headers.items()}


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Minglezy-site-check"})
    started = time.time()
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return response.status, response.geturl(), lowered(response.headers), response.read(), time.time() - started
    except urllib.error.HTTPError as error:
        return error.code, url, lowered(error.headers), b"", time.time() - started
    except (urllib.error.URLError, TimeoutError) as error:
        return 0, url, {}, b"", time.time() - started


def check_page(base, allow_http, code, folder):
    url = f"{base}/{folder}/" if folder else f"{base}/"
    print(f"\n{url}")
    status, final, headers, body, seconds = fetch(url)
    report(status == 200, "répond 200", f"obtenu {status}")
    if status != 200:
        return
    report(allow_http or final.startswith("https://"), "reste en HTTPS", final)
    report(final.rstrip("/") == url.rstrip("/"), "pas de redirection", f"finit sur {final}")
    report("text/html" in headers.get("content-type", ""), "type text/html", headers.get("content-type", "?"))
    report("noindex" not in headers.get("x-robots-tag", "").lower(), "pas de X-Robots-Tag noindex")
    report(seconds < 5, "répond en moins de 5 s", f"{seconds:.1f} s")
    text = body.decode("utf-8", errors="replace")
    expected_code = "en" if not folder else code
    report(f'<html lang="{lang_attr(expected_code)}">' in text, "balise lang correcte", lang_attr(expected_code))
    report(f"<h1>{TITLES[expected_code]}</h1>" in text or TITLES[expected_code] in text, "titre de la politique présent")
    report(all(f'id="{anchor}"' in text for anchor in SECTION_IDS), "les 8 sections et l'ancre #contact existent")
    report(f"mailto:{EMAIL}" in text, "adresse de contact présente")
    # Les neuf paragraphes de la politique (le nombre de caractères ne dit rien : le chinois en écrit peu).
    report(text.count("<p>") >= 9, "les neuf paragraphes de la politique sont là", f"{text.count('<p>')} trouvés")
    report("noindex" not in text.lower(), "pas de noindex dans la page")
    local = OUT / (f"{folder}/index.html" if folder else "index.html")
    if local.exists():
        same = local.read_bytes() == body
        report(same, "identique au fichier de site/", "différent : version périmée ou minifiée par l'hébergeur" if not same else "")


def check_support(base, allow_http, code, folder):
    """La page d'aide : c'est l'URL d'assistance de la fiche. Elle doit donner un contact et de l'aide réelle."""
    url = f"{base}/{folder}/support/" if folder else f"{base}/support/"
    print(f"\n{url}")
    status, final, headers, body, seconds = fetch(url)
    report(status == 200, "répond 200", f"obtenu {status}")
    if status != 200:
        return
    report(allow_http or final.startswith("https://"), "reste en HTTPS", final)
    report(final.rstrip("/") == url.rstrip("/"), "pas de redirection", f"finit sur {final}")
    report("text/html" in headers.get("content-type", ""), "type text/html", headers.get("content-type", "?"))
    report("noindex" not in headers.get("x-robots-tag", "").lower(), "pas de X-Robots-Tag noindex")
    report(seconds < 5, "répond en moins de 5 s", f"{seconds:.1f} s")
    text = body.decode("utf-8", errors="replace")
    expected_code = "en" if not folder else code
    report(f'<html lang="{lang_attr(expected_code)}">' in text, "balise lang correcte", lang_attr(expected_code))
    report(support_raw(expected_code, "title") in text, "titre de la page d'aide présent")
    report(f"mailto:{EMAIL}" in text, "adresse de contact présente")
    faq = text.count('<details class="faq">')
    report(faq == len(QUESTIONS), "les sept questions fréquentes sont là", f"{faq} trouvées")
    report(f'href="mailto:{EMAIL}?subject=' in text, "le bouton d'e-mail est prérempli")
    report('<a href="../">' in text, "lien vers la politique de confidentialité")
    report("stdeula" in text, "lien vers les conditions d'utilisation")
    report("noindex" not in text.lower(), "pas de noindex dans la page")
    local = OUT / (f"{folder}/support/index.html" if folder else "support/index.html")
    if local.exists():
        same = local.read_bytes() == body
        report(same, "identique au fichier de site/", "différent : version périmée ou minifiée par l'hébergeur" if not same else "")


def check_security_file():
    """Le fichier `site/_headers` porte chaque en-tête de sécurité, avec sa valeur, et retire celui que l'hébergeur ajoute."""
    print("\nsite/_headers")
    path = OUT / "_headers"
    if not path.exists():
        report(False, "le fichier _headers existe")
        return
    lines = {line.strip() for line in path.read_text(encoding="utf-8").splitlines()}
    for name, value in SECURITY_HEADERS.items():
        report(f"{name}: {value}" in lines, f"{name} est écrit dans _headers")
    report("! Access-Control-Allow-Origin" in lines, "Access-Control-Allow-Origin est retiré")


def check_security_online(base):
    """Les en-têtes reçus du site en ligne : l'hébergeur doit les envoyer sur la page, sur l'aide et sur le style."""
    for path in ("/", "/fr/", "/support/", "/assets/style.css"):
        print(f"\n{base}{path} (en-têtes de sécurité)")
        status, _, headers, _, _ = fetch(base + path)
        if status != 200:
            report(False, "répond 200", f"obtenu {status}")
            continue
        for name, value in SECURITY_HEADERS.items():
            if path.endswith(".css") and name in ("Content-Security-Policy", "X-Frame-Options", "Permissions-Policy"):
                continue  # ces trois ne servent qu'aux pages
            report(headers.get(name.lower(), "") == value, f"{name} reçu tel qu'attendu", headers.get(name.lower(), "absent"))
        origin = headers.get("access-control-allow-origin", "")
        report(origin != "*", "pas d'Access-Control-Allow-Origin ouvert à tous", origin)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("base_url")
    parser.add_argument("--allow-http", action="store_true", help="accepte http:// (essai local)")
    args = parser.parse_args()
    base = args.base_url.rstrip("/")
    if not args.allow_http and not base.startswith("https://"):
        raise SystemExit("L'adresse donnée à App Store Connect doit être en https://")

    check_security_file()
    if not args.allow_http:
        check_security_online(base)
    check_page(base, args.allow_http, "en", "")
    for code, folder, _ in LANGUAGES:
        check_page(base, args.allow_http, code, folder)
    check_support(base, args.allow_http, "en", "")
    for code, folder, _ in LANGUAGES:
        check_support(base, args.allow_http, code, folder)

    print(f"\n{base}/robots.txt")
    status, _, _, body, _ = fetch(f"{base}/robots.txt")
    blocked = re.search(rb"^Disallow:\s*/\s*$", body, re.M) is not None
    report(status in (200, 404) and not blocked, "robots.txt n'interdit pas le site")

    print(f"\n{TERMS_URL}")
    status, *_ = fetch(TERMS_URL)
    report(status == 200, "les conditions d'utilisation d'Apple répondent", f"obtenu {status}")

    print()
    if failures:
        print(f"{failures} contrôle(s) en échec. Ne saisis pas encore l'adresse dans App Store Connect.")
        sys.exit(1)
    print("Tous les contrôles passent. L'adresse est prête pour App Store Connect.")


if __name__ == "__main__":
    main()
