#!/usr/bin/env python3
"""Génère le site de Minglezy (dossier `site/`) : la politique de confidentialité dans les quinze langues de l'app.

Le texte vient de la même source que l'app : `docs/PRIVACY.md` donne l'ordre et le français, et chaque phrase est cherchée mot
pour mot dans le catalogue de l'app (`MinglezyStore/Resources/Localizable.xcstrings`) pour y lire ses traductions. Si une phrase
manque dans une langue, le script s'arrête : le site ne peut donc pas dire autre chose que l'app.

Usage :
    python3 Scripts/build_site.py                          # écrit site/
    python3 Scripts/build_site.py --base-url https://exemple.fr/minglezy
        # ajoute les adresses complètes (canonical, hreflang, sitemap.xml)

Sans dépendance : Python 3 seulement.
"""

import argparse
import html
import json
import re
import shutil
import sys
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from site_support import ARGS as SUPPORT_ARGS, KEYS as SUPPORT_KEYS, LABELS as SUPPORT_LABELS, QUESTIONS  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PRIVACY_MD = ROOT / "docs" / "PRIVACY.md"
CATALOG = ROOT / "Packages/MinglezyKit/Sources/MinglezyStore/Resources/Localizable.xcstrings"
# La page d'aide est écrite dans l'app (`SupportView`) : son texte, et les noms des réglages qu'elle cite, sont dans ce catalogue.
FEATURES_CATALOG = ROOT / "Packages/MinglezyKit/Sources/MinglezyFeatures/Resources/Localizable.xcstrings"
OUT = ROOT / "site"

EMAIL = "app.jeff75080@gmail.com"

# (code de l'app, dossier du site, nom de la langue dans cette langue)
LANGUAGES = [
    ("en", "en", "English (US)"),
    ("en-GB", "en-gb", "English (UK)"),
    ("fr", "fr", "Français"),
    ("de", "de", "Deutsch"),
    ("es", "es", "Español"),
    ("es-419", "es-419", "Español (Latinoamérica)"),
    ("it", "it", "Italiano"),
    ("pt-BR", "pt-br", "Português (Brasil)"),
    ("pt-PT", "pt-pt", "Português (Portugal)"),
    ("ru", "ru", "Русский"),
    ("ja", "ja", "日本語"),
    ("ko", "ko", "한국어"),
    ("hi", "hi", "हिन्दी"),
    ("zh-Hans", "zh-hans", "简体中文"),
    ("zh-Hant", "zh-hant", "繁體中文"),
]

# Identifiants d'ancre des huit sections, les mêmes dans toutes les langues. `#contact` sert d'adresse d'assistance à App Store Connect.
SECTION_IDS = ["summary", "device", "icloud", "not-doing", "permissions", "plus", "rights", "contact"]

# L'attribut de langue HTML (`lang`, `hreflang`) quand il diffère du code de l'app : l'anglais de l'app est l'anglais américain,
# la langue par défaut du site (D155).
LANG_ATTR = {"en": "en-US"}


def lang_attr(code):
    return LANG_ATTR.get(code, code)


# Le titre de la page n'est pas dans l'app (elle affiche « Confidentialité ») : il est écrit ici, une fois par langue.
TITLES = {
    "fr": "Politique de confidentialité de Minglezy",
    "en": "Minglezy Privacy Policy",
    "en-GB": "Minglezy Privacy Policy",
    "de": "Datenschutzerklärung von Minglezy",
    "es": "Política de privacidad de Minglezy",
    "es-419": "Política de privacidad de Minglezy",
    "it": "Informativa sulla privacy di Minglezy",
    "pt-BR": "Política de Privacidade do Minglezy",
    "pt-PT": "Política de Privacidade do Minglezy",
    "ru": "Политика конфиденциальности Minglezy",
    "ja": "Minglezyのプライバシーポリシー",
    "ko": "Minglezy 개인정보 처리방침",
    "hi": "Minglezy की गोपनीयता नीति",
    "zh-Hans": "Minglezy 隐私政策",
    "zh-Hant": "Minglezy 隱私權政策",
}

