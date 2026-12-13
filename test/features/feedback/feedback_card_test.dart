import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_card.dart';
import 'package:eudaemonia/features/feedback/presentation/feedback_texts.dart';
import 'package:eudaemonia/features/hints/presentation/hint_bubble.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/settings/presentation/send_feedback_link.dart';
import 'package:eudaemonia/features/theme/app_theme.dart';
import '../../previews/preview_test_harness.dart' show loadPhoneFonts;
import 'feedback_test_support.dart';

class _RecordingComposer implements MailComposer {
  final List<({String to, String subject, String body})> calls = [];
  bool result = true;

  /// When set, the draft is only handed over once this completes.
  Completer<void>? hold;

  @override
  Future<bool> compose({required String to, required String subject, String body = ''}) async {
    calls.add((to: to, subject: subject, body: body));
    await hold?.future;
    return result;
  }
}

class _SilentLogger extends AppLogger {
  @override
  Future<void> warning(String message) async {}
}

/// The card the way a screen shows it: there while it has not been answered.
class _Host extends ConsumerWidget {
  const _Host();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answered = ref.watch(feedbackAskAnsweredProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [if (answered == false) const FeedbackCard()],
    );
  }
}

/// The card that asks for feedback (TASK-161, user decision 2026-12-13): its words, its field and two buttons,
/// `Send` handing the typed words to the phone's mail app and `Not now`.
void main() {
  setUpAll(loadPhoneFonts);

  late MemoryFeedbackAskStore store;
  late _RecordingComposer composer;

  Future<void> pump(WidgetTester tester, {double textScale = 1.0}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    store = MemoryFeedbackAskStore();
    composer = _RecordingComposer();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        feedbackAskStoreProvider.overrideWithValue(store),
        mailComposerProvider.overrideWithValue(composer),
        appLoggerProvider.overrideWithValue(_SilentLogger()),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: _Host()),
      ),
    ));
    await tester.pump();
  }

  bool? answered(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(_Host))).read(feedbackAskAnsweredProvider);

  Finder card() => find.byKey(const Key('feedback_card'));
  Finder field() => find.byKey(const Key('feedback_card_field'));
  Finder send() => find.byKey(const Key('feedback_card_send'));
  Finder notNow() => find.byKey(const Key('feedback_card_not_now'));

  group('what it shows', () {
    testWidgets('the words, a field and the two buttons, in a bubble of the hints', (tester) async {
      await pump(tester);
      expect(card(), findsOneWidget);
      expect(tester.widget(card()), isA<HintBubble>());
      expect(
        find.text('How is Eudae working for you? Tell us what to fix or add. Send opens your mail app with what you wrote.'),
        findsOneWidget,
      );
      expect(find.text('What should be better?'), findsOneWidget);
      expect(find.descendant(of: send(), matching: find.text('Send')), findsOneWidget);
      expect(find.descendant(of: notNow(), matching: find.text('Not now')), findsOneWidget);
      expect(find.descendant(of: card(), matching: find.byKey(const Key('feedback_card_field'))), findsOneWidget);
    });

    test('the name of the Send button in its words is a label, drawn stronger like the app\'s own', () {
      expect(HintText.parse(feedbackAskText).labels, ['Send']);
    });

    testWidgets('the field takes several lines and at most a thousand characters', (tester) async {
      await pump(tester);
      final textField = tester.widget<TextField>(field());
      expect(textField.maxLines, 4);
      expect(textField.minLines, 1);
      await tester.enterText(field(), 'x' * 1200);
      expect(tester.widget<TextField>(field()).controller!.text.length, 1000);
      expect(maxFeedbackLength, 1000);
    });

  });

  group('Send', () {
    testWidgets('opens the draft to the product address with the typed words as the body, and answers the card',
        (tester) async {
      await pump(tester);
      await tester.enterText(field(), 'The widget is slow to start.');
      await tester.tap(send());
      await tester.pump();

      expect(composer.calls, hasLength(1));
      expect(composer.calls.single.to, SendFeedbackLink.address);
      expect(composer.calls.single.subject, SendFeedbackLink.subject);
      expect(composer.calls.single.body, 'The widget is slow to start.');
      expect(answered(tester), isTrue);
      await tester.pump();
      expect(card(), findsNothing);
      expect(store.answered, isTrue);
      expect(store.saves, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hands over the words as typed, trimmed, lines and all', (tester) async {
      await pump(tester);
      await tester.enterText(field(), '  First line.\nSecond line, with "quotes" & more.\n  ');
      await tester.tap(send());
      await tester.pump();
      expect(composer.calls.single.body, 'First line.\nSecond line, with "quotes" & more.');
    });

    testWidgets('an empty field still opens the draft, with an empty body, and answers the card', (tester) async {
      await pump(tester);
      await tester.tap(send());
      await tester.pump();
      expect(composer.calls, hasLength(1));
      expect(composer.calls.single.body, '');
      expect(composer.calls.single.to, SendFeedbackLink.address);
      expect(answered(tester), isTrue);
    });

    testWidgets('a field of nothing but spaces opens the draft with an empty body', (tester) async {
      await pump(tester);
      await tester.enterText(field(), '   \n  ');
      await tester.tap(send());
      await tester.pump();
      expect(composer.calls.single.body, '');
    });

    testWidgets('waits for the mail app to take the draft before the card is answered', (tester) async {
      await pump(tester);
      composer.hold = Completer<void>();
      await tester.enterText(field(), 'Words.');
      await tester.tap(send());
      await tester.pump();
      expect(composer.calls, hasLength(1));
      expect(answered(tester), isFalse);
      expect(card(), findsOneWidget);
      composer.hold!.complete();
      await tester.pump();
      expect(answered(tester), isTrue);
    });

    testWidgets('when no mail app takes the draft, says so, leaves the card, the typed words and the answer alone',
        (tester) async {
      await pump(tester);
      composer.result = false;
      await tester.enterText(field(), 'The words I typed.');
      await tester.tap(send());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(SendFeedbackLink.couldNotOpenText), findsOneWidget);
      expect(find.text('No mail app found. Write to hello@hashilabs.org'), findsOneWidget);
      expect(answered(tester), isFalse);
      expect(store.saves, 0);
      expect(card(), findsOneWidget);
      expect(tester.widget<TextField>(field()).controller!.text, 'The words I typed.');
    });

    testWidgets('after a failed draft the person can send again, and then it is answered', (tester) async {
      await pump(tester);
      composer.result = false;
      await tester.enterText(field(), 'Still the same words.');
      await tester.tap(send());
      await tester.pump();
      expect(answered(tester), isFalse);

      composer.result = true;
      await tester.tap(send());
      await tester.pump();
      expect(composer.calls, hasLength(2));
      expect(composer.calls.last.body, 'Still the same words.');
      expect(answered(tester), isTrue);
    });
  });

  group('Not now', () {
    testWidgets('answers the card without opening a draft', (tester) async {
      await pump(tester);
      await tester.enterText(field(), 'Words that are not sent.');
      await tester.tap(notNow());
      await tester.pump();
      expect(composer.calls, isEmpty);
      expect(answered(tester), isTrue);
      await tester.pump();
      expect(card(), findsNothing);
      expect(store.answered, isTrue);
      expect(store.saves, 1);
    });
  });

  group('a tap on the card itself', () {
    testWidgets('does nothing: it is not dismissed, answered or sent', (tester) async {
      await pump(tester);
      await tester.tap(find.text(HintText.parse(feedbackAskText).plain));
      await tester.pump();
      expect(card(), findsOneWidget);
      expect(answered(tester), isFalse);
      expect(composer.calls, isEmpty);
      expect(store.saves, 0);
    });

    testWidgets('has no tap of its own on the bubble', (tester) async {
      await pump(tester);
      expect(tester.widget<HintBubble>(card()).onDismiss, isNull);
    });
  });

  group('at 360 dp', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('a long typed text and a long word overflow nothing, at text scale $scale', (tester) async {
        await pump(tester, textScale: scale);
        await tester.enterText(field(), '${'a long sentence of feedback ' * 25}\n${'w' * 400}');
        await tester.pump();
        expect(tester.takeException(), isNull);
        final box = tester.getRect(card());
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(360));
        expect(tester.getRect(send()).right, lessThanOrEqualTo(box.right));
        expect(tester.getRect(notNow()).right, lessThanOrEqualTo(box.right));
        // The field stops growing at four lines and scrolls inside itself.
        expect(tester.getSize(field()).height, lessThan(4 * 13 * 1.6 * scale + 30));
      });
    }
  });
}
