import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thông báo hệ thống khi app đang nhận sự kiện Realtime.
class DichVuThongBaoThietBi {
  static const _kenh = MethodChannel('vnuf/notifications');
  static const _khoaDaHoi = 'da_hoi_quyen_thong_bao';

  static Future<void> xinQuyenLanDau() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_khoaDaHoi) == true) return;
    try {
      await _kenh.invokeMethod<bool>('requestPermission');
      await prefs.setBool(_khoaDaHoi, true);
    } on PlatformException catch (e) {
      debugPrint('Không xin được quyền thông báo: ${e.code}');
    } on MissingPluginException {
      // Nền tảng chưa có bộ xử lý thông báo.
    }
  }

  static Future<void> hienThi(String title, String body) async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('thong_bao_trong_app') == false) return;
      await _kenh.invokeMethod<bool>('show', {'title': title, 'body': body});
    } on PlatformException catch (e) {
      debugPrint('Không hiển thị được thông báo: ${e.code}');
    } on MissingPluginException {
      // Cho phép ứng dụng tiếp tục trên nền tảng chưa hỗ trợ.
    }
  }
}
