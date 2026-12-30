import SwiftUI

// [ Sonha ] 4.1 — simples e sério, com vida.
// Base aprovada da 4.0 (lista nativa + tab bar Liquid Glass da Apple) +
// fundo de blobs reativo, vidro nos elementos certos e estilo da pessoa:
// Liquid Glass nativo ou Frosty Glass (só blur), highlight e tema à escolha.
enum GlassStyle: String, CaseIterable, Identifiable {
    case liquid, frosty
    var id: String { rawValue }
    var label: String { self == .liquid ? "Liquid Glass" : "Frosty Glass" }
}
enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self { case .system: return "Sistema"; case .light: return "Claro"; case .dark: return "Escuro" }
    }
    var scheme: ColorScheme? {
        switch self { case .system: return nil; case .light: return .light; case .dark: return .dark }
    }
}
enum Ink {
    // Cores adaptativas: seguem o tema (sistema/claro/escuro) sem ifs nas telas.
    static let bg = Color(UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    static let surface = Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.07)
                                       : UIColor.black.withAlphaComponent(0.05) })
    static let text = Color(UIColor { $0.userInterfaceStyle == .dark ? .white : .black })
    static let dim = Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.62)
                                       : UIColor.black.withAlphaComponent(0.58) })
    static let faint = Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.40)
                                       : UIColor.black.withAlphaComponent(0.38) })
    static let hair = Color(UIColor {
        $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.14)
                                       : UIColor.black.withAlphaComponent(0.12) })
    /// Highlight: escolha da pessoa ganha; senão OTA; senão azul #2979FF.
    static var blue: Color {
        if let hex = UserDefaults.standard.string(forKey: "sonha-user-accent-hex"),
           let c = Color(hex: hex) { return c }
        if let hex = UserDefaults.standard.string(forKey: "sonha-accent-hex"),
           let c = Color(hex: hex) { return c }
        return Color(red: 0.16, green: 0.47, blue: 1.0)
    }
}

/// Superfície de vidro no estilo escolhido em Ajustes.
/// Liquid = glassEffect nativo iOS 26 (refrata, reage ao toque);
/// Frosty = só blur (material) — bonito também, sem refração.
/// Em iOS < 26 o Liquid cai para material (o sistema não tem o efeito).
struct GlassSurface: ViewModifier {
    @AppStorage("sonha-glass-style") private var styleRaw = GlassStyle.liquid.rawValue
    var radius: CGFloat = 18
    var tinted: Bool = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if styleRaw == GlassStyle.liquid.rawValue {
            if #available(iOS 26.0, *) {
                if tinted {
                    content.glassEffect(.regular.tint(Ink.blue.opacity(0.55)).interactive(), in: shape)
                } else {
                    content.glassEffect(.regular.interactive(), in: shape)
                }
            } else {
                content.background(.ultraThinMaterial, in: shape)
                    .overlay { shape.stroke(Ink.hair, lineWidth: 1) }
            }
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay { shape.stroke(Ink.hair, lineWidth: 1) }
        }
    }
}
extension View {
    func glassSurface(radius: CGFloat = 18, tinted: Bool = false) -> some View {
        modifier(GlassSurface(radius: radius, tinted: tinted))
    }
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Número que conta até ao valor — feedback quando guardas dinheiro.
struct CountUp: View, Animatable {
    var value: Double
    var format: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(format(value)) }
}

/// Fundo vivo: blobs de gradiente desfocados a derivar devagar.
/// Reativo: crescem/acendem com o progresso total e seguem o highlight.
/// É isto que o Liquid Glass refrata — sem fundo vivo, vidro não se vê.
struct SonhaBackground: View {
    @EnvironmentObject var store: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("sonha-user-accent-hex") private var userAccent = ""
    @AppStorage("sonha-accent-hex") private var otaAccent = ""
    private var energy: Double {
        guard store.totalTarget > 0 else { return 0.25 }
        return 0.25 + 0.75 * min(1, store.totalSaved / store.totalTarget)
    }
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            TimelineView(.animation(minimumInterval: reduceMotion ? 3600 : 1.0 / 20.0)) { ctx in
                let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Ink.bg
                    blob(color: Ink.blue, size: w * (0.85 + 0.25 * energy),
                         x: w * (0.18 + 0.10 * sin(t / 9)),
                         y: h * (0.16 + 0.06 * cos(t / 11)))
                    blob(color: Color(red: 0.55, green: 0.30, blue: 1.0), size: w * 0.75,
                         x: w * (0.88 + 0.08 * cos(t / 13)),
                         y: h * (0.42 + 0.08 * sin(t / 10)))
                    blob(color: Color(red: 0.10, green: 0.85, blue: 0.95), size: w * (0.65 + 0.2 * energy),
                         x: w * (0.30 + 0.12 * cos(t / 15)),
                         y: h * (0.86 + 0.05 * sin(t / 12)))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    private func blob(color: Color, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(scheme == .dark ? 0.34 * energy + 0.10 : 0.26),
                                         color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .blur(radius: 42)
            .position(x: x, y: y)
    }
}

/// Progresso simples: trilho cinzento, preenchimento azul, anima ao mudar.
struct DreamProgress: View {
    var progress: Double
    var height: CGFloat = 4
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.hair)
                Capsule().fill(Ink.blue)
                    .frame(width: max(0, geo.size.width * CGFloat(min(1, max(0, progress)))))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.65, dampingFraction: 0.9), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Progresso \(Int(progress * 100)) por cento")
    }
}

/// Foto do sonho ou inicial simples sobre cinzento.
struct DreamImage: View {
    var dream: Dream
    var body: some View {
        Group {
            if let data = dream.imageData, let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else if !dream.imageURL.isEmpty, let url = URL(string: dream.imageURL) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() }
                    else { placeholder }
                }
            } else { placeholder }
        }
    }
    private var placeholder: some View {
        ZStack {
            Ink.surface
            Text(String(dream.name.prefix(1)).uppercased())
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Ink.dim)
        }
    }
}

/// Linha de evidência do preço — texto simples, sem chip de vidro.
struct PriceEvidenceChip: View {
    var source: String?
    var hasRule: Bool = false
    var body: some View {
        Label("Preço verificado · \(priceSourceLabel(source))\(hasRule ? " · atualiza sozinho" : "")",
              systemImage: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Ink.blue)
            .accessibilityLabel("Preço verificado, fonte \(priceSourceLabel(source))")
    }
}

/// Aviso curto depois de uma ação. Sólido, legível, desaparece sozinho.
struct ToastView: View {
    var text: String
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Ink.blue).frame(width: 7, height: 7)
            Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                .lineLimit(2)
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .glassSurface(radius: 999)
        .padding(.horizontal, 20)
        .padding(.bottom, 92)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Toque responde na hora: encolhe um pouco, com spring curto.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: configuration.isPressed)
    }
}

/// Botão principal: azul sólido, texto branco. Um por ecrã.
struct PrimaryButton: View {
    var title: String
    var enabled: Bool = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(enabled ? Ink.blue : Ink.surface,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

extension View {
    /// Largura de leitura: centra em ecrãs largos.
    func readableWidth() -> some View {
        frame(maxWidth: 560).frame(maxWidth: .infinity)
    }
    /// Lista nativa sobre preto, sem fundo cinzento do sistema.
    func plainList() -> some View {
        scrollContentBackground(.hidden)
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

extension Color {
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X",
                      Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
