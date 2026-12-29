import Foundation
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
    var target: Double { rounding.apply(price) }
    var progress: Double { target > 0 ? min(1, saved / target) : 0 }
    var remaining: Double { max(0, target - saved) }
    var done: Bool { remaining <= 0 && target > 0 }
}

enum TxKind: String, Codable { case expense, income, save, recurring }

struct Tx: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date = Date()
    var title: String
    var amount: Double
    var kind: TxKind
    var category: String = "Outro"
    var dreamID: UUID? = nil
    var note: String = ""
}

struct Recurring: Codable, Identifiable, Hashable {
    var id = UUID(); var dreamID: UUID; var amount: Double
    var everyDays: Int = 7; var next: Date = Date(); var active: Bool = true
}

struct AppState: Codable {
    var dreams: [Dream] = []
    var txs: [Tx] = []
    var recurring: [Recurring] = []
    var monthlyBudget: Double = 0
    var weeklyGoal: Double = 0
    var roundUpEnabled: Bool = false
    var notificationsEnabled: Bool = false
    var priceAlertsEnabled: Bool = true
    var syncID: String = ""
    var syncKey: String = ""
    var lastSync: Date? = nil
}

// MARK: - Formatação

enum Fmt {
    static func eur(_ v: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = "EUR"
        f.locale = Locale(identifier: "pt_PT")
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f €", v)
    }
    static func date(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_PT")
        f.dateFormat = "d MMM yyyy"; return f.string(from: d)
    }
}

// MARK: - Store (persistência real, JSON atómico + widget + sync)

@MainActor
final class Store: ObservableObject {
    @Published var state = AppState() { didSet { save() } }
    @Published var toast: String? = nil
    private var loading = false
    private let file: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("sonha-state.json")
    }()

    init() {
        loading = true
        if let data = try? Data(contentsOf: file),
           let s = try? JSONDecoder().decode(AppState.self, from: data) {
            state = s
        }
        loading = false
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
        d?.set(top?.name ?? "Sonha", forKey: "widget.name")
        d?.set(top?.progress ?? 0, forKey: "widget.progress")
        d?.set(top.map { Fmt.eur($0.remaining) } ?? "", forKey: "widget.remaining")
    }

    var activeDreams: [Dream] {
        state.dreams.filter { !$0.archived }
            .sorted { ($0.priority, $0.createdAt) < ($1.priority, $1.createdAt) }
    }
    var totalSaved: Double { activeDreams.reduce(0) { $0 + $1.saved } }
    var totalTarget: Double { activeDreams.reduce(0) { $0 + $1.target } }

    func dream(_ id: UUID?) -> Dream? { state.dreams.first { $0.id == id } }

    func addDream(_ d: Dream) {
        var d = d
        if d.priceHistory.isEmpty, d.price > 0 {
            d.priceHistory = [PricePoint(date: Date(), price: d.price)]
        }
        state.dreams.append(d)
        show("Sonho guardado — \(d.name)")
    }
    func updateDream(_ d: Dream) {
        if let i = state.dreams.firstIndex(where: { $0.id == d.id }) { state.dreams[i] = d }
    }
    func deleteDream(_ id: UUID) {
        state.dreams.removeAll { $0.id == id }
        state.recurring.removeAll { $0.dreamID == id }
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

    func contribute(_ amount: Double, to dreamID: UUID, title: String = "Contribuição") {
        guard amount > 0, let i = state.dreams.firstIndex(where: { $0.id == dreamID }) else { return }
        state.dreams[i].saved += amount
        state.txs.insert(Tx(title: title, amount: amount, kind: .save,
                            category: "Poupança", dreamID: dreamID), at: 0)
        if state.dreams[i].done { show("Conquistado — \(state.dreams[i].name) 🎉") }
        else { show("+\(Fmt.eur(amount)) para \(state.dreams[i].name)") }
        notifyProgress(state.dreams[i])
    }

    func record(_ tx: Tx) {
        state.txs.insert(tx, at: 0)
        if tx.kind == .save, let id = tx.dreamID,
           let i = state.dreams.firstIndex(where: { $0.id == id }) {
            state.dreams[i].saved += tx.amount
            notifyProgress(state.dreams[i])
        }
        // Round-up: troco da despesa vai para o sonho prioritário
        if tx.kind == .expense, state.roundUpEnabled, let top = activeDreams.first(where: { !$0.done }) {
            let troco = ceil(tx.amount) - tx.amount
            if troco > 0.001 { contribute(troco, to: top.id, title: "Troco de \(tx.title)") }
        }
        show("Registado — \(tx.title) \(Fmt.eur(tx.amount))")
    }

    func deleteTx(_ id: UUID) {
        if let tx = state.txs.first(where: { $0.id == id }), tx.kind == .save,
           let did = tx.dreamID, let i = state.dreams.firstIndex(where: { $0.id == did }) {
            state.dreams[i].saved = max(0, state.dreams[i].saved - tx.amount)
        }
        state.txs.removeAll { $0.id == id }
    }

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
            contribute(r.amount, to: r.dreamID, title: "Contribuição recorrente")
            if let i = state.recurring.firstIndex(where: { $0.id == r.id }) {
                var next = r.next
                while next <= Date() { next = next.addingTimeInterval(Double(r.everyDays) * 86400) }
                state.recurring[i].next = next
            }
        }
    }

    func show(_ msg: String) {
        toast = msg
        Task { try? await Task.sleep(nanoseconds: 2_600_000_000); if toast == msg { toast = nil } }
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
            notify(title: "\(d.name): \(pct)%", body: "Faltam \(Fmt.eur(d.remaining)).")
        }
    }
    func priceDropped(_ d: Dream, from old: Double, to new: Double) {
        guard state.priceAlertsEnabled else { return }
        notify(title: "O preço desceu — \(d.name)",
               body: "De \(Fmt.eur(old)) para \(Fmt.eur(new)).")
    }

    // Backup / restauro
    func exportJSON() -> String {
        (try? JSONEncoder().encode(state)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    func importJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8),
              let s = try? JSONDecoder().decode(AppState.self, from: data) else { return false }
        state = s; show("Backup restaurado"); return true
    }
    func exportCSV() -> String {
        var rows = ["data,titulo,valor,tipo,categoria"]
        for t in state.txs {
            rows.append("\(ISO8601DateFormatter().string(from: t.date)),\"\(t.title)\",\(t.amount),\(t.kind.rawValue),\(t.category)")
        }
        return rows.joined(separator: "\n")
    }
}

