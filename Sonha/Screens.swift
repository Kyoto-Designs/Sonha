import SwiftUI
import Charts

enum AppTab: CaseIterable { case dreams, rhythm, settings, add }

/// Âncoras dos elementos reais que o tutorial aponta.
struct CoachAnchorKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>],
                       nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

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
    @AppStorage("sonha-intro-done") private var introDone = false

    private var selection: Binding<AppTab> {
        Binding(get: { tab },
                set: { if $0 == .add { creating = true } else { tab = $0 } })
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: selection) {
                    Tab(value: AppTab.dreams) {
                        screen { DreamsView() }
                    } label: {
                        Label(L("Sonhos"), systemImage: "bookmark")
                    }
                    Tab(value: AppTab.rhythm) {
                        screen { RhythmView() }
                    } label: {
                        Label(L("Ritmo"), systemImage: "chart.line.uptrend.xyaxis")
                    }
                    Tab(value: AppTab.settings) {
                        screen { SettingsView() }
                    } label: {
                        Label(L("Ajustes"), systemImage: "slider.horizontal.3")
                    }
                    Tab(value: AppTab.add, role: .search) {
                        Ink.bg.ignoresSafeArea()
                    } label: {
                        Label(L("Novo sonho"), systemImage: "plus")
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            } else if #available(iOS 18.0, *) {
                TabView(selection: selection) {
                    Tab(value: AppTab.dreams) {
                        screen { DreamsView() }
                    } label: {
                        Label(L("Sonhos"), systemImage: "bookmark")
                    }
                    Tab(value: AppTab.rhythm) {
                        screen { RhythmView() }
                    } label: {
                        Label(L("Ritmo"), systemImage: "chart.line.uptrend.xyaxis")
                    }
                    Tab(value: AppTab.settings) {
                        screen { SettingsView() }
                    } label: {
                        Label(L("Ajustes"), systemImage: "slider.horizontal.3")
                    }
                    Tab(value: AppTab.add) {
                        Ink.bg.ignoresSafeArea()
                    } label: {
                        Label(L("Novo sonho"), systemImage: "plus")
                    }
                }
            } else {
                TabView(selection: selection) {
                    screen { DreamsView() }
                        .tabItem { Label(L("Sonhos"), systemImage: "bookmark") }
                        .tag(AppTab.dreams)
                    screen { RhythmView() }
                        .tabItem { Label(L("Ritmo"), systemImage: "chart.line.uptrend.xyaxis") }
                        .tag(AppTab.rhythm)
                    screen { SettingsView() }
                        .tabItem { Label(L("Ajustes"), systemImage: "slider.horizontal.3") }
                        .tag(AppTab.settings)
                    Ink.bg.ignoresSafeArea()
                        .tabItem { Label(L("Novo sonho"), systemImage: "plus") }
                        .tag(AppTab.add)
                }
            }
        }
        .tint(Ink.blue)
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(text: toast,
                          undo: store.toastUndo == nil ? nil : { store.performUndo() })
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: store.toast)
        .preferredColorScheme(ThemeMode(rawValue: themeRaw)?.scheme)
        .overlay {
            if !introDone && !tutorialDone {
                IntroView { withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { introDone = true } }
                    .transition(.opacity)
            } else if !tutorialDone {
                Color.clear
                    .overlayPreferenceValue(CoachAnchorKey.self) { anchors in
                        TutorialView(anchors: anchors) {
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
                                tutorialDone = true
                            }
                        }
                    }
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

    // Body partido em subviews (dreamsList / totalSection / toolbar /
    // emptyState) + structs próprias (DreamsTotalHeader /
    // DreamsListSection): tudo inline num só List, o type-checker
    // estourava o tempo a inferir a expressão inteira (timeout na
    // antiga linha 217, no ForEach). Cada pedaço infere sozinho.
    var body: some View {
        NavigationStack {
            dreamsList
        }
    }

    private var dreamsList: some View {
        List {
            totalSection
            DreamsListSection(dreams: dreams,
                              moveDisabled: !query.isEmpty,
                              saveTick: $saveTick,
                              onMove: moveDreams)
        }
        .listStyle(.plain)
        .plainList()
        .navigationTitle(L("Sonhos"))
        .navigationDestination(for: UUID.self) { id in
            DreamDetailView(dreamID: id)
        }
        .searchable(text: $query, prompt: L("Procurar sonho"))
        .toolbar { toolbarContent }
        .refreshable { await store.refreshPrices() }
        .overlay { emptyState }
        .sensoryFeedback(.success, trigger: saveTick)
    }

    @ViewBuilder private var totalSection: some View {
        if !store.activeDreams.isEmpty {
            Section {
                DreamsTotalHeader(totalSaved: store.totalSaved,
                                  totalTarget: store.totalTarget)
            }
        }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        if store.activeDreams.count > 1 { ToolbarItem(placement: .primaryAction) { EditButton() } }
    }

    @ViewBuilder private var emptyState: some View {
        if store.activeDreams.isEmpty {
            ContentUnavailableView {
                Label(L("Sem sonhos ainda"), systemImage: "bookmark")
            } description: {
                Text(L("Toca no + em baixo e guarda o primeiro sonho."))
            }
        } else if dreams.isEmpty {
            ContentUnavailableView.search(text: query)
        }
    }

    /// Reordena por arrasto: a nova ordem vira a prioridade de cada
    /// sonho. Fora do body para o onMove ser só uma referência.
    private func moveDreams(from source: IndexSet, to destination: Int) {
        var list = store.activeDreams
        list.move(fromOffsets: source, toOffset: destination)
        for (idx, d) in list.enumerated() {
            if let k = store.state.dreams.firstIndex(where: { $0.id == d.id }) {
                store.state.dreams[k].priority = idx
            }
        }
    }
}

