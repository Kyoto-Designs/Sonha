import SwiftUI

// [ Sonha ] 4.0 — simples e sério.
// Preto, branco e azul. Sem vidro decorativo, sem gradientes, sem espetáculo:
// a única Liquid Glass é a tab bar nativa da Apple. O resto é lista nativa,
// texto claro e feedback imediato (toque, swipe, haptic, número a contar).
enum Ink {
    static let bg = Color.black
    static let surface = Color.white.opacity(0.07)
    static let text = Color.white
    static let dim = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.40)
    static let hair = Color.white.opacity(0.14)
    /// Azul de destaque — pode mudar por OTA (/config ui.accentHex).
    static var blue: Color {
        if let hex = UserDefaults.standard.string(forKey: "sonha-accent-hex"),
           let c = Color(hex: hex) { return c }
        return Color(red: 0.16, green: 0.47, blue: 1.0) // #2979FF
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

/// Fundo: preto puro. Só um brilho azul mínimo em baixo para a tab bar
/// de vidro da Apple ter o que refratar.
struct SonhaBackground: View {
    var body: some View {
        ZStack {
            Ink.bg
            RadialGradient(colors: [Ink.blue.opacity(0.10), .clear],
                           center: UnitPoint(x: 0.5, y: 1.08),
                           startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            Color.white.opacity(0.08)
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
        .background(Color(white: 0.14), in: Capsule())
        .overlay { Capsule().stroke(Ink.hair, lineWidth: 1) }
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
                .background(enabled ? Ink.blue : Color.white.opacity(0.14),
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
