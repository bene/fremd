# French: the 5000 most frequent words

[`top-5000-words.csv`](top-5000-words.csv) ranks the 5000 most frequent French words as
dictionary headwords: *être* covers *est, suis, était, été…*, and *beau* covers *belle, beaux,
bel*. Learner frequency dictionaries count words the same way, and a headword is what a vocabulary
card teaches.

The ranking leans toward spoken French. Half of the weight comes from film and TV dialogue, and the
rest from news, Wikipedia, books, the web and social media.

## Columns

The file is UTF-8 CSV, one row per word, most frequent first.

| column | example | meaning |
| --- | --- | --- |
| `rank` | `3` | 1 is the most frequent |
| `word` | `être` | the headword: infinitive for verbs, masculine singular for nouns and adjectives that inflect for gender |
| `pos` | `verb` | `noun`, `verb`, `adj`, `adv`, `pron`, `det`, `art`, `prep`, `conj`, `num` or `interj`; two values such as `noun/adj` when the word is used both ways, the more frequent first |
| `per_million` | `31513.3` | estimated occurrences per million words of running text |
| `forms` | `est\|sont\|était\|être\|été\|suis` | the word's most frequent forms, most frequent first, up to 6, separated by `\|` |

The list has about 2,840 nouns, 1,040 verbs, 780 adjectives, 200 adverbs, and 140 pronouns,
prepositions, numbers and other small words. Frequencies run from 103,627 per million for *le*
down to 8.9 at rank 5000.

## Translations

[`top-5000-glosses.json`](top-5000-glosses.json) adds English translations from Wiktionary to
every word in the list. Entries are keyed by `word|pos`, as in the CSV:

| field | example (*maison*) | meaning |
| --- | --- | --- |
| `gloss` | `"house"` | a short translation for a flash card |
| `senses` | `["house"]` | up to four fuller meanings |
| `gender` | `"f"` | `m`, `f` or `mf` for nouns, otherwise `null` |
| `ipa` | `"/mɛ.zɔ̃/"` | pronunciation, or `null` |
| `example` | `{"text": …, "translation": …}` | one example sentence from Wiktionary, or `null` |

Every word has a gloss, 2,833 of the French nouns have a gender, and 1,253 words have an
example. The pipeline README explains how the file is made and corrected.

[`top-5000-glosses-de.json`](top-5000-glosses-de.json) does the same in German, from German
Wiktionary: `gloss`, `senses` and `example` as above (*maison*: `"Haus"`), and `via`, which
says where the gloss came from. Every word has a German gloss. 479 of them were written or
corrected by hand, and 409 words have an example with a German translation.

## What counts as one word

