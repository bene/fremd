"""Combine context-annotated corpus counts with wordfreq form frequencies into a ranked lemma list.

usage: build_list.py LANG ANNOTATION_DIR LEXICON.pkl OVERRIDES.json OUT_PREFIX
writes OUT_PREFIX_ranked.tsv and OUT_PREFIX_unknown.tsv
"""
import collections, glob, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wordfreq  # noqa: E402
from lemmatizer import Lemmatizer  # noqa: E402

LANG, ANN, LEX, OVR_PATH, OUT = sys.argv[1:6]
L = Lemmatizer(LANG, LEX, OVR_PATH)
O = L.O
MIN_SHARE = O["min_share"]
MIN_SHARE_FUNC = O["min_share_function_words"]
FUNC_LEMMAS = set(L.FUNC.values()) | set(L.lang.ARTICLE.values()) | set(L.lang.PRON_CLITIC.values())
W = O["source_weights"]
CAP = O["dispersion_cap"]
WORD_RE = L.lang.WORD_RE


def load(ann_dir):
    rows = collections.defaultdict(list)
    totals = collections.Counter()
    subs_norm = O.get("normalize_subs", {})  # subtitles drop accents: Italian faro = farò there
    for path in sorted(glob.glob(f"{ann_dir}/*.tsv")):
        src = os.path.basename(path).split("_")[0]
        with open(path, encoding="utf-8") as f:
            totals[src] += int(f.readline().rstrip("\n").split("\t")[1])
            for line in f:
                p = line.rstrip("\n").split("\t")
                if len(p) == 8:  # old format without cap / propn_adj
                    p = p[:7] + ["1", "0"] + p[7:]
                form, upos, morph, slemma, pc, nx, initial, cap, pa, cnt = p
                if src == "subs" and form in subs_norm:  # (spaCy's lemma was for the old spelling)
                    form, slemma = subs_norm[form], subs_norm.get(slemma, slemma)
                rows[form].append((src, upos, morph, slemma, pc, nx, int(initial), int(cap), int(pa), int(cnt)))
    return rows, totals


_NAME_OK = {}


def name_ok(form, form_rows):
    """lower-case common uses at least twice as frequent as capitalised standalone PROPN uses"""
    if form not in _NAME_OK:
        low = sum(r[-1] for r in form_rows if r[7] == 0 and r[1] != "PROPN")
        capp = sum(r[-1] for r in form_rows if r[1] == "PROPN" and r[7] == 1 and r[8] == 0 and r[6] == 0)
        _NAME_OK[form] = low >= 2 * capp
    return _NAME_OK[form]


SHARE = O.get("share", {})
SHARE_UPOS = {"noun": "NOUN", "adj": "ADJ", "num": "NUM", "adv": "ADV", "interj": "INTJ"}


def fix_shares(rows):
    """overrides share {form: [label, {source: share}]}: the share of one reading of a form, per
    source, where spaCy's tags are far off: the Italian "Sei sicuro?" (are you sure?) is tagged as
    the number six, the French été (summer) and Spanish era (age) as forms of the verb, est (east)
    never as a noun. The shares were counted from unambiguous contexts (l'été, cet été, en été).
    The other readings of the form keep their relative sizes. A reading spaCy never gave gets a
    row of its own, tagged with the label's part of speech."""
    for form, (lab, shares) in SHARE.items():
        frows = rows.get(form, [])
        for src, share in shares.items():
            nok = name_ok(form, frows)
            hit = [r[0] == src and any(x[2] == lab for x in L.analyse(form, *r[1:6], r[7], r[8], nok))
                   for r in frows]
            tot = sum(r[-1] for r in frows if r[0] == src)
            have = sum(r[-1] for r, h in zip(frows, hit) if h)
            if not tot or have >= tot:
                continue
            if not have:
                new = (src, SHARE_UPOS[lab], "", form, "", "", 0, 0, 0, share * tot)
                if not any(x[2] == lab for x in L.analyse(form, *new[1:6], 0, 0, nok)):
                    sys.exit(f"overrides share: no {lab} reading of {form!r}: {L.analyse(form, *new[1:6], 0, 0, nok)}")
                frows = [r[:-1] + (r[-1] * (1 - share),) if r[0] == src else r for r in frows] + [new]
            else:
                f_in, f_out = share * tot / have, (1 - share) * tot / (tot - have)
                frows = [r[:-1] + (r[-1] * (f_in if h else f_out),) if r[0] == src else r
                         for r, h in zip(frows, hit)]
            _NAME_OK.pop(form, None)
        rows[form] = frows


def forced(form, a):
    """the reading an overrides share sets: kept even when it is under min_share"""
    return form in SHARE and a and any(x[2] == SHARE[form][0] for x in a)


_SHOWN = {}


def shown(form):
    """the spelling the forms column shows (cached)"""
    if form not in _SHOWN:
        _SHOWN[form] = L.display_form(form)
    return _SHOWN[form]


