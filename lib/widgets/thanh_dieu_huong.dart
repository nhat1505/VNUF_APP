import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/cai_dat_ban_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';
import '../core/ket_sat_bao_mat.dart';
import '../core/tien_ich_bao_mat.dart';
import '../screens/dang_nhap/trang_dang_nhap.dart';
import '../core/database_gia_lap.dart';
import 'khung_chat_modal.dart';
import 'cong_tac_long_lanh.dart';
import 'hieu_ung_trang_chu.dart' show dangCoTuyet;

// 70 px nội dung, 8 px mỗi cạnh và 12 px để thẻ cuộn không chạm thanh.
const double khoangTrongCuoiTrangCoThanhTab = 98;

class ThanhDieuHuongKinhMo extends StatelessWidget {
  final int currentTab;
  final List<IconData> danhSachIcon;
  final ValueChanged<int> onChonTab;
  // 0.0 = hiện đầy đủ, 1.0 = thụt xuống ẩn hẳn. Giá trị trung gian dùng khi
  // đang kéo tay để thanh BÁM SÁT đúng khoảng cách vuốt (giống Facebook),
  // không phải chỉ bật/tắt.
  final double tienDoAn;
  // true trong lúc ngón tay đang thực sự kéo trên màn hình -> thanh đi theo
  // tay tức thì (không animate). false khi vừa buông tay -> "chốt" mượt về
  // hẳn hiện hoặc hẳn ẩn bằng animation.
  final bool dangKeoTay;

  const ThanhDieuHuongKinhMo({
    super.key,
    required this.currentTab,
    required this.danhSachIcon,
    required this.onChonTab,
    this.tienDoAn = 0.0,
    this.dangKeoTay = false,
  });

