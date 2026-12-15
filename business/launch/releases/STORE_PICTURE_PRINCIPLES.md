# Store Pictures: Design Principles for Every Google Play Release (Headline, Colour, Phone, Pop-Out, Panorama, Truth)

> **What this file is.** The rules every set of Google Play phone pictures of Eudae follows, from the release of 1.0.0 build 5 on (the first listing with framed pictures). Written by engineering (`business/AGENTS.md` Section 5: `launch/releases/` is engineering's), read by the business workstream. The procedure that makes the pictures is the skill [`eudaemonia-store-release`](../../../.agents/skills/eudaemonia-store-release/SKILL.md); the code that draws the frames is in `tool/store_release/frames/`. The rules and the headlines here (Sections 2 to 4, 6 and 7) bind the code: when they disagree, the code is corrected, or this file is, on the user's decision. The measures of Section 5 describe the code as built and follow it when it changes.
>
> **Why it exists** (the user, 2026-12-15): the store pictures should look like those of successful apps, "a background image which describes what the app does and the app phone screen is showed in the front under the description. That makes it much more informative just by looking at the picture as to what the app and the screen does", and "get these guiding principles written down somewhere in md file so that it can be referenced for later releases images as well."

---

## 1. The Evidence Behind the Principles (Reference Pictures in `example_screenshots/`)

| File | What it shows |
| :-- | :-- |
| [`post_700_to_5200_installs.jpeg`](example_screenshots/post_700_to_5200_installs.jpeg) | The store pictures of one sticker app before (five pale beige cards, small headlines, a straight phone in the middle) and after (loud orange first and last cards, a dark middle card, big headlines, tilted phones, stickers and buttons coming out of the phones, the cards joined into one panorama), with the installs: 700 and 5,200. |
| [`post_what_changed.jpeg`](example_screenshots/post_what_changed.jpeg) | The designer's own account of the three changes (quoted in Section 2). |
| [`instagram_engage_with_creators.png`](example_screenshots/instagram_engage_with_creators.png) | Black background, a two-line headline with a hand-drawn ring round the key word, one large phone below it that runs off the bottom edge. |
| [`whatsapp_simple_reliable_private.png`](example_screenshots/whatsapp_simple_reliable_private.png) | The brand's green as the whole background, three one-word lines ("Simple. Reliable. Private."), one large phone in a plain dark outline, cut by the bottom edge. |
| [`whatsapp_make_calls.png`](example_screenshots/whatsapp_make_calls.png) | The same green, a bold first line and a regular second line ("Make calls / across the world"), the phone below. |

**How much the evidence is worth.** The 700 → 5,200 figure is one designer's claim about one client app on a social network: not verified, one case, and posts about failures are rarely written (survivorship bias). What the three large apps do is evidence of current practice, not of effect. So these principles are a reasoned bet. The way to know is to measure it on Eudae's own listing (Section 8).

---

## 2. The Principles (P1 to P8)

### P1. Stop the scroll with colour: loud first and last picture, one dark, the rest light

*From the post:* "The first and last screens went full bright orange and the speed screen went dark. In search people only see the first three images, and that orange block straight up hijacks attention next to everyone else's pale cards."

*For Eudae:* the brand's own gold fills the first and the last picture. Ink (near black) is used for the pictures about speed and craft, cream for the rest. The colour of each picture is chosen once per set (Section 6; the tokens are in Section 5.B).

### P2. The first three pictures carry the whole story

*From the post:* only the first three pictures are seen in search. *From Google* (Section 3): "prioritize UI in the first three screenshots as much as possible."

*For Eudae:* picture 1 says what the app does (thoughts become notes), picture 2 why it can be trusted (private by design: no account, on the phone), picture 3 how fast a thought is caught (one tap, even on the lock screen). The user set this order on 2026-12-15: "I feel that the key features should be shown first ... the second image should be the one mentioned last "private by design" since that is a key selling feature". All three show the app: its screens, its notification on a locked phone, and its introduction's privacy step (a real screen of the app, though mostly words and a padlock rather than a working screen: Google's recommendation of "UI in the first three" is met loosely there, accepted for the weight of privacy); never a settings screen or an empty list.

### P3. A headline that is understood in half a second: two to four words, one key word set apart

*From the post:* "Every headline is now 2–4 words with the key word in big italics."

*For Eudae:* two short lines at the top. The key word is set in a large italic serif, the other words in a plain sans. One idea per picture, said once. No other added text.

