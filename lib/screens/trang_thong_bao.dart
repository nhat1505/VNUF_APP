import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';

class TrangThongBao extends StatefulWidget {
  final bool choSinhVien;
  const TrangThongBao({super.key, required this.choSinhVien});

  @override
  State<TrangThongBao> createState() => _TrangThongBaoState();
}

class _TrangThongBaoState extends State<TrangThongBao> {
  IconData _iconTheoLoai(String loai) {
    switch (loai) {
      case 'he_thong':
        return Icons.campaign_rounded;
      case 'duyet':
        return Icons.check_circle_rounded;
      case 'yeu_cau_sua':
        return Icons.edit_note_rounded;
      case 'nop_moi':
        return Icons.inbox_rounded;
      case 'noi_dung_moi':
        return Icons.new_releases_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _mauTheoLoai(String loai) {
    switch (loai) {
      case 'he_thong':
        return Colors.purple;
      case 'duyet':
        return Colors.green;
      case 'yeu_cau_sua':
        return Colors.orange;
      case 'nop_moi':
        return const Color(0xFF0284C7);
      case 'noi_dung_moi':
        return Colors.teal;
      default:
        return Colors.blueGrey;
    }
  }

  String _thoiGianTruocDay(String? isoString) {
    if (isoString == null) return '';
    final t = DateTime.tryParse(isoString);
    if (t == null) return '';
    final chenhLech = DateTime.now().difference(t);
    if (chenhLech.inMinutes < 1) return 'Vừa xong';
    if (chenhLech.inMinutes < 60) return '${chenhLech.inMinutes} phút trước';
    if (chenhLech.inHours < 24) return '${chenhLech.inHours} giờ trước';
    if (chenhLech.inDays < 30) return '${chenhLech.inDays} ngày trước';
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';
  }

  void _danhDauDaDoc(Map<String, dynamic> thongBao) {
    if (thongBao['daDoc'] == true) return;
    setState(() => thongBao['daDoc'] = true);
    DataBaseGiaLap.luuVaoBoNho(
        widget.choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    if (widget.choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }

  void _danhDauTatCaDaDoc(List<Map<String, dynamic>> danhSach) {
    setState(() {
      for (final tb in danhSach) {
        tb['daDoc'] = true;
      }
    });
    DataBaseGiaLap.luuVaoBoNho(
        widget.choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    if (widget.choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifier = widget.choSinhVien
        ? TrangThaiUngDung.thongBaoSVPhienBanNotifier
        : TrangThaiUngDung.thongBaoGVPhienBanNotifier;
    return ValueListenableBuilder<int>(
      valueListenable: notifier,
      builder: (context, _, __) {
        final danhSach = widget.choSinhVien
            ? DataBaseGiaLap.thongBaoSV
            : DataBaseGiaLap.thongBaoGV;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Thông báo',
                style: TextStyle(color: Colors.white, fontSize: 16)),
            actions: [
              if (danhSach.any((e) => e['daDoc'] != true))
                TextButton(
                  onPressed: () => _danhDauTatCaDaDoc(danhSach),
                  child: const Text('Đọc tất cả',
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                ),
            ],
          ),
          body: danhSach.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_off_outlined,
                          size: 56, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text('Chưa có thông báo nào.',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: danhSach.length,
                  itemBuilder: (context, index) {
                    final tb = danhSach[index];
                    final bool daDoc = tb['daDoc'] == true;
                    final Color mau = _mauTheoLoai(tb['loai'] ?? '');
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _danhDauDaDoc(tb),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: daDoc
                              ? Theme.of(context).cardColor
                              : mau.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: daDoc
                                  ? Colors.grey.withValues(alpha: 0.2)
                                  : mau.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                  color: mau.withValues(alpha: 0.15),
                                  shape: BoxShape.circle),
                              child: Icon(_iconTheoLoai(tb['loai'] ?? ''),
                                  color: mau, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tb['tieuDe'] ?? '',
                                      style: TextStyle(
                                          fontWeight: daDoc
                                              ? FontWeight.w600
                                              : FontWeight.bold,
                                          fontSize: 14.5)),
                                  const SizedBox(height: 4),
                                  Text(tb['noiDung'] ?? '',
                                      style: const TextStyle(
                                          fontSize: 13, color: Colors.grey)),
                                  const SizedBox(height: 6),
                                  Text(_thoiGianTruocDay(tb['thoiGian']),
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade500)),
                                ],
                              ),
                            ),
                            if (!daDoc)
                              Container(
                                margin: const EdgeInsets.only(left: 6, top: 4),
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                    color: mau, shape: BoxShape.circle),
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
// 2. DASHBOARD SINH VIÊN (CHUẨN FINTECH & HIGH-TECH)
// ==========================================
