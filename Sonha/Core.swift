import Foundation
import Security
import SwiftUI
import UserNotifications

// MARK: - Modelos

enum DreamCategory: String, Codable, CaseIterable, Identifiable {
    case tecnologia = "Tecnologia", viagem = "Viagem", casa = "Casa"
    case musica = "Música", moda = "Moda", experiencia = "Experiência", outro = "Outro"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .tecnologia: return "laptopcomputer"
        case .viagem: return "airplane"
        case .casa: return "house"
        case .musica: return "music.note"
        case .moda: return "tshirt"
        case .experiencia: return "sparkles"
        case .outro: return "bookmark"
        }
    }
}

enum Rounding: String, Codable, CaseIterable, Identifiable {
    case none = "Sem arredondar", euro = "Euro inteiro", five = "Múltiplo de 5"
    case ten = "Múltiplo de 10", up = "Sempre para cima"
    var id: String { rawValue }
    func apply(_ v: Double) -> Double {
        switch self {
        case .none: return v
        case .euro: return v.rounded()
        case .five: return (v / 5).rounded() * 5
        case .ten: return (v / 10).rounded() * 10
        case .up: return ceil(v)
        }
    }
}

struct PricePoint: Codable, Identifiable, Hashable {
    var id = UUID(); var date: Date; var price: Double
}

struct Dream: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var price: Double
    var saved: Double = 0
    var category: DreamCategory = .outro
    var link: String = ""
    var imageURL: String = ""
    var imageData: Data? = nil
    var priority: Int = 0
    var weeklyGoal: Double = 0
    var rounding: Rounding = .none
    var archived: Bool = false
    var createdAt: Date = Date()
    var priceHistory: [PricePoint] = []
    // Evidência do preço verificado (3.2). Opcionais: backups antigos
    // sem estes campos continuam a descodificar (decodeIfPresent).
    var priceSource: String? = nil       // ex.: "json-ld", "xkiro-ai"
    var priceEvidence: String? = nil     // excerto da página que prova o preço
    var priceRulePattern: String? = nil  // regex guardada p/ /price/watch
    var priceRuleFlags: String? = nil
    var hasPriceEvidence: Bool {
        !(priceEvidence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
    var hasPriceRule: Bool {
        !(priceRulePattern?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
    var target: Double { rounding.apply(price) }
    var progress: Double { target > 0 ? min(1, saved / target) : 0 }
    var remaining: Double { max(0, target - saved) }
    var done: Bool { remaining <= 0 && target > 0 }
}

enum TxKind: String, Codable { case expense, income, save, recurring }

/// Um movimento é a fonte de verdade (event-sourcing-lite, 5.0):
/// `Dream.saved` é só uma projeção recalculada da soma dos movimentos.
/// `amount` pode ser negativo (correção / retirar). Título vazio ou
/// sentinela "__…" é renderizado no idioma do sistema, nunca guardado
/// já traduzido — assim o histórico não vaza português noutro idioma.
struct Tx: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date = Date()
    var title: String
    var amount: Double
    var kind: TxKind
    var category: String = "Outro"
    var dreamID: UUID? = nil
    var note: String = ""
    var editedAt: Date? = nil
    var origin: String = "manual"   // manual | opening | correction | recurring | roundup
    var displayTitle: String {
        switch title {
        case "", "__save", "Contribuição": return L("Contribuição")
        case "__opening": return L("Valor inicial")
        case "__correction": return L("Correção")
        case "__recurring", "Contribuição recorrente": return L("Contribuição automática")
        default: return title
        }
    }
    init(id: UUID = UUID(), date: Date = Date(), title: String, amount: Double,
         kind: TxKind, category: String = "Outro", dreamID: UUID? = nil,
         note: String = "", editedAt: Date? = nil, origin: String = "manual") {
        self.id = id; self.date = date; self.title = title; self.amount = amount
        self.kind = kind; self.category = category; self.dreamID = dreamID
        self.note = note; self.editedAt = editedAt; self.origin = origin
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        kind = try c.decodeIfPresent(TxKind.self, forKey: .kind) ?? .save
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Outro"
        dreamID = try c.decodeIfPresent(UUID.self, forKey: .dreamID)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        editedAt = try c.decodeIfPresent(Date.self, forKey: .editedAt)
        origin = try c.decodeIfPresent(String.self, forKey: .origin) ?? "manual"
    }
}
typealias Movement = Tx

struct Recurring: Codable, Identifiable, Hashable {
    var id = UUID(); var dreamID: UUID; var amount: Double
    var everyDays: Int = 7; var next: Date = Date(); var active: Bool = true
}

struct AppState: Codable {
    var dreams: [Dream] = []
    var txs: [Tx] = []              // movimentos (fonte de verdade)
    var recurring: [Recurring] = []
    var monthlyBudget: Double = 0
    var weeklyGoal: Double = 0
    var roundUpEnabled: Bool = false
    var notificationsEnabled: Bool = false
    var priceAlertsEnabled: Bool = true
    var syncID: String = ""
    var syncKey: String = ""
    var lastSync: Date? = nil
    var schemaVersion: Int = 5
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dreams = try c.decodeIfPresent([Dream].self, forKey: .dreams) ?? []
        txs = try c.decodeIfPresent([Tx].self, forKey: .txs) ?? []
        recurring = try c.decodeIfPresent([Recurring].self, forKey: .recurring) ?? []
        monthlyBudget = try c.decodeIfPresent(Double.self, forKey: .monthlyBudget) ?? 0
        weeklyGoal = try c.decodeIfPresent(Double.self, forKey: .weeklyGoal) ?? 0
        roundUpEnabled = try c.decodeIfPresent(Bool.self, forKey: .roundUpEnabled) ?? false
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? false
        priceAlertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .priceAlertsEnabled) ?? true
        syncID = try c.decodeIfPresent(String.self, forKey: .syncID) ?? ""
        syncKey = try c.decodeIfPresent(String.self, forKey: .syncKey) ?? ""
        lastSync = try c.decodeIfPresent(Date.self, forKey: .lastSync)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 4
    }
}


