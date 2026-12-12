import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/hints/application/hint_store.dart';
import 'package:eudaemonia/features/hints/domain/hint.dart';

/// Its own file: shared preferences are mocked once per test file and then stay, and this one is about
/// a file that never mocks them.
///
/// How the screen tests of the app see no hint: they build Capture and Synthesis on the app's own
/// stores and never set up shared preferences, so the dismissed hints cannot be read, and an
/// unreadable storage counts every hint as dismissed. Nothing about them has to know of hints.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('with no shared preferences to read at all, every hint counts as dismissed', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(dismissedHintsProvider).loaded, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final state = c.read(dismissedHintsProvider);
    expect(state.loaded, isTrue);
    expect(state.dismissed, Hint.values.toSet());
  });
}
