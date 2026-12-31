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
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
                        .fitLine(0.55)
                        .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                   value: totalSaved)
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("Objetivo")).font(.system(size: 14)).foregroundStyle(Ink.dim)
                        .fitLine(0.8)
                    Text(Fmt.eur(totalTarget))
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                        .monospacedDigit().fitLine(0.65)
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
                        .fitLine(0.8).layoutPriority(1)
                    Spacer(minLength: 8)
                    if dream.done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.blue)
                    } else {
                        CountUp(value: dream.progress * 100) { "\(Int($0.rounded()))%" }
                            .font(.mono(16, .bold)).foregroundStyle(Ink.blue)
                            .fitLine(0.8)
                            .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                       value: dream.progress)
                    }
                }
                HStack(spacing: 8) {
                    Label(L(dream.category.rawValue), systemImage: dream.category.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(dream.category.tint)
                        .fitLine(0.7)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(dream.category.tint.opacity(0.14), in: Capsule())
                    Text(Lf("%@ de %@", Fmt.eur(dream.saved), Fmt.eur(dream.target)))
                        .font(.system(size: 14)).foregroundStyle(Ink.dim).monospacedDigit()
                        .fitLine(0.65).layoutPriority(1)
                }
                DreamProgress(progress: dream.progress, height: 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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

// MARK: - Detalhe do sonho (5.2: declutter total)
// Só o importante à vista: foto funde no fundo na metade de cima,
// blur em baixo, janela com salvo/meta/progresso/% na fronteira,
// botão azul largo "Adicionar" que expande em vidro transparente.
// O resto (previsão, ritmo, preço, movimentos) vive noutras telas.

struct DreamDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var dreamID: UUID
    @State private var amount: Double = 10
    @State private var editing = false
    @State private var showAdd = false
    @State private var saveTick = 0
    @State private var confirmDelete = false
    @State private var shareCard: ShareCardImage? = nil

    private var dream: Dream? { store.dream(dreamID) }

    var body: some View {
        Group {
            if let d = dream {
                GeometryReader { geo in
                let width = geo.size.width
                let ratio = Ratio.scale(for: width)
                let contentWidth = min(width, 560)
                ZStack(alignment: .top) {
                    // Fundo: foto na metade de cima a fundir-se,
                    // a mesma foto desfocada em baixo até desaparecer.
                    VStack(spacing: 0) {
                        DreamImage(dream: d)
                            .frame(width: width,
                                   height: min(400, max(300, width * 1.03)))
                            .clipped()
                        DreamImage(dream: d)
                            .frame(width: width,
                                   height: min(320, max(240, width * 0.82)))
                            .clipped()
                            .blur(radius: 55)
                            .opacity(0.45)
                        Spacer(minLength: 0)
                    }
                    .overlay {
                        LinearGradient(
                            stops: [.init(color: .clear, location: 0.30),
                                    .init(color: Ink.bg.opacity(0.55), location: 0.52),
                                    .init(color: Ink.bg, location: 0.78)],
                            startPoint: .top, endPoint: .bottom)
                    }
                    .frame(width: width)
                    .ignoresSafeArea(edges: .top)
                    .accessibilityHidden(true)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            // Nome + categoria sobre a foto, nada mais.
                            VStack(alignment: .leading, spacing: 10) {
                                Spacer(minLength: 210 * ratio)
                                Label(L(d.category.rawValue), systemImage: d.category.symbol)
                                    .font(.system(size: Ratio.size(13, width: width),
                                                  weight: .semibold))
                                    .fitLine(0.75)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .glassSurface(radius: 999, tinted: true)
                                Text(d.name)
                                    .font(.system(size: Ratio.size(30, width: width),
                                                  weight: .bold))
                                    .foregroundStyle(Ink.text)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.75)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .shadow(color: Ink.bg.opacity(0.6), radius: 10, y: 2)
                            }
                            .padding(.horizontal, 20)

                            // Janela na fronteira foto/fundo:
                            // salvo · meta · progresso · %.
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .firstTextBaseline) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(L("Guardado"))
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(Ink.dim)
                                        CountUp(value: d.saved) { Fmt.eur($0) }
                                            .font(.mono(Ratio.size(30, width: width), .bold))
                                            .foregroundStyle(Ink.text)
                                            .fitLine(0.55)
                                            .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                                       value: d.saved)
                                    }
                                    Spacer(minLength: 12)
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(L("Objetivo"))
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(Ink.dim)
                                            .fitLine(0.8)
                                        Text(Fmt.eur(d.target))
                                            .font(.mono(Ratio.size(18, width: width), .semibold))
                                            .foregroundStyle(Ink.text)
                                            .fitLine(0.65)
                                        CountUp(value: d.progress * 100) { "\(Int($0.rounded()))%" }
                                            .font(.mono(Ratio.size(16, width: width), .bold))
                                            .fitLine(0.8)
                                            .foregroundStyle(Ink.blue)
                                            .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                                       value: d.progress)
                                    }
                                }
                                DreamProgress(progress: d.progress, height: 6,
                                              showMilestones: true)
                            }
                            .padding(18)
                            .glassSurface(radius: 24)
                            .padding(.horizontal, 16)

                            // Adicionar: azul largo fechado; aberto vira
                            // janela Liquid Glass transparente maior.
                            if !d.done {
                                addArea(d, width: width)
                                    .padding(.horizontal, 16)
                            }

                            // Só duas portas discretas para o resto.
                            VStack(spacing: 10) {
                                NavigationLink {
                                    DreamInfoView(dreamID: d.id)
                                } label: {
                                    categoryRow(icon: "info.circle.fill",
                                                title: L("Detalhes"))
                                }
                                NavigationLink {
                                    DreamMovementsView(dreamID: d.id)
                                } label: {
                                    categoryRow(icon: "list.bullet.rectangle.fill",
                                                title: L("Movimentos"))
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 110)
                        }
                        .frame(width: contentWidth)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                }
                .ignoresSafeArea(edges: .top)
                }
                .background { SonhaBackground() }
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

    @ViewBuilder
    private func addArea(_ d: Dream, width: CGFloat) -> some View {
        if showAdd {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("Guardar"))
                        .font(.system(size: Ratio.size(17, width: width),
                                      weight: .semibold))
                        .foregroundStyle(Ink.text)
                        .fitLine(0.8)
                    Spacer(minLength: 12)
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) {
                            showAdd = false
                        }
                    } label: {
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Ink.faint)
                    }
                    .accessibilityLabel(L("Cancelar"))
                }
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
                            .font(.system(size: Ratio.size(17, width: width),
                                          weight: .semibold))
                            .foregroundStyle(v == 50 ? Color.white : Ink.text)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .glassSurface(radius: 16, tinted: v == 50)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(Lf("Guardar %@ agora", Fmt.eur(v)))
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L("Outro valor")).font(.system(size: 15)).foregroundStyle(Ink.text)
                            .fitLine(0.8)
                        Spacer(minLength: 12)
                        Text(Fmt.eur(amount))
                            .font(.mono(17, .bold)).foregroundStyle(Ink.blue)
                            .fitLine(0.7)
                            .contentTransition(.numericText())
                            .animation(.spring(response: 0.4, dampingFraction: 0.9), value: amount)
                    }
                    Slider(value: $amount, in: 1...max(10, ceil(d.remaining)), step: 1)
                        .tint(Ink.blue)
                        .accessibilityLabel(L("Valor a guardar"))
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
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                    PrimaryButton(title: Lf("Guardar %@", Fmt.eur(amount))) { save(amount, d) }
                }
            }
            .padding(18)
            .glassSurface(radius: 24)
            .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else {
            Button {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) {
                    showAdd = true
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                    Text(L("Adicionar"))
                        .font(.system(size: Ratio.size(17, width: width),
                                      weight: .semibold))
                        .fitLine(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Ink.gradient)
                        .shadow(color: Ink.blue.opacity(0.45), radius: 14, y: 6)
                }
            }
            .buttonStyle(PressScaleStyle())
            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
        }
    }

    private func categoryRow(icon: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Ink.gradient))
            Text(title)
                .font(.system(size: 16))
                .foregroundStyle(Ink.text)
                .fitLine(0.8).layoutPriority(1)
            Spacer(minLength: 12)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Ink.faint)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Ink.surface))
        .contentShape(Rectangle())
    }

    private func save(_ v: Double, _ d: Dream) {
        store.contribute(v, to: d.id)
        saveTick += 1
        withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) {
            showAdd = false
        }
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
}