# Le texte court du lien vers la politique, dans chaque langue (page d'aide et description de la fiche).
PRIVACY_LABEL = {
    "fr": "Politique de confidentialité", "en": "Privacy Policy", "en-GB": "Privacy Policy", "de": "Datenschutzerklärung",
    "es": "Política de privacidad", "es-419": "Política de privacidad", "it": "Informativa sulla privacy",
    "pt-BR": "Política de Privacidade", "pt-PT": "Política de Privacidade", "ru": "Политика конфиденциальности",
    "ja": "プライバシーポリシー", "ko": "개인정보 처리방침", "hi": "गोपनीयता नीति", "zh-Hans": "隐私政策", "zh-Hant": "隱私權政策",
}

# Les conditions d'utilisation standard d'Apple, déjà utilisées dans l'app (`PlusLinks.termsOfService`).
TERMS_URL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
TERMS_LABEL = {
    "fr": "Conditions d'utilisation", "en": "Terms of Use", "en-GB": "Terms of Use", "de": "Nutzungsbedingungen",
    "es": "Términos de uso", "es-419": "Términos de uso", "it": "Condizioni d'uso", "pt-BR": "Termos de Uso",
    "pt-PT": "Termos de Utilização", "ru": "Условия использования", "ja": "利用規約", "ko": "이용약관",
    "hi": "उपयोग की शर्तें", "zh-Hans": "使用条款", "zh-Hant": "使用條款",
}

# Le mot « Langue », pour l'étiquette lue par un lecteur d'écran. Le nom de chaque langue s'écrit dans cette langue.
LANGUAGE_LABEL = {
    "fr": "Langue", "en": "Language", "en-GB": "Language", "de": "Sprache", "es": "Idioma", "es-419": "Idioma", "it": "Lingua",
    "pt-BR": "Idioma", "pt-PT": "Idioma", "ru": "Язык", "ja": "言語", "ko": "언어", "hi": "भाषा", "zh-Hans": "语言", "zh-Hant": "語言",
}

