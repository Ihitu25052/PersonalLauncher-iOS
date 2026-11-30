# PersonalLauncher — Quy tắc làm việc bắt buộc

Ngày thiết lập: 30/11/2026. Áp dụng cho mọi phiên phát triển, sửa lỗi, kiểm thử và bàn giao.

## 1. Sửa code kiểu giải phẫu (surgical editing)
- Đọc mã hiện tại, xác định lỗi hoặc yêu cầu, nguyên nhân và phạm vi ảnh hưởng trước khi sửa.
- Chỉ chỉnh sửa các dòng, hàm và file thực sự cần thiết. Ưu tiên bản vá nhỏ nhất có thể giải quyết đúng nguyên nhân.
- Không refactor, đổi tên, đổi cấu trúc, định dạng hàng loạt, cập nhật thư viện, sửa giao diện hoặc thay đổi hành vi không liên quan nếu chưa được yêu cầu.
- Nếu phát hiện vấn đề ngoài phạm vi, ghi riêng vào danh sách tồn đọng; không tự ý sửa. Nếu bắt buộc mở rộng phạm vi để xử lý đúng lỗi, nêu lý do và ảnh hưởng trước khi thực hiện; xin duyệt khi thay đổi đáng kể hoặc có rủi ro mất dữ liệu.
- Xem diff trước khi bàn giao; xác nhận không có thay đổi ngoài phạm vi. Giữ nguyên các chức năng đang hoạt động và thay đổi sẵn có của người dùng.

## 2. Checklist bắt buộc cho từng nhiệm vụ
1. Xác định yêu cầu, phạm vi, điều kiện đạt và những phần không được thay đổi.
2. Đọc phiên bản hiện tại, kiểm tra trạng thái ban đầu; tái hiện lỗi nếu có thể.
3. Chia công việc thành các mục nhỏ, mỗi mục có tiêu chí kiểm tra cụ thể.
4. Thực hiện từng mục, kiểm tra kết quả ngay sau khi hoàn thành; không đánh dấu đạt nếu chưa có bằng chứng.
5. Kiểm tra tích hợp, hồi quy các chức năng liên quan và đối chiếu diff với phạm vi ban đầu.
6. Kiểm tra lần cuối gói bàn giao, ghi kết quả và vấn đề tồn đọng; cập nhật hồ sơ Drive và xác minh việc lưu.

Trạng thái kiểm tra: PASS (có bằng chứng đạt), FAIL (đã thử nhưng không đạt), BLOCKED (bị chặn bởi điều kiện tiên quyết), NOT TESTED (chưa thử). Nếu mục bắt buộc chưa PASS thì không tuyên bố nhiệm vụ đã hoàn thành đầy đủ. Ghi rõ môi trường và bằng chứng; không đánh đồng kiểm thử offline, build Xcode, ký Sideloadly và chạy trên iPhone.

Mẫu: ID | Hạng mục | Tiêu chí đạt | Phép thử/bằng chứng | Trạng thái | Ghi chú.

## 3. Ràng buộc hiện hành của PersonalLauncher
- Hướng chính: Runtime Engine cho IPA đã biên dịch; không yêu cầu khôi phục mã nguồn ứng dụng con. Không coi runtime IPA thật đã được xác minh.
- Chuẩn bị IPA đầu vào ngoài iPhone; build IPA Launcher tổng hợp qua GitHub Actions; cài đè và gia hạn bằng Sideloadly. Không yêu cầu cài LiveContainer/SideStore/AltStore riêng; không mặc định JIT-less đã hoạt động.
- Giữ Bundle ID, Apple ID/cấu hình ký, ID nội bộ app con và URL Shortcut ổn định. Không gỡ Launcher trước khi cập nhật.
- Mã và dữ liệu lâu dài phải tách biệt. Thêm/xóa/cập nhật app con không làm mất dữ liệu app khác; mặc định giữ dữ liệu app bị loại bỏ. Sao lưu ra ngoài Launcher trước thao tác có rủi ro; kiểm tra khả năng khôi phục và dữ liệu đặc thù như Keychain. Thư mục riêng không đồng nghĩa với sandbox độc lập.
- Kiểm thử thực tế cài đè A/B và gia hạn trên iPhone là điều kiện xác nhận bảo toàn dữ liệu. Không tuyên bố an toàn tuyệt đối hay hỗ trợ mọi IPA khi chưa kiểm chứng.
- Kiểm toán mã ngoài và IPA trước khi sử dụng; không thêm telemetry hay kết nối không cần thiết. Không đưa mật khẩu, chứng chỉ, dữ liệu cá nhân hoặc IPA bên thứ ba chưa xác nhận quyền lưu lên GitHub/Drive.
- Lưu tài liệu, mã nguồn/gói cập nhật và kết quả cần thiết vào thư mục Drive dự án personalLaucher; xác minh upload thực tế. Không thay đổi chia sẻ hoặc ghi đè hồ sơ không liên quan.

## 4. Báo cáo sau mỗi nhiệm vụ
Nêu phạm vi đã sửa, file thay đổi, mục đã kiểm thử và kết quả, phần chưa kiểm thử hoặc bị chặn, rủi ro còn lại và bước tiếp theo. Chỉ gửi gói triển khai khi cần; không thay đổi ngoài phạm vi đã chốt.
