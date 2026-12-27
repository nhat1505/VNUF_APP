import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_state.dart';
import '../core/dich_vu_thong_ke_test.dart';
import '../core/tien_ich_bao_mat.dart';
import '../widgets/khung_chat_modal.dart';
import '../widgets/thanh_dieu_huong.dart';
import '../widgets/hieu_ung_trang_chu.dart';
import '../widgets/chu_vnuf_hieu_ung.dart';
import '../widgets/vung_cuon_co_lam_moi.dart';
import 'dang_nhap/trang_dang_nhap.dart';

/// Chỉ tài khoản có app_profiles.role = owner được máy chủ trả yêu cầu.
class QuanTriBanTest extends StatefulWidget {
  const QuanTriBanTest({super.key});

  @override
  State<QuanTriBanTest> createState() => _QuanTriBanTestState();
}

class _QuanTriBanTestState extends State<QuanTriBanTest> {
  bool get _isProduction =>
      supabaseUrl == 'https://ocuqykkbohdkvbndutlc.supabase.co';

  bool _dangTai = false;
  List<Map<String, dynamic>> _yeuCau = [];
  Map<String, dynamic>? _tongQuan;
  String? _loiThongKe;
  bool _dangTaiThongKe = false;
  String _timNguoiDung = '';
  String _vaiTroNguoiDung = 'all';
  Map<String, String> _tenTheoMsv = const {};
  String _timBaoLoi = '';
  final _timNguoiDungController = TextEditingController();
  final _timBaoLoiController = TextEditingController();
  int _tab = 2;
  int _vnufHieuUngLan = 0;
  static const double _khoangVuotDeAn = 80.0;
  double _tienDoAnThanhTab = 0.0;
  bool _dangKeoTayThanhTab = false;

  @override
  void initState() {
    super.initState();
    _taiYeuCau();
    _taiThongKe();
    _napTenSinhVien();
    ghiNhanMoUngDung();
  }

  @override
  void dispose() {
    _timNguoiDungController.dispose();
    _timBaoLoiController.dispose();
    super.dispose();
  }

