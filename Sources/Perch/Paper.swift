import AppKit
import SwiftUI

/// Pip's own colors, for light and for dark.
extension Color {
    static let paper = pair(0xFFFBF2, 0x10231D)
    static let edge = pair(0xBFE3D3, 0x2C5547)
    static let ink = pair(0x04342C, 0xF4F2EC)
    static let quiet = pair(0x3F6B5E, 0x9FC9B9)
    static let leaf = pair(0x0F6E56, 0x9FE1CB)
    static let onLeaf = pair(0xFFFBF2, 0x04342C)
    static let tile = pair(0xE6F4ED, 0x1B382E)
    static let tileOver = pair(0xCFEBDF, 0x274D40)
    static let seed = Color(nsColor: rgb(0xEF9F27))

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? rgb(dark) : rgb(light) })
    }

    private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Where a speech bubble points at her.
struct Tail: Equatable {
    enum Side { case bottom, top, none }
    var side: Side
    var x: CGFloat = 0

    static let length: CGFloat = 12
    /// How far from the corner of a bubble its tail can be.
    static let margin: CGFloat = 24
}

/// A speech bubble with stepped corners, made of pixels as large as hers.
private struct BubbleShape: Shape {
    static let pixel: CGFloat = 3
    let tail: Tail

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY + (tail.side == .top ? Tail.length : 0), width: rect.width,
                          height: rect.height - (tail.side == .none ? 0 : Tail.length))
        let round: [(CGFloat, CGFloat)] = body.height < 60 ? [(0, 2), (1, 2), (1, 1), (2, 1), (2, 0)] : [(0, 4), (1, 4), (1, 2), (2, 2), (2, 1), (4, 1), (4, 0)]
        let steps: [(x: CGFloat, y: CGFloat)] = round.map { ($0.0 * Self.pixel, $0.1 * Self.pixel) }
        let half: [(x: CGFloat, y: CGFloat)] = [(3.5, 0), (3.5, 1), (2.5, 1), (2.5, 2), (1.5, 2), (1.5, 3), (0.5, 3), (0.5, 4)].map { ($0.0 * Self.pixel, $0.1 * Self.pixel) }
        let point = half.map { (x: -$0.x, y: $0.y) } + half.reversed()
        let tip = rect.minX + tail.x
        // Clockwise from the left side.
        var corners = steps.map { CGPoint(x: body.minX + $0.x, y: body.minY + $0.y) }
        if tail.side == .top { corners += point.map { CGPoint(x: tip + $0.x, y: body.minY - $0.y) } }
        corners += steps.reversed().map { CGPoint(x: body.maxX - $0.x, y: body.minY + $0.y) }
        corners += steps.map { CGPoint(x: body.maxX - $0.x, y: body.maxY - $0.y) }
        if tail.side == .bottom { corners += point.reversed().map { CGPoint(x: tip + $0.x, y: body.maxY + $0.y) } }
        corners += steps.reversed().map { CGPoint(x: body.minX + $0.x, y: body.maxY - $0.y) }
        return Path { $0.addLines(corners); $0.closeSubpath() }
    }
}

extension View {
    /// Puts words on her paper.
    func spoken(_ tail: Tail) -> some View {
        let shape = BubbleShape(tail: tail)
        return padding(tail.side == .top ? .top : .bottom, tail.side == .none ? 0 : Tail.length)
            .background {
                shape.fill(Color.paper).overlay { shape.stroke(Color.edge, style: StrokeStyle(lineWidth: 3, lineJoin: .miter)).clipShape(shape) }
            }
    }
}

// MARK: Buttons

struct Chore: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pressable(isPressed: configuration.isPressed) { configuration.label } }

    private struct Pressable<Label: View>: View {
        let isPressed: Bool
        @ViewBuilder let label: Label
        @State private var isOver = false

        var body: some View {
            label.foregroundStyle(Color.ink)
                .background(isOver || isPressed ? Color.tileOver : .tile, in: .rect(cornerRadius: 9, style: .continuous))
                .contentShape(.rect(cornerRadius: 9))
                .scaleEffect(isPressed ? 0.96 : 1)
                .onHover { isOver = $0 }
        }
    }
}

struct Yes: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.fontWeight(.semibold).foregroundStyle(Color.onLeaf)
            .padding(.horizontal, 12).frame(height: 28)
            .background(Color.leaf.opacity(configuration.isPressed ? 0.8 : 1), in: .rect(cornerRadius: 9, style: .continuous))
    }
}

struct Maybe: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Color.quiet).opacity(configuration.isPressed ? 0.6 : 1)
            .frame(height: 28).contentShape(.rect)
    }
}

extension View {
    /// macOS can move the keyboard to the first button of a window by itself. Then a box appears around it,
    /// and the space bar presses it, which must never happen to "Send me home". VoiceOver still reaches every button.
    func mouseOnly() -> some View { focusable(false) }
}
