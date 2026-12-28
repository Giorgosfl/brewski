import Foundation

extension Date {
    /// For after "Last checked": `today at 14:05`, `yesterday at 14:05` or `on 3 Dec 2026 at 14:05`.
    var inWords: String {
        let time = formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(self) { return "today at \(time)" }
        if Calendar.current.isDateInYesterday(self) { return "yesterday at \(time)" }
        return "on \(formatted(date: .abbreviated, time: .shortened))"
    }
}
