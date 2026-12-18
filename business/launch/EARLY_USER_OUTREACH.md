# Eudae — Early User Outreach

Draft v0.1, 2026-11-25 — not published; founder approval required before any use.

Nothing here is to be posted or sent without the founder's decision; check each community's self-promotion rules first.

Goal: recruit the first 20 to 50 users during a quiet release, by personal message. Voice: first person, one founder, plain. No claims about user numbers, press or results. American spelling. Placeholders in square brackets must be filled before use.

## 0. Problem-First Group Posts for the Open Testing Release (v0.2, 2026-12-15; Supersedes Sections 1–4, Which Still Describe a Paywall, a Trial and "8 GB")

Written at the founder's request: open with the pain, then the answer, no "Hi, I'm…". Facts used: capture from the notification (also on the lock screen), widget or app; on-device speech and writing; no account; folders Work, Personal, Journal; writing styles; free during early access; Android and English only. Placeholders: `[PLAY STORE LINK]`, `[FEEDBACK LINK]`.

Shared ending (append to any variant):

> Free during early access. Android only, English only. First setup downloads the AI models once, so use Wi-Fi.
> Try it: [PLAY STORE LINK]
> I'm building this alone and read every reply. Tell me what's broken, confusing or missing: [FEEDBACK LINK]

Optional line (a public promise; use only if the founder confirms it and engineering can honour it): "Early testers keep the AI notes free when paid plans arrive." (User decision 2026-11-29: early-access users keep Synthesis free.)

**A. Lost ideas**
> Your best ideas show up at the worst time. Walking, driving, half asleep. By the time you open a notes app, they're gone.
>
> Eudae fixes that. Tap the notification, even from the lock screen, and say it. The app writes it down and turns your rambling into a clean, organized note.
>
> No typing. No account. It all runs on your phone, so no one else hears or reads it.

**B. The voice memo graveyard**
> How many voice memos are sitting on your phone that you'll never listen to again?
>
> Recording is easy. Getting something useful out of it isn't. Eudae listens to your ramble and hands you back a clear note with a title, filed under Work, Personal or Journal.
>
> No account, no cloud. Your voice never leaves your phone.

**C. Privacy**
> Most AI note apps send your voice to a server. Your half-formed ideas, your work plans, your journal.
>
> Eudae doesn't. Speech-to-text and the AI that writes your notes both run on your phone. No account, no cloud, nothing anyone else can see. After the first download it works without internet.

**D. Typing is slow, dictation is messy**
> You think faster than you type. And dictation gives you a messy wall of text.
>
> With Eudae, speak the way you think: out of order, with tangents. You get back a clean note in the style you choose: key points, action items, professional, a journal entry, or your exact words.
>
> Runs entirely on your phone. No account.

**E. Journaling without writing**
> Want to journal but never sit down to write?
>
> Talk for two minutes on your walk home. Eudae turns it into a written journal entry, privately, on your phone. No account, no cloud.

**F. One-liner for busy groups (ending already included)**
> Losing ideas because typing is too slow? Say them instead. Eudae turns your voice into clean, organized notes, right on your phone. No account, no cloud, free in early access. [PLAY STORE LINK] · Feedback: [FEEDBACK LINK]

Not verified by this workstream: that every claim holds on the current build (the text was checked against the specification and earlier engineering statements, not against the newer builds).

**Founder's chosen post, shortened for WhatsApp (2026-12-15):**
> Your best ideas come at the worst time, and the ones you save end up as a messy, unsorted pile.
>
> Eudae fixes both. Tap the notification (even on the lock screen), say or type your thought, and get a clean note filed in the right folder.
>
> Private: no account, everything runs on your phone.
> Free in early access · Android · English · use Wi-Fi for the first setup.
>
> Try it: [PLAY STORE LINK]
> Feedback (I read every reply): [FEEDBACK LINK]

### Google Form for Early-Access Feedback (the `[FEEDBACK LINK]`)

Form settings: do not collect email addresses automatically; do not require sign-in (so leave "Limit to 1 response" off); allow editing after submit off.

Title: **Eudae early access feedback**
Description: "Two minutes. Tell me what worked and what didn't. Your email is optional and only needed if you want a reply. Answers are used only to improve the app."

