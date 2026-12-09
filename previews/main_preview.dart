import 'package:flutter/material.dart';
import 'package:eudaemonia/features/settings/model_credits.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import 'preview_gallery.dart';

/// Standalone launcher of the UI/UX sandbox. The screens it shows are the production screens of
/// `lib/` running on mock data and in-memory stand-ins for every service, so it starts no model, no
/// microphone and no database. Run it on the Mac (the project has no web platform, so not in
/// Chrome) or on an Android emulator, never on the phone that holds the real notes (a debug
/// install over the app replaces it):
///
///     flutter run -t previews/main_preview.dart -d macos
void main() {
  // As `main.dart` does: the licence page of Settings lists the model credits.
  registerModelCredits();
  runApp(const EudaemoniaPreviewApp());
}

class EudaemoniaPreviewApp extends StatelessWidget {
  const EudaemoniaPreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Eudae previews',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const PreviewGallery(),
    );
  }
}
