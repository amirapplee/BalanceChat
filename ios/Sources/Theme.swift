import SwiftUI

enum Theme {
    static let bg = Color(red: 0.027, green: 0.039, blue: 0.067)
    static let bg2 = Color(red: 0.047, green: 0.067, blue: 0.110)
    static let card = Color.white.opacity(0.045)
    static let field = Color.white.opacity(0.07)
    static let line = Color.white.opacity(0.09)
    static let text = Color(red: 0.929, green: 0.945, blue: 0.973)
    static let dim = Color(red: 0.525, green: 0.580, blue: 0.667)
    static let accent = Color(red: 0.482, green: 0.549, blue: 1.0)
    static let mint = Color(red: 0.220, green: 0.839, blue: 0.706)
    static let danger = Color(red: 1.0, green: 0.373, blue: 0.439)
    static let violet = Color(red: 0.541, green: 0.302, blue: 1.0)

    static let brand = LinearGradient(colors: [accent, violet], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let stop = LinearGradient(colors: [Color(red: 1, green: 0.44, blue: 0.5), Color(red: 1, green: 0.23, blue: 0.32)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct RoundButton: ButtonStyle {
    var accent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 38, height: 38)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(accent ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Theme.field))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(accent ? Color.clear : Theme.line)
            )
            .foregroundStyle(Color.white)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct Pressable: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// پس‌زمینه‌ی هاله‌ی گرادیان
struct GlowBackground: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(colors: [Theme.accent.opacity(0.32), .clear], center: UnitPoint(x: 0.78, y: -0.05), startRadius: 8, endRadius: geo.size.height * 0.55)
                RadialGradient(colors: [Theme.mint.opacity(0.18), .clear], center: UnitPoint(x: 0.15, y: 0.10), startRadius: 8, endRadius: geo.size.height * 0.45)
                RadialGradient(colors: [Theme.violet.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 1.05), startRadius: 8, endRadius: geo.size.height * 0.5)
            }
            .blur(radius: 12)
        }
    }
}
