//
//  Theme.swift
//  Fremd
//
//  The design language of fit ("chalk and iron"): a cool chalk-grey ground, deep steel
//  ink, and the competition bumper-plate colors as the only saturated hues. Each part of
//  the day gets a plate: Words blue, Grammar red, Usage green. Yellow stays reserved for
//  the single main action on a screen.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Color

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    nonisolated init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
        #elseif canImport(AppKit)
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
        #else
        self.init(hex: light)
        #endif
    }
}

#if canImport(UIKit)
private extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#elseif canImport(AppKit)
private extension NSColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#endif

enum Theme {
    /// Chalk-dusted concrete by day, rubber flooring by night.
    static let ground = Color(light: 0xE9ECE8, dark: 0x15171A)
    static let surface = Color(light: 0xFAFBF9, dark: 0x1F2226)
    static let sunken = Color(light: 0xDDE1DC, dark: 0x0F1113)
    static let ink = Color(light: 0x13202D, dark: 0xECEFF1)
    static let inkSoft = Color(light: 0x5A6571, dark: 0x9AA4AE)
    static let inkFaint = Color(light: 0x98A1A9, dark: 0x5D656E)
    static let line = Color(light: 0xD2D7D1, dark: 0x2E3238)

    /// The 15 kg plate. Reserved for the one primary action on a screen.
    static let plateYellow = Color(hex: 0xF4B400)
    static let onYellow = Color(hex: 0x13202D)
    /// Inverted card: ink ground with chalk text.
    static let inkCard = Color(light: 0x13202D, dark: 0x262B31)
    static let onInk = Color(hex: 0xEEF1EE)

    static let tint = Color(light: 0x1F4FBF, dark: 0x7FA2F5)
    static let up = Color(light: 0x1E7F48, dark: 0x4CC27F)
    static let caution = Color(light: 0x9A6400, dark: 0xF4B400)
    static let down = Color(light: 0xBF3A2B, dark: 0xF2675A)

    // The parts of a day, as bumper plates.
    static let words = Color(light: 0x2456C8, dark: 0x6D93F2)   // 20 kg blue
    static let grammar = Color(light: 0xD23A2E, dark: 0xF0604F) // 25 kg red
    static let usage = Color(light: 0x23924F, dark: 0x4CC27F)   // 10 kg green
}

// MARK: - Type

extension Font {
    /// Expanded, heavy grotesque: the numerals stamped into iron plates.
    static func stamp(_ style: Font.TextStyle, _ weight: Font.Weight = .black) -> Font {
        .system(style, weight: weight).width(.expanded)
    }

    static func stamp(size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

// MARK: - Buttons

struct PlateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.stamp(.headline, .heavy))
            .foregroundStyle(Theme.onYellow)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Theme.plateYellow, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .bottom) {
                // The rubber edge of a bumper plate.
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.onYellow.opacity(0.12), lineWidth: 1)
            }
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// The quiet sibling of the plate button: surface ground, ink text.
struct SlabButtonStyle: ButtonStyle {
    var tint: Color = Theme.ink
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

struct RoundIconButtonStyle: ButtonStyle {
    var size: CGFloat = 44
    var ground: Color = Theme.sunken
    var foreground: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(ground, in: .circle)
            .contentShape(.circle)
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.5), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PlateButtonStyle {
    static var plate: PlateButtonStyle { PlateButtonStyle() }
}

extension ButtonStyle where Self == SlabButtonStyle {
    static var slab: SlabButtonStyle { SlabButtonStyle() }
}

// MARK: - Tags

/// Small, non-interactive tag: colored pip + text.
struct Tag: View {
    let text: String
    var color: Color = Theme.inkSoft

    var body: some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 4, height: 10)
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.ink.opacity(0.8))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.13), in: .capsule)
    }
}

/// CEFR level as a stamped chip: A1 to C2.
struct LevelChip: View {
    let level: String
    var onInk = false

    var body: some View {
        Text(level)
            .font(.stamp(.caption2, .heavy))
            .foregroundStyle(onInk ? Theme.onInk : Theme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background((onInk ? Theme.onInk : Theme.ink).opacity(0.1), in: .rect(cornerRadius: 6, style: .continuous))
            .accessibilityLabel("Level \(level)")
    }
}

/// A short stack of plates: the visual signature for a day's parts.
struct PlateStripe: View {
    let colors: [Color]
    var height: CGFloat = 6

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill(color)
                    .frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Pill picker

/// Segmented control in the app's own style: an ink pill slides to the selection.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Theme.ground : Theme.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.ink)
                                    .matchedGeometryEffect(id: "pill", in: namespace)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.sunken, in: .capsule)
        .animation(.snappy(duration: 0.25), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Progress shapes

/// A ring that fills toward a goal, with a check once it's met.
struct GoalRing: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 5
    var onInk = false

    var body: some View {
        ZStack {
            Circle()
                .stroke((onInk ? Theme.onInk : Theme.ink).opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(fraction, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if fraction >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: lineWidth * 2.4, weight: .black))
                    .foregroundStyle(color)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: fraction)
        .accessibilityHidden(true)
    }
}

/// A flat track with a colored fill, for goals and band progress.
struct TrackBar: View {
    let fraction: Double
    let color: Color
    var secondary: Double = 0
    var height: CGFloat = 8
    var onInk = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill((onInk ? Theme.onInk : Theme.ink).opacity(onInk ? 0.14 : 0.08))
                if secondary > 0 {
                    Capsule().fill(color.opacity(0.35))
                        .frame(width: max(height, width * min(fraction + secondary, 1)))
                }
                if fraction > 0 {
                    Capsule().fill(color)
                        .frame(width: max(height, width * min(fraction, 1)))
                }
            }
        }
        .frame(height: height)
        .animation(.snappy, value: fraction)
        .accessibilityHidden(true)
    }
}

// MARK: - Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - Section header

struct SectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.ink)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

/// Large stamped title with a soft subtitle: the top of every tab.
struct ScreenHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Platform helpers

extension View {
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    func screenBackground() -> some View {
        background(Theme.ground.ignoresSafeArea())
    }

    func card(padding: CGFloat = 18, radius: CGFloat = 22) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: radius, style: .continuous))
    }

    @ViewBuilder
    func hideTabBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }

    /// Full-screen on iPhone; a large sheet elsewhere.
    @ViewBuilder
    func sessionCover<Item: Identifiable, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item) { value in
            content(value).frame(minWidth: 520, minHeight: 720)
        }
        #endif
    }
}