### P4. The phone is large, and the app breaks out of it

*From the post:* "I let the app break out of the frame. The phones are tilted now, and the stickers, style picker and Telegram/Viber buttons pop out past the edges." *From WhatsApp and Instagram:* one large phone under the headline, running off the bottom edge.

*For Eudae:* one phone per picture, about three quarters of the picture's width, under the headline and cut by the bottom edge just below the app's bottom row. Some phones lean a few degrees. **The one element that the headline talks about is shown again, larger, over its own place on the screen**, so that it stands out past the phone's edges: the notification on the lock screen, the note written from three thoughts, the folders inside `Work`, the style cards, and so on. The enlarged element stays straight, so its words stay sharp.

### P5. One panorama: the pictures join up

*From the post:* "All the screens connect into one panorama, so your eyes just slide to the next one."

*For Eudae:* a single thin thread with small nodes (the idea of thoughts joining up, as in the app's mark) runs behind the phones through all the pictures, crossing from one into the next. Phones and enlarged elements are never cut by the edge between two pictures: Google Play also shows a picture on its own (full screen), and each picture must work alone.

### P6. The viewer sees their own life

*From the post:* "people see their own face in a chat instead of some random interface."

*For Eudae:* the pictures hold one everyday moment anybody has had, the introduction's example (`Mom's birthday`: three thoughts, the table at the Italian place, the cake). Never technical content, never an empty screen, never a person's real notes (the skill's rule 2 lists the only two additions the user approved).

### P7. Every word and every pixel of the app is true

- Each headline is true of the build that is uploaded, and is traced to a sentence of the store text or to what the app itself shows (Section 6 keeps that trace for the current set). When the store text loses a sentence, the headline that rests on it goes too.
- The screen in the phone and every enlarged element are the emulator's own capture of the app: scaled and cropped, never retouched, never redrawn, never combined from two screens into one. Nothing in a frame suggests the app does what it does not do.
- A fault of the app seen in a picture is fixed in the app, not hidden in the picture (a search result showed `[ ]`: seen in the pictures on 2026-12-14, the app corrected on 2026-12-15, TASK-170).

### P8. Readable at the size people see it

The store shows phone pictures small in the list and in search (about a quarter of their width or less on a phone: our estimate, not measured). A headline must still read at that size, and an enlarged element must be readable where the phone's own copy is not. Every set is looked at once at full size and once at 270 pixels wide.

---

## 3. What Google Play Allows (Read on 2026-12-15; Read Again at Every Release)

Sources: [Add preview assets](https://support.google.com/googleplay/android-developer/answer/9866151), [Metadata policy](https://support.google.com/googleplay/android-developer/answer/9898842), [Best practices for your store listing](https://support.google.com/googleplay/android-developer/answer/13393723).

**Required:**
- 2 to 8 phone screenshots; PNG or JPEG, "JPEG or 24-bit PNG (no alpha)"; up to 8 MB; each side 320 to 3,840 pixels; the long side at most 2.3 times the short side. For recommendation: at least four screenshots of at least 1080 pixels, 9:16 portrait at least 1080 x 1920.
- "Screenshots must demonstrate the actual in-app or in-game experience, focusing on the core features and content."
- No misleading metadata: "Don't misrepresent your app with graphic assets that don't accurately or clearly depict its functionality."
- "Do not include any content that reflects or suggests Google Play performance, ranking, accolades or awards, user testimonials, or price and promotional information. For example, do not use words like "Best," "#1," "Top," "New," "Discount," "Sale," or "Million Downloads.""

**Recommended (not enforced, followed here):**
- "Taglines should not take up more than 20% of the image."
- "Avoid overloading the screenshot with text in small font sizes or backgrounds that compete with the text."
- "Avoid adding any form of call-to-action, for example, "Download now," "Install now," "Play now," or "Try now.""
- "Avoid time-sensitive tagline or content that can become outdated quickly."
- Avoid "Device imagery (as this can become obsolete quickly or alienate some users)": the phone outline is therefore a plain rounded shape, no maker's model, no camera hole, no buttons.
- "Prioritize UI in the first three screenshots as much as possible."
- Pictures that contain text should exist for each language the listing has (English only today).
- The status bar: "Do not show service providers or notifications. The battery, WiFi, and cell service logos should be full." The app's screens show a fixed `9:30`, a full Wi-Fi and battery and no notification icon; the lock screen says `Airplane mode` in place of the emulator's carrier (a real company) and so has no cell logo. Picture 3 shows the app's own notification on purpose: it is the feature the picture is about (build 4's plain pictures showed the same and were approved).
- Tablet and Chromebook screenshots: "Exclude additional text that is not part of your core app experience." **The framed pictures are for the phone slot only**; where the tablet slots are filled, the plain captures of `screenshots/raw/` (9:16, 1080 x 1920) are the ones to use.

---

## 4. What We Do Not Take From the Post, and Why

| In the post | Not here, because |
| :-- | :-- |
| The last picture's headline "Your first pack is free" | Price and promotional words are not allowed in screenshots (Section 3). Eudae's last picture is about privacy. |
| "30s" taking up half the picture | Google recommends taglines within 20 % of the picture; and Eudae has measured no time that would be true on every phone. |
| A phone cut in two by the edge between two pictures | Each picture must stand alone when Google Play shows it by itself (P5). |
| Stickers and faces added round the phone | Eudae has no such artwork; only the app's own elements come out of the phone (P4, P7). |

---

## 5. The Design System of the Frames (Built in `tool/store_release/frames/`)

### A. Canvas, type and phone

The values below are those of `tool/store_release/frames/store_frames.dart` on 2026-12-15; when the code's measures change, this section follows them.

- **Canvas**: 1080 x 1920 pixels each. The eight pictures are drawn as one 8640 x 1920 strip so the thread joins up, then cut into pictures; the spare is drawn alone. Output: 24-bit PNG, no alpha.
- **Headline**: top left, 80 px from the left edge; first baseline 232 px from the top, second 136 px below it, the same in every picture. Two lines. Plain words: Inter, semibold (600), 92 px. Key word: Instrument Serif Italic, 124 px; a full stop after it stays in the plain font. Both fonts are under the SIL Open Font License and are kept in `tool/store_release/frames/fonts/` with their licences.
- **Phone**: a plain rounded outline (bezel 14 px, outer corner radius 64 px, on ink a faint cream rim), the capture scaled to 78 % (842 px wide), centred, top edge 470 px from the top, cut by the bottom edge of the picture below the app's bottom row. Tilt: 0, ±2 or ±2.5 degrees, alternating. A soft shadow under it.
- **Enlarged element**: the capture's own pixels inside a rectangle found by the screen-reader labels recorded with the capture (the union of the named elements plus a margin), or, where the screen has no label for it, a rectangle measured from the capture. Drawn straight, over its place on the phone, at about the capture's own size (0.82 to 1.04 of it, that is 1.05 to 1.33 times the phone's copy: as large as the neighbouring text allows), with rounded corners, a 2 px border and a shadow. It never comes within 24 px of the picture's edge or of the headline, nor of the screen's own words it is told to keep clear of (`keepClearOf`; picture 1 keeps 30 px from `SYNTHESIS` and `From scattered to sorted`, and from the word `Skip`, after the user found the enlarged example touching the text below it, 2026-12-15).
- **Thread**: one smooth wave, 8 px wide, with round nodes (radius 18) beside each edge between two pictures, behind the phones, crossing every edge at a slant.

### B. Colours (from the app's own palette, `lib/features/theme/app_colors.dart`)

| Token | Value | Use |
| :-- | :-- | :-- |
| gold | `#DDB45F`: the app's accent `#E5C98A` deepened, because the accent reads too pale beside the cream pictures at store size | background of the first and the last picture |
| ink | `#14110E` | background of the dark pictures; headline on gold and cream |
| cream | `#F5EDDF` | background of the light pictures; headline on ink |
| deep gold | `#A87A22` | key word on cream |

Key word colours: on gold, ink; on cream, deep gold; on ink, the app's accent `#E5C98A`. The thread: ink at 55 % on gold, deep gold on cream, the accent on ink.

---

## 6. The Current Set and Where Each Headline Comes From (1.0.0 Build 5; Headlines and the Eight Approved by the User on 2026-12-15)

| # | Background | Screen | Headline (*key word*) | Enlarged | True because |
| :-- | :-- | :-- | :-- | :-- | :-- |
| 1 | gold | the introduction's Synthesis step: three thoughts become one note | Thoughts in. / *Notes* out. | the three thoughts and the note written from them | Store text: "Eudae turns spoken thoughts into written notes." |
| 2 | cream | the introduction's last step | *Private* / by design. | `No account`, `On this phone`, `Works offline` | Store text: "PRIVATE BY DESIGN … no account, no analytics and no advertising." |
| 3 | ink | the lock screen with the app's notification, in a warm system colour | One tap. / Even *locked*. | the notification | Store text: "Start a recording from the notification (it works from the lock screen)"; the notification's microphone starts it. |
| 4 | cream | the folder panel, two folders inside `Work` | Sorted into / *folders*. | `Work`, `Clients`, `Projects` | Store text: "Each note is filed in one folder … and you can add your own folders." |
| 5 | cream | search for `cake`: a thought and the note | Find any / *thought*. | the two results | Store text: "Search finds any word across your thoughts and notes." |
| 6 | ink | the style chooser | Your note, / your *style*. | the three styles | The app offers `Organised`, `Journal entry`, `Original words`. |
| 7 | cream | the note opened, with the three thoughts it came from | Every word, / *kept*. | the three thoughts | The note lists the thoughts it came from, each in the words it was captured in; the app's introduction says "Your own words are never lost." (`introduction_content.dart`). |
| 8 | gold | a note's actions in Edit mode | You stay in / *control*. | folder, style, edit text, merge, delete, copy | Store text: "You can edit any note by hand"; the actions are on screen. |
| spare | cream | the three thoughts, two spoken and one typed | Talk or / *type*. | the typed thought `#02` | Store text: "You can also type a thought instead of speaking it." |

Google Play takes eight. Nine are made; the user chose the eight above and keeps the spare out (2026-12-15: "All the headings look good. and the selected 8 pictures are good and we'll keep them").

**Picture 3 is drawn from the lock screen with a warm system colour** (the user, 2026-12-15, after seeing both: "I like the alternative for "one tap even locked". we can swap the main one with that"). The capture is not recoloured (P7): the emulator is given a warm system colour (Material You seed `E5C98A`, the app's accent), as a phone with a warm wallpaper colour has, and Android itself draws the clock, the padlock and the notification's card warm; the date and `Airplane mode` stay white, as Android draws them. The lock screen in the emulator's own colours is kept as `alternatives/03_one_tap_even_locked_alternative.png`.

**Tried and not taken (2026-12-15)**: picture 1 as a horizontal sticker row (the three thoughts, the app's mark, the note, left to right, over the `Thoughts` screen and then above it). The user: "it's looking even worse. let's keep the original". At the picture's width the pieces had to shrink to 0.58 of the capture, below the phone's own copy (0.78), so the row read small and busy beside the phone's larger text. Picture 1 keeps the enlarged example over its own place, with clear space above the introduction's own words below it (the user: "space out the pop out sticker with the below text which starts with "From scattered to sorted"").

---

### Share Images for Messages (Not for the Store)

For invitations sent by message (WhatsApp, 2026-12-15), picture 1 is also made with a brand row on top, the store icon and the word `Eudae`, as large as the headline or larger, at 1:1 (1080 x 1080), 4:3 (1440 x 1080) and 9:16 (1080 x 1920), in the release's `preview/` folder. The same truth rules hold (P7). They are never uploaded to Google Play: there a brand row would only repeat the icon and name the store already shows beside the pictures.

---

## 7. Checklist for Every Set (Before It Goes in the Release Folder)

1. Every headline: two to four words, one key word, none of Google's forbidden words or a call to action, true of this build (Section 6 updated).
2. Each picture at full size: the headline is not crossed by the phone or the thread; the phone's screen is the capture (nothing drawn on it); the enlarged element is whole (no word cut by its edge), readable, and over its own place; nothing is cut by the edge between two pictures.
3. The set at 270 px wide, side by side: each headline readable; the first three tell the story; the colours are those of Section 6 (gold, cream, ink, cream, cream, ink, cream, gold for build 5: in search the first three are one of each); the thread leads from one picture to the next.
4. The format check of the tool says `ok` for every file.
5. The raw captures the frames were made from are kept next to them (`screenshots/raw/`), so anybody can see that the screen in each frame is the app as captured.

---

## 8. How to Know Whether It Worked

Play Console offers **store listing experiments**: a share of visitors sees other pictures, and the console reports which set brings more installs. Comparing the plain pictures of build 4's listing with the framed set would test the bet of Section 1 on Eudae's own visitors. Running one is the user's decision (it changes what the public sees); until then the effect is unknown.
