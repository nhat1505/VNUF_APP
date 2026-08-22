import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/sync_service.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/bong_bong_chat.dart';

class NganHangBaiTapGVScreen extends StatefulWidget {
  final VoidCallback? onQuayLai;
  const NganHangBaiTapGVScreen({super.key, this.onQuayLai});
  @override
  State<NganHangBaiTapGVScreen> createState() => _NganHangBaiTapGVScreenState();
}

class _NganHangBaiTapGVScreenState extends State<NganHangBaiTapGVScreen>
    with SingleTickerProviderStateMixin {
  final _tieuDeController = TextEditingController();
  final _noiDungController = TextEditingController();
  final _searchController = TextEditingController();
  String _tuKhoaTimKiem = '';

  // Mỗi tab tương ứng 1-1 với DataBaseGiaLap.danhSachMonHocBaiTap. Nhãn tab
  // tách riêng để hiển thị gọn hơn tên môn đầy đủ (dùng trong dropdown của
  // form đăng bài).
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
    _tieuDeController.dispose();
    _noiDungController.dispose();
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _danhSachDaLoc {
    final String monHocDangChon = _monHocTheoTab[_tabController.index];
    var ds = DataBaseGiaLap.nganHangBaiTap
        .where((bt) => bt['monHoc'] == monHocDangChon)
        .toList();
    final tuKhoa = _tuKhoaTimKiem.trim().toLowerCase();
    if (tuKhoa.isNotEmpty) {
      ds = ds
          .where((bt) =>
              (bt['tieuDe'] ?? '').toString().toLowerCase().contains(tuKhoa))
          .toList();
    }
    return ds;
  }

  void _hienThiFormThemBai() {
    // Mặc định môn học được chọn sẵn theo tab hiện tại.
    String monHocDuocChon = _monHocTheoTab[_tabController.index];

    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => StatefulBuilder(
            builder: (context, setModalState) => ValueListenableBuilder<double>(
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
                                      child: const Icon(Icons.post_add,
                                          color: Colors.blueAccent, size: 24)),
                                  const SizedBox(width: 15),
                                  const Text('Đăng bài tập mới',
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5)),
                                ]),
                                const SizedBox(height: 25),
                                DropdownButtonFormField<String>(
                                  initialValue: monHocDuocChon,
                                  isExpanded: true,
                                  icon: const Icon(Icons.keyboard_arrow_down,
                                      color: Colors.blueAccent),
                                  decoration: InputDecoration(
                                    labelText: 'Môn học',
                                    prefixIcon: const Icon(Icons.menu_book,
                                        color: Colors.blueAccent),
                                    filled: true,
                                    fillColor: Theme.of(context).brightness ==
                                            Brightness.dark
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
                                  items: DataBaseGiaLap.danhSachMonHocBaiTap
                                      .map((monHoc) => DropdownMenuItem<String>(
                                          value: monHoc,
                                          child: Text(monHoc,
                                              overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (val) => setModalState(
                                      () => monHocDuocChon = val!),
                                ),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: _tieuDeController,
                                    label: 'Tiêu đề bài tập',
                                    icon: Icons.title),
                                const SizedBox(height: 16),
                                xayTruongNhapLieuHienDai(context,
                                    controller: _noiDungController,
                                    label: 'Nội dung nghiệp vụ / Câu hỏi',
                                    icon: Icons.description,
                                    maxLines: 4),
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
                                          if (_tieuDeController
                                                  .text.isNotEmpty &&
                                              _noiDungController
                                                  .text.isNotEmpty) {
                                            final dataMoi = {
                                              'id': taoIdDuyNhat('bt'),
                                              'monHoc': monHocDuocChon,
                                              'tieuDe':
                                                  _tieuDeController.text.trim(),
                                              'noiDung': _noiDungController.text
                                                  .trim(),
                                              'ngayTao':
                                                  '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}'
                                            };
                                            setState(() => DataBaseGiaLap
                                                .nganHangBaiTap
                                                .insert(0, dataMoi));
                                            DataBaseGiaLap.luuVaoBoNho(
                                                'bai_tap');
                                            SyncService.themVaoHangDoi(
                                                'INSERT_BAI_TAP', dataMoi);

                                            _tieuDeController.clear();
                                            _noiDungController.clear();
                                            Navigator.pop(context);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'Đã đăng bài tập thành công!')));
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
                                        child: const Text('Đăng bài',
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16))))
                              ]))),
                    )))).then((_) {
      // Không dispose các controller ở đây vì chúng được tái sử dụng xuyên
      // suốt vòng đời màn hình (giữ ở State, không tạo mới mỗi lần mở form).
    });
  }

  Future<bool?> _xacNhanXoa(BuildContext context) {
    return showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Xác nhận xóa',
                    style: TextStyle(color: Colors.red)),
                content: const Text(
                    'Thầy/Cô có chắc chắn muốn xóa bài tập này khỏi hệ thống không?'),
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

  void _thucHienXoa(Map<String, dynamic> bt) {
    setState(() => DataBaseGiaLap.nganHangBaiTap.remove(bt));
    DataBaseGiaLap.luuVaoBoNho('bai_tap');
    if (bt['id'] != null) {
      SyncService.themVaoHangDoi('DELETE_BAI_TAP', bt);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã xóa bài tập!')));
  }

  @override
  Widget build(BuildContext context) {
    final danhSachDaLoc = _danhSachDaLoc;
    return Scaffold(
        appBar: AppBar(
            leading: widget.onQuayLai != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: widget.onQuayLai)
                : null,
            title: const Text('Ngân hàng bài tập',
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
              child: danhSachDaLoc.isEmpty
                  ? Center(
                      child: Text(
                          _tuKhoaTimKiem.trim().isNotEmpty
                              ? 'Không tìm thấy bài tập nào khớp.'
                              : 'Chưa có bài tập nào cho môn này. Hãy bấm nút + để thêm nhé!',
                          style: const TextStyle(color: Colors.grey)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
                      itemCount: danhSachDaLoc.length,
                      itemBuilder: (context, index) {
                        final bt = danhSachDaLoc[index];
                        return Dismissible(
                            key: Key(bt.hashCode.toString() + index.toString()),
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
                            onDismissed: (direction) => _thucHienXoa(bt),
                            child: Card(
                                color: Theme.of(context).cardColor,
                                elevation: 3,
                                shadowColor: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.2)
                                    : Colors.black26,
                                margin: const EdgeInsets.only(bottom: 15),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                child: ListTile(
                                    onLongPress: () async {
                                      bool? dongY = await _xacNhanXoa(context);
                                      if (dongY == true) _thucHienXoa(bt);
                                    },
                                    leading: const CircleAvatar(
                                        backgroundColor: Colors.orange,
                                        child: Icon(Icons.assignment,
                                            color: Colors.white)),
                                    title: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          sttBadge(index + 1),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(bt['tieuDe'] ?? '',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold))),
                                        ]),
                                    subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 5),
                                          if (bt['monHoc'] != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 4),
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
                                          Text(bt['noiDung'] ?? ''),
                                          const SizedBox(height: 5),
                                          Text('Ngày đăng: ${bt['ngayTao']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                  fontStyle: FontStyle.italic))
                                        ]))));
                      }),
            ),
          ]),
        ),
        floatingActionButton: boSungKhoangCachFAB(
            context,
            FloatingActionButton(
                onPressed: _hienThiFormThemBai,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: const Icon(Icons.add, color: Colors.white)),
            coThanhDieuHuongDuoi: widget.onQuayLai != null));
  }
}

// ==========================================
// 10. MÀN HÌNH QUẢN LÝ CẨM NANG (GIẢNG VIÊN)
// ==========================================
