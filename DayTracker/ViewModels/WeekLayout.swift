import Foundation
import DayCore

/// Positions timed items in a day column, side by side where they overlap.
enum WeekLayout {
    struct Block: Identifiable {
        let item: TimelineItem
        let column: Int
        let columns: Int
        var id: String { item.id }
    }

    static func layout(_ items: [TimelineItem]) -> [Block] {
        let sorted = items.filter { !$0.isAllDay }.sorted(by: ScheduleEngine.order)
        var blocks: [Block] = []
        var cluster: [(TimelineItem, Int)] = []
        var columnEnds: [Int] = []
        var clusterEnd = Int.min

        func flush() {
            let count = max(1, columnEnds.count)
            blocks += cluster.map { Block(item: $0.0, column: $0.1, columns: count) }
            cluster.removeAll()
            columnEnds.removeAll()
        }

        for item in sorted {
            if !cluster.isEmpty, item.startMinutes >= clusterEnd {
                flush()
                clusterEnd = Int.min
            }
            let col = columnEnds.firstIndex { $0 <= item.startMinutes } ?? columnEnds.count
            if col == columnEnds.count { columnEnds.append(item.endMinutes) } else { columnEnds[col] = item.endMinutes }
            cluster.append((item, col))
            clusterEnd = max(clusterEnd, item.endMinutes)
        }
        if !cluster.isEmpty { flush() }
        return blocks
    }

    /// Visible hour range for a set of days: at least 08–18, expanded to fit.
    static func hourRange(for timelines: [DayTimeline]) -> ClosedRange<Int> {
        let timed = timelines.flatMap(\.items)
        let minStart = timed.map(\.startMinutes).min().map { $0 / 60 } ?? 8
        let maxEnd = timed.map { min(1440, $0.endMinutes) }.max().map { ($0 + 59) / 60 } ?? 18
        let lo = max(0, min(8, minStart))
        let hi = min(24, max(18, maxEnd))
        return lo...max(lo + 1, hi)
    }
}
