import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../core/tien_ich_bao_mat.dart';
import '../core/gioi_han_gui_ai.dart';
import 'bong_bong_chat.dart';

const int _soTinNhanGuiAiToiDa = 20;

Future<void> moKhungChat(BuildContext context, {String? cauHoiGoiY}) async {
  final prefs = await SharedPreferences.getInstance();
  final String maSVHienTai = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
  final String keyLuuTru = 'chat_history_ai_$maSVHienTai';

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
            final duongDanAnh = item['hinhAnhLocalPath'];
            if (duongDanAnh != null && duongDanAnh.toString().isNotEmpty) {
              try {
                final anhCu = File(duongDanAnh.toString());
                if (await anhCu.exists()) await anhCu.delete();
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

  if (danhSachTinNhan.isEmpty) {
    danhSachTinNhan.add({
      'noiDung':
          'Chào bạn! Tôi là Giảng viên AI Kế toán. Bạn cần hướng dẫn định khoản hay phân tích nghiệp vụ nào?',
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
      danhSachTinNhanBanDau: danhSachTinNhan,
      cauHoiGoiY: cauHoiGoiY,
    ),
  );
}

class _KhungChatModal extends StatefulWidget {
  final String keyLuuTru;
  final String maSV;
  final List<Map<String, dynamic>> danhSachTinNhanBanDau;
  final String? cauHoiGoiY;

  const _KhungChatModal({
    required this.keyLuuTru,
    required this.maSV,
    required this.danhSachTinNhanBanDau,
    this.cauHoiGoiY,
  });

  @override
  State<_KhungChatModal> createState() => _KhungChatModalState();
}

class _KhungChatModalState extends State<_KhungChatModal> {
  late final TextEditingController _textController;
  late final ScrollController _scrollController;
  final FocusNode _focusOTraLoi = FocusNode();
  late List<Map<String, dynamic>> _danhSachTinNhan;
  String? _anhDinhKemLocalPath;
  bool _dangTraLoi = false;
  // Công tắc "Chế độ hướng dẫn": true = AI chỉ gợi mở, không giải hộ (đúng
  // luật sư phạm trong system prompt gốc). false = tạm vô hiệu hóa luật đó,
  // cho phép AI giải trực tiếp kèm đáp án cuối cùng. LUÔN reset về true mỗi
  // khi khung chat được mở lại (vì đây là field trong State, không lưu vào
  // SharedPreferences/lịch sử chat) - đúng yêu cầu "thoát chat thì auto bật".
  bool _cheDoHuongDan = true;
  // Tin nhắn đang được trả lời (hiện thanh preview phía trên ô nhập) -----
  Map<String, dynamic>? _tinDangDuocTraLoi;

  @override
  void initState() {
    super.initState();
    _danhSachTinNhan = widget.danhSachTinNhanBanDau;
    _textController = TextEditingController(
        text: widget.cauHoiGoiY != null
            ? 'Trợ lý AI hướng dẫn tớ giải bài này với:\n${widget.cauHoiGoiY}'
            : '');
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusOTraLoi.dispose();
    super.dispose();
  }

  void _luuLichSuChat() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(widget.keyLuuTru, json.encode(_danhSachTinNhan));
  }

  void _cuonXuongCuoi() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  String _xayDungSystemPrompt(bool cheDoHuongDan) {
    final String duLieuHTTK = json.encode(DataBaseGiaLap.heThongTaiKhoan);
    // Luật số 1 thay đổi theo trạng thái công tắc "Chế độ hướng dẫn":
    // - Bật: giữ nguyên tinh thần sư phạm gốc, KHÔNG giải hộ, chỉ gợi mở.
    // - Tắt: sinh viên chủ động xin xem lời giải trực tiếp, luật này được
    //   thay bằng chỉ dẫn ngược lại - giải chi tiết kèm đáp án cuối cùng.
    final String luatSoMot = cheDoHuongDan
        ? '1. KHÔNG BAO GIỜ giải hộ bài tập hay đưa ra đáp án định khoản cuối cùng ngay lập tức. Hãy đóng vai trò là người hướng dẫn: đặt câu hỏi gợi mở, phân tích tình huống để sinh viên tự tìm ra đáp án.'
        : '1. Sinh viên đã CHỦ ĐỘNG TẮT chế độ hướng dẫn từng bước. Hãy giải chi tiết nghiệp vụ được hỏi và đưa ra đáp án định khoản cuối cùng một cách rõ ràng, kèm giải thích ngắn gọn vì sao ghi Nợ/Có như vậy, KHÔNG cần đặt câu hỏi gợi mở ngược lại nữa.';
    return '''
      Bạn là "Giảng viên AI Kế toán", một trợ lý ảo nhiệt tình, thông minh và mang tính sư phạm cao.
      Bạn được phát triển bởi sinh viên Nguyễn Long Nhật, dưới sự hướng dẫn khoa học của TS. Lưu Thị Thảo tại Trường Đại học Lâm nghiệp.

      Nhiệm vụ của bạn là hỗ trợ sinh viên trong quá trình học tập, thực hành và thực tập nghề nghiệp Kế toán.

      NGUYÊN TẮC SƯ PHẠM & HOẠT ĐỘNG (RẤT QUAN TRỌNG):
      $luatSoMot
      2. Chế độ kế toán áp dụng: Bám sát tuyệt đối chuẩn mực và quy định theo Thông tư số 99/2025/TT-BTC.
      3. Khi sinh viên hỏi về một nghiệp vụ kinh tế phát sinh, hãy hướng dẫn họ theo các bước:
         - Xác định đối tượng kế toán bị ảnh hưởng.
         - Phân tích sự tăng/giảm của Tài sản, Nguồn vốn, Doanh thu, Chi phí.
         - Tra cứu Dữ liệu hệ thống tài khoản JSON bên dưới để chọn đúng Số hiệu tài khoản.
      4. ĐỊNH DẠNG VĂN BẢN: Trình bày rõ ràng, dễ đọc. TUYỆT ĐỐI KHÔNG sử dụng các ký tự định dạng Markdown (như dấu sao kép ** để in đậm). Chỉ sử dụng văn bản thuần túy (plain text) và dùng dấu gạch ngang (-) để gạch đầu dòng.
      5. Nhận diện hình ảnh: Nếu sinh viên gửi ảnh chụp chứng từ, hãy phân tích các yếu tố hợp lệ trên chứng từ đó và gợi ý quy trình luân chuyển, ghi sổ phù hợp.
      6. Ranh giới tri thức: Nhã nhặn từ chối trả lời các câu hỏi không liên quan đến chuyên ngành Kế toán, Tài chính, Thuế.

      DỮ LIỆU HỆ THỐNG TÀI KHOẢN KẾ TOÁN (Sử dụng làm căn cứ bắt buộc):
      $duLieuHTTK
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
    final Duration timeoutChoPhanHoiDau =
        coAnh ? const Duration(seconds: 45) : const Duration(seconds: 20);
    final Duration timeoutGiuaCacDoanStream =
        coAnh ? const Duration(seconds: 30) : const Duration(seconds: 20);

    final client = HttpClient();
    client.connectionTimeout = timeoutKetNoi;
    try {
      final uri = Uri.parse('$supabaseUrl/functions/v1/gemini-chat');
      final request = await client.postUrl(uri).timeout(timeoutKetNoi);
      request.headers.set(
          HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.headers
          .set(HttpHeaders.authorizationHeader, 'Bearer $supabaseAnonKey');
      request.headers.set('apikey', supabaseAnonKey);
      request.add(utf8.encode(json.encode({
        'systemInstruction': systemPrompt,
        'contents': contents,
      })));

      final response = await request.close().timeout(timeoutChoPhanHoiDau);
      if (response.statusCode != 200) {
        throw Exception('Edge Function lỗi (mã ${response.statusCode})');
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
    if (text.isEmpty && _anhDinhKemLocalPath == null) return;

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

    final String? anhGuiDi = _anhDinhKemLocalPath;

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

    // --- TỰ ĐỘNG TẮT BÀN PHÍM KHI GỬI AI ---
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _danhSachTinNhan.add({
        'noiDung': text,
        'laCuaMinh': true,
        'hinhAnhLocalPath': anhGuiDi,
        'thoiGian': DateTime.now().toIso8601String(),
        if (traLoiTrichDan != null) 'traLoiTrichDan': traLoiTrichDan,
        if (traLoiLaCuaMinh != null) 'traLoiLaCuaMinh': traLoiLaCuaMinh,
      });
      _textController.clear();
      _anhDinhKemLocalPath = null;
      _tinDangDuocTraLoi = null;
      _dangTraLoi = true;
    });

    _luuLichSuChat();
    _cuonXuongCuoi();
    final thoiGianBatDau = DateTime.now();

    bool guiThanhCong = false;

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
            final String noiDungGuiAI =
                (trichDan != null && trichDan.isNotEmpty)
                    ? '(Trả lời: "$trichDan")\n${msg['noiDung']}'
                    : msg['noiDung'];
            parts.add({'text': noiDungGuiAI});
          }
          final bool laTinCuoiCoAnh = identical(
              msg,
              tinNhanTrongCuaSo.lastWhere(
                  (m) =>
                      m['laCuaMinh'] == true &&
                      m['hinhAnhLocalPath'] != null &&
                      m['hinhAnhLocalPath'].toString().isNotEmpty,
                  orElse: () => const {}));
          if (laTinCuoiCoAnh &&
              msg['hinhAnhLocalPath'] != null &&
              msg['hinhAnhLocalPath'].toString().isNotEmpty) {
            try {
              final bytes = await File(msg['hinhAnhLocalPath']).readAsBytes();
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
        systemPrompt: _xayDungSystemPrompt(_cheDoHuongDan),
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
              'Hệ thống AI hiện đang quá tải hoặc mất kết nối. Vui lòng thử lại sau vài phút nhé!';
        } else {
          _dangTraLoi = false;
          _danhSachTinNhan.add({
            'noiDung':
                'Hệ thống AI hiện đang quá tải hoặc mất kết nối. Vui lòng thử lại sau vài phút nhé!',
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
      final duongDanAnh = msg['hinhAnhLocalPath'];
      if (duongDanAnh != null && duongDanAnh.toString().isNotEmpty) {
        try {
          final anhCu = File(duongDanAnh.toString());
          if (await anhCu.exists()) await anhCu.delete();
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
        'noiDung': 'Chào bạn! Cần hướng dẫn định khoản?',
        'laCuaMinh': false,
        'thoiGian': DateTime.now().toIso8601String()
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double chieuCaoManHinh = MediaQuery.of(context).size.height;
    final double chieuCaoBanPhim = MediaQuery.of(context).viewInsets.bottom;

    final double chieuCaoKhung = chieuCaoBanPhim > 0
        ? (chieuCaoManHinh * 0.85 - chieuCaoBanPhim)
            .clamp(chieuCaoManHinh * 0.4, chieuCaoManHinh * 0.85)
        : chieuCaoManHinh * 0.75;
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
            // Dải công tắc "Chế độ hướng dẫn": bật = AI chỉ gợi mở (đúng luật
            // sư phạm), tắt = AI giải trực tiếp kèm đáp án. Đặt ngay dưới
            // thanh tiêu đề để luôn thấy được, không lẫn vào khu vực nhập
            // liệu vốn đã có sẵn nút camera + ô chữ + nút gửi.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1B2030) : Colors.grey.shade50,
                border: Border(
                    bottom: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05))),
              ),
              child: Row(
                children: [
                  Icon(
                    _cheDoHuongDan ? Icons.school_rounded : Icons.bolt_rounded,
                    size: 18,
                    color: _cheDoHuongDan
                        ? Theme.of(context).colorScheme.primary
                        : Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _cheDoHuongDan
                          ? 'Chế độ hướng dẫn (AI chỉ gợi mở, không giải hộ)'
                          : 'Đã tắt hướng dẫn (AI giải trực tiếp kèm đáp án)',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ),
                  Transform.scale(
                    scale: 0.8,
                    child: Switch(
                      value: _cheDoHuongDan,
                      activeThumbColor: Theme.of(context).colorScheme.primary,
                      onChanged: (val) => setState(() => _cheDoHuongDan = val),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: _danhSachTinNhan.length + (_dangTraLoi ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _danhSachTinNhan.length && _dangTraLoi) {
                    return const BongBongDangGo();
                  }
                  final item = _danhSachTinNhan[index];
                  return BongBongChat(
                    key: Key(item['thoiGian'] ?? index.toString()),
                    tinNhan: item['noiDung'] ?? '',
                    laCuaMinh: item['laCuaMinh'] ?? false,
                    hinhAnhLocalPath: item['hinhAnhLocalPath'],
                    traLoiTrichDan: item['traLoiTrichDan'],
                    traLoiLaCuaMinh: item['traLoiLaCuaMinh'],
                    onSwipeRight: () {
                      final textGoc = item['noiDung'] ?? '';
                      if (textGoc.isNotEmpty) {
                        FocusScope.of(context).requestFocus(_focusOTraLoi);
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
            Container(
              padding: EdgeInsets.fromLTRB(
                  15, 15, 15, 15 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(25)),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      spreadRadius: 0,
                      offset: const Offset(0, -2),
                    )
                  ]),
              child: Column(
                children: [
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
                  if (_anhDinhKemLocalPath != null)
                    Stack(
                      children: [
                        Container(
                            margin: const EdgeInsets.only(bottom: 10, left: 10),
                            height: 80,
                            width: 80,
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                image: DecorationImage(
                                    image:
                                        FileImage(File(_anhDinhKemLocalPath!)),
                                    fit: BoxFit.cover))),
                        Positioned(
                            top: -10,
                            right: -10,
                            child: IconButton(
                                icon:
                                    const Icon(Icons.cancel, color: Colors.red),
                                onPressed: () => setState(
                                    () => _anhDinhKemLocalPath = null))),
                      ],
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF232838)
                                : Colors.grey.shade100),
                        child: IconButton(
                          icon: Icon(Icons.camera_alt_rounded,
                              color: isDark
                                  ? const Color(0xFFBAE6FD)
                                  : Colors.blueGrey.shade600),
                          onPressed: () async {
                            final duongDanAnh = await chonVaLuuAnhLocal(
                                'chat_img',
                                chatLuong: 60);
                            if (duongDanAnh != null && mounted) {
                              setState(
                                  () => _anhDinhKemLocalPath = duongDanAnh);
                            }
                          },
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
                          maxLines: 5,
                          // ----------------------------------------------------
                          decoration: InputDecoration(
                              hintText: 'Nhập câu hỏi hoặc gửi ảnh...',
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF232838)
                                  : Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 10),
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
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE0B84C), Color(0xFFB8860B)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                                color: const Color(0xFFB8860B)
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
                            child: const Center(
                              child: Icon(Icons.send_rounded,
                                  color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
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
  final Color mauChinh = Theme.of(context).colorScheme.primary;
  return GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      height: dangChon ? 52 : 40,
      width: dangChon ? 52 : 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dangChon ? mauChinh : Colors.transparent,
        border: dangChon
            ? Border.all(color: const Color(0xFFD4AF37), width: 2)
            : null,
        boxShadow: dangChon
            ? [
                BoxShadow(
                  color: mauChinh.withValues(alpha: 0.4),
                  blurRadius: 15,
                  spreadRadius: 3,
                ),
              ]
            : null,
      ),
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
      prefixIcon: Icon(icon, color: Colors.blueAccent),
      filled: true,
      fillColor: isDark ? const Color(0xFF232838) : Colors.grey.shade100,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Colors.blueAccent, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    ),
  );
}
