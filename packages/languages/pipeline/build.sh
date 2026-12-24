#!/usr/bin/env bash
# Rebuild a language's top-5000-words.csv from the original sources.
#
# usage:  PYTHON=/path/to/venv/bin/python pipeline/build.sh LANG [WORK_DIR]
#
#   LANG      es (Spanish), fr (French) or it (Italian)
#   PYTHON    Python 3.12 with requirements.txt installed (default: python3)
#   WORK_DIR  downloads and intermediate files (1.5 to 2 GB);
#             default: ${TMPDIR:-/tmp}/word-frequency-LANG
#   OUT_CSV   where to write the list (default: ../<language>/top-5000-words.csv)
#   TOP_N     list length, at most 8000 (default: 5000)
#
# Finished steps are skipped on a re-run, so after editing overrides/LANG.json only the
# last steps (about a minute) run again.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
L=${1:-}
case $L in
  es) NAME=spanish; WIKTIONARY=Spanish; MODEL=es_core_news_md; EVERY=100; SUBS_SIZE=2.2
      WIKI_SHARD=4; WIKI_SHARDS=13; WIKI_SIZE=170; COMPOUNDS=no ;;
  fr) NAME=french; WIKTIONARY=French; MODEL=fr_core_news_md; EVERY=50; SUBS_SIZE=1.1
      WIKI_SHARD=5; WIKI_SHARDS=17; WIKI_SIZE=260; COMPOUNDS=yes ;;
  it) NAME=italian; WIKTIONARY=Italian; MODEL=it_core_news_md; EVERY=45; SUBS_SIZE=1.0
      WIKI_SHARD=3; WIKI_SHARDS=10; WIKI_SIZE=290; COMPOUNDS=no ;;
  *) echo "usage: $0 es|fr|it [WORK_DIR]" >&2; exit 2 ;;
esac
WORK=${2:-${TMPDIR:-/tmp}/word-frequency-$L}
PY=${PYTHON:-python3}
OUT_CSV=${OUT_CSV:-$HERE/../$NAME/top-5000-words.csv}
TOP_N=${TOP_N:-5000}
OVR=$HERE/overrides/$L.json
DL=$WORK/dl
mkdir -p "$DL/opensubs" "$DL/news" "$DL/wiki" "$DL/kaikki" "$WORK/ann"

"$PY" -I -B -c "import pyarrow, spacy, wordfreq; spacy.load('$MODEL')" ||
  { echo "install pipeline/requirements.txt for $PY first" >&2; exit 1; }

# 1. downloads, each into its own folder ----------------------------------------
subs=$DL/opensubs/sample_1in$EVERY.txt
if [ ! -s "$subs" ]; then
  echo "OpenSubtitles 2018 ($L): streaming $SUBS_SIZE GB, keeping every ${EVERY}th line"
  ( set -o pipefail
    curl -fsSL "https://object.pouta.csc.fi/OPUS-OpenSubtitles/v2018/mono/$L.txt.gz" |
      gunzip -c | awk -v n="$EVERY" 'NR % n == 0' > "$subs.part" )
  mv "$subs.part" "$subs"
fi

for y in 2023 2024 2025; do
  out=$DL/news/news$y.txt
  [ -s "$out" ] && continue
  echo "News Crawl $y ($L): first 200,000 lines"
  # head stops reading early, so curl's broken-pipe error is expected
  curl -fsSL "https://data.statmt.org/news-crawl/$L/news.$y.$L.shuffled.deduped.gz" 2>/dev/null |
    gunzip -c 2>/dev/null | head -n 200000 > "$out.part"
  [ "$(wc -l < "$out.part")" -eq 200000 ] || { echo "News Crawl $y: download failed" >&2; exit 1; }
  mv "$out.part" "$out"
done
news=$DL/news/news_all.txt
[ -s "$news" ] || cat "$DL/news/news2023.txt" "$DL/news/news2024.txt" "$DL/news/news2025.txt" > "$news"

shard=$(printf %05d "$WIKI_SHARD")
wiki=$DL/wiki/train-$shard.parquet
if [ ! -s "$wiki" ]; then
  echo "$WIKTIONARY Wikipedia 2023-11-01, shard $((WIKI_SHARD + 1)) of $WIKI_SHARDS ($WIKI_SIZE MB)"
  curl -fsSL -o "$wiki.part" \
    "https://huggingface.co/datasets/wikimedia/wikipedia/resolve/main/20231101.$L/train-$shard-of-$(printf %05d "$WIKI_SHARDS").parquet"
  mv "$wiki.part" "$wiki"
fi

kaikki=$DL/kaikki/kaikki-$L.jsonl
if [ ! -s "$kaikki" ]; then
  echo "$WIKTIONARY Wiktionary extract from kaikki.org (0.6 to 1.1 GB)"
  curl -fsSL -o "$kaikki.part" "https://kaikki.org/dictionary/$WIKTIONARY/kaikki.org-dictionary-$WIKTIONARY.jsonl"
  mv "$kaikki.part" "$kaikki"
fi

# 2. lexicon (French also lists the hyphenated words annotation should rejoin) ----
lex=$WORK/lexicon.pkl
comp=$WORK/compounds.txt
if [ ! -s "$lex" ] || { [ $COMPOUNDS = yes ] && [ ! -s "$comp" ]; }; then
  echo "building the Wiktionary lexicon"
  "$PY" -I -B "$HERE/build_lexicon.py" "$L" "$kaikki" "$lex.part" "$comp.part"
  [ $COMPOUNDS = no ] || mv "$comp.part" "$comp"
  mv "$lex.part" "$lex"
fi
extra=()
[ $COMPOUNDS = no ] || extra=(--compounds "$comp")

# 3. spaCy annotation: 8 processes in parallel, about 15 minutes ----------------
pids=""
annotate() {  # INPUT KIND SHARD NSHARDS [--max-words N]
  local out=$WORK/ann/$2_$3.tsv
  [ -s "$out" ] && return 0
  echo "annotating $2, shard $(($3 + 1)) of $4"
  ( "$PY" -I -B "$HERE/annotate.py" "$L" "$1" "$2" "$3" "$4" "$out.part" ${extra[@]+"${extra[@]}"} "${@:5}" &&
      mv "$out.part" "$out" ) &
  pids="$pids $!"
}
for i in 0 1 2; do annotate "$subs" subs $i 3; done
for i in 0 1 2; do annotate "$news" news $i 3 --max-words 4000000; done
for i in 0 1; do annotate "$wiki" wiki $i 2 --max-words 5000000; done
fail=0
for p in $pids; do wait "$p" || fail=1; done
[ $fail = 0 ] || { echo "annotation failed" >&2; exit 1; }

# 4. ranking, sanity checks, CSV --------------------------------------------------
"$PY" -I -B "$HERE/build_list.py" "$L" "$WORK/ann" "$lex" "$OVR" "$WORK/list"
"$PY" -I -B "$HERE/check_list.py" "$L" "$WORK/list_ranked.tsv" "$lex" "$OVR" "$TOP_N" > "$WORK/checks.txt"
"$PY" -I -B "$HERE/export_csv.py" "$WORK/list_ranked.tsv" "$OUT_CSV" "$TOP_N"
echo "full ranking (8000 words): $WORK/list_ranked.tsv"
echo "sanity checks: $WORK/checks.txt"
