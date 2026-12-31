import SwiftUI
import UniformTypeIdentifiers

// [Dream] 5.0 — extrato global, marcos, partilha e revisão do ritmo.
// Os movimentos são a fonte de verdade; aqui veem-se, corrigem-se e
// apagam-se (com Desfazer), e o total acompanha na hora.

// MARK: - Marcos derivados dos movimentos

struct Milestone: Identifiable {
    var id: String { "\(dreamID)-\(percent)" }
    var dreamID: UUID
    var dreamName: String
    var percent: Int
    var date: Date
}

/// Cruzamentos de 25/50/75/100% reconstruídos moeda a moeda, por ordem
/// cronológica dos movimentos de cada sonho.
@MainActor func milestones(in store: Store) -> [Milestone] {
    var result: [Milestone] = []
    for dream in store.state.dreams where dream.target > 0 {
        var cumulative = 0.0
        var reached = Set<Int>()
        for tx in store.movements(for: dream.id).sorted(by: { $0.date < $1.date }) {
            cumulative += tx.amount
            for pct in [25, 50, 75, 100]
            where !reached.contains(pct) && cumulative >= dream.target * Double(pct) / 100 {
                reached.insert(pct)
                result.append(Milestone(dreamID: dream.id, dreamName: dream.name,
                                        percent: pct, date: tx.date))
            }
        }
    }
    return result.sorted { $0.date > $1.date }
}

// MARK: - Extrato global

