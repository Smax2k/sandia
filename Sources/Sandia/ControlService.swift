import Foundation
import SandiaCore

/// Snapshot the local control channel reports to the Stream Deck dial.
struct ControlState: Codable, Equatable {
    let enabled: Bool
    let mode: String
    let phase: String
    let reduction: Double
    let kelvin: Double
    let dayReduction: Double
    let nightReduction: Double
    let darkroom: Bool
    let paused: Bool
}

/// Shared mutation path for the panel, the menu controller and the local
/// control channel: one place clears a pause and previews a filter edit.
final class ControlService {
    let preferences: Preferences
    let engine: Engine

    init(preferences: Preferences, engine: Engine) {
        self.preferences = preferences
        self.engine = engine
    }

    func state(at date: Date = Date()) -> ControlState {
        let phase = preferences.schedule(at: date).filterPhase(at: date)
        let activeKelvin = phase == .night ? preferences.nightKelvin : preferences.dayKelvin
        let resolvedMode = preferences.state(at: date).resolve(at: date).mode
        let mode: String
        switch resolvedMode {
        case .disabled: mode = "disabled"
        case .paused: mode = "paused"
        case .darkroom: mode = "darkroom"
        case .scheduled: mode = "scheduled"
        }
        return ControlState(enabled: preferences.isEnabled,
                            mode: mode,
                            phase: phase.rawValue,
                            reduction: BlueLightReduction.fraction(kelvin: activeKelvin),
                            kelvin: activeKelvin,
                            dayReduction: BlueLightReduction.fraction(kelvin: preferences.dayKelvin),
                            nightReduction: BlueLightReduction.fraction(kelvin: preferences.nightKelvin),
                            darkroom: preferences.isDarkroom,
                            paused: resolvedMode == .paused)
    }

    /// Writes one phase's filter temperature, ends any pause and shows the
    /// change at once through the engine preview, exactly like the main bar.
    func setTemperature(_ raw: Double, phase: FilterPhase) {
        guard raw.isFinite else { return }
        // Kelvin stays the stored unit, unrounded: 6,504 K must survive as the
        // exact neutral end instead of being snapped to 6,500 K.
        let kelvin = BlueLightReduction.clampedKelvin(raw)
        preferences.pausedUntil = nil // touching the control means "show me"
        switch phase {
        case .day: preferences.dayKelvin = kelvin
        case .night: preferences.nightKelvin = kelvin
        }
        engine.preview(kelvin: kelvin)
    }

    /// Moves the filter the single main bar currently shows by `deltaPercent`
    /// percentage points (positive is warmer) and returns the new snapshot.
    func adjustActive(byPercent deltaPercent: Double, at date: Date = Date()) -> ControlState {
        guard deltaPercent.isFinite else { return state(at: date) }
        let phase = preferences.schedule(at: date).filterPhase(at: date)
        let current = phase == .night ? preferences.nightKelvin : preferences.dayKelvin
        let currentFraction = BlueLightReduction.fraction(kelvin: current)
        let target = min(max(currentFraction + deltaPercent / 100, 0), 1)
        setTemperature(BlueLightReduction.kelvin(forFraction: target), phase: phase)
        return state(at: date)
    }

    func toggleEnabled(at date: Date = Date()) -> ControlState {
        preferences.isEnabled.toggle()
        return state(at: date)
    }

    func setEnabled(_ enabled: Bool, at date: Date = Date()) -> ControlState {
        preferences.isEnabled = enabled
        return state(at: date)
    }
}
