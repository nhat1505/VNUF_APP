import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/material.dart';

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

  static final ValueNotifier<bool> giamChuyenDongNotifier = ValueNotifier(false);
  static final ValueNotifier<bool> hieuUngTrangChuNotifier = ValueNotifier(true);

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

LinearGradient nenHeaderTrong(Color accent, [Color? nenUngDung]) {
  final nen = nenUngDung ?? accent;
  final sang = Color.lerp(accent, Colors.white, 0.25)!;
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(accent, Colors.black, 0.45)!,
      accent,
      sang,
      nen,
    ],
    stops: const [0, 0.42, 0.78, 1],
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
