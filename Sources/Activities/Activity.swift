import VisibleText

/// A program that shows something in the hub.
public struct Client: Hashable, Identifiable, Sendable {
    /// Never the same for a signed program and for one that only gives a name.
    public let id: String
    public let name: String
    /// Known by its signature. Otherwise by the name it gives, which any other program can give as well.
    public let isVerified: Bool

    private init(id: String, name: String, isVerified: Bool) { (self.id, self.name, self.isVerified) = (id, name, isVerified) }

    public static func signed(team: String, identifier: String, name: String?) -> Client {
        Client(id: "signed:\(team).\(identifier)", name: name.flatMap { ActivityText.name.fit($0) } ?? identifier, isVerified: true)
    }

    /// `nil` for a name with nothing in it.
    public static func named(_ name: String) -> Client? {
        ActivityText.name.fit(name).map { Client(id: "named:\($0)", name: $0, isVerified: false) }
    }
}

/// Something a program does and shows, all of it in words: the hub draws it.
public struct Activity: Equatable, Sendable {
    /// What matters most comes first.
    public enum State: String, CaseIterable, Sendable { case waiting, failed, working, finished }

    public struct Value: Equatable, Sendable {
        public let name: String
        public let text: String
    }

    /// What it means only the program knows: it is told the id.
    public struct Button: Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
    }

    public static let mostValues = 3, mostButtons = 2

    public let id: String
    public let title: String
    public let detail: String?
    public let state: State
    /// 0 to 1.
    public let progress: Double?
    public let values: [Value]
    /// Each id once.
    public let buttons: [Button]
    /// The name of one of Apple's symbols. Whether there is such a one, only the view can tell.
    public let symbol: String?

    /// Fits everything into its room. `nil` without an id or a title.
    public init?(
        id: String, title: String, detail: String? = nil, state: State = .working, progress: Double? = nil, values: [(String, String)] = [],
        buttons: [(String, String)] = [], symbol: String? = nil
    ) {
        guard let id = ActivityText.id.fit(id), let title = ActivityText.title.fit(title) else { return nil }
        self.id = id
        self.title = title
        self.detail = detail.flatMap(ActivityText.detail.fit)
        self.state = state
        self.progress = progress.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        self.values = values.prefix(Self.mostValues).compactMap { name, text in
            guard let name = ActivityText.valueName.fit(name), let text = ActivityText.value.fit(text) else { return nil }
            return Value(name: name, text: text)
        }
        self.buttons = buttons.reduce(into: []) { taken, new in
            guard taken.count < Self.mostButtons, let id = ActivityText.id.fit(new.0), let title = ActivityText.button.fit(new.1),
                  !taken.contains(where: { $0.id == id }) else { return }
            taken.append(Button(id: id, title: title))
        }
        self.symbol = symbol.flatMap { $0.count <= 60 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") } ? $0 : nil }
    }
}

/// How much room a text of a program has. One line each, and what cannot be seen is spelled out as in a request.
enum ActivityText: Int {
    case button = 16, valueName = 20, value = 24, name = 40, id = 64, title = 80, detail = 120

    func fit(_ text: String) -> String? {
        // Cut first: a character spelled out is longer, and a text of a megabyte is not looked through.
        let start = String(text.unicodeScalars.prefix(rawValue * 4)).trimmingSpaces.visibleInLine
        guard !start.isEmpty else { return nil }
        return start.count > rawValue ? start.prefix(rawValue - 1) + "…" : start
    }
}

private extension String {
    var trimmingSpaces: String {
        String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
