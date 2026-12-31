import CoreLocation
import MapLibre
import NavCore
import SwiftUI
import UIKit

/// The phone's main map in both modes (Master, 2026-12-27): a full OpenStreetMap map (OpenFreeMap "liberty" style:
/// roads with names, buildings, water, parks, places; free, no key) drawn by MapLibre, with the route, TomTom's
/// slow/jammed stretches and the destination laid over it. Pan and zoom freely; while riding the map follows the
/// rider with the course up. Names are shown as the map has them locally (Vietnamese in Vietnam). The watch keeps
/// its own simple drawing. Map data © OpenStreetMap contributors, tiles OpenFreeMap.
struct PLNNOsmMapView: View {
    @EnvironmentObject var model: PLNNNavModel
    @State private var follow = true
    /// A place tapped on the map (Master, 2026-12-30): its card, with "Chỉ đường".
    @State private var pick: PLNNMapPick?

    var body: some View {
        PLNNOsmMapRep(route: model.osmTrip?.coords ?? model.shownRoute,
                  jams: model.jams,
                  destination: model.destination?.placemark.coordinate,
                  running: model.running,
                  pickAt: pick?.coord,
                  follow: $follow,
                  onTap: { p in pick = p; if p != nil { lookUp() } })
            .ignoresSafeArea(edges: .horizontal)
            .overlay(alignment: .topTrailing) {
                if !follow {
                    Button { follow = true } label: { Image(systemName: "location.fill") }
                        .buttonStyle(.borderedProminent).padding(8)
                        .accessibilityLabel("Về vị trí của tôi")
                }
            }
            .overlay(alignment: .bottom) {
                if let p = pick { card(p).padding(10).transition(.move(edge: .bottom)) }
            }
    }

