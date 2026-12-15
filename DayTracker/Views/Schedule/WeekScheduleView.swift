import SwiftUI
import DayCore

/// Seven-column timetable grid, the classic college week view.
struct WeekScheduleView: View {
    @Environment(Store.self) private var store
    var weekStart: DayKey
    var scope: TimelineScope
    var onSelectItem: (TimelineItem) -> Void
    var onSelectDay: (DayKey) -> Void
    var onSwipe: (Int) -> Void

    @ScaledMetric(relativeTo: .caption) private var hourHeight: CGFloat = 54
    private let labelWidth: CGFloat = 40

    var body: some View {
        let days = (0..<7).map { weekStart.adding(days: $0) }
        let timelines = days.map { store.engine.timeline(on: $0, scope: scope) }
        let range = WeekLayout.hourRange(for: timelines)
        let today = DayKey.today()
        let hasAllDay = timelines.contains { !$0.allDay.isEmpty }

        VStack(spacing: 0) {
            dayHeader(days: days, timelines: timelines, today: today)
            if hasAllDay {
                allDayRow(timelines: timelines)
            }
            Divider()
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    GeometryReader { geo in
                        let colWidth = (geo.size.width - labelWidth) / 7
                        ZStack(alignment: .topLeading) {
                            hourGrid(range: range, width: geo.size.width)
                            ForEach(Array(timelines.enumerated()), id: \.offset) { index, tl in
                                let x = labelWidth + CGFloat(index) * colWidth
                                if !tl.college.isCollegeDay {
                                    Rectangle()
                                        .fill(Color.subtleFill.opacity(0.35))
                                        .frame(width: colWidth, height: CGFloat(range.count - 1) * hourHeight)
                                        .offset(x: x)
                                        .allowsHitTesting(false)
                                }
                                ForEach(WeekLayout.layout(tl.items)) { block in
                                    blockView(block, colWidth: colWidth, range: range)
                                        .offset(x: x + CGFloat(block.column) * colWidth / CGFloat(block.columns),
                                                y: yOffset(minutes: block.item.startMinutes, range: range))
                                }
                            }
                            if let idx = days.firstIndex(of: today) {
                                nowLine(range: range)
                                    .frame(width: colWidth)
                                    .offset(x: labelWidth + CGFloat(idx) * colWidth)
                            }
                        }
                    }
                    .frame(height: CGFloat(range.count - 1) * hourHeight + 12)
                    .padding(.top, 8)
                    .id("grid")
                }
                .onAppear { proxy.scrollTo("grid", anchor: .top) }
            }
        }
        .periodSwipe(onSwipe)
    }

    private func yOffset(minutes: Int, range: ClosedRange<Int>) -> CGFloat {
        CGFloat(minutes - range.lowerBound * 60) / 60 * hourHeight
    }

    private func dayHeader(days: [DayKey], timelines: [DayTimeline], today: DayKey) -> some View {
        HStack(spacing: 0) {
            Spacer().frame(width: labelWidth)
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                let isToday = day == today
                let college = timelines[i].college.isCollegeDay
                Button { onSelectDay(day) } label: {
                    VStack(spacing: 3) {
                        Text(Fmt.weekdayName(day.weekday, style: .short).uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isToday ? Color.accentColor : .secondary)
                        Text("\(day.day)")
                            .font(.callout.weight(isToday ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isToday ? Color.white : Color.primary)
                            .frame(width: 30, height: 30)
                            .background(isToday ? Color.accentColor : Color.clear, in: Circle())
                        Capsule()
                            .fill(college ? Color.accentColor.opacity(0.8) : Color.clear)
                            .frame(width: 14, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(Fmt.longDate(day))\(college ? ", college day" : "")")
            }
        }
        .padding(.vertical, 6)
    }

    private func allDayRow(timelines: [DayTimeline]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text("all-day")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: labelWidth)
            ForEach(Array(timelines.enumerated()), id: \.offset) { _, tl in
                VStack(spacing: 2) {
                    ForEach(tl.allDay.prefix(2)) { item in
                        Button { onSelectItem(item) } label: {
                            Text(item.title)
                                .font(.system(size: 9, weight: .semibold))
                                .lineLimit(1)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(item.color.color.opacity(0.2), in: RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                    }
                    if tl.allDay.count > 2 {
                        Text("+\(tl.allDay.count - 2)").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 1)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 4)
    }

    private func hourGrid(range: ClosedRange<Int>, width: CGFloat) -> some View {
        ForEach(Array(range), id: \.self) { hour in
            HStack(alignment: .center, spacing: 4) {
                Text(hourLabel(hour))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: labelWidth - 6, alignment: .trailing)
                Rectangle().fill(Color.hairline.opacity(0.6)).frame(height: Theme.hairline)
            }
            .frame(width: width, height: 12)
            .offset(y: CGFloat(hour - range.lowerBound) * hourHeight - 6)
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let d = DayKey(year: 2001, month: 1, day: 1).date(minutes: (hour % 24) * 60)
        return d.formatted(.dateTime.hour())
    }

    private func blockView(_ block: WeekLayout.Block, colWidth: CGFloat, range: ClosedRange<Int>) -> some View {
        let item = block.item
        let height = max(18, CGFloat(min(item.endMinutes, range.upperBound * 60) - item.startMinutes) / 60 * hourHeight - 2)
        let width = colWidth / CGFloat(block.columns) - 2
        let tint = item.color.color
        return Button { onSelectItem(item) } label: {
            HStack(spacing: 0) {
                Rectangle().fill(item.isCancelled ? Color.secondary : tint).frame(width: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(height > 50 ? 3 : 1)
                        .strikethrough(item.isCancelled)
                    if height > 44 {
                        Text(Fmt.time(item.startMinutes))
                            .font(.system(size: 9))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    if height > 66, !item.location.isEmpty {
                        Text(item.location)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
                Spacer(minLength: 0)
            }
            .frame(width: max(8, width), height: height, alignment: .topLeading)
            .background(tint.opacity(item.isCancelled ? 0.06 : 0.16))
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .opacity(item.isCancelled ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .padding(.leading, 1)
        .accessibilityLabel("\(item.title), \(Fmt.shortDate(item.day)), \(Fmt.range(item))\(item.isCancelled ? ", cancelled" : "")")
    }

    private func nowLine(range: ClosedRange<Int>) -> some View {
        TimelineView(.everyMinute) { ctx in
            let m = Fmt.minutes(of: ctx.date)
            if m >= range.lowerBound * 60 && m <= range.upperBound * 60 {
                HStack(spacing: 0) {
                    Circle().fill(Color.red).frame(width: 7, height: 7)
                    Rectangle().fill(Color.red).frame(height: 1.5)
                }
                .offset(x: -3, y: yOffset(minutes: m, range: range) - 3.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}
