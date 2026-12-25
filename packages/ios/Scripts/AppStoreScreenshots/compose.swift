//
//  compose.swift
//
//  Composes the App Store screenshots from raw simulator captures: iPhone 6.9"
//  (1320 × 2868) and iPad 13" (2064 × 2752), in English and German. Rendered
//  with SwiftUI so the headlines use the app's own "stamp" type: SF Pro,
//  expanded width, black weight.
//
//  Usage: Scripts/AppStoreScreenshots/make.sh  (captures, then runs this)
//         compose <raw-dir> <icon.png> <out-dir> <iphone|ipad> <en|de>
//

import AppKit
import SwiftUI

// MARK: - Palette (mirrors Theme.swift)

extension Color {
    init(_ hex: UInt32, _ opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum P {
    static let chalk = Color(0xE9ECE8)
    static let chalkHi = Color(0xF4F6F2)
    static let chalkLo = Color(0xDCE0DB)
    static let surface = Color(0xFAFBF9)
    static let line = Color(0xD2D7D1)
    static let ink = Color(0x13202D)
    static let inkTop = Color(0x1C2D3E)
    static let inkBottom = Color(0x0B141D)
    static let inkSoft = Color(0x5A6571)
    static let onInk = Color(0xEEF1EE)
    static let onInkSoft = Color(0x9AA8B6)
    // The parts of a day, as bumper plates.
    static let words = Color(0x2456C8)
    static let grammar = Color(0xD23A2E)
    static let usage = Color(0x23924F)
    static let yellow = Color(0xF4B400)
}

extension Font {
    static func stamp(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

// MARK: - Devices and languages

enum Kind: String { case iphone, ipad }
enum Lang: String { case en, de }

/// Sizes for one App Store display class. Points are output pixels.
struct Layout {
    var size: CGSize
    var margin: CGFloat
    var top: CGFloat
    var eyebrow: CGFloat
    var headline: CGFloat
    var sub: CGFloat
    var subWidth: CGFloat
    var icon: CGFloat
    /// Top of the device frame on the slide.
    var deviceTop: CGFloat
    var screenWidth: CGFloat
    var bezel: CGFloat
    /// Scales decoration (chips, bubbles) drawn at iPhone size.
    var deco: CGFloat

    static let iphone = Layout(size: CGSize(width: 1320, height: 2868), margin: 110, top: 200, eyebrow: 38,
                               headline: 124, sub: 50, subWidth: 1080, icon: 96, deviceTop: 930,
                               screenWidth: 1000, bezel: 20, deco: 1)
    static let ipad = Layout(size: CGSize(width: 2064, height: 2752), margin: 190, top: 190, eyebrow: 44,
                             headline: 150, sub: 58, subWidth: 1560, icon: 112, deviceTop: 970,
                             screenWidth: 1580, bezel: 44, deco: 1.3)

    var screenOrigin: CGPoint { CGPoint(x: (size.width - screenWidth) / 2, y: deviceTop + bezel) }
}

// MARK: - Content

struct Copy {
    var eyebrow: String
    var headline: String
    var sub: String
}

struct Callout {
    /// Region of the raw capture, in pixels.
    var crop: CGRect
    /// How much larger than in the device: the card lifts out of the screen right over its source.
    var zoom: CGFloat = 1.2
    /// Nudge from the source position, in slide pixels.
    var offset: CGSize = .zero
    var cornerRadius: CGFloat = 60
    /// Content without its own card gets one.
    var padded = false
    var rotation: Double = 0
}

enum Decoration { case none, words, greetings }

struct Slide {
    var screen: String
    var dark: Bool
    var accent: Color
    var copy: [Lang: Copy]
    var callouts: [Kind: Callout] = [:]
    /// Callouts for a language whose longer text moves the region.
    var localCallouts: [Lang: [Kind: Callout]] = [:]
    var showIcon = false
    var decoration: Decoration = .none
    /// Moves the device down, in slide pixels, to make room above it.
    var deviceDrop: [Kind: CGFloat] = [:]
}

let slides: [Slide] = [
    Slide(screen: "today", dark: true, accent: P.yellow,
          copy: [
              .en: Copy(eyebrow: "A FEW MINUTES A DAY", headline: "A little,\nevery day.",
                        sub: "Words, grammar and real texts, a few minutes each. Meet every goal and your streak grows."),
              .de: Copy(eyebrow: "EIN PAAR MINUTEN AM TAG", headline: "Ein bisschen,\njeden Tag.",
                        sub: "Wörter, Grammatik und echte Texte, je ein paar Minuten. Schaffst du alle Ziele, wächst deine Serie."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 60, y: 645, width: 1200, height: 770), zoom: 1.22, rotation: -1.5),
              .ipad: Callout(crop: CGRect(x: 385, y: 362, width: 1295, height: 530), zoom: 1.25, rotation: -1.5),
          ],
          showIcon: true),
    Slide(screen: "review", dark: false, accent: P.words,
          copy: [
              .en: Copy(eyebrow: "WORDS", headline: "Just before\nyou forget.",
                        sub: "Flash cards for the 5,000 most common words, each one back right when you need it."),
              .de: Copy(eyebrow: "WÖRTER", headline: "Kurz bevor du\nvergisst.",
                        sub: "Karteikarten für die 5.000 häufigsten Wörter, jede genau dann zurück, wenn du sie brauchst."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 44, y: 2540, width: 1232, height: 204), zoom: 1.3,
                               offset: CGSize(width: 0, height: -560), padded: true, rotation: 1.5),
              // On iPad the buttons sit far below the card: lift them into the space between.
              .ipad: Callout(crop: CGRect(x: 500, y: 2560, width: 1060, height: 140), zoom: 1.45,
                             offset: CGSize(width: 0, height: -790), padded: true, rotation: 1.5),
          ]),
    Slide(screen: "reader", dark: true, accent: P.usage,
          copy: [
              .en: Copy(eyebrow: "READING", headline: "Real texts.\nTap any word.",
                        sub: "News, stories and classics, each with a short quiz. Every word is one tap from its meaning."),
              .de: Copy(eyebrow: "LESEN", headline: "Echte Texte.\nTipp ein Wort an.",
                        sub: "Nachrichten, Geschichten und Klassiker, jeweils mit kurzem Quiz. Jedes Wort ist nur einen Tipp entfernt."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 50, y: 1400, width: 1220, height: 500), zoom: 1.2, padded: true, rotation: -1.5),
              .ipad: Callout(crop: CGRect(x: 465, y: 1265, width: 1140, height: 360), zoom: 1.3, padded: true, rotation: -1.5),
          ]),
    Slide(screen: "lesson", dark: false, accent: P.grammar,
          copy: [
              .en: Copy(eyebrow: "GRAMMAR", headline: "Grammar in\nsmall bites.",
                        sub: "A short, clear explanation, then exercises. Anything you miss comes back at the end."),
              .de: Copy(eyebrow: "GRAMMATIK", headline: "Grammatik in\nHäppchen.",
                        sub: "Eine kurze, klare Erklärung, dann Übungen. Was danebengeht, kommt am Ende noch einmal."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 60, y: 780, width: 1200, height: 820), zoom: 1.16, rotation: 1.5),
              .ipad: Callout(crop: CGRect(x: 425, y: 405, width: 1210, height: 570), zoom: 1.25, rotation: 1.5),
          ],
          localCallouts: [
              .de: [.iphone: Callout(crop: CGRect(x: 60, y: 845, width: 1200, height: 830), zoom: 1.16, rotation: 1.5)],
          ]),
    Slide(screen: "listen", dark: true, accent: P.yellow,
          copy: [
              .en: Copy(eyebrow: "LISTENING", headline: "Train\nyour ear.",
                        sub: "Radio reports and podcasts. The transcript waits until you want it, then follows along."),
              .de: Copy(eyebrow: "HÖREN", headline: "Schule\ndein Gehör.",
                        sub: "Radioberichte und Podcasts. Das Transkript wartet, bis du es brauchst, und läuft dann mit."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 62, y: 1855, width: 1196, height: 470), zoom: 1.2, rotation: -1.5),
              .ipad: Callout(crop: CGRect(x: 440, y: 1095, width: 1155, height: 220), zoom: 1.35, rotation: -1.5),
          ]),
    Slide(screen: "words", dark: false, accent: P.words,
          copy: [
              .en: Copy(eyebrow: "COVERAGE", headline: "Every word\ncounts.",
                        sub: "See how much of everyday Spanish your words cover. A few hundred get you past half."),
              .de: Copy(eyebrow: "WORTSCHATZ", headline: "Jedes Wort\nzählt.",
                        sub: "Sieh, wie viel vom alltäglichen Spanisch deine Wörter abdecken. Ein paar hundert reichen für mehr als die Hälfte."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 60, y: 488, width: 1200, height: 775), zoom: 1.2, rotation: 1.5),
              .ipad: Callout(crop: CGRect(x: 36, y: 372, width: 1992, height: 445), zoom: 1.05, rotation: 1.2),
          ],
          localCallouts: [
              .de: [.iphone: Callout(crop: CGRect(x: 60, y: 488, width: 1200, height: 818), zoom: 1.2, rotation: 1.5)],
          ],
          decoration: .words),
    Slide(screen: "progress", dark: true, accent: P.grammar,
          copy: [
              .en: Copy(eyebrow: "STREAK", headline: "Keep the\nstreak going.",
                        sub: "Your streak, minutes and recall at a glance, compared with the week before."),
              .de: Copy(eyebrow: "SERIE", headline: "Bleib\ndran.",
                        sub: "Serie, Minuten und Trefferquote auf einen Blick, verglichen mit der Vorwoche."),
          ],
          callouts: [
              .iphone: Callout(crop: CGRect(x: 60, y: 488, width: 1200, height: 868), zoom: 1.15, rotation: -1.5),
              .ipad: Callout(crop: CGRect(x: 385, y: 370, width: 1295, height: 588), zoom: 1.25, rotation: -1.5),
          ]),
    Slide(screen: "languages", dark: false, accent: P.usage,
          copy: [
              .en: Copy(eyebrow: "THREE LANGUAGES", headline: "Hola. Bonjour.\nCiao.",
                        sub: "Learn Spanish, French or Italian, with translations and explanations in English or German."),
              .de: Copy(eyebrow: "DREI SPRACHEN", headline: "Hola. Bonjour.\nCiao.",
                        sub: "Lerne Spanisch, Französisch oder Italienisch, mit Übersetzungen und Erklärungen auf Deutsch oder Englisch."),
          ],
          decoration: .greetings,
          deviceDrop: [.iphone: 300, .ipad: 420]),
]

