"""Italian rules for the shared pipeline (see lemmatizer.py for what each hook is used for)."""
import re

CODE = "it"
SPACY_MODEL = "it_core_news_md"
_L = "a-zàèéìíîòóùú"
WORD_RE = re.compile(rf"[{_L}]+(?:'[{_L}]+)*'?")  # l', dell', po'
SINGLE_LETTERS = {"a", "e", "o"}
# subtitle credits (Traduzione: ..., Revisione: ..., Subsfactory presenta:), dropped before counting
CREDIT_RE = re.compile(r"^(?:(?:traduzion|traduttor|revision|sincronizz|resync|sync|adattament|correzion|"
                       r"trascrizion)\w*\b[^.!?]*(?::|\bda\b|\bby\b)|sottotitol)|\bsubs|visiontext", re.I)

_DEACCENT = str.maketrans("àèéìíîòóùú", "aeeiiioouu")


def deaccent(s):
    """strip accents: unaccented spellings (perche, citta) are mapped back to the accented word"""
    return s.translate(_DEACCENT)


INF_END = ("are", "ere", "ire", "rre", "arsi", "ersi", "irsi", "rsi")
PLAIN_INF_END = ("are", "ere", "ire", "rre")
VERB_ENDINGS = PLAIN_INF_END + ("rsi",)  # pronominal verbs with no plain counterpart (accorgersi)
# enclitics, longest first: dirglielo, dammelo, andarsene, farlo
CLITICS = ["glielo", "gliela", "glieli", "gliele", "gliene", "gli", "mi", "ti", "si", "ci", "vi",
           "lo", "la", "li", "le", "ne", "me", "te", "se", "ce", "ve"]
SUPERLATIVE_RE = re.compile(r"issim[oaie]$")
ROMAN_KEEP = ("di", "mi", "vi", "ci", "li")

COMPOUND_OF = True  # kaikki lists dimmi, farlo... as "compound of" senses
MERGE_COMPOUNDS = False
WF_APOSTROPHE = True  # wordfreq: l'uomo -> l + uomo, un po' -> po
# engine options (Spanish keeps the behaviour its published list was built with)
STRESS_MARKS = True  # build_lexicon: Wiktionary writes stress marks into some form-of targets (destinàto)
RETAG_NON_VERBS = True  # VERB / ADV tags on words that are no verb / are a finite verb: re-read them
NOMINAL_INF_AUTO = True  # a NOUN-tagged infinitive stays a noun if it is mostly a noun (avenir)

ARTICLE = {"il": "il", "lo": "il", "la": "il", "i": "il", "gli": "il", "le": "il", "l'": "il",
           "un": "un", "uno": "un", "una": "un", "un'": "un"}
PRON_CLITIC = {"lo": "lo", "li": "lo", "la": "la", "le": "le", "gli": "gli", "l'": "lo"}
CONTRACTION = {}
for _p, _stem in (("di", "de"), ("a", "a"), ("da", "da"), ("in", "ne"), ("su", "su")):
    for _end in ("l", "llo", "lla", "i", "gli", "lle", "ll'"):
        CONTRACTION[_stem + _end] = (_p, "il")  # del, dello, della, dei, degli, delle, dell'; al...; nel...
CONTRACTION.update({"col": ("con", "il"), "coi": ("con", "il"), "pel": ("per", "il"), "pei": ("per", "il")})
# tags under which these are no contraction: dei (gods), agli (garlic), nei (moles); dai! (come on)
_NOT_CONTRACTION = {"dei": {"NOUN"}, "agli": {"NOUN"}, "nei": {"NOUN"}, "dai": {"INTJ", "ADJ", "ADV"}}
_ABBR = {"sig.ra": "signora", "sig.na": "signorina", "dott.ssa": "dottoressa", "prof.ssa": "professoressa"}
CLITIC_COMBO = {"glielo": ("gli", "lo"), "gliela": ("gli", "la"), "glieli": ("gli", "lo"), "gliele": ("gli", "le"),
                "gliene": ("gli", "ne"), "gliel'": ("gli", "lo")}


# ------------------------------------------------------------ annotate.py hooks
def clean_text(line):
    """typographic apostrophes (l’anno) and non-breaking spaces"""
    return line.replace("’", "'").replace("‘", "'").replace("\u00a0", " ")


def token_form(low):
    """normalised lower-case token: abbreviations spaCy keeps whole (Sig.ra -> signora)"""
    return _ABBR.get(low, low)


def prev_context(pos, prev_low):
    """context word kept for verbs (Spanish "se fue"); Italian needs none"""
    return ""


def next_context(low, pos, next_low):
    """context word kept after a form (French t'es); Italian needs none"""
    return ""


def mergeable(low, compounds):
    """a run of tokens spaCy split that is one word (French là-bas); Italian writes no hyphens"""
    return False


def verb_context(nx):
    """the context proves a verb (French Est-ce); Italian needs no such rule"""
    return False


