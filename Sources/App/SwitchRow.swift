import SwiftUI

/// A switch with a line under its name. A form would set the switch, and a picture, beside the first of the two lines; here they stand in the middle.
struct SwitchRow<Picture: View>: View {
    private let title: String
    private let detail: String
    private let light: ConnectionLight?
    @Binding private var isOn: Bool
    private let picture: Picture

    init(_ title: String, _ detail: String, light: ConnectionLight? = nil, isOn: Binding<Bool>, @ViewBuilder picture: () -> Picture = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.light = light
        _isOn = isOn
        self.picture = picture()
    }

    var body: some View {
        HStack(spacing: 12) {
            picture.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if let light { Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(light.color).baselineOffset(1.5) }
                    Text(detail).foregroundStyle(.secondary)
                }
                .font(.subheadline)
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
