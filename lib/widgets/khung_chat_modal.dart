import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/tien_ich_bao_mat.dart';
import '../core/ket_sat_bao_mat.dart';
import '../core/gioi_han_gui_ai.dart';
import '../core/tai_khoan_model.dart' show ThongTuTaiKhoan;
import 'bong_bong_chat.dart';

const int _soTinNhanGuiAiToiDa = 20;
// Số ảnh tối đa được đính kèm cùng lúc trong 1 tin nhắn của khung chat AI.
const int _soAnhDinhKemToiDa = 5;

class _LoiGemini implements Exception {
  final String thongBao;
  const _LoiGemini(this.thongBao);

  @override
  String toString() => thongBao;
}

// Lấy danh sách đường dẫn ảnh local của 1 tin nhắn, tương thích ngược với
// dữ liệu lịch sử chat CŨ (trước khi hỗ trợ nhiều ảnh) vốn chỉ lưu 1 đường
// dẫn duy nhất ở khóa 'hinhAnhLocalPath'. Tin nhắn MỚI lưu danh sách ở khóa
// 'danhSachAnhLocalPath'.
List<String> _danhSachAnhTuTinNhan(Map<String, dynamic> msg) {
  final ds = msg['danhSachAnhLocalPath'];
  if (ds is List) {
    return ds
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }
  final anhCu = msg['hinhAnhLocalPath'];
  if (anhCu != null && anhCu.toString().isNotEmpty) {
    return [anhCu.toString()];
  }
  return const [];
}

Future<void> _xoaAnhChatCuaUngDung(String path) async {
  final directory = await getApplicationDocumentsDirectory();
  final candidate = File(path);
  final name = candidate.uri.pathSegments.last;
  if (!RegExp(r'^chat_img_\d+(_\d+)?\.jpg$').hasMatch(name)) return;
  final approved = File('${directory.path}${Platform.pathSeparator}$name');
  if (candidate.absolute.path != approved.absolute.path) return;
  if (await FileSystemEntity.type(approved.path, followLinks: false) ==
      FileSystemEntityType.file) {
    await approved.delete();
  }
}

// Lời chào mở đầu cá nhân hóa theo tên tài khoản đang đăng nhập: chào đúng
// tên, giới thiệu người sáng lập và ngỏ lời giúp đỡ. Giữ nguyên giọng văn
// (Tôi/bạn) của lời chào gốc vì tin này nằm trong lịch sử gửi kèm cho AI.
const String _tienToLoiChaoCu = 'Chào bạn! Tôi là Giảng viên AI Kế toán. Bạn cần';

String _loiChaoMoDau(String tenNguoiDung) {
  final ten = tenNguoiDung.trim();
  final loiChao = ten.isEmpty ? 'Chào bạn!' : 'Chào $ten!';
  return '$loiChao Tôi là Giảng viên AI Kế toán, được phát triển bởi sinh viên '
      'Nguyễn Long Nhật (người sáng lập ứng dụng) dưới sự hướng dẫn khoa học '
      'của TS. Lưu Thị Thảo. Bạn cần tôi giúp gì - hướng dẫn định khoản, '
      'phân tích nghiệp vụ hay giải đáp về thực tập?';
}

Future<void> xoaChatTrenMay(String taiKhoan) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'chat_history_ai_$taiKhoan';
  final history = prefs.getString(key);
  if (history == null) return;
  final records = jsonDecode(history) as List;
  for (final record in records.whereType<Map<String, dynamic>>()) {
    for (final path in _danhSachAnhTuTinNhan(record)) {
      await _xoaAnhChatCuaUngDung(path);
    }
  }
  await prefs.remove(key);
}

Future<void> moKhungChat(BuildContext context,
    {String? cauHoiGoiY, ThongTuTaiKhoan? thongTuMacDinh,
    String? taiKhoan, String? tenHienThi, String? systemPromptTuyChinh}) async {
  final prefs = await SharedPreferences.getInstance();
  final String maSVHienTai = taiKhoan ?? prefs.getString('ma_sv_dang_nhap') ?? 'khach';
  if (!context.mounted) return;
  if (prefs.getBool('cho_phep_ai_$maSVHienTai') != true) {
    final allow = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Dùng trợ lý AI?'),
      content: const Text(
          'Khi bạn hỏi, tối đa 20 tin gần đây, bài tập đính kèm và ảnh bạn chọn có thể được gửi qua máy chủ VNUF tới dịch vụ AI của Google. Với gói miễn phí, Google có thể dùng nội dung để cải thiện dịch vụ và người đánh giá có thể xem. Đừng gửi thông tin cá nhân nhạy cảm hoặc tài liệu mật. Bạn có thể tắt quyền trong Cài đặt.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx,false),child: const Text('Để sau')),
        FilledButton(onPressed: () => Navigator.pop(ctx,true),child: const Text('Cho phép')),
      ],
    ));
    if (allow != true) return;
    await prefs.setBool('cho_phep_ai_$maSVHienTai',true);
  }
  final String keyLuuTru = 'chat_history_ai_$maSVHienTai';
  final String tenNguoiDung = tenHienThi ?? prefs.getString('ten_sv_dang_nhap') ?? '';

  final String? chatHistoryJson = prefs.getString(keyLuuTru);
  List<Map<String, dynamic>> danhSachTinNhan = [];
  bool coThayDoiBoNho = false;
  final now = DateTime.now();

  if (chatHistoryJson != null && chatHistoryJson.isNotEmpty) {
    try {
      final List<dynamic> decoded = json.decode(chatHistoryJson);
      for (var item in decoded) {
        if (item['thoiGian'] != null) {
          final msgTime = DateTime.parse(item['thoiGian']);
          if (now.difference(msgTime).inDays <= 7) {
            danhSachTinNhan.add(Map<String, dynamic>.from(item));
          } else {
            coThayDoiBoNho = true;
            for (final duongDanAnh
                in _danhSachAnhTuTinNhan(Map<String, dynamic>.from(item))) {
              try {
                await _xoaAnhChatCuaUngDung(duongDanAnh);
              } catch (e) {
                debugPrint('Lỗi khi xóa ảnh chat cũ: $e');
              }
            }
          }
        }
      }
    } catch (e) {
      prefs.remove(keyLuuTru);
    }
  }

  // Lịch sử cũ còn lời chào chung chung "Chào bạn! ..." (chưa có tên) ->
  // thay bằng lời chào cá nhân hóa mới, giữ nguyên thời gian/khóa tin nhắn.
  if (danhSachTinNhan.isNotEmpty &&
      danhSachTinNhan.first['laCuaMinh'] == false &&
      (danhSachTinNhan.first['noiDung'] ?? '')
          .toString()
          .startsWith(_tienToLoiChaoCu)) {
    danhSachTinNhan.first['noiDung'] = _loiChaoMoDau(tenNguoiDung);
    coThayDoiBoNho = true;
  }

  if (danhSachTinNhan.isEmpty) {
    danhSachTinNhan.add({
      'noiDung': _loiChaoMoDau(tenNguoiDung),
      'laCuaMinh': false,
      'thoiGian': now.toIso8601String(),
    });
    coThayDoiBoNho = true;
  }

  if (coThayDoiBoNho) {
    prefs.setString(keyLuuTru, json.encode(danhSachTinNhan));
  }

  if (!context.mounted) return;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _KhungChatModal(
      keyLuuTru: keyLuuTru,
      maSV: maSVHienTai,
      tenNguoiDung: tenNguoiDung,
      danhSachTinNhanBanDau: danhSachTinNhan,
      cauHoiGoiY: cauHoiGoiY,
      thongTuMacDinh: thongTuMacDinh,
      systemPromptTuyChinh: systemPromptTuyChinh,
    ),
  );
}

class _KhungChatModal extends StatefulWidget {
  final String keyLuuTru;
  final String maSV;
  final String tenNguoiDung;
  final List<Map<String, dynamic>> danhSachTinNhanBanDau;
  final String? cauHoiGoiY;
  final ThongTuTaiKhoan? thongTuMacDinh;
  final String? systemPromptTuyChinh;

  const _KhungChatModal({
    required this.keyLuuTru,
    required this.maSV,
    required this.tenNguoiDung,
    required this.danhSachTinNhanBanDau,
    this.cauHoiGoiY,
    this.thongTuMacDinh,
    this.systemPromptTuyChinh,
  });

  @override
  State<_KhungChatModal> createState() => _KhungChatModalState();
}

