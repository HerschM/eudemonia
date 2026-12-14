import 'package:flutter/material.dart';
import 'package:eudaemonia/core/screen_names.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import 'package:eudaemonia/main.dart' show EudaemoniaApp;
import 'design_mocks_page.dart';
import 'preview_world.dart';

/// One thing the gallery can show: a whole app (a `MaterialApp`) running on the mock [world].
class PreviewEntry {
  final String id;
  final String label;

  /// The phone the app runs on; null for an entry that needs no app services (the design mocks).
  final PreviewWorldSpec? world;
  final WidgetBuilder app;

  const PreviewEntry({required this.id, required this.label, required this.app, this.world});
}

/// The entries of the gallery: first the screens that exist in the app, then, apart, the design
/// mocks of screens that are not built.
class PreviewEntries {
  PreviewEntries._();

  static const String appId = 'app';
  static const String synthesisRunId = 'synthesis_run';
  static const String firstLaunchId = 'first_launch';
  static const String hintsId = 'hints';
  // Not `feedback_card`: the gallery keys the app of an entry by its id, and the card has that key.
  static const String feedbackCardId = 'feedback_ask';
  static const String feedbackCardOnNotesId = 'feedback_ask_notes';
  static const String storeListingId = 'store_listing';
  static const String storeListingSecondNoteId = 'store_listing_second_note';
  static const String designMocksId = 'design_mocks';

  static String modelSetupId(int scenario) => 'model_setup_$scenario';

  /// The model setup screen while the app reads its instruction texts into the 4B (held at one moment).
  static const String modelReadingId = 'model_setup_reading';

  /// A screen of the app on its own, in the app's theme.
  static Widget _screenApp(Widget screen) => MaterialApp(
        title: 'Eudae',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        debugShowCheckedModeBanner: false,
        home: screen,
      );

  /// Screens that exist in `lib/`: the production widgets, on mock data.
  static List<PreviewEntry> get production => [
        // The app as `main.dart` starts it: the introduction decides, then the navigation shell with
        // Capture and Synthesis, and from there Settings, the search, the written-note sheet and the
        // pipeline sheet, each reached the way a user reaches it.
        PreviewEntry(
          id: appId,
          label: 'The app ($thoughtsScreenName, $notesScreenName, Settings)',
          world: PreviewWorldSpec.populated(),
          app: (_) => const EudaemoniaApp(),
        ),
        // A Synthesis run held at one moment, so that its step, its time and what runs usually take can
        // be looked at without waiting for a run (a run started with `Synthesize Now` in the entry
        // above goes through the steps in a few seconds).
        PreviewEntry(
          id: synthesisRunId,
          label: 'The app during a Synthesis run (frozen at Writing note 2 of 3)',
          world: PreviewWorldSpec.synthesisRun(),
          app: (_) => const EudaemoniaApp(),
        ),
        // The one-time hints (Round 8, decision 10) of a user who has just begun: each shows at its moment
        // and the next after it was dismissed; every other entry is the app of a user who has seen them.
        PreviewEntry(
          id: hintsId,
          label: 'Hints (a new user: each shows once, the next after it was dismissed)',
          world: PreviewWorldSpec.hints(),
          app: (_) => const EudaemoniaApp(),
        ),
        // The card that asks once for feedback (TASK-161): the app of a user with twenty-two thoughts who has seen
        // every hint and not answered it; `Send` hands a draft to a mail composer that opens nothing.
        PreviewEntry(
          id: feedbackCardId,
          label: 'Feedback card (after 20 thoughts)',
          world: PreviewWorldSpec.feedbackCard(),
          app: (_) => const EudaemoniaApp(),
        ),
        // The same card on the second screen (TASK-164, the user, 2026-12-14): the app of a user with thoughts and
        // notes, so it opens on Notes, where the card is at the top of the list.
        PreviewEntry(
          id: feedbackCardOnNotesId,
          label: 'Feedback card on Notes (after 20 thoughts)',
          world: PreviewWorldSpec.feedbackCard(onNotes: true),
          app: (_) => const EudaemoniaApp(),
        ),
        // The app of the store listing's pictures (the user, 2026-12-14): the introduction's example and nothing
        // else. `main_store_screenshots.dart` runs this entry with no strip above it, for the pictures themselves.
        storeListing,
        // The same with a second note, for the one picture of a note's actions: `Merge` needs another note.
        storeListingSecondNote,
        PreviewEntry(
          id: firstLaunchId,
          label: 'First launch (introduction, then an empty app)',
          world: PreviewWorldSpec.firstLaunch,
          app: (_) => const EudaemoniaApp(),
        ),
        for (final (i, scenario) in PreviewModelScenario.all.indexed)
          PreviewEntry(
            id: modelSetupId(i),
            label: 'On-device models: ${scenario.label}',
            world: PreviewWorldSpec.modelSetup(scenario),
            app: (_) => _screenApp(const ModelSetupScreen()),
          ),
        // The reading of the instruction texts that follows a writing model being set up (Round 8, answer
        // r8-07): its line on the card, held at one moment.
        PreviewEntry(
          id: modelReadingId,
          label: 'On-device models: reading the instructions (frozen)',
          world: PreviewWorldSpec.modelSetupReading(),
          app: (_) => _screenApp(const ModelSetupScreen()),
        ),
      ];

  /// The app the pictures of the store listing are taken from.
  static PreviewEntry get storeListing => PreviewEntry(
        id: storeListingId,
        label: 'Store listing pictures (the one example of the introduction)',
        world: PreviewWorldSpec.storeListingPictures(),
        app: (_) => const EudaemoniaApp(),
      );

  /// The same app with a second note beside the example, so that `Merge` shows.
  static PreviewEntry get storeListingSecondNote => PreviewEntry(
        id: storeListingSecondNoteId,
        label: 'Store listing pictures: with a second note (Merge shows)',
        world: PreviewWorldSpec.storeListingPictures(secondNote: true),
        app: (_) => const EudaemoniaApp(),
      );

  /// Screens of later stages: not in the app, so apart from the list above.
  static PreviewEntry get designMocks => PreviewEntry(
        id: designMocksId,
        label: 'Design mocks (not built)',
        app: (_) => _screenApp(const DesignMocksPage()),
      );

  static List<PreviewEntry> get all => [...production, designMocks];

  static PreviewEntry byId(String id) => all.firstWhere((e) => e.id == id);
}
