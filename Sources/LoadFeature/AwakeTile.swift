import HubStyle
import KeepAwake
import SwiftUI

/// Whether the Mac may fall asleep while nobody touches it. It is as tall in every state, so that nothing moves under the pointer.
struct AwakeTile: View {
    static let symbol = "cup.and.saucer.fill"
    static let tint = Tint(Palette.cyan, Palette.blue, strength: 0.2)
    /// Said before anybody relies on it.
    static let limit = "Closing the lid still puts it to sleep."
    private static let name = "Keep Mac Awake"
    @Bindable var keeper: AwakeKeeper

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TileHead(keeper.state.isHeld ? Self.symbol : "cup.and.saucer", Self.name, Palette.cyan).accessibilityHidden(true) // the control is called so
                Spacer()
                if let words = keeper.state.words(keeper.words) { Text(words).font(.system(size: 11, weight: .medium)).foregroundStyle(.quiet).lineLimit(1) }
            }
            .frame(height: 16)
            Picker(Self.name, selection: $keeper.choice) {
                ForEach(AwakeChoice.allCases, id: \.self) { Text($0.title(keeper.words)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(Self.limit).font(.system(size: 11)).foregroundStyle(.quiet)
        }
        .padding(12)
        .onTile(Self.tint)
    }
}

extension AwakeChoice {
    func title(_ words: WorkWords) -> String {
        switch self {
        case .off: "Off"
        case .whileWorking: words.choice
        case .always: "Always"
        }
    }
}

extension AwakeState {
    /// What has come of the choice, `nil` while nothing is wanted.
    func words(_ words: WorkWords) -> String? {
        switch self {
        case .held: "Awake now"
        case .free(nil): nil
        case .free(.nothingWorks): words.absence
        case .free(.untold): words.silence
        case .free(.lowBattery): "Battery low, paused until plugged in" // it does not rise before
        case .free(.refused): "macOS does not allow it now"
        }
    }
}