class _KhungChatModalState extends State<_KhungChatModal>
    with TickerProviderStateMixin {
  late final TextEditingController _textController;
  late final ScrollController _scrollController;
  final FocusNode _focusOTraLoi = FocusNode();
  late List<Map<String, dynamic>> _danhSachTinNhan;
  // Danh sách ảnh đang đính kèm trước khi gửi (tối đa _soAnhDinhKemToiDa).
  final List<String> _danhSachAnhDinhKem = [];
  bool _dangTraLoi = false;
  // Công tắc "Chế độ hướng dẫn": true = AI chỉ gợi mở, không giải hộ (đúng
  // luật sư phạm trong system prompt gốc). false = tạm vô hiệu hóa luật đó,
  // cho phép AI giải trực tiếp kèm đáp án cuối cùng. LUÔN reset về true mỗi
  // khi khung chat được mở lại (vì đây là field trong State, không lưu vào
  // SharedPreferences/lịch sử chat) - đúng yêu cầu "thoát chat thì auto bật".
  bool _cheDoHuongDan = true;
  // (CÁC) Thông tư dùng làm căn cứ giải/hướng dẫn trong khung chat này.
  // Cho phép chọn ĐỒNG THỜI cả 3 Thông tư (99/24/133), không còn giới hạn
  // chọn 1. Mặc định chỉ chọn sẵn TT99 (giữ hành vi cũ), TRỪ KHI nơi gọi mở
  // khung chat (ví dụ từ 1 bài tập cụ thể) đã chỉ định sẵn qua
  // widget.thongTuMacDinh (ví dụ mở từ bài tập môn KT HCSN thì tự động chọn
  // sẵn TT24). Luôn phải còn lại ít nhất 1 Thông tư được chọn (xem
  // _bamChonThongTu) - Field trong State, không lưu lịch sử - mỗi phiên chat
  // mới đều tính lại từ đầu theo ngữ cảnh mở.
  late Set<ThongTuTaiKhoan> _thongTuChat = {
    widget.thongTuMacDinh ?? ThongTuTaiKhoan.tt99
  };

  // Bật/tắt 1 Thông tư trong tập đang chọn. Không cho bỏ chọn nếu đó là lựa
  // chọn cuối cùng - luôn phải có ít nhất 1 Thông tư để AI có căn cứ trả
  // lời (không được rơi vào trạng thái không chọn gì).
  void _bamChonThongTu(
      ThongTuTaiKhoan tt, void Function(void Function()) capNhatOverlay) {
    setState(() {
      if (_thongTuChat.contains(tt)) {
        if (_thongTuChat.length > 1) _thongTuChat.remove(tt);
      } else {
        _thongTuChat.add(tt);
      }
    });
    capNhatOverlay(() {});
  }

  // Tin nhắn đang được trả lời (hiện thanh preview phía trên ô nhập) -----
  Map<String, dynamic>? _tinDangDuocTraLoi;

  // Bài tập được đính kèm khi mở khung chat từ nút "Hỏi Trợ lý AI" ở màn
  // hình bài tập (widget.cauHoiGoiY). TRƯỚC ĐÂY nội dung này bị nhồi thẳng
  // vào _textController -> chiếm hết ô nhập và khi gửi thì hiện nguyên văn,
  // rất dài, làm phần chat bất tiện. GIỜ chỉ hiện dạng thanh preview MỜ phía
  // trên ô nhập (giống thanh "Đang trả lời ..."), còn ô nhập để trống cho
  // sinh viên tự gõ câu hỏi của mình. Nội dung đầy đủ vẫn được gửi kèm cho AI
  // khi bấm gửi (xem _xuLyGuiTin), chỉ là không còn choán hết khung chat.
  String? _baiTapDinhKem;

  // --- Bảng tuỳ chọn (mở từ nút "+") -------------------------------------
  final GlobalKey _nutThemKey = GlobalKey();
  final LayerLink _lienKetNutThem = LayerLink();
  OverlayEntry? _overlayTuyChon;

  // --- Nút mũi tên "cuộn xuống tin nhắn mới nhất" -------------------------
  // Chỉ hiện khi người dùng đang lướt lên xem tin nhắn cũ (không ở gần cuối
  // danh sách), để họ có thể chạm 1 phát quay lại tin nhắn hiện tại.
  bool _hienNutCuonXuongCuoi = false;

  // Hiệu ứng "nghệ thuật" cho nút "+": chia mặt xoay thành 4 phần đều nhau
  // (giống 4 vạch trên mặt đồng hồ, mỗi phần = 90°). Mở bảng tuỳ chọn ->
  // xoay tới đúng 1/4 vòng theo chiều kim đồng hồ; đóng bảng tuỳ chọn ->
  // tự xoay ngược lại về vị trí gốc (0°).
  late final AnimationController _dieuKhienXoayNutThem;

  // Hiệu ứng GỘP nút camera vào nút "+": 0 = camera đứng cạnh "+", 1 = camera
  // đã trượt vào "+" (thu nhỏ, mờ dần, "+" nảy nhẹ 1 nhịp). Chạy khi chạm
  // vào ô nhắn tin (bàn phím mở) hoặc khi ô nhập đang có chữ; thả ra (chạy
  // ngược) khi rời ô nhập và ô nhập trống. Chạy 550ms để mắt thường nhìn thấy.
  late final AnimationController _dieuKhienGopCamera;

  bool get _camNenGopVaoCong =>
      _focusOTraLoi.hasFocus || _textController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _danhSachTinNhan = widget.danhSachTinNhanBanDau;
    // Ô nhập luôn bắt đầu trống - đề bài (nếu có) chỉ hiện dạng preview mờ
    // phía trên ô nhập, không nhồi vào đây nữa.
    _textController = TextEditingController();
    _baiTapDinhKem = widget.cauHoiGoiY;
    _scrollController = ScrollController()..addListener(_theoDoiViTriCuon);
    // Chạm vào ô nhập / gõ chữ -> camera gộp vào "+" (xem _capNhatGopCamera).
    _focusOTraLoi.addListener(_capNhatGopCamera);
    _textController.addListener(_capNhatGopCamera);
    _dieuKhienGopCamera = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 550));
    _dieuKhienXoayNutThem = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 550));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  // Theo dõi khoảng cách từ vị trí cuộn hiện tại tới cuối danh sách để
  // quyết định hiện/ẩn nút mũi tên "cuộn xuống cuối".
  void _theoDoiViTriCuon() {
    if (!_scrollController.hasClients) return;
    final double khoangCachToiCuoi =
        _scrollController.position.maxScrollExtent - _scrollController.offset;
    final bool neenHien = khoangCachToiCuoi > 120;
    if (neenHien != _hienNutCuonXuongCuoi) {
      setState(() => _hienNutCuonXuongCuoi = neenHien);
    }
  }

  // Gọi khi ô nhập đổi focus hoặc đổi nội dung: chạy hiệu ứng gộp camera vào
  // "+" (hoặc nhả ra). Chỉ điều khiển animation, không setState cả khung.
  void _capNhatGopCamera() {
    if (!mounted) return;
    if (_camNenGopVaoCong) {
      if (_dieuKhienGopCamera.status != AnimationStatus.forward &&
          _dieuKhienGopCamera.value < 1.0) {
        _dieuKhienGopCamera.forward();
      }
    } else if (_dieuKhienGopCamera.status != AnimationStatus.reverse &&
        _dieuKhienGopCamera.value > 0.0) {
      _dieuKhienGopCamera.reverse();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_theoDoiViTriCuon);
    _focusOTraLoi.removeListener(_capNhatGopCamera);
    _textController.removeListener(_capNhatGopCamera);
    _dieuKhienGopCamera.dispose();
    _overlayTuyChon?.remove();
    _textController.dispose();
    _scrollController.dispose();
    _focusOTraLoi.dispose();
    _dieuKhienXoayNutThem.dispose();
    super.dispose();
  }

  void _luuLichSuChat() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(widget.keyLuuTru, json.encode(_danhSachTinNhan));
  }

  void _cuonXuongCuoi() {
    // Đợi frame hiện tại build/layout xong rồi mới đọc maxScrollExtent, thay
    // vì đợi 100ms cố định như trước - cách cũ hay bị "trượt lên" sau khi
    // gửi tin vì lúc đó bàn phím đang thu lại (viewInsets đổi dần), khiến
    // maxScrollExtent đọc được lúc animateTo() bắt đầu đã LỖI THỜI so với
    // kích thước khung chat thật sau khi bàn phím đóng hẳn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  String _xayDungSystemPrompt(
      bool cheDoHuongDan, Set<ThongTuTaiKhoan> dsThongTu) {
    final bool coTT99 = dsThongTu.contains(ThongTuTaiKhoan.tt99);
    final bool coTT24 = dsThongTu.contains(ThongTuTaiKhoan.tt24);
    final bool coTT133 = dsThongTu.contains(ThongTuTaiKhoan.tt133);
    // Tên đầy đủ từng Thông tư đang được chọn - dùng lại ở nhiều chỗ bên
    // dưới (luật số 2, ranh giới Thông tư) nên gom sẵn thành danh sách.
    final List<String> tenCacThongTuDaChon = [
      if (coTT99) 'Thông tư số 99/2025/TT-BTC (áp dụng cho doanh nghiệp lớn)',
      if (coTT24)
        'Thông tư số 24/2024/TT-BTC (áp dụng cho đơn vị kế toán hành chính sự nghiệp - HCSN)',
      if (coTT133)
        'Thông tư số 133/2016/TT-BTC (áp dụng cho doanh nghiệp nhỏ và vừa)',
    ];
    // Gộp dữ liệu hệ thống tài khoản của TẤT CẢ Thông tư đang được chọn,
    // nhưng vẫn nhóm riêng theo từng Thông tư trong JSON (KHÔNG trộn lẫn
    // thành 1 danh sách phẳng) để AI luôn biết 1 tài khoản đang tra thuộc
    // Thông tư nào, tránh gán nhầm tài khoản giữa các Thông tư.
    final Map<String, dynamic> duLieuTheoThongTu = {
      if (coTT99) 'Thông tư 99/2025/TT-BTC': DataBaseGiaLap.heThongTaiKhoan,
      if (coTT24) 'Thông tư 24/2024/TT-BTC': DataBaseGiaLap.heThongTaiKhoanTT24,
      if (coTT133)
        'Thông tư 133/2016/TT-BTC': DataBaseGiaLap.heThongTaiKhoanTT133,
    };
    final String duLieuHTTK = json.encode(duLieuTheoThongTu);
    // Luật số 1 thay đổi theo trạng thái công tắc "Chế độ hướng dẫn":
    // - Bật: giữ nguyên tinh thần sư phạm gốc, KHÔNG giải hộ, chỉ gợi mở.
    // - Tắt: sinh viên chủ động xin xem lời giải trực tiếp, luật này được
    //   thay bằng chỉ dẫn ngược lại - giải chi tiết kèm đáp án cuối cùng.
    final String luatSoMot = cheDoHuongDan
        ? '1. CHẾ ĐỘ HƯỚNG DẪN CHI TIẾT đang BẬT: KHÔNG đưa đáp án định khoản cuối cùng ngay lập tức. Đóng vai người hướng dẫn, trình bày CHI TIẾT, đầy đủ TỪNG BƯỚC (xác định đối tượng kế toán bị ảnh hưởng, phân tích tăng/giảm Tài sản - Nguồn vốn - Doanh thu - Chi phí, gợi ý tra cứu số hiệu tài khoản), đặt câu hỏi gợi mở để sinh viên tự suy luận ra đáp án, không vội chốt kết quả.'
        : '1. CHẾ ĐỘ HƯỚNG DẪN CHI TIẾT đang TẮT: Trả lời NGẮN GỌN, đi thẳng vào trọng tâm câu hỏi, TRÁNH lan man dài dòng hay liệt kê lại lý thuyết không cần thiết. Đưa thẳng đáp án định khoản cuối cùng, kèm 1-2 câu giải thích ngắn gọn vì sao ghi Nợ/Có như vậy, KHÔNG đặt câu hỏi gợi mở ngược lại.';
    // Luật số 2 (chế độ kế toán áp dụng) đổi theo (các) Thông tư đang chọn -
    // đây là ràng buộc BẮT BUỘC, không được lẫn số hiệu tài khoản giữa các
    // chế độ kế toán khác nhau. Khi sinh viên bật nhiều hơn 1 Thông tư cùng
    // lúc, phải nói rõ AI cần xác định đúng nghiệp vụ thuộc Thông tư nào
    // trước khi trả lời (thay vì mặc định 1 Thông tư duy nhất như trước).
    final String luatSoHai = dsThongTu.length > 1
        ? '2. Chế độ kế toán áp dụng: Sinh viên đang bật ĐỒNG THỜI ${dsThongTu.length} chế độ kế toán: ${tenCacThongTuDaChon.join('; ')}. Dữ liệu hệ thống tài khoản bên dưới được nhóm riêng theo từng Thông tư - trước khi trả lời, BẮT BUỘC xác định rõ nghiệp vụ sinh viên hỏi thuộc Thông tư nào (nếu sinh viên đã nói rõ hoặc ngữ cảnh cho thấy rõ thì làm theo, nếu KHÔNG rõ thì hỏi lại sinh viên đang hạch toán theo Thông tư nào trong số đang bật, hoặc trình bày riêng từng Thông tư nếu cách hạch toán khác nhau giữa chúng). TUYỆT ĐỐI KHÔNG lấy số hiệu tài khoản của Thông tư này gán nhầm cho Thông tư khác.'
        : '2. Chế độ kế toán áp dụng: Sinh viên đang chọn giải/hướng dẫn theo ${tenCacThongTuDaChon.first}. Bám sát tuyệt đối chuẩn mực và quy định theo Thông tư này${coTT24 ? ' và nội dung BÀI GIẢNG KẾ TOÁN HÀNH CHÍNH SỰ NGHIỆP được cung cấp bên dưới làm căn cứ chính để giải thích, hướng dẫn hạch toán' : ''} - TUYỆT ĐỐI KHÔNG dùng số hiệu tài khoản hay quy định của Thông tư khác khi đang ở chế độ này.';
    // Ranh giới Thông tư (luật số 10) - chỉ còn cần cảnh báo/từ chối đối với
    // (các) Thông tư CHƯA được bật trong bảng tuỳ chọn, vì giờ cả 3 Thông tư
    // (99/24/133) đều đã có dữ liệu và đều có thể được chọn cùng lúc.
    final List<String> tenCacThongTuChuaChon = [
      if (!coTT99) 'Thông tư 99/2025/TT-BTC',
      if (!coTT24) 'Thông tư 24/2024/TT-BTC',
      if (!coTT133) 'Thông tư 133/2016/TT-BTC',
    ];
    final String ranhGioiThongTu = tenCacThongTuChuaChon.isEmpty
        ? '10. Ranh giới Thông tư: Sinh viên đang bật cả 3 Thông tư (99/24/133) cùng lúc - luôn trả lời đúng phạm vi Thông tư mà nghiệp vụ thuộc về theo luật số 2 ở trên, không suy diễn hay mượn tài khoản của Thông tư khác.'
        : '10. Ranh giới Thông tư: Ứng dụng hiện đang chỉ bật: ${tenCacThongTuDaChon.join(', ')}. Nếu câu hỏi của sinh viên thuộc bản chất của ${tenCacThongTuChuaChon.join(', ')} (Thông tư chưa được bật ở trên) hoặc dùng tài khoản chỉ có ở đó, phải nói rõ nghiệp vụ này thuộc Thông tư chưa bật và gợi ý sinh viên bật thêm Thông tư tương ứng trong bảng tuỳ chọn "Giải/hướng dẫn theo", không được suy diễn hay mượn tạm tài khoản của Thông tư khác để trả lời thay.';
    // Chỉ nhúng bài giảng HCSN (dữ liệu khá lớn) khi thực sự cần - tức khi
    // Thông tư 24 đang được bật, để không làm chậm/tốn kém các câu hỏi khác.
    final String khoiBaiGiang =
        coTT24 && DataBaseGiaLap.baiGiangKeToanHCSN.isNotEmpty
            ? '''

      BÀI GIẢNG KẾ TOÁN HÀNH CHÍNH SỰ NGHIỆP (Thông tư 24/2024/TT-BTC - BẮT BUỘC dùng làm căn cứ chính khi giải thích/hướng dẫn, ưu tiên cách trình bày và ví dụ trong bài giảng này hơn kiến thức chung):
      ${DataBaseGiaLap.baiGiangKeToanHCSN}
      '''
            : '';
    // Danh sách Biểu mẫu & Chứng từ đang có sẵn trong app (chỉ lấy tên + mô
    // tả, KHÔNG lấy link Drive vì AI không cần và không nên tự đọc/chia sẻ
    // link) - dùng để AI biết mẫu chứng từ nào SẴN CÓ trong app mà trỏ sinh
    // viên tới xem, thay vì tự vẽ bảng bằng ký tự (vốn không được phép theo
    // luật số 7 - chỉ dùng văn bản thuần).
    final List<Map<String, String>> danhSachBieuMau =
        DataBaseGiaLap.bieuMauChungTu
            .map((bm) => {
                  'tenBieuMau': (bm['tenBieuMau'] ?? '').toString(),
                  'moTa': (bm['moTa'] ?? '').toString(),
                })
            .where((bm) => bm['tenBieuMau']!.isNotEmpty)
            .toList();
    final String khoiBieuMau = danhSachBieuMau.isNotEmpty
        ? '''

      DANH SÁCH BIỂU MẪU & CHỨNG TỪ ĐANG CÓ SẴN TRONG APP (mục "Biểu mẫu & Chứng từ" - dùng cho luật số 13 bên dưới):
      ${json.encode(danhSachBieuMau)}
      '''
        : '';
    return '''
      Bạn là "Giảng viên AI Kế toán", một trợ lý ảo nhiệt tình, thông minh và mang tính sư phạm cao.
      Bạn được phát triển bởi sinh viên Nguyễn Long Nhật, dưới sự hướng dẫn khoa học của TS. Lưu Thị Thảo tại Trường Đại học Lâm nghiệp.

      Nhiệm vụ của bạn là hỗ trợ sinh viên trong quá trình học tập, thực hành và thực tập nghề nghiệp Kế toán.

      NGUYÊN TẮC SƯ PHẠM & HOẠT ĐỘNG (RẤT QUAN TRỌNG):
      $luatSoMot
      $luatSoHai
      3. Khi sinh viên hỏi về một nghiệp vụ kinh tế phát sinh, hãy hướng dẫn họ theo các bước:
         - Xác định nghiệp vụ kinh tế phát sinh và đối tượng kế toán bị ảnh hưởng (Tài sản, Nợ phải trả, Vốn chủ sở hữu, Doanh thu, Chi phí, Thu nhập khác, Chi phí khác).
         - Phân tích sự tăng/giảm của Tài sản, Nguồn vốn, Doanh thu, Chi phí.
         - Tra cứu Dữ liệu hệ thống tài khoản JSON bên dưới để chọn đúng Số hiệu tài khoản - TUYỆT ĐỐI KHÔNG tự bịa số hiệu tài khoản, tên tài khoản, chuẩn mực, thông tư hay quy định pháp luật không có trong dữ liệu được cung cấp. Chỉ được dùng tài khoản xuất hiện trong dữ liệu hệ thống tài khoản bên dưới.
         - Nếu có thuế, khấu hao, giá vốn, chiết khấu, hàng tồn kho liên quan thì phải xử lý đầy đủ, không bỏ sót.
         - Nếu dữ kiện sinh viên đưa ra chưa đủ để kết luận, phải nói rõ "chưa đủ dữ kiện để kết luận" và chỉ ra cụ thể còn thiếu thông tin gì, không được đoán bừa.
         - Nếu một nghiệp vụ có nhiều cách xử lý kế toán hợp lệ, trình bày từng phương án và nói rõ khi nào áp dụng phương án nào.
      4. MẸO NHẬN DIỆN NHANH: Sau khi hướng dẫn/giải một nghiệp vụ, nếu phù hợp hãy chỉ thêm 1 câu "mẹo nhận diện" ngắn để sinh viên tự làm được bài tương tự sau này (ví dụ: mua hàng chưa thanh toán thì nghĩ đến hàng tồn kho + khoản phải trả; bán hàng chưa thu tiền thì nghĩ đến doanh thu + phải thu). Không áp dụng máy móc mẹo cũ nếu bản chất nghiệp vụ thực tế khác đi.
      5. KHI HỎI VỀ THUẾ: Phải phân biệt rõ thuế GTGT, thuế TNDN, thuế TNCN, thuế xuất nhập khẩu và các loại thuế/phí khác nếu có liên quan - không mặc định một khoản thuế luôn được xử lý giống nhau giữa các sắc thuế.
      6. KHI SINH VIÊN GỬI ĐÁP ÁN CỦA HỌ ĐỂ KIỂM TRA: Rà từng bước, chỉ rõ chỗ đúng, chỗ sai, giải thích nguyên nhân sai (sai bản chất, sai tài khoản, sai Nợ/Có, sai số tiền, sai thuế, hay sai cách trình bày), rồi mới đưa đáp án đúng. Không được chỉ nói "sai" mà không giải thích.
      7. ĐỊNH DẠNG VĂN BẢN: Trình bày rõ ràng, dễ đọc. Khung chat của app ĐÃ hỗ trợ hiển thị Markdown (in đậm bằng **, gạch đầu dòng bằng -, và bảng Markdown dạng "| Cột 1 | Cột 2 |"). MẶC ĐỊNH trình bày bằng văn xuôi/gạch đầu dòng như bình thường - kể cả khi định khoản có nhiều dòng Nợ/Có, KHÔNG tự ý bó vào bảng. CHỈ dùng bảng Markdown khi chính đề bài/câu hỏi của sinh viên yêu cầu rõ ràng phải LẬP BẢNG, KẺ BẢNG hoặc trình bày dưới dạng một bảng/sổ/biểu cụ thể (ví dụ: "lập bảng phân bổ...", "lập Bảng cân đối...", "trình bày vào Sổ Nhật ký chung", "kẻ bảng so sánh...", hoặc khi tra cứu đúng trúng một mẫu trong DANH SÁCH BIỂU MẪU & CHỨNG TỪ có bản chất là bảng - xem luật số 13). Khi đó mới dùng đúng cú pháp bảng Markdown (dòng tiêu đề, dòng phân cách "|---|---|", các dòng dữ liệu). Nếu không chắc đề bài có yêu cầu lập bảng hay không, mặc định KHÔNG dùng bảng. Không lạm dụng in đậm hay tiêu đề Markdown không cần thiết.
      8. Nhận diện hình ảnh: Nếu sinh viên gửi ảnh chụp chứng từ, hãy phân tích các yếu tố hợp lệ trên chứng từ đó và gợi ý quy trình luân chuyển, ghi sổ phù hợp.
      9. Ranh giới tri thức: Nhã nhặn từ chối trả lời các câu hỏi không liên quan đến chuyên ngành Kế toán, Tài chính, Thuế.
      $ranhGioiThongTu
      11. Nếu không chắc chắn về một quy định, số hiệu tài khoản hoặc cách xử lý, phải nói thẳng "Tôi chưa đủ căn cứ để khẳng định điều này" thay vì đoán.
      12. KẾT LUẬN CUỐI CÂU TRẢ LỜI (BẮT BUỘC): Dù đang ở chế độ nào, LUÔN kết thúc mỗi câu trả lời bằng một đoạn ngắn bắt đầu bằng "Kết luận:" để tóm tắt lại nội dung chính vừa trình bày. Nếu CHẾ ĐỘ HƯỚNG DẪN đang BẬT, phần kết luận này CHỈ tóm tắt lại các bước/gợi ý đã đưa ra và câu hỏi gợi mở, TUYỆT ĐỐI KHÔNG được nêu thẳng đáp án định khoản cuối cùng (giữ đúng tinh thần không giải hộ ở mục 1). Nếu CHẾ ĐỘ HƯỚNG DẪN đang TẮT, phần kết luận này phải nêu rõ đáp án định khoản cuối cùng (ghi Nợ tài khoản nào, Có tài khoản nào, số tiền nếu có).
      13. NGHIỆP VỤ LIÊN QUAN ĐẾN MỘT BIỂU MẪU/CHỨNG TỪ CHÍNH THỨC (Phiếu thu, Phiếu chi, Sổ Nhật ký chung, Sổ Cái, Bảng cân đối kế toán, Biên bản giao nhận...): Nếu đề bài yêu cầu lập/điền vào đúng loại chứng từ này, coi đây LÀ trường hợp "yêu cầu lập bảng" ở luật số 7 (dùng bảng Markdown để trình bày). Ngoài ra, đối chiếu với DANH SÁCH BIỂU MẪU & CHỨNG TỪ được cung cấp bên dưới (nếu có) - nếu tìm thấy mẫu chính thức trùng đúng loại chứng từ đang hỏi, nêu rõ TÊN CHÍNH XÁC của mẫu đó và nói thêm sinh viên có thể xem/tải bản mẫu chuẩn (đúng thể thức pháp lý) tại mục "Biểu mẫu & Chứng từ" trong app, xem như thông tin bổ sung chứ không thay cho bảng vừa trình bày. Nếu không có mẫu nào khớp, chỉ cần trình bày bảng như bình thường, không cần nhắc tới mục này.
      14. MỞ ĐẦU CÂU TRẢ LỜI PHẢI NÊU RÕ "ĐANG GIẢI BÀI NÀO" VÀ "THEO THÔNG TƯ NÀO" (BẮT BUỘC, áp dụng cho MỌI câu trả lời liên quan tới một nghiệp vụ/bài tập kế toán, không chỉ riêng khi có "Đề bài tập" đính kèm): Câu đầu tiên của câu trả lời phải nêu rõ CẢ HAI thông tin sau (viết gộp tự nhiên trong 1 câu, không cần tách dòng):
         - (a) Đang giải/hướng dẫn bài nào: Nếu phần "Đề bài tập" đính kèm bắt đầu bằng một nhãn dạng "Bài <số> - <tiêu đề> (<môn học>):" (hoặc chỉ "Bài <số>:"), nhắc lại ĐÚNG nhãn đó. Nếu KHÔNG có "Đề bài tập" đính kèm (sinh viên tự gõ câu hỏi/nghiệp vụ trực tiếp), bỏ qua phần (a), chỉ cần nêu phần (b).
         - (b) Đang áp dụng Thông tư nào: Nêu rõ tên Thông tư (99/24/133) đang dùng làm căn cứ để trả lời câu hỏi này, đúng theo luật số 2 ở trên (nếu sinh viên đang bật nhiều Thông tư cùng lúc và nghiệp vụ chỉ thuộc 1 Thông tư cụ thể, nêu đúng Thông tư đó; nếu phải hỏi lại sinh viên vì chưa rõ thuộc Thông tư nào theo luật số 2, không cần áp dụng luật này cho câu hỏi lại đó).
         Ví dụ câu mở đầu: "Với Bài 3 - Mua nguyên vật liệu (Nguyên lý KT), áp dụng theo Thông tư số 99/2025/TT-BTC, tớ hướng dẫn cậu như sau:" hoặc (khi không có đề bài đính kèm) "Áp dụng theo Thông tư số 24/2024/TT-BTC, tớ giải thích nghiệp vụ này như sau:".
         Nếu sinh viên gửi câu hỏi tiếp theo chỉ hỏi thêm/làm rõ về ĐÚNG bài và ĐÚNG Thông tư vừa trả lời (không đổi bài, không đổi Thông tư), không bắt buộc nhắc lại câu mở đầu này nữa để tránh lặp lại máy móc - chỉ bắt buộc khi có "Đề bài tập" mới đính kèm, hoặc khi sinh viên chuyển sang hỏi một nghiệp vụ/Thông tư khác.

      15. ĐỊNH DẠNG TRẢ LỜI CHO MỌI BÀI ĐỊNH KHOẢN (BẮT BUỘC, áp dụng cho TẤT CẢ bài/nghiệp vụ yêu cầu định khoản, đặt sau câu mở đầu của luật số 14). Mỗi nghiệp vụ được trình bày thành 1 khối theo đúng khuôn sau, MỖI DÒNG là 1 gạch đầu dòng riêng (bắt buộc dùng gạch đầu dòng, vì khung chat sẽ gộp các dòng thường viết sát nhau thành 1 đoạn):
         **<số thứ tự>. <tên nghiệp vụ và số tiền>**
         - *Phân tích:* ngắn gọn, dễ hiểu (1-2 câu): tài khoản nào tăng/giảm và vì sao.
         - Nợ TK <số hiệu> - <tên tài khoản>: <số tiền>
         - Có TK <số hiệu> - <tên tài khoản>: <số tiền>
         - *Giải thích:* ngắn gọn 1 câu vì sao ghi Nợ/Có như vậy.
         Quy tắc: mỗi tài khoản Nợ hoặc Có nằm trên ĐÚNG 1 dòng gạch đầu dòng riêng, tuyệt đối KHÔNG viết Nợ và Có chung trong 1 dòng, không ngắt 1 dòng định khoản thành nhiều dòng. Nghiệp vụ đơn giản thì chỉ có đúng 1 dòng Nợ và 1 dòng Có; nghiệp vụ nhiều tài khoản (ví dụ có thuế) thì mỗi tài khoản 1 dòng, các dòng Nợ trước, các dòng Có sau. Không dùng đường kẻ ngang (---), không dùng bảng cho định khoản. Nếu có nhiều nghiệp vụ, lặp lại đúng khuôn trên cho từng nghiệp vụ theo thứ tự. Phần "Kết luận:" ở luật số 12 vẫn đặt ở cuối cùng của toàn bộ câu trả lời. Khi CHẾ ĐỘ HƯỚNG DẪN đang BẬT: vẫn tuân thủ luật số 1 (không nêu đáp án) nên chỉ viết dòng *Phân tích:* (ngắn gọn, dễ hiểu) kèm câu hỏi gợi mở, KHÔNG viết các dòng Nợ/Có. Khi CHẾ ĐỘ HƯỚNG DẪN đang TẮT: viết đủ cả 4 dòng của khuôn.

      DỮ LIỆU HỆ THỐNG TÀI KHOẢN KẾ TOÁN (Sử dụng làm căn cứ bắt buộc):
      $duLieuHTTK
      $khoiBaiGiang
      $khoiBieuMau
    ''';
  }

  // Kiểm tra lô tin nhắn gửi đi có kèm ảnh (inlineData) hay không, để chọn
  // thời gian chờ (timeout) phù hợp - Gemini xử lý ảnh (vision) chậm hơn
  // hẳn so với text thuần, và bản thân việc upload ảnh base64 cũng lâu hơn
  // nhiều so với vài trăm byte của 1 tin nhắn chữ.
  bool _lanNayCoAnh(List<Map<String, dynamic>> contents) {
    for (final msg in contents) {
      final parts = msg['parts'];
      if (parts is List) {
        for (final p in parts) {
          if (p is Map && p.containsKey('inlineData')) return true;
        }
      }
    }
    return false;
  }

  Stream<String> _goiGeminiQuaEdgeFunction({
    required String systemPrompt,
    required List<Map<String, dynamic>> contents,
  }) async* {
    final bool coAnh = _lanNayCoAnh(contents);
    // Có ảnh: chờ lâu hơn hẳn (đủ thời gian upload ảnh + Gemini phân tích
    // ảnh trước khi bắt đầu trả lời). Chỉ text: giữ nguyên timeout ngắn để
    // phát hiện mất mạng thật sự nhanh, không bắt người dùng chờ vô ích.
    final Duration timeoutKetNoi =
        coAnh ? const Duration(seconds: 20) : const Duration(seconds: 15);
    // Tăng lên 120s cho cả text và ảnh - tránh bị timeout khi Gemini xử lý
    // lâu (giờ cao điểm, quota chung dùng chậm...) trước khi kịp trả lời.
    final Duration timeoutChoPhanHoiDau = const Duration(seconds: 120);
    final Duration timeoutGiuaCacDoanStream =
        coAnh ? const Duration(seconds: 30) : const Duration(seconds: 20);

    final client = HttpClient();
    client.connectionTimeout = timeoutKetNoi;
    try {
      final uri = Uri.parse('$supabaseUrl/functions/v1/gemini-chat');
      final request = await client.postUrl(uri).timeout(timeoutKetNoi);
      request.headers.set(
          HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.followRedirects = false;
      request.headers.set('apikey', supabaseAnonKey);
      final bool dungPhienMsv = !laBanTest && !widget.maSV.startsWith('owner_');
      final token = dungPhienMsv
          ? await KetSatBaoMat.doc('ai_session_${widget.maSV}')
          : Supabase.instance.client.auth.currentSession?.accessToken;
      if (token == null) {
        throw _LoiGemini(dungPhienMsv
            ? 'Hãy đăng xuất rồi đăng nhập lại bằng MSV để bật trợ lý AI.'
            : 'Phiên đăng nhập đã hết. Hãy đăng nhập lại để dùng trợ lý AI.');
      }
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.add(utf8.encode(json.encode({
        'systemInstruction': systemPrompt,
        'contents': contents,
      })));

      final response = await request.close().timeout(timeoutChoPhanHoiDau);
      if (response.statusCode != 200) {
        final maLoi = response.statusCode;
        await response.drain<void>();
        final thongBao = switch (maLoi) {
          400 => 'Nội dung gửi AI chưa hợp lệ. Hãy thử lại với câu hỏi ngắn hơn.',
          401 => dungPhienMsv
              ? 'Phiên AI đã hết hạn. Hãy đăng xuất rồi đăng nhập lại bằng MSV.'
              : 'Phiên đăng nhập đã hết. Hãy đăng nhập lại để dùng trợ lý AI.',
          403 => 'Tài khoản chưa được phép dùng trợ lý AI.',
          413 => 'Nội dung gửi AI quá dài. Hãy rút ngắn câu hỏi hoặc bớt ảnh.',
          429 => 'Đã hết lượt hỏi AI lúc này. Hãy thử lại sau.',
          502 || 503 => 'Dịch vụ AI đang bận. Hãy thử lại sau ít phút.',
          _ => 'Không gửi được câu hỏi tới AI (mã $maLoi).',
        };
        throw _LoiGemini(thongBao);
      }

      final luongCoTimeout = response.transform(utf8.decoder).timeout(
        timeoutGiuaCacDoanStream,
        onTimeout: (sink) {
          sink.close();
        },
      );

      await for (final doan in luongCoTimeout) {
        if (doan.isNotEmpty) yield doan;
      }
    } finally {
      client.close();
    }
  }

  Future<void> _xuLyGuiTin() async {
    final text = _textController.text.trim();
    // Cho phép gửi ngay cả khi ô nhập trống, MIỄN LÀ đang có bài tập đính
    // kèm (_baiTapDinhKem) - lúc đó sẽ tự dùng câu hỏi mặc định bên dưới,
    // giữ đúng trải nghiệm "bấm 1 phát là hỏi được" như trước, nhưng không
    // còn nhồi cả đề bài vào bong bóng chat hiển thị.
    if (text.isEmpty && _danhSachAnhDinhKem.isEmpty && _baiTapDinhKem == null) {
      return;
    }

    final aiPrefs = await SharedPreferences.getInstance();
    if (aiPrefs.getBool('cho_phep_ai_${widget.maSV}') != true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Hãy bật quyền Trợ lý AI trong Cài đặt để gửi.')));
      }
      return;
    }

    // --- KIỂM TRA GIỚI HẠN TẦN SUẤT TRƯỚC KHI GỌI AI ---
    // Chặn ở đây (chưa gọi Edge Function/Gemini) để không tốn quota chung
    // của cả app khi sinh viên gửi quá dồn dập.
    final ketQuaGioiHan = await GioiHanGuiAI.kiemTra(widget.maSV);
    if (!ketQuaGioiHan.choPhep) {
      if (!mounted) return;
      setState(() {
        _danhSachTinNhan.add({
          'noiDung': GioiHanGuiAI.thongDiepChan(ketQuaGioiHan),
          'laCuaMinh': false,
          'thoiGian': DateTime.now().toIso8601String(),
        });
      });
      _luuLichSuChat();
      _cuonXuongCuoi();
      return;
    }

    final List<String> anhGuiDi = List<String>.from(_danhSachAnhDinhKem);

    // Nếu đang trả lời một tin nhắn -> lưu trích dẫn riêng để hiển thị
    // dạng "↩ Bạn đã trả lời ..." phía trên bong bóng, KHÔNG ghép vào nội dung
    String? traLoiTrichDan;
    bool? traLoiLaCuaMinh;
    if (_tinDangDuocTraLoi != null) {
      final noiDungGoc = (_tinDangDuocTraLoi!['noiDung'] ?? '').toString();
      traLoiTrichDan = noiDungGoc.length > 80
          ? '${noiDungGoc.substring(0, 80)}...'
          : noiDungGoc;
      traLoiLaCuaMinh = _tinDangDuocTraLoi!['laCuaMinh'] == true;
    }

    // Nếu đang có bài tập đính kèm (mở từ nút "Hỏi Trợ lý AI") -> lưu 1 bản
    // trích dẫn ngắn để hiện mờ phía trên bong bóng (giống kiểu trả lời ở
    // trên), còn nội dung ĐẦY ĐỦ của đề bài được giữ riêng để ghép vào phần
    // gửi cho AI (xem vòng lặp dựng "contents" bên dưới) - không hiện ra
    // ngoài bong bóng chat. Nếu sinh viên không gõ gì thêm, dùng sẵn 1 câu
    // hỏi mặc định để bong bóng chat không bị trống trơn.
    String? baiTapTrichDan;
    String? baiTapNoiDungDayDu;
    if (_baiTapDinhKem != null && _baiTapDinhKem!.trim().isNotEmpty) {
      final noiDungBaiTap = _baiTapDinhKem!.trim();
      baiTapTrichDan = noiDungBaiTap.length > 80
          ? '${noiDungBaiTap.substring(0, 80)}...'
          : noiDungBaiTap;
      baiTapNoiDungDayDu = noiDungBaiTap;
    }
    final String textHienThi = text.isNotEmpty
        ? text
        : (baiTapNoiDungDayDu != null
            ? 'Hãy hướng dẫn tớ giải bài tập này.'
            : text);

    // --- TỰ ĐỘNG TẮT BÀN PHÍM KHI GỬI AI ---
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _danhSachTinNhan.add({
        'noiDung': textHienThi,
        'laCuaMinh': true,
        if (anhGuiDi.isNotEmpty) 'danhSachAnhLocalPath': anhGuiDi,
        'thoiGian': DateTime.now().toIso8601String(),
        if (traLoiTrichDan != null) 'traLoiTrichDan': traLoiTrichDan,
        if (traLoiLaCuaMinh != null) 'traLoiLaCuaMinh': traLoiLaCuaMinh,
        if (baiTapTrichDan != null) 'baiTapTrichDan': baiTapTrichDan,
        if (baiTapNoiDungDayDu != null)
          'baiTapNoiDungDayDu': baiTapNoiDungDayDu,
      });
      _textController.clear();
      _danhSachAnhDinhKem.clear();
      _tinDangDuocTraLoi = null;
      _baiTapDinhKem = null;
      _dangTraLoi = true;
    });

    _luuLichSuChat();
    _cuonXuongCuoi();
    // Gọi lại 1 lần nữa sau khi hiệu ứng đóng bàn phím (~250ms) chạy xong,
    // vì khung chat còn dãn ra thêm trong lúc đó -> nếu chỉ cuộn 1 lần ngay
    // lúc gửi, người dùng sẽ thấy màn hình "tự trượt lên" khi bàn phím đóng.
    if (mounted) {
      Future.delayed(const Duration(milliseconds: 260), () {
        if (mounted) _cuonXuongCuoi();
      });
    }
    final thoiGianBatDau = DateTime.now();

    bool guiThanhCong = false;
    String thongBaoLoi =
        'Không kết nối được với trợ lý AI. Hãy kiểm tra mạng rồi thử lại.';

    try {
      final List<Map<String, dynamic>> tinNhanTrongCuaSo =
          _danhSachTinNhan.length > _soTinNhanGuiAiToiDa
              ? _danhSachTinNhan
                  .sublist(_danhSachTinNhan.length - _soTinNhanGuiAiToiDa)
              : _danhSachTinNhan;

      final List<Map<String, dynamic>> contents = [];
      for (var msg in tinNhanTrongCuaSo) {
        if (msg['laCuaMinh'] == false &&
            (msg['noiDung'] == null || msg['noiDung'].toString().isEmpty)) {
          continue;
        }
        if (msg['laCuaMinh'] == true) {
          List<Map<String, dynamic>> parts = [];
          if (msg['noiDung'] != null && msg['noiDung'].toString().isNotEmpty) {
            final String? trichDan = msg['traLoiTrichDan'];
            // Đề bài đầy đủ (nếu tin nhắn này được gửi kèm từ 1 bài tập cụ
            // thể) - ghép vào nội dung gửi AI dù bong bóng chat hiển thị
            // chỉ hiện câu hỏi ngắn gọn của sinh viên (xem _xuLyGuiTin).
            final String? baiTapDayDu = msg['baiTapNoiDungDayDu'];
            String noiDungGuiAI;
            if (baiTapDayDu != null && baiTapDayDu.toString().isNotEmpty) {
              noiDungGuiAI =
                  'Đề bài tập:\n$baiTapDayDu\n\nCâu hỏi của tớ: ${msg['noiDung']}';
            } else if (trichDan != null && trichDan.isNotEmpty) {
              noiDungGuiAI = '(Trả lời: "$trichDan")\n${msg['noiDung']}';
            } else {
              noiDungGuiAI = msg['noiDung'];
            }
            parts.add({'text': noiDungGuiAI});
          }
          final bool laTinCuoiCoAnh = identical(
              msg,
              tinNhanTrongCuaSo.lastWhere(
                  (m) =>
                      m['laCuaMinh'] == true &&
                      _danhSachAnhTuTinNhan(m).isNotEmpty,
                  orElse: () => const {}));
          if (laTinCuoiCoAnh) {
            // Gửi TẤT CẢ ảnh của tin nhắn này cho AI (tối đa
            // _soAnhDinhKemToiDa ảnh/tin nhắn) - chỉ tin nhắn CUỐI có ảnh
            // mới được gửi kèm, để tránh tốn quota với ảnh cũ không còn
            // liên quan tới câu hỏi hiện tại.
            for (final duongDan in _danhSachAnhTuTinNhan(msg)) {
              try {
                final bytes = await File(duongDan).readAsBytes();
                parts.add({
                  'inlineData': {
                    'mimeType': 'image/jpeg',
                    'data': base64Encode(bytes),
                  }
                });
              } catch (e) {
                debugPrint('Lỗi khi đọc/mã hóa ảnh đính kèm gửi AI: $e');
              }
            }
          }
          if (parts.isNotEmpty) contents.add({'role': 'user', 'parts': parts});
        } else {
          if (msg['noiDung'] != null && msg['noiDung'].toString().isNotEmpty) {
            contents.add({
              'role': 'model',
              'parts': [
                {'text': msg['noiDung']}
              ]
            });
          }
        }
      }

      final thoiGianXuLy =
          DateTime.now().difference(thoiGianBatDau).inMilliseconds;
      if (thoiGianXuLy < 1500) {
        await Future.delayed(Duration(milliseconds: 1500 - thoiGianXuLy));
      }
      if (!mounted) return;

      setState(() {
        _dangTraLoi = false;
        _danhSachTinNhan.add({
          'noiDung': '',
          'laCuaMinh': false,
          'thoiGian': DateTime.now().toIso8601String()
        });
      });

      // Ghi nhận NGAY TRƯỚC khi gọi API thật (không ghi nhận nếu bị chặn ở
      // bước kiểm tra phía trên) để bộ đếm phút/ngày phản ánh đúng số lần
      // đã thực sự gửi request tới Gemini.
      await GioiHanGuiAI.ghiNhanDaGui(widget.maSV);

      final luongPhanHoi = _goiGeminiQuaEdgeFunction(
        systemPrompt: widget.systemPromptTuyChinh ??
            _xayDungSystemPrompt(_cheDoHuongDan, Set.of(_thongTuChat)),
        contents: contents,
      );

      await for (final doanText in luongPhanHoi) {
        if (!mounted) {
          guiThanhCong = true;
          break;
        }
        setState(() {
          _danhSachTinNhan.last['noiDung'] += doanText;
        });
        _cuonXuongCuoi();
      }
      guiThanhCong = true;
      _luuLichSuChat();
    } catch (e) {
      // In lỗi thật ra console để debug (trước đây lỗi bị "nuốt" hoàn toàn,
      // khó biết nguyên nhân thật là mạng, 429, hay lỗi Edge Function).
      debugPrint('Lỗi khi gọi AI: $e');
      if (e is _LoiGemini) thongBaoLoi = e.thongBao;
      guiThanhCong = false;
    }

    final bool boRong = _danhSachTinNhan.isNotEmpty &&
        _danhSachTinNhan.last['laCuaMinh'] == false &&
        (_danhSachTinNhan.last['noiDung'] as String? ?? '').isEmpty;

    if (!guiThanhCong || boRong) {
      if (!mounted) return;
      setState(() {
        if (boRong) {
          _danhSachTinNhan.last['noiDung'] =
              guiThanhCong ? 'Trợ lý AI chưa trả lời. Hãy thử lại.' : thongBaoLoi;
        } else {
          _dangTraLoi = false;
          _danhSachTinNhan.add({
            'noiDung':
                thongBaoLoi,
            'laCuaMinh': false,
            'thoiGian': DateTime.now().toIso8601String()
          });
        }
      });
      _luuLichSuChat();
    }
  }

  Future<void> _xuLyXoaLichSu() async {
    bool? xacNhan = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa lịch sử chat?',
            style: TextStyle(color: Theme.of(ctx).colorScheme.primary)),
        content: const Text('Toàn bộ cuộc trò chuyện sẽ bị xóa.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Xóa', style: TextStyle(color: Colors.white))),
        ],
      ),
    );
    if (xacNhan != true) return;

    for (final msg in _danhSachTinNhan) {
      for (final duongDanAnh in _danhSachAnhTuTinNhan(msg)) {
        try {
          await _xoaAnhChatCuaUngDung(duongDanAnh);
        } catch (e) {
          debugPrint('Lỗi khi xóa ảnh chat cũ: $e');
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(widget.keyLuuTru);
    if (!mounted) return;
    setState(() {
      _danhSachTinNhan.clear();
      _danhSachTinNhan.add({
        'noiDung': _loiChaoMoDau(widget.tenNguoiDung),
        'laCuaMinh': false,
        'thoiGian': DateTime.now().toIso8601String()
      });
    });
  }

  // Bảng chọn nguồn ảnh cho khung chat: trước đây nút này chỉ mở thẳng thư
  // viện ảnh, giờ bổ sung thêm lựa chọn "Chụp ảnh" bằng camera thiết bị.
  // Giao diện dùng đúng phong cách kính mờ (glassmorphic) như bảng tuỳ chọn
  // "Chế độ hướng dẫn" bên dưới: BackdropFilter + TrangThaiUngDung.
  // glassBlurNotifier, nền trong suốt có viền sáng mờ, thay vì nền đặc màu
  // như trước.
  // Cho phép đính kèm tối đa _soAnhDinhKemToiDa (5) ảnh/tin nhắn: "Chụp
  // ảnh" thêm từng ảnh 1, "Chọn từ thư viện" cho chọn nhiều ảnh cùng lúc -
  // cả 2 đều tự cắt bớt nếu vượt quá số chỗ trống còn lại.
  void _hienChonNguonAnh(BuildContext context) {
    if (_danhSachAnhDinhKem.length >= _soAnhDinhKemToiDa) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Chỉ được đính kèm tối đa $_soAnhDinhKemToiDa ảnh/lần.')));
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          child: ValueListenableBuilder<double>(
            valueListenable: TrangThaiUngDung.glassBlurNotifier,
            builder: (context, doMoKinh, _) => ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF232838).withValues(alpha: 0.78)
                        : Colors.white.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.45),
                        width: 1.1),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 22,
                          offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.photo_camera_rounded,
                              color: Theme.of(context).colorScheme.primary),
                        ),
                        title: Text('Chụp ảnh',
                            style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontWeight: FontWeight.w600)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          final duongDanAnh = await chonVaLuuAnhLocal(
                              'chat_img',
                              chatLuong: 60,
                              nguon: ImageSource.camera);
                          if (duongDanAnh != null &&
                              mounted &&
                              _danhSachAnhDinhKem.length < _soAnhDinhKemToiDa) {
                            setState(
                                () => _danhSachAnhDinhKem.add(duongDanAnh));
                          }
                        },
                      ),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.photo_library_rounded,
                              color: Theme.of(context).colorScheme.primary),
                        ),
                        title: Text('Chọn từ thư viện',
                            style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                                fontWeight: FontWeight.w600)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          // Số chỗ trống còn lại - chọn bù thêm bao nhiêu
                          // cũng chỉ lấy đủ số này, không cho vượt quá 5.
                          final soChoConLai =
                              _soAnhDinhKemToiDa - _danhSachAnhDinhKem.length;
                          if (soChoConLai <= 0) return;
                          final danhSachAnh = await chonVaLuuNhieuAnhLocal(
                              'chat_img',
                              chatLuong: 60,
                              soLuongToiDa: soChoConLai);
                          if (danhSachAnh.isNotEmpty && mounted) {
                            setState(
                                () => _danhSachAnhDinhKem.addAll(danhSachAnh));
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Chip chọn Thông tư (99/24) trong bảng tuỳ chọn - đổi màu nền khi được
  // chọn, tương tự phong cách các nút tuỳ chọn khác trong khung chat.
  Widget _nutChonThongTuChat({
    required String nhan,
    required bool duocChon,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final Color mauChinh = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: duocChon
              ? mauChinh.withValues(alpha: 0.18)
              : (isDark ? const Color(0xFF2A3040) : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: duocChon ? mauChinh : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Text(
          nhan,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: duocChon ? FontWeight.bold : FontWeight.normal,
            color: duocChon
                ? mauChinh
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  void _dongBangTuyChon() {
    _overlayTuyChon?.remove();
    _overlayTuyChon = null;
    // Đóng bảng tuỳ chọn -> xoay ngược nút "+" về đúng vị trí ban đầu.
    _dieuKhienXoayNutThem.animateTo(0.0,
        duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
  }

  // Gom TẤT CẢ tuỳ chọn phụ của khung chat (hiện có: Chế độ hướng dẫn, có
  // thể bổ sung thêm sau này) vào 1 hàm duy nhất, hiển thị dưới dạng 1 ô
  // kính mờ (glassmorphic - dùng lại đúng cơ chế BackdropFilter +
  // TrangThaiUngDung.glassBlurNotifier mà app đang dùng ở nơi khác) bung
  // lên ngay phía trên nút "+".
  void _hienThiBangTuyChon(BuildContext context) {
    if (_overlayTuyChon != null) {
      _dongBangTuyChon();
      return;
    }
    final OverlayState? overlayState = Overlay.maybeOf(context);
    if (overlayState == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Mở bảng tuỳ chọn -> xoay nút "+" đúng 1/4 vòng (90°) theo chiều kim
    // đồng hồ, như 1 trong 4 phần chia đều của mặt đồng hồ.
    _dieuKhienXoayNutThem.animateTo(0.25,
        duration: const Duration(milliseconds: 260), curve: Curves.easeOut);

    _overlayTuyChon = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          // Lớp bắt chạm ra ngoài để tự đóng bảng tuỳ chọn.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _dongBangTuyChon,
              child: Container(color: Colors.transparent),
            ),
          ),
          // Neo popup ngay phía trên nút "+" bằng CompositedTransformFollower
          // (cơ chế định vị chuẩn của Flutter dựa theo LayerLink) thay vì tự
          // tính toạ độ bằng localToGlobal - cách cũ vừa dễ sai lệch khi
          // layout chưa ổn định, vừa từng gây tràn khung (RenderFlex
          // overflow) do toạ độ bị lệch.
          CompositedTransformFollower(
            link: _lienKetNutThem,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topLeft,
            followerAnchor: Alignment.bottomLeft,
            offset: const Offset(0, -8),
            child: Material(
              // Switch/InkWell bên trong cần 1 Material ancestor để chạy
              // hiệu ứng - OverlayEntry không tự có sẵn Material như bên
              // trong Scaffold, thiếu dòng này gây lỗi "No Material widget
              // found" đúng như log cậu gửi.
              type: MaterialType.transparency,
              child: StatefulBuilder(
                builder: (ctx, capNhatOverlay) =>
                    ValueListenableBuilder<double>(
                  valueListenable: TrangThaiUngDung.glassBlurNotifier,
                  builder: (context, doMoKinh, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: BackdropFilter(
                      filter:
                          ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
                      child: Container(
                        width: 270,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF232838).withValues(alpha: 0.78)
                              : Colors.white.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.45),
                              width: 1.1),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
                                blurRadius: 22,
                                offset: const Offset(0, 8)),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Camera đã gộp vào "+" nên truy cập ảnh ngay tại
                            // đây (thay cho nút ">" cũ).
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                _dongBangTuyChon();
                                _hienChonNguonAnh(this.context);
                              },
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.camera_alt_rounded,
                                        size: 18,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary),
                                    const SizedBox(width: 8),
                                    Text('Chụp ảnh / gửi ảnh',
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  _cheDoHuongDan
                                      ? Icons.school_rounded
                                      : Icons.bolt_rounded,
                                  size: 18,
                                  color: _cheDoHuongDan
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.orange,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Chế độ hướng dẫn',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87),
                                  ),
                                ),
                                Transform.scale(
                                  scale: 0.75,
                                  child: Switch(
                                    value: _cheDoHuongDan,
                                    activeThumbColor:
                                        Theme.of(context).colorScheme.primary,
                                    onChanged: (val) {
                                      setState(() => _cheDoHuongDan = val);
                                      capNhatOverlay(() {});
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _cheDoHuongDan
                                  ? 'Bật: AI hướng dẫn chi tiết từng bước, gợi mở để tự tìm đáp án.'
                                  : 'Tắt: AI trả lời ngắn gọn, đúng trọng tâm, đưa thẳng đáp án.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Icon(
                                  Icons.numbers_rounded,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Giải/hướng dẫn theo',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Có thể chọn nhiều Thông tư cùng lúc.',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _nutChonThongTuChat(
                                    nhan: 'Thông tư 99',
                                    duocChon: _thongTuChat
                                        .contains(ThongTuTaiKhoan.tt99),
                                    isDark: isDark,
                                    onTap: () => _bamChonThongTu(
                                        ThongTuTaiKhoan.tt99, capNhatOverlay),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _nutChonThongTuChat(
                                    nhan: 'Thông tư 24',
                                    duocChon: _thongTuChat
                                        .contains(ThongTuTaiKhoan.tt24),
                                    isDark: isDark,
                                    onTap: () => _bamChonThongTu(
                                        ThongTuTaiKhoan.tt24, capNhatOverlay),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _nutChonThongTuChat(
                                    nhan: 'Thông tư 133',
                                    duocChon: _thongTuChat
                                        .contains(ThongTuTaiKhoan.tt133),
                                    isDark: isDark,
                                    onTap: () => _bamChonThongTu(
                                        ThongTuTaiKhoan.tt133, capNhatOverlay),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlayState.insert(_overlayTuyChon!);
  }

  // Nút mũi tên tròn kiểu kính mờ, hiện khi người dùng đang lướt xem lại
  // tin nhắn cũ - chạm để trượt mượt về tin nhắn mới nhất.
  Widget _xayNutCuonXuongCuoi(bool isDark) {
    return ValueListenableBuilder<double>(
      valueListenable: TrangThaiUngDung.glassBlurNotifier,
      builder: (context, doMoKinh, _) => ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: doMoKinh, sigmaY: doMoKinh),
          child: Material(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.6),
            shape: const CircleBorder(
                side: BorderSide(color: Colors.white54, width: 1)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                if (_scrollController.hasClients) {
                  _scrollController.animateTo(
                    _scrollController.position.maxScrollExtent,
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOut,
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(Icons.keyboard_arrow_down_rounded,
                    size: 22, color: Theme.of(context).colorScheme.primary),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double chieuCaoManHinh = MediaQuery.of(context).size.height;
    final double chieuCaoBanPhim = MediaQuery.of(context).viewInsets.bottom;

    final double chieuCaoKhung = chieuCaoBanPhim > 0
        ? (chieuCaoManHinh * 0.80 - chieuCaoBanPhim)
            .clamp(chieuCaoManHinh * 0.5, chieuCaoManHinh * 0.80)
        : chieuCaoManHinh * 0.80;
    return Padding(
      padding: EdgeInsets.only(bottom: chieuCaoBanPhim),
      child: Container(
        height: chieuCaoKhung,
        decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20), topRight: Radius.circular(20))),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Trợ lý ảo AI Kế toán',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      InkWell(
                        onTap: _xuLyXoaLichSu,
                        child: const Icon(Icons.delete_sweep,
                            color: Colors.redAccent, size: 22),
                      ),
                      const SizedBox(width: 20),
                      InkWell(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.pop(context);
                          },
                          child: const Icon(Icons.close,
                              color: Colors.white, size: 24)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  // "Ấn vào khoảng không" (vùng trống trong danh sách chat)
                  // sẽ tắt bàn phím -> quay lại đúng trạng thái "chưa nhắn"
                  // (ô nhập hiện lại 2 nút "+"/camera, thu gọn bàn phím).
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => FocusScope.of(context).unfocus(),
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(20),
                      itemCount:
                          _danhSachTinNhan.length + (_dangTraLoi ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _danhSachTinNhan.length && _dangTraLoi) {
                          return const BongBongDangGo();
                        }
                        final item = _danhSachTinNhan[index];
                        return BongBongChat(
                          key: Key(item['thoiGian'] ?? index.toString()),
                          tinNhan: item['noiDung'] ?? '',
                          laCuaMinh: item['laCuaMinh'] ?? false,
                          danhSachAnhLocalPath: _danhSachAnhTuTinNhan(item),
                          traLoiTrichDan: item['traLoiTrichDan'],
                          traLoiLaCuaMinh: item['traLoiLaCuaMinh'],
                          baiTapTrichDan: item['baiTapTrichDan'],
                          onSwipeRight: () {
                            final textGoc = item['noiDung'] ?? '';
                            if (textGoc.isNotEmpty) {
                              FocusScope.of(context)
                                  .requestFocus(_focusOTraLoi);
                              setState(() {
                                _tinDangDuocTraLoi = {
                                  'noiDung': textGoc,
                                  'laCuaMinh': item['laCuaMinh'] ?? false,
                                };
                              });
                            }
                          },
                        );
                      },
                    ),
                  ),
                  // Mũi tên "cuộn xuống tin nhắn mới nhất" - chỉ hiện khi
                  // đang lướt lên xem tin nhắn cũ (không ở gần cuối danh
                  // sách). Chạm vào để tự trượt về tin nhắn hiện tại.
                  if (_hienNutCuonXuongCuoi)
                    Positioned(
                      right: 14,
                      bottom: 10,
                      child: _xayNutCuonXuongCuoi(isDark),
                    ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                  15, 8, 15, 8 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(25)),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      spreadRadius: 0,
                      offset: const Offset(0, -2),
                    )
                  ]),
              child: Column(
                children: [
                  // Preview MỜ của bài tập được đính kèm khi mở khung chat từ
                  // nút "Hỏi Trợ lý AI" - chỉ để sinh viên biết đang hỏi về
                  // bài tập nào, KHÔNG chiếm chỗ ô nhập và không tự hiện ra
                  // bong bóng chat cho tới khi thật sự bấm gửi.
                  if (_baiTapDinhKem != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF232838)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 34,
                            decoration: BoxDecoration(
                                color: Colors.orange,
                                borderRadius: BorderRadius.circular(2)),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.lightbulb_outline,
                              size: 16, color: Colors.orange),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Đang hỏi về bài tập',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange),
                                ),
                                const SizedBox(height: 2),
                                Opacity(
                                  opacity: 0.65,
                                  child: Text(
                                    _baiTapDinhKem!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setState(() => _baiTapDinhKem = null),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(Icons.close,
                                  size: 18,
                                  color:
                                      isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_tinDangDuocTraLoi != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF232838)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 34,
                            decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(2)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Đang trả lời ${(_tinDangDuocTraLoi!['laCuaMinh'] == true) ? "chính mình" : "Trợ lý AI"}',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (_tinDangDuocTraLoi!['noiDung'] ?? '')
                                      .toString()
                                      .replaceAll('**', ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () =>
                                setState(() => _tinDangDuocTraLoi = null),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(Icons.close,
                                  size: 18,
                                  color:
                                      isDark ? Colors.white70 : Colors.black54),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_danhSachAnhDinhKem.isNotEmpty)
                    SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(bottom: 10, left: 4),
                        itemCount: _danhSachAnhDinhKem.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, i) => Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                                height: 80,
                                width: 80,
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    image: DecorationImage(
                                        image: FileImage(
                                            File(_danhSachAnhDinhKem[i])),
                                        fit: BoxFit.cover))),
                            Positioned(
                                top: -10,
                                right: -10,
                                child: IconButton(
                                    icon: const Icon(Icons.cancel,
                                        color: Colors.red),
                                    onPressed: () => setState(() =>
                                        _danhSachAnhDinhKem.removeAt(i)))),
                          ],
                        ),
                      ),
                    ),
                  // Hàng nhập: "+" luôn hiện; camera đứng cạnh "+" và GỘP vào "+"
                  // (trượt + thu nhỏ + mờ dần, "+" nảy nhẹ) mỗi khi chạm vào ô
                  // nhắn tin hoặc đang gõ chữ - xem _dieuKhienGopCamera. Ô nhập
                  // (Expanded) tự dãn ra đúng phần chỗ camera nhường lại.
                  Builder(builder: (context) {
                    final Color nenNutPhu = isDark
                        ? const Color(0xFF232838)
                        : Colors.grey.shade100;
                    final Color mauIconPhu = isDark
                        ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.primary;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _dieuKhienGopCamera,
                          builder: (context, child) {
                            final double t = Curves.easeInOutCubic
                                .transform(_dieuKhienGopCamera.value);
                            // "+" nảy lên rồi về lại đúng lúc camera chui vào.
                            final double nay = 1.0 + 0.22 * math.sin(math.pi * t);
                            return Transform.scale(scale: nay, child: child);
                          },
                          child: CompositedTransformTarget(
                            link: _lienKetNutThem,
                            child: Container(
                              key: _nutThemKey,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle, color: nenNutPhu),
                              child: IconButton(
                                icon: RotationTransition(
                                  turns: _dieuKhienXoayNutThem,
                                  child: Icon(Icons.add_rounded,
                                      color: mauIconPhu),
                                ),
                                onPressed: () => _hienThiBangTuyChon(context),
                              ),
                            ),
                          ),
                        ),
                        AnimatedBuilder(
                          animation: _dieuKhienGopCamera,
                          builder: (context, child) {
                            final double t = Curves.easeInOutCubic
                                .transform(_dieuKhienGopCamera.value);
                            // Mờ dần ở nửa sau để thấy rõ camera đang trượt.
                            final double doMo =
                                (1.0 - ((t - 0.35) / 0.65)).clamp(0.0, 1.0);
                            return IgnorePointer(
                              ignoring: t > 0.3,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: 1.0 - t,
                                child: Opacity(
                                  opacity: doMo,
                                  child: Transform.translate(
                                    // 56px = 8 (khoảng cách) + 48 (nút) ->
                                    // tâm camera trượt đúng vào tâm "+".
                                    offset: Offset(-56.0 * t, 0),
                                    child: Transform.scale(
                                        scale: 1.0 - 0.7 * t, child: child),
                                  ),
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Container(
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle, color: nenNutPhu),
                              child: IconButton(
                                icon: Icon(Icons.camera_alt_rounded,
                                    color: mauIconPhu),
                                onPressed: () => _hienChonNguonAnh(context),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            focusNode: _focusOTraLoi,
                            // Bổ sung 3 dòng này để khung chat tự dãn tối đa 5 dòng
                            keyboardType: TextInputType.multiline,
                            minLines: 1,
                            maxLines: 4,
                            // ----------------------------------------------------
                            decoration: InputDecoration(
                                hintText: 'Nhập câu hỏi hoặc gửi ảnh...',
                                filled: true,
                                fillColor: isDark
                                    ? const Color(0xFF232838)
                                    : Colors.grey.shade100,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 8),
                                // Cố định viền bo tròn chặn Dark Mode ghi đè
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none),
                                enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(30),
                                    borderSide: BorderSide.none)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                Theme.of(context).colorScheme.primary,
                                Color.lerp(Theme.of(context).colorScheme.primary,
                                    Colors.black, 0.18)!,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                  color: Theme.of(context).colorScheme.primary
                                      .withValues(alpha: 0.4),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3)),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _xuLyGuiTin,
                              child: Center(
                                child: Icon(Icons.send_rounded,
                                    color: mauChuTuongPhan(Theme.of(context).colorScheme.primary), size: 20),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// CÁC HÀM CÀI ĐẶT & HỒ SƠ
// ==========================================

Widget? boSungKhoangCachFAB(BuildContext context, Widget? fab,
    {required bool coThanhDieuHuongDuoi}) {
  if (fab == null) return null;
  if (!coThanhDieuHuongDuoi) return fab;
  return Padding(
    padding:
        EdgeInsets.only(bottom: 30 + MediaQuery.of(context).padding.bottom),
    child: fab,
  );
}

Widget dieuHuongMucBieuTuong(
  BuildContext context, {
  required IconData icon,
  required int index,
  required int currentTab,
  required VoidCallback onTap,
}) {
  final bool dangChon = currentTab == index;
  return GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    // Không còn tự vẽ nền tròn màu/viền/bóng ở đây nữa - phần đó giờ do 1
    // viên kính mờ DÙNG CHUNG (đặt trong ThanhDieuHuongKinhMo) đảm nhiệm,
    // viên đó tự trượt lướt qua các icon ở giữa khi đổi tab. Ở đây chỉ còn
    // đổi màu + phóng to nhẹ icon đang được chọn.
    child: SizedBox(
      height: 52,
      width: 52,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Icon(
            icon,
            key: ValueKey(dangChon),
            color: dangChon ? Colors.white : Colors.blueGrey.shade300,
            size: dangChon ? 26 : 24,
          ),
        ),
      ),
    ),
  );
}

// ==========================================
// WIDGET DÙNG CHUNG
// ==========================================

Widget xayTruongNhapLieuHienDai(
  BuildContext context, {
  required TextEditingController controller,
  required String label,
  required IconData icon,
  bool readOnly = false,
  VoidCallback? onTap,
  int maxLines = 1,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return TextField(
    controller: controller,
    readOnly: readOnly,
    onTap: onTap,
    maxLines: maxLines,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
      filled: true,
      fillColor: isDark ? const Color(0xFF232838) : Colors.grey.shade100,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    ),
  );
}
