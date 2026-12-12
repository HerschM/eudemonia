import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app is in the foreground: shown and in use (`AppLifecycleState.resumed`). A Dart
/// isolate that runs without the app on the screen, or before the first lifecycle message, is not.
///
/// The Synthesis engine is about twice as slow with the app in the background (2 threads), so what
/// a run knows about its own speed is kept apart by this (`SynthesisRunRecord.foreground`).
class AppForegroundNotifier extends Notifier<bool> with WidgetsBindingObserver {
  @override
  bool build() {
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    return binding.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    this.state = state == AppLifecycleState.resumed;
  }
}

final appForegroundProvider = NotifierProvider<AppForegroundNotifier, bool>(AppForegroundNotifier.new);
