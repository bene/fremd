"""Spanish rules for the shared pipeline (see lemmatizer.py for what each hook is used for)."""
import re

CODE = "es"
SPACY_MODEL = "es_core_news_md"
WORD_RE = re.compile(r"[a-záéíóúüñ]+")
SINGLE_LETTERS = {"a", "o", "y"}  # one-letter words that are real headwords
# subtitle credits (Traducido por: ..., Subtítulos ...), dropped before counting
CREDIT_RE = re.compile(r"^(?:(?:traducci[oó]n|traducid[oa]|sincroniz|correcci[oó]n|corregid[oa]|resync|sync|"
                       r"adaptaci[oó]n|revisi[oó]n|subtitulad[oa])\w*\b[^.!?]*(?::|\bpor\b|\bby\b)|subt[ií]tul)|"
                       r"visiontext|\bsubs\b", re.I)

_DEACCENT = str.maketrans("áéíóúü", "aeiouu")


def deaccent(s):
    """strip accents: unaccented spellings (tambien, dia) are mapped back to the accented word"""
    return s.translate(_DEACCENT)


# verbs
INF_END = ("ar", "er", "ir", "ír", "arse", "erse", "irse", "írse")  # a form ending so may be an infinitive
PLAIN_INF_END = ("ar", "er", "ir", "ír")  # ... and is not a pronominal one (quejarse)
VERB_ENDINGS = PLAIN_INF_END  # check_list: every verb headword ends like this
CLITICS = ["nos", "les", "las", "los", "me", "te", "se", "os", "lo", "la", "le"]  # enclitics: dámelo, irse
REFLEXIVE = {"me", "te", "se", "nos", "os"}
SUPERLATIVE_RE = re.compile(r"ísim[oa]s?$")
ROMAN_KEEP = ("mil", "di", "vi", "mi")  # look like roman numerals but are words

# lexicon / tokenisation switches (French and Italian need them; Spanish does not)
COMPOUND_OF = False  # resolve kaikki "compound of" verb senses (Italian dimmi, farlo)
MERGE_COMPOUNDS = False  # rejoin hyphenated words spaCy splits (French là-bas)
WF_APOSTROPHE = False  # map wordfreq's apostrophe-less elisions (l) to spaCy tokens (l')
# engine options (Spanish keeps the behaviour its published list was built with)
STRESS_MARKS = False  # build_lexicon: Wiktionary writes stress marks into some form-of targets (destinàto)
RETAG_NON_VERBS = False  # VERB / ADV tags on words that are no verb / are a finite verb: re-read them
NOMINAL_INF_AUTO = False  # a NOUN-tagged infinitive stays a noun if it is mostly a noun (avenir)

PRON_CLITIC = {"lo": "lo", "los": "lo", "la": "la", "las": "la", "le": "le", "les": "le"}
ARTICLE = {"el": "el", "la": "el", "los": "el", "las": "el", "lo": "lo",
           "un": "un", "una": "un", "unos": "un", "unas": "un"}
CONTRACTION = {"del": ("de", "el"), "al": ("a", "el"), "pal": ("para", "el")}

_PREV_CLITICS = {"me", "te", "se", "nos", "os", "lo", "la", "los", "las", "le", "les"}
_NEXT_KEEP = {"a", "al", "hacia"}


# ------------------------------------------------------------ annotate.py hooks
def clean_text(line):
    """normalise a corpus line before tagging (nothing to do for Spanish)"""
    return line


def token_form(low):
    """normalised lower-case token, or None to skip it"""
    return low


def prev_context(pos, prev_low):
    """kept for verbs: a clitic right before ("se fue")"""
    return prev_low if pos in ("VERB", "AUX") and prev_low in _PREV_CLITICS else ""


def next_context(low, pos, next_low):
    """kept for verbs: a following a / al / hacia ("fue a casa")"""
    return next_low if pos in ("VERB", "AUX") and next_low in _NEXT_KEEP else ""


def mergeable(low, compounds):
    """a run of tokens spaCy split that is one word (French là-bas); Spanish has none"""
    return False


def verb_context(nx):
    """the context proves a verb (French Est-ce); Spanish needs no such rule"""
    return False