/// Cabeçalho de totais da lista de sonhos, struct própria com valores
/// explícitos (sem EnvironmentObject) para inferir isolado do List.
struct DreamsTotalHeader: View {
    let totalSaved: Double
    let totalTarget: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Total guardado")).font(.system(size: 14)).foregroundStyle(Ink.dim)
                    CountUp(value: totalSaved) { Fmt.eur($0) }
                        .font(.system(size: 32, weight: .bold)).foregroundStyle(Ink.text)
                        .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                   value: totalSaved)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("Objetivo")).font(.system(size: 14)).foregroundStyle(Ink.dim)
                    Text(Fmt.eur(totalTarget))
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                        .monospacedDigit()
                    if totalTarget > 0 {
                        Text("\(Int(totalSaved / totalTarget * 100))%")
                            .font(.mono(14, .bold)).foregroundStyle(Ink.blue)
                    }
                }
            }
            if totalTarget > 0 {
                DreamProgress(progress: totalSaved / totalTarget, height: 7)
            }
        }
        .padding(18)
        .glassSurface(radius: 24, tinted: true)
        .padding(.vertical, 6)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .anchorPreference(key: CoachAnchorKey.self, value: .bounds) {
            ["total": $0]
        }
        .accessibilityElement()
        .accessibilityLabel(Lf("Total guardado %@ de %@", Fmt.eur(totalSaved), Fmt.eur(totalTarget)))
    }
}

/// Secção das linhas de sonhos (ForEach + arrastar para reordenar),
/// struct própria: era este ForEach inline que disparava o timeout
/// de type-check do List inteiro.
struct DreamsListSection: View {
    let dreams: [Dream]
    let moveDisabled: Bool
    @Binding var saveTick: Int
    let onMove: (IndexSet, Int) -> Void

    var body: some View {
        Section {
            let rows = ForEach(dreams) { dream in
                DreamListRow(dream: dream,
                             isFirst: dream.id == dreams.first?.id,
                             saveTick: $saveTick)
            }
            rows.onMove(perform: onMove).moveDisabled(moveDisabled)
        }
    }
}

