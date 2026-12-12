import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/native_capture_channel.dart';
import 'package:eudaemonia/features/settings/background_permission_service.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/pulse_dots_loader.dart';
import 'keep_recordings_row.dart';
import 'settings_card.dart';
import 'tile_add_message.dart';
import 'widget_chooser_sheet.dart';

/// Ways to start a capture without opening the app: the home-screen widget and the background
/// keep-alive that keeps the lock-screen Record button ready, and how long original recordings are kept.
class CaptureSection extends ConsumerWidget {
  const CaptureSection({super.key});

  Future<void> _chooseCaptureWidget(BuildContext context, WidgetRef ref) async {
    final channel = ref.read(nativeCaptureChannelProvider);
    final kind = await showModalBottomSheet<CaptureWidgetKind>(
      context: context,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppColors.modalRadius)),
      ),
      builder: (sheetContext) => WidgetChooserSheet(
        key: const Key('add_widget_sheet'),
        onChosen: (kind) => Navigator.pop(sheetContext, kind),
      ),
    );
    if (kind == null) return;
    final pinned = await channel.requestPinWidget(kind);
    if (pinned || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Long-press your home screen, choose Widgets, then Eudae.'),
      ),
    );
  }

  /// Asks Android to add the Record tile and always says what came of it: Android shows no dialog
  /// when the tile is already there, and none after a few refusals, so without this the tap looks
  /// dead (user report 2026-12-04).
  Future<void> _addRecordTile(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(nativeCaptureChannelProvider).requestAddTile();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tileAddMessage(result))));
  }

  /// The switch is the user's stored choice. Turning it on also sends the user to Android's page for
  /// the Record notification when Android is blocking it, because the app cannot unblock it itself
  /// (user report 2026-12-04); a missing permission is asked for by the start.
  Future<void> _setKeepReady(
    WidgetRef ref,
    BackgroundPermissionService permService,
    BackgroundPermissionStatus status,
    bool on,
  ) async {
    await permService.setKeepCaptureReady(on);
    if (on && status.areNotificationsEnabled && status.notificationBlock != CaptureNotificationBlock.none) {
      await permService.openCaptureNotificationSettings();
    }
    ref.invalidate(backgroundPermissionStatusProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permStatusAsync = ref.watch(backgroundPermissionStatusProvider);
    final permService = ref.watch(backgroundPermissionServiceProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SettingsSectionHeader('CAPTURE'),
        SettingsCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              ListTile(
                key: const Key('settings_add_widget_row'),
                leading: const Icon(Icons.widgets_outlined, color: AppColors.accentCapture),
                title: const Text('Add a widget to the home screen',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: const Text(
                  'Record, Write, or both together.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                onTap: () => _chooseCaptureWidget(context, ref),
              ),
              const Divider(color: AppColors.borderSubtle, height: 16),
              ListTile(
                key: const Key('settings_tiles_row'),
                leading: const Icon(Icons.dashboard_customize_outlined, color: AppColors.accentCapture),
                title: const Text('Add Record tile to Quick Settings',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: const Text(
                  'One swipe and one tap records a thought, also on the lock screen.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                onTap: () => _addRecordTile(context, ref),
              ),
              const Divider(color: AppColors.borderSubtle, height: 16),
              permStatusAsync.when(
                data: (status) => _KeepReadySwitch(
                  status: status,
                  onChanged: (on) => _setKeepReady(ref, permService, status, on),
                ),
                loading: () => const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(child: PulseDotsLoader()),
                ),
                error: (err, _) => ListTile(
                  title: const Text('Error loading permission status'),
                  subtitle: Text(err.toString()),
                ),
              ),
              const Divider(color: AppColors.borderSubtle, height: 16),
              const KeepRecordingsRow(),
            ],
          ),
        ),
      ],
    );
  }
}

/// `Keep capture ready in the background`: shown on while the Record button is in the notification
/// shade, off by the user's choice, or off because Android hides it (the choice is on but cannot take
/// effect until the user allows the notification).
class _KeepReadySwitch extends StatelessWidget {
  final BackgroundPermissionStatus status;
  final ValueChanged<bool> onChanged;

  const _KeepReadySwitch({required this.status, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    final String subtitle;
    if (status.isRecordButtonShown) {
      icon = Icons.cloud_done;
      color = AppColors.accentCapture;
      subtitle =
          'Instant capture from your notifications and lock screen. Your notes are finished in the background while Eudae stays in your recent apps. Uses very little battery while idle, under 1% a day. Android lists Eudae as an active app while this is on.';
    } else if (!status.keepCaptureReady) {
      icon = Icons.cloud_off;
      color = AppColors.textSecondary;
      subtitle =
          'Off. No background activity, which saves that bit of battery. No Record button in your notifications or on the lock screen, and notes are only processed while the app is open. The app and the widgets still record; the Quick Settings tile needs this on.';
    } else {
      icon = Icons.notifications_off;
      color = AppColors.accentWarning;
      subtitle = "Android is hiding the Record notification. Turn this on to open Android's settings and allow it.";
    }
    return SwitchListTile(
      key: const Key('settings_keep_ready_switch'),
      secondary: Icon(icon, color: color),
      title: const Text('Keep capture ready in the background',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
      // Justified (user 2026-12-04): these are full sentences and read as a block.
      subtitle: Text(
        subtitle,
        textAlign: TextAlign.justify,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      value: status.isRecordButtonShown,
      onChanged: onChanged,
    );
  }
}
