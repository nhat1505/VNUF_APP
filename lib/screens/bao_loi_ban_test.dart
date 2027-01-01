import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/moi_truong.dart';

class BaoLoiBanTest extends StatefulWidget {
  const BaoLoiBanTest({super.key, this.taiKhoan});
  final String? taiKhoan;

  @override
  State<BaoLoiBanTest> createState() => _BaoLoiBanTestState();
}

class _BaoLoiBanTestState extends State<BaoLoiBanTest> {
  final _tieuDe = TextEditingController();
  final _moTa = TextEditingController();
  bool _dangGui = false;

  @override
  void dispose() {
    _tieuDe.dispose();
    _moTa.dispose();
    super.dispose();
  }

  Future<void> _gui() async {
    final title = _tieuDe.text.trim();
    final description = _moTa.text.trim();
    if (title.length < 5 ||
        title.length > 120 ||
        description.length < 10 ||
        description.length > 2000) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tiêu đề cần 5–120 ký tự, mô tả cần 10–2000 ký tự.'),
      ));
      return;
    }
    setState(() => _dangGui = true);
    try {
      if (Supabase.instance.client.auth.currentUser == null) {
        // Đăng nhập giảng viên kiểu cũ chưa có JWT; email này là tự khai,
        // không xuất hiện trong thống kê lỗi đã xác thực của quản trị.
        final uri = Uri(
            scheme: 'mailto',
            path: emailHoTroTest,
            query: 'subject=${Uri.encodeComponent('Báo lỗi VNUF: $title')}'
                '&body=${Uri.encodeComponent('Tài khoản tự khai: ${widget.taiKhoan ?? 'chưa rõ'}\n\n$description')}');
        if (!await launchUrl(uri)) {
          throw Exception('Không mở được ứng dụng email');
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đã mở email. Hãy bấm Gửi trong ứng dụng email.'),
        ));
      } else {
        await Supabase.instance.client.from('app_error_reports').insert({
          'title': title,
          'description': description,
        }).timeout(const Duration(seconds: 12));
        if (!mounted) return;
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa gửi được báo lỗi. Kiểm tra mạng và thử lại.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _dangGui = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(laBanTest ? 'Báo lỗi bản test' : 'Báo lỗi')),
        body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Mô tả điều gì đã xảy ra',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
              'Nếu đã đăng nhập bằng Supabase, máy chủ sẽ tự gắn báo cáo với tài khoản của bạn. Không nhập mật khẩu hoặc mã khôi phục.'),
          const SizedBox(height: 20),
          TextField(
              controller: _tieuDe,
              maxLength: 120,
              decoration: const InputDecoration(
                  labelText: 'Tiêu đề lỗi', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
              controller: _moTa,
              maxLength: 2000,
              maxLines: 7,
              decoration: const InputDecoration(
                  labelText: 'Các bước gặp lỗi và kết quả thực tế',
                  border: OutlineInputBorder())),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: _dangGui ? null : _gui,
              icon: const Icon(Icons.send_outlined),
              label: Text(_dangGui ? 'Đang gửi…' : 'Gửi báo lỗi')),
        ])),
      );
}
