"""Condense a kaikki.org (English Wiktionary) extract into a lexicon.

usage: build_lexicon.py LANG KAIKKI.jsonl OUT.pkl [COMPOUNDS.txt]
(COMPOUNDS.txt, for languages whose annotation rejoins hyphenated words: default OUT-compounds.txt)

lexicon.pkl = {
  "lemmas":   {word: {pos: [first glosses...]}}         # entries with real (non form-of) senses
  "gender":   {(word, pos): set("masculine"/"feminine")}
  "inflect":  {form: [(lemma, pos, frozenset(tags))]}    # form-of senses + lemma inflection tables
  "alt":      {form: [(lemma, pos)]}                     # alternative spellings
  "masc_of":  {feminine_noun: masculine_counterpart}
}
"""
import collections, importlib, json, os, pickle, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

SKIP_FORM_TAGS = {"table-tags", "inflection-template", "class", "romanization", "alternative",
                  "archaic", "obsolete", "dated", "error-unknown-tag", "misspelling", "nonstandard",
                  "pronunciation-spelling", "dialectal", "superseded", "abbreviation"}
# only for form-of senses: register tags like "archaic" are often inherited from the headword
# line (e.g. "fin m or (archaic) f"), so they must not hide real lemma senses
SKIP_FORM_SENSE_TAGS = {"misspelling", "pronunciation-spelling", "nonstandard"}
# a verb sense glossed "past participle of morire" without a form-of link (Italian morto)
PARTICIPLE_GLOSS = re.compile(r"^(past|present) participle of (\w+)$")


def target_words(s):
    """the headwords a form-of / alt-of target names, as one-word keys:
    "decir combined with indirect object me and direct object lo" -> [decir];
    "avere and (obsolete) havere" -> [avere]; "fondare and fondere" -> [fondare, fondere]; "uovo m" -> [uovo]"""
    s = re.split(r"\s+combined\s+with\s+|\s*\(|,", s.strip())[0].strip()
    out = []
    for w in re.split(r"\s+(?:and|or)(?:\s+|$)", s):
        w = re.sub(r"\s+(?:m|f|n|mf|m or f|f or m)(?:\s+(?:pl|sg|by sense))*$", "", w.strip()).lower()
        if w and " " not in w:
            out.append(w)
    return out


