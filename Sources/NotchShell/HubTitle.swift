import SwiftUI

/// What the content of an open surface writes into the top row, as a view in a navigation stack names itself there.
struct HubTitle {
    var text: String
    /// Leads back to where the user came from. Without it there is no way back to offer.
    var back: (@MainActor () -> Void)?

    struct Key: PreferenceKey {
        static var defaultValue: HubTitle? { nil }
        static func reduce(value: inout HubTitle?, nextValue: () -> HubTitle?) { value = value ?? nextValue() }
    }
}

extension View {
    /// Names what is shown in the top row, in place of the hub's own title, and offers a way back. `nil` leaves the hub's own.
    /// What wants attention keeps the title it came with.
    public func hubTitle(_ text: String?, back: (@MainActor () -> Void)? = nil) -> some View {
        preference(key: HubTitle.Key.self, value: text.map { HubTitle(text: $0, back: back) })
    }
}
