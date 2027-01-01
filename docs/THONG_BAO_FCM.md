# Thông báo bài tập trên Android

Ứng dụng đăng ký chủ đề FCM `bai-tap-moi` khi sinh viên mở trang chính và cấp quyền. Thông báo chỉ chứa nội dung chung. Chủ đề FCM có thể được thiết bị khác đăng ký, vì vậy không gửi dữ liệu cá nhân qua chủ đề này.

## Cấu hình máy chủ thử nghiệm

1. Trong Firebase Console của `vnuf-app`, tạo khóa tài khoản dịch vụ có quyền gửi FCM. Giữ tệp JSON ngoài thư mục dự án và không chia sẻ khóa.
2. Đặt secret `FIREBASE_SERVICE_ACCOUNT` trong Supabase project **VNUF-security-test** bằng nội dung JSON của khóa. Đặt `BAI_TAP_WEBHOOK_SECRET` thành một chuỗi ngẫu nhiên dài, riêng cho webhook.
3. Kiểm tra `supabase projects list` và liên kết đúng `mfibuagolgouellgeozb` trước khi chạy `supabase functions deploy gui-thong-bao-bai-tap --project-ref mfibuagolgouellgeozb`.
4. Trong Dashboard của project thử nghiệm, tạo Database Webhook cho INSERT trên `public.ngan_hang_bai_tap`. Chọn POST tới `https://mfibuagolgouellgeozb.supabase.co/functions/v1/gui-thong-bao-bai-tap`, thêm header `x-webhook-secret` có cùng giá trị với secret ở bước 2 và Content-Type application/json.
5. Mở app Android, đăng nhập sinh viên và cấp quyền thông báo. Từ tài khoản giảng viên, đăng bài tập mới và đồng bộ lên Supabase. Kiểm tra thông báo khi app ở nền và khi đang mở.

## Thông báo giữa giảng viên và sinh viên

Hàm Edge hiện nhận webhook cho các bảng `ngan_hang_bai_tap`, `bieu_mau_chung_tu`, `cam_nang_thuc_tap`, `tien_do_thuc_tap` và `nhat_ky_thuc_tap`. Tạo webhook INSERT cho từng bảng. Với UPDATE, hàm so sánh các trường nội dung khi webhook có đủ giá trị cũ. PostgreSQL thường chỉ cung cấp khóa chính trong old_record. Hãy kiểm tra cấu hình replica identity và payload trước khi bật UPDATE. Thay đổi replica identity có thể tăng dữ liệu WAL.

Thông báo nhật ký gửi chung cho giảng viên. Phản hồi duyệt của từng sinh viên hiện dùng Realtime khi mở app. Gửi đẩy riêng theo tài khoản cần bổ sung danh tính máy chủ và đăng ký thiết bị được xác thực.

## Thông báo nhà phát hành

Chạy `docs/thong_bao_nha_phat_hanh.sql` trong SQL Editor của dự án thử nghiệm. Tạo thêm webhook INSERT cho `public.thong_bao_nha_phat_hanh` với cùng URL và header ở trên. Nhà phát hành tạo thông báo bằng SQL Editor, ví dụ

```sql
insert into public.thong_bao_nha_phat_hanh (tieu_de, noi_dung)
values ('VNUF có bản cập nhật', 'Vui lòng cập nhật ứng dụng để sử dụng phiên bản mới.');
```

Ứng dụng đọc lại thông báo phát hành khi vào trang chính. Tạo bản ghi mới cho mỗi lần phát hành. Khi triển khai cần bảo vệ tài khoản quản trị Supabase.

Thiết lập này dành cho Android. iOS cần cấu hình Firebase và APNs riêng. Thông báo khi ứng dụng bị buộc dừng có thể không đến cho đến khi mở lại ứng dụng.