enum StatementEntry: Identifiable {
    case movement(Tx)
    case milestone(Milestone)
    var id: String {
        switch self {
        case .movement(let tx): return "m-\(tx.id)"
        case .milestone(let m): return "k-\(m.id)"
        }
    }
    var date: Date {
        switch self {
        case .movement(let tx): return tx.date
        case .milestone(let m): return m.date
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: Store
    /// "all" | "milestones" | uuid do sonho
    @State private var filter = "all"
    @State private var editing: Tx? = nil

    private var entries: [StatementEntry] {
        let moves = store.movements
        let marks = milestones(in: store)
        switch filter {
        case "milestones":
            return marks.map { StatementEntry.milestone($0) }
        case "all":
            return (moves.map { StatementEntry.movement($0) }
                    + marks.map { StatementEntry.milestone($0) })
                .sorted { $0.date > $1.date }
        default:
            guard let id = UUID(uuidString: filter) else { return [] }
            return (moves.filter { $0.dreamID == id }.map { StatementEntry.movement($0) }
                    + marks.filter { $0.dreamID == id }.map { StatementEntry.milestone($0) })
                .sorted { $0.date > $1.date }
        }
    }

    private struct MonthGroup: Identifiable {
        var id: String { title }
        var title: String
        var entries: [StatementEntry]
    }

    private var months: [MonthGroup] {
        let grouped = Dictionary(grouping: entries) {
            Fmt.monthYear($0.date)
        }
        let titles = grouped.keys.sorted {
            (grouped[$0]?.first?.date ?? .distantPast)
                > (grouped[$1]?.first?.date ?? .distantPast)
        }
        return titles.map { MonthGroup(title: $0, entries: grouped[$0] ?? []) }
    }

    private var filteredTotal: Double {
        entries.reduce(0) { sum, entry in
            if case .movement(let tx) = entry { return sum + tx.amount }
            return sum
        }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip(L("Tudo"), value: "all")
                        chip(L("Marcos"), value: "milestones")
                        ForEach(store.state.dreams) { dream in
                            chip(dream.name, value: dream.id.uuidString)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowSeparator(.hidden)
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Total neste extrato"))
                        .font(.system(size: 14)).foregroundStyle(Ink.dim)
                        .fitLine(0.75).layoutPriority(1)
                    Spacer(minLength: 12)
                    CountUp(value: filteredTotal) { Fmt.eur($0) }
                        .font(.system(size: 20, weight: .bold)).foregroundStyle(Ink.text)
                        .fitLine(0.6)
                        .animation(.spring(response: 0.6, dampingFraction: 0.9),
                                   value: filteredTotal)
                }
                .listRowSeparator(.hidden)
            }
            if entries.isEmpty {
                Section {
                    Text(L("Ainda sem movimentos. Guarda o primeiro euro num sonho."))
                        .font(.system(size: 15)).foregroundStyle(Ink.dim)
                }
            }
            ForEach(months) { group in
                Section(group.title) {
                    ForEach(group.entries) { entry in
                        entryRow(entry)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .plainList()
        .navigationTitle(L("Histórico"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { tx in
            EditMovementView(tx: tx).environmentObject(store)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: filter)
    }

    @ViewBuilder
    private func entryRow(_ entry: StatementEntry) -> some View {
        if case .movement(let tx) = entry {
            MovementRow(tx: tx, dreamName: store.dream(tx.dreamID)?.name)
                .contentShape(Rectangle())
                .onTapGesture { editing = tx }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        store.deleteMovement(tx.id)
                    } label: { Label(L("Apagar"), systemImage: "trash") }
                    Button { editing = tx } label: {
                        Label(L("Editar"), systemImage: "pencil")
                    }.tint(Ink.blue)
                }
        } else if case .milestone(let mark) = entry {
            HStack(spacing: 10) {
                Image(systemName: mark.percent == 100
                      ? "checkmark.seal.fill" : "flag.fill")
                    .foregroundStyle(Ink.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Lf("%@ chegou a %d%%", mark.dreamName, mark.percent))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Ink.text)
                        .fitLine(0.7)
                    Text(Fmt.date(mark.date))
                        .font(.system(size: 13)).foregroundStyle(Ink.faint)
                        .fitLine(0.8)
                }
                .layoutPriority(1)
                Spacer(minLength: 12)
                Text("\(mark.percent)%")
                    .font(.mono(14, .bold)).foregroundStyle(Ink.blue)
                    .fitLine(0.8)
            }
            .padding(.vertical, 2)
            .accessibilityElement()
            .accessibilityLabel(Lf("%@ chegou a %d%%", mark.dreamName, mark.percent))
        }
    }

    private func chip(_ title: String, value: String) -> some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { filter = value }
        } label: {
            Text(title)
                .font(.system(size: 14, weight: filter == value ? .bold : .medium))
                .foregroundStyle(filter == value ? .white : Ink.text)
                .fitLine(0.8)
                .frame(maxWidth: 180)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(filter == value ? Ink.blue : Ink.surface, in: Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(filter == value ? [.isSelected] : [])
    }
}

struct MovementRow: View {
    var tx: Tx
    var dreamName: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tx.amount < 0 ? "minus.circle" : "plus.circle.fill")
                .foregroundStyle(tx.amount < 0 ? Ink.dim : Ink.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(tx.displayTitle)
                    .font(.system(size: 15)).foregroundStyle(Ink.text)
                    .fitLine(0.75)
                Text(dreamName.map { "\($0) · \(Fmt.date(tx.date))" } ?? Fmt.date(tx.date))
                    .font(.system(size: 13)).foregroundStyle(Ink.faint)
                    .fitLine(0.7)
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            Text(Fmt.signed(tx.amount))
                .font(.mono(15, .semibold))
                .foregroundStyle(tx.amount < 0 ? Ink.dim : Ink.blue)
                .monospacedDigit().fitLine(0.65)
        }
        .padding(.vertical, 2)
        .accessibilityElement()
        .accessibilityLabel("\(tx.displayTitle), \(Fmt.signed(tx.amount)), \(Fmt.date(tx.date))")
    }
}

// MARK: - Editar movimento

struct EditMovementView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var tx: Tx
    @State private var amountText = ""
    @State private var isWithdrawal = false
    @State private var date = Date()
    @State private var title = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var amount: Double {
        let value = Fmt.parseAmount(amountText)
        return isWithdrawal ? -abs(value) : abs(value)
    }
    private var valid: Bool { Fmt.parseAmount(amountText) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let name = store.dream(tx.dreamID)?.name {
                        InfoRow(label: L("Sonho"), value: name)
                    }
                    Picker(L("Tipo"), selection: $isWithdrawal) {
                        Text(L("Guardado")).tag(false)
                        Text(L("Retirado")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text(L("Valor"))
                        Spacer()
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(17, .bold))
                            .monospacedDigit()
                            .frame(minWidth: 72, idealWidth: 120, maxWidth: 120)
                            .focused($focused)
                        Text("€").foregroundStyle(Ink.dim)
                    }
                    DatePicker(L("Data"), selection: $date, displayedComponents: .date)
                        .environment(\.locale, Locale.current)
                    TextField(tx.displayTitle, text: $title)
                } footer: {
                    Text(L("Corrigir aqui corrige o total do sonho na hora."))
                }
                Section {
                    Button(L("Apagar movimento"), role: .destructive) {
                        store.deleteMovement(tx.id)
                        dismiss()
                    }
                }
            }
            .plainList()
            .background(Ink.bg)
            .navigationTitle(L("Editar movimento"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancelar")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Guardar")) {
                        let trimmed = title.trimmingCharacters(in: .whitespaces)
                        store.editMovement(tx.id, amount: amount, date: date,
                                           title: trimmed.isEmpty ? tx.title : trimmed)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!valid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Feito")) { focused = false }.fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                amountText = Fmt.amountText(abs(tx.amount))
                isWithdrawal = tx.amount < 0
                date = tx.date
                title = tx.title.hasPrefix("__") ? "" : tx.title
            }
        }
        .tint(Ink.blue)
    }
}

