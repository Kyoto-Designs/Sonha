import SwiftUI
import Charts

enum AppTab: CaseIterable { case dreams, rhythm, settings, add }

/// Navegação 100% nativa da Apple: TabView do sistema.
/// No iOS 26 a tab bar é Liquid Glass flutuante de verdade (a da Apple)
/// e o "+" usa o papel .search: botão circular de vidro separado à direita.
/// Tocar no "+" abre a criação sem trocar de aba. Esta barra ficou aprovada
/// e não muda — o resto da UI é que foi refeito simples (4.0).
struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab: AppTab = .dreams
    @State private var creating = false
    @AppStorage("sonha-theme") private var themeRaw = ThemeMode.system.rawValue
    @AppStorage("sonha-glass-style") private var glassRaw = GlassStyle.liquid.rawValue
    @AppStorage("sonha-user-accent-hex") private var userAccent = ""
    @AppStorage("sonha-tutorial-done") private var tutorialDone = false

    private var selection: Binding<AppTab> {
        Binding(get: { tab },
                set: { if $0 == .add { creating = true } else { tab = $0 } })
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: selection) {
                    Tab("Sonhos", systemImage: "bookmark", value: AppTab.dreams) {
                        screen { DreamsView() }
                    }
                    Tab("Ritmo", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.rhythm) {
                        screen { RhythmView() }
                    }
                    Tab("Ajustes", systemImage: "slider.horizontal.3", value: AppTab.settings) {
                        screen { SettingsView() }
                    }
                    Tab("Novo sonho", systemImage: "plus", value: AppTab.add, role: .search) {
                        Ink.bg.ignoresSafeArea()
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            } else if #available(iOS 18.0, *) {
                TabView(selection: selection) {
                    Tab("Sonhos", systemImage: "bookmark", value: AppTab.dreams) {
                        screen { DreamsView() }
                    }
                    Tab("Ritmo", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.rhythm) {
                        screen { RhythmView() }
                    }
                    Tab("Ajustes", systemImage: "slider.horizontal.3", value: AppTab.settings) {
                        screen { SettingsView() }
                    }
                    Tab("Novo sonho", systemImage: "plus", value: AppTab.add) {
                        Ink.bg.ignoresSafeArea()
                    }
                }
            } else {
                TabView(selection: selection) {
                    screen { DreamsView() }
                        .tabItem { Label("Sonhos", systemImage: "bookmark") }
                        .tag(AppTab.dreams)
                    screen { RhythmView() }
                        .tabItem { Label("Ritmo", systemImage: "chart.line.uptrend.xyaxis") }
                        .tag(AppTab.rhythm)
                    screen { SettingsView() }
                        .tabItem { Label("Ajustes", systemImage: "slider.horizontal.3") }
                        .tag(AppTab.settings)
                    Ink.bg.ignoresSafeArea()
                        .tabItem { Label("Novo sonho", systemImage: "plus") }
                        .tag(AppTab.add)
                }
            }
        }
        .tint(Ink.blue)
        .overlay(alignment: .bottom) {
            if let toast = store.toast { ToastView(text: toast) }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: store.toast)
        .preferredColorScheme(ThemeMode(rawValue: themeRaw)?.scheme)
        .overlay {
            if !tutorialDone {
                TutorialView { withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { tutorialDone = true } }
                    .transition(.opacity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .sensoryFeedback(.selection, trigger: tab)
        .sheet(isPresented: $creating) { CreateDreamView().environmentObject(store) }
        .task { await store.refreshConfig(); await store.refreshPrices() }
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack { SonhaBackground(); content() }
    }
}

extension Store {
    /// Atualiza preços dos links ao abrir / puxar para atualizar.
    /// Só mexe com evidência verificada — nunca inventa (ver Core).
    func refreshPrices() async {
        for dream in activeDreams where !dream.link.isEmpty && !dream.done {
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
                updateDream(d)
                if price < old { priceDropped(d, from: old, to: price) }
            } else if d != dream {
                updateDream(d)
            }
        }
    }
}

// MARK: - Sonhos (lista simples, gestos óbvios)

