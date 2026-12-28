import Activities
import HubKit
import HubStyle
import SwiftUI

extension ModuleTile {
    static func activity(_ entry: ActivityBoard.Entry, _ store: ActivityStore) -> ModuleTile {
        ModuleTile(id: "\(entry.client.id)/\(entry.activity.id)", width: .full, tint: ActivityLook(entry.activity).tint) { _ in
            ActivityTile(entry: entry) { store.press($0, in: entry.id) }
        }
    }

    static func newcomer(_ newcomer: ActivityStore.Newcomer, _ store: ActivityStore) -> ModuleTile {
        ModuleTile(id: "new/\(newcomer.id)", width: .full, tint: Tint(Palette.grey, Palette.grey, strength: 0.24)) { _ in
            NewcomerTile(client: newcomer.client) { store.decide(newcomer, isAllowed: $0) }
        }
    }
}

private struct ActivityTile: View {
    let entry: ActivityBoard.Entry
    let press: (Activity.Button) -> Void
    private var activity: Activity { entry.activity }

    var body: some View {
        let look = ActivityLook(activity)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Badge(look.symbol, look.plate, size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: activity.title).font(.system(size: 13, weight: .semibold))
                    OwnerLine(client: entry.client, detail: activity.detail)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if let percent = activity.percent {
                    Text(verbatim: "\(percent)%").font(.system(size: 17, weight: .bold, design: .rounded)).figure().fixedSize()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(look.words)
            if activity.percent != nil, let progress = activity.progress { Bar(progress, look.plate) }
            if !activity.values.isEmpty { values }
            if !activity.buttons.isEmpty { buttons }
        }
        .padding(12)
    }

    private var values: some View {
        HStack(spacing: 14) {
            ForEach(Array(activity.values.enumerated()), id: \.offset) { _, value in
                HStack(spacing: 4) {
                    Text(verbatim: value.name).foregroundStyle(.quiet)
                    Text(verbatim: value.text).fontWeight(.semibold).figure()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            ForEach(activity.buttons) { button in
                Button { press(button) } label: { Text(verbatim: button.title).lineLimit(1) }.buttonStyle(PillButtonStyle())
            }
        }
    }
}

/// Whose it is stands on every tile and is never cut short in favour of what the program says.
private struct OwnerLine: View {
    let client: Client
    let detail: String?

    var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: client.isVerified ? client.name : "\(client.name) (not verified)").layoutPriority(1)
            if let detail { Text(verbatim: "· \(detail)") }
        }
        .font(.system(size: 11))
        .foregroundStyle(.quiet)
    }
}

private struct NewcomerTile: View {
    let client: Client
    let decide: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Badge("plus.app", [Palette.grey, Palette.grey.opacity(0.7)], size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "Show \(client.name) in the notch?").font(.system(size: 13, weight: .semibold))
                    Text(client.isVerified ? "It can show what it does, and cannot open the notch." : "Not verified: any program can use this name.")
                        .font(.system(size: 11)).foregroundStyle(.quiet)
                }
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button("Don't Show") { decide(false) }.buttonStyle(PillButtonStyle())
                Button("Show") { decide(true) }.buttonStyle(PillButtonStyle())
            }
        }
        .padding(12)
    }
}
