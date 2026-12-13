import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/feedback/application/feedback_ask_store.dart';

class _SilentLogger extends AppLogger {
  @override
  Future<void> warning(String message) async {}
}

/// Its own file: shared preferences are mocked once per test file and then stay, and this one is about a file
/// that never mocks them.
///
/// How the screen tests of the app see no card that asks for feedback: they build Capture on the app's own
/// stores and never set up shared preferences, so the answer cannot be read, and an unreadable storage counts
/// the card as answered. Nothing about them has to know of it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('with no shared preferences to read at all, the card counts as answered', () async {
    final c = ProviderContainer(overrides: [appLoggerProvider.overrideWithValue(_SilentLogger())]);
    addTearDown(c.dispose);
    expect(c.read(feedbackAskAnsweredProvider), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(c.read(feedbackAskAnsweredProvider), isTrue);
  });
}
