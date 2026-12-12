import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/features/capture/presentation/capture_screen.dart';
import 'package:eudaemonia/features/home/presentation/main_navigation_shell.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/models/presentation/model_setup_screen.dart';
import 'package:eudaemonia/features/synthesis/application/folder_settings.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import '../../previews/preview_entries.dart';
import '../../previews/preview_stores.dart';
import '../../previews/synthesis_preview_data.dart';
import 'preview_test_harness.dart';

/// The other entries of the previews: Settings (reached from the shell), the model setup, the first
/// launch, and the design mocks of screens that are not built, on a 360 dp phone.
///
/// Owner, 2026-12-08, after opening the previews: "The UI is all mix and match of old and new UI.
/// Wouldn't it be just a copy paste from the production pages to the preview pages to get the UX
/// updated to the latest UX we already have? Do that so that it's easy and better to view." The mock
/// Settings page, the mock model setup page with its scenario chips and the mock introduction with its
/// toggle are gone; their assertions were re-pointed at the production screens that replaced them.
void main() {
  setUpAll(loadPhoneFonts);

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('settings_gear_button')));
    await settle(tester, const Duration(milliseconds: 700));
  }

  Future<void> expandSection(WidgetTester tester, String headerKey) async {
    final header = find.byKey(Key(headerKey));
    await tester.scrollUntilVisible(header, 200, scrollable: find.byType(Scrollable).first);
    await settle(tester, const Duration(milliseconds: 300));
    await tester.tap(header);
    await settle(tester, const Duration(milliseconds: 500));
  }

  group('Settings, the production screen reached with the gear', () {
    testWidgets('runs in the production order: folders first with both levels, then the rest, nothing of the old mock',
        (tester) async {
      await pumpPreview(tester, size: const Size(360, 4200));
      await openSettings(tester);

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Settings & Diagnostics'), findsNothing);
      expect(find.byKey(const Key('settings_back_button')), findsOneWidget);

      double top(Finder finder) {
        expect(finder, findsOneWidget);
        return tester.getTopLeft(finder).dy;
      }

      final order = [
        top(find.text('FOLDERS')),
        top(find.text('AUTOMATIC SYNTHESIS')),
        top(find.text('ON-DEVICE MODELS')),
        top(find.text('CAPTURE')),
        top(find.text('PHONE MEMORY AND TEMPERATURE')),
        top(find.text('PERMISSIONS')),
        top(find.byKey(const Key('settings_introduction_link'))),
        top(find.byKey(const Key('settings_send_feedback_link'))), // Round 8, decision 15
        top(find.byKey(const Key('settings_privacy_policy_link'))),
        top(find.byKey(const Key('settings_licences_link'))),
      ];
      expect(order, orderedEquals([...order]..sort()));
      expect(order.toSet().length, order.length);

      // Folders come first, each with its description, the two inside Work under it.
      expect(find.byKey(const Key('settings_folder_list')), findsOneWidget);
      for (final folder in SynthesisPreviewData.folders) {
        expect(find.byKey(Key('settings_folder_row_${folder.name}')), findsOneWidget, reason: folder.name);
      }
      expect(find.textContaining('how the speaker feels'), findsOneWidget);
      expect(find.byKey(const Key('synthesis_note_threshold_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('synthesis_inactivity_minutes_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('synthesize_buffer_now_button')), findsOneWidget);
      expect(find.text('2 thoughts ready for Synthesis'), findsOneWidget);

      // Nothing the product no longer has.
      expect(find.text('Accessibility Interceptor'), findsNothing);
      expect(find.textContaining('Battery'), findsNothing);
      expect(find.text('CALENDAR SYNCHRONIZATION'), findsNothing);
      expect(find.text('AUDIO CAPTURE STORAGE'), findsNothing);
      expect(find.textContaining('DIAGNOSTIC LOGGING'), findsNothing);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Send feedback hands the draft to a stand-in: no mail app, no failure text, nothing real touched',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpPreview(tester, size: const Size(360, 4200));
      await openSettings(tester);

      await tester.tap(find.byKey(const Key('settings_send_feedback_link')));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.text('No mail app found. Write to hello@hashilabs.org'), findsNothing);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('phone memory and permissions open, with the preview phone\'s readings; a granted phone needs no attention',
        (tester) async {
      await pumpPreview(tester, size: const Size(360, 1400));
      await openSettings(tester);

      expect(find.byKey(const Key('evict_models_button')), findsNothing);
      expect(find.text('Needs attention'), findsNothing);
      await expandSection(tester, 'settings_memory_header');
      await tester.scrollUntilVisible(find.byKey(const Key('evict_models_button')), 200, scrollable: find.byType(Scrollable).first);
      await settle(tester, const Duration(milliseconds: 300));
      expect(find.text('Free model memory now'), findsOneWidget);
      expect(find.byKey(const Key('thermal_headroom_value')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('thermal_headroom_value'))).data, '84% (Nominal)');
      // No fabricated memory figures: the readings are the preview phone's.
      expect(find.textContaining('1.58 GB'), findsNothing);
      await expandSection(tester, 'settings_permissions_header');
      expect(find.text('Microphone'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the models rows open the production model setup, and the back button returns to Settings', (tester) async {
      await pumpPreview(tester, size: const Size(360, 1800));
      await openSettings(tester);

      await tester.scrollUntilVisible(find.byKey(const Key('settings_speech_model_row')), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(const Key('settings_speech_model_row')));
      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byType(ModelSetupScreen), findsOneWidget);
      expect(find.text('On-device models'), findsOneWidget);
      // The speech model and the 4B writing model are downloaded and in use on the preview phone.
      expect(find.text('In use'), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('model_setup_back_button')));
      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byType(ModelSetupScreen), findsNothing);
      expect(find.byKey(const Key('settings_back_button')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('Show introduction replays the production introduction, then Settings is back', (tester) async {
      await pumpPreview(tester, size: const Size(360, 4200));
      await openSettings(tester);

      await tester.tap(find.byKey(const Key('settings_introduction_link')));
      await settle(tester, const Duration(milliseconds: 900));
      expect(find.byKey(const Key('introduction_begin')), findsOneWidget);
      await tester.tap(find.byKey(const Key('introduction_skip')));
      await settle(tester, const Duration(milliseconds: 900));
      expect(find.byKey(const Key('introduction_begin')), findsNothing);
      expect(find.byKey(const Key('settings_back_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('the gear opens Settings and its back button returns to the shell', (tester) async {
      await pumpPreview(tester, size: const Size(360, 1800));
      await openSettings(tester);
      expect(find.byKey(const Key('settings_folder_list')), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_back_button')));
      await settle(tester, const Duration(milliseconds: 700));
      expect(find.byKey(const Key('settings_folder_list')), findsNothing);
      expect(find.byKey(const Key('settings_gear_button')), findsOneWidget);
      expect(find.byType(MainNavigationShell), findsOneWidget);
      await leavePreview(tester);
    });
  });

  group('On-device models entries (FR16), the production ModelSetupScreen on a phone in each state', () {
    Future<void> openScenario(WidgetTester tester, int scenario, {Duration settleTime = const Duration(milliseconds: 900)}) =>
        pumpPreview(tester, entry: PreviewEntries.modelSetupId(scenario), size: const Size(360, 1800), settleTime: settleTime);

    testWidgets('every scenario renders with zero overflows', (tester) async {
      for (var i = 0; i < 5; i++) {
        await openScenario(tester, i);
        expect(find.byType(ModelSetupScreen), findsOneWidget, reason: 'scenario $i');
        expect(find.text('On-device models'), findsOneWidget, reason: 'scenario $i');
        expect(tester.takeException(), isNull, reason: 'scenario $i');
        await leavePreview(tester);
      }
    });

    testWidgets('nothing downloaded offers Download for all three models, with no Testing tag', (tester) async {
      await openScenario(tester, 0);
      // User decision 2026-11-28: "let's have parakeet v2 itself as default STT for now. and let's remove the option of
      // parakeet v3 since we've not tested the european languages model writing cleanup." Was: four models.
      expect(find.text('Download'), findsNWidgets(3));
      expect(find.text('Testing'), findsNothing);
      await leavePreview(tester);
    });

    testWidgets('speech downloading shows 312 MB of 661 MB, then moves on with the downloads the phone makes', (tester) async {
      await openScenario(tester, 1, settleTime: const Duration(milliseconds: 500));
      // User decision 2026-11-28 (v3 removed; v2 is 661 MB): was '312 MB of 671 MB'.
      expect(find.text('312 MB of 661 MB'), findsOneWidget);

      await settle(tester, const Duration(seconds: 3));
      expect(find.text('312 MB of 661 MB'), findsNothing, reason: 'the download moves on while the screen is open');
      expect(find.byKey(Key('model_progress_label_${ModelCatalogue.parakeetV2.id}')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('4B ready and in use', (tester) async {
      await openScenario(tester, 2);
      // The ready speech model (the only one downloaded) and the 4B are each in use.
      expect(find.text('In use'), findsNWidgets(2));
      expect(find.byKey(const Key('model_download_qwen3-1.7b')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('a phone too small for the 4B greys it out but still offers the 1.7B', (tester) async {
      await openScenario(tester, 3);
      expect(find.text('Needs a phone with 8 GB of memory. This phone has 6 GB.'), findsOneWidget);
      expect(find.byKey(const Key('model_download_qwen3-4b')), findsNothing);
      expect(find.byKey(const Key('model_download_qwen3-1.7b')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('no model fits shows the honest message', (tester) async {
      await openScenario(tester, 4);
      expect(find.byKey(const Key('model_no_fit_message')), findsOneWidget);
      await leavePreview(tester);
    });

    testWidgets('the production buttons work on the preview phone: a download starts, can be cancelled and is then offered again',
        (tester) async {
      await openScenario(tester, 0);
      await tester.tap(find.byKey(const Key('model_download_qwen3-4b')));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.byKey(const Key('model_progress_qwen3-4b')), findsOneWidget);
      await tester.tap(find.byKey(const Key('model_cancel_qwen3-4b')));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.byKey(const Key('model_download_qwen3-4b')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  group('First launch (TASK-131): the introduction, then the empty app', () {
    testWidgets('the production introduction opens first and finishing it opens the empty shell and the model setup', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.firstLaunchId, size: const Size(360, 640));
      expect(find.text('Begin'), findsOneWidget);
      expect(find.byType(MainNavigationShell), findsNothing, reason: 'building the shell would start the capture service');

      await tester.tap(find.byKey(const Key('introduction_begin')));
      await settle(tester, const Duration(milliseconds: 900));
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const Key('introduction_next')));
        await settle(tester, const Duration(milliseconds: 900));
      }
      expect(find.text('Set up Eudae'), findsOneWidget);
      await tester.tap(find.byKey(const Key('introduction_finish')));
      await settle(tester, const Duration(milliseconds: 1500));

      // As on a fresh install: the model setup is offered once, over the empty app.
      expect(find.byType(ModelSetupScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('model_setup_back_button')));
      await settle(tester, const Duration(milliseconds: 900));
      expect(find.byType(MainNavigationShell), findsOneWidget);
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(find.textContaining('No thoughts yet.'), findsOneWidget);
      expect(find.byKey(const Key('capture_speech_model_banner')), findsOneWidget);
      expect(find.byKey(const Key('capture_readiness_banner')), findsOneWidget);
      expect(find.text('Microphone access is needed to capture thoughts.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  // Round 8, decision 9: the first launch runs the production introduction, which no longer asks the
  // optional line about what the person does (a later task asks it in a hint). The two tests that
  // typed the line there are replaced by these.
  group('First launch: the introduction no longer asks what the person does', () {
    Future<void> goToLastStep(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('introduction_begin')));
      await settle(tester, const Duration(milliseconds: 900));
      for (var i = 1; i < 5; i++) {
        await tester.tap(find.byKey(const Key('introduction_next')));
        await settle(tester, const Duration(milliseconds: 900));
      }
    }

    testWidgets('the Synthesis step and the last step show no text field', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.firstLaunchId, size: const Size(360, 640));
      await tester.tap(find.byKey(const Key('introduction_begin')));
      await settle(tester, const Duration(milliseconds: 900));
      for (var i = 1; i < 4; i++) {
        await tester.tap(find.byKey(const Key('introduction_next')));
        await settle(tester, const Duration(milliseconds: 900));
      }
      expect(find.byType(TextField), findsNothing, reason: 'the Synthesis step');
      expect(find.text('What do you do? (optional)'), findsNothing);
      await tester.tap(find.byKey(const Key('introduction_next')));
      await settle(tester, const Duration(milliseconds: 900));
      expect(find.byKey(const Key('introduction_finish')), findsOneWidget);
      expect(find.byType(TextField), findsNothing, reason: 'the last step');
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('finishing leaves the preview\'s own folders as they are and touches nothing real', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpPreview(tester, entry: PreviewEntries.firstLaunchId, size: const Size(360, 640));
      await goToLastStep(tester);
      await tester.tap(find.byKey(const Key('introduction_finish')));
      await settle(tester, const Duration(milliseconds: 1500));

      final container = ProviderScope.containerOf(tester.element(find.byType(ModelSetupScreen)));
      expect(container.read(folderStoreProvider), isA<PreviewFolderStore>(),
          reason: 'the in-memory stand-in, not shared preferences');
      for (final name in ['Work', 'Personal', 'Journal']) {
        expect(container.read(foldersProvider).firstWhere((f) => f.name == name).description,
            defaultFolders.firstWhere((f) => f.name == name).description, reason: name);
      }
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });

  group('Design mocks (not built)', () {
    testWidgets('are one separate entry, labelled as not built, with the Insights and the Action mock', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.designMocksId);

      expect(find.text('Design mocks (not built)'), findsWidgets);
      expect(find.byKey(const Key('design_mocks_notice')), findsOneWidget);
      expect(find.byType(MainNavigationShell), findsNothing);
      await leavePreview(tester);
    });

    testWidgets('Insights renders its sub-views and the coherence breath trigger', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.designMocksId);

      // Sub-view chips
      expect(find.text('Emotion Map'), findsOneWidget);
      expect(find.text('Topic Density'), findsOneWidget);
      expect(find.text('Recurrent Loops'), findsOneWidget);
      expect(find.textContaining('WEEKLY EMOTIONAL VALENCE'), findsOneWidget);
      expect(find.text('2-Minute Coherence Breath'), findsOneWidget);

      await tester.tap(find.text('Topic Density'));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.textContaining('TOPIC COGNITIVE DENSITY'), findsOneWidget);

      await tester.tap(find.text('Recurrent Loops'));
      await settle(tester, const Duration(milliseconds: 500));
      expect(find.textContaining('RECURRENT THOUGHT PATTERNS'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });

    testWidgets('Action renders commitments and calendar time blocks', (tester) async {
      await pumpPreview(tester, entry: PreviewEntries.designMocksId);

      await tester.tap(find.text('Action'));
      await settle(tester, const Duration(milliseconds: 600));
      expect(find.textContaining('Device Calendar: Connected'), findsOneWidget);
      expect(find.textContaining('Verify capture widget on locked phone'), findsOneWidget);
      expect(find.text('⚡ High Urgency'), findsOneWidget);
      expect(find.textContaining('SCHEDULE TIME-BLOCKS'), findsOneWidget);
      expect(find.textContaining('Push to Calendar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leavePreview(tester);
    });
  });
}
