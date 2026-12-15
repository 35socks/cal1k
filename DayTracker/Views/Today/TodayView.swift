import SwiftUI
import DayCore

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var checklistDraft: SubEventSpec?
    @State private var completionTick = 0

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let summary = TodaySummary(engine: store.engine, now: context.date)
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.xl) {
                        TodayHeader(summary: summary, userName: store.settings.userName)
                        if !store.hasTimetable && !store.settings.hasSeenWelcome {
                            SetupCard()
                        }
                        content(summary)
                        if let hidden = summary.hiddenText {
                            Button {
                                router.tab = .activities
                            } label: {
                                Label(hidden, systemImage: "eye.slash")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                        }
                        ChecklistSection(day: summary.day, items: summary.checklist) { draft in
                            checklistDraft = draft
                        }
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.bottom, Theme.Space.xxl)
                    .animation(.snappy, value: store.revision)
                }
                .background(Color.appBackground)
                .refreshable { store.refreshForNewDay() }
                .toolbar { toolbar(summary) }
            }
            .inlineNavigationTitle()
            .sheet(item: $checklistDraft) { draft in
                SubEventEditorView(draft: draft, isNew: store.data.subEvents.contains { $0.id == draft.id } == false)
            }
            .sensoryFeedback(.success, trigger: completionTick)
        }
    }

    @ViewBuilder
    private func content(_ summary: TodaySummary) -> some View {
        if summary.timeline.isEmpty {
            EmptyDayCard(summary: summary)
        } else {
            NowCard(summary: summary)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    Text(summary.isCollegeDay ? "Timetable" : "Your day").sectionLabelStyle()
                    Spacer()
                    if let left = summary.timeLeftInDay, !summary.now.isDayOver {
                        Text("\(Fmt.duration(left)) to go")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, Theme.Space.xs)
                TimelineList(timeline: summary.timeline, now: summary.date, showGaps: store.settings.showBreaksInTimeline,
                             onSelect: { router.show($0) },
                             onToggleComplete: { item in
                                 store.setActivityCompleted(item.sourceID, occurrence: item.occurrenceDay, !item.isCompleted)
                                 completionTick += 1
                             })
            }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ summary: TodaySummary) -> some ToolbarContent {
        ToolbarItem(placement: .trailingBar) {
            Menu {
                DayOverrideMenu(day: summary.day, status: summary.timeline.college)
                Divider()
                Button {
                    router.sheet = .timetable
                } label: {
                    Label("Edit timetable", systemImage: "tablecells")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Day options")
        }
        ToolbarItem(placement: .trailingBar) {
            Menu {
                Button {
                    router.sheet = .newActivity(summary.day)
                } label: {
                    Label("New activity", systemImage: "plus.circle")
                }
                Button {
                    router.sheet = .newClass(weekday: summary.day.weekday)
                } label: {
                    Label("New class", systemImage: "graduationcap")
                }
                Button {
                    checklistDraft = SubEventSpec(day: summary.day, sortIndex: store.nextSortIndex(parent: nil, day: summary.day))
                } label: {
                    Label("Checklist item", systemImage: "checklist")
                }
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Add")
        }
    }
}

/// Menu items to switch a day between college / not college / automatic.
struct DayOverrideMenu: View {
    @Environment(Store.self) private var store
    var day: DayKey
    var status: CollegeDayStatus

    var body: some View {
        if status.isCollegeDay {
            Button {
                store.setCollegeOverride(day, isCollegeDay: false)
            } label: {
                Label("Not attending college", systemImage: "moon.zzz")
            }
        } else {
            Button {
                store.setCollegeOverride(day, isCollegeDay: true)
            } label: {
                Label("Make it a college day", systemImage: "graduationcap")
            }
        }
        if status.isManual {
            Button {
                store.setCollegeOverride(day, isCollegeDay: nil)
            } label: {
                Label("Use automatic schedule", systemImage: "arrow.uturn.backward")
            }
        }
    }
}

// MARK: - Header

struct TodayHeader: View {
    var summary: TodaySummary
    var userName: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.weekdayName(summary.day.weekday))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .textCase(.uppercase)
                    .tracking(0.6)
                Text(Fmt.dayMonth(summary.day) + " " + String(summary.day.year))
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: Theme.Space.s) {
                Text(Fmt.greeting(at: summary.date, name: userName))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                CollegeStatusPill(status: summary.timeline.college)
            }
            if let text = summary.progressText {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressTrack(value: summary.now.dayProgress, tint: .accentColor, height: 4)
                    Text(text).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, Theme.Space.xs)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, Theme.Space.s)
    }
}

struct CollegeStatusPill: View {
    var status: CollegeDayStatus

    var body: some View {
        Pill(text: status.label,
             symbol: status.isCollegeDay ? "graduationcap.fill" : "sun.max",
             tint: status.isCollegeDay ? .accentColor : .secondary)
            .accessibilityLabel(status.label)
    }
}

// MARK: - Hero card

struct NowCard: View {
    @Environment(Router.self) private var router
    var summary: TodaySummary

