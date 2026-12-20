import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';
import 'hieu_ung_trang_chu.dart'
    show VeMuNoel, VeHoaVanLe, TheoNgay, LeTrangTri, leTrangTriHomNay;

// ==========================================
// CHỮ "VNUF" HIỆU ỨNG CHẠY CHỮ (LOGO TEXT INTRO)
// ==========================================
// Phỏng theo mẫu demo_logo_loading.html (hiệu ứng logo "threads"): mỗi ký tự
// được "vén màn" lộ ra bằng clip-path, không phải trượt (translate). Ký tự
// dir-down lộ dần từ TRÊN xuống DƯỚI (giống mở rèm từ trên), ký tự dir-up lộ
// dần từ DƯỚI lên TRÊN. Đồng thời mỗi ký tự mờ -> rõ (opacity 0.35 -> 1),
// nhòe -> nét (blur -> 0), và nhạt -> đậm (crossfade font mảnh -> font đậm).
// Các ký tự so le nhau (stagger) theo đúng thứ tự V(xuống) N(lên) U(xuống)
// F(lên)... Hậu tố tĩnh tùy chọn (vd: " Admin") hiện mờ dần sau cùng.
class ChuVNUFHieuUng extends StatefulWidget {
  final bool doiMuNoel;
  final String chu; // Chuỗi ký tự sẽ chạy hiệu ứng, mặc định "VNUF"
  final String hauTo; // Chuỗi tĩnh nối thêm phía sau, vd " Admin"
  final double fontSize;
  final Color mauChu;
  final double doDayChu; // letterSpacing - mặc định 0.5 như bản gốc chữ VNUF
  final Duration thoiLuong; // tổng thời lượng toàn bộ chuỗi hiệu ứng
  final Duration thoiLuongMoiChu; // thời lượng riêng của mỗi ký tự
  final Duration doTreMoiChu; // độ trễ giữa ký tự sau so với ký tự trước

  const ChuVNUFHieuUng({
    super.key,
    this.doiMuNoel = false,
    this.chu = 'VNUF',
    this.hauTo = '',
    this.fontSize = 22,
    this.mauChu = Colors.white,
    this.doDayChu = 0.5,
    this.thoiLuong = const Duration(milliseconds: 1300),
    this.thoiLuongMoiChu = const Duration(milliseconds: 650),
    this.doTreMoiChu = const Duration(milliseconds: 150),
  });

  @override
  State<ChuVNUFHieuUng> createState() => _ChuVNUFHieuUngState();
}

