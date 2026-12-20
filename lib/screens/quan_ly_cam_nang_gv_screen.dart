import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/mau_theo_so_thich.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

class QuanLyCamNangGVScreen extends StatefulWidget {
  const QuanLyCamNangGVScreen({super.key});
  @override
  State<QuanLyCamNangGVScreen> createState() => _QuanLyCamNangGVScreenState();
}

class _QuanLyCamNangGVScreenState extends State<QuanLyCamNangGVScreen> {
  final _tieuDeController = TextEditingController();
  final _noiDungController = TextEditingController();

  @override
  void dispose() {
    _tieuDeController.dispose();
    _noiDungController.dispose();
    super.dispose();
  }

  void _hienThiFormThemCamNang() {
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
                              ? Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.55)
                              : Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.72),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35), width: 1.2),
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
                                    margin: const EdgeInsets.only(bottom: 25),
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.grey.withValues(alpha: 0.3),
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            Row(children: [
                              Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: mauTheoSoThich
                                          .withValues(alpha: 0.1),
                                      shape: BoxShape.circle),
                                  child: Icon(Icons.lightbulb_outline,
                                      color: mauTheoSoThich, size: 24)),
                              const SizedBox(width: 15),
                              const Text('Đăng kinh nghiệm mới',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5)),
                            ]),
                            const SizedBox(height: 25),
                            xayTruongNhapLieuHienDai(context,
                                controller: _tieuDeController,
                                label: 'Tiêu đề ngắn gọn',
                                icon: Icons.title),
                            const SizedBox(height: 16),
                            xayTruongNhapLieuHienDai(context,
                                controller: _noiDungController,
                                label: 'Chi tiết lời khuyên / Yêu cầu',
                                icon: Icons.description,
                                maxLines: 4),
                            const SizedBox(height: 30),
                            Container(
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(15),
                                    gradient: LinearGradient(
                                        colors: [
                                          mauTheoSoThich,
                                          mauTheoSoThich.withValues(alpha: 0.65)
                                        ],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight),
                                    boxShadow: [
                                      BoxShadow(
                                          color: mauTheoSoThich
                                              .withValues(alpha: 0.3),
                                          blurRadius: 10,
                                          offset: const Offset(0, 5))
                                    ]),
                                child: ElevatedButton(
                                    onPressed: () {
                                      if (_tieuDeController.text.isNotEmpty &&
                                          _noiDungController.text.isNotEmpty) {
                                        final dataMoi = {
                                          'id': taoIdDuyNhat('cn'),
                                          'tieuDe':
                                              _tieuDeController.text.trim(),
                                          'noiDung':
                                              _noiDungController.text.trim()
                                        };
                                        setState(() => DataBaseGiaLap
                                            .camNangThucTap
                                            .insert(0, dataMoi));
                                        DataBaseGiaLap.luuVaoBoNho('cam_nang');
                                        SyncService.themVaoHangDoi(
                                            'INSERT_CAM_NANG', dataMoi);

                                        _tieuDeController.clear();
                                        _noiDungController.clear();
                                        Navigator.pop(context);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'Đã cập nhật Cẩm nang!')));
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
                                    child: const Text('Đăng lên Cẩm nang',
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
                    'Xóa quy tắc này khỏi cẩm nang chung của sinh viên?'),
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

  void _thucHienXoa(Map<String, dynamic> cn) {
    setState(() => DataBaseGiaLap.camNangThucTap.remove(cn));
    DataBaseGiaLap.luuVaoBoNho('cam_nang');
    if (cn['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_CAM_NANG', cn);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa khỏi cẩm nang!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            title: const Text('Quản lý Cẩm nang',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.camNangThucTap.isEmpty
            ? const Center(child: Text('Chưa có cẩm nang nào. Hãy thêm nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.camNangThucTap.length,
                itemBuilder: (context, index) {
                  final cn = DataBaseGiaLap.camNangThucTap[index];
                  return Dismissible(
                      key: Key(cn.hashCode.toString() + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 15),
                          decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(10)),
                          child: Icon(Icons.delete_sweep,
                              color: Colors.white, size: 30)),
                      confirmDismiss: (direction) async =>
                          await _xacNhanXoa(context),
                      onDismissed: (direction) => _thucHienXoa(cn),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? mauTheoSoThich.withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: ExpansionTile(
                              leading: CircleAvatar(
                                  backgroundColor: mauTheoSoThich.withValues(alpha: 0.12),
                                  child: Icon(Icons.lightbulb,
                                      color: mauTheoSoThich)),
                              title: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    sttBadge(index + 1),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(cn['tieuDe'] ?? '',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                                color: mauTheoSoThich))),
                                  ]),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(16.0)
                                        .copyWith(top: 0),
                                    child: Text(cn['noiDung'] ?? '',
                                        style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.color,
                                            height: 1.5)))
                              ])));
                }),
        floatingActionButton: FloatingActionButton(
            onPressed: _hienThiFormThemCamNang,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 10.B MÀN HÌNH QUẢN LÝ TIẾN ĐỘ THỰC TẬP (GIẢNG VIÊN)
// ==========================================