struct DreamsView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var saveTick = 0

    private var dreams: [Dream] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return store.activeDreams }
        return store.activeDreams.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !store.activeDreams.isEmpty {
                    Section {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Total guardado").font(.system(size: 14)).foregroundStyle(Ink.dim)
                                CountUp(value: store.totalSaved) { Fmt.eur($0) }
                                    .font(.system(size: 30, weight: .bold)).foregroundStyle(Ink.text)
                                    .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                               value: store.totalSaved)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Objetivo").font(.system(size: 14)).foregroundStyle(Ink.dim)
                                Text(Fmt.eur(store.totalTarget))
                                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        .glassSurface(radius: 20)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityElement()
                        .accessibilityLabel("Total guardado \(Fmt.eur(store.totalSaved)) de \(Fmt.eur(store.totalTarget))")
                    }
                }

                Section {
                    ForEach(dreams) { dream in
                        NavigationLink(value: dream.id) {
                            DreamRow(dream: dream)
                        }
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                store.contribute(10, to: dream.id)
                                saveTick += 1
                            } label: { Label("+10 €", systemImage: "plus.circle.fill") }
                            .tint(Ink.blue)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { store.deleteDream(dream.id) } label: {
                                Label("Apagar", systemImage: "trash")
                            }
                            Button {
                                var d = dream; d.archived = true; store.updateDream(d)
                                store.show("Arquivado — \(dream.name)")
                            } label: { Label("Arquivar", systemImage: "archivebox") }
                            .tint(Color(white: 0.35))
                        }
                        .contextMenu {
                            ForEach([5.0, 10, 20, 50], id: \.self) { v in
                                Button("Guardar \(Int(v)) €", systemImage: "plus.circle") {
                                    store.contribute(v, to: dream.id); saveTick += 1
                                }
                            }
                            Divider()
                            Button("Arquivar", systemImage: "archivebox") {
                                var d = dream; d.archived = true; store.updateDream(d)
                            }
                            Button("Apagar", systemImage: "trash", role: .destructive) {
                                store.deleteDream(dream.id)
                            }
                        }
                    }
                    .onMove { from, to in
                        var list = store.activeDreams
                        list.move(fromOffsets: from, toOffset: to)
                        for (idx, d) in list.enumerated() {
                            if let k = store.state.dreams.firstIndex(where: { $0.id == d.id }) {
                                store.state.dreams[k].priority = idx
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .plainList()
            .navigationTitle("Sonhos")
            .navigationDestination(for: UUID.self) { id in
                DreamDetailView(dreamID: id)
            }
            .searchable(text: $query, prompt: "Procurar sonho")
            .toolbar {
                if store.activeDreams.count > 1 { EditButton() }
            }
            .refreshable { await store.refreshPrices() }
            .overlay {
                if store.activeDreams.isEmpty {
                    ContentUnavailableView {
                        Label("Sem sonhos ainda", systemImage: "bookmark")
                    } description: {
                        Text("Toca no + em baixo e guarda o primeiro sonho.")
                    }
                } else if dreams.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .sensoryFeedback(.success, trigger: saveTick)
        }
    }
}

struct DreamRow: View {
    var dream: Dream
    var body: some View {
        HStack(spacing: 14) {
            DreamImage(dream: dream)
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(dream.name)
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if dream.done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.blue)
                    } else {
                        CountUp(value: dream.progress * 100) { "\(Int($0.rounded()))%" }
                            .font(.mono(16, .bold)).foregroundStyle(Ink.blue)
                            .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                       value: dream.progress)
                    }
                }
                Text("\(Fmt.eur(dream.saved)) de \(Fmt.eur(dream.target))")
                    .font(.system(size: 14)).foregroundStyle(Ink.dim)
                DreamProgress(progress: dream.progress)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassSurface(radius: 18)
        .accessibilityElement()
        .accessibilityLabel("\(dream.name), \(Int(dream.progress * 100)) por cento, \(Fmt.eur(dream.saved)) de \(Fmt.eur(dream.target))")
    }
}

// MARK: - Detalhe do sonho

