"""Pull English glosses, noun gender, IPA and one example sentence for every headword of a
frequency list out of a kaikki.org Wiktionary extract.

usage: extract_glosses.py LANG KAIKKI.jsonl|- WORDS.csv OUT.json [OVERRIDES.json] [--keep SUBSET.jsonl]

The extract is read line by line, so it can be streamed straight from kaikki.org:

    curl -fsSL https://kaikki.org/dictionary/Spanish/kaikki.org-dictionary-Spanish.jsonl |
      python3 -I extract_glosses.py es - ../spanish/top-5000-words.csv ../spanish/top-5000-glosses.json

--keep writes the extract's entries for the list's headwords to SUBSET.jsonl, a small file
that can stand in for the full extract on later runs. OVERRIDES.json is the language's
overrides file: its "glosses" key replaces fields for given headwords, for example
    "glosses": {"su|det": {"gloss": "his, her, its, their, your"}}

OUT.json maps "word|pos" (as in the CSV) to
    {"gloss": short translation for a flash card, "senses": up to 4 fuller glosses,
     "gender": "m" | "f" | "mf" | null, "ipa": "/…/" | null,
     "example": {"text": …, "translation": …} | null}
"""
import csv, json, re, sys

args = sys.argv[1:]
keep = None
if "--keep" in args:
    i = args.index("--keep")
    keep = args[i + 1]
    del args[i:i + 2]
lang, src, words_csv, dst = args[:4]
overrides = {}
if len(args) > 4:
    with open(args[4], encoding="utf-8") as f:
        overrides = json.load(f).get("glosses", {})

# CSV part of speech -> kaikki part of speech, in order of preference.
POS = {
    "noun": ["noun"], "verb": ["verb"], "adj": ["adj"], "adv": ["adv"],
    "pron": ["pron", "det"], "det": ["det", "article", "pron", "adj"],
    "art": ["article", "det"], "prep": ["prep", "contraction"], "conj": ["conj"],
    "num": ["num", "adj", "noun"], "interj": ["intj"],
}
# Senses with these tags only teach a side meaning: used only if nothing else is left.
MINOR = {"archaic", "obsolete", "rare", "dated", "dialectal", "historical", "nonstandard", "uncommon",
         "Internet", "euphemistic", "humorous", "poetic", "literary", "ironic", "figuratively",
         "vulgar", "slang", "derogatory", "offensive"}
SKIP = {"form-of", "alt-of", "abbreviation", "misspelling", "alternative", "obsolete-form"}

with open(words_csv, encoding="utf-8") as f:
    rows = list(csv.DictReader(f))
wanted = {}
for r in rows:
    wanted.setdefault(r["word"], []).append(r["pos"])

WORD_RE = re.compile(r'"word": "((?:[^"\\]|\\.)*)"')


def _unescape(s):
    try:
        return json.loads('"' + s + '"')
    except json.JSONDecodeError:
        return s


entries = {}  # word -> list of kaikki entries (trimmed), in file order
fh = sys.stdin if src == "-" else open(src, encoding="utf-8")
kept = open(keep, "w", encoding="utf-8") if keep else None
for n, line in enumerate(fh, 1):
    # Cheap pre-filter before parsing: one of the line's "word" values must be a headword we
    # need. Nested objects (synonyms, derived terms) have "word" keys too, often before the
    # entry's own, so every occurrence is checked.
    if not any(m.group(1) in wanted or ("\\" in m.group(1) and _unescape(m.group(1)) in wanted)
               for m in WORD_RE.finditer(line)):
        continue
    d = json.loads(line)
    word = d.get("word")
    if word not in wanted or d.get("lang_code", lang) != lang:
        continue
    if kept:
        kept.write(line if line.endswith("\n") else line + "\n")
    entries.setdefault(word, []).append({
        "pos": d.get("pos"),
        "head": [h.get("expansion", "") for h in d.get("head_templates", [])],
        "ipa": [s["ipa"] for s in d.get("sounds", []) if "ipa" in s and s["ipa"].startswith("/")],
        "senses": [{
            "glosses": s.get("glosses", []),
            "tags": s.get("tags", []),
            "examples": [e for e in s.get("examples", [])
                         if e.get("type") == "example" and (e.get("english") or e.get("translation"))],
        } for s in d.get("senses", [])],
    })
    if n % 200000 == 0:
        print(f"{lang}: {n} lines, {len(entries)} words found", file=sys.stderr)