def main(lang_code, path, out, compounds_out=None):
    lang = importlib.import_module(f"lang_{lang_code}")
    lemmas = collections.defaultdict(lambda: collections.defaultdict(list))
    gender = collections.defaultdict(set)
    inflect = collections.defaultdict(list)
    alt = collections.defaultdict(list)
    masc_of = {}
    compounds = collections.defaultdict(list)  # Italian dimmi / farlo: resolved after the pass
    suspect = []
    n = 0
    with open(path, encoding="utf-8") as f:
        for line in f:
            e = json.loads(line)
            if e.get("lang_code") != lang.CODE:
                continue
            n += 1
            word, pos = e["word"], e.get("pos", "")
            if " " in word:
                continue
            key = word.lower()
            has_lemma_sense = False
            for s in e.get("senses", []):
                tags = set(s.get("tags", []))
                if s.get("form_of") and tags & SKIP_FORM_SENSE_TAGS:
                    continue
                if "misspelling" in tags:
                    continue
                if lang.COMPOUND_OF and "compound-of" in tags and not s.get("form_of"):
                    # "compound of di', the imperative of dire, with mi": the verb is among the links
                    words = [lk[0].lower() for lk in s.get("links", []) if lk and lk[0]]
                    g = " ".join(s.get("glosses", [""]))
                    compounds[key].append((words, frozenset(t for t in ("infinitive", "gerund", "imperative")
                                                            if t in g) | {"combined-form"}))
                    continue
                m = PARTICIPLE_GLOSS.match((s.get("glosses") or [""])[0]) if pos == "verb" and not s.get("form_of") else None
                if m:
                    s = dict(s, form_of=[{"word": m.group(2)}])
                    tags |= {"participle", m.group(1)}
                if s.get("form_of"):
                    for target in (t for fo in s["form_of"] for t in target_words(fo["word"])):
                        # agreement forms share the participle's stem; a few kaikki entries point
                        # elsewhere ("fatiguée: feminine singular of parlé"): checked after the pass
                        if "participle" in tags and tags & {"feminine", "plural"} and \
                                lang.deaccent(target)[:2] != lang.deaccent(key)[:2]:
                            suspect.append((key, target, pos, frozenset(tags)))
                            continue
                        inflect[key].append((target, pos, frozenset(tags)))
                elif s.get("alt_of"):
                    for target in (t for ao in s["alt_of"] for t in target_words(ao["word"])):
                        alt[key].append((target, pos))
                elif "form-of" in tags or "alt-of" in tags:
                    continue
                elif s.get("glosses"):
                    has_lemma_sense = True
                    if len(lemmas[key][pos]) < 3:
                        lemmas[key][pos].append(s["glosses"][0][:90])
                    for g in ("masculine", "feminine"):
                        if g in tags:
                            gender[(key, pos)].add(g)
            if has_lemma_sense:
                if word[:1].isupper():
                    lemmas[key][pos].append("<CAPITALIZED>")
                for fm in e.get("forms", []):
                    form = fm.get("form", "")
                    tags = set(fm.get("tags", []))
                    if not form or " " in form or tags & SKIP_FORM_TAGS:
                        continue
                    if pos == "noun":
                        if tags == {"masculine"}:
                            if not word[:1].isupper():  # Cosa (what's-her-name) / Coso is no pair for cosa
                                masc_of.setdefault(key, form.lower())
                            continue
                        if tags - {"plural", "singular"}:
                            continue  # counterpart, diminutive, ... = other lemmas
                    if pos == "adj" and tags & {"comparative", "superlative", "diminutive", "augmentative"}:
                        continue
                    if form.lower() != key:
                        inflect[form.lower()].append((key, pos, frozenset(tags)))
    if lang.STRESS_MARKS:  # Wiktionary marks stress in some targets: destinàto -> destinato
        def unmark(t):
            if t in lemmas:
                return t
            plain = lang.deaccent(t[:-1]) + t[-1:]
            return plain if plain in lemmas or plain in inflect else t
        for form, lst in inflect.items():
            inflect[form] = [(unmark(t), p, tg) for t, p, tg in lst]
    for key, target, pos, tags in suspect:  # kept if it points at the verb itself (idos -> ir)
        if "verb" in lemmas.get(target, {}):
            inflect[key].append((target, pos, tags))
    for key, senses in compounds.items():
        for words, tags in senses:
            verb = next((w for w in words if "verb" in lemmas.get(w, {})), None)
            if verb:
                inflect[key].append((verb, "verb", tags))
    if lang.MERGE_COMPOUNDS:  # hyphenated words annotate.py may rejoin (là-bas, week-end)
        hyph = sorted(k for k in set(lemmas) | set(inflect)
                      if "-" in k.strip("-") and any(p != "name" for p in lemmas.get(k, {"x": 0})))
        with open(compounds_out or re.sub(r"\.pkl$", "", out) + "-compounds.txt", "w", encoding="utf-8") as f:
            f.write("\n".join(hyph) + "\n")
    lex = {
        "lemmas": {k: dict(v) for k, v in lemmas.items()},
        "gender": dict(gender),
        "inflect": dict(inflect),
        "alt": dict(alt),
        "masc_of": masc_of,
    }
    with open(out, "wb") as f:
        pickle.dump(lex, f)
    print("entries", n, "lemma words", len(lex["lemmas"]), "inflected forms", len(lex["inflect"]),
          "alt", len(lex["alt"]), "masc_of", len(masc_of))


if __name__ == "__main__":
    main(*sys.argv[1:5])
