import SwiftUI
import Charts

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0
    @State private var creating = false
    var body: some View {
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            Group {
                switch tab {
                case 0: DreamsView(creating: $creating)
                case 1: MagicView()
                case 2: RhythmView()
                default: SettingsView()
                }
            }
            tabBar
            if let toast = store.toast {
                ToastView(text: toast).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .sheet(isPresented: $creating) { CreateDreamView() }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.toast)
        .preferredColorScheme(.light)
    }
    private var tabBar: some View {
        HStack(spacing: 0) {
            tabItem(0, "Sonhos", "bookmark")
            tabItem(1, "Escrever", "pencil.line")
            Button { creating = true } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Ink.paper).frame(width: 46, height: 46)
                    .background(Ink.forest, in: Circle())
            }
            .accessibilityLabel("Novo sonho")
            .padding(.horizontal, 6)
            tabItem(2, "Ritmo", "chart.line.uptrend.xyaxis")
            tabItem(3, "Ajustes", "slider.horizontal.3")
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .floatingGlass()
        .padding(.horizontal, 18).padding(.bottom, 10)
    }
    private func tabItem(_ i: Int, _ label: String, _ icon: String) -> some View {
        Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { tab = i } } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17))
                Text(label).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(tab == i ? Ink.forest : Ink.faint)
            .frame(maxWidth: .infinity).padding(.vertical, 4)
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Meus Sonhos (índice editorial)

struct DreamsView: View {
    @EnvironmentObject var store: Store
    @Binding var creating: Bool
    @State private var filter: DreamCategory? = nil
    @State private var search = ""
    @State private var selected: Dream? = nil

    var dreams: [Dream] {
        store.activeDreams.filter {
            (filter == nil || $0.category == filter) &&
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if store.activeDreams.isEmpty { empty }
                else {
                    categoryRow
                    ForEach(Array(dreams.enumerated()), id: \.element.id) { idx, dream in
                        Button { selected = dream } label: {
                            if idx == 0 && filter == nil && search.isEmpty {
                                FeaturedDream(dream: dream, index: idx)
                            } else {
                                IndexDream(dream: dream, index: idx)
                            }
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                Spacer(minLength: 120)
            }
            .padding(.horizontal, 22)
        }
        .sheet(item: $selected) { DreamDetailView(dreamID: $0.id) }
        .task { await refreshPrices() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: "Atlas de desejos · \(Fmt.date(Date()))")
            Text("Meus sonhos").font(.serif(42, .semibold)).foregroundStyle(Ink.ink)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Fmt.eur(store.totalSaved)).font(.serif(24)).foregroundStyle(Ink.forest)
                Text("de \(Fmt.eur(store.totalTarget)) · \(store.activeDreams.count) sonhos")
                    .font(.system(size: 13)).foregroundStyle(Ink.faint)
            }
            Rectangle().fill(Ink.ink).frame(height: 2).padding(.top, 10)
        }
        .padding(.top, 18).padding(.bottom, 16)
    }

    private var categoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                chip("Todos", active: filter == nil) { filter = nil }
                ForEach(DreamCategory.allCases) { c in
                    chip(c.rawValue, active: filter == c) { filter = filter == c ? nil : c }
                }
            }.padding(.vertical, 4)
        }.padding(.bottom, 10)
    }
    private func chip(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(label).font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Ink.ink : Ink.faint)
                Rectangle().fill(active ? Ink.brass : .clear).frame(height: 2)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ainda não há\nnenhum sonho aqui.")
                .font(.serif(30)).foregroundStyle(Ink.ink).lineSpacing(4)
            Text("Um iPad, uma viagem, um instrumento. Escreve o primeiro — com preço ou só com o link da loja.")
                .font(.system(size: 15)).foregroundStyle(Ink.faint)
            Button { creating = true } label: {
                Text("Criar o primeiro sonho").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Ink.paper).padding(.horizontal, 20).padding(.vertical, 13)
                    .background(Ink.forest, in: Capsule())
            }
        }.padding(.top, 30)
    }

    private func refreshPrices() async {
        for dream in store.activeDreams where !dream.link.isEmpty {
            if let p = try? await PriceService.fetch(urlString: dream.link),
               let price = p.price, price > 0, abs(price - dream.price) > 0.005 {
                var d = dream; let old = d.price; d.price = price
                d.priceHistory.append(PricePoint(date: Date(), price: price))
                if d.imageURL.isEmpty { d.imageURL = p.imageURL }
                store.updateDream(d)
                if price < old { store.priceDropped(d, from: old, to: price) }
            }
        }
    }
}

