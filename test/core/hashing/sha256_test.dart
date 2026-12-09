import 'dart:convert';

import 'package:eudaemonia/core/hashing/sha256.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The test vectors of FIPS 180-4 (NIST's examples for SHA-256).
  test('the empty message', () {
    expect(sha256Hex(const []), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  });

  test('"abc"', () {
    expect(sha256Hex(ascii.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  });

  test('a message of 56 bytes, whose padding needs a second block', () {
    expect(
      sha256Hex(ascii.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
      '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    );
  });

  test('a message of 112 bytes', () {
    expect(
      sha256Hex(ascii.encode(
          'abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu')),
      'cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1',
    );
  });

  test('one million times "a"', () {
    expect(
      sha256Hex(List<int>.filled(1000000, 0x61)),
      'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0',
    );
  });

  test('messages of every length around the block size give distinct hashes of 64 hex characters', () {
    final seen = <String>{};
    for (var n = 0; n <= 130; n++) {
      final hash = sha256Hex(List<int>.generate(n, (i) => i & 0xff));
      expect(hash, matches(RegExp(r'^[0-9a-f]{64}$')), reason: 'length $n');
      expect(seen.add(hash), isTrue, reason: 'length $n');
    }
  });

  test('a value outside a byte is rejected', () {
    expect(() => sha256Hex([256]), throwsArgumentError);
    expect(() => sha256Hex([-1]), throwsArgumentError);
  });
}
