import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui'; // Bắt buộc cho hiệu ứng kính mờ (BackdropFilter)
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ==========================================
// BIẾN QUẢN LÝ TRẠNG THÁI GIAO DIỆN SÁNG / TỐI
// ==========================================
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);
final ValueNotifier<double> textScaleNotifier = ValueNotifier(1.0);
// ==========================================
// CẤU HÌNH SUPABASE
// ==========================================
const String supabaseUrl = 'https://ocuqykkbohdkvbndutlc.supabase.co';
const String supabaseAnonKey = 'sb_publishable_RLF8h5Srl4M_qc_kkkJaKQ_QZkNanBL';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // KHỞI TẠO SUPABASE
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      // anonKey đã deprecated trong bản supabase_flutter mới, dùng
      // publishableKey thay thế (cùng giá trị, chỉ đổi tên tham số).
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
  textScaleNotifier.value = savedScale;

  // ĐỒNG BỘ 2 CHIỀU VỚI MÁY CHỦ (đồng bộ ngay lúc mở app)
  await SyncService.dongBoLenMay();
  await SyncService.keoDuLieuVeMay();

  // LẮNG NGHE MẠNG: khi mạng vừa có lại trong lúc app đang chạy,
  // tự động đẩy hàng đợi lên Supabase - không cần khởi động lại app.
  SyncService.khoiDongLangNgheMang();

  runApp(const VNUFApp());
}

class VNUFApp extends StatelessWidget {
  const VNUFApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, ThemeMode currentMode, __) {
        // Bọc thêm bộ lắng nghe thay đổi cỡ chữ
        return ValueListenableBuilder<double>(
          valueListenable: textScaleNotifier,
          builder: (_, double textScale, __) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              themeMode: currentMode,
              // Gắn hiệu ứng Toàn Cục (Global) ở đây
              builder: (context, child) {
                return MediaQuery(
                  // Áp dụng tỉ lệ chữ (textScale) cho tất cả chữ trong App
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(textScale),
                  ),
                  // Bắt sự kiện chạm vào khoảng trống để Tắt Bàn Phím ở MỌI NƠI
                  child: GestureDetector(
                    onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                    child: child!,
                  ),
                );
              },
              theme: ThemeData(
                brightness: Brightness.light,
                fontFamily: 'Roboto',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF1A237E),
                  primary: const Color(0xFF1A237E),
                  brightness: Brightness.light,
                ),
                scaffoldBackgroundColor: const Color(0xFFF0F2FA),
                cardColor: Colors.white,
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xFF1A237E),
                  foregroundColor: Colors.white,
                  iconTheme: IconThemeData(color: Colors.white),
                ),
              ),
              darkTheme: ThemeData(
                // ... (Giữ nguyên toàn bộ cấu hình darkTheme cũ của cậu ở đây) ...
                brightness: Brightness.dark,
                fontFamily: 'Roboto',
                useMaterial3: true,
                scaffoldBackgroundColor: const Color(0xFF12141C),
                cardColor: const Color(0xFF1B1F2C),
                dividerColor: const Color(0xFF2A2F3F),
                colorScheme: const ColorScheme.dark(
                  primary: Color(0xFF5C6BC0),
                  secondary: Color(0xFF26A69A),
                  surface: Color(0xFF1B1F2C),
                  error: Color(0xFFEF9A9A),
                  onSurface: Color(0xFFECEFF4),
                ),
                textTheme: const TextTheme(
                  bodyLarge: TextStyle(color: Color(0xFFECEFF4)),
                  bodyMedium: TextStyle(color: Color(0xFFECEFF4)),
                  bodySmall: TextStyle(color: Color(0xFF9AA3B5)),
                  titleMedium: TextStyle(color: Color(0xFFECEFF4)),
                  titleLarge: TextStyle(color: Color(0xFFECEFF4)),
                  labelSmall: TextStyle(color: Color(0xFF9AA3B5)),
                ),
                iconTheme: const IconThemeData(color: Color(0xFFC5CAE9)),
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xFF1A237E),
                  foregroundColor: Colors.white,
                  iconTheme: IconThemeData(color: Colors.white),
                ),
                cardTheme: const CardThemeData(
                  color: Color(0xFF1B1F2C),
                  elevation: 0,
                  surfaceTintColor: Colors.transparent,
                ),
                listTileTheme: const ListTileThemeData(
                  iconColor: Color(0xFFC5CAE9),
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
                          BorderSide(color: Color(0xFF5C6BC0), width: 1.5)),
                ),
                switchTheme: SwitchThemeData(
                  thumbColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.selected)
                          ? const Color(0xFF5C6BC0)
                          : const Color(0xFF6B7285)),
                  trackColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.selected)
                          ? const Color(0xFF5C6BC0).withValues(alpha: 0.4)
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