struct DreamDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var dreamID: UUID
    @State private var amount: Double = 10
    @State private var editing = false
    @State private var saveTick = 0
    @State private var confirmDelete = false

    private var dream: Dream? { store.dream(dreamID) }

    var body: some View {
        Group {
            if let d = dream {
                List {
                    Section {
                        DreamImage(dream: d)
                            .frame(height: 240)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(d.name).font(.system(size: 24, weight: .bold))
                                    .foregroundStyle(Ink.text)
                                Spacer()
                                CountUp(value: d.progress * 100) { "\(Int($0.rounded()))%" }
                                    .font(.mono(22, .bold)).foregroundStyle(Ink.blue)
                                    .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                               value: d.progress)
                            }
                            DreamProgress(progress: d.progress, height: 6)
                            Text("\(Fmt.eur(d.saved)) guardados de \(Fmt.eur(d.target))")
                                .font(.system(size: 15)).foregroundStyle(Ink.dim)
                        }
                        .padding(.vertical, 4)
                        row("Falta", d.done ? "Nada — conquistado" : Fmt.eur(d.remaining))
                        row("Previsão", forecastText(d))
                        row("Ritmo", rhythmText(d))
                        row("Categoria", d.category.rawValue)
                    }

                    if !d.done {
                        Section("Guardar") {
                            HStack(spacing: 10) {
                                ForEach([5.0, 10, 20, 50], id: \.self) { v in
                                    Button { save(v, d) } label: {
                                        Text("+\(Int(v)) €")
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(Ink.text)
                                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                                            .glassSurface(radius: 12)
                                    }
                                    .buttonStyle(PressScaleStyle())
                                    .accessibilityLabel("Guardar \(Int(v)) euros agora")
                                }
                            }
                            .listRowSeparator(.hidden)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Outro valor").font(.system(size: 15)).foregroundStyle(Ink.text)
                                    Spacer()
                                    Text(Fmt.eur(amount))
                                        .font(.mono(17, .bold)).foregroundStyle(Ink.blue)
                                        .contentTransition(.numericText())
                                        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: amount)
                                }
                                Slider(value: $amount, in: 1...max(10, ceil(d.remaining)), step: 1)
                                    .tint(Ink.blue)
                                    .accessibilityLabel("Valor a guardar")
                                Text(previewText(d))
                                    .font(.system(size: 13)).foregroundStyle(Ink.dim)
                                    .contentTransition(.opacity)
                                PrimaryButton(title: "Guardar \(Fmt.eur(amount))") { save(amount, d) }
                            }
                            .padding(.vertical, 4)
                            .listRowSeparator(.hidden)
                        }
                    }

                    Section("Contribuições") {
                        let items = store.state.txs.filter { $0.dreamID == d.id && $0.kind == .save }
                        if items.isEmpty {
                            Text("Ainda nada guardado.").font(.system(size: 15)).foregroundStyle(Ink.dim)
                        } else {
                            ForEach(items.prefix(20)) { tx in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tx.title).font(.system(size: 15)).foregroundStyle(Ink.text)
                                        Text(Fmt.date(tx.date)).font(.system(size: 13)).foregroundStyle(Ink.faint)
                                    }
                                    Spacer()
                                    Text("+\(Fmt.eur(tx.amount))")
                                        .font(.mono(15, .semibold)).foregroundStyle(Ink.blue)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { store.deleteTx(tx.id) } label: {
                                        Label("Apagar", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    Section("Preço") {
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
                                Text(evidence).font(.mono(11)).foregroundStyle(Ink.faint).lineLimit(2)
                            }
                        }
                        Text(priceNote(d)).font(.system(size: 14)).foregroundStyle(Ink.dim)
                    }

                    Section {
                        Button {
                            var x = d; x.archived.toggle(); store.updateDream(x)
                            store.show(x.archived ? "Arquivado — \(d.name)" : "Restaurado — \(d.name)")
                            if x.archived { dismiss() }
                        } label: {
                            Label(d.archived ? "Restaurar sonho" : "Arquivar sonho",
                                  systemImage: d.archived ? "tray.and.arrow.up" : "archivebox")
                        }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Apagar sonho", systemImage: "trash")
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .plainList()
                .navigationTitle(d.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Editar") { editing = true }
                }
                .sheet(isPresented: $editing) {
                    EditDreamView(dream: d).environmentObject(store)
                }
                .confirmationDialog("Apagar \(d.name)?", isPresented: $confirmDelete,
                                    titleVisibility: .visible) {
                    Button("Apagar", role: .destructive) {
                        store.deleteDream(d.id); dismiss()
                    }
                    Button("Cancelar", role: .cancel) {}
                } message: {
                    Text("O sonho e o seu histórico desaparecem.")
                }
                .sensoryFeedback(.success, trigger: saveTick)
                .onAppear {
                    amount = min(10, max(1, ceil(d.remaining)))
                }
            } else {
                ContentUnavailableView("Sonho não encontrado", systemImage: "bookmark.slash")
            }
        }
    }

    private func save(_ v: Double, _ d: Dream) {
        store.contribute(v, to: d.id)
        saveTick += 1
        if let now = store.dream(d.id), !now.done {
            amount = min(amount, max(1, ceil(now.remaining)))
        }
    }

    private func previewText(_ d: Dream) -> String {
        let after = min(1, (d.saved + amount) / max(d.target, 1))
        if after >= 1 { return "Com isto, o sonho fica conquistado." }
        return "Fica a \(Int((after * 100).rounded()))% · faltam \(Fmt.eur(max(0, d.remaining - amount)))"
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 15)).foregroundStyle(Ink.dim)
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement()
        .accessibilityLabel("\(label): \(value)")
    }

    private func priceNote(_ d: Dream) -> String {
        if d.link.isEmpty { return "Preço manual: \(Fmt.eur(d.price)). Podes corrigir em Editar." }
        if d.hasPriceEvidence {
            return "Preço verificado do link: \(Fmt.eur(d.price)). Só atualiza se voltar a verificar com evidência. Corrigível em Editar."
        }
        return "Preço manual: \(Fmt.eur(d.price)). O link ainda não mostrou evidência verificada, por isso nada é inventado nem atualizado sozinho."
    }

    private func forecastText(_ d: Dream) -> String {
        if d.done { return "Agora" }
        guard let date = store.forecast(d) else { return "Sem ritmo ainda" }
        return Fmt.date(date)
    }
    private func rhythmText(_ d: Dream) -> String {
        let rate = store.weeklyRate(for: d.id)
        if rate > 0 { return "\(Fmt.eur(rate))/semana" }
        if d.weeklyGoal > 0 { return "Meta \(Fmt.eur(d.weeklyGoal))/semana" }
        return "—"
    }
}