struct FeaturedDream: View {
    @EnvironmentObject var store: Store
    var dream: Dream; var index: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Eyebrow(text: "Nº 01 · Prioridade"); Spacer()
                if dream.done { Text("CONQUISTADO").font(.mono(10, .bold)).foregroundStyle(Ink.forest) } }
            DreamImage(dream: dream, height: 210)
            HStack(alignment: .firstTextBaseline) {
                Text(dream.name).font(.serif(28, .semibold)).foregroundStyle(Ink.ink)
                Spacer()
                Text("\(Int(dream.progress * 100))%").font(.mono(15, .semibold)).foregroundStyle(Ink.brass)
            }
            RulerProgress(progress: dream.progress)
            metaLine(dream, store: store)
            Rectangle().fill(Ink.hair).frame(height: 1).padding(.top, 6)
        }.padding(.bottom, 20)
    }
}

struct IndexDream: View {
    @EnvironmentObject var store: Store
    var dream: Dream; var index: Int
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(String(format: "%02d", index + 1))
                .font(.mono(12)).foregroundStyle(Ink.brass).padding(.top, 4)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(dream.name).font(.serif(20, .semibold)).foregroundStyle(Ink.ink)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer()
                    Text("\(Int(dream.progress * 100))%").font(.mono(13, .semibold)).foregroundStyle(Ink.brass)
                }
                RulerProgress(progress: dream.progress)
                metaLine(dream, store: store)
            }
            DreamImage(dream: dream, height: 76).frame(width: 76)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
    }
}

@MainActor @ViewBuilder func metaLine(_ dream: Dream, store: Store) -> some View {
    HStack(spacing: 6) {
        Text("\(Fmt.eur(dream.saved)) de \(Fmt.eur(dream.target))")
            .font(.mono(12)).foregroundStyle(Ink.ink)
        Text("· faltam \(Fmt.eur(dream.remaining))")
            .font(.system(size: 12)).foregroundStyle(Ink.faint)
        if let f = store.forecast(dream), !dream.done {
            Text("· \(Fmt.date(f))").font(.system(size: 12)).foregroundStyle(Ink.forest)
        }
    }
}

// MARK: - Detalhe do sonho

struct DreamDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var dreamID: UUID
    @State private var amountText = ""
    @State private var editing = false
    var dream: Dream? { store.dream(dreamID) }
    var history: [Tx] { store.state.txs.filter { $0.dreamID == dreamID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let d = dream {
                    VStack(alignment: .leading, spacing: 18) {
                        Eyebrow(text: "\(d.category.rawValue) · desde \(Fmt.date(d.createdAt))")
                        Text(d.name).font(.serif(34, .semibold)).foregroundStyle(Ink.ink)
                        DreamImage(dream: d, height: 240)
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.eur(d.saved)).font(.serif(30)).foregroundStyle(Ink.forest)
                            Text("de \(Fmt.eur(d.target))").foregroundStyle(Ink.faint)
                            Spacer()
                            Text("\(Int(d.progress * 100))%").font(.mono(16, .bold)).foregroundStyle(Ink.brass)
                        }
                        RulerProgress(progress: d.progress)
                        grid(d)
                        contributeBox(d)
                        if d.priceHistory.count > 1 { priceChart(d) }
                        historyList
                        actions(d)
                        Spacer(minLength: 40)
                    }.padding(22)
                }
            }
            .background(Ink.paper)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Editar") { editing = true } }
            }
            .sheet(isPresented: $editing) { if let d = dream { CreateDreamView(editing: d) } }
        }
    }

    private func grid(_ d: Dream) -> some View {
        VStack(spacing: 0) {
            row("Falta", Fmt.eur(d.remaining))
            row("Preço atual", Fmt.eur(d.price) + (d.rounding != .none ? " → \(Fmt.eur(d.target))" : ""))
            row("Meta semanal", d.weeklyGoal > 0 ? Fmt.eur(d.weeklyGoal) : "—")
            row("Previsão", store.forecast(d).map(Fmt.date) ?? "define um ritmo")
            if !d.link.isEmpty, let url = URL(string: d.link) {
                HStack { Text("Loja").foregroundStyle(Ink.faint); Spacer()
                    Link(url.host ?? "abrir", destination: url).foregroundStyle(Ink.forest) }
                    .font(.system(size: 14)).padding(.vertical, 9)
            }
        }
    }
    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(Ink.faint); Spacer()
            Text(v).font(.mono(13)).foregroundStyle(Ink.ink) }
            .font(.system(size: 14)).padding(.vertical, 9)
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
    }

    private func contributeBox(_ d: Dream) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Cofrinho")
            HStack(spacing: 10) {
                ForEach([5.0, 10, 20, 50], id: \.self) { v in
                    Button("+\(Int(v))€") { store.contribute(v, to: d.id) }
                        .font(.mono(14, .semibold)).foregroundStyle(Ink.forest)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .overlay(Capsule().stroke(Ink.forest.opacity(0.4), lineWidth: 1))
                }
            }
            HStack {
                TextField("Outro valor €", text: $amountText).keyboardType(.decimalPad)
                    .font(.serif(18))
                Button("Guardar") {
                    if let v = MagicParser.number(amountText) {
                        store.contribute(v, to: d.id); amountText = ""
                    }
                }.font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.paper)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Ink.forest, in: Capsule())
            }
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: 1.5) }
        }
    }

    private func priceChart(_ d: Dream) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Histórico de preço")
            Chart(d.priceHistory) { p in
                LineMark(x: .value("Data", p.date), y: .value("Preço", p.price))
                    .foregroundStyle(Ink.brass)
                PointMark(x: .value("Data", p.date), y: .value("Preço", p.price))
                    .foregroundStyle(Ink.forest)
            }.frame(height: 120)
            if let min = d.priceHistory.map(\.price).min(), let max = d.priceHistory.map(\.price).max() {
                Text("Mínimo \(Fmt.eur(min)) · máximo \(Fmt.eur(max))")
                    .font(.system(size: 12)).foregroundStyle(Ink.faint)
            }
        }
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Contribuições").padding(.bottom, 8)
            if history.isEmpty {
                Text("Ainda nenhuma. A primeira é a que conta.")
                    .font(.serif(16)).foregroundStyle(Ink.faint)
            }
            ForEach(history) { t in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 14)).foregroundStyle(Ink.ink)
                        Text(Fmt.date(t.date)).font(.system(size: 11)).foregroundStyle(Ink.faint)
                    }
                    Spacer()
                    Text("+\(Fmt.eur(t.amount))").font(.mono(13)).foregroundStyle(Ink.forest)
                }.padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
            }
        }
    }

    private func actions(_ d: Dream) -> some View {
        HStack(spacing: 22) {
            Button("↑ Prioridade") { store.movePriority(d.id, up: true) }
            Button("↓") { store.movePriority(d.id, up: false) }
            Button(d.archived ? "Desarquivar" : "Arquivar") {
                var x = d; x.archived.toggle(); store.updateDream(x); dismiss()
            }
            Button("Apagar", role: .destructive) { store.deleteDream(d.id); dismiss() }
        }.font(.system(size: 13)).foregroundStyle(Ink.faint)
    }
}

