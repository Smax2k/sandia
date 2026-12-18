import Foundation

/// Which of the two filter settings the single main control edits right now.
public enum FilterPhase: String, Equatable, Sendable {
    case day
    case night
}

extension Schedule {
    /// The phase the single main bar follows: night once the schedule is more
    /// than halfway through its fade, the same threshold the panel and the menu
    /// bar icon use to call the moment "Night" or "Day".
    public func filterPhase(at date: Date, calendar: Calendar = .current) -> FilterPhase {
        nightWeight(at: date, calendar: calendar) >= 0.5 ? .night : .day
    }
}
