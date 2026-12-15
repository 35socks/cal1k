import WidgetKit
import SwiftUI
import DayCore

@main
struct DayTrackerWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedConfig.widgetKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Your current class, what's next and the rest of the day.")
        .supportedFamilies(Self.families)
    }

    static var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: DayEntry

    var body: some View {
        switch entry.kind {
        case .needsSetup:
            MessageView(symbol: "calendar.badge.plus", title: "Open Day Tracker",
                        message: "Add your timetable to see it here.")
                .widgetURL(DeepLink.today.url)
        case .noSharedData:
            MessageView(symbol: "exclamationmark.triangle", title: "Can't read schedule",
                        message: "No App Group in this install. See Day Tracker › Settings › Widgets.")
                .widgetURL(DeepLink.today.url)
        case .ready:
            switch family {
            case .systemSmall: SmallView(entry: entry)
            case .systemMedium: MediumView(entry: entry)
            case .systemLarge, .systemExtraLarge: LargeView(entry: entry)
            #if os(iOS)
            case .accessoryRectangular: RectangularView(entry: entry)
            case .accessoryInline: InlineView(entry: entry)
            #endif
            default: SmallView(entry: entry)
            }
        }
    }
}

// MARK: - Building blocks

private struct DateBadge: View {
    var entry: DayEntry

