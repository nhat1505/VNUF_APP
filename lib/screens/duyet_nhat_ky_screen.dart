import 'package:flutter/material.dart';
import '../core/mau_theo_so_thich.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../widgets/bong_bong_chat.dart';

class DuyetNhatKyScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const DuyetNhatKyScreen({super.key, this.onQuayLai});
  @override
  State<DuyetNhatKyScreen> createState() => _DuyetNhatKyScreenState();
}

class _DuyetNhatKyScreenState extends State<DuyetNhatKyScreen> {
  void _xuLyDuyet(Map<String, dynamic> item, bool laDuyet) {
    setState(() {
      item['trangThai'] = laDuyet ? 'Đã duyệt' : 'Yêu cầu sửa';
    });
    DataBaseGiaLap.luuVaoBoNho('nhat_ky');
    SyncService.themVaoHangDoi('UPDATE_TRANG_THAI', item);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(laDuyet ? 'Đã phê duyệt nhật ký!' : 'Đã gửi yêu cầu sửa lại!'),
        backgroundColor: laDuyet ? Colors.green : Colors.orange));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.nhatKyPhienBanNotifier,
      builder: (context, _, __) {
        final danhSachChoDuyet = DataBaseGiaLap.nhatKyChung;
        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Duyệt Nhật ký Thực tập',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
              actions: [
                IconButton(
                    tooltip: 'Tải lại nhật ký',
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    onPressed: () async {
                      await SyncService.dongBoLenMay();
                      await SyncService.keoDuLieuVeMay();
                    }),
              ]),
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
                      shadowColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? mauTheoSoThich.withValues(alpha: 0.2)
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
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: mauTheoSoThich)),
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
                                        borderRadius:
                                            BorderRadius.circular(20)),
                                    child: Text(item['trangThai'],
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: item['trangThai'] ==
                                                    'Chờ duyệt'
                                                ? Colors.orange.shade800
                                                : (item['trangThai'] ==
                                                        'Đã duyệt'
                                                    ? Colors.green.shade800
                                                    : Colors.red.shade800)))),
                              ],
                            ),
                            const Divider(),
                            Text('Ngày nộp: ${item['ngay']}',
                                style: TextStyle(
                                    fontSize: 13, color: Colors.grey)),
                            const SizedBox(height: 5),
                            Text('Nội dung: ${item['noiDung']}',
                                style: TextStyle(fontSize: 15)),
                            const SizedBox(height: 15),
                            if (!daXuLy)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton.icon(
                                      onPressed: () => _xuLyDuyet(item, false),
                                      icon: Icon(Icons.edit,
                                          color: Colors.orange, size: 18),
                                      label: const Text('Sửa lại',
                                          style:
                                              TextStyle(color: Colors.orange)),
                                      style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                              color: Colors.orange))),
                                  const SizedBox(width: 10),
                                  ElevatedButton.icon(
                                      onPressed: () => _xuLyDuyet(item, true),
                                      icon: Icon(Icons.check,
                                          color: Colors.white, size: 18),
                                      label: const Text('Phê duyệt',
                                          style:
                                              TextStyle(color: Colors.white)),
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
      },
    );
  }
}

// ==========================================
// 8. MÀN HÌNH QUẢN LÝ BIỂU MẪU (GIẢNG VIÊN)
// ==========================================