STYLE = """\
:root {
  color-scheme: light dark;
  --bg: #ffffff;
  --text: #1c1c1e;
  --muted: #5c5c61;
  --line: #e2e2e7;
  --accent: #3b3bd1;
  --chip: #f2f2f7;
  --on-accent: #ffffff;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #000000;
    --text: #f2f2f7;
    --muted: #a1a1a8;
    --line: #2c2c2e;
    --accent: #9a9aff;
    --chip: #1c1c1e;
    --on-accent: #000000;
  }
}
* { box-sizing: border-box; }
html { -webkit-text-size-adjust: 100%; }
body {
  margin: 0;
  background: var(--bg);
  color: var(--text);
  font: 17px/1.6 -apple-system, BlinkMacSystemFont, "Segoe UI", "Hiragino Sans", "PingFang SC", "PingFang TC",
    "Apple SD Gothic Neo", "Noto Sans", "Noto Sans CJK JP", "Noto Sans Devanagari", Roboto, Helvetica, Arial, sans-serif;
}
.wrap { max-width: 42rem; margin: 0 auto; padding: 2rem 1.25rem 4rem; }
h1 { font-size: 1.75rem; line-height: 1.25; margin: 0 0 0.5rem; }
h2 { font-size: 1.2rem; margin: 2rem 0 0.5rem; scroll-margin-top: 1rem; }
h2:target { text-decoration: underline; text-decoration-color: var(--accent); text-underline-offset: 0.3em; }
h3 { font-size: 1.05rem; margin: 1.5rem 0 0.35rem; }
p { margin: 0 0 1rem; }
.updated { color: var(--muted); font-size: 0.9rem; }
a { color: var(--accent); }
.top { display: flex; align-items: center; justify-content: space-between; gap: 1rem; margin: 0 0 2rem; }
.top .brand { margin: 0; }
details.lang { position: relative; }
details.lang > summary {
  display: inline-flex; align-items: center; gap: 0.5rem; min-height: 2.75rem; padding: 0.4rem 0.9rem;
  border: 1px solid var(--line); border-radius: 999px; background: var(--chip); color: var(--text);
  cursor: pointer; list-style: none; font-size: 0.95rem; user-select: none; -webkit-tap-highlight-color: transparent;
}
details.lang > summary::-webkit-details-marker { display: none; }
details.lang > summary svg { flex: none; color: var(--accent); }
details.lang > summary::after {
  content: ""; width: 0.45rem; height: 0.45rem; margin-left: 0.15rem; border: solid var(--muted); border-width: 0 2px 2px 0;
  transform: translateY(-0.12rem) rotate(45deg); transition: transform 0.15s ease;
}
details.lang[open] > summary { border-color: var(--accent); }
details.lang[open] > summary::after { transform: translateY(0.1rem) rotate(-135deg); }
details.lang > summary:focus-visible { outline: 3px solid var(--accent); outline-offset: 2px; }
details.lang ul {
  position: absolute; z-index: 10; right: 0; top: calc(100% + 0.5rem); width: min(19rem, calc(100vw - 2.5rem));
  max-height: min(40rem, calc(100vh - 7.5rem)); max-height: min(40rem, calc(100dvh - 7.5rem)); overflow-y: auto; margin: 0; padding: 0.35rem; list-style: none;
  background: var(--bg); border: 1px solid var(--line); border-radius: 0.9rem; box-shadow: 0 12px 32px rgba(0, 0, 0, 0.18);
}
details.lang li a {
  display: flex; align-items: center; justify-content: space-between; gap: 1rem; min-height: 2.75rem; padding: 0.5rem 0.75rem;
  border-radius: 0.6rem; color: var(--text); text-decoration: none; font-size: 1rem;
}
details.lang li a:hover { background: var(--chip); }
details.lang li a:focus-visible { outline: 3px solid var(--accent); outline-offset: -3px; }
details.lang li a[aria-current="page"] { color: var(--accent); font-weight: 600; }
details.lang li a[aria-current="page"]::after { content: "\\2713"; }
@media print { .top { display: none; } }
.button {
  display: inline-block; margin: 0.25rem 0 1.5rem; padding: 0.8rem 1.4rem; border-radius: 0.8rem; background: var(--accent);
  color: var(--on-accent); font-weight: 600; text-decoration: none;
}
.button:hover { filter: brightness(1.08); }
.button:focus-visible { outline: 3px solid var(--text); outline-offset: 3px; }
details.faq { border-top: 1px solid var(--line); }
details.faq:last-of-type { border-bottom: 1px solid var(--line); }
details.faq > summary {
  display: flex; align-items: center; justify-content: space-between; gap: 1rem; min-height: 3rem; padding: 0.85rem 0.25rem;
  cursor: pointer; list-style: none; font-weight: 600; -webkit-tap-highlight-color: transparent;
}
details.faq > summary::-webkit-details-marker { display: none; }
details.faq > summary::after {
  content: ""; flex: none; width: 0.5rem; height: 0.5rem; border: solid var(--muted); border-width: 0 2px 2px 0;
  transform: translateY(-0.1rem) rotate(45deg); transition: transform 0.15s ease;
}
details.faq[open] > summary::after { transform: translateY(0.1rem) rotate(-135deg); }
details.faq > summary:focus-visible { outline: 3px solid var(--accent); outline-offset: -3px; border-radius: 0.4rem; }
details.faq > p { margin: 0 0.25rem 1rem; }
.links { display: flex; flex-wrap: wrap; gap: 0.5rem 1.5rem; margin: 2rem 0 0; padding: 0; list-style: none; font-size: 0.95rem; }
.brand { font-weight: 700; color: var(--muted); letter-spacing: 0.02em; margin: 0 0 1.5rem; }
.chooser { list-style: none; padding: 0; margin: 1.5rem 0 0; display: grid; gap: 0.6rem; }
.chooser a {
  display: block; padding: 0.9rem 1rem; border: 1px solid var(--line); border-radius: 0.75rem;
  background: var(--chip); color: var(--text); text-decoration: none; font-size: 1.05rem;
}
.chooser a:hover { border-color: var(--accent); }
"""

