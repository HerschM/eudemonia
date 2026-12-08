import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The payment engine is plugged into the app from outside: capture and the model runtimes must never
/// know it exists, Google Play stays behind one feature, and the layers of the engine keep their
/// direction. These tests read the import lines of the sources, so they fail the moment someone wires
/// a shortcut.

final _importPattern = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''', multiLine: true);

/// Every file under [directory] (relative to the project root) with the imports it contains, each
/// resolved to a project-relative path (`lib/features/...`) or left as the package URI it is.
Map<String, List<String>> _importsUnder(String directory) {
  final root = Directory(directory);
  expect(root.existsSync(), isTrue, reason: '$directory must exist, or the check below proves nothing');
  final files = root.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList();
  expect(files, isNotEmpty, reason: '$directory has no Dart files, or the check below proves nothing');

  final result = <String, List<String>>{};
  for (final file in files) {
    final path = file.path.replaceAll(r'\', '/');
    result[path] = [
      for (final match in _importPattern.allMatches(file.readAsStringSync())) _resolve(path, match.group(1)!),
    ];
  }
  return result;
}

String _resolve(String fromFile, String uri) {
  const own = 'package:eudaemonia/';
  if (uri.startsWith(own)) return 'lib/${uri.substring(own.length)}';
  if (uri.contains(':')) return uri; // another package or dart:
  return Uri.parse(fromFile).resolve(uri).path;
}

void _expectNoImport({
  required String from,
  required List<String> forbiddenPrefixes,
  List<String> allowed = const [],
}) {
  final violations = <String>[];
  _importsUnder(from).forEach((file, imports) {
    for (final import in imports) {
      final forbidden = forbiddenPrefixes.any(import.startsWith);
      if (forbidden && !allowed.contains(import)) violations.add('$file imports $import');
    }
  });
  expect(violations, isEmpty, reason: violations.join('\n'));
}

void main() {
  const paymentFeatures = [
    'lib/features/billing/',
    'lib/features/entitlement/',
    'lib/features/allowance/',
    'lib/features/access/',
  ];

  group('capture and the model runtimes know nothing of payment', () {
    for (final feature in ['capture', 'ai_processing']) {
      test('nothing under lib/features/$feature imports billing, entitlement, allowance or access', () {
        _expectNoImport(from: 'lib/features/$feature', forbiddenPrefixes: paymentFeatures);
      });
    }
  });

  test('billing (Google Play only) imports nothing from synthesis', () {
    _expectNoImport(from: 'lib/features/billing', forbiddenPrefixes: ['lib/features/synthesis/']);
  });

  test('entitlement imports nothing from billing/data and no Flutter UI', () {
    _expectNoImport(
      from: 'lib/features/entitlement',
      forbiddenPrefixes: [
        'lib/features/billing/data/',
        'package:flutter/',
        'package:flutter_riverpod/',
      ],
    );
  });

  test('allowance knows nothing of Google Play or of what the user has paid for', () {
    _expectNoImport(
      from: 'lib/features/allowance',
      forbiddenPrefixes: ['lib/features/billing/', 'lib/features/entitlement/', 'lib/features/synthesis/'],
    );
  });

  test('the pure clock knows nothing of any feature', () {
    _expectNoImport(from: 'lib/core/time', forbiddenPrefixes: ['lib/features/']);
  });

  test('the scan itself catches a violation (resolves relative and package imports alike)', () {
    expect(_resolve('lib/features/capture/a.dart', '../billing/x.dart'), 'lib/features/billing/x.dart');
    expect(_resolve('lib/features/capture/ui/a.dart', '../../entitlement/y.dart'), 'lib/features/entitlement/y.dart');
    expect(_resolve('lib/features/capture/a.dart', 'package:eudaemonia/features/access/z.dart'), 'lib/features/access/z.dart');
    expect(_resolve('lib/features/capture/a.dart', 'package:flutter/material.dart'), 'package:flutter/material.dart');
    expect(_importPattern.firstMatch("import '../billing/x.dart';")!.group(1), '../billing/x.dart');
    expect(_importPattern.firstMatch('export "package:eudaemonia/features/access/z.dart";')!.group(1),
        'package:eudaemonia/features/access/z.dart');
  });
}
