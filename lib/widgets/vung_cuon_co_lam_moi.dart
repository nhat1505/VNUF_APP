import 'package:flutter/material.dart';

/// Bọc [child] (thường là SingleChildScrollView/ListView có header gradient
/// ở trên cùng) bằng RefreshIndicator, đồng thời chèn 1 DẢI MỎNG màu nền
/// đúng bằng đỉnh gradient header - CHỈ nằm ở mép trên cùng, không phủ toàn
/// bộ phía sau.
///
/// Lý do làm vậy thay vì phủ kín 1 màu toàn bộ phía sau: app vốn thiết kế
/// 2 tông màu - phần header (gradient theo accent) và phần nền còn lại phía
/// dưới (trắng/xanh nhạt cố định theo scaffoldBackgroundColor). Nếu phủ kín
/// 1 màu toàn bộ phía sau sẽ làm lộ màu đó ở những chỗ nội dung ngắn không
/// đủ lấp đầy màn hình, phá vỡ tông màu gốc. Dải mỏng này bình thường bị
/// chính header che kín hoàn toàn (nằm ngay dưới header, cùng màu, cùng vị
/// trí) nên vô hình - chỉ lộ ra đúng lúc người dùng kéo quá đỉnh để làm mới,
/// giúp không còn thấy khoảng trắng chớp lên như trước.
///
/// [mauAccent] là màu nhấn hiện tại của người dùng (đồng bộ với
/// TrangThaiUngDung.accentColorNotifier) để màu dải lót + màu spinner luôn
/// khớp với tuỳ chọn cá nhân hoá, không bị hard-code cứng 1 tông.
class VungCuonCoLamMoi extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Cùng công thức với layGradientHeaderTheoAccent: tông đậm nhất nằm ở
    // đỉnh gradient, nên dải lót phía sau phải khớp đúng tông này.
    final Color mauNenLot = Color.lerp(mauAccent, Colors.black, 0.45)!;

    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  mauNenLot,
                  mauAccent,
                  Color.lerp(mauAccent, Colors.white, 0.25)!,
                  Theme.of(context).scaffoldBackgroundColor,
                ],
                stops: const [0, 0.12, 0.24, 0.42],
              ),
            ),
          ),
        ),
        // Dải lót MỎNG, chỉ ở mép trên cùng (đủ cao để che hết khoảng kéo
        // quá đỉnh thường gặp), KHÔNG phủ hết màn hình - phần còn lại phía
        // dưới vẫn giữ nguyên nền trắng/nhạt gốc của Scaffold.
        // Ép vòng xoay về kiểu Material 2 cũ (1 vòng tròn đơn giản, không có
        // viền mờ + chấm xoay lồng nhau như mặc định Material 3) - nhìn gọn
        // gàng, sạch sẽ hơn và hợp với phong cách tối giản của app hơn.
        if (hieuUngNen != null)
          Positioned.fill(child: IgnorePointer(child: hieuUngNen!)),
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
          child: Theme(
            data: Theme.of(context).copyWith(useMaterial3: false),
            child: RefreshIndicator(
              onRefresh: onRefresh,
              notificationPredicate: (notification) => notification.depth == 0,
              strokeWidth: 2.5,
              // Vòng xoay dùng màu accent thay vì mặc định để đồng bộ nhận diện.
              color: mauAccent,
              // Nền đĩa tròn phía sau vòng xoay: dùng surface của theme hiện tại
              // (trắng ở light mode, xám đậm ở dark mode) thay vì trắng cứng,
              // tránh chói mắt khi người dùng đang bật dark mode.
              backgroundColor: isDark ? const Color(0xFF1E2130) : Colors.white,
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}
