import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vnuf_app_clean/core/moi_truong.dart';
import 'package:vnuf_app_clean/screens/cai_dat_ban_test.dart';

void main() {
  test('chỉ kết nối dự án test với khóa công khai', () {
    const key = 'sb_publishable_test123';
    expect(cauHinhTestHopLe('https://$duAnTest.supabase.co', key), isTrue);
    expect(cauHinhTestHopLe('https://another.supabase.co', key), isFalse);
    expect(cauHinhTestHopLe('', key), isFalse);
    expect(cauHinhTestHopLe('https://$duAnTest.supabase.co', ''), isFalse);
  });

  testWidgets('khách xem thông tin và không thể sửa hồ sơ', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: const CaiDatBanTest()));
    await tester.pumpAndSettle();
    final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Quản lý dữ liệu cá nhân'));
    expect(tile.onTap, isNull);
    await tester.tap(find.text('Chính sách bảo mật'));
    await tester.pumpAndSettle();
    expect(find.text('Quyền riêng tư VNUF'), findsOneWidget);
    expect(find.text('Trợ lý AI tùy chọn'), findsOneWidget);
  });
}