    var body: some View {
        HStack(spacing: 4) {
            Text(entry.isPreviewOfNextDay ? "TOMORROW" : Fmt.weekdayName(entry.day.weekday, style: .short).uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(entry.accent.color)
            if !entry.isPreviewOfNextDay {
                Text("\(entry.day.day)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: entry.college.isCollegeDay ? "graduationcap.fill" : "sun.max.fill")
                .font(.caption2)
                .foregroundStyle(entry.college.isCollegeDay ? entry.accent.color : Color.secondary)
                .accessibilityLabel(entry.college.label)
        }
    }
}

private struct ColorBar: View {
    var color: ColorTag
    var height: CGFloat? = nil

    var body: some View {
        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
            .fill(color.color)
            .frame(width: 3, height: height)
    }
}

private struct LiveProgress: View {
    var item: TimelineItem

    var body: some View {
        let s = item.start(), e = item.end()
        if e > s {
            ProgressView(timerInterval: s...e, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(item.color.color)
        }
    }
}

private struct MessageView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.accentColor)
            Spacer(minLength: 0)
            Text(title).font(.headline)
            Text(message).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private func placeAndTime(_ item: TimelineItem) -> String {
    let time = item.isAllDay ? "All day" : Fmt.time(item.startMinutes)
    return item.location.isEmpty ? time : "\(time) · \(item.location)"
}

private func emptyTitle(_ entry: DayEntry) -> String {
    if entry.now.isDayOver { return entry.college.isCollegeDay ? "College done" : "All done" }
    return entry.college.isCollegeDay ? "No classes" : "Nothing planned"
}

// MARK: - Small

private struct SmallView: View {
    var entry: DayEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DateBadge(entry: entry)
            Spacer(minLength: 6)
            if let current = entry.current {
                Text("NOW").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text(current.title).font(.headline).lineLimit(2).minimumScaleFactor(0.85)
                Text("until \(Fmt.time(current.endMinutes))" + (current.location.isEmpty ? "" : " · \(current.location)"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                LiveProgress(item: current).padding(.top, 4)
            } else if let next = entry.next {
                Text(entry.isPreviewOfNextDay ? "FIRST" : "NEXT").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text(next.title).font(.headline).lineLimit(2).minimumScaleFactor(0.85)
                Text(placeAndTime(next)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if !entry.isPreviewOfNextDay {
                    Text(next.start(), style: .relative)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(next.color.color)
                        .lineLimit(1)
                }
            } else {
                Text(emptyTitle(entry)).font(.headline)
                if let later = entry.later {
                    Text("Next: \(later.title)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Text("\(Fmt.relativeDay(later.day, today: entry.day)) \(Fmt.time(later.startMinutes))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            if entry.current != nil, let next = entry.next {
                HStack(spacing: 6) {
                    ColorBar(color: next.color, height: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(next.title).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(placeAndTime(next)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .widgetURL(link)
    }

    private var link: URL {
        if let item = entry.current ?? entry.next { return DeepLink.forItem(item).url }
        return DeepLink.day(entry.day).url
    }
}

// MARK: - Medium

private struct MediumView: View {
    var entry: DayEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                DateBadge(entry: entry)
                Spacer(minLength: 6)
                hero
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                Text(entry.current == nil ? "LATER" : "UP NEXT")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                let list = Array(entry.upcoming.dropFirst(entry.current == nil && entry.next != nil ? 1 : 0).prefix(2))
                if list.isEmpty {
                    Text(entry.current != nil ? "Last one today" : "Nothing else")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(list) { item in
                        Link(destination: DeepLink.forItem(item).url) {
                            HStack(spacing: 6) {
                                ColorBar(color: item.color, height: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).font(.caption.weight(.semibold)).lineLimit(1)
                                    Text(placeAndTime(item)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                if entry.now.totalCount > 0 && !entry.isPreviewOfNextDay {
                    Text("\(entry.now.completedCount)/\(entry.now.totalCount) done")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .widgetURL(DeepLink.day(entry.day).url)
    }

    @ViewBuilder
    private var hero: some View {
        if let current = entry.current {
            Link(destination: DeepLink.forItem(current).url) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("NOW").font(.caption2.weight(.semibold)).foregroundStyle(current.color.color)
                    Text(current.title).font(.headline).lineLimit(2)
                    Text("\(Fmt.range(current))" + (current.location.isEmpty ? "" : " · \(current.location)"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    LiveProgress(item: current).padding(.top, 2)
                    HStack(spacing: 3) {
                        Text(timerInterval: entry.date...max(entry.date, current.end()), countsDown: true)
                            .monospacedDigit()
                            .frame(maxWidth: 60, alignment: .leading)
                        Text("left")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(current.color.color)
                }
            }
        } else if let next = entry.next {
            Link(destination: DeepLink.forItem(next).url) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.isPreviewOfNextDay ? "FIRST TOMORROW" : "NEXT")
                        .font(.caption2.weight(.semibold)).foregroundStyle(next.color.color)
                    Text(next.title).font(.headline).lineLimit(2)
                    Text(placeAndTime(next)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if !entry.isPreviewOfNextDay {
                        HStack(spacing: 3) {
                            Text("Starts")
                            Text(next.start(), style: .relative)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(next.color.color)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(emptyTitle(entry)).font(.headline)
                if let later = entry.later {
                    Text("Next: \(later.title)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Text("\(Fmt.relativeDay(later.day, today: entry.day)) at \(Fmt.time(later.startMinutes))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Large

private struct LargeView: View {
    var entry: DayEntry

    var body: some View {
        let shown = rows
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.isPreviewOfNextDay ? "Tomorrow" : Fmt.weekdayName(entry.day.weekday))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(entry.accent.color)
                        .textCase(.uppercase)
                    Text(Fmt.dayMonth(entry.day)).font(.title3.weight(.bold))
                }
                Spacer()
                Text(entry.college.label)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .foregroundStyle(entry.college.isCollegeDay ? entry.accent.color : Color.secondary)
                    .background((entry.college.isCollegeDay ? entry.accent.color : Color.secondary).opacity(0.12), in: Capsule())
            }

            if entry.now.totalCount > 0 && !entry.isPreviewOfNextDay {
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: entry.now.dayProgress).progressViewStyle(.linear).tint(entry.accent.color)
                    Text(dayProgressText).font(.caption2).foregroundStyle(.secondary)
                }
            }

            if shown.isEmpty {
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text(emptyTitle(entry)).font(.headline)
                    if let later = entry.later {
                        Text("Next: \(later.title) · \(Fmt.relativeDay(later.day, today: entry.day)) \(Fmt.time(later.startMinutes))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            } else {
                VStack(spacing: 0) {
                    ForEach(shown) { item in
                        Link(destination: DeepLink.forItem(item).url) {
                            LargeRow(item: item, status: entry.status(of: item), date: entry.date)
                        }
                    }
                }
                if hiddenCount > 0 {
                    Text("+\(hiddenCount) more").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(DeepLink.day(entry.day).url)
    }

    private var allRows: [TimelineItem] {
        let timed = entry.items.filter { entry.showCompleted || entry.status(of: $0) != .completed }
        return entry.allDay + timed
    }

    /// Fit about seven rows, keeping the current item in view.
    private var rows: [TimelineItem] {
        let all = allRows
        guard all.count > 7 else { return all }
        let anchor = all.firstIndex { entry.status(of: $0) == .current || entry.status(of: $0) == .upcoming } ?? 0
        let start = max(0, min(anchor - 1, all.count - 7))
        return Array(all[start..<start + 7])
    }

    private var hiddenCount: Int { allRows.count - rows.count }

    private var dayProgressText: String {
        let n = entry.now
        if n.isDayOver { return "All \(n.totalCount) done" }
        var s = "\(n.completedCount) of \(n.totalCount) done"
        if let end = n.dayEnd { s += " · finishes \(Fmt.time(end))" }
        return s
    }
}

private struct LargeRow: View {
    var item: TimelineItem
    var status: ItemStatus
    var date: Date

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(item.isAllDay ? "All day" : Fmt.time(item.startMinutes)).font(.caption.weight(.semibold))
                if !item.isAllDay {
                    Text(Fmt.time(item.endMinutes)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .frame(width: 44, alignment: .trailing)
            ColorBar(color: item.isCancelled ? .graphite : item.color, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(item.isCancelled)
                    .lineLimit(1)
                Text(item.isCancelled ? "Cancelled" : [item.location, item.subtitle].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(item.isCancelled ? Color.red : Color.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if status == .current {
                Text("NOW")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(item.color.color, in: Capsule())
            } else if status == .completed {
                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(status == .current ? item.color.color.opacity(0.1) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .opacity(status == .completed || status == .cancelled ? 0.45 : 1)
    }
}

// MARK: - Lock Screen

#if os(iOS)
private struct RectangularView: View {
    var entry: DayEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let item = entry.current {
                Text("Now · until \(Fmt.time(item.endMinutes))").font(.caption2)
                Text(item.title).font(.headline).lineLimit(1)
                Text(item.location).font(.caption2).lineLimit(1)
            } else if let item = entry.next {
                Text(entry.isPreviewOfNextDay ? "Tomorrow" : "Next · \(Fmt.time(item.startMinutes))").font(.caption2)
                Text(item.title).font(.headline).lineLimit(1)
                Text(placeAndTime(item)).font(.caption2).lineLimit(1)
            } else {
                Text(Fmt.weekdayName(entry.day.weekday)).font(.caption2)
                Text(emptyTitle(entry)).font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL((entry.current ?? entry.next).map { DeepLink.forItem($0).url } ?? DeepLink.today.url)
    }
}

private struct InlineView: View {
    var entry: DayEntry

    var body: some View {
        if let item = entry.current {
            Text("\(item.title) · until \(Fmt.time(item.endMinutes))")
        } else if let item = entry.next {
            Text("\(item.title) · \(Fmt.time(item.startMinutes))")
        } else {
            Text(emptyTitle(entry))
        }
    }
}
#endif
