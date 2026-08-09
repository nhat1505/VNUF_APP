import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tai_khoan_model.dart';
import '../widgets/khung_chat_modal.dart';

class HeThongTaiKhoanScreen extends StatefulWidget {
  final bool laGiangVien;
  final VoidCallback? onQuayLai;
  const HeThongTaiKhoanScreen(
      {super.key, this.laGiangVien = false, this.onQuayLai});

  @override
  State<HeThongTaiKhoanScreen> createState() => _HeThongTaiKhoanScreenState();
}

class _HeThongTaiKhoanScreenState extends State<HeThongTaiKhoanScreen> {
  late Future<List<LoaiTaiKhoan>> _futureDanhSachLoaiTK;

  @override
  void initState() {
    super.initState();
    _futureDanhSachLoaiTK = DataService.layDuLieuHeThongTaiKhoan();
  }

  bool _soHieuDaTonTai(String soHieu) {
    bool timTrongDanhSach(List danhSach) {
      for (final tk in danhSach) {
        if (tk is Map && tk['so_hieu']?.toString().trim() == soHieu) {
          return true;
        }
        final chiTiet = tk is Map ? tk['chi_tiet'] : null;
        if (chiTiet is List &&
            chiTiet.isNotEmpty &&
            timTrongDanhSach(chiTiet)) {
          return true;
        }
      }
      return false;
    }

    for (final loai in DataBaseGiaLap.heThongTaiKhoan) {
      final ds = loai['tai_khoan'];
      if (ds is List && timTrongDanhSach(ds)) return true;
    }
    return false;
  }

