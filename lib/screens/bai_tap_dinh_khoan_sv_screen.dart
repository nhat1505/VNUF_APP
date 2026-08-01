import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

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
