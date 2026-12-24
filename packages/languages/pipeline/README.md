# Word frequency pipeline

These scripts build the frequency lists in [`../spanish/`](../spanish/), [`../french/`](../french/)
and [`../italian/`](../italian/) from the original sources. All three languages share one engine.
What differs between them lives in two places:

- `lang_<code>.py`: the language's grammar rules, such as articles, contractions, elisions and
  enclitic pronouns
- `overrides/<code>.json`: hand corrections for cases the rules get wrong

Each language's README explains how its list counts words.

## Running

Run these commands from this folder:

```sh
python3.12 -m venv ~/.venvs/word-freq
~/.venvs/word-freq/bin/pip install -r requirements.txt
PYTHON=~/.venvs/word-freq/bin/python ./build.sh fr ~/word-freq-work/fr
```

The language code is `es`, `fr` or `it`. `build.sh` overwrites the CSV in that language's folder.
Set `OUT_CSV` to write it somewhere else, or `TOP_N` (up to 8000) for a longer list.

For each language, the first run downloads 2 to 3.5 GB, of which it keeps 1.3 to 2 GB. It then
spends about 15 minutes tagging on 8 cores. Later runs reuse what is already there and take about
a minute, so iterating on an overrides file is quick. Besides the CSV, a run writes two files into
the work folder:

- `list_ranked.tsv`: the full ranking of 8000 words, with each estimate shown separately
- `checks.txt`: a sanity report, listing for example feminine forms that were not merged and words
  whose two estimates disagree

The published lists were built from downloads made on 24 December 2026. kaikki.org regenerates its
Wiktionary extracts every week, so a fresh download can shift a few words.

## Sources

| | Spanish | French | Italian |
| --- | --- | --- | --- |
| OpenSubtitles 2018 | every 100th line | every 50th line | every 45th line |
| News Crawl 2023–2025 | first 200,000 lines of each year | same | same |
| Wikipedia 2023-11-01 | part 5 of 13 | part 6 of 17 | part 4 of 10 |
| spaCy model | `es_core_news_md` 3.8.0 | `fr_core_news_md` 3.8.0 | `it_core_news_md` 3.8.0 |
| Wiktionary | kaikki.org Spanish | kaikki.org French | kaikki.org Italian |

The samples are sized so that each source gives 9 to 13 million words. Subtitle lines that are no
dialogue, such as credits ("Traduzione: …", "Sous-titrage …", "Traducido por …") and web
addresses, are dropped before counting. The patterns are `CREDIT_RE` in each `lang_<code>.py`.

## Files

| file | what it does |
| --- | --- |
| `build.sh` | runs every step for one language |
| `annotate.py` | tags one part of a corpus with spaCy and counts each form in its context |
| `build_lexicon.py` | turns a kaikki.org Wiktionary extract into a lexicon of headwords and their forms |
| `lemmatizer.py` | maps a tagged word form to its headword |
| `lang_es.py`, `lang_fr.py`, `lang_it.py` | the language rules the other scripts call |
| `build_list.py` | combines the two frequency estimates into the ranking |
| `export_csv.py` | writes the top N words as CSV |
| `overrides/` | hand corrections per language (keys below) |
| `check_list.py` | list-wide sanity checks |
| `debug_forms.py` | shows how given forms are tagged and counted |
| `extract_glosses.py` | pulls English translations, noun gender, pronunciation and examples for the list from Wiktionary |
| `extract_glosses_de.py` | pulls German translations and examples for the list from German Wiktionary |

To find out why a word ranks where it does, run `debug_forms.py` on its forms:

```sh
~/.venvs/word-freq/bin/python -I debug_forms.py fr ~/word-freq-work/fr/ann \
  ~/word-freq-work/fr/lexicon.pkl overrides/fr.json "est,suis,été"
```

## Translations

`extract_glosses.py` writes `top-5000-glosses.json` next to each CSV. It reads the same kaikki.org
Wiktionary extract as `build.sh`. If a build has already downloaded it, pass that file:

```sh
python3 -I extract_glosses.py es ~/word-freq-work/es/dl/kaikki/kaikki-es.jsonl \
  ../spanish/top-5000-words.csv ../spanish/top-5000-glosses.json overrides/es.json
```

Otherwise the script can read the extract as it streams from kaikki.org, with `-` in place of
the file. Use `French` or `Italian` in the URL for the other languages:

```sh
curl -fsSL https://kaikki.org/dictionary/Spanish/kaikki.org-dictionary-Spanish.jsonl |
  python3 -I extract_glosses.py es - ../spanish/top-5000-words.csv \
    ../spanish/top-5000-glosses.json overrides/es.json --keep ~/word-freq-work/es/glosses-subset.jsonl
```

