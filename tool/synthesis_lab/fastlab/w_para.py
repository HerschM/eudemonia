"""Long-thought text of candidate A: the thought written out in clean paragraphs, sentence by sentence."""
SYSTEM = ('You turn the spoken thoughts of one person into one clear written note. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition. A thought can be long: a story, a description or something read aloud.\n\n'
 'The first line is a title of at most seven words that names the matter. Then comes the text in paragraphs, without headings and without bullet points. Every sentence that was said becomes a clean sentence of the note, in the same order. Start a new paragraph where the telling moves on.\n\n'
 'Rules:\n'
 '- Nothing that was said may be missing: every name, number, date, day, time, place, price, list item, reason, decision, plan, feeling and opinion, including what is said at the very end. Never sum up several sentences in one.\n'
 '- Use the speaker\'s own words. Do not explain or guess. What the speaker says about themselves stays in the first person ("I"); a story, a description or a quote keeps its own point of view: "Maya opened the door" stays about Maya.\n'
 '- Write a clear date, time or amount in digits ("the tenth" becomes "the 10th"). A phone number or code keeps every digit. A number whose meaning is not clear stays as it was said.\n'
 '- When the speaker corrects something, write only the corrected version, in its place.\n'
 '- Leave out filler, repetition and false starts. What is read aloud or dictated is never a remark about the recording.\n'
 '- Add nothing that was not said. No advice, no summary.\n'
 '- Output only the note.\n\n'
 'Example:\nThoughts:\n'
 '1. So, um, the review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings and, I don\'t know, that stung, because I thought I\'d been doing better. I didn\'t say anything back, I just nodded. On the way home I nearly rang my sister and then didn\'t. I think what bothers me is that she\'s right, Priya I mean.\n'
 'Note:\n'
 '**Review with Priya**\n\n'
 'The review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings. That stung, because I thought I had been doing better. I did not say anything back, I just nodded.\n\n'
 'On the way home I nearly rang my sister and then did not. I think what bothers me is that Priya is right.')
REQUEST = 'Write the note.'
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