/// Linha da lista de sonhos (link + swipes + menu), fora do body de
/// DreamsView: inline, o type-checker estourava o tempo a inferir o
/// ForEach inteiro de uma vez (timeout na antiga linha 247).
struct DreamListRow: View {
    @EnvironmentObject var store: Store
    let dream: Dream
    let isFirst: Bool
    @Binding var saveTick: Int

    var body: some View {
        NavigationLink(value: dream.id) {
            DreamRow(dream: dream)
                .anchorPreference(key: CoachAnchorKey.self, value: .bounds) {
                    anchor -> [String: Anchor<CGRect>] in
                    isFirst ? ["row": anchor] : [:]
                }
        }
        .listRowBackground(Color.clear)
        .swipeActions(edge: .leading, allowsFullSwipe: true) { leadingActions }
        .swipeActions(edge: .trailing) { trailingActions }
        .contextMenu { menuActions }
    }

    @ViewBuilder private var leadingActions: some View {
        Button { save(10) } label: {
            Label("+\(Fmt.eur(10))", systemImage: "plus.circle.fill")
        }
        .tint(Ink.blue)
    }

    @ViewBuilder private var trailingActions: some View {
        Button(role: .destructive) { delete() } label: {
            Label(L("Apagar"), systemImage: "trash")
        }
        Button { archive(showUndo: true) } label: {
            Label(L("Arquivar"), systemImage: "archivebox")
        }
        .tint(Color(white: 0.35))
    }

    @ViewBuilder private var menuActions: some View {
        ForEach([5.0, 10, 20, 50], id: \.self) { amount in
            Button(Lf("Guardar %@", Fmt.eur(amount)), systemImage: "plus.circle") {
                save(amount)
            }
        }
        Divider()
        Button(L("Arquivar"), systemImage: "archivebox") { archive(showUndo: false) }
        Button(L("Apagar"), systemImage: "trash", role: .destructive) { delete() }
    }

    private func save(_ amount: Double) {
        store.contribute(amount, to: dream.id)
        saveTick += 1
    }

    private func archive(showUndo: Bool) {
        var d = dream
        d.archived = true
        store.updateDream(d)
        guard showUndo else { return }
        let original = dream
        store.show(Lf("Arquivado — %@", dream.name), undo: {
            var x = original
            x.archived = false
            store.updateDream(x)
        })
    }

