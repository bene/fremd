# Fremd

<p align="center">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/01-today.png" width="115" alt="Today: the day's goals and streak">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/02-review.png" width="115" alt="A word card with its answer showing">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/03-reader.png" width="115" alt="A news article with a word looked up">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/04-lesson.png" width="115" alt="A grammar lesson">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/05-listen.png" width="115" alt="A radio clip with its transcript">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/06-words.png" width="115" alt="Coverage of everyday Spanish">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/07-progress.png" width="115" alt="Streak and progress">
  <img src="AppStore/Screenshots/en-US/iphone-6.9/08-languages.png" width="115" alt="Spanish, French or Italian">
</p>

Fremd is an app for learning Spanish, French or Italian in a few minutes a day. It has three parts:

- **Words**: flash cards for the 5,000 most common words, scheduled by spaced repetition
- **Grammar**: short lessons, each an explanation followed by exercises
- **Usage**: news articles, book excerpts, radio reports and podcast clips, each followed by a
  short quiz

The learner sets a daily goal in minutes for each part. A day on which every goal is met adds to
the streak. The Progress tab shows the streak, practice time, and how much of everyday text the
learner's words cover.

The app runs on iPhone, iPad, Mac and Vision Pro. It is written in SwiftUI and stores everything
on the device with SwiftData.

## Native language

The app works for learners who speak English or German.

- **Interface**: English and German, from the String Catalog `Fremd/Localizable.xcstrings`. It
  follows the system language, or the app's own language in the system settings.
- **Content**: Settings › Language › *I speak* picks the language for translations, explanations
  and quiz questions. It starts out as the device's language. Content files carry text for each
  native language, and fall back to English where a translation is missing (see FORMAT.md).

Word cards stay in one language: a German card shows German translations and meanings only. If a
card's example sentence has no German translation, the sentence is shown alone. All 5,000 words
per language have a German gloss.

To add a string to the interface, write it in SwiftUI as usual, or as `String(localized:)` when
it is passed around as a `String`, then add its German translation to the String Catalog in Xcode.
To try the German interface, launch with `-AppleLanguages "(de)"`, and add `-nativeLanguage de` to
switch the content.

## Running

Open `Fremd.xcodeproj` in Xcode 27.3 or later and run the `Fremd` scheme. The deployment target
is iOS 27.3.

Debug builds accept these launch arguments, which can be set in the scheme or passed with
`xcrun simctl launch`:

| argument | effect |
| --- | --- |
| `-demo` | in-memory store with three weeks of sample history, onboarding skipped |
| `-skipOnboarding` | skip onboarding on a real store |
| `-onboarding` | show onboarding again |
| `-screen words\|grammar\|usage\|progress` | open on that tab |
| `-screen review\|lesson\|reader\|listen` | open a session straight away |
| `-screen settings` | open Settings |
| `-lesson N` | with `-screen lesson`, open the Nth lesson, counted from 0 |
| `-step N` | open a lesson or quiz at step N |
| `-reveal` | open review with the first card's answer showing |
| `-card WORD` | with `-screen review`, put WORD first in the queue |
| `-lookup WORD` | with `-screen reader`, open the lookup sheet for WORD as if it had been tapped |
| `-transcript` | with `-screen listen`, show the transcript |
| `-seek N` | with `-screen listen`, move the clip to second N |
| `-language es\|fr\|it` | learn that language (the Settings value, for this launch) |

For example:

```sh
xcrun simctl launch booted dev.bene.Fremd -demo -screen lesson -lesson 2 -step 5
```

## How it works

**Daily goals.** Each part has a goal of 2 to 60 minutes, or is turned off. Time counts only
while a session is on screen and the app is in the foreground. It is saved every few seconds, so
nothing is lost if the app is closed. The day is complete when every active part reaches its goal.
The streak counts complete days in a row, and today's streak stays alive until midnight.

**Words.** Cards are scheduled with FSRS-5, using its published default weights
([`Words/FSRS.swift`](Fremd/Words/FSRS.swift)). New cards come in order of frequency, up to the
daily limit set in Settings (10 by default). One new card is shown after every three reviews.
*Again* brings a card back after three more cards, and *Hard* after six while the card is still
being learned. *I already know this* sets a new card aside for 90 days.

The Words tab's headline figure is **coverage**: the share of running text made up of words the
learner knows. It adds up the frequency per million of every card in review. Because the most
common words are so frequent, a few hundred known words already cover more than half of a typical
text. The 5,000 words together cover about 88%.

**Grammar and usage.** Lessons and quizzes share one exercise engine
([`Session/StepFlow.swift`](Fremd/Session/StepFlow.swift)). A missed exercise comes back once at
the end, and the score counts first tries. In a text, any word can be tapped to look it up in the
deck. For a clip, the transcript stays hidden until the learner asks for it. It then follows
playback, and a tap on a line jumps to it.

