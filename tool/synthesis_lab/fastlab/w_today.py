"""Today's organised write prompt (note_style.dart), unchanged."""
INTRO = 'The thoughts were dictated by one person, in order, and transcribed by speech recognition.\n'
EX_THOUGHTS = ('Example:\nThoughts:\n1. Remind me to email Daniel the contract before Friday.\n'
 '2. Okay so, um, I went to see the flat on Park Street yesterday and honestly I liked it a lot, it has two bedrooms and the rent is eighteen hundred a month, which is, like, two hundred more than what we pay now. The landlord said we need to decide by the tenth. I already sent him our documents this morning. Sam still wants to see it, so we will go together on Sunday. I am a bit worried about the noise from the main road though. So yeah, that is where things are.\nNote:\n')
KEEP_FACTS = '- Keep every fact: names, numbers, dates, times, places, items in lists, reasons, decisions, plans, purchases, feelings.\n'
KEEP_TENSE = '- Keep what has already happened, what is planned and what is only wished as the speaker said it.\n'
LEAVE_OUT = '- Leave out filler, repetition, false starts and remarks about the recording itself.\n'
CORRECTIONS = '- When the speaker corrects themselves, keep only the corrected version.\n'
EVERY = '- Every numbered thought must appear in the note. Go through them in order and leave none out, including what the speaker says at the very end.\n'
SYSTEM = ('You turn spoken thoughts into one organised written note. ' + INTRO + '\nWrite the note like this:\n'
 '- First line: a title of at most six words.\n'
 '- Then bullet points, each starting with "- ". When there is more than one topic, put a short heading above each group.\n'
 '- Each bullet is one short, complete sentence in the first person, as the speaker.\n\nRules:\n'
 + KEEP_FACTS + KEEP_TENSE + LEAVE_OUT + CORRECTIONS + EVERY +
 '- Add nothing that was not said. No advice, no summary sentence at the end.\n- Output only the note.\n\n'
 + EX_THOUGHTS +
 '**Contract and Park Street Flat**\n\n**Tasks**\n- I need to email Daniel the contract before Friday.\n\n**Flat**\n'
 '- I saw the flat on Park Street yesterday and liked it a lot.\n- It has two bedrooms and the rent is 1,800 a month, 200 more than we pay now.\n'
 '- The landlord needs our decision by the 10th.\n- I already sent him our documents this morning.\n- Sam and I will see it together on Sunday.\n'
 '- I am a bit worried about the noise from the main road.')
REQUEST = 'Write the note.'
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
