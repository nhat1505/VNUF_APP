# Chuẩn bị v0.9.2 và v0.9.3

## Hiện trạng

- v0.9.1 trên main dùng Supabase production riêng. Thống kê Quản trị đã đếm cả tài khoản MSV/GV đăng ký và Auth.
- Production chưa ghi nhận số người mở app 7 ngày hoặc báo lỗi đã xác thực.
- Bản test có luồng khôi phục MSV bằng mã do quản trị cấp. Production chưa bật luồng này.
- Hướng dẫn FCM hiện dùng Supabase test; cần nghiệm thu riêng trước khi triển khai production.

## v0.9.2: đăng nhập, khôi phục, phân quyền

- [ ] Giữ MSV + mật khẩu MSV cho lần đầu, yêu cầu email khôi phục và mật khẩu mới.
- [ ] Xác minh quyền tại máy chủ trước khi tạo, đổi hoặc khôi phục mật khẩu.
- [ ] Chỉ owner/active được xem yêu cầu và cấp mã; kiểm thử mã hết hạn, dùng lại và tài khoản bị khóa.
- [ ] Thiết kế liên kết tài khoản MSV cũ với Auth, tránh tạo hai hồ sơ cho cùng người.
- [ ] Kiểm thử đăng nhập lại, ngoại tuyến và dữ liệu lưu trên thiết bị sau khi đổi mật khẩu.

## v0.9.3: đồng bộ, nhật ký, thông báo

- [ ] Thử tạo, sửa, duyệt nhật ký trên hai thiết bị, cả khi mất mạng rồi kết nối lại.
- [ ] Kiểm tra tránh ghi đè dữ liệu và thông báo trùng khi tải lại.
- [ ] Thử Realtime khi app mở, FCM khi app ở nền và đồng bộ hộp thư sau khi mở lại.
- [ ] Đối chiếu webhook và Firebase riêng cho môi trường test và production. Không gửi dữ liệu cá nhân qua chủ đề FCM chung.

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

- Production còn dùng tài khoản MSV cũ, chưa liên kết Auth cho sinh viên/giảng viên. Cần kiểm thử khôi phục trên thiết bị và liên kết danh tính Auth để hàng đợi đồng bộ chạy đầy đủ trên production.
- FCM production đã được cấu hình ở máy chủ; còn cần kiểm tra thông báo thực nhận khi app ở nền trên thiết bị, quyền thông báo và việc không gửi trùng.
- Cần kiểm thử trên hai máy: tạo, sửa, duyệt nhật ký, mất mạng rồi kết nối lại, hộp thư không trùng và thông báo khi app ở nền.
