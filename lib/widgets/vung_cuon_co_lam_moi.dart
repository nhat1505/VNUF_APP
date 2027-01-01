import 'package:flutter/material.dart';

/// Vùng cuộn và làm mới, với nền riêng cho khoảng kéo vượt đầu trang.
class VungCuonCoLamMoi extends StatefulWidget {
  const VungCuonCoLamMoi({
    super.key,
    required this.child,
    required this.onRefresh,
    required this.mauAccent,
    this.hieuUngNen,
  });

  final Widget child;
  final Future<void> Function() onRefresh;
  final Color mauAccent;
  final Widget? hieuUngNen;

  @override
  State<VungCuonCoLamMoi> createState() => _VungCuonCoLamMoiState();
}

class _VungCuonCoLamMoiState extends State<VungCuonCoLamMoi> {
  final ValueNotifier<double> _doKeo = ValueNotifier<double>(0);

  bool _theoDoiCuon(ScrollNotification notification) {
    if (notification.depth == 0) {
      final doKeo = (-notification.metrics.pixels).clamp(0.0, double.infinity);
      if (_doKeo.value != doKeo) {
        _doKeo.value = doKeo;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _doKeo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mauDinh = Color.lerp(widget.mauAccent, Colors.black, 0.45)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: theme.scaffoldBackgroundColor),
        // Tô ngay trong lượt vẽ hiện tại để không lộ nền trắng khi kéo nhanh.
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _NenKhiKeo(_doKeo, mauDinh),
              ),
            ),
          ),
        ),
        if (widget.hieuUngNen != null)
          IgnorePointer(child: widget.hieuUngNen!),
        NotificationListener<ScrollNotification>(
          onNotification: _theoDoiCuon,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: Theme(
              data: theme.copyWith(useMaterial3: false),
              child: RefreshIndicator(
                onRefresh: widget.onRefresh,
                notificationPredicate: (notification) => notification.depth == 0,
                strokeWidth: 2.5,
                color: widget.mauAccent,
                backgroundColor: mauDinh,
                child: widget.child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NenKhiKeo extends CustomPainter {
  _NenKhiKeo(this.doKeo, this.mau) : super(repaint: doKeo);

  final ValueNotifier<double> doKeo;
  final Color mau;

  @override
  void paint(Canvas canvas, Size size) {
    if (doKeo.value <= 0) return;
    final chieuCao = (doKeo.value + 2).clamp(0.0, size.height);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, chieuCao),
      Paint()..color = mau,
    );
  }

  @override
  bool shouldRepaint(covariant _NenKhiKeo oldDelegate) =>
      oldDelegate.mau != mau || oldDelegate.doKeo != doKeo;
}
