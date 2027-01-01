import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_state.dart';
import '../../widgets/hieu_ung_trang_chu.dart';
import '../../core/ket_sat_bao_mat.dart';
import '../../core/tien_ich_bao_mat.dart';
import '../../core/sync_service.dart';
import '../dashboard_giang_vien.dart';
import '../dashboard_sinh_vien.dart';
import '../quan_tri_ban_test.dart';
import 'khoi_phuc_mat_khau.dart';
import 'package:flutter/services.dart';

// ==========================================
// 1. TRANG ĐĂNG NHẬP
// ==========================================
// Khung "huy hiệu kính" bọc lấy ảnh logo trường: nền kính mờ + viền trắng
// mảnh + quầng sáng lan tỏa phía sau, dùng đúng chất liệu (blur, alpha,
// border) như card đăng nhập bên dưới, để logo hòa vào nền gradient thay
// vì là một tấm ảnh dán đè lên trên.
// ---- Các mốc thời gian (0..1) chia vòng lặp hoạt hình thành từng giai
// đoạn: nước dâng đầy -> người bơi xuống mở nắp -> nước thoát hết -> người
// bơi vào đóng nắp -> nghỉ một nhịp ngắn rồi lặp lại từ đầu. Giai đoạn dâng
// và thoát nước được kéo dài tỉ lệ (so với các giai đoạn còn lại) để chuyển
// động chậm rãi, dễ quan sát hơn thay vì trôi qua quá nhanh. ----
const double _tDayXong = 0.50; // nước dâng đầy xong (chậm hơn trước)
const double _tToiNap = 0.56; // người bơi xuống tới nắp
const double _tMoNapXong = 0.60; // mở nắp xong, nước bắt đầu thoát
const double _tThoatXong = 0.90; // nước thoát hết (chậm hơn trước)
const double _tToiNapLanHai = 0.95; // người bơi vào lại tới nắp
const double _tDongNapXong = 0.99; // đóng nắp xong

// Hàm làm mượt chuyển động (smoothstep) thay cho chuyển động tuyến tính khô
// cứng, dùng chung cho cả mực nước lẫn góc mở nắp và vị trí người bơi.
double _lamMuot(double x) {
  final double c = x.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

// Mực nước (0..1) tại thời điểm t trong vòng lặp.
double _mucNuocTaiT(double t) {
  if (t <= _tDayXong) return _lamMuot(t / _tDayXong);
  if (t <= _tMoNapXong) return 1.0; // đầy, giữ nguyên trong lúc mở nắp
  if (t <= _tThoatXong) {
    return 1.0 - _lamMuot((t - _tMoNapXong) / (_tThoatXong - _tMoNapXong));
  }
  return 0.0; // đã cạn, giữ nguyên trong lúc đóng nắp
}

// Độ mở của nắp cống (0 = đóng khít, 1 = mở hết) tại thời điểm t.
double _doMoNapTaiT(double t) {
  if (t <= _tToiNap) return 0.0;
  if (t <= _tMoNapXong) {
    return _lamMuot((t - _tToiNap) / (_tMoNapXong - _tToiNap));
  }
  if (t <= _tToiNapLanHai) return 1.0; // mở suốt lúc nước thoát
  if (t <= _tDongNapXong) {
    return 1.0 -
        _lamMuot((t - _tToiNapLanHai) / (_tDongNapXong - _tToiNapLanHai));
  }
  return 0.0;
}

// Vẽ một người bơi cách điệu tối giản: đầu tròn + thân thuôn + 2 nét tay,
// xoay theo hướng bơi. viTri là tâm thân người, gocRad là hướng bơi.
void _veNguoiBoi(
    Canvas canvas, Offset viTri, double gocRad, double doDam, double coDo) {
  if (doDam <= 0.01) return;
  canvas.save();
  canvas.translate(viTri.dx, viTri.dy);
  canvas.rotate(gocRad);
  canvas.scale(coDo);
  final Paint son = Paint()
    ..color = Colors.white.withValues(alpha: doDam)
    ..style = PaintingStyle.fill;
  final Paint netNguoi = Paint()
    ..color = Colors.white.withValues(alpha: doDam)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round;
  // Thân người: hình thuôn nằm dọc theo hướng bơi.
  canvas.drawOval(const Rect.fromLTWH(-3.2, -8, 6.4, 12), son);
  // Đầu.
  canvas.drawCircle(const Offset(0, -10), 3.4, son);
  // Hai tay đang sải bơi (vẽ 2 cung cong đối xứng).
  final Path tayTrai = Path()
    ..moveTo(-2, -4)
    ..quadraticBezierTo(-10, -6, -9, 2);
  final Path tayPhai = Path()
    ..moveTo(2, -4)
    ..quadraticBezierTo(10, -2, 8, 6);
  canvas.drawPath(tayTrai, netNguoi);
  canvas.drawPath(tayPhai, netNguoi);
  // Chân đang đạp nước.
  final Path chan = Path()
    ..moveTo(-1.5, 4)
    ..quadraticBezierTo(-4, 9, -2, 13);
  final Path chanHai = Path()
    ..moveTo(1.5, 4)
    ..quadraticBezierTo(4, 9, 2, 13);
  canvas.drawPath(chan, netNguoi);
  canvas.drawPath(chanHai, netNguoi);
  canvas.restore();
}

// Vẽ nắp cống và lỗ thoát nước ở đáy khung. doMoNap 0..1 quyết định nắp
// đóng khít hay bật mở lộ lỗ thoát; dùng phép co bề ngang để giả lập nắp
// đang lật mở (giống bản lề) mà không cần dựng khối 3D thật sự.
void _veNapCong(Canvas canvas, Offset loThoat, double doMoNap) {
  const double rongNap = 20.0;
  const double caoNap = 5.0;
  // Lỗ thoát: chấm tối, chỉ thấy rõ khi nắp đã hé mở.
  canvas.drawOval(
    Rect.fromCenter(center: loThoat, width: 13, height: 6),
    Paint()..color = Colors.black.withValues(alpha: 0.32 * doMoNap),
  );
  // Nắp: co hẹp bề ngang theo góc mở (mô phỏng lật lên), đồng thời nhấc
  // lên cao hơn lỗ khi mở.
  final double gocRad = doMoNap * (pi / 2 - 0.12);
  final double rongHienTai = rongNap * cos(gocRad).clamp(0.08, 1.0);
  final double nhacLen = 6.0 * doMoNap;
  canvas.save();
  canvas.translate(loThoat.dx, loThoat.dy - nhacLen);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: rongHienTai, height: caoNap),
      const Radius.circular(2.5),
    ),
    Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.fill,
  );
  canvas.restore();
}

