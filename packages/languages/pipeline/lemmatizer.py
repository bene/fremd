"""Context-aware lemmatizer: spaCy POS/morphology + Wiktionary full-form lexicon.

`Lemmatizer(lang, lexicon, overrides).analyse(form, upos, morph, spacy_lemma, prev_clitic, next_word,
cap, propn_adj)` returns a tuple of (lemma, group, label) triples ("del" -> de + el); () means "not a
countable common word" (proper noun, foreign word, junk...). group is "verb" or "other": homographs are
only kept apart across that line (poder v. / el poder n.). Language rules live in lang_<code>.py.
"""
import collections, functools, importlib, json, pickle, re

from wordfreq import get_frequency_dict

UPOS_LABEL = {"NOUN": "noun", "PROPN": "noun", "VERB": "verb", "AUX": "verb", "ADJ": "adj", "ADV": "adv",
              "PRON": "pron", "DET": "det", "ADP": "prep", "CCONJ": "conj", "SCONJ": "conj",
              "NUM": "num", "INTJ": "interj", "PART": "adv"}
NONFINITE = frozenset({"infinitive", "gerund", "imperative"})
ADJ_SKIP = frozenset({"comparative", "superlative", "diminutive", "augmentative", "error-unrecognized-form"})
DEGREE = frozenset({"comparative", "superlative"})
ROMAN = re.compile(r"^(?=[ivxlcdm]+$)m{0,3}(cm|cd|d?c{0,3})(xc|xl|l?x{0,3})(ix|iv|v?i{0,3})$")


SUPERLATIVE_GLOSS = re.compile(r"^(?:absolute )?superlative (?:degree )?of (\w+)$")
RARE_VERB = 1000  # a verb this many times rarer than another one with the same form loses it


