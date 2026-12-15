import XCTest
@testable import DayCore

final class DayKeyTests: XCTestCase {
    func testOrdinalRoundTrip() {
        let d = DayKey(year: 2026, month: 12, day: 15)
        XCTAssertEqual(DayKey(ordinal: d.ordinal), d)
        XCTAssertEqual(DayKey(year: 1970, month: 1, day: 1).ordinal, 0)
        XCTAssertEqual(DayKey(year: 2000, month: 3, day: 1).ordinal - DayKey(year: 2000, month: 2, day: 28).ordinal, 2)
    }

    func testWeekday() {
        // 15 December 2026 is a Tuesday (weekday 3).
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 15).weekday, 3)
        XCTAssertEqual(DayKey(year: 1970, month: 1, day: 1).weekday, 5)
        XCTAssertEqual(DayKey(year: 2024, month: 2, day: 29).weekday, 5)
    }

    func testStringParsing() {
        XCTAssertEqual(DayKey(string: "2026-01-05"), DayKey(year: 2026, month: 1, day: 5))
        XCTAssertNil(DayKey(string: "2026-13-05"))
        XCTAssertEqual(DayKey(year: 2026, month: 1, day: 5).string, "2026-01-05")
    }

    func testMonthArithmetic() {
        let jan31 = DayKey(year: 2026, month: 1, day: 31)
        XCTAssertNil(jan31.adding(months: 1))
        XCTAssertEqual(jan31.adding(months: 2), DayKey(year: 2026, month: 3, day: 31))
        XCTAssertEqual(DayKey(year: 2026, month: 11, day: 15).adding(months: 3), DayKey(year: 2027, month: 2, day: 15))
        XCTAssertEqual(DayKey(year: 2026, month: 1, day: 15).adding(months: -1), DayKey(year: 2025, month: 12, day: 15))
    }

    func testStartOfWeek() {
        let tue = DayKey(year: 2026, month: 12, day: 15)
        XCTAssertEqual(tue.startOfWeek(firstWeekday: 2), DayKey(year: 2026, month: 12, day: 14))
        XCTAssertEqual(tue.startOfWeek(firstWeekday: 1), DayKey(year: 2026, month: 12, day: 13))
    }

    func testDSTDates() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        // Clocks go forward at 01:00 on 29 March 2026.
        let day = DayKey(year: 2026, month: 3, day: 29)
        let nine = day.date(minutes: 9 * 60, calendar: cal)
        XCTAssertEqual(cal.component(.hour, from: nine), 9)
        let start = day.startDate(calendar: cal)
        XCTAssertEqual(nine.timeIntervalSince(start), 8 * 3600) // one hour skipped
        // Same wall-clock time a week earlier and later.
        XCTAssertEqual(cal.component(.hour, from: day.adding(days: 7).date(minutes: 540, calendar: cal)), 9)
    }

    func testCodable() throws {
        let d = DayKey(year: 2026, month: 2, day: 3)
        let data = try JSONEncoder().encode([d])
        XCTAssertEqual(String(data: data, encoding: .utf8), "[\"2026-02-03\"]")
        XCTAssertEqual(try JSONDecoder().decode([DayKey].self, from: data), [d])
    }
}

final class ScheduleEngineTests: XCTestCase {
    let monday = DayKey(year: 2026, month: 12, day: 14)
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    func sampleData() -> ScheduleData {
        let theory = ClassSpec(title: "Music Theory", subject: "Theory", weekdays: [2], startMinutes: 540, endMinutes: 630, room: "B12", anchorDay: monday)
        let live = ClassSpec(title: "Live Performance", subject: "Performance", weekdays: [2], startMinutes: 645, endMinutes: 735, room: "Hall", anchorDay: monday)
        let prod = ClassSpec(title: "Music Production", subject: "Production", weekdays: [2, 4], startMinutes: 780, endMinutes: 870, room: "Studio 2", anchorDay: monday)
        return ScheduleData(classes: [theory, live, prod])
    }

    func testCollegeDayTimeline() {
        let engine = ScheduleEngine(data: sampleData(), calendar: cal)
        let tl = engine.timeline(on: monday)
        XCTAssertTrue(tl.college.isCollegeDay)
        XCTAssertEqual(tl.items.map(\.title), ["Music Theory", "Live Performance", "Music Production"])
        // Wednesday only has production.
        XCTAssertEqual(engine.timeline(on: monday.adding(days: 2)).items.map(\.title), ["Music Production"])
        // Populates future weeks automatically.
        XCTAssertEqual(engine.timeline(on: monday.adding(days: 7 * 30)).items.count, 3)
        // Saturday isn't a college day.
        XCTAssertFalse(engine.timeline(on: monday.adding(days: 5)).college.isCollegeDay)
    }

