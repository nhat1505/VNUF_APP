# Khôi phục tài khoản VNUF test 0.9.1

## Quy trình miễn phí

1. Sinh viên đăng nhập lần đầu bằng MSV và mật khẩu là MSV, rồi bắt buộc lưu email khôi phục và đổi mật khẩu.
2. Khi quên mật khẩu, sinh viên mở **Quên mật khẩu?**, nhập MSV và email đã lưu, rồi gửi yêu cầu. Ứng dụng trả thông báo chung để không tiết lộ tài khoản nào tồn tại.
3. Quản trị viên đăng nhập bằng email riêng, mở danh sách yêu cầu và chọn **Duyệt và tạo mã**. Mã 8 chữ số chỉ hiện một lần, hiệu lực 10 phút, tối đa 5 lần nhập sai.
4. Quản trị viên tự gửi mã qua Gmail tới đúng email khôi phục hiển thị. Nút **Soạn email** chỉ mở ứng dụng email; không tự gửi. Có thể cấp mã mới sau 60 giây.
5. Sinh viên nhập mã và mật khẩu mới khi có mạng. Máy chủ đổi mật khẩu Supabase Auth; app xóa mật khẩu cũ đã lưu trên thiết bị đang dùng.

## Kích hoạt tài khoản quản trị

Tài khoản `longnhat6042@gmail.com` được mời vào Supabase **VNUF-security-test**. Chủ tài khoản tự mở thư mời và đặt mật khẩu; không chia sẻ mật khẩu hoặc mã mời qua chat. Hồ sơ phải được cấp `role = owner` và `status = active` bằng SQL Editor trên dự án test. Chỉ thực hiện sau khi xác nhận đúng email và UID của lời mời.

```sql
insert into public.app_profiles (id, email, role, status)
select id, email, 'owner', 'active'
from auth.users
where email = 'longnhat6042@gmail.com'
on conflict (id) do update
set role = 'owner', status = 'active'
where public.app_profiles.email = excluded.email;
```

Quyền quản trị được máy chủ kiểm tra lại bằng JWT và `app_profiles.role`. Không lưu mật khẩu quản trị trong tùy chọn **Lưu thông tin đăng nhập**. Bảng yêu cầu chỉ cho service role truy cập; app gọi qua Edge Function.

## Giới hạn đang chấp nhận trên bản test

- Mã không tự gửi qua email. Người quản trị phải gửi thủ công và xác minh yêu cầu trước khi gửi.
- Các thiết bị khác có bản sao đăng nhập ngoại tuyến có thể vẫn chấp nhận mật khẩu cũ cho tới khi kết nối lại. Chưa có cơ chế thu hồi tức thời trên thiết bị ngoại tuyến.
- Không dùng luồng này cho tài khoản quản trị. Nếu quản trị viên quên mật khẩu, dùng quy trình khôi phục Supabase Auth.
