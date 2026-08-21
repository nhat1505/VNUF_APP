import 'database_gia_lap.dart';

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

// Phân loại hệ thống tài khoản đang được hỗ trợ trong app.
enum ThongTuTaiKhoan { tt99, tt24, tt133 }

class DataService {
  // [thongTu] mặc định TT99 để không phá vỡ những chỗ gọi hàm cũ chưa truyền
  // tham số. Khi cần HTTK theo Thông tư 24, gọi với ThongTuTaiKhoan.tt24.
  // Khi cần HTTK theo Thông tư 133 (DN nhỏ và vừa), gọi với
  // ThongTuTaiKhoan.tt133.
  static Future<List<LoaiTaiKhoan>> layDuLieuHeThongTaiKhoan(
      [ThongTuTaiKhoan thongTu = ThongTuTaiKhoan.tt99]) async {
    final nguonDuLieu = switch (thongTu) {
      ThongTuTaiKhoan.tt24 => DataBaseGiaLap.heThongTaiKhoanTT24,
      ThongTuTaiKhoan.tt133 => DataBaseGiaLap.heThongTaiKhoanTT133,
      ThongTuTaiKhoan.tt99 => DataBaseGiaLap.heThongTaiKhoan,
    };
    return nguonDuLieu
        .map((loai) => LoaiTaiKhoan.fromJson(Map<String, dynamic>.from(loai)))
        .toList();
  }
}

// ==========================================
// 4. MÀN HÌNH HỆ THỐNG TÀI KHOẢN
// ==========================================
