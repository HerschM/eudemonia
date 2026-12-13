import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/models/data/model_files_channel.dart';
import 'package:eudaemonia/features/models/domain/model_availability.dart';
import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import '../../previews/preview_fakes.dart';

/// The stand-ins the preview app runs on (owner, 2026-12-08: the production screens run on mock data
/// "with no stale hand-made copies of screens"). They must behave like the services they replace,
/// including the rule that a service with a lifecycle throws when used before it is set up.
void main() {
  group('PreviewNativeCaptureChannel', () {
    test('throws when used before its listeners are set, like the real channel', () async {
      final channel = PreviewNativeCaptureChannel();
      await expectLater(channel.getState(), throwsStateError);
      await expectLater(channel.start(), throwsStateError);
      await expectLater(channel.stop(), throwsStateError);
      await expectLater(channel.listPendingCaptures(), throwsStateError);
    });

    test('records on start, and a stop reports the saved recording', () async {
      final channel = PreviewNativeCaptureChannel();
      final states = <NativeCaptureState>[];
      final saved = <PendingCapture>[];
      channel.setListeners(onStateChanged: states.add, onCaptureSaved: saved.add);

      expect((await channel.getState()).isRecording, isFalse);
      final started = await channel.start();
      expect(started.isRecording, isTrue);
      expect(started.startedAtMs, isNotNull);
      expect((await channel.stop()).isRecording, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(saved.single.startedAtMs, started.startedAtMs);
      expect(await channel.listPendingCaptures(), isEmpty);
    });

    test('the widget and tile requests are answered as on a phone that allows them', () async {
      final channel = PreviewNativeCaptureChannel();
      expect(await channel.requestPinWidget(CaptureWidgetKind.both), isTrue);
      expect(await channel.requestAddTile(), TileAddResult.added);
    });
  });

  group('PreviewModelFilesChannel', () {
    final speech = ModelCatalogue.parakeetV2;
    ModelFileQuery query(ModelFileSpec f) => ModelFileQuery(relativePath: f.relativePath, sizeBytes: f.sizeBytes);

    test('reports the phone and the files it was given', () async {
      final channel = PreviewModelFilesChannel(
        totalRamMb: 5600,
        availability: {
          speech.id: ModelAvailability(ModelAvailabilityKind.ready, downloadedBytes: speech.totalBytes, totalBytes: speech.totalBytes),
        },
      );
      expect((await channel.getDeviceInfo()).totalRamMb, 5600);
      final statuses = await channel.status([for (final f in speech.files) query(f)]);
      expect(statuses.every((s) => s.state == ModelFileState.ready), isTrue);
      final other = await channel.status([query(ModelCatalogue.qwen3_4b.files.first)]);
      expect(other.single.state, ModelFileState.absent);
    });

    test('a download shows where it stood at the first reading and moves on at each later one, then is ready', () async {
      final file = speech.files.first;
      final channel = PreviewModelFilesChannel(totalRamMb: 7600);
      expect(
        await channel.download(
          relativePath: file.relativePath,
          urls: file.urls,
          sha256: file.sha256,
          sizeBytes: file.sizeBytes,
          title: speech.displayName,
          wifiOnly: true,
        ),
        isTrue,
      );
      final first = (await channel.status([query(file)])).single;
      expect(first.state, ModelFileState.running);
      expect(first.downloadedBytes, 0);
      final second = (await channel.status([query(file)])).single;
      expect(second.downloadedBytes, greaterThan(0));
      for (var i = 0; i < 60; i++) {
        await channel.status([query(file)]);
      }
      expect((await channel.status([query(file)])).single.state, ModelFileState.ready);
    });

    test('cancel and delete forget the file', () async {
      final file = speech.files.first;
      final channel = PreviewModelFilesChannel(totalRamMb: 7600);
      await channel.download(
        relativePath: file.relativePath,
        urls: file.urls,
        sha256: file.sha256,
        sizeBytes: file.sizeBytes,
        title: speech.displayName,
        wifiOnly: false,
      );
      await channel.cancel(file.relativePath);
      expect((await channel.status([query(file)])).single.state, ModelFileState.absent);
      await channel.delete(file.relativePath);
      expect((await channel.status([query(file)])).single.state, ModelFileState.absent);
    });
  });

  group('permissions', () {
    test('a denied microphone is granted by a request, as the system dialog would', () async {
      final gateway = PreviewPermissionGateway(microphone: PermissionStatus.denied, notification: PermissionStatus.denied);
      final service = PreviewBackgroundPermissionService(gateway);

      var status = await service.checkStatus();
      expect(status.isMicrophoneGranted, isFalse);
      expect(status.areNotificationsEnabled, isFalse);
      expect(status.needsNotificationAttention, isTrue);

      await service.requestMicrophone();
      await service.requestNotifications();
      status = await service.checkStatus();
      expect(status.isMicrophoneGranted, isTrue);
      expect(status.areNotificationsEnabled, isTrue);
      expect(status.needsNotificationAttention, isFalse);
    });

    test('the background switch is kept', () async {
      final service = PreviewBackgroundPermissionService(PreviewPermissionGateway());
      expect((await service.checkStatus()).keepCaptureReady, isTrue);
      await service.setKeepCaptureReady(false);
      expect((await service.checkStatus()).keepCaptureReady, isFalse);
    });
  });

  group('PreviewClock', () {
    test('a new thought is always dated after the newest mock thought, and after the one before it', () {
      final future = DateTime.now().add(const Duration(hours: 5));
      final clock = PreviewClock(newest: future);
      final first = clock.now();
      final second = clock.now();
      expect(first.isAfter(future), isTrue);
      expect(second.isAfter(first), isTrue);
    });

    test('with no mock thought it is the real time', () {
      final before = DateTime.now();
      final now = PreviewClock().now();
      expect(now.isBefore(before), isFalse);
      expect(now.difference(before).inSeconds, lessThan(5));
    });
  });

  group('PreviewMailComposer', () {
    test('is a MailComposer that reports a draft handed over and opens nothing', () async {
      const MailComposer composer = PreviewMailComposer();
      expect(await composer.compose(to: 'hello@hashilabs.org', subject: 'Eudae feedback'), isTrue);
      expect(await composer.compose(to: 'hello@hashilabs.org', subject: 'Eudae feedback', body: 'Typed words.'), isTrue);
    });
  });
}
