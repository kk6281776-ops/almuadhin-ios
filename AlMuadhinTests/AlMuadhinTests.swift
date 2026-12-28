import XCTest
@testable import AlMuadhin

final class AlMuadhinTests: XCTestCase {
    func testJeddahTimesReasonable() {
        var s = WidgetSnapshot()
        let tz = TimeZone(identifier: "Asia/Riyadh")!
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let day = cal.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        let t = DayTimes.compute(snapshot: s, on: day)
        XCTAssertEqual(t.minutes.count, 6)
        XCTAssertTrue(t.minutes[0] < t.minutes[1] && t.minutes[1] < t.minutes[2])
        XCTAssertTrue(t.minutes[2] < t.minutes[3] && t.minutes[3] < t.minutes[4])
        XCTAssertTrue(t.minutes[4] < t.minutes[5])
        // مغرب جدة أواخر ديسمبر حول 17:50
        XCTAssertTrue(abs(t.minutes[4] - (17 * 60 + 50)) <= 15)
    }
    func testHijriRoundTrip() {
        let h = Hijri.fromGregorian(year: 2026, month: 12, day: 28)
        let g = Hijri.toGregorian(year: h.0, month0: h.1, day: h.2)
        XCTAssertEqual(g.0, 2026); XCTAssertEqual(g.1, 11); XCTAssertEqual(g.2, 28)
    }
    func testQiblaFromJeddah() {
        let b = PrayerCalc.qiblaBearing(lat: 21.4858, lng: 39.1925)
        XCTAssertTrue(b > 85 && b < 100) // جدة غرب مكة تقريبًا: شرق مائل شمال
    }
    func testNoHijriNewYearOccasion() {
        XCTAssertNil(Hijri.occasion(month0: 0, day: 1))
    }
}
