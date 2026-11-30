# Changelog
## 0.1.0 / 0.1.1 POC A/B
- Khởi tạo SwiftUI, danh mục A/B, lưu dữ liệu mẫu độc lập, deep link, export JSON mẫu.
- Scanner IPA tĩnh, test Foundation/Python, workflow build unsigned thủ công.
- Runtime khách, restore, ký Sideloadly, Xcode build, kiểm thử iPhone: chưa xác minh/hoàn thành.

## 0.2.0/0.2.1 — intake + persistence POC
- Static intake reports for three received IPAs; reserve stable IDs and display blocked-only catalog.
- New tests check catalog identities and matching CRC/hash reports. No guest binary or runtime included.

## V0.3
- Runtime direction selected instead of source recovery; added actual native dynamic framework A/B/C probes and build packaging.
- Rechecked hashes and main executable types for all three real IPA files; no binary modification or execution.
- Added host loader test and device signing/upgrade test instructions. No Xcode or device test yet.

## V0.3 deployment addendum
- Added Windows initial deployment script and workflow run correlation input; no changes to application/runtime code or bundle identifiers.
- Build both A and B automatically; verify downloaded artifact SHA256. Device install remains manual, A first.
