import SwiftUI
import Charts

enum Tab: CaseIterable { case dreams, rhythm, settings }

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab: Tab = .dreams
    @State private var creating = false
    @State private var selected: Dream? = nil
    @Namespace private var barNS

    var body: some View {
        ZStack(alignment: .bottom) {
            Ink.bg.ignoresSafeArea()
            Group {
                switch tab {
                case .dreams: DreamsView { selected = $0 }
                case .rhythm: RhythmView { selected = $0 }
                case .settings: SettingsView()
                }
            }
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: tab)

            HStack(alignment: .center, spacing: 14) {
                HStack(spacing: 6) {
                    tabButton(.dreams, "bookmark", "Sonhos")
                    tabButton(.rhythm, "chart.line.uptrend.xyaxis", "Ritmo")
                    tabButton(.settings, "slider.horizontal.3", "Ajustes")
                }
                .padding(6)
                .floatingGlass()

                Button { creating = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Ink.text)
                        .frame(width: 58, height: 58)
                        .background(Ink.blue, in: Circle())
                        .shadow(color: Ink.blue.opacity(0.45), radius: 14, y: 6)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("Novo sonho")
            }
            .padding(.bottom, 14)
            .sensoryFeedback(.selection, trigger: tab)

            if let toast = store.toast { ToastView(text: toast) }
        }
        .preferredColorScheme(.dark)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .sheet(isPresented: $creating) { CreateDreamView().environmentObject(store) }
        .fullScreenCover(item: $selected) { dream in
            DreamPreviewView(dreamID: dream.id).environmentObject(store)
        }
        .task { await refreshPrices() }
    }

    private func tabButton(_ t: Tab, _ icon: String, _ label: String) -> some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { tab = t }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(tab == t ? Ink.blue : Ink.dim)
                .frame(width: 52, height: 44)
                .background {
                    if tab == t {
                        Capsule().fill(Ink.blueSoft)
                            .matchedGeometryEffect(id: "tabPill", in: barNS)
                    }
                }
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }

    private func refreshPrices() async {
        for dream in store.activeDreams where !dream.link.isEmpty && !dream.done {
            guard let product = try? await PriceService.fetch(urlString: dream.link),
                  let price = product.price, price > 0 else { continue }
            var d = dream
            let old = d.price
            if abs(price - old) > 0.004 {
                d.price = price
                d.priceHistory.append(PricePoint(date: Date(), price: price))
                store.updateDream(d)
                if price < old { store.priceDropped(d, from: old, to: price) }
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
                    if store.activeDreams.count <= 2 { nextMilestone }
                }
                Spacer(minLength: 148)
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
            .padding(.top, 34)
            .opacity(appeared ? 1 : 0)
            .animation(.easeOut(duration: 0.6).delay(0.35), value: appeared)
            .accessibilityElement()
            .accessibilityLabel("Próximo marco: \(d.name), faltam \(Fmt.eur(d.remaining))")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Text("[  ]").font(.system(size: 54, weight: .ultraLight)).foregroundStyle(Ink.blue)
            Text("Imagine it yours.")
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
    var dream: Dream
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                DreamImage(dream: dream)
                    .frame(width: 134, height: 128)
                    .clipped()
                    .overlay(alignment: .trailing) {
                        LinearGradient(colors: [.clear, Ink.surface],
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
                    Text(dreamWhisper(dream))
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.dim)
                        .lineLimit(1)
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
            .background(Ink.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Ink.hairSoft, lineWidth: 1))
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
            Ink.bg.ignoresSafeArea()
            if let d = dream {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ZStack(alignment: .bottomLeading) {
                            DreamImage(dream: d)
                                .frame(height: 380)
                                .frame(maxWidth: .infinity)
                                .clipped()
                            LinearGradient(colors: [.clear, .black.opacity(0.55), .black],
                                           startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(dreamWhisper(d))
                                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.blue)
                                Text(d.name)
                                    .font(.system(size: 38, weight: .bold)).foregroundStyle(Ink.text)
                                    .lineLimit(3)
                            }
                            .padding(22)
                        }
                        VStack(alignment: .leading, spacing: 20) {
                            HStack(alignment: .firstTextBaseline) {
                                CountUp(value: d.progress * 100) { "\(Int($0.rounded()))%" }
                                    .font(.mono(34, .bold)).foregroundStyle(Ink.blue)
                                    .animation(.spring(response: 0.8, dampingFraction: 0.9), value: d.progress)
                                Spacer()
                                Text("\(Fmt.eur(d.saved)) / \(Fmt.eur(d.target))")
                                    .font(.mono(16, .semibold)).foregroundStyle(Ink.text)
                            }
                            DreamProgress(progress: d.progress, height: 5)

                            HStack(spacing: 12) {
                                stat("Falta", Fmt.eur(d.remaining))
                                stat("Previsão", forecastText(d))
                                stat("Ritmo", rhythmText(d))
                            }

                            if !d.done {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Guardar").font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Ink.text)
                                    HStack(spacing: 10) {
                                        ForEach([5.0, 10, 20, 50], id: \.self) { v in
                                            Button { save(v, d) } label: {
                                                Text("+\(Int(v))€").font(.mono(16, .bold))
                                                    .foregroundStyle(Ink.text)
                                                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                                                    .background(Ink.surfaceHi, in: Capsule())
                                                    .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
                                            }
                                            .accessibilityLabel("Guardar \(Int(v)) euros")
                                        }
                                    }
                                    HStack(spacing: 10) {
                                        TextField("Outro valor €", text: $custom)
                                            .keyboardType(.decimalPad)
                                            .font(.mono(16)).foregroundStyle(Ink.text)
                                            .padding(.horizontal, 16).padding(.vertical, 13)
                                            .background(Ink.surface, in: Capsule())
                                            .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
                                        Button {
                                            if let v = Double(custom.replacingOccurrences(of: ",", with: ".")) {
                                                save(v, d); custom = ""
                                            }
                                        } label: {
                                            Text("Guardar").font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(Ink.text)
                                                .padding(.horizontal, 22).padding(.vertical, 13)
                                                .background(Ink.blue, in: Capsule())
                                        }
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
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Fechar")
                    Spacer()
                    Button { editing = true } label: {
                        Text("Editar").font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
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
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Ink.hairSoft, lineWidth: 1))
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
                    Divider().overlay(Ink.hair)
                }
            }
        }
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
            Text(d.link.isEmpty
                 ? "Preço manual: \(Fmt.eur(d.price)). Podes corrigir em Editar."
                 : "Preço do link: \(Fmt.eur(d.price)) — atualiza ao abrir a app. Corrigível em Editar.")
                .font(.system(size: 14)).foregroundStyle(Ink.dim)
        }
    }

    @ViewBuilder private func actionsSection(_ d: Dream) -> some View {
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
                    .background(Color.red.opacity(0.10), in: Capsule())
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
            .background(Ink.surface, in: Capsule())
            .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
        }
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
                VStack(alignment: .leading, spacing: 14) {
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
                        }
                        .buttonStyle(.plain)
                    }
                    if store.activeDreams.isEmpty {
                        Text("Sem sonhos ainda — o ritmo começa no primeiro.")
                            .font(.system(size: 14)).foregroundStyle(Ink.dim)
                    }
                }
                Spacer(minLength: 148)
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
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Ink.hairSoft, lineWidth: 1))
    }
}
