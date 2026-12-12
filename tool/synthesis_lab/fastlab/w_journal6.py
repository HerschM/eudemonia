"""Journal form, sixth version: the fifth, and a thought that points back with "the latter" or "the former" adds one sentence
to the request, plain and strict alike (the user turn only; the system text is the fifth's). Seen in the app's real pipeline
on 2026-12-12: the strict second try of a lone thought dropped both "or not" before "the latter". Mirrors keepsBackPointers of
the Journal style in lib/features/synthesis/domain/note_style.dart and back_pointer.dart."""
import w_journal5 as B
import w_todo12 as P

SYSTEM = B.SYSTEM; REQUEST = B.REQUEST; REQUEST_STRICT = B.REQUEST_STRICT; too_long = B.too_long; second_try = B.second_try

def _with(u, texts):
    return u + " " + P.POINTER_REQUEST if P.has_back_pointer(texts) else u

def user(texts): return _with(B.user(texts), texts)
def user_strict(texts): return _with(B.user_strict(texts), texts)
