class TaiKhoan {
  final String soHieu;
  final String ten;
  final List<TaiKhoan>? chiTiet; // Dùng để chứa các tài khoản cấp 2, cấp 3

  TaiKhoan({
    required this.soHieu,
    required this.ten,
    this.chiTiet,
  });

  // Hàm "dịch" từ JSON sang Dart
  factory TaiKhoan.fromJson(Map<String, dynamic> json) {
    var listChiTiet = json['chi_tiet'] as List?;
    return TaiKhoan(
      soHieu: json['so_hieu'] ?? '',
      ten: json['ten'] ?? '',
      chiTiet: listChiTiet?.map((i) => TaiKhoan.fromJson(i)).toList(),
    );
  }
}