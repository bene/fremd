# Spanish: the 5000 most frequent words

[`top-5000-words.csv`](top-5000-words.csv) ranks the 5000 most frequent Spanish words as
dictionary headwords: *ser* covers *es, fue, era, soy…*, and *bueno* covers *buena, buenos, buen*.
Learner frequency dictionaries count words the same way, and a headword is what a vocabulary card
teaches.

The ranking leans toward spoken Spanish. Half of the weight comes from film and TV dialogue, and
the rest from news, Wikipedia, books, the web and social media.

## Columns

The file is UTF-8 CSV, one row per word, most frequent first.

| column | example | meaning |
| --- | --- | --- |
| `rank` | `7` | 1 is the most frequent |
| `word` | `ser` | the headword: infinitive for verbs, masculine singular for nouns and adjectives that inflect for gender |
| `pos` | `verb` | `noun`, `verb`, `adj`, `adv`, `pron`, `det`, `art`, `prep`, `conj`, `num` or `interj`; two values such as `noun/adj` when the word is used both ways, the more frequent first |
| `per_million` | `23063.5` | estimated occurrences per million words of running text |
| `forms` | `es\|fue\|ser\|son\|era\|soy` | the word's most frequent forms, most frequent first, up to 6, separated by `\|` |

The list has about 2,730 nouns, 1,000 verbs, 970 adjectives, 170 adverbs, and 130 pronouns,
prepositions, numbers and other small words. Frequencies run from 95,224 per million for *el*
down to 8.9 at rank 5000.

## Translations

[`top-5000-glosses.json`](top-5000-glosses.json) adds English translations from Wiktionary to
every word in the list. Entries are keyed by `word|pos`, as in the CSV:

| field | example (*ser*) | meaning |
| --- | --- | --- |
| `gloss` | `"to be, to exist, to occur"` | a short translation for a flash card |
| `senses` | `["to be (essentially or identified as)", …]` | up to four fuller meanings |
| `gender` | `null` | `m`, `f` or `mf` for nouns, otherwise `null` |
| `ipa` | `"/ˈseɾ/"` | pronunciation, or `null` |
| `example` | `{"text": …, "translation": …}` | one example sentence from Wiktionary, or `null` |

Every word has a gloss, 2,723 of the Spanish nouns have a gender, and 1,022 words have an
example. The pipeline README explains how the file is made and corrected.

[`top-5000-glosses-de.json`](top-5000-glosses-de.json) does the same in German, from German
Wiktionary: `gloss`, `senses` and `example` as above (*ser*: `"sein"`), and `via`, which
says where the gloss came from. Every word has a German gloss. 693 of them were written or
corrected by hand, and 153 words have an example with a German translation.

## What counts as one word

