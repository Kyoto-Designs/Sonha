import SwiftUI
import Charts

enum AppTab: CaseIterable { case dreams, rhythm, settings, add }

/// Navegação 100% nativa da Apple: TabView do sistema.
/// No iOS 26 a tab bar é Liquid Glass flutuante de verdade (a da Apple,
/// não uma imitação custom) e o "+" usa o papel .search, que o sistema
/// desenha como botão circular de vidro separado à direita — igual ao
/// esboço. Tocar no "+" não troca de tela: abre a criação e fica onde está.
/// iOS 18–25: mesma TabView nativa (sem o papel separado).
/// iOS 17: TabView clássica com tabItem. Zero barra custom em qualquer iOS.
struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab: AppTab = .dreams
    @State private var creating = false
    @State private var selected: Dream? = nil

    /// Seleção que intercepta o "+": abre a folha, nunca muda de aba.
    private var selection: Binding<AppTab> {
        Binding(get: { tab },
                set: { if $0 == .add { creating = true } else { tab = $0 } })
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: selection) {
                    Tab("Sonhos", systemImage: "bookmark", value: AppTab.dreams) {
                        screen { DreamsView { selected = $0 } }
                    }
                    Tab("Ritmo", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.rhythm) {
                        screen { RhythmView { selected = $0 } }
                    }
                    Tab("Ajustes", systemImage: "slider.horizontal.3", value: AppTab.settings) {
                        screen { SettingsView() }
                    }
                    // Papel .search = botão circular de vidro separado (iOS 26).
                    Tab("Novo sonho", systemImage: "plus", value: AppTab.add, role: .search) {
                        Color.black.ignoresSafeArea()
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            } else if #available(iOS 18.0, *) {
                TabView(selection: selection) {
                    Tab("Sonhos", systemImage: "bookmark", value: AppTab.dreams) {
                        screen { DreamsView { selected = $0 } }
                    }
                    Tab("Ritmo", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.rhythm) {
                        screen { RhythmView { selected = $0 } }
                    }
                    Tab("Ajustes", systemImage: "slider.horizontal.3", value: AppTab.settings) {
                        screen { SettingsView() }
                    }
                    Tab("Novo sonho", systemImage: "plus", value: AppTab.add) {
                        Color.black.ignoresSafeArea()
                    }
                }
            } else {
                TabView(selection: selection) {
                    screen { DreamsView { selected = $0 } }
                        .tabItem { Label("Sonhos", systemImage: "bookmark") }
                        .tag(AppTab.dreams)
                    screen { RhythmView { selected = $0 } }
                        .tabItem { Label("Ritmo", systemImage: "chart.line.uptrend.xyaxis") }
                        .tag(AppTab.rhythm)
                    screen { SettingsView() }
                        .tabItem { Label("Ajustes", systemImage: "slider.horizontal.3") }
                        .tag(AppTab.settings)
                    Color.black.ignoresSafeArea()
                        .tabItem { Label("Novo sonho", systemImage: "plus") }
                        .tag(AppTab.add)
                }
            }
        }
        .tint(Ink.blue)
        .overlay(alignment: .bottom) {
            if let toast = store.toast { ToastView(text: toast) }
        }
        .preferredColorScheme(.dark)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .sensoryFeedback(.selection, trigger: tab)
        .sheet(isPresented: $creating) { CreateDreamView().environmentObject(store) }
        .fullScreenCover(item: $selected) { dream in
            DreamPreviewView(dreamID: dream.id).environmentObject(store)
        }
        .task { await store.refreshConfig(); await refreshPrices() }
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack { SonhaBackground(); content() }
    }

    private func refreshPrices() async {
        for dream in store.activeDreams where !dream.link.isEmpty && !dream.done {
            // Regra guardada → /price/watch; sem regra → /price estrito.
            // Sem evidência verificada, o preço guardado NÃO mexe.
            guard let product = try? await PriceService.refresh(
                    urlString: dream.link,
                    rulePattern: dream.priceRulePattern,
                    ruleFlags: dream.priceRuleFlags),
                  product.hasVerifiedPrice, let price = product.price else { continue }
            var d = dream
            let old = d.price
            d.priceSource = product.source
            d.priceEvidence = product.evidence
            if let pattern = product.rulePattern {
                d.priceRulePattern = pattern
                d.priceRuleFlags = product.ruleFlags
            }
            if d.imageURL.isEmpty, !product.imageURL.isEmpty, d.imageData == nil {
                d.imageURL = product.imageURL
            }
            if abs(price - old) > 0.004 {
                d.price = price
                d.priceHistory.append(PricePoint(date: Date(), price: price))
                store.updateDream(d)
                if price < old { store.priceDropped(d, from: old, to: price) }
            } else if d != dream {
                store.updateDream(d) // evidência/regra novas, mesmo preço
            }
        }
    }
}