// MARK: - Entrada mágica

struct MagicView: View {
    @EnvironmentObject var store: Store
    @State private var text = ""
    @FocusState private var focused: Bool
    var parsed: ParsedEntry {
        MagicParser.parse(text, dreamNames: store.activeDreams.map(\.name))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Eyebrow(text: "Entrada mágica").padding(.top, 18)
                Text("Escreve como\nfalas.").font(.serif(40, .semibold)).foregroundStyle(Ink.ink)
                TextField("Hoje comprei 2 cafés, cada um por 5 euros…", text: $text, axis: .vertical)
                    .font(.serif(22)).foregroundStyle(Ink.ink).focused($focused)
                    .lineLimit(2...4).padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: 2) }
                if parsed.valid { confirmation }
                else { examples }
                Spacer(minLength: 120)
            }.padding(.horizontal, 22)
        }
        .onAppear { focused = true }
    }

    private var confirmation: some View {
        let p = parsed
        return VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "Percebi isto")
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Fmt.eur(p.total)).font(.serif(38, .semibold))
                    .foregroundStyle(p.kind == .expense ? Ink.clay : Ink.forest)
                Text(p.item).font(.serif(20)).foregroundStyle(Ink.ink)
            }
            VStack(alignment: .leading, spacing: 6) {
                if p.quantity > 1, let u = p.unitPrice {
                    line("Quantidade", "\(Int(p.quantity)) × \(Fmt.eur(u))")
                }
                line("Tipo", p.kind == .expense ? "Despesa" : p.kind == .income ? "Receita" : "Poupança")
                line("Categoria", p.category)
                if let dn = p.dreamName { line("Sonho", dn) }
                if p.weekly { line("Ritmo", "por semana") }
                line("Data", Fmt.date(p.date))
            }
            Button { confirm(p) } label: {
                Text("Confirmar").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Ink.paper).frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(Ink.forest, in: Capsule())
            }
        }
        .padding(20)
        .background(Ink.paperDeep.opacity(0.55))
        .overlay(Rectangle().stroke(Ink.hair, lineWidth: 1))
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: p.total)
    }
    private func line(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(Ink.faint); Spacer()
            Text(v).font(.mono(13)).foregroundStyle(Ink.ink) }.font(.system(size: 14))
    }
    private func confirm(_ p: ParsedEntry) {
        let dreamID = store.activeDreams.first {
            $0.name.lowercased() == (p.dreamName ?? "").lowercased()
        }?.id ?? (p.kind == .save ? store.activeDreams.first?.id : nil)
        if p.weekly, p.kind == .save, let id = dreamID {
            store.state.recurring.append(Recurring(dreamID: id, amount: p.total, everyDays: 7,
                                                   next: Date().addingTimeInterval(7 * 86400)))
            if var d = store.dream(id) { d.weeklyGoal = p.total; store.updateDream(d) }
            store.show("Recorrente semanal — \(Fmt.eur(p.total))")
        } else {
            store.record(Tx(date: p.date, title: p.item, amount: p.total, kind: p.kind,
                            category: p.category, dreamID: dreamID, note: text))
        }
        text = ""
    }
    private var examples: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Experimenta")
            ForEach(["Hoje comprei 2 cafés, cada um por 5 euros",
                     "Guardei 30 euros para o iPad",
                     "Recebi 50 euros de mesada",
                     "Gastei 15 euros no almoço",
                     "Quero economizar 20 euros por semana"], id: \.self) { ex in
                Button { text = ex } label: {
                    Text("“\(ex)”").font(.serif(16)).foregroundStyle(Ink.faint)
                        .multilineTextAlignment(.leading)
                }
            }
        }
    }
}

