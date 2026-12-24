"""German translations for every headword of a frequency list, from German Wiktionary.

usage: extract_glosses_de.py LANG DEWIKT.jsonl[.gz]|- WORDS.csv GLOSSES_EN.json OUT.json [OVERRIDES.json]

DEWIKT is kaikki.org's raw extract of German Wiktionary (raw-wiktextract-data.jsonl.gz from
https://kaikki.org/dewiktionary/rawdata.html), read line by line in about 15 seconds. A word's
German meaning is looked for in this order:

1. the language's own entry ("casa", Spanish noun), whose senses are German glosses; these
   cover a fifth of the Spanish list and two thirds of the Italian one
2. German entries ("Haus") whose translation tables list the word; each table row also lists
   the English translation of that sense, which must match the English gloss in GLOSSES_EN.json
   (made by extract_glosses.py), so "pasar" isn't glossed with every German verb it can translate
3. German words that translate the English gloss and are spelled like the word, as
   "provincia" and "Provinz" through "province"
4. for an adverb in -mente or -ment, the gloss of its adjective

Words still without a gloss get one by hand, in the "glosses_de" key of OVERRIDES.json, which
also corrects wrong ones:
    "glosses_de": {"su|det": {"gloss": "sein, ihr, Ihr"}}

OUT.json maps "word|pos" (as in the CSV) to
    {"gloss": short German translation or null, "senses": up to 4 fuller meanings or null,
     "example": {"text": …, "translation": …} | null,
     "via": "entry" | "table" | "cognate" | "derived" | "override" | null}
"""
import csv, difflib, gzip, json, math, re, sys, unicodedata
from collections import defaultdict

args = sys.argv[1:]
lang, src, words_csv, glosses_en, dst = args[:5]
overrides = {}
if len(args) > 5:
    with open(args[5], encoding="utf-8") as f:
        overrides = json.load(f).get("glosses_de", {})

# CSV part of speech -> German Wiktionary parts of speech that can translate it.
POS = {
    "noun": {"noun"}, "verb": {"verb"}, "adj": {"adj", "participle"}, "adv": {"adv", "adj"},
    "pron": {"pron", "det", "article"}, "det": {"det", "pron", "article", "adj", "num"},
    "art": {"article", "det"}, "prep": {"prep", "postp", "contraction", "adv"},
    "conj": {"conj", "adv"}, "num": {"num", "adj", "noun"}, "interj": {"intj", "phrase", "particle", "adv"},
}

ARTICLES = {
    "es": r"(el|la|los|las|un|una|lo)\s+",
    "fr": r"(le|la|les|un|une|l')\s*",
    "it": r"(il|lo|la|i|gli|le|un|uno|una|l')\s*",
}
art_re = re.compile(r"^" + ARTICLES[lang], re.I)
de_art_re = re.compile(r"^(der|die|das|den|dem|des|ein|eine|einen|einem|einer)\s+")


def norm_foreign(s):
    """Spellings in a translation table, split and stripped of notes and articles."""
    s = re.sub(r"\([^)]*\)|\[[^\]]*\]", "", s)
    out = []
    for part in re.split(r"[,;/]", s):
        part = art_re.sub("", part.strip()).strip(" .!?¡¿").lower()
        if part:
            out.append(part)
    return out


def english_terms(entry):
    """The English gloss and senses as matchable terms, most important first."""
    terms = []
    for text in [entry.get("gloss") or ""] + (entry.get("senses") or []):
        text = re.sub(r"\([^)]*\)", "", text)
        for part in re.split(r"[,;/]", text):
            part = part.strip().lower()
            part = re.sub(r"^(to|a|an|the)\s+", "", part)
            if part and part not in terms:
                terms.append(part)
    return terms


def en_match(term_list, en_words):
    """Position of the first English term a table row's English translation matches."""
    cands = set()
    for w in en_words:
        for part in re.split(r"[,;/]", re.sub(r"\([^)]*\)", "", w)):
            part = re.sub(r"^(to|a|an|the)\s+", "", part.strip().lower())
            if part:
                cands.add(part)
    for i, term in enumerate(term_list):
        for c in cands:
            if term == c or term.startswith(c + " "):
                return i
    return None


WORDS = re.compile(r"\w+", re.U)


