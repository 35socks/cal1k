import SwiftUI
import DayCore

// MARK: - Bindings

extension Binding where Value == Int {
    /// Exposes minutes-after-midnight as a `Date` for `DatePicker(.hourAndMinute)`.
    var asTimeOfDay: Binding<Date> {
        Binding<Date>(
            get: { DayKey(year: 2001, month: 1, day: 1).date(minutes: ((wrappedValue % 1440) + 1440) % 1440) },
            set: { wrappedValue = Fmt.minutes(of: $0) }
        )
    }
}

extension Binding where Value == DayKey {
    var asDate: Binding<Date> {
        Binding<Date>(
            get: { wrappedValue.startDate().addingTimeInterval(12 * 3600) },
            set: { wrappedValue = DayKey($0) }
        )
    }
}

extension Binding where Value == DayKey? {
    /// Non-optional date binding; reading nil yields `fallback`.
    func asDate(fallback: DayKey) -> Binding<Date> {
        Binding<Date>(
            get: { (wrappedValue ?? fallback).startDate().addingTimeInterval(12 * 3600) },
            set: { wrappedValue = DayKey($0) }
        )
    }

    /// Toggle binding: on sets `fallback`, off clears.
    func isSet(fallback: @escaping () -> DayKey) -> Binding<Bool> {
        Binding<Bool>(
            get: { wrappedValue != nil },
            set: { wrappedValue = $0 ? (wrappedValue ?? fallback()) : nil }
        )
    }
}

// MARK: - Small views

/// Thin rounded progress track.
struct ProgressTrack: View {
    var value: Double
    var tint: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.subtleFill)
                Capsule().fill(tint)
                    .frame(width: max(height, geo.size.width * min(1, max(0, value))))
                    .opacity(value <= 0 ? 0 : 1)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int((value * 100).rounded())) percent"))
    }
}

struct Pill: View {
    var text: String
    var symbol: String?
    var tint: Color = .secondary
    var filled = false

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(filled ? Color.white : tint)
        .background(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)), in: Capsule())
    }
}

/// The category/class glyph in a soft tinted square.
struct ItemGlyph: View {
    var symbol: String
    var color: ColorTag
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color.color)
            .frame(width: size, height: size)
            .background(color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct ColorTagPicker: View {
    @Binding var selection: ColorTag

    private let columns = [GridItem(.adaptive(minimum: 34, maximum: 44), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(ColorTag.allCases) { tag in
                Button {
                    selection = tag
                } label: {
                    Circle()
                        .fill(tag.color)
                        .frame(width: 28, height: 28)
                        .overlay {
                            if selection == tag {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(3)
                        .overlay(Circle().strokeBorder(selection == tag ? tag.color : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tag.name)
                .accessibilityAddTraits(selection == tag ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// Seven toggle chips for picking weekdays.
struct WeekdayPicker: View {
    @Binding var selection: [Int]
    var firstWeekday: Int
    var allowsEmpty = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Fmt.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { wd in
                let on = selection.contains(wd)
                Button {
                    if on {
                        if allowsEmpty || selection.count > 1 { selection.removeAll { $0 == wd } }
                    } else {
                        selection.append(wd)
                        selection.sort()
                    }
                } label: {
                    Text(Fmt.weekdayName(wd, style: .short).prefix(2))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.subtleFill),
                                    in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Fmt.weekdayName(wd))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// A checkbox-style completion button.
struct CheckCircle: View {
    var isOn: Bool
    var tint: Color = .accentColor
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle().strokeBorder(isOn ? tint : Color.secondary.opacity(0.5), lineWidth: 1.5)
            if isOn {
                Circle().fill(tint)
                Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

/// "Room B12 · Dr Smith" style metadata line.
struct MetaLine: View {
    var parts: [String]
    var symbol: String?

    var body: some View {
        let text = parts.filter { !$0.isEmpty }.joined(separator: " · ")
        if !text.isEmpty {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).imageScale(.small) }
                Text(text).lineLimit(1)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }
}

/// Row used for picking an option in a Form with an explanation.
struct OptionRow: View {
    var title: String
    var subtitle: String
    var symbol: String
    var isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .frame(width: 22)
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark").foregroundStyle(Color.accentColor).fontWeight(.semibold)
            }
        }
        .contentShape(Rectangle())
    }
}