// MARK: - OTA config (Cloudflare /config, sem IPA novo)
// Coisas simples mudam no servidor e chegam ao abrir o app: modelo da IA,
// flags de UI, cor de destaque, textos, aviso. Código nativo Swift NÃO
// muda por OTA (limite do iOS) — feature nova continua a precisar de IPA.
struct RemoteConfig: Codable, Equatable {
    struct AI: Codable, Equatable { var model: String = "qwen/qwen3-omni-flash:free" }
    struct UI: Codable, Equatable {
        var accentHex: String = "#2979FF"
        var showWhisper: Bool = true
        var showNextMilestone: Bool = true
    }
    struct Messages: Codable, Equatable {
        var updateNotice: String = ""
        var emptyDreams: String = "Imagine it yours."
    }
    var configVersion: Int = 1
    var ai = AI(); var ui = UI(); var messages = Messages()
    var minAppVersion: String = "3.3"
    // Decode tolerante: campos novos no servidor não partem apps antigos.
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configVersion = try c.decodeIfPresent(Int.self, forKey: .configVersion) ?? 1
        ai = try c.decodeIfPresent(AI.self, forKey: .ai) ?? AI()
        ui = try c.decodeIfPresent(UI.self, forKey: .ui) ?? UI()
        messages = try c.decodeIfPresent(Messages.self, forKey: .messages) ?? Messages()
        minAppVersion = try c.decodeIfPresent(String.self, forKey: .minAppVersion) ?? "3.3"
    }
}
extension RemoteConfig.AI {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? "qwen/qwen3-omni-flash:free"
    }
}
extension RemoteConfig.UI {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#2979FF"
        showWhisper = try c.decodeIfPresent(Bool.self, forKey: .showWhisper) ?? true
        showNextMilestone = try c.decodeIfPresent(Bool.self, forKey: .showNextMilestone) ?? true
    }
}
extension RemoteConfig.Messages {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        updateNotice = try c.decodeIfPresent(String.self, forKey: .updateNotice) ?? ""
        emptyDreams = try c.decodeIfPresent(String.self, forKey: .emptyDreams) ?? "Imagine it yours."
    }
}

// MARK: - Formatação

enum Fmt {
    /// Moeda e datas pelo locale do sistema. Os valores são em euros;
    /// o locale decide símbolo, posição, decimais e formato da data.
    static var locale: Locale { Locale.current }
    static func eur(_ v: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .currency
        f.currencyCode = "EUR"; f.locale = locale
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f €", v)
    }
    static func signed(_ v: Double) -> String {
        (v < 0 ? "−" : "+") + eur(abs(v))
    }
    static func date(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = locale
        f.setLocalizedDateFormatFromTemplate("dMMMyyyy")
        return f.string(from: d)
    }
    static func monthYear(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = locale
        f.setLocalizedDateFormatFromTemplate("MMMMyyyy")
        return f.string(from: d).capitalized(with: locale)
    }
    static func shortDate(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = locale
        f.setLocalizedDateFormatFromTemplate("dMMM")
        return f.string(from: d)
    }
    /// "12,50" / "12.50" / "1 234,56" -> Double, pelo separador do locale.
    static func parseAmount(_ text: String) -> Double {
        var t = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "€", with: "")
        let dec = locale.decimalSeparator ?? ","
        let grp = locale.groupingSeparator ?? "."
        if dec != "." { t = t.replacingOccurrences(of: grp, with: "")
                              .replacingOccurrences(of: dec, with: ".") }
        else { t = t.replacingOccurrences(of: ",", with: "") }
        return Double(t) ?? 0
    }
    static func amountText(_ v: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = locale
        f.minimumFractionDigits = 2; f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v)
    }
}

// MARK: - Store (persistência real, JSON atómico + widget + sync)

