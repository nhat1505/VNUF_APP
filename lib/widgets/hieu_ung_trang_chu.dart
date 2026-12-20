import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';

// ==========================================================================
// HIỆU ỨNG NỀN TRANG CHỦ: theo NGÀY LỄ, theo THỜI TIẾT (mưa/nắng), theo MÙA.
// - Chỉ là lớp vẽ phủ lên trên, bọc IgnorePointer nên KHÔNG chặn thao tác.
// - Tự dừng khi: rời tab trang chủ, app xuống nền, hoặc máy bật "giảm chuyển động".
// - Có nút nhỏ để người dùng tắt/bật (nhớ lựa chọn).
// - Thời tiết lấy từ Open-Meteo (miễn phí, không cần key) theo toạ độ cố định
//   của trường => KHÔNG cần xin quyền vị trí. Mất mạng thì dùng ngày lễ/mùa.
// ==========================================================================

enum KieuHieuUng {
  khong,
  mua,
  nang,
  hoaDao,
  hoaMai,
  laVang,
  tuyet,
  suong,
  saoLe
}

enum LeTrangTri { khong, tet, trungThu, giangSinh, quocKhanh, ngayLe }

/// Làm mới trang trí vào đầu ngày và khi ứng dụng trở lại.
class TheoNgay extends StatefulWidget {
  final Widget Function(DateTime) builder;
  const TheoNgay({super.key, required this.builder});

  @override
  State<TheoNgay> createState() => TheoNgayState();
}

class TheoNgayState extends State<TheoNgay> with WidgetsBindingObserver {
  DateTime _ngay = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _henNgayMoi();
  }

  void _henNgayMoi() {
    _timer?.cancel();
    final now = DateTime.now();
    _timer = Timer(
        DateTime(now.year, now.month, now.day + 1).difference(now), _capNhat);
  }

  void _capNhat() {
    if (!mounted) return;
    setState(() => _ngay = DateTime.now());
    _henNgayMoi();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _capNhat();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_ngay);
}

/// Trang trí nền đăng nhập phía sau biểu mẫu.
class TrangTriNenDangNhap extends StatelessWidget {
  const TrangTriNenDangNhap({super.key});

  @override
  Widget build(BuildContext context) {
    return TheoNgay(builder: (ngay) {
      final le = leTrangTriHomNay(ngay);
      if (le == LeTrangTri.khong) return const SizedBox.shrink();
      return IgnorePointer(
        child: ExcludeSemantics(
          child: CustomPaint(painter: _VeNenLe(le), size: Size.infinite),
        ),
      );
    });
  }
}

final ValueNotifier<bool> dangCoTuyet = ValueNotifier(false);

/// Vùng màu đầu trang, bao gồm hàng thống kê và tuyết rơi phía trên.
class NenDauTrangLe extends StatefulWidget {
  final Widget child;
  final Color mau;
  const NenDauTrangLe({super.key, required this.child, required this.mau});

  @override
  State<NenDauTrangLe> createState() => _NenDauTrangLeState();
}

class _NenDauTrangLeState extends State<NenDauTrangLe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );

  void _capNhat() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    dangCoTuyet.addListener(_capNhat);
    TrangThaiUngDung.hieuUngTrangChuNotifier.addListener(_capNhat);
  }

  @override
  void dispose() {
    dangCoTuyet.removeListener(_capNhat);
    TrangThaiUngDung.hieuUngTrangChuNotifier.removeListener(_capNhat);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TheoNgay(
      builder: (ngay) => _dungDauTrang(context, leTrangTriHomNay(ngay)));

  Widget _dungDauTrang(BuildContext context, LeTrangTri le) {
    final bat = dangCoTuyet.value &&
        TrangThaiUngDung.hieuUngTrangChuNotifier.value &&
        !MediaQuery.of(context).disableAnimations;
    final coHoa = le != LeTrangTri.khong && le != LeTrangTri.giangSinh &&
        TrangThaiUngDung.hieuUngTrangChuNotifier.value &&
        !MediaQuery.of(context).disableAnimations;
    if ((bat || coHoa) && !_clock.isAnimating) _clock.repeat();
    if (!bat && !coHoa && _clock.isAnimating) _clock.stop();
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: nenHeaderTrong(
                  widget.mau, Theme.of(context).scaffoldBackgroundColor),
            ),
          ),
        ),
        // Họa tiết nằm trên nền màu và phía sau nội dung.
        const Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: TrangTriLeDecoration(),
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
        widget.child,
        if (coHoa)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _VeHoaRoiDauTrang(_clock, le)),
                ),
              ),
            ),
          ),
        if (bat)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                    painter: _VeTuyetDauTrang(_clock,
                        Theme.of(context).brightness == Brightness.light)),
              ),
            ),
          ),
      ],
    );
  }
}