def clean(gloss):
    """'to be (essentially or identified as)' -> 'to be'; drops trailing qualifiers."""
    g = re.sub(r"\s*\([^()]*\)", "", gloss).strip()
    g = re.sub(r"\s*\[[^\]]*\]", "", g).strip()
    g = g.rstrip(";:,. ")
    return g or gloss.strip()


def gender(word, heads):
    for h in heads:
        m = re.match(re.escape(word) + r"\s+(m or f|m and f|mf|m|f|by sense)\b", h)
        if m:
            g = m.group(1)
            return {"m or f": "mf", "m and f": "mf", "by sense": "mf"}.get(g, g)
    return None


out, missing = {}, []
for r in rows:
    word, pos = r["word"], r["pos"]
    key = f"{word}|{pos}"
    cands = entries.get(word, [])
    order = []
    for p in pos.split("/"):
        order += [kp for kp in POS.get(p, [p]) if kp not in order]
    chosen = [e for p in order for e in cands if e["pos"] == p]
    if not chosen:
        chosen = [e for e in cands if e["pos"] not in ("name", "suffix", "prefix", "character", "symbol")]

    senses = [s for e in chosen for s in e["senses"]
              if s["glosses"] and not SKIP & set(s["tags"])]
    if not senses:
        # Function words are often "form of" another (Spanish mi of mío) yet gloss well.
        senses = [s for e in chosen for s in e["senses"]
                  if s["glosses"] and not re.match(r"(plural|feminine|masculine|alternative|.*(person|participle|gerund|tense)\b.* of) ", s["glosses"][-1])]
    main = [s for s in senses if not MINOR & set(s["tags"])] or senses
    glosses = []
    for s in main:
        g = s["glosses"][-1]  # the most specific gloss of a nested sense
        if g not in glosses:
            glosses.append(g)
    if not glosses:
        missing.append(key)
        continue

    # Short form: the first few distinct cleaned glosses, kept short enough for a card.
    # Descriptive glosses ("Used after some verbs and …") only if there is nothing shorter.
    # Wiktionary capitalizes those and writes translations in lower case.
    short = []
    for g in glosses:
        for part in re.split(r"[;,.]\s*", clean(g)):
            part = re.sub(r"(^|\s+)(or|and)$", "", part.strip())
            if "noun" in pos:
                part = re.sub(r"^(a|an|the) (?=\w)", "", part)
            descriptive = part[:1].isupper() and part not in ("I", "OK") and len(part.split()) > 1
            if part and len(part) <= 32 and not descriptive and part.lower() not in (x.lower() for x in short):
                short.append(part)
        if len(short) >= 3:
            break
    if not short:
        short = [clean(glosses[0])]
    gloss = short[0]
    for part in short[1:]:
        if len(gloss) + len(part) + 2 > 42:
            break
        gloss += ", " + part

    example = None
    for s in main:
        for e in s["examples"]:
            text, tr = e["text"].strip(), (e.get("english") or e.get("translation")).strip()
            if 12 <= len(text) <= 90 and len(text.split()) >= 3 and len(tr) <= 110:
                example = {"text": text, "translation": tr}
                break
        if example:
            break

    first_pos = pos.split("/")[0]
    out[key] = {
        "gloss": gloss,
        "senses": glosses[:4],
        "gender": gender(word, [h for e in chosen if e["pos"] == "noun" for h in e["head"]])
                  if first_pos == "noun" or "noun" in pos else None,
        "ipa": next((i for e in chosen for i in e["ipa"]), None),
        "example": example,
    }

for key, fields in overrides.items():
    if key in out:
        out[key].update(fields)
    elif key in {f"{r['word']}|{r['pos']}" for r in rows}:
        out[key] = {"gloss": None, "senses": [], "gender": None, "ipa": None, "example": None, **fields}
        if key in missing:
            missing.remove(key)
    else:
        print(f"override for {key}: not in the list", file=sys.stderr)

with open(dst, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=0, sort_keys=False)
print(f"{lang}: glosses for {len(out)} of {len(rows)} headwords; missing: {len(missing)}", file=sys.stderr)
if missing:
    print("missing: " + ", ".join(missing[:80]), file=sys.stderr)