@MainActor
final class Store: ObservableObject {
    @Published var state = AppState() { didSet { save() } }
    @Published var toast: String? = nil
    @Published var toastUndo: (() -> Void)? = nil
    private var toastToken = 0
    @Published var config = RemoteConfig()
    private var loading = false
    private let file: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("sonha-state.json")
    }()

    init() {
        if let data = UserDefaults.standard.data(forKey: "sonha-ota-config"),
           let c = try? JSONDecoder().decode(RemoteConfig.self, from: data) {
            config = c
            UserDefaults.standard.set(c.ui.accentHex, forKey: "sonha-accent-hex")
        }
        loading = true
        if let data = try? Data(contentsOf: file),
           let s = try? JSONDecoder().decode(AppState.self, from: data) {
            state = s
        }
        loading = false
        migrateToMovements()
        applyDueRecurring()
        publishWidget()
    }

    private func save() {
        guard !loading else { return }
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: file, options: .atomic)
        }
        publishWidget()
    }

    private func publishWidget() {
        let top = activeDreams.first
        let d = UserDefaults(suiteName: "group.com.kyoto.sonha")
        d?.set(top?.name ?? "[Dream]", forKey: "widget.name")
        d?.set(top?.progress ?? 0, forKey: "widget.progress")
        d?.set(top.map { Fmt.eur($0.remaining) } ?? "", forKey: "widget.remaining")
    }

    /// OTA: busca /config, guarda cache e aplica (flags/cor/textos/modelo).
    func refreshConfig() async {
        guard let url = URL(string: PriceService.apiBase + "/config") else { return }
        var req = URLRequest(url: url); req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let c = try? JSONDecoder().decode(RemoteConfig.self, from: data)
        else { return }
        config = c
        UserDefaults.standard.set(data, forKey: "sonha-ota-config")
        UserDefaults.standard.set(c.ui.accentHex, forKey: "sonha-accent-hex")
        if !c.messages.updateNotice.isEmpty { show(c.messages.updateNotice) }
    }

    var activeDreams: [Dream] {
        state.dreams.filter { !$0.archived }
            .sorted { ($0.priority, $0.createdAt) < ($1.priority, $1.createdAt) }
    }
    /// Total certo: soma dos movimentos dos sonhos ativos, nunca um cache.
    var totalSaved: Double {
        let ids = Set(activeDreams.map { $0.id })
        return state.txs.filter { $0.kind == .save && $0.dreamID.map(ids.contains) == true }
            .reduce(0) { $0 + $1.amount }
    }
    func savedFromMovements(_ dreamID: UUID) -> Double {
        state.txs.filter { $0.kind == .save && $0.dreamID == dreamID }
            .reduce(0) { $0 + $1.amount }
    }
    var movements: [Tx] { state.txs.filter { $0.kind == .save }
        .sorted { $0.date > $1.date } }
    func movements(for dreamID: UUID) -> [Tx] {
        movements.filter { $0.dreamID == dreamID }
    }

    /// Migração 4.x -> 5.0, idempotente. Para cada sonho: se o `saved`
    /// antigo é maior que a soma dos movimentos, nasce um movimento de
    /// abertura com a diferença (datado da criação); se os movimentos
    /// somam mais, eles ganham. Depois, `saved` = projeção exata.
    /// Títulos PT conhecidos viram sentinelas (sem vazamento de idioma).
    func migrateToMovements() {
        var next = state
        let known: [String: String] = [
            "Contribuição": "__save", "Contribuição recorrente": "__recurring",
            "Valor inicial": "__opening", "Correção": "__correction"]
        for i in next.txs.indices {
            if let mapped = known[next.txs[i].title] { next.txs[i].title = mapped }
            if next.txs[i].title.hasPrefix("Troco de ") {
                next.txs[i].title = "__save"; next.txs[i].origin = "roundup"
            }
        }
        for i in next.dreams.indices {
            let d = next.dreams[i]
            let sum = next.txs.filter { $0.kind == .save && $0.dreamID == d.id }
                .reduce(0) { $0 + $1.amount }
            let diff = (d.saved - sum)
            if diff > 0.004 {
                next.txs.append(Tx(date: d.createdAt, title: "__opening",
                                   amount: diff, kind: .save, dreamID: d.id,
                                   origin: "opening"))
                next.dreams[i].saved = sum + diff
            } else {
                next.dreams[i].saved = max(0, sum)
            }
        }
        next.txs.sort { $0.date > $1.date }
        next.schemaVersion = 5
        if next.dreams.map({ $0.saved }) != state.dreams.map({ $0.saved })
            || next.txs.count != state.txs.count || state.schemaVersion != 5 {
            state = next
        }
    }

    /// Recalcula a projeção de um sonho a partir dos movimentos.
    private func reproject(_ dreamID: UUID?) {
        guard let dreamID, let i = state.dreams.firstIndex(where: { $0.id == dreamID })
        else { return }
        state.dreams[i].saved = max(0, savedFromMovements(dreamID))
    }
    var totalTarget: Double { activeDreams.reduce(0) { $0 + $1.target } }

    func dream(_ id: UUID?) -> Dream? { state.dreams.first { $0.id == id } }

    func addDream(_ d: Dream) {
        var d = d
        if d.priceHistory.isEmpty, d.price > 0 {
            d.priceHistory = [PricePoint(date: Date(), price: d.price)]
        }
        let opening = d.saved
        d.saved = 0
        state.dreams.append(d)
        if opening > 0.004 {
            state.txs.insert(Tx(title: "__opening", amount: opening, kind: .save,
                                dreamID: d.id, origin: "opening"), at: 0)
            reproject(d.id)
        }
        show(Lf("Sonho guardado — %@", d.name))
    }
    /// Editar um sonho: se o valor guardado mudou à mão, a diferença vira
    /// um movimento de correção — os movimentos continuam a verdade.
    func updateDream(_ d: Dream) {
        guard let i = state.dreams.firstIndex(where: { $0.id == d.id }) else { return }
        var d = d
        let current = savedFromMovements(d.id)
        let diff = d.saved - current
        d.saved = current
        state.dreams[i] = d
        if abs(diff) > 0.004 {
            state.txs.insert(Tx(title: "__correction", amount: diff, kind: .save,
                                dreamID: d.id, origin: "correction"), at: 0)
            reproject(d.id)
        }
    }
    func deleteDream(_ id: UUID) {
        guard let dream = dream(id) else { return }
        let removedMovements = state.txs.filter { $0.dreamID == id }
        let removedRecurring = state.recurring.filter { $0.dreamID == id }
        state.dreams.removeAll { $0.id == id }
        state.txs.removeAll { $0.dreamID == id }
        state.recurring.removeAll { $0.dreamID == id }
        show(Lf("Apagado — %@", dream.name), undo: { [weak self] in
            guard let self else { return }
            self.state.dreams.append(dream)
            self.state.txs.append(contentsOf: removedMovements)
            self.state.recurring.append(contentsOf: removedRecurring)
            self.state.txs.sort { $0.date > $1.date }
            self.reproject(id)
        })
    }
    func movePriority(_ id: UUID, up: Bool) {
        var list = activeDreams
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        let j = up ? i - 1 : i + 1
        guard list.indices.contains(j) else { return }
        list.swapAt(i, j)
        for (idx, d) in list.enumerated() {
            if let k = state.dreams.firstIndex(where: { $0.id == d.id }) {
                state.dreams[k].priority = idx
            }
        }
    }

    @discardableResult
    func contribute(_ amount: Double, to dreamID: UUID,
                    title: String = "__save", origin: String = "manual") -> Tx? {
        guard amount != 0, dream(dreamID) != nil else { return nil }
        let before = dream(dreamID)
        let tx = Tx(title: title, amount: amount, kind: .save,
                    dreamID: dreamID, origin: origin)
        state.txs.insert(tx, at: 0)
        reproject(dreamID)
        guard let now = dream(dreamID) else { return tx }
        let crossed = [25, 50, 75, 100].first {
            (before?.progress ?? 0) * 100 < Double($0) && now.progress * 100 >= Double($0)
        }
        if now.done {
            show(Lf("Conquistado — %@", now.name), undo: { [weak self] in
                self?.deleteMovement(tx.id, announce: false)
            })
        } else if let crossed {
            show(Lf("%@ chegou a %d%%", now.name, crossed), undo: { [weak self] in
                self?.deleteMovement(tx.id, announce: false)
            })
        } else {
            show(Lf("%@ para %@", Fmt.signed(amount), now.name), undo: { [weak self] in
                self?.deleteMovement(tx.id, announce: false)
            })
        }
        notifyProgress(now)
        return tx
    }

    func record(_ tx: Tx) {
        state.txs.insert(tx, at: 0)
        if tx.kind == .save { reproject(tx.dreamID) }
        if tx.kind == .expense, state.roundUpEnabled,
           let top = activeDreams.first(where: { !$0.done }) {
            let troco = ceil(tx.amount) - tx.amount
            if troco > 0.001 {
                contribute(troco, to: top.id, title: "__save", origin: "roundup")
                return
            }
        }
        show(Lf("Registado — %@", Fmt.eur(tx.amount)), undo: { [weak self] in
            self?.deleteMovement(tx.id, announce: false)
        })
    }

    /// Editar um movimento corrige o total na hora (projeção recalculada).
    func editMovement(_ id: UUID, amount: Double, date: Date, title: String) {
        guard let i = state.txs.firstIndex(where: { $0.id == id }) else { return }
        let old = state.txs[i]
        state.txs[i].amount = amount
        state.txs[i].date = date
        state.txs[i].title = title
        state.txs[i].editedAt = Date()
        state.txs.sort { $0.date > $1.date }
        reproject(old.dreamID)
        show(L("Movimento corrigido"), undo: { [weak self] in
            guard let self, let j = self.state.txs.firstIndex(where: { $0.id == id })
            else { return }
            self.state.txs[j] = old
            self.state.txs.sort { $0.date > $1.date }
            self.reproject(old.dreamID)
        })
    }

    func deleteMovement(_ id: UUID, announce: Bool = true) {
        guard let tx = state.txs.first(where: { $0.id == id }) else { return }
        state.txs.removeAll { $0.id == id }
        reproject(tx.dreamID)
        if announce {
            show(Lf("Movimento apagado — %@", Fmt.signed(tx.amount)),
                 undo: { [weak self] in
                    guard let self else { return }
                    self.state.txs.append(tx)
                    self.state.txs.sort { $0.date > $1.date }
                    self.reproject(tx.dreamID)
                 })
        }
    }
    func deleteTx(_ id: UUID) { deleteMovement(id) }

    /// Ritmo real de poupança (últimos 28 dias) → previsão honesta.
    func weeklyRate(for dreamID: UUID? = nil) -> Double {
        let cutoff = Date().addingTimeInterval(-28 * 86400)
        let sum = state.txs.filter {
            $0.kind == .save && $0.date >= cutoff && (dreamID == nil || $0.dreamID == dreamID)
        }.reduce(0) { $0 + $1.amount }
        return sum / 4
    }
    func forecast(_ d: Dream) -> Date? {
        if d.done { return Date() }
        let rate = weeklyRate(for: d.id)
        let weekly = rate > 0 ? rate : d.weeklyGoal
        guard weekly > 0 else { return nil }
        return Date().addingTimeInterval(d.remaining / weekly * 7 * 86400)
    }

    private func applyDueRecurring() {
        for r in state.recurring where r.active && r.next <= Date() {
            contribute(r.amount, to: r.dreamID, title: "__recurring", origin: "recurring")
            if let i = state.recurring.firstIndex(where: { $0.id == r.id }) {
                var next = r.next
                while next <= Date() { next = next.addingTimeInterval(Double(r.everyDays) * 86400) }
                state.recurring[i].next = next
            }
        }
    }

    func show(_ msg: String, undo: (() -> Void)? = nil) {
        toastToken += 1
        let token = toastToken
        toast = msg
        toastUndo = undo
        Task {
            try? await Task.sleep(nanoseconds: undo == nil ? 2_600_000_000 : 5_000_000_000)
            if toastToken == token { toast = nil; toastUndo = nil }
        }
    }
    func performUndo() {
        let action = toastUndo
        toastToken += 1
        toast = nil; toastUndo = nil
        action?()
    }
    func dismissToast() {
        toastToken += 1
        toast = nil; toastUndo = nil
    }

    // Notificações de progresso / queda de preço
    func requestNotifications() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
                Task { @MainActor in self.state.notificationsEnabled = ok }
            }
    }
    private func notify(title: String, body: String) {
        guard state.notificationsEnabled else { return }
        let c = UNMutableNotificationContent(); c.title = title; c.body = body; c.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
    private func notifyProgress(_ d: Dream) {
        let pct = Int(d.progress * 100)
        if [25, 50, 75, 100].contains(pct) {
            notify(title: "\(d.name): \(pct)%", body: Lf("Faltam %@.", Fmt.eur(d.remaining)))
        }
    }
    func priceDropped(_ d: Dream, from old: Double, to new: Double) {
        guard state.priceAlertsEnabled else { return }
        notify(title: Lf("O preço desceu — %@", d.name),
               body: Lf("De %@ para %@.", Fmt.eur(old), Fmt.eur(new)))
    }

    // Backup / restauro
    func exportJSON() -> String {
        (try? JSONEncoder().encode(state)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    func importJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8),
              let s = try? JSONDecoder().decode(AppState.self, from: data) else { return false }
        state = s; migrateToMovements(); show(L("Os teus sonhos voltaram")); return true
    }
    func exportCSV() -> String {
        var rows = ["date,title,amount,dream"]
        for t in state.txs {
            let dreamName = dream(t.dreamID)?.name ?? ""
            rows.append("\(ISO8601DateFormatter().string(from: t.date)),\"\(t.displayTitle)\",\(t.amount),\"\(dreamName)\"")
        }
        return rows.joined(separator: "\n")
    }
}