// Vệt xoáy nhỏ quanh lỗ thoát khi nước đang chảy ra, tăng cảm giác "nước
// đang rút" thay vì mực nước tự nhiên biến mất.
void _veXoayNuocThoat(
    Canvas canvas, Offset loThoat, double gocXoay, double doDam) {
  if (doDam <= 0.01) return;
  final Paint net = Paint()
    ..color = Colors.white.withValues(alpha: doDam * 0.7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;
  for (int i = 0; i < 3; i++) {
    final double goc = gocXoay + i * (2 * pi / 3);
    final Rect vungCung = Rect.fromCenter(
        center: loThoat, width: 16 + i * 3, height: 8 + i * 1.5);
    canvas.drawArc(vungCung, goc, 1.6, false, net);
  }
}

class _VeMatNuocDangDay extends CustomPainter {
  final double t; // 0..1, tiến trình toàn bộ vòng lặp hoạt hình
  final double phaSong; // pha sóng, chạy liên tục để mặt nước gợn sóng

  _VeMatNuocDangDay({required this.t, required this.phaSong});

  @override
  void paint(Canvas canvas, Size size) {
    final double mucNuoc = _mucNuocTaiT(t);
    final double doMoNap = _doMoNapTaiT(t);
    final Offset loThoat = Offset(size.width / 2, size.height - 9);

    // ----- Vẽ khối nước (nếu còn nước) -----
    if (mucNuoc > 0.003) {
      const double bienDoSong = 5.0;
      final double yNen = size.height * (1 - mucNuoc);
      final Path duong = Path()..moveTo(0, yNen);
      const double buoc = 4.0;
      for (double x = 0; x <= size.width; x += buoc) {
        final double y = yNen +
            sin((x / size.width * 2 * pi) + phaSong) * bienDoSong * mucNuoc;
        duong.lineTo(x, y);
      }
      duong
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      // Nước màu trắng, hơi trong suốt để logo phía dưới vẫn còn thấy được.
      canvas.drawPath(
          duong, Paint()..color = Colors.white.withValues(alpha: 0.55));
      // Viền mặt nước sáng rõ hơn, làm nổi bật đường gợn sóng.
      final Path vienSong = Path()..moveTo(0, yNen);
      for (double x = 0; x <= size.width; x += buoc) {
        final double y = yNen +
            sin((x / size.width * 2 * pi) + phaSong) * bienDoSong * mucNuoc;
        vienSong.lineTo(x, y);
      }
      canvas.drawPath(
        vienSong,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // ----- Giọt nước rơi trong lúc mực nước còn đang dâng -----
    if (t <= _tDayXong) {
      final double yNenHienTai = size.height * (1 - mucNuoc);
      if (yNenHienTai > 6) {
        const List<double> viTriX = [0.32, 0.52, 0.7];
        for (int i = 0; i < viTriX.length; i++) {
          final double chuKy = (t * 3.0 + i * 0.33) % 1.0;
          final double y = chuKy * yNenHienTai;
          final double x = viTriX[i] * size.width;
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 5.5, height: 11),
            Paint()..color = Colors.white.withValues(alpha: 0.85),
          );
        }
      }
    }

    // ----- Nắp cống + lỗ thoát, luôn hiển thị ở đáy khung -----
    _veNapCong(canvas, loThoat, doMoNap);

    // ----- Xoáy nước khi đang thoát -----
    if (t > _tMoNapXong && t <= _tThoatXong) {
      _veXoayNuocThoat(canvas, loThoat, t * 14, doMoNap);
    }

    // ----- Người bơi xuống mở nắp -----
    if (t > _tDayXong && t <= _tMoNapXong + 0.02) {
      final double tienTrinh =
          _lamMuot(((t - _tDayXong) / (_tToiNap - _tDayXong)).clamp(0.0, 1.0));
      final double yBatDau = size.height * 0.16;
      final double y = yBatDau + (loThoat.dy - 14 - yBatDau) * tienTrinh;
      final double x = size.width / 2 + sin(t * 30) * 6;
      _veNguoiBoi(canvas, Offset(x, y), pi / 2 + sin(t * 10) * 0.15, 0.9, 1.0);
    }

    // ----- Người bơi vào đóng nắp -----
    if (t > _tThoatXong && t <= _tDongNapXong + 0.02) {
      final double bienMat = t > _tDongNapXong
          ? 1.0 - ((t - _tDongNapXong) / 0.02).clamp(0.0, 1.0)
          : 1.0;
      final double xuatHien = _lamMuot(
          ((t - _tThoatXong) / (_tToiNapLanHai - _tThoatXong)).clamp(0.0, 1.0));
      final double yBatDau = size.height * 0.5;
      final double y = yBatDau + (loThoat.dy - 14 - yBatDau) * xuatHien;
      final double x = size.width / 2 + sin(t * 30) * 5;
      _veNguoiBoi(canvas, Offset(x, y), -pi / 2 + sin(t * 10) * 0.15,
          0.9 * bienMat, 1.0);
    }
  }

  @override
  bool shouldRepaint(covariant _VeMatNuocDangDay oldDelegate) =>
      oldDelegate.t != t || oldDelegate.phaSong != phaSong;
}

class _KhungLogoKinhMo extends StatefulWidget {
  const _KhungLogoKinhMo();
  @override
  State<_KhungLogoKinhMo> createState() => _KhungLogoKinhMoState();
}

class _KhungLogoKinhMoState extends State<_KhungLogoKinhMo>
    with TickerProviderStateMixin {
  late final AnimationController _vongLap; // tiến trình toàn bộ kịch bản, lặp
  late final AnimationController _gonSong; // chuyển động gợn sóng liên tục

  @override
  void initState() {
    super.initState();
    // Kịch bản đủ dài để người dùng kịp nhìn thấy từng giai đoạn: nước dâng
    // đầy -> người bơi mở nắp -> nước thoát -> người đóng nắp -> nghỉ ngắn.
    _vongLap = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 13000),
    );
    _gonSong = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _vongLap.stop();
      _gonSong.stop();
    } else {
      if (!_vongLap.isAnimating) _vongLap.repeat();
      if (!_gonSong.isAnimating) _gonSong.repeat();
    }
  }

  @override
  void dispose() {
    _vongLap.dispose();
    _gonSong.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<double>(
      valueListenable: TrangThaiUngDung.glassBlurNotifier,
      builder: (context, blurValue, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            // Quầng sáng mờ lan tỏa phía sau, làm mềm biên giữa logo và nền.
            Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.28),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
            // Huy hiệu kính mờ - dùng đúng độ trong suốt như card form bên
            // dưới (0.08 dark / 0.18 light) để thấy xuyên được gradient nền.
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                    sigmaX: blurValue * 0.6, sigmaY: blurValue * 0.6),
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Kịch bản: nước dâng đầy -> người bơi mở nắp thoát
                      // nước -> nước rút cạn -> người bơi vào đóng nắp lại.
                      Positioned.fill(
                        child: ClipOval(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_vongLap, _gonSong]),
                            builder: (context, _) {
                              return CustomPaint(
                                painter: _VeMatNuocDangDay(
                                  t: _vongLap.value,
                                  phaSong: _gonSong.value * 2 * pi,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      // Logo luôn hiển thị rõ trên lớp nước.
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Image.asset(
                          'assets/images/vnuf_logo-removebg-preview.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.account_balance,
                              size: 60,
                              color: Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const TrangTriLogoLe(),
          ],
        );
      },
    );
  }
}

