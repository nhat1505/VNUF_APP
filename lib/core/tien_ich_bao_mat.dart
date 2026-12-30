import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_state.dart';
import 'ket_sat_bao_mat.dart';
import 'package:flutter/foundation.dart';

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

// ==========================================
// KIỂM TRA MẠNG "THỰC SỰ" (KHÔNG CHỈ DỰA VÀO connectivity_plus)
// ==========================================
// connectivity_plus CHỈ báo máy đang bắt được sóng wifi/4G hay không, KHÔNG
// biết wifi/4G đó có Internet thật hay không (wifi quán cần đăng nhập, wifi
// nhà mất mạng ngoài, hết dung lượng 4G, router hỏng...). Nếu chỉ tin vào
// connectivity_plus, app tưởng "có mạng" rồi cố gọi Supabase - request đó
// không có phản hồi cũng không báo lỗi ngay, mà treo tới khi hết timeout rất
// dài của hệ điều hành => màn hình trắng lâu mỗi khi mở app trong tình huống
// này. Hàm này kiểm tra thêm một bước: thử phân giải DNS domain Supabase thật
// của app (rút ra từ SUPABASE_URL trong .env) với timeout NGẮN (3 giây) - nếu
// không xong trong 3 giây hoặc lỗi, coi như KHÔNG có mạng dùng được, để các
// nơi gọi hàm này chủ động bỏ qua đồng bộ thay vì treo app.
Future<bool> coMangThucSu() async {
  try {
    final connectivityResult = await Connectivity().checkConnectivity();
    final coGiaoDien =
        connectivityResult.any((r) => r != ConnectivityResult.none);
    if (!coGiaoDien) return false; // Chắc chắn không bắt được sóng nào cả.

    String host;
    try {
      host = Uri.parse(supabaseUrl).host;
    } catch (_) {
      host = '';
    }
    if (host.isEmpty) return false;

    final ds =
        await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
    return ds.isNotEmpty && ds.first.rawAddress.isNotEmpty;
  } catch (_) {
    // Bao gồm SocketException (không phân giải được DNS - mất mạng thật) và
    // TimeoutException (mạng chập chờn/quá chậm) - cả 2 đều coi như KHÔNG có
    // mạng dùng được, để tránh treo app.
    return false;
  }
}

Future<Map<String, dynamic>?> goiEdgeFunctionTaiKhoan(
    Map<String, dynamic> body, {void Function(int)? onHttpError}) async {
  final client = HttpClient();
  // A first login may create the linked Auth account before responding.
  client.connectionTimeout = const Duration(seconds: 10);
  var giaiDoan = 'ket noi';
  try {
    final uri = Uri.parse('$supabaseUrl/functions/v1/xac-thuc-tai-khoan');
    final request =
        await client.postUrl(uri).timeout(const Duration(seconds: 10));
    request.headers
        .set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
    request.followRedirects = false;
    request.headers.set('apikey', supabaseAnonKey);
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    request.add(utf8.encode(json.encode(body)));

    giaiDoan = 'cho may chu';
    final response = await request.close().timeout(const Duration(seconds: 30));
    giaiDoan = 'doc phan hoi';
    final noiDung = await response.transform(utf8.decoder)
        .join().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      onHttpError?.call(response.statusCode);
      debugPrint('Hàm tài khoản trả HTTP ${response.statusCode}');
      return null;
    }
    final result = json.decode(noiDung) as Map<String, dynamic>;
    final aiToken = result.remove('ai_token');
    final accountId = body['tai_khoan'];
    if (aiToken is String && aiToken.isNotEmpty && accountId is String) {
      giaiDoan = 'luu phien AI';
      await KetSatBaoMat.luu('ai_session_$accountId', aiToken);
    }
    final refreshToken = result.remove('refresh_token');
    if (refreshToken is String && refreshToken.isNotEmpty) {
      giaiDoan = 'tao phien Auth';
      await Supabase.instance.client.auth.setSession(refreshToken);
    }
    return result;
  } catch (e) {
    debugPrint('Không hoàn tất lời gọi hàm tài khoản ($giaiDoan): ${e.runtimeType}');
    return null;
  } finally {
    client.close();
  }
}

Future<String?> chonVaLuuAnhLocal(String tienTo,
    {int chatLuong = 70,
    double kichThuocToiDa = 1280,
    ImageSource nguon = ImageSource.gallery}) async {
  final picker = ImagePicker();
  final pickedFile = await picker.pickImage(
    source: nguon,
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

// Chọn NHIỀU ảnh cùng lúc từ thư viện (ví dụ: khung chat AI cho phép đính
// kèm tối đa 5 ảnh). soLuongToiDa chỉ dùng để giới hạn số ảnh XỬ LÝ/LƯU lại
// (không truyền thẳng vào pickMultiImage để tương thích với các phiên bản
// image_picker cũ chưa có tham số limit) - nếu người dùng chọn nhiều hơn,
// phần dư sẽ bị cắt bớt ở cuối danh sách trả về.
Future<List<String>> chonVaLuuNhieuAnhLocal(String tienTo,
    {int chatLuong = 70,
    double kichThuocToiDa = 1280,
    int soLuongToiDa = 5}) async {
  final picker = ImagePicker();
  final danhSachDaChon = await picker.pickMultiImage(
    imageQuality: chatLuong,
    maxWidth: kichThuocToiDa,
    maxHeight: kichThuocToiDa,
  );
  if (danhSachDaChon.isEmpty) return [];

  final cacFileDaChon = danhSachDaChon.length > soLuongToiDa
      ? danhSachDaChon.sublist(0, soLuongToiDa)
      : danhSachDaChon;

  final directory = await getApplicationDocumentsDirectory();
  final List<String> ketQua = [];
  for (final tep in cacFileDaChon) {
    try {
      final File newImage = await File(tep.path).copy(
          '${directory.path}/${tienTo}_${DateTime.now().millisecondsSinceEpoch}_${ketQua.length}.jpg');
      ketQua.add(newImage.path);
    } catch (e) {
      debugPrint('Lỗi khi lưu 1 ảnh trong lúc chọn nhiều ảnh: $e');
    }
  }
  return ketQua;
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

    final coMang = await coMangThucSu();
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
  if (urlAnh == null || !urlAnh.startsWith('$supabaseUrl/storage/v1/object/public/$_bucketAnhDinhKem/')) return;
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
