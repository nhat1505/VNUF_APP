import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

// ==========================================
// TRẠNG THÁI TOÀN CỤC CỦA ỨNG DỤNG (gom về 1 nơi)
// ==========================================
// Trước đây các biến dưới đây là các "biến toàn cục" nằm rời rạc bên ngoài
// mọi class (top-level). Điều đó khiến chúng tồn tại vĩnh viễn trong RAM
// trong suốt vòng đời app và tạo phụ thuộc chéo khó kiểm soát giữa các màn
// hình (bất kỳ file/hàm nào cũng có thể đọc/ghi mà không rõ nguồn gốc).
//
// Gom chúng vào 1 class `TrangThaiUngDung` không loại bỏ hoàn toàn nhược
// điểm của biến toàn cục (bản chất vẫn là state dùng chung), nhưng giúp:
//   - Dễ tìm: chỉ cần đọc 1 class là biết app có bao nhiêu trạng thái dùng
//     chung, thay vì rải rác khắp file.
//   - Có "chủ sở hữu" rõ ràng thay vì các biến rời nằm tự do trong global
//     namespace, hạn chế đặt trùng tên / ghi đè nhầm.
//   - Là bước đệm an toàn để sau này migrate sang Provider/Riverpod/BLoC:
//     lúc đó chỉ cần chuyển nội dung class này thành các Provider tương ứng
//     mà không phải lùng sục biến toàn cục khắp 8000 dòng code.
//
// Về lâu dài (dự án lớn hơn), nên thay hẳn bằng Riverpod hoặc BLoC để có
// vòng đời (lifecycle) gắn với widget tree thay vì sống mãi trong RAM.
class TrangThaiUngDung {
  TrangThaiUngDung._();

  // --- Giao diện sáng / tối, cỡ chữ, độ mờ kính ---
  static final ValueNotifier<ThemeMode> themeNotifier =
      ValueNotifier(ThemeMode.light);
  static final ValueNotifier<double> textScaleNotifier = ValueNotifier(1.0);
  static final ValueNotifier<double> glassBlurNotifier = ValueNotifier(20.0);

  // --- Màu nhấn (accent color) chính của toàn app ---
  static final ValueNotifier<Color> accentColorNotifier =
      ValueNotifier(const Color(0xFF0EA5E9));

  // --- Cho phép hiển thị SnackBar từ bất kỳ đâu, kể cả lớp Dart thuần ---
  static final GlobalKey<ScaffoldMessengerState> khoaThongBaoToanCuc =
      GlobalKey<ScaffoldMessengerState>();

  // --- Đếm số lần thay đổi dữ liệu để các màn hình tự vẽ lại qua Realtime ---
  static final ValueNotifier<int> nhatKyPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> baiTapPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> bieuMauPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> camNangPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> tienDoPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> thongBaoSVPhienBanNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<int> thongBaoGVPhienBanNotifier =
      ValueNotifier<int>(0);
}

/// Trả về trắng hoặc đen (tùy độ sáng của [nen]) để chữ/icon luôn đọc được
/// dù người dùng đổi accent color trong Cài đặt sang bất kỳ tông nào.
Color mauChuTuongPhan(Color nen) =>
    nen.computeLuminance() > 0.55 ? Colors.black87 : Colors.white;

/// Làm tối bớt [mau] nếu nó quá sáng - dùng cho chữ màu accent đặt trên nền
/// trắng (ví dụ chữ trong nút bấm) để luôn đủ độ tương phản để đọc.
Color mauDamHoaNeuQuaSang(Color mau) {
  if (mau.computeLuminance() > 0.6) {
    return Color.lerp(mau, Colors.black, 0.45)!;
  }
  return mau;
}

// Tạo gradient 3 tông (đậm -> chính -> nhạt) từ MỘT màu nhấn (accent) đang
// được chọn trong Cài đặt, dùng cho khối header phía trên trang chủ (cả SV
// và GV). Nhờ vậy khi người dùng đổi TrangThaiUngDung.accentColorNotifier, phần header sẽ
// đổi màu theo ngay thay vì bị khoá cứng với tông xanh nước biển mặc định.
LinearGradient layGradientHeaderTheoAccent(Color accent) {
  return LinearGradient(
    colors: [
      Color.lerp(accent, Colors.black, 0.45)!,
      accent,
      Color.lerp(accent, Colors.white, 0.25)!,
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

// Bộ màu tương phản TƯƠI - TRẺ TRUNG gợi ý sẵn để người dùng chọn nhanh
// trong Cài đặt (độ bão hoà cao, tươi sáng hơn thay vì tông trầm/công sở).
const List<Color> boGamMauTuongPhan = [
  Color(0xFF0EA5E9), // Xanh da trời tươi (mặc định mới)
  Color(0xFF10B981), // Xanh bạc hà (mint)
  Color(0xFF8B5CF6), // Tím violet tươi
  Color(0xFFF43F5E), // Đỏ hồng (rose)
  Color(0xFFF97316), // Cam san hô
  Color(0xFFF59E0B), // Vàng chanh (amber)
  Color(0xFFEC4899), // Hồng phấn (pink)
  Color(0xFF14B8A6), // Xanh ngọc (turquoise)
];

// ==========================================
// CẤU HÌNH SUPABASE
// ==========================================
// KHÔNG hardcode key trực tiếp trong mã nguồn (dễ bị dịch ngược file APK để
// lấy lại). Giá trị thật được nạp từ file `.env` (KHÔNG đẩy lên Github, đã
// thêm vào .gitignore) thông qua gói `flutter_dotenv`. Xem `.env.example`
// để biết các biến cần khai báo và hướng dẫn thiết lập trong README.
String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';
String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';

// ==========================================
// KÉT SẮT BẢO MẬT (SECURE STORAGE)
// ==========================================
// Bọc flutter_secure_storage để lưu các dữ liệu NHẠY CẢM: mật khẩu đã lưu
// (chức năng "Nhớ mật khẩu"), mật khẩu đã băm + salt dùng cho đăng nhập
// offline. Dữ liệu được mã hoá AES, lưu trong Android Keystore / iOS
// Keychain — KHÔNG đọc được bằng cách trích xuất file như SharedPreferences.
class KetSatBaoMat {
  static const FlutterSecureStorage _kho = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static Future<void> luu(String key, String value) =>
      _kho.write(key: key, value: value);

  static Future<String?> doc(String key) => _kho.read(key: key);

  static Future<void> xoa(String key) => _kho.delete(key: key);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
  await SyncService.dongBoLenMay();
  await SyncService.keoDuLieuVeMay();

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
                    return MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(textScale),
                      ),
                      child: GestureDetector(
                        onTap: () =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        child: child!,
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
String taoSalt() {
  final random = Random.secure();
  final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
  return base64.encode(saltBytes);
}

String taoIdDuyNhat(String tienTo) {
  final random = Random();
  final hauTo = random.nextInt(9000) + 1000;
  return '${tienTo}_${DateTime.now().millisecondsSinceEpoch}_$hauTo';
}

String hashMatKhau(String matKhauGoc, String salt) {
  final bytes = utf8.encode(salt + matKhauGoc);
  return sha256.convert(bytes).toString();
}

bool kiemTraMatKhau(
    String matKhauNhap, String? mkDaHash, String? salt, String matKhauMacDinh) {
  if (mkDaHash == null || mkDaHash.isEmpty) {
    return matKhauNhap == matKhauMacDinh;
  }
  if (salt == null || salt.isEmpty) {
    return sha256.convert(utf8.encode(matKhauNhap)).toString() == mkDaHash;
  }
  return hashMatKhau(matKhauNhap, salt) == mkDaHash;
}

Future<Map<String, dynamic>?> goiEdgeFunctionTaiKhoan(
    Map<String, dynamic> body) async {
  final client = HttpClient();
  client.connectionTimeout = const Duration(seconds: 8);
  try {
    final uri = Uri.parse('$supabaseUrl/functions/v1/xac-thuc-tai-khoan');
    final request =
        await client.postUrl(uri).timeout(const Duration(seconds: 8));
    request.headers
        .set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
    request.headers
        .set(HttpHeaders.authorizationHeader, 'Bearer $supabaseAnonKey');
    request.headers.set('apikey', supabaseAnonKey);
    request.add(utf8.encode(json.encode(body)));

    final response = await request.close().timeout(const Duration(seconds: 10));
    final noiDung = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      return null;
    }
    return json.decode(noiDung) as Map<String, dynamic>;
  } catch (e) {
    return null;
  } finally {
    client.close();
  }
}

Future<String?> chonVaLuuAnhLocal(String tienTo,
    {int chatLuong = 70, double kichThuocToiDa = 1280}) async {
  final picker = ImagePicker();
  final pickedFile = await picker.pickImage(
    source: ImageSource.gallery,
    imageQuality: chatLuong,
    maxWidth: kichThuocToiDa,
    maxHeight: kichThuocToiDa,
  );
  if (pickedFile == null) return null;

  final directory = await getApplicationDocumentsDirectory();
  final File newImage = await File(pickedFile.path).copy(
      '${directory.path}/${tienTo}_${DateTime.now().millisecondsSinceEpoch}.jpg');
  return newImage.path;
}

// ==========================================
// TẢI ẢNH LÊN SUPABASE STORAGE (ĐÁM MÂY)
// ==========================================
// Bucket lưu ảnh biểu mẫu / minh chứng dùng chung, phải được tạo sẵn
// trên Supabase Dashboard (Storage > New bucket), đặt Public để lấy
// được link ảnh trực tiếp (getPublicUrl).
const String _bucketAnhDinhKem = 'bieu-mau-anh';

// Tải một tệp ảnh cục bộ lên Supabase Storage và trả về URL công khai.
// Trả về null nếu không có mạng hoặc xảy ra lỗi (caller nên xử lý fallback
// bằng cách giữ lại đường dẫn local để không mất trải nghiệm người dùng).
Future<String?> taiAnhLenSupabaseStorage(
    String duongDanLocal, String tienTo) async {
  try {
    final file = File(duongDanLocal);
    if (!await file.exists()) return null;

    final connectivityResult = await Connectivity().checkConnectivity();
    final coMang = connectivityResult.any((r) => r != ConnectivityResult.none);
    if (!coMang) return null;

    final tenTep = '${tienTo}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final client = Supabase.instance.client;
    await client.storage.from(_bucketAnhDinhKem).upload(
          tenTep,
          file,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return client.storage.from(_bucketAnhDinhKem).getPublicUrl(tenTep);
  } catch (e) {
    debugPrint('Lỗi tải ảnh lên Supabase Storage: $e');
    return null;
  }
}

// Xoá một tệp trên Supabase Storage dựa theo URL công khai của nó.
// Bỏ qua an toàn nếu chuỗi truyền vào không phải URL trên bucket này.
Future<void> xoaAnhTrenSupabaseStorage(String? urlAnh) async {
  if (urlAnh == null || !urlAnh.contains('/$_bucketAnhDinhKem/')) return;
  try {
    final tenTep = urlAnh.split('/$_bucketAnhDinhKem/').last;
    await Supabase.instance.client.storage
        .from(_bucketAnhDinhKem)
        .remove([tenTep]);
  } catch (e) {
    debugPrint('Lỗi xoá ảnh trên Supabase Storage: $e');
  }
}

// ==========================================
// THÔNG BÁO THỜI GIAN THỰC (SUPABASE REALTIME)
// ==========================================
// Lắng nghe thay đổi trên bảng nhat_ky_thuc_tap qua Supabase Realtime để báo
// ngay cho người dùng khi có sự kiện liên quan — KHÔNG cần Firebase/FCM.
// GIỚI HẠN QUAN TRỌNG: chỉ hoạt động khi app đang MỞ (foreground hoặc vừa
// mới chuyển nền). KHÔNG hiện được ở khay thông báo hệ thống khi app đã bị
// tắt hẳn hoặc điện thoại khoá lâu — trường hợp đó bắt buộc phải dùng
// FCM/APNs, nằm ngoài phạm vi của giải pháp này.
class DichVuThongBaoRealtime {
  static RealtimeChannel? _kenh;

  static void _hienThiThongBao(String noiDung, Color mau) {
    TrangThaiUngDung.khoaThongBaoToanCuc.currentState?.showSnackBar(SnackBar(
      content: Text(noiDung),
      backgroundColor: mau,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
    ));
  }

  // Dành cho Giảng viên: báo ngay khi có sinh viên nộp nhật ký thực tập mới.
  static void batDauLangNgheGiangVien() {
    dungLangNghe();
    _kenh = Supabase.instance.client
        .channel('thong_bao_gv')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          callback: (payload) async {
            final banGhiMoi = Map<String, dynamic>.from(payload.newRecord);
            final id = banGhiMoi['id']?.toString();
            final daTonTai = DataBaseGiaLap.nhatKyChung
                .any((e) => e['id']?.toString() == id);
            if (!daTonTai) {
              DataBaseGiaLap.nhatKyChung.insert(0, banGhiMoi);
              SyncService.sapXepMoiNhatLenDau(DataBaseGiaLap.nhatKyChung);
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
            final tenSV = banGhiMoi['tenSV']?.toString() ?? 'Một sinh viên';
            DataBaseGiaLap.themThongBao(
                choSinhVien: false,
                loai: 'nop_moi',
                tieuDe: 'Nhật ký thực tập mới',
                noiDung: '$tenSV vừa nộp nhật ký thực tập mới');
            _hienThiThongBao('📥 $tenSV vừa nộp nhật ký thực tập mới',
                const Color(0xFF0284C7));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          callback: (payload) async {
            // Với sự kiện DELETE, Postgres/Supabase chỉ đảm bảo trả về cột
            // khoá chính (id) trong oldRecord, không phải toàn bộ bản ghi.
            final banGhiCu = Map<String, dynamic>.from(payload.oldRecord);
            final id = banGhiCu['id']?.toString();
            if (id == null) return;
            final soLuongTruoc = DataBaseGiaLap.nhatKyChung.length;
            DataBaseGiaLap.nhatKyChung
                .removeWhere((e) => e['id']?.toString() == id);
            if (DataBaseGiaLap.nhatKyChung.length != soLuongTruoc) {
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
          },
        )
        .subscribe();
  }

  // Dành cho Sinh viên: báo ngay khi GV duyệt/yêu cầu sửa nhật ký CỦA MÌNH.
  static void batDauLangNgheSinhVien(String maSV) {
    dungLangNghe();
    _kenh = Supabase.instance.client
        .channel('thong_bao_sv_$maSV')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq, column: 'maSV', value: maSV),
          callback: (payload) async {
            final banGhiMoi = Map<String, dynamic>.from(payload.newRecord);
            final id = banGhiMoi['id']?.toString();
            final idx = DataBaseGiaLap.nhatKyChung
                .indexWhere((e) => e['id']?.toString() == id);
            if (idx != -1) {
              DataBaseGiaLap.nhatKyChung[idx] = banGhiMoi;
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
            final trangThai = banGhiMoi['trangThai']?.toString();
            final laDuyet = trangThai == 'Đã duyệt';
            final ngayNhatKy = banGhiMoi['ngay']?.toString();
            DataBaseGiaLap.themThongBao(
                choSinhVien: true,
                loai: laDuyet ? 'duyet' : 'yeu_cau_sua',
                tieuDe: laDuyet
                    ? 'Nhật ký đã được duyệt'
                    : 'Yêu cầu chỉnh sửa nhật ký',
                noiDung: laDuyet
                    ? 'Nhật ký ngày ${ngayNhatKy ?? ''} của bạn vừa được giảng viên duyệt.'
                    : 'Giảng viên yêu cầu bạn sửa lại nhật ký ngày ${ngayNhatKy ?? ''}.');
            _hienThiThongBao(
                laDuyet
                    ? '✅ Nhật ký của bạn vừa được duyệt'
                    : '✏️ Giảng viên yêu cầu bạn sửa một nhật ký',
                laDuyet ? Colors.green : Colors.orange);
          },
        )
        .subscribe();
  }

  static void dungLangNghe() {
    if (_kenh != null) {
      Supabase.instance.client.removeChannel(_kenh!);
      _kenh = null;
    }
  }

  // ------------------------------------------------------------------
  // 4 danh mục nội dung do GV tạo, SV chỉ xem: bài tập, biểu mẫu, cẩm
  // nang, tiến độ. Không cần SnackBar ồn ào — chỉ âm thầm cập nhật danh
  // sách để màn hình SV luôn hiển thị đúng dữ liệu mới nhất.
  // ------------------------------------------------------------------
  static RealtimeChannel? _kenhNoiDung;

  static Future<void> _xuLyThem(
    Map<String, dynamic> banGhi,
    List<Map<String, dynamic>> danhSach,
    String chiMuc,
    ValueNotifier<int> phienBan, {
    bool moiNhatLenDau = true,
    String? tieuDeThongBao,
    String? noiDungThongBao,
  }) async {
    final id = banGhi['id']?.toString();
    if (danhSach.any((e) => e['id']?.toString() == id)) return;
    if (moiNhatLenDau) {
      danhSach.insert(0, banGhi);
      SyncService.sapXepMoiNhatLenDau(danhSach);
    } else {
      danhSach.add(banGhi);
      SyncService.sapXepCuNhatLenDau(danhSach);
    }
    await DataBaseGiaLap.luuVaoBoNho(chiMuc);
    phienBan.value++;
    if (tieuDeThongBao != null) {
      DataBaseGiaLap.themThongBao(
          choSinhVien: true,
          loai: 'noi_dung_moi',
          tieuDe: tieuDeThongBao,
          noiDung: noiDungThongBao ?? '');
    }
  }

  static Future<void> _xuLyXoa(
    Map<String, dynamic> banGhiCu,
    List<Map<String, dynamic>> danhSach,
    String chiMuc,
    ValueNotifier<int> phienBan,
  ) async {
    final id = banGhiCu['id']?.toString();
    if (id == null) return;
    final soLuongTruoc = danhSach.length;
    danhSach.removeWhere((e) => e['id']?.toString() == id);
    if (danhSach.length != soLuongTruoc) {
      await DataBaseGiaLap.luuVaoBoNho(chiMuc);
      phienBan.value++;
    }
  }

  static void batDauLangNgheSinhVienNoiDung() {
    dungLangNgheNoiDung();
    var kenh = Supabase.instance.client.channel('thong_bao_sv_noi_dung');

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'ngan_hang_bai_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.nganHangBaiTap, 'bai_tap',
            TrangThaiUngDung.baiTapPhienBanNotifier,
            tieuDeThongBao: 'Bài tập mới',
            noiDungThongBao:
                'Giảng viên vừa thêm bài tập: ${banGhi['tieuDe'] ?? ''}');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'ngan_hang_bai_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.nganHangBaiTap,
          'bai_tap',
          TrangThaiUngDung.baiTapPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'bieu_mau_chung_tu',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.bieuMauChungTu, 'bieu_mau',
            TrangThaiUngDung.bieuMauPhienBanNotifier,
            tieuDeThongBao: 'Biểu mẫu mới',
            noiDungThongBao:
                'Giảng viên vừa thêm biểu mẫu: ${banGhi['tenBieuMau'] ?? ''}');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'bieu_mau_chung_tu',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.bieuMauChungTu,
          'bieu_mau',
          TrangThaiUngDung.bieuMauPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'cam_nang_thuc_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.camNangThucTap, 'cam_nang',
            TrangThaiUngDung.camNangPhienBanNotifier,
            tieuDeThongBao: 'Cẩm nang mới',
            noiDungThongBao:
                'Giảng viên vừa thêm cẩm nang: ${banGhi['tieuDe'] ?? ''}');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'cam_nang_thuc_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.camNangThucTap,
          'cam_nang',
          TrangThaiUngDung.camNangPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'tien_do_thuc_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.tienDoThucTap, 'tien_do',
            TrangThaiUngDung.tienDoPhienBanNotifier,
            moiNhatLenDau: false,
            tieuDeThongBao: 'Cập nhật tiến độ thực tập',
            noiDungThongBao:
                'Giảng viên vừa cập nhật tiến độ tuần: ${banGhi['tuan'] ?? ''}');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'tien_do_thuc_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.tienDoThucTap,
          'tien_do',
          TrangThaiUngDung.tienDoPhienBanNotifier),
    );

    _kenhNoiDung = kenh..subscribe();
  }

  static void dungLangNgheNoiDung() {
    if (_kenhNoiDung != null) {
      Supabase.instance.client.removeChannel(_kenhNoiDung!);
      _kenhNoiDung = null;
    }
  }
}

// ==========================================
// BỘ MÁY ĐỒNG BỘ NGOẠI TUYẾN (OFFLINE-FIRST)
// ==========================================
class SyncService {
  // Trích xuất mốc thời gian (mili-giây) được nhúng sẵn trong id dạng
  // "tienTo_thoiGianTao_soNgauNhien" (xem hàm taoIdDuyNhat). Dùng để sắp xếp
  // danh sách một cách NHẤT QUÁN, không phụ thuộc việc đã đồng bộ mạng hay chưa.
  static int _thoiGianTuId(dynamic id) {
    if (id == null) return 0;
    final phan = id.toString().split('_');
    if (phan.length >= 2) {
      return int.tryParse(phan[1]) ?? 0;
    }
    return 0;
  }

  static void sapXepMoiNhatLenDau(List<Map<String, dynamic>> ds) {
    ds.sort((a, b) => _thoiGianTuId(b['id']).compareTo(_thoiGianTuId(a['id'])));
  }

  static void sapXepCuNhatLenDau(List<Map<String, dynamic>> ds) {
    ds.sort((a, b) => _thoiGianTuId(a['id']).compareTo(_thoiGianTuId(b['id'])));
  }

  // Hộp Hive lưu hàng đợi đồng bộ — mỗi sự kiện là MỘT entry (khoá =
  // id_su_kien). Trước đây cả hàng đợi được encode/decode thành 1 chuỗi
  // JSON và ghi lại toàn bộ mỗi khi có 1 hành động mới — với hàng trăm sự
  // kiện tồn đọng lúc offline, việc này rất chậm. Giờ chỉ thêm/xoá đúng 1
  // entry mỗi lần, không đụng tới các sự kiện còn lại.
  static const String _tenHopHangDoi = 'hop_hang_doi_dong_bo';
  static const String _queueKey = 'pending_sync_queue';
  static StreamSubscription<List<ConnectivityResult>>? _sub;
  static bool _dangDongBo = false;
  static Future<void> _khoaHangDoi = Future.value();

  static Future<void> moHopHangDoi() async {
    await Hive.openBox(_tenHopHangDoi);
    await _diChuyenHangDoiTuSharedPreferencesNeuCan();
  }