/// Word chips floating around the device: a word in each language with its translation.
struct WordChip { let code: String; let word: String; let en: String; let de: String; let at: UnitPoint; let tilt: Double }

let wordChips: [WordChip] = [
    WordChip(code: "ES", word: "el coche", en: "car", de: "Auto", at: UnitPoint(x: 0.2, y: 0.735), tilt: -4),
    WordChip(code: "FR", word: "le pain", en: "bread", de: "Brot", at: UnitPoint(x: 0.8, y: 0.8), tilt: 3),
    WordChip(code: "IT", word: "il gatto", en: "cat", de: "Katze", at: UnitPoint(x: 0.24, y: 0.875), tilt: 2.5),
    WordChip(code: "ES", word: "la playa", en: "beach", de: "Strand", at: UnitPoint(x: 0.78, y: 0.945), tilt: -3),
]

/// Greetings in speech bubbles, shaped like the bubble in the app icon, above the device.
/// `x` is a fraction of the slide's width; `rise` is how far the center sits above the device's
/// top edge, at iPhone scale.
struct Greeting { let text: String; let color: Color; let x: CGFloat; let rise: CGFloat; let tilt: Double; let tailLeft: Bool }

let greetings: [Greeting] = [
    Greeting(text: "¡Hola!", color: P.words, x: 0.26, rise: 262, tilt: -6, tailLeft: true),
    Greeting(text: "Ciao!", color: P.usage, x: 0.79, rise: 250, tilt: 5, tailLeft: false),
    Greeting(text: "Bonjour !", color: P.grammar, x: 0.53, rise: 52, tilt: -2.5, tailLeft: true),
]