// MARK: - Detalhes do sonho (escondidos da tela principal)

struct DreamInfoView: View {
    @EnvironmentObject var store: Store
    var dreamID: UUID

    var body: some View {
        Group {
            if let d = store.dream(dreamID) {
                List {
                    Section {
                        InfoRow(label: L("Falta"),
                                value: d.done ? L("Nada — conquistado") : Fmt.eur(d.remaining))
                        InfoRow(label: L("Previsão"), value: forecastText(d))
                        InfoRow(label: L("Ritmo"), value: rhythmText(d))
                        InfoRow(label: L("Categoria"), value: L(d.category.rawValue))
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
                }
                .listStyle(.insetGrouped)
                .plainList()
                .background { SonhaBackground() }
                .navigationTitle(L("Detalhes"))
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ContentUnavailableView(L("Sonho não encontrado"), systemImage: "bookmark.slash")
            }
        }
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

// MARK: - Movimentos do sonho (tela própria)

struct DreamMovementsView: View {
    @EnvironmentObject var store: Store
    var dreamID: UUID
    @State private var editingMovement: Tx? = nil

    var body: some View {
        List {
            let items = store.movements(for: dreamID)
            if items.isEmpty {
                Text(L("Ainda nada guardado.")).font(.system(size: 15)).foregroundStyle(Ink.dim)
            } else {
                ForEach(items.prefix(50)) { tx in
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
        .listStyle(.insetGrouped)
        .plainList()
        .background { SonhaBackground() }
        .navigationTitle(L("Movimentos"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingMovement) { tx in
            EditMovementView(tx: tx).environmentObject(store)
        }
    }
}

// MARK: - Ritmo (5.2: só o importante, resto por categorias)

struct RhythmView: View {
    @EnvironmentObject var store: Store
    @State private var reviewing = false

    var body: some View {
        NavigationStack {
            List {
                // À vista: total guardado, progresso e a revisão.
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("Guardado"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Ink.dim)
                        CountUp(value: store.totalSaved) { Fmt.eur($0) }
                            .font(.mono(34, .bold))
                            .foregroundStyle(Ink.text)
                            .fitLine(0.55)
                            .animation(.spring(response: 0.7, dampingFraction: 0.9),
                                       value: store.totalSaved)
                        if store.totalTarget > 0 {
                            DreamProgress(progress: store.totalSaved / store.totalTarget, height: 6)
                            Text(Lf("%d%% do total", Int(store.totalSaved / store.totalTarget * 100)))
                                .font(.system(size: 13)).foregroundStyle(Ink.dim)
                        }
                    }
                    .padding(.vertical, 6)
                    Button {
                        reviewing = true
                    } label: {
                        Label(L("Rever o meu ritmo"), systemImage: "sparkles")
                    }
                }
                // Categorias tipo Ajustes do iPhone.
                Section {
                    NavigationLink {
                        RhythmWeeklyView()
                    } label: {
                        Label(L("Guardado por semana"), systemImage: "chart.bar.fill")
                    }
                    NavigationLink {
                        RhythmDreamsView()
                    } label: {
                        Label(L("Cada sonho"), systemImage: "bookmark.fill")
                    }
                    NavigationLink {
                        HistoryView()
                    } label: {
                        Label(L("Histórico"), systemImage: "list.bullet.rectangle")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .plainList()
            .background { SonhaBackground() }
            .navigationTitle(L("Ritmo"))
            .navigationDestination(for: UUID.self) { id in
                DreamDetailView(dreamID: id)
            }
            .sheet(isPresented: $reviewing) {
                RhythmReviewView().environmentObject(store)
            }
        }
    }
}

struct RhythmWeeklyView: View {
    @EnvironmentObject var store: Store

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
        List {
            Section {
                InfoRow(label: L("Guardado"), value: Fmt.eur(store.totalSaved))
                InfoRow(label: L("Objetivo total"), value: Fmt.eur(store.totalTarget))
                InfoRow(label: L("Sonhos ativos"), value: "\(store.activeDreams.count)")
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
                                        .fitLine(0.7)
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
        }
        .listStyle(.insetGrouped)
        .plainList()
        .background { SonhaBackground() }
        .navigationTitle(L("Guardado por semana"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RhythmDreamsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            if store.activeDreams.isEmpty {
                Text(L("Sem sonhos ainda.")).font(.system(size: 15)).foregroundStyle(Ink.dim)
            } else {
                ForEach(store.activeDreams) { d in
                    NavigationLink(value: d.id) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(d.name).font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Ink.text)
                                    .fitLine(0.8).layoutPriority(1)
                                Spacer(minLength: 12)
                                Text("\(Int(d.progress * 100))%")
                                    .font(.mono(15, .bold)).foregroundStyle(Ink.blue)
                                    .fitLine(0.8)
                            }
                            DreamProgress(progress: d.progress)
                            Text(forecastLine(d)).font(.system(size: 13)).foregroundStyle(Ink.dim)
                                .monospacedDigit().fitLine(0.7)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .plainList()
        .background { SonhaBackground() }
        .navigationTitle(L("Cada sonho"))
        .navigationBarTitleDisplayMode(.inline)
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
            let bubbleWidth = max(0, min(348, geo.size.width - 36))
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
                            .fitLine(0.75).layoutPriority(1)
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
                        Spacer(minLength: 8)
                        if step < bubbles.count - 1 {
                            Button(L("Saltar")) { finish() }
                                .font(.system(size: 15, weight: .medium))
                                .fitLine(0.8)
                                .foregroundStyle(Ink.dim)
                                .padding(.trailing, 14)
                        }
                        Button(step == bubbles.count - 1 ? L("Começar") : L("Seguinte")) { advance() }
                            .font(.system(size: 16, weight: .semibold))
                            .fitLine(0.75)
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
        .init(name: "IconViolet", bg: Color(red: 0.49, green: 0.30, blue: 1), bracket: .white, dot: .black),
        .init(name: "IconSunset", bg: Color(red: 1, green: 0.42, blue: 0.21), bracket: .white, dot: .black),
        .init(name: "IconMint", bg: .black, bracket: .white, dot: Color(red: 0, green: 0.78, blue: 0.62)),
        .init(name: "IconSky", bg: Color(red: 0.39, green: 0.82, blue: 1), bracket: .white, dot: Color(red: 0.05, green: 0.1, blue: 0.35)),
    ]
}

struct AppIconPicker: View {
    @AppStorage("sonha-app-icon") private var selected = ""
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 52, maximum: 64),
                                     spacing: 12)],
                  alignment: .leading, spacing: 12) {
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
                    .frame(width: 52, height: 52)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(selected == (choice.name ?? "") ? Ink.blue : Ink.hair,
                                    lineWidth: selected == (choice.name ?? "") ? 3 : 1)
                    }
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(L("Ícone do app"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                    .fitLine(0.7)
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
