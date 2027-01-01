import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_state.dart';
import 'dich_vu_thong_bao_realtime.dart';
import 'sync_service.dart';
import 'tien_ich_bao_mat.dart';
import '../screens/dang_nhap/trang_dang_nhap.dart';
import 'package:flutter/services.dart';

class DataBaseGiaLap {
  // Danh sách các môn kế toán được hỗ trợ trong Ngân hàng bài tập. Dùng
  // chung cho cả màn hình GV (đăng bài, lọc theo tab) và SV (xem theo tab).
  // Mỗi bài tập lưu tên môn (nguyên văn, đúng 1 trong các giá trị dưới đây)
  // vào field 'monHoc'; bài tập cũ chưa có field này sẽ chỉ hiện ở tab
  // "Tất cả".
  static const List<String> danhSachMonHocBaiTap = [
    'Nguyên lý kế toán',
    'Kế toán tài chính 1',
    'Kế toán tài chính 2',
    'Kế toán hành chính sự nghiệp',
    'Tổ chức công tác kế toán',
  ];

  static List<Map<String, dynamic>> nganHangBaiTap = [];
  static List<Map<String, dynamic>> bieuMauChungTu = [];
  static List<Map<String, dynamic>> nhatKyChung = [];
  static List<Map<String, dynamic>> camNangThucTap = [];
  static List<Map<String, dynamic>> heThongTaiKhoan = []; // Thông tư 99
  static List<Map<String, dynamic>> heThongTaiKhoanTT24 = []; // Thông tư 24
  static List<Map<String, dynamic>> heThongTaiKhoanTT133 = []; // Thông tư 133
  // Nội dung bài giảng Kế toán HCSN (dạng text thuần, đã rút gọn từ JSON
  // gốc) - dùng làm ngữ cảnh bắt buộc cho AI khi sinh viên chọn giải/hướng
  // dẫn theo Thông tư 24. Đây là dữ liệu tham khảo TĨNH, không ai chỉnh sửa
  // trong app nên không cần lưu qua Hive như các danh mục khác — chỉ đọc 1
  // lần từ asset lúc khởi động và giữ trong bộ nhớ.
  static String baiGiangKeToanHCSN = '';
  static List<Map<String, dynamic>> tienDoThucTap = [];
  // Thông báo hiển thị trong trang Thông báo — tách riêng theo đối tượng
  // xem (SV / GV) vì mỗi bên chỉ quan tâm tới thông báo của phía mình.
  static List<Map<String, dynamic>> thongBaoSV = [];
  static List<Map<String, dynamic>> thongBaoGV = [];

  // Tên các hộp (box) Hive — mỗi loại dữ liệu một hộp riêng, mỗi bản ghi
  // là MỘT entry trong hộp (khoá = id của bản ghi). Nhờ vậy khi có 1 bản ghi
  // thay đổi, chỉ hộp đó được ghi lại — không phải encode/decode lại toàn bộ
  // JSON của cả 6 danh mục như khi dùng SharedPreferences trước đây.
  static const _tenHopBaiTap = 'hop_bai_tap';
  static const _tenHopBieuMau = 'hop_bieu_mau';
  static const _tenHopNhatKy = 'hop_nhat_ky';
  static const _tenHopCamNang = 'hop_cam_nang';
  static const _tenHopTienDo = 'hop_tien_do';
  static const _tenHopHeThongTK = 'hop_he_thong_tk';
  static const _tenHopHeThongTKTT24 = 'hop_he_thong_tk_tt24';
  static const _tenHopHeThongTKTT133 = 'hop_he_thong_tk_tt133';
  static const _tenHopThongBaoSV = 'hop_thong_bao_sv';
  static const _tenHopThongBaoGV = 'hop_thong_bao_gv';

  static Future<void> moCacHop() async {
    await Hive.openBox(_tenHopBaiTap);
    await Hive.openBox(_tenHopBieuMau);
    await Hive.openBox(_tenHopNhatKy);
    await Hive.openBox(_tenHopCamNang);
    await Hive.openBox(_tenHopTienDo);
    await Hive.openBox(_tenHopHeThongTK);
    await Hive.openBox(_tenHopHeThongTKTT24);
    await Hive.openBox(_tenHopHeThongTKTT133);
    await Hive.openBox(_tenHopThongBaoSV);
    await Hive.openBox(_tenHopThongBaoGV);
  }

