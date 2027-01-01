# v0.9.5: quyền riêng tư, xóa dữ liệu và AI

## Thứ tự triển khai

1. Kiểm tra schema test/production và áp `supabase/migrations/20261231000100_account_deletion_requests.sql` riêng trên từng dự án. Không chạy `supabase db push` hàng loạt trên production: các migration cũ của nhánh test không dành cho production.
2. Triển khai `supabase/functions/xu-ly-xoa-tai-khoan/index.ts` lên từng dự án với `--no-verify-jwt`. Hàm tự xác thực JWT và quyền owner cho thao tác quản trị; lượt chạy tự động chỉ nhận secret API key riêng tên `account_deletion_cron` trên header `apikey`.
3. Cài app v0.9.5, đăng nhập bằng tài khoản thử, gửi yêu cầu rồi kiểm tra hạn chờ 30 ngày. Hủy yêu cầu và thử lại. Kiểm tra tài khoản khác không thấy hay hủy được yêu cầu này. Kiểm tra owner thấy danh sách, không thể xóa trước hạn hoặc tự xóa chính mình.
4. Trước khi xử lý xóa thật, đối chiếu bảng dữ liệu phát sinh và nơi lưu tệp. Worker xóa nhật ký theo `maSV`, yêu cầu khôi phục, hạn mức AI, tài khoản đăng nhập cũ và Supabase Auth; các bảng có FK tới Auth sẽ cascade. Nếu có nguồn dữ liệu mới, cập nhật worker trước khi xóa.
   Bản test hiện có bảng `tai_khoan_dang_nhap` giả chỉ chứa `id`, nên worker bỏ qua bảng này ở dự án test. Bản production có bảng đăng nhập theo cột `tai_khoan` và worker phải xóa bản ghi tương ứng. Dữ liệu bài tập, biểu mẫu và tiến độ hiện là nội dung dùng chung, không có cột chủ tài khoản; cần rà soát thủ công nếu quy trình nhà trường thay đổi.
5. Xuất bản `CHINH_SACH_BAO_MAT_V095.md` tại URL công khai, điền URL đó vào Play Console và App Store Connect. Play Console còn yêu cầu đường dẫn web để người dùng gửi yêu cầu xóa khi không còn app; có thể dùng trang liên hệ công khai kèm email hỗ trợ.

Khi triển khai luồng kích hoạt lại, tạo secret API key riêng tên `account_deletion_cron` trên từng dự án, lưu URL dự án và khóa tương ứng vào Supabase Vault theo tên ghi trong đầu `docs/account_deletion_cron.sql`, rồi áp SQL đó riêng cho từng dự án. Không dùng khóa `service_role` cũ hoặc đưa khóa vào mã nguồn. Lịch chạy lúc 02:00 UTC mỗi ngày; worker xử lý tối đa 50 yêu cầu đến hạn mỗi lượt, bỏ qua owner, và thử lại yêu cầu lỗi. Theo dõi `cron.job_run_details` và phản hồi `net._http_response` để phát hiện lần chạy thất bại. Owner vẫn có thể xử lý thủ công trong Cài đặt. Không mô tả với người dùng rằng xóa xảy ra đúng 00:00 ngày thứ 30.

Lưu ý pháp lý trước khi phát hành công khai: điều khoản Google AI hiện tại giới hạn độ tuổi người dùng API và cách phân phối dịch vụ. Xác nhận điều kiện sử dụng phù hợp với đối tượng sinh viên của VNUF trước khi đưa Trợ lý AI lên các gian hàng.
