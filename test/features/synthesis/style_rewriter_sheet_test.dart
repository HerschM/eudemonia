import 'package:eudaemonia/features/synthesis/domain/note_style.dart';
import 'package:eudaemonia/features/synthesis/presentation/style_rewriter_sheet.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<StylePreset>> open(WidgetTester tester, {String selected = 'organised', VoidCallback? onWriteAgain}) async {
    final chosen = <StylePreset>[];
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => StyleRewriterModal.show(
              context,
              sequenceLabel: '#S-01',
              selectedPresetId: selected,
              onSelectPreset: chosen.add,
              onWriteAgain: onWriteAgain,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return chosen;
  }

  // User decision 2026-12-07 (styles): "yes the styles you mentioned at launch are fine. we can hide
  // the rest of them". This test listed all seven styles; the sheet lists the offered ones. User decision
  // 2026-12-09 (`style-actionable`, "then let's skip it"): 'Actionable next steps' leaves the sheet; this
  // asserted ['organised', 'journal', 'actionable'].
  testWidgets('lists exactly the offered styles with their labels and descriptions', (tester) async {
    await open(tester);
    expect(tester.takeException(), isNull);
    expect(StylePreset.defaultPresets.map((p) => p.id), ['organised', 'journal']);
    expect(StylePreset.defaultPresets.map((p) => p.id), offeredNoteStyles.map((s) => s.id));
    for (final s in offeredNoteStyles) {
      await tester.scrollUntilVisible(find.text(s.label), 50, scrollable: find.byType(Scrollable).last);
      expect(find.text(s.label), findsOneWidget);
      expect(find.text(s.description), findsOneWidget);
    }
    for (final s in noteStyles.where((s) => !offeredNoteStyleIds.contains(s.id))) {
      expect(find.text(s.label), findsNothing, reason: '${s.id} is hidden');
      expect(find.text(s.description), findsNothing, reason: '${s.id} is hidden');
    }
    expect(find.text('Active'), findsOneWidget, reason: 'only the current style is marked');
  });

  testWidgets('a note on a hidden style shows it as an extra row, marked active, after the offered styles', (tester) async {
    await open(tester, selected: 'professional');
    expect(tester.takeException(), isNull);
    final scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Professional'), 50, scrollable: scrollable);
    expect(find.text('Professional'), findsOneWidget);
    expect(find.text(noteStyleById('professional').description), findsOneWidget);
    final row = find.ancestor(of: find.text('Professional'), matching: find.byType(InkWell));
    expect(find.descendant(of: row, matching: find.text('Active')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.byIcon(Icons.check)), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    // User decision 2026-12-09 (`style-actionable`): the last offered row is 'Journal entry' (it was 'Actionable next steps').
    expect(tester.getTopLeft(find.text('Professional')).dy, greaterThan(tester.getTopLeft(find.text('Journal entry')).dy));
    // The other hidden styles are still not listed ('Actionable next steps' is one of them since 2026-12-09).
    for (final label in ['Short summary', 'Key points', 'Casual note', 'Actionable next steps']) {
      expect(find.text(label), findsNothing, reason: label);
    }
    await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50, scrollable: scrollable);
    expect(tester.getTopLeft(find.byKey(const Key('style_original_words'))).dy,
        greaterThan(tester.getTopLeft(find.text('Professional')).dy), reason: 'Original words stays the last row');
  });

  // User decision 2026-12-09 (`style-actionable`): a note already on the style keeps it, as the extra row.
  testWidgets('a note on Actionable next steps shows it as an extra row, marked active, after the offered styles', (tester) async {
    final chosen = await open(tester, selected: 'actionable');
    expect(tester.takeException(), isNull);
    final scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Actionable next steps'), 50, scrollable: scrollable);
    expect(find.text('Actionable next steps'), findsOneWidget);
    expect(find.text(noteStyleById('actionable').description), findsOneWidget);
    final row = find.ancestor(of: find.text('Actionable next steps'), matching: find.byType(InkWell));
    expect(find.descendant(of: row, matching: find.text('Active')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.byIcon(Icons.check)), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Actionable next steps')).dy,
        greaterThan(tester.getTopLeft(find.text('Journal entry')).dy));
    await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50, scrollable: scrollable);
    expect(tester.getTopLeft(find.byKey(const Key('style_original_words'))).dy,
        greaterThan(tester.getTopLeft(find.text('Actionable next steps')).dy), reason: 'Original words stays the last row');

    // Choosing it returns the style that was already set.
    await tester.scrollUntilVisible(find.text('Actionable next steps'), -50, scrollable: scrollable);
    await tester.ensureVisible(find.text('Actionable next steps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actionable next steps'));
    await tester.pumpAndSettle();
    expect(chosen.single.id, 'actionable');
  });

  testWidgets('choosing the extra row returns the hidden style that was already set', (tester) async {
    final chosen = await open(tester, selected: 'bullets');
    await tester.scrollUntilVisible(find.text('Key points'), 50, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('Key points'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Key points'));
    await tester.pumpAndSettle();
    expect(chosen.single.id, 'bullets');
  });

  testWidgets('marks the session\'s current style', (tester) async {
    await open(tester, selected: 'journal');
    expect(find.text('Active'), findsOneWidget);
    final row = find.ancestor(of: find.text('Journal entry'), matching: find.byType(InkWell));
    expect(find.descendant(of: row, matching: find.byIcon(Icons.check)), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Active')), findsOneWidget);
  });

  testWidgets('returns the chosen style and closes', (tester) async {
    final chosen = await open(tester);
    // User decision 2026-12-09 (`style-actionable`): this chose 'Actionable next steps', which leaves the
    // sheet; it chooses 'Journal entry'.
    await tester.scrollUntilVisible(find.text('Journal entry'), 50, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('Journal entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Journal entry'));
    await tester.pumpAndSettle();
    expect(chosen.single.id, 'journal');
    expect(chosen.single.name, 'Journal entry');
    expect(find.text('Journal entry'), findsNothing);
  });

  testWidgets('an unknown or old style id marks nothing', (tester) async {
    await open(tester, selected: 'concise-old');
    expect(find.text('Active'), findsNothing);
  });

  group('the selected style is neutral, not violet (TASK-093, user review 2026-11-27)', () {
    /// Every colour the sheet draws with: icons, text, box fills and borders.
    Set<Color> colorsDrawn(WidgetTester tester) {
      final sheet = find.byType(StyleRewriterModal);
      final colors = <Color>{};
      for (final element in find.descendant(of: sheet, matching: find.byWidgetPredicate((_) => true)).evaluate()) {
        final w = element.widget;
        if (w is Icon && w.color != null) colors.add(w.color!);
        if (w is Text && w.style?.color != null) colors.add(w.style!.color!);
        if (w is Container && w.decoration is BoxDecoration) {
          final d = w.decoration as BoxDecoration;
          if (d.color != null) colors.add(d.color!);
          final border = d.border;
          if (border is Border) colors.add(border.top.color);
        }
      }
      return colors;
    }

    bool isViolet(Color c) => c.toARGB32() & 0xFFFFFF == AppColors.accentAI.toARGB32() & 0xFFFFFF;

    testWidgets('no violet anywhere in the sheet, with a style selected', (tester) async {
      await open(tester, selected: 'journal');
      expect(colorsDrawn(tester).where(isViolet), isEmpty);
    });

    testWidgets('the selected row has the elevated surface, the focus outline and a plain check in the main text colour',
        (tester) async {
      await open(tester, selected: 'journal');
      final row = find.ancestor(of: find.text('Journal entry'), matching: find.byType(Container)).first;
      final decoration = tester.widget<Container>(row).decoration as BoxDecoration;
      expect(decoration.color, AppColors.surfaceElevated);
      expect((decoration.border as Border).top.color, AppColors.borderFocus);
      final check = tester.widget<Icon>(find.descendant(of: find.ancestor(of: find.text('Journal entry'), matching: find.byType(InkWell)), matching: find.byIcon(Icons.check)));
      expect(check.color, AppColors.textPrimary);
    });

    testWidgets('the header and the default icon are not the star', (tester) async {
      await open(tester);
      expect(find.byIcon(Icons.draw_outlined), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome), findsNothing);
    });
  });

  // TASK-113, Round 6, decision 10: writing a note again is an explicit choice, and Original words
  // is offered as the last row.
  group('Write again and Original words', () {
    testWidgets('Write again is the first row, names the current style, reports the choice and closes', (tester) async {
      var again = 0;
      final chosen = await open(tester, selected: 'journal', onWriteAgain: () => again++);

      final row = find.byKey(const Key('style_write_again'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Write again')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text("From this note's thoughts, in the current style (Journal entry).")),
          findsOneWidget);
      expect(tester.getTopLeft(row).dy, lessThan(tester.getTopLeft(find.text('Organised')).dy));

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(again, 1);
      expect(chosen, isEmpty);
      expect(find.byKey(const Key('style_write_again')), findsNothing, reason: 'the sheet closed');
    });

    testWidgets('without a way to write it again there is no Write again row', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('style_write_again')), findsNothing);
    });

    testWidgets('Original words is the last row with its description and is returned when chosen', (tester) async {
      final chosen = await open(tester);
      final scrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50, scrollable: scrollable);
      final row = find.byKey(const Key('style_original_words'));
      expect(find.descendant(of: row, matching: find.text('Original words')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text(originalWordsDescription)), findsOneWidget);
      // User decisions 2026-12-07 (styles) and 2026-12-09 (`style-actionable`): the last style listed is 'Journal entry'.
      expect(tester.getTopLeft(row).dy, greaterThan(tester.getTopLeft(find.text('Journal entry')).dy));

      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(chosen.single.id, originalWordsStyleId);
    });

    testWidgets('a note in Original words has it marked Active', (tester) async {
      await open(tester, selected: originalWordsStyleId);
      final scrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(find.byKey(const Key('style_original_words')), 50, scrollable: scrollable);
      expect(find.descendant(of: find.byKey(const Key('style_original_words')), matching: find.text('Active')),
          findsOneWidget);
    });
  });
}
