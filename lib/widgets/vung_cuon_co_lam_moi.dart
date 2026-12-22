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
  double? _doKeoChoCapNhat;
  bool _daHenCapNhat = false;

  bool _theoDoiCuon(ScrollNotification notification) {
    if (notification.depth == 0) {
      final doKeo = (-notification.metrics.pixels).clamp(0.0, double.infinity);
      if (_doKeo.value != doKeo) {
        _doKeoChoCapNhat = doKeo;
        if (!_daHenCapNhat) {
          _daHenCapNhat = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _daHenCapNhat = false;
            if (!mounted) return;
            final giaTri = _doKeoChoCapNhat;
            _doKeoChoCapNhat = null;
            if (giaTri != null && _doKeo.value != giaTri) {
              _doKeo.value = giaTri;
            }
          });
        }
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
    final isDark = theme.brightness == Brightness.dark;
    final mauDinh = Color.lerp(widget.mauAccent, Colors.black, 0.45)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: theme.scaffoldBackgroundColor),
        // Chỉ tô phần lộ ra phía trên khi kéo, nối với màu đỉnh của header.
        ValueListenableBuilder<double>(
          valueListenable: _doKeo,
          builder: (context, doKeo, _) => Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: doKeo,
            child: IgnorePointer(child: ColoredBox(color: mauDinh)),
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
                backgroundColor: isDark ? const Color(0xFF1E2130) : Colors.white,
                child: widget.child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
