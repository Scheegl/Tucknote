import AppKit
import SwiftUI

enum Brand {
    static func mark() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            drawPocket(in: bounds, color: .black)
            return true
        }
        image.isTemplate = true
        return image
    }

    static let rose = NSColor(srgbRed: 0.68, green: 0.15, blue: 0.36, alpha: 1)

    static func drawPocket(in bounds: CGRect, color: NSColor, fill: NSColor? = nil) {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: bounds.minX + x * bounds.width, y: bounds.minY + y * bounds.height)
        }

        let note = NSBezierPath()
        note.move(to: point(0.29, 0.47))
        note.line(to: point(0.29, 0.81))
        note.line(to: point(0.59, 0.81))
        note.line(to: point(0.72, 0.68))
        note.line(to: point(0.72, 0.49))

        let pocket = NSBezierPath()
        pocket.move(to: point(0.15, 0.52))
        pocket.line(to: point(0.46, 0.40))
        pocket.line(to: point(0.85, 0.57))
        pocket.line(to: point(0.85, 0.28))
        pocket.curve(to: point(0.73, 0.16), controlPoint1: point(0.85, 0.21), controlPoint2: point(0.80, 0.16))
        pocket.line(to: point(0.27, 0.16))
        pocket.curve(to: point(0.15, 0.28), controlPoint1: point(0.20, 0.16), controlPoint2: point(0.15, 0.21))
        pocket.close()

        for path in [note, pocket] {
            path.lineWidth = bounds.width * 0.095
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
        }

        color.setStroke()
        note.stroke()
        if let fill {
            fill.setFill()
            pocket.fill()
        }
        pocket.stroke()
    }
}

struct BrandMark: View {
    var body: some View {
        Image(nsImage: Brand.mark())
            .resizable()
            .frame(width: 23, height: 23)
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(Color(nsColor: Brand.rose), in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}

struct TucknoteFlatButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var emphasized = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(emphasized ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
            .padding(.horizontal, 8)
            .frame(minHeight: 26)
            .background(.tint.opacity(configuration.isPressed ? 0.21 : emphasized ? 0.11 : 0.045),
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .opacity(enabled ? 1 : 0.45)
    }
}

struct TucknoteField: ViewModifier {
    var icon: String? = nil
    func body(content: Content) -> some View {
        HStack(spacing: 7) {
            if let icon {
                Image(systemName: icon).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            content.textFieldStyle(.plain)
        }
        .font(.callout)
        .padding(.horizontal, 9)
        .frame(minHeight: 28)
        .background(.tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6).strokeBorder(.tint.opacity(0.20))
                .allowsHitTesting(false)
        }
    }
}

struct TucknoteChoices<Choice: Hashable>: View {
    let choices: [Choice]
    @Binding var selection: Choice
    let label: (Choice) -> String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(choices, id: \.self) { choice in
                Button(label(choice)) { selection = choice }
                    .buttonStyle(TucknoteFlatButton(emphasized: choice == selection))
                    .accessibilityAddTraits(choice == selection ? .isSelected : [])
            }
        }
    }
}

struct TucknoteNoteField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .padding(5)
            .background(.tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(.tint.opacity(0.20))
                    .allowsHitTesting(false)
            }
    }
}

struct CaptureDropLabel: View {
    var active: Bool
    var hint: String

    var body: some View {
        Label(active ? "Release to save" : hint, systemImage: "arrow.down.to.line")
            .font(.callout)
            .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(.tint.opacity(active ? 0.12 : 0.035), in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(.tint.opacity(active ? 0.9 : 0.35),
                                  style: StrokeStyle(lineWidth: 1, dash: [4]))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }
}

struct TucknoteSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content
            .buttonStyle(TucknoteFlatButton())
            .tint(dark ? Color(red: 1, green: 0.58, blue: 0.75) : Color(red: 0.66, green: 0.15, blue: 0.35))
            .background(dark ? Color(red: 0.12, green: 0.085, blue: 0.105) : Color(red: 1, green: 0.975, blue: 0.984))
    }
}
