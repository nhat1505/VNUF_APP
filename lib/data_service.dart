import 'dart:convert';
import 'package:flutter/services.dart';
import 'tai_khoan_model.dart'; // Nhớ import file model vừa tạo ở Bước 1

class DataService {
  Future<List<TaiKhoan>> docDuLieuTaiKhoan() async {
    // 1. Mở file JSON từ thư mục assets
    final String response = await rootBundle.loadString('assets/data/HTTK JSON.json');
    
    // 2. Phân tích chuỗi văn bản thành định dạng Map
    final data = await json.decode(response);
    
    // 3. Trích xuất đúng phần danh sách tài khoản
    // (Dựa theo cấu trúc file JSON của cậu: danh_muc_tai_khoan -> danh_sach_tai_khoan)
    var danhSachLoaiTK = data['danh_muc_tai_khoan']['danh_sach_tai_khoan'] as List;
    
    List<TaiKhoan> tatCaTaiKhoan = [];
    
    // 4. Lọc và gom tất cả tài khoản vào một danh sách phẳng để dễ tìm kiếm
    for (var loaiTK in danhSachLoaiTK) {
      var dsTaiKhoan = loaiTK['tai_khoan'] as List;
      tatCaTaiKhoan.addAll(dsTaiKhoan.map((json) => TaiKhoan.fromJson(json)).toList());
    }
    
    return tatCaTaiKhoan;
  }
}