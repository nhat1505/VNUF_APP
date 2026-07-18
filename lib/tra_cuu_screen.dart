import 'package:flutter/material.dart';
import 'tai_khoan_model.dart';
import 'data_service.dart';

class TraCuuScreen extends StatefulWidget {
  const TraCuuScreen({super.key});

  @override
  State<TraCuuScreen> createState() => _TraCuuScreenState();
}

class _TraCuuScreenState extends State<TraCuuScreen> {
  final DataService _dataService = DataService();
  late Future<List<TaiKhoan>> _danhSachTaiKhoan;

  @override
  void initState() {
    super.initState();
    _danhSachTaiKhoan = _dataService.docDuLieuTaiKhoan();
  }

  // Khối logic cốt lõi: Hàm đệ quy vẽ cây tài khoản nhiều cấp
  Widget _veGiaoDienTaiKhoan(TaiKhoan tk) {
    // Trường hợp 1: Nếu KHÔNG CÓ tài khoản con (Tài khoản chi tiết nhất)
    if (tk.chiTiet == null || tk.chiTiet!.isEmpty) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 0),
        leading: const Icon(Icons.arrow_right, color: Colors.green),
        title: Text(
          tk.soHieu,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Text(tk.ten),
      );
    }

    // Trường hợp 2: Nếu CÓ tài khoản con -> Dùng ExpansionTile để tạo thư mục xổ xuống
    return ExpansionTile(
      leading: const Icon(Icons.folder_open, color: Colors.orange),
      title: Text(
        tk.soHieu,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
      subtitle: Text(tk.ten),
      // Thụt lề vào 20 pixel để dễ phân biệt cấp cha - cấp con
      childrenPadding: const EdgeInsets.only(left: 20.0), 
      
      // Gọi lại chính hàm này để tiếp tục dò tìm và vẽ các tài khoản cấp nhỏ hơn
      children: tk.chiTiet!.map((tkCon) => _veGiaoDienTaiKhoan(tkCon)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Hệ thống Tài khoản',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.green, // Giữ tone màu chủ đạo
        iconTheme: const IconThemeData(color: Colors.white), // Nút back màu trắng
      ),
      body: FutureBuilder<List<TaiKhoan>>(
        future: _danhSachTaiKhoan,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Lỗi tải dữ liệu: ${snapshot.error}'));
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text('Không có dữ liệu'));
          }

          final data = snapshot.data!;
          return ListView.builder(
            itemCount: data.length,
            itemBuilder: (context, index) {
              final tk = data[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                child: _veGiaoDienTaiKhoan(tk), // Gọi hàm đệ quy vào đây
              );
            },
          );
        },
      ),
    );
  }
}