// ==========================================
// Ô CHỌN VAI TRÒ (SINH VIÊN / GIẢNG VIÊN) - KÍNH MỜ, BO GÓC
// ==========================================
// Thay cho DropdownButton mặc định của Flutter (vuông vức, không tùy biến
// được lớp phủ khi "sổ ra"), widget này tự vẽ menu bật lên ngay bên dưới ô
// chọn bằng OverlayEntry + CompositedTransformFollower, có bo góc và hiệu
// ứng kính mờ (BackdropFilter) đồng bộ với phong cách card đăng nhập/huy
// hiệu logo phía trên.
class _ChonVaiTroKinhMo extends StatefulWidget {
  final String giaTri;
  final ValueChanged<String> onChon;
  final Color mauChu;
  final Color mainColor;
  final bool isDark;

  const _ChonVaiTroKinhMo({
    required this.giaTri,
    required this.onChon,
    required this.mauChu,
    required this.mainColor,
    required this.isDark,
  });

  @override
  State<_ChonVaiTroKinhMo> createState() => _ChonVaiTroKinhMoState();
}

class _ChonVaiTroKinhMoState extends State<_ChonVaiTroKinhMo> {
  final LayerLink _lienKet = LayerLink();
  OverlayEntry? _lopPhu;
  bool _dangMo = false;

  static const List<String> _cacTuyChon = ['Sinh viên', 'Giảng viên', 'Quản trị'];

  @override
  void dispose() {
    _lopPhu?.remove();
    _lopPhu = null;
    super.dispose();
  }

  void _dongMenu() {
    _lopPhu?.remove();
    _lopPhu = null;
    if (mounted) setState(() => _dangMo = false);
  }

