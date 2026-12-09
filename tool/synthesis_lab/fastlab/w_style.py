"""A style of the app as it is today (lib/features/synthesis/domain/note_style.dart), read from ../prompts/style_<id>.json
(written by ../print_style.dart). Choose the style with the environment variable PLAB_STYLE (default journal)."""
import json, os
_d = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "prompts", "style_%s.json" % os.environ.get("PLAB_STYLE", "journal"))))
SYSTEM = _d["system"]; REQUEST = _d["request"]
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
