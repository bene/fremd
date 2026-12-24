"""Automated sanity checks on a ranked list.  usage: check_list.py LANG RANKED.tsv LEX OVR [N]"""
import csv, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lemmatizer import Lemmatizer
lang, ranked, lex, ovr = sys.argv[1:5]
N = int(sys.argv[5]) if len(sys.argv) > 5 else 5000
L = Lemmatizer(lang, lex, ovr)
deaccent = L.lang.deaccent
rows = list(csv.DictReader(open(ranked, encoding='utf-8'), delimiter='\t'))[:N]
lem = {(r['lemma'], r['group']) for r in rows}
names = {r['lemma'] for r in rows}
def show(title, items):
    print(f"\n## {title} ({len(items)})"); print('  ' + ' | '.join(items[:150]))
show("not a (non-name) Wiktionary lemma / function word",
     [f"{r['rank']}:{r['lemma']}" for r in rows if r['lemma'] not in L.FUNC.values() and not any(p != 'name' for p in L.LEMMAS.get(r['lemma'], {}))])
show("verb group, not an infinitive", [f"{r['rank']}:{r['lemma']}" for r in rows if r['group'] == 'verb' and not r['lemma'].endswith(L.lang.VERB_ENDINGS)])
show("lemma's own form is rare (<5% of lemma freq)", [f"{r['rank']}:{r['lemma']}({r['forms'][:40]})" for r in rows
     if r['group'] == 'other' and L.wf(r['lemma']) * 1e6 < 0.05 * float(r['per_million'])])
show("verb+other homograph pairs", [f"{r['rank']}:{r['lemma']}/{r['group']}" for r in rows if (r['lemma'], 'verb' if r['group'] == 'other' else 'other') in lem])
show("fem/masc pairs both present", [f"{r['lemma']}~{m}" for r in rows for m in L.lang.masc_candidates(r['lemma']) if m in names])
show("plural-looking lemmas", [f"{r['rank']}:{r['lemma']}" for r in rows if r['lemma'].endswith('s') and (r['lemma'][:-1] in names or r['lemma'][:-2] in names)])
show("accent variants both present", [r['lemma'] for r in rows if deaccent(r['lemma']) != r['lemma'] and deaccent(r['lemma']) in names])
show("B/C disagreement >6x", [f"{r['rank']}:{r['lemma']}(B{float(r['B']):.0f}/C{float(r['C']):.0f})" for r in rows
     if min(float(r['B']), float(r['C'])) * 6 < max(float(r['B']), float(r['C']))])