GENDER_MARK = re.compile(r"\s+(m|f|n|mf|m/f|Pl|pl)\.?$")
DESCRIPTIVE = re.compile(r"\b(drückt|Plural|Singular|bezeichnet|Bezeichnung|Ausdruck|Verwendung|"
                         r"Kurzform|Abkürzung|Form|Variante|meist|oft|selten|veraltet|umgangssprachlich|"
                         r"übertragen|figurativ|eines|einer|einem|des)\b")


def short_parts(gloss):
    """The parts of a German gloss short enough to be a translation, not a definition."""
    if gloss.rstrip().endswith(":"):
        return []
    if ":" in gloss:
        left, right = gloss.rsplit(":", 1)
        right_ok = len(WORDS.findall(right)) <= 4
        gloss = right if right_ok else left
    gloss = re.sub(r"\([^)]*\)|\[[^\]]*\]", "", gloss)
    parts = []
    for part in re.split(r"[,;]", gloss):
        part = GENDER_MARK.sub("", de_art_re.sub("", part.strip())).strip(" .…")
        if not part or "…" in part or DESCRIPTIVE.search(part):
            continue
        words = WORDS.findall(part)
        if 1 <= len(words) <= 3 and len(part) <= 28 and part.lower() not in ("u", "a", "etc", "o"):
            parts.append(part)
    return parts


def full_sense(gloss):
    gloss = re.sub(r"\s+", " ", gloss).strip()
    if gloss.endswith(":"):
        return None
    if ":" in gloss:
        left, right = gloss.rsplit(":", 1)
        if len(WORDS.findall(right)) <= 4:
            gloss = right.strip()
    gloss = re.sub(r"\s+(m|f|n)\b(?=,|$)", "", de_art_re.sub("", gloss))
    return gloss if 2 <= len(gloss) <= 80 else None


def join(parts, limit=40):
    out = []
    for p in parts:
        if p.lower() in (x.lower() for x in out):
            continue
        if out and len(", ".join(out + [p])) > limit:
            break
        out.append(p)
        if len(out) == 3:
            break
    return ", ".join(out) if out else None


rows = list(csv.DictReader(open(words_csv, encoding="utf-8")))
en = json.load(open(glosses_en, encoding="utf-8"))
wanted = {r["word"].lower() for r in rows}

# One pass over the extract.
direct = defaultdict(list)          # word -> entries of LANG
table = defaultdict(list)           # word -> German translation-table rows that list it
english = defaultdict(set)          # English word -> German words it translates
code_tag = f'"lang_code": "{lang}"'
opener = gzip.open if src.endswith(".gz") else open
stream = sys.stdin if src == "-" else opener(src, "rt", encoding="utf-8")
for line in stream:
    head = line[:600]
    is_direct = code_tag in head
    is_german = '"lang_code": "de"' in head and '"translations"' in line
    if not (is_direct or is_german):
        continue
    d = json.loads(line)
    if d.get("lang_code") == lang and d.get("word", "").lower() in wanted:
        direct[d["word"].lower()].append(d)
    elif d.get("lang_code") == "de" and d.get("pos") not in ("name", "abbrev", "suffix", "prefix"):
        pop = len(d.get("translations", []))
        for t in d.get("translations", []):
            if t.get("lang_code") == "en" and t.get("word"):
                for part in re.split(r"[,;/]", re.sub(r"\([^)]*\)", "", t["word"])):
                    part = re.sub(r"^(to|a|an|the)\s+", "", part.strip().lower())
                    if part:
                        english[part].add((d["word"], d.get("pos"), pop))
        groups = {}
        for t in d.get("translations", []):
            if t.get("lang_code") in (lang, "en") and t.get("word"):
                g = groups.setdefault(t.get("sense_index") or "?", {lang: [], "en": []})
                g[t["lang_code"]].append(t["word"])
        en_all = [w for g in groups.values() for w in g["en"]]
        for si, g in groups.items():
            listed = [w for t in g[lang] for w in norm_foreign(t)]
            for pos_in_row, w in enumerate(dict.fromkeys(listed)):
                if w in wanted:
                    table[w].append({"de": d["word"], "pos": d.get("pos"), "sense": si,
                                     "first": pos_in_row == 0, "en": g["en"], "en_all": en_all,
                                     "pop": len(d.get("translations", []))})


