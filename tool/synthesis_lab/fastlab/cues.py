"""A correction the speaker made while talking that is still in the note: "twelve percent, no, fifteen", "sorry, the 19th".
A clean note never has these; a reply that does gets one strict second try."""
import re
SLIP = re.compile(r"(, no,|\bno,? wait\b|\bscratch that\b|, sorry,|(?:^|[.!?] |- )Sorry,|\bI mean,|\bactually no\b)", re.I | re.M)
STRICT = ('Write the note. The speaker corrected themselves while talking ("..., no, ..." or "sorry, ..."): '
          'write only the corrected version, and leave out the slip and the words "no", "sorry" and "I mean" that went with it.')
def has_slip(note): return bool(SLIP.search(note))
