import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_state.dart';
import 'database_gia_lap.dart';
import 'sync_service.dart';
import 'dich_vu_thong_bao_thiet_bi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform, mapEquals;

class DichVuThongBaoRealtime {
  static RealtimeChannel? _kenh;

  static void _hienThiThongBao(String noiDung, Color mau) {
    final context = TrangThaiUngDung.khoaThongBaoToanCuc.currentContext;
    final mauHienThi = mau == const Color(0xFF0284C7)
        ? (context == null
            ? TrangThaiUngDung.accentColorNotifier.value
            : Theme.of(context).colorScheme.primary)
        : mau;
    TrangThaiUngDung.khoaThongBaoToanCuc.currentState?.showSnackBar(SnackBar(
      content: Text(noiDung),
      backgroundColor: mauHienThi,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
    ));
  }

  // Dành cho Giảng viên: báo ngay khi có sinh viên nộp nhật ký thực tập mới.
  static void batDauLangNgheGiangVien() {
    dungLangNghe();
    _kenh = Supabase.instance.client
        .channel('thong_bao_gv')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          callback: (payload) async {
            final banGhiMoi = Map<String, dynamic>.from(payload.newRecord);
            final id = banGhiMoi['id']?.toString();
            final daTonTai = DataBaseGiaLap.nhatKyChung
                .any((e) => e['id']?.toString() == id);
            if (!daTonTai) {
              DataBaseGiaLap.nhatKyChung.insert(0, banGhiMoi);
              SyncService.sapXepMoiNhatLenDau(DataBaseGiaLap.nhatKyChung);
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
            final tenSV = banGhiMoi['tenSV']?.toString() ?? 'Một sinh viên';
            DataBaseGiaLap.themThongBao(
                choSinhVien: false,
                loai: 'nop_moi',
                tieuDe: 'Nhật ký thực tập mới',
                noiDung: '$tenSV vừa nộp nhật ký thực tập mới',
                dich: 'duyet_nhat_ky',
                suKienId:
                    id == null ? null : 'content_duyet_nhat_ky_INSERT_$id');
            _hienThiThongBao('📥 $tenSV vừa nộp nhật ký thực tập mới',
                const Color(0xFF0284C7));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          callback: (payload) async {
            final banGhiMoi = Map<String, dynamic>.from(payload.newRecord);
            final id = banGhiMoi['id']?.toString();
            if (id == null) return;
            final idx = DataBaseGiaLap.nhatKyChung
                .indexWhere((e) => e['id']?.toString() == id);
            final trangThaiCu = idx < 0
                ? null
                : DataBaseGiaLap.nhatKyChung[idx]['trangThai']?.toString();
            if (idx >= 0) {
              DataBaseGiaLap.nhatKyChung[idx] = banGhiMoi;
            } else {
              DataBaseGiaLap.nhatKyChung.insert(0, banGhiMoi);
            }
            await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
            TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            if (banGhiMoi['trangThai'] == 'Chờ duyệt' &&
                trangThaiCu == 'Yêu cầu sửa') {
              DataBaseGiaLap.themThongBao(
                  choSinhVien: false,
                  loai: 'nop_moi',
                  tieuDe: 'Nhật ký đã nộp lại',
                  noiDung: 'Sinh viên đã sửa và nộp lại nhật ký.',
                  dich: 'duyet_nhat_ky',
                  suKienId:
                      'journal_revision_${id}_${banGhiMoi['updated_at']}');
              _hienThiThongBao(
                  '📥 Có nhật ký đã nộp lại', const Color(0xFF0284C7));
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          callback: (payload) async {
            // Với sự kiện DELETE, Postgres/Supabase chỉ đảm bảo trả về cột
            // khoá chính (id) trong oldRecord, không phải toàn bộ bản ghi.
            final banGhiCu = Map<String, dynamic>.from(payload.oldRecord);
            final id = banGhiCu['id']?.toString();
            if (id == null) return;
            final soLuongTruoc = DataBaseGiaLap.nhatKyChung.length;
            DataBaseGiaLap.nhatKyChung
                .removeWhere((e) => e['id']?.toString() == id);
            if (DataBaseGiaLap.nhatKyChung.length != soLuongTruoc) {
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
          },
        )
        .subscribe();
  }

  // Dành cho Sinh viên: báo ngay khi GV duyệt/yêu cầu sửa nhật ký CỦA MÌNH.
  static void batDauLangNgheSinhVien(String maSV) {
    dungLangNghe();
    _kenh = Supabase.instance.client
        .channel('thong_bao_sv_$maSV')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'nhat_ky_thuc_tap',
          filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq, column: 'maSV', value: maSV),
          callback: (payload) async {
            final banGhiMoi = Map<String, dynamic>.from(payload.newRecord);
            final id = banGhiMoi['id']?.toString();
            final idx = DataBaseGiaLap.nhatKyChung
                .indexWhere((e) => e['id']?.toString() == id);
            if (idx != -1) {
              DataBaseGiaLap.nhatKyChung[idx] = banGhiMoi;
              await DataBaseGiaLap.luuVaoBoNho('nhat_ky');
              TrangThaiUngDung.nhatKyPhienBanNotifier.value++;
            }
            final trangThai = banGhiMoi['trangThai']?.toString();
            if (trangThai != 'Đã duyệt' && trangThai != 'Yêu cầu sửa') {
              return;
            }
            final laDuyet = trangThai == 'Đã duyệt';
            final ngayNhatKy = banGhiMoi['ngay']?.toString();
            DataBaseGiaLap.themThongBao(
                choSinhVien: true,
                loai: laDuyet ? 'duyet' : 'yeu_cau_sua',
                tieuDe: laDuyet
                    ? 'Nhật ký đã được duyệt'
                    : 'Yêu cầu chỉnh sửa nhật ký',
                noiDung: laDuyet
                    ? 'Nhật ký ngày ${ngayNhatKy ?? ''} của bạn vừa được giảng viên duyệt.'
                    : 'Giảng viên yêu cầu bạn sửa lại nhật ký ngày ${ngayNhatKy ?? ''}.',
                dich: 'nhat_ky_thuc_tap',
                suKienId: id == null
                    ? null
                    : 'journal_status_${id}_${trangThai}_${banGhiMoi['updated_at'] ?? ''}');
            _hienThiThongBao(
                laDuyet
                    ? '✅ Nhật ký của bạn vừa được duyệt'
                    : '✏️ Giảng viên yêu cầu bạn sửa một nhật ký',
                laDuyet ? Colors.green : Colors.orange);
          },
        )
        .subscribe();
  }

  static void dungLangNghe() {
    if (_kenh != null) {
      Supabase.instance.client.removeChannel(_kenh!);
      _kenh = null;
    }
  }

  // ------------------------------------------------------------------
  // 4 danh mục nội dung do GV tạo, SV chỉ xem: bài tập, biểu mẫu, cẩm
  // nang, tiến độ. Không cần SnackBar ồn ào — chỉ âm thầm cập nhật danh
  // sách để màn hình SV luôn hiển thị đúng dữ liệu mới nhất.
  // ------------------------------------------------------------------
  static RealtimeChannel? _kenhNoiDung;

  static Future<void> _xuLyThem(
    Map<String, dynamic> banGhi,
    List<Map<String, dynamic>> danhSach,
    String chiMuc,
    ValueNotifier<int> phienBan, {
    bool moiNhatLenDau = true,
    String? tieuDeThongBao,
    String? noiDungThongBao,
    String? dichThongBao,
    bool thongBaoCucBo = true,
  }) async {
    final id = banGhi['id']?.toString();
    if (danhSach.any((e) => e['id']?.toString() == id)) return;
    if (moiNhatLenDau) {
      danhSach.insert(0, banGhi);
      SyncService.sapXepMoiNhatLenDau(danhSach);
    } else {
      danhSach.add(banGhi);
      SyncService.sapXepCuNhatLenDau(danhSach);
    }
    await DataBaseGiaLap.luuVaoBoNho(chiMuc);
    phienBan.value++;
    if (tieuDeThongBao != null) {
      if (thongBaoCucBo) {
        await DichVuThongBaoThietBi.hienThi(
            tieuDeThongBao, noiDungThongBao ?? '');
      }
      DataBaseGiaLap.themThongBao(
          choSinhVien: true,
          loai: 'noi_dung_moi',
          tieuDe: tieuDeThongBao,
          noiDung: noiDungThongBao ?? '',
          dich: dichThongBao,
          suKienId: id == null || dichThongBao == null
              ? null
              : 'content_${dichThongBao}_INSERT_$id');
    }
  }

  static Future<void> _xuLyXoa(
    Map<String, dynamic> banGhiCu,
    List<Map<String, dynamic>> danhSach,
    String chiMuc,
    ValueNotifier<int> phienBan,
  ) async {
    final id = banGhiCu['id']?.toString();
    if (id == null) return;
    final soLuongTruoc = danhSach.length;
    danhSach.removeWhere((e) => e['id']?.toString() == id);
    if (danhSach.length != soLuongTruoc) {
      await DataBaseGiaLap.luuVaoBoNho(chiMuc);
      phienBan.value++;
    }
  }

  static Future<void> _xuLyCapNhat(
    Map<String, dynamic> banGhi,
    List<Map<String, dynamic>> danhSach,
    String chiMuc,
    ValueNotifier<int> phienBan,
    String tieuDe,
    String dich,
  ) async {
    final id = banGhi['id']?.toString();
    if (id == null) return;
    final index = danhSach.indexWhere((e) => e['id']?.toString() == id);
    if (index >= 0) {
      if (mapEquals(danhSach[index], banGhi)) return;
      danhSach[index] = banGhi;
    } else {
      danhSach.insert(0, banGhi);
    }
    await DataBaseGiaLap.luuVaoBoNho(chiMuc);
    phienBan.value++;
    DataBaseGiaLap.themThongBao(
      choSinhVien: true,
      loai: 'noi_dung_moi',
      tieuDe: tieuDe,
      noiDung: 'Giảng viên vừa cập nhật nội dung. Mở ứng dụng để xem.',
      dich: dich,
      suKienId: 'content_${dich}_UPDATE_$id'
          '${banGhi['updated_at'] == null ? '' : '_${banGhi['updated_at']}'}',
    );
  }

  static void batDauLangNgheSinhVienNoiDung() {
    dungLangNgheNoiDung();
    var kenh = Supabase.instance.client.channel('thong_bao_sv_noi_dung');

    for (final muc in [
      (
        'ngan_hang_bai_tap',
        DataBaseGiaLap.nganHangBaiTap,
        'bai_tap',
        TrangThaiUngDung.baiTapPhienBanNotifier,
        'Bài tập được cập nhật'
      ),
      (
        'bieu_mau_chung_tu',
        DataBaseGiaLap.bieuMauChungTu,
        'bieu_mau',
        TrangThaiUngDung.bieuMauPhienBanNotifier,
        'Biểu mẫu được cập nhật'
      ),
      (
        'cam_nang_thuc_tap',
        DataBaseGiaLap.camNangThucTap,
        'cam_nang',
        TrangThaiUngDung.camNangPhienBanNotifier,
        'Cẩm nang được cập nhật'
      ),
      (
        'tien_do_thuc_tap',
        DataBaseGiaLap.tienDoThucTap,
        'tien_do',
        TrangThaiUngDung.tienDoPhienBanNotifier,
        'Tiến độ được cập nhật'
      ),
    ]) {
      kenh = kenh.onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: muc.$1,
        callback: (payload) => _xuLyCapNhat(
            Map<String, dynamic>.from(payload.newRecord),
            muc.$2,
            muc.$3,
            muc.$4,
            muc.$5,
            muc.$3),
      );
    }

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'ngan_hang_bai_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.nganHangBaiTap, 'bai_tap',
            TrangThaiUngDung.baiTapPhienBanNotifier,
            thongBaoCucBo:
                kIsWeb || defaultTargetPlatform != TargetPlatform.android,
            tieuDeThongBao: 'Bài tập mới',
            noiDungThongBao:
                'Giảng viên vừa thêm bài tập: ${banGhi['tieuDe'] ?? ''}',
            dichThongBao: 'bai_tap');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'ngan_hang_bai_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.nganHangBaiTap,
          'bai_tap',
          TrangThaiUngDung.baiTapPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'bieu_mau_chung_tu',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.bieuMauChungTu, 'bieu_mau',
            TrangThaiUngDung.bieuMauPhienBanNotifier,
            thongBaoCucBo:
                kIsWeb || defaultTargetPlatform != TargetPlatform.android,
            tieuDeThongBao: 'Biểu mẫu mới',
            noiDungThongBao:
                'Giảng viên vừa thêm biểu mẫu: ${banGhi['tenBieuMau'] ?? ''}',
            dichThongBao: 'bieu_mau');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'bieu_mau_chung_tu',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.bieuMauChungTu,
          'bieu_mau',
          TrangThaiUngDung.bieuMauPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'cam_nang_thuc_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.camNangThucTap, 'cam_nang',
            TrangThaiUngDung.camNangPhienBanNotifier,
            thongBaoCucBo:
                kIsWeb || defaultTargetPlatform != TargetPlatform.android,
            tieuDeThongBao: 'Cẩm nang mới',
            noiDungThongBao:
                'Giảng viên vừa thêm cẩm nang: ${banGhi['tieuDe'] ?? ''}',
            dichThongBao: 'cam_nang');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'cam_nang_thuc_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.camNangThucTap,
          'cam_nang',
          TrangThaiUngDung.camNangPhienBanNotifier),
    );

    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'tien_do_thuc_tap',
      callback: (payload) {
        final banGhi = Map<String, dynamic>.from(payload.newRecord);
        _xuLyThem(banGhi, DataBaseGiaLap.tienDoThucTap, 'tien_do',
            TrangThaiUngDung.tienDoPhienBanNotifier,
            thongBaoCucBo:
                kIsWeb || defaultTargetPlatform != TargetPlatform.android,
            moiNhatLenDau: false,
            tieuDeThongBao: 'Cập nhật tiến độ thực tập',
            noiDungThongBao:
                'Giảng viên vừa cập nhật tiến độ tuần: ${banGhi['tuan'] ?? ''}',
            dichThongBao: 'tien_do');
      },
    );
    kenh = kenh.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'tien_do_thuc_tap',
      callback: (payload) => _xuLyXoa(
          Map<String, dynamic>.from(payload.oldRecord),
          DataBaseGiaLap.tienDoThucTap,
          'tien_do',
          TrangThaiUngDung.tienDoPhienBanNotifier),
    );

    _kenhNoiDung = kenh..subscribe();
  }

  static void dungLangNgheNoiDung() {
    if (_kenhNoiDung != null) {
      Supabase.instance.client.removeChannel(_kenhNoiDung!);
      _kenhNoiDung = null;
    }
  }
}

// ==========================================
// BỘ MÁY ĐỒNG BỘ NGOẠI TUYẾN (OFFLINE-FIRST)
// ==========================================
