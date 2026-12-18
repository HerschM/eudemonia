import 'package:eudaemonia/features/ai_processing/native/llama_backend.dart';
import 'package:eudaemonia/features/ai_processing/native/llama_bindings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('iOS opens the llama framework, every other platform libllama.so', () {
    expect(NativeLlamaBackend.libraryPathFor(isIOS: true), 'llama.framework/llama');
    expect(NativeLlamaBackend.libraryPathFor(isIOS: false), 'libllama.so');
  });

  test('iOS maps the model file, every other platform reads it with direct I/O', () {
    expect(NativeLlamaBackend.loadModeFor(isIOS: true), llama_load_mode.LLAMA_LOAD_MODE_MMAP);
    expect(NativeLlamaBackend.loadModeFor(isIOS: false), llama_load_mode.LLAMA_LOAD_MODE_DIRECT_IO);
    // The tests run on the host (not iOS): Android's mode is the default there.
    expect(NativeLlamaBackend.defaultLoadMode, llama_load_mode.LLAMA_LOAD_MODE_DIRECT_IO);
  });

  test('the default library path is the one of the platform the tests run on', () {
    // The tests run on the host (not iOS), where the Android name is the default.
    expect(NativeLlamaBackend.defaultLibraryPath, 'libllama.so');
  });
}
