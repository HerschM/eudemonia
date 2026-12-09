"""The journal style the user chose on 2026-12-07 (`b-journal`): a diary entry in the speaker's own voice, a title and
paragraphs, fully corrected English, nothing left out. First version, from the paragraph text `w_para2`."""
SYSTEM = ('You turn the spoken thoughts of one person into one diary entry. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition.\n\n'
 'The first line is a title of at most seven words that names what the entry is about. Then comes the entry in paragraphs, in the speaker\'s own voice ("I"), without headings, without bullet points and without lists. Every sentence that was said becomes a clean sentence of the entry, in the order it was said. Start a new paragraph where the telling moves on; a paragraph has at most five sentences.\n\n'
 'Rules:\n'
 '- Nothing that was said may be missing: every name, number, date, day, time, place, price, reason, decision, plan, feeling and opinion, including what is said at the very end. Never sum up several sentences in one, and never leave out a feeling because it is repeated in other words.\n'
 '- Write correct, natural English in full sentences, whatever the grammar of the speech. Keep the speaker\'s tone and their own words for feelings; do not explain, soften, judge or guess what the speaker left unsaid.\n'
 '- A thing the speaker still wants to do stays a sentence of the entry ("I need to call the bank tomorrow.").\n'
 '- When the speaker corrects something ("three, no, four years"), write only the corrected version, in its place.\n'
 '- Write amounts, quantities, ages, dates and clock times in figures. Never change the value.\n'
 '- Speech recognition sometimes writes a name or an unusual word wrongly, so a word can look odd or out of place. Keep such a word exactly as it stands. Never swap it for a similar word and never leave it out.\n'
 '- Leave out filler, false starts and remarks about the recording itself.\n'
 '- Add nothing that was not said. No advice, no summary, no closing thought of your own.\n'
 '- Output only the entry.\n\n'
 'Example:\nThoughts:\n'
 '1. So, um, the review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings and, I don\'t know, that stung, because I thought I\'d been doing better. I didn\'t say anything back, I just nodded.\n'
 '2. On the way home I nearly rang my sister and then didn\'t. I think what bothers me is that she\'s right, Priya I mean. Two years I am there now, no, three, and still I wait for someone to ask me.\n'
 'Note:\n'
 '**Review with Priya**\n\n'
 'The review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings. That stung, because I thought I had been doing better. I did not say anything back, I just nodded.\n\n'
 'On the way home I nearly rang my sister and then did not. I think what bothers me is that Priya is right. I have been there for 3 years now, and I still wait for someone to ask me.')
REQUEST = 'Write the diary entry.'
def user(texts):
    return 'Thoughts:\n' + '\n'.join('%d. %s' % (i + 1, t) for i, t in enumerate(texts)) + '\n\n' + REQUEST
