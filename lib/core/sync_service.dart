import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'database_gia_lap.dart';
import 'tien_ich_bao_mat.dart';
import 'package:flutter/foundation.dart';

class SyncService {
  // Trích xuất mốc thời gian (mili-giây) được nhúng sẵn trong id dạng
  // "tienTo_thoiGianTao_soNgauNhien" (xem hàm taoIdDuyNhat). Dùng để sắp xếp
  // danh sách một cách NHẤT QUÁN, không phụ thuộc việc đã đồng bộ mạng hay chưa.
  static int _thoiGianTuId(dynamic id) {
    if (id == null) return 0;
    final phan = id.toString().split('_');
    if (phan.length >= 2) {
      return int.tryParse(phan[1]) ?? 0;
    }
    return 0;
  }

  static void sapXepMoiNhatLenDau(List<Map<String, dynamic>> ds) {
    ds.sort((a, b) => _thoiGianTuId(b['id']).compareTo(_thoiGianTuId(a['id'])));
  }

  static void sapXepCuNhatLenDau(List<Map<String, dynamic>> ds) {
    ds.sort((a, b) => _thoiGianTuId(a['id']).compareTo(_thoiGianTuId(b['id'])));
  }

  // Hộp Hive lưu hàng đợi đồng bộ — mỗi sự kiện là MỘT entry (khoá =
  // id_su_kien). Trước đây cả hàng đợi được encode/decode thành 1 chuỗi
  // JSON và ghi lại toàn bộ mỗi khi có 1 hành động mới — với hàng trăm sự
  // kiện tồn đọng lúc offline, việc này rất chậm. Giờ chỉ thêm/xoá đúng 1
  // entry mỗi lần, không đụng tới các sự kiện còn lại.
  static const String _tenHopHangDoi = 'hop_hang_doi_dong_bo';
  static const String _queueKey = 'pending_sync_queue';
  static StreamSubscription<List<ConnectivityResult>>? _sub;
  static bool _dangDongBo = false;
  static Future<void> _khoaHangDoi = Future.value();

  static Future<void> moHopHangDoi() async {
    await Hive.openBox(_tenHopHangDoi);
    await _diChuyenHangDoiTuSharedPreferencesNeuCan();
  }

