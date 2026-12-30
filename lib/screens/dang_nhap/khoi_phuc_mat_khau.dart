import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/ket_sat_bao_mat.dart';
import '../../core/moi_truong.dart';
import '../../core/tien_ich_bao_mat.dart';

class KhoiPhucMatKhau extends StatefulWidget {
  const KhoiPhucMatKhau({super.key, this.maSinhVien = ''});

  final String maSinhVien;

  @override
  State<KhoiPhucMatKhau> createState() => _KhoiPhucMatKhauState();
}

class _KhoiPhucMatKhauState extends State<KhoiPhucMatKhau> {
  late final TextEditingController _msv =
      TextEditingController(text: widget.maSinhVien);
  final _email = TextEditingController();
  final _ma = TextEditingController();
  final _matKhau = TextEditingController();
  final _xacNhan = TextEditingController();
  bool _dangXuLy = false;
  bool _daGuiYeuCau = false;

  @override
  void dispose() {
    _msv.dispose();
    _email.dispose();
    _ma.dispose();
    _matKhau.dispose();
    _xacNhan.dispose();
    super.dispose();
  }

  void _bao(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _guiYeuCau() async {
    final msv = _msv.text.trim();
    final email = _email.text.trim();
    if (msv.isEmpty || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _bao('Nhập MSV và email khôi phục hợp lệ.');
      return;
    }
    setState(() => _dangXuLy = true);
    final result = await goiEdgeFunctionTaiKhoan({
      'action': 'yeu_cau_khoi_phuc',
      'tai_khoan': msv,
      'email_khoi_phuc': email,
    });
    if (!mounted) return;
    setState(() => _dangXuLy = false);
    if (result?['thanh_cong'] == true) {
      setState(() => _daGuiYeuCau = true);
      _bao('Nếu thông tin khớp, yêu cầu đã được gửi đến quản trị viên.');
    } else {
      _bao('Chưa gửi được yêu cầu. Kiểm tra kết nối rồi thử lại.');
    }
  }

  Future<void> _doiMatKhau() async {
    final msv = _msv.text.trim();
    final ma = _ma.text.trim();
    final password = _matKhau.text;
    if (msv.isEmpty || !RegExp(r'^\d{8}$').hasMatch(ma)) {
      _bao('Nhập MSV và mã gồm 8 chữ số.');
      return;
    }
    if (password.length < 6 ||
        password.length > 128 ||
        password == msv ||
        password != _xacNhan.text) {
      _bao('Mật khẩu cần 6–128 ký tự, khác MSV và trùng ô xác nhận.');
      return;
    }
    setState(() => _dangXuLy = true);
    final result = await goiEdgeFunctionTaiKhoan({
      'action': 'nhap_ma_khoi_phuc',
      'tai_khoan': msv,
      'ma': ma,
      'mat_khau_moi': password,
    });
    if (!mounted) return;
    setState(() => _dangXuLy = false);
    if (result?['thanh_cong'] == true) {
      await Supabase.instance.client.auth.signOut();
      await KetSatBaoMat.xoa('ai_session_$msv');
      await KetSatBaoMat.xoa('mat_khau_cua_$msv');
      await KetSatBaoMat.xoa('salt_cua_$msv');
      await KetSatBaoMat.xoa('is_saved_password');
      await KetSatBaoMat.xoa('saved_username');
      await KetSatBaoMat.xoa('saved_role');
      await KetSatBaoMat.xoa('saved_password');
      if (!mounted) return;
      _bao('Đã đổi mật khẩu. Hãy đăng nhập khi có mạng.');
      Navigator.pop(context);
    } else {
      _bao(
          'Mã sai, hết hạn hoặc đã dùng. Liên hệ quản trị viên nếu cần mã mới.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Khôi phục mật khẩu')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                  'Dành cho sinh viên đã hoàn tất đăng ký và lưu email khôi phục. '
                  'Quản trị viên duyệt yêu cầu và tự gửi mã qua email đó. Dịch vụ này miễn phí; ứng dụng không tự gửi email.'),
              const SizedBox(height: 16),
              TextField(
                controller: _msv,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'Mã sinh viên / tài khoản'),
              ),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                    labelText: 'Email khôi phục đã đăng ký'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _dangXuLy ? null : _guiYeuCau,
                child: const Text('Gửi yêu cầu cho quản trị viên'),
              ),
              if (_daGuiYeuCau) ...[
                const SizedBox(height: 8),
                const Text(
                    'Yêu cầu đang chờ duyệt. Mã có hiệu lực 10 phút kể từ lúc quản trị viên cấp. '
                    'Nếu chưa nhận mã, liên hệ $emailHoTroTest.'),
              ],
              const Divider(height: 36),
              const Text('Đã nhận mã?',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              TextField(
                controller: _ma,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(8)
                ],
                decoration: const InputDecoration(labelText: 'Mã 8 chữ số'),
              ),
              TextField(
                controller: _matKhau,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mật khẩu mới'),
              ),
              TextField(
                controller: _xacNhan,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Nhập lại mật khẩu mới'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _dangXuLy ? null : _doiMatKhau,
                child: const Text('Đổi mật khẩu'),
              ),
            ],
          ),
        ),
      );
}