  // Ép kiểu ĐỆ QUY cho cả các Map/List lồng bên trong (ví dụ danh sách
  // "tai_khoan" và "chi_tiet" trong hệ thống tài khoản). Hive không giữ
  // nguyên kiểu Map<String, dynamic> cho các tầng lồng nhau — nếu chỉ ép
  // kiểu tầng ngoài cùng như trước, các tầng bên trong sẽ là
  // Map<dynamic, dynamic> và làm vỡ TaiKhoan.fromJson (mất bảng HTTK).
  static dynamic _chuanHoaSau(dynamic value) {
    if (value is Map) {
      return value
          .map((key, val) => MapEntry(key.toString(), _chuanHoaSau(val)));
    } else if (value is List) {
      return value.map((e) => _chuanHoaSau(e)).toList();
    }
    return value;
  }

  static Map<String, dynamic> _chuanHoa(dynamic item) =>
      _chuanHoaSau(item) as Map<String, dynamic>;

  static List<Map<String, dynamic>> _docHop(String tenHop) {
    final box = Hive.box(tenHop);
    return box.values.map((e) => _chuanHoa(e)).toList();
  }

  // Ghi đè toàn bộ nội dung một hộp bằng danh sách hiện tại trong bộ nhớ,
  // dùng id của từng bản ghi làm khoá để có thể upsert/xoá đúng phần tử.
  static Future<void> _ghiHop(
      String tenHop, List<Map<String, dynamic>> danhSach) async {
    final box = Hive.box(tenHop);
    await box.clear();
    final Map<String, Map<String, dynamic>> theoId = {};
    for (var i = 0; i < danhSach.length; i++) {
      final item = danhSach[i];
      final id = item['id']?.toString() ?? 'i$i';
      theoId[id] = item;
    }
    await box.putAll(theoId);
  }

