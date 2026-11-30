import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/platform/external_link_opener.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Small link at the foot of Settings that opens the privacy policy in the phone's browser. The text
/// lives on the website, so a change to the policy needs no new version of the app.
class PrivacyPolicyLink extends ConsumerWidget {
  const PrivacyPolicyLink({super.key});

  static final address = Uri.parse('https://hashilabs.org/eudae/privacy');
  static const couldNotOpenText = 'No browser could open the page. The policy is at hashilabs.org/eudae/privacy';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: TextButton(
        key: const Key('settings_privacy_policy_link'),
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final opened = await ref.read(externalLinkOpenerProvider).open(address);
          if (!opened) messenger.showSnackBar(const SnackBar(content: Text(couldNotOpenText)));
        },
        child: const Text('Privacy policy', style: TextStyle(fontSize: 12.5)),
      ),
    );
  }
}