CSP = (
    "default-src 'none'; style-src 'self'; script-src 'self'; img-src 'self' data:; "
    "base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
)

LANG_JS = """\
// Referme le sélecteur de langue en touchant ailleurs ou avec Échap. Sans JavaScript, il reste utilisable.
(function () {
  var menu = document.querySelector("details.lang");
  if (!menu) return;
  document.addEventListener("click", function (event) {
    if (menu.open && !menu.contains(event.target)) menu.open = false;
  });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && menu.open) {
      menu.open = false;
      menu.querySelector("summary").focus();
    }
  });
  menu.addEventListener("toggle", function () {
    var current = menu.querySelector('[aria-current="page"]');
    if (menu.open && current && current.scrollIntoView) current.scrollIntoView({ block: "nearest" });
  });
})();
"""

# Les en-têtes de sécurité, écrits dans `site/_headers` (Cloudflare Pages ; Netlify lit le même fichier, GitHub Pages l'ignore).
# `check_site.py` les vérifie dans ce fichier, puis sur le site en ligne : un hébergeur qui les perd est signalé.
# - La politique de sécurité en en-tête complète celle des pages (balise `meta`), qui ne peut pas porter `frame-ancestors`.
# - `upgrade-insecure-requests` et `Strict-Transport-Security` : jamais de chargement en clair. Pas de `includeSubDomains` ni
#   de `preload` : on ne sait pas encore quel nom de domaine portera le site.
# - Les trois `Cross-Origin-*` isolent la page : aucun site tiers ne peut l'inclure ni lire ses réponses.
# - `Permissions-Policy` coupe toutes les fonctions du navigateur dont une page de texte n'a pas besoin.
SECURITY_HEADERS = {
    "Content-Security-Policy": (
        "default-src 'none'; style-src 'self'; script-src 'self'; img-src 'self'; base-uri 'none'; "
        "form-action 'none'; frame-ancestors 'none'; upgrade-insecure-requests"
    ),
    "Strict-Transport-Security": "max-age=31536000",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Permissions-Policy": (
        "accelerometer=(), autoplay=(), browsing-topics=(), camera=(), display-capture=(), geolocation=(), gyroscope=(), "
        "magnetometer=(), microphone=(), midi=(), payment=(), usb=()"
    ),
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Cross-Origin-Embedder-Policy": "require-corp",
    "X-Permitted-Cross-Domain-Policies": "none",
}

# Cloudflare Pages ajoute `Access-Control-Allow-Origin: *` à ses fichiers : la ligne `!` le retire (le site n'a aucune raison d'être
# lu par le script d'un autre site).
HEADERS = (
    "/*\n"
    + "".join(f"  {name}: {value}\n" for name, value in SECURITY_HEADERS.items())
    + "  ! Access-Control-Allow-Origin\n"
    + "  Cache-Control: public, max-age=300\n"
    + "\n/assets/*\n  Cache-Control: public, max-age=3600\n"
)


def load_catalog():
    data = json.loads(CATALOG.read_text(encoding="utf-8"))
    return data["strings"]


