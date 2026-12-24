//
//  ExerciseViews.swift
//  Fremd
//
//  One view per step type, the feedback panel, and `StepFlowView`, which runs a flow of
//  steps for both grammar lessons and usage quizzes.
//

import SwiftUI

// MARK: - Flow

struct StepFlowView: View {
    let flow: StepFlow
    let language: Language
    var accent: Color = Theme.grammar
    let onFinish: () -> Void

    @State private var feedback: AnswerResult?

    var body: some View {
        VStack(spacing: 0) {
            if let item = flow.current {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if item.isRetry {
                            Label("One more try", systemImage: "arrow.counterclockwise")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(Theme.caution)
                        }
                        StepView(item: item, model: flow.model, language: language, accent: accent, revealed: feedback != nil)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(item.id)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))

                bottomBar(item)
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.15), value: flow.index)
        .onChange(of: flow.model?.result) { _, result in
            // Match exercises check themselves.
            if let result, feedback == nil, flow.model?.checksItself == true { show(result) }
        }
        .onChange(of: flow.isFinished) { _, finished in
            if finished { onFinish() }
        }
        .sensoryFeedback(trigger: feedback) { _, new in
            guard let new else { return nil }
            return new.isCorrect ? .success : .error
        }
    }

    @ViewBuilder
    private func bottomBar(_ item: StepFlow.Item) -> some View {
        VStack(spacing: 0) {
            if let feedback, let exercise = item.step.exercise {
                FeedbackPanel(result: feedback, exercise: exercise, language: language) {
                    next()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Group {
                    switch item.step {
                    case .explain:
                        Button("Continue") { next() }
                            .buttonStyle(.plate)
                    case .exercise:
                        if let model = flow.model, !model.checksItself {
                            Button("Check") { check() }
                                .buttonStyle(.plate)
                                .disabled(!model.canCheck)
                        } else {
                            Text("Tap a word on the left, then its partner on the right.")
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                                .frame(maxWidth: .infinity, minHeight: 58)
                        }
                    case .unsupported:
                        Button("Skip") { next() }
                            .buttonStyle(.plate)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .animation(.spring(duration: 0.35, bounce: 0.2), value: feedback)
    }

    private func check() {
        guard let model = flow.model, model.canCheck else { return }
        show(model.check())
    }

    private func show(_ result: AnswerResult) {
        flow.record(result)
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { feedback = result }
    }

    private func next() {
        feedback = nil
        flow.advance()
    }
}

private struct StepView: View {
    let item: StepFlow.Item
    let model: ExerciseModel?
    let language: Language
    let accent: Color
    let revealed: Bool

    var body: some View {
        switch item.step {
        case let .explain(explanation):
            ExplainView(explanation: explanation, language: language, accent: accent)
        case .exercise:
            if let model {
                ExerciseView(model: model, language: language, accent: accent, revealed: revealed)
            }
        case let .unsupported(type):
            Text("This step (\(type)) needs a newer version of Fremd.")
                .foregroundStyle(Theme.inkSoft)
        }
    }
}

// MARK: - Teaching card

struct ExplainView: View {
    let explanation: Explanation
    let language: Language
    var accent: Color = Theme.grammar

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(explanation.title)
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if let body = explanation.body {
                MarkdownText(body)
                    .font(.body)
                    .foregroundStyle(Theme.ink.opacity(0.85))
                    .lineSpacing(3)
            }

            if let table = explanation.table {
                TableView(table: table, language: language, accent: accent)
            }

            if let examples = explanation.examples, !examples.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(examples.enumerated()), id: \.offset) { index, example in
                        ExampleRow(example: example, language: language)
                        if index < examples.count - 1 {
                            Divider().overlay(Theme.line).padding(.leading, 16)
                        }
                    }
                }
                .background(Theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
            }

            if let tip = explanation.tip {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Theme.caution)
                    MarkdownText(tip)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink.opacity(0.85))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.plateYellow.opacity(0.16), in: .rect(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }

    var body: some View {
        Text(inlineMarkdown(source))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ExampleRow: View {
    let example: Example
    let language: Language

    var body: some View {
        Button {
            Speaker.shared.say(example.text, in: language)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    MarkdownText(example.text)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    if !example.translation.isEmpty {
                        Text(example.translation)
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.tint)
                    .padding(.top, 3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Plays the sentence")
    }
}

private struct TableView: View {
    let table: TableBlock
    let language: Language
    let accent: Color

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
            if let columns = table.columns {
                GridRow {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                        Text(column.uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(.vertical, 8)
                Divider().overlay(Theme.line)
            }
            ForEach(Array(table.rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                        MarkdownText(cell)
                            .font(column == table.highlight ? .body.weight(.bold) : .body)
                            .foregroundStyle(column == table.highlight ? accent : Theme.ink)
                    }
                }
                .padding(.vertical, 9)
                if index < table.rows.count - 1 {
                    Divider().overlay(Theme.line.opacity(0.6))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Exercises

struct ExerciseView: View {
    let model: ExerciseModel
    let language: Language
    var accent: Color = Theme.grammar
    let revealed: Bool

    var body: some View {
        switch model.exercise {
        case let .choice(choice): ChoiceView(choice: choice, model: model, revealed: revealed, accent: accent)
        case let .cloze(cloze): ClozeView(cloze: cloze, model: model, language: language, revealed: revealed, accent: accent)
        case let .order(order): OrderView(order: order, model: model, revealed: revealed)
        case let .match(match): MatchView(match: match, model: model, language: language)
        case let .trueFalse(tf): TrueFalseView(item: tf, model: model, revealed: revealed)
        }
    }
}

private struct ExerciseHeading: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(Theme.inkSoft)
    }
}

/// Inline markdown (`*word*`, `**word**`) as styled text.
func inlineMarkdown(_ source: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
}

/// An empty gap to underline. Braille blanks are invisible but not whitespace, so the
/// underline is drawn even when the gap starts the line.
let emptyGap = String(repeating: "\u{2800}", count: 6)

/// A prompt with `___` drawn as a blank, or filled with the current pick.
private func blankText(_ prompt: String, fill: String?, color: Color) -> Text {
    let parts = prompt.components(separatedBy: "___")
    guard parts.count > 1 else { return Text(inlineMarkdown(prompt)) }
    var result = AttributedString()
    for (index, part) in parts.enumerated() {
        result += inlineMarkdown(part)
        if index < parts.count - 1 {
            var gap = AttributedString(fill.map { " \($0) " } ?? emptyGap)
            gap.underlineStyle = .single
            gap.foregroundColor = fill == nil ? Theme.inkFaint : color
            result += gap
        }
    }
    return Text(result)
}

private struct ChoiceView: View {
    let choice: Choice
    let model: ExerciseModel
    let revealed: Bool
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                ExerciseHeading(text: choice.prompt.contains("___") ? String(localized: "Fill the gap") : String(localized: "Choose the answer"))
                blankText(choice.prompt, fill: model.selected.map { choice.options[$0] }, color: accent)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let translation = choice.translation {
                    Text(translation)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
            }

            VStack(spacing: 10) {
                ForEach(Array(choice.options.enumerated()), id: \.offset) { index, option in
                    OptionButton(text: option, state: state(index), shortcut: index + 1) {
                        model.selected = index
                    }
                    .disabled(revealed)
                }
            }
        }
    }

    private func state(_ index: Int) -> OptionButton.State {
        if revealed {
            if index == choice.answer { return .right }
            if index == model.selected { return .wrong }
            return .idle
        }
        return model.selected == index ? .selected : .idle
    }
}

struct OptionButton: View {
    enum State { case idle, selected, right, wrong }

    let text: String
    let state: State
    var shortcut: Int? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let shortcut {
                    Text("\(shortcut)")
                        .font(.caption.weight(.heavy).monospacedDigit())
                        .foregroundStyle(state == .selected ? Theme.ground : Theme.inkSoft)
                        .frame(width: 24, height: 24)
                        .background(state == .selected ? Theme.ground.opacity(0.2) : Theme.sunken, in: .rect(cornerRadius: 7, style: .continuous))
                }
                Text(text)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(foreground)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if state == .right { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.up) }
                if state == .wrong { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.down) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(border, lineWidth: state == .idle ? 1 : 2))
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.selection, trigger: state == .selected)
        .accessibilityAddTraits(state == .selected ? .isSelected : [])
    }

    private var foreground: Color { state == .selected ? Theme.ground : Theme.ink }

    private var background: Color {
        switch state {
        case .idle: Theme.surface
        case .selected: Theme.ink
        case .right: Theme.up.opacity(0.14)
        case .wrong: Theme.down.opacity(0.12)
        }
    }

    private var border: Color {
        switch state {
        case .idle: Theme.line
        case .selected: Theme.ink
        case .right: Theme.up
        case .wrong: Theme.down
        }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.4), value: configuration.isPressed)
    }
}

