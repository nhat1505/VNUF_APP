import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/moi_truong.dart';
import '../widgets/khung_chat_modal.dart' show xoaChatTrenMay;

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

  Widget nhom(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(color: Theme.of(context).colorScheme.primary)));

  @override
  Widget build(BuildContext context) {
    final id = widget.taiKhoan;
    return Scaffold(
        appBar: AppBar(title: const Text('Cài đặt bản test')),
        body: SafeArea(
            child: ListView(children: [
          nhom('Quyền riêng tư'),
          ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Chính sách bảo mật'),
              onTap: () => thongTin('Dữ liệu trên bản test',
                  'Tùy chọn và lịch sử trò chuyện được lưu trên thiết bị. Hồ sơ tài khoản, email khôi phục, số điện thoại nếu bạn nhập, bài tập và nhật ký thực tập được lưu tại dự án VNUF-security-test. Khi bạn cho phép dùng trợ lý AI, nội dung trò chuyện và ảnh đính kèm có thể được chuyển tới Gemini.')),
          ListTile(
              title: const Text('Điều khoản sử dụng'),
              onTap: () => thongTin('Điều khoản bản thử nghiệm',
                  'Dùng dữ liệu mẫu để thử các chức năng học tập. Chỉ tải lên nội dung bạn có quyền chia sẻ. Kiểm tra lại câu trả lời của AI trước khi sử dụng trong bài làm.')),
          ListTile(
              title: const Text('Quản lý dữ liệu cá nhân'),
              subtitle: Text(id == null
                  ? 'Đăng nhập để xem và sửa hồ sơ'
                  : 'Xem và sửa hồ sơ của bạn'),
              onTap: widget.suaHoSo),
          FutureBuilder<SharedPreferences>(
              future: prefs,
              builder: (context, snap) {
                final p = snap.data;
                return Column(children: [
                  SwitchListTile(
                      title: const Text('Cho phép dùng trợ lý AI'),
                      subtitle: Text(id == null
                          ? 'Đăng nhập để chọn quyền cho tài khoản'
                          : 'Gửi nội dung chat và ảnh đã chọn tới Gemini'),
                      value: id != null &&
                          (p?.getBool('cho_phep_ai_$id') ?? false),
                      onChanged: id == null || p == null
                          ? null
                          : (v) async {
                              await p.setBool('cho_phep_ai_$id', v);
                              if (mounted) setState(() {});
                            }),
                  SwitchListTile(
                      title: const Text('Thông báo khi đang mở app'),
                      value: p?.getBool('thong_bao_trong_app') ?? true,
                      onChanged: p == null
                          ? null
                          : (v) async {
                              await p.setBool('thong_bao_trong_app', v);
                              if (mounted) setState(() {});
                            }),
                ]);
              }),
          ListTile(
              title: const Text('Xóa lịch sử trò chuyện'),
              onTap: id == null ? null : xoaChat),
          ListTile(
              title: const Text('Yêu cầu xóa tài khoản'),
              subtitle: const Text('Gửi yêu cầu tới $emailHoTroTest'),
              onTap: id == null
                  ? null
                  : () => guiEmail('Yêu cầu xóa tài khoản VNUF test',
                      'Tôi muốn xóa tài khoản $id và dữ liệu liên quan trên VNUF bản test. Vui lòng hướng dẫn tôi xác nhận yêu cầu.')),
          nhom('Thông tin ứng dụng'),
          const ListTile(
              leading: Icon(Icons.school_outlined),
              title: Text('VNUF · Bản thử nghiệm'),
              subtitle: Text(
                  'Ứng dụng hỗ trợ học tập và thực tập\nPhiên bản $phienBanTest')),
          ListTile(
              title: const Text('Kiểm tra cập nhật'),
              subtitle: Text(dangKiemTra
                  ? 'Đang kiểm tra…'
                  : capNhat ?? 'Xem thông báo phiên bản từ nhà phát hành'),
              onTap: dangKiemTra ? null : kiemTra),
          ListTile(
              title: const Text('Báo cáo lỗi'),
              onTap: () => guiEmail('Báo lỗi VNUF test $phienBanTest',
                  'VNUF bản test $phienBanTest\nThiết bị của tôi: …\nCác bước gặp lỗi: …\nKết quả mong muốn: …')),
          ListTile(
              title: const Text('Liên hệ nhà phát triển'),
              subtitle: const Text(emailHoTroTest),
              onTap: () => guiEmail('Hỗ trợ VNUF test',
                  'Tôi đang dùng VNUF bản test $phienBanTest và cần hỗ trợ về …')),
        ])));
  }
}
