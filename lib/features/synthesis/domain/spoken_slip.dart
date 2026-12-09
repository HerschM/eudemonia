/// A correction the speaker made while talking that is still in a written note ("twelve percent,
/// no, fifteen", "sorry, the 19th"). A clean note never has one; the engine asks a reply that does
/// once more with a strict request (see `IMPLEMENTATION.md` 4.F, user decision 2026-12-07
/// `b-shape`: a correction spoken inside a thought is applied silently). Pure Dart. A port of
/// `SLIP` and `has_slip` in `tool/synthesis_lab/fastlab/cues.py`; the pattern and the worked
/// cases are in `tool/synthesis_lab/prompts/write_checklist.json` and a test runs every case, so
/// change both together.
library;

/// The marks of a spoken correction, searched case-insensitively and line by line: `..., no, ...`,
/// `no, wait`, `scratch that`, `..., sorry, ...`, `Sorry,` at the start of a sentence or a point,
/// `I mean,` and `actually no`.
const String slipPattern = r"(, no,|\bno,? wait\b|\bscratch that\b|, sorry,|(?:^|[.!?] |- )Sorry,|\bI mean,|\bactually no\b)";

final RegExp _slip = RegExp(slipPattern, caseSensitive: false, multiLine: true);

/// Whether [text], a reply of the model, still holds a spoken correction.
bool hasSlip(String text) => _slip.hasMatch(text);
