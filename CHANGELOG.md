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

## R11V — Nether Navigation 1.5.0 / nav-dyn v16 (session lab 0.4.116 build 15)
- Nether Navigation 1.5.0 @ 0485507: the screen-reading source also reads Yandex Maps (YScreen: blue banner arrow + "230 м", footer "Ещё 5 мин • 420 м", Russian OCR, units turned to m/km/min); Google is tried first. Yandex's route line is read but not used yet (Master: turn + metres only for now); the watch draws the OSM route. Device: NOT TESTED.

## R11U — Nether Navigation 1.4.2 / nav-dyn v16 (session lab 0.4.115 build 14)
- Nether Navigation 1.4.2 @ f336d21: the rider is put on the route drawn (≤20 m) or on the road going the same way (≤15 m, ±40°) before the position is sent to the watch, and the road's bearing becomes the heading when close to the GPS course: the arrow sits on the road and the route starts at it. Device: NOT TESTED.

## R11T — Nether Navigation 1.4.1 / nav-dyn v16 (session lab 0.4.114 build 13)
- The destination field (paste a Google Maps link) now shows in Google mode too (R11S had it only in Apple mode), so the OSM route drawn ahead can be fetched; destination marker on the phone map. Device: NOT TESTED.

## R11S — Nether Navigation 1.4.0 / nav-dyn v16 (session lab 0.4.113 build 12)
- Nether Navigation 1.4.0 @ c8d663b: with a destination shared from Google Maps, the phone fetches the whole trip's OSM route for a motorbike (Valhalla, free) ONLY to draw it ahead on the watch map; turns, metres, text and which way still come from Google's screen, Google's own line is drawn where the two differ, and leaving the OSM route fetches a new one. Device: NOT TESTED.

## R11R — Nether Navigation 1.3.1 / nav-dyn v16 (session lab 0.4.112 build 11)
- Nether Navigation 1.3.1: with the Google source the phone's own screen shows the guidance too: the Vietnamese line and metres in the top card, the matched route ahead (as sent to the watch) in cyan on the map.- From the R11Q real-watch photos (nether 0abe6ba): Google's zoom read off the map itself when Google shows no metres (the route was drawn 2.7× too long); the drawn route must turn the side the banner / "Sau đó" chip says; auto zoom 300 m, 500 m only above 60 km/h; OCR "y."/"yn." read as "ул.". Device: NOT TESTED.

## R11Q — Nether Navigation 1.3.0 / nav-dyn v16 (session lab 0.4.111 build 10)
- Nether Navigation 1.3.0 @ 3fe0a6e: Google's route matched to the map (Master's logic): the banner's street is looked up among OpenFreeMap street names and picks the crossing's branch; Google's route line is put onto map roads, parts the map lacks keep their place to the anchors around them, all on the phone before sending.
- From the first real-watch test of 1.2 (1.2.1 @ f2a1b15): Google's marker found beside its blue tip bubble (route line now starts at the rider when standing); broadcast OCR uses Vision's own language codes (Vietnamese is vi-VT) and retries in English, so the Vietnamese guide line gets the banner text; watch v16 arrow screen drops the English label under the Vietnamese line and centres a bigger arrow when Google shows no metres. Device: NOT TESTED.

## R11P — Nether Navigation 1.2.0 / nav-dyn v15 (session lab 0.4.110 build 9)
- Nether Navigation 1.2.0 @ 4684899: Google's maneuver icon set (slight, sharp, U-turn, roundabout exit, keep/fork, merge, ramp, ferry, destination side); Google's route line drawn where OSM lacks the road; roads from OpenFreeMap vector tiles (what G Navigation uses; Overpass and Apple as fallbacks); watch draws roads as outlined bands by class (round brush), route with a black edge. Not built yet (GitHub Actions minutes). Device: NOT TESTED.

## R11O — Nether Navigation 1.1.0 / nav-dyn v14 (session lab 0.4.109 build 8)
- Nether Navigation 1.1.0 @ 41b287c: Vietnamese instruction line at the top of the watch (contract v0.6 GUIDE, nav-dyn v14 with its own Vietnamese font, no firmware change); Google banner read in Vietnamese + Russian and merged; Russian street names in Latin letters with the street kind in Vietnamese. Includes R11N (1.0.2). New setting key `pl.nethernav.guideOn`. Broadcast extension patched with the same diff. Device: NOT TESTED.

## R11N — Nether Navigation 1.0.2 (session lab 0.4.108 build 7)
- Nether Navigation 1.0.2 @ 0099553: vector map turns by the compass when standing; Apple traced roads only as a cleaned fallback, replaced by OSM (no more bundles of lines at 100 m); vector auto zoom down to 60 m near the turn, manual 60 m option; roads simplified to 1 m. nav-dyn stays v13. Device: NOT TESTED.

