import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import 'bai_tap_dinh_khoan_sv_screen.dart';
import 'bieu_mau_chung_tu_sv_screen.dart';
import 'cam_nang_thuc_tap_screen.dart';
import 'lich_nop_bao_cao_screen.dart';
import 'nhat_ky_thuc_tap_screen.dart';
import 'duyet_nhat_ky_screen.dart';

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
        return Theme.of(context).colorScheme.primary;
      case 'duyet':
        return Colors.green;
      case 'yeu_cau_sua':
        return Colors.orange;
      case 'nop_moi':
        return Theme.of(context).colorScheme.primary;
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

  // Ấn vào 1 thông báo -> ngoài đánh dấu đã đọc, điều hướng thẳng tới màn
  // hình liên quan (VD: thông báo "Bài tập mới" -> mở luôn màn Bài tập) dựa
  // theo trường 'dich' được gắn sẵn lúc tạo thông báo. Thông báo không có
  // 'dich' (VD: cập nhật hệ thống) thì chỉ đánh dấu đã đọc như cũ.
  void _dieuHuongTheoThongBao(BuildContext context, Map<String, dynamic> tb) {
    final String? dich = tb['dich'] as String?;
    if (dich == null || dich.isEmpty) return;

    Widget? manHinhDich;
    switch (dich) {
      case 'bai_tap':
        manHinhDich = const BaiTapDinhKhoanSVScreen();
        break;
      case 'bieu_mau':
        manHinhDich = const BieuMauChungTuSVScreen();
        break;
      case 'cam_nang':
        manHinhDich = const CamNangThucTapScreen();
        break;
      case 'tien_do':
        manHinhDich = const LichNopBaoCaoScreen();
        break;
      case 'nhat_ky_thuc_tap':
        manHinhDich = const NhatKyThucTapScreen();
        break;
      case 'duyet_nhat_ky':
        manHinhDich = const DuyetNhatKyScreen();
        break;
    }
    if (manHinhDich != null) {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => manHinhDich!));
    }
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
                      onTap: () {
                        _danhDauDaDoc(tb);
                        _dieuHuongTheoThongBao(context, tb);
                      },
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
