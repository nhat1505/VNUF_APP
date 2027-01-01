import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../widgets/bong_bong_chat.dart';

class CamNangThucTapScreen extends StatelessWidget {
  const CamNangThucTapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.camNangPhienBanNotifier,
      builder: (context, _, __) {
        final camNang = DataBaseGiaLap.camNangThucTap;
        return Scaffold(
            appBar: AppBar(
                title: const Text('Cẩm nang thực tập',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: camNang.isEmpty
                ? const Center(
                    child: Text('Chưa có cẩm nang nào từ Giảng viên.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: camNang.length,
                    itemBuilder: (context, index) {
                      return Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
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
                                        child: Text(
                                            camNang[index]['tieuDe'] ?? '',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: Colors.blueAccent))),
                                  ]),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(16.0)
                                        .copyWith(top: 0),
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
      },
    );
  }
}

// ==========================================
// 15. MÀN HÌNH LỊCH TRÌNH VÀ TIẾN ĐỘ THỰC TẬP
// ==========================================
