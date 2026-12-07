import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/widgets/share_icon.dart';

void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

  testWidgets('takes its size and color from the icon theme', (tester) async {
    await tester.pumpWidget(
      host(
        const IconTheme(
          data: IconThemeData(size: 30, color: Colors.red),
          child: ShareIcon(),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ShareIcon)), const Size(30, 30));
    final painter = tester
        .widget<CustomPaint>(find.descendant(of: find.byType(ShareIcon), matching: find.byType(CustomPaint)))
        .painter! as SharePainter;
    expect(painter.color, Colors.red);
  });

  testWidgets('explicit size and color win; default size is 24', (tester) async {
    await tester.pumpWidget(host(const ShareIcon(size: 40, color: Colors.blue)));
    expect(tester.getSize(find.byType(ShareIcon)), const Size(40, 40));
    await tester.pumpWidget(host(const ShareIcon()));
    expect(tester.getSize(find.byType(ShareIcon)), const Size(24, 24));
  });

  testWidgets('works inside an IconButton and stays tappable', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(IconButton(onPressed: () => taps++, icon: const ShareIcon())),
    );
    await tester.tap(find.byType(IconButton));
    expect(taps, 1);
  });

  test('repaints only when the color changes', () {
    const a = SharePainter(Colors.black);
    expect(const SharePainter(Colors.black).shouldRepaint(a), isFalse);
    expect(const SharePainter(Colors.red).shouldRepaint(a), isTrue);
  });
}
