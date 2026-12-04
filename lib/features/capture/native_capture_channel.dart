import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether native code is recording, and since when (epoch milliseconds).
class NativeCaptureState {
  final bool isRecording;
  final int? startedAtMs;

  /// The longest a recording may run before native stops and saves it; `null` when not reported.
  final int? maxDurationMs;

  const NativeCaptureState({required this.isRecording, this.startedAtMs, this.maxDurationMs});

  static const NativeCaptureState idle = NativeCaptureState(isRecording: false);

  factory NativeCaptureState.fromMap(Object? map) {
    if (map is! Map) return idle;
    final recording = map['isRecording'] == true;
    final startedAt = map['startedAtMs'];
    final maxDuration = map['maxDurationMs'];
    return NativeCaptureState(
      isRecording: recording,
      startedAtMs: recording && startedAt is num ? startedAt.toInt() : null,
      maxDurationMs: maxDuration is num ? maxDuration.toInt() : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NativeCaptureState &&
      other.isRecording == isRecording &&
      other.startedAtMs == startedAtMs &&
      other.maxDurationMs == maxDurationMs;

  @override
  int get hashCode => Object.hash(isRecording, startedAtMs, maxDurationMs);

  @override
  String toString() => 'NativeCaptureState(isRecording: $isRecording, startedAtMs: $startedAtMs, '
      'maxDurationMs: $maxDurationMs)';
}

/// A finished recording that native code has committed to its inbox.
class PendingCapture {
  final String path;
  final int startedAtMs;

  const PendingCapture({required this.path, required this.startedAtMs});

  /// Returns `null` for a malformed entry so one bad row cannot hide the others.
  static PendingCapture? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'];
    final startedAt = raw['startedAtMs'];
    if (path is! String || path.isEmpty || startedAt is! num) return null;
    return PendingCapture(path: path, startedAtMs: startedAt.toInt());
  }
}

/// What Android answered to a request to add the Record tile to Quick Settings. The names are what native sends.
/// [notAdded] is a refusal in the dialog; [blocked] is Android answering "not added" without a
/// dialog, which it does after a few refusals (user report 2026-12-04).
enum TileAddResult { added, alreadyAdded, notAdded, blocked, unavailable }

/// The home-screen widgets the app offers: the microphone alone, the pen alone, or both. The names
/// are what the channel sends.
enum CaptureWidgetKind { record, write, both }

typedef NativeStateListener = void Function(NativeCaptureState state);
typedef NativeCaptureSavedListener = void Function(PendingCapture capture);
typedef NativeWrittenNoteListener = void Function();

/// Typed wrapper over the `org.hashilabs.eudaemonia/capture` channel. Native code owns the microphone and
/// is the single source of truth for "is recording"; Dart only issues commands and listens.
///
/// A missing platform implementation (tests, non-Android hosts) behaves as idle / nothing
/// pending, never as an error, so callers need no platform guards.
class NativeCaptureChannel {
  static const MethodChannel _defaultChannel = MethodChannel('org.hashilabs.eudaemonia/capture');

  final MethodChannel _channel;

  NativeStateListener? _onStateChanged;
  NativeCaptureSavedListener? _onCaptureSaved;
  NativeWrittenNoteListener? _onWrittenNoteSaved;

  NativeCaptureChannel({MethodChannel? channel}) : _channel = channel ?? _defaultChannel;

  /// Starts delivering native capture events. Replaces any previous capture listeners.
  void setListeners({
    required NativeStateListener onStateChanged,
    required NativeCaptureSavedListener onCaptureSaved,
  }) {
    _onStateChanged = onStateChanged;
    _onCaptureSaved = onCaptureSaved;
    _updateHandler();
  }

  /// Stops delivering native capture events; the written-note listener is kept.
  void clearListeners() {
    _onStateChanged = null;
    _onCaptureSaved = null;
    _updateHandler();
  }

  /// Told each time the native compose window (the notification's or the widget's pen) has put a
  /// note in the written-note inbox. The event carries nothing: the inbox itself is the record.
  /// Replaces any previous listener; `null` removes it.
  void setWrittenNoteListener(NativeWrittenNoteListener? onWrittenNoteSaved) {
    _onWrittenNoteSaved = onWrittenNoteSaved;
    _updateHandler();
  }

  void _updateHandler() {
    final listening = _onStateChanged != null || _onCaptureSaved != null || _onWrittenNoteSaved != null;
    _channel.setMethodCallHandler(listening ? _handleNativeCall : null);
  }

  Future<Object?> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onStateChanged':
        _onStateChanged?.call(NativeCaptureState.fromMap(call.arguments));
      case 'onCaptureSaved':
        final capture = PendingCapture.tryParse(call.arguments);
        if (capture != null) _onCaptureSaved?.call(capture);
      case 'onWrittenNoteSaved':
        _onWrittenNoteSaved?.call();
    }
    return null;
  }

  Future<NativeCaptureState> getState() => _stateCall('getState');

  /// The returned state has `isRecording == false` when native could not start (for example
  /// while the microphone permission is still being requested).
  Future<NativeCaptureState> start() => _stateCall('start');

  Future<NativeCaptureState> stop() => _stateCall('stop');

  /// Finished recordings waiting in the native inbox, oldest first.
  Future<List<PendingCapture>> listPendingCaptures() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('listPendingCaptures');
      return [
        for (final entry in raw ?? const <Object?>[])
          ?PendingCapture.tryParse(entry),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Asks the launcher to pin the chosen home-screen widget; `false` when pinning is unsupported.
  Future<bool> requestPinWidget(CaptureWidgetKind kind) async {
    try {
      return await _channel.invokeMethod<bool>('requestPinWidget', {'kind': kind.name}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Offers to add the Record tile to Quick Settings and says what the system answered. Android
  /// shows no dialog when the tile is already there; it only reports [TileAddResult.alreadyAdded].
  /// Anything unexpected (before Android 13, no native side, an error) is [TileAddResult.unavailable].
  Future<TileAddResult> requestAddTile() async {
    try {
      final answer = await _channel.invokeMethod<String>('requestAddTile');
      return TileAddResult.values.asNameMap()[answer] ?? TileAddResult.unavailable;
    } on MissingPluginException {
      return TileAddResult.unavailable;
    } on PlatformException {
      return TileAddResult.unavailable;
    }
  }

  Future<NativeCaptureState> _stateCall(String method) async {
    try {
      return NativeCaptureState.fromMap(await _channel.invokeMethod<Object?>(method));
    } on MissingPluginException {
      return NativeCaptureState.idle;
    } on PlatformException {
      return NativeCaptureState.idle;
    }
  }
}

final nativeCaptureChannelProvider = Provider<NativeCaptureChannel>((ref) {
  return NativeCaptureChannel();
});
