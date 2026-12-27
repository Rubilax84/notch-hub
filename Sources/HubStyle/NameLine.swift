import SwiftUI

/// A name, and quietly beside it where it belongs. The name comes first: the other is cut, and left out where nothing readable
/// would remain of it.
public struct NameLine: View {
    private let name: String
    private let place: String?
    private let size: CGFloat
    private static let readable: CGFloat = 60

    public init(_ name: String, in place: String?, size: CGFloat) {
        self.name = name
        self.place = place
        self.size = size
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            if let place {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title.fixedSize()
                    ViewThatFits(in: .horizontal) { // as wide as it is, or cut to what there is
                        beside(place).fixedSize()
                        beside(place).frame(minWidth: Self.readable, idealWidth: Self.readable, maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            title.truncationMode(.middle)
        }
        .lineLimit(1)
    }

    private var title: some View { Text(name).font(.system(size: size, weight: .semibold)) }
    private func beside(_ place: String) -> some View { Text(place).font(.system(size: size - 1.5)).foregroundStyle(.quiet) }
}
