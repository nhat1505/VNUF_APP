import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ==========================================================================
// HIỆU ỨNG NỀN TRANG CHỦ: theo NGÀY LỄ, theo THỜI TIẾT (mưa/nắng), theo MÙA.
// - Chỉ là lớp vẽ phủ lên trên, bọc IgnorePointer nên KHÔNG chặn thao tác.
// - Tự dừng khi: rời tab trang chủ, app xuống nền, hoặc máy bật "giảm chuyển động".
// - Có nút nhỏ để người dùng tắt/bật (nhớ lựa chọn).
// - Thời tiết lấy từ Open-Meteo (miễn phí, không cần key) theo toạ độ cố định
//   của trường => KHÔNG cần xin quyền vị trí. Mất mạng thì dùng ngày lễ/mùa.
// ==========================================================================

enum KieuHieuUng { khong, mua, nang, hoaDao, hoaMai, laVang, tuyet, suong, saoLe }

// ---------------- CẤU HÌNH DỄ SỬA ----------------
// Toạ độ để lấy thời tiết (mặc định: khu vực Xuân Mai, Hà Nội). Đổi nếu cần.
const double _kViDo = 20.90;
const double _kKinhDo = 105.58;

// Ngày MÙNG 1 TẾT NGUYÊN ĐÁN (dương lịch) và ngày RẰM THÁNG 8 (Trung thu).
// Bảng nhập tay vì âm lịch không tính bằng công thức đơn giản. Hãy đối chiếu
// lại với lịch trước khi phát hành; thêm năm mới vào cuối bảng.
final Map<int, DateTime> _tetNguyenDan = {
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
  1224: KieuHieuUng.tuyet, // Giáng sinh
  1225: KieuHieuUng.tuyet,
};

KieuHieuUng? _hieuUngNgayLe(DateTime now) {
  final d = DateTime(now.year, now.month, now.day);
  final tet = _tetNguyenDan[now.year];
  if (tet != null) {
    final lech = d.difference(tet).inDays; // 3 ngày trước đến mùng 5
    if (lech >= -3 && lech <= 4) return KieuHieuUng.hoaMai;
  }
  final tt = _trungThu[now.year];
  if (tt != null && d.difference(tt).inDays.abs() <= 1) {
    return KieuHieuUng.saoLe;
  }
  return _leDuongLich[now.month * 100 + now.day];
}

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
  static const _khoaBat = 'hieu_ung_trang_chu_bat';

  late final Ticker _ticker;
  final ValueNotifier<int> _khung = ValueNotifier<int>(0);
  final math.Random _rng = math.Random();

  bool _bat = true;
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
    _kieu = chonKieuHieuUng(DateTime.now(), null);
    _taoHat();
    _khoiDong();
  }

  Future<void> _khoiDong() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _bat = prefs.getBool(_khoaBat) ?? true);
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
    if (_appHienThi) _lamMoiThoiTiet(); // qua ngày mới / thời tiết đổi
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

  Future<void> _doiBat() async {
    setState(() => _bat = !_bat);
    _capNhatTicker();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_khoaBat, _bat);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
                  painter: _HieuUngPainter(_kieu, _hat, _khung, () => _tg),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        if (coHieuUng)
          Positioned(
            left: 12,
            bottom: 100,
            child: Opacity(
              opacity: 0.55,
              child: Material(
                color: Theme.of(context).cardColor,
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _doiBat,
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Icon(
                        _bat ? Icons.auto_awesome : Icons.auto_awesome_outlined,
                        size: 18,
                        semanticLabel: _bat
                            ? 'Tắt hiệu ứng trang chủ'
                            : 'Bật hiệu ứng trang chủ'),
                  ),
                ),
              ),
            ),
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
        return _Hat(u(0, 1), u(0, 0.9), u(-0.01, 0.01), u(-0.01, 0.01), u(1.5, 3),
            0, 0, u(0, 6.28), u(0.15, 0.4), 0);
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
  _HieuUngPainter(this.kieu, this.hat, Listenable repaint, this.thoiGian)
      : super(repaint: repaint);

  static const _mauDao = [Color(0xFFFFB7C5), Color(0xFFFF8FAB)];
  static const _mauMai = [Color(0xFFFFD54F), Color(0xFFFFB300)];
  static const _mauLa = [Color(0xFFE67E22), Color(0xFFC0392B), Color(0xFFD4AC0D)];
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
          canvas.drawLine(Offset(x, y), Offset(x - h.vx * dai * 0.8, y - dai), p);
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
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset.zero,
                  width: h.kichThuoc,
                  height: h.kichThuoc * 0.62),
              p);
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
          p.color = Colors.white.withValues(alpha: h.alpha);
          canvas.drawCircle(
              Offset(h.x * size.width, h.y * size.height), h.kichThuoc, p);
        }
      case KieuHieuUng.suong:
        for (final h in hat) {
          p.color = Colors.white.withValues(alpha: h.alpha);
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
        ..lineTo(goc.dx + dai * math.cos(a - rong), goc.dy + dai * math.sin(a - rong))
        ..lineTo(goc.dx + dai * math.cos(a + rong), goc.dy + dai * math.sin(a + rong))
        ..close();
      p.color = const Color(0xFFFFF59D).withValues(alpha: 0.10);
      canvas.drawPath(path, p);
    }
    // Hạt bụi sáng trôi nhẹ.
    for (final h in hat) {
      final x = ((h.x + math.sin(h.pha * 0.5) * 0.02) % 1.0) * size.width;
      final y = ((h.y + math.cos(h.pha * 0.4) * 0.02) % 1.0) * size.height;
      p.color = Colors.white.withValues(alpha: h.alpha * (0.6 + 0.4 * math.sin(h.pha)));
      canvas.drawCircle(Offset(x, y), h.kichThuoc, p);
    }
  }

  @override
  bool shouldRepaint(covariant _HieuUngPainter old) =>
      old.kieu != kieu || old.hat != hat;
}