// MARK: - Ritmo

struct RhythmView: View {
    @EnvironmentObject var store: Store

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
        let active = all.filter { $0.1 > 0 }.count
        return active <= 2 ? Array(all.suffix(4)) : all
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Guardado", Fmt.eur(store.totalSaved))
                    row("Objetivo total", Fmt.eur(store.totalTarget))
                    row("Sonhos ativos", "\(store.activeDreams.count)")
                    if store.totalTarget > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            DreamProgress(progress: store.totalSaved / store.totalTarget, height: 6)
                            Text("\(Int(store.totalSaved / store.totalTarget * 100))% do total")
                                .font(.system(size: 13)).foregroundStyle(Ink.dim)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("Guardado por semana") {
                    if lastWeeks.allSatisfy({ $0.1 == 0 }) {
                        Text("Ainda sem guardados. A primeira barra nasce no primeiro euro.")
                            .font(.system(size: 15)).foregroundStyle(Ink.dim)
                    } else {
                        Chart(Array(lastWeeks.enumerated()), id: \.offset) { idx, item in
                            BarMark(x: .value("Semana", item.0), y: .value("€", item.1),
                                    width: .ratio(0.55))
                                .foregroundStyle(idx == lastWeeks.count - 1
                                                 ? Ink.blue : Ink.blue.opacity(0.35))
                                .cornerRadius(4)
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
                                AxisValueLabel().foregroundStyle(Ink.faint).font(.mono(10))
                            }
                        }
                        .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
                        .animation(.spring(response: 0.8, dampingFraction: 0.9),
                                   value: lastWeeks.map { $0.1 })
                        .padding(.vertical, 6)
                    }
                }
                Section("Cada sonho") {
                    if store.activeDreams.isEmpty {
                        Text("Sem sonhos ainda.").font(.system(size: 15)).foregroundStyle(Ink.dim)
                    } else {
                        ForEach(store.activeDreams) { d in
                            NavigationLink(value: d.id) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(d.name).font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(Ink.text).lineLimit(1)
                                        Spacer()
                                        Text("\(Int(d.progress * 100))%")
                                            .font(.mono(15, .bold)).foregroundStyle(Ink.blue)
                                    }
                                    DreamProgress(progress: d.progress)
                                    Text(forecastLine(d)).font(.system(size: 13)).foregroundStyle(Ink.dim)
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .plainList()
            .navigationTitle("Ritmo")
            .navigationDestination(for: UUID.self) { id in
                DreamDetailView(dreamID: id)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.system(size: 15)).foregroundStyle(Ink.dim)
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
        }
    }

    private func forecastLine(_ d: Dream) -> String {
        if d.done { return "Conquistado" }
        if let date = store.forecast(d) {
            return "Ao teu ritmo: \(Fmt.date(date)) · faltam \(Fmt.eur(d.remaining))"
        }
        return "Faltam \(Fmt.eur(d.remaining))"
    }
}

