import Foundation
import SwiftUI
import SandiaCore

/// Reactive state the panel needs from AppKit: engine output and system capabilities.
final class PanelModel: ObservableObject {
    @Published var resolved: ResolvedState
    @Published var backlightAvailable = false
    @Published var backlightPercent: Double = 0
    @Published var backlightAuto = false
    @Published var launchAtLogin = false
    @Published var launchAtLoginAvailable = true
    @Published var launchAtLoginNeedsApproval = false

    init(resolved: ResolvedState) {
        self.resolved = resolved
    }
}

/// Side effects that cannot live in a SwiftUI binding.
struct PanelActions {
    var setDayKelvin: (Double) -> Void
    var setNightKelvin: (Double) -> Void
    var setDarkroom: (Bool) -> Void
    var togglePause: () -> Void
    var setBacklight: (Double) -> Void
    var toggleBacklightAuto: () -> Void
    var setLaunchAtLogin: (Bool) -> Void
    var quit: () -> Void
}

/// The status item's popover: the single place where Sandia is configured.
struct PanelView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var model: PanelModel
    let actions: PanelActions

    private let panelWidth: CGFloat = 320
    private let advancedExpandedInitially: Bool

    /// - Parameter advancedExpandedInitially: whether the advanced group
    ///   starts open. Only the off-screen screenshot harness passes `true`; the
    ///   panel keeps it collapsed by default.
    init(preferences: Preferences,
         model: PanelModel,
         actions: PanelActions,
         advancedExpandedInitially: Bool = false) {
        _preferences = ObservedObject(wrappedValue: preferences)
        _model = ObservedObject(wrappedValue: model)
        self.actions = actions
        self.advancedExpandedInitially = advancedExpandedInitially
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            curve
            separator
            scheduleBlock

            separator
            AdvancedFilterView(tint: $preferences.filterTint,
                               initiallyExpanded: advancedExpandedInitially) {
                advancedExtras
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)

            separator
            footer
        }
        .frame(width: panelWidth)
    }

    // MARK: - Header

    /// One row only: the app name and its switch on the left, the applied
    /// reduction with its small mode word on the right. The percentage keeps
    /// its full width — it is the headline — so the mode word is the flexible
    /// part if a label ever needs the room. Both groups stay on a single line,
    /// so neither wraps.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Sandia")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                Toggle("Enabled", isOn: $preferences.isEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .fixedSize()
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(appliedReduction)
                    .font(.system(size: 24, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(modeLabel)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var curve: some View {
        CurveView(schedule: preferences.state.schedule, now: Date())
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
    }

    // MARK: - Sections

    /// The schedule and the display controls share one compact block. A single
    /// filter bar follows the current phase automatically — night filter after
    /// sunset, day filter after sunrise — and the two boundary times, Darkroom
    /// and the pause share one row below it. The fade lives in the advanced
    /// group with the tint and the keyboard backlight.
    private var scheduleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            activeFilterBar

            rowSeparator
            controlRow

            // The slider only concerns the darkroom red intensity, so it is
            // meaningless — and looks like a screen setting — while it is off.
            if preferences.isDarkroom {
                HStack(spacing: 8) {
                    Text("Darkroom intensity")
                    Slider(value: $preferences.darkroomBrightness, in: 0...1)
                        .scrollWheelValue($preferences.darkroomBrightness)
                    Text(percentText(preferences.darkroomBrightness))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    /// The one filter bar: its target switches with the schedule, at the same
    /// halfway point the header calls Night or Day. During the fade the stored
    /// setting of the active phase is what it edits; the header keeps showing
    /// the look actually applied.
    private var activeFilterBar: some View {
        let phase = filterPhase(at: Date())
        let kelvin = phase == .night ? preferences.nightKelvin : preferences.dayKelvin
        let label = phase == .night ? L("Night filter") : L("Day filter")
        let binding = Binding<Double>(
            get: {
                switch phase {
                case .night: preferences.nightKelvin
                case .day: preferences.dayKelvin
                }
            },
            set: { value in
                switch phase {
                case .night: actions.setNightKelvin(value)
                case .day: actions.setDayKelvin(value)
                }
            })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: phase == .night ? "moon.fill" : "sun.max.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(label)
                Spacer(minLength: 8)
                Text(reductionText(kelvin))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            filterSlider(binding)
                .accessibilityLabel(label)
        }
    }

    /// One compact row: the sunset and sunrise times, then Darkroom and the
    /// pause. Small controls keep all four columns on a single line in French
    /// and English; each keeps its caption above it so nothing needs a tooltip.
    private var controlRow: some View {
        HStack(alignment: .top, spacing: 8) {
            scheduleTime(title: L("Sunset"), keyPath: \.nightStart)
            scheduleTime(title: L("Sunrise"), keyPath: \.nightEnd)

            Spacer(minLength: 0)

            labelledColumn(L("Darkroom")) {
                Toggle("", isOn: Binding(get: { preferences.isDarkroom },
                                         set: { actions.setDarkroom($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            labelledColumn(L("Pause")) {
                Button(isPaused ? L("Resume") : L("Pause 1 h")) { actions.togglePause() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(!preferences.isEnabled)
            }
        }
    }

    private func scheduleTime(title: String,
                              keyPath: ReferenceWritableKeyPath<Preferences, TimeOfDay>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            DatePicker(title,
                       selection: timeBinding(keyPath),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
                .fixedSize()
                .font(.caption.monospacedDigit())
                .controlSize(.small)
        }
        .fixedSize()
    }

    private func filterPhase(at date: Date) -> FilterPhase {
        preferences.schedule(at: date).filterPhase(at: date)
    }

    /// A hairline between two rows, with just enough breathing room to read as
    /// a separation rather than another row of content.
    private var rowSeparator: some View {
        Divider().padding(.vertical, 6)
    }

    /// The backlight speaks percent: the slider and its scroll share one binding.
    private var backlightPercent: Binding<Double> {
        Binding(get: { model.backlightPercent },
                set: { actions.setBacklight($0) })
    }

    /// The rows below the tint in the advanced group: the fade, then the
    /// keyboard backlight when macOS exposes it. They reuse the panel's
    /// helpers and keep the bindings and actions they had on the main panel.
    @ViewBuilder
    private var advancedExtras: some View {
        Divider()

        HStack(spacing: 8) {
            Text("Fade")
            Spacer(minLength: 8)
            Text("\(preferences.transitionMinutes) min")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Stepper("", value: $preferences.transitionMinutes, in: 0...180, step: 5)
                .labelsHidden()
        }

        if model.backlightAvailable {
            Divider()

            sliderRow(L("Keyboard backlight"),
                      value: "\(Int(model.backlightPercent.rounded())) %") {
                Slider(value: backlightPercent, in: 0...100)
                    .scrollWheelValue(backlightPercent, in: 0...100)
            }

            Toggle("Adjust in low light",
                   isOn: Binding(get: { model.backlightAuto },
                                 set: { _ in actions.toggleBacklightAuto() }))
        }
    }

    // MARK: - Footer

    /// The footer is one row: the login toggle on the left, the quit button on
    /// the right, so the panel ends on a single line. The long approval caption,
    /// when it appears, hangs below that row instead of narrowing either
    /// control; the button keeps its full label and the toggle truncates first.
    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Toggle("Launch at login",
                       isOn: Binding(get: { model.launchAtLogin },
                                     set: { actions.setLaunchAtLogin($0) }))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .disabled(!model.launchAtLoginAvailable)

                Spacer(minLength: 8)

                Button("Quit Sandia") { actions.quit() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize()
                    .layoutPriority(1)
            }

            if !model.launchAtLoginAvailable {
                Text("Unavailable from a build folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if model.launchAtLoginNeedsApproval {
                Text("Allow it in System Settings › General › Login Items.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Building blocks

    private var separator: some View {
        Divider()
    }

    private func sliderRow<Content: View>(_ title: String,
                                          value: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 8)
                Text(value)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            content()
        }
    }

    /// A small caption over a control, the shape used by the three columns of
    /// the control strip. It keeps its intrinsic width so the strip can place
    /// each control side by side without truncating a label.
    private func labelledColumn<Content: View>(_ title: String,
                                               @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            content()
        }
        .fixedSize()
    }

    /// The filter slider runs from full reduction on the left to a neutral
    /// screen on the right: `position = 1 - fraction`, with 0 % at 6,504 K and
    /// 100 % at 1,000 K (`BlueLightReduction`). Kelvin stays the stored value,
    /// so the schedule and the preview are unchanged. The slider carries no
    /// `step`: AppKit would draw tick marks that the popover's vibrant
    /// background turns into a white bar, and the wheel must keep moving
    /// smoothly. The scroll wheel moves that same position, so it follows the
    /// same curve.
    private func filterSlider(_ kelvin: Binding<Double>) -> some View {
        let position = Binding(
            get: { 1 - BlueLightReduction.fraction(kelvin: kelvin.wrappedValue) },
            set: { kelvin.wrappedValue = BlueLightReduction.kelvin(forFraction: 1 - $0) })
        return Slider(value: position, in: 0...1)
            .scrollWheelValue(position)
            .help(L("Blue light reduction"))
    }

    // MARK: - Derived text

    /// The headline and the rows speak reduction, never kelvin. A disabled or
    /// paused state has no filter, so it shows a dash instead of a percentage.
    private var appliedReduction: String {
        guard let kelvin = model.resolved.kelvin else { return "—" }
        return reductionText(kelvin)
    }

    private var modeLabel: String {
        switch model.resolved.mode {
        case .scheduled:
            let night = preferences.state.schedule.nightWeight(at: Date()) >= 0.5
            return night ? L("Night") : L("Day")
        case .darkroom:
            return L("Darkroom · %@", percentText(preferences.darkroomBrightness))
        case .paused:
            guard let minutes = pausedMinutesLeft else { return L("Pause") }
            return L("Pause · %d min", minutes)
        case .disabled:
            return L("Off")
        }
    }

    private var isPaused: Bool {
        pausedMinutesLeft != nil
    }

    private var pausedMinutesLeft: Int? {
        guard let until = preferences.pausedUntil, until > Date() else { return nil }
        return Int((until.timeIntervalSinceNow / 60).rounded(.up))
    }

    private func reductionText(_ kelvin: Double) -> String {
        percentText(BlueLightReduction.fraction(kelvin: kelvin))
    }

    private func percentText(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded())) %"
    }

    private func timeBinding(_ keyPath: ReferenceWritableKeyPath<Preferences, TimeOfDay>) -> Binding<Date> {
        Binding(
            get: {
                let time = preferences[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                preferences[keyPath: keyPath] = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }
        )
    }
}
