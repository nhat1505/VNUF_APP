import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/app_state.dart';

/// Một lựa chọn hiển thị trong [CongTacLongLanh] (nhãn + icon tuỳ chọn).
/// VD: TuyChonCongTac(nhan: 'Sáng', bieuTuong: Icons.light_mode)
class TuyChonCongTac {
  final String nhan;
  final IconData? bieuTuong;
  const TuyChonCongTac({required this.nhan, this.bieuTuong});
}

/// Công tắc gạt 2 trạng thái phong cách "Liquid Glass" (giống hiệu ứng nút
/// Sleep/Personal của iOS 26): nền kính mờ dùng LẠI đúng
/// [TrangThaiUngDung.glassBlurNotifier] mà app đang có, khối trượt bo tròn
/// đổi màu theo [TrangThaiUngDung.accentColorNotifier] (đổi màu nhấn trong
/// Cài đặt sẽ tự động đổi màu công tắc này theo, không cần cấu hình gì
/// thêm), kéo/chạm để chuyển trạng thái, có vệt sáng "chất lỏng" nối 2 đầu
/// khi đang kéo, và thả tay sẽ tự snap về lựa chọn gần nhất.
///
/// Cách dùng nhanh:
/// ```dart
/// CongTacLongLanh(
///   tuyChon: const [
///     TuyChonCongTac(nhan: 'Sáng', bieuTuong: Icons.light_mode),
///     TuyChonCongTac(nhan: 'Tối', bieuTuong: Icons.dark_mode),
///   ],
///   giaTriBanDau: isDark ? 1 : 0,
///   onDoiTrangThai: (i) => ...,
/// )
/// ```
/// Lưu ý: cần đặt trong 1 khung có chiều rộng xác định (SizedBox/Container)
/// hoặc truyền sẵn [chieuRong], vì công tắc sẽ giãn hết chiều rộng khung cha.
class CongTacLongLanh extends StatefulWidget {
  final List<TuyChonCongTac> tuyChon; // bắt buộc đúng 2 phần tử
  final int giaTriBanDau; // 0 hoặc 1
  final ValueChanged<int> onDoiTrangThai;
  final Color? mauChinh; // ghi đè accent; để null = dùng accentColorNotifier
  final Color? mauVetSang; // ghi đè màu vệt sáng khi kéo
  final double chieuCao;
  final double? chieuRong; // null = lấy hết chiều rộng khung cha

  const CongTacLongLanh({
    super.key,
    required this.tuyChon,
    required this.onDoiTrangThai,
    this.giaTriBanDau = 0,
    this.mauChinh,
    this.mauVetSang,
    this.chieuCao = 60,
    this.chieuRong,
  }) : assert(tuyChon.length == 2,
            'CongTacLongLanh chỉ hỗ trợ đúng 2 lựa chọn (giống công tắc gạt vật lý)');

  @override
  State<CongTacLongLanh> createState() => _CongTacLongLanhState();
}

