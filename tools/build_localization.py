"""Table de traduction Roblox, toutes langues (Creator Hub → Localization → Upload CSV).

    py -3 tools/build_localization.py

Entrée : src/shared/Config/Texts.luau (anglais, source) et tools/localization/<langue>.tsv (clé de texte → traduction,
une ligne par clé, séparées par une tabulation). Le nom du fichier est le code de langue Roblox (fr, es, pt, de…).
Sortie : assets/localization/MogLife_localization.csv (colonnes Key, Context, Example, Source, puis une par langue).
Roblox remplace chaque texte affiché dont la Source correspond : une phrase source n'apparaît qu'une fois.
Les noms propres (prénoms, noms des tenues Robux, stades) restent en anglais dans toutes les langues : ils sont écrits
tels quels pour que la traduction automatique de Roblox ne les déforme pas.
Le script signale les traductions dont les emplacements {nom} ne correspondent pas à la source.
"""

import csv
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
TEXTS = os.path.join(ROOT, "src", "shared", "Config", "Texts.luau")
LOC = os.path.join(HERE, "localization")
OUT = os.path.join(ROOT, "assets", "localization", "MogLife_localization.csv")

# Ordre des colonnes (codes de langue Roblox, voir create.roblox.com/docs/production/localization/language-codes)
LANGS = ["fr", "es", "pt", "de", "it", "ru", "pl", "tr", "id", "vi", "th", "ja", "ko", "zh-hans", "zh-hant", "ar"]

# Clés gardées en anglais partout (noms propres)
KEEP = re.compile(r"^(Nick\.First\.|StyleSet\.|Stage\.|Loading\.Title$|Nick\.Title\.GodMogger$)")


def load_texts():
    source = open(TEXTS, encoding="utf-8").read()
    pairs = re.findall(r'^\s*\["([^"]+)"\]\s*=\s*"((?:[^"\\]|\\.)*)"', source, re.M)
    return [(k, v.replace('\\"', '"').replace("\\n", "\n")) for k, v in pairs]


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
        for lang in LANGS:
            if KEEP.match(key):
                value = src
            else:
                value = by_source[lang].get(src, "")
            if value and placeholders(value) != placeholders(src):
                problems.append(f"{lang}:{key}")
            if not value:
                missing[lang] += 1
            row[lang] = value
        rows.append(row)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["Key", "Context", "Example", "Source"] + LANGS)
        w.writeheader()
        w.writerows(rows)
    print(f"{len(rows)} phrases -> {OUT}")
    print("Sans traduction : " + ", ".join(f"{lang} {n}" for lang, n in missing.items()))
    print(f"Emplacements différents : {problems or 'aucun'}")
    stale = [f"{lang}:{k}" for lang in LANGS for k in tables[lang] if k not in keys]
    print(f"Clés absentes de Texts.luau : {stale or 'aucune'}")


if __name__ == "__main__":
    main()
