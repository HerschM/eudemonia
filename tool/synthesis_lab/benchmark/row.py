#!/usr/bin/env python3
"""row.py <log dir> <results.tsv> <date> <model> <MB> <revision> <subset> <corpus id> <server version> <filing s> <writing s> <note>

Reads file.log, write.log and server.log of one benchmark run (written by bench_model.sh), builds
the result row, prints it and appends it to results.tsv (the header is written when the file is new).
Standard library only; runs on Python 3.9.
"""
import ast
import os
import re
import sys

COLUMNS = [
    "date", "model", "MB", "revision", "subset", "sessions", "corpus", "server",
    "folder right", "kept together", "kept apart", "pair agreement", "mixed notes",
    "thoughts written", "replies rejected", "facts lost", "forbidden phrases",
    "filing s", "writing s", "read tok/s", "write tok/s", "note",
]


def table_value(text, label):
    """The value of the first table line whose first cell is exactly `label`."""
    for line in text.splitlines():
        cells = [c.strip() for c in line.split("|")]
        if len(cells) >= 3 and cells[1] == label:
            return cells[2]
    return ""


def rejected(write_log):
    """The write step's own count of rejected replies (the first line of write.log)."""
    first = write_log.splitlines()[0] if write_log else ""
    found = re.search(r"\{.*\}", first)
    if not found:
        return ""
    return str(ast.literal_eval(found.group(0)).get("rejected", ""))


def speeds(server_log):
    """Reading and writing speed over the whole run, from the server's own timing lines."""
    read_ms = read_tokens = write_ms = write_tokens = 0
    for line in server_log.splitlines():
        found = re.search(r"(prompt eval|eval) time =\s+([\d.]+) ms /\s+(\d+) tokens", line)
        if not found:
            continue
        if found.group(1) == "prompt eval":
            read_ms += float(found.group(2)); read_tokens += int(found.group(3))
        else:
            write_ms += float(found.group(2)); write_tokens += int(found.group(3))
    read = "%.0f" % (read_tokens / read_ms * 1000) if read_ms else ""
    write = "%.1f" % (write_tokens / write_ms * 1000) if write_ms else ""
    return read, write


def build_row(log_dir, date, model, megabytes, revision, subset, corpus, server, filing_s, writing_s, note):
    def read(name):
        path = os.path.join(log_dir, name)
        return open(path, errors="replace").read() if os.path.exists(path) else ""
    file_log, write_log = read("file.log"), read("write.log")
    read_speed, write_speed = speeds(read("server.log"))
    return [
        date, model, megabytes, revision, subset, table_value(file_log, "Sessions scored"), corpus,
        server.replace("version: ", ""),
        table_value(file_log, "Folder accuracy"), table_value(file_log, "Kept together"),
        table_value(file_log, "Kept apart"), table_value(file_log, "Pair agreement"),
        table_value(file_log, "Mixed notes (share of notes)"),
        table_value(write_log, "Thoughts written"), rejected(write_log),
        table_value(write_log, "Facts lost"), table_value(write_log, "Forbidden (never) phrases found"),
        filing_s, writing_s, read_speed, write_speed, note,
    ]


def main(argv):
    log_dir, results = argv[1], argv[2]
    row = [str(v).replace("\t", " ") for v in build_row(log_dir, *argv[3:14])]
    if not row[8] or not row[13]:
        print("the run has no figures, nothing added to %s (see %s)" % (results, log_dir), file=sys.stderr)
        return 1
    new = not os.path.exists(results)
    with open(results, "a") as out:
        if new:
            out.write("\t".join(COLUMNS) + "\n")
        out.write("\t".join(row) + "\n")
    print("\t".join(row))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
