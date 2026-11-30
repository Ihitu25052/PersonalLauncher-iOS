# Kiến trúc và các mốc

## Quyết định không đổi tùy tiện
Bundle ID POC: `com.personal.launcher.proof` (giá trị đề xuất; chốt trước lần cài đầu; ghi lại ID thực tế do Sideloadly ký). URL `personallauncher://open/<id>`. Cùng Apple ID, cùng team và cấu hình ký, cùng thiết bị. ID khách bất biến độc lập phiên bản/tên/thứ tự; không tái sử dụng ID của app đã bỏ. Mỗi lần build thực tế phải tăng build number.

## Lưu dữ liệu
Mã và danh mục trong app bundle là read-only, có thể bị thay thế toàn bộ. Lưu dữ liệu trong `Library/Application Support/PersistentData/<id>/`, xác định lại container URL mỗi lần mở (không lưu absolute path). POC chỉ lưu JSON mẫu atomically, không reset khi danh mục đổi, bỏ app khỏi danh mục không xóa data. Lỗi decode không ghi đè. Backup export JSON chứa dữ liệu mẫu, chưa có restore và chưa backup dữ liệu khách thực.

Runtime sau này phải xác minh đường dẫn Documents/Library/Preferences, database, Keychain, group, WebKit, lifecycle, file locks và quyền. Tách folder không phải sandbox. Không hứa bảo toàn token đăng nhập hoặc dữ liệu có mã hóa gắn khóa hệ thống. Không ghi đè dữ liệu cũ khi thêm app; migration chỉ riêng app được cập nhật, có snapshot/rollback. Không tự xóa orphan. Sao lưu ngoài app trước mọi cập nhật thực; bản backup có thể chứa dữ liệu nhạy cảm, cần lưu an toàn.

## Mốc và trạng thái
1. POC A/B dữ liệu native: mã nguồn có, kiểm thử Foundation offline; build và device pending.
2. Intake IPA thực: pending file; phân tích mã, quyền, DRM, thư viện, giấy phép.
3. Chọn runtime: nếu source sẵn, native module; nếu IPA-only, nghiên cứu khả năng nạp mã đã ký offline, vòng đời UIKit/SwiftUI, tương thích signing Sideloadly. Không dùng dịch vụ ký hoặc lưu Apple credentials trong app. Không vượt mã hóa DRM. Không tuyên bố ký nested code thành công trước khi test.
4. POC hai app khách thật: pending; dừng nếu signing hoặc runtime không tương thích. Đánh giá rủi ro sandbox trước mở rộng.
5. Kiểm thử cập nhật app A, thêm C, loại bỏ và thêm lại, gia hạn 7 ngày, backup/restore và deep links.
6. Private GitHub pipeline hoàn chỉnh và build thực tế, chỉ đóng gói IPA có quyền tái phân phối; kiểm tra hash, signing và phiên bản. Không đưa dữ liệu cá nhân lên CI.

## Nguồn tham khảo
- Apple TN2285: https://developer.apple.com/library/archive/technotes/tn2285/ — Documents và Library trừ Caches được giữ khi update; thử qua đúng kênh phân phối.
- LiveContainer: https://github.com/LiveContainer/LiveContainer — tham khảo, AGPL-3.0, không sao chép mã ở POC.
- https://livecontainer.github.io/docs/installation — không khuyến nghị Sideloadly để cài LiveContainer. Runtime riêng + Sideloadly chưa được xác minh.