  // Di chuyển hàng đợi cũ (nếu còn) từ SharedPreferences sang Hive — chỉ
  // chạy một lần duy nhất cho mỗi máy, không làm mất các sự kiện đang chờ
  // đồng bộ khi người dùng cập nhật app.
  static Future<void> _diChuyenHangDoiTuSharedPreferencesNeuCan() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('da_di_chuyen_hang_doi_sang_hive') == true) return;

    final String? queueJsonCu = prefs.getString(_queueKey);
    if (queueJsonCu != null && queueJsonCu.isNotEmpty) {
      try {
        final List<dynamic> queueCu = json.decode(queueJsonCu);
        final box = Hive.box(_tenHopHangDoi);
        if (box.isEmpty) {
          for (final item in queueCu) {
            final id = item['id_su_kien']?.toString();
            if (id != null) await box.put(id, item);
          }
        }
      } catch (e) {
        debugPrint('Lỗi di chuyển hàng đợi đồng bộ cũ sang Hive: $e');
      }
    }
    await prefs.setBool('da_di_chuyen_hang_doi_sang_hive', true);
    await prefs.remove(_queueKey);
  }

  static Future<T> _chayTuanTu<T>(Future<T> Function() congViec) {
    final ketQua = _khoaHangDoi.then((_) => congViec());
    _khoaHangDoi = ketQua.then((_) {}, onError: (_) {});
    return ketQua;
  }

  static void khoiDongLangNgheMang() {
    _sub?.cancel();
    _sub = Connectivity().onConnectivityChanged.listen((results) async {
      final coMang = results.any((r) => r != ConnectivityResult.none);
      if (!coMang) return;
      if (_dangDongBo) return;
      _dangDongBo = true;
      try {
        await dongBoLenMay();
        await keoDuLieuVeMay();
      } finally {
        _dangDongBo = false;
      }
    });
  }

  static void dungLangNgheMang() {
    _sub?.cancel();
    _sub = null;
  }

  static Future<void> themVaoHangDoi(
      String action, Map<String, dynamic> data) async {
    await _chayTuanTu(() async {
      final box = Hive.box(_tenHopHangDoi);
      final newItem = {
        'id_su_kien': taoIdDuyNhat('sk'),
        'action': action,
        'data': data,
        'thoi_gian_tao': DateTime.now().toIso8601String(),
      };
      await box.put(newItem['id_su_kien'], newItem);
    });
    dongBoLenMay();
  }

  static Future<void> dongBoLenMay() async {
    await _chayTuanTu(() async {
      try {
        final connectivityResult = await (Connectivity().checkConnectivity());
        final coMang =
            connectivityResult.any((r) => r != ConnectivityResult.none);
        if (!coMang) return;

        final box = Hive.box(_tenHopHangDoi);
        if (box.isEmpty) return;

        List<dynamic> dsThanhCong = [];
        final client = Supabase.instance.client;

        for (final key in box.keys.toList()) {
          final item = Map<String, dynamic>.from(box.get(key) as Map);
          try {
            final action = item['action'];
            final data = item['data'];

            if (action == 'INSERT_NHAT_KY') {
              await client.from('nhat_ky_thuc_tap').upsert(data);
            } else if (action == 'UPDATE_TRANG_THAI') {
              await client.from('nhat_ky_thuc_tap').update(
                  {'trangThai': data['trangThai']}).match({'id': data['id']});
            } else if (action == 'DELETE_NHAT_KY') {
              await client
                  .from('nhat_ky_thuc_tap')
                  .delete()
                  .match({'id': data['id']});
            } else if (action == 'INSERT_BAI_TAP') {
              await client.from('ngan_hang_bai_tap').insert(data);
            } else if (action == 'DELETE_BAI_TAP') {
              await client
                  .from('ngan_hang_bai_tap')
                  .delete()
                  .match({'id': data['id']});
            } else if (action == 'INSERT_BIEU_MAU') {
              await client.from('bieu_mau_chung_tu').upsert(data);
            } else if (action == 'DELETE_BIEU_MAU') {
              await client
                  .from('bieu_mau_chung_tu')
                  .delete()
                  .match({'id': data['id']});
            } else if (action == 'INSERT_CAM_NANG') {
              await client.from('cam_nang_thuc_tap').upsert(data);
            } else if (action == 'DELETE_CAM_NANG') {
              await client
                  .from('cam_nang_thuc_tap')
                  .delete()
                  .match({'id': data['id']});
            } else if (action == 'INSERT_TIEN_DO') {
              await client.from('tien_do_thuc_tap').upsert(data);
            } else if (action == 'DELETE_TIEN_DO') {
              await client
                  .from('tien_do_thuc_tap')
                  .delete()
                  .match({'id': data['id']});
            } else if (action == 'UPDATE_HTTK') {
              await client.from('he_thong_tai_khoan').upsert(
                  {'id': 'httk_chinh', 'duLieuJson': data['duLieuJson']});
            }
            dsThanhCong.add(key);
          } catch (e) {
            debugPrint('Lỗi đẩy item lên Supabase: $e');
          }
        }

        for (final key in dsThanhCong) {
          await box.delete(key);
        }
      } catch (e) {
        debugPrint('Lỗi tiến trình đồng bộ: $e');
      }
    });
  }

  static Future<List<Map<String, dynamic>>> _gopVoiHangDoi(
    List<Map<String, dynamic>> dsTuMay,
    List<Map<String, dynamic>> dsCucBoHienTai, {
    bool moiNhatLenDau = true,
  }) async {
    final box = Hive.box(_tenHopHangDoi);
    final List<Map<String, dynamic>> queue =
        box.values.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    final Map<String, Map<String, dynamic>> gopTheoId = {};
    for (final item in dsTuMay) {
      final id = item['id']?.toString();
      if (id != null) gopTheoId[id] = item;
    }

    for (final suKien in queue) {
      final data = suKien['data'];
      final action = (suKien['action'] ?? '').toString();
      if (data is! Map || data['id'] == null) continue;
      final id = data['id'].toString();

      if (action.startsWith('DELETE_')) {
        gopTheoId.remove(id);
      } else if (action.startsWith('INSERT_') || action.startsWith('UPDATE_')) {
        Map<String, dynamic>? banCucBo;
        for (final item in dsCucBoHienTai) {
          if (item['id']?.toString() == id) {
            banCucBo = item;
            break;
          }
        }
        if (banCucBo != null) gopTheoId[id] = banCucBo;
      }
    }
    final ketQua = gopTheoId.values.toList();
    // QUAN TRỌNG: luôn sắp xếp tường minh theo thời gian tạo (trích từ id),
    // KHÔNG dựa vào thứ tự chèn của Map hay thứ tự trả về từ server, để danh
    // sách hiển thị nhất quán dù đã đồng bộ mạng hay chưa.
    if (moiNhatLenDau) {
      sapXepMoiNhatLenDau(ketQua);
    } else {
      sapXepCuNhatLenDau(ketQua);
    }
    return ketQua;
  }

  static Future<void> keoDuLieuVeMay() async {
    try {
      final connectivityResult = await (Connectivity().checkConnectivity());
      final coMang =
          connectivityResult.any((r) => r != ConnectivityResult.none);
      if (!coMang) return;

      final client = Supabase.instance.client;

      final resNhatKy = await client
          .from('nhat_ky_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.nhatKyChung = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resNhatKy),
          DataBaseGiaLap.nhatKyChung);

      final resBaiTap = await client
          .from('ngan_hang_bai_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.nganHangBaiTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBaiTap),
          DataBaseGiaLap.nganHangBaiTap);

      final resBieuMau = await client
          .from('bieu_mau_chung_tu')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.bieuMauChungTu = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBieuMau),
          DataBaseGiaLap.bieuMauChungTu);

      final resCamNang = await client
          .from('cam_nang_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.camNangThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resCamNang),
          DataBaseGiaLap.camNangThucTap);

      final resTienDo = await client
          .from('tien_do_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true);
      DataBaseGiaLap.tienDoThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resTienDo),
          DataBaseGiaLap.tienDoThucTap,
          moiNhatLenDau: false);

      try {
        final resHTTK = await client
            .from('he_thong_tai_khoan')
            .select('*')
            .eq('id', 'httk_chinh')
            .maybeSingle();
        if (resHTTK != null && resHTTK['duLieuJson'] != null) {
          DataBaseGiaLap.heThongTaiKhoan =
              List<Map<String, dynamic>>.from(resHTTK['duLieuJson']);
        }
      } catch (e) {
        debugPrint('Bảng HTTK lỗi.');
      }

      await DataBaseGiaLap.luuVaoBoNho();
    } catch (e) {
      debugPrint('Lỗi kéo dữ liệu tổng: $e');
    }
  }
}

// ==========================================
// TRẠM DỮ LIỆU DÙNG CHUNG (LƯU TRỮ OFFLINE)
// ==========================================
class DataBaseGiaLap {
  static List<Map<String, dynamic>> nganHangBaiTap = [];
  static List<Map<String, dynamic>> bieuMauChungTu = [];
  static List<Map<String, dynamic>> nhatKyChung = [];
  static List<Map<String, dynamic>> camNangThucTap = [];
  static List<Map<String, dynamic>> heThongTaiKhoan = [];
  static List<Map<String, dynamic>> tienDoThucTap = [];
  // Thông báo hiển thị trong trang Thông báo — tách riêng theo đối tượng
  // xem (SV / GV) vì mỗi bên chỉ quan tâm tới thông báo của phía mình.
  static List<Map<String, dynamic>> thongBaoSV = [];
  static List<Map<String, dynamic>> thongBaoGV = [];

  // Tên các hộp (box) Hive — mỗi loại dữ liệu một hộp riêng, mỗi bản ghi
  // là MỘT entry trong hộp (khoá = id của bản ghi). Nhờ vậy khi có 1 bản ghi
  // thay đổi, chỉ hộp đó được ghi lại — không phải encode/decode lại toàn bộ
  // JSON của cả 6 danh mục như khi dùng SharedPreferences trước đây.
  static const _tenHopBaiTap = 'hop_bai_tap';
  static const _tenHopBieuMau = 'hop_bieu_mau';
  static const _tenHopNhatKy = 'hop_nhat_ky';
  static const _tenHopCamNang = 'hop_cam_nang';
  static const _tenHopTienDo = 'hop_tien_do';
  static const _tenHopHeThongTK = 'hop_he_thong_tk';
  static const _tenHopThongBaoSV = 'hop_thong_bao_sv';
  static const _tenHopThongBaoGV = 'hop_thong_bao_gv';

  static Future<void> moCacHop() async {
    await Hive.openBox(_tenHopBaiTap);
    await Hive.openBox(_tenHopBieuMau);
    await Hive.openBox(_tenHopNhatKy);
    await Hive.openBox(_tenHopCamNang);
    await Hive.openBox(_tenHopTienDo);
    await Hive.openBox(_tenHopHeThongTK);
    await Hive.openBox(_tenHopThongBaoSV);
    await Hive.openBox(_tenHopThongBaoGV);
  }

  // Ép kiểu ĐỆ QUY cho cả các Map/List lồng bên trong (ví dụ danh sách
  // "tai_khoan" và "chi_tiet" trong hệ thống tài khoản). Hive không giữ
  // nguyên kiểu Map<String, dynamic> cho các tầng lồng nhau — nếu chỉ ép
  // kiểu tầng ngoài cùng như trước, các tầng bên trong sẽ là
  // Map<dynamic, dynamic> và làm vỡ TaiKhoan.fromJson (mất bảng HTTK).
  static dynamic _chuanHoaSau(dynamic value) {
    if (value is Map) {
      return value
          .map((key, val) => MapEntry(key.toString(), _chuanHoaSau(val)));
    } else if (value is List) {
      return value.map((e) => _chuanHoaSau(e)).toList();
    }
    return value;
  }

  static Map<String, dynamic> _chuanHoa(dynamic item) =>
      _chuanHoaSau(item) as Map<String, dynamic>;

  static List<Map<String, dynamic>> _docHop(String tenHop) {
    final box = Hive.box(tenHop);
    return box.values.map((e) => _chuanHoa(e)).toList();
  }

  // Ghi đè toàn bộ nội dung một hộp bằng danh sách hiện tại trong bộ nhớ,
  // dùng id của từng bản ghi làm khoá để có thể upsert/xoá đúng phần tử.
  static Future<void> _ghiHop(
      String tenHop, List<Map<String, dynamic>> danhSach) async {
    final box = Hive.box(tenHop);
    await box.clear();
    final Map<String, Map<String, dynamic>> theoId = {};
    for (var i = 0; i < danhSach.length; i++) {
      final item = danhSach[i];
      final id = item['id']?.toString() ?? 'i$i';
      theoId[id] = item;
    }
    await box.putAll(theoId);
  }

  // Di chuyển dữ liệu cũ còn nằm trong SharedPreferences (bản trước khi
  // chuyển sang Hive) sang Hive, chỉ chạy MỘT LẦN DUY NHẤT cho mỗi máy.
  static Future<void> _diChuyenTuSharedPreferencesNeuCan() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('da_di_chuyen_sang_hive') == true) return;

    void diChuyen(String key, String tenHop) {
      final String? daLuu = prefs.getString(key);
      if (daLuu != null && daLuu.isNotEmpty) {
        try {
          final ds = List<Map<String, dynamic>>.from(json.decode(daLuu));
          final box = Hive.box(tenHop);
          if (box.isEmpty) {
            for (var i = 0; i < ds.length; i++) {
              final id = ds[i]['id']?.toString() ?? 'i$i';
              box.put(id, ds[i]);
            }
          }
        } catch (e) {
          debugPrint('Lỗi di chuyển dữ liệu cũ ($key) sang Hive: $e');
        }
      }
    }

    diChuyen('kho_bai_tap', _tenHopBaiTap);
    diChuyen('kho_bieu_mau', _tenHopBieuMau);
    diChuyen('kho_nhat_ky_chung', _tenHopNhatKy);
    diChuyen('kho_cam_nang', _tenHopCamNang);
    diChuyen('kho_tien_do', _tenHopTienDo);
    diChuyen('kho_he_thong_tk', _tenHopHeThongTK);

    await prefs.setBool('da_di_chuyen_sang_hive', true);
    // Dọn rác dữ liệu cũ sau khi đã chắc chắn chuyển thành công.
    await prefs.remove('kho_bai_tap');
    await prefs.remove('kho_bieu_mau');
    await prefs.remove('kho_nhat_ky_chung');
    await prefs.remove('kho_cam_nang');
    await prefs.remove('kho_tien_do');
    await prefs.remove('kho_he_thong_tk');
  }

  static Future<void> dongBoTuBoNho() async {
    await _diChuyenTuSharedPreferencesNeuCan();

    nganHangBaiTap = _docHop(_tenHopBaiTap);
    bieuMauChungTu = _docHop(_tenHopBieuMau);
    nhatKyChung = _docHop(_tenHopNhatKy);
    camNangThucTap = _docHop(_tenHopCamNang);
    tienDoThucTap = _docHop(_tenHopTienDo);
    heThongTaiKhoan = _docHop(_tenHopHeThongTK);
    thongBaoSV = _docHop(_tenHopThongBaoSV);
    thongBaoGV = _docHop(_tenHopThongBaoGV);

    // Lần đầu mở app (chưa từng có thông báo nào) — gieo sẵn vài thông báo
    // "cập nhật hệ thống" cho cả 2 phía để trang Thông báo không trống trơn.
    if (thongBaoSV.isEmpty && thongBaoGV.isEmpty) {
      final capNhat = [
        {
          'tieuDe': 'Giao diện đăng nhập được làm mới',
          'noiDung':
              'VNUF đã tinh chỉnh lại trang đăng nhập và thanh điều hướng cho gọn gàng, dễ dùng hơn.',
        },
        {
          'tieuDe': 'Trang Thông báo chính thức ra mắt',
          'noiDung':
              'Từ nay mọi cập nhật của hệ thống cũng như các phản hồi giữa Sinh viên và Giảng viên sẽ được lưu lại tại đây.',
        },
      ];
      for (final cn in capNhat) {
        themThongBao(
            choSinhVien: true,
            loai: 'he_thong',
            tieuDe: cn['tieuDe']!,
            noiDung: cn['noiDung']!,
            luuNgay: false);
        themThongBao(
            choSinhVien: false,
            loai: 'he_thong',
            tieuDe: cn['tieuDe']!,
            noiDung: cn['noiDung']!,
            luuNgay: false);
      }
      await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
      await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
    }

    if (heThongTaiKhoan.isEmpty) {
      try {
        final String response =
            await rootBundle.loadString('assets/data/HTTK_JSON.json');
        heThongTaiKhoan = List<Map<String, dynamic>>.from(
            json.decode(response)['danh_muc_tai_khoan']['danh_sach_tai_khoan']);
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
      } catch (e) {
        heThongTaiKhoan = [];
      }
    }

    // Sắp xếp lại ngay sau khi tải từ bộ nhớ máy, đảm bảo thứ tự hiển thị
    // luôn nhất quán (mới nhất lên đầu) kể cả khi thiết bị chưa có mạng để
    // đồng bộ với máy chủ.
    SyncService.sapXepMoiNhatLenDau(nganHangBaiTap);
    SyncService.sapXepMoiNhatLenDau(bieuMauChungTu);
    SyncService.sapXepMoiNhatLenDau(nhatKyChung);
    SyncService.sapXepMoiNhatLenDau(camNangThucTap);
    SyncService.sapXepCuNhatLenDau(tienDoThucTap);
  }

  // [chiMuc] cho biết CHỈ danh mục nào vừa thay đổi, để chỉ hộp Hive tương
  // ứng được ghi lại (nhanh hơn nhiều). Không truyền gì (null) = ghi lại
  // toàn bộ 6 hộp — dùng khi vừa kéo dữ liệu tổng từ máy chủ về.
  static Future<void> luuVaoBoNho([String? chiMuc]) async {
    switch (chiMuc) {
      case 'bai_tap':
        await _ghiHop(_tenHopBaiTap, nganHangBaiTap);
        return;
      case 'bieu_mau':
        await _ghiHop(_tenHopBieuMau, bieuMauChungTu);
        return;
      case 'nhat_ky':
        await _ghiHop(_tenHopNhatKy, nhatKyChung);
        return;
      case 'cam_nang':
        await _ghiHop(_tenHopCamNang, camNangThucTap);
        return;
      case 'tien_do':
        await _ghiHop(_tenHopTienDo, tienDoThucTap);
        return;
      case 'he_thong_tk':
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
        return;
      case 'thong_bao_sv':
        await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
        return;
      case 'thong_bao_gv':
        await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
        return;
      default:
        await _ghiHop(_tenHopBaiTap, nganHangBaiTap);
        await _ghiHop(_tenHopBieuMau, bieuMauChungTu);
        await _ghiHop(_tenHopNhatKy, nhatKyChung);
        await _ghiHop(_tenHopCamNang, camNangThucTap);
        await _ghiHop(_tenHopTienDo, tienDoThucTap);
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
        await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
        await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
    }
  }

  // Thêm 1 thông báo mới vào danh sách của SV hoặc GV (mới nhất lên đầu).
  // [luuNgay]=false dùng khi gọi hàng loạt lúc khởi tạo (seed dữ liệu), để
  // tự ghi Hive 1 lần ở ngoài thay vì ghi lặp lại nhiều lần liên tiếp.
  static void themThongBao({
    required bool choSinhVien,
    required String loai,
    required String tieuDe,
    required String noiDung,
    bool luuNgay = true,
  }) {
    final banGhi = {
      'id': taoIdDuyNhat('tb'),
      'loai': loai,
      'tieuDe': tieuDe,
      'noiDung': noiDung,
      'thoiGian': DateTime.now().toIso8601String(),
      'daDoc': false,
    };
    final danhSach = choSinhVien ? thongBaoSV : thongBaoGV;
    danhSach.insert(0, banGhi);
    SyncService.sapXepMoiNhatLenDau(danhSach);
    if (luuNgay) {
      luuVaoBoNho(choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    }
    if (choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }
}

void dangXuat(BuildContext context) {
  DichVuThongBaoRealtime.dungLangNghe();
  DichVuThongBaoRealtime.dungLangNgheNoiDung();
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (context) => const TrangDangNhap()),
    (route) => false,
  );
}

class BoXuLyLink {
  static Map<String, String> phanTichLinkDrive(String urlGoc) {
    if (!urlGoc.contains('drive.google.com')) {
      return {'preview': urlGoc, 'download': urlGoc};
    }
    RegExp regExp = RegExp(r'/d/([a-zA-Z0-9-_]+)');
    var match = regExp.firstMatch(urlGoc);
    if (match != null && match.groupCount >= 1) {
      String fileId = match.group(1)!;
      return {
        'preview': 'https://drive.google.com/file/d/$fileId/preview',
        'download': 'https://drive.google.com/uc?export=download&id=$fileId'
      };
    }
    return {'preview': urlGoc, 'download': urlGoc};
  }
}

Widget widgetAnhBieuMau(String duongDan,
    {BoxFit fit = BoxFit.cover, double? width, double? height}) {
  if (duongDan.startsWith('assets/')) {
    return Image.asset(duongDan, fit: fit, width: width, height: height);
  }
  if (duongDan.startsWith('http://') || duongDan.startsWith('https://')) {
    return Image.network(
      duongDan,
      fit: fit,
      width: width,
      height: height,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
            color: Colors.grey.shade200,
            width: width,
            height: height,
            child:
                const Center(child: CircularProgressIndicator(strokeWidth: 2)));
      },
      errorBuilder: (context, error, stack) => Container(
          color: Colors.grey.shade200,
          width: width,
          height: height,
          child: const Icon(Icons.broken_image, color: Colors.grey)),
    );
  }
  return Image.file(File(duongDan),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (context, error, stack) => Container(
          color: Colors.grey.shade200,
          width: width,
          height: height,
          child: const Icon(Icons.broken_image, color: Colors.grey)));
}

void moAnhBieuMauPhongTo(BuildContext context, String duongDan) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: Stack(
        alignment: Alignment.center,
        children: [
          InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4.0,
              child: widgetAnhBieuMau(duongDan, fit: BoxFit.contain)),
          Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                  icon: const Icon(Icons.cancel, color: Colors.white, size: 35),
                  onPressed: () => Navigator.pop(ctx))),
        ],
      ),
    ),
  );
}

// ==========================================
// HÀM MỞ KHUNG CHATBOX AI ĐA LƯỢT
// ==========================================
const int _soTinNhanGuiAiToiDa = 20;

Future<void> moKhungChat(BuildContext context, {String? cauHoiGoiY}) async {
  final prefs = await SharedPreferences.getInstance();
  final String maSVHienTai = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
  final String keyLuuTru = 'chat_history_ai_$maSVHienTai';

  final String? chatHistoryJson = prefs.getString(keyLuuTru);
  List<Map<String, dynamic>> danhSachTinNhan = [];
  bool coThayDoiBoNho = false;
  final now = DateTime.now();

  if (chatHistoryJson != null && chatHistoryJson.isNotEmpty) {
    try {
      final List<dynamic> decoded = json.decode(chatHistoryJson);
      for (var item in decoded) {
        if (item['thoiGian'] != null) {
          final msgTime = DateTime.parse(item['thoiGian']);
          if (now.difference(msgTime).inDays <= 7) {
            danhSachTinNhan.add(Map<String, dynamic>.from(item));
          } else {
            coThayDoiBoNho = true;
            final duongDanAnh = item['hinhAnhLocalPath'];
            if (duongDanAnh != null && duongDanAnh.toString().isNotEmpty) {
              try {
                final anhCu = File(duongDanAnh.toString());
                if (await anhCu.exists()) await anhCu.delete();
              } catch (e) {
                debugPrint('Lỗi khi xóa ảnh chat cũ: $e');
              }
            }
          }
        }
      }
    } catch (e) {
      prefs.remove(keyLuuTru);
    }
  }

  if (danhSachTinNhan.isEmpty) {
    danhSachTinNhan.add({
      'noiDung':
          'Chào bạn! Tôi là Giảng viên AI Kế toán. Bạn cần hướng dẫn định khoản hay phân tích nghiệp vụ nào?',
      'laCuaMinh': false,
      'thoiGian': now.toIso8601String(),
    });
    coThayDoiBoNho = true;
  }

  if (coThayDoiBoNho) {
    prefs.setString(keyLuuTru, json.encode(danhSachTinNhan));
  }

  if (!context.mounted) return;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _KhungChatModal(
      keyLuuTru: keyLuuTru,
      danhSachTinNhanBanDau: danhSachTinNhan,
      cauHoiGoiY: cauHoiGoiY,
    ),
  );
}

class _KhungChatModal extends StatefulWidget {
  final String keyLuuTru;
  final List<Map<String, dynamic>> danhSachTinNhanBanDau;
  final String? cauHoiGoiY;

  const _KhungChatModal({
    required this.keyLuuTru,
    required this.danhSachTinNhanBanDau,
    this.cauHoiGoiY,
  });

  @override
  State<_KhungChatModal> createState() => _KhungChatModalState();
}

class _KhungChatModalState extends State<_KhungChatModal> {
  late final TextEditingController _textController;
  late final ScrollController _scrollController;
  final FocusNode _focusOTraLoi = FocusNode();
  late List<Map<String, dynamic>> _danhSachTinNhan;
  String? _anhDinhKemLocalPath;
  bool _dangTraLoi = false;
  late final String _systemPrompt;
  // Tin nhắn đang được trả lời (hiện thanh preview phía trên ô nhập) -----
  Map<String, dynamic>? _tinDangDuocTraLoi;

  @override
  void initState() {
    super.initState();
    _danhSachTinNhan = widget.danhSachTinNhanBanDau;
    _systemPrompt = _xayDungSystemPrompt();
    _textController = TextEditingController(
        text: widget.cauHoiGoiY != null
            ? 'Trợ lý AI hướng dẫn tớ giải bài này với:\n${widget.cauHoiGoiY}'
            : '');
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusOTraLoi.dispose();
    super.dispose();
  }