  @override
  Widget build(BuildContext context) {
    final double an = tienDoAn.clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: an > 0.5,
      child: AnimatedSlide(
        // Kéo tay: bám theo ngay lập tức, không độ trễ. Buông tay: có
        // animation ngắn để thanh "chốt" mượt về đúng 1 trong 2 trạng thái.
        duration:
            dangKeoTay ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        // offset tính theo % chiều cao của chính widget này nên khi ẩn,
        // thanh sẽ trượt thụt xuống đúng bằng chiều cao của nó (khuất hẳn).
        offset: Offset(0, an * 1.4),
        child: AnimatedOpacity(
          duration:
              dangKeoTay ? Duration.zero : const Duration(milliseconds: 220),
          opacity: 1 - an,
          child: Container(
            color: Colors.transparent,
            padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).padding.bottom + 8,
                top: 8),
            child: ValueListenableBuilder<double>(
              valueListenable: TrangThaiUngDung.glassBlurNotifier,
              builder: (context, blurValue, child) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(35),
                  child: BackdropFilter(
                    filter:
                        ImageFilter.blur(sigmaX: blurValue, sigmaY: blurValue),
                    child: Container(
                      height: 70,
                      decoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.white.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(35),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            )
                          ]),
                      // LayoutBuilder để biết chiều rộng thực tế của thanh, từ đó
                      // chia đều thành từng "ô" cho mỗi icon - viên kính mờ (pill)
                      // trượt dựa theo đúng các ô này nên sẽ LƯỚT QUA vị trí của
                      // các icon nằm giữa khi bấm 1 tab ở xa, giống hệt tab bar
                      // Telegram, dù nội dung màn hình vẫn đổi tức thì như cũ.
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const double duongKinhVien = 52;
                          final double rongMoiO =
                              constraints.maxWidth / danhSachIcon.length;
                          final Color mauChinh =
                              Theme.of(context).colorScheme.primary;
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 380),
                                curve: Curves.easeInOutCubic,
                                left: rongMoiO * currentTab +
                                    (rongMoiO - duongKinhVien) / 2,
                                top: (70 - duongKinhVien) / 2,
                                child: Container(
                                  width: duongKinhVien,
                                  height: duongKinhVien,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: mauChinh,
                                    border: Border.all(
                                        color: const Color(0xFFD4AF37),
                                        width: 2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: mauChinh.withValues(alpha: 0.4),
                                        blurRadius: 15,
                                        spreadRadius: 3,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Row(
                                children: List.generate(
                                  danhSachIcon.length,
                                  (index) => Expanded(
                                    child: Center(
                                      child: dieuHuongMucBieuTuong(
                                        context,
                                        icon: danhSachIcon[index],
                                        index: index,
                                        currentTab: currentTab,
                                        onTap: () => onChonTab(index),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 380),
                                curve: Curves.easeInOutCubic,
                                left: rongMoiO * currentTab + (rongMoiO - 42) / 2,
                                top: 8,
                                width: 42,
                                height: 12,
                                child: IgnorePointer(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: dangCoTuyet,
                                    builder: (context, coTuyet, _) =>
                                        coTuyet && TrangThaiUngDung.hieuUngTrangChuNotifier.value
                                            ? CustomPaint(painter: _VeTuyetNutChon(Theme.of(context).brightness == Brightness.light))
                                            : const SizedBox.shrink(),
                                  ),
                                ),
                              ),                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: dangCoTuyet,
                                    builder: (context, coTuyet, _) =>
                                        coTuyet && TrangThaiUngDung.hieuUngTrangChuNotifier.value
                                            ? CustomPaint(painter: _VeTuyetThanhDieuHuong(Theme.of(context).brightness == Brightness.light))
                                            : const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _VeTuyetNutChon extends CustomPainter {
  final bool sang;
  _VeTuyetNutChon(this.sang);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    final snow = Path()
      ..moveTo(1, 7)
      ..quadraticBezierTo(5, 2, 12, 4)
      ..quadraticBezierTo(17, 0, 24, 3)
      ..quadraticBezierTo(31, 1, 36, 5)
      ..quadraticBezierTo(40, 5, 41, 8)
      ..quadraticBezierTo(35, 10, 30, 7)
      ..quadraticBezierTo(24, 11, 18, 8)
      ..quadraticBezierTo(11, 6, 7, 10)
      ..quadraticBezierTo(3, 11, 1, 7)
      ..close();
    canvas.save();
    canvas.translate(0, 1.2);
    canvas.drawPath(snow, p..color = const Color(0xFF80C7E8));
    canvas.restore();
    canvas.drawPath(snow, p..color = sang ? const Color(0xFFB8E7FF) : const Color(0xFFF0FBFF));
  }

  @override
  bool shouldRepaint(covariant _VeTuyetNutChon old) => old.sang != sang;
}
/// Tuyết đọng nhẹ trên mép thanh điều hướng.
class _VeTuyetThanhDieuHuong extends CustomPainter {
  final bool sang;
  _VeTuyetThanhDieuHuong(this.sang);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rng = math.Random(47);
    final p = Paint()..isAntiAlias = true;
    const y = 1.0;
    for (final t in [0.12, 0.34, 0.66, 0.86]) {
      final x = size.width * t;
      final w = 10.0 + rng.nextDouble() * 10;
      final h = 3.0 + rng.nextDouble() * 4;
      final snow = Path()
        ..moveTo(x - w, y + 2)
        ..quadraticBezierTo(x - w * .7, y - 1, x - w * .3, y)
        ..quadraticBezierTo(x, y - 2, x + w * .35, y)
        ..quadraticBezierTo(x + w * .8, y - 1, x + w, y + 2)
        ..quadraticBezierTo(x + w * .65, y + h, x + w * .25, y + h * .7)
        ..quadraticBezierTo(x, y + h * 1.5, x - w * .25, y + h * .8)
        ..quadraticBezierTo(x - w * .7, y + h, x - w, y + 2)
        ..close();
      canvas.save();
      canvas.translate(0, 1.3);
      canvas.drawPath(snow, p..color = const Color(0xAA80C7E8));
      canvas.restore();
      canvas.drawPath(snow, p..color = sang ? const Color(0xFFBDEAFF) : const Color(0xFFEAF9FF));
    }
    for (var i = 0; i < 12; i++) {
      final x = size.width * (.1 + rng.nextDouble() * .8);
      canvas.drawCircle(Offset(x, 4 + rng.nextDouble() * 4),
          .6 + rng.nextDouble() * .9, p..color = const Color(0xCCDDF5FF));
    }
  }

  @override
  bool shouldRepaint(covariant _VeTuyetThanhDieuHuong old) => old.sang != sang;
}
Widget _nhomCaiDat(BuildContext context, String title, List<Widget> children) {
  final theme = Theme.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
        child: Text(title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            )),
      ),
      Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: theme.cardColor,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: theme.colorScheme.primary.withValues(alpha: 0.1)),
        ),
        child: Column(children: children),
      ),
    ]),
  );
}