def parse_policy():
    """Lit docs/PRIVACY.md : titre, mise à jour, puis des sections « titre + paragraphes »."""
    blocks = [b.strip() for b in PRIVACY_MD.read_text(encoding="utf-8").split("\n\n") if b.strip()]
    title = None
    updated = None
    sections = []
    for block in blocks:
        if block.startswith("# "):
            title = block[2:].strip()
        elif block.startswith("*") and block.endswith("*") and not block.startswith("**"):
            updated = block.strip("*").strip()
        elif block.startswith("## "):
            sections.append((block[3:].strip(), []))
        elif block.startswith(">"):
            raise SystemExit("docs/PRIVACY.md contient encore un avertissement de brouillon : le retirer avant de publier.")
        else:
            if not sections:
                raise SystemExit(f"Paragraphe hors section : {block[:60]}")
            sections[-1][1].append(block)
    if not (title and updated and sections):
        raise SystemExit("docs/PRIVACY.md est incomplet.")
    return title, updated, sections


def translate(strings, key, code):
    entry = strings.get(key)
    if entry is None:
        raise SystemExit(f"Phrase absente du catalogue de l'app : « {key[:80]} »")
    if code == "fr":
        return key
    unit = entry.get("localizations", {}).get(code, {}).get("stringUnit")
    if not unit or unit.get("state") != "translated" or not unit.get("value", "").strip():
        raise SystemExit(f"Pas de traduction {code} pour « {key[:80]} »")
    return unit["value"]


def paragraph_html(text):
    escaped = html.escape(text, quote=False)
    return escaped.replace(EMAIL, f'<a href="mailto:{EMAIL}">{EMAIL}</a>')


def page_url(base, folder):
    return f"{base}/{folder}/" if folder else f"{base}/"


GLOBE = (
    '<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" '
    'stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18"/>'
    '<path d="M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3z"/></svg>'
)


def top_bar(current_code, prefix, suffix=""):
    """La barre du haut : le nom de l'app, et un sélecteur de langue qui montre la langue courante."""
    names = {code: name for code, _, name in LANGUAGES}
    items = []
    for code, folder, name in LANGUAGES:
        current = ' aria-current="page"' if code == current_code else ""
        items.append(f'<li><a href="{prefix}{folder}/{suffix}" lang="{lang_attr(code)}" hreflang="{lang_attr(code)}"{current}>{html.escape(name)}</a></li>')
    label = html.escape(f"{LANGUAGE_LABEL[current_code]}, {names[current_code]}", quote=True)
    return (
        '<header class="top">\n<p class="brand">Minglezy</p>\n<details class="lang">\n'
        f'<summary aria-label="{label}" lang="{lang_attr(current_code)}">{GLOBE}<span>{html.escape(names[current_code])}</span></summary>\n'
        f'<ul>{"".join(items)}</ul>\n</details>\n</header>'
    )


def head(lang, title, description, css, base, folder, slug=""):
    extra = ""
    if base:
        extra += f'<link rel="canonical" href="{page_url(base, folder)}{slug}">\n'
        for code, other, _ in LANGUAGES:
            extra += f'<link rel="alternate" hreflang="{lang_attr(code)}" href="{page_url(base, other)}{slug}">\n'
        extra += f'<link rel="alternate" hreflang="x-default" href="{page_url(base, "")}{slug}">\n'
    return (
        f'<!doctype html>\n<html lang="{lang_attr(lang)}">\n<head>\n<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        '<meta name="color-scheme" content="light dark">\n'
        f'<meta http-equiv="Content-Security-Policy" content="{CSP}">\n'
        '<meta name="referrer" content="no-referrer">\n'
        f"<title>{html.escape(title)}</title>\n"
        f'<meta name="description" content="{html.escape(description, quote=True)}">\n'
        f'<link rel="stylesheet" href="{css}">\n{extra}</head>\n'
    )


