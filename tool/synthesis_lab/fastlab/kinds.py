import json, os, sys
for n in sys.argv[1:]:
    m = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "out", n, "_metrics.json")))
    print("%-22s all %5.1f%% | %s" % (n, 100 * m["overall"]["folder_acc"], " | ".join("%s %5.1f%%" % (k, 100 * v["folder_acc"]) for k, v in sorted(m["by_folder_kind"].items()))))
    print("     by speaker: " + ", ".join("%s %.0f" % (k, 100 * v["folder_acc"]) for k, v in sorted(m["by_speaker"].items())))