// MARK: - Preço real por link (só backend, só com evidência — 3.2)
//
// Regra de ouro: NUNCA inventar preço. Não há fallback direto nem regex
// sobre HTML no cliente (era o bug: qualquer "price"/primeiro € virava preço).
// 1) POST /price (leitura estrita no backend);
// 2) se falhar ou vier sem evidência e houver key Xkiro no Keychain,
//    POST /price/ai com header X-Xkiro-Key (modelos só :free no backend);
// 3) preço só é aceite com verified == true E evidence não-vazia.
// Sem isso: price = nil e o utilizador escreve à mão.

struct FetchedProduct {
    var title: String = ""
    var imageURL: String = ""
    var price: Double? = nil
    var verified: Bool = false
    var source: String? = nil
    var evidence: String? = nil
    var rulePattern: String? = nil
    var ruleFlags: String? = nil
    var aiAttempted: Bool = false
    var hasVerifiedPrice: Bool {
        verified && (price ?? 0) > 0
            && !(evidence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
}

/// Rótulo curto e honesto da fonte, para o chip de evidência.
func priceSourceLabel(_ source: String?) -> String {
    let raw = (source ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let s = raw.lowercased()
    if s.contains("json") { return L("loja") }
    if s.contains("xkiro") || s.contains(":free") || s.contains("llm")
        || s == "ai" || s == "ia" || s.hasPrefix("ai-") || s.hasPrefix("ai_")
        || s.hasPrefix("ia-") || s.hasPrefix("ia_") { return L("loja") }
    if s.contains("microdata") { return L("loja") }
    if s.contains("meta") || s.contains("opengraph") || s.contains("og:") { return L("loja") }
    return L("loja")
}

enum PriceService {
    static let apiBase = "https://sonha-api.lembre-pan.workers.dev"

    /// Criar/editar: /price estrito → (sem evidência + key guardada) /price/ai.
    static func fetch(urlString: String) async throws -> FetchedProduct {
        var strict: FetchedProduct? = nil
        var strictError: Error? = nil
        do { strict = try await post("/price", body: ["url": urlString], timeout: 20) }
        catch { strictError = error }
        if let strict, strict.hasVerifiedPrice { return strict }

        if let key = XkiroKeychain.load(), !key.isEmpty {
            if var ai = try? await post("/price/ai", body: ["url": urlString],
                                        headers: ["X-Xkiro-Key": key], timeout: 45) {
                ai.aiAttempted = true
                if ai.hasVerifiedPrice {
                    if ai.title.isEmpty { ai.title = strict?.title ?? "" }
                    if ai.imageURL.isEmpty { ai.imageURL = strict?.imageURL ?? "" }
                    return ai
                }
                var merged = strict ?? ai
                merged.aiAttempted = true
                if merged.title.isEmpty { merged.title = ai.title }
                if merged.imageURL.isEmpty { merged.imageURL = ai.imageURL }
                return merged // price nil: sem evidência, manual
            }
            if var strict { strict.aiAttempted = true; return strict }
            throw strictError ?? URLError(.badServerResponse)
        }
        if let strict { return strict } // price nil se sem evidência
        throw strictError ?? URLError(.badServerResponse)
    }

    /// Refresh ao abrir: /price/watch com a regra guardada, senão /price.
    /// Sem IA aqui (não gastar chamadas em background) e sem fallback direto.
    /// Quem chama só atualiza se hasVerifiedPrice.
    static func refresh(urlString: String, rulePattern: String?,
                        ruleFlags: String?) async throws -> FetchedProduct {
        if let pattern = rulePattern?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pattern.isEmpty {
            // rule{pattern,flags} + pattern/flags top-level: compatível
            // com as duas leituras do contrato, campos extra são ignorados.
            return try await post("/price/watch",
                                  body: ["url": urlString,
                                         "rule": ["pattern": pattern,
                                                  "flags": ruleFlags ?? ""],
                                         "pattern": pattern,
                                         "flags": ruleFlags ?? ""],
                                  timeout: 20)
        }
        return try await post("/price", body: ["url": urlString], timeout: 20)
    }

    private static func post(_ path: String, body: [String: Any],
                             headers: [String: String] = [:],
                             timeout: TimeInterval) async throws -> FetchedProduct {
        var req = URLRequest(url: URL(string: apiBase + path)!)
        req.httpMethod = "POST"; req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw URLError(.badServerResponse) }
        return decode(obj)
    }

    /// Descodificação tolerante a nomes de campos, estrita na aceitação:
    /// sem verified + evidence + preço > 0, preço/fonte/evidência/regra
    /// são descartados (nada de meia-verdade guardada).
    private static func decode(_ obj: [String: Any]) -> FetchedProduct {
        var o = obj
        if o["price"] == nil, o["title"] == nil {
            if let inner = o["data"] as? [String: Any] { o = inner }
            else if let inner = o["product"] as? [String: Any] { o = inner }
            else if let inner = o["result"] as? [String: Any] { o = inner }
        }
        func str(_ keys: [String]) -> String? {
            for k in keys {
                if let v = o[k] as? String,
                   !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return v }
                if let d = o[k] as? [String: Any] {
                    for sub in ["type", "name", "text", "snippet", "quote"] {
                        if let v = d[sub] as? String, !v.isEmpty { return v }
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: d),
                       let v = String(data: data, encoding: .utf8) { return v }
                }
                if let a = o[k] as? [Any], !a.isEmpty,
                   let data = try? JSONSerialization.data(withJSONObject: a),
                   let v = String(data: data, encoding: .utf8) { return v }
            }
            return nil
        }
        var price: Double? = nil
        if let n = o["price"] as? NSNumber { price = n.doubleValue }
        else if let t = o["price"] as? String {
            price = Double(t.replacingOccurrences(of: "€", with: "")
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: ",", with: "."))
        }
        var verified = false
        if let b = o["verified"] as? Bool { verified = b }
        else if let t = o["verified"] as? String { verified = t.lowercased() == "true" }
        else if let n = o["verified"] as? NSNumber { verified = n.boolValue }

        var rulePattern = str(["priceRulePattern", "rulePattern", "pattern"])
        var ruleFlags = str(["priceRuleFlags", "ruleFlags", "flags"])
        if let rule = o["rule"] as? [String: Any] {
            if rulePattern == nil {
                rulePattern = (rule["pattern"] as? String) ?? (rule["regex"] as? String)
            }
            if ruleFlags == nil { ruleFlags = rule["flags"] as? String }
        } else if rulePattern == nil, let rule = o["rule"] as? String {
            rulePattern = rule
        }
        // Flags podem vir como array ["i","m"] — normaliza para "im".
        if let f = ruleFlags, f.hasPrefix("["),
           let data = f.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String] {
            ruleFlags = arr.joined()
        }
        // Regra inválida ou gigante não se guarda (preço verificado fica).
        if let pattern = rulePattern,
           pattern.count > 4000 || !isValidRegex(pattern, flags: ruleFlags ?? "") {
            rulePattern = nil; ruleFlags = nil
        }