def build_policy(strings, title_fr, updated_fr, sections, code, folder, base, root=False):
    """Une page de politique. La racine du site est la même page en anglais américain, langue par défaut : l'adresse donnée à
    App Store Connect doit montrer la politique elle-même, pas une liste de langues."""
    prefix = "" if root else "../"
    title = TITLES[code]
    updated = translate(strings, updated_fr, code)
    body = []
    first_paragraph = ""
    if len(sections) != len(SECTION_IDS) or sections[-1][0] != "Contact":
        raise SystemExit("Les sections de docs/PRIVACY.md ont changé : mettre SECTION_IDS à jour (la dernière doit être « Contact »).")
    for (heading, paragraphs), anchor in zip(sections, SECTION_IDS):
        body.append(f'<h2 id="{anchor}">{html.escape(translate(strings, heading, code))}</h2>')
        for paragraph in paragraphs:
            text = translate(strings, paragraph, code)
            if not first_paragraph:
                first_paragraph = text
            body.append(f"<p>{paragraph_html(text)}</p>")
    scripts = f'<script src="{prefix}assets/lang.js"></script>\n'
    return (
        head(code, title, first_paragraph, f"{prefix}assets/style.css", base, folder)
        + '<body>\n<div class="wrap">\n'
        + top_bar(code, prefix)
        + f"\n<main>\n<h1>{html.escape(title)}</h1>\n"
        + f'<p class="updated">{html.escape(updated)}</p>\n'
        + "\n".join(body)
        + f'\n<ul class="links"><li><a href="support/">{html.escape(support_raw(code, "title"))}</a></li></ul>'
        + f"\n</main>\n</div>\n{scripts}</body>\n</html>\n"
    )


def features_strings():
    return json.loads(FEATURES_CATALOG.read_text(encoding="utf-8"))["strings"]


def support_raw(code, key):
    """Un texte de la page d'aide dans cette langue, tel qu'il est dans le catalogue de l'app (avec ses repères `%@`)."""
    return translate(features_strings(), SUPPORT_KEYS[key], code)


def app_label(code, name):
    """Le nom d'un réglage tel que l'app l'affiche dans cette langue, lu dans le catalogue de l'app."""
    return translate(features_strings(), SUPPORT_LABELS[name], code)


def support_text(code, key):
    """Un texte de la page d'aide : les noms de l'app en gras, l'adresse e-mail en lien."""
    text = support_raw(code, key)
    if code == "fr":
        text = text.replace(" ?", "\u00a0?")  # le « ? » reste accroché au mot qui le précède
    out = html.escape(text, quote=False)
    names = SUPPORT_ARGS.get(key, [])
    found = re.findall(r"%(?:(\d+)\$)?@", out)
    if len(found) != len(names):
        raise SystemExit(f"La page d'aide ({code}, {key}) a {len(found)} repères, {len(names)} attendus : {out}")

    def label(match):
        position = int(match.group(1)) - 1 if match.group(1) else next(order)
        return f"<strong>{html.escape(app_label(code, names[position]), quote=False)}</strong>"

    order = iter(range(len(names)))
    out = re.sub(r"%(?:(\d+)\$)?@", label, out)
    out = out.replace(EMAIL, f'<a href="mailto:{EMAIL}">{EMAIL}</a>')
    return out


def mailto(code):
    """Le lien « Écrire » : un e-mail déjà adressé, avec un sujet et un modèle (modèle d'iPhone, versions, ce qui s'est passé)
    dans la langue de la page."""
    subject = urllib.parse.quote(support_raw(code, "mail_subject"), safe="")
    body = urllib.parse.quote(support_raw(code, "mail_body"), safe="")
    return f"mailto:{EMAIL}?subject={subject}&body={body}"