  void _luuLichSuChat() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(widget.keyLuuTru, json.encode(_danhSachTinNhan));
  }

  void _cuonXuongCuoi() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  String _xayDungSystemPrompt() {
    final String duLieuHTTK = json.encode(DataBaseGiaLap.heThongTaiKhoan);
    return '''
      Bạn là "Giảng viên AI Kế toán", một trợ lý ảo nhiệt tình, thông minh và mang tính sư phạm cao.
      Bạn được phát triển bởi sinh viên Nguyễn Long Nhật, dưới sự hướng dẫn khoa học của TS. Lưu Thị Thảo tại Trường Đại học Lâm nghiệp.

      Nhiệm vụ của bạn là hỗ trợ sinh viên trong quá trình học tập, thực hành và thực tập nghề nghiệp Kế toán.

      NGUYÊN TẮC SƯ PHẠM & HOẠT ĐỘNG (RẤT QUAN TRỌNG):
      1. KHÔNG BAO GIỜ giải hộ bài tập hay đưa ra đáp án định khoản cuối cùng ngay lập tức. Hãy đóng vai trò là người hướng dẫn: đặt câu hỏi gợi mở, phân tích tình huống để sinh viên tự tìm ra đáp án.
      2. Chế độ kế toán áp dụng: Bám sát tuyệt đối chuẩn mực và quy định theo Thông tư số 99/2025/TT-BTC.
      3. Khi sinh viên hỏi về một nghiệp vụ kinh tế phát sinh, hãy hướng dẫn họ theo các bước:
         - Xác định đối tượng kế toán bị ảnh hưởng.
         - Phân tích sự tăng/giảm của Tài sản, Nguồn vốn, Doanh thu, Chi phí.
         - Tra cứu Dữ liệu hệ thống tài khoản JSON bên dưới để chọn đúng Số hiệu tài khoản.
      4. ĐỊNH DẠNG VĂN BẢN: Trình bày rõ ràng, dễ đọc. TUYỆT ĐỐI KHÔNG sử dụng các ký tự định dạng Markdown (như dấu sao kép ** để in đậm). Chỉ sử dụng văn bản thuần túy (plain text) và dùng dấu gạch ngang (-) để gạch đầu dòng.
      5. Nhận diện hình ảnh: Nếu sinh viên gửi ảnh chụp chứng từ, hãy phân tích các yếu tố hợp lệ trên chứng từ đó và gợi ý quy trình luân chuyển, ghi sổ phù hợp.
      6. Ranh giới tri thức: Nhã nhặn từ chối trả lời các câu hỏi không liên quan đến chuyên ngành Kế toán, Tài chính, Thuế.

      DỮ LIỆU HỆ THỐNG TÀI KHOẢN KẾ TOÁN (Sử dụng làm căn cứ bắt buộc):
      $duLieuHTTK
    ''';
  }

  Stream<String> _goiGeminiQuaEdgeFunction({
    required String systemPrompt,
    required List<Map<String, dynamic>> contents,
  }) async* {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse('$supabaseUrl/functions/v1/gemini-chat');
      final request =
          await client.postUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(
          HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.headers
          .set(HttpHeaders.authorizationHeader, 'Bearer $supabaseAnonKey');
      request.headers.set('apikey', supabaseAnonKey);
      request.add(utf8.encode(json.encode({
        'systemInstruction': systemPrompt,
        'contents': contents,
      })));

      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('Edge Function lỗi');
      }

      final luongCoTimeout = response.transform(utf8.decoder).timeout(
        const Duration(seconds: 20),
        onTimeout: (sink) {
          sink.close();
        },
      );

      await for (final doan in luongCoTimeout) {
        if (doan.isNotEmpty) yield doan;
      }
    } finally {
      client.close();
    }
  }

  Future<void> _xuLyGuiTin() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _anhDinhKemLocalPath == null) return;
    final String? anhGuiDi = _anhDinhKemLocalPath;

    // Nếu đang trả lời một tin nhắn -> lưu trích dẫn riêng để hiển thị
    // dạng "↩ Bạn đã trả lời ..." phía trên bong bóng, KHÔNG ghép vào nội dung
    String? traLoiTrichDan;
    bool? traLoiLaCuaMinh;
    if (_tinDangDuocTraLoi != null) {
      final noiDungGoc = (_tinDangDuocTraLoi!['noiDung'] ?? '').toString();
      traLoiTrichDan = noiDungGoc.length > 80
          ? '${noiDungGoc.substring(0, 80)}...'
          : noiDungGoc;
      traLoiLaCuaMinh = _tinDangDuocTraLoi!['laCuaMinh'] == true;
    }

    // --- TỰ ĐỘNG TẮT BÀN PHÍM KHI GỬI AI ---
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _danhSachTinNhan.add({
        'noiDung': text,
        'laCuaMinh': true,
        'hinhAnhLocalPath': anhGuiDi,
        'thoiGian': DateTime.now().toIso8601String(),
        if (traLoiTrichDan != null) 'traLoiTrichDan': traLoiTrichDan,
        if (traLoiLaCuaMinh != null) 'traLoiLaCuaMinh': traLoiLaCuaMinh,
      });
      _textController.clear();
      _anhDinhKemLocalPath = null;
      _tinDangDuocTraLoi = null;
      _dangTraLoi = true;
    });

    _luuLichSuChat();
    _cuonXuongCuoi();
    final thoiGianBatDau = DateTime.now();

    bool guiThanhCong = false;

    try {
      final List<Map<String, dynamic>> tinNhanTrongCuaSo =
          _danhSachTinNhan.length > _soTinNhanGuiAiToiDa
              ? _danhSachTinNhan
                  .sublist(_danhSachTinNhan.length - _soTinNhanGuiAiToiDa)
              : _danhSachTinNhan;

      final List<Map<String, dynamic>> contents = [];
      for (var msg in tinNhanTrongCuaSo) {
        if (msg['laCuaMinh'] == false &&
            (msg['noiDung'] == null || msg['noiDung'].toString().isEmpty)) {
          continue;
        }
        if (msg['laCuaMinh'] == true) {
          List<Map<String, dynamic>> parts = [];
          if (msg['noiDung'] != null && msg['noiDung'].toString().isNotEmpty) {
            final String? trichDan = msg['traLoiTrichDan'];
            final String noiDungGuiAI =
                (trichDan != null && trichDan.isNotEmpty)
                    ? '(Trả lời: "$trichDan")\n${msg['noiDung']}'
                    : msg['noiDung'];
            parts.add({'text': noiDungGuiAI});
          }
          final bool laTinCuoiCoAnh = identical(
              msg,
              tinNhanTrongCuaSo.lastWhere(
                  (m) =>
                      m['laCuaMinh'] == true &&
                      m['hinhAnhLocalPath'] != null &&
                      m['hinhAnhLocalPath'].toString().isNotEmpty,
                  orElse: () => const {}));
          if (laTinCuoiCoAnh &&
              msg['hinhAnhLocalPath'] != null &&
              msg['hinhAnhLocalPath'].toString().isNotEmpty) {
            try {
              final bytes = await File(msg['hinhAnhLocalPath']).readAsBytes();
              parts.add({
                'inlineData': {
                  'mimeType': 'image/jpeg',
                  'data': base64Encode(bytes),
                }
              });
            } catch (e) {
              debugPrint('Lỗi khi đọc/mã hóa ảnh đính kèm gửi AI: $e');
            }
          }
          if (parts.isNotEmpty) contents.add({'role': 'user', 'parts': parts});
        } else {
          if (msg['noiDung'] != null && msg['noiDung'].toString().isNotEmpty) {
            contents.add({
              'role': 'model',
              'parts': [
                {'text': msg['noiDung']}
              ]
            });
          }
        }
      }

      final thoiGianXuLy =
          DateTime.now().difference(thoiGianBatDau).inMilliseconds;
      if (thoiGianXuLy < 1500) {
        await Future.delayed(Duration(milliseconds: 1500 - thoiGianXuLy));
      }
      if (!mounted) return;

      setState(() {
        _dangTraLoi = false;
        _danhSachTinNhan.add({
          'noiDung': '',
          'laCuaMinh': false,
          'thoiGian': DateTime.now().toIso8601String()
        });
      });

      final luongPhanHoi = _goiGeminiQuaEdgeFunction(
        systemPrompt: _systemPrompt,
        contents: contents,
      );

      await for (final doanText in luongPhanHoi) {
        if (!mounted) {
          guiThanhCong = true;
          break;
        }
        setState(() {
          _danhSachTinNhan.last['noiDung'] += doanText;
        });
        _cuonXuongCuoi();
      }
      guiThanhCong = true;
      _luuLichSuChat();
    } catch (e) {
      guiThanhCong = false;
    }

    final bool boRong = _danhSachTinNhan.isNotEmpty &&
        _danhSachTinNhan.last['laCuaMinh'] == false &&
        (_danhSachTinNhan.last['noiDung'] as String? ?? '').isEmpty;

    if (!guiThanhCong || boRong) {
      if (!mounted) return;
      setState(() {
        if (boRong) {
          _danhSachTinNhan.last['noiDung'] =
              'Hệ thống AI hiện đang quá tải hoặc mất kết nối. Vui lòng thử lại sau vài phút nhé!';
        } else {
          _dangTraLoi = false;
          _danhSachTinNhan.add({
            'noiDung':
                'Hệ thống AI hiện đang quá tải hoặc mất kết nối. Vui lòng thử lại sau vài phút nhé!',
            'laCuaMinh': false,
            'thoiGian': DateTime.now().toIso8601String()
          });
        }
      });
      _luuLichSuChat();
    }
  }

  Future<void> _xuLyXoaLichSu() async {
    bool? xacNhan = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa lịch sử chat?',
            style: TextStyle(color: Theme.of(ctx).colorScheme.primary)),
        content: const Text('Toàn bộ cuộc trò chuyện sẽ bị xóa.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Xóa', style: TextStyle(color: Colors.white))),
        ],
      ),
    );
    if (xacNhan != true) return;

    for (final msg in _danhSachTinNhan) {
      final duongDanAnh = msg['hinhAnhLocalPath'];
      if (duongDanAnh != null && duongDanAnh.toString().isNotEmpty) {
        try {
          final anhCu = File(duongDanAnh.toString());
          if (await anhCu.exists()) await anhCu.delete();
        } catch (e) {
          debugPrint('Lỗi khi xóa ảnh chat cũ: $e');
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(widget.keyLuuTru);
    if (!mounted) return;
    setState(() {
      _danhSachTinNhan.clear();
      _danhSachTinNhan.add({
        'noiDung': 'Chào bạn! Cần hướng dẫn định khoản?',
        'laCuaMinh': false,
        'thoiGian': DateTime.now().toIso8601String()
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double chieuCaoManHinh = MediaQuery.of(context).size.height;
    final double chieuCaoBanPhim = MediaQuery.of(context).viewInsets.bottom;

    final double chieuCaoKhung = chieuCaoBanPhim > 0
        ? (chieuCaoManHinh * 0.85 - chieuCaoBanPhim)
            .clamp(chieuCaoManHinh * 0.4, chieuCaoManHinh * 0.85)
        : chieuCaoManHinh * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: chieuCaoBanPhim),
      child: Container(
        height: chieuCaoKhung,
        decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20), topRight: Radius.circular(20))),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Trợ lý ảo AI Kế toán',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      InkWell(
                        onTap: _xuLyXoaLichSu,
                        child: const Icon(Icons.delete_sweep,
                            color: Colors.redAccent, size: 22),
                      ),
                      const SizedBox(width: 20),
                      InkWell(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.pop(context);
                          },
                          child: const Icon(Icons.close,
                              color: Colors.white, size: 24)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: _danhSachTinNhan.length + (_dangTraLoi ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _danhSachTinNhan.length && _dangTraLoi) {
                    return const BongBongDangGo();
                  }
                  final item = _danhSachTinNhan[index];
                  return BongBongChat(
                    key: Key(item['thoiGian'] ?? index.toString()),
                    tinNhan: item['noiDung'] ?? '',
                    laCuaMinh: item['laCuaMinh'] ?? false,
                    hinhAnhLocalPath: item['hinhAnhLocalPath'],
                    traLoiTrichDan: item['traLoiTrichDan'],
                    traLoiLaCuaMinh: item['traLoiLaCuaMinh'],
                    onSwipeRight: () {
                      final textGoc = item['noiDung'] ?? '';
                      if (textGoc.isNotEmpty) {
                        FocusScope.of(context).requestFocus(_focusOTraLoi);
                        setState(() {
                          _tinDangDuocTraLoi = {
                            'noiDung': textGoc,
                            'laCuaMinh': item['laCuaMinh'] ?? false,
                          };
                        });
                      }
                    },
                  );
                },
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                  15, 15, 15, 15 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(25)),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      spreadRadius: 0,
                      offset: const Offset(0, -2),
                    )
                  ]),
              child: Column(
                children: [
                  if (_tinDangDuocTraLoi != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF232838)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 34,
                            decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(2)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Đang trả lời ${(_tinDangDuocTraLoi!['laCuaMinh'] == true) ? "chính mình" : "Trợ lý AI"}',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (_tinDangDuocTraLoi!['noiDung'] ?? '')
                                      .toString()
                                      .replaceAll('**', ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () =>
                                setState(() => _tinDangDuocTraLoi = null),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(Icons.close,
                                  size: 18,
                                  color:
                                      isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_anhDinhKemLocalPath != null)
                    Stack(
                      children: [
                        Container(
                            margin: const EdgeInsets.only(bottom: 10, left: 10),
                            height: 80,
                            width: 80,
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                image: DecorationImage(
                                    image:
                                        FileImage(File(_anhDinhKemLocalPath!)),
                                    fit: BoxFit.cover))),
                        Positioned(
                            top: -10,
                            right: -10,
                            child: IconButton(
                                icon:
                                    const Icon(Icons.cancel, color: Colors.red),
                                onPressed: () => setState(
                                    () => _anhDinhKemLocalPath = null))),
                      ],
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF232838)
                                : Colors.grey.shade100),
                        child: IconButton(
                          icon: Icon(Icons.camera_alt_rounded,
                              color: isDark
                                  ? const Color(0xFFBAE6FD)
                                  : Colors.blueGrey.shade600),
                          onPressed: () async {
                            final duongDanAnh = await chonVaLuuAnhLocal(
                                'chat_img',
                                chatLuong: 60);
                            if (duongDanAnh != null && mounted) {
                              setState(
                                  () => _anhDinhKemLocalPath = duongDanAnh);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          focusNode: _focusOTraLoi,
                          // Bổ sung 3 dòng này để khung chat tự dãn tối đa 5 dòng
                          keyboardType: TextInputType.multiline,
                          minLines: 1,
                          maxLines: 5,
                          // ----------------------------------------------------
                          decoration: InputDecoration(
                              hintText: 'Nhập câu hỏi hoặc gửi ảnh...',
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF232838)
                                  : Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 10),
                              // Cố định viền bo tròn chặn Dark Mode ghi đè
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none),
                              enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none),
                              focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE0B84C), Color(0xFFB8860B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                                color: const Color(0xFFB8860B)
                                    .withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 3)),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _xuLyGuiTin,
                            child: const Center(
                              child: Icon(Icons.send_rounded,
                                  color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// CÁC HÀM CÀI ĐẶT & HỒ SƠ
// ==========================================

Widget? boSungKhoangCachFAB(BuildContext context, Widget? fab,
    {required bool coThanhDieuHuongDuoi}) {
  if (fab == null) return null;
  if (!coThanhDieuHuongDuoi) return fab;
  return Padding(
    padding:
        EdgeInsets.only(bottom: 30 + MediaQuery.of(context).padding.bottom),
    child: fab,
  );
}

Widget dieuHuongMucBieuTuong(
  BuildContext context, {
  required IconData icon,
  required int index,
  required int currentTab,
  required VoidCallback onTap,
}) {
  final bool dangChon = currentTab == index;
  final Color mauChinh = Theme.of(context).colorScheme.primary;
  return GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      height: dangChon ? 52 : 40,
      width: dangChon ? 52 : 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dangChon ? mauChinh : Colors.transparent,
        border: dangChon
            ? Border.all(color: const Color(0xFFD4AF37), width: 2)
            : null,
        boxShadow: dangChon
            ? [
                BoxShadow(
                  color: mauChinh.withValues(alpha: 0.4),
                  blurRadius: 15,
                  spreadRadius: 3,
                ),
              ]
            : null,
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Icon(
          icon,
          key: ValueKey(dangChon),
          color: dangChon ? Colors.white : Colors.blueGrey.shade300,
          size: dangChon ? 26 : 24,
        ),
      ),
    ),
  );
}

// ==========================================
// WIDGET DÙNG CHUNG
// ==========================================

Widget xayTruongNhapLieuHienDai(
  BuildContext context, {
  required TextEditingController controller,
  required String label,
  required IconData icon,
  bool readOnly = false,
  VoidCallback? onTap,
  int maxLines = 1,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return TextField(
    controller: controller,
    readOnly: readOnly,
    onTap: onTap,
    maxLines: maxLines,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: Colors.blueAccent),
      filled: true,
      fillColor: isDark ? const Color(0xFF232838) : Colors.grey.shade100,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    ),
  );
}

class ThanhDieuHuongKinhMo extends StatelessWidget {
  final int currentTab;
  final List<IconData> danhSachIcon;
  final ValueChanged<int> onChonTab;

  const ThanhDieuHuongKinhMo({
    super.key,
    required this.currentTab,
    required this.danhSachIcon,
    required this.onChonTab,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 8,
          top: 8),
      child: ValueListenableBuilder<double>(
        valueListenable: TrangThaiUngDung.glassBlurNotifier,
        builder: (context, blurValue, child) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(35),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurValue, sigmaY: blurValue),
              child: Container(
                height: 70,
                decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(35),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.5),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.05),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      )
                    ]),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(
                    danhSachIcon.length,
                    (index) => dieuHuongMucBieuTuong(
                      context,
                      icon: danhSachIcon[index],
                      index: index,
                      currentTab: currentTab,
                      onTap: () => onChonTab(index),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

void hienThiCaiDat(BuildContext contextGoc, String taiKhoan) {
  showModalBottomSheet(
    context: contextGoc,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) {
      return Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85),
        padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Cài đặt hệ thống',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              ListTile(
                leading: Icon(Icons.badge_outlined,
                    color: Theme.of(context).colorScheme.primary),
                title: const Text('Hồ sơ thông tin'),
                subtitle: const Text('Cập nhật thẻ điện tử và chuyên ngành'),
                onTap: () {
                  Navigator.pop(context);
                  Future.delayed(const Duration(milliseconds: 200), () {
                    if (contextGoc.mounted) {
                      _hienThiHoSoThongTin(contextGoc, taiKhoan);
                    }
                  });
                },
              ),
              const Divider(),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: TrangThaiUngDung.themeNotifier,
                builder: (context, currentMode, child) {
                  final isDark = currentMode == ThemeMode.dark;
                  return SwitchListTile(
                    title: const Text('Giao diện tối (Dark Mode)'),
                    secondary: Icon(isDark ? Icons.dark_mode : Icons.light_mode,
                        color: isDark ? Colors.orange : Colors.blue),
                    value: isDark,
                    onChanged: (value) => TrangThaiUngDung.themeNotifier.value =
                        value ? ThemeMode.dark : ThemeMode.light,
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<double>(
                valueListenable: TrangThaiUngDung.textScaleNotifier,
                builder: (context, currentScale, child) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.format_size,
                                color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 15),
                            const Text('Chỉnh cỡ chữ hiển thị',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        Slider(
                          value: currentScale,
                          min: 0.8,
                          max: 1.4,
                          divisions: 6,
                          label: '${(currentScale * 100).toInt()}%',
                          activeColor: Theme.of(context).colorScheme.primary,
                          onChanged: (val) async {
                            TrangThaiUngDung.textScaleNotifier.value = val;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setDouble('app_text_scale', val);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<double>(
                valueListenable: TrangThaiUngDung.glassBlurNotifier,
                builder: (context, currentBlur, child) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.blur_on,
                                color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 15),
                            const Text('Hiệu ứng kính mờ',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        Slider(
                          value: currentBlur,
                          min: 0,
                          max: 30,
                          divisions: 6,
                          label: currentBlur.toInt().toString(),
                          activeColor: Theme.of(context).colorScheme.primary,
                          onChanged: (val) async {
                            TrangThaiUngDung.glassBlurNotifier.value = val;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setDouble('app_glass_blur', val);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<Color>(
                valueListenable: TrangThaiUngDung.accentColorNotifier,
                builder: (context, currentAccent, child) {
                  final hsv = HSVColor.fromColor(currentAccent);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.palette_outlined, color: currentAccent),
                            const SizedBox(width: 15),
                            const Text('Màu nhấn giao diện',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Hàng bấm nhanh các gam màu tương phản gợi ý sẵn
                        SizedBox(
                          height: 42,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: boGamMauTuongPhan.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final mau = boGamMauTuongPhan[index];
                              final dangChon =
                                  mau.toARGB32() == currentAccent.toARGB32();
                              return GestureDetector(
                                onTap: () async {
                                  TrangThaiUngDung.accentColorNotifier.value =
                                      mau;
                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  await prefs.setInt(
                                      'app_accent_color', mau.toARGB32());
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: mau,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: dangChon
                                          ? (Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : Colors.black87)
                                          : Colors.transparent,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                          color: mau.withValues(alpha: 0.4),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2)),
                                    ],
                                  ),
                                  child: dangChon
                                      ? const Icon(Icons.check,
                                          color: Colors.white, size: 18)
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Thanh kéo tinh chỉnh sắc độ (hue) tự do, giống kiểu
                        // thanh kéo cỡ chữ và kính mờ ở trên
                        const Row(
                          children: [
                            Icon(Icons.tune, color: Colors.grey),
                            SizedBox(width: 15),
                            Text('Tinh chỉnh sắc độ',
                                style: TextStyle(fontSize: 13)),
                          ],
                        ),
                        Slider(
                          value: hsv.hue,
                          min: 0,
                          max: 360,
                          activeColor: currentAccent,
                          label: '${hsv.hue.toInt()}°',
                          onChanged: (val) async {
                            final mauMoi = hsv
                                .withHue(val)
                                .withSaturation(0.72)
                                .withValue(0.82)
                                .toColor();
                            TrangThaiUngDung.accentColorNotifier.value = mauMoi;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setInt(
                                'app_accent_color', mauMoi.toARGB32());
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.lock_reset, color: Colors.green),
                title: const Text('Đổi mật khẩu'),
                onTap: () {
                  Navigator.pop(context);
                  Future.delayed(const Duration(milliseconds: 200), () {
                    if (contextGoc.mounted) {
                      _hienThiDoiMatKhau(contextGoc, taiKhoan);
                    }
                  });
                },
              ),
              const Divider(),
              // CHUYỂN ĐĂNG XUẤT VÀO BÁNH RĂNG CÀI ĐẶT CỦA CẬU ĐÂY NHÉ
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.redAccent),
                title: const Text('Đăng xuất',
                    style: TextStyle(
                        color: Colors.redAccent, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(context);
                  dangXuat(contextGoc);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _hienThiHoSoThongTin(BuildContext context, String taiKhoan) async {
  final prefs = await SharedPreferences.getInstance();
  final String tenHienThi = taiKhoan == 'vnuf2026admin'
      ? 'Giảng viên'
      : (prefs.getString('ten_sv_dang_nhap') ?? 'Sinh viên');
  final String sdtDaLuu =
      prefs.getString('sdt_cua_$taiKhoan') ?? 'Chưa cập nhật';
  String? avatarPath = prefs.getString('avatar_cua_$taiKhoan');
  final String jsonThongTin =
      prefs.getString('thong_tin_json_$taiKhoan') ?? '{}';
  Map<String, dynamic> thongTinMap = {};
  try {
    thongTinMap = json.decode(jsonThongTin);
  } catch (e) {
    debugPrint('Lỗi khi giải mã JSON thông tin tài khoản đã lưu: $e');
  }

  final lopController = TextEditingController(text: thongTinMap['lop'] ?? '');
  final emailController =
      TextEditingController(text: thongTinMap['email'] ?? '');
  final kyNangController =
      TextEditingController(text: thongTinMap['ky_nang'] ?? '');

  if (!context.mounted) return;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(builder: (context, setModalState) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  const Color(0xFF0EA5E9),
                                  const Color(0xFF0284C7)
                                ]
                              : [
                                  const Color(0xFF0284C7),
                                  const Color(0xFF38BDF8)
                                ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.indigo.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 5))
                        ]),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final path = await chonVaLuuAnhLocal(
                                'avatar_$taiKhoan',
                                chatLuong: 50,
                                kichThuocToiDa: 500);
                            if (path != null) {
                              final avatarCu = avatarPath;
                              if (avatarCu != null && avatarCu.isNotEmpty) {
                                try {
                                  final fileCu = File(avatarCu);
                                  if (await fileCu.exists()) {
                                    await fileCu.delete();
                                  }
                                } catch (e) {
                                  debugPrint('Lỗi khi xóa ảnh đại diện cũ: $e');
                                }
                              }
                              setModalState(() => avatarPath = path);
                              await prefs.setString(
                                  'avatar_cua_$taiKhoan', path);
                            }
                          },
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 35,
                                backgroundColor: Colors.white24,
                                backgroundImage: avatarPath != null
                                    ? FileImage(File(avatarPath!))
                                    : null,
                                child: avatarPath == null
                                    ? const Icon(Icons.person,
                                        size: 40, color: Colors.white)
                                    : null,
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                      color: Colors.orange,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white, width: 2)),
                                  child: const Icon(Icons.camera_alt,
                                      size: 12, color: Colors.white),
                                ),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tenHienThi,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text('Mã định danh: $taiKhoan',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12)),
                              )
                            ],
                          ),
                        )
                      ],
                    ),
                  ),
                  const SizedBox(height: 25),
                  _buildTextFieldCard(Icons.phone, 'Số điện thoại', sdtDaLuu,
                      context: context, readOnly: true),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(
                      Icons.school, 'Lớp / Chuyên ngành', 'VD: Kế toán K67',
                      context: context, controller: lopController),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(Icons.email, 'Email liên hệ',
                      'VD: sv@student.vnuf.edu.vn',
                      context: context, controller: emailController),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(Icons.star_border, 'Kỹ năng phần mềm',
                      'VD: Misa, Excel, SAP...',
                      context: context, controller: kyNangController),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.sync, color: Colors.white),
                      label: const Text('Đồng bộ Hồ sơ điện tử',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.primary,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10))),
                      onPressed: () async {
                        final thongTinMoi = {
                          'lop': lopController.text.trim(),
                          'email': emailController.text.trim(),
                          'ky_nang': kyNangController.text.trim(),
                        };
                        await prefs.setString('thong_tin_json_$taiKhoan',
                            json.encode(thongTinMoi));
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(
                          content:
                              Text('Đã cập nhật Hồ sơ điện tử thành công!'),
                          backgroundColor: Colors.green,
                          behavior: SnackBarBehavior.floating,
                        ));
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      });
    },
  ).then((_) {
    lopController.dispose();
    emailController.dispose();
    kyNangController.dispose();
  });
}

Widget _buildTextFieldCard(IconData icon, String label, String hint,
    {TextEditingController? controller,
    bool readOnly = false,
    required BuildContext context}) {
  return TextField(
    controller: controller,
    readOnly: readOnly,
    style: TextStyle(color: readOnly ? Colors.grey : null),
    decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
        prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
        filled: true,
        fillColor: readOnly
            ? (Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF232838)
                : Colors.grey.withValues(alpha: 0.1))
            : Colors.transparent,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(vertical: 16)),
  );
}

