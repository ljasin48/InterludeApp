import XCTest
@testable import Interlude

final class InterludeScheduleTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testTwentyMinuteMarksRepeatThroughTheNextDay() {
        let marks = InterludeSchedule.dailyMarks(intervalMinutes: 20, startMinute: 0)
        XCTAssertEqual(marks?.count, 3)
        XCTAssertEqual(Set(marks?.map(\.minute) ?? []), [0, 20, 40])
        XCTAssertTrue(marks?.allSatisfy { $0.hour == nil } ?? false)
    }

    func testAlignedFireUsesTheIntervalGrid() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 5))!
        let next = InterludeSchedule.nextAlignedFire(
            startMinute: 0,
            intervalMinutes: 20,
            after: date,
            calendar: calendar
        )
        let expected = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 10, minute: 20))!
        XCTAssertEqual(next, expected)
        XCTAssertEqual(InterludeSchedule.soonest(
            InterludeSchedule.dailyMarks(intervalMinutes: 20, startMinute: 0)!,
            after: date,
            calendar: calendar
        ), expected)
    }

    func testUpcomingFiresCrossMidnight() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 23, minute: 50))!
        let fires = InterludeSchedule.upcomingFires(
            startMinute: 0,
            intervalMinutes: 20,
            after: date,
            count: 4,
            calendar: calendar
        )
        XCTAssertEqual(fires.count, 4)
        XCTAssertEqual(calendar.component(.day, from: fires[0]), 20)
        XCTAssertEqual(calendar.component(.hour, from: fires[0]), 0)
        XCTAssertEqual(calendar.component(.minute, from: fires[0]), 0)
        XCTAssertEqual(calendar.component(.minute, from: fires[1]), 20)
    }

    func testSnoozeForTodayEndsAtNextLocalMidnight() {
        var interlude = SavedInterlude(
            name: "Look away",
            symbolName: "eye",
            tint: DaylightTheme.sky,
            tintName: "sky",
            repeatMinutes: 20
        )
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21, minute: 15))!
        interlude.snooze(.restOfToday, at: evening, calendar: calendar)
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 0, minute: 0))!
        XCTAssertEqual(interlude.snoozedUntil, midnight)
        XCTAssertTrue(interlude.isSnoozed(at: evening))
        XCTAssertTrue(interlude.isSnoozedForRestOfToday(at: evening, calendar: calendar))
        XCTAssertFalse(interlude.isSnoozed(at: midnight))
        XCTAssertTrue(interlude.shouldNotify(at: midnight))
    }

    func testLegacyFifteenMinuteSnoozeStillSuppressesUntilItEnds() {
        var interlude = SavedInterlude(
            name: "Look away",
            symbolName: "eye",
            tint: DaylightTheme.sky,
            tintName: "sky",
            repeatMinutes: 20
        )
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9, minute: 0))!
        interlude.snooze(for: 15, at: start)
        XCTAssertTrue(interlude.isSnoozed(at: start.addingTimeInterval(14 * 60)))
        XCTAssertFalse(interlude.isSnoozed(at: start.addingTimeInterval(15 * 60)))
        XCTAssertFalse(interlude.isSnoozedForRestOfToday(at: start, calendar: calendar))
    }

    func testHourSnoozeLastsOneHour() {
        var interlude = SavedInterlude(
            name: "Look away",
            symbolName: "eye",
            tint: DaylightTheme.sky,
            tintName: "sky",
            repeatMinutes: 20
        )
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        interlude.snooze(.oneHour, at: start)
        XCTAssertEqual(interlude.snoozedUntil, start.addingTimeInterval(3600))
    }
}
