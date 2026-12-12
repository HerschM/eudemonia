import 'package:integration_test/integration_test_driver.dart';

/// Host-side driver of the upgrade check (TASK-148). The same as `test_driver/integration_test.dart`
/// except that it waits up to 8 hours for the test instead of the 20 minutes `integrationDriver` waits by
/// default: a Synthesis run of the 4B model on an emulator takes longer than that, and a driver that gives
/// up leaves the test running on the device with nobody to read its end.
///
///   flutter drive --driver=integration_test/support/upgrade_driver.dart \
///     --target=integration_test/FILE -d EMULATOR_ID --keep-app-running
///
/// Do NOT use `flutter test integration_test/... -d EMULATOR_ID`: it uninstalls the app and its data.
Future<void> main() => integrationDriver(timeout: const Duration(hours: 8));
