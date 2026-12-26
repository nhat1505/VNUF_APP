import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Chỉ ghi lần mở màn hình của tài khoản đã đăng nhập Supabase.
Future<void> ghiNhanMoUngDung() async {
  if (Supabase.instance.client.auth.currentUser == null) return;
  try {
    await Supabase.instance.client
        .rpc('record_app_open')
        .timeout(const Duration(seconds: 8));
  } catch (e) {
    debugPrint('Chưa ghi được hoạt động bản test: ${e.runtimeType}');
  }
}

Future<Map<String, dynamic>> taiThongKeQuanTri() async {
  final value = await Supabase.instance.client
      .rpc('owner_dashboard_snapshot')
      .timeout(const Duration(seconds: 12));
  if (value is! Map) {
    throw const FormatException('Dữ liệu thống kê không hợp lệ');
  }
  return Map<String, dynamic>.from(value);
}
