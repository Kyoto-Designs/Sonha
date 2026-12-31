import SwiftUI

// [ Sonha ] 4.1.1 — simples e sério, com vida.
// Base aprovada da 4.0 (lista nativa + tab bar Liquid Glass da Apple) +
// vidro nos elementos certos e estilo da pessoa (sem blobs, a pedido):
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
        switch self { case .system: return L("Sistema"); case .light: return L("Claro"); case .dark: return L("Escuro") }
    }
    var scheme: ColorScheme? {
        switch self { case .system: return nil; case .light: return .light; case .dark: return .dark }
    }
}
enum Ink {
    // Cores adaptativas: seguem o tema (sistema/claro/escuro) sem ifs nas telas.
    // Nunca preto/branco puros (uidesign.tips): base com tinta fria,
    // para o vidro e a cor terem onde viver sem virar desenho animado.
    static let bg = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.02, green: 0.03, blue: 0.07, alpha: 1)
        : UIColor(red: 0.96, green: 0.97, blue: 1.0, alpha: 1) })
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
    /// Companheira do accent (5.3): roda o matiz do destaque escolhido
    /// em vez de violeta fixo — verde ganha companheira verde-azulada,
    /// rosa ganha violeta, etc. Gradiente sempre da mesma família.
    static var blue2: Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(blue).getHue(&h, saturation: &s, brightness: &b, alpha: &a),
              s > 0.05 else { return Color(red: 0.55, green: 0.36, blue: 1.0) }
        return Color(UIColor(hue: (h + 0.07).truncatingRemainder(dividingBy: 1),
                             saturation: min(1, s * 1.05),
                             brightness: min(1, b * 1.02), alpha: 1))
    }
    static var gradient: LinearGradient {
        LinearGradient(colors: [blue, blue2], startPoint: .leading, endPoint: .trailing)
    }
    static var surfaceTint: Color { blue.opacity(0.10) }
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

/// Ratio responsivo global (5.2.1): tudo dimensiona a partir da
/// largura real, base 390pt (iPhone 14). Em ecrãs estreitos encolhe
/// até 0.82; nunca cresce acima de 1 — texto grande não salta fora.
enum Ratio {
    static let base: CGFloat = 390
    static func scale(for width: CGFloat) -> CGFloat {
        min(1, max(0.82, width / base))
    }
    static func size(_ value: CGFloat, width: CGFloat) -> CGFloat {
        (value * scale(for: width)).rounded()
    }
}

extension View {
    /// Uma linha que encolhe em vez de empurrar o layout para fora.
    func fitLine(_ minScale: CGFloat = 0.7) -> some View {
        lineLimit(1).minimumScaleFactor(minScale)
    }
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Número que conta até ao valor, dígitos tabulares: a largura não
/// salta enquanto conta — cofre, moeda a moeda.
struct CountUp: View, Animatable {
    var value: Double
    var format: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(format(value)).monospacedDigit() }
}

/// Linha rótulo/valor partilhada (antes duplicada em dois ecrãs).
struct InfoRow: View {
    var label: String
    var value: String
    var body: some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: 15)).foregroundStyle(Ink.dim)
                .fitLine(0.8).layoutPriority(1)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                .monospacedDigit().multilineTextAlignment(.trailing)
                .fitLine(0.65)
        }
        .accessibilityElement()
        .accessibilityLabel("\(label): \(value)")
    }
}

