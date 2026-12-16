"""Table de traduction Roblox, toutes langues (Creator Hub → Localization → Upload CSV).

    py -3 tools/build_localization.py

Entrée : src/shared/Config/Texts.luau (anglais, source) et tools/localization/<langue>.tsv (clé de texte → traduction,
une ligne par clé, séparées par une tabulation). Le nom du fichier est le code de langue Roblox (fr, es, pt, de…).
Sortie : assets/localization/MogLife_localization_1.csv, _2.csv… (colonnes Key, Context, Example, Source, puis une par
langue). Roblox limite un envoi à 1 000 textes ajoutés ou modifiés (et 2 Mo) : il faut téléverser tous les fichiers, un par un.
Roblox remplace chaque texte affiché dont la Source correspond : une phrase source n'apparaît qu'une fois.
Les noms propres (prénoms, noms des tenues Robux, stades) restent en anglais dans toutes les langues : ils sont écrits
tels quels pour que la traduction automatique de Roblox ne les déforme pas.
Le script signale les traductions dont les emplacements {nom} ne correspondent pas à la source.
"""

import csv
import glob
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
TEXTS = os.path.join(ROOT, "src", "shared", "Config", "Texts.luau")
LOC = os.path.join(HERE, "localization")
OUT_DIR = os.path.join(ROOT, "assets", "localization")
MAX_ROWS = 800  # par fichier ; limite de Roblox : 1 000 textes par envoi

# Ordre des colonnes (codes de langue Roblox, voir create.roblox.com/docs/production/localization/language-codes)
LANGS = ["fr", "es", "pt", "de", "it", "ru", "pl", "tr", "id", "vi", "th", "ja", "ko", "zh-hans", "zh-hant", "ar"]

# Clés gardées en anglais partout (noms propres)
KEEP = re.compile(r"^(Nick\.First\.|StyleSet\.|Stage\.|Loading\.Title$|Nick\.Title\.GodMogger$)")

# Hauts et bas des ensembles de tenues (« Circuit Ace Top ») : le nom de l'ensemble reste en anglais, seul « haut » /
# « bas » est traduit, avec ces modèles
PIECE = re.compile(r"^Style\.(\w+?)(Top|Bottom)$")
PIECE_FORMAT = {
    "fr": ("Haut {set}", "Bas {set}"),
    "es": ("Parte de arriba {set}", "Parte de abajo {set}"),
    "pt": ("Parte de cima {set}", "Parte de baixo {set}"),
    "de": ("{set}-Oberteil", "{set}-Hose"),
    "it": ("Parte sopra {set}", "Parte sotto {set}"),
    "ru": ("Верх {set}", "Низ {set}"),
    "pl": ("Góra {set}", "Dół {set}"),
    "tr": ("{set} Üst", "{set} Alt"),
    "id": ("Atasan {set}", "Bawahan {set}"),
    "vi": ("Áo {set}", "Quần {set}"),
    "th": ("เสื้อ {set}", "กางเกง {set}"),
    "ja": ("{set} トップス", "{set} ボトムス"),
    "ko": ("{set} 상의", "{set} 하의"),
    "zh-hans": ("{set} 上衣", "{set} 下装"),
    "zh-hant": ("{set} 上衣", "{set} 下著"),
    "ar": ("قطعة علوية {set}", "قطعة سفلية {set}"),
}


def load_texts():
    source = open(TEXTS, encoding="utf-8").read()
    # Les deux écritures de Luau : "..." et '...' (celles entre apostrophes étaient oubliées, dont le nom de Kevin)
    pairs = re.findall(
        r"""^\s*\["([^"]+)"\]\s*=\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')""", source, re.M
    )
    declared = len(re.findall(r'^\s*\["[^"]+"\]\s*=', source, re.M))
    if declared != len(pairs):
        print(f"ATTENTION : {declared} textes déclarés, {len(pairs)} lus")
    return [
        (k, (a or b).replace('\\"', '"').replace("\\'", "'").replace("\\n", "\n")) for k, a, b in pairs
    ]


def load_lang(lang):
    path = os.path.join(LOC, f"{lang}.tsv")
    table = {}
    if not os.path.exists(path):
        return table
    for line in open(path, encoding="utf-8").read().splitlines():
        if line.strip() and not line.startswith("#"):
            key, text = line.split("\t", 1)
            table[key] = text.replace("\\n", "\n")
    return table


def has_words(text):
    return re.search(r"[A-Za-z]{2,}", re.sub(r"\{\w+\}", "", text)) is not None


def placeholders(text):
    return sorted(re.findall(r"\{\w+\}", text))


def main():
    texts = load_texts()
    keys = {k for k, _ in texts}
    by_key = dict(texts)
    tables = {lang: load_lang(lang) for lang in LANGS}
    # Traduction d'une phrase source, quelle que soit la clé qui la porte
    by_source = {lang: {} for lang in LANGS}
    for lang in LANGS:
        for key, src in texts:
            if key in tables[lang] and src not in by_source[lang]:
                by_source[lang][src] = tables[lang][key]
    rows, seen, problems, missing = [], set(), [], {lang: 0 for lang in LANGS}
    for key, src in texts:
        if src in seen or not has_words(src):
            continue
        seen.add(src)
        row = {"Key": key, "Context": "", "Example": "", "Source": src}
        piece = PIECE.match(key)
        set_name = by_key.get(f"StyleSet.{piece.group(1)}") if piece else None
        for lang in LANGS:
            if KEEP.match(key):
                value = src
            else:
                value = by_source[lang].get(src, "")
            if not value and set_name:
                value = PIECE_FORMAT[lang][0 if piece.group(2) == "Top" else 1].format(set=set_name)
            # Nom propre laissé tel quel en français : pareil dans les autres langues
            if not value and by_source["fr"].get(src) == src:
                value = src
            if value and placeholders(value) != placeholders(src):
                problems.append(f"{lang}:{key}")
            if not value:
                missing[lang] += 1
            row[lang] = value
        rows.append(row)
    os.makedirs(OUT_DIR, exist_ok=True)
    for old in glob.glob(os.path.join(OUT_DIR, "MogLife_localization*.csv")):
        os.remove(old)
    for part, start in enumerate(range(0, len(rows), MAX_ROWS), 1):
        chunk = rows[start : start + MAX_ROWS]
        path = os.path.join(OUT_DIR, f"MogLife_localization_{part}.csv")
        with open(path, "w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=["Key", "Context", "Example", "Source"] + LANGS)
            w.writeheader()
            w.writerows(chunk)
        print(f"{len(chunk)} phrases -> {os.path.basename(path)} ({os.path.getsize(path) // 1024} Ko)")
    print(f"Total : {len(rows)} phrases")
    print("Sans traduction : " + ", ".join(f"{lang} {n}" for lang, n in missing.items()))
    print(f"Emplacements différents : {problems or 'aucun'}")
    stale = [f"{lang}:{k}" for lang in LANGS for k in tables[lang] if k not in keys]
    print(f"Clés absentes de Texts.luau : {stale or 'aucune'}")


if __name__ == "__main__":
    main()