Widget _bieuTuongCaiDat(BuildContext context, IconData icon) {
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

void hienThiCaiDat(BuildContext contextGoc, [String? taiKhoan]) {
  showModalBottomSheet(
    context: contextGoc,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Cài đặt',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.primary)),
              ),
              const SizedBox(height: 20),
              _nhomCaiDat(context, 'Tài khoản', [
              ListTile(
                leading: _bieuTuongCaiDat(context, Icons.privacy_tip_outlined),
                title: const Text('Quyền riêng tư và thông tin ứng dụng'),
                subtitle: const Text('VNUF · Bản test'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (page) => CaiDatBanTest(taiKhoan: taiKhoan,
                    suaHoSo: taiKhoan == null ? null : () => _hienThiHoSoThongTin(page,taiKhoan)),
                )),
              ),
              if(taiKhoan != null) ListTile(
                leading: _bieuTuongCaiDat(context, Icons.badge_outlined),
                title: const Text('Hồ sơ thông tin'),
                subtitle: const Text('Cập nhật thẻ điện tử và chuyên ngành'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  Future.delayed(const Duration(milliseconds: 200), () {
                    if (contextGoc.mounted) {
                      _hienThiHoSoThongTin(contextGoc, taiKhoan);
                    }
                  });
                },
              ),
              ]),
              _nhomCaiDat(context, 'Giao diện & trải nghiệm', [
              ValueListenableBuilder<ThemeMode>(
                valueListenable: TrangThaiUngDung.themeNotifier,
                builder: (context, currentMode, child) {
                  final isDark = currentMode == ThemeMode.dark;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10, left: 16),
                          child: Row(children: [
                            _bieuTuongCaiDat(context, Icons.contrast_outlined),
                            const SizedBox(width: 16),
                            const Text('Giao diện sáng / tối',
                                style: TextStyle(fontSize: 16)),
                          ]),
                        ),
                        // Công tắc kiểu "Liquid Glass": kéo hoặc chạm để đổi
                        // theme, có vệt sáng chạy theo hướng kéo, tự snap khi
                        // thả tay, màu tự lấy theo accentColorNotifier.
                        CongTacLongLanh(
                          tuyChon: const [
                            TuyChonCongTac(
                                nhan: 'Sáng', bieuTuong: Icons.light_mode),
                            TuyChonCongTac(
                                nhan: 'Tối', bieuTuong: Icons.dark_mode),
                          ],
                          giaTriBanDau: isDark ? 1 : 0,
                          onDoiTrangThai: (i) async {
                            TrangThaiUngDung.themeNotifier.value =
                                i == 1 ? ThemeMode.dark : ThemeMode.light;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setBool('app_dark_mode', i == 1);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<bool>(
                valueListenable: TrangThaiUngDung.giamChuyenDongNotifier,
                builder: (context, giam, _) => SwitchListTile(
                  secondary: _bieuTuongCaiDat(context, Icons.motion_photos_off_outlined),
                  title: const Text('Giảm chuyển động'),
                  subtitle: const Text('Dừng hiệu ứng chuyển động trang trí'),
                  value: giam,
                  onChanged: (value) async {
                    TrangThaiUngDung.giamChuyenDongNotifier.value = value;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('app_reduce_motion', value);
                  },
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: TrangThaiUngDung.hieuUngTrangChuNotifier,
                builder: (context, bat, _) => SwitchListTile(
                  secondary: _bieuTuongCaiDat(context, Icons.auto_awesome_outlined),
                  title: const Text('Hiệu ứng trang chủ'),
                  subtitle: const Text('Hiển thị hiệu ứng ngày lễ và thời tiết'),
                  value: bat,
                  onChanged: (value) async {
                    TrangThaiUngDung.hieuUngTrangChuNotifier.value = value;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('hieu_ung_trang_chu_bat', value);
                  },
                ),
              ),
              const Divider(),
              ValueListenableBuilder<double>(
                valueListenable: TrangThaiUngDung.textScaleNotifier,
                builder: (context, currentScale, child) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _bieuTuongCaiDat(context, Icons.format_size),
                            const SizedBox(width: 15),
                            const Text('Chỉnh cỡ chữ hiển thị',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        Slider(
                          value: currentScale,
                          min: 0.8,
                          max: 1.4,
                          divisions: 6,
                          label: '${(currentScale * 100).toInt()}%',
                          activeColor: Theme.of(context).colorScheme.primary,
                          onChanged: (val) async {
                            TrangThaiUngDung.textScaleNotifier.value = val;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setDouble('app_text_scale', val);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<double>(
                valueListenable: TrangThaiUngDung.glassBlurNotifier,
                builder: (context, currentBlur, child) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _bieuTuongCaiDat(context, Icons.blur_on),
                            const SizedBox(width: 15),
                            const Text('Hiệu ứng kính mờ',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        Slider(
                          value: currentBlur,
                          min: 0,
                          max: 30,
                          divisions: 6,
                          label: currentBlur.toInt().toString(),
                          activeColor: Theme.of(context).colorScheme.primary,
                          onChanged: (val) async {
                            TrangThaiUngDung.glassBlurNotifier.value = val;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setDouble('app_glass_blur', val);
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(),
              ValueListenableBuilder<Color>(
                valueListenable: TrangThaiUngDung.accentColorNotifier,
                builder: (context, currentAccent, child) {
                  final hsv = HSVColor.fromColor(currentAccent);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _bieuTuongCaiDat(context, Icons.palette_outlined),
                            const SizedBox(width: 15),
                            const Text('Màu nhấn giao diện',
                                style: TextStyle(fontSize: 16)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Hàng bấm nhanh các gam màu tương phản gợi ý sẵn
                        SizedBox(
                          height: 42,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: boGamMauTuongPhan.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final mau = boGamMauTuongPhan[index];
                              final dangChon =
                                  mau.toARGB32() == currentAccent.toARGB32();
                              return GestureDetector(
                                onTap: () async {
                                  TrangThaiUngDung.accentColorNotifier.value =
                                      mau;
                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  await prefs.setInt(
                                      'app_accent_color', mau.toARGB32());
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: mau,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: dangChon
                                          ? (Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : Colors.black87)
                                          : Colors.transparent,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                          color: mau.withValues(alpha: 0.4),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2)),
                                    ],
                                  ),
                                  child: dangChon
                                      ? const Icon(Icons.check,
                                          color: Colors.white, size: 18)
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Thanh kéo tinh chỉnh sắc độ (hue) tự do, giống kiểu
                        // thanh kéo cỡ chữ và kính mờ ở trên
                        const Row(
                          children: [
                            Icon(Icons.tune, color: Colors.grey),
                            SizedBox(width: 15),
                            Text('Tinh chỉnh sắc độ',
                                style: TextStyle(fontSize: 13)),
                          ],
                        ),
                        Slider(
                          value: hsv.hue,
                          min: 0,
                          max: 360,
                          activeColor: currentAccent,
                          label: '${hsv.hue.toInt()}°',
                          onChanged: (val) async {
                            final mauMoi = hsv
                                .withHue(val)
                                .withSaturation(0.72)
                                .withValue(0.82)
                                .toColor();
                            TrangThaiUngDung.accentColorNotifier.value = mauMoi;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setInt(
                                'app_accent_color', mauMoi.toARGB32());
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              ]),
              if (taiKhoan != null) _nhomCaiDat(context, 'Bảo mật', [
              ListTile(
                leading: _bieuTuongCaiDat(context, Icons.lock_reset),
                title: const Text('Đổi mật khẩu'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  Future.delayed(const Duration(milliseconds: 200), () {
                    if (contextGoc.mounted) {
                      _hienThiDoiMatKhau(contextGoc, taiKhoan);
                    }
                  });
                },
              ),
              ]),
              if (taiKhoan != null) SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.logout),
                  label: const Text('Đăng xuất'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    side: BorderSide(color: Theme.of(context).colorScheme.error.withValues(alpha: 0.35)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    dangXuat(contextGoc);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<String?> _doiEmailKhoiPhuc(BuildContext context) async {
  final emailController = TextEditingController();
  final xacNhanController = TextEditingController();
  final matKhauController = TextEditingController();
  var dangLuu = false;
  try {
    return await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => PopScope(
          canPop: !dangLuu,
          child: AlertDialog(
            title: const Text('Đổi email khôi phục'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Email này được dùng khi bạn yêu cầu cấp mã đổi mật khẩu.'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email khôi phục mới',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: xacNhanController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Nhập lại email mới',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: matKhauController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Mật khẩu hiện tại',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: dangLuu ? null : () => Navigator.pop(dialogContext),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: dangLuu ? null : () async {
                  final email = emailController.text.trim().toLowerCase();
                  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email) ||
                      email.length > 254 ||
                      email != xacNhanController.text.trim().toLowerCase() ||
                      matKhauController.text.isEmpty) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(content: Text(
                        'Kiểm tra lại email xác nhận và mật khẩu hiện tại.',
                      )),
                    );
                    return;
                  }
                  setDialogState(() => dangLuu = true);
                  int? httpStatus;
                  final result = await goiEdgeFunctionTaiKhoan({
                    'action': 'doi_email_khoi_phuc',
                    'email_khoi_phuc': email,
                    'mat_khau_cu': matKhauController.text,
                  }, onHttpError: (status) => httpStatus = status);
                  if (!dialogContext.mounted) return;
                  if (result?['thanh_cong'] == true) {
                    Navigator.pop(dialogContext, email);
                    return;
                  }
                  setDialogState(() => dangLuu = false);
                  ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(
                    content: Text(httpStatus == 403
                        ? 'Mật khẩu hiện tại không đúng hoặc tài khoản không được phép đổi email.'
                        : 'Chưa đổi được email. Kiểm tra mạng rồi thử lại.'),
                  ));
                },
                child: const Text('Lưu email'),
              ),
            ],
          ),
        ),
      ),
    );
  } finally {
    emailController.dispose();
    xacNhanController.dispose();
    matKhauController.dispose();
  }
}

Future<void> _hienThiHoSoThongTin(BuildContext context, String taiKhoan) async {
  final prefs = await SharedPreferences.getInstance();
  final String tenHienThi = taiKhoan == 'vnuf2026admin'
      ? 'Giảng viên'
      : (prefs.getString('ten_sv_dang_nhap') ?? 'Sinh viên');
  final String sdtDaLuu =
      prefs.getString('sdt_cua_$taiKhoan') ?? 'Chưa cập nhật';
  String? avatarPath = prefs.getString('avatar_cua_$taiKhoan');
  final String jsonThongTin =
      prefs.getString('thong_tin_json_$taiKhoan') ?? '{}';
  Map<String, dynamic> thongTinMap = {};
  try {
    thongTinMap = json.decode(jsonThongTin);
  } catch (e) {
    debugPrint('Lỗi khi giải mã JSON thông tin tài khoản đã lưu: $e');
  }
  if (thongTinMap.remove('email') != null) {
    await prefs.setString('thong_tin_json_$taiKhoan', json.encode(thongTinMap));
  }

  final profile = Supabase.instance.client.auth.currentSession == null
      ? null
      : await goiEdgeFunctionTaiKhoan({
          'action': 'thong_tin_ho_so',
          'tai_khoan': taiKhoan,
        });
  final emailKhoiPhuc = profile?['email_khoi_phuc'] is String
      ? (profile!['email_khoi_phuc'] as String).trim()
      : '';
  final coTheDoiEmail = profile?['co_the_doi_email'] == true;
  final emailHint = profile == null
      ? 'Kết nối mạng để xem email'
      : 'Chưa có email khôi phục';

  final lopController = TextEditingController(text: thongTinMap['lop'] ?? '');
  final emailKhoiPhucController = TextEditingController(text: emailKhoiPhuc);
  final kyNangController =
      TextEditingController(text: thongTinMap['ky_nang'] ?? '');

  if (!context.mounted) return;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(builder: (context, setModalState) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color.lerp(Theme.of(context).colorScheme.primary,
                                Colors.black, 0.4)!,
                            Color.lerp(Theme.of(context).colorScheme.primary,
                                Colors.black, isDark ? 0.2 : 0.1)!,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 5))
                        ]),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final path = await chonVaLuuAnhLocal(
                                'avatar_$taiKhoan',
                                chatLuong: 50,
                                kichThuocToiDa: 500);
                            if (path != null) {
                              final avatarCu = avatarPath;
                              if (avatarCu != null && avatarCu.isNotEmpty) {
                                try {
                                  final fileCu = File(avatarCu);
                                  if (await fileCu.exists()) {
                                    await fileCu.delete();
                                  }
                                } catch (e) {
                                  debugPrint('Lỗi khi xóa ảnh đại diện cũ: $e');
                                }
                              }
                              setModalState(() => avatarPath = path);
                              await prefs.setString(
                                  'avatar_cua_$taiKhoan', path);
                            }
                          },
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 35,
                                backgroundColor: Colors.white24,
                                backgroundImage: avatarPath != null
                                    ? FileImage(File(avatarPath!))
                                    : null,
                                child: avatarPath == null
                                    ? const Icon(Icons.person,
                                        size: 40, color: Colors.white)
                                    : null,
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.primary,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white, width: 2)),
                                  child: Icon(Icons.camera_alt,
                                      size: 12,
                                      color: mauChuTuongPhan(Theme.of(context).colorScheme.primary)),
                                ),
                              )
                            ],
                          ),
                        ),
                        const SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tenHienThi,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text('Mã định danh: $taiKhoan',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12)),
                              )
                            ],
                          ),
                        )
                      ],
                    ),
                  ),
                  const SizedBox(height: 25),
                  _buildTextFieldCard(Icons.phone, 'Số điện thoại', sdtDaLuu,
                      context: context, readOnly: true),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(Icons.mark_email_read_outlined,
                      'Email khôi phục', emailHint,
                      context: context,
                      controller: emailKhoiPhucController,
                      readOnly: true),
                  if (coTheDoiEmail)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final updated = await _doiEmailKhoiPhuc(ctx);
                          if (updated != null && ctx.mounted) {
                            setModalState(() =>
                                emailKhoiPhucController.text = updated);
                          }
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Đổi email khôi phục'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(
                      Icons.school, 'Lớp / Chuyên ngành', 'VD: Kế toán K67',
                      context: context, controller: lopController),
                  const SizedBox(height: 12),
                  _buildTextFieldCard(Icons.star_border, 'Kỹ năng phần mềm',
                      'VD: Misa, Excel, SAP...',
                      context: context, controller: kyNangController),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.sync, color: Colors.white),
                      label: const Text('Đồng bộ Hồ sơ điện tử',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.primary,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10))),
                      onPressed: () async {
                        final thongTinMoi = {
                          'lop': lopController.text.trim(),
                          'ky_nang': kyNangController.text.trim(),
                        };
                        await prefs.setString('thong_tin_json_$taiKhoan',
                            json.encode(thongTinMoi));
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(
                          content:
                              const Text('Đã cập nhật Hồ sơ điện tử thành công!'),
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          behavior: SnackBarBehavior.floating,
                        ));
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      });
    },
  ).then((_) {
    lopController.dispose();
    emailKhoiPhucController.dispose();
    kyNangController.dispose();
  });
}