// MARK: - Images

func loadCG(_ path: String) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("Cannot read \(path)") }
    return img
}

func save(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    // App Store Connect rejects screenshots with an alpha channel: flatten to RGB.
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let flat = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, flat, nil)
    CGImageDestinationFinalize(dest)
}

/// ImageRenderer now and then hands back an all-black image without an error. Every slide has
/// a lit background (even the darkest ink is above this), so a black one is a failed render.
func isBlank(_ image: CGImage) -> Bool {
    let size = 32
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    let drawn: Void? = pixels.withUnsafeMutableBytes { buffer in
        CGContext(data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
            .draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    }
    guard drawn != nil else { return true }
    return !pixels.enumerated().contains { $0.offset % 4 != 3 && $0.element > 8 }
}

// MARK: - Device frames

/// A titanium band around black glass, as on the 6.9" iPhone.
struct Phone: View {
    let screen: CGImage
    let layout: Layout

    var body: some View {
        let screenWidth = layout.screenWidth
        let s = screenWidth / CGFloat(screen.width)
        let screenH = CGFloat(screen.height) * s
        let bezel = layout.bezel
        let rIn: CGFloat = 186 * s
        let rOut = rIn + bezel

        ZStack {
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .fill(LinearGradient(colors: [Color(0x4A4F56), Color(0x1D2024), Color(0x2C3035), Color(0x50555C)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05), .white.opacity(0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            RoundedRectangle(cornerRadius: rOut - 6, style: .continuous)
                .fill(Color.black)
                .padding(6)
            Image(decorative: screen, scale: 1)
                .resizable()
                .frame(width: screenWidth, height: screenH)
                .clipShape(RoundedRectangle(cornerRadius: rIn, style: .continuous))
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black)
                        .frame(width: 375 * s, height: 111 * s)
                        .padding(.top, 33 * s)
                }
        }
        .frame(width: screenWidth + bezel * 2, height: screenH + bezel * 2)
        .background(alignment: .topLeading) {
            // Side buttons, peeking out of the band.
            let button = Color(0x2E3237)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 90).offset(x: -5, y: 330)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 150).offset(x: -5, y: 470)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 150).offset(x: -5, y: 650)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 230)
                    .offset(x: screenWidth + bezel * 2 - 3, y: 540)
            }
        }
    }
}

