import 'package:flutter_test/flutter_test.dart';
import 'package:vnuf_app_clean/core/moi_truong.dart';

void main() {
  const key = 'sb_publishable_example_key';

  test('chỉ nhận đúng hai dự án Supabase của VNUF', () {
    expect(cauHinhHopLe('https://$duAnTest.supabase.co', key), isTrue);
    expect(cauHinhHopLe('https://$duAnChinh.supabase.co', key), isTrue);
    expect(cauHinhHopLe('https://other.supabase.co', key), isFalse);
    expect(cauHinhHopLe('http://$duAnChinh.supabase.co', key), isFalse);
    expect(cauHinhHopLe('https://$duAnChinh.supabase.co', ''), isFalse);
  });
}
