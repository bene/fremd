"""Write the top N of a ranked TSV (from build_list.py) as the published CSV.

usage: export_csv.py RANKED.tsv OUT.csv [N]
columns: rank, word, pos, per_million, forms
"""
import csv, sys

src, dst = sys.argv[1], sys.argv[2]
n = int(sys.argv[3]) if len(sys.argv) > 3 else 5000

with open(src, encoding="utf-8") as f:
    rows = list(csv.DictReader(f, delimiter="\t"))[:n]
if len(rows) < n:
    sys.exit(f"only {len(rows)} rows in {src}")

with open(dst, "w", encoding="utf-8", newline="") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(["rank", "word", "pos", "per_million", "forms"])
    for i, r in enumerate(rows, 1):
        word = r["lemma"]
        # a two-word headword is counted through its first word (French parce que: parce)
        forms = [word if " " in word and f == word.split()[0] else f for f in r["forms"].split()]
        w.writerow([i, word, r["label"], f"{float(r['per_million']):.1f}", "|".join(dict.fromkeys(forms))])
print(f"wrote {n} rows to {dst}")
