import CoreLocation
import NavCore
import SwiftUI

/// OSM mode's map on the phone (Master, 2026-12-27): the same OpenStreetMap roads the watch draws (major roads
/// amber, streets grey, alleys dark), the route in cyan, the destination and the rider. Heading-up while riding,
/// north-up otherwise; pinch to zoom. No map pictures are downloaded: the roads are the vector tiles already
/// fetched for the watch. Map data © OpenStreetMap contributors.
struct PLNNOsmMapView: View {
    @EnvironmentObject var model: PLNNNavModel
    /// metres per point
    @State private var mPerPt = 1.6
    @State private var pinchStart: Double?

    var body: some View {
        Canvas { ctx, size in draw(ctx, size) }
            .background(Color(red: 0.11, green: 0.13, blue: 0.16))
            .gesture(MagnificationGesture()
                .onChanged { v in
                    if pinchStart == nil { pinchStart = mPerPt }
                    mPerPt = min(12, max(0.25, (pinchStart ?? mPerPt) / Double(v)))
                }
                .onEnded { _ in pinchStart = nil })
            .overlay(alignment: .bottomLeading) {
                Text("© OpenStreetMap").font(.caption2).foregroundStyle(.secondary).padding(6)
            }
            .overlay(alignment: .topTrailing) {
                VStack(spacing: 8) {
                    Button { mPerPt = max(0.25, mPerPt / 1.6) } label: { Image(systemName: "plus") }
                    Button { mPerPt = min(12, mPerPt * 1.6) } label: { Image(systemName: "minus") }
                }
                .buttonStyle(.bordered).padding(8)
            }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let here = model.location?.coordinate
        var origin: (lat: Double, lon: Double)? = model.mapOrigin
        if origin == nil, let h = here { origin = (lat: h.latitude, lon: h.longitude) }
        if origin == nil, let f = model.osmTrip?.coords.first { origin = (lat: f.latitude, lon: f.longitude) }
        guard let o = origin else { return }
        func enu(_ lat: Double, _ lon: Double) -> (x: Double, y: Double) { Osm.enu(lat, lon, o.lat, o.lon) }
        // centre: the rider, else the middle of the route
        var centre = (x: 0.0, y: 0.0)
        if let h = here {
            centre = enu(h.latitude, h.longitude)
        } else if let c = model.osmTrip?.coords, !c.isEmpty {
            let m = c[c.count / 2]
            centre = enu(m.latitude, m.longitude)
        }
        // heading-up while moving on a trip, north-up otherwise
        var turn = 0.0
        if model.running, let l = model.location, l.course >= 0, l.speed > 1.5 { turn = l.course * .pi / 180 }
        let cs = cos(turn), sn = sin(turn)
        let cx = size.width / 2, cy = model.running ? size.height * 0.68 : size.height / 2
        func pt(_ p: (x: Double, y: Double)) -> CGPoint {
            let dx = p.x - centre.x, dy = p.y - centre.y
            let rx = dx * cs - dy * sn, ry = dx * sn + dy * cs
            return CGPoint(x: cx + rx / mPerPt, y: cy - ry / mPerPt)
        }
        let reach = Double(max(size.width, size.height)) * mPerPt
        func near(_ p: (x: Double, y: Double)) -> Bool { abs(p.x - centre.x) < reach && abs(p.y - centre.y) < reach }
        func path(_ pts: [(x: Double, y: Double)]) -> Path {
            var p = Path()
            for (i, q) in pts.enumerated() {
                if i == 0 { p.move(to: pt(q)) } else { p.addLine(to: pt(q)) }
            }
            return p
        }
        // roads: casings first, then fills, minor classes under major ones
        let k = 1.6 / mPerPt
        let style: [(fill: Color, w: Double)] = [
            (Color(red: 0.93, green: 0.69, blue: 0.25), 7), (Color(white: 0.62), 5), (Color(white: 0.38), 3),
        ]
        var lines = model.mapLines.filter { $0.pts.contains(where: near) }
        lines.sort { $0.cls > $1.cls }
        for pass in 0..<2 {
            for ln in lines {
                let st = style[min(2, max(0, ln.cls))]
                let w = max(1, st.w * k)
                let p = path(ln.pts)
                if pass == 0 {
                    ctx.stroke(p, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: w + 2, lineCap: .round,
                                                                                    lineJoin: .round))
                } else {
                    ctx.stroke(p, with: .color(st.fill), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
                }
            }
        }
        // the route (OSM mode's own; the Google mode's route ahead)
        let route: [CLLocationCoordinate2D] = model.osmTrip?.coords ?? model.shownRoute
        if route.count >= 2 {
            let p = path(route.map { enu($0.latitude, $0.longitude) })
            ctx.stroke(p, with: .color(.black.opacity(0.6)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            ctx.stroke(p, with: .color(.cyan), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
        // TomTom traffic: slow orange, jammed red, over the route
        for j in model.jams where j.coords.count >= 2 {
            let p = path(j.coords.map { enu($0.latitude, $0.longitude) })
            ctx.stroke(p, with: .color(j.level == 2 ? .red : .orange),
                       style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
        if let d = model.destination?.placemark.coordinate {
            let q = pt(enu(d.latitude, d.longitude))
            ctx.fill(Path(ellipseIn: CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)), with: .color(.red))
            ctx.stroke(Path(ellipseIn: CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)), with: .color(.white),
                       lineWidth: 3)
        }
        // the rider: an arrow along the course (up when the map turns with it)
        if let h = here {
            let q = pt(enu(h.latitude, h.longitude))
            let course = (model.location?.course ?? -1) >= 0 ? model.location!.course * .pi / 180 : 0
            let a = course - turn
            func at(_ r: Double, _ ang: Double) -> CGPoint {
                CGPoint(x: q.x + r * sin(a + ang), y: q.y - r * cos(a + ang))
            }
            var arrow = Path()
            arrow.move(to: at(14, 0))
            arrow.addLine(to: at(11, 2.5))
            arrow.addLine(to: at(4, .pi))
            arrow.addLine(to: at(11, -2.5))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(.blue))
            ctx.stroke(arrow, with: .color(.white), lineWidth: 2.5)
        }
    }
}