  void _moMenu() {
    final RenderBox? hop = context.findRenderObject() as RenderBox?;
    if (hop == null) return;
    final double rong = hop.size.width;

    _lopPhu = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            // Lớp phủ trong suốt để bắt sự kiện chạm ra ngoài, tự đóng menu.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _dongMenu,
              ),
            ),
            CompositedTransformFollower(
              link: _lienKet,
              showWhenUnlinked: false,
              offset: Offset(0, hop.size.height + 8),
              child: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: rong,
                  child: ValueListenableBuilder<double>(
                    valueListenable: TrangThaiUngDung.glassBlurNotifier,
                    builder: (context, blurValue, child) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: blurValue, sigmaY: blurValue),
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF1B1F2C).withValues(alpha: 0.85)
                            : Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: _cacTuyChon.map((tuyChon) {
                          final bool dangChon = tuyChon == widget.giaTri;
                          return InkWell(
                            onTap: () {
                              widget.onChon(tuyChon);
                              _dongMenu();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: dangChon
                                    ? widget.mainColor.withValues(alpha: 0.18)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    tuyChon == 'Sinh viên'
                                        ? Icons.school_outlined
                                        : tuyChon == 'Quản trị'
                                            ? Icons.admin_panel_settings_outlined
                                            : Icons.badge_outlined,
                                    size: 18,
                                    color: widget.mauChu,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      tuyChon,
                                      style: TextStyle(
                                        color: widget.mauChu,
                                        fontWeight: dangChon
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (dangChon)
                                    Icon(Icons.check_rounded,
                                        size: 18, color: widget.mauChu),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_lopPhu!);
    setState(() => _dangMo = true);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _lienKet,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _dangMo ? _dongMenu() : _moMenu(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              color: widget.mauChu.withValues(alpha: 0.12),
              border: Border.all(color: widget.mauChu.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  widget.giaTri == 'Sinh viên'
                      ? Icons.school_outlined
                      : widget.giaTri == 'Quản trị'
                          ? Icons.admin_panel_settings_outlined
                          : Icons.badge_outlined,
                  size: 18,
                  color: widget.mauChu,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.giaTri,
                    style: TextStyle(
                        color: widget.mauChu, fontWeight: FontWeight.w600),
                  ),
                ),
                AnimatedRotation(
                  turns: _dangMo ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(Icons.expand_more_rounded, color: widget.mauChu),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TrangDangNhap extends StatefulWidget {
  const TrangDangNhap({super.key});
  @override
  State<TrangDangNhap> createState() => _TrangDangNhapState();
}

class _TrangDangNhapState extends State<TrangDangNhap> {
  String vaiTroDuocChon = 'Sinh viên';
  final _taiKhoanController = TextEditingController();
  final _matKhauController = TextEditingController();
  bool _luuMatKhau = false;

  void _dongBoSauDangNhap(String taiKhoan) {
    if (Supabase.instance.client.auth.currentSession == null) return;
    unawaited(() async {
      var daXacMinhTaiKhoan = false;
      try {
        final client = Supabase.instance.client;
        final userId = client.auth.currentUser?.id;
        if (userId == null) return;
        final profile = await client.from('app_profiles')
            .select('account_id,role,status').eq('id', userId)
            .maybeSingle().timeout(const Duration(seconds: 20));
        final expectedRole = taiKhoan == 'vnuf2026admin'
            ? 'teacher' : 'student';
        if (profile?['account_id'] != taiKhoan ||
            profile?['role'] != expectedRole ||
            profile?['status'] != 'active') {
          await client.auth.signOut();
          return;
        }
        daXacMinhTaiKhoan = true;
        await SyncService.dongBoLenMay();
        await SyncService.keoDuLieuVeMay();
      } catch (e) {
        debugPrint('Đồng bộ sau đăng nhập chưa hoàn tất: $e');
        if (!daXacMinhTaiKhoan) {
          // Never reuse an unverified Auth session from a previous account.
          try {
            await Supabase.instance.client.auth.signOut();
          } catch (_) {
            // Offline sign-out may fail; no data sync is allowed in this path.
          }
        }
      }
    }());
  }

  @override
  void initState() {
    super.initState();
    _taiThongTinDaLuu();
  }

  @override
  void dispose() {
    _taiKhoanController.dispose();
    _matKhauController.dispose();
    super.dispose();
  }

  Future<void> _taiThongTinDaLuu() async {
    final bool isSaved = (await KetSatBaoMat.doc('is_saved_password')) == '1';
    if (isSaved) {
      final vaiTroDaLuu = await KetSatBaoMat.doc('saved_role');
      final taiKhoanDaLuu = await KetSatBaoMat.doc('saved_username');
      final matKhauDaLuu = await KetSatBaoMat.doc('saved_password');
      if (!mounted) return;
      setState(() {
        _luuMatKhau = true;
        vaiTroDuocChon = vaiTroDaLuu ?? 'Sinh viên';
        _taiKhoanController.text = taiKhoanDaLuu ?? '';
        _matKhauController.text = matKhauDaLuu ?? '';
      });
    }
  }

  Future<void> _xuLyLuuMatKhauThanhCong(String taiKhoan, String matKhau) async {
    if (_luuMatKhau) {
      await KetSatBaoMat.luu('is_saved_password', '1');
      await KetSatBaoMat.luu('saved_username', taiKhoan);
      await KetSatBaoMat.luu('saved_role', vaiTroDuocChon);
      await KetSatBaoMat.luu('saved_password', matKhau);
    } else {
      await KetSatBaoMat.xoa('is_saved_password');
      await KetSatBaoMat.xoa('saved_username');
      await KetSatBaoMat.xoa('saved_role');
      await KetSatBaoMat.xoa('saved_password');
    }
  }

  void _hienThiThietLapLanDau(
      String taiKhoan, String tenNguoiDung, bool laGiangVien) {
    final sdtController = TextEditingController();
    final emailController = TextEditingController();
    final mkMoiController = TextEditingController();
    final mkXacNhanController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Bảo mật tài khoản',
              style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: Theme.of(ctx).brightness == Brightness.dark
                          ? Colors.orange.withValues(alpha: 0.1)
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.5))),
                  child: const Text(
                      'Lần đầu đăng nhập bằng tài khoản/MSV và mật khẩu là MSV. Hãy thêm email khôi phục và đổi mật khẩu. Số điện thoại là tùy chọn.',
                      style:
                          TextStyle(fontSize: 13, color: Colors.orangeAccent)),
                ),
                const SizedBox(height: 15),
                TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                        labelText: 'Email khôi phục (bắt buộc)',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: sdtController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Số điện thoại (tùy chọn)',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: mkMoiController,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Mật khẩu mới',
                        border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    controller: mkXacNhanController,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Xác nhận mật khẩu mới',
                        border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy & Thoát',
                    style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.primary),
              onPressed: () async {
                final sdt = sdtController.text.trim();
                final emailKhoiPhuc = emailController.text.trim().toLowerCase();
                final mkMoi = mkMoiController.text;

                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                        .hasMatch(emailKhoiPhuc) ||
                    emailKhoiPhuc.length > 254) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Email khôi phục không hợp lệ!'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (sdt.isNotEmpty && !RegExp(r'^[0-9]{10,15}$').hasMatch(sdt)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Số điện thoại không hợp lệ!'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (mkMoi.length < 6) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Mật khẩu cần tối thiểu 6 ký tự!'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (mkMoi == taiKhoan || mkMoi.length > 128) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Mật khẩu mới phải khác tài khoản/MSV và không quá 128 ký tự.'),
                      backgroundColor: Colors.red));
                  return;
                }
                if (mkMoi != mkXacNhanController.text) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Mật khẩu xác nhận không khớp!'),
                      backgroundColor: Colors.red));
                  return;
                }

                int? maLoiHttp;
                final ketQua = await goiEdgeFunctionTaiKhoan({
                  'action': 'dat_mat_khau',
                  'tai_khoan': taiKhoan,
                  'mat_khau_moi': mkMoi,
                  'sdt': sdt,
                  'email_khoi_phuc': emailKhoiPhuc,
                  'mat_khau_ban_dau': laGiangVien ? 'admin' : taiKhoan,
                }, onHttpError: (status) => maLoiHttp = status);
                if (ketQua == null || ketQua['thanh_cong'] != true) {
                  if (!ctx.mounted) return;
                  final thongBao = switch (maLoiHttp) {
                    400 => 'Mật khẩu mới không hợp lệ: dùng 6–128 ký tự và khác tài khoản/MSV.',
                    409 => 'Máy chủ chưa lưu được tài khoản. Hãy thử lại hoặc đăng nhập bằng mật khẩu mới.',
                    503 => 'Máy chủ đang bận. Hãy thử lại sau.',
                    _ => 'Chưa hoàn tất thiết lập. Kiểm tra kết nối hoặc thử đăng nhập bằng mật khẩu mới.',
                  };
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                      content: Text(thongBao),
                      backgroundColor: Colors.red));
                  return;
                }

                // The production bridge issues the Auth session only after
                // verifying the newly saved legacy password.
                if (!laBanTest) {
                  final verified = await goiEdgeFunctionTaiKhoan({
                    'action': 'dang_nhap',
                    'tai_khoan': taiKhoan,
                    'mat_khau': mkMoi,
                  });
                  if (verified?['ket_qua'] != 'dung' ||
                      Supabase.instance.client.auth.currentSession == null) {
                    if (!ctx.mounted) return;
                    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('Đã lưu mật khẩu. Hãy đăng nhập lại khi máy chủ sẵn sàng.'),
                      backgroundColor: Colors.orange,
                    ));
                    return;
                  }
                }

                _dongBoSauDangNhap(taiKhoan);

                final prefs = await SharedPreferences.getInstance();
                final saltCucBo = taoSalt();
                await prefs.setString('sdt_cua_$taiKhoan', sdt);
                await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
                await KetSatBaoMat.luu(
                    'mat_khau_cua_$taiKhoan', hashMatKhau(mkMoi, saltCucBo));
                await _xuLyLuuMatKhauThanhCong(taiKhoan, mkMoi);

                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!context.mounted) return;

                if (laGiangVien) {
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const DashboardGiangVien()));
                } else {
                  await prefs.setString('ma_sv_dang_nhap', taiKhoan);
                  await prefs.setString('ten_sv_dang_nhap', tenNguoiDung);
                  if (!context.mounted) return;
                  Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (context) =>
                              DashboardSinhVien(tenSinhVien: tenNguoiDung)));
                }
              },
              child: const Text('Lưu & Đăng nhập',
                  style: TextStyle(color: Colors.white)),
            )
          ],
        ),
      ),
    ).then((_) {
      sdtController.dispose();
      emailController.dispose();
      mkMoiController.dispose();
      mkXacNhanController.dispose();
    });
  }

  void _hienThiQuenMatKhau(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => KhoiPhucMatKhau(
        maSinhVien: _taiKhoanController.text.trim(),
      ),
    ));
  }

  Future<bool> _boSungEmailKhoiPhuc(String taiKhoan, String matKhau) async {
    final controller = TextEditingController();
    var dangLuu = false;
    final completed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Bổ sung email khôi phục'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Tài khoản đã tạo trước đây cần email để quản trị viên cấp mã đổi mật khẩu khi cần.'),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Email khôi phục',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: dangLuu ? null : () => Navigator.pop(dialogContext, false),
                child: const Text('Hủy đăng nhập'),
              ),
              FilledButton(
                onPressed: dangLuu ? null : () async {
                  final email = controller.text.trim().toLowerCase();
                  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email) ||
                      email.length > 254) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Email khôi phục không hợp lệ.'),
                    ));
                    return;
                  }
                  setDialogState(() => dangLuu = true);
                  final result = await goiEdgeFunctionTaiKhoan({
                    'action': 'cap_nhat_email_khoi_phuc',
                    'tai_khoan': taiKhoan,
                    'mat_khau_cu': matKhau,
                    'email_khoi_phuc': email,
                  });
                  if (!dialogContext.mounted) return;
                  if (result?['thanh_cong'] == true) {
                    Navigator.pop(dialogContext, true);
                  } else {
                    setDialogState(() => dangLuu = false);
                    ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(
                      content: Text('Chưa lưu được email. Kiểm tra kết nối rồi thử lại.'),
                    ));
                  }
                },
                child: Text(dangLuu ? 'Đang lưu...' : 'Lưu email'),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    return completed == true;
  }

  Future<void> _dongPhienChoXoa(String taiKhoan) async {
    await KetSatBaoMat.xoa('ai_session_$taiKhoan');
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // Giữ người dùng ở màn hình đăng nhập nếu mạng vừa ngắt.
    }
  }

  Future<bool> _kiemTraKichHoatLai(String taiKhoan) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) {
        throw StateError('Missing Auth session');
      }
      final raw = await client.rpc('my_account_deletion_request')
          .timeout(const Duration(seconds: 12));
      final request = raw is Map ? Map<String, dynamic>.from(raw) : null;
      final status = request?['status']?.toString();
      final prefs = await SharedPreferences.getInstance();
      if (status != 'requested') {
        if (status == 'processing' || status == 'failed') {
          await _dongPhienChoXoa(taiKhoan);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Yêu cầu xóa đang được xử lý. Liên hệ hỗ trợ nếu cần.'),
            ));
          }
          return false;
        }
        await prefs.remove('xoa_dang_cho_$taiKhoan');
        return true;
      }

      final deadline = DateTime.tryParse(
          request?['delete_after']?.toString() ?? '')?.toLocal();
      if (deadline == null || !deadline.isAfter(DateTime.now())) {
        await _dongPhienChoXoa(taiKhoan);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Đã hết 30 ngày để kích hoạt lại tài khoản.'),
          ));
        }
        return false;
      }
      if (!mounted) {
        await _dongPhienChoXoa(taiKhoan);
        return false;
      }
      final restore = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Kích hoạt lại tài khoản?'),
            content: Text('Tài khoản của bạn đang chờ xóa. Nếu kích hoạt lại '
                'trước ngày ${deadline.day}/${deadline.month}/${deadline.year}, '
                'yêu cầu xóa sẽ được hủy và dữ liệu được giữ lại.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Tiếp tục xóa'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Kích hoạt lại'),
              ),
            ],
          ),
        ),
      );
      if (restore != true) {
        await _dongPhienChoXoa(taiKhoan);
        return false;
      }
      final cancelled = await client.rpc('cancel_account_deletion')
          .timeout(const Duration(seconds: 12));
      if (cancelled != true) throw StateError('Could not reactivate');
      await prefs.remove('xoa_dang_cho_$taiKhoan');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Tài khoản đã được kích hoạt trở lại.'),
        ));
      }
      return true;
    } catch (_) {
      await _dongPhienChoXoa(taiKhoan);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa kiểm tra được yêu cầu xóa. Hãy kết nối mạng và thử lại.'),
        ));
      }
      return false;
    }
  }

  void xuLyDangNhap() async {
    final taiKhoan = _taiKhoanController.text.trim();
    final matKhau = _matKhauController.text.trim();

    if (taiKhoan.isEmpty || matKhau.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Vui lòng nhập đầy đủ thông tin!'),
          backgroundColor: Colors.red));
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    if (vaiTroDuocChon == 'Quản trị') {
      try {
        final client = Supabase.instance.client;
        final login = await client.auth.signInWithPassword(
          email: taiKhoan.toLowerCase(), password: matKhau,
        );
        if (login.user == null) throw StateError('Không có tài khoản');
        // Production still uses the legacy MSV function. Owner access is
        // checked by a separate, authenticated database function there.
        bool hasOwnerAccess;
        if (supabaseUrl == 'https://ocuqykkbohdkvbndutlc.supabase.co') {
          hasOwnerAccess = await client.rpc('current_owner_access') == true;
        } else {
          final verified = await goiEdgeFunctionTaiKhoan({
            'action': 'danh_sach_khoi_phuc',
          });
          hasOwnerAccess = verified?['yeu_cau'] is List;
        }
        if (!hasOwnerAccess) {
          await client.auth.signOut();
          throw StateError('Không có quyền quản trị');
        }
        if (!await _kiemTraKichHoatLai(taiKhoan)) return;
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const QuanTriBanTest()),
          (_) => false,
        );
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Không đăng nhập được tài khoản quản trị.'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    if (vaiTroDuocChon == 'Giảng viên' && taiKhoan != 'vnuf2026admin') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'),
          backgroundColor: Colors.red));
      return;
    }

    int? maLoiMayChu;
    final ketQua = await goiEdgeFunctionTaiKhoan(
        {'action': 'dang_nhap', 'tai_khoan': taiKhoan, 'mat_khau': matKhau},
        onHttpError: (status) => maLoiMayChu = status);
    if (!mounted) return;
    if (maLoiMayChu != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Máy chủ chưa xác thực được tài khoản. Hãy thử lại sau.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    bool matKhauDung;
    bool taiKhoanBiKhoa = false;
    bool chuaTungThietLap = false;

    if (ketQua != null) {
      final ketQuaChuoi = ketQua['ket_qua'] as String?;
      if (ketQuaChuoi == 'khoa') {
        taiKhoanBiKhoa = true;
        matKhauDung = false;
      } else if (ketQuaChuoi == 'dung') {
        matKhauDung = true;
        if (!await _kiemTraKichHoatLai(taiKhoan)) return;
        if (vaiTroDuocChon != 'Giảng viên' &&
            ketQua['thieu_email_khoi_phuc'] == true) {
          final daLuuEmail = await _boSungEmailKhoiPhuc(taiKhoan, matKhau);
          if (!mounted || !daLuuEmail) {
            await KetSatBaoMat.xoa('ai_session_$taiKhoan');
            // A cancelled mandatory email step must not keep an Auth session.
            try {
              await Supabase.instance.client.auth.signOut();
            } catch (_) {
              // The login screen remains open if the network has dropped.
            }
            return;
          }
        }
        await prefs.remove('sai_pass_count_$taiKhoan');
        _dongBoSauDangNhap(taiKhoan);
      } else if (ketQuaChuoi == 'chua_co') {
        chuaTungThietLap = true;
        final mkMacDinh = (vaiTroDuocChon == 'Giảng viên') ? 'admin' : taiKhoan;
        matKhauDung = matKhau == mkMacDinh;
      } else {
        matKhauDung = false;
        if (ketQua['so_lan_sai'] != null) {
          await prefs.setInt(
              'sai_pass_count_$taiKhoan', ketQua['so_lan_sai'] as int);
        }
      }
    } else {
      int soLanSai = prefs.getInt('sai_pass_count_$taiKhoan') ?? 0;
      if (soLanSai >= 5) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Tài khoản đã bị khóa cục bộ!'),
            backgroundColor: Colors.red));
        return;
      }
      final mkDaDoiCucBo = await KetSatBaoMat.doc('mat_khau_cua_$taiKhoan');
      final saltDaLuuCucBo = await KetSatBaoMat.doc('salt_cua_$taiKhoan');
      if (mkDaDoiCucBo == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa kết nối được máy chủ để đăng nhập lần đầu. Kiểm tra mạng rồi thử lại.'),
            backgroundColor: Colors.red));
        return;
      }
      final mkMacDinh = (vaiTroDuocChon == 'Giảng viên') ? 'admin' : taiKhoan;
      matKhauDung =
          kiemTraMatKhau(matKhau, mkDaDoiCucBo, saltDaLuuCucBo, mkMacDinh);
      if (!matKhauDung) {
        soLanSai++;
        await prefs.setInt('sai_pass_count_$taiKhoan', soLanSai);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sai tài khoản hoặc mật khẩu offline!'),
            backgroundColor: Colors.orange));
        return;
      }
      await prefs.remove('sai_pass_count_$taiKhoan');
    }

    if (taiKhoanBiKhoa) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Tài khoản này đã bị khóa!'),
          backgroundColor: Colors.red));
      return;
    }

    if (!matKhauDung) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sai Tài khoản hoặc Mật khẩu!'),
          backgroundColor: Colors.orange));
      return;
    }

    if (ketQua == null && prefs.getBool('xoa_dang_cho_$taiKhoan') == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Cần kết nối mạng để kiểm tra yêu cầu xóa tài khoản.'),
      ));
      return;
    }

    if (vaiTroDuocChon == 'Giảng viên') {
      if (chuaTungThietLap) {
        _hienThiThietLapLanDau(taiKhoan, 'Giảng viên', true);
        return;
      }
      final saltCucBo = taoSalt();
      await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
      await KetSatBaoMat.luu(
          'mat_khau_cua_$taiKhoan', hashMatKhau(matKhau, saltCucBo));
      await _xuLyLuuMatKhauThanhCong(taiKhoan, matKhau);
      if (!mounted) return;
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (context) => const DashboardGiangVien()));
    } else {
      String duLieuSV = '';
      try {
        duLieuSV =
            await rootBundle.loadString('assets/data/tai_khoan_sinh_vien.json');
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Lỗi hệ thống: Không tải được danh sách sinh viên!'),
            backgroundColor: Colors.red));
        return;
      }
      final List<dynamic> danhSachJson = json.decode(duLieuSV);
      bool dangNhapThanhCong = false;
      String tenTimThay = '';
      for (var sv in danhSachJson) {
        String maSVHienTai =
            sv['ma_sinh_vien']?.toString() ?? sv['maSV'] ?? sv['ma_sv'] ?? '';
        if (maSVHienTai.toString() == taiKhoan) {
          dangNhapThanhCong = true;
          tenTimThay =
              sv['ho_va_ten'] ?? sv['hoTen'] ?? sv['ten'] ?? 'Sinh viên';
          break;
        }
      }

      if (!mounted) return;
      if (dangNhapThanhCong) {
        if (chuaTungThietLap) {
          _hienThiThietLapLanDau(taiKhoan, tenTimThay, false);
          return;
        }
        final saltCucBo = taoSalt();
        await KetSatBaoMat.luu('salt_cua_$taiKhoan', saltCucBo);
        await KetSatBaoMat.luu(
            'mat_khau_cua_$taiKhoan', hashMatKhau(matKhau, saltCucBo));
        await _xuLyLuuMatKhauThanhCong(taiKhoan, matKhau);
        await prefs.setString('ma_sv_dang_nhap', taiKhoan);
        await prefs.setString('ten_sv_dang_nhap', tenTimThay);
        if (!mounted) return;
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(
                builder: (context) =>
                    DashboardSinhVien(tenSinhVien: tenTimThay)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Mã sinh viên này không có trong danh sách!'),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mainColor = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Màu chữ/icon luôn tương phản tốt với accent color hiện tại, dù người
    // dùng đổi accent thành tông sáng hay tối trong Cài đặt.
    final Color mauChu =
        isDark ? const Color(0xFF17243A) : mauChuTuongPhan(mainColor);
    final Color mauChuDauTich = mauChuTuongPhan(mauChu);
    final Color mauChuNutDangNhap = mauDamHoaNeuQuaSang(mainColor);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF0B1220),
                        Color.lerp(mainColor, Colors.black, 0.75)!,
                        const Color(0xFF12141C),
                      ]
                    : [
                        Color.lerp(mainColor, Colors.black, 0.55)!,
                        mainColor,
                        Color.lerp(mainColor, Colors.white, 0.55)!,
                      ],
              ),
            ),
          ),
          const Positioned.fill(child: TrangTriNenDangNhap()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 56),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _KhungLogoKinhMo(),
                    const SizedBox(height: 22),
                    // ==== KHỐI KÍNH MỜ (GLASSMORPHISM) BỌC FORM ĐĂNG NHẬP ====
                    ValueListenableBuilder<double>(
                      valueListenable: TrangThaiUngDung.glassBlurNotifier,
                      builder: (context, blurValue, child) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(
                                sigmaX: isDark ? 0 : blurValue,
                                sigmaY: isDark ? 0 : blurValue),
                            child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFFF4F7FC)
                                    : Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 30,
                                    offset: const Offset(0, 15),
                                  ),
                                ],
                              ),
                              child: child,
                            ),
                          ),
                        );
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ChonVaiTroKinhMo(
                            giaTri: vaiTroDuocChon,
                            onChon: (val) {
                              if (val == vaiTroDuocChon) return;
                              _taiKhoanController.clear();
                              _matKhauController.clear();
                              setState(() => vaiTroDuocChon = val);
                            },
                            mauChu: mauChu,
                            mainColor: mainColor,
                            isDark: false,
                          ),
                          const SizedBox(height: 16),
                          _o_TextFieldKinhMo(
                            controller: _taiKhoanController,
                            nhan: vaiTroDuocChon == 'Quản trị'
                                ? 'Email quản trị'
                                : 'Tài khoản / MSV',
                            icon: Icons.person_outline_rounded,
                            mauChu: mauChu,
                          ),
                          const SizedBox(height: 16),
                          _o_TextFieldKinhMo(
                            controller: _matKhauController,
                            nhan: 'Mật khẩu',
                            icon: Icons.lock_outline_rounded,
                            an: true,
                            mauChu: mauChu,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (vaiTroDuocChon != 'Quản trị') SizedBox(
                                height: 24,
                                width: 24,
                                child: Checkbox(
                                  value: _luuMatKhau,
                                  activeColor: mauChu,
                                  checkColor: mauChuDauTich,
                                  side: BorderSide(
                                      color: mauChu.withValues(alpha: 0.7)),
                                  onChanged: (bool? value) => setState(
                                      () => _luuMatKhau = value ?? false),
                                ),
                              ),
                              if (vaiTroDuocChon != 'Quản trị') const SizedBox(width: 8),
                              if (vaiTroDuocChon != 'Quản trị') Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: GestureDetector(
                                    onTap: () => setState(
                                        () => _luuMatKhau = !_luuMatKhau),
                                    child: Text('Lưu thông tin đăng nhập',
                                        style: TextStyle(
                                            fontSize: 13, color: mauChu))),
                              ),
                              const Spacer(),
                              if (vaiTroDuocChon != 'Quản trị') Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(10, 10)),
                                  onPressed: () => _hienThiQuenMatKhau(context),
                                  child: Text('Quên mật khẩu?',
                                      style: TextStyle(
                                          color: mauChu,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          fontStyle: FontStyle.italic)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: xuLyDangNhap,
                              style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      isDark ? mauChuNutDangNhap : Colors.white,
                                  foregroundColor:
                                      isDark ? Colors.white : mauChuNutDangNhap,
                                  elevation: 0,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 18),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14))),
                              child: const Text('ĐĂNG NHẬP',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.0)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: HieuUngLeDangNhap()),
        ],
      ),
    );
  }
}