- **Only verbs are split off from other parts of speech.** *pouvoir* "can" (#33) and *le pouvoir*
  "power" (#454) are two rows, but *pauvre* "poor, poor person" is a single `adj/noun` row. Twelve
  words appear twice this way: *être, pouvoir, devoir, savoir, souvenir, conseiller, rire,
  supporter, fier, tendre, baiser, sourire*.
- **Regular feminine forms are merged into the masculine**: *amie* counts as *ami*, *étudiante* as
  *étudiant*, *chanteuse* as *chanteur* and *actrice* as *acteur*, the way dictionaries list them.
  Pairs with different meanings stay separate: *partie/parti*, *porte/port*, *droite/droit*, and
  *maîtresse* "mistress, teacher" is not counted as *maître*.
- **Articles:** *le* covers *le, la, l', les*, including the object pronouns of the same shape
  (*je le vois*), as in dictionaries. *un* covers *une* and the plural *des*. The contractions
  *du, au, aux* count as *de* or *à* plus *le*. *des* counts as *de* plus *le* where it is one
  (*le prix des livres*), and as the plural of *un* otherwise.
- **Elided words count as the full word:** *j'ai* is *je* plus *avoir*, *c'est* is *ce* plus
  *être*, *qu'il* is *que* plus *il*. *t'es* and *t'as* count as *tu*.
- **Words written with a hyphen or apostrophe are one word:** *aujourd'hui, quelqu'un,
  peut-être, c'est-à-dire, là-bas, week-end, grand-mère*. Questions with inversion are two words:
  *dit-il* counts as *dire* plus *il*, and the *t* of *a-t-il* is not counted.
- ***parce que* and *tandis que* are one word each.** *ne* and *pas* are two.
- **Comparatives** (*meilleur, mieux, pire*) are words of their own.
- **Proper nouns are left out.** A capitalized word counts only when it is used as the common
  word, so *la Commission* counts but *Saint-Denis* doesn't. *Dieu* counts, as in *mon Dieu*.
- **Also left out:** sounds like *oh, ah, euh, pff*, the English *ok*, units like *km* and
  *kg*, and single letters other than *à* and *y*. *M., Mme, Mlle, Dr* and *Mr* count as
  *monsieur, madame, mademoiselle* and *docteur*.
- **Verbs used as interjections count under the verb**, so *tiens* belongs to *tenir* and
  *allez* to *aller*. *voilà* and *voici* are words of their own, listed as prepositions, as
  Wiktionary does.
- **Profanity is included** (*merde, putain, con, bordel, connard*) because it is genuinely
  frequent in speech. Filter it out if the app needs to.

## How it was made

The ranking averages two frequency estimates:

1. **wordfreq 3.1.1** by [Robyn Speer](https://github.com/rspeer/wordfreq) gives frequencies for
   about 310,000 French word forms, drawn from seven sources: Wikipedia, subtitles, news, books,
   the web, Twitter and Reddit. Each form's frequency is divided among the headwords it can belong
   to, in the proportions seen in the corpus below. For example, *est* is mostly *être* but
   sometimes the noun "east". wordfreq splits *l'homme* into *l* and *homme* and splits every word
   at its hyphens, so these pieces are mapped back to the full spellings first.
2. **Direct counts** come from a 35-million-word corpus tagged with spaCy (`fr_core_news_md`
   3.8.0), weighted 50/25/25:
   - 12.7 million words of film and TV subtitles: every 50th line of OpenSubtitles 2018, without
     the credit lines ("Sous-titrage : …")
   - 12.2 million words of news: WMT News Crawl 2023–2025
   - 9.8 million words of Wikipedia: one of the 17 parts of the November 2023 dump

To stop one source's topics from inflating a word, a source's count is capped at 8 times the
highest of the other estimates. The cap for Wikipedia is 3 times, because its sample is full of
bot-written stubs about villages and species.

Word forms are mapped to headwords with a lexicon built from English Wiktionary, via the
[kaikki.org](https://kaikki.org/dictionary/French/) extract. spaCy's part-of-speech tags and
morphology decide between readings: *suis* belongs to *suivre* in *je suis le guide* and to
*être* otherwise. Hand corrections for cases these rules get wrong are in
[`../pipeline/overrides/fr.json`](../pipeline/overrides/fr.json).

Three nouns hide behind forms of the verb *être*: *été* "summer", *est* "east" and *être*
"being". spaCy seldom tags them as nouns, and a reading under 3% of a form is treated as tagging
noise. Their shares were counted from unambiguous contexts instead (*l'été, cet été, en été;
à l'est, vers l'est; un être humain*): about 4% of *été* in the subtitles and news and 9% in
Wikipedia, and under 2% of *est* and *être*.

## Caveats

- **Ranks are estimates.** Past the first thousand or so, another corpus or method would move many
  words by a few hundred places. Read a rank as a band (top 1000, top 2000…), not an exact position.
- **The sources leave their mark.** The subtitle weighting lifts film vocabulary (*inspecteur,
  shérif*), and news and Wikipedia lift formal words (*commune, arrondissement*).
- **The French of France dominates**, with some Belgian and Swiss news (*bourgmestre*). English
  loans like *week-end, show, blog, mail* are in.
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
`overrides/fr.json`. Run this from the `pipeline` folder after the setup its
[README](../pipeline/README.md) describes:

```sh
PYTHON=~/.venvs/word-freq/bin/python ./build.sh fr ~/word-freq-work/fr
```

The first run downloads about 2 GB and tags for about 15 minutes. Later runs take about a minute.
