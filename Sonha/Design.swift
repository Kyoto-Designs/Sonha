import SwiftUI

// Identidade nova: "atlas editorial" — papel quente, tinta, verde-garrafa e latão.
// Nada de dashboard, nada de cards gigantes, nada de rosa/navy.
enum Ink {
    static let paper = Color(red: 0.957, green: 0.937, blue: 0.890)   // #F4EFE3
    static let paperDeep = Color(red: 0.918, green: 0.890, blue: 0.827)
    static let ink = Color(red: 0.110, green: 0.102, blue: 0.086)     // #1C1A16
    static let faint = Color(red: 0.110, green: 0.102, blue: 0.086).opacity(0.55)
    static let hair = Color(red: 0.110, green: 0.102, blue: 0.086).opacity(0.16)
    static let forest = Color(red: 0.137, green: 0.282, blue: 0.227)  // #23483A
    static let brass = Color(red: 0.690, green: 0.490, blue: 0.169)   // #B07D2B
    static let clay = Color(red: 0.769, green: 0.314, blue: 0.180)    // despesa
}

extension Font {
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

struct Eyebrow: View {
    var text: String
    var body: some View {
        Text(text.uppercased()).font(.mono(10, .semibold)).kerning(2.2)
            .foregroundStyle(Ink.brass)
    }
}

/// Progresso como régua editorial: linha fina, marcas, ponto de latão.
struct RulerProgress: View {
    var progress: Double
    @State private var shown: Double = 0
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Ink.hair).frame(height: 1)
                ForEach(0...10, id: \.self) { i in
                    Rectangle().fill(Ink.hair)
                        .frame(width: 1, height: i % 5 == 0 ? 7 : 4)
                        .offset(x: geo.size.width * CGFloat(i) / 10, y: 0)
                }
                Rectangle().fill(Ink.forest)
                    .frame(width: geo.size.width * CGFloat(shown), height: 2)
                Circle().fill(Ink.brass)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Ink.paper, lineWidth: 1.5))
                    .offset(x: geo.size.width * CGFloat(shown) - 4.5)
            }
        }
        .frame(height: 12)
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) { shown = progress } }
        .onChange(of: progress) { _, v in
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { shown = v }
        }
        .accessibilityElement()
        .accessibilityLabel("Progresso \(Int(progress * 100)) por cento")
    }
}

/// Imagem editorial do sonho (produto real ou monograma serif).
struct DreamImage: View {
    var dream: Dream
    var height: CGFloat
    var body: some View {
        Group {
            if let data = dream.imageData, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if !dream.imageURL.isEmpty, let url = URL(string: dream.imageURL) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() }
                    else { monogram }
                }
            } else { monogram }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(Rectangle().stroke(Ink.hair, lineWidth: 1))
    }
    private var monogram: some View {
        ZStack {
            Ink.paperDeep
            Text(String(dream.name.prefix(1)).uppercased())
                .font(.serif(height * 0.55)).foregroundStyle(Ink.forest.opacity(0.8))
            Image(systemName: dream.category.symbol)
                .font(.system(size: 13)).foregroundStyle(Ink.brass)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(8)
        }
    }
}

/// Liquid Glass só onde faz sentido: controlos flutuantes. Fallback material.
struct FloatingGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        }
    }
}
extension View { func floatingGlass() -> some View { modifier(FloatingGlass()) } }

struct ToastView: View {
    var text: String
    var body: some View {
        Text(text).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.paper)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .background(Ink.ink, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
            .padding(.bottom, 86)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
