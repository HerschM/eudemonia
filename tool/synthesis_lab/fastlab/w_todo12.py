"""Checklist form, twelfth version: the eleventh, and a thought that points back with "the latter" or "the former" adds one
sentence to the request (the user turn only; the system text is the eleventh's, so its kept reading stays valid). User report
of 2026-12-12: a note turned "with the latter" round. Measured with ptr_lib.py (variant A) on 116 invented sessions and the
six settings of the reported case: no meaning lost or reversed, against 34 and 3 without. Sessions without such a phrase get
the eleventh's prompt to the byte. Mirrors checklistBackPointerRequest in lib/features/synthesis/domain/checklist_prompts.dart."""
import re
import w_todo11 as B

SYSTEM = B.SYSTEM; REQUEST = B.REQUEST; arrange = B.arrange; task_text = B.task_text; sentence_task = B.sentence_task
user_strict = B.user_strict; second_try = B.second_try
BACK_POINTER = re.compile(r"\bthe (?:latter|former)\b", re.I)
POINTER_REQUEST = ('Some thoughts point back to something said before ("the latter", "the former", "the first one", '
                   '"respectively", "the other way round", "either way"). Keep the sentence with the pointer and the '
                   'sentence it points back to word for word.')

def has_back_pointer(texts):
    return any(BACK_POINTER.search(t) for t in texts)

def user(texts):
    u = B.user(texts)
    return u + " " + POINTER_REQUEST if has_back_pointer(texts) else u