struct DreamsView: View {
    @EnvironmentObject var store: Store
    var open: (Dream) -> Void
    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("my").font(.hand(46)).foregroundStyle(Ink.text)
                    Text("[").font(.system(size: 38, weight: .light)).foregroundStyle(Ink.blue)
                    Text("dreams").font(.hand(46)).foregroundStyle(Ink.text)
                    Text("]").font(.system(size: 38, weight: .light)).foregroundStyle(Ink.blue)
                }
                .accessibilityElement()
                .accessibilityLabel("Os meus sonhos")

                Rectangle().fill(Ink.text.opacity(0.85)).frame(height: 2)
                    .padding(.top, 2).padding(.bottom, 16)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Total").font(.system(size: 21)).foregroundStyle(Ink.text)
                    DottedLeader()
                    CountUp(value: store.totalSaved) { Fmt.eur($0) }
                        .font(.mono(21, .semibold)).foregroundStyle(Ink.text)
                        .animation(.spring(response: 0.8, dampingFraction: 0.9), value: store.totalSaved)
                }
                .accessibilityElement()
                .accessibilityLabel("Total guardado \(Fmt.eur(store.totalSaved))")

                if store.activeDreams.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 16) {
                        ForEach(Array(store.activeDreams.enumerated()), id: \.element.id) { idx, dream in
                            DreamCard(dream: dream) { open(dream) }
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 22)
                                .animation(.spring(response: 0.65, dampingFraction: 0.86)
                                    .delay(Double(min(idx, 8)) * 0.07), value: appeared)
                        }
                    }
                    .padding(.top, 22)
                    if store.activeDreams.count <= 2 && store.config.ui.showNextMilestone { nextMilestone }
                }
                Spacer(minLength: 32)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .readableWidth()
        }
        .onAppear { appeared = true }
    }

    /// Poucos sonhos: o vazio ganha intenção — o próximo marco, sem encher a tela.
    @ViewBuilder private var nextMilestone: some View {
        if let d = store.activeDreams.filter({ !$0.done })
            .max(by: { $0.progress < $1.progress }) {
            VStack(alignment: .leading, spacing: 8) {
                Text("NEXT MILESTONE").font(.mono(10, .semibold)).kerning(1.8)
                    .foregroundStyle(Ink.faint)
                Text(dreamWhisper(d))
                    .font(.system(size: 20, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Ink.text)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(d.name).font(.system(size: 15)).foregroundStyle(Ink.dim).lineLimit(1)
                    DottedLeader()
                    Text("faltam \(Fmt.eur(d.remaining))")
                        .font(.mono(14, .semibold)).foregroundStyle(Ink.blue)
                }
            }
            .padding(18)
            .glassCard(radius: 20)
            .padding(.top, 26)
            .opacity(appeared ? 1 : 0)
            .animation(.easeOut(duration: 0.6).delay(0.35), value: appeared)
            .accessibilityElement()
            .accessibilityLabel("Próximo marco: \(d.name), faltam \(Fmt.eur(d.remaining))")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Text("[  ]").font(.system(size: 46, weight: .ultraLight)).foregroundStyle(Ink.blue)
                .frame(width: 118, height: 118)
                .liquidGlass(in: Circle(), tint: Ink.blue.opacity(0.14),
                             interactive: false, elevated: true)
            Text(store.config.messages.emptyDreams)
                .font(.system(size: 22, weight: .semibold)).foregroundStyle(Ink.text)
            Text("Toca no + e guarda o primeiro sonho —\ncom foto, preço real e um plano.")
                .font(.system(size: 15)).foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }
}

