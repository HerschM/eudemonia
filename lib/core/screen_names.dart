/// The names the user sees for the two screens of the shell (user decision 2026-12-13, point 3:
/// "Screen names "Thoughts" and "Notes" look fine. Let's make the changes this time itself."). Only the
/// name shown changes: in code, tests and documents the stages stay Capture and Synthesis. Every text that
/// names one of the two screens is built from these, so the tab, the search page, the tooltip and the
/// sentences cannot drift apart. A text that names the step or the act (`Synthesize Now`, `ready for
/// Synthesis`) does not use them.
const String thoughtsScreenName = 'Thoughts';
const String notesScreenName = 'Notes';
