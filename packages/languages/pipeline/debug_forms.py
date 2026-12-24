"""Show how word forms are tagged in the annotated corpus and what each reading is counted as,
with the per-form rules build_list.py applies (name_ok, NOUNISH, NOMINAL).

usage: debug_forms.py LANG ANN_DIR LEXICON.pkl OVERRIDES.json form1,form2,...
"""
import collections, glob, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lemmatizer import Lemmatizer  # noqa: E402

lang, ann, lex, ovr, forms = sys.argv[1:6]
want = forms.split(",")
L = Lemmatizer(lang, lex, ovr)
tot, noun, nonpropn, nominal, low, capp = (collections.Counter() for _ in range(6))
rows = collections.defaultdict(list)
for path in sorted(glob.glob(f"{ann}/*.tsv")):
    src = os.path.basename(path).split("_")[0]
    with open(path, encoding="utf-8") as f:
        f.readline()
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) == 8:  # old format without cap / propn_adj
                p = p[:7] + ["1", "0"] + p[7:]
            form, upos, morph, slemma, pc, nx, initial, cap, pa, cnt = p
            if src == "subs" and form in L.O.get("normalize_subs", {}):
                form, slemma = L.O["normalize_subs"][form], L.O["normalize_subs"].get(slemma, slemma)
            cnt = int(cnt)
            tot[form] += cnt
            if upos == "NOUN":
                noun[form] += cnt
            if upos != "PROPN":
                nonpropn[form] += cnt
                nominal[form] += cnt if upos in ("NOUN", "ADJ") else 0
                low[form] += cnt if cap == "0" else 0
            elif cap == "1" and pa == "0" and initial == "0":
                capp[form] += cnt
            if form in want:
                rows[form].append((src, upos, slemma, int(initial), int(cap), int(pa), morph, pc, nx, cnt))
for f in tot:  # same thresholds as build_list.main()
    if tot[f] >= 20 and noun[f] >= 0.5 * tot[f]:
        L.NOUNISH.add(f)
    if nonpropn[f] >= 20 and nominal[f] >= 0.5 * nonpropn[f]:
        L.NOMINAL.add(f)

for form in want:
    nok = low[form] >= 2 * capp[form]
    print(f"== {form}  n={tot[form]}  wordfreq={L.wf(form) * 1e6:.1f}pm  name_ok={nok}  "
          f"NOMINAL={form in L.NOMINAL}  NOUNISH={form in L.NOUNISH}")
    agg = collections.Counter()
    for src, upos, slemma, initial, cap, pa, morph, pc, nx, cnt in rows[form]:
        if initial and upos == "PROPN" and form not in L.PROPN_KEEP:
            a = "(sentence-initial PROPN: redistributed like the other tokens)"
        else:
            a = L.analyse(form, upos, morph, slemma, pc, nx, cap, pa, nok) or "() not counted"
        agg[(upos, cap, pa, src, a)] += cnt
    for (upos, cap, pa, src, a), c in agg.most_common(10):
        print(f"   {c / max(tot[form], 1):6.1%}  {upos:<5} cap={cap} propn_adj={pa} {src:<4} -> {a}")
    if form in L.O.get("share", {}):
        lab, shares = L.O["share"][form]
        per = ", ".join(f"{v:.2%} in {k}" for k, v in shares.items())
        print(f"   (shares above are spaCy's tags; build_list.py sets the {lab} reading to {per}: overrides share)")
