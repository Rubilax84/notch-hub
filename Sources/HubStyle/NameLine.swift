import SwiftUI

/// A name, and quietly beside it where it belongs. The name comes first: the other is cut, and left out where nothing readable
/// would remain of it. What it is `on` stays in any case.
public struct NameLine: View {
    private let name: String
    private let place: String?
    private let whose: String?
    private let size: CGFloat
    private static let readable: CGFloat = 60

    public init(_ name: String, in place: String?, on whose: String? = nil, size: CGFloat) {
        self.name = name
        self.place = place
        self.whose = whose
        self.size = size
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            if let place {
                with(beside(place).fixedSize())
                with(beside(place).frame(minWidth: Self.readable, idealWidth: Self.readable, maxWidth: .infinity, alignment: .leading)) // cut to what there is
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title.truncationMode(.middle)
                if let whose { beside(whose).fixedSize() }
            }
        }
        .lineLimit(1)
    }

    private func with(_ place: some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title.fixedSize()
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                place
                if let whose { beside(" · \(whose)").fixedSize() }
            }
        }
    }

    private var title: some View { Text(name).font(.system(size: size, weight: .semibold)) }
    private func beside(_ place: String) -> some View { Text(place).font(.system(size: size - 1.5)).foregroundStyle(.quiet) }
}
