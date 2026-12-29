import Core
import HubStyle
import SwiftUI

/// Everything that will run, word for word.
struct RequestText: View {
    static let heightLimit: CGFloat = 360
    let parts: [PermissionRequest.Part]
    let onEnd: () -> Void

    var body: some View {
        ReadingBox(heightLimit: Self.heightLimit, hint: "The request can be allowed when its end has been shown.", onEnd: onEnd) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(parts.indices, id: \.self) { index in PartView(part: parts[index]) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }
}

/// One field under its name.
struct PartView: View {
    let part: PermissionRequest.Part

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ExactText(part.label, size: 10, isQuiet: true)
            if part.text.isEmpty {
                Text("(empty)").font(.callout).foregroundStyle(.quiet)
            } else {
                ExactText(part.text, size: 12)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