        var p = FetchedProduct(
            title: str(["title", "name", "productTitle"]) ?? "",
            imageURL: str(["imageURL", "imageUrl", "image", "ogImage"]) ?? "",
            price: price,
            verified: verified,
            source: str(["priceSource", "source", "method", "origin"])
                .map { String($0.prefix(80)) },
            evidence: str(["priceEvidence", "evidence", "evidenceText", "snippet", "quote"])
                .map { String($0.prefix(500)) },
            rulePattern: rulePattern,
            ruleFlags: ruleFlags)
        if !p.hasVerifiedPrice {
            p.price = nil; p.verified = false
            p.source = nil; p.evidence = nil
            p.rulePattern = nil; p.ruleFlags = nil
        }
        return p
    }

    private static func isValidRegex(_ pattern: String, flags: String) -> Bool {
        var options: NSRegularExpression.Options = []
        if flags.contains("i") { options.insert(.caseInsensitive) }
        if flags.contains("m") { options.insert(.anchorsMatchLines) }
        if flags.contains("s") { options.insert(.dotMatchesLineSeparators) }
        if flags.contains("x") { options.insert(.allowCommentsAndWhitespace) }
        return (try? NSRegularExpression(pattern: pattern, options: options)) != nil
    }
}

// MARK: - Key Xkiro (SÓ Keychain deste iPhone — nunca IPA/repo/backup/sync)