// MARK: - Mini tutorial (bolhas de vidro, só na primeira vez)

struct TutorialView: View {
    var finish: () -> Void
    @State private var step = 0
    @State private var swipeDemo = false
    private struct Bubble { var icon: String; var title: String; var text: String }
    private let bubbles = [
        Bubble(icon: "hand.draw", title: "Desliza para guardar",
               text: "Desliza um sonho para a direita: guardas 10 € na hora. Mantém premido para 5, 10, 20 ou 50 €."),
        Bubble(icon: "plus.circle", title: "Novo sonho no +",
               text: "Toca no + e cola o link do produto: nome, foto e preço verificado entram sozinhos. Sem evidência, nada é inventado."),
        Bubble(icon: "arrow.down.circle", title: "Puxa para atualizar",
               text: "Puxa a lista para baixo e os preços dos links atualizam — só se voltarem a verificar."),
        Bubble(icon: "paintpalette", title: "O estilo é teu",
               text: "Em Ajustes escolhes Liquid Glass ou Frosty Glass, a cor de destaque e tema claro, escuro ou do sistema."),
    ]
    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture { advance() }
            VStack {
                Spacer()
                VStack(alignment: .leading, spacing: 14) {
                    // mini demo: linha a deslizar sozinha no passo 1
                    if step == 0 {
                        HStack(spacing: 10) {
                            Image(systemName: "bookmark.fill").foregroundStyle(Ink.blue)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("O teu sonho").font(.system(size: 15, weight: .semibold))
                                DreamProgress(progress: 0.37)
                            }
                            Text("+10 €").font(.mono(14, .bold)).foregroundStyle(Ink.blue)
                                .opacity(swipeDemo ? 1 : 0.25)
                        }
                        .padding(12)
                        .glassSurface(radius: 16)
                        .offset(x: swipeDemo ? 26 : 0)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                                   value: swipeDemo)
                        .onAppear { swipeDemo = true }
                    }
                    HStack(spacing: 10) {
                        Image(systemName: bubbles[step].icon)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Ink.blue)
                            .frame(width: 44, height: 44)
                            .glassSurface(radius: 999, tinted: true)
                        Text(bubbles[step].title)
                            .font(.system(size: 20, weight: .bold))
                    }
                    Text(bubbles[step].text)
                        .font(.system(size: 16)).foregroundStyle(Ink.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        HStack(spacing: 6) {
                            ForEach(bubbles.indices, id: \.self) { i in
                                Capsule()
                                    .fill(i == step ? Ink.blue : Ink.hair)
                                    .frame(width: i == step ? 22 : 7, height: 7)
                                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: step)
                            }
                        }
                        Spacer()
                        if step < bubbles.count - 1 {
                            Button("Saltar") { finish() }
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Ink.dim)
                                .padding(.trailing, 14)
                        }
                        Button(step == bubbles.count - 1 ? "Começar" : "Seguinte") { advance() }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20).padding(.vertical, 11)
                            .glassSurface(radius: 999, tinted: true)
                            .buttonStyle(PressScaleStyle())
                    }
                }
                .padding(22)
                .glassSurface(radius: 28)
                .padding(.horizontal, 18)
                .padding(.bottom, 104)
                .id(step)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity)
                        .combined(with: .scale(scale: 0.94, anchor: .bottom)),
                    removal: .opacity))
            }
        }
        .sensoryFeedback(.selection, trigger: step)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tutorial, passo \(step + 1) de \(bubbles.count): \(bubbles[step].title)")
    }
    private func advance() {
        if step < bubbles.count - 1 {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) { step += 1 }
        } else { finish() }
    }
}
