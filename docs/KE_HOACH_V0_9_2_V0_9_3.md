# Nghiệm thu v0.9.2 và v0.9.3

## Hiện trạng

- v0.9.1 trên main dùng Supabase production riêng. Thống kê Quản trị đã đếm cả tài khoản MSV/GV đăng ký và Auth.
- Luồng khôi phục MSV bằng mã do quản trị cấp đã có trên production. Tài khoản thử nghiệm đã gửi yêu cầu, owner nhìn thấy yêu cầu, cấp mã, đổi mật khẩu và đăng nhập lại thành công.
- FCM đã được cấu hình trên production và đã nhận được thông báo hệ thống khi ứng dụng giảng viên ở nền trên bản cài mới.

## v0.9.2: đăng nhập, khôi phục, phân quyền

- [x] Giữ MSV + mật khẩu MSV cho lần đầu, yêu cầu email khôi phục và mật khẩu mới.
- [x] Xác minh quyền tại máy chủ trước khi tạo, đổi hoặc khôi phục mật khẩu.
- [x] Chỉ owner/active được xem yêu cầu và cấp mã; đã thử cấp mã với owner trên production.
- [ ] Thử mã hết hạn, dùng lại và tài khoản bị khóa bằng tài khoản thử nghiệm.
- [x] Liên kết tài khoản MSV cũ với Auth bằng `account_id` duy nhất; phiên Auth cấp sau khi máy chủ kiểm tra mật khẩu MSV.
- [ ] Kiểm thử đăng nhập lại, ngoại tuyến và dữ liệu lưu trên thiết bị sau khi đổi mật khẩu.

## v0.9.3: đồng bộ, nhật ký, thông báo

- [x] Tạo nhật ký khi mất mạng, kết nối lại và xác nhận máy giảng viên thấy đúng một bản.
- [ ] Thử sửa và duyệt nhật ký trên hai thiết bị sau bản sửa tải lại.
- [ ] Kiểm tra tránh ghi đè dữ liệu và thông báo trùng khi tải lại.
- [ ] Thử Realtime khi app mở và đồng bộ hộp thư sau khi mở lại; FCM khi app giảng viên ở nền đã được người dùng xác nhận trên bản cài mới.
- [x] Đối chiếu webhook và Firebase riêng cho môi trường test và production. Không gửi dữ liệu cá nhân qua chủ đề FCM chung.

## Phần đã đưa vào main để thử với Supabase chính thức

- App dùng đúng Supabase production theo cấu hình build hiện tại. Chủ đề FCM của test và production được tách riêng.
- Hộp thư dùng ID sự kiện ổn định để tránh lặp tin khi Realtime, FCM và thao tác tải lại cùng nhận một bản ghi. Tin được xếp theo thời gian nhận.
- Hàng đợi đồng bộ giữ nguyên sự kiện khi có xung đột; thao tác xóa hoặc duyệt chỉ ghi khi phiên bản trên máy chủ chưa đổi.
- `docs/production_sync_revisions.sql` đã được áp dụng trên production. Cả 5 bảng nội dung có `updated_at` và trigger cập nhật. Không dùng `supabase db push` với toàn bộ thư mục migrations của repo trên production vì các migration cũ dành riêng cho test.
- `docs/production_password_recovery.sql` đã được áp dụng trên production. Bảng yêu cầu khôi phục chỉ dành cho `service_role`; `anon` và `authenticated` không được gọi trực tiếp hàm đổi mật khẩu bằng mã.
- Hàm `xac-thuc-tai-khoan` đã triển khai riêng lên Supabase production, gồm đăng nhập MSV, email khôi phục và mã do owner cấp. Mã trên `main` và ổ D đã đồng bộ; vẫn cần thử toàn bộ luồng trên máy thật.
- Token chat AI phiên bản 2 chỉ mang mã kiểm tra có HMAC, không chứa hash mật khẩu. Hàm chat vẫn chấp nhận token phiên bản 1 đã cấp trước đây cho tới khi tự hết hạn (tối đa 14 ngày).
- Hàm FCM của bản test gửi đúng chủ đề `vnuf-test-*` và đã triển khai lại. Trên production, `docs/production-edge-functions/deploy-notifications.ps1` đã cấu hình `FIREBASE_SERVICE_ACCOUNT`, `BAI_TAP_WEBHOOK_SECRET`, triển khai hàm `gui-thong-bao-bai-tap` và tạo webhook cho sáu bảng. Đã kiểm tra hai secret tồn tại và truy vấn xác nhận đủ sáu trigger `vnuf_prod_notify_content`. Khóa Firebase nằm ngoài repo.

## Vẫn cần nghiệm thu trước khi gọi là hoàn tất

- Luồng MSV production đã liên kết Auth. Yêu cầu khôi phục, cấp mã, đổi mật khẩu và đăng nhập lại đã qua thử nghiệm. Cần thử mã hết hạn/dùng lại và tài khoản bị khóa.
- Thiết bị giảng viên đã nhận FCM khi app ở nền. Cần xác nhận hộp thư trên bản mới vẫn chỉ có một tin sau khi mở app và tải lại.
- Đồng bộ nhật ký sau khi mất mạng đã qua thử nghiệm trên hai máy. Lượt duyệt đầu lưu trên máy chủ nhưng máy sinh viên vẫn hiện trạng thái cũ vì thao tác kéo làm mới trang chủ chỉ tính lại số liệu cục bộ. Bản sửa cho trang chủ và trang nhật ký đã gọi đồng bộ thật; cần cài bản mới để xác nhận trạng thái quay về máy sinh viên.
