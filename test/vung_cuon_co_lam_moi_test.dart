import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vnuf_app_clean/widgets/vung_cuon_co_lam_moi.dart';

void main() {
  testWidgets('cập nhật nền kéo sau khi dựng khung hình', (tester) async {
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
  });
}