    private func delete() {
        store.deleteDream(dream.id)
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
                HStack(spacing: 8) {
                    Label(L(dream.category.rawValue), systemImage: dream.category.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Ink.blue)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Ink.surfaceTint, in: Capsule())
                    Text(Lf("%@ de %@", Fmt.eur(dream.saved), Fmt.eur(dream.target)))
                        .font(.system(size: 14)).foregroundStyle(Ink.dim).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                DreamProgress(progress: dream.progress, height: 6)
            }
        }
        .padding(14)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Ink.hair, lineWidth: 1)
        }
        .padding(.vertical, 5)
        .accessibilityElement()
        .accessibilityLabel(Lf("%@, %d por cento, %@ de %@", dream.name,
                               Int(dream.progress * 100),
                               Fmt.eur(dream.saved), Fmt.eur(dream.target)))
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
    @State private var editingMovement: Tx? = nil
    @State private var shareCard: ShareCardImage? = nil

    private var dream: Dream? { store.dream(dreamID) }

    var body: some View {
        Group {
            if let d = dream {
                List {
                    Section {
                        DreamImage(dream: d)
                            .frame(height: 240)
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .bottomLeading) {
                                Label(L(d.category.rawValue), systemImage: d.category.symbol)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .glassSurface(radius: 999, tinted: true)
                                    .padding(14)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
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
                            DreamProgress(progress: d.progress, height: 6,
                                          showMilestones: true)
                            Text(Lf("%@ guardados de %@", Fmt.eur(d.saved), Fmt.eur(d.target)))
                                .font(.system(size: 15)).foregroundStyle(Ink.dim)
                                .monospacedDigit()
                        }
                        .padding(.vertical, 4)
                        InfoRow(label: L("Falta"),
                                value: d.done ? L("Nada — conquistado") : Fmt.eur(d.remaining))
                        InfoRow(label: L("Previsão"), value: forecastText(d))
                        InfoRow(label: L("Ritmo"), value: rhythmText(d))
                        InfoRow(label: L("Categoria"), value: L(d.category.rawValue))
                    }

                    if !d.done {
                        Section(L("Guardar")) {
                            // 2x2: "+€ 20,00" em 4 colunas quebrava em
                            // duas linhas (screenshots 5.0). Valor curto,
                            // uma linha só, alvo grande (uidesign.tips).
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                                GridItem(.flexible(), spacing: 10)],
                                      spacing: 10) {
                                ForEach([5.0, 10, 20, 50], id: \.self) { v in
                                    Button { save(v, d) } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 14, weight: .bold))
                                            Text(Fmt.eur(v))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.75)
                                        }
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(v == 50 ? Color.white : Ink.text)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .glassSurface(radius: 16, tinted: v == 50)
                                    }
                                    .buttonStyle(PressScaleStyle())
                                    .accessibilityLabel(Lf("Guardar %@ agora", Fmt.eur(v)))
                                }
                            }
                            .listRowSeparator(.hidden)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(L("Outro valor")).font(.system(size: 15)).foregroundStyle(Ink.text)
                                    Spacer()
                                    Text(Fmt.eur(amount))
                                        .font(.mono(17, .bold)).foregroundStyle(Ink.blue)
                                        .contentTransition(.numericText())
                                        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: amount)
                                }
                                Slider(value: $amount, in: 1...max(10, ceil(d.remaining)), step: 1)
                                    .tint(Ink.blue)
                                    .accessibilityLabel(L("Valor a guardar"))
                                // marcas gravadas do cofre sob o slider
                                HStack(spacing: 0) {
                                    ForEach(0...20, id: \.self) { i in
                                        Rectangle()
                                            .fill(i % 5 == 0 ? Ink.faint : Ink.hair)
                                            .frame(width: 1, height: i % 5 == 0 ? 9 : 5)
                                        if i < 20 { Spacer() }
                                    }
                                }
                                .accessibilityHidden(true)
                                Text(previewText(d))
                                    .font(.system(size: 13)).foregroundStyle(Ink.dim)
                                    .contentTransition(.opacity)
                                PrimaryButton(title: Lf("Guardar %@", Fmt.eur(amount))) { save(amount, d) }
                            }
                            .padding(.vertical, 4)
                            .listRowSeparator(.hidden)
                        }
                    }

                    Section(L("Movimentos")) {
                        let items = store.movements(for: d.id)
                        if items.isEmpty {
                            Text(L("Ainda nada guardado.")).font(.system(size: 15)).foregroundStyle(Ink.dim)
                        } else {
                            ForEach(items.prefix(20)) { tx in
                                MovementRow(tx: tx)
                                    .contentShape(Rectangle())
                                    .onTapGesture { editingMovement = tx }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            store.deleteMovement(tx.id)
                                        } label: { Label(L("Apagar"), systemImage: "trash") }
                                        Button { editingMovement = tx } label: {
                                            Label(L("Editar"), systemImage: "pencil")
                                        }.tint(Ink.blue)
                                    }
                            }
                            NavigationLink {
                                HistoryView()
                            } label: {
                                Label(L("Histórico completo"), systemImage: "list.bullet.rectangle")
                            }
                        }
                    }

                    Section(L("Preço")) {
                        if d.priceHistory.count > 1 {
                            Chart(d.priceHistory) { point in
                                LineMark(x: .value(L("Data"), point.date), y: .value(L("Preço"), point.price))
                                    .foregroundStyle(Ink.blue)
                                PointMark(x: .value(L("Data"), point.date), y: .value(L("Preço"), point.price))
                                    .foregroundStyle(Ink.text)
                            }
                            .frame(height: 110)
                            .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
                            .chartYAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Ink.faint) } }
                        }
                        if d.hasPriceEvidence {
                            PriceEvidenceChip()
                        }
                        Text(priceNote(d)).font(.system(size: 14)).foregroundStyle(Ink.dim)
                    }

                    Section {
                        Button {
                            var x = d; x.archived.toggle(); store.updateDream(x)
                            store.show(x.archived ? Lf("Arquivado — %@", d.name)
                                                  : Lf("Restaurado — %@", d.name),
                                       undo: {
                                           var y = d; y.archived = !x.archived
                                           store.updateDream(y)
                                       })
                            if x.archived { dismiss() }
                        } label: {
                            Label(d.archived ? L("Restaurar sonho") : L("Arquivar sonho"),
                                  systemImage: d.archived ? "tray.and.arrow.up" : "archivebox")
                        }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label(L("Apagar sonho"), systemImage: "trash")
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .plainList()
                .navigationTitle(d.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            ShareLink(item: shareText(for: d)) {
                                Label(L("Partilhar progresso"), systemImage: "square.and.arrow.up")
                            }
                            if let shareCard {
                                ShareLink(item: shareCard,
                                          preview: SharePreview("\(d.name)")) {
                                    Label(L("Partilhar cartão"), systemImage: "photo")
                                }
                            }
                            Divider()
                            Button(L("Editar")) { editing = true }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel(L("Opções"))
                    }
                }
                .task(id: "\(d.saved)-\(d.target)-\(d.name)") {
                    shareCard = renderShareCard(d)
                }
                .sheet(isPresented: $editing) {
                    EditDreamView(dream: d).environmentObject(store)
                }
                .sheet(item: $editingMovement) { tx in
                    EditMovementView(tx: tx).environmentObject(store)
                }
                .confirmationDialog(Lf("Apagar %@?", d.name), isPresented: $confirmDelete,
                                    titleVisibility: .visible) {
                    Button(L("Apagar"), role: .destructive) {
                        store.deleteDream(d.id); dismiss()
                    }
                    Button(L("Cancelar"), role: .cancel) {}
                } message: {
                    Text(L("O sonho e o seu histórico desaparecem."))
                }
                .sensoryFeedback(.success, trigger: saveTick)
                .sensoryFeedback(.selection, trigger: Int(amount))
                .onAppear {
                    amount = min(10, max(1, ceil(d.remaining)))
                }
            } else {
                ContentUnavailableView(L("Sonho não encontrado"), systemImage: "bookmark.slash")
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
        if after >= 1 { return L("Com isto, o sonho fica conquistado.") }
        return Lf("Fica a %d%% · faltam %@",
                  Int((after * 100).rounded()),
                  Fmt.eur(max(0, d.remaining - amount)))
    }

    private func priceNote(_ d: Dream) -> String {
        if d.link.isEmpty {
            return Lf("Preço escrito por ti: %@. Podes corrigir em Editar.", Fmt.eur(d.price))
        }
        if d.hasPriceEvidence {
            return Lf("Preço da página da loja: %@. Atualiza quando puxas a lista. Podes corrigir em Editar.",
                      Fmt.eur(d.price))
        }
        return Lf("Preço escrito por ti: %@. A página ainda não mostrou o preço, por isso nada muda sozinho.",
                  Fmt.eur(d.price))
    }

    private func forecastText(_ d: Dream) -> String {
        if d.done { return L("Agora") }
        guard let date = store.forecast(d) else { return L("Sem ritmo ainda") }
        return Fmt.date(date)
    }
    private func rhythmText(_ d: Dream) -> String {
        let rate = store.weeklyRate(for: d.id)
        if rate > 0 { return Lf("%@/semana", Fmt.eur(rate)) }
        if d.weeklyGoal > 0 { return Lf("Meta %@/semana", Fmt.eur(d.weeklyGoal)) }
        return "—"
    }
}