class _CongTacLongLanhState extends State<CongTacLongLanh>
    with SingleTickerProviderStateMixin {
  late final AnimationController _viTri; // 0.0 (trái) -> 1.0 (phải)
  bool _dangKeo = false;
  double _gocKeo = 0; // vị trí (0 hoặc 1) tại thời điểm bắt đầu kéo

  @override
  void initState() {
    super.initState();
    _viTri = AnimationController(
      vsync: this,
      value: widget.giaTriBanDau == 1 ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void didUpdateWidget(covariant CongTacLongLanh oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Nếu giá trị được đổi từ BÊN NGOÀI (VD: đổi theme ở màn khác) thì
    // công tắc cũng phải tự trượt theo, miễn là người dùng không đang kéo.
    if (!_dangKeo && oldWidget.giaTriBanDau != widget.giaTriBanDau) {
      _viTri.animateTo(widget.giaTriBanDau == 1 ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutBack);
    }
  }

  @override
  void dispose() {
    _viTri.dispose();
    super.dispose();
  }

  void _batDauKeo(DragStartDetails d) {
    setState(() {
      _dangKeo = true;
      _gocKeo = _viTri.value >= 0.5 ? 1.0 : 0.0;
    });
  }

  void _xuLyKeo(DragUpdateDetails d, double rongTrong) {
    if (rongTrong <= 0) return;
    final moi = (_viTri.value + d.delta.dx / rongTrong).clamp(0.0, 1.0);
    setState(() => _viTri.value = moi);
  }

  void _thaTay() {
    final ketQua = _viTri.value >= 0.5 ? 1 : 0;
    _viTri.animateTo(ketQua.toDouble(),
        duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack);
    setState(() => _dangKeo = false);
    widget.onDoiTrangThai(ketQua);
  }

  void _chamChonTrucTiep(int index) {
    final hienTai = _viTri.value >= 0.5 ? 1 : 0;
    if (index == hienTai) return;
    _viTri.animateTo(index.toDouble(),
        duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack);
    widget.onDoiTrangThai(index);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<Color>(
      valueListenable: TrangThaiUngDung.accentColorNotifier,
      builder: (context, mauAccent, _) {
        final mauChinh = widget.mauChinh ?? mauAccent;
        // Vệt sáng: pha thêm tông cam/đỏ ấm vào màu nhấn, giống hiệu ứng
        // "liquid" đỏ-cam gốc, nhưng vẫn ăn khớp với bảng màu người dùng chọn.
        final mauVet = widget.mauVetSang ??
            Color.lerp(mauChinh, const Color(0xFFFF5A36), 0.55)!;

        return ValueListenableBuilder<double>(
          valueListenable: TrangThaiUngDung.glassBlurNotifier,
          builder: (context, doMoKinh, _) {
            return LayoutBuilder(builder: (context, constraints) {
              final rong = widget.chieuRong ??
                  (constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : 280.0);
              final caoThumb = widget.chieuCao - 8;
              final rongThumb = (rong - 8) / 2;

              return GestureDetector(
                onHorizontalDragStart: _batDauKeo,
                onHorizontalDragUpdate: (d) =>
                    _xuLyKeo(d, rong - 8 - rongThumb),
                onHorizontalDragEnd: (_) => _thaTay(),
                onHorizontalDragCancel: _thaTay,
                child: SizedBox(
                  width: rong,
                  height: widget.chieuCao,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(widget.chieuCao / 2),
                    child: BackdropFilter(
                      // Hiệu ứng kính mờ dùng LẠI đúng cơ chế BackdropFilter
                      // + glassBlurNotifier mà thanh điều hướng đang dùng.
                      filter:
                          ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.white.withValues(alpha: 0.45),
                          borderRadius:
                              BorderRadius.circular(widget.chieuCao / 2),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.5),
                            width: 1.2,
                          ),
                        ),
                        child: AnimatedBuilder(
                          animation: _viTri,
                          builder: (context, _) {
                            final t = _viTri.value; // 0..1
                            final leTrai = 4 + t * (rong - 8 - rongThumb);
                            final gian = _dangKeo ? 1.06 : 1.0;

                            // Vệt sáng "chất lỏng" nối vị trí gốc <-> vị trí
                            // đang kéo, mờ dần về 2 đầu, chỉ hiện khi đang kéo.
                            final leGoc = 4 + _gocKeo * (rong - 8 - rongThumb);
                            final trai = leTrai < leGoc ? leTrai : leGoc;
                            final phai = leTrai > leGoc ? leTrai : leGoc;
                            final rongVet = (phai - trai) + rongThumb;

                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                if (_dangKeo && rongVet > rongThumb + 2)
                                  Positioned(
                                    left: trai,
                                    top: widget.chieuCao / 2 - 5,
                                    child: ImageFiltered(
                                      imageFilter: ImageFilter.blur(
                                          sigmaX: 10, sigmaY: 10),
                                      child: Container(
                                        width: rongVet,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(5),
                                          gradient: LinearGradient(
                                            colors: [
                                              mauVet.withValues(alpha: 0.05),
                                              mauVet.withValues(alpha: 0.65),
                                              mauVet.withValues(alpha: 0.05),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                // Khối trượt (thumb)
                                Positioned(
                                  left: leTrai,
                                  top: 4,
                                  child: Transform.scale(
                                    scaleX: gian,
                                    child: Container(
                                      width: rongThumb,
                                      height: caoThumb,
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(caoThumb / 2),
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [mauChinh, mauVet],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: mauVet.withValues(
                                                alpha: _dangKeo ? 0.55 : 0.35),
                                            blurRadius: _dangKeo ? 16 : 8,
                                            spreadRadius: _dangKeo ? 2 : 0,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                // Nhãn 2 bên - chạm trực tiếp để chọn nhanh
                                Positioned.fill(
                                  child: Row(
                                    children: List.generate(2, (i) {
                                      final dangChon = (t >= 0.5 ? 1 : 0) == i;
                                      final tuyChon = widget.tuyChon[i];
                                      final mauChu = dangChon
                                          ? Colors.white
                                          : (Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.color ??
                                                  (isDark
                                                      ? Colors.white
                                                      : Colors.black))
                                              .withValues(alpha: 0.65);
                                      return Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.translucent,
                                          onTap: () => _chamChonTrucTiep(i),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              if (tuyChon.bieuTuong !=
                                                  null) ...[
                                                Icon(tuyChon.bieuTuong,
                                                    size: 16, color: mauChu),
                                                const SizedBox(width: 6),
                                              ],
                                              Text(
                                                tuyChon.nhan,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: dangChon
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                  color: mauChu,
                                                ),
                                              ),
                                              // Khoảng đệm vô hình đối xứng với
                                              // (icon 16 + khoảng cách 6) bên
                                              // trái, để CHỮ thật sự nằm giữa
                                              // tâm thay vì bị icon kéo lệch.
                                              if (tuyChon.bieuTuong != null)
                                                const SizedBox(width: 22),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              );
            });
          },
        );
      },
    );
  }
}