    var body: some View {
        if let current = summary.now.current {
            Button { router.show(current) } label: { currentCard(current) }
                .buttonStyle(.plain)
        } else if let next = summary.now.next {
            Button { router.show(next) } label: { nextCard(next) }
                .buttonStyle(.plain)
        } else if summary.now.isDayOver {
            dayDoneCard
        }
    }

    private func currentCard(_ item: TimelineItem) -> some View {
        let end = item.end()
        let remaining = end.timeIntervalSince(summary.date)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: 6) {
                Circle().fill(item.color.color).frame(width: 8, height: 8)
                Text("Now").sectionLabelStyle()
                Spacer()
                Text("\(Fmt.duration(remaining)) left")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(item.color.color)
            }
            itemDetails(item)
            ProgressTrack(value: item.progress(at: summary.date), tint: item.color.color, height: 6)
            HStack {
                Text(Fmt.time(item.startMinutes))
                Spacer()
                Text("Ends \(Fmt.time(item.endMinutes))")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            if let next = summary.now.next {
                Divider()
                nextLine(next)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows details")
    }

    private func nextCard(_ item: TimelineItem) -> some View {
        let until = item.start().timeIntervalSince(summary.date)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: 6) {
                Circle().strokeBorder(item.color.color, lineWidth: 2).frame(width: 8, height: 8)
                Text(summary.now.completedCount == 0 ? "First up" : "Up next").sectionLabelStyle()
                Spacer()
                Text("in \(Fmt.duration(until))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(item.color.color)
            }
            itemDetails(item)
            if summary.now.upcoming.count > 1 {
                Divider()
                nextLine(summary.now.upcoming[1], label: "Then")
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func itemDetails(_ item: TimelineItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.title2.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.l) {
                if !item.location.isEmpty {
                    Label(item.location, systemImage: "mappin.and.ellipse")
                }
                Label(Fmt.range(item), systemImage: "clock")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .labelStyle(TightLabelStyle())
            let extra = [item.subtitle, item.detail].filter { !$0.isEmpty && $0 != item.location }.joined(separator: " · ")
            if !extra.isEmpty {
                Text(extra).font(.subheadline).foregroundStyle(.secondary)
            }
            if !item.note.isEmpty {
                Label(item.note, systemImage: "info.circle").font(.footnote).foregroundStyle(.orange)
            }
        }
    }

    private func nextLine(_ item: TimelineItem, label: String = "Next") -> some View {
        HStack(spacing: Theme.Space.s) {
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            RoundedRectangle(cornerRadius: 1).fill(item.color.color).frame(width: 3, height: 16)
            Text(item.title).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: Theme.Space.s)
            Text(Fmt.time(item.startMinutes)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            if !item.location.isEmpty {
                Text(item.location).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private var dayDoneCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label(summary.isCollegeDay ? "College is done for today" : "That's everything for today",
                  systemImage: "checkmark.seal")
                .font(.headline)
            if let later = summary.nextLater {
                Text("Next: \(later.title), \(Fmt.relativeDay(later.day, today: summary.day)) at \(Fmt.time(later.startMinutes))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

// MARK: - Empty and setup states

struct EmptyDayCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    var summary: TodaySummary

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: summary.isCollegeDay ? "graduationcap" : "sun.max")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: Theme.Space.s) {
                if summary.isCollegeDay && !store.hasTimetable {
                    Button("Set up timetable") { router.sheet = .timetable }
                        .buttonStyle(.borderedProminent)
                }
                Button("Add activity") { router.sheet = .newActivity(summary.day) }
                    .buttonStyle(.bordered)
            }
            .padding(.top, Theme.Space.xs)
            if let later = summary.nextLater {
                Text("Next up: \(later.title) · \(Fmt.relativeDay(later.day, today: summary.day)) \(Fmt.time(later.startMinutes))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, Theme.Space.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.xl)
        .card()
    }

    private var title: String {
        if summary.isCollegeDay { return store.hasTimetable ? "No classes today" : "No timetable yet" }
        return "Nothing planned"
    }

    private var message: String {
        if summary.isCollegeDay {
            return store.hasTimetable
                ? "It's a college day, but nothing is scheduled. Enjoy the space."
                : "Add your weekly classes once and they'll appear here every week."
        }
        return "Your day is open. Add a rehearsal, a session or anything else you want to keep track of."
    }
}

struct SetupCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                Text("Get set up").font(.headline)
                Spacer()
                Button {
                    store.settings.hasSeenWelcome = true
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
            step(number: 1, title: "Add your classes", detail: "Enter each class once with its days and times.") {
                router.sheet = .timetable
            }
            step(number: 2, title: "Choose your college days",
                 detail: Fmt.weekdayList(store.settings.college.collegeWeekdays, firstWeekday: store.settings.college.firstWeekday)) {
                router.tab = .settings
            }
            step(number: 3, title: "Add widgets", detail: "Touch and hold the Home Screen, tap Edit › Add Widget, then find Day Tracker.") {}
        }
        .card()
    }

    private func step(number: Int, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Text("\(number)")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 24, height: 24)
                    .background(Color.accentColor.opacity(0.14), in: Circle())
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
