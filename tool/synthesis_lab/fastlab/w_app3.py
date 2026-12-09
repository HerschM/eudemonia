"""The texts as the app would use them by folder: the journal style (w_journal4, with its length guard and strict second
try) for a folder named Journal, the checklist form (w_todo8) for every other folder; paragraphs (w_para2) for long thoughts
come from write.py's `long=` option."""
import re
import w_todo8 as T, w_journal4 as J
SYSTEM = T.SYSTEM
def is_journal(folder): return (folder or "").split(" / ")[-1].strip().lower() == "journal"
def module_for(folder): return J if is_journal(folder) else T
def system_for(folder, texts, opts): return module_for(folder).SYSTEM
def user2(texts, folder, opts): return module_for(folder).user(texts)
def arrange(text, texts=None):
    """Paragraph notes (diary entries, long thoughts) are left as written; a note of points is arranged."""
    return T.arrange(text, texts) if re.search(r"^- ", text, re.M) else text
