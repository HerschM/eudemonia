import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/settings/android_backup_settings.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'settings_card.dart';

/// Whether this phone's Google backup includes the notes and settings: one switch
/// (`android_backup_switch`) and a line saying what the current choice means (`android_backup_help`).
class AndroidBackupSection extends ConsumerWidget {
  const AndroidBackupSection({super.key});

  static const offText = 'Off. Your notes are not included in this phone\'s Google backup. '
      'Copying this phone directly to a new phone still brings them along.';
  static const onText = 'On. Your notes and settings are included in this phone\'s Google backup, if backup is '
      'switched on in Android and the phone has a screen lock, so the backup is encrypted. Recordings and '
      'model files are not included; recordings only move when you copy this phone directly to a new phone.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(androidBackupEnabledProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SettingsSectionHeader('BACKUP'),
        SettingsCard(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: SwitchListTile(
            key: const Key('android_backup_switch'),
            title: const Text(
              'Google backup',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            subtitle: Text(
              enabled ? onText : offText,
              key: const Key('android_backup_help'),
              style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
            ),
            value: enabled,
            onChanged: ref.read(androidBackupEnabledProvider.notifier).set,
          ),
        ),
      ],
    );
  }
}
