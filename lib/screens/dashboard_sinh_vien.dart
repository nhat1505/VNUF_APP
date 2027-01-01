import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/dich_vu_thong_bao_realtime.dart';
import '../core/dich_vu_thong_bao_fcm.dart';
import '../core/dich_vu_thong_bao_thiet_bi.dart';
import '../core/dich_vu_thong_ke_test.dart';
import 'package:flutter/foundation.dart';
import 'bai_tap_dinh_khoan_sv_screen.dart';
import 'bieu_mau_chung_tu_sv_screen.dart';
import 'cam_nang_thuc_tap_screen.dart';
import 'checklist_thuc_tap_screen.dart';
import 'he_thong_tai_khoan_screen.dart';
import 'lich_nop_bao_cao_screen.dart';
import 'nhat_ky_thuc_tap_screen.dart';
import 'trang_thong_bao.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/thanh_dieu_huong.dart';
import '../widgets/chu_vnuf_hieu_ung.dart';
import '../widgets/hieu_ung_trang_chu.dart';
import '../widgets/vung_cuon_co_lam_moi.dart';

class DashboardSinhVien extends StatefulWidget {
  final String tenSinhVien;
  const DashboardSinhVien({super.key, required this.tenSinhVien});
  @override
  State<DashboardSinhVien> createState() => _DashboardSinhVienState();
}

// PageView (khác với IndexedStack cũ) mặc định KHÔNG giữ nguyên trạng thái
// của các trang bị cuộn ra ngoài màn hình (VD: vị trí cuộn danh sách bị mất
// khi trượt qua tab khác). Bọc mỗi trang bằng widget này để mô phỏng đúng
// hành vi "giữ nguyên trạng thái mọi tab" như IndexedStack, trong khi vẫn
// có hiệu ứng trượt kiểu Telegram của PageView.
class _GiuTrangThaiTab extends StatefulWidget {
  final Widget child;
  const _GiuTrangThaiTab({required this.child});
  @override
  State<_GiuTrangThaiTab> createState() => _GiuTrangThaiTabState();
}

class _GiuTrangThaiTabState extends State<_GiuTrangThaiTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _DashboardSinhVienState extends State<DashboardSinhVien> {
  int soNhatKy = 0;
  int checklistXong = 0;
  int tongChecklist = 5;
  String soNgayConLai = '--';
  int _currentTab = 2; // Mặc định ở giữa là Trang chủ

  // PageController thay cho việc chỉ đổi index của IndexedStack: nhờ đó khi
  // bấm sang 1 tab xa (VD: đang ở Trang chủ bấm sang Bài tập), khung nội
  // dung sẽ TRƯỢT lướt qua đúng nội dung của các tab nằm giữa trong lúc
  // chuyển - giống hệt cảm giác thanh tab bar của Telegram - thay vì nhảy
  // tức thì như IndexedStack cũ.
  late final PageController _pageController;
  int _vnufHieuUngLan = 0; // đổi key để buộc chữ VNUF chạy lại hiệu ứng

  // Khoảng cách (px) cần vuốt để thanh đi từ hiện đầy đủ -> ẩn hẳn. Số càng
  // nhỏ thanh càng ẩn/hiện nhanh tay.
  static const double _khoangVuotDeAn = 80.0;
  // 0.0 = hiện đầy đủ, 1.0 = ẩn hẳn. Cập nhật LIÊN TỤC theo đúng khoảng cách
  // ngón tay đã kéo (giống hiệu ứng thò thụt của thanh Facebook) thay vì chỉ
  // bật/tắt theo hướng cuộn.
  double _tienDoAnThanhTab = 0.0;
  bool _dangKeoTayThanhTab = false;