- **Only verbs are split off from other parts of speech.** *poder* "can" (#21) and *el poder*
  "power" (#360) are two rows, but *joven* "young, young person" is a single `noun/adj` row. Nine
  words appear twice this way: *ser, poder, deber, parecer, pesar, militar, titular, regular,
  amanecer*.
- **Regular feminine forms are merged into the masculine** (-o/-a, -or/-ora): *hija* counts as
  *hijo*, *señora* as *señor* and *doctora* as *doctor*, the way dictionaries list them ("hijo,
  ja"). Pairs with different meanings stay separate: *casa/caso*, *cuenta/cuento*,
  *puerta/puerto*.
- **Articles:** *el* covers *el, la, los, las*, and *un* covers *una, unos, unas*. The object
  pronouns *lo, la, le* (*lo vi, la llamo, le digo*) are rows of their own, and *lo* also covers
  the neuter article (*lo bueno*). The contractions *del* and *al* count as *de* or *a* plus *el*.
- **Comparatives** (*mejor, peor, mayor, menor*) are words of their own. Forms ending in *-ísimo*
  count toward their base (*muchísimo* counts as *mucho*).
- **Proper nouns are left out.** A capitalized word counts only when it is used as the common
  word: *el Gobierno* counts, while *Las Palmas*, *Estados Unidos* and *Cámara de Diputados* don't.
- **Also left out:** sounds like *oh, ah, eh, jaja*, the English *ok*, and abbreviations such as
  *tv, pc, etc*. *Sr., Sra.* and *Dr.* count as *señor* and *doctor*.
- **Verbs used as interjections count under the verb**, so *vale* "OK" belongs to *valer* and
  *venga* "come on" to *venir*.
- **Profanity is included** (*mierda, joder, puta, coño*) because it is genuinely frequent in
  speech. Filter it out if the app needs to.

## How it was made

The ranking averages two frequency estimates:

1. **wordfreq 3.1.1** by [Robyn Speer](https://github.com/rspeer/wordfreq) gives frequencies for
   about 340,000 Spanish word forms, drawn from seven sources: Wikipedia, subtitles, news, books,
   the web, Twitter and Reddit. Each form's frequency is divided among the headwords it can belong
   to, in the proportions seen in the corpus below. For example, *vino* is mostly the noun "wine"
   but sometimes the verb *venir*.
2. **Direct counts** come from a 32-million-word corpus tagged with spaCy (`es_core_news_md` 3.8.0),
   weighted 50/25/25:
   - 11.3 million words of film and TV subtitles: every 100th line of OpenSubtitles 2018, without
     the credit lines ("Traducido por …")
   - 11.7 million words of news: WMT News Crawl 2023–2025
   - 9.4 million words of Wikipedia: one of the 13 parts of the November 2023 dump

To stop one source's topics from inflating a word, a source's count is capped at 8 times the
highest of the other estimates. The cap for Wikipedia is 3 times, because its sample is full of
bot-written stubs about counties and fish species.

Word forms are mapped to headwords with a lexicon built from English Wiktionary, via the
[kaikki.org](https://kaikki.org/dictionary/Spanish/) extract. spaCy's part-of-speech tags and
morphology decide between readings: *fue* belongs to *ir* in *fue a casa* and to *ser* otherwise.
Hand corrections for cases these rules get wrong are in
[`../pipeline/overrides/es.json`](../pipeline/overrides/es.json).

Two nouns hide behind forms of the verb *ser*: *era* "age" (*la era digital*) and *ser* "being"
(*un ser humano*). Each makes up less than 3% of its form, the share below which a reading is
treated as tagging noise, and spaCy seldom tags *era* as a noun at all. Their shares were counted
from unambiguous contexts instead: about 2% of *ser*, and 0.6 to 2.7% of *era* depending on the
source.

## Caveats

- **Ranks are estimates.** Past the first thousand or so, another corpus or method would move many
  words by a few hundred places. Read a rank as a band (top 1000, top 2000…), not an exact position.
- **The sources leave their mark.** The subtitle weighting lifts film vocabulary (*detective,
  sheriff, bromear*), and news and Wikipedia lift formal words (*municipio, condado*).
- **Spain and Latin America are mixed.** *vos*, *pibe* and *pinche* are in, as are English loans
  like *show, blog, online, link*.
- **The translations are short and automatic.** They come from the first senses in Wiktionary.
  They suit a flash card, but a word with many uses gets only its most common meanings.

## License and credit

The frequencies are derived from wordfreq's data (CC BY-SA 4.0) and the headwords from Wiktionary
(CC BY-SA 4.0). Treat the CSV as CC BY-SA 4.0, and credit the sources wherever the app lists its
licenses, for example:

> Word frequency list based on wordfreq by Robyn Speer, OpenSubtitles (opensubtitles.org) and
> Wiktionary. Licensed under CC BY-SA 4.0.

Text from OpenSubtitles, News Crawl and Wikipedia was only counted; none of it is included.

## Rebuilding

The scripts in [`../pipeline/`](../pipeline/) regenerate this CSV, for example after you edit
`overrides/es.json`. Run this from the `pipeline` folder after the setup its
[README](../pipeline/README.md) describes:

```sh
PYTHON=~/.venvs/word-freq/bin/python ./build.sh es ~/word-freq-work/es
```

The first run downloads about 3.5 GB and tags for about 15 minutes. Later runs take about a minute.