    private func card(_ p: PLNNMapPick) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name ?? p.address ?? "Điểm đã chọn").font(.headline).lineLimit(2)
                    if let k = p.kind { Text(k).font(.subheadline).foregroundStyle(.secondary) }
                    if p.name != nil, let a = p.address { Text(a).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                    Text(info(p)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { pick = nil } label: { Image(systemName: "xmark.circle.fill").font(.title2) }
                    .foregroundStyle(.secondary).accessibilityLabel("Đóng")
            }
            HStack {
                Button {
                    let q = p
                    pick = nil
                    Task { await model.go(to: q.coord, name: q.name ?? q.address, start: true) }
                } label: {
                    Label("Chỉ đường", systemImage: "arrow.triangle.turn.up.right.diamond.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.running)
                Button {
                    let q = p
                    pick = nil
                    Task { await model.go(to: q.coord, name: q.name ?? q.address, start: false) }
                } label: { Text("Xem tuyến") }
                .buttonStyle(.bordered)
                .disabled(model.running)
            }
            if model.running { Text("Đang dẫn đường: dừng chuyến hiện tại trước.").font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func info(_ p: PLNNMapPick) -> String {
        var out = String(format: "%.5f, %.5f", p.coord.latitude, p.coord.longitude)
        if let l = model.location {
            let d = l.distance(from: CLLocation(latitude: p.coord.latitude, longitude: p.coord.longitude))
            out = (d < 1000 ? "\(Int(d)) m" : String(format: "%.1f km", d / 1000)) + " theo đường chim bay · " + out
        }
        return out
    }

    /// The address from Apple's reverse geocoder (free), added to the card when it answers.
    private func lookUp() {
        guard let p = pick else { return }
        let c = p.coord
        Task {
            let pm = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.latitude, longitude: c.longitude),
                                                                   preferredLocale: Locale(identifier: "vi_VN")).first
            guard let pm, pick?.coord.latitude == c.latitude, pick?.coord.longitude == c.longitude else { return }
            let parts = [pm.subThoroughfare.map { $0 + " " + (pm.thoroughfare ?? "") } ?? pm.thoroughfare,
                         pm.subLocality, pm.locality ?? pm.subAdministrativeArea, pm.administrativeArea]
            let a = parts.compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !a.isEmpty { pick?.address = a.joined(separator: ", ") }
            if pick?.name == nil, let n = pm.areasOfInterest?.first ?? pm.name, n != pick?.address { pick?.name = n }
        }
    }
}

/// A tapped place: the point (snapped to a named place on the map when one is under the finger), what the map
/// knows about it, and the address once looked up.
struct PLNNMapPick {
    var coord: CLLocationCoordinate2D
    var name: String?
    var kind: String?
    var address: String?

    /// OpenMapTiles' POI classes in Vietnamese (the rest are shown as they are).
    static func kindVi(_ c: String?) -> String? {
        guard let c, !c.isEmpty else { return nil }
        let vi: [String: String] = [
            "restaurant": "Nhà hàng", "fast_food": "Đồ ăn nhanh", "cafe": "Quán cà phê", "bar": "Quán bar",
            "beer": "Quán bia", "fuel": "Cây xăng", "hospital": "Bệnh viện", "doctors": "Phòng khám", "pharmacy": "Nhà thuốc",
            "school": "Trường học", "college": "Trường cao đẳng", "university": "Trường đại học", "bank": "Ngân hàng",
            "atm": "ATM", "lodging": "Khách sạn / nhà nghỉ", "hotel": "Khách sạn", "shop": "Cửa hàng", "grocery": "Tạp hóa",
            "supermarket": "Siêu thị", "convenience": "Cửa hàng tiện lợi", "clothing_store": "Cửa hàng quần áo",
            "mobile_phone": "Cửa hàng điện thoại", "car": "Ô tô", "car_repair": "Sửa xe", "motorcycle": "Xe máy",
            "parking": "Bãi đỗ xe", "bicycle_parking": "Chỗ để xe đạp", "place_of_worship": "Nơi thờ tự",
            "park": "Công viên", "playground": "Sân chơi", "stadium": "Sân vận động", "pitch": "Sân thể thao",
            "museum": "Bảo tàng", "attraction": "Điểm tham quan", "post": "Bưu điện", "police": "Công an",
            "town_hall": "Ủy ban", "bus": "Bến xe buýt", "railway": "Ga tàu", "airport": "Sân bay", "marketplace": "Chợ",
            "cinema": "Rạp chiếu phim", "theatre": "Nhà hát", "library": "Thư viện", "toilets": "Nhà vệ sinh",
            "hairdresser": "Cắt tóc", "laundry": "Giặt là", "office": "Văn phòng", "building": "Tòa nhà",
            "village": "Làng / xã", "town": "Thị trấn", "city": "Thành phố", "suburb": "Phường / khu", "neighbourhood": "Khu phố",
            "primary": "Đường chính", "secondary": "Đường lớn", "tertiary": "Đường", "minor": "Đường nhỏ",
            "service": "Ngõ / hẻm", "trunk": "Quốc lộ", "motorway": "Cao tốc", "path": "Lối đi",
        ]
        return vi[c] ?? c.replacingOccurrences(of: "_", with: " ")
    }
}

/// Where the style comes from: OpenFreeMap's liberty style, saved once with its labels switched to local names
/// (the style prefers English / Latin names, which OpenFreeMap's tiles mostly lack in Vietnam).
enum PLNNOsmStyle {
    static let remote = URL(string: "https://tiles.openfreemap.org/styles/liberty")!
    static var cached: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ofm-liberty-local.json")
    }

    /// The saved style if there is one (refreshed in the background), else the remote one.
    static func url() -> URL {
        Task.detached { await refresh() }
        return FileManager.default.fileExists(atPath: cached.path) ? cached : remote
    }

    static func refresh() async {
        guard let (data, res) = try? await URLSession.shared.data(from: remote),
              (res as? HTTPURLResponse)?.statusCode == 200,
              let out = localNames(data) else { return }
        try? out.write(to: cached, options: .atomic)
    }

    /// Every label that shows a name: the local name first, English only where there is none.
    static func localNames(_ data: Data) -> Data? {
        guard var js = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var layers = js["layers"] as? [[String: Any]] else { return nil }
        for i in layers.indices {
            guard var layout = layers[i]["layout"] as? [String: Any], let tf = layout["text-field"] else { continue }
            let s = (try? JSONSerialization.data(withJSONObject: tf)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
            guard s.contains("\"name") else { continue }
            layout["text-field"] = ["coalesce", ["get", "name"], ["get", "name_en"]] as [Any]
            layers[i]["layout"] = layout
        }
        js["layers"] = layers
        return try? JSONSerialization.data(withJSONObject: js)
    }
}

struct PLNNOsmMapRep: UIViewRepresentable {
    var route: [CLLocationCoordinate2D]
    var jams: [PLNNJam]
    var destination: CLLocationCoordinate2D?
    var running: Bool
    var pickAt: CLLocationCoordinate2D?
    @Binding var follow: Bool
    var onTap: (PLNNMapPick?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MLNMapView {
        let v = MLNMapView(frame: .zero, styleURL: PLNNOsmStyle.url())
        v.delegate = context.coordinator
        v.showsUserLocation = true
        v.logoView.isHidden = true // attribution (©OpenStreetMap) stays
        v.compassView.compassVisibility = .visible
        v.zoomLevel = 15
        v.userTrackingMode = .follow
        // tap a place: its card (a double tap still zooms)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        for g in v.gestureRecognizers ?? [] where (g as? UITapGestureRecognizer)?.numberOfTapsRequired == 2 {
            tap.require(toFail: g)
        }
        v.addGestureRecognizer(tap)
        return v
    }

    func updateUIView(_ v: MLNMapView, context: Context) {
        let c = context.coordinator
        c.parent = self
        c.apply(v)
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: PLNNOsmMapRep
        private var routeSrc: MLNShapeSource?
        private var slowSrc: MLNShapeSource?
        private var jamSrc: MLNShapeSource?
        private var destSrc: MLNShapeSource?
        private var pickSrc: MLNShapeSource?
        private var lastRouteKey = ""
        private var wasRunning = false

        init(_ p: PLNNOsmMapRep) { parent = p }

        func mapView(_ v: MLNMapView, didFinishLoading style: MLNStyle) {
            func line(_ id: String, _ color: UIColor, _ width: Double, casing: Bool) -> MLNShapeSource {
                let src = MLNShapeSource(identifier: id, shape: nil, options: nil)
                style.addSource(src)
                if casing {
                    let c = MLNLineStyleLayer(identifier: id + "-casing", source: src)
                    c.lineColor = NSExpression(forConstantValue: UIColor(white: 0, alpha: 0.45))
                    c.lineWidth = NSExpression(forConstantValue: width + 3)
                    c.lineCap = NSExpression(forConstantValue: "round")
                    c.lineJoin = NSExpression(forConstantValue: "round")
                    style.addLayer(c)
                }
                let l = MLNLineStyleLayer(identifier: id, source: src)
                l.lineColor = NSExpression(forConstantValue: color)
                l.lineWidth = NSExpression(forConstantValue: width)
                l.lineCap = NSExpression(forConstantValue: "round")
                l.lineJoin = NSExpression(forConstantValue: "round")
                style.addLayer(l)
                return src
            }
            routeSrc = line("nn-route", UIColor(red: 0.0, green: 0.62, blue: 0.95, alpha: 1), 7, casing: true)
            slowSrc = line("nn-slow", .orange, 5, casing: false)
            jamSrc = line("nn-jam", .red, 5, casing: false)
            let d = MLNShapeSource(identifier: "nn-dest", shape: nil, options: nil)
            style.addSource(d)
            let dot = MLNCircleStyleLayer(identifier: "nn-dest", source: d)
            dot.circleColor = NSExpression(forConstantValue: UIColor.red)
            dot.circleRadius = NSExpression(forConstantValue: 9)
            dot.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            dot.circleStrokeWidth = NSExpression(forConstantValue: 3)
            style.addLayer(dot)
            destSrc = d
            let pk = MLNShapeSource(identifier: "nn-pick", shape: nil, options: nil)
            style.addSource(pk)
            let pin = MLNCircleStyleLayer(identifier: "nn-pick", source: pk)
            pin.circleColor = NSExpression(forConstantValue: UIColor.systemPurple)
            pin.circleRadius = NSExpression(forConstantValue: 8)
            pin.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
            pin.circleStrokeWidth = NSExpression(forConstantValue: 3)
            style.addLayer(pin)
            pickSrc = pk
            lastRouteKey = ""
            apply(v)
        }

        private func lines(_ list: [[CLLocationCoordinate2D]]) -> MLNShape? {
            let fs: [MLNShape & MLNFeature] = list.filter { $0.count >= 2 }.map { c in
                var c = c
                return MLNPolylineFeature(coordinates: &c, count: UInt(c.count))
            }
            return fs.isEmpty ? nil : MLNShapeCollectionFeature(shapes: fs)
        }

        func apply(_ v: MLNMapView) {
            let p = parent
            routeSrc?.shape = lines([p.route])
            slowSrc?.shape = lines(p.jams.filter { $0.level == 1 }.map(\.coords))
            jamSrc?.shape = lines(p.jams.filter { $0.level == 2 }.map(\.coords))
            if let d = p.destination {
                let f = MLNPointFeature()
                f.coordinate = d
                destSrc?.shape = f
            } else {
                destSrc?.shape = nil
            }
            if let c = p.pickAt {
                let f = MLNPointFeature()
                f.coordinate = c
                pickSrc?.shape = f
            } else {
                pickSrc?.shape = nil
            }
            var fitted = false
            if p.running {
                if !wasRunning {
                    v.zoomLevel = 16.5
                    if !p.follow { DispatchQueue.main.async { p.follow = true } }
                }
            } else {
                // a new route before the trip: show all of it (and stop following until the location button)
                let key = p.route.isEmpty ? "" : "\(p.route.count)-\(p.route[0].latitude)-\(p.route.last!.longitude)"
                if key != lastRouteKey, routeSrc != nil, v.bounds.width > 0 {
                    lastRouteKey = key
                    if p.route.count >= 2 {
                        fitted = true
                        v.contentInset = .zero
                        v.userTrackingMode = .none
                        var c = p.route
                        v.setVisibleCoordinates(&c, count: UInt(c.count),
                                                edgePadding: UIEdgeInsets(top: 50, left: 40, bottom: 50, right: 40),
                                                animated: true)
                        if p.follow { DispatchQueue.main.async { p.follow = false } }
                    }
                }
            }
            // following: while riding course up with the rider low on the screen, else north up
            let want: MLNUserTrackingMode = p.running ? .followWithCourse : .follow
            if !fitted, p.follow, v.userTrackingMode != want {
                v.contentInset = p.running ? UIEdgeInsets(top: v.bounds.height * 0.35, left: 0, bottom: 0, right: 0) : .zero
                v.setUserTrackingMode(want, animated: true, completionHandler: nil)
            }
            wasRunning = p.running
        }

        /// A tap: the named place under the finger (a POI first, else a road or area name), else the bare point;
        /// a tap while a card is open closes it.
        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard g.state == .ended, let v = g.view as? MLNMapView else { return }
            if parent.pickAt != nil { parent.onTap(nil); return }
            let pt = g.location(in: v)
            var best: (d: CGFloat, f: MLNFeature, at: CLLocationCoordinate2D)?
            var road: MLNFeature?
            let r = CGRect(x: pt.x - 22, y: pt.y - 22, width: 44, height: 44)
            for f in v.visibleFeatures(in: r) {
                guard let n = f.attributes["name"] as? String, !n.isEmpty else { continue }
                if let p = f as? MLNPointFeature {
                    let q = v.convert(p.coordinate, toPointTo: v)
                    let d = hypot(q.x - pt.x, q.y - pt.y)
                    if best == nil || d < best!.d { best = (d, f, p.coordinate) }
                } else if road == nil {
                    road = f
                }
            }
            let at = v.convert(pt, toCoordinateFrom: v)
            if let b = best {
                parent.onTap(PLNNMapPick(coord: b.at, name: b.f.attributes["name"] as? String,
                                     kind: PLNNMapPick.kindVi((b.f.attributes["subclass"] ?? b.f.attributes["class"]) as? String)))
            } else if let f = road {
                parent.onTap(PLNNMapPick(coord: at, name: nil,
                                     kind: [f.attributes["name"] as? String,
                                            PLNNMapPick.kindVi(f.attributes["class"] as? String)]
                                         .compactMap { $0 }.joined(separator: " · ")))
            } else {
                parent.onTap(PLNNMapPick(coord: at))
            }
        }

        /// The user moved the map: stop following until the location button.
        func mapView(_ v: MLNMapView, didChange mode: MLNUserTrackingMode, animated: Bool) {
            if mode == .none, parent.follow {
                DispatchQueue.main.async { self.parent.follow = false }
            }
        }

    }
}