// MARK: - Ritmo

struct RhythmView: View {
    @EnvironmentObject var store: Store
    @State private var reviewing = false

    private var lastWeeks: [(String, Double)] {
        let cal = Calendar.current
        let all: [(String, Double)] = (0..<8).reversed().map { back in
            let start = cal.date(byAdding: .day, value: -7 * (back + 1), to: Date())!
            let end = cal.date(byAdding: .day, value: -7 * back, to: Date())!
            let sum = store.state.txs
                .filter { $0.kind == .save && $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.amount }
            return (Fmt.shortDate(end), sum)
        }
        let active = all.filter { $0.1 > 0 }.count
        return active <= 2 ? Array(all.suffix(4)) : all
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InfoRow(label: L("Guardado"), value: Fmt.eur(store.totalSaved))
                    InfoRow(label: L("Objetivo total"), value: Fmt.eur(store.totalTarget))
                    InfoRow(label: L("Sonhos ativos"), value: "\(store.activeDreams.count)")
                    NavigationLink {
                        HistoryView()
                    } label: {
                        Label(L("Histórico"), systemImage: "list.bullet.rectangle")
                    }
                    Button {
                        reviewing = true
                    } label: {
                        Label(L("Rever o meu ritmo"), systemImage: "sparkles")
                    }
                    if store.totalTarget > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            DreamProgress(progress: store.totalSaved / store.totalTarget, height: 6)
                            Text(Lf("%d%% do total", Int(store.totalSaved / store.totalTarget * 100)))
                                .font(.system(size: 13)).foregroundStyle(Ink.dim)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section(L("Guardado por semana")) {
                    if lastWeeks.allSatisfy({ $0.1 == 0 }) {
                        Text(L("Ainda sem guardados. A primeira barra nasce no primeiro euro."))
                            .font(.system(size: 15)).foregroundStyle(Ink.dim)
                    } else {
                        Chart(Array(lastWeeks.enumerated()), id: \.offset) { pair in
                            BarMark(x: .value(L("Semana"), pair.element.0), y: .value("€", pair.element.1),
                                    width: .ratio(0.55))
                                .foregroundStyle(pair.offset == lastWeeks.count - 1
                                                 ? AnyShapeStyle(Ink.gradient)
                                                 : AnyShapeStyle(Ink.blue.opacity(0.35)))
                                .cornerRadius(4)
                                .annotation(position: .top, spacing: 4) {
                                    if pair.offset == lastWeeks.count - 1 && pair.element.1 > 0 {
                                        Text(Fmt.eur(pair.element.1)).font(.mono(11, .bold))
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
                Section(L("Cada sonho")) {
                    if store.activeDreams.isEmpty {
                        Text(L("Sem sonhos ainda.")).font(.system(size: 15)).foregroundStyle(Ink.dim)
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
                                        .monospacedDigit()
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .plainList()
            .navigationTitle(L("Ritmo"))
            .navigationDestination(for: UUID.self) { id in
                DreamDetailView(dreamID: id)
            }
            .sheet(isPresented: $reviewing) {
                RhythmReviewView().environmentObject(store)
            }
        }
    }

    private func forecastLine(_ d: Dream) -> String {
        if d.done { return L("Conquistado") }
        if let date = store.forecast(d) {
            return Lf("Ao teu ritmo: %@ · faltam %@", Fmt.date(date), Fmt.eur(d.remaining))
        }
        return Lf("Faltam %@", Fmt.eur(d.remaining))
    }
}

// MARK: - Mini tutorial (bolhas de vidro, só na primeira vez)

struct TutorialView: View {
    var anchors: [String: Anchor<CGRect>] = [:]
    var finish: () -> Void
    @State private var step = 0
    @State private var pulse = false
    private struct Bubble { var icon: String; var title: String; var text: String; var target: String }
    private let bubbles = [
        Bubble(icon: "hand.draw", title: "Desliza para guardar",
               text: "Desliza um sonho para a direita: guardas 10 € na hora. Mantém premido para guardar outro valor.",
               target: "row"),
        Bubble(icon: "plus.circle", title: "Novo sonho no +",
               text: "Toca no + e cola o link do produto: nome, foto e preço entram sozinhos. Se a página não mostrar o preço, escreves tu.",
               target: "add"),
        Bubble(icon: "arrow.down.circle", title: "Puxa para atualizar",
               text: "Puxa a lista para baixo e os preços das páginas atualizam.",
               target: "total"),
        Bubble(icon: "paintpalette", title: "O estilo é teu",
               text: "Em Ajustes escolhes o vidro, a cor de destaque e tema claro, escuro ou do sistema.",
               target: "settings"),
    ]
    var body: some View {
        GeometryReader { geo in
            let target = targetRect(in: geo)
            let bubbleWidth = min(348, geo.size.width - 36)
            let below = target.midY < geo.size.height * 0.45
            let bubbleY = below ? target.maxY + 18
                                : max(70, target.minY - 238)
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.35).ignoresSafeArea()
                    .onTapGesture { advance() }
                // anel sobre o elemento real apontado
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Ink.blue, lineWidth: 2.5)
                    .frame(width: target.width + 10, height: target.height + 10)
                    .position(x: target.midX, y: target.midY)
                    .scaleEffect(pulse ? 1.03 : 1)
                    .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                               value: pulse)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: bubbles[step].icon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Ink.blue)
                            .frame(width: 40, height: 40)
                            .glassSurface(radius: 999, tinted: true)
                        Text(L(bubbles[step].title))
                            .font(.system(size: 19, weight: .bold))
                    }
                    Text(L(bubbles[step].text))
                        .font(.system(size: 15)).foregroundStyle(Ink.dim)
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
                            Button(L("Saltar")) { finish() }
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Ink.dim)
                                .padding(.trailing, 14)
                        }
                        Button(step == bubbles.count - 1 ? L("Começar") : L("Seguinte")) { advance() }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20).padding(.vertical, 11)
                            .glassSurface(radius: 999, tinted: true)
                            .buttonStyle(PressScaleStyle())
                    }
                }
                .padding(20)
                .frame(width: bubbleWidth, alignment: .leading)
                .glassSurface(radius: 26)
                .overlay(alignment: below ? .top : .bottom) {
                    // ponta da bolha virada para o elemento
                    Triangle()
                        .fill(Ink.surface)
                        .frame(width: 18, height: 10)
                        .rotationEffect(.degrees(below ? 0 : 180))
                        .offset(x: arrowOffset(in: geo, bubbleWidth: bubbleWidth),
                                y: below ? -9 : 9)
                }
                .position(x: geo.size.width / 2, y: bubbleY + 105)
                .id(step)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.88), value: step)
        }
        .onAppear { pulse = true }
        .sensoryFeedback(.selection, trigger: step)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Lf("Tutorial, passo %d de %d: %@",
                               step + 1, bubbles.count, L(bubbles[step].title)))
    }

    private func targetRect(in geo: GeometryProxy) -> CGRect {
        let w = geo.size.width, h = geo.size.height
        let target = bubbles[step].target
        if target == "add" {      // botão + circular da tab bar nativa
            return CGRect(x: w - 68, y: h - 86, width: 52, height: 52)
        }
        if target == "settings" { // separador Ajustes da tab bar nativa
            return CGRect(x: w * 0.66 - 30, y: h - 86, width: 60, height: 52)
        }
        if let anchor = anchors[target] {
            return geo[anchor]
        }
        if let anchor = anchors["total"] { return geo[anchor] }
        return CGRect(x: 24, y: 150, width: w - 48, height: 84)
    }
    private func arrowOffset(in geo: GeometryProxy, bubbleWidth: CGFloat) -> CGFloat {
        let target = targetRect(in: geo)
        let bubbleLeft = (geo.size.width - bubbleWidth) / 2
        return min(max(target.midX - bubbleLeft - bubbleWidth / 2,
                       -bubbleWidth / 2 + 28), bubbleWidth / 2 - 28)
    }
    private func advance() {
        if step < bubbles.count - 1 {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) { step += 1 }
        } else { finish() }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Introdução (menu da primeira vez) + ícones alternativos

