# Italian: the 5000 most frequent words

[`top-5000-words.csv`](top-5000-words.csv) ranks the 5000 most frequent Italian words as
dictionary headwords: *essere* covers *è, sono, era, stato…*, and *bello* covers *bella, belli,
belle, bel*. Learner frequency dictionaries count words the same way, and a headword is what a
vocabulary card teaches.

The ranking leans toward spoken Italian. Half of the weight comes from film and TV dialogue, and the
rest from news, Wikipedia, books, the web and social media.

## Columns

The file is UTF-8 CSV, one row per word, most frequent first.

| column | example | meaning |
| --- | --- | --- |
| `rank` | `3` | 1 is the most frequent |
| `word` | `essere` | the headword: infinitive for verbs, masculine singular for nouns and adjectives that inflect for gender |
| `pos` | `verb` | `noun`, `verb`, `adj`, `adv`, `pron`, `det`, `art`, `prep`, `conj`, `num` or `interj`; two values such as `noun/adj` when the word is used both ways, the more frequent first |
| `per_million` | `35068.1` | estimated occurrences per million words of running text |
| `forms` | `è\|sono\|era\|essere\|stato\|sei` | the word's most frequent forms, most frequent first, up to 6, separated by `\|` |

The list has about 2,720 nouns, 1,000 verbs, 900 adjectives, 230 adverbs, and 150 pronouns,
prepositions, numbers and other small words. Frequencies run from 120,749 per million for *il*
down to 9.6 at rank 5000.

## Translations

[`top-5000-glosses.json`](top-5000-glosses.json) adds English translations from Wiktionary to
every word in the list. Entries are keyed by `word|pos`, as in the CSV:

| field | example (*casa*) | meaning |
| --- | --- | --- |
| `gloss` | `"house, home"` | a short translation for a flash card |
| `senses` | `["house", "home", …]` | up to four fuller meanings |
| `gender` | `"f"` | `m`, `f` or `mf` for nouns, otherwise `null` |
| `ipa` | `"/ˈka.sa/"` | pronunciation, or `null` |
| `example` | `{"text": …, "translation": …}` | one example sentence from Wiktionary, or `null` |

Every word has a gloss, 2,711 of the Italian nouns have a gender, and 596 words have an
example. The pipeline README explains how the file is made and corrected.

[`top-5000-glosses-de.json`](top-5000-glosses-de.json) does the same in German, from German
Wiktionary: `gloss`, `senses` and `example` as above (*casa*: `"Haus, Zuhause"`), and `via`, which
says where the gloss came from. Every word has a German gloss. 588 of them were written or
corrected by hand, and 203 words have an example with a German translation.

## What counts as one word

