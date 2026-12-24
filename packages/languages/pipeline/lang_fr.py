"""French rules for the shared pipeline (see lemmatizer.py for what each hook is used for)."""
import re

CODE = "fr"
SPACY_MODEL = "fr_core_news_md"
_L = "a-zàâäæçéèêëîïôöœùûüÿ"
WORD_RE = re.compile(rf"[{_L}]+(?:['-][{_L}]+)*'?")  # l', aujourd'hui, peut-être
SINGLE_LETTERS = {"à", "y"}
# subtitle credits (Sous-titrage ..., Traduction : ..., Synchro : ...), dropped before counting
CREDIT_RE = re.compile(r"^(?:(?:traduction|traduit|synchro|adaptation|relecture|correction|transcription|calage|"
                       r"resync|sync)\w*\b[^.!?]*(?::|\bpar\b|\bby\b)|sous-titr)|visiontext|titra film|\bsubs\b",
                       re.I)

_DEACCENT = str.maketrans({"à": "a", "â": "a", "ä": "a", "ç": "c", "é": "e", "è": "e", "ê": "e", "ë": "e",
                           "î": "i", "ï": "i", "ô": "o", "ö": "o", "ù": "u", "û": "u", "ü": "u", "ÿ": "y",
                           "œ": "oe", "æ": "ae"})


def deaccent(s):
    """strip accents: unaccented spellings (etat, ecole) are mapped back to the accented word"""
    return s.translate(_DEACCENT)


INF_END = ("er", "ir", "re", "ïr")
PLAIN_INF_END = INF_END
VERB_ENDINGS = INF_END
CLITICS = []  # object pronouns are separate words in French spelling
SUPERLATIVE_RE = None
ROMAN_KEEP = ("dix", "mil", "mi", "ci", "di", "vi")

COMPOUND_OF = False
MERGE_COMPOUNDS = True  # spaCy splits là-bas, week-end, quelqu'un
WF_APOSTROPHE = True  # wordfreq: l'homme -> l + homme
# engine options (Spanish keeps the behaviour its published list was built with)
STRESS_MARKS = False  # build_lexicon: Wiktionary writes stress marks into some form-of targets (destinàto)
RETAG_NON_VERBS = True  # VERB / ADV tags on words that are no verb / are a finite verb: re-read them
NOMINAL_INF_AUTO = True  # a NOUN-tagged infinitive stays a noun if it is mostly a noun (avenir)

ARTICLE = {"le": "le", "la": "le", "les": "le", "l'": "le", "un": "un", "une": "un", "des": "un"}
PRON_CLITIC = {"le": "le", "la": "le", "les": "le", "l'": "le"}
CONTRACTION = {"du": ("de", "le"), "au": ("à", "le"), "aux": ("à", "le")}  # des: see function_analysis
_TU_NEXT = {"es", "as", "étais", "avais", "auras", "aurais", "seras", "serais"}  # t'es, t'as = tu es, tu as
# split hyphenated sequences ending in a pronoun are inversions or imperatives (vas-y, dis-moi), not words
_PRONOUN_TAIL = {"moi", "toi", "lui", "nous", "vous", "le", "la", "les", "leur", "y", "en", "ce", "il", "elle",
                 "on", "ils", "elles", "je", "tu"}
APOSTROPHE_COMPOUNDS = {"quelqu'un", "quelqu'une", "presqu'île", "presqu'îles"}
_ABBR_DOT = {"m.": "m", "dr.": "dr", "mme.": "mme", "mlle.": "mlle"}  # M. Dupont (spaCy keeps the dot)


# ------------------------------------------------------------ annotate.py hooks
def clean_text(line):
    """typographic apostrophes and the narrow spaces French typography puts before ; : ! ?"""
    return line.replace("’", "'").replace("‘", "'").replace("\u00a0", " ").replace("\u202f", " ")


def token_form(low):
    """normalised lower-case token, or None to skip it: -moi / -ce / -il of inversions lose the hyphen
    (the euphonic t of a-t-il stays a token: wordfreq counts it, so build_list must see it too)"""
    if low.startswith("-"):
        low = low[1:]
    if low == "m":  # 100 m (metres); the M. of M. Dupont arrives as "m." and becomes "m" (monsieur)
        return None
    return _ABBR_DOT.get(low, low) or None


def prev_context(pos, prev_low):
    """context word kept for verbs (Spanish "se fue"); French needs none"""
    return ""


def next_context(low, pos, next_low):
    """t'es = tu es; "-inv" = an inversion or imperative pronoun follows (Est-ce, Dis-moi, a-t-il)"""
    if low == "t'" and next_low in _TU_NEXT:
        return next_low
    if next_low.startswith("-") and (next_low[1:] in _PRONOUN_TAIL or next_low == "-t"):
        return "-inv"
    return ""


def verb_context(nx):
    """the context proves a verb (spaCy tags Est-ce as NOUN, Dis-moi as PROPN, Puis-je as CCONJ)"""
    return nx == "-inv"


def mergeable(low, compounds):
    """a run of tokens spaCy split that is one word: là-bas, week-end, c'est-à-dire, quelqu'un"""
    if "-" in low:
        return low in compounds and low.rsplit("-", 1)[1] not in _PRONOUN_TAIL
    return low in APOSTROPHE_COMPOUNDS


