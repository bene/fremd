"""Build the app's word decks from the frequency lists and their glosses.

usage: python3 -I Scripts/build_word_decks.py   (from packages/ios)

Reads  ../languages/<language>/top-5000-words.csv, top-5000-glosses.json (English) and
       top-5000-glosses-de.json (German)
Writes Fremd/Content/<code>/words-<code>.json in the fremd.words/2 format (see FORMAT.md):
       gloss and senses carry one value per native language, and each example its translation
"""
import csv, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
LANGS = {"es": "spanish", "fr": "french", "it": "italian"}
CREDIT = ("Word frequency list based on wordfreq by Robyn Speer, OpenSubtitles (opensubtitles.org) "
          "and Wiktionary. Translations from English and German Wiktionary via kaikki.org. Licensed under CC BY-SA 4.0.")

for code, name in LANGS.items():
    src = os.path.join(ROOT, "..", "languages", name)
    with open(os.path.join(src, "top-5000-words.csv"), encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    with open(os.path.join(src, "top-5000-glosses.json"), encoding="utf-8") as f:
        glosses = json.load(f)
    with open(os.path.join(src, "top-5000-glosses-de.json"), encoding="utf-8") as f:
        glosses_de = json.load(f)

    words = []
    for r in rows:
        key = f"{r['word']}|{r['pos']}"
        g, d = glosses.get(key, {}), glosses_de.get(key, {})
        entry = {
            "rank": int(r["rank"]),
            "word": r["word"],
            "pos": r["pos"],
            "perMillion": float(r["per_million"]),
            "forms": [x for x in r["forms"].split("|") if x and x != r["word"]],
        }
        gloss = {lang: v.get("gloss") for lang, v in (("en", g), ("de", d)) if v.get("gloss")}
        if gloss:
            entry["gloss"] = gloss
        senses = {lang: [s for s in v.get("senses") or [] if s != v.get("gloss")] for lang, v in (("en", g), ("de", d))}
        senses = {lang: v for lang, v in senses.items() if v}
        if senses:
            entry["senses"] = senses
        for field in ("gender", "ipa"):
            if g.get(field):
                entry[field] = g[field]
        # Each Wiktionary has its own examples: keep one translated into each language.
        examples = [{"text": v["example"]["text"], "translation": {lang: v["example"]["translation"]}}
                    for lang, v in (("de", d), ("en", g)) if v.get("example")]
        if examples:
            entry["examples"] = examples
        words.append(entry)

    deck = {"format": "fremd.words/2", "language": code, "credit": CREDIT, "license": "CC BY-SA 4.0", "words": words}
    out_dir = os.path.join(ROOT, "Fremd", "Content", code)
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"words-{code}.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(deck, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    missing = sum(1 for w in words if "en" not in w.get("gloss", {}) or "de" not in w.get("gloss", {}))
    print(f"{code}: {len(words)} words, {missing} without a gloss, {os.path.getsize(out) // 1024} KB -> {os.path.relpath(out, ROOT)}",
          file=sys.stderr)