void _hienThiDoiMatKhau(BuildContext contextGoc, String taiKhoan) {
  final mkCuController = TextEditingController();
  final mkMoiController = TextEditingController();
  final navigatorGoc = Navigator.of(contextGoc, rootNavigator: true);
  final messengerGoc = ScaffoldMessenger.of(contextGoc);
  showDialog<void>(
    context: contextGoc,
    builder: (ctx) => AlertDialog(
      title: Text('Đổi mật khẩu an toàn',
          style: TextStyle(
              color: Theme.of(ctx).colorScheme.primary,
              fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              controller: mkCuController,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Mật khẩu cũ', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
              controller: mkMoiController,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Mật khẩu mới', border: OutlineInputBorder())),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.primary),
          onPressed: () async {
            final prefs = await SharedPreferences.getInstance();
            final mkDaHash = await KetSatBaoMat.doc('mat_khau_cua_$taiKhoan');
            final saltDaLuu = await KetSatBaoMat.doc('salt_cua_$taiKhoan');
            final String mkMacDinh =
                (taiKhoan == 'vnuf2026admin') ? 'admin' : taiKhoan;

            if (!kiemTraMatKhau(
                mkCuController.text, mkDaHash, saltDaLuu, mkMacDinh)) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Mật khẩu cũ không chính xác!'),
                  backgroundColor: Colors.red));
              return;
            }
            if (mkMoiController.text.length < 4) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Mật khẩu mới cần tối thiểu 4 ký tự!'),
                  backgroundColor: Colors.red));
              return;
            }
            final ketQua = await goiEdgeFunctionTaiKhoan({
              'action': 'dat_mat_khau',
              'tai_khoan': taiKhoan,
              'mat_khau_moi': mkMoiController.text,
            });
            if (ketQua == null || ketQua['thanh_cong'] != true) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Không đổi được mật khẩu — cần có mạng.'),
                  backgroundColor: Colors.red));
              return;
            }
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            messengerGoc.showSnackBar(const SnackBar(
              content: Text('Đổi mật khẩu thành công! Hãy đăng nhập lại.'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ));
            await prefs.remove('ma_sv_dang_nhap');
            await prefs.remove('ten_sv_dang_nhap');
            await KetSatBaoMat.xoa('is_saved_password');
            await KetSatBaoMat.xoa('saved_username');
            await KetSatBaoMat.xoa('saved_role');
            await KetSatBaoMat.xoa('saved_password');
            await KetSatBaoMat.xoa('mat_khau_cua_$taiKhoan');
            await KetSatBaoMat.xoa('salt_cua_$taiKhoan');
            await Future.delayed(const Duration(seconds: 2));
            navigatorGoc.pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const TrangDangNhap()),
                (route) => false);
          },
          child:
              const Text('Lưu thay đổi', style: TextStyle(color: Colors.white)),
        )
      ],
    ),
  ).then((_) {
    mkCuController.dispose();
    mkMoiController.dispose();
  });
}

// ==========================================
// 1. TRANG ĐĂNG NHẬP
// ==========================================
// Khung "huy hiệu kính" bọc lấy ảnh logo trường: nền kính mờ + viền trắng
// mảnh + quầng sáng lan tỏa phía sau, dùng đúng chất liệu (blur, alpha,
// border) như card đăng nhập bên dưới, để logo hòa vào nền gradient thay
// vì là một tấm ảnh dán đè lên trên.
// ---- Các mốc thời gian (0..1) chia vòng lặp hoạt hình thành từng giai
// đoạn: nước dâng đầy -> người bơi xuống mở nắp -> nước thoát hết -> người
// bơi vào đóng nắp -> nghỉ một nhịp ngắn rồi lặp lại từ đầu. Giai đoạn dâng
// và thoát nước được kéo dài tỉ lệ (so với các giai đoạn còn lại) để chuyển
// động chậm rãi, dễ quan sát hơn thay vì trôi qua quá nhanh. ----
const double _tDayXong = 0.50; // nước dâng đầy xong (chậm hơn trước)
const double _tToiNap = 0.56; // người bơi xuống tới nắp
const double _tMoNapXong = 0.60; // mở nắp xong, nước bắt đầu thoát
const double _tThoatXong = 0.90; // nước thoát hết (chậm hơn trước)
const double _tToiNapLanHai = 0.95; // người bơi vào lại tới nắp
const double _tDongNapXong = 0.99; // đóng nắp xong

// Hàm làm mượt chuyển động (smoothstep) thay cho chuyển động tuyến tính khô
// cứng, dùng chung cho cả mực nước lẫn góc mở nắp và vị trí người bơi.
double _lamMuot(double x) {
  final double c = x.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

// Mực nước (0..1) tại thời điểm t trong vòng lặp.
double _mucNuocTaiT(double t) {
  if (t <= _tDayXong) return _lamMuot(t / _tDayXong);
  if (t <= _tMoNapXong) return 1.0; // đầy, giữ nguyên trong lúc mở nắp
  if (t <= _tThoatXong) {
    return 1.0 - _lamMuot((t - _tMoNapXong) / (_tThoatXong - _tMoNapXong));
  }
  return 0.0; // đã cạn, giữ nguyên trong lúc đóng nắp
}

// Độ mở của nắp cống (0 = đóng khít, 1 = mở hết) tại thời điểm t.
double _doMoNapTaiT(double t) {
  if (t <= _tToiNap) return 0.0;
  if (t <= _tMoNapXong) {
    return _lamMuot((t - _tToiNap) / (_tMoNapXong - _tToiNap));
  }
  if (t <= _tToiNapLanHai) return 1.0; // mở suốt lúc nước thoát
  if (t <= _tDongNapXong) {
    return 1.0 -
        _lamMuot((t - _tToiNapLanHai) / (_tDongNapXong - _tToiNapLanHai));
  }
  return 0.0;
}

// Vẽ một người bơi cách điệu tối giản: đầu tròn + thân thuôn + 2 nét tay,
// xoay theo hướng bơi. viTri là tâm thân người, gocRad là hướng bơi.
void _veNguoiBoi(
    Canvas canvas, Offset viTri, double gocRad, double doDam, double coDo) {
  if (doDam <= 0.01) return;
  canvas.save();
  canvas.translate(viTri.dx, viTri.dy);
  canvas.rotate(gocRad);
  canvas.scale(coDo);
  final Paint son = Paint()
    ..color = Colors.white.withValues(alpha: doDam)
    ..style = PaintingStyle.fill;
  final Paint netNguoi = Paint()
    ..color = Colors.white.withValues(alpha: doDam)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round;
  // Thân người: hình thuôn nằm dọc theo hướng bơi.
  canvas.drawOval(const Rect.fromLTWH(-3.2, -8, 6.4, 12), son);
  // Đầu.
  canvas.drawCircle(const Offset(0, -10), 3.4, son);
  // Hai tay đang sải bơi (vẽ 2 cung cong đối xứng).
  final Path tayTrai = Path()
    ..moveTo(-2, -4)
    ..quadraticBezierTo(-10, -6, -9, 2);
  final Path tayPhai = Path()
    ..moveTo(2, -4)
    ..quadraticBezierTo(10, -2, 8, 6);
  canvas.drawPath(tayTrai, netNguoi);
  canvas.drawPath(tayPhai, netNguoi);
  // Chân đang đạp nước.
  final Path chan = Path()
    ..moveTo(-1.5, 4)
    ..quadraticBezierTo(-4, 9, -2, 13);
  final Path chanHai = Path()
    ..moveTo(1.5, 4)
    ..quadraticBezierTo(4, 9, 2, 13);
  canvas.drawPath(chan, netNguoi);
  canvas.drawPath(chanHai, netNguoi);
  canvas.restore();
}

// Vẽ nắp cống và lỗ thoát nước ở đáy khung. doMoNap 0..1 quyết định nắp
// đóng khít hay bật mở lộ lỗ thoát; dùng phép co bề ngang để giả lập nắp
// đang lật mở (giống bản lề) mà không cần dựng khối 3D thật sự.
void _veNapCong(Canvas canvas, Offset loThoat, double doMoNap) {
  const double rongNap = 20.0;
  const double caoNap = 5.0;
  // Lỗ thoát: chấm tối, chỉ thấy rõ khi nắp đã hé mở.
  canvas.drawOval(
    Rect.fromCenter(center: loThoat, width: 13, height: 6),
    Paint()..color = Colors.black.withValues(alpha: 0.32 * doMoNap),
  );
  // Nắp: co hẹp bề ngang theo góc mở (mô phỏng lật lên), đồng thời nhấc
  // lên cao hơn lỗ khi mở.
  final double gocRad = doMoNap * (pi / 2 - 0.12);
  final double rongHienTai = rongNap * cos(gocRad).clamp(0.08, 1.0);
  final double nhacLen = 6.0 * doMoNap;
  canvas.save();
  canvas.translate(loThoat.dx, loThoat.dy - nhacLen);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: rongHienTai, height: caoNap),
      const Radius.circular(2.5),
    ),
    Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.fill,
  );
  canvas.restore();
}

