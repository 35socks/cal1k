import SwiftUI
import DayCore

/// Everything outside college: rehearsals, gigs, sessions, trips — whatever
/// their visibility setting.
struct ActivitiesView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var scope: ActivitiesListModel.Scope = .upcoming
    @State private var search = ""
    @State private var category: ActivityCategory?
    @State private var includeImported = true
    @State private var path: [ActivitiesListModel.Entry] = []

    var body: some View {
        NavigationStack(path: $path) {
            let groups = ActivitiesListModel.groups(engine: store.engine, scope: scope, search: search,
                                                    category: category, includeImported: includeImported)
            List {
                Section {
                    Picker("Show", selection: $scope) {
                        ForEach(ActivitiesListModel.Scope.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            NavigationLink(value: entry) {
                                ActivityListRow(activity: entry.activity, day: entry.day)
                            }
                            .swipeActions(edge: .leading) {
                                let done = entry.activity.isCompleted(on: entry.day)
                                Button {
                                    store.setActivityCompleted(entry.activity.id, occurrence: entry.day, !done)
                                } label: {
                                    Label(done ? "Not done" : "Done", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                                }
                                .tint(.green)
                            }
                            .swipeActions(edge: .trailing) {
                                if !entry.activity.isImported {
                                    Button(role: .destructive) {
                                        store.deleteActivity(entry.activity.id)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    Button {
                                        store.duplicateActivity(entry.activity.id)
                                    } label: {
                                        Label("Duplicate", systemImage: "plus.square.on.square")
                                    }
                                    .tint(.indigo)
                                }
                            }
                        }
                    } header: {
                        Text(Fmt.relativeDay(group.day))
                    }
                }
            }
            .groupedListStyle()
            .overlay {
                if groups.isEmpty { emptyState }
            }
            .searchable(text: $search, prompt: "Search activities")
            .navigationTitle("Activities")
            .navigationDestination(for: ActivitiesListModel.Entry.self) { entry in
                ActivityDetailView(activityID: entry.activity.id, occurrence: entry.day)
            }
            .toolbar {
                ToolbarItem(placement: .trailingBar) {
                    Menu {
                        Picker("Category", selection: $category) {
                            Text("All categories").tag(ActivityCategory?.none)
                            ForEach(ActivityCategory.allCases) { c in
                                Label(c.title, systemImage: c.symbol).tag(ActivityCategory?.some(c))
                            }
                        }
                        Toggle("Calendar events", isOn: $includeImported)
                    } label: {
                        Image(systemName: category == nil && includeImported
                              ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Filter")
                }
                ToolbarItem(placement: .trailingBar) {
                    Button {
                        router.sheet = .newActivity(.today())
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New activity")
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !search.isEmpty {
            ContentUnavailableView.search(text: search)
        } else if scope == .past {
            ContentUnavailableView("No past activities", systemImage: "clock.arrow.circlepath",
                                   description: Text("Finished activities will show up here."))
        } else {
            ContentUnavailableView {
                Label("No activities yet", systemImage: "music.note.list")
            } description: {
                Text("Rehearsals, gigs, studio sessions and plans outside college live here, separate from your timetable.")
            } actions: {
                Button("Add activity") { router.sheet = .newActivity(.today()) }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

struct ActivityListRow: View {
    @Environment(Store.self) private var store
    var activity: ActivitySpec
    var day: DayKey

    var body: some View {
        let subs = store.engine.subEvents(forActivity: activity.id, occurrence: day)
        let done = activity.isCompleted(on: day)
        HStack(spacing: Theme.Space.m) {
            ItemGlyph(symbol: activity.isImported ? "calendar" : activity.category.symbol, color: activity.color)
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.title)
                    .font(.body.weight(.medium))
                    .strikethrough(done, color: .secondary)
                    .foregroundStyle(done ? .secondary : .primary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(activity.isAllDay ? "All day" : Fmt.range(activity.startMinutes, activity.endMinutes))
                        .monospacedDigit()
                    if !activity.location.isEmpty {
                        Text("·")
                        Text(activity.location).lineLimit(1)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Label(activity.visibility.title, systemImage: activity.visibility.symbol)
                    if activity.recurrence != .none {
                        Label(activity.recurrence.title, systemImage: "repeat")
                    }
                    if !subs.isEmpty {
                        Label("\(subs.filter(\.isCompleted).count)/\(subs.count)", systemImage: "checklist")
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .labelStyle(TightLabelStyle())
            }
        }
        .padding(.vertical, 2)
        .opacity(done ? 0.6 : 1)
    }
}