// Ô nhập liệu kiểu "kính mờ" dùng riêng cho trang đăng nhập: nền mờ, viền
// mảnh bán trong suốt, chữ và icon dùng [mauChu] - màu tự động tương phản
// với accent color hiện tại để luôn đọc được dù người dùng đổi màu giao diện.
class _o_TextFieldKinhMo extends StatefulWidget {
  final TextEditingController controller;
  final String nhan;
  final IconData icon;
  final bool an;
  final Color mauChu;
  const _o_TextFieldKinhMo({
    required this.controller,
    required this.nhan,
    required this.icon,
    required this.mauChu,
    this.an = false,
  });

  @override
  State<_o_TextFieldKinhMo> createState() => _o_TextFieldKinhMoState();
}

class _o_TextFieldKinhMoState extends State<_o_TextFieldKinhMo> {
  bool _hienMatKhau = false;

  @override
  Widget build(BuildContext context) {
    final Color mauChu = widget.mauChu;
    return TextField(
      controller: widget.controller,
      obscureText: widget.an && !_hienMatKhau,
      style: TextStyle(color: mauChu),
      cursorColor: mauChu,
      decoration: InputDecoration(
        labelText: widget.nhan,
        labelStyle: TextStyle(color: mauChu.withValues(alpha: 0.85)),
        prefixIcon: Icon(widget.icon, color: mauChu.withValues(alpha: 0.85)),
        suffixIcon: widget.an
            ? IconButton(
                icon: Icon(
                    _hienMatKhau
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: mauChu.withValues(alpha: 0.85)),
                onPressed: () => setState(() => _hienMatKhau = !_hienMatKhau),
              )
            : null,
        filled: true,
        fillColor: mauChu.withValues(alpha: 0.12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: mauChu.withValues(alpha: 0.4)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: mauChu, width: 1.5),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ==========================================
// TRANG THÔNG BÁO (DÙNG CHUNG CHO SV & GV)
// ==========================================
// [choSinhVien] = true  -> hiển thị thông báo hệ thống + thông báo từ phía
//                           Giảng viên (duyệt, yêu cầu sửa, nội dung mới...).
// [choSinhVien] = false -> hiển thị thông báo hệ thống + thông báo từ phía
//                           Sinh viên (nộp nhật ký mới...).
