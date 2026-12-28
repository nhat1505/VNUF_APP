# Thông báo bài tập trên Android

Ứng dụng bản test đăng ký các chủ đề FCM `vnuf-test-bai-tap-moi`, `vnuf-test-giang-vien` và `vnuf-test-he-thong` sau khi người dùng cấp quyền. Bản chính dùng các chủ đề khác. Các chủ đề này chỉ chứa nội dung chung: thiết bị khác vẫn có thể đăng ký, nên không gửi dữ liệu cá nhân qua FCM topic.

Bản test hiện vẫn dùng chung dự án Firebase `vnuf-app` với bản chính. Việc tách chủ đề ngăn thông báo test lẫn với bản chính ở luồng hiện tại, nhưng **chưa phải tách hoàn toàn Firebase**. Khi tạo dự án Firebase test riêng, cần tạo lại `firebase_options.dart`, khóa gửi FCM test và cập nhật secret `FIREBASE_SERVICE_ACCOUNT` trên Supabase test.

## Cấu hình máy chủ thử nghiệm

1. Trong Firebase Console của `vnuf-app`, tạo khóa tài khoản dịch vụ có quyền gửi FCM. Giữ tệp JSON ngoài thư mục dự án và không chia sẻ khóa.
2. Đặt secret `FIREBASE_SERVICE_ACCOUNT` trong Supabase project **VNUF-security-test** bằng nội dung JSON của khóa. Đặt `BAI_TAP_WEBHOOK_SECRET` thành một chuỗi ngẫu nhiên dài, riêng cho webhook.
3. Kiểm tra `supabase projects list` và liên kết đúng `mfibuagolgouellgeozb` trước khi chạy `supabase functions deploy gui-thong-bao-bai-tap --project-ref mfibuagolgouellgeozb`.
4. Trong Dashboard của project thử nghiệm, tạo Database Webhook cho INSERT trên `public.ngan_hang_bai_tap`. Chọn POST tới `https://mfibuagolgouellgeozb.supabase.co/functions/v1/gui-thong-bao-bai-tap`, thêm header `x-webhook-secret` có cùng giá trị với secret ở bước 2 và Content-Type application/json.
5. Mở app Android, đăng nhập sinh viên và cấp quyền thông báo. Từ tài khoản giảng viên, đăng bài tập mới và đồng bộ lên Supabase. Kiểm tra thông báo khi app ở nền và khi đang mở.

## Thông báo giữa giảng viên và sinh viên

Hàm Edge hiện nhận webhook cho các bảng `ngan_hang_bai_tap`, `bieu_mau_chung_tu`, `cam_nang_thuc_tap`, `tien_do_thuc_tap` và `nhat_ky_thuc_tap`. Tạo webhook INSERT cho từng bảng nội dung. Có thể bật UPDATE cho bốn bảng nội dung giảng viên: hàm gửi thông báo chung cho mỗi lượt cập nhật, kể cả khi webhook chỉ có khóa chính trong `old_record`. Không bật UPDATE cho nhật ký vì phản hồi duyệt của từng sinh viên chỉ hiển thị qua phiên xác thực trong ứng dụng. Tránh cập nhật tự động lặp lại trên bốn bảng nội dung để không gửi thông báo liên tục.

Thông báo nhật ký gửi chung cho giảng viên. Phản hồi duyệt của từng sinh viên hiện dùng Realtime khi mở app. Gửi đẩy riêng theo tài khoản cần bổ sung danh tính máy chủ và đăng ký thiết bị được xác thực.

Sau lần đồng bộ đầu, ứng dụng lưu mốc cập nhật máy chủ theo tài khoản. Nếu FCM đến lúc app đóng mà người dùng không chạm vào tin, lần mở app và đồng bộ kế tiếp sẽ bù thông báo từ các bản ghi còn tồn tại. Thông báo Realtime, FCM và thông báo bù dùng cùng ID sự kiện để hạn chế tin trùng trong hộp thư. Nội dung đã bị xóa trước khi thiết bị kết nối lại không thể bù theo cách này.

Nghiệm thu trên bản test: đăng một bài tập khi app sinh viên đang mở, khi ở nền, rồi khi máy sinh viên tắt mạng; mở lại và đồng bộ, kiểm tra hộp thư chỉ có một tin cho mỗi sự kiện. Lặp lại với nhật ký mới của sinh viên và phản hồi duyệt của giảng viên. Thử xóa hoặc duyệt cùng một nhật ký trên hai thiết bị để xác nhận thao tác đến sau không ghi đè dữ liệu mới hơn.

## Thông báo nhà phát hành

Chạy `docs/thong_bao_nha_phat_hanh.sql` trong SQL Editor của dự án thử nghiệm. Tạo thêm webhook INSERT cho `public.thong_bao_nha_phat_hanh` với cùng URL và header ở trên. Nhà phát hành tạo thông báo bằng SQL Editor, ví dụ

```sql
insert into public.thong_bao_nha_phat_hanh (tieu_de, noi_dung)
values ('VNUF có bản cập nhật', 'Vui lòng cập nhật ứng dụng để sử dụng phiên bản mới.');
```

Ứng dụng đọc lại thông báo phát hành khi vào trang chính. Tạo bản ghi mới cho mỗi lần phát hành. Khi triển khai cần bảo vệ tài khoản quản trị Supabase.

Thiết lập này dành cho Android. iOS cần cấu hình Firebase và APNs riêng. Thông báo khi ứng dụng bị buộc dừng có thể không đến cho đến khi mở lại ứng dụng.