// MARK: - Entrada mágica (parser on-device, PT/EN/DE)

struct ParsedEntry {
    var quantity: Double = 1
    var unitPrice: Double? = nil
    var total: Double = 0
    var item: String = ""
    var category: String = "Outro"
    var kind: TxKind = .expense
    var dreamName: String? = nil
    var weekly: Bool = false
    var date: Date = Date()
    var valid: Bool { total > 0 }
}

enum MagicParser {
    static let categories: [(String, [String])] = [
        ("Alimentação", ["café", "cafe", "coffee", "almoço", "almoco", "pizza", "lanche",
                         "restaurante", "comida", "pão", "pao", "bolo", "gelado", "sushi", "burger"]),
        ("Transporte", ["autocarro", "ônibus", "onibus", "comboio", "trem", "bilhete", "uber", "táxi", "taxi", "gasolina"]),
        ("Jogos", ["jogo", "game", "steam", "fortnite", "roblox", "minecraft", "v-bucks"]),
        ("Música", ["spotify", "música", "musica", "concerto", "vinil"]),
        ("Compras", ["roupa", "ténis", "tenis", "sapato", "camisola", "livro", "manga", "mangá"]),
        ("Casa", ["renda", "aluguel", "luz", "água", "agua", "internet"]),
    ]