def build_support(code, folder, base, root=False):
    """La page d'aide et de contact : l'adresse d'assistance de la fiche App Store. Dans la langue par défaut à la racine du site."""
    for key in SUPPORT_KEYS:
        support_raw(code, key)  # s'arrête si le texte ou sa traduction manque dans le catalogue de l'app
    # /support/ est à un niveau de la racine, /<langue>/support/ à deux.
    up = "../" if root else "../../"
    questions = "".join(
        f'<details class="faq">\n<summary>{support_text(code, "q" + n)}</summary>\n<p>{support_text(code, "a" + n)}</p>\n</details>\n'
        for n in QUESTIONS
    )
    title = support_raw(code, "title")
    slug = "support/"
    links = (
        f'<ul class="links"><li><a href="../">{html.escape(PRIVACY_LABEL[code])}</a></li>'
        f'<li><a href="{TERMS_URL}" rel="noopener noreferrer">{html.escape(TERMS_LABEL[code])}</a></li></ul>'
    )
    return (
        head(code, title, re.sub(r"<[^>]+>", "", support_text(code, "intro")), f"{up}assets/style.css", base, folder, slug)
        + '<body>\n<div class="wrap">\n'
        + top_bar(code, up, slug)
        + f"\n<main>\n<h1>{html.escape(title)}</h1>\n"
        + f"<p>{support_text(code, 'intro')}</p>\n"
        + f'<p><a class="button" href="{html.escape(mailto(code), quote=True)}">{html.escape(support_raw(code, "cta"))}</a></p>\n'
        + f"<h2>{support_text(code, 'h_help')}</h2>\n<p>{support_text(code, 'help')}</p>\n"
        + f"<h2>{support_text(code, 'h_faq')}</h2>\n{questions}"
        + f"{links}\n"
        + f'</main>\n</div>\n<script src="{up}assets/lang.js"></script>\n</body>\n</html>\n'
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--base-url", default="", help="adresse publique du site, sans barre finale")
    base = parser.parse_args().base_url.rstrip("/")
    if base and not re.match(r"^https://[^\s/]+(/\S*)?$", base):
        raise SystemExit("--base-url doit commencer par https://")

    strings = load_catalog()
    title_fr, updated_fr, sections = parse_policy()

    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "assets").mkdir(parents=True)
    (OUT / "assets" / "style.css").write_text(STYLE, encoding="utf-8")
    (OUT / "assets" / "lang.js").write_text(LANG_JS, encoding="utf-8")
    # La racine : la politique en anglais américain, langue par défaut, avec le sélecteur. Aucune redirection selon le navigateur.
    (OUT / "index.html").write_text(
        build_policy(strings, title_fr, updated_fr, sections, "en", "en", base, root=True), encoding="utf-8"
    )
    for code, folder, _ in LANGUAGES:
        (OUT / folder / "support").mkdir(parents=True)
        (OUT / folder / "index.html").write_text(
            build_policy(strings, title_fr, updated_fr, sections, code, folder, base), encoding="utf-8"
        )
        (OUT / folder / "support" / "index.html").write_text(build_support(code, folder, base), encoding="utf-8")
    # L'aide, comme la politique : l'anglais américain à la racine.
    (OUT / "support").mkdir()
    (OUT / "support" / "index.html").write_text(build_support("en", "en", base, root=True), encoding="utf-8")

    robots = "User-agent: *\nAllow: /\n"
    if base:
        robots += f"Sitemap: {base}/sitemap.xml\n"
        urls = [page_url(base, "")] + [page_url(base, folder) for _, folder, _ in LANGUAGES]
        urls += [f"{base}/support/"] + [f"{page_url(base, folder)}support/" for _, folder, _ in LANGUAGES]
        sitemap = (
            '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
            + "".join(f"  <url><loc>{u}</loc></url>\n" for u in urls)
            + "</urlset>\n"
        )
        (OUT / "sitemap.xml").write_text(sitemap, encoding="utf-8")
    (OUT / "robots.txt").write_text(robots, encoding="utf-8")
    (OUT / "_headers").write_text(HEADERS, encoding="utf-8")
    (OUT / ".nojekyll").write_text("", encoding="utf-8")  # GitHub Pages : servir les fichiers tels quels

    print(f"Site écrit dans {OUT.relative_to(ROOT)} : {len(LANGUAGES)} langues, {len(sections)} sections, une page d'aide par langue.")


if __name__ == "__main__":
    sys.exit(main())
