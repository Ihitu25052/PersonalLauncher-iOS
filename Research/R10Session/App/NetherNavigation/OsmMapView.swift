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

    var body: some View {
        PLNNOsmMapRep(route: model.osmTrip?.coords ?? model.shownRoute,
                  jams: model.jams,
                  destination: model.destination?.placemark.coordinate,
                  running: model.running,
                  follow: $follow)
            .ignoresSafeArea(edges: .horizontal)
            .overlay(alignment: .topTrailing) {
                if !follow {
                    Button { follow = true } label: { Image(systemName: "location.fill") }
                        .buttonStyle(.borderedProminent).padding(8)
                        .accessibilityLabel("Về vị trí của tôi")
                }
            }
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
    @Binding var follow: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MLNMapView {
        let v = MLNMapView(frame: .zero, styleURL: PLNNOsmStyle.url())
        v.delegate = context.coordinator
        v.showsUserLocation = true
        v.logoView.isHidden = true // attribution (©OpenStreetMap) stays
        v.compassView.compassVisibility = .visible
        v.zoomLevel = 15
        v.userTrackingMode = .follow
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

        /// The user moved the map: stop following until the location button.
        func mapView(_ v: MLNMapView, didChange mode: MLNUserTrackingMode, animated: Bool) {
            if mode == .none, parent.follow {
                DispatchQueue.main.async { self.parent.follow = false }
            }
        }

    }
}
