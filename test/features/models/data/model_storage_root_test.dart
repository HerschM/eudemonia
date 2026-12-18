import 'package:eudaemonia/features/models/data/model_storage_root.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android: the external files folder itself, as before', () async {
    final path = await modelStorageRootPathFor(
      isIOS: false,
      externalFilesPath: () async => '/storage/emulated/0/Android/data/app/files',
      applicationSupportPath: () async => fail('not asked on Android'),
    );
    expect(path, '/storage/emulated/0/Android/data/app/files');
  });

  test('Android: no external files folder is no path', () async {
    final path = await modelStorageRootPathFor(
      isIOS: false,
      externalFilesPath: () async => null,
      applicationSupportPath: () async => fail('not asked on Android'),
    );
    expect(path, isNull);
  });

  test('iOS: the models folder under Application Support; the external folder is never asked for', () async {
    final path = await modelStorageRootPathFor(
      isIOS: true,
      externalFilesPath: () async => fail('throws on iOS, must not be asked'),
      applicationSupportPath: () async => '/var/mobile/Containers/Data/Application/X/Library/Application Support',
    );
    expect(path, '/var/mobile/Containers/Data/Application/X/Library/Application Support/models');
  });
}