/// An aluminium iPad Pro: even, slim bezels and softly rounded corners.
struct Pad: View {
    let screen: CGImage
    let layout: Layout

    var body: some View {
        let screenWidth = layout.screenWidth
        let s = screenWidth / CGFloat(screen.width)
        let screenH = CGFloat(screen.height) * s
        let bezel = layout.bezel
        let rIn: CGFloat = 76 * s
        let rOut = rIn + bezel

        ZStack {
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .fill(LinearGradient(colors: [Color(0x5C6168), Color(0x26292D), Color(0x34383D), Color(0x60656C)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05), .white.opacity(0.28)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            RoundedRectangle(cornerRadius: rOut - 7, style: .continuous)
                .fill(Color.black)
                .padding(7)
            Image(decorative: screen, scale: 1)
                .resizable()
                .frame(width: screenWidth, height: screenH)
                .clipShape(RoundedRectangle(cornerRadius: rIn, style: .continuous))
        }
        .frame(width: screenWidth + bezel * 2, height: screenH + bezel * 2)
        .background(alignment: .topTrailing) {
            // Top button, on the right of the top edge.
            RoundedRectangle(cornerRadius: 4).fill(Color(0x3A3E43))
                .frame(width: 150, height: 9).offset(x: -220, y: -5)
        }
    }
}

// MARK: - Decoration

/// The app icon's speech bubble: a rounded body with a short tail at a lower corner.
struct BubbleShape: Shape {
    var tailLeft = true

    func path(in rect: CGRect) -> Path {
        let tail = rect.height * 0.3
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - tail)
        let path = Path(roundedRect: body, cornerRadius: body.height * 0.36, style: .continuous)
        // Tail, drawn for a bubble speaking from the lower left, then mirrored if needed.
        var t = Path()
        let h = body.height, b = body.maxY
        t.move(to: CGPoint(x: h * 0.3, y: b - h * 0.3))
        t.addLine(to: CGPoint(x: h * 0.9, y: b - h * 0.3))
        t.addLine(to: CGPoint(x: h * 0.9, y: b - 1))
        t.addCurve(to: CGPoint(x: h * 0.12, y: b + tail),
                   control1: CGPoint(x: h * 0.72, y: b + tail * 0.4), control2: CGPoint(x: h * 0.42, y: b + tail * 0.85))
        t.addCurve(to: CGPoint(x: h * 0.42, y: b - 1),
                   control1: CGPoint(x: h * 0.26, y: b + tail * 0.62), control2: CGPoint(x: h * 0.4, y: b + tail * 0.3))
        t.closeSubpath()
        if !tailLeft {
            t = t.applying(CGAffineTransform(translationX: rect.width, y: 0).scaledBy(x: -1, y: 1))
        }
        // One outline, so the edge stroke doesn't run through the join.
        return path.union(t.offsetBy(dx: rect.minX, dy: 0))
    }
}

struct GreetingBubbles: View {
    let layout: Layout
    let deviceTop: CGFloat

