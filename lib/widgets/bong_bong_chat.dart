import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import '../core/app_state.dart';
import '../core/bo_xu_ly_link.dart';

// ==========================================
// CÁC WIDGET PHỤ TRỢ CHUNG
// ==========================================

Widget sttBadge(int stt, {Color? color}) {
  return Builder(builder: (context) {
    final mau = color ?? Theme.of(context).colorScheme.primary;
    return Container(
    width: 26,
    height: 26,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: mau.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Text(
      '$stt',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: mau),
    ),
    );
  });
}

// Hiển thị danh sách ảnh đính kèm trong 1 bong bóng chat (tối đa 5 ảnh/tin
// nhắn). Nếu chỉ có 1 ảnh -> hiện to như cũ (width 200). Nếu nhiều hơn ->
// chia thành lưới tối đa 3 ảnh/hàng, mỗi ô vuông ~90px. Chạm vào bất kỳ ảnh
// nào cũng phóng to xem toàn màn hình (moAnhBieuMauPhongTo).
Widget _luoiAnhDinhKem(List<String> duongDanAnh) {
  if (duongDanAnh.length == 1) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Builder(
        builder: (context) => GestureDetector(
          onTap: () => moAnhBieuMauPhongTo(context, duongDanAnh[0]),
          child:
              widgetAnhBieuMau(duongDanAnh[0], width: 200, fit: BoxFit.cover),
        ),
      ),
    );
  }
  return Wrap(
    spacing: 4,
    runSpacing: 4,
    children: duongDanAnh
        .map((duongDan) => Builder(
              builder: (context) => ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: GestureDetector(
                  onTap: () => moAnhBieuMauPhongTo(context, duongDan),
                  child: widgetAnhBieuMau(duongDan,
                      width: 90, height: 90, fit: BoxFit.cover),
                ),
              ),
            ))
        .toList(),
  );
}

class BongBongChat extends StatefulWidget {
  final String tinNhan;
  final bool laCuaMinh;
  final List<String>? danhSachAnhLocalPath;
  final VoidCallback? onSwipeRight;
  // Trích dẫn tin nhắn được trả lời (nếu có) - hiển thị dòng
  // "↩ Bạn đã trả lời ..." phía trên bong bóng, tách biệt khỏi nội dung
  final String? traLoiTrichDan;
  final bool? traLoiLaCuaMinh;
  // Trích dẫn RÚT GỌN của bài tập được đính kèm khi gửi tin nhắn này (nếu
  // tin nhắn được gửi kèm từ nút "Hỏi Trợ lý AI" ở màn hình bài tập) - hiển
  // thị dòng "Kèm bài tập: ..." mờ phía trên bong bóng, tách biệt khỏi nội
  // dung câu hỏi thật của sinh viên.
  final String? baiTapTrichDan;

  const BongBongChat({
    super.key,
    required this.tinNhan,
    required this.laCuaMinh,
    this.danhSachAnhLocalPath,
    this.onSwipeRight,
    this.traLoiTrichDan,
    this.traLoiLaCuaMinh,
    this.baiTapTrichDan,
  });

  @override
  State<BongBongChat> createState() => _BongBongChatState();
}