def form_dist(form, form_rows, src=None):
    """P(analysis | form); sentence-initial PROPN tags are re-distributed like non-initial tokens."""
    nok = name_ok(form, form_rows)
    non_init, init_other = collections.Counter(), collections.Counter()
    init_propn = 0
    for (s, upos, morph, slemma, pc, nx, initial, cap, pa, cnt) in form_rows:
        if src and s != src:
            continue
        if initial and upos == "PROPN" and form not in L.PROPN_KEEP:
            init_propn += cnt
            continue
        a = L.analyse(form, upos, morph, slemma, pc, nx, cap, pa, nok)
        (init_other if initial else non_init)[a] += cnt
    d = collections.Counter(non_init)
    d.update(init_other)
    n_non = sum(non_init.values())
    if init_propn:
        if n_non >= 10:
            for a, c in non_init.items():
                d[a] += init_propn * c / n_non
        else:
            d[()] += init_propn
    tot = sum(d.values())
    if tot == 0:
        return {}, 0
    # drop tagging noise; readings as function words (la = article / clitic) get a lower bar
    kept = {a: c for a, c in d.items()
            if forced(form, a) or c / tot >= (MIN_SHARE_FUNC if a and all(x[0] in FUNC_LEMMAS and x[1] == "other" for x in a)
                                              else MIN_SHARE)}
    kt = sum(kept.values())
    return {a: c / kt for a, c in kept.items()}, tot


def lexicon_only(form):
    """analysis for forms (almost) unseen in the annotated sample: only unambiguous cases"""
    fo = L.respell(L.NORM.get(form, form))
    if fo in L.EXCLUDE_FORMS or form in L.EXCLUDE_FORMS:
        return ()
    if fo in L.FORM_LEMMA:
        return (tuple(L.FORM_LEMMA[fo]),)
    if fo in L.FUNC:
        return ((L.FUNC[fo], "other", "?"),)
    vc = L.verb_cands(fo) or L.strip_clitics(fo)
    if vc:
        return ((L.base_verb(next(iter(vc))), "verb", "verb"),) if len(vc) == 1 else ()  # fermarsi -> fermare
    if L.is_name(fo) or not L.common_word(fo):
        if fo in L.LEMMAS and not L.is_name(fo):
            return ((fo, "other", "?"),)
        return ()
    nl = L.noun_lemma(fo, "", "")
    al, ag = L.adj_lemma(fo, "")
    if nl and not al:
        return ((nl, "other", "noun"),)
    if al and not nl:
        return ((al, ag, "adj" if ag == "other" else "verb"),)
    return ()


_DIST = {}


def dist_of(form, rows):
    if form not in _DIST:
        _DIST[form] = form_dist(form, rows.get(form, ()))
    return _DIST[form]


def wf_parts(key, rows):
    """wordfreq keeps elisions with a long prefix attached (dell'anno, jusqu'à); spaCy splits them"""
    if "'" not in key or key in rows:
        return [key]
    return re.findall(r"[^']+'|[^']+$", key)


def wf_mixture(part, rows):
    """[(annotation form, weight, P(analysis | form))] for one wordfreq token. wordfreq drops the
    apostrophe of one- and two-letter elisions (l'homme -> l + homme, un po' -> po), spaCy keeps it
    (l', po'): such a token stands for both spellings, in proportion to their corpus counts"""
    cands = [part] + ([part + "'"] if len(part) <= 2 and not part.endswith("'") else [])
    found = []
    for f in cands:
        if f in rows:
            d, n = dist_of(f, rows)
            if n:
                found.append((f, n, d))
    tot = sum(n for _, n, _ in found)
    if tot < 3:
        return [(part, 1.0, {lexicon_only(part): 1.0})]
    return [(f, n / tot, d) for f, n, d in found]


def b_pm(form_rows, totals):
    """a form's per-million frequency in the annotated corpus, weighted like method B"""
    c = collections.Counter()
    for r in form_rows:
        c[r[0]] += r[-1]
    return sum(W[s] * n / totals[s] * 1e6 for s, n in c.items())