// MARK: - Ritmo (estatísticas)

struct RhythmView: View {
    @EnvironmentObject var store: Store
    var monthTxs: [Tx] {
        store.state.txs.filter { Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Eyebrow(text: "Ritmo").padding(.top, 18)
                Text("Como vais.").font(.serif(40, .semibold)).foregroundStyle(Ink.ink)
                HStack(spacing: 28) {
                    stat("Guardado", Fmt.eur(store.totalSaved))
                    stat("Este mês", Fmt.eur(monthTxs.filter { $0.kind == .save }.reduce(0) { $0 + $1.amount }))
                    stat("Despesas", Fmt.eur(monthTxs.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }))
                }
                budget
                weekly
                categoryChart
                recent
                Spacer(minLength: 120)
            }.padding(.horizontal, 22)
        }
    }
    private func stat(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(v).font(.serif(21, .semibold)).foregroundStyle(Ink.ink)
            Text(k.uppercased()).font(.mono(9)).kerning(1.6).foregroundStyle(Ink.faint)
        }
    }
    private var budget: some View {
        let spent = monthTxs.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }
        return VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Orçamento mensal")
            if store.state.monthlyBudget > 0 {
                RulerProgress(progress: min(1, spent / store.state.monthlyBudget))
                Text("\(Fmt.eur(spent)) de \(Fmt.eur(store.state.monthlyBudget))")
                    .font(.mono(12)).foregroundStyle(Ink.faint)
            } else {
                Text("Define um orçamento nos Ajustes.").font(.serif(16)).foregroundStyle(Ink.faint)
            }
        }
    }
    private var weekly: some View {
        let rate = store.weeklyRate()
        return VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Meta semanal")
            Text(rate > 0 ? "Ritmo real: \(Fmt.eur(rate)) / semana"
                          : "Ainda sem ritmo — guarda qualquer valor esta semana.")
                .font(.serif(17)).foregroundStyle(Ink.ink)
            if store.state.weeklyGoal > 0 {
                RulerProgress(progress: min(1, rate / store.state.weeklyGoal))
                Text("Meta \(Fmt.eur(store.state.weeklyGoal))").font(.mono(12)).foregroundStyle(Ink.faint)
            }
        }
    }
    private var categoryChart: some View {
        let grouped = Dictionary(grouping: monthTxs.filter { $0.kind == .expense }, by: \.category)
            .map { (cat: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.total > $1.total }
        return VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Despesas por categoria")
            if grouped.isEmpty {
                Text("Sem despesas este mês.").font(.serif(16)).foregroundStyle(Ink.faint)
            } else {
                Chart(grouped, id: \.cat) { item in
                    BarMark(x: .value("Valor", item.total), y: .value("Categoria", item.cat))
                        .foregroundStyle(Ink.forest)
                }.frame(height: CGFloat(grouped.count) * 34 + 20)
            }
        }
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Movimentos").padding(.bottom, 8)
            ForEach(store.state.txs.prefix(30)) { t in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 14)).foregroundStyle(Ink.ink)
                        Text("\(t.category) · \(Fmt.date(t.date))")
                            .font(.system(size: 11)).foregroundStyle(Ink.faint)
                    }
                    Spacer()
                    Text((t.kind == .expense ? "−" : "+") + Fmt.eur(t.amount))
                        .font(.mono(13)).foregroundStyle(t.kind == .expense ? Ink.clay : Ink.forest)
                }.padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
                    .contextMenu { Button("Apagar", role: .destructive) { store.deleteTx(t.id) } }
            }
        }
    }
}