struct AppIconChoice: Identifiable {
    var id: String { name ?? "default" }
    var name: String?          // nil = ícone principal
    var bg: Color; var bracket: Color; var dot: Color
    static let all: [AppIconChoice] = [
        .init(name: nil, bg: .black, bracket: .white, dot: Color(red: 0.16, green: 0.47, blue: 1)),
        .init(name: "IconBlue", bg: Color(red: 0.16, green: 0.47, blue: 1), bracket: .white, dot: .black),
        .init(name: "IconWhite", bg: .white, bracket: .black, dot: Color(red: 0.16, green: 0.47, blue: 1)),
        .init(name: "IconPink", bg: .black, bracket: .white, dot: Color(red: 1, green: 0.25, blue: 0.51)),
        .init(name: "IconGreen", bg: .black, bracket: .white, dot: Color(red: 0, green: 0.78, blue: 0.33)),
    ]
}

struct AppIconPicker: View {
    @AppStorage("sonha-app-icon") private var selected = ""
    var body: some View {
        HStack(spacing: 14) {
            ForEach(AppIconChoice.all) { choice in
                Button {
                    selected = choice.name ?? ""
                    UIApplication.shared.setAlternateIconName(choice.name) { _ in }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(choice.bg)
                        HStack(spacing: 3) {
                            Text("[").font(.system(size: 26, weight: .bold)).foregroundStyle(choice.bracket)
                            Circle().fill(choice.dot).frame(width: 10, height: 10)
                            Text("]").font(.system(size: 26, weight: .bold)).foregroundStyle(choice.bracket)
                        }
                    }
                    .frame(width: 56, height: 56)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(selected == (choice.name ?? "") ? Ink.blue : Ink.hair,
                                    lineWidth: selected == (choice.name ?? "") ? 3 : 1)
                    }
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(L("Ícone do app"))
            }
            Spacer()
        }
        .onAppear { selected = UIApplication.shared.alternateIconName ?? "" }
    }
}

