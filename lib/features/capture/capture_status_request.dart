import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';

/// A request to show the Capture view under one status, such as `Failed` (Round 8, decision 2: the
/// `View` of the message that ends a manual run which left thoughts unwritten): set from outside the
/// screen, consumed (and cleared) by the Capture screen, which also resets its Show choice so that
/// every thought of the status is listed. The shell switches to the Capture tab while one is pending.
class CaptureStatusRequestNotifier extends Notifier<CaptureStatusFilter?> {
  @override
  CaptureStatusFilter? build() => null;

  void request(CaptureStatusFilter status) => state = status;

  void clear() => state = null;
}

final captureStatusRequestProvider =
    NotifierProvider<CaptureStatusRequestNotifier, CaptureStatusFilter?>(CaptureStatusRequestNotifier.new);