Widget _buildTextFieldCard(IconData icon, String label, String hint,
    {TextEditingController? controller,
    bool readOnly = false,
    required BuildContext context}) {
  return TextField(
    controller: controller,
    readOnly: readOnly,
    style: TextStyle(color: readOnly ? Colors.grey : null),
    decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
        prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
        filled: true,
        fillColor: readOnly
            ? (Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF232838)
                : Colors.grey.withValues(alpha: 0.1))
            : Colors.transparent,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(vertical: 16)),
  );
}

void _hienThiDoiMatKhau(BuildContext contextGoc, String taiKhoan) {
  final mkCuController = TextEditingController();
  final mkMoiController = TextEditingController();
  final navigatorGoc = Navigator.of(contextGoc, rootNavigator: true);
  final messengerGoc = ScaffoldMessenger.of(contextGoc);
  showDialog<void>(
    context: contextGoc,
    builder: (ctx) => AlertDialog(
      title: Text('Đổi mật khẩu an toàn',
          style: TextStyle(
              color: Theme.of(ctx).colorScheme.primary,
              fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              controller: mkCuController,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Mật khẩu cũ', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
              controller: mkMoiController,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Mật khẩu mới', border: OutlineInputBorder())),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.primary),
          onPressed: () async {
            final prefs = await SharedPreferences.getInstance();
            final mkDaHash = await KetSatBaoMat.doc('mat_khau_cua_$taiKhoan');
            final saltDaLuu = await KetSatBaoMat.doc('salt_cua_$taiKhoan');
            final String mkMacDinh =
                (taiKhoan == 'vnuf2026admin') ? 'admin' : taiKhoan;

            if (!kiemTraMatKhau(
                mkCuController.text, mkDaHash, saltDaLuu, mkMacDinh)) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Mật khẩu cũ không chính xác!'),
                  backgroundColor: Colors.red));
              return;
            }
            if (mkMoiController.text.length < 6 ||
                mkMoiController.text.length > 128 ||
                mkMoiController.text == taiKhoan) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Mật khẩu mới cần 6–128 ký tự và khác tài khoản!'),
                  backgroundColor: Colors.red));
              return;
            }
            final ketQua = await goiEdgeFunctionTaiKhoan({
              'action': 'dat_mat_khau',
              'tai_khoan': taiKhoan,
              'mat_khau_cu': mkCuController.text,
              'mat_khau_moi': mkMoiController.text,
            });
            if (ketQua == null || ketQua['thanh_cong'] != true) {
              messengerGoc.showSnackBar(const SnackBar(
                  content: Text('Không đổi được mật khẩu — cần có mạng.'),
                  backgroundColor: Colors.red));
              return;
            }
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            messengerGoc.showSnackBar(const SnackBar(
              content: Text('Đổi mật khẩu thành công! Hãy đăng nhập lại.'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ));
            await prefs.remove('ma_sv_dang_nhap');
            await prefs.remove('ten_sv_dang_nhap');
            await KetSatBaoMat.xoa('is_saved_password');
            await KetSatBaoMat.xoa('saved_username');
            await KetSatBaoMat.xoa('saved_role');
            await KetSatBaoMat.xoa('saved_password');
            await KetSatBaoMat.xoa('mat_khau_cua_$taiKhoan');
            await KetSatBaoMat.xoa('salt_cua_$taiKhoan');
            await Future.delayed(const Duration(seconds: 2));
            navigatorGoc.pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const TrangDangNhap()),
                (route) => false);
          },
          child:
              const Text('Lưu thay đổi', style: TextStyle(color: Colors.white)),
        )
      ],
    ),
  ).then((_) {
    mkCuController.dispose();
    mkMoiController.dispose();
  });
}
