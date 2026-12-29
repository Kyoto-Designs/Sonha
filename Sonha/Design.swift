import SwiftUI

// [ Sonha ] 3.1 — preto puro, branco, azul elétrico. Só sonhos.
// Cada animação tem significado: entrada, progresso, conquista. Nada de espetáculo vazio.
enum Ink {
    static let bg = Color.black
    static let surface = Color.white.opacity(0.055)
    static let surfaceHi = Color.white.opacity(0.10)
    static let text = Color.white
    static let dim = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.38)
    static let hair = Color.white.opacity(0.16)
    static let hairSoft = Color.white.opacity(0.07)   // bordas quase invisíveis (3.1)
    static let blue = Color(red: 0.16, green: 0.47, blue: 1.0)      // #2979FF
    static let blueSoft = Color(red: 0.16, green: 0.47, blue: 1.0).opacity(0.16)
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    /// Título manuscrito do esboço do Pan (fonte do sistema, com fallback serif).
    static func hand(_ size: CGFloat) -> Font {
        .custom("SnellRoundhand-Bold", size: size, relativeTo: .largeTitle)
    }
}

/// Número que conta até ao valor — usado no total e nas percentagens.
struct CountUp: View, Animatable {
    var value: Double
    var format: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(format(value)) }
}

/// Linha de pontinhos do esboço: Total ........ 30€
struct DottedLeader: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: geo.size.height - 4))
                p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height - 4))
            }
            .stroke(Ink.faint, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 9]))
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// Progresso: linha fina branca, preenchimento azul com brilho discreto.
struct DreamProgress: View {
    var progress: Double
    var height: CGFloat = 3
    @State private var shown: Double = 0
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.hair).frame(height: height)
                Capsule().fill(LinearGradient(colors: [Ink.blue.opacity(0.75), Ink.blue],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * CGFloat(shown)), height: height)
                    .shadow(color: Ink.blue.opacity(0.55), radius: 5)
                if shown > 0.01 && shown < 0.995 {
                    Circle().fill(Ink.text)
                        .frame(width: height + 3, height: height + 3)
                        .offset(x: geo.size.width * CGFloat(shown) - (height + 3) / 2)
                        .shadow(color: Ink.blue.opacity(0.8), radius: 4)
                }
            }
        }
        .frame(height: height)
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.88)) { shown = progress } }
        .onChange(of: progress) { _, v in
            withAnimation(.spring(response: 0.7, dampingFraction: 0.88)) { shown = v }
        }
        .accessibilityElement()
        .accessibilityLabel("Progresso \(Int(progress * 100)) por cento")
    }
}

/// Imagem do sonho: foto real do produto ou monograma branco sobre preto.
struct DreamImage: View {
    var dream: Dream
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
    }
    private var monogram: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.13), Color(white: 0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(String(dream.name.prefix(1)).uppercased())
                .font(.system(size: 44, weight: .light, design: .serif))
                .foregroundStyle(Ink.text.opacity(0.9))
            Image(systemName: dream.category.symbol)
                .font(.system(size: 13)).foregroundStyle(Ink.blue)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(9)
        }
    }
}

/// Mensagem emocional contextual — o desejo, não a calculadora.
func dreamWhisper(_ d: Dream) -> String {
    if d.done { return "Yours. Finally." }
    switch d.progress {
    case 0.9...: return "Almost yours."
    case 0.75...: return "So close you can picture it."
    case 0.5...: return "Halfway to real."
    case 0.25...: return "It's taking shape."
    case 0.01...: return "Every euro brings it closer."
    default: return "Imagine it yours."
    }
}

/// Liquid Glass só nos controlos flutuantes. Fallback material escuro.
struct FloatingGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
        }
    }
}
extension View { func floatingGlass() -> some View { modifier(FloatingGlass()) } }

struct ToastView: View {
    var text: String
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Ink.blue).frame(width: 7, height: 7)
            Text(text).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(Color(white: 0.12), in: Capsule())
        .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 16, y: 8)
        .padding(.bottom, 96)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Celebração só na conquista: pontos azuis/brancos a cair uma vez.
struct Celebration: View {
    @State private var fall = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<42, id: \.self) { i in
                    let x = geo.size.width * CGFloat((i * 37) % 100) / 100
                    let delay = Double(i % 14) * 0.05
                    Circle()
                        .fill(i % 3 == 0 ? Ink.text : Ink.blue)
                        .frame(width: i % 4 == 0 ? 7 : 4, height: i % 4 == 0 ? 7 : 4)
                        .position(x: x, y: fall ? geo.size.height * 0.72 : -20)
                        .opacity(fall ? 0 : 1)
                        .animation(.easeIn(duration: 1.5).delay(delay), value: fall)
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { fall = true }
        .accessibilityHidden(true)
    }
}

/// Microinteração consistente: toque encolhe de leve, com spring. Nada além disso.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

extension View {
    /// Largura de leitura: centra em ecrãs largos, respira nos estreitos.
    func readableWidth() -> some View {
        frame(maxWidth: 560).frame(maxWidth: .infinity)
    }
}