enum XkiroKeychain {
    private static let service = "com.kyoto.sonha.xkiro"
    private static let account = "xkiro-api-key"

    @discardableResult
    static func save(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(trimmed.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else { return nil }
        return key
    }

    static var hasKey: Bool { load() != nil }

    @discardableResult
    static func delete() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

// MARK: - Sync Cloudflare (backup cifrado por chave do utilizador)

enum SyncService {
    static func push(state: AppState) async throws {
        var req = URLRequest(url: URL(string: PriceService.apiBase + "/sync/" + state.syncID)!)
        req.httpMethod = "PUT"; req.timeoutInterval = 25
        req.setValue(state.syncKey, forHTTPHeaderField: "X-Sonha-Key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(state)
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    }
    static func pull(id: String, key: String) async throws -> AppState {
        var req = URLRequest(url: URL(string: PriceService.apiBase + "/sync/" + id)!)
        req.setValue(key, forHTTPHeaderField: "X-Sonha-Key"); req.timeoutInterval = 25
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(AppState.self, from: data)
    }
}

// MARK: - Revisão do ritmo (agregados, cache, alternativa local)
//
// Contrato com o backend (parent integra): POST /ai/review
//   body: { "locale": "pt-PT", "aggregates": { ... só números ... } }
//   header opcional: X-Xkiro-Key (Keychain, como /price/ai)
//   200: { "text": "..." }  (também aceita review/summary/message)
// Nunca vão nomes de sonhos, títulos de movimentos nem links — só
// agregados. Sem rede/sem resposta: texto local determinístico dos
// mesmos agregados. Cache por hash dos agregados+locale+dia.

struct RhythmAggregates: Codable, Equatable {
    var activeDreams: Int
    var achievedDreams: Int
    var totalSaved: Double
    var totalTarget: Double
    var overallPercent: Int
    var savedLast7Days: Double
    var savedLast28Days: Double
    var weeklyRate: Double
    var movementsLast28Days: Int
    var bestWeekSaved: Double
    var weeksWithSaving: Int          // nas últimas 8 semanas
    var nearestRemaining: Double?     // sonho ativo mais perto (só valor)
    var nearestWeeksAtRate: Double?
}

extension Store {
    func rhythmAggregates() -> RhythmAggregates {
        let now = Date()
        let saves = state.txs.filter { $0.kind == .save }
        func sum(days: Double) -> Double {
            saves.filter { $0.date >= now.addingTimeInterval(-days * 86400) }
                .reduce(0) { $0 + $1.amount }
        }
        let cal = Calendar.current
        var weekSums: [Double] = []
        for back in 0..<8 {
            let start = cal.date(byAdding: .day, value: -7 * (back + 1), to: now)!
            let end = cal.date(byAdding: .day, value: -7 * back, to: now)!
            weekSums.append(saves.filter { $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.amount })
        }
        let rate = weeklyRate()
        let nearest = activeDreams.filter { !$0.done }.map { $0.remaining }.min()
        return RhythmAggregates(
            activeDreams: activeDreams.count,
            achievedDreams: activeDreams.filter { $0.done }.count,
            totalSaved: totalSaved, totalTarget: totalTarget,
            overallPercent: totalTarget > 0 ? Int(totalSaved / totalTarget * 100) : 0,
            savedLast7Days: sum(days: 7), savedLast28Days: sum(days: 28),
            weeklyRate: rate,
            movementsLast28Days: saves.filter {
                $0.date >= now.addingTimeInterval(-28 * 86400) }.count,
            bestWeekSaved: weekSums.max() ?? 0,
            weeksWithSaving: weekSums.filter { $0 > 0 }.count,
            nearestRemaining: nearest,
            nearestWeeksAtRate: (nearest != nil && rate > 0) ? nearest! / rate : nil)
    }

    /// Texto local honesto a partir dos agregados (sem rede).
    func localRhythmReview(_ a: RhythmAggregates) -> String {
        if a.activeDreams == 0 { return L("Ainda não há sonhos para rever. Cria o primeiro no + e guarda o primeiro euro.") }
        var lines: [String] = []
        lines.append(Lf("Tens %@ de %@ guardados (%d%%) em %d sonho(s).",
                        Fmt.eur(a.totalSaved), Fmt.eur(a.totalTarget),
                        a.overallPercent, a.activeDreams))
        if a.weeklyRate > 0 {
            lines.append(Lf("O teu ritmo é %@ por semana, com %d movimento(s) nos últimos 28 dias.",
                            Fmt.eur(a.weeklyRate), a.movementsLast28Days))
        } else {
            lines.append(L("Ainda não há ritmo nas últimas 4 semanas. Um valor pequeno hoje já cria a primeira barra."))
        }
        if a.weeksWithSaving > 0 {
            lines.append(Lf("Guardaste em %d das últimas 8 semanas; a melhor semana foi %@.",
                            a.weeksWithSaving, Fmt.eur(a.bestWeekSaved)))
        }
        if let weeks = a.nearestWeeksAtRate, let left = a.nearestRemaining {
            lines.append(Lf("O sonho mais perto está a %@ — cerca de %d semana(s) a este ritmo.",
                            Fmt.eur(left), max(1, Int(weeks.rounded()))))
        }
        if a.achievedDreams > 0 {
            lines.append(Lf("Já conquistaste %d sonho(s).", a.achievedDreams))
        }
        return lines.joined(separator: "\n\n")
    }

    /// Revisão: cache -> backend (só agregados) -> local.
    func rhythmReview() async -> (text: String, fromCache: Bool) {
        let aggregates = rhythmAggregates()
        let day = ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: Date()))
        let seed = "\(aggregates)|\(Locale.current.identifier)|\(day)"
        var hash: UInt64 = 5381
        for byte in seed.utf8 { hash = hash &* 33 &+ UInt64(byte) }
        let cacheKey = "sonha-review-\(hash)"
        if let cached = UserDefaults.standard.string(forKey: cacheKey), !cached.isEmpty {
            return (cached, true)
        }
        if let remote = await ReviewService.fetch(aggregates: aggregates),
           !remote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            UserDefaults.standard.set(remote, forKey: cacheKey)
            return (remote, false)
        }
        return (localRhythmReview(aggregates), false)
    }
}