class _VeHoaRoiDauTrang extends CustomPainter {
  final Animation<double> clock;
  final LeTrangTri le;
  _VeHoaRoiDauTrang(this.clock, this.le) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final p = Paint()..isAntiAlias = true;
    for (var i = 0; i < 18; i++) {
      final phase = (i * 0.381966 + clock.value * (1 + i % 3)) % 1;
      final x = ((i * 0.618034 + math.sin(phase * 6.28 + i) * 0.025) % 1) * size.width;
      final y = phase * size.height;
      final color = le == LeTrangTri.quocKhanh
          ? (i.isEven ? const Color(0xFFFFD54F) : const Color(0xFFEF5350))
          : le == LeTrangTri.tet
              ? (i.isEven ? const Color(0xFFFFCA28) : const Color(0xFFF48FB1))
              : const Color(0xFFFFCA58);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(phase * 4 + i);
      _veBongHoa(canvas, p, 7.0 + (i % 4) * 2.0,
          color.withValues(alpha: 0.60 + (i % 3) * 0.13));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _VeHoaRoiDauTrang old) =>
      old.clock != clock || old.le != le;
}
class _VeTuyetDauTrang extends CustomPainter {
  final Animation<double> clock;
  final bool sang;
  _VeTuyetDauTrang(this.clock, this.sang) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    for (var i = 0; i < 40; i++) {
      final x =
          ((i * 0.6180339 + math.sin(clock.value * math.pi * 2 + i) * 0.018) %
                  1) *
              size.width;
      final y =
          ((i * 0.381966 + clock.value * (1 + (i % 3))) % 1) * size.height;
      final r = 1.2 + (i % 4) * 0.65;
      p.color = (sang ? const Color(0xFF72C6F5) : Colors.white)
          .withValues(alpha: 0.42 + (i % 4) * 0.13);
      if (sang) canvas.drawCircle(Offset(x, y), r + 0.6, p);
      if (sang) p.color = Colors.white.withValues(alpha: 0.85);
      canvas.drawCircle(Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _VeTuyetDauTrang old) =>
      old.clock != clock || old.sang != sang;
}

/// Họa tiết trên lớp màu đầu trang và băng trên viền thẻ.
class TrangTriLeDecoration extends Decoration {
  final bool vien;
  final int hatGiong;
  const TrangTriLeDecoration({this.vien = false, this.hatGiong = 0});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _TrangTriLePainter(vien, hatGiong, onChanged);
}

class _TrangTriLePainter extends BoxPainter {
  final bool vien;
  final int hatGiong;
  final VoidCallback? thayDoi;
  _TrangTriLePainter(this.vien, this.hatGiong, this.thayDoi) {
    if (thayDoi != null) {
      if (vien) dangCoTuyet.addListener(thayDoi!);
      TrangThaiUngDung.hieuUngTrangChuNotifier.addListener(thayDoi!);
    }
  }

  @override
  void dispose() {
    if (thayDoi != null) {
      if (vien) dangCoTuyet.removeListener(thayDoi!);
      TrangThaiUngDung.hieuUngTrangChuNotifier.removeListener(thayDoi!);
    }
    super.dispose();
  }

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final le = leTrangTriHomNay(DateTime.now());
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.clipRect(Offset.zero & size);
    if (!vien) {
      if (TrangThaiUngDung.hieuUngTrangChuNotifier.value &&
          le != LeTrangTri.khong) {
        _VeNenLe(le).paint(canvas, size);
        final p = Paint()..isAntiAlias = true;
        if (le == LeTrangTri.tet) {
          // Bánh chưng ở góc, phía trên vùng nội dung.
          final x = size.width - 30.0;
          canvas.save();
          canvas.translate(x, 18);
          canvas.rotate(-0.18);
          final banh = RRect.fromRectAndRadius(
              const Rect.fromLTWH(-12, -12, 24, 24), const Radius.circular(3));
          canvas.drawRRect(banh, p..color = const Color(0xFF36834A));
          p
            ..color = const Color(0xFFD6E7A4)
            ..strokeWidth = 1.5;
          for (final d in [-5.0, 5.0]) {
            canvas.drawLine(Offset(d, -12), Offset(d, 12), p);
            canvas.drawLine(Offset(-12, d), Offset(12, d), p);
          }
          canvas.restore();
        } else if (le == LeTrangTri.giangSinh) {
          for (final x in [8.0, size.width - 22]) {
            final snow = Path()
              ..moveTo(x, 0)
              ..lineTo(x + 14, 0)
              ..lineTo(x + 10, 12)
              ..lineTo(x + 7, 4)
              ..lineTo(x + 3, 8)
              ..close();
            canvas.drawPath(snow, p..color = const Color(0xDDF0FCFF));
          }
        }
      }
    } else if (dangCoTuyet.value &&
        TrangThaiUngDung.hieuUngTrangChuNotifier.value) {
      final p = Paint()..isAntiAlias = true;
      final rect = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1.5),
        const Radius.circular(21),
      );
      // Lớp sương mỏng và ánh băng chạy quanh viền.
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0x4469C8EF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawRRect(rect, p);
      p
        ..maskFilter = null
        ..strokeWidth = 1.8
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE9FAFF), Color(0x997DD8F5), Color(0x3372BFE4)],
        ).createShader(Offset.zero & size);
      canvas.drawRRect(rect, p);
      p
        ..shader = null
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xBBDDF7FF);
      // Rải cụm tinh thể theo chu vi. Hạt giống cố định giữ vị trí khi vẽ lại.
      final rng = math.Random(hatGiong);
      final duongVien = Path()..addRRect(rect);
      final metric = duongVien.computeMetrics().first;
      final soCum = 3 + rng.nextInt(5);
      for (var i = 0; i < soCum; i++) {
        final viTri =
            ((i + 0.15 + rng.nextDouble() * 0.7) / soCum) * metric.length;
        final tangent = metric.getTangentForOffset(viTri);
        if (tangent == null) continue;
        canvas.save();
        canvas.translate(tangent.position.dx, tangent.position.dy);
        canvas.rotate(tangent.angle);
        final dai = 5.0 + rng.nextDouble() * 7;
        final rong = 2.0 + rng.nextDouble() * 3;
        p.color = Colors.white.withValues(alpha: 0.45 + rng.nextDouble() * 0.4);
        canvas.drawLine(Offset(-dai / 2, 0), Offset(dai / 2, 0), p);
        for (final d in [-0.25, 0.15]) {
          final x = dai * d;
          canvas.drawLine(Offset(x, 0), Offset(x + 2, -rong), p);
          canvas.drawLine(Offset(x, 0), Offset(x + 2, rong), p);
        }
        canvas.restore();
      }
    }
    canvas.restore();
  }
}

class VeMuNoel extends CustomPainter {
  const VeMuNoel();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    final mu = Path()
      ..moveTo(2, 15)
      ..quadraticBezierTo(6, 1, 17, 2)
      ..quadraticBezierTo(22, 3, 22, 9)
      ..quadraticBezierTo(18, 6, 16, 10)
      ..lineTo(19, 16)
      ..close();
    canvas.drawPath(mu, p..color = const Color(0xFFE53935));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(1, 13, 19, 5), const Radius.circular(3)),
        p..color = const Color(0xFFFFF7E8));
    canvas.drawCircle(const Offset(22, 10), 3.5, p..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant VeMuNoel old) => false;
}