private struct ClozeView: View {
    let cloze: Cloze
    @Bindable var model: ExerciseModel
    let language: Language
    let revealed: Bool
    let accent: Color

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                ExerciseHeading(text: String(localized: "Type the missing word"))
                sentence
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let translation = cloze.translation {
                    Text(translation)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    if let hint = cloze.hint {
                        Text(hint)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(accent.opacity(0.12), in: .capsule)
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.inkFaint)
                    }
                    TextField("Your answer", text: $model.typed)
                        .font(.title3.weight(.semibold))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .focused($focused)
                        .disabled(revealed)
                        .submitLabel(.done)
                }
                .padding(.horizontal, 14)
                .frame(height: 56)
                .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(focused ? Theme.ink : Theme.line, lineWidth: focused ? 2 : 1))

                if !revealed {
                    AccentKeys(language: language) { model.typed += $0 }
                }
            }
        }
        .onAppear { focused = true }
    }

    private var sentence: Text {
        let parts = cloze.parts
        var gap: AttributedString
        if revealed {
            gap = AttributedString(cloze.answer)
            gap.foregroundColor = accent
        } else {
            let typed = model.typed.trimmingCharacters(in: .whitespaces)
            gap = AttributedString(typed.isEmpty ? emptyGap : typed)
            gap.foregroundColor = typed.isEmpty ? Theme.inkFaint : Theme.ink
        }
        gap.underlineStyle = .single
        return Text(inlineMarkdown(parts.before) + gap + inlineMarkdown(parts.after))
    }
}

