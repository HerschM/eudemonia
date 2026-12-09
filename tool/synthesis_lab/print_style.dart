// ignore_for_file: avoid_print
// Prints a note style's system text and request as JSON, for the fast lab (tool/synthesis_lab/fastlab/w_style.py).
// Usage: dart run tool/synthesis_lab/print_style.dart <style id>
import 'dart:convert';

import 'package:eudaemonia/features/synthesis/domain/note_style.dart';

void main(List<String> args) {
  final style = noteStyleById(args.first);
  print(jsonEncode({
    'id': style.id,
    'system': style.systemPromptFor(longThought: false),
    'longSystem': style.systemPromptFor(longThought: true),
    'request': style.request,
  }));
}
