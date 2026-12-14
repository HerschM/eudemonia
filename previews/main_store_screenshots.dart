import 'package:flutter/material.dart';
import 'package:eudaemonia/features/settings/model_credits.dart';
import 'preview_entries.dart';
import 'preview_gallery.dart';

/// Launcher for the pictures of the store listing: one `store listing` entry of the sandbox (the production
/// screens of `lib/` on the introduction's one example) as the whole screen, with no gallery strip above it,
/// so that a screenshot of the emulator is the app and nothing else. The procedure that builds this, opens
/// each screen and takes the pictures is the skill `eudaemonia-store-release`
/// (`tool/store_release/capture_store_screenshots.py`). Emulator only, never the phone that holds the real
/// notes (the build has the app's id and replaces the installed app):
///
///     flutter build apk --release -t previews/main_store_screenshots.dart --target-platform android-arm64 \
///         --android-project-arg=localDebugSigning=true
///
/// The entry is chosen when the app is built, so that nothing on screen switches it:
/// `--dart-define=STORE_PICTURES_ENTRY=store_listing_second_note` builds the app with a second note, for the
/// one picture of a note's actions.
const String storePicturesEntryId = String.fromEnvironment('STORE_PICTURES_ENTRY', defaultValue: PreviewEntries.storeListingId);

void main() {
  // As `main.dart` does: the licence page of Settings lists the model credits.
  registerModelCredits();
  runApp(PreviewEntryHost(entry: PreviewEntries.byId(storePicturesEntryId)));
}
