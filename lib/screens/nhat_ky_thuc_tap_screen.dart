import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

class NhatKyThucTapScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const NhatKyThucTapScreen({super.key, this.onQuayLai});
  @override
  State<NhatKyThucTapScreen> createState() => _NhatKyThucTapScreenState();
}

class _NhatKyThucTapScreenState extends State<NhatKyThucTapScreen> {
  final _ngayController = TextEditingController();
  final _noiDungController = TextEditingController();
  final _chungTuController = TextEditingController();
  String _maSV = '';
  String _tenSV = '';

  @override
  void initState() {
    super.initState();
    _taiThongTinCaNhan();
    final now = DateTime.now();
    _ngayController.text =
        "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";
  }

  @override
  void dispose() {
    _ngayController.dispose();
    _noiDungController.dispose();
    _chungTuController.dispose();
    super.dispose();
  }

  Future<void> _taiThongTinCaNhan() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _maSV = prefs.getString('ma_sv_dang_nhap') ?? 'Khách';
      _tenSV = prefs.getString('ten_sv_dang_nhap') ?? 'Sinh viên';
    });
  }

  void _themNhatKy() {
    final ngay = _ngayController.text.trim();
    final noiDung = _noiDungController.text.trim();
    final chungTu = _chungTuController.text.trim();

    if (ngay.isEmpty || noiDung.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vui lòng nhập Ngày và Nội dung!')));
      return;
    }

    final dataMoi = {
      'id': taoIdDuyNhat('nk'),
      'maSV': _maSV,
      'tenSV': _tenSV,
      'ngay': ngay,
      'noiDung': noiDung,
      'chungTu': chungTu.isEmpty ? 'Không có' : chungTu,
      'trangThai': 'Chờ duyệt',
      'thoi_gian_tao': DateTime.now().toIso8601String()
    };

    setState(() {
      DataBaseGiaLap.nhatKyChung.insert(0, dataMoi);
      _noiDungController.clear();
      _chungTuController.clear();
    });

    DataBaseGiaLap.luuVaoBoNho('nhat_ky');
    SyncService.themVaoHangDoi('INSERT_NHAT_KY', dataMoi);

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Đã nộp nhật ký cho Giảng viên!'),
        backgroundColor: Colors.green));
  }

  Future<void> _suaNhatKy(Map<String, dynamic> item) async {
    final phienBan = item['updated_at']?.toString();
    if (phienBan == null || phienBan.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hãy tải lại nhật ký trước khi sửa.')));
      return;
    }
    final ngay = TextEditingController(text: item['ngay']?.toString() ?? '');
    final noiDung =
        TextEditingController(text: item['noiDung']?.toString() ?? '');
    final chungTu = TextEditingController(
        text: item['chungTu'] == 'Không có'
            ? ''
            : item['chungTu']?.toString() ?? '');
    final banSua = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sửa và nộp lại nhật ký'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: ngay,
                decoration: const InputDecoration(labelText: 'Ngày thực tập')),
            TextField(
                controller: noiDung,
                maxLines: 4,
                decoration:
                    const InputDecoration(labelText: 'Nội dung chi tiết')),
            TextField(
                controller: chungTu,
                decoration:
                    const InputDecoration(labelText: 'Chứng từ (nếu có)')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (ngay.text.trim().isEmpty || noiDung.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                    content: Text('Vui lòng nhập ngày và nội dung.')));
                return;
              }
              Navigator.pop(ctx, {
                'ngay': ngay.text.trim(),
                'noiDung': noiDung.text.trim(),
                'chungTu': chungTu.text.trim().isEmpty
                    ? 'Không có'
                    : chungTu.text.trim(),
              });
            },
            child: const Text('Nộp lại'),
          ),
        ],
      ),
    );
    ngay.dispose();
    noiDung.dispose();
    chungTu.dispose();
    if (banSua == null || !mounted) return;
    final dataHangDoi = {
      'id': item['id'],
      'maSV': item['maSV'],
      'updated_at': phienBan,
      ...banSua,
    };
    setState(() {
      item.addAll(banSua);
      item['trangThai'] = 'Chờ duyệt';
    });
    await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
    SyncService.themVaoHangDoi('UPDATE_NHAT_KY', dataHangDoi);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã lưu bản sửa. Sẽ nộp khi có mạng.')));
    }
  }

  void _hienFormThemNhatKy() {
    Future<void> chonNgay() async {
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2030),
      );
      if (picked != null && mounted) {
        _ngayController.text =
            "${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}";
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ValueListenableBuilder<double>(
        valueListenable: TrangThaiUngDung.glassBlurNotifier,
        builder: (context, doMoKinh, _) => BackdropFilter(
          filter: ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context)
                        .scaffoldBackgroundColor
                        .withValues(alpha: 0.55)
                    : Theme.of(context)
                        .scaffoldBackgroundColor
                        .withValues(alpha: 0.72),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35), width: 1.2),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(30)),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 20,
                      spreadRadius: 5)
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                        width: 50,
                        height: 5,
                        margin: const EdgeInsets.only(bottom: 25),
                        decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(10))),
                  ),
                  Row(
                    children: [
                      Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.1),
                              shape: BoxShape.circle),
                          child: const Icon(Icons.edit_document,
                              color: Colors.blueAccent, size: 24)),
                      const SizedBox(width: 15),
                      const Text('Ghi chép công việc',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5)),
                    ],
                  ),
                  const SizedBox(height: 25),
                  xayTruongNhapLieuHienDai(context,
                      controller: _ngayController,
                      label: 'Ngày thực tập',
                      icon: Icons.calendar_month_rounded,
                      readOnly: true,
                      onTap: chonNgay),
                  const SizedBox(height: 16),
                  xayTruongNhapLieuHienDai(context,
                      controller: _noiDungController,
                      label: 'Nội dung chi tiết',
                      icon: Icons.notes_rounded,
                      maxLines: 3),
                  const SizedBox(height: 16),
                  xayTruongNhapLieuHienDai(context,
                      controller: _chungTuController,
                      label: 'Đính kèm chứng từ (Nếu có)',
                      icon: Icons.attachment_rounded),
                  const SizedBox(height: 30),
                  Container(
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: const LinearGradient(
                            colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight),
                        boxShadow: [
                          BoxShadow(
                              color: const Color(0xFF0284C7)
                                  .withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 5))
                        ]),
                    child: ElevatedButton(
                      onPressed: _themNhatKy,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15))),
                      child: const Text('Xác nhận nộp',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.nhatKyPhienBanNotifier,
      builder: (context, _, __) {
        final nhatKyCuaToi = DataBaseGiaLap.nhatKyChung
            .where((nk) => nk['maSV'] == _maSV)
            .toList()
          ..sort((a, b) => (a['thoi_gian_tao'] ?? '')
              .toString()
              .compareTo((b['thoi_gian_tao'] ?? '').toString()));

        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Nhật ký thực tập',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
              actions: [
                IconButton(
                    tooltip: 'Tải lại nhật ký',
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    onPressed: () async {
                      await SyncService.dongBoLenMay();
                      await SyncService.keoDuLieuVeMay();
                    }),
              ]),
          body: nhatKyCuaToi.isEmpty
              ? const Center(
                  child: Text('Chưa có nhật ký nào được ghi nhận.',
                      style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: nhatKyCuaToi.length,
                  itemBuilder: (context, index) {
                    final item = nhatKyCuaToi[index];
                    Color borderColor, bgColor, textColor;
                    String iconBadge;

                    if (item['trangThai'] == 'Đã duyệt') {
                      borderColor = const Color(0xFFA5D6A7);
                      bgColor = const Color(0xFFE8F5E9);
                      textColor = const Color(0xFF2E7D32);
                      iconBadge = '✅';
                    } else if (item['trangThai'] == 'Yêu cầu sửa') {
                      borderColor = const Color(0xFFEF9A9A);
                      bgColor = const Color(0xFFFFEBEE);
                      textColor = const Color(0xFFC62828);
                      iconBadge = '✏️';
                    } else {
                      borderColor = const Color(0xFFFFE082);
                      bgColor = const Color(0xFFFFF8E1);
                      textColor = const Color(0xFFF57F17);
                      iconBadge = '⏳';
                    }

                    return Dismissible(
                      key: Key(item.hashCode.toString() + index.toString()),
                      direction: item['trangThai'] == 'Đã duyệt'
                          ? DismissDirection.none
                          : DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                              color: Colors.red.shade400,
                              borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async {
                        return await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Xác nhận xóa',
                                style: TextStyle(color: Colors.red)),
                            content: const Text(
                                'Bạn có chắc chắn muốn xóa dòng nhật ký này không?'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Hủy',
                                      style: TextStyle(color: Colors.grey))),
                              ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red),
                                  child: const Text('Xóa',
                                      style: TextStyle(color: Colors.white)))
                            ],
                          ),
                        );
                      },
                      onDismissed: (direction) {
                        final itemBiXoa = Map<String, dynamic>.from(item);
                        setState(() => DataBaseGiaLap.nhatKyChung.remove(item));
                        DataBaseGiaLap.luuVaoBoNho('nhat_ky');
                        SyncService.themVaoHangDoi('DELETE_NHAT_KY', itemBiXoa);
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Đã xóa nhật ký thành công!')));
                      },
                      child: Card(
                        elevation: 3,
                        shadowColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                                : Colors.black26,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: Container(
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border(
                                  left: BorderSide(
                                      color: borderColor, width: 5))),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Text(item['ngay'],
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: Theme.of(context)
                                                    .textTheme
                                                    .bodyLarge
                                                    ?.color)),
                                      ],
                                    ),
                                    Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                            color: bgColor,
                                            borderRadius:
                                                BorderRadius.circular(20)),
                                        child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(iconBadge,
                                                  style: const TextStyle(
                                                      fontSize: 10)),
                                              const SizedBox(width: 4),
                                              Text(item['trangThai'],
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: textColor))
                                            ])),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(item['noiDung'],
                                    style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.color,
                                        height: 1.4)),
                                if (item['chungTu'] != 'Không có') ...[
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    const Icon(Icons.attachment,
                                        size: 14, color: Colors.grey),
                                    const SizedBox(width: 4),
                                    Text(item['chungTu'],
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey,
                                            fontStyle: FontStyle.italic))
                                  ])
                                ],
                                if (item['trangThai'] == 'Yêu cầu sửa') ...[
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: () => _suaNhatKy(item),
                                      icon: const Icon(Icons.edit_outlined),
                                      label: const Text('Sửa và nộp lại'),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton.extended(
                onPressed: _hienFormThemNhatKy,
                backgroundColor: Theme.of(context).colorScheme.primary,
                elevation: 4,
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text('Thêm nhật ký',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold))),
            coThanhDieuHuongDuoi: widget.onQuayLai != null,
          ),
        );
      },
    );
  }
}

// ==========================================
// 7. MÀN HÌNH DUYỆT NHẬT KÝ (GIẢNG VIÊN)
// ==========================================
