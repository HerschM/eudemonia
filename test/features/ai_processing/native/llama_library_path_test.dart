import 'package:eudaemonia/features/ai_processing/native/llama_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS opens the llama framework, every other platform libllama.so', () {
    expect(NativeLlamaBackend.libraryPathFor(isIOS: true), 'llama.framework/llama');
    expect(NativeLlamaBackend.libraryPathFor(isIOS: false), 'libllama.so');
  });

  test('the default library path is the one of the platform the tests run on', () {
    // The tests run on the host (not iOS), where the Android name is the default.
    expect(NativeLlamaBackend.defaultLibraryPath, 'libllama.so');
  });
}
