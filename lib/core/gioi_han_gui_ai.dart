import 'package:shared_preferences/shared_preferences.dart';

// ==========================================
// GIỚI HẠN TẦN SUẤT GỬI CÂU HỎI CHO AI (CLIENT-SIDE RATE LIMITER)
// ==========================================
// Mục đích: bảo vệ quota Gemini 2.5 Flash (free tier ~15 request/phút,
// ~1.500 request/ngày TÍNH CHUNG CHO CẢ APP vì dùng chung 1 API key phía
// Edge Function). Nếu không giới hạn phía client, nhiều sinh viên cùng lúc
// hỏi bài (VD giờ cao điểm trước deadline) có thể vượt quota chung, khiến
// Gemini trả lỗi 429 cho TẤT CẢ mọi người, kể cả người mới gửi lần đầu.
//
// Các con số dưới đây CÓ THỂ CHỈNH tùy theo số lượng sinh viên thực tế dùng
// app cùng lúc — cứ chỉnh trực tiếp 4 hằng số trong class GioiHanGuiAI.
class KetQuaKiemTraGioiHan {
  final bool choPhep;
  final String? lyDo; // null nếu choPhep = true
  final int? conLaiGiay; // số giây còn phải chờ (nếu bị chặn do cooldown/phút)
  const KetQuaKiemTraGioiHan(
      {required this.choPhep, this.lyDo, this.conLaiGiay});
}

class GioiHanGuiAI {
  GioiHanGuiAI._();

  // ---- CÁC MỐC GIỚI HẠN - CHỈNH Ở ĐÂY ----
  // Số tin nhắn tối đa mỗi sinh viên được gửi trong 1 phút.
  static const int _toiDaMoiPhut = 5;
  // Số tin nhắn tối đa mỗi sinh viên được gửi trong 1 ngày.
  static const int _toiDaMoiNgay = 80;
  // Khoảng cách tối thiểu giữa 2 lần gửi liên tiếp (giây) - chặn spam double-tap.
  static const int _cooldownGiay = 4;

  // Dấu thời gian các lần gửi trong phút gần nhất - lưu trong RAM (đủ dùng vì
  // chỉ cần đúng trong phiên app đang mở, không cần bền qua việc tắt app).
  static final List<DateTime> _lichSuGuiTrongPhut = [];
  static DateTime? _lanGuiGanNhat;

  static String _khoaNgay(String maSV) {
    final homNay = DateTime.now();
    final ngayStr =
        '${homNay.year}-${homNay.month.toString().padLeft(2, '0')}-${homNay.day.toString().padLeft(2, '0')}';
    return 'gioi_han_ai_ngay_${maSV}_$ngayStr';
  }

  /// Gọi hàm này TRƯỚC khi gửi request tới Edge Function/Gemini.
  static Future<KetQuaKiemTraGioiHan> kiemTra(String maSV) async {
    final gio = DateTime.now();

    // 1) Cooldown giữa 2 lần gửi liên tiếp
    if (_lanGuiGanNhat != null) {
      final giayDaTroi = gio.difference(_lanGuiGanNhat!).inSeconds;
      if (giayDaTroi < _cooldownGiay) {
        return KetQuaKiemTraGioiHan(
          choPhep: false,
          lyDo: 'cooldown',
          conLaiGiay: _cooldownGiay - giayDaTroi,
        );
      }
    }

    // 2) Giới hạn theo phút (rolling window, không phải phút đồng hồ cố định)
    _lichSuGuiTrongPhut
        .removeWhere((t) => gio.difference(t) > const Duration(minutes: 1));
    if (_lichSuGuiTrongPhut.length >= _toiDaMoiPhut) {
      final laoNhat = _lichSuGuiTrongPhut.first;
      final conLai = 60 - gio.difference(laoNhat).inSeconds;
      return KetQuaKiemTraGioiHan(
        choPhep: false,
        lyDo: 'phut',
        conLaiGiay: conLai > 0 ? conLai : 1,
      );
    }

    // 3) Giới hạn theo ngày (đọc số đếm đã lưu, reset khi sang ngày mới nhờ
    //    key đã gắn theo ngày ở _khoaNgay)
    final prefs = await SharedPreferences.getInstance();
    final soLuongHomNay = prefs.getInt(_khoaNgay(maSV)) ?? 0;
    if (soLuongHomNay >= _toiDaMoiNgay) {
      return const KetQuaKiemTraGioiHan(choPhep: false, lyDo: 'ngay');
    }

    return const KetQuaKiemTraGioiHan(choPhep: true);
  }

  /// Gọi hàm này SAU khi đã thực sự gửi request đi (không gọi nếu bị chặn ở
  /// kiemTra()), để cập nhật bộ đếm.
  static Future<void> ghiNhanDaGui(String maSV) async {
    final gio = DateTime.now();
    _lanGuiGanNhat = gio;
    _lichSuGuiTrongPhut.add(gio);

    final prefs = await SharedPreferences.getInstance();
    final khoa = _khoaNgay(maSV);
    final soLuongHomNay = prefs.getInt(khoa) ?? 0;
    await prefs.setInt(khoa, soLuongHomNay + 1);
  }

  /// Thông điệp thân thiện hiển thị cho sinh viên tùy theo lý do bị chặn.
  static String thongDiepChan(KetQuaKiemTraGioiHan kq) {
    switch (kq.lyDo) {
      case 'cooldown':
        return 'Bạn gửi hơi nhanh, chờ ${kq.conLaiGiay}s rồi gửi tiếp nhé!';
      case 'phut':
        return 'Bạn đang hỏi khá dồn dập, chờ khoảng ${kq.conLaiGiay}s để hệ thống kịp xử lý nhé!';
      case 'ngay':
        return 'Bạn đã dùng hết lượt hỏi AI hôm nay. Quay lại vào ngày mai nhé!';
      default:
        return 'Vui lòng thử lại sau ít phút.';
    }
  }
}