// Vệt xoáy nhỏ quanh lỗ thoát khi nước đang chảy ra, tăng cảm giác "nước
// đang rút" thay vì mực nước tự nhiên biến mất.
void _veXoayNuocThoat(
    Canvas canvas, Offset loThoat, double gocXoay, double doDam) {
  if (doDam <= 0.01) return;
  final Paint net = Paint()
    ..color = Colors.white.withValues(alpha: doDam * 0.7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;
  for (int i = 0; i < 3; i++) {
    final double goc = gocXoay + i * (2 * pi / 3);
    final Rect vungCung = Rect.fromCenter(
        center: loThoat, width: 16 + i * 3, height: 8 + i * 1.5);
    canvas.drawArc(vungCung, goc, 1.6, false, net);
  }
}

class _VeMatNuocDangDay extends CustomPainter {
  final double t; // 0..1, tiến trình toàn bộ vòng lặp hoạt hình
  final double phaSong; // pha sóng, chạy liên tục để mặt nước gợn sóng

  _VeMatNuocDangDay({required this.t, required this.phaSong});

  @override
  void paint(Canvas canvas, Size size) {
    final double mucNuoc = _mucNuocTaiT(t);
    final double doMoNap = _doMoNapTaiT(t);
    final Offset loThoat = Offset(size.width / 2, size.height - 9);

    // ----- Vẽ khối nước (nếu còn nước) -----
    if (mucNuoc > 0.003) {
      const double bienDoSong = 5.0;
      final double yNen = size.height * (1 - mucNuoc);
      final Path duong = Path()..moveTo(0, yNen);
      const double buoc = 4.0;
      for (double x = 0; x <= size.width; x += buoc) {
        final double y = yNen +
            sin((x / size.width * 2 * pi) + phaSong) * bienDoSong * mucNuoc;
        duong.lineTo(x, y);
      }
      duong
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      // Nước màu trắng, hơi trong suốt để logo phía dưới vẫn còn thấy được.
      canvas.drawPath(
          duong, Paint()..color = Colors.white.withValues(alpha: 0.55));
      // Viền mặt nước sáng rõ hơn, làm nổi bật đường gợn sóng.
      final Path vienSong = Path()..moveTo(0, yNen);
      for (double x = 0; x <= size.width; x += buoc) {
        final double y = yNen +
            sin((x / size.width * 2 * pi) + phaSong) * bienDoSong * mucNuoc;
        vienSong.lineTo(x, y);
      }
      canvas.drawPath(
        vienSong,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // ----- Giọt nước rơi trong lúc mực nước còn đang dâng -----
    if (t <= _tDayXong) {
      final double yNenHienTai = size.height * (1 - mucNuoc);
      if (yNenHienTai > 6) {
        const List<double> viTriX = [0.32, 0.52, 0.7];
        for (int i = 0; i < viTriX.length; i++) {
          final double chuKy = (t * 3.0 + i * 0.33) % 1.0;
          final double y = chuKy * yNenHienTai;
          final double x = viTriX[i] * size.width;
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 5.5, height: 11),
            Paint()..color = Colors.white.withValues(alpha: 0.85),
          );
        }
      }
    }

    // ----- Nắp cống + lỗ thoát, luôn hiển thị ở đáy khung -----
    _veNapCong(canvas, loThoat, doMoNap);

    // ----- Xoáy nước khi đang thoát -----
    if (t > _tMoNapXong && t <= _tThoatXong) {
      _veXoayNuocThoat(canvas, loThoat, t * 14, doMoNap);
    }

    // ----- Người bơi xuống mở nắp -----
    if (t > _tDayXong && t <= _tMoNapXong + 0.02) {
      final double tienTrinh =
          _lamMuot(((t - _tDayXong) / (_tToiNap - _tDayXong)).clamp(0.0, 1.0));
      final double yBatDau = size.height * 0.16;
      final double y = yBatDau + (loThoat.dy - 14 - yBatDau) * tienTrinh;
      final double x = size.width / 2 + sin(t * 30) * 6;
      _veNguoiBoi(canvas, Offset(x, y), pi / 2 + sin(t * 10) * 0.15, 0.9, 1.0);
    }

    // ----- Người bơi vào đóng nắp -----
    if (t > _tThoatXong && t <= _tDongNapXong + 0.02) {
      final double bienMat = t > _tDongNapXong
          ? 1.0 - ((t - _tDongNapXong) / 0.02).clamp(0.0, 1.0)
          : 1.0;
      final double xuatHien = _lamMuot(
          ((t - _tThoatXong) / (_tToiNapLanHai - _tThoatXong)).clamp(0.0, 1.0));
      final double yBatDau = size.height * 0.5;
      final double y = yBatDau + (loThoat.dy - 14 - yBatDau) * xuatHien;
      final double x = size.width / 2 + sin(t * 30) * 5;
      _veNguoiBoi(canvas, Offset(x, y), -pi / 2 + sin(t * 10) * 0.15,
          0.9 * bienMat, 1.0);
    }
  }

  @override
  bool shouldRepaint(covariant _VeMatNuocDangDay oldDelegate) =>
      oldDelegate.t != t || oldDelegate.phaSong != phaSong;
}

class _KhungLogoKinhMo extends StatefulWidget {
  const _KhungLogoKinhMo();
  @override
  State<_KhungLogoKinhMo> createState() => _KhungLogoKinhMoState();
}

class _KhungLogoKinhMoState extends State<_KhungLogoKinhMo>
    with TickerProviderStateMixin {
  late final AnimationController _vongLap; // tiến trình toàn bộ kịch bản, lặp
  late final AnimationController _gonSong; // chuyển động gợn sóng liên tục

  @override
  void initState() {
    super.initState();
    // Kịch bản đủ dài để người dùng kịp nhìn thấy từng giai đoạn: nước dâng
    // đầy -> người bơi mở nắp -> nước thoát -> người đóng nắp -> nghỉ ngắn.
    _vongLap = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 13000),
    )..repeat();
    _gonSong = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _vongLap.dispose();
    _gonSong.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<double>(
      valueListenable: TrangThaiUngDung.glassBlurNotifier,
      builder: (context, blurValue, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            // Quầng sáng mờ lan tỏa phía sau, làm mềm biên giữa logo và nền.
            Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.28),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
            // Huy hiệu kính mờ - dùng đúng độ trong suốt như card form bên
            // dưới (0.08 dark / 0.18 light) để thấy xuyên được gradient nền.
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                    sigmaX: blurValue * 0.6, sigmaY: blurValue * 0.6),
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Kịch bản: nước dâng đầy -> người bơi mở nắp thoát
                      // nước -> nước rút cạn -> người bơi vào đóng nắp lại.
                      Positioned.fill(
                        child: ClipOval(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_vongLap, _gonSong]),
                            builder: (context, _) {
                              return CustomPaint(
                                painter: _VeMatNuocDangDay(
                                  t: _vongLap.value,
                                  phaSong: _gonSong.value * 2 * pi,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      // Logo luôn hiển thị rõ trên lớp nước.
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Image.asset(
                          'assets/images/vnuf_logo-removebg-preview.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.account_balance,
                              size: 60,
                              color: Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ==========================================
// Ô CHỌN VAI TRÒ (SINH VIÊN / GIẢNG VIÊN) - KÍNH MỜ, BO GÓC
// ==========================================
// Thay cho DropdownButton mặc định của Flutter (vuông vức, không tùy biến
// được lớp phủ khi "sổ ra"), widget này tự vẽ menu bật lên ngay bên dưới ô
// chọn bằng OverlayEntry + CompositedTransformFollower, có bo góc và hiệu
// ứng kính mờ (BackdropFilter) đồng bộ với phong cách card đăng nhập/huy
// hiệu logo phía trên.
class _ChonVaiTroKinhMo extends StatefulWidget {
  final String giaTri;
  final ValueChanged<String> onChon;
  final Color mauChu;
  final Color mainColor;
  final bool isDark;

  const _ChonVaiTroKinhMo({
    required this.giaTri,
    required this.onChon,
    required this.mauChu,
    required this.mainColor,
    required this.isDark,
  });

  @override
  State<_ChonVaiTroKinhMo> createState() => _ChonVaiTroKinhMoState();
}

class _ChonVaiTroKinhMoState extends State<_ChonVaiTroKinhMo> {
  final LayerLink _lienKet = LayerLink();
  OverlayEntry? _lopPhu;
  bool _dangMo = false;

  static const List<String> _cacTuyChon = ['Sinh viên', 'Giảng viên'];

  @override
  void dispose() {
    _lopPhu?.remove();
    _lopPhu = null;
    super.dispose();
  }

  void _dongMenu() {
    _lopPhu?.remove();
    _lopPhu = null;
    if (mounted) setState(() => _dangMo = false);
  }

  void _moMenu() {
    final RenderBox? hop = context.findRenderObject() as RenderBox?;
    if (hop == null) return;
    final double rong = hop.size.width;

    _lopPhu = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            // Lớp phủ trong suốt để bắt sự kiện chạm ra ngoài, tự đóng menu.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dongMenu,
              ),
            ),
            CompositedTransformFollower(
              link: _lienKet,
              showWhenUnlinked: false,
              offset: Offset(0, hop.size.height + 8),
              child: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: rong,
                  child: ValueListenableBuilder<double>(
                    valueListenable: TrangThaiUngDung.glassBlurNotifier,
                    builder: (context, blurValue, child) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: blurValue, sigmaY: blurValue),
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF1B1F2C).withValues(alpha: 0.85)
                            : Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: _cacTuyChon.map((tuyChon) {
                          final bool dangChon = tuyChon == widget.giaTri;
                          return InkWell(
                            onTap: () {
                              widget.onChon(tuyChon);
                              _dongMenu();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: dangChon
                                    ? widget.mainColor.withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    tuyChon == 'Sinh viên'
                                        ? Icons.school_outlined
                                        : Icons.badge_outlined,
                                    size: 18,
                                    color: widget.mauChu,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      tuyChon,
                                      style: TextStyle(
                                        color: widget.mauChu,
                                        fontWeight: dangChon
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (dangChon)
                                    Icon(Icons.check_rounded,
                                        size: 18, color: widget.mauChu),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_lopPhu!);
    setState(() => _dangMo = true);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _lienKet,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _dangMo ? _dongMenu() : _moMenu(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              color: widget.mauChu.withValues(alpha: 0.12),
              border: Border.all(color: widget.mauChu.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  widget.giaTri == 'Sinh viên'
                      ? Icons.school_outlined
                      : Icons.badge_outlined,
                  size: 18,
                  color: widget.mauChu,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.giaTri,
                    style: TextStyle(
                        color: widget.mauChu, fontWeight: FontWeight.w600),
                  ),
                ),
                AnimatedRotation(
                  turns: _dangMo ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Icons.expand_more_rounded, color: widget.mauChu),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TrangDangNhap extends StatefulWidget {
  const TrangDangNhap({super.key});
  @override
  State<TrangDangNhap> createState() => _TrangDangNhapState();
}

class _TrangDangNhapState extends State<TrangDangNhap> {
  String vaiTroDuocChon = 'Sinh viên';
  final _taiKhoanController = TextEditingController();
  final _matKhauController = TextEditingController();
  bool _luuMatKhau = false;

  @override
  void initState() {
    super.initState();
    _taiThongTinDaLuu();
  }

  @override
  void dispose() {
    _taiKhoanController.dispose();
    _matKhauController.dispose();
    super.dispose();
  }

  Future<void> _taiThongTinDaLuu() async {
    final bool isSaved = (await KetSatBaoMat.doc('is_saved_password')) == '1';
    if (isSaved) {
      final vaiTroDaLuu = await KetSatBaoMat.doc('saved_role');
      final taiKhoanDaLuu = await KetSatBaoMat.doc('saved_username');
      final matKhauDaLuu = await KetSatBaoMat.doc('saved_password');
      if (!mounted) return;
      setState(() {
        _luuMatKhau = true;
        vaiTroDuocChon = vaiTroDaLuu ?? 'Sinh viên';
        _taiKhoanController.text = taiKhoanDaLuu ?? '';
        _matKhauController.text = matKhauDaLuu ?? '';
      });
    }
  }

  Future<void> _xuLyLuuMatKhauThanhCong(String taiKhoan, String matKhau) async {
    if (_luuMatKhau) {
      await KetSatBaoMat.luu('is_saved_password', '1');
      await KetSatBaoMat.luu('saved_username', taiKhoan);
      await KetSatBaoMat.luu('saved_role', vaiTroDuocChon);
      await KetSatBaoMat.luu('saved_password', matKhau);
    } else {
      await KetSatBaoMat.xoa('is_saved_password');
      await KetSatBaoMat.xoa('saved_username');
      await KetSatBaoMat.xoa('saved_role');
      await KetSatBaoMat.xoa('saved_password');
    }
  }

  void _hienThiThietLapLanDau(
      String taiKhoan, String tenNguoiDung, bool laGiangVien) {
    final sdtController = TextEditingController();
    final mkMoiController = TextEditingController();
    final mkXacNhanController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Bảo mật tài khoản',
              style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: Theme.of(ctx).brightness == Brightness.dark
                          ? Colors.orange.withValues(alpha: 0.1)
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.5))),
                  child: const Text(
                      'Vì đây là lần đăng nhập đầu tiên, bạn bắt buộc phải đổi mật khẩu và cấp SĐT.',
                      style:
                          TextStyle(fontSize: 13, color: Colors.orangeAccent)),
                ),
                const SizedBox(height: 15),
                TextField(
                    controller: sdtController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Số điện thoại',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: mkMoiController,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Mật khẩu mới',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: mkXacNhanController,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Xác nhận mật khẩu mới',
                        border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy & Thoát',
                    style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.primary),
              onPressed: () async {
                final sdt = sdtController.text.trim();
                final mkMoi = mkMoiController.text;

                if (!RegExp(r'^[0-9]{10,}$').hasMatch(sdt)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Số điện thoại không hợp lệ!'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (mkMoi.length < 4) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Mật khẩu cần tối thiểu 4 ký tự!'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (mkMoi != mkXacNhanController.text) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Mật khẩu xác nhận không khớp!'),
                      backgroundColor: Colors.red));
                  return;
                }

                final ketQua = await goiEdgeFunctionTaiKhoan({
                  'action': 'dat_mat_khau',
                  'tai_khoan': taiKhoan,
                  'mat_khau_moi': mkMoi,
                  'sdt': sdt,
                });
                if (ketQua == null || ketQua['thanh_cong'] != true) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Cần có mạng để thiết lập lần đầu.'),
                      backgroundColor: Colors.red));
                  return;
                }

                final prefs = await SharedPreferences.getInstance();
                final saltCucBo = taoSalt();
                await prefs.setString('sdt_cua_$taiKhoan', sdt);
                await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
                await KetSatBaoMat.luu(
                    'mat_khau_cua_$taiKhoan', hashMatKhau(mkMoi, saltCucBo));
                await _xuLyLuuMatKhauThanhCong(taiKhoan, mkMoi);

                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!context.mounted) return;

                if (laGiangVien) {
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const DashboardGiangVien()));
                } else {
                  await prefs.setString('ma_sv_dang_nhap', taiKhoan);
                  await prefs.setString('ten_sv_dang_nhap', tenNguoiDung);
                  if (!context.mounted) return;
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (context) =>
                              DashboardSinhVien(tenSinhVien: tenNguoiDung)));
                }
              },
              child: const Text('Lưu & Đăng nhập',
                  style: TextStyle(color: Colors.white)),
            )
          ],
        ),
      ),
    ).then((_) {
      sdtController.dispose();
      mkMoiController.dispose();
      mkXacNhanController.dispose();
    });
  }

  void _hienThiQuenMatKhau(BuildContext context) {
    final taiKhoanKhueyPhucController = TextEditingController();
    final otpController = TextEditingController();
    final mkMoiController = TextEditingController();
    final mkXacNhanController = TextEditingController();
    bool daGuiOTP = false;
    String sdtBaoMat = '';
    String otpThat = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, setStateDialog) {
        return AlertDialog(
          title: Text(
              daGuiOTP ? 'Xác thực & Đổi mật khẩu' : 'Khôi phục mật khẩu',
              style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!daGuiOTP) ...[
                  const Text('Nhập Mã SV / Tài khoản để nhận mã OTP.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 15),
                  TextField(
                      controller: taiKhoanKhueyPhucController,
                      decoration: const InputDecoration(
                          labelText: 'Nhập Tài khoản',
                          border: OutlineInputBorder())),
                ] else ...[
                  Text('Mã xác thực gửi tới số: $sdtBaoMat',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 13,
                          color: Colors.green,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 15),
                  TextField(
                      controller: otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                          labelText: 'Nhập mã OTP',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(
                      controller: mkMoiController,
                      obscureText: true,
                      decoration: const InputDecoration(
                          labelText: 'Mật khẩu mới',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(
                      controller: mkXacNhanController,
                      obscureText: true,
                      decoration: const InputDecoration(
                          labelText: 'Xác nhận mật khẩu mới',
                          border: OutlineInputBorder())),
                ]
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.primary),
              onPressed: () async {
                final tk = taiKhoanKhueyPhucController.text.trim();
                if (!daGuiOTP) {
                  if (tk.isEmpty) return;
                  final ketQua = await goiEdgeFunctionTaiKhoan(
                      {'action': 'lay_sdt_an', 'tai_khoan': tk});
                  if (!context.mounted) return;
                  if (ketQua == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Cần có mạng để khôi phục mật khẩu!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  if (ketQua['ton_tai'] != true) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Tài khoản chưa thiết lập SĐT!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  otpThat = (100000 + Random().nextInt(900000)).toString();
                  setStateDialog(() {
                    sdtBaoMat = ketQua['sdt_an'] as String? ?? '';
                    daGuiOTP = true;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('(Demo) Mã OTP của bạn là: $otpThat'),
                      backgroundColor: Colors.blueGrey,
                      duration: const Duration(seconds: 6)));
                  return;
                }
                if (daGuiOTP) {
                  final otp = otpController.text.trim();
                  final mkMoi = mkMoiController.text;
                  final mkXacNhan = mkXacNhanController.text;
                  if (otp != otpThat) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Mã OTP không chính xác!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  if (mkMoi.length < 4) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Mật khẩu cần tối thiểu 4 ký tự!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  if (mkMoi != mkXacNhan) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Mật khẩu xác nhận không khớp!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  final ketQuaDat = await goiEdgeFunctionTaiKhoan({
                    'action': 'dat_mat_khau',
                    'tai_khoan': tk,
                    'mat_khau_moi': mkMoi,
                  });
                  if (!context.mounted) return;
                  if (ketQuaDat == null || ketQuaDat['thanh_cong'] != true) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Không đặt được mật khẩu mới.'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  final prefs = await SharedPreferences.getInstance();
                  await KetSatBaoMat.xoa('is_saved_password');
                  await prefs.remove('sai_pass_count_$tk');
                  await KetSatBaoMat.xoa('mat_khau_cua_$tk');
                  await KetSatBaoMat.xoa('salt_cua_$tk');
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Khôi phục thành công! Hãy đăng nhập lại.'),
                      backgroundColor: Colors.green));
                }
              },
              child: Text(daGuiOTP ? 'Đổi mật khẩu' : 'Gửi mã OTP',
                  style: const TextStyle(color: Colors.white)),
            )
          ],
        );
      }),
    ).then((_) {
      taiKhoanKhueyPhucController.dispose();
      otpController.dispose();
      mkMoiController.dispose();
      mkXacNhanController.dispose();
    });
  }

  void xuLyDangNhap() async {
    final taiKhoan = _taiKhoanController.text.trim();
    final matKhau = _matKhauController.text.trim();

    if (taiKhoan.isEmpty || matKhau.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Vui lòng nhập đầy đủ thông tin!'),
          backgroundColor: Colors.red));
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    if (vaiTroDuocChon == 'Giảng viên' && taiKhoan != 'vnuf2026admin') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'),
          backgroundColor: Colors.red));
      return;
    }

    final ketQua = await goiEdgeFunctionTaiKhoan(
        {'action': 'dang_nhap', 'tai_khoan': taiKhoan, 'mat_khau': matKhau});
    if (!mounted) return;

    bool matKhauDung;
    bool taiKhoanBiKhoa = false;
    bool chuaTungThietLap = false;

    if (ketQua != null) {
      final ketQuaChuoi = ketQua['ket_qua'] as String?;
      if (ketQuaChuoi == 'khoa') {
        taiKhoanBiKhoa = true;
        matKhauDung = false;
      } else if (ketQuaChuoi == 'dung') {
        matKhauDung = true;
        await prefs.remove('sai_pass_count_$taiKhoan');
      } else if (ketQuaChuoi == 'chua_co') {
        chuaTungThietLap = true;
        final mkMacDinh = (vaiTroDuocChon == 'Giảng viên') ? 'admin' : taiKhoan;
        matKhauDung = matKhau == mkMacDinh;
      } else {
        matKhauDung = false;
        if (ketQua['so_lan_sai'] != null) {
          await prefs.setInt(
              'sai_pass_count_$taiKhoan', ketQua['so_lan_sai'] as int);
        }
      }
    } else {
      int soLanSai = prefs.getInt('sai_pass_count_$taiKhoan') ?? 0;
      if (soLanSai >= 5) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Tài khoản đã bị khóa cục bộ!'),
            backgroundColor: Colors.red));
        return;
      }
      final mkDaDoiCucBo = await KetSatBaoMat.doc('mat_khau_cua_$taiKhoan');
      final saltDaLuuCucBo = await KetSatBaoMat.doc('salt_cua_$taiKhoan');
      if (mkDaDoiCucBo == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Cần có mạng cho lần đăng nhập đầu tiên!'),
            backgroundColor: Colors.red));
        return;
      }
      final mkMacDinh = (vaiTroDuocChon == 'Giảng viên') ? 'admin' : taiKhoan;
      matKhauDung =
          kiemTraMatKhau(matKhau, mkDaDoiCucBo, saltDaLuuCucBo, mkMacDinh);
      if (!matKhauDung) {
        soLanSai++;
        await prefs.setInt('sai_pass_count_$taiKhoan', soLanSai);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sai tài khoản hoặc mật khẩu offline!'),
            backgroundColor: Colors.orange));
        return;
      }
      await prefs.remove('sai_pass_count_$taiKhoan');
    }

    if (taiKhoanBiKhoa) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Tài khoản này đã bị khóa!'),
          backgroundColor: Colors.red));
      return;
    }

    if (!matKhauDung) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'),
          backgroundColor: Colors.orange));
      return;
    }

    if (vaiTroDuocChon == 'Giảng viên') {
      if (chuaTungThietLap) {
        _hienThiThietLapLanDau(taiKhoan, 'Giảng viên', true);
        return;
      }
      final saltCucBo = taoSalt();
      await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
      await KetSatBaoMat.luu(
          'mat_khau_cua_$taiKhoan', hashMatKhau(matKhau, saltCucBo));
      await _xuLyLuuMatKhauThanhCong(taiKhoan, matKhau);
      if (!mounted) return;
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (context) => const DashboardGiangVien()));
    } else {
      String duLieuSV = '';
      try {
        duLieuSV =
            await rootBundle.loadString('assets/data/tai_khoan_sinh_vien.json');
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Lỗi hệ thống: Không tải được danh sách sinh viên!'),
            backgroundColor: Colors.red));
        return;
      }
      final List<dynamic> danhSachJson = json.decode(duLieuSV);
      bool dangNhapThanhCong = false;
      String tenTimThay = '';
      for (var sv in danhSachJson) {
        String maSVHienTai =
            sv['ma_sinh_vien']?.toString() ?? sv['maSV'] ?? sv['ma_sv'] ?? '';
        if (maSVHienTai.toString() == taiKhoan) {
          dangNhapThanhCong = true;
          tenTimThay =
              sv['ho_va_ten'] ?? sv['hoTen'] ?? sv['ten'] ?? 'Sinh viên';
          break;
        }
      }

      if (!mounted) return;
      if (dangNhapThanhCong) {
        if (chuaTungThietLap) {
          _hienThiThietLapLanDau(taiKhoan, tenTimThay, false);
          return;
        }
        final saltCucBo = taoSalt();
        await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
        await KetSatBaoMat.luu(
            'mat_khau_cua_$taiKhoan', hashMatKhau(matKhau, saltCucBo));
        await _xuLyLuuMatKhauThanhCong(taiKhoan, matKhau);
        await prefs.setString('ma_sv_dang_nhap', taiKhoan);
        await prefs.setString('ten_sv_dang_nhap', tenTimThay);
        if (!mounted) return;
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(
                builder: (context) =>
                    DashboardSinhVien(tenSinhVien: tenTimThay)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Mã sinh viên này không có trong danh sách!'),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mainColor = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Màu chữ/icon luôn tương phản tốt với accent color hiện tại, dù người
    // dùng đổi accent thành tông sáng hay tối trong Cài đặt.
    final Color mauChu = mauChuTuongPhan(mainColor);
    final Color mauChuDauTich = mauChuTuongPhan(mauChu);
    final Color mauChuNutDangNhap = mauDamHoaNeuQuaSang(mainColor);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    const Color(0xFF0B1220),
                    Color.lerp(mainColor, Colors.black, 0.75)!,
                    const Color(0xFF12141C),
                  ]
                : [
                    Color.lerp(mainColor, Colors.black, 0.55)!,
                    mainColor,
                    Color.lerp(mainColor, Colors.white, 0.55)!,
                  ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 56),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _KhungLogoKinhMo(),
                  const SizedBox(height: 22),
                  // ==== KHỐI KÍNH MỜ (GLASSMORPHISM) BỌC FORM ĐĂNG NHẬP ====
                  ValueListenableBuilder<double>(
                    valueListenable: TrangThaiUngDung.glassBlurNotifier,
                    builder: (context, blurValue, child) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: blurValue, sigmaY: blurValue),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 30,
                                  offset: const Offset(0, 15),
                                ),
                              ],
                            ),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ChonVaiTroKinhMo(
                          giaTri: vaiTroDuocChon,
                          onChon: (val) => setState(() => vaiTroDuocChon = val),
                          mauChu: mauChu,
                          mainColor: mainColor,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),
                        _o_TextFieldKinhMo(
                          controller: _taiKhoanController,
                          nhan: 'Tài khoản',
                          icon: Icons.person_outline_rounded,
                          mauChu: mauChu,
                        ),
                        const SizedBox(height: 16),
                        _o_TextFieldKinhMo(
                          controller: _matKhauController,
                          nhan: 'Mật khẩu',
                          icon: Icons.lock_outline_rounded,
                          an: true,
                          mauChu: mauChu,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 24,
                              width: 24,
                              child: Checkbox(
                                value: _luuMatKhau,
                                activeColor: mauChu,
                                checkColor: mauChuDauTich,
                                side: BorderSide(
                                    color: mauChu.withValues(alpha: 0.7)),
                                onChanged: (bool? value) => setState(
                                    () => _luuMatKhau = value ?? false),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: GestureDetector(
                                  onTap: () => setState(
                                      () => _luuMatKhau = !_luuMatKhau),
                                  child: Text('Lưu thông tin đăng nhập',
                                      style: TextStyle(
                                          fontSize: 13, color: mauChu))),
                            ),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: TextButton(
                                style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(10, 10)),
                                onPressed: () => _hienThiQuenMatKhau(context),
                                child: Text('Quên mật khẩu?',
                                    style: TextStyle(
                                        color: mauChu,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        fontStyle: FontStyle.italic)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: xuLyDangNhap,
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: mauChuNutDangNhap,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 18),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14))),
                            child: const Text('ĐĂNG NHẬP',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Ô nhập liệu kiểu "kính mờ" dùng riêng cho trang đăng nhập: nền mờ, viền
// mảnh bán trong suốt, chữ và icon dùng [mauChu] - màu tự động tương phản
// với accent color hiện tại để luôn đọc được dù người dùng đổi màu giao diện.
class _o_TextFieldKinhMo extends StatefulWidget {
  final TextEditingController controller;
  final String nhan;
  final IconData icon;
  final bool an;
  final Color mauChu;
  const _o_TextFieldKinhMo({
    required this.controller,
    required this.nhan,
    required this.icon,
    required this.mauChu,
    this.an = false,
  });

  @override
  State<_o_TextFieldKinhMo> createState() => _o_TextFieldKinhMoState();
}

class _o_TextFieldKinhMoState extends State<_o_TextFieldKinhMo> {
  bool _hienMatKhau = false;

  @override
  Widget build(BuildContext context) {
    final Color mauChu = widget.mauChu;
    return TextField(
      controller: widget.controller,
      obscureText: widget.an && !_hienMatKhau,
      style: TextStyle(color: mauChu),
      cursorColor: mauChu,
      decoration: InputDecoration(
        labelText: widget.nhan,
        labelStyle: TextStyle(color: mauChu.withValues(alpha: 0.85)),
        prefixIcon: Icon(widget.icon, color: mauChu.withValues(alpha: 0.85)),
        suffixIcon: widget.an
            ? IconButton(
                icon: Icon(
                    _hienMatKhau
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: mauChu.withValues(alpha: 0.85)),
                onPressed: () => setState(() => _hienMatKhau = !_hienMatKhau),
              )
            : null,
        filled: true,
        fillColor: mauChu.withValues(alpha: 0.12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: mauChu.withValues(alpha: 0.4)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: mauChu, width: 1.5),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ==========================================
// TRANG THÔNG BÁO (DÙNG CHUNG CHO SV & GV)
// ==========================================
// [choSinhVien] = true  -> hiển thị thông báo hệ thống + thông báo từ phía
//                           Giảng viên (duyệt, yêu cầu sửa, nội dung mới...).
// [choSinhVien] = false -> hiển thị thông báo hệ thống + thông báo từ phía
//                           Sinh viên (nộp nhật ký mới...).
class TrangThongBao extends StatefulWidget {
  final bool choSinhVien;
  const TrangThongBao({super.key, required this.choSinhVien});

  @override
  State<TrangThongBao> createState() => _TrangThongBaoState();
}

class _TrangThongBaoState extends State<TrangThongBao> {
  IconData _iconTheoLoai(String loai) {
    switch (loai) {
      case 'he_thong':
        return Icons.campaign_rounded;
      case 'duyet':
        return Icons.check_circle_rounded;
      case 'yeu_cau_sua':
        return Icons.edit_note_rounded;
      case 'nop_moi':
        return Icons.inbox_rounded;
      case 'noi_dung_moi':
        return Icons.new_releases_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _mauTheoLoai(String loai) {
    switch (loai) {
      case 'he_thong':
        return Colors.purple;
      case 'duyet':
        return Colors.green;
      case 'yeu_cau_sua':
        return Colors.orange;
      case 'nop_moi':
        return const Color(0xFF0284C7);
      case 'noi_dung_moi':
        return Colors.teal;
      default:
        return Colors.blueGrey;
    }
  }

  String _thoiGianTruocDay(String? isoString) {
    if (isoString == null) return '';
    final t = DateTime.tryParse(isoString);
    if (t == null) return '';
    final chenhLech = DateTime.now().difference(t);
    if (chenhLech.inMinutes < 1) return 'Vừa xong';
    if (chenhLech.inMinutes < 60) return '${chenhLech.inMinutes} phút trước';
    if (chenhLech.inHours < 24) return '${chenhLech.inHours} giờ trước';
    if (chenhLech.inDays < 30) return '${chenhLech.inDays} ngày trước';
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';
  }

  void _danhDauDaDoc(Map<String, dynamic> thongBao) {
    if (thongBao['daDoc'] == true) return;
    setState(() => thongBao['daDoc'] = true);
    DataBaseGiaLap.luuVaoBoNho(
        widget.choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    if (widget.choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }

  void _danhDauTatCaDaDoc(List<Map<String, dynamic>> danhSach) {
    setState(() {
      for (final tb in danhSach) {
        tb['daDoc'] = true;
      }
    });
    DataBaseGiaLap.luuVaoBoNho(
        widget.choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    if (widget.choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifier = widget.choSinhVien
        ? TrangThaiUngDung.thongBaoSVPhienBanNotifier
        : TrangThaiUngDung.thongBaoGVPhienBanNotifier;
    return ValueListenableBuilder<int>(
      valueListenable: notifier,
      builder: (context, _, __) {
        final danhSach = widget.choSinhVien
            ? DataBaseGiaLap.thongBaoSV
            : DataBaseGiaLap.thongBaoGV;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Thông báo',
                style: TextStyle(color: Colors.white, fontSize: 16)),
            actions: [
              if (danhSach.any((e) => e['daDoc'] != true))
                TextButton(
                  onPressed: () => _danhDauTatCaDaDoc(danhSach),
                  child: const Text('Đọc tất cả',
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                ),
            ],
          ),
          body: danhSach.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_off_outlined,
                          size: 56, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text('Chưa có thông báo nào.',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: danhSach.length,
                  itemBuilder: (context, index) {
                    final tb = danhSach[index];
                    final bool daDoc = tb['daDoc'] == true;
                    final Color mau = _mauTheoLoai(tb['loai'] ?? '');
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _danhDauDaDoc(tb),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: daDoc
                              ? Theme.of(context).cardColor
                              : mau.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: daDoc
                                  ? Colors.grey.withValues(alpha: 0.2)
                                  : mau.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                  color: mau.withValues(alpha: 0.15),
                                  shape: BoxShape.circle),
                              child: Icon(_iconTheoLoai(tb['loai'] ?? ''),
                                  color: mau, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tb['tieuDe'] ?? '',
                                      style: TextStyle(
                                          fontWeight: daDoc
                                              ? FontWeight.w600
                                              : FontWeight.bold,
                                          fontSize: 14.5)),
                                  const SizedBox(height: 4),
                                  Text(tb['noiDung'] ?? '',
                                      style: const TextStyle(
                                          fontSize: 13, color: Colors.grey)),
                                  const SizedBox(height: 6),
                                  Text(_thoiGianTruocDay(tb['thoiGian']),
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade500)),
                                ],
                              ),
                            ),
                            if (!daDoc)
                              Container(
                                margin: const EdgeInsets.only(left: 6, top: 4),
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                    color: mau, shape: BoxShape.circle),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ==========================================
// 2. DASHBOARD SINH VIÊN (CHUẨN FINTECH & HIGH-TECH)
// ==========================================
class DashboardSinhVien extends StatefulWidget {
  final String tenSinhVien;
  const DashboardSinhVien({super.key, required this.tenSinhVien});
  @override
  State<DashboardSinhVien> createState() => _DashboardSinhVienState();
}

class _DashboardSinhVienState extends State<DashboardSinhVien> {
  int soNhatKy = 0;
  int checklistXong = 0;
  int tongChecklist = 5;
  String soNgayConLai = '--';
  int _currentTab = 2; // Mặc định ở giữa là Trang chủ

  @override
  void initState() {
    super.initState();
    _taiDuLieuThucTe();
  }

  @override
  void dispose() {
    DichVuThongBaoRealtime.dungLangNghe();
    DichVuThongBaoRealtime.dungLangNgheNoiDung();
    super.dispose();
  }

  Future<void> _taiDuLieuThucTe() async {
    final prefs = await SharedPreferences.getInstance();
    final maSV = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
    DichVuThongBaoRealtime.batDauLangNgheSinhVien(maSV);
    DichVuThongBaoRealtime.batDauLangNgheSinhVienNoiDung();
    final nhatKyCuaToi =
        DataBaseGiaLap.nhatKyChung.where((nk) => nk['maSV'] == maSV).toList();
    int xong = 0;
    int tong = 5;
    final String? duLieuChecklist = prefs.getString('checklist_luu_tru_$maSV');
    if (duLieuChecklist != null && duLieuChecklist.isNotEmpty) {
      try {
        final List<dynamic> decoded = json.decode(duLieuChecklist);
        tong = decoded.length;
        xong = decoded.where((e) => e['hoanThanh'] == true).length;
      } catch (e) {
        prefs.remove('checklist_luu_tru_$maSV');
      }
    }

    final RegExp dateRegex = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})');
    DateTime? hanChotMoiNhat;

    for (var td in DataBaseGiaLap.tienDoThucTap) {
      final match = dateRegex.firstMatch(td['hanNop'] ?? '');
      if (match != null) {
        try {
          final day = int.parse(match.group(1)!);
          final month = int.parse(match.group(2)!);
          final year = int.parse(match.group(3)!);
          final date = DateTime(year, month, day);

          if (hanChotMoiNhat == null || date.isAfter(hanChotMoiNhat)) {
            hanChotMoiNhat = date;
          }
        } catch (e) {
          debugPrint('Lỗi khi phân tích ngày hạn chót từ chuỗi văn bản: $e');
        }
      }
    }

    String chuoiNgay = '--';
    if (hanChotMoiNhat != null) {
      int conLai = hanChotMoiNhat.difference(DateTime.now()).inDays;
      chuoiNgay = conLai > 0 ? conLai.toString() : '0';
    }

    if (!mounted) return;
    setState(() {
      soNhatKy = nhatKyCuaToi.length;
      checklistXong = xong;
      tongChecklist = tong;
      soNgayConLai = chuoiNgay;
    });
  }

  String _layCauChao() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng 👋';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều ☀️';
    return 'Chào buổi tối 🌙';
  }

  Widget _buildHomeContent() {
    return Column(
      children: [
        Container(
          padding:
              const EdgeInsets.only(top: 50, left: 16, right: 16, bottom: 50),
          decoration: BoxDecoration(
              gradient: layGradientHeaderTheoAccent(
                  Theme.of(context).colorScheme.primary)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                      child: Text('VNUF',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              fontSize: 18))),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        final prefs = await SharedPreferences.getInstance();
                        final maSV = prefs.getString('ma_sv_dang_nhap') ?? '';
                        if (context.mounted) hienThiCaiDat(context, maSV);
                      },
                      child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2))),
                          child: const Icon(Icons.tune_rounded,
                              color: Colors.white, size: 20)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) =>
                                  const TrangThongBao(choSinhVien: true))),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.2))),
                              child: const Icon(
                                  Icons.notifications_none_rounded,
                                  color: Colors.white,
                                  size: 20)),
                          Positioned(
                            top: -2,
                            right: -2,
                            child: ValueListenableBuilder<int>(
                              valueListenable:
                                  TrangThaiUngDung.thongBaoSVPhienBanNotifier,
                              builder: (context, _, __) {
                                final soChuaDoc = DataBaseGiaLap.thongBaoSV
                                    .where((e) => e['daDoc'] != true)
                                    .length;
                                if (soChuaDoc == 0) {
                                  return const SizedBox.shrink();
                                }
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                      color: Colors.redAccent,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: Colors.white, width: 1.2)),
                                  constraints: const BoxConstraints(
                                      minWidth: 16, minHeight: 16),
                                  child: Text(
                                    soChuaDoc > 9 ? '9+' : '$soChuaDoc',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                ],
              ),
              const SizedBox(height: 25),
              Text(_layCauChao(),
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 14, letterSpacing: 0.3)),
              const SizedBox(height: 4),
              Text(widget.tenSinhVien.toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      fontSize: 24)),
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 3,
                decoration: BoxDecoration(
                    color: const Color(0xFFD4AF37),
                    borderRadius: BorderRadius.circular(2)),
              ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -35),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildStatCard(context, Icons.insert_chart_outlined,
                    '$soNhatKy', 'Nhật ký',
                    screen: const NhatKyThucTapScreen(),
                    onReturn: _taiDuLieuThucTe),
                const SizedBox(width: 12),
                _buildStatCard(context, Icons.task_alt_rounded,
                    '$checklistXong/$tongChecklist', 'Hoàn thành',
                    screen: const ChecklistThucTapScreen(),
                    onReturn: _taiDuLieuThucTe),
                const SizedBox(width: 12),
                _buildStatCard(
                    context, Icons.timer_outlined, soNgayConLai, 'Ngày còn lại',
                    screen: const LichNopBaoCaoScreen()),
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 3,
                        height: 14,
                        decoration: BoxDecoration(
                            color: const Color(0xFFD4AF37),
                            borderRadius: BorderRadius.circular(2)),
                      ),
                      const SizedBox(width: 8),
                      const Text('ĐIỀU HƯỚNG CHÍNH',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey,
                              letterSpacing: 1.5)),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 2.2,
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      _buildActionCard(
                          context,
                          'Hệ thống TK',
                          Icons.account_balance_wallet_outlined,
                          const HeThongTaiKhoanScreen(laGiangVien: false)),
                      _buildActionCard(context, 'Nhật ký', Icons.edit_document,
                          const NhatKyThucTapScreen(),
                          onReturn: _taiDuLieuThucTe),
                      _buildActionCard(
                          context,
                          'Bài tập',
                          Icons.assignment_outlined,
                          const BaiTapDinhKhoanSVScreen()),
                      _buildActionCard(
                          context,
                          'Biểu mẫu',
                          Icons.folder_open_rounded,
                          const BieuMauChungTuSVScreen()),
                      _buildActionCard(
                          context,
                          'Checklist',
                          Icons.checklist_rtl_rounded,
                          const ChecklistThucTapScreen(),
                          onReturn: _taiDuLieuThucTe),
                      _buildActionCard(
                          context,
                          'Cẩm nang',
                          Icons.chrome_reader_mode_outlined,
                          const CamNangThucTapScreen()),
                      _buildActionCard(
                          context,
                          'Tiến độ',
                          Icons.calendar_month_outlined,
                          const LichNopBaoCaoScreen()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentTab == 2,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentTab != 2) {
          setState(() => _currentTab = 2);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _currentTab,
          children: [
            BieuMauChungTuSVScreen(
                onQuayLai: () => setState(() => _currentTab = 2)),
            HeThongTaiKhoanScreen(
                laGiangVien: false,
                onQuayLai: () => setState(() => _currentTab = 2)),
            _buildHomeContent(),
            NhatKyThucTapScreen(
                onQuayLai: () => setState(() => _currentTab = 2)),
            BaiTapDinhKhoanSVScreen(
                onQuayLai: () => setState(() => _currentTab = 2)),
          ],
        ),
        bottomNavigationBar: ThanhDieuHuongKinhMo(
          currentTab: _currentTab,
          danhSachIcon: const [
            Icons.folder_open_rounded,
            Icons.account_balance_wallet_outlined,
            Icons.home_rounded,
            Icons.edit_document,
            Icons.assignment_outlined,
          ],
          onChonTab: (i) => setState(() => _currentTab = i),
        ),
        floatingActionButton: _currentTab == 2
            ? FloatingActionButton(
                onPressed: () => moKhungChat(context),
                backgroundColor: Colors.orange.shade700,
                elevation: 6,
                child: const Icon(Icons.smart_toy_rounded, color: Colors.white),
              )
            : null,
      ),
    );
  }

  Widget _buildStatCard(
      BuildContext context, IconData icon, String value, String sub,
      {Widget? screen, VoidCallback? onReturn}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget noiDung = Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8))
            ]),
        child: Column(
          children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.6),
                        width: 1.4)),
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 22)),
            const SizedBox(height: 12),
            Text(value,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                    height: 1.0)),
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey.shade400)),
          ],
        ));

    if (screen == null) {
      return Expanded(child: noiDung);
    }

    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (context) => screen));
            if (onReturn != null && mounted) onReturn();
          },
          child: noiDung,
        ),
      ),
    );
  }

  Widget _buildActionCard(
      BuildContext context, String label, IconData icon, Widget screen,
      {VoidCallback? onReturn}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () async {
        await Navigator.push(
            context, MaterialPageRoute(builder: (context) => screen));
        if (onReturn != null && mounted) onReturn();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 6))
            ]),
        child: Row(
          children: [
            Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        color: Theme.of(context).textTheme.bodyLarge?.color))),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 6. DASHBOARD GIẢNG VIÊN (CHUẨN FINTECH & HIGH-TECH)
// ==========================================
class DashboardGiangVien extends StatefulWidget {
  const DashboardGiangVien({super.key});
  @override
  State<DashboardGiangVien> createState() => _DashboardGiangVienState();
}