/// Quốc kỳ Việt Nam với màu đỏ và vàng cố định.
void _veQuocKy(Canvas canvas, Rect rect) {
  final paint = Paint()..isAntiAlias = true;
  canvas.drawRect(rect, paint..color = const Color(0xFFDA251D));
  final center = rect.center;
  final radius = rect.height * 0.30;
  final star = Path();
  for (var i = 0; i < 10; i++) {
    final angle = -math.pi / 2 + i * math.pi / 5;
    final r = i.isEven ? radius : radius * 0.382;
    final point = center + Offset(math.cos(angle), math.sin(angle)) * r;
    if (i == 0) {
      star.moveTo(point.dx, point.dy);
    } else {
      star.lineTo(point.dx, point.dy);
    }
  }
  canvas.drawPath(star..close(), paint..color = const Color(0xFFFFD700));
}
/// Họa tiết nhỏ gắn vào chữ cuối tên trên trang chủ.
class VeHoaVanLe extends CustomPainter {
  final LeTrangTri le;
  const VeHoaVanLe(this.le);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 28, size.height / 24);
    final p = Paint()..isAntiAlias = true;
    if (le == LeTrangTri.quocKhanh) {
      _veQuocKy(canvas, const Rect.fromLTWH(2, 4, 24, 16));
    } else if (le == LeTrangTri.tet) {
      p
        ..color = const Color(0xFF986044)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(3, 21), const Offset(23, 5), p);
      for (final item in const [
        (Offset(9, 13), Color(0xFFFFCF43)),
        (Offset(20, 7), Color(0xFFFFA7C5)),
      ]) {
        for (var i = 0; i < 5; i++) {
          final a = i * 2 * math.pi / 5;
          canvas.drawCircle(item.$1 + Offset(math.cos(a), math.sin(a)) * 3.5,
              3, p..color = item.$2);
        }
        canvas.drawCircle(item.$1, 1.8, p..color = const Color(0xFFFFE49A));
      }
    } else {
      if (le == LeTrangTri.trungThu) {
        canvas.drawLine(const Offset(14, 0), const Offset(14, 5),
            p..color = const Color(0xFFFFDA87)..strokeWidth = 1.5);
      }
      final star = Path();
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final r = i.isEven ? 11.0 : 4.8;
        final pt = const Offset(14, 13) + Offset(math.cos(a), math.sin(a)) * r;
        if (i == 0) {
          star.moveTo(pt.dx, pt.dy);
        } else {
          star.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(star..close(), p..color = const Color(0xFFFFCA45));
      if (le == LeTrangTri.trungThu) {
        canvas.drawCircle(const Offset(14, 13), 2.3,
            p..color = const Color(0xFFE96368));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant VeHoaVanLe old) => old.le != le;
}
/// Vẽ một bông hoa riêng cho các hạt hoa đang rơi.
void _veBongHoa(Canvas canvas, Paint paint, double size, Color color) {
  final banKinh = size * 0.23;
  paint.color = color;
  for (var i = 0; i < 5; i++) {
    final a = i * 2 * math.pi / 5;
    canvas.drawCircle(
        Offset(math.cos(a), math.sin(a)) * (size * 0.26), banKinh, paint);
  }
  paint.color = Color.lerp(color, const Color(0xFFFFDA62), 0.85)!;
  canvas.drawCircle(Offset.zero, size * 0.13, paint);
}
class _VeNenLe extends CustomPainter {
  final LeTrangTri le;
  _VeNenLe(this.le);

  @override
  void paint(Canvas canvas, Size size) {
    if (le == LeTrangTri.quocKhanh) return;
    final scale = math.min(size.width / 390, 1.25);
    final p = Paint()..isAntiAlias = true;
    for (final right in [false, true]) {
      canvas.save();
      if (right) {
        canvas.translate(size.width, 0);
        canvas.scale(-scale, scale);
      } else {
        canvas.scale(scale);
      }
      if (le == LeTrangTri.tet) {
        final branch = Path()
          ..moveTo(-12, 112)
          ..quadraticBezierTo(28, 63, 95, 32)
          ..moveTo(23, 70)
          ..quadraticBezierTo(31, 38, 48, 20)
          ..moveTo(53, 51)
          ..lineTo(91, 57);
        canvas.drawPath(
            branch,
            p
              ..color = const Color(0x997B4934)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round);
        p.style = PaintingStyle.fill;
        final flower =
            right ? const Color(0xFFFFA7C5) : const Color(0xFFFFCF43);
        for (final at in const [
          Offset(12, 88),
          Offset(29, 55),
          Offset(47, 22),
          Offset(65, 45),
          Offset(92, 31),
          Offset(90, 57)
        ]) {
          for (var i = 0; i < 5; i++) {
            final a = i * 2 * math.pi / 5;
            canvas.drawCircle(at + Offset(math.cos(a), math.sin(a)) * 5, 4.5,
                p..color = flower);
          }
          canvas.drawCircle(at, 2.5, p..color = const Color(0xFFFFE082));
        }
      } else if (le == LeTrangTri.giangSinh || le == LeTrangTri.trungThu) {
        for (final x in [24.0, 65.0]) {
          final y = x == 24 ? 65.0 : 36.0;
          canvas.drawLine(
              Offset(x, 0),
              Offset(x, y),
              p
                ..color = const Color(0x99FFE0A0)
                ..strokeWidth = 1.5);
          if (le == LeTrangTri.trungThu) {
            final star = Path();
            for (var i = 0; i < 10; i++) {
              final a = -math.pi / 2 + i * math.pi / 5;
              final pt = Offset(x, y + 11) +
                  Offset(math.cos(a), math.sin(a)) * (i.isEven ? 13 : 6);
              if (i == 0) {
                star.moveTo(pt.dx, pt.dy);
              } else {
                star.lineTo(pt.dx, pt.dy);
              }
            }
            canvas.drawPath(star..close(), p..color = const Color(0xFFFFC94D));
          } else {
            canvas.drawCircle(
                Offset(x, y + 9), 6, p..color = const Color(0xFFE95D68));
            canvas.drawCircle(
                Offset(x - 2, y + 7), 1.8, p..color = Colors.white70);
          }
        }
      } else {
        for (final at in const [
          Offset(15, 25),
          Offset(48, 47),
          Offset(83, 21)
        ]) {
          canvas.drawCircle(at, 3, p..color = const Color(0xCCFFD66B));
        }
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _VeNenLe old) => old.le != le;
}

DateTime _ngayThuNghiem(DateTime now) {
  const giaTri = String.fromEnvironment('NGAY_TEST_LE');
  if (!kDebugMode || giaTri.isEmpty) return now;
  return DateTime.tryParse(giaTri) ?? now;
}

LeTrangTri leTrangTriHomNay(DateTime now) {
  now = _ngayThuNghiem(now);
  final le = _leSapToi(now);
  if (le == KieuHieuUng.saoLe && _trongKyLe(now, DateTime(now.year, 9, 2))) {
    return LeTrangTri.quocKhanh;
  }
  if (le == null) return LeTrangTri.khong;
  return switch (le) {
    KieuHieuUng.hoaMai => LeTrangTri.tet,
    KieuHieuUng.tuyet => LeTrangTri.giangSinh,
    _ => _laTrungThu(now) ? LeTrangTri.trungThu : LeTrangTri.ngayLe,
  };
}

bool _trongKyLe(DateTime now, DateTime ngayLe) {
  // So sánh ngày lịch để không bị lệch khi múi giờ đổi giờ mùa hè.
  final ngay = DateTime.utc(now.year, now.month, now.day);
  final le = DateTime.utc(ngayLe.year, ngayLe.month, ngayLe.day);
  final conLai = le.difference(ngay).inDays;
  return conLai >= 0 && conLai <= 5;
}

bool _laTrungThu(DateTime now) {
  final tt = _trungThu[now.year];
  return tt != null && _trongKyLe(now, tt);
}

/// Trang trí quanh logo theo ngày lễ, giữ nguyên phần logo ở giữa.
class TrangTriLogoLe extends StatelessWidget {
  const TrangTriLogoLe({super.key});

  @override
  Widget build(BuildContext context) {
    return TheoNgay(builder: (ngay) {
      final le = leTrangTriHomNay(ngay);
      if (le == LeTrangTri.khong) return const SizedBox.shrink();
      return IgnorePointer(
        child: SizedBox(
          width: 150,
          height: 150,
          child: CustomPaint(painter: _VeTrangTriLogo(le)),
        ),
      );
    });
  }
}

/// Hạt trang trí ngày lễ trên màn hình đăng nhập.
class HieuUngLeDangNhap extends StatelessWidget {
  const HieuUngLeDangNhap({super.key});

  @override
  Widget build(BuildContext context) => TheoNgay(builder: (ngay) {
        final le = leTrangTriHomNay(ngay);
        return _HatLeDangNhap(key: ValueKey(le), le: le);
      });
}

class _HatLeDangNhap extends StatefulWidget {
  final LeTrangTri le;
  const _HatLeDangNhap({super.key, required this.le});

  @override
  State<_HatLeDangNhap> createState() => _HieuUngLeDangNhapState();
}

class _HieuUngLeDangNhapState extends State<_HatLeDangNhap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );
  final _random = math.Random(42);
  late final List<_Hat> _hat;
  late final LeTrangTri _le;

  @override
  void initState() {
    super.initState();
    _le = widget.le;
    final kieu = _le == LeTrangTri.giangSinh
        ? KieuHieuUng.tuyet
        : _le == LeTrangTri.tet
            ? KieuHieuUng.hoaDao
            : KieuHieuUng.saoLe;
    _hat = List.generate(24, (_) => _Hat.moi(kieu, _random, khoiTao: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_le != LeTrangTri.khong && !MediaQuery.of(context).disableAnimations) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_le == LeTrangTri.khong || MediaQuery.of(context).disableAnimations) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _VeHatDangNhap(_clock, _hat, _le),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _VeHatDangNhap extends CustomPainter {
  final Animation<double> clock;
  final List<_Hat> hat;
  final LeTrangTri le;
  _VeHatDangNhap(this.clock, this.hat, this.le) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    for (final h in hat) {
      final y =
          (h.y + clock.value * (le == LeTrangTri.giangSinh ? 3 : 2)) % 1.08;
      final x = (h.x + math.sin(y * 6 + h.pha) * 0.025) * size.width;
      canvas.save();
      canvas.translate(x, y * size.height);
      if (le == LeTrangTri.giangSinh) {
        canvas.drawCircle(Offset.zero, h.kichThuoc.clamp(1.5, 4.0),
            p..color = Colors.white.withValues(alpha: 0.8));
      } else {
        canvas.rotate(y * 5 + h.goc);
        p.color = (le == LeTrangTri.tet
                ? (h.mau.isEven
                    ? const Color(0xFFFFCA28)
                    : const Color(0xFFF48FB1))
                : const Color(0xFFFFCA28))
            .withValues(alpha: 0.8);
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset.zero,
                width: h.kichThuoc,
                height: h.kichThuoc * 0.6),
            p);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _VeHatDangNhap old) => old.le != le;
}

class _VeTrangTriLogo extends CustomPainter {
  final LeTrangTri le;
  _VeTrangTriLogo(this.le);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    canvas.save();
    canvas.scale(size.width / 150, size.height / 150);
    if (le == LeTrangTri.giangSinh) {
      canvas.save();
      canvas.translate(97, 22);
      canvas.rotate(0.28);
      final hat = Path()
        ..moveTo(-24, 9)
        ..quadraticBezierTo(-18, -22, 7, -24)
        ..quadraticBezierTo(22, -22, 25, -4)
        ..quadraticBezierTo(15, -11, 10, 10)
        ..close();
      canvas.drawPath(hat, p..color = const Color(0xFFCE263B));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(-27, 5, 40, 9), const Radius.circular(5)),
          p..color = Colors.white);
      canvas.drawCircle(const Offset(25, -3), 5, p..color = Colors.white);
      canvas.restore();
    } else if (le == LeTrangTri.tet) {
      _veBanhChung(canvas, p, const Offset(119, 119), 22);
      _veHoa(canvas, p, const Offset(24, 36), const Color(0xFFFFCA28));
      _veHoa(canvas, p, const Offset(37, 24), const Color(0xFFF48FB1));
    } else if (le == LeTrangTri.trungThu) {
      _veSao(canvas, p, const Offset(121, 29), 13);
    } else {
      _veHoa(canvas, p, const Offset(122, 29), const Color(0xFFEF5350));
    }
    canvas.restore();
  }

  void _veBanhChung(Canvas canvas, Paint p, Offset at, double size) {
    final rect = Rect.fromCenter(center: at, width: size, height: size);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        p..color = const Color(0xFF388E3C));
    p.color = const Color(0xFFFFD54F);
    p.strokeWidth = 1.5;
    for (final d in [-0.22, 0.22]) {
      canvas.drawLine(Offset(at.dx + size * d, rect.top),
          Offset(at.dx + size * d, rect.bottom), p);
      canvas.drawLine(Offset(rect.left, at.dy + size * d),
          Offset(rect.right, at.dy + size * d), p);
    }
  }

  void _veHoa(Canvas canvas, Paint p, Offset at, Color color) {
    for (var i = 0; i < 5; i++) {
      final angle = i * 2 * math.pi / 5;
      canvas.drawCircle(at + Offset(math.cos(angle), math.sin(angle)) * 5, 4.5,
          p..color = color);
    }
    canvas.drawCircle(at, 3, p..color = const Color(0xFFFFE082));
  }

  void _veSao(Canvas canvas, Paint p, Offset at, double radius) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? radius : radius * 0.45;
      final point = at + Offset(math.cos(angle), math.sin(angle)) * r;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path..close(), p..color = const Color(0xFFFFCA28));
  }

  @override
  bool shouldRepaint(covariant _VeTrangTriLogo old) => old.le != le;
}