`--keep` saves just the entries for the list's headwords, 30 to 65 MB. Later runs can read that
file in place of the full extract and take a few seconds.

For each headword, the script picks the senses of the matching part of speech. It skips forms of
other words, and archaic, rare, slang or vulgar senses unless nothing else is left. The short
gloss on a flash card comes from the first senses, trimmed to about 40 characters. Where it still
reads wrong, set it by hand with the `glosses` key of the overrides file.

### German

`extract_glosses_de.py` writes `top-5000-glosses-de.json` next to each CSV. It reads kaikki.org's
raw extract of German Wiktionary (`raw-wiktextract-data.jsonl.gz`, about 310 MB, from
<https://kaikki.org/dewiktionary/rawdata.html>), and the English glosses made above:

```sh
curl -fsSL -o ~/word-freq-work/dewiktionary.jsonl.gz \
  https://kaikki.org/dewiktionary/raw-wiktextract-data.jsonl.gz
python3 -I extract_glosses_de.py es ~/word-freq-work/dewiktionary.jsonl.gz \
  ../spanish/top-5000-words.csv ../spanish/top-5000-glosses.json \
  ../spanish/top-5000-glosses-de.json overrides/es.json
```

One run takes about 15 seconds. A German gloss comes from the word's own entry in German
Wiktionary where there is one. Otherwise it comes from the translation tables of German entries,
where a row only counts if its English translation matches the word's English gloss, so a verb
like *pasar* isn't glossed with every German verb it can translate. The script's docstring lists
the remaining steps. German Wiktionary covers fewer of these words than English Wiktionary does,
so 480 to 700 glosses per language are written by hand in the `glosses_de` key of the overrides
file, which also corrects wrong ones.

The app's decks are built from the CSV and both files by `../../ios/Scripts/build_word_decks.py`.

## Overrides

Each `overrides/<code>.json` has the same keys. After editing one, rerun `build.sh`. Only the last
steps run again. After editing `glosses`, rerun `extract_glosses.py` instead, and after editing
`glosses_de`, rerun `extract_glosses_de.py`.

| key | what it does | example |
| --- | --- | --- |
| `exclude_forms` | forms never counted: letters, units, English words, names spelled in lower case | `"km"` |
| `exclude_lemmas` | headwords dropped from the ranking | `"alpe"` |
| `merge_lemmas` | headwords counted as another headword | `"parce": "parce que"` |
| `form_lemma` | a fixed reading for a form, whatever spaCy tags it as | `"mets": ["mettre", "verb", "verb"]` |
| `verb_form` | the verb a verb form belongs to, where two verbs share it | |
| `normalize` | spellings counted as another spelling | `"piu": "più"` |
| `normalize_subs` | the same, in the subtitles only, where accents are often missing | `"faro": "farò"` |
| `abbreviations` | abbreviations counted as the full word, a noun unless a label is given | `"ud": ["usted", "pron"]` |
| `share` | the share of one reading of a form in each source, counted by hand where spaCy's tags are far off; the reading is kept even when it is below `min_share` | `"sei": ["num", {"subs": 0.055}]` |
| `labels` | the part of speech shown for a headword | `"merci": "interj"` |
| `nominal_infinitives` | infinitives that also count as nouns (*le devoir*, *il piacere*) | |
| `feminine_keep_separate` | feminine forms not merged into the masculine (*maîtresse*) | |
| `propn_keep` | capitalized words counted although tagged as names (*Dieu*) | |
| `interjection_stoplist` | sounds left out (*oh*, *euh*) | |
| `source_weights` | weight of subtitles, news and Wikipedia | `0.5, 0.25, 0.25` |
| `dispersion_cap` | how many times its frequency in the other estimates a source may count a word | `8, 8, 3` |
| `min_share`, `min_share_function_words` | readings rarer than this share of a form are treated as tagging noise | `0.03`, `0.005` |
| `glosses` | fields of `top-5000-glosses.json` set by hand, by `word\|pos`; only `extract_glosses.py` reads it | `"su\|det": {"gloss": "his, her, its, their, your (formal)"}` |
| `glosses_de` | the same for `top-5000-glosses-de.json`; only `extract_glosses_de.py` reads it | `"su\|det": {"gloss": "sein, ihr, Ihr"}` |

## Adding a language

1. Write `lang_<code>.py`, starting from the closest existing module. Every hook has a docstring
   explaining what it decides.
2. Add `overrides/<code>.json` with the same keys as the others.
3. Add a case to `build.sh` (sample rate, Wikipedia part, spaCy model) and the spaCy model to
   `requirements.txt`.
4. Build, then read through `checks.txt` and the top of `list_ranked.tsv`. Fix what's wrong in the
   rules or the overrides, and rebuild.