    func testFortnightly() {
        var data = sampleData()
        data.classes[0].intervalWeeks = 2
        let engine = ScheduleEngine(data: data, calendar: cal)
        XCTAssertTrue(engine.recurs(data.classes[0], on: monday))
        XCTAssertFalse(engine.recurs(data.classes[0], on: monday.adding(days: 7)))
        XCTAssertTrue(engine.recurs(data.classes[0], on: monday.adding(days: 14)))
        XCTAssertTrue(engine.recurs(data.classes[0], on: monday.adding(days: -14)))
        XCTAssertFalse(engine.recurs(data.classes[0], on: monday.adding(days: -7)))
    }

    func testStartAndEndDates() {
        var data = sampleData()
        data.classes[0].startDay = monday.adding(days: 7)
        data.classes[0].endDay = monday.adding(days: 21)
        let engine = ScheduleEngine(data: data, calendar: cal)
        XCTAssertFalse(engine.recurs(data.classes[0], on: monday))
        XCTAssertTrue(engine.recurs(data.classes[0], on: monday.adding(days: 21)))
        XCTAssertFalse(engine.recurs(data.classes[0], on: monday.adding(days: 28)))
    }

    func testCancelledException() {
        var data = sampleData()
        data.exceptions = [ClassExceptionSpec(sessionID: data.classes[1].id, originalDay: monday, isCancelled: true)]
        let engine = ScheduleEngine(data: data, calendar: cal)
        let tl = engine.timeline(on: monday)
        XCTAssertEqual(tl.items.count, 3)
        XCTAssertTrue(tl.items[1].isCancelled)
        XCTAssertEqual(tl.activeItems.count, 2)
        // The recurring entry is untouched the next week.
        XCTAssertFalse(engine.timeline(on: monday.adding(days: 7)).items[1].isCancelled)
    }

    func testRescheduleToAnotherDay() {
        var data = sampleData()
        let id = data.classes[0].id
        data.exceptions = [ClassExceptionSpec(sessionID: id, originalDay: monday, newDay: monday.adding(days: 1),
                                              newStartMinutes: 600, newEndMinutes: 690, newRoom: "Lab 3")]
        let engine = ScheduleEngine(data: data, calendar: cal)
        XCTAssertEqual(engine.timeline(on: monday).items.map(\.title), ["Live Performance", "Music Production"])
        let tue = engine.timeline(on: monday.adding(days: 1)).items
        XCTAssertEqual(tue.count, 1)
        XCTAssertEqual(tue[0].location, "Lab 3")
        XCTAssertEqual(tue[0].startMinutes, 600)
        XCTAssertEqual(tue[0].occurrenceDay, monday)
        XCTAssertTrue(tue[0].isRescheduled)
    }

    func testMovedOntoNonCollegeDayStillShows() {
        var data = sampleData()
        let id = data.classes[0].id
        let saturday = monday.adding(days: 5)
        data.exceptions = [ClassExceptionSpec(sessionID: id, originalDay: monday, newDay: saturday)]
        let engine = ScheduleEngine(data: data, calendar: cal)
        XCTAssertEqual(engine.timeline(on: saturday).items.map(\.title), ["Music Theory"])
    }

    func testOverridesAndBreaks() {
        var data = sampleData()
        data.dayOverrides = [DayOverrideSpec(day: monday, isCollegeDay: false)]
        data.breaks = [BreakSpec(name: "Winter break", startDay: monday.adding(days: 7), endDay: monday.adding(days: 20))]
        data.dayOverrides.append(DayOverrideSpec(day: monday.adding(days: 5), isCollegeDay: true))
        let engine = ScheduleEngine(data: data, calendar: cal)
        XCTAssertFalse(engine.timeline(on: monday).college.isCollegeDay)
        XCTAssertTrue(engine.timeline(on: monday).items.isEmpty)
        XCTAssertEqual(engine.collegeStatus(on: monday.adding(days: 9)).reason, .collegeBreak("Winter break"))
        XCTAssertTrue(engine.collegeStatus(on: monday.adding(days: 21)).isCollegeDay)
        XCTAssertEqual(engine.collegeStatus(on: monday.adding(days: 5)).reason, .overriddenOn)
        data.college.collegeModeEnabled = false
        XCTAssertFalse(ScheduleEngine(data: data, calendar: cal).collegeStatus(on: monday.adding(days: 28)).isCollegeDay)
    }

