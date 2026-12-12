import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/core/platform/mail_composer.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Small link in Settings, above the privacy policy, that opens the phone's mail app with a draft
/// to the product's contact address (Round 8, decision 15). The draft is empty except for a last
/// line that names the build; the app sends nothing itself. When no mail app opens, the address is
/// shown so the person can still write.
class SendFeedbackLink extends ConsumerWidget {
  const SendFeedbackLink({super.key});

  /// The published contact address of the product.
  static const address = 'hello@hashilabs.org';
  static const subject = 'Eudae feedback';
  static const couldNotOpenText = 'No mail app found. Write to $address';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: TextButton(
        key: const Key('settings_send_feedback_link'),
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final opened = await ref.read(mailComposerProvider).compose(to: address, subject: subject);
          if (!opened) messenger.showSnackBar(const SnackBar(content: Text(couldNotOpenText)));
        },
        child: const Text('Send feedback', style: TextStyle(fontSize: 12.5)),
      ),
    );
  }
}