  Future<void> _taiThongKe() async {
    if (_dangTaiThongKe) return;
    setState(() => _dangTaiThongKe = true);
    try {
      final data = await taiThongKeQuanTri();
      if (!mounted) return;
      setState(() {
        _tongQuan = data;
        _loiThongKe = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loiThongKe =
          'Chưa tải được thống kê. Kiểm tra migration và quyền quản trị.');
    } finally {
      if (mounted) setState(() => _dangTaiThongKe = false);
    }
  }

  Future<void> _lamMoi() async {
    setState(() => _vnufHieuUngLan++);
    await Future.wait([_taiThongKe(), _taiYeuCau()]);
  }

  bool _xuLyCuonDoiThanhTab(ScrollNotification thongBao) {
    if (thongBao.metrics.axis != Axis.vertical) return false;
    if (thongBao is ScrollUpdateNotification) {
      if (thongBao.dragDetails == null) return false;
      final delta = thongBao.scrollDelta ?? 0;
      if (delta == 0) return false;
      setState(() {
        _dangKeoTayThanhTab = true;
        _tienDoAnThanhTab =
            (_tienDoAnThanhTab + delta / _khoangVuotDeAn).clamp(0.0, 1.0);
      });
    } else if (thongBao is ScrollEndNotification) {
      if (!_dangKeoTayThanhTab) return false;
      setState(() {
        _dangKeoTayThanhTab = false;
        _tienDoAnThanhTab = _tienDoAnThanhTab > 0.5 ? 1.0 : 0.0;
      });
    }
    return false;
  }

  void _chuyenTab(int index) {
    if (_tab == index) return;
    setState(() {
      _tab = index;
      _dangKeoTayThanhTab = false;
      _tienDoAnThanhTab = 0;
    });
  }

  int _so(String key) => (_tongQuan?[key] as num?)?.toInt() ?? 0;
  String _giaTriThongKe(String key) =>
      _tongQuan?[key] is num ? '${_so(key)}' : '—';

  Future<void> _napTenSinhVien() async {
    try {
      final raw =
          await rootBundle.loadString('assets/data/tai_khoan_sinh_vien.json');
      final rows = jsonDecode(raw);
      if (rows is! List) return;
      final names = <String, String>{};
      for (final row in rows.whereType<Map>()) {
        final id = row['ma_sinh_vien']?.toString().trim() ?? '';
        final name = row['ho_va_ten']?.toString().trim() ?? '';
        if (id.isNotEmpty && name.isNotEmpty) names[id] = name;
      }
      if (mounted) setState(() => _tenTheoMsv = names);
    } catch (_) {
      // Tên chỉ bổ sung cho danh sách; mã tài khoản vẫn đến từ máy chủ.
    }
  }

  String _nhanVaiTro(String? role) => switch (role) {
        'student' => 'Sinh viên',
        'teacher' => 'Giảng viên',
        'owner' => 'Quản trị viên',
        _ => 'Chưa xác định',
      };

  String _nhanTrangThai(String? status) => switch (status) {
        'active' => 'Có thể đăng nhập',
        'locked' => 'Đã khóa sau nhiều lần nhập sai',
        'suspended' => 'Tạm ngưng',
        'pending' => 'Chờ kích hoạt',
        _ => 'Chưa xác định',
      };

  String _ngayGio(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Chưa ghi nhận';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.hour)}:${two(date.minute)} ${two(date.day)}/${two(date.month)}/${date.year}';
  }

  Future<void> _moAi({bool phanTich = false}) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      _thongBao('Hãy đăng nhập tài khoản quản trị để dùng AI.');
      return;
    }
    final hoatDong7Ngay = _tongQuan?['recent_users'] is num
        ? '${_so('recent_users')} người mở app trong 7 ngày.'
        : 'Chưa có dữ liệu người mở app trong 7 ngày.';
    final baoLoi = _tongQuan?['open_reports'] is num
        ? '${_so('open_reports')} báo lỗi chưa xử lý.'
        : 'Chưa có dữ liệu báo lỗi đã xác thực.';
    final summary = phanTich && _tongQuan != null
        ? 'Hãy phân tích số liệu tổng hợp của app VNUF: '
            '${_so('total_users')} tài khoản đã đăng ký, '
            '${_so('students')} sinh viên, ${_so('teachers')} giảng viên. '
            '$hoatDong7Ngay $baoLoi '
            'Nêu giới hạn của dữ liệu và 3 việc nên ưu tiên.'
        : null;
    await moKhungChat(context,
        taiKhoan: 'owner_$userId',
        tenHienThi: 'Quản trị viên',
        cauHoiGoiY: summary,
        systemPromptTuyChinh:
            'Bạn là trợ lý phân tích vận hành VNUF. Chỉ dùng số liệu '
            'tổng hợp mà quản trị viên gửi, không suy đoán hành vi hay danh tính '
            'của từng người. Phân biệt dữ liệu quan sát với giả định. Trả lời '
            'ngắn gọn bằng tiếng Việt và đề xuất hành động thực tế.');
  }

  List<Map<String, dynamic>> _ds(String key) =>
      (_tongQuan?[key] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _doiTrangThaiBaoLoi(Map<String, dynamic> row) async {
    final id = row['id']?.toString();
    if (id == null) return;
    final next = row['status'] == 'open' ? 'resolved' : 'open';
    try {
      final ok = await Supabase.instance.client.rpc('owner_set_report_status',
          params: {'p_report_id': id, 'p_status': next});
      if (ok != true) throw StateError('Không tìm thấy báo lỗi');
      await _taiThongKe();
    } catch (_) {
      _thongBao('Chưa cập nhật được trạng thái báo lỗi.');
    }
  }

  Future<void> _taiYeuCau() async {
    if (_dangTai) return;
    if (_isProduction) {
      if (mounted) setState(() => _yeuCau = []);
      return;
    }
    setState(() => _dangTai = true);
    final result = await goiEdgeFunctionTaiKhoan({
      'action': 'danh_sach_khoi_phuc',
    });
    if (!mounted) return;
    setState(() {
      _dangTai = false;
      if (result?['yeu_cau'] is List) {
        _yeuCau = (result!['yeu_cau'] as List)
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      }
    });
    if (result?['yeu_cau'] is! List) {
      _thongBao('Chưa tải được yêu cầu. Kiểm tra mạng và quyền quản trị.');
    }
  }

  void _thongBao(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _xuLy(Map<String, dynamic> row, String action) async {
    final requestId = row['id'];
    if (requestId is! String) return;
    final result = await goiEdgeFunctionTaiKhoan({
      'action': action,
      'request_id': requestId,
    });
    if (!mounted) return;
    if (result?['thanh_cong'] != true) {
      _thongBao('Chưa xử lý được yêu cầu. Hãy tải lại danh sách.');
      return;
    }
    if (action == 'tu_choi_khoi_phuc') {
      _thongBao('Đã từ chối yêu cầu.');
    } else {
      final code = result?['ma']?.toString();
      final email = result?['email_khoi_phuc']?.toString();
      if (code == null || email == null) {
        _thongBao('Máy chủ chưa trả mã. Hãy tải lại danh sách.');
        return;
      }
      await _hienThiMa(row['account_id'].toString(), email, code);
    }
    await _taiYeuCau();
  }

  Future<void> _hienThiMa(String accountId, String email, String code) async {
    final message =
        'Mã đặt lại mật khẩu VNUF test cho tài khoản $accountId: $code. '
        'Mã dùng một lần và hết hạn sau 10 phút. Nếu bạn không yêu cầu, hãy bỏ qua email này.';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mã chỉ hiển thị một lần'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gửi tới email khôi phục: $email'),
            const SizedBox(height: 12),
            SelectableText(code,
                style: Theme.of(dialogContext).textTheme.headlineMedium),
            const SizedBox(height: 12),
            const Text('Hãy xác minh yêu cầu trước khi gửi mã. '
                'Sau khi đóng hộp thoại, hệ thống không hiện lại mã này.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: message));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              _thongBao('Đã sao chép nội dung để gửi bằng Gmail.');
            },
            child: const Text('Sao chép'),
          ),
          FilledButton(
            onPressed: () async {
              final uri = Uri(
                scheme: 'mailto',
                path: email,
                query:
                    'subject=${Uri.encodeComponent('Mã khôi phục VNUF test')}'
                    '&body=${Uri.encodeComponent(message)}',
              );
              try {
                if (await launchUrl(uri)) {
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  return;
                }
              } catch (_) {
                // Thiết bị không có ứng dụng email: dùng nút Sao chép.
              }
              _thongBao('Chưa mở được ứng dụng email. Hãy dùng Sao chép.');
            },
            child: const Text('Soạn email'),
          ),
        ],
      ),
    );
  }

  Future<void> _dangXuat() async {
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const TrangDangNhap()),
      (_) => false,
    );
  }

  Widget _theThongKe(
      IconData icon, String value, String label, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            foregroundDecoration:
                TrangTriLeDecoration(vien: true, hatGiong: label.hashCode),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: isDark ? Colors.white12 : Colors.white, width: 2),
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
              ],
            ),
            child: Column(children: [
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
                    color: Theme.of(context).colorScheme.primary, size: 22),
              ),
              const SizedBox(height: 12),
              Text(value,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                      height: 1.0)),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.blueGrey.shade400)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _loiTai() => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(_loiThongKe ?? 'Chưa có số liệu.',
            textAlign: TextAlign.center),
      );

  Widget _khungTrangChucNang({
    required String title,
    required Future<void> Function() onRefresh,
    required List<Widget> children,
  }) =>
      Scaffold(
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.primary,
          leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => _chuyenTab(2)),
          title: Text(title,
              style: const TextStyle(color: Colors.white, fontSize: 16)),
          actions: [
            IconButton(
                tooltip: 'Làm mới',
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: onRefresh),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(15, 15, 15, 110),
            children: children,
          ),
        ),
      );

  Widget _theDuLieu(Widget child) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      color: Theme.of(context).cardColor,
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 3,
      shadowColor: isDark ? primary.withValues(alpha: 0.2) : Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: primary.withValues(alpha: 0.3)),
      ),
      child: child,
    );
  }

  Widget _oTimKiem(String hint, TextEditingController controller,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: ValueListenableBuilder<double>(
          valueListenable: TrangThaiUngDung.glassBlurNotifier,
          builder: (context, blur, child) => ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.5), width: 1.2),
                ),
                child: child,
              ),
            ),
          ),
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: Icon(Icons.search,
                  color: Theme.of(context).colorScheme.primary),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear, color: Colors.grey),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      }),
              filled: false,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ),
      );

  Widget _hanhDong(IconData icon, String label, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        foregroundDecoration:
            TrangTriLeDecoration(vien: true, hatGiong: label.hashCode),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: isDark ? Colors.white12 : Colors.white, width: 1.5),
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
          ],
        ),
        child: Row(children: [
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
        ]),
      ),
    );
  }

  String _layCauChao() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Chào buổi sáng 👋';
    if (hour >= 12 && hour < 18) return 'Chào buổi chiều ☀️';
    return 'Chào buổi tối 🌙';
  }

  Widget _nutDauTrang(IconData icon, VoidCallback onTap) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2))),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      );

  Widget _trangChu() => VungCuonCoLamMoi(
        hieuUngNen: HieuUngTrangChu(hoatDong: _tab == 2),
        mauAccent: Theme.of(context).colorScheme.primary,
        onRefresh: _lamMoi,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          child: Column(children: [
            NenDauTrangLe(
              mau: Theme.of(context).colorScheme.primary,
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.only(
                      top: 50, left: 16, right: 16, bottom: 50),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(alignment: Alignment.center, children: [
                        Center(
                            child: ChuVNUFHieuUng(
                                key: ValueKey(_vnufHieuUngLan),
                                chu: 'VNUF',
                                fontSize: 22)),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _nutDauTrang(
                                  Icons.tune_rounded,
                                  () => hienThiCaiDat(context,
                                      'owner_${Supabase.instance.client.auth.currentUser?.id ?? ''}')),
                              const SizedBox(width: 10),
                              _nutDauTrang(Icons.bug_report_outlined,
                                  () => _chuyenTab(3)),
                            ]),
                      ]),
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
                        chu: 'QUẢN TRỊ VIÊN',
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
                    child: Row(children: [
                      _theThongKe(
                          Icons.people_outline,
                          _giaTriThongKe('total_users'),
                          'Tài khoản',
                          () => _chuyenTab(0)),
                      const SizedBox(width: 12),
                      _theThongKe(
                          Icons.school_outlined,
                          _giaTriThongKe('students'),
                          'Sinh viên',
                          () => _chuyenTab(1)),
                      const SizedBox(width: 12),
                      _theThongKe(
                          Icons.co_present_outlined,
                          _giaTriThongKe('teachers'),
                          'Giảng viên',
                          () => _chuyenTab(1)),
                    ]),
                  ),
                ),
              ]),
            ),
            if (_tongQuan?['data_scope'] == 'registered_legacy_and_auth')
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Đã tính ${_so('legacy_accounts')} tài khoản MSV/GV thiết lập mật khẩu. '
                  'Số người mở app 7 ngày và báo lỗi chưa được theo dõi trên bản chính.',
                ),
              ),
            if (_loiThongKe != null) _loiTai(),
            if (_dangTaiThongKe && _tongQuan == null)
              const Center(child: CircularProgressIndicator()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 12),
                    child: Row(children: [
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
                    ]),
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
                      _hanhDong(Icons.people_alt_outlined, 'Người dùng',
                          () => _chuyenTab(0)),
                      _hanhDong(Icons.analytics_outlined, 'Phân tích',
                          () => _chuyenTab(1)),
                      _hanhDong(Icons.bug_report_outlined, 'Báo lỗi',
                          () => _chuyenTab(3)),
                      _hanhDong(Icons.lock_reset_outlined, 'Khôi phục',
                          () => _chuyenTab(4)),
                      _hanhDong(
                          Icons.auto_awesome_outlined, 'Trợ lý AI', _moAi),
                      _hanhDong(
                          Icons.settings_outlined,
                          'Cài đặt',
                          () => hienThiCaiDat(context,
                              'owner_${Supabase.instance.client.auth.currentUser?.id ?? ''}')),
                      _hanhDong(Icons.logout_rounded, 'Đăng xuất', _dangXuat),
                    ],
                  ),
                ],
              ),
            ),
          ]),
        ),
      );

  Widget _trangNguoiDung() {
    final query = _timNguoiDung.trim().toLowerCase();
    final hasLegacyDirectory =
        _tongQuan?['directory_scope'] == 'registered_accounts';
    final users = _ds('users').where((row) {
      final accountId = row['account_id']?.toString() ?? '';
      final role = row['role']?.toString() ?? '';
      final name = _tenTheoMsv[accountId] ?? '';
      final matchesRole = _vaiTroNguoiDung == 'all' || role == _vaiTroNguoiDung;
      final matchesQuery = query.isEmpty ||
          '$accountId $name $role ${_nhanVaiTro(role)} ${row['status']} ${row['email']}'
              .toLowerCase()
              .contains(query);
      return matchesRole && matchesQuery;
    }).toList();
    return _khungTrangChucNang(
      title: 'Người dùng',
      onRefresh: _taiThongKe,
      children: [
        _oTimKiem('Tìm tên, MSV, email hoặc vai trò', _timNguoiDungController,
            (value) => setState(() => _timNguoiDung = value)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final (value, label) in const [
              ('all', 'Tất cả'),
              ('student', 'Sinh viên'),
              ('teacher', 'Giảng viên'),
              ('owner', 'Quản trị'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _vaiTroNguoiDung == value,
                onSelected: (_) => setState(() => _vaiTroNguoiDung = value),
              ),
          ],
        ),
        if (_tongQuan != null)
          Text(
              'Hiển thị ${users.length}/${_so('total_users')} tài khoản đã đăng ký.'),
        if (hasLegacyDirectory)
          const Text(
              'Tên sinh viên lấy từ danh sách có sẵn trong app. Số điện thoại được che bớt; tài khoản MSV cũ chưa lưu email hoặc lịch sử mở app.'),
        if (!hasLegacyDirectory &&
            _tongQuan?['data_scope'] == 'registered_legacy_and_auth')
          const Text(
              'Máy chủ đã tính tài khoản MSV/GV vào tổng, nhưng chưa trả các tài khoản đó trong danh sách.'),
        const SizedBox(height: 12),
        if (_tongQuan == null) _loiTai(),
        if (_tongQuan != null && users.isEmpty)
          const Center(child: Text('Không tìm thấy tài khoản phù hợp.')),
        for (final row in users) ...[
          _theDuLieu(Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(
                    row['role'] == 'teacher'
                        ? Icons.school_outlined
                        : row['role'] == 'owner'
                            ? Icons.admin_panel_settings_outlined
                            : Icons.person_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _tenTheoMsv[row['account_id']?.toString()] ??
                          _nhanVaiTro(row['role']?.toString()),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Text('Tài khoản/MSV: ${row['account_id'] ?? '—'}'),
                Text('Vai trò: ${_nhanVaiTro(row['role']?.toString())}'),
                Text(
                    'Trạng thái: ${_nhanTrangThai(row['status']?.toString())}'),
                Text(
                    'Nguồn: ${row['source'] == 'legacy' ? 'Đăng nhập MSV cũ' : 'Supabase Auth'}'),
                if (row['email'] != null)
                  Text('Email: ${row['email']}')
                else if (row['source'] == 'legacy')
                  const Text('Email: chưa lưu trên máy chủ cũ'),
                if (row['source'] == 'legacy')
                  Text('SĐT: ${row['phone_masked'] ?? 'Chưa cung cấp'}'),
                if (row['created_at'] != null)
                  Text('Tạo tài khoản: ${_ngayGio(row['created_at'])}'),
                Text('Lần mở app: ${_ngayGio(row['last_seen_at'])}'),
              ],
            ),
          )),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _trangPhanTich() {
    final total = _so('total_users');
    Widget dong(String title, int count) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$title: $count'),
          const SizedBox(height: 6),
          LinearProgressIndicator(
              value: total == 0 ? 0 : count / total,
              minHeight: 9,
              borderRadius: BorderRadius.circular(10)),
        ]));
    return _khungTrangChucNang(
      title: 'Phân tích người dùng',
      onRefresh: _taiThongKe,
      children: [
        Text(_tongQuan?['data_scope'] == 'registered_legacy_and_auth'
            ? 'Số liệu gồm tài khoản Auth và tài khoản MSV/GV đã thiết lập mật khẩu. Chưa có dữ liệu mở app trong 7 ngày.'
            : 'Số liệu lấy từ hồ sơ tài khoản bản test; “7 ngày qua” chỉ tính phiên app đã ghi nhận.'),
        const SizedBox(height: 20),
        if (_tongQuan == null)
          _loiTai()
        else ...[
          _theDuLieu(Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tổng tài khoản: $total',
                    style: Theme.of(context).textTheme.titleMedium),
                dong('Sinh viên', _so('students')),
                dong('Giảng viên', _so('teachers')),
                dong('Quản trị', _so('owners')),
                const Divider(),
                Text('Có thể đăng nhập: ${_giaTriThongKe('active_users')}'),
                Text(
                    'Đã mở app trong 7 ngày: ${_giaTriThongKe('recent_users')}'),
                Text('Báo lỗi chưa xử lý: ${_giaTriThongKe('open_reports')}'),
              ],
            ),
          )),
          FilledButton.icon(
              onPressed: () => _moAi(phanTich: true),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Nhờ AI phân tích số liệu tổng hợp')),
        ],
      ],
    );
  }

  Widget _trangBaoLoi() {
    final reports = _ds('reports').where((row) {
      final query = _timBaoLoi.trim().toLowerCase();
      if (query.isEmpty) return true;
      return '${row['account_id']} ${row['title']} ${row['description']}'
          .toLowerCase()
          .contains(query);
    }).toList();
    return _khungTrangChucNang(
      title: 'Báo lỗi',
      onRefresh: _taiThongKe,
      children: [
        _oTimKiem('Tìm tài khoản hoặc nội dung lỗi', _timBaoLoiController,
            (value) => setState(() => _timBaoLoi = value)),
        const Text(
            'Tài khoản được máy chủ xác thực và gắn vào báo cáo; không lấy từ nội dung người dùng tự nhập.'),
        const SizedBox(height: 12),
        if (_tongQuan == null) _loiTai(),
        if (_tongQuan != null && reports.isEmpty)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Không tìm thấy báo lỗi phù hợp.')),
        for (final row in reports)
          _theDuLieu(Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row['title']?.toString() ?? '',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                    'Tài khoản: ${row['account_id'] ?? ''} · ${row['role'] ?? ''}'),
                Text('Thời gian: ${_ngayGio(row['created_at'])}'),
                const SizedBox(height: 8),
                SelectableText(row['description']?.toString() ?? ''),
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _doiTrangThaiBaoLoi(row),
                      icon: Icon(row['status'] == 'open'
                          ? Icons.check_circle_outline
                          : Icons.replay_outlined),
                      label: Text(row['status'] == 'open'
                          ? 'Đánh dấu đã xử lý'
                          : 'Mở lại'),
                    )),
              ],
            ),
          )),
      ],
    );
  }

  Widget _trangKhoiPhuc() => _khungTrangChucNang(
        title: 'Duyệt khôi phục',
        onRefresh: _taiYeuCau,
        children: [
          const Text(
              'Chỉ tài khoản quản trị được duyệt và cấp mã. Hãy xác minh yêu cầu trước khi gửi mã cho sinh viên.'),
          const SizedBox(height: 8),
          const Text('Email hỗ trợ: $emailHoTroTest'),
          const SizedBox(height: 20),
          if (_dangTai) const Center(child: CircularProgressIndicator()),
          if (_isProduction)
            const Center(
                child: Text(
                    'Duyệt mã khôi phục MSV trên production sẽ có trong v0.9.2.')),
          if (!_isProduction && !_dangTai && _yeuCau.isEmpty)
            const Center(child: Text('Chưa có yêu cầu khôi phục.')),
          for (final row in _yeuCau)
            _theDuLieu(Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tài khoản: ${row['account_id'] ?? ''}',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text('Email: ${row['recovery_email'] ?? ''}'),
                  Text('Trạng thái: ${row['status'] ?? ''}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    if (row['status'] == 'pending')
                      FilledButton(
                          onPressed: () => _xuLy(row, 'duyet_khoi_phuc'),
                          child: const Text('Duyệt và tạo mã')),
                    if (row['status'] == 'issued')
                      OutlinedButton(
                          onPressed: () => _xuLy(row, 'cap_lai_ma_khoi_phuc'),
                          child: const Text('Cấp mã mới')),
                    TextButton(
                        onPressed: () => _xuLy(row, 'tu_choi_khoi_phuc'),
                        child: const Text('Từ chối')),
                  ]),
                ],
              ),
            )),
        ],
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _tab == 2,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _chuyenTab(2);
        },
        child: Scaffold(
          extendBody: true,
          body: NotificationListener<ScrollNotification>(
            onNotification: _xuLyCuonDoiThanhTab,
            child: IndexedStack(
              index: _tab,
              children: [
                _trangNguoiDung(),
                _trangPhanTich(),
                _trangChu(),
                _trangBaoLoi(),
                _trangKhoiPhuc()
              ],
            ),
          ),
          bottomNavigationBar: ThanhDieuHuongKinhMo(
              currentTab: _tab,
              tienDoAn: _tienDoAnThanhTab,
              dangKeoTay: _dangKeoTayThanhTab,
              danhSachIcon: const [
                Icons.people_outline,
                Icons.analytics_outlined,
                Icons.home_rounded,
                Icons.bug_report_outlined,
                Icons.lock_reset_outlined
              ],
              onChonTab: _chuyenTab),
          floatingActionButton: _tab == 2
              ? FloatingActionButton(
                  tooltip: 'Trợ lý AI',
                  onPressed: _moAi,
                  backgroundColor: Colors.orange.shade700,
                  elevation: 6,
                  child:
                      const Icon(Icons.smart_toy_rounded, color: Colors.white))
              : null,
        ),
      );
}
