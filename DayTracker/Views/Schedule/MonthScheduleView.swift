import SwiftUI
import DayCore

/// Month overview: college days marked with a bar, activities as dots.
struct MonthScheduleView: View {
    @Environment(Store.self) private var store
    var month: DayKey
    var scope: TimelineScope
    var onSelectDay: (DayKey) -> Void
    var onSwipe: (Int) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let firstWeekday = store.settings.college.firstWeekday
        let gridStart = month.startOfWeek(firstWeekday: firstWeekday)
        let weeks = Int(ceil(Double(month.ordinal - gridStart.ordinal + month.daysInMonth) / 7))
        let today = DayKey.today()

        ScrollView {
            VStack(spacing: Theme.Space.l) {
                VStack(spacing: Theme.Space.s) {
                    HStack(spacing: 0) {
                        ForEach(Fmt.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { wd in
                            Text(Fmt.weekdayName(wd, style: .short).uppercased())
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(0..<(weeks * 7), id: \.self) { i in
                            let day = gridStart.adding(days: i)
                            cell(day, inMonth: day.month == month.month, isToday: day == today)
                        }
                    }
                }
                .card(padding: Theme.Space.m)

                legend
                monthStats
            }
            .padding(Theme.Space.l)
        }
        .periodSwipe(onSwipe)
    }

    private func cell(_ day: DayKey, inMonth: Bool, isToday: Bool) -> some View {
        let tl = store.engine.timeline(on: day, scope: scope)
        let dots = Array((tl.allDay + tl.items).filter { $0.kind == .activity }.prefix(3))
        let college = tl.college.isCollegeDay && tl.classCount > 0
        return Button { onSelectDay(day) } label: {
            VStack(spacing: 4) {
                Text("\(day.day)")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.white : (inMonth ? Color.primary : Color.secondary.opacity(0.5)))
                    .frame(width: 30, height: 30)
                    .background(isToday ? Color.accentColor : Color.clear, in: Circle())
                Capsule()
                    .fill(college ? Color.accentColor.opacity(inMonth ? 0.85 : 0.3) : Color.clear)
                    .frame(width: 16, height: 3)
                HStack(spacing: 2) {
                    ForEach(dots) { d in
                        Circle().fill(d.color.color.opacity(inMonth ? 1 : 0.4)).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility(day, tl: tl))
    }

    private func accessibility(_ day: DayKey, tl: DayTimeline) -> String {
        var s = Fmt.longDate(day)
        if tl.college.isCollegeDay { s += ", college day, \(tl.classCount) classes" }
        let acts = (tl.allDay + tl.items).filter { $0.kind == .activity }.count
        if acts > 0 { s += ", \(acts) activities" }
        return s
    }

    private var legend: some View {
        HStack(spacing: Theme.Space.l) {
            HStack(spacing: 6) {
                Capsule().fill(Color.accentColor).frame(width: 16, height: 3)
                Text("College day")
            }
            HStack(spacing: 6) {
                Circle().fill(Color.secondary).frame(width: 5, height: 5)
                Text("Activity")
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Theme.Space.xs)
    }

    private var monthStats: some View {
        let days = (0..<month.daysInMonth).map { month.adding(days: $0) }
        let timelines = days.map { store.engine.timeline(on: $0, scope: scope) }
        let collegeDays = timelines.filter { $0.college.isCollegeDay && $0.classCount > 0 }.count
        let classes = timelines.reduce(0) { $0 + $1.classCount }
        let activities = timelines.reduce(0) { $0 + ($1.allDay + $1.items).filter { $0.kind == .activity }.count }
        let cancelled = timelines.reduce(0) { $0 + $1.items.filter(\.isCancelled).count }
        return HStack(spacing: 0) {
            stat("\(collegeDays)", "College days")
            Divider().frame(height: 32)
            stat("\(classes)", "Classes")
            Divider().frame(height: 32)
            stat("\(activities)", "Activities")
            if cancelled > 0 {
                Divider().frame(height: 32)
                stat("\(cancelled)", "Cancelled")
            }
        }
        .card(padding: Theme.Space.m)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
