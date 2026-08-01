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
