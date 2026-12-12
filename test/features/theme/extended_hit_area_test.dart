import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eudaemonia/features/theme/widgets/extended_hit_area.dart';

// Round 8, decision 5: a compact control keeps a touch target of 44 dp without taking the room.
void main() {
  late List<String> taps;

  Future<Rect> pump(WidgetTester tester) async {
    taps = [];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 40, child: Text('Text above')),
                ExtendedHitArea(
                  extra: const EdgeInsets.only(top: 8, bottom: 4),
                  child: GestureDetector(
                    key: const Key('control'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps.add('tap'),
                    child: const SizedBox(width: 60, height: 32),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    ));
    return tester.getRect(find.byKey(const Key('control')));
  }

  testWidgets('the layout is the control\'s own: the extra area takes no room', (tester) async {
    final box = await pump(tester);

    expect(box.size, const Size(60, 32));
    expect(tester.getSize(find.byType(Column)).height, 40 + 32 + 4);
  });

  testWidgets('8 dp above and 4 dp below the control are the control; further is not; nor are its sides', (tester) async {
    final box = await pump(tester);

    await tester.tapAt(box.center);
    await tester.tapAt(Offset(box.center.dx, box.top - 7));
    await tester.tapAt(Offset(box.center.dx, box.bottom + 3));
    expect(taps, hasLength(3));

    taps.clear();
    await tester.tapAt(Offset(box.center.dx, box.top - 10));
    await tester.tapAt(Offset(box.right + 10, box.center.dy));
    expect(taps, isEmpty);
  });
}