  // Di chuyển dữ liệu cũ còn nằm trong SharedPreferences (bản trước khi
  // chuyển sang Hive) sang Hive, chỉ chạy MỘT LẦN DUY NHẤT cho mỗi máy.
  static Future<void> _diChuyenTuSharedPreferencesNeuCan() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('da_di_chuyen_sang_hive') == true) return;

    void diChuyen(String key, String tenHop) {
      final String? daLuu = prefs.getString(key);
      if (daLuu != null && daLuu.isNotEmpty) {
        try {
          final ds = List<Map<String, dynamic>>.from(json.decode(daLuu));
          final box = Hive.box(tenHop);
          if (box.isEmpty) {
            for (var i = 0; i < ds.length; i++) {
              final id = ds[i]['id']?.toString() ?? 'i$i';
              box.put(id, ds[i]);
            }
          }
        } catch (e) {
          debugPrint('Lỗi di chuyển dữ liệu cũ ($key) sang Hive: $e');
        }
      }
    }

    diChuyen('kho_bai_tap', _tenHopBaiTap);
    diChuyen('kho_bieu_mau', _tenHopBieuMau);
    diChuyen('kho_nhat_ky_chung', _tenHopNhatKy);
    diChuyen('kho_cam_nang', _tenHopCamNang);
    diChuyen('kho_tien_do', _tenHopTienDo);
    diChuyen('kho_he_thong_tk', _tenHopHeThongTK);

    await prefs.setBool('da_di_chuyen_sang_hive', true);
    // Dọn rác dữ liệu cũ sau khi đã chắc chắn chuyển thành công.
    await prefs.remove('kho_bai_tap');
    await prefs.remove('kho_bieu_mau');
    await prefs.remove('kho_nhat_ky_chung');
    await prefs.remove('kho_cam_nang');
    await prefs.remove('kho_tien_do');
    await prefs.remove('kho_he_thong_tk');
  }

  // Nạp 1 bộ bài tập mẫu (đọc từ file JSON trong assets/data) vào Ngân hàng
  // bài tập — dùng CHUNG cho mọi môn có sẵn đề mẫu (NLKT, KTTC1, ...). Chỉ
  // thêm những bài CHƯA CÓ (so theo id, dạng 'bt_mau_<mon>_xx'), nên nếu
  // người dùng lỡ xoá bớt vài bài, lần mở app sau vẫn không tự chèn lại —
  // tôn trọng việc GV/SV đã chỉnh sửa dữ liệu. [nhanLog] chỉ dùng để in log
  // debug cho dễ phân biệt môn nào vừa nạp.
  static Future<void> _napBoBaiTapMauNeuCan(
      String duongDanAsset, String nhanLog) async {
    try {
      final String response = await rootBundle.loadString(duongDanAsset);
      final List<Map<String, dynamic>> baiTapMau =
          List<Map<String, dynamic>>.from(json.decode(response));

      final idDaCo = nganHangBaiTap.map((bt) => bt['id']).toSet();
      final baiTapCanThem =
          baiTapMau.where((bt) => !idDaCo.contains(bt['id'])).toList();

      if (baiTapCanThem.isNotEmpty) {
        nganHangBaiTap.addAll(baiTapCanThem);
        SyncService.sapXepCuNhatLenDau(nganHangBaiTap);
        await _ghiHop(_tenHopBaiTap, nganHangBaiTap);
        // Đề mẫu đi kèm ứng dụng và luôn ở trên máy. Chỉ bài do giảng viên
        // tạo mới cần ghi lên máy chủ; RLS không cho sinh viên ghi đề mẫu.
        TrangThaiUngDung.baiTapPhienBanNotifier.value++;
      }
      debugPrint(
          'NẠP BÀI TẬP MẪU $nhanLog THÀNH CÔNG: ${baiTapCanThem.length} bài mới');
    } catch (e) {
      debugPrint('LỖI NẠP BÀI TẬP MẪU $nhanLog: $e');
    }
  }

  static Future<void> dongBoTuBoNho() async {
    await _diChuyenTuSharedPreferencesNeuCan();

    nganHangBaiTap = _docHop(_tenHopBaiTap);
    bieuMauChungTu = _docHop(_tenHopBieuMau);
    nhatKyChung = _docHop(_tenHopNhatKy);
    camNangThucTap = _docHop(_tenHopCamNang);
    tienDoThucTap = _docHop(_tenHopTienDo);
    heThongTaiKhoan = _docHop(_tenHopHeThongTK);
    heThongTaiKhoanTT24 = _docHop(_tenHopHeThongTKTT24);
    heThongTaiKhoanTT133 = _docHop(_tenHopHeThongTKTT133);
    thongBaoSV = _docHop(_tenHopThongBaoSV);
    thongBaoGV = _docHop(_tenHopThongBaoGV);

    // Lần đầu mở app (chưa từng có thông báo nào) — gieo sẵn vài thông báo
    // "cập nhật hệ thống" cho cả 2 phía để trang Thông báo không trống trơn.
    if (thongBaoSV.isEmpty && thongBaoGV.isEmpty) {
      final capNhat = [
        {
          'tieuDe': 'Giao diện đăng nhập được làm mới',
          'noiDung':
              'VNUF đã tinh chỉnh lại trang đăng nhập và thanh điều hướng cho gọn gàng, dễ dùng hơn.',
        },
        {
          'tieuDe': 'Trang Thông báo chính thức ra mắt',
          'noiDung':
              'Từ nay mọi cập nhật của hệ thống cũng như các phản hồi giữa Sinh viên và Giảng viên sẽ được lưu lại tại đây.',
        },
      ];
      for (final cn in capNhat) {
        themThongBao(
            choSinhVien: true,
            loai: 'he_thong',
            tieuDe: cn['tieuDe']!,
            noiDung: cn['noiDung']!,
            luuNgay: false);
        themThongBao(
            choSinhVien: false,
            loai: 'he_thong',
            tieuDe: cn['tieuDe']!,
            noiDung: cn['noiDung']!,
            luuNgay: false);
      }
      await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
      await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
    }

    if (heThongTaiKhoan.isEmpty) {
      try {
        final String response =
            await rootBundle.loadString('assets/data/HTTK_JSON.json');
        heThongTaiKhoan = List<Map<String, dynamic>>.from(
            json.decode(response)['danh_muc_tai_khoan']['danh_sach_tai_khoan']);
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
        // Đẩy danh mục mặc định (TT99) lên Supabase ngay lần nạp đầu tiên,
        // để hệ thống tài khoản có sẵn trên server chứ không chỉ nằm local.
        await SyncService.themVaoHangDoi(
            'UPDATE_HTTK', {'thongTu': '99', 'duLieuJson': heThongTaiKhoan});
      } catch (e) {
        heThongTaiKhoan = [];
      }
    }

    if (heThongTaiKhoanTT24.isEmpty) {
      try {
        final String response =
            await rootBundle.loadString('assets/data/HTTK_TT24_JSON.json');
        heThongTaiKhoanTT24 = List<Map<String, dynamic>>.from(
            json.decode(response)['danh_muc_tai_khoan']['danh_sach_tai_khoan']);
        await _ghiHop(_tenHopHeThongTKTT24, heThongTaiKhoanTT24);
        await SyncService.themVaoHangDoi('UPDATE_HTTK',
            {'thongTu': '24', 'duLieuJson': heThongTaiKhoanTT24});
        debugPrint('NẠP TT24 THÀNH CÔNG: ${heThongTaiKhoanTT24.length} nhóm');
      } catch (e) {
        debugPrint('LỖI NẠP TT24: $e');
        heThongTaiKhoanTT24 = [];
      }
    }

    if (heThongTaiKhoanTT133.isEmpty) {
      try {
        final String response =
            await rootBundle.loadString('assets/data/HTTK_TT133_JSON.json');
        heThongTaiKhoanTT133 = List<Map<String, dynamic>>.from(
            json.decode(response)['danh_muc_tai_khoan']['danh_sach_tai_khoan']);
        await _ghiHop(_tenHopHeThongTKTT133, heThongTaiKhoanTT133);
        await SyncService.themVaoHangDoi('UPDATE_HTTK',
            {'thongTu': '133', 'duLieuJson': heThongTaiKhoanTT133});
        debugPrint('NẠP TT133 THÀNH CÔNG: ${heThongTaiKhoanTT133.length} nhóm');
      } catch (e) {
        debugPrint('LỖI NẠP TT133: $e');
        heThongTaiKhoanTT133 = [];
      }
    }

    // Nạp các bộ bài tập mẫu có sẵn theo môn — chỉ thêm bài CHƯA CÓ (so
    // theo id), không đụng tới các bài GV đã tự đăng. Muốn bổ sung đề mẫu
    // cho môn khác, chỉ cần thêm 1 dòng gọi tương tự ở đây.
    await _napBoBaiTapMauNeuCan('assets/data/BaiTapMauNLKT.json', 'NLKT');
    await _napBoBaiTapMauNeuCan('assets/data/BaiTapMauKTTC1.json', 'KTTC1');
    await _napBoBaiTapMauNeuCan('assets/data/BaiTapMauKTTC2.json', 'KTTC2');
    await _napBoBaiTapMauNeuCan('assets/data/BaiTapMauHCSN.json', 'HCSN');

    // Bài giảng Kế toán HCSN - chỉ cần nạp 1 lần (không cần isEmpty check
    // theo box Hive vì đây là text tĩnh, không lưu Hive).
    if (baiGiangKeToanHCSN.isEmpty) {
      try {
        baiGiangKeToanHCSN =
            await rootBundle.loadString('assets/data/BaiGiangKeToanHCSN.txt');
        debugPrint(
            'NẠP BÀI GIẢNG HCSN THÀNH CÔNG: ${baiGiangKeToanHCSN.length} ký tự');
      } catch (e) {
        debugPrint('LỖI NẠP BÀI GIẢNG HCSN: $e');
        baiGiangKeToanHCSN = '';
      }
    }

    // Sắp xếp lại ngay sau khi tải từ bộ nhớ máy, đảm bảo thứ tự hiển thị
    // luôn nhất quán kể cả khi thiết bị chưa có mạng để đồng bộ với máy chủ.
    // Riêng Ngân hàng bài tập: hiển thị CŨ NHẤT lên đầu (Bài 1 ở trên cùng,
    // bài đăng mới nhất ở dưới cùng) theo yêu cầu — khác với các danh mục
    // còn lại (vẫn mới nhất lên đầu).
    SyncService.sapXepCuNhatLenDau(nganHangBaiTap);
    SyncService.sapXepMoiNhatLenDau(bieuMauChungTu);
    SyncService.sapXepMoiNhatLenDau(nhatKyChung);
    SyncService.sapXepMoiNhatLenDau(camNangThucTap);
    SyncService.sapXepCuNhatLenDau(tienDoThucTap);
  }

  // [chiMuc] cho biết CHỈ danh mục nào vừa thay đổi, để chỉ hộp Hive tương
  // ứng được ghi lại (nhanh hơn nhiều). Không truyền gì (null) = ghi lại
  // toàn bộ 6 hộp — dùng khi vừa kéo dữ liệu tổng từ máy chủ về.
  static Future<void> luuVaoBoNho([String? chiMuc]) async {
    switch (chiMuc) {
      case 'bai_tap':
        await _ghiHop(_tenHopBaiTap, nganHangBaiTap);
        return;
      case 'bieu_mau':
        await _ghiHop(_tenHopBieuMau, bieuMauChungTu);
        return;
      case 'nhat_ky':
        await _ghiHop(_tenHopNhatKy, nhatKyChung);
        return;
      case 'cam_nang':
        await _ghiHop(_tenHopCamNang, camNangThucTap);
        return;
      case 'tien_do':
        await _ghiHop(_tenHopTienDo, tienDoThucTap);
        return;
      case 'he_thong_tk':
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
        return;
      case 'he_thong_tk_tt24':
        await _ghiHop(_tenHopHeThongTKTT24, heThongTaiKhoanTT24);
        return;
      case 'he_thong_tk_tt133':
        await _ghiHop(_tenHopHeThongTKTT133, heThongTaiKhoanTT133);
        return;
      case 'thong_bao_sv':
        await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
        return;
      case 'thong_bao_gv':
        await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
        return;
      default:
        await _ghiHop(_tenHopBaiTap, nganHangBaiTap);
        await _ghiHop(_tenHopBieuMau, bieuMauChungTu);
        await _ghiHop(_tenHopNhatKy, nhatKyChung);
        await _ghiHop(_tenHopCamNang, camNangThucTap);
        await _ghiHop(_tenHopTienDo, tienDoThucTap);
        await _ghiHop(_tenHopHeThongTK, heThongTaiKhoan);
        await _ghiHop(_tenHopHeThongTKTT24, heThongTaiKhoanTT24);
        await _ghiHop(_tenHopHeThongTKTT133, heThongTaiKhoanTT133);
        await _ghiHop(_tenHopThongBaoSV, thongBaoSV);
        await _ghiHop(_tenHopThongBaoGV, thongBaoGV);
    }
  }

  // Thêm 1 thông báo mới vào danh sách của SV hoặc GV (mới nhất lên đầu).
  // [luuNgay]=false dùng khi gọi hàng loạt lúc khởi tạo (seed dữ liệu), để
  // tự ghi Hive 1 lần ở ngoài thay vì ghi lặp lại nhiều lần liên tiếp.
  static void themThongBao({
    required bool choSinhVien,
    required String loai,
    required String tieuDe,
    required String noiDung,
    bool luuNgay = true,
    // Đích điều hướng khi người dùng ấn vào thông báo (VD: 'bai_tap',
    // 'bieu_mau', 'cam_nang', 'tien_do', 'nhat_ky_thuc_tap',
    // 'duyet_nhat_ky'). Để null với các thông báo chỉ mang tính thông tin
    // (VD: 'he_thong') - khi đó ấn vào chỉ đánh dấu đã đọc, không điều hướng.
    String? dich,
    String? fcmId,
    String? suKienId,
  }) {
    final danhSach = choSinhVien ? thongBaoSV : thongBaoGV;
    if (suKienId != null && danhSach.any((e) => e['id'] == suKienId)) {
      return;
    }
    final banGhi = {
      'id': suKienId ?? taoIdDuyNhat('tb'),
      'loai': loai,
      'tieuDe': tieuDe,
      'noiDung': noiDung,
      'thoiGian': DateTime.now().toIso8601String(),
      'daDoc': false,
      if (dich != null) 'dich': dich,
      if (fcmId != null) 'fcmId': fcmId,
    };
    danhSach.insert(0, banGhi);
    // Event IDs are stable for deduplication, but do not contain a timestamp.
    // Order notifications by their own time instead of parsing the ID.
    danhSach.sort((a, b) {
      final ngayA = DateTime.tryParse(a['thoiGian']?.toString() ?? '');
      final ngayB = DateTime.tryParse(b['thoiGian']?.toString() ?? '');
      return (ngayB ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(ngayA ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
    if (luuNgay) {
      luuVaoBoNho(choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
    }
    if (choSinhVien) {
      TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
    } else {
      TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
    }
  }
}

Future<void> dangXuat(BuildContext context) async {
  DichVuThongBaoRealtime.dungLangNghe();
  DichVuThongBaoRealtime.dungLangNgheNoiDung();
  try {
    await Supabase.instance.client.auth.signOut();
  } catch (_) {
    // Vẫn cho phép thoát màn hình khi điện thoại đang ngoại tuyến.
  }
  if (!context.mounted) return;
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (context) => const TrangDangNhap()),
    (route) => false,
  );
}
