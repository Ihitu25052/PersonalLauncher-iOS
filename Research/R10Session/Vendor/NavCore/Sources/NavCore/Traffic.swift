import Foundation

/// Traffic on the OSM route from TomTom (Master, 2026-12-27; a switch and the user's own API key in Settings).
/// OSM has no traffic, so the phone asks TomTom's Flow Segment Data at points along the route (free tier 20,000 a
/// month): each answer is the road segment there with its current and free-flow speed. Slow segments are coloured
/// on the phone's map; heavy ones are handed to Valhalla as places to avoid, and the other route is taken when it is
/// quicker once the jam's delay is counted. TomTom covers Vietnam (not Russia). Twin of tools/reference/traffic.py.
public enum Traffic {
    public static let flowURL = "https://api.tomtom.com/traffic/services/4/flowSegmentData/absolute/10/json"
    public static let sampleEveryM = 400.0, sampleMax = 20
    public static let slow = 0.75, heavy = 0.5

    public struct Flow: Sendable {
        public var ratio: Double
        public var points: [(lat: Double, lon: Double)]
        public var closed: Bool
        public var freeKmh: Double
        public var level: Int { Traffic.level(ratio) }
    }

    static func segLen(_ a: (lat: Double, lon: Double), _ b: (lat: Double, lon: Double)) -> Double {
        let k = cos((a.lat + b.lat) / 2 * .pi / 180)
        return hypot((b.lat - a.lat) * 111195.0, (b.lon - a.lon) * 111195.0 * k)
    }

    /// Points every everyM metres along the route, from skipM on; spread out to maxN on long routes.
    public static func samplePoints(_ route: [(lat: Double, lon: Double)], everyM: Double = sampleEveryM,
                                    maxN: Int = sampleMax, skipM: Double = 0) -> [(lat: Double, lon: Double)] {
        guard route.count >= 2 else { return [] }
        let total = zip(route, route.dropFirst()).reduce(0) { $0 + segLen($1.0, $1.1) }
        let left = total - skipM
        guard left > 0 else { return [] }
        let step = max(everyM, left / Double(maxN))
        var out: [(lat: Double, lon: Double)] = []
        var at = skipM + step / 2, done = 0.0
        func r6(_ v: Double) -> Double { (v * 1e6).rounded() / 1e6 }
        for (a, b) in zip(route, route.dropFirst()) {
            let l = segLen(a, b)
            while l > 0, at <= done + l, out.count < maxN {
                let t = (at - done) / l
                out.append((r6(a.lat + t * (b.lat - a.lat)), r6(a.lon + t * (b.lon - a.lon))))
                at += step
            }
            done += l
        }
        return out
    }

    public static func url(lat: Double, lon: Double, key: String) -> URL? {
        var c = URLComponents(string: flowURL)
        c?.queryItems = [URLQueryItem(name: "point", value: String(format: "%.6f,%.6f", lat, lon)),
                         URLQueryItem(name: "unit", value: "KMPH"), URLQueryItem(name: "key", value: key)]
        return c?.url
    }

    public static func parseFlow(_ data: Data) -> Flow? {
        guard let js = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let f = js["flowSegmentData"] as? [String: Any] else { return nil }
        func num(_ k: String) -> Double? { (f[k] as? Double) ?? (f[k] as? Int).map(Double.init) }
        guard let free = num("freeFlowSpeed"), free > 0 else { return nil }
        let closed = (f["roadClosure"] as? Bool) ?? false
        let cs = ((f["coordinates"] as? [String: Any])?["coordinate"] as? [[String: Any]]) ?? []
        let pts = cs.compactMap { c -> (lat: Double, lon: Double)? in
            guard let a = c["latitude"] as? Double, let b = c["longitude"] as? Double else { return nil }
            return (a, b)
        }
        let ratio = closed ? 0 : max(0, min(1, (num("currentSpeed") ?? 0) / free))
        return Flow(ratio: (ratio * 1000).rounded() / 1000, points: pts, closed: closed, freeKmh: free)
    }

    /// 0 free, 1 slow, 2 jam.
    public static func level(_ ratio: Double) -> Int { ratio < heavy ? 2 : ratio < slow ? 1 : 0 }

    /// Seconds lost on (length m, free km/h, ratio) segments.
    public static func delayS(_ segs: [(lengthM: Double, freeKmh: Double, ratio: Double)]) -> Double {
        var out = 0.0
        for s in segs {
            let v = s.freeKmh / 3.6
            if v <= 0 { continue }
            out += s.lengthM / max(v * max(s.ratio, 0.05), 0.3) - s.lengthM / v
        }
        return (out * 10).rounded() / 10
    }

    public static func length(_ pts: [(lat: Double, lon: Double)]) -> Double {
        zip(pts, pts.dropFirst()).reduce(0) { $0 + segLen($1.0, $1.1) }
    }
}