# ------------------------------------------------------------ lemmatizer hooks
def function_words():
    """{form: headword} for closed-class words: prepositions, conjunctions, pronouns, determiners"""
    func = {}

    def add(lemma, forms):
        for f in forms.split():
            func[f] = lemma

    for p in ("a ante bajo con contra de desde durante en entre excepto hacia hasta mediante para por "
              "salvo según sin sobre tras versus vía").split():
        add(p, p)
    add("para", "pa")
    add("y", "y e")
    add("o", "o u ó")
    for w in ("ni pero sino que porque pues aunque si mientras cuando como donde adonde ya muy tan recién "
              "cada demás algo nada nadie alguien más menos no").split():
        add(w, w)
    add("más", "mas")
    for w in "yo tú vos usted ustedes él ella ello ellos ellas mí ti conmigo contigo consigo me te se nos os sí".split():
        add(w, w)
    add("nosotros", "nosotros nosotras")
    add("vosotros", "vosotros vosotras")
    add("este", "este esta estos estas éste ésta éstos éstas")
    add("esto", "esto ésto")
    add("ese", "ese esa esos esas ése ésa ésos ésas")
    add("eso", "eso")
    add("aquel", "aquel aquella aquellos aquellas aquél aquélla aquéllos aquéllas")
    add("aquello", "aquello")
    add("mi", "mi mis")
    add("tu", "tu tus")
    add("su", "su sus")
    add("nuestro", "nuestro nuestra nuestros nuestras")
    add("vuestro", "vuestro vuestra vuestros vuestras")
    add("mío", "mío mía míos mías")
    add("tuyo", "tuyo tuya tuyos tuyas")
    add("suyo", "suyo suya suyos suyas")
    add("qué", "qué")
    add("quién", "quién quiénes")
    add("cuál", "cuál cuáles")
    add("cuánto", "cuánto cuánta cuántos cuántas")
    for w in "dónde adónde cómo cuándo".split():
        add(w, w)
    add("quien", "quien quienes")
    add("cual", "cual cuales")
    add("cuyo", "cuyo cuya cuyos cuyas")
    add("cuanto", "cuanto cuanta cuantos cuantas")
    add("todo", "todo toda todos todas")
    add("mucho", "mucho mucha muchos muchas")
    add("poco", "poco poca pocos pocas")
    add("otro", "otro otra otros otras")
    add("alguno", "alguno algún alguna algunos algunas")
    add("ninguno", "ninguno ningún ninguna ningunos ningunas")
    add("cualquiera", "cualquier cualquiera cualesquiera cualesquier")
    add("tanto", "tanto tanta tantos tantas")
    add("demasiado", "demasiado demasiada demasiados demasiadas")
    add("bastante", "bastante bastantes")
    add("varios", "varios varias")
    add("ambos", "ambos ambas")
    add("mismo", "mismo misma mismos mismas")
    add("tal", "tal tales")
    add("uno", "uno")
    add("cien", "cien ciento cientos")
    add("mil", "mil miles")
    return func


def function_analysis(form, upos, morph, nx):
    """contractions, articles and object pronouns; None = not handled here"""
    if form in CONTRACTION:
        return tuple((x, "other", "prep" if i == 0 else "art") for i, x in enumerate(CONTRACTION[form]))
    if upos == "PRON" and form in PRON_CLITIC:
        return ((PRON_CLITIC[form], "other", "pron"),)
    if form in ARTICLE and upos in ("DET", "NOUN", "ADJ", "ADP", "PRON"):
        if upos == "PRON" and form in ("un", "una", "unos", "unas"):
            return (("uno", "other", "pron"),)
        return ((ARTICLE[form], "other", "art"),)
    if form in ("una", "unos", "unas", "un") and upos == "NUM":
        return (("uno", "other", "num"),)
    return None


def regular_pair(f, m):
    """f is the regular feminine of m (hija / hijo, señora / señor)"""
    f, m = deaccent(f), deaccent(m)
    return (f == m[:-1] + "a" and m[-1] in "oe") or f == m + "a"


def masc_candidates(f):
    """check_list: masculine forms a feminine headword could pair with"""
    return [f[:-1] + "o"] if f.endswith("a") else []


def clitic_variants(base, clitic):
    """verb forms a word could be once an enclitic is stripped (dámelo -> dáme -> da)"""
    variants = [base, deaccent(base)]
    if clitic in ("nos", "se") and base.endswith("mo"):  # vámonos -> vamos
        variants += [base + "s", deaccent(base) + "s"]
    if clitic == "os":  # sentaos -> sentad
        variants += [base + "d", deaccent(base) + "d"]
    return variants


def verb_choice(names, pc, nx):
    """fui / fue / fueron / fuera...: "se fue", "fue a casa" -> ir; otherwise ser"""
    if {"ser", "ir"} <= names and len(names) == 2:
        return "ir" if (pc in REFLEXIVE or nx in ("a", "al", "hacia")) else "ser"
    return None


def participle_masc(form):
    """masculine singular of a participle form (cansadas -> cansado)"""
    return [re.sub(r"(as|os|a)$", "o", form)]