  void _hienThiFormCapNhatTK() {
    final BuildContext manHinhContext = context;
    final soHieuController = TextEditingController();
    final tenController = TextEditingController();
    String loaiDuocChon = DataBaseGiaLap.heThongTaiKhoan.isNotEmpty
        ? DataBaseGiaLap.heThongTaiKhoan[0]['loai_tai_khoan']
        : '';

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) =>
            StatefulBuilder(builder: (context, setModalState) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return ValueListenableBuilder<double>(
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
                                      child: const Icon(
                                          Icons.account_balance_wallet,
                                          color: Colors.blueAccent,
                                          size: 24)),
                                  const SizedBox(width: 15),
                                  const Text('Bổ sung Tài khoản',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5)),
                                ]),
                                const SizedBox(height: 25),
                                DropdownButtonFormField<String>(
                                  initialValue: loaiDuocChon,
                                  isExpanded: true,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Colors.blueAccent),
                                  decoration: InputDecoration(
                                    labelText: 'Phân loại Tài khoản',
                                    prefixIcon: const Icon(Icons.category,
                                        color: Colors.blueAccent),
                                    filled: true,
                                    fillColor: isDark
                                        ? const Color(0xFF232838)
                                        : Colors.grey.shade100,
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(15),
                                        borderSide: BorderSide.none),
                                    focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(15),
                                        borderSide: const BorderSide(
                                            color: Colors.blueAccent,
                                            width: 1.5)),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 16),
                                  ),
                                  items: DataBaseGiaLap.heThongTaiKhoan
                                      .map((loai) {
                                    return DropdownMenuItem<String>(
                                        value: loai['loai_tai_khoan'],
                                        child: Text(loai['loai_tai_khoan'],
                                            overflow: TextOverflow.ellipsis));
                                  }).toList(),
                                  onChanged: (val) =>
                                      setModalState(() => loaiDuocChon = val!),
                                ),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: soHieuController,
                                    label: 'Số hiệu (VD: 111, 1111)',
                                    icon: Icons.numbers),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: tenController,
                                    label: 'Tên tài khoản',
                                    icon: Icons.text_fields),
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
                                          final soHieuMoi =
                                              soHieuController.text.trim();
                                          if (soHieuMoi.isNotEmpty &&
                                              tenController.text.isNotEmpty) {
                                            if (_soHieuDaTonTai(soHieuMoi)) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content: Text(
                                                          'Số hiệu "$soHieuMoi" đã tồn tại trong hệ thống!'),
                                                      backgroundColor:
                                                          Colors.red));
                                              return;
                                            }
                                            for (var loai in DataBaseGiaLap
                                                .heThongTaiKhoan) {
                                              if (loai['loai_tai_khoan'] ==
                                                  loaiDuocChon) {
                                                List tkList =
                                                    loai['tai_khoan'] ?? [];
                                                tkList.add({
                                                  'so_hieu': soHieuMoi,
                                                  'ten':
                                                      tenController.text.trim(),
                                                  'chi_tiet': []
                                                });
                                                loai['tai_khoan'] = tkList;
                                                break;
                                              }
                                            }
                                            DataBaseGiaLap.luuVaoBoNho(
                                                'he_thong_tk');
                                            SyncService.themVaoHangDoi(
                                                'UPDATE_HTTK', {
                                              'duLieuJson':
                                                  DataBaseGiaLap.heThongTaiKhoan
                                            });
                                            Navigator.pop(context);
                                            if (mounted) {
                                              setState(() => _futureDanhSachLoaiTK =
                                                  DataService
                                                      .layDuLieuHeThongTaiKhoan());
                                            }
                                            ScaffoldMessenger.of(manHinhContext)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Cập nhật Hệ thống Tài khoản thành công!'),
                                                    backgroundColor:
                                                        Colors.green));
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
                                        child: const Text('Cập nhật Hệ thống',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16))))
                              ])))));
            })).then((_) {
      soHieuController.dispose();
      tenController.dispose();
    });
  }

  Widget _buildTaiKhoanNode(TaiKhoan tk, {double leftPadding = 0.0}) {
    if (tk.chiTiet != null && tk.chiTiet!.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.only(left: leftPadding),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: const Icon(Icons.folder, color: Colors.orange),
            title: Text(tk.soHieu,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            subtitle: Text(tk.ten,
                style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).textTheme.bodyMedium?.color)),
            children: tk.chiTiet!
                .map((tkCon) => _buildTaiKhoanNode(tkCon, leftPadding: 24.0))
                .toList(),
          ),
        ),
      );
    } else {
      return Padding(
        padding: EdgeInsets.only(left: leftPadding),
        child: ListTile(
          leading: const Icon(Icons.play_arrow, color: Colors.green),
          title: Text(tk.soHieu,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          subtitle: Text(tk.ten,
              style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).textTheme.bodyMedium?.color)),
        ),
      );
    }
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
          title: const Text('Hệ thống Tài khoản',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          backgroundColor: Theme.of(context).colorScheme.primary),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: FutureBuilder<List<LoaiTaiKhoan>>(
          future: _futureDanhSachLoaiTK,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            } else if (snapshot.hasError) {
              return Center(child: Text('Lỗi: ${snapshot.error}'));
            } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
              return const Center(child: Text('Không có dữ liệu'));
            }

            final danhSachLoaiTK = snapshot.data!;
            return ListView.builder(
              padding: const EdgeInsets.all(8.0),
              itemCount: danhSachLoaiTK.length,
              itemBuilder: (context, index) {
                final loai = danhSachLoaiTK[index];
                return Card(
                  color: Theme.of(context).cardColor,
                  elevation: 3,
                  shadowColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                      : Colors.black26,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  child: ExpansionTile(
                    initiallyExpanded: index == 0,
                    title: Text(loai.tenLoai,
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.primary)),
                    children: loai.danhSachTaiKhoan
                        .map((tk) => _buildTaiKhoanNode(tk))
                        .toList(),
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: boSungKhoangCachFAB(
        context,
        widget.laGiangVien
            ? FloatingActionButton.extended(
                onPressed: _hienThiFormCapNhatTK,
                backgroundColor: Theme.of(context).colorScheme.primary,
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text('Bổ sung',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)))
            : null,
        coThanhDieuHuongDuoi: widget.onQuayLai != null,
      ),
    );
  }
}

// ==========================================
// 5. MÀN HÌNH NHẬT KÝ THỰC TẬP (SINH VIÊN)
// ==========================================
