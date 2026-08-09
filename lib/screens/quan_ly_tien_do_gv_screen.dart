import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

class QuanLyTienDoGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const QuanLyTienDoGVScreen({super.key, this.onQuayLai});

  @override
  State<QuanLyTienDoGVScreen> createState() => _QuanLyTienDoGVScreenState();
}

class _QuanLyTienDoGVScreenState extends State<QuanLyTienDoGVScreen> {
  final _tuanController = TextEditingController();
  final _viecController = TextEditingController();
  final _hanNopController = TextEditingController();

  @override
  void dispose() {
    _tuanController.dispose();
    _viecController.dispose();
    _hanNopController.dispose();
    super.dispose();
  }

  void _hienThiFormThemTienDo() {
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
                              color:
                                  Theme.of(context).brightness == Brightness.dark
                                      ? Theme.of(context)
                                          .scaffoldBackgroundColor
                                          .withValues(alpha: 0.55)
                                      : Theme.of(context)
                                          .scaffoldBackgroundColor
                                          .withValues(alpha: 0.72),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.2),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(30)),
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.1),
                                    blurRadius: 20,
                                    spreadRadius: 5)
                              ]),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                    child: Container(
                                        width: 50,
                                        height: 5,
                                        margin:
                                            const EdgeInsets.only(bottom: 25),
                                        decoration: BoxDecoration(
                                            color: Colors.grey
                                                .withValues(alpha: 0.3),
                                            borderRadius:
                                                BorderRadius.circular(10)))),
                                Row(children: [
                                  Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                          color: Colors.blueAccent
                                              .withValues(alpha: 0.1),
                                          shape: BoxShape.circle),
                                      child: const Icon(Icons.calendar_month,
                                          color: Colors.blueAccent, size: 24)),
                                  const SizedBox(width: 15),
                                  const Text('Đăng tiến độ mới',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5)),
                                ]),
                                const SizedBox(height: 25),
                                xayTruongNhapLieuHienDai(context,
                                    controller: _tuanController,
                                    label: 'Giai đoạn (VD: Tuần 1 - Tuần 2)',
                                    icon: Icons.view_week),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: _viecController,
                                    label: 'Công việc cần làm',
                                    icon: Icons.work_outline,
                                    maxLines: 2),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: _hanNopController,
                                    label: 'Hạn nộp (VD: 30/06/2026)',
                                    icon: Icons.event_available),
                                const SizedBox(height: 30),
                                Container(
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(15),
                                        gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFF0284C7),
                                              Color(0xFF38BDF8)
                                            ],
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
                                        onPressed: () {
                                          if (_tuanController.text.isNotEmpty &&
                                              _viecController.text.isNotEmpty &&
                                              _hanNopController
                                                  .text.isNotEmpty) {
                                            final dataMoi = {
                                              'id': taoIdDuyNhat('td'),
                                              'tuan':
                                                  _tuanController.text.trim(),
                                              'viec':
                                                  _viecController.text.trim(),
                                              'hanNop':
                                                  _hanNopController.text.trim()
                                            };
                                            setState(() => DataBaseGiaLap
                                                .tienDoThucTap
                                                .add(dataMoi));
                                            DataBaseGiaLap.luuVaoBoNho(
                                                'tien_do');
                                            SyncService.themVaoHangDoi(
                                                'INSERT_TIEN_DO', dataMoi);

                                            _tuanController.clear();
                                            _viecController.clear();
                                            _hanNopController.clear();
                                            Navigator.pop(context);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Đã thêm tiến độ thành công!')));
                                          }
                                        },
                                        style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.transparent,
                                            shadowColor: Colors.transparent,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 18),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(15))),
                                        child: const Text('Thêm tiến độ',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16))))
                              ]))),
                )));
  }

  Future<bool?> _xacNhanXoa(BuildContext context) {
    return showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Xác nhận xóa',
                    style: TextStyle(color: Colors.red)),
                content: const Text(
                    'Xóa lịch trình này khỏi Tiến độ chung của sinh viên?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Hủy',
                          style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style:
                          ElevatedButton.styleFrom(backgroundColor: Colors.red),
                      child: const Text('Xóa',
                          style: TextStyle(color: Colors.white)))
                ]));
  }

  void _thucHienXoa(Map<String, dynamic> td) {
    setState(() => DataBaseGiaLap.tienDoThucTap.remove(td));
    DataBaseGiaLap.luuVaoBoNho('tien_do');
    if (td['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_TIEN_DO', td);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa khỏi lịch trình!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            leading: widget.onQuayLai != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: widget.onQuayLai)
                : null,
            title: const Text('Quản lý Tiến độ',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.tienDoThucTap.isEmpty
            ? const Center(child: Text('Chưa có lịch trình nào. Hãy thêm nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.tienDoThucTap.length,
                itemBuilder: (context, index) {
                  final td = DataBaseGiaLap.tienDoThucTap[index];
                  return Dismissible(
                      key: Key(td.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async =>
                          await _xacNhanXoa(context),
                      onDismissed: (direction) => _thucHienXoa(td),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(td['tuan'] ?? '',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.blue)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(td['viec'] ?? '',
                                        style: const TextStyle(fontSize: 14)),
                                    const SizedBox(height: 8),
                                    Text(td['hanNop'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.red,
                                            fontStyle: FontStyle.italic,
                                            fontWeight: FontWeight.bold))
                                  ]))));
                }),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemTienDo,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 11. MÀN HÌNH XEM BIỂU MẪU (SINH VIÊN)
// ==========================================
