# GitHub private — chuẩn bị, chưa push

Tạo repository private PersonalLauncher-iOS khi sẵn sàng. Giải nén gói, mở thư mục chứa README và .github. Không commit IPA bên thứ ba, backup, mật khẩu, p12, provisioning profile, token. GitHub Actions workflow chỉ build probe framework native; không đóng gói IPA khách ở thời điểm này. Hai action phổ biến được khóa commit, cần kiểm tra lại upstream trước khi chạy. macOS runner/Xcode và hạn mức GitHub có thể thay đổi; kiểm tra quota.

Có thể dùng GitHub Desktop (Add local repository / Publish repository / Keep private) hoặc Git CLI. Khi đã tạo remote private, ví dụ:

```powershell
cd C:\codex\PersonalLauncher_iOS
git init
git add .
git commit -m "Initial persistence POC"
git branch -M main
git remote add origin <URL_REPO_PRIVATE>
git push -u origin main
```

Chưa cần làm bây giờ. Nếu làm, thay URL thật, kiểm tra `git status` trước commit. Vào Actions > Build unsigned Runtime Probe > Run workflow > variant A hoặc B. Tải artifact ZIP, giải nén IPA unsigned và checksum. Sideloadly ký tại máy tính. Không dùng `-allowProvisioningUpdates` hoặc đưa credentials vào CI. Xcode build chưa được kiểm chứng trong môi trường hiện tại. Nếu build hoặc sideload lỗi, gửi log đã che thông tin riêng.

## Windows deployment addendum (V0.3 deploy package)
`DEPLOY.ps1` initializes only a new private repository under the existing GitHub account Ihitu25052, verifies the remote commit, dispatches A and B, watches their exact run IDs, and downloads/checks SHA256 on Desktop. Existing local changes or differing baseline files cause a stop. GitHub CLI may need install/login and workflow scope; no credentials are stored in the repository. This is an initial deploy package, not an updater. No iPhone install occurs automatically. Windows execution is not locally verified.
