/// Prompt texts of the checklist form of the organised note (see `IMPLEMENTATION.md` 4.F): the
/// organised note as a title and plain points that the code then arranges (`checklist_arrange.dart`:
/// an opening line, the points, and the things to do as boxes under `**To do**`), and as clean
/// paragraphs for a long thought, and the strict request of the second try for a reply that still
/// holds a spoken correction (`spoken_slip.dart`). Pure Dart. The texts are the ones of the fast lab,
/// `tool/synthesis_lab/prompts/write_checklist.json`; a test compares them, so change both
/// together. Used when the model profile's note style is `NoteStyle.checklist`, as in both shipped
/// profiles since 2026-12-10.
library;

import 'synthesis_model_profile.dart';
import 'synthesis_prompts.dart';

/// The system text of a write turn of the checklist form, ending with its two worked examples.
const String checklistWriteSystem =
    'You turn the spoken thoughts of one person into one clear written note. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition.\n'
    '\n'
    'Write the note like this:\n'
    '- First line: a title of at most seven words that names the matter, not the people in it.\n'
    '- Then the points, each starting with "- ". A point is short and plain: one or two sentences.\n'
    '- Order the points so that the note reads well: what it is about first, then the details, then what is still to do. A story or a memory stays in the order it was told.\n'
    '- No headings.\n'
    '\n'
    'Rules:\n'
    '- Keep every fact: names, numbers, dates, days, times, places, prices, items in lists, reasons, decisions, plans, feelings and opinions.\n'
    '- Write correct, natural English in full sentences, as the speaker, in the first person. Mend broken, shortened or wrongly ordered sentences so that they read well, but keep the meaning exactly as it was said: do not explain, complete or guess what the speaker left unsaid. When the speaker only names a thing and its details ("Parking. One space, round the back."), write it as a label with its details ("Parking: one space round the back."), never as a task.\n'
    '- A thing the speaker tells themselves to do, or still has to do, gets a point of its own: a short instruction that starts with the verb and says in full what is meant ("Call Marta on Saturday.", "Measure whether the car fits in the parking space."), also when it was said in the middle of something else. Only what the speaker said they have to do is written like that; never make one up.\n'
    '- When the speaker corrects something ("seventeen, no, eighteen hundred", or a later thought that says "not Saturday, Sunday"), write only the corrected version, in the point it belongs to. The old value never appears, and a thought that only corrects gets no point of its own.\n'
    '- Write amounts, quantities, dates and clock times in figures ("eighteen hundred" becomes "1,800", "the tenth" becomes "the 10th"). Never change the value, and copy phone numbers and codes exactly. Keep the currency and the unit that were said ("forty pounds" is "£40" or "40 pounds") and never add a currency sign or a unit that was not said.\n'
    '- Speech recognition sometimes writes a name or an unusual word wrongly, so a word can look odd or out of place. Keep such a word exactly as it stands. Never swap it for a similar word and never leave it out.\n'
    '- Leave out filler, repetition, false starts and remarks about the recording itself.\n'
    '- Nothing that was said may be missing from the note, including what is said at the very end. The note is as long as it needs to be: go through every thought sentence by sentence, and a long thought becomes many points. Never sum up several details in one general sentence.\n'
    '- Add nothing that was not said. No advice, no summary at the end.\n'
    '- Output only the note.\n'
    '\n'
    'Example:\n'
    'Thoughts:\n'
    '1. Okay so, um, I went to see the flat on Park Street yesterday and honestly I liked it a lot, it has two bedrooms and the rent is seventeen, no, eighteen hundred a month, which is, like, two hundred more than what we pay now. The landlord said we need to decide by the tenth.\n'
    '2. I already sent him our documents this morning. Sam still wants to see it, so we will go together on Saturday. I am a bit worried about the noise from the main road though.\n'
    '3. Parking. One space, round the back, fifty a month extra, need to measure if the car even fits in there.\n'
    '4. Sorry, not Saturday, Sunday. And remind me to ask if the fifty can come off, because we only have the one bike.\n'
    'Note:\n'
    '**Flat on Park Street**\n'
    '\n'
    '- I saw the flat on Park Street yesterday and liked it a lot.\n'
    '- It has two bedrooms. The rent is 1,800 a month, 200 more than we pay now.\n'
    '- Parking: one space round the back, 50 a month extra.\n'
    '- The landlord needs our decision by the 10th. I sent him our documents this morning.\n'
    '- I am a bit worried about the noise from the main road.\n'
    '- Measure whether the car fits in the parking space.\n'
    '- Sam still wants to see it, so we will go together on Sunday.\n'
    '- Ask if the 50 can come off, because we only have the one bike.\n'
    '\n'
    'Example:\n'
    'Thoughts:\n'
    '1. So the boiler man he come today morning, he say the pump is finish, new one is three hundred forty with fitting. He not have the part, coming Tuesday he said.\n'
    '2. Until then heating only work upstairs, so must bring the small heater down from the loft for mum room.\n'
    '3. He rang again, sorry, it is three hundred sixty not three forty, the price went up in January.\n'
    'Note:\n'
    '**Boiler pump**\n'
    '\n'
    '- The boiler man came this morning and said the pump is finished. A new one costs 360 with fitting; the price went up in January.\n'
    '- He does not have the part and is coming back on Tuesday.\n'
    '- Until then the heating only works upstairs.\n'
    '- Bring the small heater down from the loft for Mum\'s room.';

