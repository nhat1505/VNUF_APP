import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'core/dich_vu_thong_bao_fcm.dart';

import 'core/app_state.dart';
import 'core/database_gia_lap.dart';
import 'core/sync_service.dart';
import 'screens/dang_nhap/trang_dang_nhap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DichVuThongBaoFcm.khoiTao();

  // NẠP BIẾN MÔI TRƯỜNG (.env) - PHẢI CHẠY TRƯỚC KHI DÙNG supabaseUrl/Key
  // File .env KHÔNG được đẩy lên Github (đã thêm vào .gitignore). Xem
  // .env.example để biết cách tạo file .env của riêng bạn.
  try {
    await dotenv.load(fileName: '.env');
  } catch (e) {
    debugPrint('Cảnh báo: Không tìm thấy/không đọc được file .env - $e');
  }

  // KHỞI TẠO HIVE (CƠ SỞ DỮ LIỆU CỤC BỘ TỐC ĐỘ CAO)
  await Hive.initFlutter();
  await DataBaseGiaLap.moCacHop();
  await SyncService.moHopHangDoi();

  // KHỞI TẠO SUPABASE
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
  } catch (e) {
    debugPrint('Cảnh báo: Chưa cấu hình Supabase hợp lệ - $e');
  }

  // NẠP DỮ LIỆU TỪ BỘ NHỚ KHI VỪA MỞ APP
  await DataBaseGiaLap.dongBoTuBoNho();

  // TẢI CỠ CHỮ ĐÃ LƯU
  final prefs = await SharedPreferences.getInstance();
  TrangThaiUngDung.giamChuyenDongNotifier.value =
      prefs.getBool('app_reduce_motion') ?? false;
  TrangThaiUngDung.hieuUngTrangChuNotifier.value =
      prefs.getBool('hieu_ung_trang_chu_bat') ?? true;
  TrangThaiUngDung.themeNotifier.value =
      prefs.getBool('app_dark_mode') == true ? ThemeMode.dark : ThemeMode.light;
  final savedScale = prefs.getDouble('app_text_scale') ?? 1.0;
  TrangThaiUngDung.textScaleNotifier.value = savedScale;

  // TẢI ĐỘ KÍNH MỜ ĐÃ LƯU
  final savedBlur = prefs.getDouble('app_glass_blur') ?? 20.0;
  TrangThaiUngDung.glassBlurNotifier.value = savedBlur;

  // TẢI MÀU NHẤN (ACCENT COLOR) ĐÃ LƯU
  final savedAccent = prefs.getInt('app_accent_color');
  if (savedAccent != null) {
    TrangThaiUngDung.accentColorNotifier.value = Color(savedAccent);
  }

  // ĐỒNG BỘ 2 CHIỀU VỚI MÁY CHỦ
  // Bọc thêm 1 lớp timeout tổng (15 giây) làm lưới an toàn cuối cùng - dù
  // bên trong SyncService đã tự kiểm tra mạng thật (coMangThucSu) và có
  // timeout riêng cho từng truy vấn, vẫn giữ lớp này để CHẮC CHẮN main()
  // luôn tới được runApp() trong thời gian hợp lý, không bao giờ treo trắng
  // vô thời hạn dù phát sinh tình huống mạng bất thường nào khác.
  try {
    await SyncService.dongBoLenMay().timeout(const Duration(seconds: 15));
    await SyncService.keoDuLieuVeMay().timeout(const Duration(seconds: 15));
  } catch (e) {
    debugPrint(
        'Cảnh báo: Đồng bộ lúc khởi động bị bỏ qua (mạng chậm/lỗi) - $e');
  }

  // LẮNG NGHE MẠNG
  SyncService.khoiDongLangNgheMang();

  runApp(const VNUFApp());
}

