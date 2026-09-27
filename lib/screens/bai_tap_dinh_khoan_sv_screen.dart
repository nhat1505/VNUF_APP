import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/tai_khoan_model.dart' show ThongTuTaiKhoan;
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

class BaiTapDinhKhoanSVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const BaiTapDinhKhoanSVScreen({super.key, this.onQuayLai});

  @override
  State<BaiTapDinhKhoanSVScreen> createState() =>
      _BaiTapDinhKhoanSVScreenState();
}

class _BaiTapDinhKhoanSVScreenState extends State<BaiTapDinhKhoanSVScreen>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  String _tuKhoaTimKiem = '';

  // Mỗi tab tương ứng 1-1 với DataBaseGiaLap.danhSachMonHocBaiTap.
  late final TabController _tabController;
  static const List<String> _nhanTab = [
    'Nguyên lý KT',
    'KTTC 1',
    'KTTC 2',
    'KT HCSN',
    'TCCT Kế toán',
  ];
  List<String> get _monHocTheoTab => DataBaseGiaLap.danhSachMonHocBaiTap;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _nhanTab.length, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _locDanhSach(List<Map<String, dynamic>> nguon) {
    final String monHocDangChon = _monHocTheoTab[_tabController.index];
    var ds = nguon.where((bt) => bt['monHoc'] == monHocDangChon).toList();
    final tuKhoa = _tuKhoaTimKiem.trim().toLowerCase();
    if (tuKhoa.isNotEmpty) {
      ds = ds
          .where((bt) =>
              (bt['tieuDe'] ?? '').toString().toLowerCase().contains(tuKhoa))
          .toList();
    }
    return ds;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.baiTapPhienBanNotifier,
      builder: (context, _, __) {
        final danhSachDaLoc = _locDanhSach(DataBaseGiaLap.nganHangBaiTap);
        return Scaffold(
            appBar: AppBar(
                leading: widget.onQuayLai != null
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: widget.onQuayLai)
                    : null,
                title: const Text('Bài tập từ Giảng viên',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      isScrollable: false,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      splashBorderRadius: BorderRadius.circular(10),
                      indicator: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor: Colors.white,
                      unselectedLabelColor:
                          Theme.of(context).brightness == Brightness.dark
                              ? Colors.white70
                              : Colors.black87,
                      labelStyle: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 11.5),
                      unselectedLabelStyle: const TextStyle(
                          fontWeight: FontWeight.w500, fontSize: 11.5),
                      tabs: _nhanTab
                          .map((t) => Tab(
                              height: 40,
                              child: Text(t,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 10, 15, 5),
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
                        hintText: 'Tìm theo tiêu đề bài tập...',
                        prefixIcon:
                            const Icon(Icons.search, color: Colors.blue),
                        suffixIcon: _tuKhoaTimKiem.isEmpty
                            ? null
                            : IconButton(
                                icon:
                                    const Icon(Icons.clear, color: Colors.grey),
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
                  child: danhSachDaLoc.isEmpty
                      ? Center(
                          child: Text(
                              _tuKhoaTimKiem.trim().isNotEmpty
                                  ? 'Không tìm thấy bài tập nào khớp.'
                                  : 'Hiện chưa có bài tập nào cho môn này.',
                              style: const TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
                          itemCount: danhSachDaLoc.length,
                          itemBuilder: (context, index) {
                            final bt = danhSachDaLoc[index];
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
                                child: Padding(
                                    padding: const EdgeInsets.all(15),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            sttBadge(index + 1),
                                            const SizedBox(width: 8),
                                            const Icon(Icons.star,
                                                color: Colors.orange, size: 20),
                                            const SizedBox(width: 8),
                                            Expanded(
                                                child: Text(bt['tieuDe'] ?? '',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 16,
                                                        color:
                                                            Colors.blueAccent)))
                                          ]),
                                          if (bt['monHoc'] != null)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 8),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                    color: Colors.blueAccent
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6)),
                                                child: Text(bt['monHoc'],
                                                    style: const TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            Colors.blueAccent,
                                                        fontWeight:
                                                            FontWeight.w600)),
                                              ),
                                            ),
                                          const Divider(),
                                          Text(bt['noiDung'] ?? '',
                                              style: const TextStyle(
                                                  fontSize: 15)),
                                          const SizedBox(height: 15),
                                          Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                    'Đăng ngày: ${bt['ngayTao']}',
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        color: Colors.grey)),
                                                ElevatedButton.icon(
                                                    onPressed: () => moKhungChat(
                                                        context,
                                                        // Ghép sẵn nhãn "Bài
                                                        // <STT> - <tiêu đề>
                                                        // (<môn học>)" lên
                                                        // đầu đề bài gửi cho
                                                        // AI (cùng số thứ tự
                                                        // sttBadge sinh viên
                                                        // đang thấy trên màn
                                                        // hình) - TRƯỚC ĐÂY
                                                        // chỉ gửi mỗi
                                                        // bt['noiDung'] nên
                                                        // AI không biết đang
                                                        // giải bài nào để
                                                        // nhắc lại trong câu
                                                        // trả lời (xem luật
                                                        // số 3b trong
                                                        // _xayDungSystemPrompt).
                                                        cauHoiGoiY:
                                                            'Bài ${index + 1}'
                                                            '${(bt['tieuDe'] ?? '').toString().isNotEmpty ? ' - ${bt['tieuDe']}' : ''}'
                                                            '${(bt['monHoc'] ?? '').toString().isNotEmpty ? ' (${bt['monHoc']})' : ''}'
                                                            ':\n${bt['noiDung'] ?? ''}',
                                                        // Bài tập môn Kế
                                                        // toán HCSN thì
                                                        // tự động mở
                                                        // khung chat với
                                                        // Thông tư 24
                                                        // (kéo theo bài
                                                        // giảng KT HCSN
                                                        // làm căn cứ bắt
                                                        // buộc, xem
                                                        // _xayDungSystemPrompt).
                                                        // Các môn khác
                                                        // vẫn giữ mặc
                                                        // định TT99.
                                                        thongTuMacDinh: bt['monHoc'] ==
                                                                'Kế toán hành chính sự nghiệp'
                                                            ? ThongTuTaiKhoan
                                                                .tt24
                                                            : null),
                                                    icon: const Icon(
                                                        Icons.lightbulb_outline,
                                                        size: 16,
                                                        color: Colors.white),
                                                    label: const Text(
                                                        'Hỏi Trợ lý AI',
                                                        style: TextStyle(
                                                            color:
                                                                Colors.white)),
                                                    style:
                                                        ElevatedButton.styleFrom(
                                                            backgroundColor:
                                                                Colors.orange))
                                              ])
                                        ])));
                          }),
                ),
              ]),
            ));
      },
    );
  }
}

// ==========================================
// 13. MÀN HÌNH CHECKLIST (SINH VIÊN)
// ==========================================