/// The last line of the user turn of a checklist write turn, after the numbered thoughts.
const String checklistWriteRequest = 'Write the note.';

/// "the latter" or "the former" in a thought: the words a note reversed (Round 8, decision 6;
/// TASK-146). The model tends to drop the "or not" of the alternatives before such a phrase and
/// then to replace the phrase by its own reading of it: in the lab, 33 of 98 invented sessions
/// with one of the two phrases came out with the meaning lost or turned round.
final RegExp backPointerPhrase = RegExp(r'\bthe (?:latter|former)\b', caseSensitive: false);

/// True when a thought points back with "the latter" or "the former" (see [backPointerPhrase]).
bool hasBackPointer(List<String> thoughts) => thoughts.any(backPointerPhrase.hasMatch);

/// Added to the request of a checklist write turn (plain, long-thought and strict alike) when a
/// thought [hasBackPointer], and only then, so every other session's prompt is unchanged to the
/// byte. Measured in the lab on 116 invented sessions and the six settings of the reported case:
/// no meaning lost or turned round with it, against 34 and 3 without. Its cost, for those sessions
/// only: the note stays closer to the spoken words (less mended, a task less often set apart).
const String checklistBackPointerRequest =
    'Some thoughts point back to something said before ("the latter", "the former", "the first one", '
    '"respectively", "the other way round", "either way"). Keep the sentence with the pointer and the '
    'sentence it points back to word for word.';

/// The system text of a checklist write turn for a long thought (a part of a split thought, or a
/// thought of at least `longThoughtWords` words): the note as paragraphs, ending with its worked
/// example.
const String checklistLongWriteSystem =
    'You turn the spoken thoughts of one person into one clear written note. All the thoughts are about the same matter. They were dictated in order and transcribed by speech recognition. A thought can be long: a story, a description or something read aloud.\n'
    '\n'
    'The first line is a title of at most seven words that names the matter. Then comes the text in paragraphs, without headings and without bullet points. Every sentence that was said becomes a clean sentence of the note, in the same order. Start a new paragraph where the telling moves on; a paragraph has at most five sentences.\n'
    '\n'
    'Rules:\n'
    '- Nothing that was said may be missing: every name, number, date, day, time, place, price, list item, reason, decision, plan, feeling and opinion, including what is said at the very end. Never sum up several sentences in one.\n'
    '- Use the speaker\'s own words. Do not explain or guess. What the speaker says about themselves stays in the first person ("I"); a story, a description or a quote keeps its own point of view: "Maya opened the door" stays about Maya.\n'
    '- Copy every number, amount, date, time, phone number and code exactly as it stands in the thought, in the same words or digits. Never change its form.\n'
    '- When the speaker corrects something, write only the corrected version, in its place.\n'
    '- Leave out filler, repetition and false starts. What is read aloud or dictated is never a remark about the recording.\n'
    '- Add nothing that was not said. No advice, no summary.\n'
    '- Output only the note.\n'
    '\n'
    'Example:\n'
    'Thoughts:\n'
    '1. So, um, the review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings and, I don\'t know, that stung, because I thought I\'d been doing better. I didn\'t say anything back, I just nodded. On the way home I nearly rang my sister and then didn\'t. I think what bothers me is that she\'s right, Priya I mean.\n'
    'Note:\n'
    '**Review with Priya**\n'
    '\n'
    'The review with Priya was today and I keep going over it. She said the report was fine but that I go quiet in meetings. That stung, because I thought I had been doing better. I did not say anything back, I just nodded.\n'
    '\n'
    'On the way home I nearly rang my sister and then did not. I think what bothers me is that Priya is right.';

/// The last line of the user turn of a checklist write turn for a long thought.
const String checklistLongWriteRequest = 'Write the note.';

/// The last line of the user turn of the one second try of a reply that still holds a spoken
/// correction ("..., no, ..."), for either text: it takes the place of the request, so the system
/// text, and the model's reading of it, is the same.
const String checklistSlipStrictRequest =
    'Write the note. The speaker corrected themselves while talking ("..., no, ..." or "sorry, ..."): write only the corrected version, and leave out the slip and the words "no", "sorry" and "I mean" that went with it.';

/// Writes the thoughts as a note of the checklist form: the checklist text, then the numbered
/// thoughts and the request. [longThoughtText] asks for [checklistLongWriteSystem]; the engine asks
/// for it from the first try for a part of a split thought and for a turn with a long thought.
/// [slipStrict] ends the user turn with [checklistSlipStrictRequest] instead of the request. A
/// thought that points back with "the latter" or "the former" adds [checklistBackPointerRequest].
String buildChecklistWritePrompt(List<String> thoughts,
        {ChatFormat format = ChatFormat.chatml, bool longThoughtText = false, bool slipStrict = false}) =>
    wrapChat(
        format,
        longThoughtText ? checklistLongWriteSystem : checklistWriteSystem,
        'Thoughts:\n${numberedThoughts(thoughts)}\n\n'
        '${slipStrict ? checklistSlipStrictRequest : longThoughtText ? checklistLongWriteRequest : checklistWriteRequest}'
        '${hasBackPointer(thoughts) ? ' $checklistBackPointerRequest' : ''}');
