import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_state.dart';
import '../core/bo_xu_ly_link.dart';
import '../core/database_gia_lap.dart';
import '../widgets/bong_bong_chat.dart';

class BieuMauChungTuSVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const BieuMauChungTuSVScreen({super.key, this.onQuayLai});

  @override
  State<BieuMauChungTuSVScreen> createState() => _BieuMauChungTuSVScreenState();
}

class _BieuMauChungTuSVScreenState extends State<BieuMauChungTuSVScreen> {
  final _searchController = TextEditingController();
  String _tuKhoaTimKiem = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _xemTrucTiep(BuildContext context, String url) async {
    final linkDaXuLy = BoXuLyLink.phanTichLinkDrive(url);
    final Uri uri = Uri.parse(linkDaXuLy['preview']!);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.inAppWebView);
    } else {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không thể mở file này!')));
      }
    }
  }

  Future<void> _taiThangVeMay(BuildContext context, String url) async {
    final linkDaXuLy = BoXuLyLink.phanTichLinkDrive(url);
    final Uri uri = Uri.parse(linkDaXuLy['download']!);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Đang tải file Word/PDF về máy...'),
            backgroundColor: Colors.green));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.bieuMauPhienBanNotifier,
      builder: (context, _, __) {
        final String tuKhoa = _tuKhoaTimKiem.trim().toLowerCase();
        final danhSachLoc = tuKhoa.isEmpty
            ? DataBaseGiaLap.bieuMauChungTu
            : DataBaseGiaLap.bieuMauChungTu.where((bm) {
                final ten = (bm['tenBieuMau'] ?? '').toString().toLowerCase();
                final moTa = (bm['moTa'] ?? '').toString().toLowerCase();
                return ten.contains(tuKhoa) || moTa.contains(tuKhoa);
              }).toList();

        return Scaffold(
          appBar: AppBar(
              leading: widget.onQuayLai != null
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: widget.onQuayLai)
                  : null,
              title: const Text('Biểu mẫu & Chứng từ',
                  style: TextStyle(color: Colors.white, fontSize: 16))),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 15, 15, 5),
                child: ValueListenableBuilder<double>(
                  valueListenable: TrangThaiUngDung.glassBlurNotifier,
                  builder: (context, blurValue, child) {
                    final bool isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                            sigmaX: blurValue, sigmaY: blurValue),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.white.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.5),
                                width: 1.2),
                          ),
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _tuKhoaTimKiem = val),
                    decoration: InputDecoration(
                      hintText: 'Tìm biểu mẫu theo tên hoặc mô tả...',
                      prefixIcon: const Icon(Icons.search, color: Colors.blue),
                      suffixIcon: _tuKhoaTimKiem.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, color: Colors.grey),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _tuKhoaTimKiem = '');
                              },
                            ),
                      filled: false,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: DataBaseGiaLap.bieuMauChungTu.isEmpty
                    ? const Center(
                        child: Text('Hệ thống chưa cập nhật biểu mẫu nào.',
                            style: TextStyle(color: Colors.grey)))
                    : danhSachLoc.isEmpty
                        ? const Center(
                            child: Text('Không tìm thấy biểu mẫu phù hợp.',
                                style: TextStyle(color: Colors.grey)))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(15, 5, 15, 15),
                            itemCount: danhSachLoc.length,
                            itemBuilder: (context, index) {
                              final bm = danhSachLoc[index];
                              final bool coLink = bm['linkWord'] != null &&
                                  bm['linkWord'].toString().isNotEmpty;
                              final bool coAnh = bm['hinhAnhLocalPath'] !=
                                      null &&
                                  bm['hinhAnhLocalPath'].toString().isNotEmpty;

                              return Card(
                                color: Theme.of(context).cardColor,
                                margin: const EdgeInsets.only(bottom: 15),
                                elevation: 3,
                                shadowColor: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.2)
                                    : Colors.black26,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                        color: Colors.blue
                                            .withValues(alpha: 0.3))),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(15),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            sttBadge(index + 1),
                                            const SizedBox(width: 8),
                                            const Icon(Icons.description,
                                                color: Colors.blue, size: 24),
                                            const SizedBox(width: 10),
                                            Expanded(
                                                child: Text(
                                                    bm['tenBieuMau'] ?? '',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 16,
                                                        color:
                                                            Colors.blueAccent)))
                                          ]),
                                          const Divider(),
                                          if (bm['moTa'] != null &&
                                              bm['moTa']
                                                  .toString()
                                                  .isNotEmpty) ...[
                                            Text(bm['moTa'] ?? '',
                                                style: const TextStyle(
                                                    fontSize: 14)),
                                            const SizedBox(height: 10)
                                          ],
                                          Text('Cập nhật: ${bm['ngayCapNhat']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                          if (!coLink && !coAnh)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  top: 15),
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                  color: Colors.orange
                                                      .withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                      color: Colors.orange
                                                          .withValues(
                                                              alpha: 0.3))),
                                              child: const Row(children: [
                                                Icon(
                                                    Icons.warning_amber_rounded,
                                                    color: Colors.orange,
                                                    size: 20),
                                                SizedBox(width: 8),
                                                Expanded(
                                                    child: Text(
                                                        'Giảng viên chưa đính kèm file tài liệu hay hình ảnh cho biểu mẫu này.',
                                                        style: TextStyle(
                                                            color:
                                                                Colors.orange,
                                                            fontSize: 13,
                                                            fontStyle: FontStyle
                                                                .italic)))
                                              ]),
                                            ),
                                          if (coLink)
                                            Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                            horizontal: 15,
                                                            vertical: 5)
                                                        .copyWith(top: 15),
                                                child: Row(children: [
                                                  Expanded(
                                                      child: OutlinedButton.icon(
                                                          onPressed: () => _xemTrucTiep(
                                                              context,
                                                              bm['linkWord']!),
                                                          icon: const Icon(
                                                              Icons.public,
                                                              color:
                                                                  Colors.blue,
                                                              size: 18),
                                                          label: const Text(
                                                              'Mở Link Web',
                                                              style: TextStyle(
                                                                  color: Colors
                                                                      .blue)),
                                                          style: OutlinedButton.styleFrom(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                      vertical:
                                                                          12)))),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                      child: ElevatedButton.icon(
                                                          onPressed: () => _taiThangVeMay(
                                                              context,
                                                              bm['linkWord']!),
                                                          icon: const Icon(
                                                              Icons.download,
                                                              color:
                                                                  Colors.white,
                                                              size: 18),
                                                          label: const Text(
                                                              'Tải file',
                                                              style: TextStyle(
                                                                  color: Colors
                                                                      .white)),
                                                          style: ElevatedButton.styleFrom(
                                                              backgroundColor:
                                                                  Theme.of(context)
                                                                      .colorScheme
                                                                      .primary,
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                      vertical: 12)))),
                                                ])),
                                        ],
                                      ),
                                    ),
                                    if (coAnh)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            15, 5, 15, 15),
                                        child: ElevatedButton.icon(
                                          onPressed: () => moAnhBieuMauPhongTo(
                                              context, bm['hinhAnhLocalPath']!),
                                          icon: const Icon(Icons.image_search,
                                              color: Colors.white),
                                          label: const Text(
                                              'Xem ảnh Biểu mẫu (Offline)',
                                              style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold)),
                                          style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF37474F),
                                              elevation: 2,
                                              minimumSize: const Size(
                                                  double.infinity, 45),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          10))),
                                        ),
                                      )
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ==========================================
// 12. MÀN HÌNH BÀI TẬP ĐỊNH KHOẢN (SINH VIÊN)
// ==========================================