struct DreamCard: View {
    @EnvironmentObject var store: Store
    var dream: Dream
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                DreamImage(dream: dream)
                    .frame(width: 134, height: 128)
                    .clipped()
                    .overlay(alignment: .trailing) {
                        LinearGradient(colors: [.clear, Color.black.opacity(0.30)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: 34)
                    }
                VStack(alignment: .leading, spacing: 5) {
                    Text(dream.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Ink.text)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    CountUp(value: dream.progress * 100) { "\(Int($0.rounded()))%" }
                        .font(.mono(19, .bold)).foregroundStyle(Ink.blue)
                        .animation(.spring(response: 0.8, dampingFraction: 0.9), value: dream.progress)
                    if store.config.ui.showWhisper {
                        Text(dreamWhisper(dream))
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.dim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Fmt.eur(dream.saved)).font(.mono(16, .semibold)).foregroundStyle(Ink.text)
                        Text("/ \(Fmt.eur(dream.target))").font(.mono(14)).foregroundStyle(Ink.dim)
                    }
                    DreamProgress(progress: dream.progress)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 128)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .glassCard(radius: 22)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement()
        .accessibilityLabel("\(dream.name), \(Int(dream.progress * 100)) por cento, \(Fmt.eur(dream.saved)) de \(Fmt.eur(dream.target)). \(dreamWhisper(dream))")
        .accessibilityHint("Abre a antevisão do sonho")
    }
}