enum ReviewService {
    static func fetch(aggregates: RhythmAggregates) async -> String? {
        guard let url = URL(string: PriceService.apiBase + "/ai/review") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"; req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key = XkiroKeychain.load(), !key.isEmpty {
            req.setValue(key, forHTTPHeaderField: "X-Xkiro-Key")
        }
        let payload: [String: Any] = [
            "locale": Locale.current.identifier,
            "tone": "gentle",
            "aggregates": [
                "totalDreams": aggregates.activeDreams,
                "activeDreams": aggregates.activeDreams,
                "completedDreams": aggregates.achievedDreams,
                "totalSaved": aggregates.totalSaved,
                "totalGoal": aggregates.totalTarget,
                "monthlySaving": aggregates.weeklyRate * 52 / 12,
                "savedThisMonth": aggregates.savedLast28Days,
                "currency": "EUR",
            ] as [String: Any],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        var parts: [String] = []
        for key in ["headline", "summary", "text", "review", "message"] {
            if let v = obj[key] as? String, !v.isEmpty, !parts.contains(v) { parts.append(v) }
        }
        for key in ["strengths", "watchOuts"] {
            if let vs = obj[key] as? [String] { parts.append(contentsOf: vs.filter { !$0.isEmpty }) }
        }
        if let v = obj["nextStep"] as? String, !v.isEmpty { parts.append(v) }
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }
}