// ---------------- CẤU HÌNH DỄ SỬA ----------------
// Toạ độ để lấy thời tiết (mặc định: khu vực Xuân Mai, Hà Nội). Đổi nếu cần.
const double _kViDo = 20.90;
const double _kKinhDo = 105.58;

// Ngày MÙNG 1 TẾT NGUYÊN ĐÁN (dương lịch) và ngày RẰM THÁNG 8 (Trung thu).
// Bảng nhập tay vì âm lịch không tính bằng công thức đơn giản. Hãy đối chiếu
// lại với lịch trước khi phát hành; thêm năm mới vào cuối bảng.
final Map<int, DateTime> _tetNguyenDan = {
  2026: DateTime(2026, 2, 17),
  2027: DateTime(2027, 2, 6),
  2028: DateTime(2028, 1, 26),
  2029: DateTime(2029, 2, 13),
  2030: DateTime(2030, 2, 3),
};
final Map<int, DateTime> _trungThu = {
  2026: DateTime(2026, 9, 25),
  2027: DateTime(2027, 9, 15),
  2028: DateTime(2028, 10, 3),
  2029: DateTime(2029, 9, 22),
  2030: DateTime(2030, 9, 12),
};

// Ngày lễ dương lịch (tháng*100 + ngày) -> kiểu hiệu ứng.
const Map<int, KieuHieuUng> _leDuongLich = {
  101: KieuHieuUng.saoLe, // Tết Dương lịch
  308: KieuHieuUng.hoaDao, // Quốc tế Phụ nữ
  430: KieuHieuUng.saoLe, // Giải phóng miền Nam
  501: KieuHieuUng.saoLe, // Quốc tế Lao động
  902: KieuHieuUng.saoLe, // Quốc khánh
  1020: KieuHieuUng.hoaDao, // Phụ nữ Việt Nam
  1120: KieuHieuUng.hoaDao, // Nhà giáo Việt Nam
  1225: KieuHieuUng.tuyet,
};

