import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/moi_truong.dart';
import '../core/dich_vu_thong_bao_fcm.dart';
import '../core/database_gia_lap.dart' show dangXuat;
import '../core/ket_sat_bao_mat.dart';
import '../widgets/khung_chat_modal.dart' show xoaChatTrenMay;
import 'bao_loi_ban_test.dart';
import 'chinh_sach_bao_mat.dart';
import 'dieu_khoan_su_dung.dart';
import 'yeu_cau_xoa_tai_khoan_quan_tri.dart';

class CaiDatBanTest extends StatefulWidget {
  const CaiDatBanTest({super.key, this.taiKhoan, this.suaHoSo});
  final String? taiKhoan;
  final VoidCallback? suaHoSo;

  @override
  State<CaiDatBanTest> createState() => _CaiDatBanTestState();
}

class _CaiDatBanTestState extends State<CaiDatBanTest> {
  late final prefs = SharedPreferences.getInstance();
  String? capNhat;
  bool dangKiemTra = false;
  bool dangXuLyXoaTaiKhoan = false;

  Future<void> quanLyXoaTaiKhoan() async {
    if (dangXuLyXoaTaiKhoan) return;
    if (Supabase.instance.client.auth.currentUser == null) {
      await thongTin('Yêu cầu xóa tài khoản',
          'Hãy đăng xuất rồi đăng nhập lại khi có mạng để xác thực tài khoản trước khi gửi yêu cầu. Nếu không vào được ứng dụng, liên hệ $emailHoTroTest.');
      return;
    }
    setState(() => dangXuLyXoaTaiKhoan = true);
    try {
      final client = Supabase.instance.client;
      final raw = await client.rpc('my_account_deletion_request')
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final request = raw is Map ? Map<String, dynamic>.from(raw) : null;
      final status = request?['status']?.toString();
      final pending = status == 'requested';
      final deadline = DateTime.tryParse(request?['delete_after']?.toString() ?? '')
          ?.toLocal();
      final dateText = deadline == null
          ? 'sau 30 ngày'
          : '${deadline.day.toString().padLeft(2, '0')}/${deadline.month.toString().padLeft(2, '0')}/${deadline.year}';
      if (status == 'processing' || status == 'failed') {
        await thongTin('Đang xử lý yêu cầu xóa',
            'Thời hạn giữ dữ liệu đã qua. Hệ thống đang xử lý yêu cầu; nếu cần hỗ trợ, liên hệ $emailHoTroTest.');
        return;
      }
      if (pending && deadline != null && !deadline.isAfter(DateTime.now())) {
        await thongTin('Đã hết thời hạn hủy',
            'Yêu cầu xóa đã qua 30 ngày và đang chờ hệ thống xử lý. Liên hệ $emailHoTroTest nếu cần hỗ trợ.');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(pending ? 'Hủy yêu cầu xóa?' : 'Yêu cầu xóa tài khoản?'),
          content: Text(pending
              ? 'Yêu cầu xóa đang chờ xử lý tới $dateText. Bạn có thể hủy trước ngày này và tiếp tục dùng tài khoản.'
              : 'Xác nhận yêu cầu xóa tài khoản? Bạn sẽ được đăng xuất ngay. Tài khoản và dữ liệu được giữ 30 ngày để bạn có thể đăng nhập lại và chọn kích hoạt. Sau hạn đó, yêu cầu được xử lý xóa. Dữ liệu bắt buộc giữ theo quy định sẽ được thông báo riêng.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Đóng')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: Text(pending ? 'Hủy yêu cầu' : 'Xác nhận xóa')),
          ],
        ),
      );
      if (confirmed != true) return;
      if (pending) {
        final cancelled = await client.rpc('cancel_account_deletion')
            .timeout(const Duration(seconds: 12));
        if (cancelled != true) throw StateError('Cannot cancel');
        if (mounted) await thongTin('Yêu cầu xóa tài khoản', 'Đã hủy yêu cầu.');
      } else {
        final result = await client.rpc('request_account_deletion')
            .timeout(const Duration(seconds: 12));
        if (result is! Map || result['status'] != 'requested') {
          throw StateError('Deletion request not recorded');
        }
        try {
          final id = widget.taiKhoan;
          if (id != null) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('xoa_dang_cho_$id', true);
          }
          await KetSatBaoMat.xoa('is_saved_password');
          await KetSatBaoMat.xoa('saved_password');
          await KetSatBaoMat.xoa('saved_username');
          await KetSatBaoMat.xoa('saved_role');
        } catch (_) {
          // Yêu cầu đã được máy chủ ghi nhận; vẫn phải đăng xuất.
        }
        if (mounted) await dangXuat(context);
      }
    } catch (_) {
      if (mounted) {
        await thongTin('Chưa gửi được yêu cầu',
            'Kiểm tra mạng và thử lại. Nếu vẫn lỗi, liên hệ $emailHoTroTest để được hỗ trợ.');
      }
    } finally {
      if (mounted) setState(() => dangXuLyXoaTaiKhoan = false);
    }
  }

  Future<void> thongTin(String title, String body,
      {bool saoChep = false}) async {
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(child: SelectableText(body)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng')),
                if (saoChep)
                  FilledButton(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: body));
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text(
                                  'Đã sao chép. Bạn có thể gửi nội dung cho quản trị viên.')));
                        }
                      },
                      child: const Text('Sao chép')),
              ],
            ));
  }

  Future<void> guiEmail(String tieuDe, String noiDung) async {
    final uri = Uri(
      scheme: 'mailto',
      path: emailHoTroTest,
      query:
          'subject=${Uri.encodeComponent(tieuDe)}&body=${Uri.encodeComponent(noiDung)}',
    );
    try {
      if (await launchUrl(uri)) return;
    } catch (_) {
      // Thiết bị chưa có ứng dụng email: giữ mẫu tin để người dùng sao chép.
    }
    if (mounted) {
      await thongTin('Gửi tới $emailHoTroTest', noiDung, saoChep: true);
    }
  }

  Future<void> kiemTra() async {
    setState(() => dangKiemTra = true);
    String ketQua;
    try {
      final rows = await Supabase.instance.client
          .from('thong_bao_nha_phat_hanh')
          .select('tieu_de,noi_dung')
          .ilike('tieu_de', 'VNUF v%')
          .order('created_at', ascending: false)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      ketQua = rows.isEmpty
          ? 'Chưa có thông báo phiên bản trên máy chủ thử nghiệm.'
          : "${rows.first['tieu_de']}\n${rows.first['noi_dung'] ?? ''}";
    } catch (_) {
      ketQua = 'Chưa đọc được thông báo phiên bản từ máy chủ thử nghiệm.';
    }
    if (mounted) {
      setState(() {
        capNhat = ketQua;
        dangKiemTra = false;
      });
    }
  }

  Future<void> xoaChat() async {
    final id = widget.taiKhoan;
    if (id == null) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Xóa lịch sử trò chuyện?'),
              content: const Text(
                  'Các tin nhắn và ảnh chat của tài khoản này trên thiết bị sẽ bị xóa.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Hủy')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Xóa')),
              ],
            ));
    if (ok != true) return;
    try {
      await xoaChatTrenMay(id);
      if (mounted) {
        await thongTin('Lịch sử trò chuyện', 'Đã xóa lịch sử trên thiết bị.');
      }
    } catch (_) {
      if (mounted) {
        await thongTin('Lịch sử trò chuyện',
            'Chưa xóa được toàn bộ lịch sử. Hãy thử lại.');
      }
    }
  }

  Widget bieuTuong(IconData icon) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: primary, size: 22),
    );
  }

  Widget nhom(String title, List<Widget> children) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(5, 0, 0, 12),
          child: Text(title,
              style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7))),
        ),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: theme.cardColor,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(
                color: theme.colorScheme.primary.withValues(alpha: 0.1)),
          ),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                const Divider(height: 1, indent: 72, endIndent: 16),
            ],
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.taiKhoan;
    return Scaffold(
        appBar: AppBar(
          title: const Text('Cài đặt'),
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          foregroundColor: Theme.of(context).colorScheme.primary,
          elevation: 0,
        ),
        body: SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                children: [
              nhom('Quyền riêng tư', [
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.privacy_tip_outlined),
                    title: const Text('Chính sách bảo mật'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const ChinhSachBaoMat()))),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.description_outlined),
                    title: const Text('Điều khoản sử dụng'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const DieuKhoanSuDung()))),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.badge_outlined),
                    title: const Text('Quản lý dữ liệu cá nhân'),
                    subtitle: Text(id == null
                        ? 'Đăng nhập để xem và sửa hồ sơ'
                        : 'Xem và sửa hồ sơ của bạn'),
                    trailing: widget.suaHoSo == null
                        ? null
                        : const Icon(Icons.chevron_right),
                    onTap: widget.suaHoSo),
              ]),
              nhom('Tùy chọn dữ liệu', [
                FutureBuilder<SharedPreferences>(
                    future: prefs,
                    builder: (context, snap) {
                      final p = snap.data;
                      return Column(children: [
                        SwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 5),
                            secondary: bieuTuong(Icons.auto_awesome_outlined),
                            title: const Text('Cho phép Trợ lý AI xử lý nội dung chat và ảnh'),
                            subtitle: Text(id == null
                                ? 'Đăng nhập để chọn quyền cho tài khoản'
                                : 'Gửi tới dịch vụ AI của Google; tránh thông tin nhạy cảm'),
                            value: id != null &&
                                (p?.getBool('cho_phep_ai_$id') ?? false),
                            onChanged: id == null || p == null
                                ? null
                                : (v) async {
                                    await p.setBool('cho_phep_ai_$id', v);
                                    if (mounted) setState(() {});
                                  }),
                        const Divider(height: 1, indent: 72, endIndent: 16),
                        ValueListenableBuilder<String>(
                            valueListenable: DichVuThongBaoFcm.trangThai,
                            builder: (context, status, _) => SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 5),
                                  secondary: bieuTuong(Icons.notifications_outlined),
                                  title: const Text('Thông báo khi đang mở app'),
                                  subtitle: Text('Thông báo đẩy: $status'),
                                  value: p?.getBool('thong_bao_trong_app') ?? true,
                                  onChanged: p == null
                                      ? null
                                      : (v) async {
                                          await p.setBool('thong_bao_trong_app', v);
                                          if (mounted) setState(() {});
                                        })),
                      ]);
                    }),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.delete_sweep_outlined),
                    title: const Text('Xóa lịch sử trò chuyện'),
                    trailing:
                        id == null ? null : const Icon(Icons.chevron_right),
                    onTap: id == null ? null : xoaChat),
                if (id?.startsWith('owner_') != true) ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.person_remove_outlined),
                    title: const Text('Yêu cầu xóa tài khoản'),
                    subtitle: const Text('Giữ dữ liệu 30 ngày; có thể hủy yêu cầu'),
                    trailing:
                        id == null ? null : const Icon(Icons.chevron_right),
                    onTap: id == null || dangXuLyXoaTaiKhoan
                        ? null : quanLyXoaTaiKhoan),
                if (id?.startsWith('owner_') == true)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.manage_accounts_outlined),
                    title: const Text('Xử lý yêu cầu xóa của người dùng'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const YeuCauXoaTaiKhoanQuanTri())),
                  ),
              ]),
              nhom('Thông tin ứng dụng', [
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.school_outlined),
                    title: Text(laBanTest ? 'VNUF · Bản thử nghiệm' : 'VNUF'),
                    subtitle: const Text(
                        'Ứng dụng hỗ trợ học tập và thực tập\nPhiên bản $phienBanTest')),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.system_update_outlined),
                    title: const Text('Kiểm tra cập nhật'),
                    subtitle: Text(dangKiemTra
                        ? 'Đang kiểm tra…'
                        : capNhat ??
                            'Xem thông báo phiên bản từ nhà phát hành'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: dangKiemTra ? null : kiemTra),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.bug_report_outlined),
                    title: const Text('Báo cáo lỗi'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final sent = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => BaoLoiBanTest(taiKhoan: id)));
                      if (!context.mounted || sent != true) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Đã gửi báo lỗi. Hệ thống tự gắn tài khoản đã xác thực.'),
                      ));
                    }),
                ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    leading: bieuTuong(Icons.mail_outline),
                    title: const Text('Liên hệ nhà phát triển'),
                    subtitle: const Text(emailHoTroTest),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => guiEmail('Hỗ trợ VNUF',
                        'Tôi đang dùng VNUF ${laBanTest ? 'bản test' : 'chính thức'} $phienBanTest và cần hỗ trợ về …')),
              ]),
            ])));
  }
}