/// The letters a keyboard set to English doesn't offer.
struct AccentKeys: View {
    let language: Language
    let insert: (String) -> Void

    private var keys: [String] {
        switch language {
        case .es: ["á", "é", "í", "ó", "ú", "ñ", "ü", "¿", "¡"]
        case .fr: ["é", "è", "ê", "à", "â", "ç", "ô", "î", "ù", "û", "ë", "œ"]
        case .it: ["à", "è", "é", "ì", "ò", "ù"]
        }
    }

    /// At most nine keys a row, the rows balanced.
    private var rows: [[String]] {
        let rowCount = (keys.count + 8) / 9
        let perRow = (keys.count + rowCount - 1) / rowCount
        return stride(from: 0, to: keys.count, by: perRow).map { Array(keys[$0..<min($0 + perRow, keys.count)]) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        Button { insert(key) } label: {
                            Text(key)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: 46, minHeight: 38)
                                .background(Theme.sunken, in: .rect(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }
}

private struct OrderView: View {
    let order: Order
    let model: ExerciseModel
    let revealed: Bool

    @Namespace private var tiles

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                ExerciseHeading(text: String(localized: "Build the sentence"))
                MarkdownText(order.prompt)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // The answer line.
            FlowLayout(spacing: 8, lineSpacing: 10) {
                ForEach(model.placed, id: \.self) { index in
                    tile(model.tiles[index], placed: true)
                        .matchedGeometryEffect(id: index, in: tiles)
                        .onTapGesture {
                            guard !revealed else { return }
                            withAnimation(.spring(duration: 0.3, bounce: 0.25)) { model.placed.removeAll { $0 == index } }
                        }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(12)
            .background {
                // Ruled lines to build on.
                VStack(spacing: 0) {
                    ForEach(0..<2, id: \.self) { _ in
                        Spacer()
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
            }

            // The bank. Used tiles leave a ghost so nothing jumps.
            FlowLayout(spacing: 8, lineSpacing: 10) {
                ForEach(Array(model.tiles.enumerated()), id: \.offset) { index, word in
                    if model.placed.contains(index) {
                        tile(word, placed: false).opacity(0).overlay(
                            Capsule().fill(Theme.sunken).padding(.vertical, 1)
                        )
                    } else {
                        tile(word, placed: false)
                            .matchedGeometryEffect(id: index, in: tiles)
                            .onTapGesture {
                                guard !revealed else { return }
                                withAnimation(.spring(duration: 0.3, bounce: 0.25)) { model.placed.append(index) }
                            }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .sensoryFeedback(.selection, trigger: model.placed.count)
        }
    }

    private func tile(_ word: String, placed: Bool) -> some View {
        Text(word)
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.surface, in: .capsule)
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            .shadow(color: Theme.ink.opacity(placed ? 0 : 0.06), radius: 0, y: 2)
            .contentShape(.capsule)
            .accessibilityAddTraits(.isButton)
    }
}

private struct MatchView: View {
    let match: Match
    let model: ExerciseModel
    let language: Language

    @State private var shake = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                ExerciseHeading(text: String(localized: "Match the pairs"))
                MarkdownText(match.prompt ?? String(localized: "Connect each word with its partner."))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 10) {
                    ForEach(Array(match.pairs.enumerated()), id: \.offset) { index, pair in
                        cell(pair.first ?? "", matched: model.matched.contains(index), picked: model.pickedLeft == index,
                             missed: model.lastMiss?.left == index) {
                            model.pickLeft(index)
                            Speaker.shared.say(pair.first ?? "", in: language)
                        }
                    }
                }
                VStack(spacing: 10) {
                    ForEach(model.rightOrder, id: \.self) { index in
                        let pair = match.pairs[index]
                        cell(pair.last ?? "", matched: model.matched.contains(index), picked: false,
                             missed: model.lastMiss?.right == index) {
                            if !model.pickRight(index), model.lastMiss != nil { shake += 1 }
                        }
                    }
                }
            }
            .modifier(Shake(animatableData: CGFloat(shake)))
            .animation(.default, value: shake)
            .sensoryFeedback(.error, trigger: shake)
            .sensoryFeedback(.success, trigger: model.matched.count)
        }
    }

    private func cell(_ text: String, matched: Bool, picked: Bool, missed: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(picked ? Theme.ground : Theme.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 8)
                .background(picked ? Theme.ink : matched ? Theme.up.opacity(0.14) : Theme.surface,
                            in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(matched ? Theme.up : Theme.line, lineWidth: matched ? 2 : 1))
                .opacity(matched ? 0.6 : 1)
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .disabled(matched)
        .animation(.snappy, value: matched)
        .animation(.snappy, value: picked)
    }
}

private struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 4), y: 0))
    }
}