class _DashboardGiangVienState extends State<DashboardGiangVien> {
  int choDuyet = 0;
  int daDuyet = 0;
  int _currentTab = 2; // Mặc định ở giữa là Bảng điều khiển

  @override
  void initState() {
    super.initState();
    _taiDuLieu();
    DichVuThongBaoRealtime.batDauLangNgheGiangVien();
  }

  @override
  void dispose() {
    DichVuThongBaoRealtime.dungLangNghe();
    super.dispose();
  }

  void _taiDuLieu() {
    if (!mounted) return;
    setState(() {
      choDuyet = DataBaseGiaLap.nhatKyChung
          .where((e) => e['trangThai'] == 'Chờ duyệt')
          .length;
      daDuyet = DataBaseGiaLap.nhatKyChung
          .where((e) => e['trangThai'] == 'Đã duyệt')
          .length;
    });
  }

  String _layCauChao() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng 👋';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều ☀️';
    return 'Chào buổi tối 🌙';
  }

  Widget _buildTeacherHomeContent() {
    return Column(
      children: [
        Container(
          padding:
              const EdgeInsets.only(top: 50, left: 16, right: 16, bottom: 50),
          decoration: BoxDecoration(
              gradient: layGradientHeaderTheoAccent(
                  Theme.of(context).colorScheme.primary)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                      child: Text('VNUF Admin',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              fontSize: 18))),
                  Material(
                      color: Colors.transparent,
                      child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => hienThiCaiDat(context, 'vnuf2026admin'),
                          child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.2))),
                              child: const Icon(Icons.tune_rounded,
                                  color: Colors.white, size: 20)))),
                  const SizedBox(width: 10),
                  Material(
                      color: Colors.transparent,
                      child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const TrangThongBao(choSinhVien: false))),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.2))),
                                  child: const Icon(
                                      Icons.notifications_none_rounded,
                                      color: Colors.white,
                                      size: 20)),
                              Positioned(
                                top: -2,
                                right: -2,
                                child: ValueListenableBuilder<int>(
                                  valueListenable: TrangThaiUngDung
                                      .thongBaoGVPhienBanNotifier,
                                  builder: (context, _, __) {
                                    final soChuaDoc = DataBaseGiaLap.thongBaoGV
                                        .where((e) => e['daDoc'] != true)
                                        .length;
                                    if (soChuaDoc == 0) {
                                      return const SizedBox.shrink();
                                    }
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                          color: Colors.redAccent,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: Colors.white, width: 1.2)),
                                      constraints: const BoxConstraints(
                                          minWidth: 16, minHeight: 16),
                                      child: Text(
                                        soChuaDoc > 9 ? '9+' : '$soChuaDoc',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          )))
                ],
              ),
              const SizedBox(height: 25),
              Text(_layCauChao(),
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 14, letterSpacing: 0.3)),
              const SizedBox(height: 4),
              const Text('THẦY/CÔ HƯỚNG DẪN',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      fontSize: 22)),
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 3,
                decoration: BoxDecoration(
                    color: const Color(0xFFD4AF37),
                    borderRadius: BorderRadius.circular(2)),
              ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -35),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildStatCard(context, Icons.hourglass_top_rounded,
                    '$choDuyet', 'Chờ duyệt',
                    screen: const DuyetNhatKyScreen()),
                const SizedBox(width: 12),
                _buildStatCard(
                    context, Icons.verified_rounded, '$daDuyet', 'Đã duyệt',
                    screen: const DuyetNhatKyScreen()),
                const SizedBox(width: 12),
                _buildStatCard(context, Icons.folder_copy_outlined,
                    '${choDuyet + daDuyet}', 'Tổng số',
                    screen: const DuyetNhatKyScreen()),
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 3,
                        height: 14,
                        decoration: BoxDecoration(
                            color: const Color(0xFFD4AF37),
                            borderRadius: BorderRadius.circular(2)),
                      ),
                      const SizedBox(width: 8),
                      const Text('QUẢN TRỊ HỆ THỐNG',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey,
                              letterSpacing: 1.5)),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 2.2,
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      _buildActionCard(
                          context,
                          'Hệ thống TK',
                          Icons.account_balance_wallet_outlined,
                          const HeThongTaiKhoanScreen(laGiangVien: true)),
                      _buildActionCard(context, 'Duyệt Nhật ký',
                          Icons.fact_check_outlined, const DuyetNhatKyScreen()),
                      _buildActionCard(
                          context,
                          'QL Biểu mẫu',
                          Icons.folder_shared_outlined,
                          const QuanLyBieuMauGVScreen()),
                      _buildActionCard(
                          context,
                          'Kho Bài tập',
                          Icons.library_books_outlined,
                          const NganHangBaiTapGVScreen()),
                      _buildActionCard(
                          context,
                          'Cẩm nang',
                          Icons.chrome_reader_mode_outlined,
                          const QuanLyCamNangGVScreen()),
                      _buildActionCard(
                          context,
                          'Tiến độ',
                          Icons.calendar_month_outlined,
                          const QuanLyTienDoGVScreen()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentTab == 2,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentTab != 2) {
          setState(() => _currentTab = 2);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _currentTab,
          children: [
            NganHangBaiTapGVScreen(
                onQuayLai: () => setState(() => _currentTab = 2)), // 0
            DuyetNhatKyScreen(
                onQuayLai: () => setState(() => _currentTab = 2)), // 1
            _buildTeacherHomeContent(), // 2
            QuanLyBieuMauGVScreen(
                onQuayLai: () => setState(() => _currentTab = 2)), // 3
            QuanLyTienDoGVScreen(
                onQuayLai: () => setState(() => _currentTab = 2)), // 4
          ],
        ),
        bottomNavigationBar: ThanhDieuHuongKinhMo(
          currentTab: _currentTab,
          danhSachIcon: const [
            Icons.library_books_outlined,
            Icons.fact_check_outlined,
            Icons.dashboard_rounded,
            Icons.folder_shared_outlined,
            Icons.calendar_month_outlined,
          ],
          onChonTab: (i) => setState(() => _currentTab = i),
        ),
      ),
    );
  }

  Widget _buildStatCard(
      BuildContext context, IconData icon, String value, String sub,
      {Widget? screen}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget noiDung = Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8))
            ]),
        child: Column(
          children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.6),
                        width: 1.4)),
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 22)),
            const SizedBox(height: 12),
            Text(value,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                    height: 1.0)),
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey.shade400)),
          ],
        ));

    if (screen == null) {
      return Expanded(child: noiDung);
    }

    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (_) => screen));
            _taiDuLieu();
          },
          child: noiDung,
        ),
      ),
    );
  }

  Widget _buildActionCard(
      BuildContext context, String label, IconData icon, Widget screen) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () async {
        await Navigator.push(
            context, MaterialPageRoute(builder: (_) => screen));
        _taiDuLieu();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 6))
            ]),
        child: Row(
          children: [
            Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        color: Theme.of(context).textTheme.bodyLarge?.color))),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 3. LOGIC & DATA MODEL TÀI KHOẢN
// ==========================================
class TaiKhoan {
  final String soHieu;
  final String ten;
  final List<TaiKhoan>? chiTiet;
  TaiKhoan({required this.soHieu, required this.ten, this.chiTiet});
  factory TaiKhoan.fromJson(Map<String, dynamic> json) {
    return TaiKhoan(
        soHieu: json['so_hieu'] ?? '',
        ten: json['ten'] ?? '',
        chiTiet: json['chi_tiet'] != null
            ? (json['chi_tiet'] as List)
                .map((i) => TaiKhoan.fromJson(i))
                .toList()
            : null);
  }
}

class LoaiTaiKhoan {
  final String tenLoai;
  final List<TaiKhoan> danhSachTaiKhoan;
  LoaiTaiKhoan({required this.tenLoai, required this.danhSachTaiKhoan});
  factory LoaiTaiKhoan.fromJson(Map<String, dynamic> json) {
    return LoaiTaiKhoan(
        tenLoai: json['loai_tai_khoan'] ?? '',
        danhSachTaiKhoan: json['tai_khoan'] != null
            ? (json['tai_khoan'] as List)
                .map((i) => TaiKhoan.fromJson(i))
                .toList()
            : []);
  }
}

class DataService {
  static Future<List<LoaiTaiKhoan>> layDuLieuHeThongTaiKhoan() async {
    return DataBaseGiaLap.heThongTaiKhoan
        .map((loai) => LoaiTaiKhoan.fromJson(Map<String, dynamic>.from(loai)))
        .toList();
  }
}

// ==========================================
// 4. MÀN HÌNH HỆ THỐNG TÀI KHOẢN
// ==========================================
class HeThongTaiKhoanScreen extends StatefulWidget {
  final bool laGiangVien;
  final VoidCallback? onQuayLai;
  const HeThongTaiKhoanScreen(
      {super.key, this.laGiangVien = false, this.onQuayLai});

  @override
  State<HeThongTaiKhoanScreen> createState() => _HeThongTaiKhoanScreenState();
}

class _HeThongTaiKhoanScreenState extends State<HeThongTaiKhoanScreen> {
  late Future<List<LoaiTaiKhoan>> _futureDanhSachLoaiTK;

  @override
  void initState() {
    super.initState();
    _futureDanhSachLoaiTK = DataService.layDuLieuHeThongTaiKhoan();
  }

  bool _soHieuDaTonTai(String soHieu) {
    bool timTrongDanhSach(List danhSach) {
      for (final tk in danhSach) {
        if (tk is Map && tk['so_hieu']?.toString().trim() == soHieu) {
          return true;
        }
        final chiTiet = tk is Map ? tk['chi_tiet'] : null;
        if (chiTiet is List &&
            chiTiet.isNotEmpty &&
            timTrongDanhSach(chiTiet)) {
          return true;
        }
      }
      return false;
    }

    for (final loai in DataBaseGiaLap.heThongTaiKhoan) {
      final ds = loai['tai_khoan'];
      if (ds is List && timTrongDanhSach(ds)) return true;
    }
    return false;
  }

  void _hienThiFormCapNhatTK() {
    final BuildContext manHinhContext = context;
    final soHieuController = TextEditingController();
    final tenController = TextEditingController();
    String loaiDuocChon = DataBaseGiaLap.heThongTaiKhoan.isNotEmpty
        ? DataBaseGiaLap.heThongTaiKhoan[0]['loai_tai_khoan']
        : '';

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) =>
            StatefulBuilder(builder: (context, setModalState) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return BackdropFilter(
                  filter: ImageFilter.blur(
                      sigmaX: TrangThaiUngDung.glassBlurNotifier.value,
                      sigmaY: TrangThaiUngDung.glassBlurNotifier.value),
                  child: Padding(
                      padding: EdgeInsets.only(
                          bottom: MediaQuery.of(context).viewInsets.bottom),
                      child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .scaffoldBackgroundColor
                                  .withValues(alpha: 0.95),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(30)),
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.1),
                                    blurRadius: 20,
                                    spreadRadius: 5)
                              ]),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                    child: Container(
                                        width: 50,
                                        height: 5,
                                        margin:
                                            const EdgeInsets.only(bottom: 25),
                                        decoration: BoxDecoration(
                                            color: Colors.grey
                                                .withValues(alpha: 0.3),
                                            borderRadius:
                                                BorderRadius.circular(10)))),
                                Row(children: [
                                  Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                          color: Colors.blueAccent
                                              .withValues(alpha: 0.1),
                                          shape: BoxShape.circle),
                                      child: const Icon(
                                          Icons.account_balance_wallet,
                                          color: Colors.blueAccent,
                                          size: 24)),
                                  const SizedBox(width: 15),
                                  const Text('Bổ sung Tài khoản',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5)),
                                ]),
                                const SizedBox(height: 25),
                                DropdownButtonFormField<String>(
                                  initialValue: loaiDuocChon,
                                  isExpanded: true,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Colors.blueAccent),
                                  decoration: InputDecoration(
                                    labelText: 'Phân loại Tài khoản',
                                    prefixIcon: const Icon(Icons.category,
                                        color: Colors.blueAccent),
                                    filled: true,
                                    fillColor: isDark
                                        ? const Color(0xFF232838)
                                        : Colors.grey.shade100,
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(15),
                                        borderSide: BorderSide.none),
                                    focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(15),
                                        borderSide: const BorderSide(
                                            color: Colors.blueAccent,
                                            width: 1.5)),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 16),
                                  ),
                                  items: DataBaseGiaLap.heThongTaiKhoan
                                      .map((loai) {
                                    return DropdownMenuItem<String>(
                                        value: loai['loai_tai_khoan'],
                                        child: Text(loai['loai_tai_khoan'],
                                            overflow: TextOverflow.ellipsis));
                                  }).toList(),
                                  onChanged: (val) =>
                                      setModalState(() => loaiDuocChon = val!),
                                ),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: soHieuController,
                                    label: 'Số hiệu (VD: 111, 1111)',
                                    icon: Icons.numbers),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: tenController,
                                    label: 'Tên tài khoản',
                                    icon: Icons.text_fields),
                                const SizedBox(height: 30),
                                Container(
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(15),
                                        gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFF0284C7),
                                              Color(0xFF38BDF8)
                                            ],
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight),
                                        boxShadow: [
                                          BoxShadow(
                                              color: const Color(0xFF0284C7)
                                                  .withValues(alpha: 0.3),
                                              blurRadius: 10,
                                              offset: const Offset(0, 5))
                                        ]),
                                    child: ElevatedButton(
                                        onPressed: () {
                                          final soHieuMoi =
                                              soHieuController.text.trim();
                                          if (soHieuMoi.isNotEmpty &&
                                              tenController.text.isNotEmpty) {
                                            if (_soHieuDaTonTai(soHieuMoi)) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content: Text(
                                                          'Số hiệu "$soHieuMoi" đã tồn tại trong hệ thống!'),
                                                      backgroundColor:
                                                          Colors.red));
                                              return;
                                            }
                                            for (var loai in DataBaseGiaLap
                                                .heThongTaiKhoan) {
                                              if (loai['loai_tai_khoan'] ==
                                                  loaiDuocChon) {
                                                List tkList =
                                                    loai['tai_khoan'] ?? [];
                                                tkList.add({
                                                  'so_hieu': soHieuMoi,
                                                  'ten':
                                                      tenController.text.trim(),
                                                  'chi_tiet': []
                                                });
                                                loai['tai_khoan'] = tkList;
                                                break;
                                              }
                                            }
                                            DataBaseGiaLap.luuVaoBoNho(
                                                'he_thong_tk');
                                            SyncService.themVaoHangDoi(
                                                'UPDATE_HTTK', {
                                              'duLieuJson':
                                                  DataBaseGiaLap.heThongTaiKhoan
                                            });
                                            Navigator.pop(context);
                                            if (mounted) {
                                              setState(() => _futureDanhSachLoaiTK =
                                                  DataService
                                                      .layDuLieuHeThongTaiKhoan());
                                            }
                                            ScaffoldMessenger.of(manHinhContext)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Cập nhật Hệ thống Tài khoản thành công!'),
                                                    backgroundColor:
                                                        Colors.green));
                                          }
                                        },
                                        style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.transparent,
                                            shadowColor: Colors.transparent,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 18),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(15))),
                                        child: const Text('Cập nhật Hệ thống',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16))))
                              ]))));
            })).then((_) {
      soHieuController.dispose();
      tenController.dispose();
    });
  }

  Widget _buildTaiKhoanNode(TaiKhoan tk, {double leftPadding = 0.0}) {
    if (tk.chiTiet != null && tk.chiTiet!.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.only(left: leftPadding),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: const Icon(Icons.folder, color: Colors.orange),
            title: Text(tk.soHieu,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(tk.ten,
                style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).textTheme.bodyMedium?.color)),
            children: tk.chiTiet!
                .map((tkCon) => _buildTaiKhoanNode(tkCon, leftPadding: 24.0))
                .toList(),
          ),
        ),
      );
    } else {
      return Padding(
        padding: EdgeInsets.only(left: leftPadding),
        child: ListTile(
          leading: const Icon(Icons.play_arrow, color: Colors.green),
          title: Text(tk.soHieu,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          subtitle: Text(tk.ten,
              style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).textTheme.bodyMedium?.color)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          leading: widget.onQuayLai != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: widget.onQuayLai)
              : null,
          title: const Text('Hệ thống Tài khoản',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          backgroundColor: Theme.of(context).colorScheme.primary),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: FutureBuilder<List<LoaiTaiKhoan>>(
          future: _futureDanhSachLoaiTK,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            } else if (snapshot.hasError) {
              return Center(child: Text('Lỗi: ${snapshot.error}'));
            } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
              return const Center(child: Text('Không có dữ liệu'));
            }

            final danhSachLoaiTK = snapshot.data!;
            return ListView.builder(
              padding: const EdgeInsets.all(8.0),
              itemCount: danhSachLoaiTK.length,
              itemBuilder: (context, index) {
                final loai = danhSachLoaiTK[index];
                return Card(
                  color: Theme.of(context).cardColor,
                  elevation: 3,
                  shadowColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                      : Colors.black26,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  child: ExpansionTile(
                    initiallyExpanded: index == 0,
                    title: Text(loai.tenLoai,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.primary)),
                    children: loai.danhSachTaiKhoan
                        .map((tk) => _buildTaiKhoanNode(tk))
                        .toList(),
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: boSungKhoangCachFAB(
        context,
        widget.laGiangVien
            ? FloatingActionButton.extended(
                onPressed: _hienThiFormCapNhatTK,
                backgroundColor: Theme.of(context).colorScheme.primary,
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text('Bổ sung',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)))
            : null,
        coThanhDieuHuongDuoi: widget.onQuayLai != null,
      ),
    );
  }
}

// ==========================================
// 5. MÀN HÌNH NHẬT KÝ THỰC TẬP (SINH VIÊN)
// ==========================================
class NhatKyThucTapScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const NhatKyThucTapScreen({super.key, this.onQuayLai});
  @override
  State<NhatKyThucTapScreen> createState() => _NhatKyThucTapScreenState();
}

class _NhatKyThucTapScreenState extends State<NhatKyThucTapScreen> {
  final _ngayController = TextEditingController();
  final _noiDungController = TextEditingController();
  final _chungTuController = TextEditingController();
  String _maSV = '';
  String _tenSV = '';

  @override
  void initState() {
    super.initState();
    _taiThongTinCaNhan();
    final now = DateTime.now();
    _ngayController.text =
        "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";
  }

  @override
  void dispose() {
    _ngayController.dispose();
    _noiDungController.dispose();
    _chungTuController.dispose();
    super.dispose();
  }

  Future<void> _taiThongTinCaNhan() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _maSV = prefs.getString('ma_sv_dang_nhap') ?? 'Khách';
      _tenSV = prefs.getString('ten_sv_dang_nhap') ?? 'Sinh viên';
    });
  }

  void _themNhatKy() {
    final ngay = _ngayController.text.trim();
    final noiDung = _noiDungController.text.trim();
    final chungTu = _chungTuController.text.trim();

    if (ngay.isEmpty || noiDung.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vui lòng nhập Ngày và Nội dung!')));
      return;
    }

    final dataMoi = {
      'id': taoIdDuyNhat('nk'),
      'maSV': _maSV,
      'tenSV': _tenSV,
      'ngay': ngay,
      'noiDung': noiDung,
      'chungTu': chungTu.isEmpty ? 'Không có' : chungTu,
      'trangThai': 'Chờ duyệt',
      'thoi_gian_tao': DateTime.now().toIso8601String()
    };

    setState(() {
      DataBaseGiaLap.nhatKyChung.insert(0, dataMoi);
      _noiDungController.clear();
      _chungTuController.clear();
    });

    DataBaseGiaLap.luuVaoBoNho('nhat_ky');
    SyncService.themVaoHangDoi('INSERT_NHAT_KY', dataMoi);

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Đã nộp nhật ký cho Giảng viên!'),
        backgroundColor: Colors.green));
  }

  void _hienFormThemNhatKy() {
    Future<void> chonNgay() async {
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2030),
      );
      if (picked != null && mounted) {
        _ngayController.text =
            "${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}";
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(
            sigmaX: TrangThaiUngDung.glassBlurNotifier.value,
            sigmaY: TrangThaiUngDung.glassBlurNotifier.value),
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .scaffoldBackgroundColor
                  .withValues(alpha: 0.95),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(30)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    spreadRadius: 5)
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                      width: 50,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 25),
                      decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10))),
                ),
                Row(
                  children: [
                    Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            color: Colors.blueAccent.withValues(alpha: 0.1),
                            shape: BoxShape.circle),
                        child: const Icon(Icons.edit_document,
                            color: Colors.blueAccent, size: 24)),
                    const SizedBox(width: 15),
                    const Text('Ghi chép công việc',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5)),
                  ],
                ),
                const SizedBox(height: 25),
                xayTruongNhapLieuHienDai(context,
                    controller: _ngayController,
                    label: 'Ngày thực tập',
                    icon: Icons.calendar_month_rounded,
                    readOnly: true,
                    onTap: chonNgay),
                const SizedBox(height: 16),
                xayTruongNhapLieuHienDai(context,
                    controller: _noiDungController,
                    label: 'Nội dung chi tiết',
                    icon: Icons.notes_rounded,
                    maxLines: 3),
                const SizedBox(height: 16),
                xayTruongNhapLieuHienDai(context,
                    controller: _chungTuController,
                    label: 'Đính kèm chứng từ (Nếu có)',
                    icon: Icons.attachment_rounded),
                const SizedBox(height: 30),
                Container(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: const LinearGradient(
                          colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight),
                      boxShadow: [
                        BoxShadow(
                            color:
                                const Color(0xFF0284C7).withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 5))
                      ]),
                  child: ElevatedButton(
                    onPressed: _themNhatKy,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15))),
                    child: const Text('Xác nhận nộp',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.nhatKyPhienBanNotifier,
      builder: (context, _, __) {
        final nhatKyCuaToi = DataBaseGiaLap.nhatKyChung
            .where((nk) => nk['maSV'] == _maSV)
            .toList()
          ..sort((a, b) => (a['thoi_gian_tao'] ?? '')
              .toString()
              .compareTo((b['thoi_gian_tao'] ?? '').toString()));

        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Nhật ký thực tập',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16))),
          body: nhatKyCuaToi.isEmpty
              ? const Center(
                  child: Text('Chưa có nhật ký nào được ghi nhận.',
                      style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: nhatKyCuaToi.length,
                  itemBuilder: (context, index) {
                    final item = nhatKyCuaToi[index];
                    Color borderColor, bgColor, textColor;
                    String iconBadge;

                    if (item['trangThai'] == 'Đã duyệt') {
                      borderColor = const Color(0xFFA5D6A7);
                      bgColor = const Color(0xFFE8F5E9);
                      textColor = const Color(0xFF2E7D32);
                      iconBadge = '✅';
                    } else if (item['trangThai'] == 'Yêu cầu sửa') {
                      borderColor = const Color(0xFFEF9A9A);
                      bgColor = const Color(0xFFFFEBEE);
                      textColor = const Color(0xFFC62828);
                      iconBadge = '✏️';
                    } else {
                      borderColor = const Color(0xFFFFE082);
                      bgColor = const Color(0xFFFFF8E1);
                      textColor = const Color(0xFFF57F17);
                      iconBadge = '⏳';
                    }

                    return Dismissible(
                      key: Key(item.hashCode.toString() + index.toString()),
                      direction: item['trangThai'] == 'Đã duyệt'
                          ? DismissDirection.none
                          : DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                              color: Colors.red.shade400,
                              borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async {
                        return await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Xác nhận xóa',
                                style: TextStyle(color: Colors.red)),
                            content: const Text(
                                'Bạn có chắc chắn muốn xóa dòng nhật ký này không?'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Hủy',
                                      style: TextStyle(color: Colors.grey))),
                              ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red),
                                  child: const Text('Xóa',
                                      style: TextStyle(color: Colors.white)))
                            ],
                          ),
                        );
                      },
                      onDismissed: (direction) {
                        final itemBiXoa = Map<String, dynamic>.from(item);
                        setState(() => DataBaseGiaLap.nhatKyChung.remove(item));
                        DataBaseGiaLap.luuVaoBoNho('nhat_ky');
                        SyncService.themVaoHangDoi('DELETE_NHAT_KY', itemBiXoa);
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Đã xóa nhật ký thành công!')));
                      },
                      child: Card(
                        elevation: 3,
                        shadowColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                                : Colors.black26,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: Container(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border(
                                  left: BorderSide(
                                      color: borderColor, width: 5))),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Text(item['ngay'],
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: Theme.of(context)
                                                    .textTheme
                                                    .bodyLarge
                                                    ?.color)),
                                      ],
                                    ),
                                    Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                            color: bgColor,
                                            borderRadius:
                                                BorderRadius.circular(20)),
                                        child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(iconBadge,
                                                  style: const TextStyle(
                                                      fontSize: 10)),
                                              const SizedBox(width: 4),
                                              Text(item['trangThai'],
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: textColor))
                                            ])),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(item['noiDung'],
                                    style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.color,
                                        height: 1.4)),
                                if (item['chungTu'] != 'Không có') ...[
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    const Icon(Icons.attachment,
                                        size: 14, color: Colors.grey),
                                    const SizedBox(width: 4),
                                    Text(item['chungTu'],
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey,
                                            fontStyle: FontStyle.italic))
                                  ])
                                ]
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton.extended(
                onPressed: _hienFormThemNhatKy,
                backgroundColor: Theme.of(context).colorScheme.primary,
                elevation: 4,
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text('Thêm nhật ký',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold))),
            coThanhDieuHuongDuoi: widget.onQuayLai != null,
          ),
        );
      },
    );
  }
}

// ==========================================
// 7. MÀN HÌNH DUYỆT NHẬT KÝ (GIẢNG VIÊN)
// ==========================================
class DuyetNhatKyScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const DuyetNhatKyScreen({super.key, this.onQuayLai});
  @override
  State<DuyetNhatKyScreen> createState() => _DuyetNhatKyScreenState();
}