KieuHieuUng? _leSapToi(DateTime now) {
  now = _ngayThuNghiem(now);
  final lich = <(DateTime, KieuHieuUng)>[];
  // Xét cả năm kế tiếp để đón Tết Dương lịch từ tháng 12.
  for (final nam in [now.year, now.year + 1]) {
    final tet = _tetNguyenDan[nam];
    final tt = _trungThu[nam];
    if (tet != null) lich.add((tet, KieuHieuUng.hoaMai));
    if (tt != null) lich.add((tt, KieuHieuUng.saoLe));
    for (final muc in _leDuongLich.entries) {
      lich.add((DateTime(nam, muc.key ~/ 100, muc.key % 100), muc.value));
    }
  }
  // Khi hai kỳ lễ chồng nhau, ưu tiên ngày lễ gần nhất sắp tới.
  lich.sort((a, b) => a.$1.compareTo(b.$1));
  for (final muc in lich) {
    if (_trongKyLe(now, muc.$1)) return muc.$2;
  }
  return null;
}

KieuHieuUng? _hieuUngNgayLe(DateTime now) => _leSapToi(now);
// Hiệu ứng "nền" theo mùa khi không có lễ và trời không mưa/nắng rõ.
KieuHieuUng _hieuUngTheoMua(DateTime now) {
  switch (now.month) {
    case 2:
    case 3:
    case 4:
      return KieuHieuUng.hoaDao; // xuân
    case 9:
    case 10:
    case 11:
      return KieuHieuUng.laVang; // thu
    case 12:
    case 1:
      return KieuHieuUng.suong; // đông
    default:
      return KieuHieuUng.khong; // hè: để dành cho nắng/mưa thực tế
  }
}

