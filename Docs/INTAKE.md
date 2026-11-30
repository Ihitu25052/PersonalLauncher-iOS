# Tiếp nhận 3 IPA — 30/11/2026

Trạng thái: phân tích tĩnh, không chạy hoặc sửa IPA, không xác minh chữ ký hoặc kết luận sạch mã độc. Giữ các IPA gốc ở máy người dùng; gói source không kèm binary bên thứ ba. JSON đầy đủ trong Intake/.

| IPA | Bundle ID gốc | iOS tối thiểu | Kết quả |
|---|---|---|---|
| Translate-unsigned.ipa | com.psychologytest.offline | 18.0 | ARM64, cryptid 0, không LC_CODE_SIGNATURE, 1 Mach-O, questions.json |
| TetherCam-unsigned.ipa | local.master.TetherCam | 16.0 | ARM64, cryptid 0, không LC_CODE_SIGNATURE, 1 Mach-O, quyền camera và LAN |
| YTPlusM_21.18.4_5.2.1.updated.ipa | com.google.ios.youtube | 16.0 | ARM64, cryptid 0, 17 binary (16 Mach-O thin, 1 fat LowContrastMode.dylib chưa phân tích load commands từng slice; tổng 13 dylib, 2 framework, main và extension); LC_CODE_SIGNATURE có mặt, không xác minh tính hợp lệ |

YouTube có entitlement gốc về push production, Keychain access groups, App Groups, associated domains, multicast, Siri, v.v. Không giả định có thể giữ các entitlement khi ký bằng Personal Team. Safari extension không tự đăng ký từ trong Launcher. Mã mod phải kiểm toán riêng trước khi chạy. Không dùng tài khoản nhạy cảm trong thử nghiệm. Không thể xác định an toàn của toàn bộ binary chỉ từ plist/load commands/CRC.

## Quyết định kỹ thuật
- Giữ quy trình Sideloadly và một IPA là mục tiêu. Không chọn LiveContainer hoặc SideStore cài riêng. Tài liệu LiveContainer không hỗ trợ Sideloadly: https://livecontainer.github.io/docs/installation
- Không gói IPA thô rồi gọi đó là ứng dụng chạy được. Mọi guest đang BLOCKED. POC chỉ hiển thị danh mục, chạy module test riêng. Không dùng kỹ thuật vô hiệu hóa kiểm tra chữ ký hoặc DRM. Apple: https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle
- Ưu tiên lấy source của Translate và TetherCam để tích hợp native, dùng mã build chính chủ và kiểm toán. Với YouTube đã biên dịch, chưa có phương án runtime/Sideloadly được xác minh; giữ riêng cho tới khi có cơ sở kỹ thuật và quyền đóng gói. Không sao chép binary hoặc đưa lên GitHub ở giai đoạn này.
- ID guest đã đặt cố định theo bundle ID gốc (lowercase); dùng trong manifest tương lai. Không dùng ID fixture cho dữ liệu thật. Dữ liệu thật từ app cài độc lập không tự chuyển sang Launcher vì sandbox khác; cần export/import được app hỗ trợ.
- POC A/B xác minh trước việc cài đè giữ dữ liệu, chưa chứng minh bảo toàn dữ liệu của IPA thật. Apple TN2285: https://developer.apple.com/library/archive/technotes/tn2285/_index.html