/// Fundo simples: preto/branco puro conforme o tema (blobs removidos na 4.1.1).
/// Fundo vivo sem blobs animados: luz ambiente estática do accent
/// (topo) + companheira (baixo), para o Liquid Glass refratar cor.
/// Sério e profissional, mas nunca morto.
struct SonhaBackground: View {
    var body: some View {
        ZStack {
            Ink.bg
            RadialGradient(colors: [Ink.blue.opacity(0.28), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Ink.blue2.opacity(0.20), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Progresso-cofre: trilho fino com marcas gravadas a cada 10% e
/// marcos mais altos a 25/50/75/100 — lê-se moeda a moeda, sem blobs.
/// Vidro é só para controlos; isto é metal gravado, sério.
struct DreamProgress: View {
    var progress: Double
    var height: CGFloat = 4
    var showMilestones: Bool = false
    var onDark: Bool = false
    private var clamped: Double { min(1, max(0, progress)) }
    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(onDark ? Color.white.opacity(0.18) : Ink.hair)
                    Capsule().fill(Ink.gradient)
                        .frame(width: max(0, geo.size.width * CGFloat(clamped)))
                        .shadow(color: Ink.blue.opacity(0.55), radius: 6, y: 1)
                    // marcas a cada 10%
                    ForEach(1..<10, id: \.self) { i in
                        Rectangle()
                            .fill(clamped >= Double(i) / 10
                                  ? (onDark ? Color.black.opacity(0.55) : Ink.bg.opacity(0.55))
                                  : (onDark ? Color.white.opacity(0.4) : Ink.faint))
                            .frame(width: 1, height: [25, 50, 75].contains(i * 10) ? height + 5 : height + 2)
                            .offset(x: geo.size.width * CGFloat(i) / 10 - 0.5,
                                    y: [25, 50, 75].contains(i * 10) ? -2.5 : -1)
                    }
                }
            }
            .frame(height: height)
            if showMilestones {
                HStack(spacing: 4) {
                    milestone(25); Spacer(minLength: 4); milestone(50)
                    Spacer(minLength: 4); milestone(75)
                    Spacer(minLength: 4); milestone(100)
                }
            }
        }
        .animation(.spring(response: 0.65, dampingFraction: 0.9), value: progress)
        .accessibilityElement()
        .accessibilityLabel(Lf("Progresso %d por cento", Int(clamped * 100)))
    }
    private func milestone(_ pct: Int) -> some View {
        let reached = clamped * 100 >= Double(pct)
        return HStack(spacing: 3) {
            Image(systemName: reached ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 10, weight: .semibold))
            Text("\(pct)%").font(.mono(11, reached ? .bold : .regular))
        }
        .fitLine(0.75)
        .foregroundStyle(reached ? Ink.blue
                                  : (onDark ? Color.white.opacity(0.45) : Ink.faint))
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: reached)
    }
}

/// Foto do sonho ou inicial simples sobre cinzento.
struct DreamImage: View {
    var dream: Dream
    var body: some View {
        // 5.2.1: a foto vive num overlay sobre Color.clear — quem dita
        // o tamanho é a moldura do pai, nunca os pixels da imagem.
        // Antes, scaledToFill sem largura fixa empurrava a tela toda
        // para fora (screenshot do Pan: título/valores cortados).
        Color.clear
            .overlay {
                if let data = dream.imageData, let ui = UIImage(data: data) {
                    Image(uiImage: ui).resizable().scaledToFill()
                } else if !dream.imageURL.isEmpty, let url = URL(string: dream.imageURL) {
                    AsyncImage(url: url) { phase in
                        if let img = phase.image { img.resizable().scaledToFill() }
                        else { placeholder }
                    }
                } else { placeholder }
            }
            .clipped()
            .accessibilityHidden(true)
    }
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [dream.category.tint.opacity(0.9),
                                    dream.category.tint.opacity(0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: dream.category.symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}

/// Preço vindo da página da loja — linguagem simples, sem termos
/// técnicos (nada de fonte, regra ou confirmação à vista).
struct PriceEvidenceChip: View {
    var source: String? = nil
    var hasRule: Bool = false
    var body: some View {
        Label(L("Preço da página da loja"), systemImage: "checkmark.circle.fill")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Ink.blue)
            .fitLine(0.75)
    }
}

/// Aviso curto depois de uma ação, com Desfazer quando há volta atrás.
/// Vidro aqui é controlo — é onde ele pertence.
struct ToastView: View {
    var text: String
    var undo: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(Ink.blue).frame(width: 7, height: 7)
            Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                .lineLimit(2).minimumScaleFactor(0.8).monospacedDigit()
                .layoutPriority(1)
            if let undo {
                Button(L("Desfazer")) { undo() }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Ink.blue)
                    .fitLine(0.8)
                    .buttonStyle(PressScaleStyle())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .frame(maxWidth: 520)
        .glassSurface(radius: 999)
        .padding(.horizontal, 20)
        .padding(.bottom, 92)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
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
                .fitLine(0.75)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 15)
                .background {
                    if enabled {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Ink.gradient)
                            .shadow(color: Ink.blue.opacity(0.45), radius: 14, y: 6)
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Ink.surface)
                    }
                }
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

/// Cor própria de cada categoria (5.3): chip e foto-placeholder ganham
/// identidade sem virar arco-íris — tons sérios, um por categoria.
extension DreamCategory {
    var tint: Color {
        switch self {
        case .tecnologia: return Color(red: 0.16, green: 0.47, blue: 1.0)
        case .viagem: return Color(red: 0.0, green: 0.72, blue: 0.85)
        case .casa: return Color(red: 0.95, green: 0.55, blue: 0.1)
        case .musica: return Color(red: 0.55, green: 0.36, blue: 1.0)
        case .moda: return Color(red: 1.0, green: 0.25, blue: 0.51)
        case .experiencia: return Color(red: 0.0, green: 0.72, blue: 0.45)
        case .outro: return Color(red: 0.45, green: 0.52, blue: 0.68)
        }
    }
}
