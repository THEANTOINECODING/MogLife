"""Table de traduction française pour la localisation Roblox (Creator Hub → Localization → Upload CSV).

    py -3 tools/build_fr_localization.py

Entrée : src/shared/Config/Texts.luau (anglais, source) et tools/localization/fr.tsv (clé de texte → français).
Sortie : assets/localization/MogLife_fr.csv (colonnes Key, Context, Example, Source, fr).
Roblox remplace chaque texte affiché dont la Source correspond : une phrase source n'apparaît qu'une fois.
Les textes sans traduction (emoji, symboles, noms propres) restent en anglais ou passent par la traduction automatique.
Le script signale les traductions dont les emplacements {nom} ne correspondent pas à la source.
"""

import csv
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
TEXTS = os.path.join(ROOT, "src", "shared", "Config", "Texts.luau")
FR = os.path.join(HERE, "localization", "fr.tsv")
OUT = os.path.join(ROOT, "assets", "localization", "MogLife_fr.csv")


def load_texts():
    source = open(TEXTS, encoding="utf-8").read()
    pairs = re.findall(r'^\s*\["([^"]+)"\]\s*=\s*"((?:[^"\\]|\\.)*)"', source, re.M)
    return [(k, v.replace('\\"', '"').replace("\\n", "\n")) for k, v in pairs]


def main():
    texts = load_texts()
    by_key = dict(texts)
    fr = {}
    for line in open(FR, encoding="utf-8").read().splitlines():
        if line.strip() and not line.startswith("#"):
            key, text = line.split("\t", 1)
            fr[key] = text
    rows, seen, problems = [], set(), []
    for key, src in texts:
        if src in seen or key not in fr:
            continue
        seen.add(src)
        if sorted(re.findall(r"\{\w+\}", src)) != sorted(re.findall(r"\{\w+\}", fr[key])):
            problems.append(key)
        rows.append({"Key": key, "Context": "", "Example": "", "Source": src, "fr": fr[key]})
    stale = [k for k in fr if k not in by_key]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["Key", "Context", "Example", "Source", "fr"])
        w.writeheader()
        w.writerows(rows)
    print(f"{len(rows)} traductions -> {OUT}")
    print(f"Emplacements différents : {problems or 'aucun'}")
    print(f"Clés de fr.tsv absentes de Texts.luau : {stale or 'aucune'}")


if __name__ == "__main__":
    main()
