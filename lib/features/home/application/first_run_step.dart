import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/introduction/application/introduction_settings.dart';
import 'package:eudaemonia/features/models/application/model_settings.dart';

/// What the app opens on.
enum FirstRunStep {
  /// The stored settings are still being read; nothing is shown yet.
  undecided,

  /// A fresh install: the introduction comes first.
  introduction,

  /// The normal app.
  app,
}

/// Decides between the introduction and the app. An install that was already offered the model setup
/// (an update from an earlier version) never gets the introduction by itself; Settings can replay it.
final firstRunStepProvider = Provider<FirstRunStep>((ref) {
  final introduction = ref.watch(introductionSettingsProvider);
  final models = ref.watch(modelSettingsProvider);
  if (!introduction.loaded || !models.loaded) return FirstRunStep.undecided;
  if (!introduction.seen && !models.setupShown) return FirstRunStep.introduction;
  return FirstRunStep.app;
});
