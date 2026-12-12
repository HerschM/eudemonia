import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands a mail draft to the phone's mail app: an address and a subject; the native side adds a last
/// line that tells which build of the app it is. The app itself sends nothing: the person reads the
/// draft in their own mail app and sends it, or not.
abstract class MailComposer {
  /// False when no mail app took the draft.
  Future<bool> compose({required String to, required String subject});
}

class MethodChannelMailComposer implements MailComposer {
  const MethodChannelMailComposer({this.channel = defaultChannel});

  /// Its own channel: the one of the web address opener is for web addresses only.
  static const MethodChannel defaultChannel = MethodChannel('org.hashilabs.eudaemonia/mail');

  final MethodChannel channel;

  @override
  Future<bool> compose({required String to, required String subject}) async {
    try {
      return await channel.invokeMethod<bool>('compose', {'to': to, 'subject': subject}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final mailComposerProvider = Provider<MailComposer>((ref) => const MethodChannelMailComposer());
