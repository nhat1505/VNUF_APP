import 'dart:io';
import 'package:flutter/material.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';
import '../core/bo_xu_ly_link.dart';

class QuanLyBieuMauGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const QuanLyBieuMauGVScreen({super.key, this.onQuayLai});
  @override
  State<QuanLyBieuMauGVScreen> createState() => _QuanLyBieuMauGVScreenState();
}

class _QuanLyBieuMauGVScreenState extends State<QuanLyBieuMauGVScreen> {
  final _tenController = TextEditingController();
  final _moTaController = TextEditingController();
  final _linkWordController = TextEditingController();

  @override
  void dispose() {
    _tenController.dispose();
    _moTaController.dispose();
    _linkWordController.dispose();
    super.dispose();
  }

  void _hienThiFormThemBieuMau() {
    String? hinhAnhLocalPath;
    bool dangTaiAnhLen = false;
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) =>
            StatefulBuilder(builder: (context, setModalState) {
              Future<void> chonAnhVaLuuLocal() async {
                final duongDanAnh = await chonVaLuuAnhLocal('bieu_mau');
                if (duongDanAnh != null) {
                  setModalState(() => hinhAnhLocalPath = duongDanAnh);
                }
              }

              return Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).viewInsets.bottom),
                  child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(20))),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Tải lên Biểu mẫu mới',
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blueAccent)),
                            const SizedBox(height: 15),
                            TextField(
                                controller: _tenController,
                                decoration: const InputDecoration(
                                    labelText: 'Tên biểu mẫu',
                                    border: OutlineInputBorder())),
                            const SizedBox(height: 12),
                            TextField(
                                controller: _moTaController,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                    labelText: 'Mô tả chi tiết',
                                    border: OutlineInputBorder())),
                            const SizedBox(height: 12),
                            TextField(
                                controller: _linkWordController,
                                decoration: InputDecoration(
                                    labelText:
                                        'Dán Link file Word/PDF (Google Drive...)',
                                    prefixIcon: const Icon(Icons.link,
                                        color: Colors.blue),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)))),
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: chonAnhVaLuuLocal,
                              child: Container(
                                  height: 100,
                                  decoration: BoxDecoration(
                                      color: Colors.grey.withValues(alpha: 0.1),
                                      border: Border.all(
                                          color: Colors.grey.shade300),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: hinhAnhLocalPath != null
                                      ? ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Image.file(
                                              File(hinhAnhLocalPath!),
                                              fit: BoxFit.cover,
                                              width: double.infinity))
                                      : const Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                              Icon(Icons.add_photo_alternate,
                                                  color: Colors.grey, size: 30),
                                              SizedBox(height: 5),
                                              Text(
                                                  'Nhấn để đính kèm Ảnh (Tùy chọn)',
                                                  style: TextStyle(
                                                      color: Colors.grey))
                                            ])),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton(
                                onPressed: dangTaiAnhLen
                                    ? null
                                    : () async {
                                        if (_tenController.text.isNotEmpty) {
                                          String duongDanAnhCuoi =
                                              hinhAnhLocalPath ?? '';

                                          if (hinhAnhLocalPath != null &&
                                              hinhAnhLocalPath!.isNotEmpty) {
                                            setModalState(
                                                () => dangTaiAnhLen = true);
                                            final urlAnh =
                                                await taiAnhLenSupabaseStorage(
                                                    hinhAnhLocalPath!,
                                                    'bieu_mau');
                                            if (urlAnh != null) {
                                              duongDanAnhCuoi = urlAnh;
                                            }
                                            setModalState(
                                                () => dangTaiAnhLen = false);
                                          }

                                          final dataMoi = {
                                            'id': taoIdDuyNhat('bm'),
                                            'tenBieuMau':
                                                _tenController.text.trim(),
                                            'moTa': _moTaController.text.trim(),
                                            'ngayCapNhat':
                                                '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                                            'linkWord':
                                                _linkWordController.text.trim(),
                                            'hinhAnhLocalPath': duongDanAnhCuoi
                                          };
                                          setState(() => DataBaseGiaLap
                                              .bieuMauChungTu
                                              .insert(0, dataMoi));
                                          DataBaseGiaLap.luuVaoBoNho(
                                              'bieu_mau');
                                          SyncService.themVaoHangDoi(
                                              'INSERT_BIEU_MAU', dataMoi);

                                          _tenController.clear();
                                          _moTaController.clear();
                                          _linkWordController.clear();
                                          if (!context.mounted) return;
                                          Navigator.pop(context);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(const SnackBar(
                                                  content: Text(
                                                      'Đã cập nhật biểu mẫu!'),
                                                  backgroundColor:
                                                      Colors.green));
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        Theme.of(context).colorScheme.primary,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15)),
                                child: dangTaiAnhLen
                                    ? const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white)),
                                          SizedBox(width: 10),
                                          Text('Đang tải ảnh lên...',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16)),
                                        ],
                                      )
                                    : const Text('Cập nhật lên hệ thống',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)))
                          ])));
            }));
  }

  void _thucHienXoa(Map<String, dynamic> bm) async {
    final duongDanAnh = bm['hinhAnhLocalPath']?.toString();
    if (duongDanAnh != null && duongDanAnh.isNotEmpty) {
      if (duongDanAnh.startsWith('http://') ||
          duongDanAnh.startsWith('https://')) {
        await xoaAnhTrenSupabaseStorage(duongDanAnh);
      } else {
        try {
          final anhCu = File(duongDanAnh);
          if (await anhCu.exists()) await anhCu.delete();
        } catch (e) {
          debugPrint('Không thể xoá ảnh biểu mẫu cũ: $e');
        }
      }
    }
    setState(() => DataBaseGiaLap.bieuMauChungTu.remove(bm));
    DataBaseGiaLap.luuVaoBoNho('bieu_mau');
    if (bm['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_BIEU_MAU', bm);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa biểu mẫu!')));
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
            title: const Text('Quản lý Biểu mẫu',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: DataBaseGiaLap.bieuMauChungTu.isEmpty
            ? const Center(
                child: Text('Chưa có biểu mẫu nào. Bấm + để cập nhật nhé!'))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: DataBaseGiaLap.bieuMauChungTu.length,
                itemBuilder: (context, index) {
                  final bm = DataBaseGiaLap.bieuMauChungTu[index];
                  final bool coLink = bm['linkWord'] != null &&
                      bm['linkWord'].toString().isNotEmpty;
                  final bool coAnh = bm['hinhAnhLocalPath'] != null &&
                      bm['hinhAnhLocalPath'].toString().isNotEmpty;

                  return Dismissible(
                      key: Key(bm.hashCode.toString() + index.toString()),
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
                      onDismissed: (direction) => _thucHienXoa(bm),
                      child: Card(
                          color: Theme.of(context).cardColor,
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          margin: const EdgeInsets.only(bottom: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ListTile(
                                    leading: const CircleAvatar(
                                        backgroundColor: Colors.green,
                                        child: Icon(Icons.description,
                                            color: Colors.white)),
                                    title: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          sttBadge(index + 1),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(
                                                  bm['tenBieuMau'] ?? '',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          Colors.blueAccent))),
                                        ]),
                                    subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (bm['moTa'] != null &&
                                              bm['moTa']
                                                  .toString()
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            Text(bm['moTa'] ?? ''),
                                          ],
                                          const SizedBox(height: 5),
                                          Text(
                                              'Ngày cập nhật: ${bm['ngayCapNhat']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                  fontStyle: FontStyle.italic))
                                        ])),
                                if (!coLink && !coAnh)
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 15, vertical: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                        color: Colors.orange
                                            .withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color: Colors.orange
                                                .withValues(alpha: 0.3))),
                                    child: const Row(children: [
                                      Icon(Icons.warning_amber_rounded,
                                          color: Colors.orange, size: 20),
                                      SizedBox(width: 8),
                                      Expanded(
                                          child: Text(
                                              'Giảng viên chưa đính kèm file tài liệu hay hình ảnh cho biểu mẫu này.',
                                              style: TextStyle(
                                                  color: Colors.orange,
                                                  fontSize: 13,
                                                  fontStyle: FontStyle.italic)))
                                    ]),
                                  ),
                                if (coLink)
                                  const Padding(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: 15, vertical: 10),
                                      child: Row(children: [
                                        Icon(Icons.link,
                                            color: Colors.blue, size: 20),
                                        SizedBox(width: 5),
                                        Expanded(
                                            child: Text(
                                                'Đã đính kèm Link tài liệu',
                                                style: TextStyle(
                                                    color: Colors.blue,
                                                    fontWeight:
                                                        FontWeight.bold)))
                                      ])),
                                if (coAnh)
                                  Padding(
                                    padding: const EdgeInsets.all(15.0)
                                        .copyWith(top: 0),
                                    child: GestureDetector(
                                      onTap: () => moAnhBieuMauPhongTo(
                                          context, bm['hinhAnhLocalPath']!),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              widgetAnhBieuMau(
                                                  bm['hinhAnhLocalPath']!,
                                                  fit: BoxFit.cover,
                                                  width: double.infinity,
                                                  height: 150),
                                              Container(
                                                  padding:
                                                      const EdgeInsets.all(12),
                                                  decoration:
                                                      const BoxDecoration(
                                                          color: Colors.black54,
                                                          shape:
                                                              BoxShape.circle),
                                                  child: const Icon(
                                                      Icons.zoom_out_map,
                                                      color: Colors.white,
                                                      size: 24))
                                            ]),
                                      ),
                                    ),
                                  )
                              ])));
                }),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemBieuMau,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 9. MÀN HÌNH NGÂN HÀNG BÀI TẬP (GIẢNG VIÊN)
// ==========================================