struct IntroView: View {
    var finish: () -> Void
    @AppStorage("sonha-theme") private var themeRaw = ThemeMode.system.rawValue
    @AppStorage("sonha-glass-style") private var glassRaw = GlassStyle.liquid.rawValue
    var body: some View {
        ZStack {
            Ink.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 22) {
                Spacer()
                HStack(spacing: 6) {
                    Text("[").foregroundStyle(Ink.text)
                    Circle().fill(Ink.blue).frame(width: 16, height: 16)
                    Text("]").foregroundStyle(Ink.text)
                }
                .font(.system(size: 54, weight: .bold))
                Text("[Dream]").font(.system(size: 40, weight: .bold)).foregroundStyle(Ink.text)
                Text(L("Só sonhos, no teu estilo."))
                    .font(.system(size: 17)).foregroundStyle(Ink.dim)
                VStack(alignment: .leading, spacing: 14) {
                    Picker(L("Tema"), selection: $themeRaw) {
                        ForEach(ThemeMode.allCases) { t in Text(t.label).tag(t.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Liquid Glass", isOn: Binding(
                        get: { glassRaw == GlassStyle.liquid.rawValue },
                        set: { glassRaw = $0 ? GlassStyle.liquid.rawValue : GlassStyle.frosty.rawValue }))
                    Text(L("Ícone do app")).font(.system(size: 15, weight: .semibold))
                    AppIconPicker()
                }
                .padding(18)
                .glassSurface(radius: 24)
                PrimaryButton(title: L("Começar")) { finish() }
                Spacer()
            }
            .padding(.horizontal, 24)
            .readableWidth()
        }
    }
}
