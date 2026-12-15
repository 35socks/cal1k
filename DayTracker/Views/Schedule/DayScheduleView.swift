import SwiftUI
import DayCore

/// One day: status, timeline, day note and the day's checklist.
struct DayScheduleView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var day: DayKey
    var scope: TimelineScope
    var onSwipe: (Int) -> Void

    @State private var checklistDraft: SubEventSpec?
    @State private var note = ""
    @FocusState private var noteFocused: Bool

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let tl = store.engine.timeline(on: day, scope: scope)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    statusCard(tl)
                    if tl.isEmpty {
                        empty(tl)
                    } else {
                        TimelineList(timeline: tl, now: ctx.date, showGaps: store.settings.showBreaksInTimeline,
                                     onSelect: { router.show($0) },
                                     onToggleComplete: { item in
                                         store.setActivityCompleted(item.sourceID, occurrence: item.occurrenceDay, !item.isCompleted)
                                     })
                    }
                    if tl.hiddenCount > 0 && scope == .main {
                        Label("\(tl.hiddenCount) hidden activit\(tl.hiddenCount == 1 ? "y" : "ies") — show them from the ••• menu",
                              systemImage: "eye.slash")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    let checklist = store.engine.standaloneSubEvents(on: day)
                    if checklist.isEmpty {
                        Button {
                            checklistDraft = SubEventSpec(day: day, sortIndex: store.nextSortIndex(parent: nil, day: day))
                        } label: {
                            Label("Add a checklist item for this day", systemImage: "checklist")
                                .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, Theme.Space.xs)
                    } else {
                        ChecklistSection(day: day, items: checklist, startExpanded: true) { checklistDraft = $0 }
                    }
                    noteCard
                }
                .padding(Theme.Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .periodSwipe(onSwipe)
        .sheet(item: $checklistDraft) { draft in
            SubEventEditorView(draft: draft, isNew: !store.data.subEvents.contains { $0.id == draft.id })
        }
        .onAppear { note = store.dayNote(day) }
        .onChange(of: day) { oldDay, newDay in
            if note != store.dayNote(oldDay) { store.setDayNote(oldDay, note) }
            note = store.dayNote(newDay)
        }
        .onChange(of: noteFocused) { _, focused in
            if !focused, note != store.dayNote(day) { store.setDayNote(day, note) }
        }
    }

    private func statusCard(_ tl: DayTimeline) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: tl.college.isCollegeDay ? "graduationcap.fill" : "sun.max")
                .font(.title3)
                .foregroundStyle(tl.college.isCollegeDay ? Color.accentColor : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(tl.college.label).font(.subheadline.weight(.semibold))
                Text(summaryText(tl)).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                DayOverrideMenu(day: day, status: tl.college)
            } label: {
                Text("Change").font(.subheadline.weight(.medium))
            }
        }
        .card(padding: Theme.Space.m)
    }

    private func summaryText(_ tl: DayTimeline) -> String {
        let classes = tl.classCount
        let acts = tl.activeItems.filter { $0.kind == .activity }.count + tl.allDay.count
        var parts: [String] = []
        if classes > 0 { parts.append("\(classes) class\(classes == 1 ? "" : "es")") }
        if acts > 0 { parts.append("\(acts) activit\(acts == 1 ? "y" : "ies")") }
        if let first = tl.activeItems.first, let last = tl.activeItems.max(by: { $0.endMinutes < $1.endMinutes }) {
            parts.append("\(Fmt.time(first.startMinutes))–\(Fmt.time(last.endMinutes))")
        }
        return parts.isEmpty ? "Nothing scheduled" : parts.joined(separator: " · ")
    }

    private func empty(_ tl: DayTimeline) -> some View {
        VStack(spacing: Theme.Space.s) {
            Text(tl.college.isCollegeDay ? "No classes" : "Nothing planned").font(.headline)
            Text(tl.college.isCollegeDay ? "Nothing on the timetable for this day." : "A free day.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Add activity") { router.sheet = .newActivity(day) }
                .buttonStyle(.bordered)
                .padding(.top, Theme.Space.xs)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.l)
        .card()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("Day note").sectionLabelStyle()
            TextField("Anything to remember about this day", text: $note, axis: .vertical)
                .lineLimit(1...6)
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
        }
        .card()
    }
}