def from_entries(word, pos_set):
    """Gloss, senses and example from the language's own entries of a matching part of speech."""
    parts, senses, example = [], [], None
    for d in direct.get(word.lower(), []):
        if d.get("word") != word or d.get("pos") not in pos_set:
            continue
        for s in d.get("senses", []):
            if s.get("form_of") or "form-of" in (s.get("tags") or []):
                continue
            for g in s.get("glosses", []):
                parts.extend(short_parts(g))
                full = full_sense(g)
                if full and full not in senses:
                    senses.append(full)
            for ex in s.get("examples", []):
                text, tr = ex.get("text", "").strip(), (ex.get("translation") or "").strip()
                if example is None and text and tr and 12 <= len(text) <= 90 and len(text.split()) >= 3 \
                        and len(tr) <= 120:
                    example = {"text": text, "translation": tr}
    return parts, senses[:4], example


def from_tables(word, pos_set, terms, strict_pos=True):
    """German words whose translation tables list the word: {German: (score, English match)}."""
    scores = {}
    for row in table.get(word.lower(), []):
        if strict_pos and row["pos"] not in pos_set:
            continue
        match = en_match(terms, row["en"]) if terms else None
        score = 0.0
        if match is not None:
            score += 10 - min(match, 8)
        elif terms:
            # The English matches another sense of the German word: weaker evidence.
            match = en_match(terms, row["en_all"])
            if match is not None:
                score += 7 - min(match, 6)
        score += {"1": 2, "2": 1}.get(row["sense"], 0)
        score += 1 if row["first"] else 0
        score += min(3.0, math.log10(row["pop"] + 1))
        prev = scores.get(row["de"])
        if prev is None:
            scores[row["de"]] = [score, match, row["pop"]]
        else:
            prev[0] = max(prev[0], score) + 0.25
            if match is not None and (prev[1] is None or match < prev[1]):
                prev[1] = match
    return scores


def table_picks(scores, poses):
    ranked = sorted(((w, v) for w, v in scores.items() if looks_like(w, poses)),
                    key=lambda kv: (-kv[1][0], kv[0]))
    if not ranked:
        return [], False
    top, confirmed = ranked[0][1][0], ranked[0][1][1] is not None
    picks = [w for w, (sc, m, pop) in ranked if sc >= top - 3 and (m is not None or not confirmed)]
    # Words translated into few languages are rare or regional (hackeln, Chose): only as a
    # last resort.
    common = [w for w in picks if scores[w][2] >= 12]
    return (common or picks[:1]), confirmed


MULTIWORD_OK = {"verb", "adv", "prep", "conj", "interj", "pron", "det"}


def looks_like(part, poses):
    """German spelling agrees with the part of speech: nouns are capitalized, verbs end in -n."""
    last = part.split()[-1]
    checks = []
    for p in poses:
        if p == "noun":
            checks.append(last[:1].isupper())
        elif p == "verb":
            checks.append(last.endswith("n") and last[:1].islower())
        elif p in ("adj", "adv", "prep", "conj", "pron", "det", "art"):
            checks.append(part[:1].islower())
        else:
            checks.append(True)
    return any(checks)


def order_entry_parts(parts, scores, poses):
    """Entry glosses ranked: confirmed by a table first, by English match; then single words."""
    seen, ranked = set(), []
    for i, p in enumerate(parts):
        if p.lower() in seen or not looks_like(p, poses):
            continue
        seen.add(p.lower())
        sc = scores.get(p)
        multi = " " in p
        if multi and sc is None and (not (set(poses) & MULTIWORD_OK) or len(p.split()) > 2):
            continue
        key = (0, sc[1] if sc[1] is not None else 50, i) if sc else (1 if not multi else 2, 99, i)
        ranked.append((key, p))
    ranked.sort()
    # An unconfirmed phrase only when nothing better is there.
    if any(k[0] < 2 for k, _ in ranked):
        ranked = [(k, p) for k, p in ranked if k[0] < 2]
    return [p for _, p in ranked]


def skeleton(w):
    """A rough spelling-neutral form, to spot cognates: provincia ~ Provinz."""
    w = unicodedata.normalize("NFD", w.lower())
    w = "".join(c for c in w if unicodedata.category(c) != "Mn")
    for a, b in (("sch", "sk"), ("ph", "f"), ("th", "t"), ("qu", "k"), ("ch", "k"), ("gn", "n"),
                 ("tz", "s"), ("ce", "se"), ("ci", "si"), ("c", "k"), ("z", "s"), ("y", "i"),
                 ("v", "w"), ("é", "e")):
        w = w.replace(a, b)
    w = re.sub(r"(.)\1", r"\1", w)
    return re.sub(r"[aeiou]+$", "", w)