  // Di chuyển hàng đợi cũ (nếu còn) từ SharedPreferences sang Hive — chỉ
  // chạy một lần duy nhất cho mỗi máy, không làm mất các sự kiện đang chờ
  // đồng bộ khi người dùng cập nhật app.
  static Future<void> _diChuyenHangDoiTuSharedPreferencesNeuCan() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('da_di_chuyen_hang_doi_sang_hive') == true) return;

    final String? queueJsonCu = prefs.getString(_queueKey);
    if (queueJsonCu != null && queueJsonCu.isNotEmpty) {
      try {
        final List<dynamic> queueCu = json.decode(queueJsonCu);
        final box = Hive.box(_tenHopHangDoi);
        if (box.isEmpty) {
          for (final item in queueCu) {
            final id = item['id_su_kien']?.toString();
            if (id != null) await box.put(id, item);
          }
        }
      } catch (e) {
        debugPrint('Lỗi di chuyển hàng đợi đồng bộ cũ sang Hive: $e');
      }
    }
    await prefs.setBool('da_di_chuyen_hang_doi_sang_hive', true);
    await prefs.remove(_queueKey);
  }

  static Future<T> _chayTuanTu<T>(Future<T> Function() congViec) {
    final ketQua = _khoaHangDoi.then((_) => congViec());
    _khoaHangDoi = ketQua.then((_) {}, onError: (_) {});
    return ketQua;
  }

  static void khoiDongLangNgheMang() {
    _sub?.cancel();
    _sub = Connectivity().onConnectivityChanged.listen((results) async {
      final coGiaoDien = results.any((r) => r != ConnectivityResult.none);
      if (!coGiaoDien) return;
      // Có giao diện mạng theo connectivity_plus KHÔNG có nghĩa là mạng đó
      // dùng được thật (xem coMangThucSu) - kiểm tra thêm 1 lớp trước khi
      // chạy đồng bộ, tránh chạy vô ích/kẹt hàng đợi khi wifi/4G "chết".
      if (!await coMangThucSu()) return;
      if (_dangDongBo) return;
      _dangDongBo = true;
      try {
        await dongBoLenMay();
        await keoDuLieuVeMay();
      } finally {
        _dangDongBo = false;
      }
    });
  }

  static void dungLangNgheMang() {
    _sub?.cancel();
    _sub = null;
  }

  static Future<void> themVaoHangDoi(
      String action, Map<String, dynamic> data) async {
    await _chayTuanTu(() async {
      final box = Hive.box(_tenHopHangDoi);
      final newItem = {
        'id_su_kien': taoIdDuyNhat('sk'),
        'action': action,
        'data': data,
        'thoi_gian_tao': DateTime.now().toIso8601String(),
      };
      await box.put(newItem['id_su_kien'], newItem);
    });
    dongBoLenMay();
  }

  static Future<void> dongBoLenMay() async {
    await _chayTuanTu(() async {
      try {
        if (Supabase.instance.client.auth.currentSession == null) return;
        final coMang = await coMangThucSu();
        if (!coMang) return;

        final box = Hive.box(_tenHopHangDoi);
        if (box.isEmpty) return;

        List<dynamic> dsThanhCong = [];
        final client = Supabase.instance.client;
        final userId = client.auth.currentUser?.id;
        if (userId == null) return;
        final profile = await client
            .from('app_profiles')
            .select('role')
            .eq('id', userId)
            .maybeSingle()
            .timeout(const Duration(seconds: 8));
        final laNhanVien =
            profile?['role'] == 'teacher' || profile?['role'] == 'owner';

        for (final key in box.keys.toList()) {
          final item = Map<String, dynamic>.from(box.get(key) as Map);
          try {
            final action = item['action'];
            final data = item['data'];
            if (action == 'INSERT_BAI_TAP' &&
                data is Map &&
                data['id']?.toString().startsWith('bt_mau_') == true) {
              dsThanhCong.add(key);
              continue;
            }
            if (!laNhanVien &&
                const {
                  'INSERT_BAI_TAP', 'DELETE_BAI_TAP',
                  'INSERT_BIEU_MAU', 'DELETE_BIEU_MAU',
                  'INSERT_CAM_NANG', 'DELETE_CAM_NANG',
                  'INSERT_TIEN_DO', 'DELETE_TIEN_DO',
                  'UPDATE_HTTK', 'UPDATE_TRANG_THAI',
                }.contains(action)) {
              // Giữ trong hàng đợi tới khi tài khoản giảng viên đăng nhập.
              continue;
            }
            // Mỗi item chỉ chờ tối đa 8 giây - phòng trường hợp mạng vừa
            // "chết" ngay sau khi qua được bước kiểm tra coMangThucSu() ở
            // trên (mạng chập chờn), để không kẹt cả hàng đợi vì 1 item.
            const gioiHanCho = Duration(seconds: 8);

            if (action == 'INSERT_NHAT_KY') {
              await client
                  .from('nhat_ky_thuc_tap')
                  .upsert(data)
                  .timeout(gioiHanCho);
            } else if (action == 'UPDATE_TRANG_THAI') {
              await client
                  .from('nhat_ky_thuc_tap')
                  .update({'trangThai': data['trangThai']}).match(
                      {'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'DELETE_NHAT_KY') {
              await client
                  .from('nhat_ky_thuc_tap')
                  .delete()
                  .match({'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'INSERT_BAI_TAP') {
              await client
                  .from('ngan_hang_bai_tap')
                  .upsert(data)
                  .timeout(gioiHanCho);
            } else if (action == 'DELETE_BAI_TAP') {
              await client
                  .from('ngan_hang_bai_tap')
                  .delete()
                  .match({'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'INSERT_BIEU_MAU') {
              await client
                  .from('bieu_mau_chung_tu')
                  .upsert(data)
                  .timeout(gioiHanCho);
            } else if (action == 'DELETE_BIEU_MAU') {
              await client
                  .from('bieu_mau_chung_tu')
                  .delete()
                  .match({'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'INSERT_CAM_NANG') {
              await client
                  .from('cam_nang_thuc_tap')
                  .upsert(data)
                  .timeout(gioiHanCho);
            } else if (action == 'DELETE_CAM_NANG') {
              await client
                  .from('cam_nang_thuc_tap')
                  .delete()
                  .match({'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'INSERT_TIEN_DO') {
              await client
                  .from('tien_do_thuc_tap')
                  .upsert(data)
                  .timeout(gioiHanCho);
            } else if (action == 'DELETE_TIEN_DO') {
              await client
                  .from('tien_do_thuc_tap')
                  .delete()
                  .match({'id': data['id']}).timeout(gioiHanCho);
            } else if (action == 'UPDATE_HTTK') {
              // Mỗi thông tư (99/24/133) lưu ở 1 dòng riêng ('httk_99',
              // 'httk_24', 'httk_133') — KHÔNG dùng chung 1 id 'httk_chinh'
              // như trước đây, vì như vậy hệ thống nạp sau sẽ ghi đè mất hệ
              // thống nạp trước trên Supabase.
              final thongTu = data['thongTu']?.toString() ?? '99';
              await client.from('he_thong_tai_khoan').upsert({
                'id': 'httk_$thongTu',
                'duLieuJson': data['duLieuJson']
              }).timeout(gioiHanCho);
            }
            dsThanhCong.add(key);
          } catch (e) {
            debugPrint('Lỗi đẩy item lên Supabase: $e');
          }
        }

        for (final key in dsThanhCong) {
          await box.delete(key);
        }
      } catch (e) {
        debugPrint('Lỗi tiến trình đồng bộ: $e');
      }
    });
  }

  static Future<List<Map<String, dynamic>>> _gopVoiHangDoi(
    List<Map<String, dynamic>> dsTuMay,
    List<Map<String, dynamic>> dsCucBoHienTai, {
    bool moiNhatLenDau = true,
    bool giuBaiTapMau = false,
  }) async {
    final box = Hive.box(_tenHopHangDoi);
    final List<Map<String, dynamic>> queue =
        box.values.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    final Map<String, Map<String, dynamic>> gopTheoId = {};
    for (final item in dsTuMay) {
      final id = item['id']?.toString();
      if (id != null) gopTheoId[id] = item;
    }
    if (giuBaiTapMau) {
      for (final item in dsCucBoHienTai) {
        final id = item['id']?.toString();
        if (id?.startsWith('bt_mau_') == true) {
          gopTheoId.putIfAbsent(id!, () => item);
        }
      }
    }

    for (final suKien in queue) {
      final data = suKien['data'];
      final action = (suKien['action'] ?? '').toString();
      if (data is! Map || data['id'] == null) continue;
      final id = data['id'].toString();

      if (action.startsWith('DELETE_')) {
        gopTheoId.remove(id);
      } else if (action.startsWith('INSERT_') || action.startsWith('UPDATE_')) {
        Map<String, dynamic>? banCucBo;
        for (final item in dsCucBoHienTai) {
          if (item['id']?.toString() == id) {
            banCucBo = item;
            break;
          }
        }
        if (banCucBo != null) gopTheoId[id] = banCucBo;
      }
    }
    final ketQua = gopTheoId.values.toList();
    // QUAN TRỌNG: luôn sắp xếp tường minh theo thời gian tạo (trích từ id),
    // KHÔNG dựa vào thứ tự chèn của Map hay thứ tự trả về từ server, để danh
    // sách hiển thị nhất quán dù đã đồng bộ mạng hay chưa.
    if (moiNhatLenDau) {
      sapXepMoiNhatLenDau(ketQua);
    } else {
      sapXepCuNhatLenDau(ketQua);
    }
    return ketQua;
  }

  static Future<void> keoDuLieuVeMay() async {
    try {
      if (Supabase.instance.client.auth.currentSession == null) return;
      final coMang = await coMangThucSu();
      if (!coMang) return;

      final client = Supabase.instance.client;
      // Mỗi truy vấn chờ tối đa 10 giây - phòng trường hợp mạng "chết" ngay
      // sau khi qua được coMangThucSu() (mạng chập chờn) - nếu không có
      // timeout này, dù đã kiểm tra mạng ở trên, app vẫn có thể bị treo
      // trắng ở đúng bước gọi Supabase bên dưới (đây là bước main() đang
      // await TRƯỚC KHI chạy runApp()).
      const gioiHanCho = Duration(seconds: 10);

      final resNhatKy = await client
          .from('nhat_ky_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.nhatKyChung = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resNhatKy),
          DataBaseGiaLap.nhatKyChung);

      // Ngân hàng bài tập: hiển thị CŨ NHẤT lên đầu (Bài 1 ở trên cùng).
      final resBaiTap = await client
          .from('ngan_hang_bai_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true)
          .timeout(gioiHanCho);
      DataBaseGiaLap.nganHangBaiTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBaiTap),
          DataBaseGiaLap.nganHangBaiTap,
          moiNhatLenDau: false,
          giuBaiTapMau: true);

      final resBieuMau = await client
          .from('bieu_mau_chung_tu')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.bieuMauChungTu = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBieuMau),
          DataBaseGiaLap.bieuMauChungTu);

      final resCamNang = await client
          .from('cam_nang_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.camNangThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resCamNang),
          DataBaseGiaLap.camNangThucTap);

      final resTienDo = await client
          .from('tien_do_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true)
          .timeout(gioiHanCho);
      DataBaseGiaLap.tienDoThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resTienDo),
          DataBaseGiaLap.tienDoThucTap,
          moiNhatLenDau: false);

      try {
        // Đọc cả 3 dòng (httk_99, httk_24, httk_133) trong 1 lượt, mỗi dòng
        // gán về đúng danh sách tương ứng theo thông tư.
        final resHTTK = await client
            .from('he_thong_tai_khoan')
            .select('*')
            .inFilter(
                'id', ['httk_99', 'httk_24', 'httk_133']).timeout(gioiHanCho);
        for (final row in List<Map<String, dynamic>>.from(resHTTK)) {
          if (row['duLieuJson'] == null) continue;
          final ds = List<Map<String, dynamic>>.from(row['duLieuJson']);
          switch (row['id']) {
            case 'httk_99':
              DataBaseGiaLap.heThongTaiKhoan = ds;
              break;
            case 'httk_24':
              DataBaseGiaLap.heThongTaiKhoanTT24 = ds;
              break;
            case 'httk_133':
              DataBaseGiaLap.heThongTaiKhoanTT133 = ds;
              break;
          }
        }
      } catch (e) {
        debugPrint('Bảng HTTK lỗi.');
      }

      await DataBaseGiaLap.luuVaoBoNho();
    } catch (e) {
      debugPrint('Lỗi kéo dữ liệu tổng: $e');
    }
  }
}

// ==========================================
// TRẠM DỮ LIỆU DÙNG CHUNG (LƯU TRỮ OFFLINE)
// ==========================================