class Lemmatizer:
    def __init__(self, lang, lexicon_path, overrides_path):
        self.lang = importlib.import_module(f"lang_{lang}")
        lex = pickle.load(open(lexicon_path, "rb"))
        self.LEMMAS, self.INFL, self.ALT, self.MASC = lex["lemmas"], lex["inflect"], lex["alt"], lex["masc_of"]
        self.WF = get_frequency_dict(self.lang.CODE, "large")
        o = json.load(open(overrides_path, encoding="utf-8"))
        self.O = o
        self.FUNC = self.lang.function_words()
        self.NORM = o["normalize"]
        # abbreviations spoken as the full word: "sr": "señor" (a noun), or "ud": ["usted", "pron"]
        self.ABBREV = {k: (v, "noun") if isinstance(v, str) else tuple(v) for k, v in o["abbreviations"].items()}
        self.INTJ_STOP = set(o["interjection_stoplist"])
        self.PROPN_KEEP = set(o["propn_keep"])
        self.FEM_KEEP = set(o["feminine_keep_separate"])
        self.VERB_FORM = o["verb_form"]
        self.FORM_LEMMA = o["form_lemma"]
        self.EXCLUDE_FORMS = set(o["exclude_forms"])
        self.MERGE = o["merge_lemmas"]
        self.NOUNISH = set()  # forms mostly tagged NOUN in the corpus; filled in by the caller
        self.NOMINAL = set()  # forms mostly tagged NOUN or ADJ (PROPN tags ignored); ditto
        self.NOMINAL_INF = set(o["nominal_infinitives"])
        # unaccented spellings (asi, tambien, dia...) -> most frequent accented known form
        acc = {}
        for w in sorted(set(self.LEMMAS) | set(self.INFL)):  # sorted: ties resolve the same way every run
            d = self.lang.deaccent(w)
            if d != w and (d not in acc or self.wf(w) > self.wf(acc[d])):
                acc[d] = w
        self.ACC = acc

    # ------------------------------------------------------------ helpers
    def wf(self, w):
        return self.WF.get(w, 0.0)

    def is_lemma(self, w, pos=None):
        e = self.LEMMAS.get(w)
        if not e:
            return False
        return True if pos is None else pos in e

    NAME_HINTS = ("given name", "surname", "city", "town", "village", "municipality", "province", "region",
                  "country", "river", "island", "department", "capital", "county", "commune", "district",
                  "parish", "mountain", "lake", "peninsula", "barrio", "neighbourhood", "neighborhood")

    def is_name(self, w):
        """person or place name (institutions like "Estado", "Iglesia" do not count)"""
        glosses = self.LEMMAS.get(w, {}).get("name")
        if not glosses:
            return False
        return any(h in g.lower() for g in glosses if g != "<CAPITALIZED>" for h in self.NAME_HINTS)

    def known(self, w):
        return w in self.LEMMAS or w in self.INFL or w in self.FUNC or w in self.ALT

    def respell(self, form):
        """map nonstandard spellings to the standard word: asi -> así, tambien -> también, pais -> país"""
        if form in self.FUNC or any(p != "name" for p in self.LEMMAS.get(form, {})) or \
                form in self.lang.ARTICLE or form in self.lang.PRON_CLITIC or form in self.lang.CONTRACTION:
            return form  # (Italian l' is an alternative form of lo / la: the article rules must see it)
        if form in self.INFL:  # an inflected form of something (goles -> gol), not a misspelling
            a = self.ACC.get(form)
            return a if a and self.wf(a) >= 3 * self.wf(form) else form
        for l, p in self.ALT.get(form, ()):
            if any(pp != "name" for pp in self.LEMMAS.get(l, {})) or l in self.INFL:
                return l
        a = self.ACC.get(form)
        if a and (form not in self.INFL or self.wf(a) >= 3 * self.wf(form)):
            return a
        return form

    def display_form(self, form):
        """the standard spelling of a counted form, for the forms column: Italian e' -> è, perche -> perché"""
        f = self.NORM.get(form, form)
        d = self.lang.deaccent
        if f != form and d(form.rstrip("'")) != d(f.rstrip("'")) and self.known(form):
            return form  # a short form of its own (Italian signor, fin, sant'), not a misspelling
        if f in self.FUNC or f in self.INFL or any(p != "name" for p in self.LEMMAS.get(f, {})):
            return f  # a word in its own right (Spanish seria, French situe): no accent added
        a = self.ACC.get(f)
        return a if a and self.wf(a) >= 3 * self.wf(f) else f

    def regular_pair(self, f, m):
        return self.lang.regular_pair(f, m)

    def fem_to_masc(self, lemma):
        m = self.MASC.get(lemma)
        if m and lemma not in self.FEM_KEEP and self.regular_pair(lemma, m):
            return m
        return lemma

    # ------------------------------------------------------------ verbs
    def verb_cands(self, form, require=None):
        out = collections.defaultdict(list)
        for l, p, t in self.INFL.get(form, ()):
            if p != "verb" or "error-unrecognized-form" in t:
                continue
            if require and not (t & require):
                continue
            # publicada -> publicado -> publicar; Wiktionary also lists some participles as verb
            # headwords of their own (Italian morto): those hop on to the infinitive too
            if not self.is_lemma(l, "verb") or not l.endswith(self.lang.INF_END):
                ups = {l2 for l2, p2, _ in self.INFL.get(l, ()) if p2 == "verb" and self.is_lemma(l2, "verb")}
                if ups:
                    for u in sorted(ups):
                        out[u].append(t)
                    continue
            out[l].append(t)
        if form.endswith(self.lang.INF_END) and self.is_lemma(form, "verb") and (not require or "infinitive" in require):
            out[form].append(frozenset({"infinitive"}))
        return out

    def strip_clitics(self, form):
        w = form
        for _ in range(3):
            for c in self.lang.CLITICS:
                if w.endswith(c) and len(w) - len(c) >= 2:
                    base = w[: -len(c)]
                    for v in self.lang.clitic_variants(base, c):
                        cands = self.verb_cands(v, NONFINITE)
                        if cands:
                            return cands
                    w = base
                    break
            else:
                return {}
        return {}

    @staticmethod
    def morph_tags(morph):
        d = dict(kv.split("=", 1) for kv in morph.split("|") if kv)
        t = {
            {"Inf": "infinitive", "Ger": "gerund", "Part": "participle"}.get(d.get("VerbForm", ""), ""),
            {"Ind": "indicative", "Sub": "subjunctive", "Imp": "imperative", "Cnd": "conditional"}.get(d.get("Mood", ""), ""),
            {"Pres": "present", "Past": "preterite", "Imp": "imperfect", "Fut": "future"}.get(d.get("Tense", ""), ""),
            {"1": "first-person", "2": "second-person", "3": "third-person"}.get(d.get("Person", ""), ""),
            {"Sing": "singular", "Plur": "plural"}.get(d.get("Number", ""), ""),
        }
        t.discard("")
        return t

    def base_verb(self, l):
        """quejarse -> quejar, habérselas -> haber: pronominal headwords join the plain infinitive"""
        if l.endswith(self.lang.PLAIN_INF_END):
            return l
        c = self.strip_clitics(l)
        inf = [x for x, ts in c.items() if x != l and any("infinitive" in t for t in ts)]
        return inf[0] if inf else l

    def verb_lemma(self, form, morph, slemma, pc, nx):
        l = self._verb_lemma(form, morph, slemma, pc, nx)
        return self.base_verb(l) if l else l

    def _verb_lemma(self, form, morph, slemma, pc, nx):
        if form in self.VERB_FORM:
            return self.VERB_FORM[form]
        cands = self.verb_cands(form) or self.strip_clitics(form)
        if not cands and form in self.ACC:  # "tenia" -> "tenía"
            cands = self.verb_cands(self.ACC[form])
        if "participle" in self.morph_tags(morph) and not any("participle" in t for ts in cands.values() for t in ts):
            # a past participle Wiktionary lists under its adjective only: ridotta -> ridotto -> ridurre
            # (else the only verb with this form may be a rare homograph: ridottare); not a present
            # participle (French dirigeants is a noun) and no verb unseen in wordfreq (bienvenir)
            extra = {}
            for m in self.lang.participle_masc(form):
                if m != form:
                    for l, ts in self.verb_cands(m, frozenset({"participle"})).items():
                        ts = [t for t in ts if "past" in t]
                        if ts and self.wf(l) > 0:
                            extra.setdefault(l, []).extend(ts)
            if extra:
                cands = {l: list(ts) for l, ts in cands.items()}
                for l, ts in extra.items():
                    cands.setdefault(l, []).extend(ts)
        sl = slemma.split()[0] if slemma else ""
        if not cands:
            return sl if self.is_lemma(sl, "verb") else None
        if len(cands) > 1:  # a rare verb sharing a form with a common one: French verrez is voir, not verrer
            top = max(self.wf(l) for l in cands)
            cands = {l: ts for l, ts in cands.items() if self.wf(l) * RARE_VERB >= top}
        if len(cands) == 1:
            return next(iter(cands))
        choice = self.lang.verb_choice(set(cands), pc, nx)  # Spanish ser / ir
        if choice:
            return choice
        mt = self.morph_tags(morph)
        scored = {l: max(len(t & mt) for t in ts) for l, ts in cands.items()}
        top = max(scored.values())
        best = [l for l, s in scored.items() if s == top]
        if len(best) == 1:
            return best[0]
        if sl in best:
            return sl
        return max(best, key=self.wf)

    # ------------------------------------------------------------ nouns / adjectives / adverbs
    def noun_lemma(self, form, morph, slemma):
        if form in self.ABBREV and self.ABBREV[form][1] == "noun":
            return self.ABBREV[form][0]
        cands = {}
        for l, p, t in self.INFL.get(form, ()):
            if p == "noun" and not t & {"diminutive", "augmentative", "error-unrecognized-form"}:
                cands.setdefault(l, set()).update(t)
        lem = self.is_lemma(form, "noun")
        if lem and not cands:
            out = form
        elif cands and not lem:
            out = slemma if slemma in cands else max(cands, key=self.wf)
        elif cands and lem:
            plural = [l for l, t in cands.items() if "plural" in t]
            best = slemma if slemma in plural else max(plural or list(cands), key=self.wf)
            if plural and "Number=Plur" in morph and self.wf(best) >= 0.2 * self.wf(form):
                out = best
            elif not plural and any("feminine" in t for t in cands.values()) and form not in self.FEM_KEEP and \
                    any("female equivalent" in g for g in self.LEMMAS[form]["noun"]):
                out = best
            else:
                out = form
        else:
            # spaCy's lemma, unless it is the verb this is a form of: "es" tagged NOUN has the lemma
            # "être", which is also a noun (un être), but "es" is no form of that noun
            verb_of = any(l == slemma and p == "verb" for l, p, _ in self.INFL.get(form, ()))
            if slemma and slemma != form and self.is_lemma(slemma, "noun") and not verb_of:
                out = slemma
            else:
                return None
        if not self.is_lemma(out, "noun"):
            hop = [l for l, p, t in self.INFL.get(out, ())
                   if p == "noun" and not t & {"diminutive", "augmentative", "error-unrecognized-form"}]
            if hop:
                out = max(hop, key=self.wf)
        return self.fem_to_masc(out)

    def adj_lemma(self, form, slemma):
        """-> (lemma, group) or (None, None)"""
        sup = self.superlative_base(form)  # gravissimo -> grave: a superlative counts for its base word
        if sup:
            return sup, "other"
        if self.is_lemma(form, "adj"):
            return form, "other"
        infl = self.INFL.get(form, ())
        c = {l for l, p, t in infl if p == "adj" and not t & ADJ_SKIP}
        c |= {l for l, p in self.ALT.get(form, ()) if p == "adj" and self.is_lemma(l, "adj")}
        if c:
            l = slemma if slemma in c else max(sorted(c), key=self.wf)
            return (self.superlative_base(l) or l), "other"  # bellissime -> bellissimo -> bello
        if any(p in ("adj", "adv") and t & DEGREE for l, p, t in infl):
            return form, "other"  # mejor / peor / mayor / menor are words of their own
        if any(p == "verb" and "participle" in t for _, p, t in infl):
            masc = self.lang.participle_masc(form)
            for ms in masc:
                if self.is_lemma(ms, "adj"):  # cansadas -> cansado
                    return ms, "other"
            for ms in masc:
                if ms in self.NOUNISH and self.is_lemma(ms, "noun"):  # abogados -> abogado (not vendidos -> vendido)
                    return self.fem_to_masc(ms), "other"
            vc = self.verb_cands(form)
            if vc:
                return self.base_verb(max(vc, key=self.wf)), "verb"
        if slemma and self.is_lemma(slemma, "adj"):
            return slemma, "other"
        return None, None

    def superlative_base(self, form):
        """muchísimo -> mucho, buenísimas -> bueno"""
        if not self.lang.SUPERLATIVE_RE or not self.lang.SUPERLATIVE_RE.search(form):
            return None
        c = {l for l, p, t in self.INFL.get(form, ()) if p in ("adj", "adv") and "superlative" in t}
        c = {l for l in c if l in self.LEMMAS} or {self.adj_lemma(l, "")[0] for l in c} - {None}
        if not c:  # bellissime -> bellissimo -> bello: Wiktionary often lists only the masculine singular
            for m in self.lang.participle_masc(form):
                if m != form:
                    c = {l for l, p, t in self.INFL.get(m, ())
                         if p in ("adj", "adv") and "superlative" in t and l in self.LEMMAS}
                    if c:
                        break
        if not c:  # gravissimo: Wiktionary's sense is only "superlative degree of grave"
            for pos in ("adj", "adv"):
                for g in self.LEMMAS.get(form, {}).get(pos, ()):
                    m = SUPERLATIVE_GLOSS.match(g)
                    if m and m.group(1) in self.LEMMAS and m.group(1) != form:
                        c.add(m.group(1))
        return max(sorted(c), key=self.wf) if c else None

    def adv_lemma(self, form):
        sup = self.superlative_base(form)  # benissimo -> bene
        if sup:
            return sup
        if form in self.LEMMAS:
            return form
        infl = self.INFL.get(form, ())
        if any(p in ("adj", "adv") and t & DEGREE for l, p, t in infl):
            return form
        for l, p in self.ALT.get(form, ()):
            if l in self.LEMMAS:
                return l
        c = {l for l, p, t in infl if p == "adj" and not t & ADJ_SKIP}
        return max(sorted(c), key=self.wf) if c else None

    def nominal(self, form, morph, slemma):
        """noun reading first, then adjective; used for PROPN / odd tags"""
        n = self.noun_lemma(form, morph, slemma)
        if n:
            return ((n, "other", "noun"),)
        a, g = self.adj_lemma(form, slemma)
        if a:
            return ((a, g, "verb" if g == "verb" else "adj"),)
        return ()

    def common_word(self, form, name_ok=False):
        """name_ok: the form is mostly used in lower case, so a capitalised standalone use (el Rey,
        la Guerra) is the common word even if Wiktionary also lists it as a surname / place"""
        if self.is_name(form) and not name_ok:
            return False
        return any(p != "name" for p in self.LEMMAS.get(form, {})) or \
            any(p in ("noun", "adj") for _, p, _ in self.INFL.get(form, ()))

    LEX_LABEL = {"intj": "interj", "adv": "adv", "prep": "prep", "conj": "conj", "pron": "pron", "det": "det",
                 "num": "num"}

    def lex_label(self, form):
        pos = [p for p in self.LEMMAS.get(form, {}) if p != "name"]
        return self.LEX_LABEL.get(pos[0], pos[0]) if pos else "?"

    def finite_verb(self, form):
        return any(not t & NONFINITE and "participle" not in t for ts in self.verb_cands(form).values() for t in ts)

    def fallback(self, form, morph, slemma, pc, nx, order=("noun", "adj", "verb")):
        """for implausible tags ("a partir de" tagged NOUN, "o sea" tagged NOUN, "Hola" tagged PROPN...)"""
        for kind in order:
            if kind == "noun":
                n = self.noun_lemma(form, morph, slemma)
                if n:
                    return ((n, "other", "noun"),)
            elif kind == "adj":
                a, g = self.adj_lemma(form, slemma)
                if a:
                    return ((a, g, "verb" if g == "verb" else "adj"),)
            elif kind == "verb":
                if self.verb_cands(form) or self.strip_clitics(form):
                    l = self.verb_lemma(form, "", slemma, pc, nx)
                    if l:
                        return ((l, "verb", "verb"),)
        if any(p != "name" for p in self.LEMMAS.get(form, {})):
            return ((form, "other", self.lex_label(form)),)
        return ()

    # ------------------------------------------------------------ dispatcher
    @functools.lru_cache(maxsize=None)
    def analyse(self, form, upos, morph, slemma, pc, nx, cap=1, pa=0, name_ok=False):
        res = self._analyse(form, upos, morph, slemma, pc, nx, cap, pa, name_ok)
        if any(lem in self.MERGE for lem, _, _ in res):
            res = tuple((self.MERGE.get(lem, lem), g, lab) for lem, g, lab in res)
        return res

    def _analyse(self, form, upos, morph, slemma, pc, nx, cap, pa, name_ok):
        orig, form = form, self.respell(self.NORM.get(form, form))
        slemma = self.NORM.get(slemma, slemma)
        if form in self.EXCLUDE_FORMS or orig in self.EXCLUDE_FORMS or upos in ("PUNCT", "SYM", "X", "SPACE"):
            return ()
        # fixed readings (French etre before it is respelled être); a PROPN tag still has to pass the
        # name test below, so the San of San Francisco does not count as Italian santo
        fl = self.FORM_LEMMA.get(orig) or self.FORM_LEMMA.get(form)
        if fl and upos != "PROPN":
            return (tuple(fl),)
        if form in self.ABBREV:  # Sr. / Sra. / Dr. / Ud. are spoken as the full word
            lem, lab = self.ABBREV[form]
            return ((lem, "other", lab),)
        label = UPOS_LABEL.get(upos, "other")
        if nx and self.lang.verb_context(nx):
            l = self.verb_lemma(form, morph, slemma, pc, nx)
            if l:
                return ((l, "verb", "verb"),)
        if upos == "MWE":  # a word annotate.py rejoined from spaCy's pieces (là-bas, week-end, quelqu'un)
            if form in self.FUNC:
                return ((self.FUNC[form], "other", self.lex_label(form)),)
            return self.fallback(form, morph, form, pc, nx, ("noun", "adj", "verb"))
        if upos == "PROPN":
            if form in self.PROPN_KEEP:
                return ((form, "other", "noun"),)
            if form in self.FUNC:
                return ((self.FUNC[form], "other", "?"),)
            # capitalised standalone: a lemma form (el Gobierno, la Iglesia) is the common word unless
            # it is also a name; an inflected form only if lower case dominates, since names are
            # often plurals or feminines of common words (Las Palmas, Los Ángeles, Serena)
            lemma_form = any(p != "name" for p in self.LEMMAS.get(form, {}))
            if not cap or (not pa and self.common_word(form, name_ok) and (lemma_form or name_ok)):
                if fl:
                    return (tuple(fl),)
                # the tag is unreliable here: a verb form that is not itself a noun/adjective
                # ("eres", tagged PROPN) is read as a verb before trying rarer noun plurals ("ere"),
                # unless the form is mostly a noun/adjective elsewhere ("Deportes", "Minas")
                finite = any("participle" not in t for ts in self.verb_cands(form).values() for t in ts)
                if finite and form not in self.NOMINAL and \
                        not (self.is_lemma(form, "noun") or self.is_lemma(form, "adj")):
                    return self.fallback(form, morph, slemma, pc, nx, ("verb", "noun", "adj"))
                return self.fallback(form, morph, slemma, pc, nx)
            return ()
        if upos in ("VERB", "AUX"):
            l = self.verb_lemma(form, morph, slemma, pc, nx)
            if l:
                return ((l, "verb", "verb"),)
            if not self.lang.RETAG_NON_VERBS:
                return ()
        r = self.lang.function_analysis(form, upos, morph, nx)  # contractions, articles, object pronouns
        if r is not None:
            return r
        if form in self.FUNC:
            return ((self.FUNC[form], "other", "?" if upos in ("VERB", "AUX") else label),)
        if upos in ("VERB", "AUX"):  # tagged as a verb, but no verb has this form (Glielo, cosi)
            return self.fallback(form, morph, slemma, pc, nx, ("noun", "adj"))
        if upos == "NOUN":
            if form.endswith(self.lang.INF_END) and self.is_lemma(form, "verb") and form not in self.NOMINAL_INF and \
                    not (self.lang.NOMINAL_INF_AUTO and form in self.NOMINAL and self.is_lemma(form, "noun")):  # "es decir"
                l = self.verb_lemma(form, morph, slemma, pc, nx)
                if l:
                    return ((l, "verb", "verb"),)
            return self.fallback(form, morph, slemma, pc, nx, ("noun", "adj", "verb"))
        if upos == "ADJ":
            return self.fallback(form, morph, slemma, pc, nx, ("adj", "noun", "verb"))
        if upos == "ADV":
            if self.lang.RETAG_NON_VERBS and form not in self.NOMINAL and self.finite_verb(form) and \
                    not set(self.LEMMAS.get(form, {})) & {"adv", "intj", "conj", "prep", "pron", "det", "particle"}:
                l = self.verb_lemma(form, morph, slemma, pc, nx)
                if l:
                    return ((l, "verb", "verb"),)
            l = self.adv_lemma(form)
            return ((l, "other", "adv"),) if l else self.fallback(form, morph, slemma, pc, nx)
        if upos == "INTJ":
            if form in self.INTJ_STOP:
                return ()
            if form in self.LEMMAS:
                return ((form, "other", "interj"),)
            return self.fallback(form, morph, slemma, pc, nx)
        if upos == "NUM":
            if ROMAN.match(form) and form not in self.lang.ROMAN_KEEP:
                return ()
            if self.is_lemma(form, "num") or self.is_lemma(form, "noun"):
                return ((form, "other", "num"),)
            c = {l for l, p, t in self.INFL.get(form, ()) if p in ("num", "noun")}
            return ((max(sorted(c), key=self.wf), "other", "num"),) if c else ()
        # DET / PRON / ADP / CCONJ / SCONJ / PART that are not in the function-word table
        if form in self.LEMMAS and not self.is_name(form):
            return ((form, "other", label),)
        return self.fallback(form, morph, slemma, pc, nx, ("adj", "noun", "verb"))