private struct TrueFalseView: View {
    let item: TrueFalse
    let model: ExerciseModel
    let revealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                ExerciseHeading(text: String(localized: "True or false?"))
                MarkdownText(item.statement)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                ForEach([0, 1], id: \.self) { index in
                    OptionButton(text: index == 0 ? String(localized: "True") : String(localized: "False"), state: state(index)) {
                        model.selected = index
                    }
                    .disabled(revealed)
                }
            }
        }
    }

    private func state(_ index: Int) -> OptionButton.State {
        let right = item.answer ? 0 : 1
        if revealed {
            if index == right { return .right }
            if index == model.selected { return .wrong }
            return .idle
        }
        return model.selected == index ? .selected : .idle
    }
}

// MARK: - Feedback

struct FeedbackPanel: View {
    let result: AnswerResult
    let exercise: Exercise
    let language: Language
    let onContinue: () -> Void

    var body: some View {
        let color = result.isCorrect ? Theme.up : Theme.down
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: result.isCorrect ? "checkmark" : "xmark")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(color, in: .circle)
                Text(title)
                    .font(.stamp(.headline, .heavy))
                    .foregroundStyle(color)
                Spacer()
                if let spoken = spokenSolution {
                    Button {
                        Speaker.shared.say(spoken, in: language)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }
                    .buttonStyle(RoundIconButtonStyle(size: 36, ground: color.opacity(0.15), foreground: color))
                    .accessibilityLabel("Play the answer")
                }
            }

            if case let .almost(expected) = result {
                Text("Mind the accents: **\(expected)**")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            } else if !result.isCorrect, showsSolution {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Answer")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.inkSoft)
                    Text(exercise.solution)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
            }

            if let explanation = exercise.explanation {
                MarkdownText(explanation)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink.opacity(0.8))
            }

            Button("Continue", action: onContinue)
                .buttonStyle(.plate)
                .padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1))
        .background(Theme.surface)
        .clipShape(.rect(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous))
    }

    private var title: String {
        switch result {
        case .correct: [String(localized: "Correct"), String(localized: "Right"), String(localized: "Well done"), String(localized: "Exactly")].randomElement()!
        case .almost: String(localized: "Almost")
        case .wrong: String(localized: "Not quite")
        }
    }

    private var showsSolution: Bool {
        switch exercise {
        case .match: false
        default: true
        }
    }

    /// The full sentence in the target language, where there is one.
    private var spokenSolution: String? {
        switch exercise {
        case let .choice(c) where c.prompt.contains("___"):
            return c.prompt.replacingOccurrences(of: "___", with: exercise.solution)
        case let .cloze(c): return c.filledText
        case let .order(o): return o.answer
        default: return nil
        }
    }
}
