import 'package:flutter/material.dart';

import '../core/moi_truong.dart';
import 'chinh_sach_bao_mat.dart';

class DieuKhoanSuDung extends StatelessWidget {
  const DieuKhoanSuDung({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final articles = <({String title, String body})>[
      (
        title: 'Điều 1. Giới thiệu và chấp nhận điều khoản',
        body:
            'VNUF do Nguyễn Long Nhật phát triển trong khuôn khổ đề tài nghiên cứu khoa học sinh viên tại Trường Đại học Lâm nghiệp. Vui lòng đọc điều khoản này trước khi sử dụng ứng dụng. Việc sử dụng ứng dụng đồng nghĩa với việc bạn cần tuân thủ các quy định dưới đây.',
      ),
      (
        title: 'Điều 2. Tính chất của ứng dụng',
        body:
            'VNUF là bản nguyên mẫu phục vụ học tập và nghiên cứu, có thể còn lỗi, thay đổi tính năng hoặc ngừng hoạt động. Ứng dụng không phải hệ thống chính thức của Trường Đại học Lâm nghiệp.',
      ),
      (
        title: 'Điều 3. Tài khoản và vai trò',
        body:
            'Ứng dụng có vai trò sinh viên, giảng viên và quản trị viên. Bạn cần cung cấp thông tin đúng, bảo vệ mật khẩu và mã khôi phục, không sử dụng tài khoản của người khác hoặc chia sẻ tài khoản của mình.',
      ),
      (
        title: 'Điều 4. Chức năng và tài liệu kế toán',
        body:
            'Ứng dụng hỗ trợ tra cứu hệ thống tài khoản kế toán theo Thông tư 99/2025/TT-BTC về chế độ kế toán doanh nghiệp, Thông tư 24/2024/TT-BTC về chế độ kế toán hành chính, sự nghiệp và Thông tư 133/2016/TT-BTC về chế độ kế toán doanh nghiệp nhỏ và vừa. Các chức năng khác gồm tham khảo biểu mẫu, chứng từ; làm bài tập định khoản; ghi nhật ký, checklist thực tập; trao đổi giữa sinh viên và giảng viên; nhận thông báo và sử dụng Trợ lý AI. Bạn cần chọn đúng chế độ kế toán áp dụng cho đơn vị, kỳ kế toán và đối chiếu văn bản hiện hành. Một số chức năng cần kết nối mạng.',
      ),
      (
        title: 'Điều 5. Trợ lý AI',
        body:
            'Câu trả lời do AI tạo ra có thể sai hoặc lỗi thời; hãy kiểm tra với văn bản pháp luật, giáo trình hoặc giảng viên trước khi sử dụng. Khi bạn bật quyền AI và gửi câu hỏi, nội dung chat và ảnh bạn chọn được chuyển qua máy chủ VNUF tới dịch vụ AI của Google để xử lý. Không gửi mật khẩu, mã khôi phục, tài liệu mật của doanh nghiệp hoặc thông tin cá nhân của người khác khi chưa được phép.',
      ),
      (
        title: 'Điều 6. Hành vi bị cấm',
        body:
            'Không giả mạo bài làm, nhật ký hoặc xác nhận thực tập; truy cập trái phép; phá hoại hệ thống; hoặc đăng, gửi nội dung vi phạm pháp luật hay quyền của người khác.',
      ),
      (
        title: 'Điều 7. Nội dung của người dùng',
        body:
            'Bạn chịu trách nhiệm về bài làm, nhật ký và ảnh mình tải lên, đồng thời phải có quyền sử dụng và chia sẻ chúng. Bạn cho phép ứng dụng lưu, đồng bộ, hiển thị nội dung cho người có quyền truy cập như giảng viên phụ trách và xử lý nội dung để vận hành các chức năng học tập.',
      ),
      (
        title: 'Điều 8. Sở hữu trí tuệ',
        body:
            'Quyền đối với mã nguồn, giao diện và tài liệu do nhóm phát triển biên soạn được xác định theo quy định áp dụng cho đề tài và thỏa thuận với các bên liên quan. Việc sử dụng ứng dụng không chuyển quyền sở hữu các nội dung đó cho người dùng.',
      ),
      (
        title: 'Điều 9. Dữ liệu cá nhân',
        body:
            'Cách thu thập, sử dụng, lưu giữ và xóa dữ liệu cá nhân được giải thích trong Chính sách quyền riêng tư ở mục Cài đặt. Bạn có thể mở chính sách ngay dưới đây.',
      ),
      (
        title: 'Điều 10. Trách nhiệm, tạm khóa và xóa tài khoản',
        body:
            'Nội dung học tập và câu trả lời AI chỉ mang tính tham khảo. Tài khoản vi phạm điều khoản có thể bị tạm khóa để kiểm tra. Bạn có thể gửi yêu cầu xóa tài khoản trong Cài đặt → Yêu cầu xóa tài khoản. Tài khoản và dữ liệu được giữ 30 ngày để bạn có thể đăng nhập lại và chọn kích hoạt; sau đó hệ thống xử lý xóa định kỳ hoặc quản trị viên xử lý theo Chính sách quyền riêng tư. Nếu không thể vào app, hãy liên hệ $emailHoTroTest.',
      ),
      (
        title: 'Điều 11. Thay đổi, luật áp dụng và liên hệ',
        body:
            'Thay đổi quan trọng của điều khoản sẽ được thông báo trong ứng dụng. Điều khoản được áp dụng theo pháp luật Việt Nam. Liên hệ hỗ trợ: $emailHoTroTest.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Điều khoản sử dụng')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text('Điều khoản sử dụng VNUF',
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('Phiên bản 1.0 · Cập nhật 01/01/2027',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 20),
            for (var i = 0; i < articles.length; i++) ...[
              Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: theme.cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(articles[i].title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          )),
                      const SizedBox(height: 10),
                      SelectableText(articles[i].body),
                      if (i == 8) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ChinhSachBaoMat(),
                            ),
                          ),
                          child: const Text('Xem Chính sách quyền riêng tư'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (i < articles.length - 1) const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}
