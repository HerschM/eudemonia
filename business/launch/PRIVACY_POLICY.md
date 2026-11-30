# Eudae — Privacy Policy Text for the Public Web Page (Play Console Privacy Policy URL, In-App Link)

Draft v0.3, 2026-12-01. **Not published. The founder reviews and approves before it goes on any website. Not legal advice; no lawyer has read it.**

This file replaces section (b) of [`PLAY_SUBMISSION_TEXTS.md`](PLAY_SUBMISSION_TEXTS.md). Facts come from [`BUILD_FACTS_PERMISSIONS_AND_SERVICES.md`](BUILD_FACTS_PERMISSIONS_AND_SERVICES.md) (2026-11-26), from the app bundle the founder uploaded on 2026-11-30, and from engineering's answers of 2026-12-01 relayed by the founder (Section 1). The business workstream has not read the code.

---

## 1. Facts Behind the Policy: What Engineering Confirmed on 2026-12-01 and What Is Still Open

| # | Point | Status | Effect on the policy |
| :-- | :-- | :-- | :-- |
| 1 | **Android backup** | Confirmed by engineering with test backups on an emulator: the app has a "Google backup" switch in Settings, off by default. Off: Android receives nothing. On (and the backup can be encrypted): exactly the notes database and the settings file; never recordings, models or logs. Android's direct phone-to-phone copy carries notes and recordings whatever the switch says. **Not tested**: Google's real backup service, a real phone-to-phone transfer, and whether Google keeps an earlier copy after the switch is turned off (the policy assumes it does). | Section "Backup and moving to a new phone". The policy makes **no promise about encryption**, because on Android 9 to 11 the build does not yet guarantee it. |
| 2 | **No analytics, crash reporting or advertising** | Confirmed by engineering. The only host the app contacts is huggingface.co. | As written. |
| 3 | **`com.android.vending.CHECK_LICENSE`** shown by Play Console | Not in the bundle engineering built. Probably added by Google Play's automatic protection (Play Console → App integrity); engineering found no source that names this permission, so the cause is probable, not certain. **Open: the founder checks App integrity.** | One cautious sentence is included under "Internet use". If automatic protection is turned off and the permission disappears, that sentence can be deleted. |
| 4 | **Contact address** `hello@hashilabs.org` | Confirmed by the founder. | As written. |
| 5 | **Company** Hashi Labs Private Limited, India; no registered address shown | Confirmed by the founder. | As written. |
| 6 | **Purchases** | Confirmed by engineering: no billing in this build. | Must be updated when the paywall build ships (planned for about mid-December). |
| 7 | **Minimum age** | Nothing in the build relates to age. | "Meant for adults" must match the target audience answer in Play Console (18 and over). |

---

## 2. Policy Text to Publish (Everything Between the Two Lines)

---

# Eudae Privacy Policy

Last updated: 1 December 2026

Eudae is an Android app made by Hashi Labs Private Limited, India ("we"). This policy explains what the app does with your information.

The short version: your recordings, transcripts and notes stay on your phone unless you yourself choose to back them up or move them. We do not collect them, and we cannot see them.

## What we collect

Nothing. The app has no account and no sign-in. It does not send your recordings, transcripts, typed thoughts or notes to us. It contains no analytics, no crash-reporting service and no advertising. We do not collect your name, email address, location, contacts or any device identifier.

## What is stored on your phone

The app stores the following in its own private storage on your phone:

- Audio recordings you make.
- Text transcripts of those recordings.
- Thoughts you type.
- Notes the app writes from your thoughts, and your settings.

Speech-to-text and the language model that writes your notes both run on your phone.

## Backup and moving to a new phone

The app copies nothing to any cloud service unless you choose it. Settings has a "Google backup" switch, which is off until you turn it on. While it is on, Android includes your notes and settings, and never your recordings, in your phone's backup in your own Google account. We cannot see that backup.

If you move to a new phone using Android's direct phone-to-phone copy, your notes and recordings travel to the new phone with it.

## Deleting your data

You can delete thoughts and notes in the app. Removing the app removes all of its data from your phone. A backup copy you chose to make stays in your Google account until you delete it there.

## Permissions the app uses

- **Microphone**: to record the thoughts you choose to record. The app records only after you tap Record, and it shows a notification the whole time a recording is in progress. It never listens in the background.
- **Notifications**: to show a persistent notification with a Record button, so you can start a recording quickly, including from the lock screen.
- **Internet**: only for the uses described below.

## Internet use

The app downloads two kinds of model file, each only when you tap to start the download: a speech model of about 640 MB, needed for transcription, and a language model of about 1 to 2.5 GB, needed for Synthesis. These files are the same for everyone and contain none of your information.

The files are downloaded over an encrypted connection from Hugging Face (huggingface.co), a third-party file host. Like any download, the host can see that a device requested the file, including the network (IP) address of the connection, and handles that under its own privacy policy. The app sends nothing else to it.

Google Play, which installs and updates the app, may also check that the app was installed from Google Play. That check is carried out by Google under Google's privacy policy and includes none of your recordings or notes.

## Purchases

Eudae is free during early access and has no purchases. If a paid feature is added later, the purchase will be handled by Google Play: Google processes the payment and tells the app whether the purchase is valid. We will not receive your payment details. This policy will be updated before that happens.

## Sharing

We do not sell, rent or share your data, because we do not have it.

## Children

Eudae is meant for adults. It is not directed at children, and we do not knowingly collect data from them.

## Changes to this policy

If this policy changes, we will change the date at the top. If a future version of the app collects any data, we will say so here and in the app before it does.

## Contact

Hashi Labs Private Limited
hello@hashilabs.org

---

## 3. What This Policy Does Not Cover

- **The website itself.** If hashilabs.org later adds an email form, analytics or cookies, the website needs its own short notice. The page brief given to the website agent asks for none of these.
- **Data-protection law.** Obligations under India's Digital Personal Data Protection Act, the GDPR or other laws have not been checked. The policy relies on the fact that the developer holds no personal data.
- **Play's requirement of a link inside the app.** Play's page says the policy must be linked "within your app". Recommended form: the app links to the public page, so that only one copy of the text exists. The founder decides and engineering carries it out.
- **The Data safety form.** The suggested answers in `PLAY_SUBMISSION_TEXTS.md` section (c) were written before the backup switch was known. Whether an opt-in backup to the user's own Google account counts as "collected" under Google's definition must be read on Google's page when that form is filled.