struct DreamPreviewView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var dreamID: UUID
    @State private var custom = ""
    @State private var editing = false
    @State private var celebrate = false
    @State private var savedTick = 0

    private var dream: Dream? { store.dream(dreamID) }

    var body: some View {
        ZStack {
            SonhaBackground()
            if let d = dream {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // Hero: foto a sangrar + painel de vidro REAL por cima
                        // (refrata a foto no iOS 26, material no fallback).
                        // Whisper, nome, % e progresso vivem dentro do vidro.
                        ZStack(alignment: .bottom) {
                            DreamImage(dream: d)
                                .frame(height: 440)
                                .frame(maxWidth: .infinity)
                                .clipped()
                            LinearGradient(colors: [.clear, .black.opacity(0.45), .black],
                                           startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Text(dreamWhisper(d))
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Ink.blueLight)
                                    Spacer()
                                    Image(systemName: d.category.symbol)
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(d.category.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(Ink.dim)
                                Text(d.name)
                                    .font(.system(size: 34, weight: .bold)).foregroundStyle(Ink.text)
                                    .lineLimit(3)
                                HStack(alignment: .firstTextBaseline) {
                                    CountUp(value: d.progress * 100) { "\(Int($0.rounded()))%" }
                                        .font(.mono(30, .bold)).foregroundStyle(Ink.blueLight)
                                        .shadow(color: Ink.blue.opacity(0.6), radius: 8)
                                        .animation(.spring(response: 0.8, dampingFraction: 0.9), value: d.progress)
                                    Spacer()
                                    Text("\(Fmt.eur(d.saved)) / \(Fmt.eur(d.target))")
                                        .font(.mono(15, .semibold)).foregroundStyle(Ink.text)
                                }
                                DreamProgress(progress: d.progress, height: 5)
                            }
                            .padding(18)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous),
                                         tint: Color.black.opacity(0.22),
                                         interactive: false, elevated: true, glow: false)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                        VStack(alignment: .leading, spacing: 20) {

                            HStack(spacing: 12) {
                                stat("Falta", Fmt.eur(d.remaining))
                                stat("Previsão", forecastText(d))
                                stat("Ritmo", rhythmText(d))
                            }

                            if !d.done {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Guardar").font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Ink.text)
                                    LiquidGlassGroup(spacing: 10) {
                                    HStack(spacing: 10) {
                                        ForEach([5.0, 10, 20, 50], id: \.self) { v in
                                            Button { save(v, d) } label: {
                                                Text("+\(Int(v))€").font(.mono(16, .bold))
                                                    .foregroundStyle(Ink.text)
                                                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                                                    .liquidGlassCapsule(tint: Ink.blue.opacity(0.20))
                                            }
                                            .buttonStyle(PressScaleStyle())
                                            .accessibilityLabel("Guardar \(Int(v)) euros")
                                        }
                                    }
                                    }
                                    HStack(spacing: 10) {
                                        TextField("Outro valor €", text: $custom)
                                            .keyboardType(.decimalPad)
                                            .font(.mono(16)).foregroundStyle(Ink.text)
                                            .padding(.horizontal, 16).padding(.vertical, 13)
                                            .glassCard(radius: 26)
                                        Button {
                                            if let v = Double(custom.replacingOccurrences(of: ",", with: ".")) {
                                                save(v, d); custom = ""
                                            }
                                        } label: {
                                            Text("Guardar").font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(Ink.text)
                                                .padding(.horizontal, 22).padding(.vertical, 13)
                                                .liquidGlassCapsule(tint: Ink.blue)
                                        }
                                        .buttonStyle(PressScaleStyle())
                                    }
                                }
                            } else {
                                Text("Conquistado. É teu. 🖤")
                                    .font(.system(size: 19, weight: .bold)).foregroundStyle(Ink.blue)
                            }

                            historySection(d)
                            priceSection(d)
                            actionsSection(d)
                            Spacer(minLength: 40)
                        }
                        .padding(22)
                    }
                }
                .ignoresSafeArea(edges: .top)
                if celebrate { Celebration().ignoresSafeArea() }
            }
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 16, weight: .bold)).foregroundStyle(Ink.text)
                            .frame(width: 42, height: 42)
                            .liquidGlass(in: Circle())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityLabel("Fechar")
                    Spacer()
                    Button { editing = true } label: {
                        Text("Editar").font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .liquidGlassCapsule()
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.horizontal, 18).padding(.top, 10)
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: savedTick)
        .sheet(isPresented: $editing) {
            if let d = dream { EditDreamView(dream: d).environmentObject(store) }
        }
    }

    private func save(_ v: Double, _ d: Dream) {
        let wasDone = d.done
        store.contribute(v, to: d.id)
        savedTick += 1
        if !wasDone, store.dream(d.id)?.done == true {
            celebrate = true
            Task { try? await Task.sleep(nanoseconds: 2_400_000_000); celebrate = false }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.mono(10, .semibold)).kerning(1.6).foregroundStyle(Ink.faint)
            Text(value).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(radius: 16)
    }

    private func priceNote(_ d: Dream) -> String {
        if d.link.isEmpty {
            return "Preço manual: \(Fmt.eur(d.price)). Podes corrigir em Editar."
        }
        if d.hasPriceEvidence {
            return "Preço verificado do link: \(Fmt.eur(d.price)) — só atualiza ao abrir a app se voltar a verificar com evidência. Corrigível em Editar."
        }
        return "Preço manual: \(Fmt.eur(d.price)) — o link ainda não mostrou evidência verificada, por isso nada é inventado nem atualizado sozinho. Corrigível em Editar."
    }

    private func forecastText(_ d: Dream) -> String {
        if d.done { return "Agora" }
        guard let date = store.forecast(d) else { return "Define um ritmo" }
        return Fmt.date(date)
    }
    private func rhythmText(_ d: Dream) -> String {
        let rate = store.weeklyRate(for: d.id)
        if rate > 0 { return "\(Fmt.eur(rate))/sem" }
        if d.weeklyGoal > 0 { return "Meta \(Fmt.eur(d.weeklyGoal))/sem" }
        return "—"
    }

    @ViewBuilder private func historySection(_ d: Dream) -> some View {
        let items = store.state.txs.filter { $0.dreamID == d.id && $0.kind == .save }
        VStack(alignment: .leading, spacing: 10) {
            Text("Contribuições").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
            if items.isEmpty {
                Text("Ainda nada guardado. O primeiro euro muda tudo.")
                    .font(.system(size: 14)).foregroundStyle(Ink.dim)
            } else {
                ForEach(items.prefix(12)) { tx in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tx.title).font(.system(size: 15)).foregroundStyle(Ink.text)
                            Text(Fmt.date(tx.date)).font(.mono(12)).foregroundStyle(Ink.faint)
                        }
                        Spacer()
                        Text("+\(Fmt.eur(tx.amount))").font(.mono(15, .semibold)).foregroundStyle(Ink.blue)
                        Button { store.deleteTx(tx.id) } label: {
                            Image(systemName: "trash").font(.system(size: 13)).foregroundStyle(Ink.faint)
                        }
                        .accessibilityLabel("Apagar contribuição")
                    }
                    .padding(.vertical, 4)
                    Divider().overlay(Ink.hairSoft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 20)
    }

    @ViewBuilder private func priceSection(_ d: Dream) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Preço").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
            if d.priceHistory.count > 1 {
                Chart(d.priceHistory) { point in
                    LineMark(x: .value("Data", point.date), y: .value("Preço", point.price))
                        .foregroundStyle(Ink.blue)
                    PointMark(x: .value("Data", point.date), y: .value("Preço", point.price))
                        .foregroundStyle(Ink.text)
                }
                .frame(height: 110)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
                .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
            }
            if d.hasPriceEvidence {
                PriceEvidenceChip(source: d.priceSource, hasRule: d.hasPriceRule)
                if let evidence = d.priceEvidence {
                    Text(evidence).font(.mono(11)).foregroundStyle(Ink.faint)
                        .lineLimit(2)
                }
            }
            Text(priceNote(d))
                .font(.system(size: 14)).foregroundStyle(Ink.dim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(radius: 20)
    }

    @ViewBuilder private func actionsSection(_ d: Dream) -> some View {
        LiquidGlassGroup(spacing: 10) {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                actionButton("arrow.up", "Prioridade") { store.movePriority(d.id, up: true) }
                actionButton("arrow.down", "Descer") { store.movePriority(d.id, up: false) }
                actionButton(d.archived ? "tray.and.arrow.up" : "archivebox",
                             d.archived ? "Restaurar" : "Arquivar") {
                    var x = d; x.archived.toggle(); store.updateDream(x)
                    if x.archived { dismiss() }
                }
            }
            Button(role: .destructive) {
                store.deleteDream(d.id); dismiss()
            } label: {
                Text("Apagar sonho").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .liquidGlassCapsule(tint: Color.red.opacity(0.22), glow: false)
            }
        }
        }
    }

    private func actionButton(_ icon: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(label).font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .liquidGlassCapsule()
        }
        .buttonStyle(PressScaleStyle())
    }
}