| # | Question | Type | Required | Options / help text |
| :-- | :-- | :-- | :-- | :-- |
| 1 | Which phone do you use? | Short answer | Yes | "For example Pixel 7a or Galaxy S23. Settings → About phone shows the model." |
| 2 | How far did you get? | Multiple choice | Yes | Installed, but didn't finish setup / Recorded or typed a thought / Got at least one organized note / Used it for several days |
| 2b | Which writing model did you use? | Multiple choice | No | Qwen3 4B · Qwen3 1.7B · I didn't download one · Not sure. Help text: "Settings shows it." (Names from `PRODUCT_SPEC.md` FR16.7 and FR16.10; match them to the app's screen before publishing.) |
| 3 | Did anything break or not work? What happened? | Paragraph | No | Help text: "Have a screenshot? Email it to hello@hashilabs.org with your phone model." (No file-upload question: it would force every respondent to sign in with Google.) |
| 4 | Was anything confusing? | Paragraph | No | |
| 5 | How useful were the organized notes? | Linear scale 1–5 | No | 1 = Not useful · 5 = Exactly what I wanted. "Skip if you didn't get one." |
| 6 | Would you keep using Eudae? | Multiple choice | Yes | Yes / Maybe / No |
| 7 | Why? And what one thing would you add or change? | Paragraph | No | |
| 8 | Email, if you'd like a reply | Short answer (email validation) | No | |

Question 2 shows where people drop off; question 1 shows whether their phone can run Synthesis.

## 1. Two-sentence direct message

Hi [NAME], I have built an Android app called Eudae that turns rambling voice notes into clean, organized notes, all on the phone, with no account. Would you try it and tell me what is confusing or broken? [LINK]

## 2. Five-sentence direct message

Hi [NAME], I am a solo developer and I have just released Eudae on Google Play. You talk, and it writes your words down and turns them into a clean, organized note. All of it runs on your phone, so your recordings and notes never leave it, and there is no account. Recording and transcription are free; the organizing step (Synthesis) is free for a trial, then a one-time purchase, with no subscription. It needs a phone with about 8 GB of memory and a one-time download of about 2.5 GB for Synthesis, and it works in English only. Would you try it for a week and tell me honestly what works and what does not? [LINK]

## 3. Short posts for X (first person, solo founder)

Each is within 280 characters. Counts checked by script.

**Variant A**

> I built an Android app for people who think out loud. Ramble into it, get a clean, organized note back. Speech-to-text and the language model run on your phone, so nothing leaves it. No account. Pay once, no subscription. Looking for early users: [LINK]

**Variant B**

> I am one person making Eudae, a voice notes app for Android. You talk badly, it writes well. Everything runs on your phone. Recording is free; the organizing part is a one-time purchase. Needs about 8 GB of RAM. Looking for 20 blunt testers. [LINK]

**Variant C**

> Many voice note apps with this feature charge $40 to $100 a year and send your voice to a server. I made one that runs on the phone instead, so you pay once. It is new and it is from one person. If you want to test it and tell me what is wrong, here it is: [LINK]

Character counts: A = 270, B = 269, C = 280 (the link counts as 23 characters on X).

Reviewer notes: Variant C makes the price comparison claim; keep it only if the $40 to $100 range is verified at release. Variant C also says "send your voice to a server" about unnamed apps; soften it to "many of them" if the founder cannot back it for the apps people will think of.

## 4. Longer community post (about 150 words)

Use only where self-promotion is allowed. Read the rules first, and ask a moderator if unsure.

**Title:** I made a private voice-notes app for Android. It is new, it is paid, and I want honest feedback

**Body:**

I am one person, and I have just released an Android app called Eudae. I talk to myself a lot when I am thinking, and I wanted those rambles to come out as tidy notes, without sending my voice to anyone's server.

You record a thought, from a notification, a widget or the app. It is transcribed on your phone. Then a language model on the phone rewrites related thoughts as one organized note. No account, and your recordings and notes never leave the phone.

To be upfront about money: recording and transcription are free. The organizing step is free for a trial, then a one-time purchase. No subscription. It needs a phone with about 8 GB of memory and a 2.5 GB download, and it is English only.

I am looking for a few people to use it for a week and tell me what is rough. Link in the comments if that is allowed here, otherwise message me.

## 5. Five questions to ask early users after a week

1. What was the last thing you recorded, and what did you do with the note afterward?
2. Was there a moment when you wanted to record and something got in the way? What was it?
3. Open one of your organized notes. Is anything missing, wrong, or changed from what you said? What?
4. How did you start recordings most often: notification, widget or inside the app? Why that one?
5. When the trial ended (or when you imagined it ending), what did you think of the one-time price? What would have made it an easy yes or an easy no?

Optional follow-up if the answer is thin: "What would you tell a friend it does, in one sentence?" The answer shows whether the positioning has landed.

## Practical notes for the founder

- Ask each user which phone model they have. Synthesis needs about 8 GB of memory, so the answer shows who can really run it.
- Do not promise a lifetime price or free access in exchange for feedback unless you decide to, in writing, before sending.
- Keep a simple list of who you contacted, where, and when, so no one gets a second message by accident.
