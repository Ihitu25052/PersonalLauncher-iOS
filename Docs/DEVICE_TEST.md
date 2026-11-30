# Kiểm thử thật trên iPhone (chưa thực hiện)

STOP: chỉ test trên module mẫu, không đưa dữ liệu quan trọng vào POC. Không gỡ app cũ để giải quyết lỗi update. Nếu Sideloadly báo đổi ID, team, xung đột hoặc yêu cầu xóa app, dừng và ghi lỗi.

1. Build A qua Actions. Kiểm tra SHA256 trên Windows bằng `Get-FileHash -Algorithm SHA256 <file.ipa>`; đối chiếu file .sha256.
2. Cài A bằng Sideloadly. Ghi lại Apple ID dùng ký (không ghi password), bundle ID thực, cài đặt ký, phiên bản iOS và Sideloadly. Không đổi các thông tin giữa các lần cài.
3. Mở A; Test A bộ đếm 3, ghi chú `A-KEEP`; Test B bộ đếm 5, ghi chú `B-KEEP`. Bấm Lưu ghi chú, thoát app, mở lại kiểm tra. Xuất backup JSON ra ngoài app (iCloud Drive hoặc máy tính); không lưu trong On My iPhone/Personal Launcher. POC chưa có restore, chỉ kiểm tra bản xuất.
4. Tạo Shortcut bằng Phím tắt: hành động URL `personallauncher://open/fixture-a` rồi Open URLs; Add to Home Screen. Tương tự B. Kiểm tra mở khi app tắt và đang chạy.
5. Build B. Cài đè qua Sideloadly bằng cùng thông tin, tuyệt đối không gỡ A. Nếu lỗi, lưu log và dừng.
6. Mở B: phải có 3 module. A và B vẫn đúng bộ đếm, ghi chú; C bắt đầu 0. Đổi C và kiểm tra A/B không đổi. Shortcut cũ vẫn hoạt động. Xuất JSON mới và so sánh A/B với bản trước.
7. Gia hạn lại B bằng Sideloadly (cài đè hoặc auto refresh đã cấu hình) rồi kiểm tra toàn bộ. Kiểm tra lại sau chu kỳ 7 ngày thực tế; không giả lập kết quả.
8. PASS chỉ khi dữ liệu, shortcut và danh tính cài đặt đúng; nếu lỗi ghi FAIL và không chuyển sang dữ liệu thật.

Bảng ghi nhận: build A hash, build B hash, actual bundle ID, iOS, Sideloadly version, A/B before/after, C before/after, shortcut, refresh, log, verdict. Không gửi Apple ID/password hoặc dữ liệu riêng lên repo.