class _DuyetNhatKyScreenState extends State<DuyetNhatKyScreen> {
  void _xuLyDuyet(Map<String, dynamic> item, bool laDuyet) {
    setState(() {
      item['trangThai'] = laDuyet ? 'Đã duyệt' : 'Yêu cầu sửa';
    });
    DataBaseGiaLap.luuVaoBoNho('nhat_ky');
    SyncService.themVaoHangDoi('UPDATE_TRANG_THAI', item);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(laDuyet ? 'Đã phê duyệt nhật ký!' : 'Đã gửi yêu cầu sửa lại!'),
        backgroundColor: laDuyet ? Colors.green : Colors.orange));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.nhatKyPhienBanNotifier,
      builder: (context, _, __) {
        final danhSachChoDuyet = DataBaseGiaLap.nhatKyChung;
        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Duyệt Nhật ký Thực tập',
                  style: TextStyle(color: Colors.white, fontSize: 16))),
          body: danhSachChoDuyet.isEmpty
              ? const Center(child: Text('Không có nhật ký nào cần duyệt.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: danhSachChoDuyet.length,
                  itemBuilder: (context, index) {
                    final item = danhSachChoDuyet[index];
                    final bool daXuLy = item['trangThai'] != 'Chờ duyệt';
                    return Card(
                      color: Theme.of(context).cardColor,
                      elevation: 3,
                      shadowColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                      margin: const EdgeInsets.only(bottom: 15),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      child: Padding(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    sttBadge(index + 1),
                                    const SizedBox(width: 8),
                                    Text('${item['tenSV']} - ${item['maSV']}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Colors.blueAccent)),
                                  ],
                                ),
                                Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                        color: item['trangThai'] == 'Chờ duyệt'
                                            ? Colors.orange.shade100
                                            : (item['trangThai'] == 'Đã duyệt'
                                                ? Colors.green.shade100
                                                : Colors.red.shade100),
                                        borderRadius:
                                            BorderRadius.circular(20)),
                                    child: Text(item['trangThai'],
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: item['trangThai'] ==
                                                    'Chờ duyệt'
                                                ? Colors.orange.shade800
                                                : (item['trangThai'] ==
                                                        'Đã duyệt'
                                                    ? Colors.green.shade800
                                                    : Colors.red.shade800)))),
                              ],
                            ),
                            const Divider(),
                            Text('Ngày nộp: ${item['ngay']}',
                                style: const TextStyle(
                                    fontSize: 13, color: Colors.grey)),
                            const SizedBox(height: 5),
                            Text('Nội dung: ${item['noiDung']}',
                                style: const TextStyle(fontSize: 15)),
                            const SizedBox(height: 15),
                            if (!daXuLy)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton.icon(
                                      onPressed: () => _xuLyDuyet(item, false),
                                      icon: const Icon(Icons.edit,
                                          color: Colors.orange, size: 18),
                                      label: const Text('Sửa lại',
                                          style:
                                              TextStyle(color: Colors.orange)),
                                      style: OutlinedButton.styleFrom(
                                          side: const BorderSide(
                                              color: Colors.orange))),
                                  const SizedBox(width: 10),
                                  ElevatedButton.icon(
                                      onPressed: () => _xuLyDuyet(item, true),
                                      icon: const Icon(Icons.check,
                                          color: Colors.white, size: 18),
                                      label: const Text('Phê duyệt',
                                          style:
                                              TextStyle(color: Colors.white)),
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green))
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ==========================================
// 8. MÀN HÌNH QUẢN LÝ BIỂU MẪU (GIẢNG VIÊN)
// ==========================================
class QuanLyBieuMauGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const QuanLyBieuMauGVScreen({super.key, this.onQuayLai});
  @override
  State<QuanLyBieuMauGVScreen> createState() => _QuanLyBieuMauGVScreenState();
}

class _QuanLyBieuMauGVScreenState extends State<QuanLyBieuMauGVScreen> {
  final _tenController = TextEditingController();
  final _moTaController = TextEditingController();
  final _linkWordController = TextEditingController();

  @override
  void dispose() {
    _tenController.dispose();
    _moTaController.dispose();
    _linkWordController.dispose();
    super.dispose();
  }

  void _hienThiFormThemBieuMau() {
    String? hinhAnhLocalPath;
    bool dangTaiAnhLen = false;
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) =>
            StatefulBuilder(builder: (context, setModalState) {
              Future<void> chonAnhVaLuuLocal() async {
                final duongDanAnh = await chonVaLuuAnhLocal('bieu_mau');
                if (duongDanAnh != null) {
                  setModalState(() => hinhAnhLocalPath = duongDanAnh);
                }
              }

              return Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom),
                  child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(20))),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Tải lên Biểu mẫu mới',
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueAccent)),
                            const SizedBox(height: 15),
                            TextField(
                                controller: _tenController,
                                decoration: const InputDecoration(
                                    labelText: 'Tên biểu mẫu',
                                    border: OutlineInputBorder())),
                            const SizedBox(height: 12),
                            TextField(
                                controller: _moTaController,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                    labelText: 'Mô tả chi tiết',
                                    border: OutlineInputBorder())),
                            const SizedBox(height: 12),
                            TextField(
                                controller: _linkWordController,
                                decoration: InputDecoration(
                                    labelText:
                                        'Dán Link file Word/PDF (Google Drive...)',
                                    prefixIcon: const Icon(Icons.link,
                                        color: Colors.blue),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: chonAnhVaLuuLocal,
                              child: Container(
                                  height: 100,
                                  decoration: BoxDecoration(
                                      color: Colors.grey.withValues(alpha: 0.1),
                                      border: Border.all(
                                          color: Colors.grey.shade300),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: hinhAnhLocalPath != null
                                      ? ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Image.file(
                                              File(hinhAnhLocalPath!),
                                              fit: BoxFit.cover,
                                              width: double.infinity))
                                      : const Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                              Icon(Icons.add_photo_alternate,
                                                  color: Colors.grey, size: 30),
                                              SizedBox(height: 5),
                                              Text(
                                                  'Nhấn để đính kèm Ảnh (Tùy chọn)',
                                                  style: TextStyle(
                                                      color: Colors.grey))
                                            ])),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton(
                                onPressed: dangTaiAnhLen
                                    ? null
                                    : () async {
                                        if (_tenController.text.isNotEmpty) {
                                          String duongDanAnhCuoi =
                                              hinhAnhLocalPath ?? '';

                                          if (hinhAnhLocalPath != null &&
                                              hinhAnhLocalPath!.isNotEmpty) {
                                            setModalState(
                                                () => dangTaiAnhLen = true);
                                            final urlAnh =
                                                await taiAnhLenSupabaseStorage(
                                                    hinhAnhLocalPath!,
                                                    'bieu_mau');
                                            if (urlAnh != null) {
                                              duongDanAnhCuoi = urlAnh;
                                            }
                                            setModalState(
                                                () => dangTaiAnhLen = false);
                                          }

                                          final dataMoi = {
                                            'id': taoIdDuyNhat('bm'),
                                            'tenBieuMau':
                                                _tenController.text.trim(),
                                            'moTa': _moTaController.text.trim(),
                                            'ngayCapNhat':
                                                '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                                            'linkWord':
                                                _linkWordController.text.trim(),
                                            'hinhAnhLocalPath': duongDanAnhCuoi
                                          };
                                          setState(() => DataBaseGiaLap
                                              .bieuMauChungTu
                                              .insert(0, dataMoi));
                                          DataBaseGiaLap.luuVaoBoNho(
                                              'bieu_mau');
                                          SyncService.themVaoHangDoi(
                                              'INSERT_BIEU_MAU', dataMoi);

                                          _tenController.clear();
                                          _moTaController.clear();
                                          _linkWordController.clear();
                                          if (!context.mounted) return;
                                          Navigator.pop(context);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(const SnackBar(
                                                  content: Text(
                                                      'Đã cập nhật biểu mẫu!'),
                                                  backgroundColor:
                                                      Colors.green));
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        Theme.of(context).colorScheme.primary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15)),
                                child: dangTaiAnhLen
                                    ? const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white)),
                                          SizedBox(width: 10),
                                          Text('Đang tải ảnh lên...',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16)),
                                        ],
                                      )
                                    : const Text('Cập nhật lên hệ thống',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)))
                          ])));
            }));
  }

  void _thucHienXoa(Map<String, dynamic> bm) async {
    final duongDanAnh = bm['hinhAnhLocalPath']?.toString();
    if (duongDanAnh != null && duongDanAnh.isNotEmpty) {
      if (duongDanAnh.startsWith('http://') ||
          duongDanAnh.startsWith('https://')) {
        await xoaAnhTrenSupabaseStorage(duongDanAnh);
      } else {
        try {
          final anhCu = File(duongDanAnh);
          if (await anhCu.exists()) await anhCu.delete();
        } catch (e) {
          debugPrint('Không thể xoá ảnh biểu mẫu cũ: $e');
        }
      }
    }
    setState(() => DataBaseGiaLap.bieuMauChungTu.remove(bm));
    DataBaseGiaLap.luuVaoBoNho('bieu_mau');
    if (bm['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_BIEU_MAU', bm);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa biểu mẫu!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            leading: widget.onQuayLai != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: widget.onQuayLai)
                : null,
            title: const Text('Quản lý Biểu mẫu',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.bieuMauChungTu.isEmpty
            ? const Center(
                child: Text('Chưa có biểu mẫu nào. Bấm + để cập nhật nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.bieuMauChungTu.length,
                itemBuilder: (context, index) {
                  final bm = DataBaseGiaLap.bieuMauChungTu[index];
                  final bool coLink = bm['linkWord'] != null &&
                      bm['linkWord'].toString().isNotEmpty;
                  final bool coAnh = bm['hinhAnhLocalPath'] != null &&
                      bm['hinhAnhLocalPath'].toString().isNotEmpty;

                  return Dismissible(
                      key: Key(bm.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      onDismissed: (direction) => _thucHienXoa(bm),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ListTile(
                                    leading: const CircleAvatar(
                                        backgroundColor: Colors.green,
                                        child: Icon(Icons.description,
                                            color: Colors.white)),
                                    title: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          sttBadge(index + 1),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(
                                                  bm['tenBieuMau'] ?? '',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          Colors.blueAccent))),
                                        ]),
                                    subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (bm['moTa'] != null &&
                                              bm['moTa']
                                                  .toString()
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            Text(bm['moTa'] ?? ''),
                                          ],
                                          const SizedBox(height: 5),
                                          Text(
                                              'Ngày cập nhật: ${bm['ngayCapNhat']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                  fontStyle: FontStyle.italic))
                                        ])),
                                if (!coLink && !coAnh)
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 15, vertical: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                        color: Colors.orange
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color: Colors.orange
                                                .withValues(alpha: 0.3))),
                                    child: const Row(children: [
                                      Icon(Icons.warning_amber_rounded,
                                          color: Colors.orange, size: 20),
                                      SizedBox(width: 8),
                                      Expanded(
                                          child: Text(
                                              'Giảng viên chưa đính kèm file tài liệu hay hình ảnh cho biểu mẫu này.',
                                              style: TextStyle(
                                                  color: Colors.orange,
                                                  fontSize: 13,
                                                  fontStyle: FontStyle.italic)))
                                    ]),
                                  ),
                                if (coLink)
                                  const Padding(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: 15, vertical: 10),
                                      child: Row(children: [
                                        Icon(Icons.link,
                                            color: Colors.blue, size: 20),
                                        SizedBox(width: 5),
                                        Expanded(
                                            child: Text(
                                                'Đã đính kèm Link tài liệu',
                                                style: TextStyle(
                                                    color: Colors.blue,
                                                    fontWeight:
                                                        FontWeight.bold)))
                                      ])),
                                if (coAnh)
                                  Padding(
                                    padding: const EdgeInsets.all(15.0)
                                        .copyWith(top: 0),
                                    child: GestureDetector(
                                      onTap: () => moAnhBieuMauPhongTo(
                                          context, bm['hinhAnhLocalPath']!),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              widgetAnhBieuMau(
                                                  bm['hinhAnhLocalPath']!,
                                                  fit: BoxFit.cover,
                                                  width: double.infinity,
                                                  height: 150),
                                              Container(
                                                  padding:
                                                      const EdgeInsets.all(12),
                                                  decoration:
                                                      const BoxDecoration(
                                                          color: Colors.black54,
                                                          shape:
                                                              BoxShape.circle),
                                                  child: const Icon(
                                                      Icons.zoom_out_map,
                                                      color: Colors.white,
                                                      size: 24))
                                            ]),
                                      ),
                                    ),
                                  )
                              ])));
                }),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemBieuMau,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 9. MÀN HÌNH NGÂN HÀNG BÀI TẬP (GIẢNG VIÊN)
// ==========================================
class NganHangBaiTapGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const NganHangBaiTapGVScreen({super.key, this.onQuayLai});
  @override
  State<NganHangBaiTapGVScreen> createState() => _NganHangBaiTapGVScreenState();
}

class _NganHangBaiTapGVScreenState extends State<NganHangBaiTapGVScreen> {
  final _tieuDeController = TextEditingController();
  final _noiDungController = TextEditingController();

  @override
  void dispose() {
    _tieuDeController.dispose();
    _noiDungController.dispose();
    super.dispose();
  }

  void _hienThiFormThemBai() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => BackdropFilter(
              filter: ImageFilter.blur(
                  sigmaX: TrangThaiUngDung.glassBlurNotifier.value,
                  sigmaY: TrangThaiUngDung.glassBlurNotifier.value),
              child: Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom),
                  child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                          color: Theme.of(context)
                              .scaffoldBackgroundColor
                              .withValues(alpha: 0.95),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30)),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 20,
                                spreadRadius: 5)
                          ]),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                                child: Container(
                                    width: 50,
                                    height: 5,
                                    margin: const EdgeInsets.only(bottom: 25),
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.grey.withValues(alpha: 0.3),
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: Colors.blueAccent
                                          .withValues(alpha: 0.1),
                                      shape: BoxShape.circle),
                                  child: const Icon(Icons.post_add,
                                      color: Colors.blueAccent, size: 24)),
                              const SizedBox(width: 15),
                              const Text('Đăng bài tập mới',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5)),
                            ]),
                            const SizedBox(height: 25),
                            xayTruongNhapLieuHienDai(context,
                                controller: _tieuDeController,
                                label: 'Tiêu đề bài tập',
                                icon: Icons.title),
                            const SizedBox(height: 16),
                            xayTruongNhapLieuHienDai(context,
                                controller: _noiDungController,
                                label: 'Nội dung nghiệp vụ / Câu hỏi',
                                icon: Icons.description,
                                maxLines: 4),
                            const SizedBox(height: 30),
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF0284C7),
                                          Color(0xFF38BDF8)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF0284C7)
                                              .withValues(alpha: 0.3),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5))
                                    ]),
                                child: ElevatedButton(
                                    onPressed: () {
                                      if (_tieuDeController.text.isNotEmpty &&
                                          _noiDungController.text.isNotEmpty) {
                                        final dataMoi = {
                                          'id': taoIdDuyNhat('bt'),
                                          'tieuDe':
                                              _tieuDeController.text.trim(),
                                          'noiDung':
                                              _noiDungController.text.trim(),
                                          'ngayTao':
                                              '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}'
                                        };
                                        setState(() => DataBaseGiaLap
                                            .nganHangBaiTap
                                            .insert(0, dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho('bai_tap');
                                        SyncService.themVaoHangDoi(
                                            'INSERT_BAI_TAP', dataMoi);

                                        _tieuDeController.clear();
                                        _noiDungController.clear();
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'Đã đăng bài tập thành công!')));
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 18),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(15))),
                                    child: const Text('Đăng bài',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16))))
                          ]))),
            ));
  }

  Future<bool?> _xacNhanXoa(BuildContext context) {
    return showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Xác nhận xóa',
                    style: TextStyle(color: Colors.red)),
                content: const Text(
                    'Thầy/Cô có chắc chắn muốn xóa bài tập này khỏi hệ thống không?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Hủy',
                          style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      child: const Text('Xóa',
                          style: TextStyle(color: Colors.white)))
                ]));
  }

  void _thucHienXoa(Map<String, dynamic> bt) {
    setState(() => DataBaseGiaLap.nganHangBaiTap.remove(bt));
    DataBaseGiaLap.luuVaoBoNho('bai_tap');
    if (bt['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_BAI_TAP', bt);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa bài tập!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            leading: widget.onQuayLai != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: widget.onQuayLai)
                : null,
            title: const Text('Ngân hàng bài tập',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.nganHangBaiTap.isEmpty
            ? const Center(
                child: Text('Chưa có bài tập nào. Hãy bấm nút + để thêm nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.nganHangBaiTap.length,
                itemBuilder: (context, index) {
                  final bt = DataBaseGiaLap.nganHangBaiTap[index];
                  return Dismissible(
                      key: Key(bt.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async =>
                          await _xacNhanXoa(context),
                      onDismissed: (direction) => _thucHienXoa(bt),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: ListTile(
                              onLongPress: () async {
                                bool? dongY = await _xacNhanXoa(context);
                                if (dongY == true) _thucHienXoa(bt);
                              },
                              leading: const CircleAvatar(
                                  backgroundColor: Colors.orange,
                                  child: Icon(Icons.assignment,
                                      color: Colors.white)),
                              title: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    sttBadge(index + 1),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(bt['tieuDe'] ?? '',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold))),
                                  ]),
                              subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 5),
                                    Text(bt['noiDung'] ?? ''),
                                    const SizedBox(height: 5),
                                    Text('Ngày đăng: ${bt['ngayTao']}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey,
                                            fontStyle: FontStyle.italic))
                                  ]))));
                }),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemBai,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 10. MÀN HÌNH QUẢN LÝ CẨM NANG (GIẢNG VIÊN)
// ==========================================
class QuanLyCamNangGVScreen extends StatefulWidget {
  const QuanLyCamNangGVScreen({super.key});
  @override
  State<QuanLyCamNangGVScreen> createState() => _QuanLyCamNangGVScreenState();
}

class _QuanLyCamNangGVScreenState extends State<QuanLyCamNangGVScreen> {
  final _tieuDeController = TextEditingController();
  final _noiDungController = TextEditingController();

  @override
  void dispose() {
    _tieuDeController.dispose();
    _noiDungController.dispose();
    super.dispose();
  }

  void _hienThiFormThemCamNang() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => BackdropFilter(
              filter: ImageFilter.blur(
                  sigmaX: TrangThaiUngDung.glassBlurNotifier.value,
                  sigmaY: TrangThaiUngDung.glassBlurNotifier.value),
              child: Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom),
                  child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                          color: Theme.of(context)
                              .scaffoldBackgroundColor
                              .withValues(alpha: 0.95),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30)),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 20,
                                spreadRadius: 5)
                          ]),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                                child: Container(
                                    width: 50,
                                    height: 5,
                                    margin: const EdgeInsets.only(bottom: 25),
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.grey.withValues(alpha: 0.3),
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: Colors.blueAccent
                                          .withValues(alpha: 0.1),
                                      shape: BoxShape.circle),
                                  child: const Icon(Icons.lightbulb_outline,
                                      color: Colors.blueAccent, size: 24)),
                              const SizedBox(width: 15),
                              const Text('Đăng kinh nghiệm mới',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5)),
                            ]),
                            const SizedBox(height: 25),
                            xayTruongNhapLieuHienDai(context,
                                controller: _tieuDeController,
                                label: 'Tiêu đề ngắn gọn',
                                icon: Icons.title),
                            const SizedBox(height: 16),
                            xayTruongNhapLieuHienDai(context,
                                controller: _noiDungController,
                                label: 'Chi tiết lời khuyên / Yêu cầu',
                                icon: Icons.description,
                                maxLines: 4),
                            const SizedBox(height: 30),
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF0284C7),
                                          Color(0xFF38BDF8)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF0284C7)
                                              .withValues(alpha: 0.3),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5))
                                    ]),
                                child: ElevatedButton(
                                    onPressed: () {
                                      if (_tieuDeController.text.isNotEmpty &&
                                          _noiDungController.text.isNotEmpty) {
                                        final dataMoi = {
                                          'id': taoIdDuyNhat('cn'),
                                          'tieuDe':
                                              _tieuDeController.text.trim(),
                                          'noiDung':
                                              _noiDungController.text.trim()
                                        };
                                        setState(() => DataBaseGiaLap
                                            .camNangThucTap
                                            .insert(0, dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho('cam_nang');
                                        SyncService.themVaoHangDoi(
                                            'INSERT_CAM_NANG', dataMoi);

                                        _tieuDeController.clear();
                                        _noiDungController.clear();
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'Đã cập nhật Cẩm nang!')));
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 18),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(15))),
                                    child: const Text('Đăng lên Cẩm nang',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16))))
                          ]))),
            ));
  }

  Future<bool?> _xacNhanXoa(BuildContext context) {
    return showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Xác nhận xóa',
                    style: TextStyle(color: Colors.red)),
                content: const Text(
                    'Xóa quy tắc này khỏi cẩm nang chung của sinh viên?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Hủy',
                          style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      child: const Text('Xóa',
                          style: TextStyle(color: Colors.white)))
                ]));
  }

  void _thucHienXoa(Map<String, dynamic> cn) {
    setState(() => DataBaseGiaLap.camNangThucTap.remove(cn));
    DataBaseGiaLap.luuVaoBoNho('cam_nang');
    if (cn['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_CAM_NANG', cn);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa khỏi cẩm nang!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            title: const Text('Quản lý Cẩm nang',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.camNangThucTap.isEmpty
            ? const Center(child: Text('Chưa có cẩm nang nào. Hãy thêm nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.camNangThucTap.length,
                itemBuilder: (context, index) {
                  final cn = DataBaseGiaLap.camNangThucTap[index];
                  return Dismissible(
                      key: Key(cn.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async =>
                          await _xacNhanXoa(context),
                      onDismissed: (direction) => _thucHienXoa(cn),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: ExpansionTile(
                              leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE3F2FD),
                                  child: Icon(Icons.lightbulb,
                                      color: Colors.orange)),
                              title: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    sttBadge(index + 1),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(cn['tieuDe'] ?? '',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: Colors.blueAccent))),
                                  ]),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(16.0)
                                        .copyWith(top: 0),
                                    child: Text(cn['noiDung'] ?? '',
                                        style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.color,
                                            height: 1.5)))
                              ])));
                }),
        floatingActionButton: FloatingActionButton(
            onPressed: _hienThiFormThemCamNang,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 10.B MÀN HÌNH QUẢN LÝ TIẾN ĐỘ THỰC TẬP (GIẢNG VIÊN)
// ==========================================
class QuanLyTienDoGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const QuanLyTienDoGVScreen({super.key, this.onQuayLai});

  @override
  State<QuanLyTienDoGVScreen> createState() => _QuanLyTienDoGVScreenState();
}

class _QuanLyTienDoGVScreenState extends State<QuanLyTienDoGVScreen> {
  final _tuanController = TextEditingController();
  final _viecController = TextEditingController();
  final _hanNopController = TextEditingController();

  @override
  void dispose() {
    _tuanController.dispose();
    _viecController.dispose();
    _hanNopController.dispose();
    super.dispose();
  }

  void _hienThiFormThemTienDo() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => BackdropFilter(
              filter: ImageFilter.blur(
                  sigmaX: TrangThaiUngDung.glassBlurNotifier.value,
                  sigmaY: TrangThaiUngDung.glassBlurNotifier.value),
              child: Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom),
                  child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                          color: Theme.of(context)
                              .scaffoldBackgroundColor
                              .withValues(alpha: 0.95),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30)),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 20,
                                spreadRadius: 5)
                          ]),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                                child: Container(
                                    width: 50,
                                    height: 5,
                                    margin: const EdgeInsets.only(bottom: 25),
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.grey.withValues(alpha: 0.3),
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: Colors.blueAccent
                                          .withValues(alpha: 0.1),
                                      shape: BoxShape.circle),
                                  child: const Icon(Icons.calendar_month,
                                      color: Colors.blueAccent, size: 24)),
                              const SizedBox(width: 15),
                              const Text('Đăng tiến độ mới',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5)),
                            ]),
                            const SizedBox(height: 25),
                            xayTruongNhapLieuHienDai(context,
                                controller: _tuanController,
                                label: 'Giai đoạn (VD: Tuần 1 - Tuần 2)',
                                icon: Icons.view_week),
                            const SizedBox(height: 16),
                            xayTruongNhapLieuHienDai(context,
                                controller: _viecController,
                                label: 'Công việc cần làm',
                                icon: Icons.work_outline,
                                maxLines: 2),
                            const SizedBox(height: 16),
                            xayTruongNhapLieuHienDai(context,
                                controller: _hanNopController,
                                label: 'Hạn nộp (VD: 30/06/2026)',
                                icon: Icons.event_available),
                            const SizedBox(height: 30),
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF0284C7),
                                          Color(0xFF38BDF8)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF0284C7)
                                              .withValues(alpha: 0.3),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5))
                                    ]),
                                child: ElevatedButton(
                                    onPressed: () {
                                      if (_tuanController.text.isNotEmpty &&
                                          _viecController.text.isNotEmpty &&
                                          _hanNopController.text.isNotEmpty) {
                                        final dataMoi = {
                                          'id': taoIdDuyNhat('td'),
                                          'tuan': _tuanController.text.trim(),
                                          'viec': _viecController.text.trim(),
                                          'hanNop':
                                              _hanNopController.text.trim()
                                        };
                                        setState(() => DataBaseGiaLap
                                            .tienDoThucTap
                                            .add(dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho('tien_do');
                                        SyncService.themVaoHangDoi(
                                            'INSERT_TIEN_DO', dataMoi);

                                        _tuanController.clear();
                                        _viecController.clear();
                                        _hanNopController.clear();
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'Đã thêm tiến độ thành công!')));
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 18),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(15))),
                                    child: const Text('Thêm tiến độ',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16))))
                          ]))),
            ));
  }

  Future<bool?> _xacNhanXoa(BuildContext context) {
    return showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Xác nhận xóa',
                    style: TextStyle(color: Colors.red)),
                content: const Text(
                    'Xóa lịch trình này khỏi Tiến độ chung của sinh viên?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Hủy',
                          style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      child: const Text('Xóa',
                          style: TextStyle(color: Colors.white)))
                ]));
  }

  void _thucHienXoa(Map<String, dynamic> td) {
    setState(() => DataBaseGiaLap.tienDoThucTap.remove(td));
    DataBaseGiaLap.luuVaoBoNho('tien_do');
    if (td['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_TIEN_DO', td);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa khỏi lịch trình!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            leading: widget.onQuayLai != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: widget.onQuayLai)
                : null,
            title: const Text('Quản lý Tiến độ',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.tienDoThucTap.isEmpty
            ? const Center(child: Text('Chưa có lịch trình nào. Hãy thêm nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.tienDoThucTap.length,
                itemBuilder: (context, index) {
                  final td = DataBaseGiaLap.tienDoThucTap[index];
                  return Dismissible(
                      key: Key(td.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async =>
                          await _xacNhanXoa(context),
                      onDismissed: (direction) => _thucHienXoa(td),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(td['tuan'] ?? '',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.blue)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(td['viec'] ?? '',
                                        style: const TextStyle(fontSize: 14)),
                                    const SizedBox(height: 8),
                                    Text(td['hanNop'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.red,
                                            fontStyle: FontStyle.italic,
                                            fontWeight: FontWeight.bold))
                                  ]))));
                }),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemTienDo,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 11. MÀN HÌNH XEM BIỂU MẪU (SINH VIÊN)