class _ChuVNUFHieuUngState extends State<ChuVNUFHieuUng>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dieuKhien;

  @override
  void initState() {
    super.initState();

    // Tổng thời lượng KHÔNG được để cố định 1 con số cho mọi chuỗi, vì tên
    // người dùng thật (vd "NGUYỄN LONG NHẬT") dài hơn nhiều so với "VNUF".
    // Nếu giữ nguyên khung giờ cố định, ký tự cuối sẽ bị "hết giờ" trước khi
    // tới lượt (SNAP hiện ngay, không animate) - hoặc nếu nén nhịp so le lại
    // cho vừa khít thì cả chuỗi lại chạy vụt quá nhanh, không còn đẹp.
    //
    // Cách đúng: để tổng thời lượng animation TỰ GIÃN RA theo độ dài chuỗi,
    // giữ nguyên nhịp so le gốc (doTreMoiChu) giữa các ký tự. Đồng thời đảm
    // bảo tối thiểu GẤP ĐÔI thời lượng gốc cho những chuỗi dài hơn "VNUF",
    // để tên dài luôn có đủ thời gian chạy chậm rãi, rõ ràng, không bị gấp.
    final int soKyTu = widget.chu.length;
    final int msGocMoiChu = widget.thoiLuongMoiChu.inMilliseconds;
    final int msDoTre = widget.doTreMoiChu.inMilliseconds;
    final int msTheoDoDaiTuNhien =
        soKyTu > 0 ? (soKyTu - 1) * msDoTre + msGocMoiChu : msGocMoiChu;
    final int msGoc = widget.thoiLuong.inMilliseconds;

    int msThucTe = msTheoDoDaiTuNhien > msGoc ? msTheoDoDaiTuNhien : msGoc;
    // Chuỗi dài hơn hẳn "VNUF" (4 ký tự) -> đảm bảo tối thiểu gấp đôi.
    if (soKyTu > 4 && msThucTe < msGoc * 2) {
      msThucTe = msGoc * 2;
    }

    _dieuKhien = AnimationController(
        vsync: this, duration: Duration(milliseconds: msThucTe));

    // Đợi đúng 1 frame sau khi layout/route-transition ổn định rồi mới bắt
    // đầu chạy hiệu ứng, tránh bị "va" vào hiệu ứng chuyển trang lúc mới vào
    // Dashboard hoặc rebuild do dữ liệu đang tải xong đúng lúc.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dieuKhien.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _dieuKhien.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TheoNgay(
        builder: (ngay) => _dungTen(context, leTrangTriHomNay(ngay)),
      );

  Widget _dungTen(BuildContext context, LeTrangTri le) {
    final int soKyTu = widget.chu.length;
    // Dùng ĐÚNG thời lượng thật của controller (đã tự giãn theo độ dài ở
    // initState) làm mốc quy đổi phần trăm, không dùng widget.thoiLuong gốc
    // nữa - nếu không các mốc batDau/ketThuc sẽ tính sai tỉ lệ.
    final double tongMs = _dieuKhien.duration!.inMilliseconds.toDouble();
    final double doTre = widget.doTreMoiChu.inMilliseconds / tongMs;
    final double doDaiHienThi = widget.thoiLuongMoiChu.inMilliseconds / tongMs;

    final TextStyle kieuMong = TextStyle(
      color: widget.mauChu,
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w400,
      letterSpacing: widget.doDayChu,
    );
    final TextStyle kieuDam = TextStyle(
      color: widget.mauChu,
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: widget.doDayChu,
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(
            [_dieuKhien, TrangThaiUngDung.hieuUngTrangChuNotifier]),
        builder: (context, _) {
          final bool hienHoaVan = widget.doiMuNoel &&
              TrangThaiUngDung.hieuUngTrangChuNotifier.value &&
              le != LeTrangTri.khong;
          final List<Widget> danhSachKyTu = [];
          for (int i = 0; i < soKyTu; i++) {
            final double batDau = (i * doTre).clamp(0.0, 1.0);
            final double ketThuc = (batDau + doDaiHienThi).clamp(0.0, 1.0);
            final double t = ketThuc > batDau
                ? Curves.easeOut.transform(
                    ((_dieuKhien.value - batDau) / (ketThuc - batDau))
                        .clamp(0.0, 1.0))
                : 1.0;

            final bool loTuTren = i.isEven; // V, U: lộ dần từ trên xuống
            final double doMo = 0.35 + 0.65 * t; // 0.35 -> 1
            final double doNhoe = (1 - t) * 1.5; // 1.5 -> 0

            final String kyTu = widget.chu[i];
            final Widget chuDangHien = Stack(
              alignment: Alignment.center,
              children: [
                // Giữ chỗ vô hình để kích thước ký tự luôn ổn định, không
                // bị co giãn theo tiến trình clip của lớp hiển thị bên dưới.
                Opacity(opacity: 0, child: Text(kyTu, style: kieuDam)),
                Positioned.fill(
                  child: ClipRect(
                    clipper: _RevealClipper(t: t, loTuTren: loTuTren),
                    child: Opacity(
                      opacity: doMo,
                      child: ImageFiltered(
                        imageFilter:
                            ImageFilter.blur(sigmaX: doNhoe, sigmaY: doNhoe),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Lớp chữ mảnh, mờ dần đi khi hiệu ứng tiến triển.
                            Opacity(
                              opacity: (1 - t).clamp(0.0, 1.0),
                              child: Text(kyTu, style: kieuMong),
                            ),
                            // Lớp chữ đậm, hiện rõ dần lên trên cùng vị trí.
                            Opacity(
                              opacity: t.clamp(0.0, 1.0),
                              child: Text(kyTu, style: kieuDam),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
            if (hienHoaVan && i == soKyTu - 1 && kyTu.trim().isNotEmpty) {
              danhSachKyTu.add(Stack(
                clipBehavior: Clip.none,
                children: [
                  chuDangHien,
                  Positioned(
                    top: -13,
                    right: -6,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: t,
                          child: Transform.rotate(
                            angle: 0.30,
                            child: SizedBox(
                              width: 25,
                              height: 21,
                              child: CustomPaint(
                                  painter: le == LeTrangTri.giangSinh
                                      ? const VeMuNoel()
                                      : VeHoaVanLe(le)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ));
            } else {
              danhSachKyTu.add(chuDangHien);
            }
          }

          // Hậu tố tĩnh (nếu có) hiện ra mờ dần sau khi các ký tự chính chạy
          // xong, dùng chung một điểm mốc thời gian trên trục điều khiển.
          Widget noiDungHauTo = const SizedBox.shrink();
          if (widget.hauTo.isNotEmpty) {
            const double batDauHauTo = 0.55;
            final double tHauTo =
                ((_dieuKhien.value - batDauHauTo) / (1 - batDauHauTo))
                    .clamp(0.0, 1.0);
            noiDungHauTo = Opacity(
              opacity: Curves.easeOut.transform(tHauTo),
              child: Text(widget.hauTo, style: kieuDam),
            );
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ...danhSachKyTu,
              noiDungHauTo,
            ],
          );
        },
      ),
    );
  }
}

// Cắt (clip) một cửa sổ hình chữ nhật lớn dần theo [t] (0 -> 1) để tạo hiệu
// ứng "vén màn" lộ dần, tương đương clip-path: inset() bên CSS.
// loTuTren = true  -> cửa sổ neo ở mép TRÊN, lớn dần xuống DƯỚI (V, U...).
// loTuTren = false -> cửa sổ neo ở mép DƯỚI, lớn dần lên TRÊN (N, F...).
class _RevealClipper extends CustomClipper<Rect> {
  final double t;
  final bool loTuTren;
  _RevealClipper({required this.t, required this.loTuTren});

  @override
  Rect getClip(Size size) {
    final double chieuCaoLo = size.height * t.clamp(0.0, 1.0);
    if (loTuTren) {
      return Rect.fromLTWH(0, 0, size.width, chieuCaoLo);
    }
    return Rect.fromLTWH(0, size.height - chieuCaoLo, size.width, chieuCaoLo);
  }

  @override
  bool shouldReclip(covariant _RevealClipper oldClipper) =>
      oldClipper.t != t || oldClipper.loTuTren != loTuTren;
}