    func testVisibilityRules() {
        var data = sampleData()
        let rehearsal = ActivitySpec(title: "Band rehearsal", day: monday, startMinutes: 19 * 60, endMinutes: 21 * 60,
                                     category: .rehearsal, visibility: .personal, recurrence: .weekly)
        let dentist = ActivitySpec(title: "Dentist", day: monday, startMinutes: 16 * 60, endMinutes: 16 * 60 + 30,
                                   category: .personal, visibility: .everywhere)
        let secret = ActivitySpec(title: "Plan surprise", day: monday.adding(days: 5), startMinutes: 600, endMinutes: 660,
                                  visibility: .activitiesOnly)
        data.activities = [rehearsal, dentist, secret]
        let engine = ScheduleEngine(data: data, calendar: cal)

        // College day: rehearsal hidden, dentist shown.
        let mon = engine.timeline(on: monday)
        XCTAssertFalse(mon.items.contains { $0.title == "Band rehearsal" })
        XCTAssertTrue(mon.items.contains { $0.title == "Dentist" })
        XCTAssertEqual(mon.hiddenCount, 1)
        XCTAssertTrue(engine.timeline(on: monday, scope: .everything).items.contains { $0.title == "Band rehearsal" })

        // Rehearsal recurs on a Monday that is overridden to a day off → visible.
        data.dayOverrides = [DayOverrideSpec(day: monday.adding(days: 7), isCollegeDay: false)]
        let engine2 = ScheduleEngine(data: data, calendar: cal)
        let off = engine2.timeline(on: monday.adding(days: 7))
        XCTAssertEqual(off.items.map(\.title), ["Band rehearsal"])

        // Activities-only never shows on the main timeline.
        let sat = engine.timeline(on: monday.adding(days: 5))
        XCTAssertTrue(sat.items.isEmpty)
        XCTAssertEqual(sat.hiddenCount, 1)
    }

    func testActivityRecurrence() {
        let base = ActivitySpec(title: "x", day: monday)
        let engine = ScheduleEngine(data: ScheduleData(), calendar: cal)
        var a = base
        a.recurrence = .fortnightly
        XCTAssertTrue(engine.occurs(a, on: monday.adding(days: 28)))
        XCTAssertFalse(engine.occurs(a, on: monday.adding(days: 21)))
        XCTAssertFalse(engine.occurs(a, on: monday.adding(days: -14)))
        a.recurrenceEnd = monday.adding(days: 20)
        XCTAssertFalse(engine.occurs(a, on: monday.adding(days: 28)))
        var m = base
        m.day = DayKey(year: 2026, month: 1, day: 31)
        m.recurrence = .monthly
        XCTAssertTrue(engine.occurs(m, on: DayKey(year: 2026, month: 3, day: 31)))
        XCTAssertFalse(engine.occurs(m, on: DayKey(year: 2026, month: 2, day: 28)))
        XCTAssertEqual(engine.nextOccurrence(of: m, onOrAfter: DayKey(year: 2026, month: 2, day: 1)), DayKey(year: 2026, month: 3, day: 31))
        XCTAssertEqual(engine.lastOccurrence(of: m, onOrBefore: DayKey(year: 2026, month: 3, day: 30)), DayKey(year: 2026, month: 1, day: 31))
    }

    func testMultiDayAllDay() {
        let trip = ActivitySpec(title: "Tour", day: monday, isAllDay: true, endDay: monday.adding(days: 2),
                                category: .travel, visibility: .everywhere, completedDays: [monday])
        let engine = ScheduleEngine(data: ScheduleData(activities: [trip]), calendar: cal)
        XCTAssertEqual(engine.timeline(on: monday.adding(days: 2)).allDay.count, 1)
        XCTAssertTrue(engine.timeline(on: monday.adding(days: 2)).allDay[0].isCompleted)
        XCTAssertEqual(engine.timeline(on: monday.adding(days: 2)).allDay[0].occurrenceDay, monday)
        XCTAssertTrue(engine.timeline(on: monday.adding(days: 3)).allDay.isEmpty)
    }

    func testNowState() {
        let engine = ScheduleEngine(data: sampleData(), calendar: cal)
        let tl = engine.timeline(on: monday)
        let at = monday.date(minutes: 600, calendar: cal) // 10:00
        let now = engine.nowState(for: tl, at: at)
        XCTAssertEqual(now.current?.title, "Music Theory")
        XCTAssertEqual(now.next?.title, "Live Performance")
        XCTAssertEqual(now.completedCount, 0)
        let between = engine.nowState(for: tl, at: monday.date(minutes: 635, calendar: cal))
        XCTAssertNil(between.current)
        XCTAssertEqual(between.next?.title, "Live Performance")
        XCTAssertEqual(between.completedCount, 1)
        let after = engine.nowState(for: tl, at: monday.date(minutes: 900, calendar: cal))
        XCTAssertTrue(after.isDayOver)
        XCTAssertEqual(after.dayProgress, 1)
        // Looking ahead after the day: Wednesday's production class.
        XCTAssertEqual(engine.nextItem(after: monday.date(minutes: 900, calendar: cal))?.day, monday.adding(days: 2))
    }

