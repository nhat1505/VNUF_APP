import 'package:flutter/material.dart';

import '../core/moi_truong.dart';

/// Nội dung này cũng là nguồn để xuất bản chính sách trên web trước khi lên store.
class ChinhSachBaoMat extends StatelessWidget {
  const ChinhSachBaoMat({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget muc(String title, String content) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SelectableText(content),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Quyền riêng tư VNUF')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Cập nhật: 31/12/2026 · Phiên bản $phienBanTest',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            muc(
              'Dữ liệu chúng tôi xử lý',
              'Tài khoản/MSV, vai trò, tên hiển thị, email khôi phục, số điện thoại nếu bạn cung cấp, bài tập, nhật ký thực tập và trạng thái duyệt được dùng để đăng nhập và phục vụ học tập. Ứng dụng cũng ghi nhận mã thiết bị nhận thông báo, số lượt mở ứng dụng và báo lỗi do bạn gửi. Quản trị viên có quyền xem thống kê và báo lỗi gắn với tài khoản. Giảng viên có thể xem nhật ký được giao để duyệt.',
            ),
            muc(
              'Nơi lưu dữ liệu',
              'Dữ liệu tài khoản và học tập được đồng bộ với máy chủ VNUF ${laBanTest ? 'thử nghiệm' : 'chính thức'} trên Supabase. Lịch sử trò chuyện, ảnh chat và một số dữ liệu dùng ngoại tuyến được lưu trên thiết bị. Dữ liệu ngoại tuyến có thể đồng bộ khi mạng trở lại.',
            ),
            muc(
              'Trợ lý AI tùy chọn',
              'Chỉ khi bạn cho phép và gửi câu hỏi, nội dung chat, bài tập đính kèm và ảnh bạn chọn mới được chuyển qua máy chủ VNUF tới dịch vụ AI của Google để tạo câu trả lời. Ứng dụng có thể gửi tối đa 20 tin gần đây để AI hiểu ngữ cảnh. Không gửi mật khẩu, mã khôi phục, thông tin cá nhân nhạy cảm hoặc tài liệu mật. Với gói AI miễn phí, Google có thể dùng nội dung gửi và câu trả lời để cải thiện dịch vụ và người đánh giá có thể xem chúng. Bạn có thể tắt quyền này bất kỳ lúc nào trong Cài đặt; tắt quyền không tự xóa dữ liệu đã gửi trước đó.',
            ),
            muc(
              'Lưu giữ và xóa',
              'Lịch sử chat trên máy được dọn khi mở chat sau 7 ngày; bạn cũng có thể xóa ngay trong Cài đặt. Bạn có thể xem, sửa hồ sơ và gửi yêu cầu xóa tài khoản tại Cài đặt → Quản lý dữ liệu. Tài khoản và dữ liệu được giữ 30 ngày để bạn có thể đăng nhập lại và chọn kích hoạt. Sau hạn này, hệ thống xử lý xóa trong lượt chạy định kỳ tiếp theo; quản trị viên cũng có thể xử lý yêu cầu đã đến hạn. Dữ liệu bắt buộc phải giữ theo quy định của nhà trường hoặc pháp luật sẽ được thông báo riêng.',
            ),
            muc(
              'Quyền của bạn',
              'Bạn có thể tắt Trợ lý AI, xóa lịch sử chat trên máy, sửa hồ sơ, yêu cầu xóa tài khoản và liên hệ để hỏi về dữ liệu của mình. Gửi yêu cầu tới $emailHoTroTest nếu bạn không vào được ứng dụng.',
            ),
          ],
        ),
      ),
    );
  }
}
