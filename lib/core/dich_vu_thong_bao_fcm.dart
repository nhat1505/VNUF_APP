import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../firebase_options.dart';
import 'app_state.dart';
import 'database_gia_lap.dart';
import 'dich_vu_thong_bao_thiet_bi.dart';

/// Thông báo chung trên Android. Không gửi dữ liệu cá nhân qua chủ đề FCM.
class DichVuThongBaoFcm {
  static String get _chuDeSinhVien =>
      laBanTest ? 'vnuf-test-bai-tap-moi' : 'bai-tap-moi';
  static String get _chuDeGiangVien =>
      laBanTest ? 'vnuf-test-giang-vien' : 'vnuf-giang-vien';
  static String get _chuDeHeThong =>
      laBanTest ? 'vnuf-test-he-thong' : 'vnuf-he-thong';
  static List<String> get _chuDeCu => laBanTest
      ? const ['bai-tap-moi', 'vnuf-giang-vien', 'vnuf-he-thong']
      : const [
          'vnuf-test-bai-tap-moi',
          'vnuf-test-giang-vien',
          'vnuf-test-he-thong',
        ];
  static bool _sanSang = false;
  static final ValueNotifier<String> trangThai =
      ValueNotifier('Chưa khởi tạo thông báo đẩy');
  static int _phien = 0;
  static bool? _choSinhVien;
  static final List<RemoteMessage> _choXuLy = [];