// MARK: - Partilhar sonho / progresso (folha nativa, texto + imagem)

struct ShareCardImage: Transferable {
    var png: Data
    static var transferRepresentation: some TransferRepresentation {
        // Export-only: a forma é exportedContentType. A forma
        // contentType exige também o closure importing: — sem ele
        // não compila (provável causa da falha do run29).
        DataRepresentation(exportedContentType: .png) { $0.png }
    }
}

/// Cartão sério, gravado: preto, branco, azul, marcas do cofre.
struct DreamShareCard: View {
    var dream: Dream
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 4) {
                Text("[").foregroundStyle(.white)
                Circle().fill(Ink.blue).frame(width: 11, height: 11)
                Text("]").foregroundStyle(.white)
                Spacer()
                Text("[Dream]").font(.mono(13, .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .font(.system(size: 26, weight: .bold))
            Spacer()
            Text(dream.name)
                .font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(Int((dream.progress * 100).rounded()))%")
                    .font(.mono(44, .bold)).foregroundStyle(Ink.blue)
                Text(Lf("%@ de %@", Fmt.eur(dream.saved), Fmt.eur(dream.target)))
                    .font(.system(size: 16)).foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit().fitLine(0.6).layoutPriority(1)
            }
            DreamProgress(progress: dream.progress, height: 6, showMilestones: true, onDark: true)
            Text(dream.done ? L("Conquistado") : Lf("Faltam %@", Fmt.eur(dream.remaining)))
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .monospacedDigit()
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .leading)
        .background(Color.black)
    }
}

@MainActor
func renderShareCard(_ dream: Dream) -> ShareCardImage? {
    let renderer = ImageRenderer(content: DreamShareCard(dream: dream))
    renderer.scale = 3
    guard let image = renderer.uiImage, let png = image.pngData() else { return nil }
    return ShareCardImage(png: png)
}

func shareText(for dream: Dream) -> String {
    if dream.done {
        return Lf("Conquistei %@: %@ guardados. [Dream]", dream.name, Fmt.eur(dream.saved))
    }
    return Lf("Estou a %d%% de %@: %@ de %@. Faltam %@. [Dream]",
              Int((dream.progress * 100).rounded()), dream.name,
              Fmt.eur(dream.saved), Fmt.eur(dream.target), Fmt.eur(dream.remaining))
}

// MARK: - Revisão do ritmo

struct RhythmReviewView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var text: String? = nil
    private var aggregates: RhythmAggregates { store.rhythmAggregates() }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let text {
                        Text(text)
                            .font(.system(size: 16)).foregroundStyle(Ink.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 4)
                    } else {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(L("A rever o teu ritmo…")).foregroundStyle(Ink.dim)
                        }
                    }
                }
                Section(L("Os números")) {
                    InfoRow(label: L("Total guardado"), value: Fmt.eur(aggregates.totalSaved))
                    InfoRow(label: L("Objetivo total"), value: Fmt.eur(aggregates.totalTarget))
                    InfoRow(label: L("Guardado por semana"), value: Fmt.eur(aggregates.weeklyRate))
                    InfoRow(label: L("Movimentos (28 dias)"), value: "\(aggregates.movementsLast28Days)")
                    InfoRow(label: L("Semanas a guardar (8)"), value: "\(aggregates.weeksWithSaving)")
                }
            }
            .listStyle(.insetGrouped)
            .plainList()
            .navigationTitle(L("Revisão do ritmo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Feito")) { dismiss() }.fontWeight(.semibold)
                }
            }
            .task {
                let result = await store.rhythmReview()
                withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
                    text = result.text
                }
            }
        }
        .tint(Ink.blue)
    }
}