## Code

| folder or file | contents |
| --- | --- |
| `FremdApp.swift`, `ContentView.swift` | app entry, tabs, launch arguments |
| `Theme.swift` | colors, type and shared controls (see Design) |
| `Models.swift` | SwiftData models: word cards, review logs, practice logs, streak days, results |
| `Practice.swift` | settings keys, a day's progress, streaks, and the clock that times sessions |
| `Audio.swift` | speech synthesis and the clip player |
| `TodayView.swift`, `ProgressScreen.swift`, `SettingsView.swift` | the Today, Progress and Settings screens, and onboarding |
| `Words/` | FSRS scheduler, review session, Words tab, word list and details |
| `Grammar/` | Grammar tab and lesson player |
| `Usage/` | Usage tab, reader, listening player |
| `Session/` | session frame (close button, progress, goal clock, celebrations) and the exercise views |
| `Content/` | content types and loader, and the content files per language |
| `DemoData.swift` | sample history for `-demo` and previews |
| `AppIcon.icon` | the app icon, an Icon Composer document (see Design) |

Any file added under `Fremd/` is part of the target, with no project edit needed. Resources end up
flat in the app bundle, so content file names carry their language (see FORMAT.md).

## Content

The content formats are described in [FORMAT.md](FORMAT.md). Each format is versioned, and
exercise types are tagged, so new content types can ship without breaking older apps.

| content | per language | made by |
| --- | --- | --- |
| word deck | 5,000 words with English and German translations, gender, pronunciation and some examples | `Scripts/build_word_decks.py`, from `../languages/` |
| grammar | 3 to 4 sample lessons (A1–A2), explained in English and German | written by hand |
| usage | a news article, a book excerpt, a radio report and a podcast clip, with English and German translations | written by hand, audio by `Scripts/make_audio.py` |

To rebuild the decks after the frequency lists or glosses change, run this from this folder:

```sh
python3 -I Scripts/build_word_decks.py
```

The English translations come from English Wiktionary and the German ones from German
Wiktionary. The pipeline that extracts them is described in
[`../languages/pipeline/README.md`](../languages/pipeline/README.md).

## Design

The look follows the fit app's design language, "chalk and iron": a chalk-grey ground, steel-ink
text and cards, and colors taken from bumper plates. Each part has its plate: blue for Words, red
for Grammar and green for Usage. Yellow is kept for the one thing to do next on each screen, such
as *Continue grammar*, *Show answer* or the play button of a clip that hasn't been heard yet.
Headings use expanded black SF.

The app icon is a sibling of fit's: fit's barbell sleeve inside a chalk speech bubble, on the same
steel-ink ground, with one plate for each part. It is an Icon Composer document,
`Fremd/AppIcon.icon`, with the bubble, the sleeve and the plates as separate SVG layers, so the
system renders it in Liquid Glass and makes the dark, clear and tinted versions itself. Open it in
Icon Composer (in Xcode's Developer Tools) to edit it.

## App Store screenshots

`AppStore/Screenshots` holds the App Store screenshots for iPhone 6.9" (1320 × 2868) and iPad 13"
(2064 × 2752), in English (`en-US`) and German (`de-DE`). To make them again, run this from this
folder:

```sh
Scripts/AppStoreScreenshots/make.sh
```

It builds the app, captures the demo screens on an iPhone Pro Max and an iPad Pro 13" simulator in
both languages, and composes the slides. It takes about a quarter of an hour, and leaves the two
simulators set to English. Headlines, captions and the regions lifted out of each screen are listed
at the top of `Scripts/AppStoreScreenshots/compose.swift`. To try a change there without capturing
again, run `make.sh` once with `RAW=<dir>` to keep the captures, then again with
`RAW=<dir> COMPOSE_ONLY=1`.

## Licenses and credits

- The word lists and translations are CC BY-SA 4.0, built on wordfreq, OpenSubtitles and the
  English and German Wiktionary. Settings › Sources shows the credit line.
- The excerpts from *Don Quijote* (Cervantes), *Le Tour du monde en quatre-vingts jours* (Verne)
  and *Le avventure di Pinocchio* (Collodi) are in the public domain.
- The news articles, radio reports and podcasts were written for Fremd. Their audio is read by
  macOS system voices, so it should be replaced with real recordings before release.

## Not built yet

- Sync between devices. SwiftData is local; adding CloudKit needs an iCloud container and
  optional or defaulted model properties.
- Downloading content. The formats are ready for it, but all content is in the app bundle.
- Reminders and widgets.
