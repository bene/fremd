"""Run spaCy over one shard of a corpus and count word-form *types* in context.

usage: annotate.py LANG PATH {subs,news,wiki} SHARD NSHARDS OUT [--max-words N] [--compounds FILE]

Output TSV columns:
  form  upos  morph  spacy_lemma  prev_clitic  next_word  initial  cap  propn_adj  count
`initial` = 1 if the token starts a sentence/utterance (capitalisation there is
ambiguous, so PROPN tags are unreliable); `cap` = token was capitalised;
`propn_adj` = a neighbouring token is PROPN (multi-word names like "Estados Unidos");
`prev_clitic` / `next_word` = context the language's rules use (see lang_<code>.py).
With --compounds, words that spaCy splits but the lexicon lists whole (French là-bas,
quelqu'un) are counted as one form tagged MWE.
"""
import argparse, collections, importlib, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import spacy  # noqa: E402

# subtitle lines that are no dialogue: web addresses, e-mail, release-group names (lang.CREDIT_RE adds
# the credits: Traduzione: ..., Sous-titrage ..., Traducido por ...)
WEB_LINE = re.compile(r"@|www\.|https?://|\w\.(?:com|net|org|info|tv)\b")
INITIAL_PREV = {".", "?", "!", "…", "¿", "¡", "-", "–", "—", '"', "«", "“", ":", "(", "...", "»", "”"}
VERB_FEATS = ("VerbForm", "Mood", "Tense", "Person", "Number")
NOMINAL_FEATS = ("Gender", "Number")


def iter_text(path, kind):
    if kind == "wiki":
        import pyarrow.parquet as pq
        table = pq.read_table(path, columns=["text"])
        for article in table.column("text").to_pylist():
            for para in article.split("\n"):
                para = para.strip()
                if len(para.split()) >= 8 and not para.startswith(("|", "{", "*", "#")):
                    yield para
        return
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            yield line


def clean(line, kind, lang):
    line = lang.clean_text(line.strip())
    if kind == "subs":
        line = re.sub(r"^[-–—]\s*", "", line)
        line = re.sub(r"\s[-–—]\s*", " ", line)
        line = re.sub(r"<[^>]+>", "", line)
        if WEB_LINE.search(line) or lang.CREDIT_RE.search(line):
            return None
    if not line or "Ã" in line or "Â" in line:
        return None
    letters = [c for c in line if c.isalpha()]
    if len(letters) < 2:
        return None
    if sum(c.isupper() for c in letters) / len(letters) > 0.5:
        return None  # ALL-CAPS headlines / subtitles: tagger is unreliable there
    return line


def morph_str(tok):
    feats = VERB_FEATS if tok.pos_ in ("VERB", "AUX") else NOMINAL_FEATS if tok.pos_ in ("NOUN", "ADJ", "DET", "PRON") else ()
    if not feats:
        return ""
    m = tok.morph.to_dict()
    return "|".join(f"{k}={m[k]}" for k in feats if k in m)


def units(doc, lang, compounds):
    """(text, upos, morph, spacy_lemma, is_space) per word; compounds spaCy split are rejoined"""
    toks = list(doc)
    out, i = [], 0
    while i < len(toks):
        t = toks[i]
        if compounds and not t.is_space:
            best, j, text = None, i, t.text
            while j + 1 < len(toks) and toks[j].whitespace_ == "" and not toks[j + 1].is_space and j - i < 6:
                j += 1
                text += toks[j].text
                low = text.lower()
                if lang.mergeable(low, compounds):
                    best = (j, text)
            if best:
                j, text = best
                out.append((text, "MWE", "", text.lower(), False))
                i = j + 1
                continue
        out.append((t.text, t.pos_, morph_str(t), t.lemma_.lower(), t.is_space))
        i += 1
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("lang")
    ap.add_argument("path")
    ap.add_argument("kind", choices=["subs", "news", "wiki"])
    ap.add_argument("shard", type=int)
    ap.add_argument("nshards", type=int)
    ap.add_argument("out")
    ap.add_argument("--max-words", type=int, default=10**12, help="per shard")
    ap.add_argument("--compounds", help="file of hyphenated words to rejoin (from build_lexicon.py)")
    args = ap.parse_args()
    lang = importlib.import_module(f"lang_{args.lang}")
    compounds = None
    if args.compounds:
        with open(args.compounds, encoding="utf-8") as f:
            compounds = {w.strip() for w in f if w.strip()}

    nlp = spacy.load(lang.SPACY_MODEL, disable=["parser", "ner"])

    def lines():
        words = 0
        for i, raw in enumerate(iter_text(args.path, args.kind)):
            if i % args.nshards != args.shard:
                continue
            line = clean(raw, args.kind, lang)
            if line is None:
                continue
            words += line.count(" ") + 1
            if words > args.max_words:
                return
            yield line

    counts = collections.Counter()
    total_words = 0
    for doc in nlp.pipe(lines(), batch_size=500):
        us = units(doc, lang, compounds)
        prev = None
        for k, (text, pos, morph, slemma, is_space) in enumerate(us):
            low = lang.token_form(text.lower())
            if low is not None and lang.WORD_RE.fullmatch(low):
                total_words += 1
                initial = 1 if (prev is None or prev in INITIAL_PREV) else 0
                pc = lang.prev_context(pos, prev.lower() if prev is not None else "")
                nx = lang.next_context(low, pos, us[k + 1][0].lower() if k + 1 < len(us) else "")
                cap = 1 if text.lstrip("-")[:1].isupper() else 0
                pa = 1 if ((k > 0 and us[k - 1][1] == "PROPN") or (k + 1 < len(us) and us[k + 1][1] == "PROPN")) else 0
                counts[(low, pos, morph, slemma, pc, nx, initial, cap, pa)] += 1
            if not is_space:
                prev = text

    with open(args.out, "w", encoding="utf-8") as f:
        f.write(f"#total_words\t{total_words}\n")
        for key, c in counts.items():
            f.write("\t".join(map(str, key)) + f"\t{c}\n")


if __name__ == "__main__":
    main()
