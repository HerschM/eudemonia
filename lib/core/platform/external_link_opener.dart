import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hands a web address to the phone's browser. The app itself makes no request to the address.
abstract class ExternalLinkOpener {
  /// False when no browser took the address.
  Future<bool> open(Uri address);
}

class MethodChannelExternalLinkOpener implements ExternalLinkOpener {
  const MethodChannelExternalLinkOpener({this.channel = defaultChannel});

  static const MethodChannel defaultChannel = MethodChannel('org.hashilabs.eudaemonia/external_links');

  final MethodChannel channel;

  @override
  Future<bool> open(Uri address) async {
    try {
      return await channel.invokeMethod<bool>('open', {'url': address.toString()}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final externalLinkOpenerProvider = Provider<ExternalLinkOpener>((ref) => const MethodChannelExternalLinkOpener());
