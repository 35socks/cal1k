import SwiftUI
import DayCore

/// Standalone sub-events for a day ("Buy strings", "Email tutor"). Collapsed
/// by default so it never competes with the timetable.
struct ChecklistSection: View {
    @Environment(Store.self) private var store
    var day: DayKey
    var items: [SubEventSpec]
    var startExpanded = false
    var onEdit: (SubEventSpec) -> Void

    @State private var expanded: Bool?

    var body: some View {
        if !items.isEmpty {
            let isOpen = expanded ?? (startExpanded || items.count <= 3)
            let done = items.filter(\.isCompleted).count
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.snappy) { expanded = !isOpen }
                } label: {
                    HStack {
                        Label("Checklist", systemImage: "checklist").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(done) of \(items.count)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                    }
                    .padding(Theme.Space.l)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Collapses the checklist" : "Expands the checklist")

                if isOpen {
                    Divider()
                    ForEach(items) { item in
                        SubEventRow(item: item, onEdit: { onEdit(item) })
                            .padding(.horizontal, Theme.Space.l)
                        if item.id != items.last?.id { Divider().padding(.leading, 50) }
                    }
                    Button {
                        onEdit(SubEventSpec(day: day, sortIndex: store.nextSortIndex(parent: nil, day: day)))
                    } label: {
                        Label("Add item", systemImage: "plus")
                            .font(.subheadline)
                            .padding(Theme.Space.l)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
            }
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Color.hairline.opacity(0.6), lineWidth: Theme.hairline))
        }
    }
}

/// A sub-event with a completion checkbox. Tap the text to edit.
struct SubEventRow: View {
    @Environment(Store.self) private var store
    var item: SubEventSpec
    var tint: Color = .accentColor
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                store.toggleSubEvent(item.id)
            } label: {
                CheckCircle(isOn: item.isCompleted, tint: tint)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: item.isCompleted)
            .accessibilityLabel(item.isCompleted ? "Mark \(item.title) as not done" : "Mark \(item.title) as done")

            Button(action: onEdit) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    if let m = item.minutes {
                        Text(Fmt.time(m))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title.isEmpty ? "Untitled" : item.title)
                            .strikethrough(item.isCompleted, color: .secondary)
                            .foregroundStyle(item.isCompleted ? .secondary : .primary)
                        if !item.notes.isEmpty {
                            Text(item.notes).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    if item.remind && !item.isCompleted {
                        Image(systemName: "bell").font(.caption).foregroundStyle(.tertiary)
                            .accessibilityLabel("Reminder on")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, Theme.Space.m)
    }
}