- **Only verbs are split off from other parts of speech.** *potere* "can" (#21) and *il potere*
  "power" (#446) are two rows, but *giovane* "young, young person" is a single `adj/noun` row.
  Eight words appear twice this way: *essere, potere, dovere, piacere, parere, alimentare,
  regolare, circolare*.
- **Regular feminine forms are merged into the masculine**: *figlia* counts as *figlio*, *amica*
  as *amico*, *signora* as *signore*, *attrice* as *attore*, *studentessa* as *studente* and
  *dottoressa* as *dottore*, the way dictionaries list them. Pairs with different meanings stay
  separate: *casa/caso*, *porta/porto*, *colpa/colpo*, *marina* "navy" and *marino* "marine",
  and *signorina* "miss" is a word of its own.
- **Articles:** *il* covers *il, lo, la, l', i, gli, le*, and *un* covers *uno, una, un'*. The
  object pronouns of the same shape are words of their own: *lo* (#19, also covering *l'* and
  *li*), *la* (#125), *gli* (#134) and *le* (#146).
- **Articulated prepositions count as preposition plus article:** *del* is *di* plus *il*,
  *nella* is *in* plus *il*, *all'* is *a* plus *il*.
- **Elided and shortened words count as the full word:** *po'* is *poco*, and *bel, buon, gran,
  quel, san, signor* count as *bello, buono, grande, quello, santo, signore*. *c'è* is *ci* plus
  *essere*, and the *l'* of *l'ho* is the pronoun *lo*.
- **Pronouns attached to a verb count only as the verb:** *dimmi* is *dire* and *portarlo* is
  *portare*; the attached *mi* and *lo* are not counted. Pronoun pairs written as one word before
  a verb are split, so *glielo* in *glielo dico* is *gli* plus *lo*.
- **Superlatives in *-issimo* count as their base word** (*bellissimo* as *bello*). The
  comparatives *migliore, peggiore, meglio, peggio* are words of their own.
- **Proper nouns are left out.** A capitalized word counts only when it is used as the common
  word, so *il Comune* counts but *San Marino* doesn't. *Dio* counts, as in *mio Dio*, and so do
  *Gesù, Cristo* and *Madonna*, which are frequent in exclamations.
- **Also left out:** sounds like *oh, ah, eh, ehm, ehi*, the English *ok*, units like *km*, and
  single letters other than *a, e, o*. *Sig., Dott., Prof., Avv., Ing.* and *Dr* count as
  *signore, dottore, professore, avvocato, ingegnere* and *dottore*.
- **Verbs used as interjections count under the verb**, so *basta* belongs to *bastare*, *senti*
  to *sentire*, *guarda* to *guardare* and *prego* to *pregare*. *dai* "come on!" is an
  interjection of its own.
- **Profanity is included** (*cazzo, merda, stronzo, puttana, vaffanculo*) because it is
  genuinely frequent in speech. Filter it out if the app needs to.

## How it was made

The ranking averages two frequency estimates:

1. **wordfreq 3.1.1** by [Robyn Speer](https://github.com/rspeer/wordfreq) gives frequencies for
   about 320,000 Italian word forms, drawn from seven sources: Wikipedia, subtitles, news, books,
   the web, Twitter and Reddit. Each form's frequency is divided among the headwords it can belong
   to, in the proportions seen in the corpus below. For example, *stato* is the noun "state" in
   *lo Stato* and a form of *essere* in *è stato*. wordfreq splits *l'anno* into *l* and *anno*
   but keeps *dell'anno* in one piece, so these pieces are mapped back to the full spellings
   first.
2. **Direct counts** come from a 34.5-million-word corpus tagged with spaCy (`it_core_news_md`
   3.8.0), weighted 50/25/25:
   - 12.8 million words of film and TV subtitles: every 45th line of OpenSubtitles 2018, without
     the credit lines ("Traduzione: …", "Sottotitoli …")
   - 12.0 million words of news: WMT News Crawl 2023–2025
   - 9.7 million words of Wikipedia: one of the 10 parts of the November 2023 dump

To stop one source's topics from inflating a word, a source's count is capped at 8 times the
highest of the other estimates. The cap for Wikipedia is 3 times, because its sample is full of
bot-written stubs about villages and species.

Word forms are mapped to headwords with a lexicon built from English Wiktionary, via the
[kaikki.org](https://kaikki.org/dictionary/Italian/) extract. spaCy's part-of-speech tags and
morphology decide between readings. Hand corrections for cases these rules get wrong are in
[`../pipeline/overrides/it.json`](../pipeline/overrides/it.json).

Subtitles often write accents as apostrophes (*perche', piu', e'*); these count as *perché, più,
è*. In the subtitles only, *faro, papa* and *meta* count as *farò, papà* and *metà*, because
there the accent is usually just missing.

Where spaCy's tags are far off, the share of a reading was counted from unambiguous contexts
instead:

- spaCy tags *sei* as the number six about four times in ten in the subtitles, but in dialogue it
  is nearly always "you are" (*sei sicuro?*). The number's share there was set to about one in
  twenty.
- The nouns *era* "age" (*l'era digitale*) and *essere* "being" (*un essere umano*) are almost
  never tagged as nouns. Their shares, 0.2 to 1.2% of each form depending on the source, were
  counted from contexts like these.

## Caveats

- **Ranks are estimates.** Past the first thousand or so, another corpus or method would move many
  words by a few hundred places. Read a rank as a band (top 1000, top 2000…), not an exact position.
- **The sources leave their mark.** The subtitle weighting lifts film vocabulary (*detective,
  sceriffo*), and news and Wikipedia lift administrative words (*comune, provincia*).
- **Colloquial words are in where they are frequent**, such as *mo* "now" (#4020, usually written
  *mo'*). *fico* (#1417) covers both "fig" and the slang "cool", which is also spelled *figo*.
- **English loans** like *weekend, blog, link, chat* are in.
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
`overrides/it.json`. Run this from the `pipeline` folder after the setup its
[README](../pipeline/README.md) describes:

```sh
PYTHON=~/.venvs/word-freq/bin/python ./build.sh it ~/word-freq-work/it
```

The first run downloads about 2 GB and tags for about 15 minutes. Later runs take about a minute.
