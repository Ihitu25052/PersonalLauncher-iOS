# Quy tắc kiểm toán và intake
- Chỉ IPA có nguồn gốc và quyền sử dụng rõ ràng; ưu tiên bản tự build, không xử lý DRM hoặc IPA mã hóa bằng cách vượt bảo vệ.
- Scanner chỉ đọc ZIP và metadata Mach-O header; không extract, thực thi, ký hoặc gửi dữ liệu. `python Scripts/inspect_ipa.py <file.ipa> --output Reports/sample.json`.
- Kiểm tra SHA256, nguồn, provenance, cấu trúc ZIP, binary, dependencies, extensions, entitlement, privacy manifest, URL/network, SDK, hành vi runtime. Không coi metadata scan là an toàn. Cần phân tích sâu sau intake.
- Không nhúng app chưa duyệt. Không chạy app tài chính/ngân hàng hoặc lưu credential nhạy cảm trong runtime dùng chung. Không coi thư mục riêng là cách ly quyền. Không hứa chặn mạng của IPA khách bằng cách bỏ network code khỏi Launcher.
- Không nhập secrets lên GitHub; repo private vẫn là bên thứ ba. Chỉ push mã/tài nguyên được phép, cần đồng ý trước khi đưa IPA vào cloud. Không chạy script từ IPA trong CI. Không sao chép mã AGPL hoặc nguồn ngoài nếu chưa duyệt giấy phép.
- Backup phải ngoài app container và được kiểm tra. POC backup chưa mã hóa, chỉ dữ liệu mẫu; không dùng dữ liệu thật.