def cognates(word, pos_set, terms, poses):
    """German words that translate one of the first English terms and look like the word."""
    best = []
    sk = skeleton(word)
    for rank, term in enumerate(terms[:4]):
        for de, pos, pop in english.get(term, ()):
            if pos not in pos_set or not looks_like(de, poses):
                continue
            ratio = difflib.SequenceMatcher(None, sk, skeleton(de)).ratio()
            if ratio >= 0.7 and pop >= 5:
                best.append((ratio - rank * 0.05 + min(0.1, pop / 2000), de))
    best.sort(reverse=True)
    return list(dict.fromkeys(de for _, de in best))


def adverb_base(word):
    """The adjective an adverb in -mente/-ment comes from, in the spellings it may have."""
    if lang in ("es", "it") and word.endswith("mente"):
        stem = word[:-5]
        cands = [stem, stem[:-1] + "o" if stem.endswith("a") else stem]
        if lang == "it" and stem[-1:] in ("l", "r"):
            cands.append(stem + "e")
        return cands
    if lang == "fr" and word.endswith("ment"):
        stem = word[:-4]
        if stem.endswith("am"):
            return [stem[:-2] + "ant"]
        if stem.endswith("em"):
            return [stem[:-2] + "ent"]
        return [stem, stem[:-1], stem[:-1] + "f" if stem.endswith("ve") else stem]
    return []


out, stats = {}, defaultdict(int)
for r in rows:
    key = f"{r['word']}|{r['pos']}"
    poses = r["pos"].split("/")
    pos_set = set().union(*(POS.get(p, {p}) for p in poses))
    terms = english_terms(en.get(key, {}))
    parts, senses, example = from_entries(r["word"], pos_set)
    scores = from_tables(r["word"], pos_set, terms)
    picks, confirmed = table_picks(scores, poses)
    if not picks:
        # A different part of speech, if the English gloss confirms it (Spanish adverb,
        # German adjective).
        loose = {w: v for w, v in from_tables(r["word"], pos_set, terms, strict_pos=False).items()
                 if v[1] is not None}
        picks, confirmed = table_picks(loose, poses)
        scores = scores or loose
    parts = order_entry_parts(parts, scores, poses)
    entry = {"gloss": None, "senses": senses or None, "example": example, "via": None}
    picks = picks if confirmed else []
    if parts:
        # Entry glosses a table confirms, then the best table words, then the entry's
        # other glosses.
        sure = [p for p in parts if scores.get(p) and scores[p][1] is not None]
        strong = [p for p in picks if scores[p][1] is not None and scores[p][1] <= 2]
        rest = [p for p in parts if p not in sure]
        if sure or strong:
            rest = rest[:1]
        entry["gloss"] = join(sure + strong + rest + picks)
        entry["via"] = "entry"
    elif picks:
        entry["gloss"] = join(picks)
        entry["via"] = "table"
    if not entry["gloss"]:
        found = cognates(r["word"], pos_set, terms, poses)
        if found:
            entry["gloss"] = join(found)
            entry["via"] = "cognate"
    out[key] = entry

# Adverbs in -mente/-ment take their adjective's gloss.
by_word = defaultdict(list)
for k, e in out.items():
    by_word[k.split("|")[0]].append((k, e))
for r in rows:
    key = f"{r['word']}|{r['pos']}"
    entry = out[key]
    if not entry["gloss"] and r["pos"].startswith("adv"):
        for base in adverb_base(r["word"]):
            for k, e in by_word.get(base, []):
                lower = [p for p in (e["gloss"] or "").split(", ") if p[:1].islower()]
                if k.split("|")[1].startswith("adj") and lower and e["via"] != "derived":
                    entry["gloss"], entry["via"] = ", ".join(lower[:2]), "derived"
                    break
            if entry["gloss"]:
                break
    ov = overrides.get(key)
    if ov:
        entry.update(ov)
        entry["via"] = "override"
    stats[entry["via"]] += 1

with open(dst, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=0)
print(lang, dict(stats), "examples", sum(1 for e in out.values() if e["example"]))
