import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/moi_truong.dart';
import '../core/tien_ich_bao_mat.dart';
import 'dang_nhap/trang_dang_nhap.dart';

/// Chỉ tài khoản có app_profiles.role = owner được máy chủ trả yêu cầu.
class QuanTriBanTest extends StatefulWidget {
  const QuanTriBanTest({super.key});

  @override
  State<QuanTriBanTest> createState() => _QuanTriBanTestState();
}

class _QuanTriBanTestState extends State<QuanTriBanTest> {
  bool _dangTai = false;
  List<Map<String, dynamic>> _yeuCau = [];

  @override
  void initState() {
    super.initState();
    _taiYeuCau();
  }

  Future<void> _taiYeuCau() async {
    if (_dangTai) return;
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Quản trị · VNUF test'),
          actions: [
            IconButton(
              tooltip: 'Tải lại',
              onPressed: _dangTai ? null : _taiYeuCau,
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'Đăng xuất',
              onPressed: _dangXuat,
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _taiYeuCau,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Chỉ tài khoản quản trị được duyệt yêu cầu khôi phục. '
                  'Mã gửi cho sinh viên qua email khôi phục đã đăng ký.'),
              const SizedBox(height: 8),
              const Text('Email hỗ trợ: $emailHoTroTest'),
              const SizedBox(height: 20),
              if (_dangTai) const Center(child: CircularProgressIndicator()),
              if (!_dangTai && _yeuCau.isEmpty)
                const Center(child: Text('Chưa có yêu cầu khôi phục.')),
              for (final row in _yeuCau)
                Card(
                  child: Padding(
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
                              child: const Text('Duyệt và tạo mã'),
                            ),
                          if (row['status'] == 'issued')
                            OutlinedButton(
                              onPressed: () =>
                                  _xuLy(row, 'cap_lai_ma_khoi_phuc'),
                              child: const Text('Cấp mã mới'),
                            ),
                          TextButton(
                            onPressed: () => _xuLy(row, 'tu_choi_khoi_phuc'),
                            child: const Text('Từ chối'),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}
