"""Build the app's word decks from the frequency lists and their glosses.

usage: python3 -I Scripts/build_word_decks.py   (from packages/ios)

Reads  ../languages/<language>/top-5000-words.csv and top-5000-glosses.json
Writes Fremd/Content/<code>/words-<code>.json in the fremd.words/1 format (see FORMAT.md)
"""
import csv, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
LANGS = {"es": "spanish", "fr": "french", "it": "italian"}
CREDIT = ("Word frequency list based on wordfreq by Robyn Speer, OpenSubtitles (opensubtitles.org) "
          "and Wiktionary. Translations from English Wiktionary via kaikki.org. Licensed under CC BY-SA 4.0.")

for code, name in LANGS.items():
    src = os.path.join(ROOT, "..", "languages", name)
    with open(os.path.join(src, "top-5000-words.csv"), encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    with open(os.path.join(src, "top-5000-glosses.json"), encoding="utf-8") as f:
        glosses = json.load(f)

    words = []
    for r in rows:
        g = glosses.get(f"{r['word']}|{r['pos']}", {})
        entry = {
            "rank": int(r["rank"]),
            "word": r["word"],
            "pos": r["pos"],
            "perMillion": float(r["per_million"]),
            "forms": [x for x in r["forms"].split("|") if x and x != r["word"]],
            "gloss": g.get("gloss"),
        }
        senses = [s for s in g.get("senses") or [] if s != g.get("gloss")]
        if senses:
            entry["senses"] = senses
        for key in ("gender", "ipa", "example"):
            if g.get(key):
                entry[key] = g[key]
        words.append(entry)

    deck = {"format": "fremd.words/1", "language": code, "credit": CREDIT, "license": "CC BY-SA 4.0", "words": words}
    out_dir = os.path.join(ROOT, "Fremd", "Content", code)
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"words-{code}.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(deck, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    missing = sum(1 for w in words if not w["gloss"])
    print(f"{code}: {len(words)} words, {missing} without a gloss, {os.path.getsize(out) // 1024} KB -> {os.path.relpath(out, ROOT)}",
          file=sys.stderr)