class _BongBongChatState extends State<BongBongChat>
    with SingleTickerProviderStateMixin {
  // Độ lệch hiện tại khi kéo (dương = kéo phải, âm = kéo trái)
  double _dx = 0.0;
  bool _daRung = false;

  late final AnimationController _controllerNay;
  Animation<double>? _animNayVe;

  // Ngưỡng để kích hoạt trả lời (giống điểm "khớp" của Messenger)
  static const double _nguongTraLoi = 55.0;
  // Kéo quá ngưỡng thì có lực cản, không trôi tự do vô hạn
  static const double _keoToiDaMem = 95.0;

  @override
  void initState() {
    super.initState();
    _controllerNay = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        if (_animNayVe != null) setState(() => _dx = _animNayVe!.value);
      });
  }

  @override
  void dispose() {
    _controllerNay.dispose();
    super.dispose();
  }

  void _xuLyKeo(DragUpdateDetails details) {
    // Chỉ cho kéo đúng 1 chiều tùy theo tin nhắn của ai
    double denta = details.delta.dx;
    double dxMoi = _dx + denta;

    if (widget.laCuaMinh) {
      // Tin nhắn của mình: chỉ kéo được sang trái (âm)
      if (dxMoi > 0) dxMoi = 0;
    } else {
      // Tin nhắn đối phương: chỉ kéo được sang phải (dương)
      if (dxMoi < 0) dxMoi = 0;
    }

    // Hiệu ứng dây cao su: càng kéo xa ngưỡng càng "ì" lại
    final khoangCach = dxMoi.abs();
    if (khoangCach > _nguongTraLoi) {
      final vuotQua = khoangCach - _nguongTraLoi;
      final vuotQuaGiamBot = vuotQua * 0.35; // lực cản
      final gioiHan = _nguongTraLoi +
          (_keoToiDaMem - _nguongTraLoi) *
              (vuotQuaGiamBot /
                  (vuotQuaGiamBot + (_keoToiDaMem - _nguongTraLoi)));
      dxMoi = widget.laCuaMinh ? -gioiHan : gioiHan;
    }

    final vuotNguong = dxMoi.abs() >= _nguongTraLoi;
    if (vuotNguong && !_daRung) {
      _daRung = true;
      HapticFeedback.mediumImpact(); // Rung "khớp" y hệt Messenger
    } else if (!vuotNguong && _daRung) {
      _daRung = false;
    }

    setState(() => _dx = dxMoi);
  }

  void _xuLyThaTay(DragEndDetails details) {
    final vuotNguong = _dx.abs() >= _nguongTraLoi;
    if (vuotNguong && widget.onSwipeRight != null) {
      widget.onSwipeRight!();
    }
    _daRung = false;
    // Bong bóng tự nảy về vị trí cũ
    _animNayVe = Tween<double>(begin: _dx, end: 0.0).animate(
      CurvedAnimation(parent: _controllerNay, curve: Curves.easeOutCubic),
    );
    _controllerNay.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mauNenKhach = isDark ? const Color(0xFF2A2F3F) : Colors.grey.shade300;
    final mauNenMinh = Theme.of(context).colorScheme.primary;
    final mauChuMinh = mauChuTuongPhan(mauNenMinh);
    final mauChuKhach = isDark ? Colors.white : Colors.black87;
    final laCuaMinh = widget.laCuaMinh;
    final tinNhan = widget.tinNhan;

    // Dòng "↩ Bạn đã trả lời ..." + trích dẫn mờ, hiển thị tách biệt phía trên bong bóng
    Widget? headerTraLoi;
    if (widget.traLoiTrichDan != null && widget.traLoiTrichDan!.isNotEmpty) {
      final tenDoiTuong =
          (widget.traLoiLaCuaMinh == true) ? 'chính mình' : 'Trợ lý AI';
      final mauMo = isDark ? Colors.white38 : Colors.black38;
      headerTraLoi = Opacity(
        opacity: 0.65,
        child: Padding(
          padding: EdgeInsets.only(
              bottom: 4, left: laCuaMinh ? 0 : 4, right: laCuaMinh ? 4 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(Icons.reply_rounded, size: 12, color: mauMo),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Column(
                    crossAxisAlignment: laCuaMinh
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Bạn đã trả lời $tenDoiTuong',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: mauMo)),
                      Text(widget.traLoiTrichDan!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                              color: mauMo)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Dòng "Kèm bài tập: ..." mờ, hiển thị tách biệt phía trên bong bóng -
    // cùng kiểu dáng với headerTraLoi ở trên nhưng dùng biểu tượng bóng đèn
    // và nhãn riêng để phân biệt với tính năng "trả lời".
    Widget? headerBaiTap;
    if (widget.baiTapTrichDan != null && widget.baiTapTrichDan!.isNotEmpty) {
      final mauMo = isDark ? Colors.white38 : Colors.black38;
      headerBaiTap = Opacity(
        opacity: 0.65,
        child: Padding(
          padding: EdgeInsets.only(
              bottom: 4, left: laCuaMinh ? 0 : 4, right: laCuaMinh ? 4 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(Icons.lightbulb_outline, size: 12, color: mauMo),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Column(
                    crossAxisAlignment: laCuaMinh
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Kèm bài tập',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: mauMo)),
                      Text(widget.baiTapTrichDan!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                              color: mauMo)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget bubble = Align(
        alignment: laCuaMinh ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
            crossAxisAlignment:
                laCuaMinh ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (headerBaiTap != null) headerBaiTap,
              if (headerTraLoi != null) headerTraLoi,
              Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                      color: laCuaMinh ? mauNenMinh : mauNenKhach,
                      borderRadius: BorderRadius.circular(18).copyWith(
                          bottomRight: laCuaMinh
                              ? const Radius.circular(4)
                              : const Radius.circular(18),
                          bottomLeft: !laCuaMinh
                              ? const Radius.circular(4)
                              : const Radius.circular(18)),
                      boxShadow: [
                        BoxShadow(
                            color: laCuaMinh
                                ? (isDark
                                    ? mauNenMinh.withValues(alpha: 0.15)
                                    : mauNenMinh.withValues(alpha: 0.2))
                                : (isDark ? Colors.black26 : Colors.black12),
                            blurRadius: 4,
                            offset: const Offset(0, 2))
                      ]),
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75),
                  child: Column(
                      mainAxisSize:
                          MainAxisSize.min, // Giữ bong bóng ôm sát Text
                      crossAxisAlignment: laCuaMinh
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (widget.danhSachAnhLocalPath != null &&
                            widget.danhSachAnhLocalPath!.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: _luoiAnhDinhKem(
                                  widget.danhSachAnhLocalPath!)),
                        // AI đã có bong bóng nhưng chữ chưa về (đang chờ đoạn
                        // stream đầu tiên) -> hiện dòng chờ thay vì bong bóng
                        // trống.
                        if (!laCuaMinh &&
                            tinNhan.isEmpty &&
                            (widget.danhSachAnhLocalPath == null ||
                                widget.danhSachAnhLocalPath!.isEmpty))
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Theme.of(context)
                                            .colorScheme
                                            .primary))),
                            const SizedBox(width: 12),
                            Text('Đang tìm câu trả lời phù hợp nhất...',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54)),
                          ]),
                        if (tinNhan.isNotEmpty)
                          // TRƯỚC ĐÂY: dùng Text() + replaceAll('**', '') vì
                          // AI được yêu cầu chỉ trả văn bản thuần (Markdown bị
                          // cấm trong system prompt), nên bong bóng chat cũng
                          // không cần "dịch" Markdown. GIỜ: AI được phép trả
                          // bảng dạng Markdown (| cột | cột |) khi cần, nên
                          // đổi sang MarkdownBody để tự vẽ bảng/in đậm/danh
                          // sách thật thay vì hiện nguyên xi ký tự "|", "**".
                          // extensionSet: gitHubWeb là bắt buộc - không có nó
                          // thì cú pháp bảng "| a | b |" KHÔNG được nhận diện,
                          // package chỉ hiểu Markdown "chuẩn" gốc (không có
                          // bảng).
                          MarkdownBody(
                            data: tinNhan,
                            selectable: false, // giữ nguyên hành vi copy bằng
                            // long-press hiện có (GestureDetector bên dưới) -
                            // bật selectable ở đây sẽ chồng lấn 2 cơ chế chọn
                            // văn bản khác nhau.
                            extensionSet: md.ExtensionSet.gitHubWeb,
                            styleSheet: MarkdownStyleSheet(
                              p: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.35,
                                  color:
                                      laCuaMinh ? mauChuMinh : mauChuKhach),
                              listBullet: TextStyle(
                                  fontSize: 14.5,
                                  color:
                                      laCuaMinh ? mauChuMinh : mauChuKhach),
                              strong: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      laCuaMinh ? mauChuMinh : mauChuKhach),
                              tableBody: TextStyle(
                                  fontSize: 13.5,
                                  color:
                                      laCuaMinh ? mauChuMinh : mauChuKhach),
                              tableHead: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      laCuaMinh ? mauChuMinh : mauChuKhach),
                              tableBorder: TableBorder.all(
                                  color:
                                      (laCuaMinh ? mauChuMinh : mauChuKhach)
                                          .withValues(alpha: 0.35),
                                  width: 0.8),
                              tableCellsPadding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                            ),
                          )
                      ])),
            ]));

    bubble = GestureDetector(
      onLongPress: () {
        if (tinNhan.isNotEmpty) {
          Clipboard.setData(ClipboardData(text: tinNhan));
          TrangThaiUngDung.khoaThongBaoToanCuc.currentState
              ?.showSnackBar(SnackBar(
            content: Text('Đã sao chép tin nhắn!',
                style: TextStyle(
                    color: mauChuMinh, fontWeight: FontWeight.bold)),
            backgroundColor: mauNenMinh,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ));
        }
      },
      child: bubble,
    );

    final tienDo = (_dx.abs() / _nguongTraLoi).clamp(0.0, 1.0);
    final vuotNguong = _dx.abs() >= _nguongTraLoi;

    return GestureDetector(
      onHorizontalDragUpdate: _xuLyKeo,
      onHorizontalDragEnd: _xuLyThaTay,
      child: Stack(
        alignment: laCuaMinh ? Alignment.centerRight : Alignment.centerLeft,
        children: [
          // Icon trả lời hiện dần phía sau bong bóng khi kéo, y hệt Messenger
          if (_dx != 0)
            Padding(
              padding: EdgeInsets.only(
                  left: laCuaMinh ? 0 : 14, right: laCuaMinh ? 14 : 0),
              child: Opacity(
                opacity: tienDo,
                child: Transform.scale(
                  scale: 0.55 + (tienDo * (vuotNguong ? 0.7 : 0.45)),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: vuotNguong
                          ? mauNenMinh
                          : (isDark
                              ? const Color(0xFF2A2F3F)
                              : Colors.grey.shade300),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.reply_rounded,
                        color: vuotNguong
                            ? mauChuMinh
                            : (isDark ? Colors.white70 : Colors.black54),
                        size: 20),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dx, 0),
            child: bubble,
          ),
        ],
      ),
    );
  }
}

class BongBongDangGo extends StatelessWidget {
  const BongBongDangGo({super.key});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
        alignment: Alignment.centerLeft,
        child: Container(
            margin: const EdgeInsets.only(bottom: 15),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2A2F3F) : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(15)
                    .copyWith(bottomLeft: const Radius.circular(0))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                          Theme.of(context).colorScheme.primary))),
              const SizedBox(width: 12),
              Text('Đang tìm câu trả lời phù hợp nhất...',
                  style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : Colors.black54))
            ])));
  }
}