def main():
    rows, totals = load(ANN)
    fix_shares(rows)
    print("token totals", dict(totals), file=sys.stderr)
    for form, frows in rows.items():
        n = sum(r[-1] for r in frows)
        if n >= 20 and sum(r[-1] for r in frows if r[1] == "NOUN") >= 0.5 * n:
            L.NOUNISH.add(form)
        # PROPN tags excluded: headings like "Deportes" would otherwise hide the noun use
        n = sum(r[-1] for r in frows if r[1] != "PROPN")
        if n >= 20 and sum(r[-1] for r in frows if r[1] in ("NOUN", "ADJ")) >= 0.5 * n:
            L.NOMINAL.add(form)
    freqC, freqB = collections.Counter(), collections.Counter()
    labels = collections.defaultdict(collections.Counter)
    forms = collections.defaultdict(collections.Counter)
    unknown = collections.Counter()

    # method C: wordfreq form frequency x P(analysis | form)
    if not L.lang.WF_APOSTROPHE:
        for form, fr in L.WF.items():
            if fr < 1e-8 or not WORD_RE.fullmatch(form):
                continue
            pm = fr * 1e6
            dist, n = form_dist(form, rows.get(form, ()))
            if n < 3:
                a = lexicon_only(form)
                dist = {a: 1.0}
            for a, p in dist.items():
                if not a:
                    unknown[form] += pm * p
                for (lem, grp, lab) in a:
                    freqC[(lem, grp)] += pm * p
                    labels[(lem, grp)][lab] += pm * p
                    forms[(lem, grp)][shown(form)] += pm * p
    else:
        entries = [(form, fr * 1e6) for form, fr in L.WF.items() if fr >= 1e-8 and WORD_RE.fullmatch(form)]
        # wordfreq always splits at hyphens (peut-être -> peut + être): a hyphenated word of the corpus
        # gets its corpus frequency in place of a wordfreq one, taken off the pieces wordfreq counted
        sub = collections.Counter()
        for h in sorted(f for f in rows if "-" in f.strip("-")):
            d, n = dist_of(h, rows)
            share = sum(p for a, p in d.items() if a)
            if n < 3 or not share:
                continue  # unknown: its pieces keep their wordfreq counts
            pm = b_pm(rows[h], totals)
            for piece in wordfreq.tokenize(h, L.lang.CODE):
                sub[piece] += pm
            entries.append((h, pm))
        for key, pm in entries:
            if key in sub:
                pm = max(0.0, pm - sub[key])
            for part in wf_parts(key, rows):
                for f, w, dist in wf_mixture(part, rows):
                    for a, p in dist.items():
                        v = pm * w * p
                        if not a:
                            unknown[f] += v
                        for (lem, grp, lab) in a:
                            freqC[(lem, grp)] += v
                            labels[(lem, grp)][lab] += v
                            forms[(lem, grp)][shown(f)] += v

    # method B: direct counts in the annotated corpus, per-source normalised
    per_src = {src: collections.Counter() for src in totals}
    for src in totals:
        for form, frows in rows.items():
            cnt = sum(r[-1] for r in frows if r[0] == src)
            if not cnt:
                continue
            dist, _ = form_dist(form, frows, src)
            for a, p in dist.items():
                for (lem, grp, lab) in a:
                    v = cnt * p / totals[src] * 1e6
                    per_src[src][(lem, grp)] += v
                    labels[(lem, grp)][lab] += W[src] * v
                    forms[(lem, grp)][shown(form)] += W[src] * v

    # dispersion guard: a source may not count a lemma more than CAP[src] x its frequency in the
    # other estimates (bot-made Wikipedia stubs, film-genre vocabulary, one year's news topics)
    capped = collections.Counter()
    for k in set(freqC) | {k for c in per_src.values() for k in c}:
        b = 0.0
        for src, c in per_src.items():
            others = [per_src[o].get(k, 0) for o in per_src if o != src] + [freqC.get(k, 0)]
            v = c.get(k, 0)
            lim = CAP[src] * max(others)
            if v > lim:
                capped[src] += 1
                v = lim
            b += W[src] * v
        freqB[k] = b
    print("dispersion caps applied", dict(capped), file=sys.stderr)

    final = {k: 0.5 * freqB.get(k, 0) + 0.5 * freqC.get(k, 0) for k in set(freqB) | set(freqC)}
    drop = set(O["exclude_lemmas"])
    ranked = [k for k in sorted(final, key=lambda k: (-final[k], k))
              if k[0] not in drop and f"{k[0]}|{k[1]}" not in drop and (len(k[0]) > 1 or k[0] in L.lang.SINGLE_LETTERS)]

    with open(f"{OUT}_ranked.tsv", "w", encoding="utf-8") as f:
        f.write("rank\tlemma\tgroup\tlabel\tper_million\tB\tC\tforms\n")
        for i, k in enumerate(ranked[:8000], 1):
            lab = labels[k].copy()
            lab.pop("?", None)
            if not lab:
                lab = collections.Counter({"other": 1})
            tot = sum(lab.values())
            labs = [l for l, c in lab.most_common() if c / tot >= 0.25] or [lab.most_common(1)[0][0]]
            if k[1] == "other" and k[0] in O["labels"]:
                labs = [O["labels"][k[0]]]
            fm = forms[k]
            ftot = sum(fm.values())
            top = [x for x, c in fm.most_common(6) if c / ftot >= 0.02]
            f.write(f"{i}\t{k[0]}\t{k[1]}\t{'/'.join(labs)}\t{final[k]:.2f}\t{freqB.get(k, 0):.2f}\t"
                    f"{freqC.get(k, 0):.2f}\t{' '.join(top)}\n")
    with open(f"{OUT}_unknown.tsv", "w", encoding="utf-8") as f:
        for form, m in unknown.most_common(5000):
            f.write(f"{form}\t{m:.3f}\n")
    print("ranked", len(ranked), "unknown mass", round(sum(unknown.values())), file=sys.stderr)


if __name__ == "__main__":
    main()
