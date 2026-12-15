import SwiftUI
import DayCore

struct ScheduleView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var showEverything = false

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $router.scheduleMode) {
                    ForEach(ScheduleMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.s)

                periodHeader

                Divider()

                Group {
                    switch router.scheduleMode {
                    case .week:
                        WeekScheduleView(weekStart: weekStart, scope: scope,
                                         onSelectItem: { router.show($0) },
                                         onSelectDay: { router.showDay($0) },
                                         onSwipe: step)
                    case .day:
                        DayScheduleView(day: router.scheduleDay, scope: scope, onSwipe: step)
                    case .month:
                        MonthScheduleView(month: router.scheduleDay.startOfMonth, scope: scope,
                                          onSelectDay: { router.showDay($0) }, onSwipe: step)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .background(Color.appBackground)
            .navigationTitle("Schedule")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .leadingBar) {
                    Button("Today") {
                        withAnimation(.snappy) { router.scheduleDay = .today() }
                    }
                    .disabled(isShowingToday)
                }
                ToolbarItem(placement: .trailingBar) {
                    Menu {
                        Toggle(isOn: $showEverything) {
                            Label("Show hidden activities", systemImage: "eye")
                        }
                        Divider()
                        Button {
                            router.sheet = .timetable
                        } label: {
                            Label("Edit timetable", systemImage: "tablecells")
                        }
                    } label: {
                        Image(systemName: showEverything ? "eye.circle.fill" : "ellipsis.circle")
                    }
                    .accessibilityLabel("Schedule options")
                }
                ToolbarItem(placement: .trailingBar) {
                    Menu {
                        Button {
                            router.sheet = .newActivity(router.scheduleDay)
                        } label: {
                            Label("New activity", systemImage: "plus.circle")
                        }
                        Button {
                            router.sheet = .newClass(weekday: router.scheduleDay.weekday)
                        } label: {
                            Label("New class", systemImage: "graduationcap")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add")
                }
            }
        }
    }

    private var scope: TimelineScope { showEverything ? .everything : .main }

    private var weekStart: DayKey {
        router.scheduleDay.startOfWeek(firstWeekday: store.settings.college.firstWeekday)
    }

    private var isShowingToday: Bool {
        let today = DayKey.today()
        switch router.scheduleMode {
        case .day: return router.scheduleDay == today
        case .week: return weekStart == today.startOfWeek(firstWeekday: store.settings.college.firstWeekday)
        case .month: return router.scheduleDay.startOfMonth == today.startOfMonth
        }
    }

    private var periodTitle: String {
        switch router.scheduleMode {
        case .day:
            return Fmt.longDate(router.scheduleDay)
        case .week:
            let end = weekStart.adding(days: 6)
            if weekStart.month == end.month {
                return "\(weekStart.day) – \(Fmt.dayMonth(end)) \(end.year)"
            }
            return "\(Fmt.dayMonth(weekStart)) – \(Fmt.dayMonth(end))"
        case .month:
            return Fmt.monthYear(router.scheduleDay)
        }
    }

    private var periodHeader: some View {
        HStack {
            Button { step(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Previous")
            Spacer()
            VStack(spacing: 1) {
                Text(periodTitle).font(.headline).monospacedDigit()
                if router.scheduleMode != .month {
                    let status = store.engine.collegeStatus(on: router.scheduleDay)
                    if router.scheduleMode == .day {
                        Text(status.label).font(.caption).foregroundStyle(status.isCollegeDay ? Color.accentColor : .secondary)
                    } else {
                        let collegeDays = (0..<7).filter { store.engine.collegeStatus(on: weekStart.adding(days: $0)).isCollegeDay }.count
                        Text(collegeDays == 0 ? "No college this week" : "\(collegeDays) college day\(collegeDays == 1 ? "" : "s")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Button { step(1) } label: {
                Image(systemName: "chevron.right").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Next")
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.bottom, Theme.Space.xs)
    }

    private func step(_ direction: Int) {
        withAnimation(.snappy) {
            switch router.scheduleMode {
            case .day: router.scheduleDay = router.scheduleDay.adding(days: direction)
            case .week: router.scheduleDay = router.scheduleDay.adding(days: 7 * direction)
            case .month:
                let start = router.scheduleDay.startOfMonth
                router.scheduleDay = start.adding(months: direction) ?? start.adding(days: 31 * direction).startOfMonth
            }
        }
    }
}

/// Horizontal swipe to move between periods.
struct PeriodSwipe: ViewModifier {
    var onSwipe: (Int) -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    let dx = v.translation.width, dy = v.translation.height
                    guard abs(dx) > 70, abs(dx) > abs(dy) * 1.5 else { return }
                    onSwipe(dx < 0 ? 1 : -1)
                }
        )
    }
}

extension View {
    func periodSwipe(_ onSwipe: @escaping (Int) -> Void) -> some View {
        modifier(PeriodSwipe(onSwipe: onSwipe))
    }
}
