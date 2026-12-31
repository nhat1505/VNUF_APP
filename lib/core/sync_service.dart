import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'database_gia_lap.dart';
import 'app_state.dart';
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
  static Future<void>? _keoDangChay;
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

  static bool _giaTriGiong(Object? a, Object? b) {
    if (a == b) return true;
    if (a == null || b == null) return false;
    final first = DateTime.tryParse(a.toString());
    final second = DateTime.tryParse(b.toString());
    if (first != null && second != null) {
      return first.isAtSameMomentAs(second);
    }
    return a.toString() == b.toString();
  }

  static Future<void> _chenMotLan(SupabaseClient client, String bang,
      Map<String, dynamic> data, Duration gioiHanCho) async {
    try {
      await client.from(bang).insert(data).timeout(gioiHanCho);
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
      final existing = await client
          .from(bang)
          .select('*')
          .eq('id', data['id'])
          .maybeSingle()
          .timeout(gioiHanCho);
      if (existing == null ||
          data.entries.any(
              (entry) => !_giaTriGiong(existing[entry.key], entry.value))) {
        rethrow;
      }
    }
  }

  static Future<bool> _xoaNeuChuaDoi(SupabaseClient client, String bang,
      Map<String, dynamic> data, Duration gioiHanCho) async {
    final existing = await client
        .from(bang)
        .select('*')
        .eq('id', data['id'])
        .maybeSingle()
        .timeout(gioiHanCho);
    if (existing == null) return true;
    final revision = data['updated_at']?.toString();
    if (revision != null && !_giaTriGiong(existing['updated_at'], revision)) {
      return false;
    }
    if (revision == null &&
        data.entries.any((entry) =>
            entry.key != 'updated_at' &&
            !_giaTriGiong(existing[entry.key], entry.value))) {
      return false;
    }
    final currentRevision = existing['updated_at']?.toString();
    if (currentRevision == null) return false;
    final deleted = await client
        .from(bang)
        .delete()
        .eq('id', data['id'])
        .eq('updated_at', currentRevision)
        .select('id')
        .maybeSingle()
        .timeout(gioiHanCho);
    return deleted != null;
  }

  static void _baoXungDotXoa(String ten, Object? suKienId) {
    DataBaseGiaLap.themThongBao(
      choSinhVien: false,
      loai: 'he_thong',
      tieuDe: '$ten đã thay đổi ở thiết bị khác',
      noiDung: 'Nội dung chưa được xóa. Hãy tải lại và kiểm tra.',
      suKienId: 'sync_conflict_$suKienId',
    );
  }

  // Bù thông báo khi FCM đến lúc app đóng nhưng người dùng không chạm vào tin.
  // Mốc là thời gian từ bản ghi máy chủ, không phụ thuộc đồng hồ thiết bị.
  static Map<String, DateTime> _buThongBaoSauDongBo(
    String role,
    String? accountId,
    Map<String, DateTime?> lanTruoc,
    List<Map<String, dynamic>> nhatKy,
    List<Map<String, dynamic>> baiTap,
    List<Map<String, dynamic>> bieuMau,
    List<Map<String, dynamic>> camNang,
    List<Map<String, dynamic>> tienDo,
  ) {
    final moiNhat = <String, DateTime>{};

    DateTime? phienBan(Map<String, dynamic> row) =>
        DateTime.tryParse(row['updated_at']?.toString() ?? '');

    void quanSat(String bang, Map<String, dynamic> row,
        void Function(DateTime, DateTime) thongBao) {
      final ngay = phienBan(row);
      if (ngay == null) return;
      final cu = lanTruoc[bang];
      final moi = moiNhat[bang] ??
          cu ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      if (ngay.isAfter(moi)) moiNhat[bang] = ngay;
      if (cu != null && ngay.isAfter(cu)) thongBao(ngay, cu);
    }

    if (role == 'student') {
      for (final muc in [
        (baiTap, 'bai_tap', 'Bài tập'),
        (bieuMau, 'bieu_mau', 'Biểu mẫu'),
        (camNang, 'cam_nang', 'Cẩm nang'),
        (tienDo, 'tien_do', 'Tiến độ'),
      ]) {
        for (final row in muc.$1) {
          quanSat(muc.$2, row, (ngay, cu) {
            final id = row['id']?.toString();
            if (id == null) return;
            final ngayTao =
                DateTime.tryParse(row['thoi_gian_tao']?.toString() ?? '');
            final laMoi = ngayTao != null && ngayTao.isAfter(cu);
            DataBaseGiaLap.themThongBao(
              choSinhVien: true,
              loai: 'noi_dung_moi',
              tieuDe: laMoi ? '${muc.$3} mới' : '${muc.$3} được cập nhật',
              noiDung: 'Giảng viên vừa cập nhật nội dung. Mở VNUF để xem.',
              dich: muc.$2,
              suKienId: 'content_${muc.$2}_${laMoi ? 'INSERT' : 'UPDATE'}_$id'
                  '${laMoi ? '' : '_${row['updated_at']}'}',
            );
          });
        }
      }
      for (final row in nhatKy) {
        quanSat('nhat_ky', row, (_, cu) {
          if (row['maSV']?.toString() != accountId) return;
          final trangThai = row['trangThai']?.toString();
          if (trangThai != 'Đã duyệt' && trangThai != 'Yêu cầu sửa') return;
          final id = row['id']?.toString();
          if (id == null) return;
          DataBaseGiaLap.themThongBao(
            choSinhVien: true,
            loai: trangThai == 'Đã duyệt' ? 'duyet' : 'yeu_cau_sua',
            tieuDe: trangThai == 'Đã duyệt'
                ? 'Nhật ký đã được duyệt'
                : 'Yêu cầu chỉnh sửa nhật ký',
            noiDung: 'Giảng viên vừa cập nhật nhật ký của bạn.',
            dich: 'nhat_ky_thuc_tap',
            suKienId: 'journal_status_${id}_${trangThai}_${row['updated_at']}',
          );
        });
      }
    } else if (role == 'teacher') {
      for (final row in nhatKy) {
        quanSat('nhat_ky', row, (_, cu) {
          final id = row['id']?.toString();
          final ngayTao =
              DateTime.tryParse(row['thoi_gian_tao']?.toString() ?? '');
          if (id == null || ngayTao == null) return;
          final moiTao = ngayTao.isAfter(cu);
          if (!moiTao && row['trangThai'] != 'Chờ duyệt') return;
          DataBaseGiaLap.themThongBao(
            choSinhVien: false,
            loai: 'nop_moi',
            tieuDe: moiTao ? 'Nhật ký thực tập mới' : 'Nhật ký đã nộp lại',
            noiDung: moiTao
                ? 'Có nhật ký thực tập mới. Mở VNUF để xem.'
                : 'Sinh viên đã sửa và nộp lại nhật ký.',
            dich: 'duyet_nhat_ky',
            suKienId: moiTao
                ? 'content_duyet_nhat_ky_INSERT_$id'
                : 'journal_revision_${id}_${row['updated_at']}',
          );
        });
      }
    }

    return moiNhat;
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
    var canNapLaiSauXungDot = false;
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
            .select('role,status,account_id')
            .eq('id', userId)
            .maybeSingle()
            .timeout(const Duration(seconds: 8));
        if (profile?['status'] != 'active') return;
        final accountId = profile?['account_id']?.toString();
        final laNhanVien =
            profile?['role'] == 'teacher' || profile?['role'] == 'owner';

        for (final key in box.keys.toList()) {
          final item = Map<String, dynamic>.from(box.get(key) as Map);
          try {
            final action = item['action'];
            final data = item['data'];
            if ((action == 'INSERT_NHAT_KY' ||
                    action == 'UPDATE_NHAT_KY' ||
                    action == 'DELETE_NHAT_KY') &&
                (profile?['role'] != 'student' ||
                    data is! Map ||
                    data['maSV']?.toString() != accountId)) {
              // Giữ nhật ký offline cho đúng sinh viên đã tạo nó. Thiết bị
              // dùng chung có thể đã chuyển sang tài khoản khác.
              continue;
            }
            if (action == 'INSERT_BAI_TAP' &&
                data is Map &&
                data['id']?.toString().startsWith('bt_mau_') == true) {
              dsThanhCong.add(key);
              continue;
            }
            if (!laNhanVien &&
                const {
                  'INSERT_BAI_TAP',
                  'DELETE_BAI_TAP',
                  'INSERT_BIEU_MAU',
                  'DELETE_BIEU_MAU',
                  'INSERT_CAM_NANG',
                  'DELETE_CAM_NANG',
                  'INSERT_TIEN_DO',
                  'DELETE_TIEN_DO',
                  'UPDATE_HTTK',
                  'UPDATE_TRANG_THAI',
                }.contains(action)) {
              // Giữ trong hàng đợi tới khi tài khoản giảng viên đăng nhập.
              continue;
            }
            // Mỗi item chỉ chờ tối đa 8 giây - phòng trường hợp mạng vừa
            // "chết" ngay sau khi qua được bước kiểm tra coMangThucSu() ở
            // trên (mạng chập chờn), để không kẹt cả hàng đợi vì 1 item.
            const gioiHanCho = Duration(seconds: 8);

            if (action == 'INSERT_NHAT_KY') {
              await _chenMotLan(client, 'nhat_ky_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
            } else if (action == 'UPDATE_NHAT_KY') {
              final updated =
                  await client.rpc('vnuf_revise_student_journal', params: {
                'p_id': data['id'],
                'p_expected_updated_at': data['updated_at'],
                'p_ngay': data['ngay'],
                'p_noi_dung': data['noiDung'],
                'p_chung_tu': data['chungTu'],
              }).timeout(gioiHanCho);
              if (updated != true) {
                canNapLaiSauXungDot = true;
                DataBaseGiaLap.themThongBao(
                  choSinhVien: true,
                  loai: 'he_thong',
                  tieuDe: 'Nhật ký đã thay đổi ở thiết bị khác',
                  noiDung: 'Bản sửa chưa được nộp. Hãy tải lại và kiểm tra.',
                  dich: 'nhat_ky_thuc_tap',
                  suKienId: 'sync_conflict_${item['id_su_kien']}',
                );
              }
            } else if (action == 'UPDATE_TRANG_THAI') {
              final revision = data['updated_at']?.toString();
              final updated = revision == null
                  ? await client
                      .from('nhat_ky_thuc_tap')
                      .update({'trangThai': data['trangThai']})
                      .eq('id', data['id'])
                      .eq('trangThai', 'Chờ duyệt')
                      .select('id')
                      .maybeSingle()
                      .timeout(gioiHanCho)
                  : await client
                      .from('nhat_ky_thuc_tap')
                      .update({'trangThai': data['trangThai']})
                      .eq('id', data['id'])
                      .eq('updated_at', revision)
                      .select('id')
                      .maybeSingle()
                      .timeout(gioiHanCho);
              if (updated == null) {
                canNapLaiSauXungDot = true;
                DataBaseGiaLap.themThongBao(
                  choSinhVien: false,
                  loai: 'he_thong',
                  tieuDe: 'Nhật ký đã thay đổi ở thiết bị khác',
                  noiDung:
                      'Hãy mở lại nhật ký trước khi duyệt hoặc yêu cầu sửa.',
                  dich: 'duyet_nhat_ky',
                  suKienId: 'sync_conflict_${item['id_su_kien']}',
                );
              }
            } else if (action == 'DELETE_NHAT_KY') {
              final deleted = await _xoaNeuChuaDoi(client, 'nhat_ky_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
              if (!deleted) {
                canNapLaiSauXungDot = true;
                DataBaseGiaLap.themThongBao(
                  choSinhVien: true,
                  loai: 'he_thong',
                  tieuDe: 'Nhật ký đã thay đổi ở thiết bị khác',
                  noiDung: 'Nhật ký chưa được xóa. Hãy tải lại và kiểm tra.',
                  dich: 'nhat_ky_thuc_tap',
                  suKienId: 'sync_conflict_${item['id_su_kien']}',
                );
              }
            } else if (action == 'INSERT_BAI_TAP') {
              await _chenMotLan(client, 'ngan_hang_bai_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
            } else if (action == 'DELETE_BAI_TAP') {
              final deleted = await _xoaNeuChuaDoi(client, 'ngan_hang_bai_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
              if (!deleted) {
                canNapLaiSauXungDot = true;
                _baoXungDotXoa('Bài tập', item['id_su_kien']);
              }
            } else if (action == 'INSERT_BIEU_MAU') {
              await _chenMotLan(client, 'bieu_mau_chung_tu',
                  Map<String, dynamic>.from(data), gioiHanCho);
            } else if (action == 'DELETE_BIEU_MAU') {
              final deleted = await _xoaNeuChuaDoi(client, 'bieu_mau_chung_tu',
                  Map<String, dynamic>.from(data), gioiHanCho);
              if (!deleted) {
                canNapLaiSauXungDot = true;
                _baoXungDotXoa('Biểu mẫu', item['id_su_kien']);
              }
            } else if (action == 'INSERT_CAM_NANG') {
              await _chenMotLan(client, 'cam_nang_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
            } else if (action == 'DELETE_CAM_NANG') {
              final deleted = await _xoaNeuChuaDoi(client, 'cam_nang_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
              if (!deleted) {
                canNapLaiSauXungDot = true;
                _baoXungDotXoa('Cẩm nang', item['id_su_kien']);
              }
            } else if (action == 'INSERT_TIEN_DO') {
              await _chenMotLan(client, 'tien_do_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
            } else if (action == 'DELETE_TIEN_DO') {
              final deleted = await _xoaNeuChuaDoi(client, 'tien_do_thuc_tap',
                  Map<String, dynamic>.from(data), gioiHanCho);
              if (!deleted) {
                canNapLaiSauXungDot = true;
                _baoXungDotXoa('Tiến độ', item['id_su_kien']);
              }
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
            } else {
              // Phiên bản app mới có thể thêm action khác. Không xóa sự kiện
              // chưa xử lý khỏi hàng đợi.
              continue;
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
    if (canNapLaiSauXungDot) await keoDuLieuVeMay();
  }

  static Future<List<Map<String, dynamic>>> _gopVoiHangDoi(
    List<Map<String, dynamic>> dsTuMay,
    List<Map<String, dynamic>> dsCucBoHienTai, {
    required String? role,
    required String? accountId,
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
      final laNhatKy = action == 'INSERT_NHAT_KY' ||
          action == 'UPDATE_NHAT_KY' ||
          action == 'DELETE_NHAT_KY';
      if (laNhatKy) {
        if (role != 'student' || data['maSV']?.toString() != accountId) {
          continue;
        }
      } else if (role != 'teacher' && role != 'owner') {
        continue;
      }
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
    final dangChay = _keoDangChay;
    if (dangChay != null) return dangChay;
    final congViec = _thucHienKeoDuLieuVeMay();
    _keoDangChay = congViec;
    try {
      await congViec;
    } finally {
      if (identical(_keoDangChay, congViec)) _keoDangChay = null;
    }
  }

  static Future<void> _thucHienKeoDuLieuVeMay() async {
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
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;
      final profile = await client
          .from('app_profiles')
          .select('role,status,account_id')
          .eq('id', userId)
          .maybeSingle()
          .timeout(gioiHanCho);
      if (profile?['status'] != 'active') return;
      final role = profile?['role']?.toString();
      final accountId = profile?['account_id']?.toString();

      final resNhatKy = await client
          .from('nhat_ky_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.nhatKyChung = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resNhatKy),
          DataBaseGiaLap.nhatKyChung,
          role: role,
          accountId: accountId);

      // Ngân hàng bài tập: hiển thị CŨ NHẤT lên đầu (Bài 1 ở trên cùng).
      final resBaiTap = await client
          .from('ngan_hang_bai_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true)
          .timeout(gioiHanCho);
      DataBaseGiaLap.nganHangBaiTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBaiTap),
          DataBaseGiaLap.nganHangBaiTap,
          role: role,
          accountId: accountId,
          moiNhatLenDau: false,
          giuBaiTapMau: true);

      final resBieuMau = await client
          .from('bieu_mau_chung_tu')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.bieuMauChungTu = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resBieuMau),
          DataBaseGiaLap.bieuMauChungTu,
          role: role,
          accountId: accountId);

      final resCamNang = await client
          .from('cam_nang_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: false)
          .timeout(gioiHanCho);
      DataBaseGiaLap.camNangThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resCamNang),
          DataBaseGiaLap.camNangThucTap,
          role: role,
          accountId: accountId);

      final resTienDo = await client
          .from('tien_do_thuc_tap')
          .select('*')
          .order('thoi_gian_tao', ascending: true)
          .timeout(gioiHanCho);
      DataBaseGiaLap.tienDoThucTap = await _gopVoiHangDoi(
          List<Map<String, dynamic>>.from(resTienDo),
          DataBaseGiaLap.tienDoThucTap,
          role: role,
          accountId: accountId,
          moiNhatLenDau: false);

      // Hộp thư trong app có thể bù sự kiện dù người dùng không chạm FCM.
      // Lần đồng bộ đầu chỉ ghi mốc, tránh báo lại toàn bộ dữ liệu lịch sử.
      try {
        if (role == 'student' || role == 'teacher') {
          final prefs = await SharedPreferences.getInstance();
          const cacBang = [
            'nhat_ky',
            'bai_tap',
            'bieu_mau',
            'cam_nang',
            'tien_do',
          ];
          final lanTruoc = {
            for (final bang in cacBang)
              bang: DateTime.tryParse(
                  prefs.getString('last_inbox_sync_${userId}_$bang') ?? ''),
          };
          final moiNhat = _buThongBaoSauDongBo(
            role!,
            accountId,
            lanTruoc,
            List<Map<String, dynamic>>.from(resNhatKy),
            List<Map<String, dynamic>>.from(resBaiTap),
            List<Map<String, dynamic>>.from(resBieuMau),
            List<Map<String, dynamic>>.from(resCamNang),
            List<Map<String, dynamic>>.from(resTienDo),
          );
          for (final bang in cacBang) {
            final ngay = moiNhat[bang] ??
                lanTruoc[bang] ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
            await prefs.setString('last_inbox_sync_${userId}_$bang',
                ngay.toUtc().toIso8601String());
          }
        }
      } catch (e) {
        debugPrint('Không bù được hộp thư sau đồng bộ: $e');
      }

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
      TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
      TrangThaiUngDung.baiTapPhienBanNotifier.value++;
      TrangThaiUngDung.bieuMauPhienBanNotifier.value++;
      TrangThaiUngDung.camNangPhienBanNotifier.value++;
      TrangThaiUngDung.tienDoPhienBanNotifier.value++;
    } catch (e) {
      debugPrint('Lỗi kéo dữ liệu tổng: $e');
    }
  }
}

// ==========================================
// TRẠM DỮ LIỆU DÙNG CHUNG (LƯU TRỮ OFFLINE)
// ==========================================