# ------------------------------------------------------------ lemmatizer hooks
def function_words():
    """{form: headword} for closed-class words, elided forms included (quest' -> questo, po' -> poco)"""
    func = {}

    def add(lemma, forms):
        for f in forms.split():
            func[f] = lemma

    for p in "di a da in con su per tra fra senza contro verso durante presso oltre tranne mediante".split():
        add(p, p)
    add("di", "d'")
    add("a", "ad")
    add("e", "e ed")
    add("o", "o od")
    for w in "ma però anche se che perché poiché quando come mentre quindi dunque oppure né cioè dove".split():
        add(w, w)
    add("perché", "perchè")
    add("anche", "anch'")
    add("che", "ch'")
    add("come", "com'")
    add("dove", "dov'")
    add("quando", "quand'")
    for w in "io tu lui lei noi voi loro egli ella me te sé mi ti si vi ne ciò chi cui".split():
        add(w, w)
    add("esso", "esso essa essi esse")
    add("mi", "m'")
    add("ti", "t'")
    add("si", "s'")
    add("ci", "ci c' ce")  # ce l'ho: ce is ci before lo / la / ne
    add("vi", "v' ve")
    add("ne", "n'")
    add("questo", "questo questa questi queste quest'")
    add("quello", "quello quella quelli quelle quell' quel quei quegli")
    add("stesso", "stesso stessa stessi stesse")
    add("tutto", "tutto tutta tutti tutte tutt'")
    add("altro", "altro altra altri altre")
    add("ognuno", "ognuno ognuna")
    add("qualcuno", "qualcuno qualcuna")
    add("nessuno", "nessuno nessuna nessun nessun'")
    add("alcuno", "alcuno alcuna alcuni alcune alcun")
    add("ciascuno", "ciascuno ciascuna ciascun")
    add("molto", "molto molta molti molte")
    add("poco", "poco poca pochi poche po'")
    add("tanto", "tanto tanta tanti tante tant'")
    add("troppo", "troppo troppa troppi troppe")
    add("quanto", "quanto quanta quanti quante quant'")
    add("quale", "quale quali qual qual'")
    add("tale", "tale tali tal")
    add("cosa", "cosa cos'")
    add("mio", "mio mia miei mie")
    add("tuo", "tuo tua tuoi tue")
    add("suo", "suo sua suoi sue")
    add("nostro", "nostro nostra nostri nostre")
    add("vostro", "vostro vostra vostri vostre")
    for w in "ogni qualche qualcosa niente nulla".split():
        add(w, w)
    add("niente", "nient'")
    return func


def function_analysis(form, upos, morph, nx):
    """articulated prepositions, articles and object pronouns; None = not handled here"""
    if upos == "ADV" and form in ("la", "li"):  # di la, li dentro: là, lì without the accent
        return (({"la": "là", "li": "lì"}[form], "other", "adv"),)
    if form == "dai" and upos in _NOT_CONTRACTION["dai"]:
        return (("dai", "other", "interj"),)
    if form in CONTRACTION and upos not in _NOT_CONTRACTION.get(form, ()):
        p, a = CONTRACTION[form]
        return ((p, "other", "prep"), (a, "other", "art"))
    if form in CLITIC_COMBO:
        return tuple((x, "other", "pron") for x in CLITIC_COMBO[form])
    if upos == "PRON" and form in PRON_CLITIC:
        return ((PRON_CLITIC[form], "other", "pron"),)
    if form in ("uno", "una", "un", "un'") and upos in ("PRON", "NUM"):
        return (("uno", "other", "pron" if upos == "PRON" else "num"),)
    if form in ARTICLE and upos in ("DET", "NOUN", "ADJ", "ADP", "PRON"):
        return ((ARTICLE[form], "other", "art"),)
    return None


def regular_pair(f, m):
    """f is the regular feminine of m: amica / amico, signora / signore, dottoressa / dottore, attrice / attore"""
    return ((f == m[:-1] + "a" and m[-1] in "oe")
            or (f == m[:-1] + "essa" and m[-1] in "eao")
            or (m.endswith("tore") and f == m[:-4] + "trice"))


def masc_candidates(f):
    """check_list: masculine forms a feminine headword could pair with"""
    out = [f[:-1] + "o", f[:-1] + "e"] if f.endswith("a") else []
    if f.endswith("essa"):
        out += [f[:-4] + "e", f[:-4] + "a", f[:-4] + "o"]
    if f.endswith("trice"):
        out.append(f[:-5] + "tore")
    return out


def clitic_variants(base, clitic):
    """verb forms a word could be once an enclitic is stripped:
    farlo -> far -> fare, porlo -> por -> porre, dimmi -> dim -> di', dagli -> da -> da'"""
    v = [base, base + "e", base + "re"]
    if base[-1:] in "aeiou":
        v.append(base + "'")
    elif len(base) >= 2 and base[-1] == clitic[0]:  # the imperative doubles the clitic's consonant
        v += [base[:-1] + "'", base[:-1]]
    return v


def verb_choice(names, pc, nx):
    """pick between verbs sharing a form by context (Spanish ser / ir); Italian needs no such rule"""
    return None


def participle_masc(form):
    """masculine singular of a participle form (fatte -> fatto)"""
    return [re.sub(r"(a|i|e)$", "o", form)]
