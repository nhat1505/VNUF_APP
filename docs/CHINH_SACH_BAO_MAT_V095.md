# Chính sách quyền riêng tư VNUF

Cập nhật: 31/12/2026. Liên hệ: longnhat6042@gmail.com.

Ứng dụng VNUF hỗ trợ sinh viên và giảng viên học tập, giao bài và theo dõi nhật ký thực tập. Bản thử nghiệm và bản chính thức dùng hai dự án Supabase riêng.

## Dữ liệu và mục đích

- Tài khoản/MSV, vai trò, tên, email khôi phục và số điện thoại nếu người dùng cung cấp: xác thực, khôi phục và hỗ trợ tài khoản.
- Bài tập, nhật ký, trạng thái duyệt và nội dung gửi trong app: cung cấp chức năng học tập và đồng bộ giữa sinh viên với giảng viên.
- Mã thiết bị thông báo: gửi thông báo qua Firebase Cloud Messaging. Thống kê mở app và báo lỗi đã xác thực: vận hành, chẩn đoán và hỗ trợ.
- Tùy chọn và lịch sử trò chuyện AI: lưu trên thiết bị. Lịch sử được dọn khi mở chat sau 7 ngày; người dùng có thể xóa ngay trong Cài đặt.
- Dữ liệu ngoại tuyến có thể nằm trên thiết bị và đồng bộ lên Supabase khi kết nối trở lại.

Giảng viên được xem dữ liệu học tập cần thiết để duyệt. Quản trị viên có thể xem số liệu, tài khoản, email khôi phục, số điện thoại đã che và nội dung báo lỗi theo quyền máy chủ. Không đưa mật khẩu hoặc mã khôi phục vào báo lỗi.

## Trợ lý AI

Trợ lý AI là tùy chọn. Sau khi người dùng đồng ý và chủ động gửi câu hỏi, ứng dụng chuyển nội dung chat, tối đa 20 tin gần đây, bài tập đính kèm và ảnh được chọn qua máy chủ VNUF tới dịch vụ AI của Google. Lời chào có thể gồm tên hiển thị của tài khoản. Tắt công tắc AI sẽ chặn lần gửi tiếp theo trong ứng dụng; nó không thu hồi dữ liệu đã gửi trước đó.

VNUF hiện ưu tiên hạn mức AI miễn phí. Theo điều khoản của Google cho dịch vụ miễn phí, nội dung gửi và câu trả lời có thể được dùng để cải thiện dịch vụ, và người đánh giá có thể xem chúng. Không gửi thông tin cá nhân nhạy cảm, mật khẩu, mã khôi phục hoặc tài liệu mật. Người dùng nên kiểm tra lại mọi câu trả lời của AI trước khi sử dụng.

## Thời gian lưu và yêu cầu xóa

Người dùng có thể xem, sửa hồ sơ, xóa chat trên thiết bị, và gửi yêu cầu xóa tài khoản trong Cài đặt. Yêu cầu được ghi nhận theo tài khoản đăng nhập. Tài khoản và dữ liệu liên quan được giữ 30 ngày để người dùng có thể đăng nhập lại và chọn kích hoạt. Sau hạn này, hệ thống xử lý xóa trong lượt chạy định kỳ tiếp theo; quản trị viên cũng có thể xử lý yêu cầu đã đến hạn. Việc xóa gồm tài khoản Auth, nhật ký, thông tin đăng nhập và dữ liệu liên quan trên máy chủ. Một số dữ liệu có thể cần giữ theo yêu cầu của nhà trường hoặc pháp luật; trường hợp đó sẽ được thông báo cụ thể cho người dùng.

Việc xóa trên máy chủ không xóa bản sao ngoại tuyến đã lưu trên thiết bị khác hoặc bản sao lưu của hệ điều hành. Người dùng có thể xóa chat trên thiết bị đang dùng trong Cài đặt và xóa dữ liệu ứng dụng trong cài đặt hệ điều hành. Nếu không thể vào app, [gửi yêu cầu xóa tài khoản VNUF qua email](mailto:longnhat6042@gmail.com?subject=Y%C3%AAu%20c%E1%BA%A7u%20x%C3%B3a%20t%C3%A0i%20kho%E1%BA%A3n%20VNUF) hoặc liên hệ **longnhat6042@gmail.com**. Chỉ cần cung cấp MSV/tài khoản để bắt đầu xác minh; không gửi mật khẩu hay mã khôi phục.

## Nhà cung cấp

Supabase lưu tài khoản và dữ liệu học tập; Firebase Cloud Messaging chuyển thông báo đẩy; Google xử lý yêu cầu AI khi người dùng bật và sử dụng Trợ lý AI. Mỗi nhà cung cấp xử lý dữ liệu theo điều khoản tương ứng của họ.

Nguồn tham khảo khi duyệt nội dung này: [Google AI API Terms](https://aistudio.google.com/docs/terms), [Google Play User Data](https://support.google.com/googleplay/android-developer/answer/10144311), [Apple account deletion guidance](https://developer.apple.com/support/offering-account-deletion-in-your-app/).
