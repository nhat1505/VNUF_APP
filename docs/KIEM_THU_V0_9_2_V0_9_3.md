# Nghiệm thu v0.9.2–v0.9.3 trên bản test

## Đã xác minh

- Hai migration về phiên bản đồng bộ và quyền khôi phục đã áp dụng trên Supabase `mfibuagolgouellgeozb`.
- Hàm `xac-thuc-tai-khoan` trên test trả `sai` cho tài khoản giảng viên không tồn tại và trả lời chung cho yêu cầu khôi phục tài khoản không tồn tại.
- Bài thử `codex_v093_notification_test_20261228` trên bảng `ngan_hang_bai_tap` của test kích hoạt webhook. `net._http_response` trả HTTP 200 với `{"sent":true}`. Máy ảo Android nhận thông báo trên kênh `vnuf_assignments`.
- APK test được build lại với `versionName=0.9.3`, `versionCode=5`. Chủ ứng dụng đã vào trang chủ, mở chuông và xác nhận chỉ có một tin “Bài tập mới”; sau khi thoát hộp thư, tải lại trang chủ và mở chuông, tin vẫn chỉ xuất hiện một lần.
- `dart analyze` hai dịch vụ đồng bộ và FCM của lần sửa cuối: không có vấn đề. Lệnh `flutter test` trong phiên tự động bị chặn vì Flutter SDK không cho ghi `bin/cache/lockfile`; cần chạy lại trong VS Code của chủ ứng dụng.

## Cần nghiệm thu tiếp

- Đăng nhập giảng viên bằng APK test trên thiết bị thứ hai, đăng bài, sửa bài và xác nhận sinh viên nhận đúng một tin ở trạng thái đang mở, chạy nền, và sau khi mất mạng rồi kết nối lại.
- Tạo nhật ký offline trên hai tài khoản sinh viên dùng chung thiết bị; xác nhận hàng đợi không tải nhật ký của tài khoản trước lên tài khoản sau.
- Thử đồng thời xóa/duyệt một nhật ký trên hai thiết bị; xác nhận bản đến sau không ghi đè bản mới hơn.
- Thử toàn bộ luồng yêu cầu khôi phục, owner cấp mã và sinh viên đổi mật khẩu. Không ghi mã hoặc mật khẩu vào báo cáo.

Bài thử trên test là dữ liệu kiểm thử, không phải bài tập thật. Bài thử được đăng nhầm trên production trước đó đã được chủ ứng dụng xóa.