// THỨ TỰ ƯU TIÊN (muốn đổi thì chỉ sửa hàm này):
// ngày lễ > mưa > nắng > mùa.
KieuHieuUng chonKieuHieuUng(DateTime now, KieuHieuUng? thoiTiet) {
  final le = _hieuUngNgayLe(now);
  if (le != null) return le;
  if (thoiTiet != null) return thoiTiet;
  return _hieuUngTheoMua(now);
}

// ---------------- THỜI TIẾT (Open-Meteo, cache 30 phút) ----------------
class DichVuThoiTiet {
  static const _tuoiToiDa = Duration(minutes: 30);

  // Trả về mưa / nắng / null (mây, đêm, lỗi mạng...).
  static Future<KieuHieuUng?> layHieuUng() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final luc = prefs.getInt('thoi_tiet_luc_ms') ?? 0;
      final cu = DateTime.now().millisecondsSinceEpoch - luc;
      int? ma = prefs.getInt('thoi_tiet_ma');
      int? ban = prefs.getInt('thoi_tiet_ban_ngay');
      if (ma == null || ban == null || cu > _tuoiToiDa.inMilliseconds) {
        final moi = await _goiApi();
        if (moi != null) {
          ma = moi.$1;
          ban = moi.$2;
          await prefs.setInt('thoi_tiet_ma', ma);
          await prefs.setInt('thoi_tiet_ban_ngay', ban);
          await prefs.setInt(
              'thoi_tiet_luc_ms', DateTime.now().millisecondsSinceEpoch);
        } else if (cu > const Duration(hours: 3).inMilliseconds) {
          return null; // dữ liệu cache quá cũ, bỏ qua
        }
      }
      if (ma == null || ban == null) return null;
      return _anhXaMaThoiTiet(ma, ban == 1);
    } catch (_) {
      return null;
    }
  }

  static Future<(int, int)?> _goiApi() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse('https://api.open-meteo.com/v1/forecast'
          '?latitude=$_kViDo&longitude=$_kKinhDo&current=weather_code,is_day');
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final noiDung = await res.transform(utf8.decoder).join();
      final cur = (json.decode(noiDung) as Map<String, dynamic>)['current']
          as Map<String, dynamic>?;
      final ma = (cur?['weather_code'] as num?)?.toInt();
      final ban = (cur?['is_day'] as num?)?.toInt();
      if (ma == null || ban == null) return null;
      return (ma, ban);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  // Mã WMO: 51-67 mưa phùn/mưa, 80-82 mưa rào, 95-99 dông. 0-1 quang.
  static KieuHieuUng? _anhXaMaThoiTiet(int ma, bool banNgay) {
    if ((ma >= 71 && ma <= 77) || ma == 85 || ma == 86)
      return KieuHieuUng.tuyet;
    final mua = (ma >= 51 && ma <= 67) || (ma >= 80 && ma <= 82) || ma >= 95;
    if (mua) return KieuHieuUng.mua;
    if (banNgay && (ma == 0 || ma == 1)) return KieuHieuUng.nang;
    return null;
  }
}

// ---------------- WIDGET ----------------
class HieuUngTrangChu extends StatefulWidget {
  /// true khi tab trang chủ đang hiển thị (để dừng animation khi ở tab khác).
  final bool hoatDong;
  const HieuUngTrangChu({super.key, this.hoatDong = true});

  @override
  State<HieuUngTrangChu> createState() => _HieuUngTrangChuState();
}

