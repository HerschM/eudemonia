"""The app's organised long-thought text (note_style.dart `_organisedLongSystem`)."""
import w_today
SYSTEM = w_today.SYSTEM.replace('- Every numbered thought must appear in the note. Go through them in order and leave none out, including what the speaker says at the very end.\n', '- Every numbered thought must appear in the note. Go through them in order and leave none out, including what the speaker says at the very end.\n- A thought can be long: a story, a description or something read aloud. Its opening words do not stand for the rest: write all of it into the note, in the order it was told. What is read aloud or dictated is never a remark about the recording.\n- A story, a description or a quote keeps its own point of view: "Maya opened the door" stays about Maya. Only what the speaker says about themselves is written in the first person.\n')
REQUEST = w_today.REQUEST
user = w_today.user