    static func number(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ",", with: "."))
    }

    static func parse(_ raw: String, dreamNames: [String]) -> ParsedEntry {
        var p = ParsedEntry()
        let text = raw.lowercased()
        if text.contains("ontem") || text.contains("yesterday") || text.contains("gestern") {
            p.date = Date().addingTimeInterval(-86400)
        }
        p.weekly = text.contains("por semana") || text.contains("per week") || text.contains("pro woche")
        let saveWords = ["guardei", "guardar", "poupei", "poupar", "economizei", "economizar", "saved", "save"]
        let incomeWords = ["recebi", "ganhei", "mesada", "salário", "salario", "received", "got paid"]
        if saveWords.contains(where: text.contains) { p.kind = .save }
        else if incomeWords.contains(where: text.contains) { p.kind = .income }

        for name in dreamNames where text.contains(name.lowercased()) { p.dreamName = name }

        // números na frase
        let pattern = #"(\d+(?:[.,]\d+)?)"#
        let nums: [Double] = (try? NSRegularExpression(pattern: pattern)).map { re in
            re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
                Range($0.range, in: text).flatMap { number(String(text[$0])) }
            }
        } ?? []

        // "2 cafés cada um por 5" / "2 x 5"
        let eachWords = ["cada", "each", "je ", " x ", "×"]
        if nums.count >= 2, eachWords.contains(where: text.contains) {
            p.quantity = nums[0]; p.unitPrice = nums[1]; p.total = nums[0] * nums[1]
        } else if let last = nums.last {
            p.total = last
            if nums.count >= 2, nums[0] <= 50, nums[0] == nums[0].rounded() {
                p.quantity = nums[0]
                if p.quantity > 1 { p.unitPrice = last / p.quantity }
            }
        }

        // item: palavras depois do verbo de compra, sem números/moeda
        var words = text.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && Double($0.replacingOccurrences(of: ",", with: ".")) == nil }
        let stop: Set<String> = ["hoje", "ontem", "comprei", "gastei", "paguei", "guardei", "recebi",
            "ganhei", "cada", "um", "uma", "por", "de", "do", "da", "no", "na", "em", "euros", "euro",
            "eur", "€", "para", "o", "a", "quero", "economizar", "semana", "bought", "spent"]
        words.removeAll { stop.contains($0) }
        if let dn = p.dreamName {
            words.removeAll { dn.lowercased().contains($0) }
            p.item = dn
        } else {
            p.item = words.prefix(3).joined(separator: " ").capitalized
        }
        if p.item.isEmpty { p.item = p.kind == .income ? "Receita" : p.kind == .save ? "Poupança" : "Despesa" }

        for (cat, keys) in categories where keys.contains(where: text.contains) {
            p.category = cat; break
        }
        if p.kind == .income { p.category = "Receita" }
        if p.kind == .save { p.category = "Poupança" }
        return p
    }
}

// MARK: - Preço real por link (backend Cloudflare → fallback direto)

struct FetchedProduct { var title: String; var imageURL: String; var price: Double? }

enum PriceService {
    static let apiBase = "https://sonha-api.lembre-pan.workers.dev"

    static func fetch(urlString: String) async throws -> FetchedProduct {
        if let viaAPI = try? await fetchViaAPI(urlString) { return viaAPI }
        return try await fetchDirect(urlString)
    }

    private static func fetchViaAPI(_ urlString: String) async throws -> FetchedProduct {
        var req = URLRequest(url: URL(string: apiBase + "/price")!)
        req.httpMethod = "POST"; req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["url": urlString])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw URLError(.badServerResponse) }
        return FetchedProduct(title: obj["title"] as? String ?? "",
                              imageURL: obj["imageURL"] as? String ?? "",
                              price: obj["price"] as? Double)
    }

    private static func fetchDirect(_ urlString: String) async throws -> FetchedProduct {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let html = String(data: data, encoding: .utf8) ?? ""
        return parse(html: html)
    }

    static func parse(html: String) -> FetchedProduct {
        func meta(_ key: String) -> String {
            for pat in ["property=\"\(key)\"[^>]*content=\"([^\"]+)\"",
                        "content=\"([^\"]+)\"[^>]*property=\"\(key)\"",
                        "name=\"\(key)\"[^>]*content=\"([^\"]+)\""] {
                if let re = try? NSRegularExpression(pattern: pat, options: .caseInsensitive),
                   let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                   let r = Range(m.range(at: 1), in: html) { return String(html[r]) }
            }
            return ""
        }
        var price = Double(meta("product:price:amount").replacingOccurrences(of: ",", with: "."))
        if price == nil,
           let re = try? NSRegularExpression(pattern: #""price"\s*:\s*"?(\d+(?:[.,]\d+)?)"#),
           let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
           let r = Range(m.range(at: 1), in: html) {
            price = Double(String(html[r]).replacingOccurrences(of: ",", with: "."))
        }
        if price == nil,
           let re = try? NSRegularExpression(pattern: #"(\d{1,3}(?:[.\s]\d{3})*(?:,\d{2})|\d+(?:[.,]\d{2})?)\s*€"#),
           let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
           let r = Range(m.range(at: 1), in: html) {
            let cleaned = String(html[r]).replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
            price = Double(cleaned)
        }
        return FetchedProduct(title: meta("og:title"), imageURL: meta("og:image"), price: price)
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