class _HieuUngTrangChuState extends State<HieuUngTrangChu>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  Timer? _henLe;
  final ValueNotifier<int> _khung = ValueNotifier<int>(0);
  final math.Random _rng = math.Random();

  bool get _bat => TrangThaiUngDung.hieuUngTrangChuNotifier.value;
  bool _appHienThi = true;
  bool _giamChuyenDong = false;
  KieuHieuUng _kieu = KieuHieuUng.khong;
  List<_Hat> _hat = [];
  Duration _lanTruoc = Duration.zero;
  double _tg = 0; // thời gian tích luỹ (giây) cho hiệu ứng nắng

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_moiKhung);
    TrangThaiUngDung.hieuUngTrangChuNotifier.addListener(_doiCaiDat);
    _kieu = chonKieuHieuUng(DateTime.now(), null);
    dangCoTuyet.value = _kieu == KieuHieuUng.tuyet;
    _taoHat();
    _henNgayLeMoi();
    _khoiDong();
  }

  void _henNgayLeMoi() {
    _henLe?.cancel();
    final now = DateTime.now();
    _henLe =
        Timer(DateTime(now.year, now.month, now.day + 1).difference(now), () {
      if (!mounted) return;
      _lamMoiThoiTiet();
      _henNgayLeMoi();
    });
  }

  Future<void> _khoiDong() async {
    _capNhatTicker();
    await _lamMoiThoiTiet();
  }

  Future<void> _lamMoiThoiTiet() async {
    final tt = await DichVuThoiTiet.layHieuUng();
    if (!mounted) return;
    final moi = chonKieuHieuUng(DateTime.now(), tt);
    if (moi != _kieu) {
      setState(() {
        _kieu = moi;
        dangCoTuyet.value = _kieu == KieuHieuUng.tuyet;
        _taoHat();
      });
    }
    _capNhatTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final giam = MediaQuery.of(context).disableAnimations;
    if (giam != _giamChuyenDong) {
      _giamChuyenDong = giam;
      _capNhatTicker();
    }
  }

  @override
  void didUpdateWidget(covariant HieuUngTrangChu old) {
    super.didUpdateWidget(old);
    if (old.hoatDong != widget.hoatDong) _capNhatTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appHienThi = state == AppLifecycleState.resumed;
    _capNhatTicker();
    if (_appHienThi) {
      _henNgayLeMoi();
      _lamMoiThoiTiet();
    }
  }

  void _capNhatTicker() {
    final nenChay = mounted &&
        _bat &&
        widget.hoatDong &&
        _appHienThi &&
        !_giamChuyenDong &&
        _kieu != KieuHieuUng.khong;
    if (nenChay && !_ticker.isActive) {
      _lanTruoc = Duration.zero;
      _ticker.start();
    } else if (!nenChay && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _moiKhung(Duration t) {
    final dt = _lanTruoc == Duration.zero
        ? 0.016
        : ((t - _lanTruoc).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lanTruoc = t;
    _tg += dt;
    for (final h in _hat) {
      h.capNhat(dt, _kieu, _rng);
    }
    _khung.value++;
  }

  void _taoHat() {
    final n = switch (_kieu) {
      KieuHieuUng.mua => 55,
      KieuHieuUng.nang => 14,
      KieuHieuUng.hoaDao || KieuHieuUng.hoaMai => 26,
      KieuHieuUng.laVang => 20,
      KieuHieuUng.tuyet => 45,
      KieuHieuUng.suong => 6,
      KieuHieuUng.saoLe => 38,
      KieuHieuUng.khong => 0,
    };
    _hat = List.generate(n, (_) => _Hat.moi(_kieu, _rng, khoiTao: true));
  }

  void _doiCaiDat() {
    if (!mounted) return;
    setState(() {});
    _capNhatTicker();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TrangThaiUngDung.hieuUngTrangChuNotifier.removeListener(_doiCaiDat);
    _henLe?.cancel();
    _ticker.dispose();
    _khung.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coHieuUng = _kieu != KieuHieuUng.khong && !_giamChuyenDong;
    return Stack(
      children: [
        if (_bat && coHieuUng)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _HieuUngPainter(_kieu, _hat, _khung, () => _tg,
                      Theme.of(context).brightness == Brightness.light),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        if (_bat &&
            coHieuUng &&
            leTrangTriHomNay(DateTime.now()) == LeTrangTri.tet)
          const Positioned(
            top: 0,
            right: 0,
            child: IgnorePointer(child: TrangTriLogoLe()),
          ),
      ],
    );
  }
}

// ---------------- HẠT ----------------
class _Hat {
  double x, y, vx, vy, kichThuoc, goc, tocDoQuay, pha, alpha;
  int mau;
  _Hat(this.x, this.y, this.vx, this.vy, this.kichThuoc, this.goc,
      this.tocDoQuay, this.pha, this.alpha, this.mau);

  // Toạ độ chuẩn hoá 0..1 theo chiều rộng/cao màn hình.
  factory _Hat.moi(KieuHieuUng k, math.Random r, {bool khoiTao = false}) {
    double u(double a, double b) => a + r.nextDouble() * (b - a);
    final y = khoiTao ? u(-0.1, 1.0) : u(-0.15, -0.02);
    switch (k) {
      case KieuHieuUng.mua:
        return _Hat(u(0, 1.1), khoiTao ? u(-0.2, 1) : u(-0.2, -0.02), -0.12,
            u(1.0, 1.6), u(0.018, 0.04), 0, 0, 0, u(0.25, 0.5), 0);
      case KieuHieuUng.hoaDao:
      case KieuHieuUng.hoaMai:
        return _Hat(u(0, 1), y, u(-0.02, 0.03), u(0.05, 0.11), u(5, 9),
            u(0, 6.28), u(-1.5, 1.5), u(0, 6.28), u(0.7, 0.95), r.nextInt(2));
      case KieuHieuUng.laVang:
        return _Hat(u(0, 1), y, u(-0.03, 0.03), u(0.06, 0.12), u(7, 12),
            u(0, 6.28), u(-2, 2), u(0, 6.28), u(0.75, 0.95), r.nextInt(3));
      case KieuHieuUng.tuyet:
        return _Hat(u(0, 1), y, u(-0.015, 0.015), u(0.04, 0.09), u(1.5, 3.5), 0,
            0, u(0, 6.28), u(0.6, 0.95), 0);
      case KieuHieuUng.suong:
        return _Hat(u(-0.2, 1.1), u(0.05, 1.0), u(0.008, 0.02), 0, u(0.22, 0.4),
            0, 0, u(0, 6.28), u(0.05, 0.09), 0);
      case KieuHieuUng.saoLe:
        return _Hat(u(0, 1), y, u(-0.02, 0.02), u(0.09, 0.2), u(4, 8),
            u(0, 6.28), u(-4, 4), u(0, 6.28), u(0.85, 1), r.nextInt(4));
      case KieuHieuUng.nang:
        return _Hat(u(0, 1), u(0, 0.9), u(-0.01, 0.01), u(-0.01, 0.01),
            u(1.5, 3), 0, 0, u(0, 6.28), u(0.15, 0.4), 0);
      case KieuHieuUng.khong:
        return _Hat(0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    }
  }

  void capNhat(double dt, KieuHieuUng k, math.Random r) {
    pha += dt;
    switch (k) {
      case KieuHieuUng.mua:
        x += vx * dt;
        y += vy * dt;
        if (y > 1.1) {
          final h = _Hat.moi(k, r);
          x = h.x;
          y = h.y;
          vy = h.vy;
        }
      case KieuHieuUng.suong:
        x += vx * dt;
        if (x > 1.3) x = -0.3;
      case KieuHieuUng.nang:
        x += vx * dt;
        y += vy * dt;
      case KieuHieuUng.khong:
        break;
      default:
        x += (vx + math.sin(pha * 1.3) * 0.02) * dt;
        y += vy * dt;
        goc += tocDoQuay * dt;
        if (y > 1.08) {
          final h = _Hat.moi(k, r);
          x = h.x;
          y = h.y;
        }
    }
  }
}

// ---------------- VẼ ----------------
class _HieuUngPainter extends CustomPainter {
  final KieuHieuUng kieu;
  final List<_Hat> hat;
  final double Function() thoiGian;
  final bool sang;
  _HieuUngPainter(
      this.kieu, this.hat, Listenable repaint, this.thoiGian, this.sang)
      : super(repaint: repaint);

  static const _mauDao = [Color(0xFFFFB7C5), Color(0xFFFF8FAB)];
  static const _mauMai = [Color(0xFFFFD54F), Color(0xFFFFB300)];
  static const _mauLa = [
    Color(0xFFE67E22),
    Color(0xFFC0392B),
    Color(0xFFD4AC0D)
  ];
  static const _mauLe = [
    Color(0xFFE53935),
    Color(0xFFFFC107),
    Color(0xFFFFFFFF),
    Color(0xFFFF8A65)
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = true;
    switch (kieu) {
      case KieuHieuUng.mua:
        p
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.3;
        for (final h in hat) {
          p.color = const Color(0xFF90CAF9).withValues(alpha: h.alpha);
          final x = h.x * size.width, y = h.y * size.height;
          final dai = h.kichThuoc * size.height;
          canvas.drawLine(
              Offset(x, y), Offset(x - h.vx * dai * 0.8, y - dai), p);
        }
        // Nền tối nhẹ cho cảm giác trời mưa.
        canvas.drawRect(Offset.zero & size,
            Paint()..color = const Color(0xFF1A237E).withValues(alpha: 0.05));
      case KieuHieuUng.nang:
        _veNang(canvas, size, p);
      case KieuHieuUng.hoaDao:
      case KieuHieuUng.hoaMai:
        final mau = kieu == KieuHieuUng.hoaDao ? _mauDao : _mauMai;
        for (final h in hat) {
          p.color = mau[h.mau % mau.length].withValues(alpha: h.alpha);
          canvas.save();
          canvas.translate(h.x * size.width, h.y * size.height);
          canvas.rotate(h.goc);
          _veBongHoa(canvas, p, h.kichThuoc * 1.35, p.color);
          canvas.restore();
        }
      case KieuHieuUng.laVang:
        for (final h in hat) {
          p.color = _mauLa[h.mau % _mauLa.length].withValues(alpha: h.alpha);
          canvas.save();
          canvas.translate(h.x * size.width, h.y * size.height);
          canvas.rotate(h.goc);
          final path = Path()
            ..moveTo(-h.kichThuoc / 2, 0)
            ..quadraticBezierTo(0, -h.kichThuoc * 0.45, h.kichThuoc / 2, 0)
            ..quadraticBezierTo(0, h.kichThuoc * 0.45, -h.kichThuoc / 2, 0);
          canvas.drawPath(path, p);
          canvas.restore();
        }
      case KieuHieuUng.tuyet:
        for (final h in hat) {
          p.color = (sang ? const Color(0xFF70BFEF) : Colors.white)
              .withValues(alpha: h.alpha);
          canvas.drawCircle(
              Offset(h.x * size.width, h.y * size.height), h.kichThuoc, p);
        }
      case KieuHieuUng.suong:
        for (final h in hat) {
          p.color = (sang ? const Color(0xFF70BFEF) : Colors.white)
              .withValues(alpha: h.alpha);
          canvas.drawCircle(
              Offset(h.x * size.width,
                  (h.y + math.sin(h.pha * 0.4) * 0.02) * size.height),
              h.kichThuoc * size.width,
              p);
        }
      case KieuHieuUng.saoLe:
        for (final h in hat) {
          p.color = _mauLe[h.mau % _mauLe.length].withValues(alpha: h.alpha);
          canvas.save();
          canvas.translate(h.x * size.width, h.y * size.height);
          canvas.rotate(h.goc);
          canvas.drawRect(
              Rect.fromCenter(
                  center: Offset.zero,
                  width: h.kichThuoc,
                  height: h.kichThuoc * 0.5),
              p);
          canvas.restore();
        }
      case KieuHieuUng.khong:
        break;
    }
  }

  void _veNang(Canvas canvas, Size size, Paint p) {
    final t = thoiGian();
    final goc = Offset(size.width * 0.95, -size.height * 0.02);
    // Quầng sáng góc trên phải.
    p.shader = RadialGradient(colors: [
      const Color(0xFFFFE082).withValues(alpha: 0.35),
      const Color(0xFFFFE082).withValues(alpha: 0.0),
    ]).createShader(Rect.fromCircle(center: goc, radius: size.width * 0.7));
    canvas.drawCircle(goc, size.width * 0.7, p);
    p.shader = null;
    // Các tia sáng xoay rất chậm.
    final dai = size.longestSide * 1.2;
    for (var i = 0; i < 5; i++) {
      final a = 1.9 + i * 0.28 + math.sin(t * 0.25 + i) * 0.05;
      final rong = 0.07 + 0.02 * math.sin(t * 0.4 + i * 1.7);
      final path = Path()
        ..moveTo(goc.dx, goc.dy)
        ..lineTo(goc.dx + dai * math.cos(a - rong),
            goc.dy + dai * math.sin(a - rong))
        ..lineTo(goc.dx + dai * math.cos(a + rong),
            goc.dy + dai * math.sin(a + rong))
        ..close();
      p.color = const Color(0xFFFFF59D).withValues(alpha: 0.10);
      canvas.drawPath(path, p);
    }
    // Hạt bụi sáng trôi nhẹ.
    for (final h in hat) {
      final x = ((h.x + math.sin(h.pha * 0.5) * 0.02) % 1.0) * size.width;
      final y = ((h.y + math.cos(h.pha * 0.4) * 0.02) % 1.0) * size.height;
      p.color = Colors.white
          .withValues(alpha: h.alpha * (0.6 + 0.4 * math.sin(h.pha)));
      canvas.drawCircle(Offset(x, y), h.kichThuoc, p);
    }
  }

  @override
  bool shouldRepaint(covariant _HieuUngPainter old) =>
      old.kieu != kieu || old.hat != hat || old.sang != sang;
}
