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

  /// Asks Android to add [tile] and always says what came of it: Android shows no dialog when the
  /// tile is already in Quick Settings, so without this the tap looks dead (user report 2026-12-04).
  Future<void> _addTile(BuildContext context, WidgetRef ref, CaptureTile tile, String name) async {
    final result = await ref.read(nativeCaptureChannelProvider).requestAddTile(tile);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tileAddMessage(result, name))));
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
                key: const Key('settings_add_tile_row'),
                leading: const Icon(Icons.dashboard_customize_outlined, color: AppColors.accentCapture),
                title: const Text('Add Record tile to Quick Settings',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: const Text(
                  'One swipe and one tap records a thought, also on the lock screen.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                onTap: () => _addTile(context, ref, CaptureTile.record, 'Record'),
              ),
              const Divider(color: AppColors.borderSubtle, height: 16),
              ListTile(
                key: const Key('settings_add_write_tile_row'),
                leading: const Icon(Icons.edit_outlined, color: AppColors.accentCapture),
                title: const Text('Add Write tile to Quick Settings',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                subtitle: const Text(
                  'One swipe and one tap opens a note to write.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                onTap: () => _addTile(context, ref, CaptureTile.write, 'Write'),
              ),
              const Divider(color: AppColors.borderSubtle, height: 16),
              permStatusAsync.when(
                data: (status) => SwitchListTile(
                  secondary: Icon(
                    status.isForegroundServiceRunning ? Icons.cloud_done : Icons.cloud_off,
                    color: status.isForegroundServiceRunning ? AppColors.accentCapture : AppColors.accentWarning,
                  ),
                  title: const Text('Keep capture ready in the background',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                  subtitle: const Text(
                      'Keeps the Record button on your lock screen and finishes transcription and notes while the app is closed.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  value: status.isForegroundServiceRunning,
                  onChanged: (enable) async {
                    if (enable) {
                      await permService.startForegroundService();
                    } else {
                      await permService.stopForegroundService();
                    }
                    ref.invalidate(backgroundPermissionStatusProvider);
                  },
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