# ------------------------------------------------------------ lemmatizer hooks
def function_words():
    """{form: headword} for closed-class words, elided forms included (qu' -> que, j' -> je)"""
    func = {}

    def add(lemma, forms):
        for f in forms.split():
            func[f] = lemma

    for p in ("à de en dans par pour sur sous avec sans chez vers entre contre depuis pendant avant après devant "
              "derrière malgré selon parmi envers outre sauf dès durant hormis jusque voici voilà").split():
        add(p, p)
    add("de", "d'")
    add("jusque", "jusqu' jusques")
    add("entre", "entr'")
    for w in "et ou mais donc or ni car que quand comme si lorsque puisque quoique parce afin tandis".split():
        add(w, w)
    add("que", "qu'")
    add("lorsque", "lorsqu'")
    add("puisque", "puisqu'")
    add("quoique", "quoiqu'")
    add("presque", "presque presqu'")
    for w in "ne pas non oui".split():
        add(w, w)
    add("ne", "n'")
    for w in "je tu il ils elle elles on nous vous me te se moi toi soi lui eux leur y en".split():
        add(w, w)
    add("je", "j'")
    add("me", "m'")
    add("te", "t'")
    add("se", "s'")
    add("y", "y'")
    add("ce", "ce c' cet cette ces")
    add("ça", "ça ca")
    for w in "cela ceci qui quoi dont où".split():
        add(w, w)
    add("celui", "celui celle ceux celles")
    add("celui-ci", "celui-ci celle-ci ceux-ci celles-ci")
    add("celui-là", "celui-là celle-là ceux-là celles-là")
    add("lequel", "lequel laquelle lesquels lesquelles")
    add("auquel", "auquel auxquels auxquelles")
    add("duquel", "duquel desquels desquelles")
    add("quel", "quel quelle quels quelles")
    add("quelque", "quelque quelques quelqu'")
    add("quelqu'un", "quelqu'un quelqu'une")
    add("quelques-uns", "quelques-uns quelques-unes")
    add("chacun", "chacun chacune")
    add("aucun", "aucun aucune")
    add("tout", "tout toute tous toutes")
    add("autre", "autre autres")
    add("même", "même mêmes")
    add("tel", "tel telle tels telles")
    add("nul", "nul nulle nuls nulles")
    add("mon", "mon ma mes")
    add("ton", "ton ta tes")
    add("son", "son sa ses")
    add("notre", "notre nos")
    add("votre", "votre vos")
    add("leur", "leur leurs")
    add("mien", "mien mienne miens miennes")
    add("tien", "tien tienne tiennes")  # tiens is mostly tenir (tiens !, je tiens)
    add("sien", "sien sienne siens siennes")
    add("nôtre", "nôtre nôtres")
    add("vôtre", "vôtre vôtres")
    for w in "chaque plusieurs rien".split():
        add(w, w)
    return func


def function_analysis(form, upos, morph, nx):
    """contractions, articles and object pronouns; None = not handled here"""
    if form == "des":  # de + les (le prix des livres), or the plural of un (des livres)
        return (("de", "other", "prep"), ("le", "other", "art")) if upos == "ADP" else (("un", "other", "art"),)
    if form in CONTRACTION:
        p, a = CONTRACTION[form]
        return ((p, "other", "prep"), (a, "other", "art"))
    if form == "s'":  # s'il = si il; s'en, s'est = se
        return (("si", "other", "conj"),) if upos == "SCONJ" else (("se", "other", "pron"),)
    if form == "t'" and nx in _TU_NEXT:
        return (("tu", "other", "pron"),)
    if form in ARTICLE:  # le / la / les / l' are also the object pronouns: one headword, as in dictionaries
        return ((ARTICLE[form], "other", {"PRON": "pron", "NUM": "num"}.get(upos, "art")),)
    return None


def regular_pair(f, m):
    """f is the regular feminine of m: amie / ami, actrice / acteur, chanteuse / chanteur"""
    return (f == m + "e"
            or (m.endswith("eur") and f in (m[:-3] + "euse", m[:-3] + "eresse"))
            or (m.endswith("teur") and f == m[:-4] + "trice")
            or (m.endswith(("ien", "on", "et", "el")) and f == m + m[-1] + "e")
            or (m.endswith("er") and f == m[:-2] + "ère")
            or (m.endswith("f") and f == m[:-1] + "ve")
            or (m.endswith("x") and f == m[:-1] + "se")
            or (m.endswith("e") and f == m + "sse"))


def masc_candidates(f):
    """check_list: masculine forms a feminine headword could pair with"""
    out = [f[:-1]] if f.endswith("e") else []
    for fs, ms in (("euse", "eur"), ("trice", "teur"), ("ienne", "ien"), ("onne", "on"), ("ette", "et"),
                   ("elle", "el"), ("ère", "er"), ("ve", "f"), ("se", "x"), ("sse", "")):
        if f.endswith(fs):
            out.append(f[: -len(fs)] + ms)
    return out


def clitic_variants(base, clitic):
    """French writes object pronouns as separate words: nothing is stripped (CLITICS is empty)"""
    return [base]


def verb_choice(names, pc, nx):
    """pick between verbs sharing a form by context (Spanish ser / ir); French needs no such rule"""
    return None


def participle_masc(form):
    """masculine singular candidates of a participle form (fatiguées -> fatigué, prises -> pris)"""
    out = [form[: -len(s)] + r for s, r in (("ées", "é"), ("ée", "é"), ("és", "é"), ("ies", "i"), ("ie", "i"),
                                            ("ues", "u"), ("ue", "u"), ("tes", "t"), ("te", "t"), ("ts", "t"),
                                            ("ses", "s"), ("se", "s"), ("is", "i")) if form.endswith(s)]
    return out + [form]