  static Future<void> khoiTao() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      trangThai.value = 'Thông báo đẩy hiện hỗ trợ Android';
      return;
    }
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
      _sanSang = true;
      trangThai.value = 'Đã khởi tạo Firebase';
      FirebaseMessaging.onMessage.listen((message) {
        final canHienThi = _nhanVaoHopThu(message);
        final notification = message.notification;
        if (canHienThi && notification != null) {
          unawaited(DichVuThongBaoThietBi.hienThi(
              notification.title ?? 'Bài tập mới',
              notification.body ?? 'Giảng viên vừa đăng bài tập mới.'));
        }
      });
      FirebaseMessaging.onMessageOpenedApp.listen(_nhanVaoHopThu);
      // Đợi dữ liệu cục bộ được nạp trước khi xử lý thông báo mở từ trạng thái tắt.
    } catch (e) {
      trangThai.value = 'Không khởi tạo được Firebase';
      debugPrint('Không khởi tạo được thông báo Firebase: $e');
    }
  }

  static bool _nhanVaoHopThu(RemoteMessage message) {
    final nguon = message.from;
    if (nguon != null &&
        _chuDeCu.any((chuDe) => nguon.endsWith('/topics/$chuDe'))) {
      return false;
    }
    if (_choSinhVien == null) {
      _choXuLy.add(message);
      return false;
    }
    final title =
        message.notification?.title ?? message.data['title']?.toString();
    final body = message.notification?.body ?? message.data['body']?.toString();
    if (title == null || body == null) return false;
    final destination = message.data['destination']?.toString();
    if (_choSinhVien == true && destination == 'duyet_nhat_ky') return false;
    if (_choSinhVien == false &&
        destination != 'duyet_nhat_ky' &&
        destination != 'he_thong') {
      return false;
    }
    if (destination == 'he_thong' && message.data['event_id'] != null) {
      final id = 'publisher_${message.data['event_id']}';
      final danhSach =
          _choSinhVien! ? DataBaseGiaLap.thongBaoSV : DataBaseGiaLap.thongBaoGV;
      if (danhSach.any((e) => e['id'] == id)) return false;
      danhSach.insert(0, {
        'id': id,
        'loai': 'he_thong',
        'tieuDe': title,
        'noiDung': body,
        'thoiGian': DateTime.now().toIso8601String(),
        'daDoc': false,
      });
      DataBaseGiaLap.luuVaoBoNho(
          _choSinhVien! ? 'thong_bao_sv' : 'thong_bao_gv');
      if (_choSinhVien!) {
        TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
      } else {
        TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
      }
      return true;
    }
    final id = message.messageId;
    final danhSach =
        _choSinhVien! ? DataBaseGiaLap.thongBaoSV : DataBaseGiaLap.thongBaoGV;
    if (id != null && danhSach.any((e) => e['fcmId'] == id)) return false;
    final eventId = message.data['event_id']?.toString();
    final eventType = message.data['event_type']?.toString() ?? 'INSERT';
    final eventVersion = message.data['event_version']?.toString() ?? '';
    final suKienId = eventId == null || destination == null
        ? null
        : 'content_${destination}_${eventType}_$eventId'
            '${eventType == 'UPDATE' && eventVersion.isNotEmpty ? '_$eventVersion' : ''}';
    if (suKienId != null && danhSach.any((e) => e['id'] == suKienId)) {
      return false;
    }
    DataBaseGiaLap.themThongBao(
      choSinhVien: _choSinhVien!,
      loai: message.data['loai'] == 'he_thong' ? 'he_thong' : 'noi_dung_moi',
      tieuDe: title,
      noiDung: body,
      dich: destination,
      fcmId: id,
      suKienId: suKienId,
    );
    return true;
  }

  static Future<void> _napThongBao(bool choSinhVien) async {
    _choSinhVien = choSinhVien;
    unawaited(_dongBoThongBaoNhaPhatHanh(choSinhVien));
    final pending = List<RemoteMessage>.of(_choXuLy);
    _choXuLy.clear();
    for (final message in pending) {
      _nhanVaoHopThu(message);
    }
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null && _choSinhVien == choSinhVien) {
      _nhanVaoHopThu(initial);
    }
  }

  static Future<void> _dongBoThongBaoNhaPhatHanh(bool choSinhVien) async {
    try {
      final rows = await Supabase.instance.client
          .from('thong_bao_nha_phat_hanh')
          .select('id,tieu_de,noi_dung,created_at')
          .order('created_at', ascending: false)
          .limit(50)
          .timeout(const Duration(seconds: 10));
      if (_choSinhVien != choSinhVien) return;
      final danhSach =
          choSinhVien ? DataBaseGiaLap.thongBaoSV : DataBaseGiaLap.thongBaoGV;
      var thayDoi = false;
      for (final row in rows.reversed) {
        final id = 'publisher_${row['id']}';
        if (danhSach.any((e) => e['id'] == id)) continue;
        danhSach.insert(0, {
          'id': id,
          'loai': 'he_thong',
          'tieuDe': row['tieu_de'],
          'noiDung': row['noi_dung'],
          'thoiGian': row['created_at'],
          'daDoc': false,
        });
        thayDoi = true;
      }
      if (thayDoi) {
        await DataBaseGiaLap.luuVaoBoNho(
            choSinhVien ? 'thong_bao_sv' : 'thong_bao_gv');
        // Thông báo trong ứng dụng sẽ được vẽ lại.
        if (choSinhVien) {
          TrangThaiUngDung.thongBaoSVPhienBanNotifier.value++;
        } else {
          TrangThaiUngDung.thongBaoGVPhienBanNotifier.value++;
        }
      }
    } catch (e) {
      debugPrint('Không tải được thông báo nhà phát hành: $e');
    }
  }

  static Future<void> _dangKyHeThong() async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic(_chuDeHeThong);
    } catch (e) {
      debugPrint('Không đăng ký được thông báo hệ thống: $e');
    }
  }

  static Future<void> batChoSinhVien() =>
      _batVaiTro(_chuDeSinhVien, _chuDeGiangVien);

  static Future<void> batChoGiangVien() =>
      _batVaiTro(_chuDeGiangVien, _chuDeSinhVien);

  static Future<void> _batVaiTro(String chuDe, String chuDeKhac) async {
    if (!_sanSang) return;
    final phien = ++_phien;
    trangThai.value = 'Đang đăng ký thông báo đẩy';
    try {
      await _napThongBao(chuDe == _chuDeSinhVien);
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (phien != _phien ||
          (settings.authorizationStatus != AuthorizationStatus.authorized &&
              settings.authorizationStatus !=
                  AuthorizationStatus.provisional)) {
        if (phien == _phien) trangThai.value = 'Chưa được cấp quyền thông báo';
        return;
      }
      await FirebaseMessaging.instance.unsubscribeFromTopic(chuDeKhac);
      for (final chuDeCu in _chuDeCu) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(chuDeCu);
      }
      await _dangKyHeThong();
      await FirebaseMessaging.instance.subscribeToTopic(chuDe);
      if (phien != _phien) {
        await FirebaseMessaging.instance.unsubscribeFromTopic(chuDe);
      } else {
        trangThai.value = chuDe == _chuDeSinhVien
            ? 'Đã đăng ký thông báo sinh viên'
            : 'Đã đăng ký thông báo giảng viên';
      }
    } catch (e) {
      if (phien == _phien) trangThai.value = 'Chưa đăng ký được thông báo đẩy';
      debugPrint('Không đăng ký được thông báo Firebase: $e');
    }
  }

  static Future<void> tatVaiTro() async {
    ++_phien;
    trangThai.value = 'Chưa đăng nhập';
    _choSinhVien = null;
    _choXuLy.clear();
    if (!_sanSang) return;
    try {
      await Future.wait([
        FirebaseMessaging.instance.unsubscribeFromTopic(_chuDeSinhVien),
        FirebaseMessaging.instance.unsubscribeFromTopic(_chuDeGiangVien),
        FirebaseMessaging.instance.unsubscribeFromTopic(_chuDeHeThong),
        ..._chuDeCu.map(FirebaseMessaging.instance.unsubscribeFromTopic),
      ]);
    } catch (e) {
      debugPrint('Không hủy đăng ký được thông báo Firebase: $e');
    }
  }
}
