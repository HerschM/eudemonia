import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';

/// How many thoughts had waited for the app when this start of it began (Round 8, answers r8-03 and r8-06):
/// what native code counted, the moment the engine attached, of the recordings and written notes that no
/// engine had taken and of what the app had last said it would still process. Above 0 means the app was
/// closed while thoughts waited, which is when the hint `Hint.appWasClosed` is due. One number for the
/// session; 0 when native code cannot say (no channel, or a failing one). Override it in tests and in the
/// preview.
final waitedWithoutAppProvider = FutureProvider<int>((ref) async {
  try {
    return await ref.read(nativeCaptureChannelProvider).waitedWithoutApp();
  } catch (_) {
    return 0;
  }
});
