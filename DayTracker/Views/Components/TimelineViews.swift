import SwiftUI
import DayCore

/// One entry in a day's chronological list.
struct TimelineRow: View {
    var item: TimelineItem
    var status: ItemStatus
    var progress: Double = 0
    var onToggleComplete: (() -> Void)?

    private var isCurrent: Bool { status == .current }
    private var isDone: Bool { status == .completed }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            timeColumn
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(item.isCancelled ? Color.secondary.opacity(0.4) : item.color.color)
                .frame(width: Theme.colorBarWidth)
                .frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title.isEmpty ? "Untitled" : item.title)
                        .font(.body.weight(.semibold))
                        .strikethrough(item.isCancelled, color: .secondary)
                        .foregroundStyle(item.isCancelled ? .secondary : .primary)
                        .lineLimit(2)
                    if isCurrent { Pill(text: "Now", tint: item.color.color, filled: true) }
                }
                MetaLine(parts: [item.location, item.subtitle])
                badges
                if isCurrent {
                    ProgressTrack(value: progress, tint: item.color.color, height: 3)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .background(isCurrent ? item.color.color.opacity(0.07) : Color.clear)
        .opacity(isDone ? 0.45 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var timeColumn: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if item.isAllDay {
                Text("All day").font(.subheadline.weight(.medium))
            } else {
                Text(Fmt.time(item.startMinutes)).font(.subheadline.weight(.medium))
                Text(Fmt.time(item.endMinutes)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .frame(width: Theme.timeColumnWidth, alignment: .trailing)
    }

    @ViewBuilder
    private var badges: some View {
        let hasBadges = item.isCancelled || item.isRescheduled || item.isImported || item.subEventCount > 0
        if hasBadges {
            HStack(spacing: 6) {
                if item.isCancelled { Pill(text: "Cancelled", tint: .red) }
                if item.isRescheduled { Pill(text: "Changed", symbol: "arrow.triangle.2.circlepath", tint: .orange) }
                if item.isImported { Pill(text: "Calendar", symbol: "calendar", tint: .secondary) }
                if item.subEventCount > 0 {
                    Pill(text: "\(item.subEventsDone)/\(item.subEventCount)", symbol: "checklist", tint: .secondary)
                }
            }
            .padding(.top, 2)
        }
        if !item.note.isEmpty {
            Text(item.note).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if item.kind == .activity, let onToggleComplete {
            Button(action: onToggleComplete) {
                CheckCircle(isOn: item.isCompleted, tint: item.color.color)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isCompleted ? "Mark as not done" : "Mark as done")
        } else if isDone && !item.isCancelled {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private var accessibilityText: String {
        var s = "\(item.title), \(Fmt.range(item))"
        if !item.location.isEmpty { s += ", \(item.location)" }
        switch status {
        case .current: s += ", happening now"
        case .completed: s += ", finished"
        case .cancelled: s += ", cancelled"
        case .upcoming: break
        }
        return s
    }
}

/// A day's items in a card, with subtle break markers between them.
struct TimelineList: View {
    var timeline: DayTimeline
    var now: Date
    var showGaps = true
    var onSelect: (TimelineItem) -> Void
    var onToggleComplete: ((TimelineItem) -> Void)?

    var body: some View {
        let gaps = showGaps ? Dictionary(ScheduleEngine.gaps(in: timeline, minimum: 10).map { ($0.after.id, $0.minutes) },
                                         uniquingKeysWith: { a, _ in a }) : [:]
        let all = timeline.allDay + timeline.items
        VStack(spacing: 0) {
            ForEach(Array(all.enumerated()), id: \.element.id) { index, item in
                Button {
                    onSelect(item)
                } label: {
                    TimelineRow(item: item, status: item.status(at: now), progress: item.progress(at: now),
                                onToggleComplete: onToggleComplete.map { f in { f(item) } })
                }
                .buttonStyle(.plain)
                if let gap = gaps[item.id], !item.isCancelled {
                    GapMarker(minutes: gap)
                } else if index < all.count - 1 {
                    Divider().padding(.leading, Theme.timeColumnWidth + Theme.Space.l + Theme.Space.m * 2 + Theme.colorBarWidth)
                }
            }
        }
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .strokeBorder(Color.hairline.opacity(0.6), lineWidth: Theme.hairline))
    }
}

struct GapMarker: View {
    var minutes: Int

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Spacer().frame(width: Theme.timeColumnWidth + Theme.Space.l + Theme.Space.m - 6)
            Image(systemName: "cup.and.saucer")
                .imageScale(.small)
            Text("\(Fmt.duration(minutes: minutes)) free")
            Rectangle()
                .fill(Color.hairline.opacity(0.7))
                .frame(height: Theme.hairline)
        }
        .font(.caption)
        .foregroundStyle(.tertiary)
        .padding(.trailing, Theme.Space.l)
        .padding(.vertical, 4)
        .background(Color.subtleFill.opacity(0.35))
        .accessibilityLabel("\(Fmt.duration(minutes: minutes)) break")
    }
}