  bool _xuLyCuonDoiThanhTab(ScrollNotification thongBao) {
    // CHỈ xử lý cuộn DỌC thật sự do NGÓN TAY đang kéo trên list. Bỏ qua:
    // 1) Cuộn NGANG của chính PageView (vd: animateToPage khi bấm 1 icon
    //    trên thanh điều hướng) - trước đây bị "dính" chung 1 listener nên
    //    cứ bấm sang tab khác là thanh bị ẩn dù chưa hề vuốt.
    // 2) Cuộn "nảy lại" (ballistic) sau khi buông tay quá đỉnh/quá đáy (vd:
    //    kéo xuống hết mức để làm mới rồi buông) - loại cuộn này không có
    //    dragDetails (không phải do tay đang kéo) nên trước đây vẫn bị tính
    //    làm ẩn thanh dù người dùng chỉ đang kéo XUỐNG chứ không vuốt lên.
    if (thongBao.metrics.axis != Axis.vertical) return false;

    if (thongBao is ScrollUpdateNotification) {
      if (thongBao.dragDetails == null) return false;
      final double delta = thongBao.scrollDelta ?? 0;
      if (delta == 0) return false;
      setState(() {
        _dangKeoTayThanhTab = true;
        _tienDoAnThanhTab =
            (_tienDoAnThanhTab + delta / _khoangVuotDeAn).clamp(0.0, 1.0);
      });
    } else if (thongBao is ScrollEndNotification) {
      // Chỉ "chốt" trạng thái nếu trước đó thực sự có 1 lượt tay đang kéo -
      // tránh trường hợp ScrollEndNotification tự phát ra từ cuộn animation
      // (không phải do tay) làm chốt nhầm khi thanh đang ở giữa chừng.
      if (!_dangKeoTayThanhTab) return false;
      setState(() {
        _dangKeoTayThanhTab = false;
        _tienDoAnThanhTab = _tienDoAnThanhTab > 0.5 ? 1.0 : 0.0;
      });
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    ghiNhanMoUngDung();
    _pageController = PageController(initialPage: _currentTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        DichVuThongBaoFcm.batChoSinhVien();
      } else {
        DichVuThongBaoThietBi.xinQuyenLanDau();
      }
    });
    _taiDuLieuThucTe();
  }

  @override
  void dispose() {
    DichVuThongBaoFcm.tatVaiTro();
    DichVuThongBaoRealtime.dungLangNghe();
    DichVuThongBaoRealtime.dungLangNgheNoiDung();
    _pageController.dispose();
    super.dispose();
  }

  // Chuyển tab kiểu Telegram: dùng animateToPage thay vì đổi index tức thì.
  // PageView sẽ tự trượt qua nội dung của các tab nằm giữa điểm xuất phát
  // và điểm đến trong lúc chạy hiệu ứng.
  void _chuyenTab(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _taiDuLieuThucTe() async {
    final prefs = await SharedPreferences.getInstance();
    final maSV = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
    DichVuThongBaoRealtime.batDauLangNgheSinhVien(maSV);
    DichVuThongBaoRealtime.batDauLangNgheSinhVienNoiDung();
    final nhatKyCuaToi =
        DataBaseGiaLap.nhatKyChung.where((nk) => nk['maSV'] == maSV).toList();
    int xong = 0;
    int tong = 5;
    final String? duLieuChecklist = prefs.getString('checklist_luu_tru_$maSV');
    if (duLieuChecklist != null && duLieuChecklist.isNotEmpty) {
      try {
        final List<dynamic> decoded = json.decode(duLieuChecklist);
        tong = decoded.length;
        xong = decoded.where((e) => e['hoanThanh'] == true).length;
      } catch (e) {
        prefs.remove('checklist_luu_tru_$maSV');
      }
    }

    final RegExp dateRegex = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})');
    DateTime? hanChotMoiNhat;

    for (var td in DataBaseGiaLap.tienDoThucTap) {
      final match = dateRegex.firstMatch(td['hanNop'] ?? '');
      if (match != null) {
        try {
          final day = int.parse(match.group(1)!);
          final month = int.parse(match.group(2)!);
          final year = int.parse(match.group(3)!);
          final date = DateTime(year, month, day);

          if (hanChotMoiNhat == null || date.isAfter(hanChotMoiNhat)) {
            hanChotMoiNhat = date;
          }
        } catch (e) {
          debugPrint('Lỗi khi phân tích ngày hạn chót từ chuỗi văn bản: $e');
        }
      }
    }

    String chuoiNgay = '--';
    if (hanChotMoiNhat != null) {
      int conLai = hanChotMoiNhat.difference(DateTime.now()).inDays;
      chuoiNgay = conLai > 0 ? conLai.toString() : '0';
    }

    if (!mounted) return;
    setState(() {
      soNhatKy = nhatKyCuaToi.length;
      checklistXong = xong;
      tongChecklist = tong;
      soNgayConLai = chuoiNgay;
    });
  }

  String _layCauChao() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng 👋';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều ☀️';
    return 'Chào buổi tối 🌙';
  }

  Widget _buildHomeContent() {
    return VungCuonCoLamMoi(
      hieuUngNen: HieuUngTrangChu(hoatDong: _currentTab == 2),
      mauAccent: Theme.of(context).colorScheme.primary,
      onRefresh: () async {
        setState(() => _vnufHieuUngLan++); // buộc chữ VNUF chạy lại
        await SyncService.dongBoLenMay();
        await SyncService.keoDuLieuVeMay();
        await _taiDuLieuThucTe();
      },
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.only(
          bottom: khoangTrongCuoiTrangCoThanhTab +
              MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          children: [
            NenDauTrangLe(
              mau: Theme.of(context).colorScheme.primary,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.only(
                        top: 50, left: 16, right: 16, bottom: 50),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Center(
                                child: ChuVNUFHieuUng(
                                    key: ValueKey(_vnufHieuUngLan),
                                    chu: 'VNUF',
                                    fontSize: 22)),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () async {
                                      final prefs =
                                          await SharedPreferences.getInstance();
                                      final maSV =
                                          prefs.getString('ma_sv_dang_nhap') ??
                                              '';
                                      if (context.mounted)
                                        hienThiCaiDat(context, maSV);
                                    },
                                    child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.2))),
                                        child: const Icon(Icons.tune_rounded,
                                            color: Colors.white, size: 20)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (context) =>
                                                const TrangThongBao(
                                                    choSinhVien: true))),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.15),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.2))),
                                            child: const Icon(
                                                Icons
                                                    .notifications_none_rounded,
                                                color: Colors.white,
                                                size: 20)),
                                        Positioned(
                                          top: -2,
                                          right: -2,
                                          child: ValueListenableBuilder<int>(
                                            valueListenable: TrangThaiUngDung
                                                .thongBaoSVPhienBanNotifier,
                                            builder: (context, _, __) {
                                              final soChuaDoc = DataBaseGiaLap
                                                  .thongBaoSV
                                                  .where(
                                                      (e) => e['daDoc'] != true)
                                                  .length;
                                              if (soChuaDoc == 0) {
                                                return const SizedBox.shrink();
                                              }
                                              return Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 1),
                                                decoration: BoxDecoration(
                                                    color: Colors.redAccent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                    border: Border.all(
                                                        color: Colors.white,
                                                        width: 1.2)),
                                                constraints:
                                                    const BoxConstraints(
                                                        minWidth: 16,
                                                        minHeight: 16),
                                                child: Text(
                                                  soChuaDoc > 9
                                                      ? '9+'
                                                      : '$soChuaDoc',
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.bold),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),
                        Text(_layCauChao(),
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                letterSpacing: 0.3)),
                        const SizedBox(height: 4),
                        ChuVNUFHieuUng(
                          doiMuNoel: true,
                          key: ValueKey('${_vnufHieuUngLan}_ten'),
                          chu: widget.tenSinhVien.toUpperCase(),
                          fontSize: 24,
                          mauChu: Colors.white,
                          doDayChu: 1.0,
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 36,
                          height: 3,
                          decoration: BoxDecoration(
                              color: const Color(0xFFD4AF37),
                              borderRadius: BorderRadius.circular(2)),
                        ),
                      ],
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -35),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _buildStatCard(context, Icons.insert_chart_outlined,
                              '$soNhatKy', 'Nhật ký',
                              screen: const NhatKyThucTapScreen(),
                              onReturn: _taiDuLieuThucTe),
                          const SizedBox(width: 12),
                          _buildStatCard(context, Icons.task_alt_rounded,
                              '$checklistXong/$tongChecklist', 'Hoàn thành',
                              screen: const ChecklistThucTapScreen(),
                              onReturn: _taiDuLieuThucTe),
                          const SizedBox(width: 12),
                          _buildStatCard(context, Icons.timer_outlined,
                              soNgayConLai, 'Ngày còn lại',
                              screen: const LichNopBaoCaoScreen()),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 14,
                          decoration: BoxDecoration(
                              color: const Color(0xFFD4AF37),
                              borderRadius: BorderRadius.circular(2)),
                        ),
                        const SizedBox(width: 8),
                        const Text('ĐIỀU HƯỚNG CHÍNH',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.blueGrey,
                                letterSpacing: 1.5)),
                      ],
                    ),
                  ),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: 2.2,
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      _buildActionCard(
                          context,
                          'Hệ thống TK',
                          Icons.account_balance_wallet_outlined,
                          const HeThongTaiKhoanScreen(laGiangVien: false)),
                      _buildActionCard(context, 'Nhật ký', Icons.edit_document,
                          const NhatKyThucTapScreen(),
                          onReturn: _taiDuLieuThucTe),
                      _buildActionCard(
                          context,
                          'Bài tập',
                          Icons.assignment_outlined,
                          const BaiTapDinhKhoanSVScreen()),
                      _buildActionCard(
                          context,
                          'Biểu mẫu',
                          Icons.folder_open_rounded,
                          const BieuMauChungTuSVScreen()),
                      _buildActionCard(
                          context,
                          'Checklist',
                          Icons.checklist_rtl_rounded,
                          const ChecklistThucTapScreen(),
                          onReturn: _taiDuLieuThucTe),
                      _buildActionCard(
                          context,
                          'Cẩm nang',
                          Icons.chrome_reader_mode_outlined,
                          const CamNangThucTapScreen()),
                      _buildActionCard(
                          context,
                          'Tiến độ',
                          Icons.calendar_month_outlined,
                          const LichNopBaoCaoScreen()),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentTab == 2,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentTab != 2) {
          _chuyenTab(2);
        }
      },
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<ScrollNotification>(
          onNotification: _xuLyCuonDoiThanhTab,
          child: PageView(
            controller: _pageController,
            // Chỉ cho chuyển tab qua thanh điều hướng dưới (animateToPage),
            // không cho vuốt tay trực tiếp trên nội dung để tránh xung đột với
            // các cử chỉ vuốt khác sẵn có trong từng màn hình con.
            physics: const NeverScrollableScrollPhysics(),
            onPageChanged: (i) => setState(() => _currentTab = i),
            children: [
              _GiuTrangThaiTab(
                  child:
                      BieuMauChungTuSVScreen(onQuayLai: () => _chuyenTab(2))),
              _GiuTrangThaiTab(
                  child: HeThongTaiKhoanScreen(
                      laGiangVien: false, onQuayLai: () => _chuyenTab(2))),
              _GiuTrangThaiTab(
                  child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildHomeContent(),
                ],
              )),
              _GiuTrangThaiTab(
                  child: NhatKyThucTapScreen(onQuayLai: () => _chuyenTab(2))),
              _GiuTrangThaiTab(
                  child:
                      BaiTapDinhKhoanSVScreen(onQuayLai: () => _chuyenTab(2))),
            ],
          ),
        ),
        bottomNavigationBar: ThanhDieuHuongKinhMo(
          currentTab: _currentTab,
          tienDoAn: _tienDoAnThanhTab,
          dangKeoTay: _dangKeoTayThanhTab,
          danhSachIcon: const [
            Icons.folder_open_rounded,
            Icons.account_balance_wallet_outlined,
            Icons.home_rounded,
            Icons.edit_document,
            Icons.assignment_outlined,
          ],
          onChonTab: _chuyenTab,
        ),
        floatingActionButton: _currentTab == 2
            ? FloatingActionButton(
                onPressed: () => moKhungChat(context),
                backgroundColor: Colors.orange.shade700,
                elevation: 6,
                child: const Icon(Icons.smart_toy_rounded, color: Colors.white),
              )
            : null,
      ),
    );
  }

  Widget _buildStatCard(
      BuildContext context, IconData icon, String value, String sub,
      {Widget? screen, VoidCallback? onReturn}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Widget noiDung = Container(
        foregroundDecoration:
            TrangTriLeDecoration(vien: true, hatGiong: sub.hashCode),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8))
            ]),
        child: Column(
          children: [
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.6),
                        width: 1.4)),
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 22)),
            const SizedBox(height: 12),
            Text(value,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Theme.of(context).textTheme.bodyLarge?.color,
                    height: 1.0)),
            const SizedBox(height: 6),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey.shade400)),
          ],
        ));

    if (screen == null) {
      return Expanded(child: noiDung);
    }

    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (context) => screen));
            if (onReturn != null && mounted) onReturn();
          },
          child: noiDung,
        ),
      ),
    );
  }

  Widget _buildActionCard(
      BuildContext context, String label, IconData icon, Widget screen,
      {VoidCallback? onReturn}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () async {
        await Navigator.push(
            context, MaterialPageRoute(builder: (context) => screen));
        if (onReturn != null && mounted) onReturn();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        foregroundDecoration:
            TrangTriLeDecoration(vien: true, hatGiong: label.hashCode),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.white,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                  color: isDark
                      ? Colors.black54
                      : Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 6))
            ]),
        child: Row(
          children: [
            Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: isDark
                        ? Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.3)
                        : const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Icon(icon,
                    color: Theme.of(context).colorScheme.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        color: Theme.of(context).textTheme.bodyLarge?.color))),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 6. DASHBOARD GIẢNG VIÊN (CHUẨN FINTECH & HIGH-TECH)
// ==========================================
