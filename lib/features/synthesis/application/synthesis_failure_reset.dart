import 'package:flutter/services.dart' show appBuildNumber;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eudaemonia/core/logger/app_logger.dart';
import 'package:eudaemonia/features/models/application/model_library_controller.dart';
import 'package:eudaemonia/features/synthesis/application/synthesis_retry.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';

/// Durable storage for the build number the failures were last cleared for.
abstract class SynthesisFailureResetStore {
  Future<String?> load();
  Future<void> save(String buildNumber);
}

class SharedPreferencesSynthesisFailureResetStore implements SynthesisFailureResetStore {
  static const _key = 'synthesis.failuresClearedForBuild';

  @override
  Future<String?> load() async => (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> save(String buildNumber) async =>
      (await SharedPreferences.getInstance()).setString(_key, buildNumber);
}

final synthesisFailureResetStoreProvider =
    Provider<SynthesisFailureResetStore>((ref) => SharedPreferencesSynthesisFailureResetStore());

/// Gives every thought Synthesis could not write one new try when something that decided the
/// failure has changed (Round 8, decision 2): a new build of the app (its instruction texts are
/// new) or another language model (it answers differently). The model is deterministic, so
/// without such a change a failed thought would fail the same way again; the user can also retry
/// by hand (see [SynthesisRetry]).
///
/// It only clears failures. It starts no run: the thoughts wait again and the usual triggers take
/// them.
class SynthesisFailureReset {
  final SynthesisRetry _retry;
  final SynthesisFailureResetStore _store;
  final SynthesisModelProfile? Function() _activeProfile;
  final String? _buildNumber;
  final AppLogger? _logger;

  /// The model file of the last language model seen; null before one was. A change through no
  /// model (it is being downloaded or deleted) is not a change of model.
  String? _lastModelFile;

  SynthesisFailureReset({
    required this._retry,
    required this._store,
    required this._activeProfile,
    this._buildNumber = appBuildNumber,
    this._logger,
  });

  /// Clears the failures once when the app's build number differs from the one stored. The very
  /// first run stores it and gives the waiting thoughts of an earlier build a fresh count of
  /// attempts (see [SynthesisRetry.forgetAttemptsOfWaiting]); a failed thought is not cleared then. Never throws; when the failures cannot be cleared the build is not
  /// stored, so the next start tries again.
  Future<void> start() async {
    _lastModelFile ??= _activeProfile()?.modelFileName;
    try {
      final build = _buildNumber ?? 'unnumbered';
      final stored = await _store.load();
      if (stored == build) return;
      if (stored != null) {
        final cleared = await _retry.retryAllFailed();
        _logger?.info('[Synthesis] New build $build (was $stored): $cleared failed thought(s) wait again.');
      } else {
        // No build stored: a new install, or one from a build before failures were stored (Google
        // Play's build 3 and earlier). Thoughts its runs gave up on get a fresh count, so this build's
        // first run writes them instead of marking them stopped.
        final fresh = await _retry.forgetAttemptsOfWaiting();
        if (fresh > 0) {
          _logger?.info('[Synthesis] First start of build $build: $fresh waiting thought(s) of an earlier build get a new try.');
        }
      }
      await _store.save(build);
    } catch (e) {
      _logger?.warning('[Synthesis] Could not check the failed thoughts against the build: $e');
    }
  }

  /// The chosen language model is now [profile] (null: none is ready). Clears the failures when it
  /// is another model than the last one seen. Never throws.
  Future<void> onModelChanged(SynthesisModelProfile? profile) async {
    if (profile == null) return;
    final previous = _lastModelFile;
    _lastModelFile = profile.modelFileName;
    if (previous == null || previous == profile.modelFileName) return;
    try {
      final cleared = await _retry.retryAllFailed();
      _logger?.info('[Synthesis] Language model changed to ${profile.modelFileName}: '
          '$cleared failed thought(s) wait again.');
    } catch (e) {
      _logger?.warning('[Synthesis] Could not clear the failed thoughts after a model change: $e');
    }
  }
}

/// Read once at start-up (`SynthesisFailureReset.start`); it listens to the chosen model from then on.
final synthesisFailureResetProvider = Provider<SynthesisFailureReset>((ref) {
  final reset = SynthesisFailureReset(
    retry: ref.watch(synthesisRetryProvider),
    store: ref.watch(synthesisFailureResetStoreProvider),
    activeProfile: () => ref.read(activeSynthesisProfileProvider),
    logger: ref.watch(appLoggerProvider),
  );
  // A container listener, not ref.listen: this provider is only read, and Riverpod pauses the
  // listeners of a provider nobody watches.
  final subscription = ref.container.listen(activeSynthesisProfileProvider, (_, profile) {
    reset.onModelChanged(profile);
  });
  ref.onDispose(subscription.close);
  return reset;
});
