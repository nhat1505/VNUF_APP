import 'package:flutter_test/flutter_test.dart';
import 'package:vnuf_app_clean/widgets/hieu_ung_trang_chu.dart';

void main() {
  test('Quốc khánh bắt đầu trước 5 ngày và kết thúc sau ngày lễ', () {
    expect(leTrangTriHomNay(DateTime(2027, 8, 27)), LeTrangTri.khong);
    expect(leTrangTriHomNay(DateTime(2027, 8, 28)), LeTrangTri.quocKhanh);
    expect(leTrangTriHomNay(DateTime(2027, 9, 2, 23, 59)), LeTrangTri.quocKhanh);
    expect(leTrangTriHomNay(DateTime(2027, 9, 3)), LeTrangTri.khong);
  });

  test('Giáng sinh và Tết Dương lịch qua ranh giới năm', () {
    expect(leTrangTriHomNay(DateTime(2027, 12, 20)), LeTrangTri.giangSinh);
    expect(leTrangTriHomNay(DateTime(2027, 12, 25, 23, 59)), LeTrangTri.giangSinh);
    expect(leTrangTriHomNay(DateTime(2027, 12, 26)), LeTrangTri.khong);
    expect(leTrangTriHomNay(DateTime(2027, 12, 27)), LeTrangTri.ngayLe);
    expect(leTrangTriHomNay(DateTime(2028, 1, 2)), LeTrangTri.khong);
  });

  test('Tết và Trung thu dùng cùng lịch với trang trí', () {
    expect(leTrangTriHomNay(DateTime(2027, 2, 1)), LeTrangTri.tet);
    expect(chonKieuHieuUng(DateTime(2027, 2, 6, 23, 59), null), KieuHieuUng.hoaMai);
    expect(leTrangTriHomNay(DateTime(2027, 2, 7)), LeTrangTri.khong);
    expect(leTrangTriHomNay(DateTime(2027, 9, 10)), LeTrangTri.trungThu);
    expect(leTrangTriHomNay(DateTime(2027, 9, 16)), LeTrangTri.khong);
  });
}
