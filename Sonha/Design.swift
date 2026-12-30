import SwiftUI

// [ Sonha ] 3.3 — preto puro, branco, azul elétrico. Só sonhos.
// Cada animação tem significado: entrada, progresso, conquista. Nada de espetáculo vazio.
enum Ink {
    static let bg = Color.black
    static let surface = Color.white.opacity(0.055)
    static let surfaceHi = Color.white.opacity(0.10)
    static let text = Color.white
    static let dim = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.38)
    static let hair = Color.white.opacity(0.16)
    static let hairSoft = Color.white.opacity(0.07)   // bordas quase invisíveis
    /// Azul de destaque — pode mudar por OTA (/config ui.accentHex).
    static var blue: Color {
        if let hex = UserDefaults.standard.string(forKey: "sonha-accent-hex"),
           let c = Color(hex: hex) { return c }
        return Color(red: 0.16, green: 0.47, blue: 1.0) // #2979FF
    }
    static let blueLight = Color(red: 0.45, green: 0.68, blue: 1.0) // reflexo do vidro
    static var blueSoft: Color { blue.opacity(0.16) }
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

/// Fundo: preto puro com brilho azul MUITO subtil atrás do vidro.
/// Sem isto o Liquid Glass sobre preto não tem o que refratar e fica baço.
/// Gradientes radiais estáticos: custo zero por frame, sem blur animado.
/// O conteúdo rola por cima; o vidro (nav, +, hero, toast) apanha a luz.
struct SonhaBackground: View {
    var body: some View {
        ZStack {
            Ink.bg
            // Um único brilho azul, bem baixo: só para a tab bar de vidro
            // da Apple ter o que refratar. O resto é preto puro.
            RadialGradient(colors: [Ink.blue.opacity(0.13), .clear],
                           center: UnitPoint(x: 0.5, y: 1.05),
                           startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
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
                Capsule().fill(LinearGradient(colors: [Ink.blueLight, Ink.blue],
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
            // Luz azul para o painel de vidro do hero refratar sem foto.
            RadialGradient(colors: [Ink.blue.opacity(0.30), .clear],
                           center: UnitPoint(x: 0.85, y: 0.08),
                           startRadius: 0, endRadius: 300)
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

// MARK: - Liquid Glass nativo (iOS 26) com fallback material (iOS < 26)
//
// Vidro REAL nos controlos e no hero: navegação flutuante, +, painel do
// Dream Preview sobre a foto, toast, chips, botões de ação. Cartões de
// conteúdo levam só borda specular + superfície em gradiente (glassCard):
// glassEffect em listas a rolar custava performance e apagava a hierarquia
// preto/branco/azul. Deployment iOS 17: tudo o que é iOS 26 vive atrás
// de #available, e nenhum API novo foi introduzido nesta passagem.

/// Borda especular: luz branca no topo-esquerda a cair para azul em baixo.
/// É o que faz o vidro ler-se como vidro sobre preto, nos dois iOS.
struct SpecularEdge<S: InsettableShape>: ViewModifier {
    var shape: S
    var strength: Double = 1
    func body(content: Content) -> some View {
        content.overlay {
            ZStack {
                shape.stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.55 * strength),
                                 Color.white.opacity(0.12 * strength),
                                 Ink.blueLight.opacity(0.30 * strength),
                                 Color.white.opacity(0.05 * strength)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
                // Reflexo interior no topo, como a aresta de um vidro grosso.
                shape.inset(by: 1).stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.20 * strength), .clear],
                        startPoint: .top, endPoint: .center),
                    lineWidth: 1)
            }
            .allowsHitTesting(false)
        }
    }
}

struct LiquidGlass<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color? = nil
    var interactive: Bool = true
    var elevated: Bool = false
    var glow: Bool = true   // sombra azul; desligar em tint vermelho/preto

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // Vidro nativo refrata o brilho azul do fundo / a foto do hero.
            // Borda especular leve por cima: sobre preto, o edge nativo
            // sozinho lia-se pouco. Sombra azul só quando há tint azul.
            content
                .glassEffect(
                    (tint.map { Glass.regular.tint($0) } ?? Glass.regular)
                        .interactive(interactive),
                    in: shape)
                .modifier(SpecularEdge(shape: shape, strength: 0.55))
                .shadow(color: (tint == nil || !glow) ? .black.opacity(0.35)
                                           : Ink.blue.opacity(elevated ? 0.45 : 0.28),
                        radius: elevated ? 18 : 10, y: elevated ? 8 : 4)
        } else {
            // Fallback iOS < 26: material translúcido + tint a 55% (antes
            // era cor sólida, sem vidro nenhum) + sheen diagonal + specular.
            content
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        if let tint { shape.fill(tint.opacity(0.55)) }
                        shape.fill(LinearGradient(
                            colors: [Color.white.opacity(0.16), .clear,
                                     Ink.blue.opacity(0.06)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
                .modifier(SpecularEdge(shape: shape))
                .shadow(color: (tint == nil || !glow) ? .black.opacity(elevated ? 0.5 : 0.3)
                                           : Ink.blue.opacity(elevated ? 0.45 : 0.28),
                        radius: elevated ? 18 : 10, y: elevated ? 8 : 4)
        }
    }
}

/// Cartão de conteúdo com leitura de vidro, sem glassEffect: superfície em
/// gradiente (claro em cima, azul subtil em baixo), borda specular, sombra
/// macia. Barato a rolar — nenhum blur por cartão. `focused` acende a
/// borda azul (campos do formulário).
struct GlassCard: ViewModifier {
    var radius: CGFloat = 20
    var focused: Bool = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background {
                ZStack {
                    shape.fill(LinearGradient(
                        colors: [Color.white.opacity(focused ? 0.12 : 0.085),
                                 Color.white.opacity(0.035),
                                 Ink.blue.opacity(0.045)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .modifier(SpecularEdge(shape: shape, strength: focused ? 0.4 : 0.8))
            .overlay {
                if focused {
                    shape.stroke(Ink.blue, lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: focused ? Ink.blue.opacity(0.35) : .black.opacity(0.35),
                    radius: focused ? 14 : 12, y: 6)
            .animation(.easeInOut(duration: 0.2), value: focused)
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(in shape: S, tint: Color? = nil,
                                         interactive: Bool = true,
                                         elevated: Bool = false,
                                         glow: Bool = true) -> some View {
        modifier(LiquidGlass(shape: shape, tint: tint,
                             interactive: interactive, elevated: elevated,
                             glow: glow))
    }
    /// Cartão/secção/campo com borda glass specular (ver GlassCard).
    func glassCard(radius: CGFloat = 20, focused: Bool = false) -> some View {
        modifier(GlassCard(radius: radius, focused: focused))
    }
    /// Cápsula de vidro — chips e botões-pílula.
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = true,
                            glow: Bool = true) -> some View {
        liquidGlass(in: Capsule(), tint: tint, interactive: interactive, glow: glow)
    }
}

/// Agrupa vidros vizinhos para fundirem/morfarem juntos (iOS 26);
/// em iOS < 26 é só o conteúdo, sem custo visual.
struct LiquidGlassGroup<Content: View>: View {
    var spacing: CGFloat
    var content: Content
    init(spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// Chip de evidência do preço: só aparece com preço verificado + evidência.
/// Ex.: "✓ verificado · JSON-LD · regra guardada" / "✓ verificado · IA :free".
struct PriceEvidenceChip: View {
    var source: String?
    var hasRule: Bool = false
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(Ink.blueLight)
                .shadow(color: Ink.blue.opacity(0.7), radius: 5)
            Text("verificado · \(priceSourceLabel(source))\(hasRule ? " · regra guardada" : "")")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Ink.text)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .liquidGlassCapsule(tint: Ink.blue.opacity(0.38), interactive: false)
        .accessibilityElement()
        .accessibilityLabel("Preço verificado, fonte \(priceSourceLabel(source))\(hasRule ? ", regra guardada para atualizar" : "")")
    }
}

struct ToastView: View {
    var text: String
    var body: some View {
        HStack(spacing: 9) {
            Circle().fill(Ink.blueLight).frame(width: 8, height: 8)
                .shadow(color: Ink.blue.opacity(0.9), radius: 6)
            Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
        }
        .padding(.horizontal, 19).padding(.vertical, 12)
        .liquidGlass(in: Capsule(), tint: Ink.blue.opacity(0.20),
                     interactive: false, elevated: true)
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

extension Color {
    init?(hex: String) {
        var t = hex.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#") { t.removeFirst() }
        guard t.count == 6, let v = UInt64(t, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xff) / 255,
                  green: Double((v >> 8) & 0xff) / 255,
                  blue: Double(v & 0xff) / 255)
    }
}
