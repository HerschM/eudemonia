"""Text matching shared by the linter and the checker of the synthesis lab.

One rule decides whether a phrase "occurs" in a text, so that a key fact is judged the same way
when the corpus is checked and when a note is scored.
"""
import re
import unicodedata

_DIGIT_COMMA = re.compile(r"(?<=\d),(?=\d)")
_NOT_WORD = re.compile(r"[\W_]+", re.UNICODE)
_DIGIT_LETTER = re.compile(r"(?<=\d)(?=[^\W\d_])|(?<=[^\W\d_])(?=\d)", re.UNICODE)


def norm(text):
    """Lowercase words separated by single spaces.

    Accents are dropped (Ines = Inês), a comma between two digits is removed (42,000 = 42000),
    every other character that is not a letter or a digit becomes a space (9:30 = 9.30 = 9 30,
    forty-two = forty two, for$250 = for 250, Esi's = esi s so that the name alone still matches) and a digit is parted
    from a letter next to it (7pm = 7 pm, 960mm = 960 mm, 4B = 4 b). The app's speech model
    writes numbers in these glued forms, a tidy note in the spaced ones.
    """
    t = unicodedata.normalize("NFKD", text)
    t = "".join(c for c in t if not unicodedata.combining(c)).lower()
    t = t.replace("\u2019", " ").replace("'", " ")
    t = _DIGIT_COMMA.sub("", t)
    t = _DIGIT_LETTER.sub(" ", t)
    return " ".join(_NOT_WORD.sub(" ", t).split())


def has_phrase(text, phrase):
    """True when the words of `phrase` occur in `text` as whole words, adjacent and in order."""
    p = norm(phrase)
    return bool(p) and (" " + p + " ") in (" " + norm(text) + " ")


def has_fact(text, phrase):
    """As `has_phrase`, but the last word of `phrase` may carry a plural ending in `text`
    ("Dijon tablet" is kept by "Dijon tablets"): a tidied note must not count as a loss."""
    p = norm(phrase)
    if not p:
        return False
    t = " " + norm(text) + " "
    return any((" " + p + end + " ") in t for end in ("", "s", "es"))


def words(text):
    """The number of whitespace-separated words, as the app counts them."""
    return len(text.split())
