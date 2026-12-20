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

class _HeThongTaiKhoanScreenState extends State<HeThongTaiKhoanScreen>
    with SingleTickerProviderStateMixin {
  late Future<List<LoaiTaiKhoan>> _futureDanhSachLoaiTK;
  final _searchController = TextEditingController();
  String _tuKhoaTimKiem = '';
  // Phân loại hệ thống tài khoản đang xem: TT99 (mặc định), TT24 hoặc TT133.
  ThongTuTaiKhoan _thongTuDangChon = ThongTuTaiKhoan.tt99;
  // Điều khiển thanh tab chuyển đổi giữa 3 hệ thống tài khoản — chỉ số
  // của tab phải luôn khớp với thứ tự khai báo trong ThongTuTaiKhoan.
  late final TabController _tabController;
  static const List<ThongTuTaiKhoan> _danhSachThongTuTheoTab = [
    ThongTuTaiKhoan.tt99,
    ThongTuTaiKhoan.tt24,
    ThongTuTaiKhoan.tt133,
  ];

  // Danh sách "gốc" (dạng Map thô trong DataBaseGiaLap) tương ứng với Thông
  // tư đang chọn — dùng khi thêm/kiểm tra trùng số hiệu.
  List<Map<String, dynamic>> get _danhSachGocDangChon => switch (
      _thongTuDangChon) {
    ThongTuTaiKhoan.tt24 => DataBaseGiaLap.heThongTaiKhoanTT24,
    ThongTuTaiKhoan.tt133 => DataBaseGiaLap.heThongTaiKhoanTT133,
    ThongTuTaiKhoan.tt99 => DataBaseGiaLap.heThongTaiKhoan,
  };

  String get _khoaLuuDangChon => switch (_thongTuDangChon) {
    ThongTuTaiKhoan.tt24 => 'he_thong_tk_tt24',
    ThongTuTaiKhoan.tt133 => 'he_thong_tk_tt133',
    ThongTuTaiKhoan.tt99 => 'he_thong_tk',
  };

  void _taiLaiDuLieu() {
    _futureDanhSachLoaiTK =
        DataService.layDuLieuHeThongTaiKhoan(_thongTuDangChon);
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
        length: _danhSachThongTuTheoTab.length, vsync: this);
    _tabController.addListener(() {
      // TabController bắn listener cả khi đang vuốt (animating) lẫn khi đã
      // chọn xong; chỉ xử lý lúc đã dừng để tránh gọi lại dữ liệu liên tục.
      if (_tabController.indexIsChanging) return;
      final moiChon = _danhSachThongTuTheoTab[_tabController.index];
      if (moiChon == _thongTuDangChon) return;
      setState(() {
        _thongTuDangChon = moiChon;
        _taiLaiDuLieu();
      });
    });
    _taiLaiDuLieu();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // Lọc ĐỆ QUY xuống hết các cấp con: nếu tài khoản cha khớp từ khóa thì giữ
  // nguyên nguyên vẹn cả nhánh con của nó; nếu cha không khớp nhưng có con
  // khớp thì chỉ giữ lại đúng những con khớp (để không hiện tràn lan các
  // tài khoản không liên quan trong cùng 1 nhóm cha).
  TaiKhoan? _locTaiKhoan(TaiKhoan tk, String tuKhoa) {
    final bool khopHienTai = tk.soHieu.toLowerCase().contains(tuKhoa) ||
        tk.ten.toLowerCase().contains(tuKhoa);

    if (tk.chiTiet == null || tk.chiTiet!.isEmpty) {
      return khopHienTai ? tk : null;
    }

    if (khopHienTai) return tk; // cha khớp -> giữ nguyên cả nhánh con

    final conKhop = tk.chiTiet!
        .map((con) => _locTaiKhoan(con, tuKhoa))
        .whereType<TaiKhoan>()
        .toList();
    if (conKhop.isEmpty) return null;
    return TaiKhoan(soHieu: tk.soHieu, ten: tk.ten, chiTiet: conKhop);
  }

  LoaiTaiKhoan? _locLoaiTaiKhoan(LoaiTaiKhoan loai, String tuKhoa) {
    final dsLoc = loai.danhSachTaiKhoan
        .map((tk) => _locTaiKhoan(tk, tuKhoa))
        .whereType<TaiKhoan>()
        .toList();
    if (dsLoc.isEmpty) return null;
    return LoaiTaiKhoan(tenLoai: loai.tenLoai, danhSachTaiKhoan: dsLoc);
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

    for (final loai in _danhSachGocDangChon) {
      final ds = loai['tai_khoan'];
      if (ds is List && timTrongDanhSach(ds)) return true;
    }
    return false;
  }

  void _hienThiFormCapNhatTK() {
    final BuildContext manHinhContext = context;
    final soHieuController = TextEditingController();
    final tenController = TextEditingController();
    String loaiDuocChon = _danhSachGocDangChon.isNotEmpty
        ? _danhSachGocDangChon[0]['loai_tai_khoan']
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
                      filter:
                          ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
                      child: Padding(
                          padding: EdgeInsets.only(
                              bottom: MediaQuery.of(context).viewInsets.bottom),
                          child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Theme.of(context)
                                          .scaffoldBackgroundColor
                                          .withValues(alpha: 0.55)
                                      : Theme.of(context)
                                          .scaffoldBackgroundColor
                                          .withValues(alpha: 0.72),
                                  border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.35),
                                      width: 1.2),
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(30)),
                                  boxShadow: [
                                    BoxShadow(
                                        color:
                                            Colors.black.withValues(alpha: 0.1),
                                        blurRadius: 20,
                                        spreadRadius: 5)
                                  ]),
                              child:
                                  Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                                  items: _danhSachGocDangChon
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
                                        gradient: LinearGradient(
                                            colors: [
                                              Theme.of(context).colorScheme.primary,
                                              Color.lerp(Theme.of(context).colorScheme.primary, Colors.black, 0.2)!
                                            ],
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight),
                                        boxShadow: [
                                          BoxShadow(
                                              color: Theme.of(context).colorScheme.primary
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
                                            for (var loai
                                                in _danhSachGocDangChon) {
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
                                                _khoaLuuDangChon);
                                            SyncService.themVaoHangDoi(
                                                'UPDATE_HTTK', {
                                              'thongTu': switch (
                                                  _thongTuDangChon) {
                                                ThongTuTaiKhoan.tt24 => '24',
                                                ThongTuTaiKhoan.tt133 =>
                                                  '133',
                                                ThongTuTaiKhoan.tt99 => '99',
                                              },
                                              'duLieuJson': _danhSachGocDangChon
                                            });
                                            Navigator.pop(context);
                                            if (mounted) {
                                              setState(_taiLaiDuLieu);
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

  // Khối tiêu đề 1 mục hướng dẫn: icon tròn màu + tiêu đề, đồng bộ phong
  // cách với header "Bổ sung Tài khoản" ở form phía trên.
  Widget _tieuDeMucHuongDan(IconData icon, Color mau, String tieuDe) {
    return Row(children: [
      Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: mau.withValues(alpha: 0.1), shape: BoxShape.circle),
          child: Icon(icon, color: mau, size: 22)),
      const SizedBox(width: 12),
      Expanded(
          child: Text(tieuDe,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3))),
    ]);
  }

  // Một dòng gạch đầu dòng trong phần hướng dẫn: có thể tô đậm 1 đoạn đầu
  // (VD: "Tài sản (1, 2):") rồi nối phần diễn giải còn lại bằng văn bản
  // thường, giúp dễ quét mắt hơn là để cả dòng cùng 1 kiểu chữ.
  Widget _dongHuongDan(String phanDam, String phanThuong) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
              padding: EdgeInsets.only(top: 6, right: 8),
              child: Icon(Icons.circle, size: 6, color: Colors.grey)),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: Theme.of(context).textTheme.bodyMedium?.color),
                children: [
                  TextSpan(
                      text: phanDam,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: phanThuong),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _hienThiHuongDanSuDung() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return ValueListenableBuilder<double>(
          valueListenable: TrangThaiUngDung.glassBlurNotifier,
          builder: (context, doMoKinh, _) => BackdropFilter(
            filter: ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
            child: DraggableScrollableSheet(
              initialChildSize: 0.85,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (context, scrollController) => Container(
                decoration: BoxDecoration(
                  color: isDark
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
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 30),
                  children: [
                    Center(
                        child: Container(
                            width: 50,
                            height: 5,
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                                color: Colors.grey.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(10)))),
                    Row(children: [
                      Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.1),
                              shape: BoxShape.circle),
                          child: const Icon(Icons.menu_book_rounded,
                              color: Colors.blueAccent, size: 24)),
                      const SizedBox(width: 15),
                      const Expanded(
                          child: Text('Hướng dẫn sử dụng Hệ thống Tài khoản',
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.3))),
                    ]),
                    const SizedBox(height: 24),

                    // --- 1. Cấu trúc và phân loại tài khoản ---
                    _tieuDeMucHuongDan(
                        Icons.account_tree_rounded,
                        Colors.blueAccent,
                        '1. Cấu trúc và phân loại tài khoản'),
                    const SizedBox(height: 12),
                    _dongHuongDan('Mã số (thường 3-4 chữ số): ',
                        'số đầu tiên cho biết loại tài khoản, các số tiếp theo thể hiện nhóm và chi tiết cấp nhỏ hơn.'),
                    _dongHuongDan('Loại tài sản (đầu 1, 2): ',
                        'gồm tiền mặt, hàng hóa, nhà xưởng.'),
                    _dongHuongDan('Loại nguồn vốn (đầu 3, 4): ',
                        'gồm nợ phải trả, vốn chủ sở hữu.'),
                    _dongHuongDan('Loại doanh thu và thu nhập (đầu 5, 7): ',
                        'gồm tiền bán hàng, thu nhập khác.'),
                    _dongHuongDan('Loại chi phí (đầu 6, 8): ',
                        'gồm chi phí sản xuất, chi phí quản lý.'),
                    _dongHuongDan('Loại xác định kết quả kinh doanh (đầu 9): ',
                        'dùng vào cuối kỳ để tính lãi lỗ.'),
                    const SizedBox(height: 20),

                    // --- 2. Nguyên tắc ghi Nợ - Có ---
                    _tieuDeMucHuongDan(Icons.balance_rounded, Colors.green,
                        '2. Nguyên tắc ghi Nợ và Có'),
                    const SizedBox(height: 12),
                    _dongHuongDan('Tài sản (1, 2) và Chi phí (6, 8): ',
                        'tăng ghi bên Nợ, giảm ghi bên Có.'),
                    _dongHuongDan('Nguồn vốn (3, 4) và Doanh thu (5, 7): ',
                        'tăng ghi bên Có, giảm ghi bên Nợ.'),
                    const SizedBox(height: 20),

                    // --- 3. Cách định khoản giao dịch ---
                    _tieuDeMucHuongDan(Icons.edit_note_rounded, Colors.orange,
                        '3. Cách định khoản giao dịch'),
                    const SizedBox(height: 12),
                    _dongHuongDan('Bước 1 - Xác định đối tượng: ',
                        'giao dịch phát sinh liên quan đến những tài khoản nào.'),
                    _dongHuongDan('Bước 2 - Xác định biến động: ',
                        'từng tài khoản đó đang tăng hay giảm.'),
                    _dongHuongDan('Bước 3 - Lập bút toán: ',
                        'ghi một bên Nợ và một bên Có với số tiền bằng nhau.'),
                    const SizedBox(height: 24),

                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                          color: Colors.blueAccent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color:
                                  Colors.blueAccent.withValues(alpha: 0.25))),
                      child: const Row(children: [
                        Icon(Icons.lightbulb_outline_rounded,
                            color: Colors.blueAccent, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                'Dùng ô tìm kiếm phía trên để tra nhanh số hiệu hoặc tên tài khoản khi cần định khoản.',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontStyle: FontStyle.italic))),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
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
          backgroundColor: Theme.of(context).colorScheme.primary,
          actions: [
            IconButton(
              tooltip: 'Hướng dẫn sử dụng',
              icon: const Icon(Icons.help_outline_rounded, color: Colors.white),
              onPressed: _hienThiHuongDanSuDung,
            ),
          ]),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Column(
          children: [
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
                      fontWeight: FontWeight.bold, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500, fontSize: 13),
                  tabs: const [
                    Tab(text: 'Thông tư 99'),
                    Tab(text: 'Thông tư 24'),
                    Tab(text: 'Thông tư 133'),
                  ],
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
                    hintText: 'Tìm theo số hiệu hoặc tên tài khoản...',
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

                  final String tuKhoa = _tuKhoaTimKiem.trim().toLowerCase();
                  final bool dangTimKiem = tuKhoa.isNotEmpty;
                  final danhSachLoaiTK = dangTimKiem
                      ? snapshot.data!
                          .map((loai) => _locLoaiTaiKhoan(loai, tuKhoa))
                          .whereType<LoaiTaiKhoan>()
                          .toList()
                      : snapshot.data!;

                  if (dangTimKiem && danhSachLoaiTK.isEmpty) {
                    return const Center(
                        child: Text('Không tìm thấy tài khoản nào khớp.',
                            style: TextStyle(color: Colors.grey)));
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(8.0),
                    itemCount: danhSachLoaiTK.length,
                    itemBuilder: (context, index) {
                      final loai = danhSachLoaiTK[index];
                      return Card(
                        color: Theme.of(context).cardColor,
                        elevation: 3,
                        shadowColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                                : Colors.black26,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        child: ExpansionTile(
                          // Key gắn theo từ khóa: khi từ khóa đổi, ExpansionTile
                          // được coi là widget MỚI nên initiallyExpanded được
                          // áp dụng lại từ đầu -> tự mở nhánh có kết quả khớp.
                          key: ValueKey('${loai.tenLoai}_$tuKhoa'),
                          initiallyExpanded: dangTimKiem,
                          title: Text(loai.tenLoai,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color:
                                      Theme.of(context).colorScheme.primary)),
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
          ],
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
