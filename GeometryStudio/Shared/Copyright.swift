// Copyright notices whose year follows the calendar.

import Foundation

/// Builds the app's copyright notice from a calendar year rather than a
/// hard-coded year that would go stale.
enum Copyright {
    /// Returns the calendar year for a date, defaulting to now.
    static func year(at date: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.component(.year, from: date)
    }

    /// Returns the localized About-window copyright line for a year.
    static func notice(year: Int) -> String {
        String(format: String(localized: "Copyright © %lld Ngoc Hari. Developed by a Hanoian student. Released under the GPLv3."),
               year)
    }
}