## R11M — Nether Navigation 1.0.1 (session lab 0.4.107 build 6)
- Nether Navigation 1.0.1 @ 0960dee: auto zoom at most 500 m; Apple source downloads the vector map before a trip and shows the download result. nav-dyn stays v13. Device: NOT TESTED.

## R11L — Nether Navigation 1.0.0 (session lab 0.4.106 build 5)
- Nether Navigation 1.0.0 build 30 / nav-dyn v13 (Ihitu25052/nether-navigation @ 7c97f68, branch claude/project-thread-6rnd62, PR #3): vector map drawn by the watch (contract v0.5: TILE, POSE, ROUTE, TILES_HELD).
- NavCore vendored unchanged (adds Vector.swift + VectorTests); app layer patched with the same diff as upstream, new setting key `pl.nethernav.appleVector`.
- Main bundle ID, broadcast extension and Info.plist unchanged. Device: NOT TESTED.

## R11K — Nether Navigation 0.9.0 (session lab 0.4.105 build 4)
- Source adapter for Nether Navigation 0.9.0 build 29 / nav-dyn v12 (Ihitu25052/nether-navigation @ 117f055, branch claude/project-thread-h64qdv).
- NavCore + WatchWire vendored unchanged as a local Swift package (Research/R10Session/Vendor/NavCore, WireKit MIT licence kept).
- App layer in App/NetherNavigation with PLNN-prefixed types; settings keys moved to `pl.nethernav.*`; keep-awake only releases what it set.
- New embedded broadcast extension com.personal.launcher.sessionlab.nethernavbroadcast (Google Maps screen reader). Main bundle ID unchanged.
- Info.plist: location + Bluetooth usage strings, background modes location and bluetooth-central.
- Destination link: `pllauncher-session://nethernav/go?text=…[&start=1]` (replaces `nethernav://go` inside the launcher).
- CI: NavCore swift test, checks the appex and nav-dyn.wp2app are packaged. Device: NOT TESTED.

## 0.4.117 build 16 — R11W (Nether Navigation 1.6.0 b41, nav-dyn v16)
- Nav: 2 chế độ chính: "OSM tự chỉ đường trong app" (Valhalla, thay chế độ Apple Maps; bản đồ OSM trên màn hình điện thoại, điểm đến, tuyến, danh sách các bước) và "Đọc màn hình Google Maps / Yandex". Cài đặt cũ "apple" tự đổi sang "osm".
- Nav: Kẹt xe TomTom trong chế độ OSM (mặc định tắt; khóa API người dùng tự dán trong Cài đặt, không nằm trong mã): đoạn chậm cam, kẹt đỏ; kẹt nặng thì thử tuyến tránh, chỉ đổi khi nhanh hơn.
- NavCore đồng bộ (Traffic.swift, Plan steps/avoid, SourceID osm_valhalla). Chưa thử trên máy thật.

## 0.4.118 build 17 — R11X (Nether Navigation 1.6.1 b42)
- Nav: màn hình chính dùng bản đồ OSM đầy đủ (MapLibre 6.31.0 + style OpenFreeMap liberty, tên đường theo tiếng địa phương) ở cả 2 chế độ (OSM và đọc màn hình Google/Yandex), bỏ Apple Maps; tuyến, đoạn kẹt TomTom, điểm đến vẽ đè lên. Đồng hồ giữ nguyên. Chưa thử trên máy thật.

## 0.4.119 build 18 — R11Y (Nether Navigation 1.6.2 b43)
- Nav: chạm vào bản đồ điện thoại để chọn một điểm: thẻ hiện tên địa điểm và loại chỗ (từ OSM), địa chỉ (Apple), khoảng cách; nút "Chỉ đường" (chế độ OSM: tìm tuyến và bắt đầu đi; chế độ Google: đặt điểm đến và mở Google Maps dẫn đường xe máy) và "Xem tuyến". Chưa thử trên máy thật.

## 0.4.120 build 19 — R11Z (Nether Navigation 1.6.3 b44)
- Nav: nút chọn phương tiện ngay trên bản đồ màn hình chính (xe máy, ô tô, đi bộ, xe buýt / tàu); đổi phương tiện thì tự tìm lại tuyến. Xe buýt / tàu: app mở Google Maps dẫn đường (không có máy chủ OSM miễn phí chỉ đường xe buýt). Nút Chỉ đường ở chế độ Google mở Google Maps theo phương tiện đã chọn. Sửa chữ "(Apple Maps)" trong Cài đặt. Chưa thử trên máy thật.