// ==========================================
class BieuMauChungTuSVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const BieuMauChungTuSVScreen({super.key, this.onQuayLai});

  @override
  State<BieuMauChungTuSVScreen> createState() => _BieuMauChungTuSVScreenState();
}

class _BieuMauChungTuSVScreenState extends State<BieuMauChungTuSVScreen> {
  final _searchController = TextEditingController();
  String _tuKhoaTimKiem = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _xemTrucTiep(BuildContext context, String url) async {
    final linkDaXuLy = BoXuLyLink.phanTichLinkDrive(url);
    final Uri uri = Uri.parse(linkDaXuLy['preview']!);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.inAppWebView);
    } else {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thể mở file này!')));
      }
    }
  }

  Future<void> _taiThangVeMay(BuildContext context, String url) async {
    final linkDaXuLy = BoXuLyLink.phanTichLinkDrive(url);
    final Uri uri = Uri.parse(linkDaXuLy['download']!);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Đang tải file Word/PDF về máy...'),
            backgroundColor: Colors.green));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.bieuMauPhienBanNotifier,
      builder: (context, _, __) {
        final String tuKhoa = _tuKhoaTimKiem.trim().toLowerCase();
        final danhSachLoc = tuKhoa.isEmpty
            ? DataBaseGiaLap.bieuMauChungTu
            : DataBaseGiaLap.bieuMauChungTu.where((bm) {
                final ten = (bm['tenBieuMau'] ?? '').toString().toLowerCase();
                final moTa = (bm['moTa'] ?? '').toString().toLowerCase();
                return ten.contains(tuKhoa) || moTa.contains(tuKhoa);
              }).toList();

        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Biểu mẫu & Chứng từ',
                  style: TextStyle(color: Colors.white, fontSize: 16))),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 15, 15, 5),
                child: ValueListenableBuilder<double>(
                  valueListenable: TrangThaiUngDung.glassBlurNotifier,
                  builder: (context, blurValue, child) {
                    final bool isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                            sigmaX: blurValue, sigmaY: blurValue),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.white.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.5),
                                width: 1.2),
                          ),
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _tuKhoaTimKiem = val),
                    decoration: InputDecoration(
                      hintText: 'Tìm biểu mẫu theo tên hoặc mô tả...',
                      prefixIcon: const Icon(Icons.search, color: Colors.blue),
                      suffixIcon: _tuKhoaTimKiem.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, color: Colors.grey),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _tuKhoaTimKiem = '');
                              },
                            ),
                      filled: false,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: DataBaseGiaLap.bieuMauChungTu.isEmpty
                    ? const Center(
                        child: Text('Hệ thống chưa cập nhật biểu mẫu nào.',
                            style: TextStyle(color: Colors.grey)))
                    : danhSachLoc.isEmpty
                        ? const Center(
                            child: Text('Không tìm thấy biểu mẫu phù hợp.',
                                style: TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(15, 5, 15, 15),
                            itemCount: danhSachLoc.length,
                            itemBuilder: (context, index) {
                              final bm = danhSachLoc[index];
                              final bool coLink = bm['linkWord'] != null &&
                                  bm['linkWord'].toString().isNotEmpty;
                              final bool coAnh = bm['hinhAnhLocalPath'] !=
                                      null &&
                                  bm['hinhAnhLocalPath'].toString().isNotEmpty;

                              return Card(
                                color: Theme.of(context).cardColor,
                                margin: const EdgeInsets.only(bottom: 15),
                                elevation: 3,
                                shadowColor: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.2)
                                    : Colors.black26,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                        color: Colors.blue
                                            .withValues(alpha: 0.3))),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(15),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            sttBadge(index + 1),
                                            const SizedBox(width: 8),
                                            const Icon(Icons.description,
                                                color: Colors.blue, size: 24),
                                            const SizedBox(width: 10),
                                            Expanded(
                                                child: Text(
                                                    bm['tenBieuMau'] ?? '',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 16,
                                                        color:
                                                            Colors.blueAccent)))
                                          ]),
                                          const Divider(),
                                          if (bm['moTa'] != null &&
                                              bm['moTa']
                                                  .toString()
                                                  .isNotEmpty) ...[
                                            Text(bm['moTa'] ?? '',
                                                style: const TextStyle(
                                                    fontSize: 14)),
                                            const SizedBox(height: 10)
                                          ],
                                          Text('Cập nhật: ${bm['ngayCapNhat']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                          if (!coLink && !coAnh)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  top: 15),
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                  color: Colors.orange
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                      color: Colors.orange
                                                          .withValues(
                                                              alpha: 0.3))),
                                              child: const Row(children: [
                                                Icon(
                                                    Icons.warning_amber_rounded,
                                                    color: Colors.orange,
                                                    size: 20),
                                                SizedBox(width: 8),
                                                Expanded(
                                                    child: Text(
                                                        'Giảng viên chưa đính kèm file tài liệu hay hình ảnh cho biểu mẫu này.',
                                                        style: TextStyle(
                                                            color:
                                                                Colors.orange,
                                                            fontSize: 13,
                                                            fontStyle: FontStyle
                                                                .italic)))
                                              ]),
                                            ),
                                          if (coLink)
                                            Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                            horizontal: 15,
                                                            vertical: 5)
                                                        .copyWith(top: 15),
                                                child: Row(children: [
                                                  Expanded(
                                                      child: OutlinedButton.icon(
                                                          onPressed: () => _xemTrucTiep(
                                                              context,
                                                              bm['linkWord']!),
                                                          icon: const Icon(
                                                              Icons.public,
                                                              color:
                                                                  Colors.blue,
                                                              size: 18),
                                                          label: const Text(
                                                              'Mở Link Web',
                                                              style: TextStyle(
                                                                  color: Colors
                                                                      .blue)),
                                                          style: OutlinedButton.styleFrom(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                      vertical:
                                                                          12)))),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                      child: ElevatedButton.icon(
                                                          onPressed: () => _taiThangVeMay(
                                                              context,
                                                              bm['linkWord']!),
                                                          icon: const Icon(
                                                              Icons.download,
                                                              color:
                                                                  Colors.white,
                                                              size: 18),
                                                          label: const Text(
                                                              'Tải file',
                                                              style: TextStyle(
                                                                  color: Colors
                                                                      .white)),
                                                          style: ElevatedButton.styleFrom(
                                                              backgroundColor:
                                                                  Theme.of(context)
                                                                      .colorScheme
                                                                      .primary,
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                      vertical: 12)))),
                                                ])),
                                        ],
                                      ),
                                    ),
                                    if (coAnh)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            15, 5, 15, 15),
                                        child: ElevatedButton.icon(
                                          onPressed: () => moAnhBieuMauPhongTo(
                                              context, bm['hinhAnhLocalPath']!),
                                          icon: const Icon(Icons.image_search,
                                              color: Colors.white),
                                          label: const Text(
                                              'Xem ảnh Biểu mẫu (Offline)',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold)),
                                          style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF37474F),
                                              elevation: 2,
                                              minimumSize: const Size(
                                                  double.infinity, 45),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          10))),
                                        ),
                                      )
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ==========================================
// 12. MÀN HÌNH BÀI TẬP ĐỊNH KHOẢN (SINH VIÊN)
// ==========================================
class BaiTapDinhKhoanSVScreen extends StatelessWidget {
  final VoidCallback? onQuayLai;
  const BaiTapDinhKhoanSVScreen({super.key, this.onQuayLai});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.baiTapPhienBanNotifier,
      builder: (context, _, __) {
        return Scaffold(
            appBar: AppBar(
                leading: onQuayLai != null
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: onQuayLai)
                    : null,
                title: const Text('Bài tập từ Giảng viên',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: DataBaseGiaLap.nganHangBaiTap.isEmpty
                ? const Center(
                    child: Text('Hiện chưa có bài tập nào từ Thầy/Cô.',
                        style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: DataBaseGiaLap.nganHangBaiTap.length,
                    itemBuilder: (context, index) {
                      final bt = DataBaseGiaLap.nganHangBaiTap[index];
                      return Card(
                          color: Theme.of(context).cardColor,
                          margin: const EdgeInsets.only(bottom: 15),
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                  color: Colors.blue.withValues(alpha: 0.3))),
                          child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      sttBadge(index + 1),
                                      const SizedBox(width: 8),
                                      const Icon(Icons.star,
                                          color: Colors.orange, size: 20),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: Text(bt['tieuDe'] ?? '',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.blueAccent)))
                                    ]),
                                    const Divider(),
                                    Text(bt['noiDung'] ?? '',
                                        style: const TextStyle(fontSize: 15)),
                                    const SizedBox(height: 15),
                                    Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Đăng ngày: ${bt['ngayTao']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                          ElevatedButton.icon(
                                              onPressed: () => moKhungChat(
                                                  context,
                                                  cauHoiGoiY: bt['noiDung']),
                                              icon: const Icon(
                                                  Icons.lightbulb_outline,
                                                  size: 16,
                                                  color: Colors.white),
                                              label: const Text('Hỏi Trợ lý AI',
                                                  style: TextStyle(
                                                      color: Colors.white)),
                                              style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      Colors.orange))
                                        ])
                                  ])));
                    }));
      },
    );
  }
}

// ==========================================
// 13. MÀN HÌNH CHECKLIST (SINH VIÊN)
// ==========================================
class ChecklistThucTapScreen extends StatefulWidget {
  const ChecklistThucTapScreen({super.key});
  @override
  State<ChecklistThucTapScreen> createState() => _ChecklistThucTapScreenState();
}

class _ChecklistThucTapScreenState extends State<ChecklistThucTapScreen> {
  List<Map<String, dynamic>> _congViec = [];
  String _maSV = '';
  final _taskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _taiChecklistOffline();
  }

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  Future<void> _taiChecklistOffline() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _maSV = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
    final String keyLuuTru = 'checklist_luu_tru_$_maSV';
    final String? duLieuLuu = prefs.getString(keyLuuTru);

    if (duLieuLuu != null && duLieuLuu.isNotEmpty) {
      try {
        setState(() {
          final List<dynamic> decoded = json.decode(duLieuLuu);
          _congViec = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        });
      } catch (e) {
        prefs.remove(keyLuuTru);
      }
    }

    if (_congViec.isEmpty) {
      setState(() {
        _congViec = [
          {
            'ten': 'Nộp giấy giới thiệu thực tập cho đơn vị',
            'hoanThanh': false
          },
          {
            'ten': 'Xin số liệu Báo cáo tài chính năm gần nhất',
            'hoanThanh': false
          },
          {'ten': 'Ghi chép sổ nhật ký thực tập tuần 1 & 2', 'hoanThanh': false}
        ];
      });
    }
  }

  Future<void> _luuChecklistOffline() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('checklist_luu_tru_$_maSV', json.encode(_congViec));
  }

  void _hienFormThemTask() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20))),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Thêm việc cần làm',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueAccent)),
                      const SizedBox(height: 15),
                      TextField(
                          controller: _taskController,
                          autofocus: true,
                          decoration: const InputDecoration(
                              labelText: 'Tên công việc (VD: Xin photo sổ quỹ)',
                              border: OutlineInputBorder())),
                      const SizedBox(height: 20),
                      ElevatedButton(
                          onPressed: () {
                            if (_taskController.text.isNotEmpty) {
                              setState(() => _congViec.add({
                                    'ten': _taskController.text.trim(),
                                    'hoanThanh': false
                                  }));
                              _luuChecklistOffline();
                              _taskController.clear();
                              Navigator.pop(context);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 15)),
                          child: const Text('Thêm vào Checklist',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)))
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            title: const Text('Checklist cá nhân',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: _congViec.isEmpty
            ? const Center(
                child: Text('Checklist trống. Hãy thêm việc cần làm!',
                    style: TextStyle(color: Colors.grey)))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: _congViec.length,
                itemBuilder: (context, index) {
                  return Dismissible(
                      key: Key(_congViec[index]['ten'] + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                              color: Colors.red.shade400,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.white)),
                      onDismissed: (direction) {
                        setState(() => _congViec.removeAt(index));
                        _luuChecklistOffline();
                      },
                      child: Card(
                          color: Theme.of(context).cardColor,
                          margin: const EdgeInsets.only(bottom: 10),
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          child: CheckboxListTile(
                              activeColor: Colors.green,
                              title: Text(_congViec[index]['ten'],
                                  style: TextStyle(
                                      decoration: _congViec[index]['hoanThanh']
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                      color: _congViec[index]['hoanThanh']
                                          ? Colors.grey
                                          : Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.color)),
                              value: _congViec[index]['hoanThanh'],
                              onChanged: (bool? value) {
                                setState(() =>
                                    _congViec[index]['hoanThanh'] = value!);
                                _luuChecklistOffline();
                              })));
                }),
        floatingActionButton: FloatingActionButton(
            onPressed: _hienFormThemTask,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 14. MÀN HÌNH CẨM NANG THỰC TẬP (SINH VIÊN)
// ==========================================
class CamNangThucTapScreen extends StatelessWidget {
  const CamNangThucTapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.camNangPhienBanNotifier,
      builder: (context, _, __) {
        final camNang = DataBaseGiaLap.camNangThucTap;
        return Scaffold(
            appBar: AppBar(
                title: const Text('Cẩm nang thực tập',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: camNang.isEmpty
                ? const Center(
                    child: Text('Chưa có cẩm nang nào từ Giảng viên.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: camNang.length,
                    itemBuilder: (context, index) {
                      return Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: ExpansionTile(
                              leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFE3F2FD),
                                  child: Icon(Icons.lightbulb,
                                      color: Colors.orange)),
                              title: Text(camNang[index]['tieuDe'] ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: Colors.blueAccent)),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(16.0)
                                        .copyWith(top: 0),
                                    child: Text(camNang[index]['noiDung'] ?? '',
                                        style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.color,
                                            height: 1.5)))
                              ]));
                    }));
      },
    );
  }
}

// ==========================================
// 15. MÀN HÌNH LỊCH TRÌNH VÀ TIẾN ĐỘ THỰC TẬP
// ==========================================
class LichNopBaoCaoScreen extends StatelessWidget {
  const LichNopBaoCaoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.tienDoPhienBanNotifier,
      builder: (context, _, __) {
        final mieuTaTienDo = DataBaseGiaLap.tienDoThucTap;

        return Scaffold(
            appBar: AppBar(
                title: const Text('Lịch nộp & Lộ trình',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: mieuTaTienDo.isEmpty
                ? const Center(child: Text('Chưa có lịch trình thực tập nào.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: mieuTaTienDo.length,
                    itemBuilder: (context, index) {
                      final l = mieuTaTienDo[index];
                      return Card(
                          color: Theme.of(context).cardColor,
                          margin: const EdgeInsets.only(bottom: 15),
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          borderOnForeground: true,
                          child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(l['tuan'] ?? '',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.blue)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(l['viec'] ?? '',
                                        style: const TextStyle(fontSize: 14)),
                                    const SizedBox(height: 8),
                                    Text(l['hanNop'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.red,
                                            fontStyle: FontStyle.italic,
                                            fontWeight: FontWeight.bold))
                                  ])));
                    }));
      },
    );
  }
}

// ==========================================
// CÁC WIDGET PHỤ TRỢ CHUNG
// ==========================================

Widget sttBadge(int stt, {Color color = const Color(0xFF0284C7)}) {
  return Container(
    width: 26,
    height: 26,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Text(
      '$stt',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
    ),
  );
}

class BongBongChat extends StatefulWidget {
  final String tinNhan;
  final bool laCuaMinh;
  final String? hinhAnhLocalPath;
  final VoidCallback? onSwipeRight;
  // Trích dẫn tin nhắn được trả lời (nếu có) - hiển thị dòng
  // "↩ Bạn đã trả lời ..." phía trên bong bóng, tách biệt khỏi nội dung
  final String? traLoiTrichDan;
  final bool? traLoiLaCuaMinh;

  const BongBongChat({
    super.key,
    required this.tinNhan,
    required this.laCuaMinh,
    this.hinhAnhLocalPath,
    this.onSwipeRight,
    this.traLoiTrichDan,
    this.traLoiLaCuaMinh,
  });

  @override
  State<BongBongChat> createState() => _BongBongChatState();
}

class _BongBongChatState extends State<BongBongChat>
    with SingleTickerProviderStateMixin {
  // Độ lệch hiện tại khi kéo (dương = kéo phải, âm = kéo trái)
  double _dx = 0.0;
  bool _daRung = false;

  late final AnimationController _controllerNay;
  Animation<double>? _animNayVe;

  // Ngưỡng để kích hoạt trả lời (giống điểm "khớp" của Messenger)
  static const double _nguongTraLoi = 55.0;
  // Kéo quá ngưỡng thì có lực cản, không trôi tự do vô hạn
  static const double _keoToiDaMem = 95.0;

  @override
  void initState() {
    super.initState();
    _controllerNay = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        if (_animNayVe != null) setState(() => _dx = _animNayVe!.value);
      });
  }

  @override
  void dispose() {
    _controllerNay.dispose();
    super.dispose();
  }

  void _xuLyKeo(DragUpdateDetails details) {
    // Chỉ cho kéo đúng 1 chiều tùy theo tin nhắn của ai
    double denta = details.delta.dx;
    double dxMoi = _dx + denta;

    if (widget.laCuaMinh) {
      // Tin nhắn của mình: chỉ kéo được sang trái (âm)
      if (dxMoi > 0) dxMoi = 0;
    } else {
      // Tin nhắn đối phương: chỉ kéo được sang phải (dương)
      if (dxMoi < 0) dxMoi = 0;
    }

    // Hiệu ứng dây cao su: càng kéo xa ngưỡng càng "ì" lại
    final khoangCach = dxMoi.abs();
    if (khoangCach > _nguongTraLoi) {
      final vuotQua = khoangCach - _nguongTraLoi;
      final vuotQuaGiamBot = vuotQua * 0.35; // lực cản
      final gioiHan = _nguongTraLoi +
          (_keoToiDaMem - _nguongTraLoi) *
              (vuotQuaGiamBot /
                  (vuotQuaGiamBot + (_keoToiDaMem - _nguongTraLoi)));
      dxMoi = widget.laCuaMinh ? -gioiHan : gioiHan;
    }

    final vuotNguong = dxMoi.abs() >= _nguongTraLoi;
    if (vuotNguong && !_daRung) {
      _daRung = true;
      HapticFeedback.mediumImpact(); // Rung "khớp" y hệt Messenger
    } else if (!vuotNguong && _daRung) {
      _daRung = false;
    }

    setState(() => _dx = dxMoi);
  }

  void _xuLyThaTay(DragEndDetails details) {
    final vuotNguong = _dx.abs() >= _nguongTraLoi;
    if (vuotNguong && widget.onSwipeRight != null) {
      widget.onSwipeRight!();
    }
    _daRung = false;
    // Bong bóng tự nảy về vị trí cũ
    _animNayVe = Tween<double>(begin: _dx, end: 0.0).animate(
      CurvedAnimation(parent: _controllerNay, curve: Curves.easeOutCubic),
    );
    _controllerNay.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mauNenKhach = isDark ? const Color(0xFF2A2F3F) : Colors.grey.shade300;
    final mauNenMinh = isDark ? const Color(0xFF38BDF8) : Colors.blue.shade600;
    final mauChuKhach = isDark ? Colors.white : Colors.black87;
    final laCuaMinh = widget.laCuaMinh;
    final tinNhan = widget.tinNhan;

    // Dòng "↩ Bạn đã trả lời ..." + trích dẫn mờ, hiển thị tách biệt phía trên bong bóng
    Widget? headerTraLoi;
    if (widget.traLoiTrichDan != null && widget.traLoiTrichDan!.isNotEmpty) {
      final tenDoiTuong =
          (widget.traLoiLaCuaMinh == true) ? 'chính mình' : 'Trợ lý AI';
      final mauMo = isDark ? Colors.white38 : Colors.black38;
      headerTraLoi = Opacity(
        opacity: 0.65,
        child: Padding(
          padding: EdgeInsets.only(
              bottom: 4, left: laCuaMinh ? 0 : 4, right: laCuaMinh ? 4 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(Icons.reply_rounded, size: 12, color: mauMo),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Column(
                    crossAxisAlignment: laCuaMinh
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Bạn đã trả lời $tenDoiTuong',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: mauMo)),
                      Text(widget.traLoiTrichDan!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                              color: mauMo)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget bubble = Align(
        alignment: laCuaMinh ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
            crossAxisAlignment:
                laCuaMinh ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (headerTraLoi != null) headerTraLoi,
              Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                      color: laCuaMinh ? mauNenMinh : mauNenKhach,
                      borderRadius: BorderRadius.circular(18).copyWith(
                          bottomRight: laCuaMinh
                              ? const Radius.circular(4)
                              : const Radius.circular(18),
                          bottomLeft: !laCuaMinh
                              ? const Radius.circular(4)
                              : const Radius.circular(18)),
                      boxShadow: [
                        BoxShadow(
                            color: laCuaMinh
                                ? (isDark
                                    ? mauNenMinh.withValues(alpha: 0.15)
                                    : mauNenMinh.withValues(alpha: 0.2))
                                : (isDark ? Colors.black26 : Colors.black12),
                            blurRadius: 4,
                            offset: const Offset(0, 2))
                      ]),
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75),
                  child: Column(
                      mainAxisSize:
                          MainAxisSize.min, // Giữ bong bóng ôm sát Text
                      crossAxisAlignment: laCuaMinh
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (widget.hinhAnhLocalPath != null &&
                            widget.hinhAnhLocalPath!.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: widgetAnhBieuMau(
                                      widget.hinhAnhLocalPath!,
                                      width: 200,
                                      fit: BoxFit.cover))),
                        if (tinNhan.isNotEmpty)
                          Text(tinNhan.replaceAll('**', ''),
                              style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.35,
                                  color:
                                      laCuaMinh ? Colors.white : mauChuKhach))
                      ])),
            ]));

    bubble = GestureDetector(
      onLongPress: () {
        if (tinNhan.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: tinNhan));
          TrangThaiUngDung.khoaThongBaoToanCuc.currentState
              ?.showSnackBar(SnackBar(
            content: const Text('Đã sao chép tin nhắn!',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.green.shade600,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ));
        }
      },
      child: bubble,
    );

    final tienDo = (_dx.abs() / _nguongTraLoi).clamp(0.0, 1.0);
    final vuotNguong = _dx.abs() >= _nguongTraLoi;

    return GestureDetector(
      onHorizontalDragUpdate: _xuLyKeo,
      onHorizontalDragEnd: _xuLyThaTay,
      child: Stack(
        alignment: laCuaMinh ? Alignment.centerRight : Alignment.centerLeft,
        children: [
          // Icon trả lời hiện dần phía sau bong bóng khi kéo, y hệt Messenger
          if (_dx != 0)
            Padding(
              padding: EdgeInsets.only(
                  left: laCuaMinh ? 0 : 14, right: laCuaMinh ? 14 : 0),
              child: Opacity(
                opacity: tienDo,
                child: Transform.scale(
                  scale: 0.55 + (tienDo * (vuotNguong ? 0.7 : 0.45)),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: vuotNguong
                          ? mauNenMinh
                          : (isDark
                              ? const Color(0xFF2A2F3F)
                              : Colors.grey.shade300),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.reply_rounded,
                        color: vuotNguong
                            ? Colors.white
                            : (isDark ? Colors.white70 : Colors.black54),
                        size: 20),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dx, 0),
            child: bubble,
          ),
        ],
      ),
    );
  }
}

class BongBongDangGo extends StatelessWidget {
  const BongBongDangGo({super.key});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
        alignment: Alignment.centerLeft,
        child: Container(
            margin: const EdgeInsets.only(bottom: 15),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2A2F3F) : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(15)
                    .copyWith(bottomLeft: const Radius.circular(0))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                          Theme.of(context).colorScheme.primary))),
              const SizedBox(width: 12),
              Text('Chuyên gia ảo đang xử lý...',
                  style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : Colors.black54))
            ])));
  }
}