class VNUFApp extends StatelessWidget {
  const VNUFApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: TrangThaiUngDung.themeNotifier,
      builder: (_, ThemeMode currentMode, __) {
        return ValueListenableBuilder<double>(
          valueListenable: TrangThaiUngDung.textScaleNotifier,
          builder: (_, double textScale, __) {
            return ValueListenableBuilder<Color>(
              valueListenable: TrangThaiUngDung.accentColorNotifier,
              builder: (_, Color accent, __) {
                // Với giao diện tối, đôn màu nhấn sáng hơn một chút để vẫn nổi
                // rõ và dễ đọc trên nền tối, thay vì dùng y nguyên màu đã chọn.
                final Color accentChoNenToi =
                    Color.lerp(accent, Colors.white, 0.22)!;
                return MaterialApp(
                  scaffoldMessengerKey: TrangThaiUngDung.khoaThongBaoToanCuc,
                  debugShowCheckedModeBanner: false,
                  themeMode: currentMode,
                  builder: (context, child) {
                    return ValueListenableBuilder<bool>(
                      valueListenable: TrangThaiUngDung.giamChuyenDongNotifier,
                      builder: (context, giamChuyenDong, _) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: TextScaler.linear(textScale),
                          disableAnimations:
                              MediaQuery.of(context).disableAnimations ||
                                  giamChuyenDong,
                        ),
                        child: GestureDetector(
                          onTap: () =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          child: child!,
                        ),
                      ),
                    );
                  },
                  theme: ThemeData(
                    brightness: Brightness.light,
                    fontFamily: 'Roboto',
                    colorScheme: ColorScheme.fromSeed(
                      seedColor: accent,
                      primary: accent,
                      brightness: Brightness.light,
                    ),
                    scaffoldBackgroundColor: const Color(0xFFF0F9FF),
                    cardColor: Colors.white,
                    appBarTheme: AppBarTheme(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      iconTheme: const IconThemeData(color: Colors.white),
                    ),
                  ),
                  darkTheme: ThemeData(
                    brightness: Brightness.dark,
                    fontFamily: 'Roboto',
                    useMaterial3: true,
                    scaffoldBackgroundColor: const Color(0xFF12141C),
                    cardColor: const Color(0xFF1B1F2C),
                    dividerColor: const Color(0xFF2A2F3F),
                    colorScheme: ColorScheme.dark(
                      primary: accentChoNenToi,
                      secondary: const Color(0xFF26A69A),
                      surface: const Color(0xFF1B1F2C),
                      error: const Color(0xFFEF9A9A),
                      onSurface: const Color(0xFFECEFF4),
                    ),
                    textTheme: const TextTheme(
                      bodyLarge: TextStyle(color: Color(0xFFECEFF4)),
                      bodyMedium: TextStyle(color: Color(0xFFECEFF4)),
                      bodySmall: TextStyle(color: Color(0xFF9AA3B5)),
                      titleMedium: TextStyle(color: Color(0xFFECEFF4)),
                      titleLarge: TextStyle(color: Color(0xFFECEFF4)),
                      labelSmall: TextStyle(color: Color(0xFF9AA3B5)),
                    ),
                    iconTheme: const IconThemeData(color: Color(0xFFBAE6FD)),
                    appBarTheme: AppBarTheme(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      iconTheme: const IconThemeData(color: Colors.white),
                    ),
                    cardTheme: const CardThemeData(
                      color: Color(0xFF1B1F2C),
                      elevation: 0,
                      surfaceTintColor: Colors.transparent,
                    ),
                    listTileTheme: const ListTileThemeData(
                      iconColor: Color(0xFFBAE6FD),
                      textColor: Color(0xFFECEFF4),
                    ),
                    inputDecorationTheme: const InputDecorationTheme(
                      filled: true,
                      fillColor: Color(0xFF1B1F2C),
                      hintStyle: TextStyle(color: Color(0xFF6B7285)),
                      labelStyle: TextStyle(color: Color(0xFF9AA3B5)),
                      enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFF2A2F3F))),
                      focusedBorder: OutlineInputBorder(
                          borderSide:
                              BorderSide(color: Color(0xFF38BDF8), width: 1.5)),
                    ),
                    switchTheme: SwitchThemeData(
                      thumbColor: WidgetStateProperty.resolveWith((states) =>
                          states.contains(WidgetState.selected)
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF6B7285)),
                      trackColor: WidgetStateProperty.resolveWith((states) =>
                          states.contains(WidgetState.selected)
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.4)
                              : const Color(0xFF2A2F3F)),
                    ),
                    dialogTheme: const DialogThemeData(
                      backgroundColor: Color(0xFF1B1F2C),
                      titleTextStyle: TextStyle(
                          color: Color(0xFFECEFF4),
                          fontSize: 18,
                          fontWeight: FontWeight.bold),
                      contentTextStyle: TextStyle(color: Color(0xFFECEFF4)),
                    ),
                    snackBarTheme: const SnackBarThemeData(
                      backgroundColor: Color(0xFF232838),
                      contentTextStyle: TextStyle(color: Color(0xFFECEFF4)),
                    ),
                    bottomSheetTheme: const BottomSheetThemeData(
                      backgroundColor: Color(0xFF1B1F2C),
                    ),
                  ),
                  home: const TrangDangNhap(),
                );
              },
            );
          },
        );
      },
    );
  }
}

// ==========================================
// TIỆN ÍCH BẢO MẬT & XỬ LÝ ẢNH
// ==========================================
