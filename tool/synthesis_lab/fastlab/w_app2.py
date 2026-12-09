"""The texts as the app would use them by folder: the journal style (w_journal2) for a folder named Journal, the checklist
form (w_todo7) for every other folder; paragraphs (w_para2) for long thoughts come from write.py's `long=` option."""
import re
import w_todo7 as T, w_journal2 as J
SYSTEM = T.SYSTEM
def is_journal(folder): return (folder or "").split(" / ")[-1].strip().lower() == "journal"
def system_for(folder, texts, opts): return J.SYSTEM if is_journal(folder) else T.SYSTEM
def user2(texts, folder, opts): return (J if is_journal(folder) else T).user(texts)
def arrange(text):
    """Paragraph notes (diary entries, long thoughts) are left as written; a note of points is arranged."""
    return T.arrange(text) if re.search(r"^- ", text, re.M) else text