    var body: some View {
        let k = layout.deco
        ZStack {
            ForEach(greetings, id: \.text) { greeting in
                Text(greeting.text)
                    .font(.stamp(64 * k))
                    .foregroundStyle(P.onInk)
                    .padding(.horizontal, 54 * k)
                    .padding(.top, 34 * k)
                    .padding(.bottom, 34 * k + 50 * k)
                    .background {
                        ZStack {
                            BubbleShape(tailLeft: greeting.tailLeft).fill(greeting.color)
                            BubbleShape(tailLeft: greeting.tailLeft)
                                .fill(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.12)],
                                                     startPoint: .top, endPoint: .bottom))
                            BubbleShape(tailLeft: greeting.tailLeft)
                                .stroke(.white.opacity(0.35), lineWidth: 2)
                        }
                    }
                    .shadow(color: greeting.color.opacity(0.45), radius: 40 * k, y: 26 * k)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    .rotationEffect(.degrees(greeting.tilt))
                    .position(x: greeting.x * layout.size.width, y: deviceTop - greeting.rise * k)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

struct WordChips: View {
    let layout: Layout
    let lang: Lang

    var body: some View {
        let k = layout.deco
        ZStack {
            ForEach(wordChips, id: \.word) { chip in
                HStack(spacing: 22 * k) {
                    Text(chip.code)
                        .font(.stamp(30 * k, .heavy))
                        .foregroundStyle(P.onInk)
                        .padding(.horizontal, 14 * k)
                        .padding(.vertical, 8 * k)
                        .background(P.ink, in: .rect(cornerRadius: 12 * k, style: .continuous))
                    Text(chip.word)
                        .font(.system(size: 50 * k, weight: .bold))
                        .foregroundStyle(P.ink)
                    Text(lang == .de ? chip.de : chip.en)
                        .font(.system(size: 50 * k, weight: .medium))
                        .foregroundStyle(P.inkSoft)
                }
                .padding(.leading, 24 * k)
                .padding(.trailing, 40 * k)
                .padding(.vertical, 24 * k)
                .background(P.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(P.line, lineWidth: 2))
                .shadow(color: .black.opacity(0.2), radius: 40 * k, y: 24 * k)
                .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
                .rotationEffect(.degrees(chip.tilt))
                .position(x: chip.at.x * layout.size.width, y: chip.at.y * layout.size.height)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

// MARK: - Slide

struct SlideView: View {
    let slide: Slide
    let screen: CGImage
    let icon: CGImage
    let kind: Kind
    let lang: Lang

    var layout: Layout { kind == .iphone ? .iphone : .ipad }
    var copy: Copy { slide.copy[lang] ?? slide.copy[.en]! }
    var fg: Color { slide.dark ? P.onInk : P.ink }
    var fgSoft: Color { slide.dark ? P.onInkSoft : P.inkSoft }
    var deviceHeight: CGFloat {
        CGFloat(screen.height) * layout.screenWidth / CGFloat(screen.width) + layout.bezel * 2
    }
    var deviceTop: CGFloat { layout.deviceTop + (slide.deviceDrop[kind] ?? 0) }
    /// The capture's top left on the slide.
    var screenOrigin: CGPoint { CGPoint(x: layout.screenOrigin.x, y: deviceTop + layout.bezel) }

    var body: some View {
        let W = layout.size.width, H = layout.size.height
        ZStack(alignment: .top) {
            background

            // Copy.
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: layout.eyebrow * 0.58) {
                    if slide.showIcon {
                        Image(decorative: icon, scale: 1)
                            .resizable()
                            .frame(width: layout.icon, height: layout.icon)
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    } else {
                        Capsule().fill(slide.accent).frame(width: layout.eyebrow * 0.37, height: layout.eyebrow * 1.2)
                    }
                    Text(copy.eyebrow)
                        .font(.stamp(layout.eyebrow, .heavy))
                        .tracking(layout.eyebrow * 0.16)
                        .foregroundStyle(slide.dark ? slide.accent : P.ink.opacity(0.62))
                }
                .padding(.bottom, layout.eyebrow * 1.05)

                Text(copy.headline)
                    .font(.stamp(layout.headline))
                    .lineSpacing(-layout.headline * 0.05)
                    .foregroundStyle(fg)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, layout.headline * 0.27)

                Text(copy.sub)
                    .font(.system(size: layout.sub, weight: .medium))
                    .lineSpacing(layout.sub * 0.16)
                    .foregroundStyle(fgSoft)
                    .frame(maxWidth: layout.subWidth, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, layout.margin)
            .padding(.top, layout.top)

            // Device, bleeding off the bottom edge.
            Group {
                if kind == .iphone { Phone(screen: screen, layout: layout) } else { Pad(screen: screen, layout: layout) }
            }
            .shadow(color: .black.opacity(slide.dark ? 0.55 : 0.22), radius: 60, y: 40)
            .shadow(color: .black.opacity(slide.dark ? 0.35 : 0.12), radius: 12, y: 6)
            .position(x: W / 2, y: deviceTop + deviceHeight / 2)

            if let c = slide.localCallouts[lang]?[kind] ?? slide.callouts[kind] {
                callout(c)
            }
            switch slide.decoration {
            case .words: WordChips(layout: layout, lang: lang)
            case .greetings: GreetingBubbles(layout: layout, deviceTop: deviceTop)
            case .none: EmptyView()
            }
        }
        .frame(width: W, height: H)
        .clipped()
    }

    @ViewBuilder
    var background: some View {
        if slide.dark {
            ZStack {
                LinearGradient(colors: [P.inkTop, P.inkBottom], startPoint: .top, endPoint: .bottom)
                // Gym-light glow behind the device.
                RadialGradient(colors: [slide.accent.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.62),
                               startRadius: 0, endRadius: layout.size.width * 0.68)
                RadialGradient(colors: [Color(0x2456C8, 0.18), .clear], center: UnitPoint(x: 0.05, y: 0.02),
                               startRadius: 0, endRadius: layout.size.width * 0.68)
            }
        } else {
            ZStack {
                LinearGradient(colors: [P.chalkHi, P.chalk, P.chalkLo], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [slide.accent.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.62),
                               startRadius: 0, endRadius: layout.size.width * 0.68)
            }
        }
    }

    func callout(_ c: Callout) -> some View {
        let cropped = screen.cropping(to: c.crop)!
        let s = layout.screenWidth / CGFloat(screen.width)
        let pad: CGFloat = c.padded ? 40 : 0
        let innerW = c.crop.width * s * c.zoom
        let innerH = innerW * c.crop.height / c.crop.width
        let center = CGPoint(x: screenOrigin.x + c.crop.midX * s + c.offset.width,
                             y: screenOrigin.y + c.crop.midY * s + c.offset.height)
        let radius = c.cornerRadius * innerW / c.crop.width
        let card = Image(decorative: cropped, scale: 1)
            .resizable()
            .frame(width: innerW, height: innerH)
            .padding(pad)
            .background(c.padded ? P.chalk : .clear)
            .clipShape(RoundedRectangle(cornerRadius: radius + pad, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius + pad, style: .continuous)
                    .strokeBorder(.white.opacity(0.6), lineWidth: 2)
            )
        return card
            .shadow(color: .black.opacity(0.32), radius: 70, y: 46)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .rotationEffect(.degrees(c.rotation))
            .position(center)
    }
}

// MARK: - Main

@main
struct Compose {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 6, let kind = Kind(rawValue: args[4]), let lang = Lang(rawValue: args[5]) else {
            print("usage: compose <raw-dir> <icon.png> <out-dir> <iphone|ipad> <en|de>")
            exit(2)
        }
        let raw = args[1], icon = loadCG(args[2]), out = args[3]
        let layout = kind == .iphone ? Layout.iphone : Layout.ipad
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

        for (index, slide) in slides.enumerated() {
            let screen = loadCG("\(raw)/\(slide.screen).png")
            let view = SlideView(slide: slide, screen: screen, icon: icon, kind: kind, lang: lang)
            var image: CGImage?
            for _ in 1...3 where image == nil {
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                renderer.proposedSize = ProposedViewSize(layout.size)
                if let rendered = renderer.cgImage, !isBlank(rendered) { image = rendered }
            }
            guard let image else { fatalError("render failed: \(slide.screen)") }
            let path = String(format: "%@/%02d-%@.png", out, index + 1, slide.screen)
            save(image, to: path)
            print("wrote \(path) \(image.width)×\(image.height)")
        }
    }
}
