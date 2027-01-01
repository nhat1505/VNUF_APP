import 'package:flutter/material.dart';
import 'app_state.dart';

/// Màu nhấn đồng bộ với lựa chọn trong cài đặt, kể cả chế độ tối.
Color get mauTheoSoThich {
  final mau = TrangThaiUngDung.accentColorNotifier.value;
  return TrangThaiUngDung.themeNotifier.value == ThemeMode.dark
      ? Color.lerp(mau, Colors.white, 0.22)!
      : mau;
}
