import SwiftUI

/// A switch with a line under its name. A form would set the switch, and a picture, beside the first of the two lines; here they stand in the middle.
struct SwitchRow<Picture: View>: View {
    private let title: String
    private let detail: String
    @Binding private var isOn: Bool
    private let picture: Picture

    init(_ title: String, _ detail: String, isOn: Binding<Bool>, @ViewBuilder picture: () -> Picture = { EmptyView() }) {
        self.title = title
        self.detail = detail
        _isOn = isOn
        self.picture = picture()
    }

    var body: some View {
        HStack(spacing: 12) {
            picture.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityHidden(true) // the switch says both
            Spacer(minLength: 12)
            Toggle(isOn: $isOn) {
                Text(title)
                Text(detail)
            }
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .padding(.vertical, 2)
    }
}
