import XCTest
@testable import NavCore

final class TrafficTests: XCTestCase {
    func testSamples() {
        let route: [(lat: Double, lon: Double)] = [(21.0, 105.0), (21.0 + 2000 / 111195.0, 105.0)]
        let pts = Traffic.samplePoints(route)
        XCTAssertEqual(pts.count, 5)
        XCTAssertEqual((pts[0].lat - 21.0) * 111195.0, 200, accuracy: 1)
        XCTAssertEqual(Traffic.samplePoints([(21.0, 105.0), (21.5, 105.0)]).count, Traffic.sampleMax)
        XCTAssertEqual(Traffic.samplePoints(route, skipM: 1500).count, 1)
        XCTAssertTrue(Traffic.samplePoints([(21.0, 105.0)]).isEmpty)
    }

    func testFlow() {
        var js = """
        {"flowSegmentData":{"currentSpeed":12,"freeFlowSpeed":40,"roadClosure":false,
         "coordinates":{"coordinate":[{"latitude":21.0,"longitude":105.0},{"latitude":21.001,"longitude":105.0}]}}}
        """
        let f = Traffic.parseFlow(Data(js.utf8))!
        XCTAssertEqual(f.ratio, 0.3)
        XCTAssertEqual(f.points.count, 2)
        XCTAssertEqual(f.freeKmh, 40)
        XCTAssertEqual(f.level, 2)
        XCTAssertEqual(Traffic.level(0.6), 1)
        XCTAssertEqual(Traffic.level(0.9), 0)
        js = js.replacingOccurrences(of: "\"roadClosure\":false", with: "\"roadClosure\":true")
        XCTAssertEqual(Traffic.parseFlow(Data(js.utf8))?.ratio, 0)
        XCTAssertNil(Traffic.parseFlow(Data("{}".utf8)))
        XCTAssertTrue(Traffic.url(lat: 21, lon: 105, key: "k")!.absoluteString.contains("point=21.000000,105.000000"))
    }

    func testDelay() {
        XCTAssertEqual(Traffic.delayS([(1000, 36, 0.5)]), 100)
        XCTAssertEqual(Traffic.delayS([(1000, 36, 1.0)]), 0)
    }
}
