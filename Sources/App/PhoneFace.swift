import Foundation
import PhoneRelay

/// How it stands with the notifications, in one line.
struct PhoneFace: Equatable {
    let words: String
    let light: ConnectionLight

    private init(_ words: String, _ light: ConnectionLight) { (self.words, self.light) = (words, light) }

    /// What the last notification has come to. That it is delivered nobody tells us.
    init(isTesting: Bool, _ failure: PhoneFailure?, taken: Date?, at now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) {
        if isTesting { self.init("Sending…", .underWay) } else if let failure { self.init(failure) } else if let taken {
            let isToday = calendar.isDate(taken, inSameDayAs: now)
            var when = Date.FormatStyle(date: isToday ? .omitted : .abbreviated, time: .shortened, locale: locale)
            (when.calendar, when.timeZone) = (calendar, calendar.timeZone)
            self.init("Last taken by Telegram \(isToday ? "at" : "on") \(taken.formatted(when)).", .good)
        } else { self.init("No notifications sent yet.", .off) }
    }

    private init(_ failure: PhoneFailure) {
        switch failure {
        case .unreachable: self.init("The last notification may not have been sent. Check your connection.", .attention)
        case .day: self.init("No more notifications until midnight UTC: a Mac can send 60 a day.", .attention)
        case .busy: self.init("No more notifications until midnight UTC: our server has reached its limit.", .attention)
        case .soon: self.init("Wait 10 seconds between two notifications.", .attention)
        case .refused, .notLinked, .blocked: self.init("The last notification was not sent: our server or Telegram has a problem.", .attention)
        }
    }

    /// Why nothing is connected.
    init(_ trouble: PhoneConnection.Trouble) {
        switch trouble {
        case .unreachable: self.init("Our server cannot be reached. Check your connection.", .attention)
        case .busy: self.init("Too many people are connecting. Try again later.", .attention)
        case .refused: self.init("Our server has a problem. Try again later.", .attention)
        case .tooOld: self.init("The link was not used in time. Connect again for a new one.", .attention)
        case .notKept: self.init("The connection could not be saved. Your disk may be full.", .broken)
        case .forgotten: self.init("The connection on this Mac is gone. Connect again.", .attention)
        case .stopped: self.init("Disconnected in Telegram.", .off)
        case .blocked: self.init("The bot is blocked in Telegram. Unblock it there and connect again.", .attention)
        }
    }
}
