import 'package:flutter_test/flutter_test.dart';
import 'package:vnuf_app_clean/core/database_gia_lap.dart';

void main() {
  test('cùng sự kiện Realtime và FCM chỉ tạo một thông báo', () async {
    final previous = DataBaseGiaLap.thongBaoSV;
    DataBaseGiaLap.thongBaoSV = [];
    try {
      DataBaseGiaLap.themThongBao(
        choSinhVien: true,
        loai: 'noi_dung_moi',
        tieuDe: 'Bài tập mới',
        noiDung: 'Nội dung thử',
        suKienId: 'content_bai_tap_INSERT_bt_1',
        luuNgay: false,
      );
      DataBaseGiaLap.themThongBao(
        choSinhVien: true,
        loai: 'noi_dung_moi',
        tieuDe: 'Bài tập mới',
        noiDung: 'Nội dung thử',
        suKienId: 'content_bai_tap_INSERT_bt_1',
        luuNgay: false,
      );
      expect(DataBaseGiaLap.thongBaoSV, hasLength(1));
      expect(DataBaseGiaLap.thongBaoSV.single['id'],
          'content_bai_tap_INSERT_bt_1');
    } finally {
      DataBaseGiaLap.thongBaoSV = previous;
    }
  });
}
