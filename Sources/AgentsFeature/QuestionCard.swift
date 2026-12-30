import Core
import HubKit
import HubStyle
import NotchShell
import SwiftUI

/// The question that is looked at with its options, and the way to the next one.
struct QuestionCard: View {
    static let heightLimit: CGFloat = 440
    let face: CardFace
    let sheet: AnswerSheet
    /// All options have been on the screen: before that none can be chosen.
    let isRead: Bool
    let store: RequestStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // A new one for each question, that its end is looked for anew.
            ZStack(alignment: .top) { page.id(sheet.place).transition(Motion.swap) }
            AnswerRow(face: face, store: store) { answers }
        }
        .animation(reduceMotion ? nil : Motion.change, value: sheet.place)
    }

    private var page: some View {
        let place = sheet.place
        return ReadingBox(heightLimit: Self.heightLimit, isFramed: false, hint: "An option can be chosen when all of them have been shown.") {
            store.reachedEnd(of: face.id, page: place)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(face.parts.indices, id: \.self) { PartView(part: face.parts[$0]).padding(.horizontal, OptionRow.inset) }
                QuestionHead(sheet: sheet, isRead: isRead).padding(.horizontal, OptionRow.inset)
                VStack(spacing: TileSurface.spacing) {
                    ForEach(sheet.question.options.indices, id: \.self) { OptionRow(index: $0, face: face, sheet: sheet, isRead: isRead, store: store) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var answers: some View {
        if !sheet.isOneClick {
            if !sheet.isAtFirst { CardButton("Back", .back, on: face.id, store) }
            if sheet.isAtLast {
                CardButton("Send", .send, on: face.id, store)
                    .disabled(sheet.choices == nil)
                    .accessibilityHint(sheet.choices == nil ? "Choose an option first" : "")
            } else {
                CardButton("Next", .next, on: face.id, store)
                    .disabled(!sheet.isMarked)
                    .accessibilityHint(sheet.isMarked ? "" : "Choose an option first")
            }
        }
    }
}

private struct QuestionHead: View {
    let sheet: AnswerSheet
    let isRead: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if !sheet.question.topic.isEmpty { ProseText(sheet.question.topic, size: 11.5, isQuiet: true) }
                Spacer(minLength: 0)
                if sheet.questions.count > 1 {
                    Text("\(sheet.place + 1) of \(sheet.questions.count)").font(.system(size: 11.5)).foregroundStyle(.quiet).monospacedDigit().fixedSize()
                }
            }
            ProseText(sheet.question.text, size: 16, weight: .semibold) // the largest on the card: all else is about it
            Text(howTo).font(.system(size: 11.5)).foregroundStyle(.quiet)
        }
        .accessibilityElement(children: .combine)
    }

    private var howTo: String {
        if !isRead { "Read to the end, then choose." } else if sheet.isOneClick { "Click an option to send it." } else if sheet.question.takesSeveral { "Choose one or more." } else { "Choose one." }
    }
}

/// One option, the whole of it to be clicked: a button where the click is the answer, and else a radio button or a checkbox with its words.
private struct OptionRow: View {
    /// Where all words of the card below the tile begin.
    static let inset: CGFloat = 12

    let index: Int
    let face: CardFace
    let sheet: AnswerSheet
    let isRead: Bool
    let store: RequestStore

    @Environment(\.accessibilityDifferentiateWithoutColor) private var isColourNotEnough

    private var option: Question.Option { sheet.question.options[index] }
    private var isMarked: Bool { sheet.isMarked(index) }

    var body: some View {
        look
            .guarded { store.pressed(on: face.id) } pressEnded: { store.pressEnded() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: option.spoken))
            .accessibilityValue((sheet.isOneClick ? "" : isMarked ? "Chosen, " : "Not chosen, ") + "\(index + 1) of \(sheet.question.options.count)")
            .accessibilityHint(isRead ? (sheet.isOneClick ? "Sends this answer to \(face.asker)" : "") : "Read all options first")
            .accessibilityAddTraits(isMarked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, choose)
            .disabled(!isRead || !face.isAnswerable) // last, or VoiceOver is not told of it
    }

    @ViewBuilder private var look: some View {
        if sheet.isOneClick {
            Button(action: choose) { said.padding(.horizontal, Self.inset).padding(.vertical, 9) }
                .buttonStyle(WideButtonStyle(option.tone?.color))
                .overlay { if isMarked { TileSurface.shape.strokeBorder(Palette.orange, lineWidth: 1) } } // on its way
        } else {
            Button(action: choose) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    mark
                    said
                }
                .padding(.horizontal, Self.inset)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sheet(isMarked: isMarked, option.tone?.color)
            }
            .buttonStyle(MarkStyle())
        }
    }

    private func choose() { store.click(.mark(index, page: sheet.place), on: face.id) }

    /// The colour alone says it, but to whoever has asked macOS not to rely on that.
    private var said: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            if isColourNotEnough, sheet.question.options.contains(where: { $0.tone != nil }) { // the words of all begin at one edge
                Image(systemName: option.tone?.symbol ?? "circle").foregroundStyle(option.tone?.color ?? .clear).font(.system(size: 13, weight: .medium)).frame(width: 16)
            }
            words
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            ProseText(option.label, size: 13, weight: .medium)
            if !option.detail.isEmpty { ProseText(option.detail, size: 11.5, isQuiet: true) }
        }
        .frame(minHeight: 22)
    }

    /// As macOS draws a checkbox and a radio button.
    private var mark: some View {
        let symbol = sheet.question.takesSeveral ? (isMarked ? "checkmark.square.fill" : "square") : (isMarked ? "largecircle.fill.circle" : "circle")
        return Image(systemName: symbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(isMarked ? AnyShapeStyle(Palette.orange) : AnyShapeStyle(.quiet))
    }
}

/// Lights up under the pointer where a click counts. Its words are never fainter: they are to be read before it does.
private struct MarkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            if isEnabled {
                configuration.label.lightsUp(cornerRadius: TileSurface.cornerRadius, isPressed: configuration.isPressed)
            } else {
                configuration.label.contentShape(.rect)
            }
        }
    }
}
