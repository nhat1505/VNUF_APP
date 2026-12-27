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

Triển khai từng mục trên bản test trước; chỉ đưa lên main khi đạt điều kiện nghiệm thu.
