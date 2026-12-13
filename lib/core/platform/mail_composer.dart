import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands a mail draft to the phone's mail app: an address, a subject and, when the person typed
/// something in the app, that text as the body; the native side puts it first and adds a last line that
/// tells which build of the app it is. The app itself sends nothing: the person reads the draft in
/// their own mail app and sends it, or not.
abstract class MailComposer {
  /// False when no mail app took the draft. An empty [body] leaves the draft with room to write.
  Future<bool> compose({required String to, required String subject, String body = ''});
}

class MethodChannelMailComposer implements MailComposer {
  const MethodChannelMailComposer({this.channel = defaultChannel});

  /// Its own channel: the one of the web address opener is for web addresses only.
  static const MethodChannel defaultChannel = MethodChannel('org.hashilabs.eudaemonia/mail');

  final MethodChannel channel;

  @override
  Future<bool> compose({required String to, required String subject, String body = ''}) async {
    try {
      // An empty body is left out: the native side then writes the draft it always did.
      final arguments = {'to': to, 'subject': subject, if (body.isNotEmpty) 'body': body};
      return await channel.invokeMethod<bool>('compose', arguments) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final mailComposerProvider = Provider<MailComposer>((ref) => const MethodChannelMailComposer());