struct RhythmView: View {
    @EnvironmentObject var store: Store
    var open: (Dream) -> Void

    private var lastWeeks: [(String, Double)] {
        let cal = Calendar.current
        let all: [(String, Double)] = (0..<8).reversed().map { back in
            let start = cal.date(byAdding: .day, value: -7 * (back + 1), to: Date())!
            let end = cal.date(byAdding: .day, value: -7 * back, to: Date())!
            let sum = store.state.txs
                .filter { $0.kind == .save && $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.amount }
            let f = DateFormatter(); f.locale = Locale(identifier: "pt_PT"); f.dateFormat = "d MMM"
            return (f.string(from: end), sum)
        }
        // Adaptativo: pouca história mostra 4 semanas, não 8 barras vazias.
        let active = all.filter { $0.1 > 0 }.count
        return active <= 2 ? Array(all.suffix(4)) : all
    }

    private var momentumLine: String {
        let weeks = lastWeeks
        let recent = weeks.suffix(2).reduce(0) { $0 + $1.1 }
        let before = weeks.dropLast(2).suffix(2).reduce(0) { $0 + $1.1 }
        if recent == 0 && before == 0 { return "Every dream starts with the first euro." }
        if recent > before { return "You're building momentum." }
        if recent > 0 { return "Steady. It's adding up." }
        return "One small save restarts the rhythm."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("your").font(.hand(42)).foregroundStyle(Ink.text)
                        Text("[").font(.system(size: 34, weight: .light)).foregroundStyle(Ink.blue)
                        Text("rhythm").font(.hand(42)).foregroundStyle(Ink.text)
                        Text("]").font(.system(size: 34, weight: .light)).foregroundStyle(Ink.blue)
                    }
                    Text(momentumLine)
                        .font(.system(size: 16, weight: .medium, design: .serif).italic())
                        .foregroundStyle(Ink.dim)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.4), value: momentumLine)
                }
                .accessibilityElement()
                .accessibilityLabel("O teu ritmo. \(momentumLine)")
                HStack(spacing: 12) {
                    summary("Guardado", Fmt.eur(store.totalSaved))
                    summary("Objetivo", Fmt.eur(store.totalTarget))
                    summary("Sonhos", "\(store.activeDreams.count)")
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Guardado por semana").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    if lastWeeks.allSatisfy({ $0.1 == 0 }) {
                        Text("Ainda sem guardados — a primeira barra nasce no primeiro euro.")
                            .font(.system(size: 14)).foregroundStyle(Ink.dim)
                            .padding(.vertical, 26)
                    } else {
                        Chart(Array(lastWeeks.enumerated()), id: \.offset) { idx, item in
                            BarMark(x: .value("Semana", item.0), y: .value("€", item.1),
                                    width: .ratio(0.55))
                                .foregroundStyle(idx == lastWeeks.count - 1
                                                 ? AnyShapeStyle(LinearGradient(
                                                     colors: [Ink.blue, Ink.blue.opacity(0.55)],
                                                     startPoint: .top, endPoint: .bottom))
                                                 : AnyShapeStyle(Ink.blue.opacity(0.38)))
                                .cornerRadius(5)
                                .annotation(position: .top, spacing: 4) {
                                    if idx == lastWeeks.count - 1 && item.1 > 0 {
                                        Text(Fmt.eur(item.1)).font(.mono(11, .bold))
                                            .foregroundStyle(Ink.text)
                                    }
                                }
                        }
                        .frame(height: 170)
                        .chartXAxis {
                            AxisMarks(values: lastWeeks.enumerated()
                                .filter { lastWeeks.count <= 4 || $0.offset % 2 == 1 }
                                .map { $0.element.0 }) { _ in
                                AxisValueLabel().foregroundStyle(Ink.faint)
                                    .font(.mono(10))
                            }
                        }
                        .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
                        .animation(.spring(response: 0.8, dampingFraction: 0.9), value: lastWeeks.map { $0.1 })
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glassCard(radius: 20)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Cada sonho").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                    ForEach(store.activeDreams) { d in
                        Button { open(d) } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(d.name).font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Ink.text).lineLimit(1)
                                    Spacer()
                                    Text("\(Int(d.progress * 100))%").font(.mono(15, .bold))
                                        .foregroundStyle(Ink.blue)
                                }
                                DreamProgress(progress: d.progress)
                                Text(forecastLine(d)).font(.system(size: 13)).foregroundStyle(Ink.dim)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .glassCard(radius: 16)
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                    if store.activeDreams.isEmpty {
                        Text("Sem sonhos ainda — o ritmo começa no primeiro.")
                            .font(.system(size: 14)).foregroundStyle(Ink.dim)
                    }
                }
                Spacer(minLength: 32)
            }
            .padding(.horizontal, 22).padding(.top, 18)
            .readableWidth()
        }
    }

    private func forecastLine(_ d: Dream) -> String {
        if d.done { return "Conquistado 🖤" }
        if let date = store.forecast(d) { return "Ao teu ritmo: \(Fmt.date(date)) · faltam \(Fmt.eur(d.remaining))" }
        return "Faltam \(Fmt.eur(d.remaining)) — guarda algo para ver a previsão"
    }

    private func summary(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.mono(10, .semibold)).kerning(1.6).foregroundStyle(Ink.faint)
            Text(value).font(.mono(17, .bold)).foregroundStyle(Ink.text)
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(radius: 16)
    }
}
