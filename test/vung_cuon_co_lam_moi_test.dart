import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vnuf_app_clean/widgets/vung_cuon_co_lam_moi.dart';

class _CanvasGhiMau extends Fake implements Canvas {
  Rect? vungDaTo;
  Color? mauDaTo;

  @override
  void drawRect(Rect rect, Paint paint) {
    vungDaTo = rect;
    mauDaTo = paint.color;
  }
}

void main() {
  testWidgets('nền kéo có màu header ngay trong khung hình', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: VungCuonCoLamMoi(
            mauAccent: Colors.blue,
            onRefresh: () async {},
            child: Builder(builder: (context) {
              ScrollUpdateNotification(
                metrics: FixedScrollMetrics(
                  minScrollExtent: 0,
                  maxScrollExtent: 100,
                  pixels: -20,
                  viewportDimension: 500,
                  axisDirection: AxisDirection.down,
                  devicePixelRatio: 1,
                ),
                context: context,
                scrollDelta: -20,
              ).dispatch(context);
              return const SizedBox.expand();
            }),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(tester.takeException(), isNull);

    final mauDinh = Color.lerp(Colors.blue, Colors.black, 0.45)!;
    final chiBao = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    expect(chiBao.backgroundColor!.toARGB32(), mauDinh.toARGB32());

    final nen = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .firstWhere((paint) => paint.painter != null);
    final canvas = _CanvasGhiMau();
    nen.painter!.paint(canvas, const Size(800, 600));
    expect(canvas.vungDaTo, const Rect.fromLTWH(0, 0, 800, 22));
    expect(
      canvas.mauDaTo!.toARGB32(),
      mauDinh.toARGB32(),
    );
  });
}