    func testGapsAndOvernight() {
        let gig = ActivitySpec(title: "Gig", day: monday, startMinutes: 22 * 60, endMinutes: 60, visibility: .everywhere)
        let engine = ScheduleEngine(data: ScheduleData(activities: [gig]), calendar: cal)
        let item = engine.timeline(on: monday).items[0]
        XCTAssertEqual(item.endMinutes, 1500)
        XCTAssertEqual(item.durationMinutes, 180)
        XCTAssertEqual(cal.component(.day, from: item.end(calendar: cal)), 15)
        let gaps = ScheduleEngine.gaps(in: ScheduleEngine(data: sampleData(), calendar: cal).timeline(on: monday), minimum: 10)
        XCTAssertEqual(gaps.map(\.minutes), [15, 45])
    }

    func testSubEvents() {
        let gig = ActivitySpec(title: "Gig", day: monday.adding(days: 5), startMinutes: 19 * 60, endMinutes: 23 * 60)
        let subs = [
            SubEventSpec(title: "Soundcheck", parentID: gig.id, day: gig.day, minutes: 16 * 60),
            SubEventSpec(title: "Pack equipment", parentID: gig.id, day: gig.day, minutes: 12 * 60, isCompleted: true),
            SubEventSpec(title: "Buy strings", day: monday),
        ]
        let engine = ScheduleEngine(data: ScheduleData(activities: [gig], subEvents: subs), calendar: cal)
        XCTAssertEqual(engine.subEvents(forActivity: gig.id, occurrence: gig.day).map(\.title), ["Pack equipment", "Soundcheck"])
        XCTAssertEqual(engine.standaloneSubEvents(on: monday).map(\.title), ["Buy strings"])
        let item = engine.timeline(on: gig.day, scope: .everything).items[0]
        XCTAssertEqual(item.subEventCount, 2)
        XCTAssertEqual(item.subEventsDone, 1)
        // Sub-events never become timeline items.
        XCTAssertEqual(engine.timeline(on: gig.day, scope: .everything).items.count, 1)
    }

    func testDeepLinks() {
        let id = UUID()
        for link in [DeepLink.today, .day(monday), .classOccurrence(id, monday), .activity(id, nil), .activity(id, monday)] {
            XCTAssertEqual(DeepLink(url: link.url), link)
        }
    }

    func testSnapshotCodable() throws {
        var data = sampleData()
        data.activities = [ActivitySpec(title: "Gig", day: monday)]
        let snap = WidgetSnapshot(data: data, preferences: WidgetPreferences(), userName: "")
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let back = try dec.decode(WidgetSnapshot.self, from: enc.encode(snap))
        XCTAssertEqual(back.data, data)
    }

    func testProvisioningProfileGroups() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key>
        <array><string>group.com.calendar1000.daytracker.ABCDE12345</string></array>
        </dict></dict></plist>
        """
        var blob = Data([0x30, 0x82, 0x01, 0x00])
        blob.append(Data(xml.utf8))
        blob.append(Data([0x00, 0xA0, 0x82]))
        XCTAssertEqual(ProvisioningProfile.appGroups(fromProfileData: blob), ["group.com.calendar1000.daytracker.ABCDE12345"])
        XCTAssertEqual(ProvisioningProfile.appGroups(fromProfileData: Data("nothing".utf8)), [])
    }

    func testAppGroupResolution() {
        let configured = "group.com.calendar1000.daytracker"
        // Signer renamed the group: use the renamed one.
        let renamed = "group.com.calendar1000.daytracker.ABCDE12345"
        XCTAssertEqual(SharedConfig.resolveAppGroup(configured: configured, provisioned: ["group.other", renamed],
                                                    isReachable: { $0 == renamed }), renamed)
        // Configured one works: keep it.
        XCTAssertEqual(SharedConfig.resolveAppGroup(configured: configured, provisioned: [renamed],
                                                    isReachable: { _ in true }), configured)
        // Nothing reachable: prefer the similar provisioned name.
        XCTAssertEqual(SharedConfig.resolveAppGroup(configured: configured, provisioned: ["group.other", renamed],
                                                    isReachable: { _ in false }), renamed)
    }
}