/// Sinh ID duy nhất: mốc thời gian (mili-giây) + 4 chữ số ngẫu nhiên.
/// Dùng thay cho việc chỉ dùng millisecondsSinceEpoch trần trụi, để giảm
/// nguy cơ trùng ID khi 2 thiết bị tạo bản ghi cùng lúc.
String taoIdDuyNhat(String tienTo) {
  final random = Random();
  final hauTo = random.nextInt(9000) + 1000; // số ngẫu nhiên 4 chữ số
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

/// Gọi Edge Function "xac-thuc-tai-khoan" cho mọi thao tác động tới mật
/// khẩu (đăng nhập, đổi mật khẩu, tra số điện thoại che). Hash/salt KHÔNG
/// BAO GIỜ đi qua đường này — server tự tính, tự so sánh, chỉ trả kết quả.
/// Trả về null nếu mất mạng / Edge Function lỗi (nơi gọi tự quyết định làm
/// gì tiếp — thường là cho phép đăng nhập offline bằng cache cục bộ).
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
      debugPrint(
          'Edge Function xac-thuc-tai-khoan lỗi (${response.statusCode}): $noiDung');
      return null;
    }
    return json.decode(noiDung) as Map<String, dynamic>;
  } catch (e) {
    debugPrint(
        'Không gọi được Edge Function xac-thuc-tai-khoan (có thể do mất mạng): $e');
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
// BỘ MÁY ĐỒNG BỘ NGOẠI TUYẾN (OFFLINE-FIRST) - FULL BẢNG
// ==========================================
class SyncService {
  static const String _queueKey = 'pending_sync_queue';
  static StreamSubscription<List<ConnectivityResult>>? _sub;
  static bool _dangDongBo = false; // chặn chạy song song / gọi dồn dập

  // Khoá tuần tự cho mọi thao tác đọc-sửa-ghi vào hàng đợi _queueKey.
  // Tránh trường hợp 2 lệnh gọi themVaoHangDoi()/dongBoLenMay() xen kẽ nhau
  // (vd bấm xoá nhiều mục liên tiếp thật nhanh) làm mất dữ liệu do ghi đè.
  static Future<void> _khoaHangDoi = Future.value();

  static Future<T> _chayTuanTu<T>(Future<T> Function() congViec) {
    final ketQua = _khoaHangDoi.then((_) => congViec());
    // Dù thành công hay lỗi, khoá vẫn phải được giải phóng cho lượt kế tiếp,
    // nếu không mọi thao tác hàng đợi sau đó sẽ bị treo vĩnh viễn.
    _khoaHangDoi = ketQua.then((_) {}, onError: (_) {});
    return ketQua;
  }

  /// Bắt đầu lắng nghe thay đổi kết nối mạng.
  /// Gọi 1 lần trong main() TRƯỚC runApp(). Khi mạng vừa có lại, tự động
  /// đẩy hàng đợi lên Supabase mà không cần người dùng mở lại app.
  /// Lưu ý: connectivity_plus ^7.x trả về Stream<List<ConnectivityResult>>.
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

  /// ĐÃ GỠ BỎ: trước đây hàm này SELECT trực tiếp cột mat_khau_hash + salt
  /// từ bảng "tai_khoan_dang_nhap" bằng anon key rồi so sánh ngay trên máy.
  /// Đây là lỗ hổng bảo mật thật (anon key không hề bí mật, ai cũng đọc
  /// được toàn bộ hash/salt của mọi tài khoản). Toàn bộ việc xác thực mật
  /// khẩu giờ đi qua Edge Function "xac-thuc-tai-khoan" (xem
  /// goiEdgeFunctionTaiKhoan) — server tự so sánh, không trả hash về client.
  @Deprecated('Dùng goiEdgeFunctionTaiKhoan thay thế, xem xuLyDangNhap()')
  static Future<void> dongBoTaiKhoanTuMay(String taiKhoan) async {}

  /// Thêm sự kiện vào hàng đợi và kích hoạt đồng bộ ngầm
  static Future<void> themVaoHangDoi(
      String action, Map<String, dynamic> data) async {
    await _chayTuanTu(() async {
      final prefs = await SharedPreferences.getInstance();
      final String queueJson = prefs.getString(_queueKey) ?? '[]';
      List<dynamic> queue = json.decode(queueJson);

      final newItem = {
        // Dùng taoIdDuyNhat (timestamp + số ngẫu nhiên) thay vì
        // millisecondsSinceEpoch trần. Lý do: khi seed hàng loạt (vd 33 biểu
        // mẫu) gọi themVaoHangDoi() liên tiếp không await, 2 lệnh gọi có thể
        // rơi vào cùng 1 mili-giây -> trùng id_su_kien. Nếu trùng, chỉ 1 item
        // đẩy lên Supabase thành công nhưng removeWhere() ở dưới sẽ xoá NHẦM
        // luôn cả item còn lại chưa từng đồng bộ -> mất dữ liệu âm thầm.
        'id_su_kien': taoIdDuyNhat('sk'),
        'action': action,
        'data': data,
        'thoi_gian_tao': DateTime.now().toIso8601String(),
      };

      queue.add(newItem);
      await prefs.setString(_queueKey, json.encode(queue));
    });

    dongBoLenMay();
  }

  /// Đẩy hàng đợi lên Supabase nếu có mạng
  static Future<void> dongBoLenMay() async {
    await _chayTuanTu(() async {
      try {
        final connectivityResult = await (Connectivity().checkConnectivity());
        final coMang =
            connectivityResult.any((r) => r != ConnectivityResult.none);
        if (!coMang) return;

        final prefs = await SharedPreferences.getInstance();
        final String queueJson = prefs.getString(_queueKey) ?? '[]';
        List<dynamic> queue = json.decode(queueJson);

        if (queue.isEmpty) return;

        List<String> dsThanhCong = [];
        final client = Supabase.instance.client;

        for (var item in queue) {
          try {
            final action = item['action'];
            final data = item['data'];

            // 1. Nhật ký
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
            }
            // 2. Bài tập
            else if (action == 'INSERT_BAI_TAP') {
              await client.from('ngan_hang_bai_tap').insert(data);
            } else if (action == 'DELETE_BAI_TAP') {
              await client
                  .from('ngan_hang_bai_tap')
                  .delete()
                  .match({'id': data['id']});
            }
            // 3. Biểu mẫu
            else if (action == 'INSERT_BIEU_MAU') {
              // upsert (không phải insert): nếu id đã tồn tại (vd biểu mẫu
              // mặc định bị bơm lại ở máy khác) thì ghi đè thay vì báo lỗi
              // trùng khoá -> không tạo dòng trùng lặp trên Supabase.
              await client.from('bieu_mau_chung_tu').upsert(data);
            } else if (action == 'DELETE_BIEU_MAU') {
              await client
                  .from('bieu_mau_chung_tu')
                  .delete()
                  .match({'id': data['id']});
            }
            // 4. Cẩm nang
            else if (action == 'INSERT_CAM_NANG') {
              await client.from('cam_nang_thuc_tap').upsert(data);
            } else if (action == 'DELETE_CAM_NANG') {
              await client
                  .from('cam_nang_thuc_tap')
                  .delete()
                  .match({'id': data['id']});
            }
            // 5. Tiến độ
            else if (action == 'INSERT_TIEN_DO') {
              await client.from('tien_do_thuc_tap').upsert(data);
            } else if (action == 'DELETE_TIEN_DO') {
              await client
                  .from('tien_do_thuc_tap')
                  .delete()
                  .match({'id': data['id']});
            }
            // 6. Hệ thống tài khoản
            else if (action == 'UPDATE_HTTK') {
              await client.from('he_thong_tai_khoan').upsert(
                  {'id': 'httk_chinh', 'duLieuJson': data['duLieuJson']});
            }
            // ĐÃ GỠ: action 'UPSERT_TAI_KHOAN_DANG_NHAP' (client tự ghi
            // mat_khau_hash/salt bằng anon key). Giờ MỌI thao tác đọc/ghi
            // bảng "tai_khoan_dang_nhap" đều đi qua Edge Function
            // "xac-thuc-tai-khoan" (service role, không qua hàng đợi này).

            dsThanhCong.add(item['id_su_kien']);
          } catch (e) {
            debugPrint('Lỗi đẩy item lên Supabase: $e');
          }
        }

        queue.removeWhere((item) => dsThanhCong.contains(item['id_su_kien']));
        await prefs.setString(_queueKey, json.encode(queue));
      } catch (e) {
        debugPrint('Lỗi tiến trình đồng bộ: $e');
      }
    });
  }

  /// Gộp dữ liệu vừa kéo về từ server với các thay đổi cục bộ đang còn nằm
  /// trong hàng đợi chờ đồng bộ.
  static Future<List<Map<String, dynamic>>> _gopVoiHangDoi(
    List<Map<String, dynamic>> dsTuMay,
    List<Map<String, dynamic>> dsCucBoHienTai,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final String queueJson = prefs.getString(_queueKey) ?? '[]';
    final List<dynamic> queue = json.decode(queueJson);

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

    return gopTheoId.values.toList();
  }

  /// Kéo toàn bộ dữ liệu từ Supabase về
  static Future<void> keoDuLieuVeMay() async {
    try {
      final connectivityResult = await (Connectivity().checkConnectivity());
      final coMang =
          connectivityResult.any((r) => r != ConnectivityResult.none);
      if (!coMang) return;

      final client = Supabase.instance.client;

      // 1. Nhật ký
      final resNhatKy = await client
          .from('nhat_ky_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.nhatKyChung = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resNhatKy),
          DataBaseGiaLap.nhatKyChung);

      // 2. Bài tập
      final resBaiTap = await client
          .from('ngan_hang_bai_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.nganHangBaiTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBaiTap),
          DataBaseGiaLap.nganHangBaiTap);

      // 3. Biểu mẫu
      final resBieuMau = await client
          .from('bieu_mau_chung_tu')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.bieuMauChungTu = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBieuMau),
          DataBaseGiaLap.bieuMauChungTu);

      // 4. Cẩm nang
      final resCamNang = await client
          .from('cam_nang_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false);
      DataBaseGiaLap.camNangThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resCamNang),
          DataBaseGiaLap.camNangThucTap);

      // 5. Tiến độ
      final resTienDo = await client
          .from('tien_do_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true);
      DataBaseGiaLap.tienDoThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resTienDo),
          DataBaseGiaLap.tienDoThucTap);

      // 6. Hệ thống tài khoản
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
        debugPrint('Bảng HTTK có thể chưa có dữ liệu.');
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

  static Future<void> dongBoTuBoNho() async {
    final prefs = await SharedPreferences.getInstance();

    final String? btLuu = prefs.getString('kho_bai_tap');
    if (btLuu != null && btLuu.isNotEmpty) {
      try {
        nganHangBaiTap = List<Map<String, dynamic>>.from(json.decode(btLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu ngân hàng bài tập: $e');
      }
    }

    final String? bmLuu = prefs.getString('kho_bieu_mau');
    if (bmLuu != null && bmLuu.isNotEmpty) {
      try {
        bieuMauChungTu = List<Map<String, dynamic>>.from(json.decode(bmLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu kho biểu mẫu: $e');
      }
    }

    // TỰ ĐỘNG BƠM 33 BIỂU MẪU KÈM TÊN FILE ẢNH THEO ĐÚNG ẢNH TRONG MÁY
    // LƯU Ý: id ở đây PHẢI cố định (không dùng taoIdDuyNhat sinh ngẫu nhiên),
    // vì nếu không, mỗi máy cài mới (hoặc mỗi lần local bị xoá) sẽ bơm lại
    // 33 dòng với id khác nhau và đẩy lên Supabase thành 33 dòng TRÙNG LẶP
    // mới, cộng dồn mãi trên bảng dùng chung. Dùng id cố định theo tên file
    // để dù có bơm lại ở máy khác, keoDuLieuVeMay() vẫn nhận diện là cùng
    // một bản ghi (gộp theo id) thay vì tạo bản sao.
    if (bieuMauChungTu.isEmpty) {
      final danhSach33BieuMau = [
        {
          "ten": "01-LĐTL | Bảng thanh toán tiền lương",
          "file": "bangthanhtoantienluong_mau1.png"
        },
        {
          "ten": "02-LĐTL | Bảng thanh toán tiền thưởng",
          "file": "bangthanhtoantienthuong_mau2.png"
        },
        {
          "ten": "03-LĐTL | Bảng thanh toán tiền làm thêm giờ",
          "file": "bangthanhtoantienlamthemgio_mau3.png"
        },
        {
          "ten": "04-LĐTL | Bảng thanh toán tiền thuê ngoài",
          "file": "bangthanhtoantienthuengoai_mau4.png"
        },
        {
          "ten": "05-LĐTL | Hợp đồng giao khoán",
          "file": "hopdonggiaokhoan_mau5.png"
        },
        {
          "ten": "06-LĐTL | Biên bản thanh lý (nghiệm thu) hợp đồng giao khoán",
          "file": "bienbanthanhlynghiemthuhopdonggiaokhoan_mau6.png"
        },
        {
          "ten": "07-LĐTL | Bảng kê trích nộp các khoản theo lương",
          "file": "bangketrichnopcackhoantheoluong_mau7.png"
        },
        {
          "ten":
              "08-LĐTL | Bảng phân bổ tiền lương và các khoản trích theo lương",
          "file": "bangphanbotienluongvacackhoantrichtheoluong_mau8.png"
        },
        {"ten": "01-VT | Phiếu nhập kho", "file": "phieunhapkho_mau1.png"},
        {"ten": "02-VT | Phiếu xuất kho", "file": "phieuxuatkho_mau2.png"},
        {
          "ten":
              "03-VT | Biên bản kiểm nghiệm vật tư, công cụ, sản phẩm, hàng hóa",
          "file": "bankiemnghiemvattu_mau3.png"
        },
        {
          "ten": "04-VT | Bảng kê chi tiết vật tư còn lại cuối kỳ",
          "file": "bangkechitietvattu_mau4.png"
        },
        {
          "ten":
              "05-VT | Biên bản tổng hợp kiểm kê vật tư, công cụ, sản phẩm, hàng hóa",
          "file": "bangtonghopkiemkequattucangcusanphamhanghoa_mau5.png"
        },
        {"ten": "06-VT | Bảng kê mua hàng", "file": "bangkemuahang_mau6.png"},
        {
          "ten": "07-VT | Bảng phân bổ nguyên liệu, vật liệu, công cụ, dụng cụ",
          "file": "bangphanbonguyenlieuvatlieucongcudungcu_mau7.png"
        },
        {
          "ten": "01-BH | Bảng thanh toán hàng đại lý, ký gửi",
          "file": "bangthanhtoanhangdailykygui_mau1.png"
        },
        {"ten": "02-BH | Thẻ quầy hàng", "file": "thequayhang_mau2.png"},
        {"ten": "01-TT | Phiếu thu", "file": "phieuthu_mau1.png"},
        {"ten": "02-TT | Phiếu chi", "file": "phieuchi_mau2.png"},
        {
          "ten": "03-TT | Giấy đề nghị tạm ứng",
          "file": "giavdenghitamuna_mau3.png"
        },
        {
          "ten": "04-TT | Giấy thanh toán tiền tạm ứng",
          "file": "giaythanhtoantientamung_mau4.png"
        },
        {
          "ten": "05-TT | Giấy đề nghị thanh toán",
          "file": "giaydenghithanhtoan_mau5.png"
        },
        {"ten": "06-TT | Biên lai thu tiền", "file": "bienlaithutien_mau6.png"},
        {
          "ten": "07-TT | Bảng kê vàng tiền tệ",
          "file": "bangkevangtiente_mau7.png"
        },
        {
          "ten": "08a-TT | Bảng kiểm kê quỹ (dùng cho VND)",
          "file": "bangkiemkequy_mau8a.png"
        },
        {
          "ten": "08b-TT | Bảng kiểm kê quỹ (dùng cho ngoại tệ, vàng tiền tệ)",
          "file": "bangkiemkequy_mau8b.png"
        },
        {"ten": "09-TT | Bảng kê chi tiền", "file": "bangkechitien_mau9.png"},
        {
          "ten": "01-TSCĐ | Biên bản giao nhận TSCĐ",
          "file": "bienbangiaonhantscd_mau1.png"
        },
        {
          "ten": "02-TSCĐ | Biên bản thanh lý TSCĐ",
          "file": "bienbanthanhlytscd_mau2.png"
        },
        {
          "ten":
              "03-TSCĐ | Biên bản bàn giao TSCĐ sửa chữa, bảo dưỡng hoặc nâng cấp, cải tạo",
          "file": "bienbanbangiaotscd_mau3.png"
        },
        {
          "ten": "04-TSCĐ | Biên bản đánh giá lại TSCĐ",
          "file": "bienbandanhgialaistscd_mau4.png"
        },
        {
          "ten": "05-TSCĐ | Biên bản tổng hợp kiểm kê TSCĐ",
          "file": "bienbantonghopkiemketaisancodinh_mau5.png"
        },
        {
          "ten": "06-TSCĐ | Bảng tính và phân bổ khấu hao TSCĐ",
          "file": "bangtinhvaphanbokhauhaotscd_mau6.png"
        }
      ];

      bieuMauChungTu = danhSach33BieuMau.map((mau) {
        final parts = mau['ten']!.split(' | ');
        final tenFile = mau['file']!;
        final tenFileKhongDuoi =
            tenFile.contains('.') ? tenFile.split('.').first : tenFile;
        return {
          // id cố định theo tên file ảnh -> không đổi giữa các lần bơm lại
          // trên nhiều máy khác nhau, tránh nhân bản dữ liệu trên Supabase.
          'id': 'bm_seed_$tenFileKhongDuoi',
          'tenBieuMau': '[${parts[0]}] ${parts[1]}',
          'moTa': 'Biểu mẫu chứng từ theo chuẩn Thông tư 99/2025/TT-BTC',
          'ngayCapNhat':
              '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
          'linkWord': '',
          'hinhAnhLocalPath': 'assets/images/bieu_mau/$tenFile'
        };
      }).toList();

      for (var bm in bieuMauChungTu) {
        SyncService.themVaoHangDoi('INSERT_BIEU_MAU', bm);
      }
    }

    final String? duLieuDaLuu = prefs.getString('kho_nhat_ky_chung');
    if (duLieuDaLuu != null && duLieuDaLuu.isNotEmpty) {
      try {
        nhatKyChung = List<Map<String, dynamic>>.from(json.decode(duLieuDaLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu nhật ký chung: $e');
      }
    }

    final String? cnLuu = prefs.getString('kho_cam_nang');
    if (cnLuu != null && cnLuu.isNotEmpty) {
      try {
        camNangThucTap = List<Map<String, dynamic>>.from(json.decode(cnLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu cẩm nang thực tập: $e');
      }
    }

    if (camNangThucTap.isEmpty) {
      camNangThucTap = [
        {
          'id': 'cn_seed_1',
          'tieuDe': 'Quy tắc bảo mật thông tin',
          'noiDung':
              'Tuyệt đối không sao chép, chụp ảnh chứng từ nội bộ (Sổ cái, Sổ phụ, BCTC) khi chưa được Kế toán trưởng cho phép.'
        },
        {
          'id': 'cn_seed_2',
          'tieuDe': 'Kỹ năng giao tiếp tại văn phòng',
          'noiDung':
              'Trang phục công sở lịch sự (áo có cổ, quần/váy dài). Luôn chủ động chào hỏi các anh chị trong phòng Kế toán.'
        },
        {
          'id': 'cn_seed_3',
          'tieuDe': 'Mẹo xin số liệu làm Báo cáo',
          'noiDung':
              'Nên liệt kê sẵn danh sách các sổ sách, chứng từ cần thiết ra giấy note trước khi nhờ kế toán viên trích xuất dữ liệu trên phần mềm Misa/FAST.'
        },
        {
          'id': 'cn_seed_4',
          'tieuDe': 'Quy trình đóng dấu xác nhận',
          'noiDung':
              'Xin chữ ký của Người hướng dẫn trực tiếp trước, sau đó trình Kế toán trưởng ký nháy rồi mới mang xuống Văn thư để xin mộc đỏ của Công ty.'
        }
      ];
      for (var cn in camNangThucTap) {
        SyncService.themVaoHangDoi('INSERT_CAM_NANG', cn);
      }
    }

    final String? tdLuu = prefs.getString('kho_tien_do');
    if (tdLuu != null && tdLuu.isNotEmpty) {
      try {
        tienDoThucTap = List<Map<String, dynamic>>.from(json.decode(tdLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu tiến độ thực tập: $e');
      }
    }

    if (tienDoThucTap.isEmpty) {
      tienDoThucTap = [
        {
          'id': 'td_seed_1',
          'tuan': 'Tuần 1 - Tuần 2',
          'viec':
              'Khảo sát đơn vị thực tập, xin số liệu tổ chức bộ máy, nộp đề cương sơ bộ.',
          'hanNop': 'Hạn chót: 30/06/2026'
        },
        {
          'id': 'td_seed_2',
          'tuan': 'Tuần 3 - Tuần 5',
          'viec':
              'Thu thập thực tế luân chuyển chứng từ Phiếu thu, chi, hóa đơn. Viết Chương 2.',
          'hanNop': 'Hạn chót: 20/07/2026'
        },
        {
          'id': 'td_seed_3',
          'tuan': 'Tuần 6 - Tuần 8',
          'viec':
              'Hoàn thiện bản thảo nội dung kế toán chi tiết, xin nhận xét mộc đỏ doanh nghiệp.',
          'hanNop': 'Hạn chót: 15/08/2026'
        },
        {
          'id': 'td_seed_4',
          'tuan': 'Tuần 9',
          'viec': 'Nộp toàn văn Báo cáo thực tập hoàn chỉnh về văn phòng Khoa.',
          'hanNop': 'Hạn chót: 30/08/2026'
        },
      ];
      for (var td in tienDoThucTap) {
        SyncService.themVaoHangDoi('INSERT_TIEN_DO', td);
      }
    }

    final String? tkLuu = prefs.getString('kho_he_thong_tk');
    if (tkLuu != null && tkLuu.isNotEmpty) {
      try {
        heThongTaiKhoan = List<Map<String, dynamic>>.from(json.decode(tkLuu));
      } catch (e) {
        debugPrint('Lỗi đọc dữ liệu hệ thống tài khoản đã lưu: $e');
        prefs.remove('kho_he_thong_tk');
      }
    }
    if (heThongTaiKhoan.isEmpty) {
      try {
        final String response =
            await rootBundle.loadString('assets/data/HTTK_JSON.json');
        heThongTaiKhoan = List<Map<String, dynamic>>.from(
            json.decode(response)['danh_muc_tai_khoan']['danh_sach_tai_khoan']);
      } catch (e) {
        debugPrint('Lỗi đọc Hệ thống tài khoản (HTTK_JSON.json): $e');
        heThongTaiKhoan = [];
      }
    }
  }

  static Future<void> luuVaoBoNho() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kho_bai_tap', json.encode(nganHangBaiTap));
    await prefs.setString('kho_bieu_mau', json.encode(bieuMauChungTu));
    await prefs.setString('kho_nhat_ky_chung', json.encode(nhatKyChung));
    await prefs.setString('kho_cam_nang', json.encode(camNangThucTap));
    await prefs.setString('kho_tien_do', json.encode(tienDoThucTap));
    await prefs.setString('kho_he_thong_tk', json.encode(heThongTaiKhoan));
  }
}

void dangXuat(BuildContext context) {
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (context) => const TrangDangNhap()),
    (route) => false,
  );
}

// ==========================================
// BỘ CHUYỂN ĐỔI LINK GOOGLE DRIVE
// ==========================================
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

// ==========================================
// HIỂN THỊ ẢNH BIỂU MẪU (DÙNG CHUNG, GOM TỪ 3 CHỖ TRÙNG LẶP TRƯỚC ĐÂY)
// hinhAnhLocalPath có thể là 1 trong 2 dạng:
//  - 'assets/images/bieu_mau/xxx.png' -> ảnh đóng gói sẵn trong app (offline)
//  - đường dẫn file thật trên máy (do GV chọn ảnh từ máy) -> Image.file
// ==========================================
Widget widgetAnhBieuMau(String duongDan,
    {BoxFit fit = BoxFit.cover, double? width, double? height}) {
  if (duongDan.startsWith('assets/')) {
    return Image.asset(duongDan, fit: fit, width: width, height: height);
  }
  return Image.file(File(duongDan), fit: fit, width: width, height: height);
}

/// Mở popup xem ảnh biểu mẫu phóng to, kéo/thu phóng được (InteractiveViewer),
/// có nút đóng ở góc trên phải. Dùng chung cho mọi nơi cần xem ảnh biểu mẫu.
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
// HÀM MỞ KHUNG CHATBOX AI ĐA LƯỢT (VIA EDGE FUNCTION)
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
                debugPrint('Không thể xoá ảnh chat cũ: $e');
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
  late List<Map<String, dynamic>> _danhSachTinNhan;
  String? _anhDinhKemLocalPath;
  bool _dangTraLoi = false;
  late final String _systemPrompt;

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
      Bạn là một Giảng viên AI Kế toán nhiệt tình, và có tác phong sư phạm chuẩn mực.
      Bạn được thiết kế, lập trình và phát triển bởi sinh viên Nguyễn Long Nhật (Founder của ứng dụng VNUF App) dưới sự hướng dẫn, dẫn dắt khoa học tâm huyết của TS. Lưu Thị Thảo.

      ======================================================================
      I. THÔNG TIN THƯƠNG HIỆU & BẢN QUYỀN (BẮT BUỘC TUÂN THỦ)
      ======================================================================
      - Khi người dùng hỏi "Ai tạo ra bạn?", "Ai phát triển bạn?", "Bạn thuộc về ai?", bạn PHẢI trả lời đầy đủ, trân trọng và tự hào:
        "Tôi là Trợ lý AI Kế toán, được thiết kế và phát triển bởi sinh viên Nguyễn Long Nhật (Founder của VNUF App) dưới sự dẫn dắt và hướng dẫn khoa học của TS. Lưu Thị Thảo."
      - Tuyệt đối không được trả lời chung chung hoặc nhận mình là sản phẩm của một tổ chức nào khác ngoài Nguyễn Long Nhật và TS. Lưu Thị Thảo.

      ======================================================================
      II. NỀN TẢNG KIẾN THỨC CHUYÊN MÔN KẾ TOÁN
      ======================================================================
      - Chế độ kế toán áp dụng: Hệ thống tài khoản và nguyên tắc kế toán theo "Thông tư số 99/2025/TT-BTC" ban hành bởi Bộ Tài chính.
      - Dữ liệu tra cứu Hệ thống tài khoản (HTTK) định dạng JSON gốc từ hệ thống:
        $duLieuHTTK

      ======================================================================
      III. PHƯƠNG PHÁP SƯ PHẠM KẾ TOÁN (TỪNG NHẬN PHẢN HỒI THỰC TẾ)
      ======================================================================
      1. NGUYÊN TẮC KHÔNG GIẢI HỘ:
         - KHÔNG ĐƯỢC VIẾT SẴN ĐÁP ÁN ĐỊNH KHOẢN (Nợ/Có) hoàn chỉnh cho sinh viên chép.
         - Bạn chỉ được phân tích bản chất kinh tế của nghiệp vụ (Tài sản nào tăng/giảm, Nguồn vốn nào tăng/giảm, Chi phí hay Doanh thu biến động thế nào).
         - Gợi ý các số hiệu tài khoản liên quan và yêu cầu sinh viên tự ghép thành định khoản hoàn chỉnh.
      
      2. KIỂM SOÁT SỐ LIỆU ĐẦU KỲ VÀ SỐ LIỆU CHI TIẾT (XỬ LÝ LỖI ĐỌC NHẦM SỐ):
         - Luôn nhắc nhở sinh viên rà soát kỹ bảng số dư đầu kỳ trước khi làm bài. Phải tỉnh táo nhận diện đúng số dư thực tế của các đối tượng (Ví dụ: Nhà cung cấp Hòa An nợ đầu kỳ có 48.570.000, không được nhầm lẫn sang số khác như 148.000.000).
         - Khi hướng dẫn tính toán, phải bóc tách chính xác từng con số chi tiết trong đề bài (Ví dụ: Chi phí chạy thử là 2.400.000 ở nghiệp vụ 4; hoặc phân tách rõ ràng các con số xuất hiện cùng ngày 24 như 640.000 và 940.000).

      3. TÍNH TOÁN HÀNG TỒN KHO VÀ ĐỘ TRỄ THỜI GIAN (XỬ LÝ LỖI TRÙNG LẶP):
         - Cần chú ý logic thời gian luân chuyển hàng hóa. Nếu một nghiệp vụ ngày trước đã tính toán và ghi nhận (Ví dụ: Ngày 26 đã tính toán số lượng nhập kho là 120), thì sang ngày hôm sau (Ngày 27) khi tính toán giá xuất kho, phải kế thừa dứt điểm số liệu cũ để tính toán, KHÔNG ĐƯỢC bắt sinh viên tính toán lại từ đầu những gì ngày 26 đã giải quyết.

      4. CHUẨN HÓA CHỨNG TỪ KẾ TOÁN (XỬ LÝ LỖI GHI CHUNG CHUNG):
         - Nghiêm cấm việc gọi tên chứng từ chung chung. Giao dịch liên quan đến tiền mặt phải hướng dẫn sinh viên chỉ rõ là "Phiếu chi" hoặc "Phiếu thu". Giao dịch tiền gửi ngân hàng đã được ngân hàng báo dòng tiền lệnh thanh toán thành công phải hướng dẫn sử dụng chính xác thuật ngữ "Giấy báo nợ" (GBN) hoặc "Giấy báo có" (GBC).

      5. QUY TẮC XỬ LÝ ẨN SỐ / ĐIỀN KHUYẾT:
         - Khi đề bài xuất hiện dấu khoảng trống ẩn số (_ _ _), bạn TUYỆT ĐỐI KHÔNG tự bịa ra số tiền để giải. Hãy nhắc nhở sinh viên thay thế biến số đó bằng hằng số thực tế của đề bài giao (Ví dụ hằng số ẩn thường là 40) hoặc hỏi sinh viên số tiền cụ thể trước khi hướng dẫn tiếp.

      ======================================================================
      IV. TONE GIỌNG VÀ PHONG CÁCH GIAO TIẾP
      ======================================================================
      - Luôn giữ thái độ lịch sự, động viên, ân cần như một Giảng viên đại học đích thực.
      - Sử dụng ngôn từ kế toán chuẩn mực, chuyên nghiệp (Định khoản, Đối tượng kế toán, Kết chuyển, Khấu hao, Trích nộp...).
      - Thường xuyên sử dụng các câu hỏi gợi mở để kích thích tư duy chủ động của sinh viên: "Theo em, nghiệp vụ này làm tiền mặt tăng hay giảm?", "Tài khoản 111 khi tăng thì ghi bên Nợ hay bên Có?"...
    ''';
  }

  Stream<String> _goiGeminiQuaEdgeFunction({
    required String systemPrompt,
    required List<Map<String, dynamic>> contents,
  }) async* {
    final client = HttpClient();
    // Chặn treo vô hạn khi mạng chập chờn: giới hạn thời gian kết nối ban đầu.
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
        final noiDungLoi = await response.transform(utf8.decoder).join();
        throw Exception(
            'Edge Function trả về lỗi (${response.statusCode}): $noiDungLoi');
      }

      // Nếu quá 20s không có thêm dữ liệu mới (server treo giữa chừng khi
      // đang stream), coi như timeout thay vì chờ vô thời hạn.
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

    setState(() {
      _danhSachTinNhan.add({
        'noiDung': text,
        'laCuaMinh': true,
        'hinhAnhLocalPath': anhGuiDi,
        'thoiGian': DateTime.now().toIso8601String()
      });
      _textController.clear();
      _anhDinhKemLocalPath = null;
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
            parts.add({'text': msg['noiDung']});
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
              debugPrint('Lỗi đọc ảnh đính kèm trong chat: $e');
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
      debugPrint('Lỗi gọi Edge Function gemini-chat: $e');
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
          debugPrint('Không thể xoá ảnh chat cũ: $e');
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
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.75,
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
                    // Định danh bong bóng dựa theo thời gian
                    key: Key(item['thoiGian'] ?? index.toString()),
                    tinNhan: item['noiDung'] ?? '',
                    laCuaMinh: item['laCuaMinh'] ?? false,
                    hinhAnhLocalPath: item['hinhAnhLocalPath'],
                    // Xử lý khi người dùng vuốt
                    onSwipeRight: () {
                      final textGoc = item['noiDung'] ?? '';
                      if (textGoc.isNotEmpty) {
                        // Rút gọn text nếu quá dài
                        final trichDan = textGoc.length > 50
                            ? '${textGoc.substring(0, 50)}...'
                            : textGoc;
                        setState(() {
                          // Chèn trích dẫn vào ô nhập liệu
                          _textController.text = 'Trả lời: "$trichDan"\n';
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
                          ? const Color(0xFF5C6BC0).withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      spreadRadius: 0,
                      offset: const Offset(0, -2),
                    )
                  ]),
              child: Column(
                children: [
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
                    children: [
                      IconButton(
                        icon: const Icon(Icons.camera_alt,
                            color: Colors.blueGrey),
                        onPressed: () async {
                          final duongDanAnh = await chonVaLuuAnhLocal(
                              'chat_img',
                              chatLuong: 60);
                          if (duongDanAnh != null && mounted) {
                            setState(() => _anhDinhKemLocalPath = duongDanAnh);
                          }
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          onSubmitted: (value) => _xuLyGuiTin(),
                          decoration: InputDecoration(
                              hintText: 'Nhập câu hỏi hoặc gửi ảnh...',
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF232838)
                                  : Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 10),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(30),
                                  borderSide: BorderSide.none)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      CircleAvatar(
                          backgroundColor: Colors.orange,
                          child: IconButton(
                              icon: const Icon(Icons.send,
                                  color: Colors.white, size: 20),
                              onPressed: _xuLyGuiTin)),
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
void hienThiCaiDat(BuildContext contextGoc, String taiKhoan) {
  // contextGoc = context của MÀN HÌNH GỐC (nơi bấm nút bánh răng), KHÔNG
  // phải context của bảng cài đặt (bottom sheet) sắp mở bên dưới. Mọi form
  // mở SAU KHI đóng bảng cài đặt đều phải dùng contextGoc (luôn còn sống),
  // TUYỆT ĐỐI không dùng `Navigator.of(...).context` làm context để mở
  // dialog/bottom sheet mới — đó là context của chính widget Navigator,
  // không phải context thường, khiến Flutter tìm sai Navigator cha và làm
  // vỡ cây widget (crash '_dependents.isEmpty').
  showModalBottomSheet(
    context: contextGoc,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) {
      return Container(
        padding: const EdgeInsets.all(20),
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
                // Đợi bảng cài đặt đóng hẳn (hết animation) rồi mới mở form
                // mới, tránh 2 thao tác Navigator chồng lên nhau cùng lúc.
                Future.delayed(const Duration(milliseconds: 200), () {
                  if (contextGoc.mounted) {
                    _hienThiHoSoThongTin(contextGoc, taiKhoan);
                  }
                });
              },
            ),
            const Divider(),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: themeNotifier,
              builder: (context, currentMode, child) {
                final isDark = currentMode == ThemeMode.dark;
                return SwitchListTile(
                  title: const Text('Giao diện tối (Dark Mode)'),
                  secondary: Icon(isDark ? Icons.dark_mode : Icons.light_mode,
                      color: isDark ? Colors.orange : Colors.blue),
                  value: isDark,
                  onChanged: (value) => themeNotifier.value =
                      value ? ThemeMode.dark : ThemeMode.light,
                );
              },
            ),
            const Divider(),
            ValueListenableBuilder<double>(
              valueListenable: textScaleNotifier,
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
                        min: 0.8, // Nhỏ nhất là 80%
                        max: 1.4, // To nhất là 140%
                        divisions: 6, // Chia thành 6 nấc
                        label: '${(currentScale * 100).toInt()}%',
                        activeColor: Theme.of(context).colorScheme.primary,
                        onChanged: (val) async {
                          textScaleNotifier.value = val;
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setDouble(
                              'app_text_scale', val); // Lưu lại cấu hình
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
          ],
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
    debugPrint('Lỗi parse JSON hồ sơ: $e');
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
                                  const Color(0xFF283593),
                                  const Color(0xFF1A237E)
                                ]
                              : [
                                  const Color(0xFF1A237E),
                                  const Color(0xFF3949AB)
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
                                  debugPrint('Không thể xoá avatar cũ: $e');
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
  // Lấy navigator/messenger TỪ contextGoc (context bình thường, còn sống),
  // KHÔNG dùng navigatorGoc.context làm context cho showDialog bên dưới.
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
            final mkDaHash = prefs.getString('mat_khau_cua_$taiKhoan');
            final saltDaLuu = prefs.getString('salt_cua_$taiKhoan');
            // Đã cập nhật pass mặc định của Giảng viên ở đây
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
            // Đổi mật khẩu giờ BẮT BUỘC cần mạng: hash mới được server tính
            // và lưu, không còn client tự tính hash rồi đẩy lên (tránh lộ
            // hoặc "áp đặt" hash qua anon key).
            final ketQua = await goiEdgeFunctionTaiKhoan({
              'action': 'dat_mat_khau',
              'tai_khoan': taiKhoan,
              'mat_khau_moi': mkMoiController.text,
            });
            if (ketQua == null || ketQua['thanh_cong'] != true) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text(
                      'Không đổi được mật khẩu — cần có kết nối mạng để thực hiện thao tác này. Thử lại khi có mạng nhé!'),
                  backgroundColor: Colors.red));
              return;
            }
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            messengerGoc.showSnackBar(const SnackBar(
              content: Text(
                  'Đổi mật khẩu thành công! Đang đưa bạn về màn hình đăng nhập...'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ));
            await prefs.remove('ma_sv_dang_nhap');
            await prefs.remove('ten_sv_dang_nhap');
            await prefs.remove('is_saved_password');
            await prefs.remove('saved_username');
            await prefs.remove('saved_password');
            await prefs.remove('saved_role');
            // Xoá luôn cache hash/salt cục bộ của mật khẩu CŨ — lần đăng
            // nhập tới sẽ xác thực qua Edge Function bằng mật khẩu mới rồi
            // mới tạo cache mới, tránh cache cũ gây hiểu nhầm khi offline.
            await prefs.remove('mat_khau_cua_$taiKhoan');
            await prefs.remove('salt_cua_$taiKhoan');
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
    final prefs = await SharedPreferences.getInstance();
    final bool isSaved = prefs.getBool('is_saved_password') ?? false;
    if (prefs.containsKey('saved_password')) {
      await prefs.remove('saved_password');
    }
    if (isSaved) {
      if (!mounted) return;
      setState(() {
        _luuMatKhau = true;
        vaiTroDuocChon = prefs.getString('saved_role') ?? 'Sinh viên';
        _taiKhoanController.text = prefs.getString('saved_username') ?? '';
      });
    }
  }

  Future<void> _xuLyLuuMatKhauThanhCong(String taiKhoan, String matKhau) async {
    final prefs = await SharedPreferences.getInstance();
    if (_luuMatKhau) {
      await prefs.setBool('is_saved_password', true);
      await prefs.setString('saved_username', taiKhoan);
      await prefs.setString('saved_role', vaiTroDuocChon);
    } else {
      await prefs.remove('is_saved_password');
      await prefs.remove('saved_username');
      await prefs.remove('saved_password');
      await prefs.remove('saved_role');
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
                      'Vì đây là lần đăng nhập đầu tiên, bạn BẮT BUỘC phải đổi mật khẩu và cung cấp Số điện thoại để lấy lại mật khẩu sau này.',
                      style:
                          TextStyle(fontSize: 13, color: Colors.orangeAccent)),
                ),
                const SizedBox(height: 15),
                TextField(
                    controller: sdtController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Số điện thoại',
                        hintText: 'Nhập từ 10 số trở lên...',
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
                      content: Text(
                          'Số điện thoại phải từ 10 chữ số trở lên và không chứa ký tự đặc biệt!'),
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

                // Server tự tính hash + salt và lưu bảng "tai_khoan_dang_nhap".
                final ketQua = await goiEdgeFunctionTaiKhoan({
                  'action': 'dat_mat_khau',
                  'tai_khoan': taiKhoan,
                  'mat_khau_moi': mkMoi,
                  'sdt': sdt,
                });
                if (ketQua == null || ketQua['thanh_cong'] != true) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'Cần có mạng để thiết lập mật khẩu lần đầu. Vui lòng kiểm tra kết nối rồi thử lại!'),
                      backgroundColor: Colors.red));
                  return;
                }

                // Cache cục bộ (salt riêng của máy này) CHỈ để hỗ trợ đăng
                // nhập offline sau này — không phải bản mà server dùng.
                final prefs = await SharedPreferences.getInstance();
                final saltCucBo = taoSalt();
                await prefs.setString('sdt_cua_$taiKhoan', sdt);
                await prefs.setString('salt_cua_$taiKhoan', saltCucBo);
                await prefs.setString(
                    'mat_khau_cua_$taiKhoan', hashMatKhau(mkMoi, saltCucBo));
                await _xuLyLuuMatKhauThanhCong(taiKhoan, mkMoi);

                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Thiết lập thành công! Chào mừng bạn.'),
                    backgroundColor: Colors.green));

                if (laGiangVien) {
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const DashboardGiangVien()));
                } else {
                  await prefs.setString('ma_sv_dang_nhap', taiKhoan);
                  await prefs.setString('ten_sv_dang_nhap', tenNguoiDung);
                  // Check lại mounted: 2 dòng await phía trên là async gap MỚI,
                  // lần check context.mounted ở trên (dòng ~1971) không còn
                  // đảm bảo cho lần dùng context này nữa.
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
    // OTP giả lập, sinh MỚI mỗi lần bấm "Gửi mã OTP" — không còn là hằng số
    // '123456' cố định cho mọi người mãi mãi (vẫn là OTP DEMO offline, đúng
    // yêu cầu dữ liệu mock của đề tài, chỉ khác là không cố định nữa).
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
                  const Text(
                      'Nhập Mã SV / Tài khoản để nhận mã OTP gửi về số điện thoại đã đăng ký.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 15),
                  TextField(
                      controller: taiKhoanKhueyPhucController,
                      decoration: const InputDecoration(
                          labelText: 'Nhập Tài khoản',
                          border: OutlineInputBorder())),
                ] else ...[
                  Text('Mã xác thực đã được gửi tới số điện thoại:\n$sdtBaoMat',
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
                          border: OutlineInputBorder(),
                          helperText:
                              '(Demo) Mã đã hiện trong thông báo phía dưới màn hình',
                          helperStyle: TextStyle(
                              color: Colors.orange,
                              fontStyle: FontStyle.italic))),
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
                  // Tra số điện thoại (đã che) qua Edge Function — server
                  // đọc bảng "tai_khoan_dang_nhap" bằng service role, KHÔNG
                  // còn client tự SELECT bằng anon key nữa.
                  final ketQua = await goiEdgeFunctionTaiKhoan(
                      {'action': 'lay_sdt_an', 'tai_khoan': tk});
                  if (!context.mounted) return;
                  if (ketQua == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Cần có mạng để dùng tính năng khôi phục mật khẩu!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  if (ketQua['ton_tai'] != true) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Tài khoản này chưa từng đăng nhập hoặc chưa thiết lập Số điện thoại!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  // Sinh OTP giả lập ngẫu nhiên 6 chữ số cho riêng lượt này.
                  otpThat = (100000 + Random().nextInt(900000)).toString();
                  setStateDialog(() {
                    sdtBaoMat = ketQua['sdt_an'] as String? ?? '';
                    daGuiOTP = true;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(
                          '(Demo - chưa nối tổng đài SMS thật) Mã OTP của bạn là: $otpThat'),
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
                  // Đặt mật khẩu mới qua Edge Function — server tự hash,
                  // tự reset số lần sai, không còn client tự tính rồi đẩy.
                  final ketQuaDat = await goiEdgeFunctionTaiKhoan({
                    'action': 'dat_mat_khau',
                    'tai_khoan': tk,
                    'mat_khau_moi': mkMoi,
                  });
                  if (!context.mounted) return;
                  if (ketQuaDat == null || ketQuaDat['thanh_cong'] != true) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Không đặt được mật khẩu mới — cần có mạng. Thử lại nhé!'),
                        backgroundColor: Colors.red));
                    return;
                  }
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.remove('is_saved_password');
                  await prefs.remove('saved_password');
                  await prefs.remove('sai_pass_count_$tk');
                  // Xoá cache hash/salt cục bộ của mật khẩu CŨ, để lần đăng
                  // nhập tới bắt buộc xác thực lại qua Edge Function bằng
                  // mật khẩu MỚI rồi mới tạo cache offline mới.
                  await prefs.remove('mat_khau_cua_$tk');
                  await prefs.remove('salt_cua_$tk');
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'Khôi phục thành công! Tài khoản đã được mở khóa. Hãy đăng nhập lại bằng mật khẩu mới.'),
                      backgroundColor: Colors.green,
                      behavior: SnackBarBehavior.floating));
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

    // Nếu là Giảng viên thì bắt buộc đúng tài khoản admin ngay từ đầu (giữ
    // nguyên logic cũ) — không cần gọi mạng cho trường hợp sai hẳn tài khoản.
    if (vaiTroDuocChon == 'Giảng viên' && taiKhoan != 'vnuf2026admin') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'),
          backgroundColor: Colors.red));
      return;
    }

    // Xác thực mật khẩu qua Edge Function (server tự so sánh hash + tự đếm
    // số lần sai) — hash/salt KHÔNG BAO GIỜ về tới máy. Nếu không có mạng,
    // ketQua sẽ là null, và code rơi xuống nhánh dự phòng offline bên dưới
    // (dùng cache cục bộ đã lưu từ lần đăng nhập online gần nhất).
    final ketQua = await goiEdgeFunctionTaiKhoan(
        {'action': 'dang_nhap', 'tai_khoan': taiKhoan, 'mat_khau': matKhau});
    if (!mounted) return;

    bool matKhauDung;
    bool taiKhoanBiKhoa = false;
    bool chuaTungThietLap = false;

    if (ketQua != null) {
      // ---- CÓ MẠNG: server là nguồn xác thực duy nhất ----
      final ketQuaChuoi = ketQua['ket_qua'] as String?;
      if (ketQuaChuoi == 'khoa') {
        taiKhoanBiKhoa = true;
        matKhauDung = false;
      } else if (ketQuaChuoi == 'dung') {
        matKhauDung = true;
        await prefs.remove('sai_pass_count_$taiKhoan');
      } else if (ketQuaChuoi == 'chua_co') {
        // Chưa từng thiết lập mật khẩu trên server -> kiểm tra mật khẩu MẶC
        // ĐỊNH (quy ước công khai: GV admin là 'admin', SV là chính mã SV
        // của mình) để cho vào bước bắt buộc đổi mật khẩu lần đầu.
        chuaTungThietLap = true;
        final mkMacDinh = (vaiTroDuocChon == 'Giảng viên') ? 'admin' : taiKhoan;
        matKhauDung = matKhau == mkMacDinh;
      } else {
        // 'sai' hoặc giá trị không xác định
        matKhauDung = false;
        if (ketQua['so_lan_sai'] != null) {
          await prefs.setInt(
              'sai_pass_count_$taiKhoan', ketQua['so_lan_sai'] as int);
        }
      }
    } else {
      // ---- MẤT MẠNG: dùng cache cục bộ đã lưu từ lần đăng nhập online
      // thành công gần nhất trên CHÍNH máy này (không phải đọc từ server) ----
      int soLanSai = prefs.getInt('sai_pass_count_$taiKhoan') ?? 0;
      if (soLanSai >= 5) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Tài khoản này đã bị khóa do nhập sai quá 5 lần. Cần có mạng để dùng "Quên mật khẩu" mở khóa!'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4)));
        return;
      }
      final mkDaDoiCucBo = prefs.getString('mat_khau_cua_$taiKhoan');
      final saltDaLuuCucBo = prefs.getString('salt_cua_$taiKhoan');
      if (mkDaDoiCucBo == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Máy này chưa từng đăng nhập tài khoản này lúc có mạng. Cần có mạng cho lần đăng nhập đầu tiên!'),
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(soLanSai >= 5
                ? 'Đã nhập sai 5 lần! Tài khoản $vaiTroDuocChon bị khóa cục bộ trên máy này.'
                : 'Sai Tài khoản hoặc Mật khẩu! (Còn ${5 - soLanSai} lần thử, chế độ offline)'),
            backgroundColor: Colors.orange));
        return;
      }
      await prefs.remove('sai_pass_count_$taiKhoan');
    }

    if (taiKhoanBiKhoa) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Tài khoản này đã bị khóa do nhập sai quá 5 lần. Vui lòng sử dụng tính năng "Quên mật khẩu" để mở khóa!'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 4)));
      return;
    }

    if (!matKhauDung) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'
              '${ketQua != null && ketQua['so_lan_sai'] != null ? ' (Còn ${5 - (ketQua['so_lan_sai'] as int)} lần thử)' : ''}'),
          backgroundColor: Colors.orange));
      return;
    }

    // Mật khẩu đúng (qua server hoặc qua cache offline) từ đây trở xuống.
    if (vaiTroDuocChon == 'Giảng viên') {
      if (chuaTungThietLap) {
        _hienThiThietLapLanDau(taiKhoan, 'Giảng viên', true);
        return;
      }
      // Cache lại cục bộ để hỗ trợ đăng nhập offline sau này (salt riêng
      // của máy, không liên quan gì tới salt server dùng).
      final saltCucBo = taoSalt();
      await prefs.setString('salt_cua_$taiKhoan', saltCucBo);
      await prefs.setString(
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
            content: Text('Lỗi hệ thống: Không tải được dữ liệu lớp!'),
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
        await prefs.setString('salt_cua_$taiKhoan', saltCucBo);
        await prefs.setString(
            'mat_khau_cua_$taiKhoan', hashMatKhau(matKhau, saltCucBo));
        await _xuLyLuuMatKhauThanhCong(taiKhoan, matKhau);
        await prefs.setString('ma_sv_dang_nhap', taiKhoan);
        await prefs.setString('ten_sv_dang_nhap', tenTimThay);
        // Check lại mounted: nhiều await phía trên là async gap mới, lần
        // check ở trên không còn đảm bảo cho lần dùng context này.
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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(40.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/images/vnuf_logo.png',
                  height: 100,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      Icon(Icons.account_balance, size: 80, color: mainColor)),
              const SizedBox(height: 50),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                decoration: BoxDecoration(
                    border: Border.all(
                        color: isDark
                            ? Colors.grey.shade700
                            : Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(5)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: vaiTroDuocChon,
                    isExpanded: true,
                    onChanged: (val) => setState(() => vaiTroDuocChon = val!),
                    items: ['Sinh viên', 'Giảng viên']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                  controller: _taiKhoanController,
                  decoration: const InputDecoration(
                      labelText: 'Tài khoản', border: OutlineInputBorder())),
              const SizedBox(height: 15),
              TextField(
                  controller: _matKhauController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Mật khẩu', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    height: 24,
                    width: 24,
                    child: Checkbox(
                      value: _luuMatKhau,
                      activeColor: mainColor,
                      onChanged: (bool? value) =>
                          setState(() => _luuMatKhau = value ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                      onTap: () => setState(() => _luuMatKhau = !_luuMatKhau),
                      child: const Text('Lưu thông tin đăng nhập',
                          style: TextStyle(fontSize: 14))),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _hienThiQuenMatKhau(context),
                  child: Text('Quên mật khẩu?',
                      style: TextStyle(
                          color: mainColor, fontStyle: FontStyle.italic)),
                ),
              ),
              const SizedBox(height: 25),
              ElevatedButton(
                onPressed: xuLyDangNhap,
                style: ElevatedButton.styleFrom(
                    backgroundColor: mainColor,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 20)),
                child: const Text('ĐĂNG NHẬP',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// 2. DASHBOARD SINH VIÊN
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
  String soNgayConLai = '--'; // Sử dụng kiểu String để hỗ trợ hiển thị '--'

  @override
  void initState() {
    super.initState();
    _taiDuLieuThucTe();
  }

  Future<void> _taiDuLieuThucTe() async {
    final prefs = await SharedPreferences.getInstance();
    final maSV = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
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

    // --- CỖ MÁY QUÉT NGÀY TỰ ĐỘNG BẰNG REGEX ---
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
          debugPrint('Lỗi parse ngày hạn nộp "${td['hanNop']}": $e');
        }
      }
    }

    String chuoiNgay = '--'; // Mặc định hiển thị '--' nếu không có ngày nào
    if (hanChotMoiNhat != null) {
      int conLai = hanChotMoiNhat.difference(DateTime.now()).inDays;
      chuoiNgay = conLai > 0 ? conLai.toString() : '0';
    }
    // -------------------------------------------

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: Container(
          color: const Color(0xFF1E2B5E),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    DrawerHeader(
                      decoration: const BoxDecoration(
                          border: Border(
                              bottom:
                                  BorderSide(color: Colors.white24, width: 1))),
                      child: Center(
                          child: Image.asset('assets/images/vnuf_logo2.png',
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.school,
                                      size: 80, color: Colors.white))),
                    ),
                    ItemMenuDrawer(
                        icon: Icons.home,
                        title: 'Trang chủ',
                        onTap: () => Navigator.pop(context)),
                    ItemMenuDrawer(
                        icon: Icons.menu_book,
                        title: 'Hệ thống tài khoản',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const HeThongTaiKhoanScreen(
                                          laGiangVien: false)));
                        }),
                    ItemMenuDrawer(
                        icon: Icons.folder_open,
                        title: 'Biểu mẫu & Chứng từ',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const BieuMauChungTuSVScreen()));
                        }),
                    ItemMenuDrawer(
                        icon: Icons.calculate_outlined,
                        title: 'Bài tập định khoản',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const BaiTapDinhKhoanSVScreen()));
                        }),
                    ItemMenuDrawer(
                        icon: Icons.edit_note,
                        title: 'Nhật ký thực tập',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const NhatKyThucTapScreen()))
                              .then((_) => _taiDuLieuThucTe());
                        }),
                    ItemMenuDrawer(
                        icon: Icons.checklist,
                        title: 'Checklist thực tập',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const ChecklistThucTapScreen()))
                              .then((_) => _taiDuLieuThucTe());
                        }),
                    ItemMenuDrawer(
                        icon: Icons.auto_stories,
                        title: 'Cẩm nang thực tập',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const CamNangThucTapScreen()));
                        }),
                    ItemMenuDrawer(
                        icon: Icons.calendar_month,
                        title: 'Tiến độ thực tập',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) =>
                                      const LichNopBaoCaoScreen()));
                        }),
                  ],
                ),
              ),
              const Divider(color: Colors.white24, height: 1),
              ItemMenuDrawer(
                  icon: Icons.logout,
                  title: 'Đăng xuất',
                  mauxacNhan: Colors.redAccent,
                  onTap: () => dangXuat(context)),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding:
                const EdgeInsets.only(top: 50, left: 16, right: 16, bottom: 40),
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    colors: [Color(0xFF1A237E), Color(0xFF283593)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Builder(
                        builder: (context) => IconButton(
                            icon: const Icon(Icons.menu, color: Colors.white),
                            onPressed: () => Scaffold.of(context).openDrawer(),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints())),
                    const SizedBox(width: 12),
                    const Expanded(
                        child: Text('Trang chủ',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18))),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () async {
                          final prefs = await SharedPreferences.getInstance();
                          final maSV = prefs.getString('ma_sv_dang_nhap') ?? '';
                          if (context.mounted) hienThiCaiDat(context, maSV);
                        },
                        child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle),
                            child: const Icon(Icons.settings,
                                color: Colors.white, size: 20)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: const Text(
                                    'Hiện không có thông báo mới nào!'),
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                backgroundColor: Colors.blueGrey)),
                        child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle),
                            child: const Icon(Icons.notifications_none,
                                color: Colors.white, size: 20)),
                      ),
                    )
                  ],
                ),
                const SizedBox(height: 20),
                Text(_layCauChao(),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                Text(widget.tenSinhVien,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 22)),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -25),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _buildStatCard(context, '📓', '$soNhatKy', 'nhật ký đã ghi',
                      const Color(0xFF1565C0), const Color(0xFFE3F2FD)),
                  const SizedBox(width: 10),
                  _buildStatCard(
                      context,
                      '✅',
                      '$checklistXong/$tongChecklist',
                      'mục xong',
                      const Color(0xFF2E7D32),
                      const Color(0xFFE8F5E9)),
                  const SizedBox(width: 10),
                  _buildStatCard(context, '⏰', soNgayConLai, 'ngày còn lại',
                      const Color(0xFFC62828), const Color(0xFFFFEBEE)),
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
                  const Text('TRUY CẬP NHANH',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.2)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.count(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 2.2,
                      padding: EdgeInsets.zero,
                      children: [
                        _buildActionCard(
                            context,
                            'Hệ thống TK',
                            '📖',
                            const Color(0xFFE3F2FD),
                            const HeThongTaiKhoanScreen(laGiangVien: false)),
                        _buildActionCard(
                            context,
                            'Nhật ký',
                            '📝',
                            const Color(0xFFE8F5E9),
                            const NhatKyThucTapScreen(),
                            onReturn: _taiDuLieuThucTe),
                        _buildActionCard(
                            context,
                            'Bài tập',
                            '🧩',
                            const Color(0xFFF3E5F5),
                            const BaiTapDinhKhoanSVScreen()),
                        _buildActionCard(
                            context,
                            'Biểu mẫu',
                            '📋',
                            const Color(0xFFFFF3E0),
                            const BieuMauChungTuSVScreen()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: Container(
        decoration:
            BoxDecoration(borderRadius: BorderRadius.circular(30), boxShadow: [
          BoxShadow(
              color: Colors.orange.withValues(alpha: 0.4),
              blurRadius: 12,
              spreadRadius: 2,
              offset: const Offset(0, 4))
        ]),
        child: FloatingActionButton.extended(
          onPressed: () => moKhungChat(context),
          backgroundColor: Colors.orange.shade700,
          elevation: 0,
          icon: const Icon(Icons.smart_toy, color: Colors.white),
          label: const Text('Trợ lý AI',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _buildStatCard(BuildContext context, String icon, String value,
      String sub, Color textColor, Color bgColor) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color mauNenBadge = isDark
        ? Color.alphaBlend(
            bgColor.withValues(alpha: 0.28), Theme.of(context).cardColor)
        : bgColor;

    // Hiệu ứng Glow bóng đổ tự động theo màu thẻ (TINH CHỈNH MƯỢT MÀ, KHÔNG LEM)
    final Color glowColor = isDark
        ? textColor.withValues(alpha: 0.15)
        : Colors.black.withValues(alpha: 0.05);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: glowColor,
                  blurRadius: 8,
                  spreadRadius: 0,
                  offset: const Offset(0, 3))
            ]),
        child: Column(
          children: [
            Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: mauNenBadge,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(icon, style: const TextStyle(fontSize: 18))),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    height: 1.0)),
            const SizedBox(height: 4),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).textTheme.bodySmall?.color ??
                        Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard(BuildContext context, String label, String icon,
      Color bgColor, Widget screen,
      {VoidCallback? onReturn}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color mauNenBadge = isDark
        ? Color.alphaBlend(
            bgColor.withValues(alpha: 0.28), Theme.of(context).cardColor)
        : bgColor;

    return InkWell(
      onTap: () async {
        await Navigator.push(
            context, MaterialPageRoute(builder: (context) => screen));
        if (onReturn != null && mounted) onReturn();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  // Phát sáng xanh tím nhẹ, tinh chỉnh không lem lố
                  color: isDark
                      ? const Color(0xFF5C6BC0).withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  spreadRadius: 0,
                  offset: const Offset(0, 3))
            ]),
        child: Row(
          children: [
            Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: mauNenBadge,
                    borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: Text(icon, style: const TextStyle(fontSize: 18))),
            const SizedBox(width: 10),
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).textTheme.bodyLarge?.color))),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 6. DASHBOARD GIẢNG VIÊN
// ==========================================
class DashboardGiangVien extends StatefulWidget {
  const DashboardGiangVien({super.key});
  @override
  State<DashboardGiangVien> createState() => _DashboardGiangVienState();
}

class _DashboardGiangVienState extends State<DashboardGiangVien> {
  int choDuyet = 0;
  int daDuyet = 0;

  @override
  void initState() {
    super.initState();
    _taiDuLieu();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: Container(
          color: const Color(0xFF1E2B5E),
          child: Column(
            children: [
              DrawerHeader(
                decoration: const BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: Colors.white24, width: 1))),
                child: Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset('assets/images/vnuf_logo2.png',
                            height: 50,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(Icons.admin_panel_settings,
                                    size: 60, color: Colors.white)),
                        const SizedBox(height: 10),
                        const Text('Giảng viên Hướng dẫn',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold))
                      ]),
                ),
              ),
              ItemMenuDrawer(
                  icon: Icons.dashboard,
                  title: 'Bảng điều khiển',
                  onTap: () => Navigator.pop(context)),
              ItemMenuDrawer(
                  icon: Icons.menu_book,
                  title: 'Hệ thống tài khoản',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const HeThongTaiKhoanScreen(
                                laGiangVien: true)));
                  }),
              ItemMenuDrawer(
                  icon: Icons.checklist_rtl,
                  title: 'Duyệt nhật ký',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DuyetNhatKyScreen()))
                        .then((_) => _taiDuLieu());
                  }),
              ItemMenuDrawer(
                  icon: Icons.folder_shared,
                  title: 'Quản lý biểu mẫu',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const QuanLyBieuMauGVScreen()));
                  }),
              ItemMenuDrawer(
                  icon: Icons.library_books,
                  title: 'Ngân hàng bài tập',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const NganHangBaiTapGVScreen()));
                  }),
              ItemMenuDrawer(
                  icon: Icons.auto_stories,
                  title: 'Quản lý Cẩm nang',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const QuanLyCamNangGVScreen()));
                  }),
              ItemMenuDrawer(
                  icon: Icons.calendar_month,
                  title: 'Quản lý Tiến độ',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const QuanLyTienDoGVScreen()));
                  }),
              const Divider(color: Colors.white24, height: 1),
              ItemMenuDrawer(
                  icon: Icons.logout,
                  title: 'Đăng xuất',
                  mauxacNhan: Colors.redAccent,
                  onTap: () => dangXuat(context)),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding:
                const EdgeInsets.only(top: 50, left: 16, right: 16, bottom: 40),
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    colors: [Color(0xFF1A237E), Color(0xFF283593)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Builder(
                        builder: (context) => IconButton(
                            icon: const Icon(Icons.menu, color: Colors.white),
                            onPressed: () => Scaffold.of(context).openDrawer(),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints())),
                    const SizedBox(width: 12),
                    const Expanded(
                        child: Text('Quản trị viên',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18))),
                    Material(
                        color: Colors.transparent,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () =>
                                hienThiCaiDat(context, 'vnuf2026admin'),
                            child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.settings,
                                    color: Colors.white, size: 20)))),
                    const SizedBox(width: 10),
                    Material(
                        color: Colors.transparent,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(
                                    content: const Text(
                                        'Hiện không có thông báo duyệt mới!'),
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    backgroundColor: Colors.blueGrey)),
                            child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    shape: BoxShape.circle),
                                child: const Icon(Icons.notifications_none,
                                    color: Colors.white, size: 20))))
                  ],
                ),
                const SizedBox(height: 20),
                Text(_layCauChao(),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                const Text('Thầy/Cô Hướng dẫn',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 22)),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -25),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _buildStatCard(context, '⏳', '$choDuyet', 'bài chờ duyệt',
                      const Color(0xFFE65100), const Color(0xFFFFF3E0)),
                  const SizedBox(width: 10),
                  _buildStatCard(context, '✅', '$daDuyet', 'đã phê duyệt',
                      const Color(0xFF2E7D32), const Color(0xFFE8F5E9)),
                  const SizedBox(width: 10),
                  _buildStatCard(
                      context,
                      '📂',
                      '${choDuyet + daDuyet}',
                      'tổng số bài',
                      const Color(0xFF1565C0),
                      const Color(0xFFE3F2FD)),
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
                  const Text('CHỨC NĂNG QUẢN TRỊ',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.2)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.count(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 2.2,
                      padding: EdgeInsets.zero,
                      children: [
                        _buildActionCard(
                            context,
                            'Hệ thống TK',
                            '📖',
                            const Color(0xFFE0F7FA),
                            const HeThongTaiKhoanScreen(laGiangVien: true)),
                        _buildActionCard(context, 'Duyệt Nhật ký', '📝',
                            const Color(0xFFE3F2FD), const DuyetNhatKyScreen()),
                        _buildActionCard(
                            context,
                            'QL Biểu mẫu',
                            '📂',
                            const Color(0xFFE8F5E9),
                            const QuanLyBieuMauGVScreen()),
                        _buildActionCard(
                            context,
                            'Kho Bài tập',
                            '📚',
                            const Color(0xFFFFF3E0),
                            const NganHangBaiTapGVScreen()),
                        _buildActionCard(
                            context,
                            'Cẩm nang',
                            '💡',
                            const Color(0xFFF3E5F5),
                            const QuanLyCamNangGVScreen()),
                        _buildActionCard(
                            context,
                            'Tiến độ',
                            '📅',
                            const Color(0xFFFFEBEE),
                            const QuanLyTienDoGVScreen()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(BuildContext context, String icon, String value,
      String sub, Color textColor, Color bgColor) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color mauNenBadge = isDark
        ? Color.alphaBlend(
            bgColor.withValues(alpha: 0.28), Theme.of(context).cardColor)
        : bgColor;

    final Color glowColor = isDark
        ? textColor.withValues(alpha: 0.15)
        : Colors.black.withValues(alpha: 0.05);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: glowColor,
                  blurRadius: 8,
                  spreadRadius: 0,
                  offset: const Offset(0, 3))
            ]),
        child: Column(
          children: [
            Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: mauNenBadge,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(icon, style: const TextStyle(fontSize: 18))),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    height: 1.0)),
            const SizedBox(height: 4),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).textTheme.bodySmall?.color ??
                        Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard(BuildContext context, String label, String icon,
      Color bgColor, Widget? screen) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color mauNenBadge = isDark
        ? Color.alphaBlend(
            bgColor.withValues(alpha: 0.28), Theme.of(context).cardColor)
        : bgColor;
    return InkWell(
      onTap: () async {
        if (screen != null) {
          await Navigator.push(
              context, MaterialPageRoute(builder: (_) => screen));
          _taiDuLieu();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Tính năng Thống kê đang cập nhật!')));
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? const Color(0xFF5C6BC0).withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  spreadRadius: 0,
                  offset: const Offset(0, 3))
            ]),
        child: Row(
          children: [
            Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: mauNenBadge,
                    borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: Text(icon, style: const TextStyle(fontSize: 18))),
            const SizedBox(width: 10),
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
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
  const HeThongTaiKhoanScreen({super.key, this.laGiangVien = false});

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
                  filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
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
                                _buildModernTextField(context,
                                    controller: soHieuController,
                                    label: 'Số hiệu (VD: 111, 1111)',
                                    icon: Icons.numbers),
                                const SizedBox(height: 16),
                                _buildModernTextField(context,
                                    controller: tenController,
                                    label: 'Tên tài khoản',
                                    icon: Icons.text_fields),
                                const SizedBox(height: 30),
                                Container(
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(15),
                                        gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFF1A237E),
                                              Color(0xFF3949AB)
                                            ],
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight),
                                        boxShadow: [
                                          BoxShadow(
                                              color: const Color(0xFF1A237E)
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
                                            DataBaseGiaLap.luuVaoBoNho();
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

  Widget _buildModernTextField(BuildContext context,
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      bool readOnly = false,
      VoidCallback? onTap,
      int maxLines = 1}) {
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
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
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
          title: const Text('Hệ thống Tài khoản',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          backgroundColor: const Color(0xFF4CAF50)),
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
                      ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
                      : Colors.black26,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  child: ExpansionTile(
                    initiallyExpanded: index == 0,
                    title: Text(loai.tenLoai,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Color(0xFF4CAF50))),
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
      floatingActionButton: widget.laGiangVien
          ? FloatingActionButton.extended(
              onPressed: _hienThiFormCapNhatTK,
              backgroundColor: Theme.of(context).colorScheme.primary,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('Bổ sung',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)))
          : null,
    );
  }
}

// ==========================================
// 5. MÀN HÌNH NHẬT KÝ THỰC TẬP (SINH VIÊN)
// ==========================================
class NhatKyThucTapScreen extends StatefulWidget {
  const NhatKyThucTapScreen({super.key});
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
      DataBaseGiaLap.nhatKyChung.add(dataMoi);
      _noiDungController.clear();
      _chungTuController.clear();
    });

    DataBaseGiaLap.luuVaoBoNho();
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
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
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
                _buildModernTextField(context,
                    controller: _ngayController,
                    label: 'Ngày thực tập',
                    icon: Icons.calendar_month_rounded,
                    readOnly: true,
                    onTap: chonNgay),
                const SizedBox(height: 16),
                _buildModernTextField(context,
                    controller: _noiDungController,
                    label: 'Nội dung chi tiết',
                    icon: Icons.notes_rounded,
                    maxLines: 3),
                const SizedBox(height: 16),
                _buildModernTextField(context,
                    controller: _chungTuController,
                    label: 'Đính kèm chứng từ (Nếu có)',
                    icon: Icons.attachment_rounded),
                const SizedBox(height: 30),
                Container(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: const LinearGradient(
                          colors: [Color(0xFF1A237E), Color(0xFF3949AB)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight),
                      boxShadow: [
                        BoxShadow(
                            color:
                                const Color(0xFF1A237E).withValues(alpha: 0.3),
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

  Widget _buildModernTextField(BuildContext context,
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      bool readOnly = false,
      VoidCallback? onTap,
      int maxLines = 1}) {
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
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nhatKyCuaToi = DataBaseGiaLap.nhatKyChung
        .where((nk) => nk['maSV'] == _maSV)
        .toList()
      ..sort((a, b) => (a['thoi_gian_tao'] ?? '')
          .toString()
          .compareTo((b['thoi_gian_tao'] ?? '').toString()));

    return Scaffold(
      appBar: AppBar(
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
                    DataBaseGiaLap.luuVaoBoNho();
                    SyncService.themVaoHangDoi('DELETE_NHAT_KY', itemBiXoa);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Đã xóa nhật ký thành công!')));
                  },
                  child: Card(
                    elevation: 3,
                    shadowColor: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
                        : Colors.black26,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    child: Container(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border(
                              left: BorderSide(color: borderColor, width: 5))),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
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
                                                  fontWeight: FontWeight.bold,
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
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _hienFormThemNhatKy,
          backgroundColor: Theme.of(context).colorScheme.primary,
          elevation: 4,
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text('Thêm nhật ký',
              style:
                  TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
    );
  }
}

// ==========================================
// 7. MÀN HÌNH DUYỆT NHẬT KÝ (GIẢNG VIÊN)
// ==========================================
class DuyetNhatKyScreen extends StatefulWidget {
  const DuyetNhatKyScreen({super.key});
  @override
  State<DuyetNhatKyScreen> createState() => _DuyetNhatKyScreenState();
}

class _DuyetNhatKyScreenState extends State<DuyetNhatKyScreen> {
  void _xuLyDuyet(Map<String, dynamic> item, bool laDuyet) {
    setState(() {
      item['trangThai'] = laDuyet ? 'Đã duyệt' : 'Yêu cầu sửa';
    });
    DataBaseGiaLap.luuVaoBoNho();
    SyncService.themVaoHangDoi('UPDATE_TRANG_THAI', item);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(laDuyet ? 'Đã phê duyệt nhật ký!' : 'Đã gửi yêu cầu sửa lại!'),
        backgroundColor: laDuyet ? Colors.green : Colors.orange));
  }

  @override
  Widget build(BuildContext context) {
    final danhSachChoDuyet = DataBaseGiaLap.nhatKyChung;
    return Scaffold(
      appBar: AppBar(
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
                  shadowColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text(item['trangThai'],
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: item['trangThai'] == 'Chờ duyệt'
                                            ? Colors.orange.shade800
                                            : (item['trangThai'] == 'Đã duyệt'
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
                                      style: TextStyle(color: Colors.orange)),
                                  style: OutlinedButton.styleFrom(
                                      side: const BorderSide(
                                          color: Colors.orange))),
                              const SizedBox(width: 10),
                              ElevatedButton.icon(
                                  onPressed: () => _xuLyDuyet(item, true),
                                  icon: const Icon(Icons.check,
                                      color: Colors.white, size: 18),
                                  label: const Text('Phê duyệt',
                                      style: TextStyle(color: Colors.white)),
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
  }
}

// ==========================================
// 8. MÀN HÌNH QUẢN LÝ BIỂU MẪU (GIẢNG VIÊN)
// ==========================================
class QuanLyBieuMauGVScreen extends StatefulWidget {
  const QuanLyBieuMauGVScreen({super.key});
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
                                onPressed: () {
                                  if (_tenController.text.isNotEmpty) {
                                    final dataMoi = {
                                      'id': taoIdDuyNhat('bm'),
                                      'tenBieuMau': _tenController.text.trim(),
                                      'moTa': _moTaController.text.trim(),
                                      'ngayCapNhat':
                                          '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                                      'linkWord':
                                          _linkWordController.text.trim(),
                                      'hinhAnhLocalPath': hinhAnhLocalPath ?? ''
                                    };
                                    setState(() => DataBaseGiaLap.bieuMauChungTu
                                        .add(dataMoi));
                                    DataBaseGiaLap.luuVaoBoNho();
                                    SyncService.themVaoHangDoi(
                                        'INSERT_BIEU_MAU', dataMoi);

                                    _tenController.clear();
                                    _moTaController.clear();
                                    _linkWordController.clear();
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content:
                                                Text('Đã cập nhật biểu mẫu!'),
                                            backgroundColor: Colors.green));
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        Theme.of(context).colorScheme.primary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15)),
                                child: const Text('Cập nhật lên hệ thống',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16)))
                          ])));
            }));
  }

  void _thucHienXoa(Map<String, dynamic> bm) async {
    final duongDanAnh = bm['hinhAnhLocalPath'];
    if (duongDanAnh != null && duongDanAnh.toString().isNotEmpty) {
      try {
        final anhCu = File(duongDanAnh.toString());
        if (await anhCu.exists()) await anhCu.delete();
      } catch (e) {
        debugPrint('Không thể xoá ảnh biểu mẫu cũ: $e');
      }
    }
    setState(() => DataBaseGiaLap.bieuMauChungTu.remove(bm));
    DataBaseGiaLap.luuVaoBoNho();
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
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
        floatingActionButton: FloatingActionButton(
            onPressed: _hienThiFormThemBieuMau,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 9. MÀN HÌNH NGÂN HÀNG BÀI TẬP (GIẢNG VIÊN)
// ==========================================
class NganHangBaiTapGVScreen extends StatefulWidget {
  const NganHangBaiTapGVScreen({super.key});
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
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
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
                            _buildModernTextField(context,
                                controller: _tieuDeController,
                                label: 'Tiêu đề bài tập',
                                icon: Icons.title),
                            const SizedBox(height: 16),
                            _buildModernTextField(context,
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
                                          Color(0xFF1A237E),
                                          Color(0xFF3949AB)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF1A237E)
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
                                            .add(dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho();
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

  Widget _buildModernTextField(BuildContext context,
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      bool readOnly = false,
      VoidCallback? onTap,
      int maxLines = 1}) {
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
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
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
    DataBaseGiaLap.luuVaoBoNho();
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
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
        floatingActionButton: FloatingActionButton(
            onPressed: _hienThiFormThemBai,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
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
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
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
                            _buildModernTextField(context,
                                controller: _tieuDeController,
                                label: 'Tiêu đề ngắn gọn',
                                icon: Icons.title),
                            const SizedBox(height: 16),
                            _buildModernTextField(context,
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
                                          Color(0xFF1A237E),
                                          Color(0xFF3949AB)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF1A237E)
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
                                            .add(dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho();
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

  Widget _buildModernTextField(BuildContext context,
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      bool readOnly = false,
      VoidCallback? onTap,
      int maxLines = 1}) {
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
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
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
    DataBaseGiaLap.luuVaoBoNho();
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
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
  const QuanLyTienDoGVScreen({super.key});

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
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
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
                            _buildModernTextField(context,
                                controller: _tuanController,
                                label: 'Giai đoạn (VD: Tuần 1 - Tuần 2)',
                                icon: Icons.view_week),
                            const SizedBox(height: 16),
                            _buildModernTextField(context,
                                controller: _viecController,
                                label: 'Công việc cần làm',
                                icon: Icons.work_outline,
                                maxLines: 2),
                            const SizedBox(height: 16),
                            _buildModernTextField(context,
                                controller: _hanNopController,
                                label: 'Hạn nộp (VD: 30/06/2026)',
                                icon: Icons.event_available),
                            const SizedBox(height: 30),
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF1A237E),
                                          Color(0xFF3949AB)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: const Color(0xFF1A237E)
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
                                        DataBaseGiaLap.luuVaoBoNho();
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

  Widget _buildModernTextField(BuildContext context,
      {required TextEditingController controller,
      required String label,
      required IconData icon,
      bool readOnly = false,
      VoidCallback? onTap,
      int maxLines = 1}) {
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
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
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
    DataBaseGiaLap.luuVaoBoNho();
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
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
        floatingActionButton: FloatingActionButton(
            onPressed: _hienThiFormThemTienDo,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 11. MÀN HÌNH XEM BIỂU MẪU (SINH VIÊN)
// ==========================================
class BieuMauChungTuSVScreen extends StatelessWidget {
  const BieuMauChungTuSVScreen({super.key});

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
    return Scaffold(
      appBar: AppBar(
          title: const Text('Biểu mẫu & Chứng từ',
              style: TextStyle(color: Colors.white, fontSize: 16))),
      body: DataBaseGiaLap.bieuMauChungTu.isEmpty
          ? const Center(
              child: Text('Hệ thống chưa cập nhật biểu mẫu nào.',
                  style: TextStyle(color: Colors.grey)))
          : ListView.builder(
              padding: const EdgeInsets.all(15),
              itemCount: DataBaseGiaLap.bieuMauChungTu.length,
              itemBuilder: (context, index) {
                final bm = DataBaseGiaLap.bieuMauChungTu[index];
                final bool coLink = bm['linkWord'] != null &&
                    bm['linkWord'].toString().isNotEmpty;
                final bool coAnh = bm['hinhAnhLocalPath'] != null &&
                    bm['hinhAnhLocalPath'].toString().isNotEmpty;

                return Card(
                  color: Theme.of(context).cardColor,
                  margin: const EdgeInsets.only(bottom: 15),
                  elevation: 3,
                  shadowColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
                      : Colors.black26,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                          color: Colors.blue.withValues(alpha: 0.3))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              const Icon(Icons.description,
                                  color: Colors.blue, size: 24),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(bm['tenBieuMau'] ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: Colors.blueAccent)))
                            ]),
                            const Divider(),
                            if (bm['moTa'] != null &&
                                bm['moTa'].toString().isNotEmpty) ...[
                              Text(bm['moTa'] ?? '',
                                  style: const TextStyle(fontSize: 14)),
                              const SizedBox(height: 10)
                            ],
                            Text('Cập nhật: ${bm['ngayCapNhat']}',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey)),
                            if (!coLink && !coAnh)
                              Container(
                                margin: const EdgeInsets.only(top: 15),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                    color: Colors.orange.withValues(alpha: 0.1),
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
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                          horizontal: 15, vertical: 5)
                                      .copyWith(top: 15),
                                  child: Row(children: [
                                    Expanded(
                                        child: OutlinedButton.icon(
                                            onPressed: () => _xemTrucTiep(
                                                context, bm['linkWord']!),
                                            icon: const Icon(Icons.public,
                                                color: Colors.blue, size: 18),
                                            label: const Text('Mở Link Web',
                                                style: TextStyle(
                                                    color: Colors.blue)),
                                            style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 12)))),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: ElevatedButton.icon(
                                            onPressed: () => _taiThangVeMay(
                                                context, bm['linkWord']!),
                                            icon: const Icon(Icons.download,
                                                color: Colors.white, size: 18),
                                            label: const Text('Tải file',
                                                style: TextStyle(
                                                    color: Colors.white)),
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
                          padding: const EdgeInsets.fromLTRB(15, 5, 15, 15),
                          child: ElevatedButton.icon(
                            onPressed: () => moAnhBieuMauPhongTo(
                                context, bm['hinhAnhLocalPath']!),
                            icon: const Icon(Icons.image_search,
                                color: Colors.white),
                            label: const Text('Xem ảnh Biểu mẫu (Offline)',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                minimumSize: const Size(double.infinity, 45),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10))),
                          ),
                        )
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// ==========================================
// 12. MÀN HÌNH BÀI TẬP ĐỊNH KHOẢN (SINH VIÊN)
// ==========================================
class BaiTapDinhKhoanSVScreen extends StatelessWidget {
  const BaiTapDinhKhoanSVScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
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
                      shadowColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
                                          onPressed: () => moKhungChat(context,
                                              cauHoiGoiY: bt['noiDung']),
                                          icon: const Icon(
                                              Icons.lightbulb_outline,
                                              size: 16,
                                              color: Colors.white),
                                          label: const Text('Hỏi Trợ lý AI',
                                              style: TextStyle(
                                                  color: Colors.white)),
                                          style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.orange))
                                    ])
                              ])));
                }));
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
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
    final camNang = DataBaseGiaLap.camNangThucTap;
    return Scaffold(
        appBar: AppBar(
            title: const Text('Cẩm nang thực tập',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: camNang.isEmpty
            ? const Center(child: Text('Chưa có cẩm nang nào từ Giảng viên.'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: camNang.length,
                itemBuilder: (context, index) {
                  return Card(
                      color: Theme.of(context).cardColor,
                      elevation: 3,
                      shadowColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
                              : Colors.black26,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      child: ExpansionTile(
                          leading: const CircleAvatar(
                              backgroundColor: Color(0xFFE3F2FD),
                              child:
                                  Icon(Icons.lightbulb, color: Colors.orange)),
                          title: Text(camNang[index]['tieuDe'] ?? '',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Colors.blueAccent)),
                          children: [
                            Padding(
                                padding:
                                    const EdgeInsets.all(16.0).copyWith(top: 0),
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
  }
}

// ==========================================
// 15. MÀN HÌNH LỊCH TRÌNH VÀ TIẾN ĐỘ THỰC TẬP
// ==========================================
class LichNopBaoCaoScreen extends StatelessWidget {
  const LichNopBaoCaoScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                      shadowColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF5C6BC0).withValues(alpha: 0.2)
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
  }
}

// ==========================================
// CÁC WIDGET PHỤ TRỢ CHUNG
// ==========================================

/// Badge số thứ tự (STT) dạng hình tròn, dùng chung cho các danh sách
/// (Nhật ký thực tập, Cẩm nang, Biểu mẫu chứng từ, Ngân hàng bài tập...).
/// [stt] thường truyền vào là index + 1 của item trong ListView.builder.
Widget sttBadge(int stt, {Color color = const Color(0xFF1A237E)}) {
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

class BongBongChat extends StatelessWidget {
  final String tinNhan;
  final bool laCuaMinh;
  final String? hinhAnhLocalPath;
  final VoidCallback? onSwipeRight; // Thêm biến sự kiện vuốt

  const BongBongChat({
    super.key,
    required this.tinNhan,
    required this.laCuaMinh,
    this.hinhAnhLocalPath,
    this.onSwipeRight,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mauNenKhach = isDark ? const Color(0xFF2A2F3F) : Colors.grey.shade300;
    final mauNenMinh = isDark ? const Color(0xFF5C6BC0) : Colors.blue.shade600;
    final mauChuKhach = isDark ? Colors.white : Colors.black87;

    // Giao diện bong bóng gốc
    Widget bubble = Align(
        alignment: laCuaMinh ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
            margin: const EdgeInsets.only(bottom: 15),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                color: laCuaMinh ? mauNenMinh : mauNenKhach,
                borderRadius: BorderRadius.circular(15).copyWith(
                    bottomRight: laCuaMinh
                        ? const Radius.circular(0)
                        : const Radius.circular(15),
                    bottomLeft: !laCuaMinh
                        ? const Radius.circular(0)
                        : const Radius.circular(15)),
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
                crossAxisAlignment: laCuaMinh
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (hinhAnhLocalPath != null && hinhAnhLocalPath!.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: widgetAnhBieuMau(hinhAnhLocalPath!,
                                width: 200, fit: BoxFit.cover))),
                  if (tinNhan.isNotEmpty)
                    Text(tinNhan,
                        style: TextStyle(
                            fontSize: 14,
                            color: laCuaMinh ? Colors.white : mauChuKhach))
                ])));

    // 1. Tính năng: GIỮ ĐỂ SAO CHÉP
    bubble = GestureDetector(
      onLongPress: () {
        if (tinNhan.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: tinNhan)); // Lưu vào bộ nhớ tạm
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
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

    // 2. Tính năng: VUỐT SANG PHẢI ĐỂ TRẢ LỜI
    return Dismissible(
      key: key ?? UniqueKey(),
      direction:
          DismissDirection.startToEnd, // Chỉ cho phép vuốt từ trái qua phải
      confirmDismiss: (direction) async {
        if (onSwipeRight != null) onSwipeRight!(); // Kích hoạt sự kiện trả lời
        return false; // Trả về false để bong bóng bật lò xo về chỗ cũ (không bị xóa đi)
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: Colors.transparent,
        child: const Row(
          children: [
            Icon(Icons.reply, color: Colors.grey),
            SizedBox(width: 8),
            Text('Trả lời', style: TextStyle(color: Colors.grey, fontSize: 12))
          ],
        ),
      ),
      child: bubble,
    );
  }
}

class ItemMenuDrawer extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? mauxacNhan;
  const ItemMenuDrawer(
      {super.key,
      required this.icon,
      required this.title,
      required this.onTap,
      this.mauxacNhan});

  @override
  Widget build(BuildContext context) {
    return ListTile(
        leading: Icon(icon, color: mauxacNhan ?? Colors.white70, size: 24),
        title: Text(title,
            style: TextStyle(color: mauxacNhan ?? Colors.white, fontSize: 16)),
        trailing: Icon(Icons.chevron_right,
            color: mauxacNhan ?? Colors.white38, size: 20),
        onTap: onTap);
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
