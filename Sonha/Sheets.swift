import SwiftUI
import PhotosUI

struct CreateDreamView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var editing: Dream? = nil
    @State private var name = ""
    @State private var priceText = ""
    @State private var link = ""
    @State private var imageURL = ""
    @State private var imageData: Data? = nil
    @State private var category: DreamCategory = .outro
    @State private var weeklyText = ""
    @State private var rounding: Rounding = .none
    @State private var fetching = false
    @State private var fetchNote = ""
    @State private var photo: PhotosPickerItem? = nil

    var price: Double { MagicParser.number(priceText) ?? 0 }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Eyebrow(text: editing == nil ? "Novo sonho" : "Editar sonho")
                    Text(editing == nil ? "O que queres\nconquistar?" : name)
                        .font(.serif(34, .semibold)).foregroundStyle(Ink.ink)
                    field("Nome", "iPad Air, viagem a Tóquio…", $name)
                    linkBox
                    field("Preço €", "899,99", $priceText, keyboard: .decimalPad)
                    if price > 0, rounding != .none {
                        Text("Meta arredondada: \(Fmt.eur(rounding.apply(price)))")
                            .font(.mono(12)).foregroundStyle(Ink.brass)
                    }
                    categoryPicker
                    field("Guardar por semana € (opcional)", "20", $weeklyText, keyboard: .decimalPad)
                    roundingPicker
                    photoPicker
                    Button { save() } label: {
                        Text(editing == nil ? "Guardar sonho" : "Guardar alterações")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.paper)
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(name.isEmpty || price <= 0 ? Ink.faint : Ink.forest, in: Capsule())
                    }.disabled(name.isEmpty || price <= 0)
                    Spacer(minLength: 30)
                }.padding(22)
            }
            .background(Ink.paper)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .onAppear(perform: prefill)
            .onChange(of: photo) { _, item in
                Task { if let item { imageData = try? await item.loadTransferable(type: Data.self) } }
            }
        }
    }

    private func field(_ label: String, _ hint: String, _ binding: Binding<String>,
                       keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: label)
            TextField(hint, text: binding).font(.serif(20)).foregroundStyle(Ink.ink)
                .keyboardType(keyboard).padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
        }
    }
    private var linkBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: "Link do produto (preço real)")
            HStack {
                TextField("Cola o link da loja…", text: $link)
                    .font(.system(size: 14)).autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button(fetching ? "A ler…" : "Ler preço") { Task { await fetch() } }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.forest)
                    .disabled(link.isEmpty || fetching)
            }.padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
            if !fetchNote.isEmpty {
                Text(fetchNote).font(.system(size: 12)).foregroundStyle(Ink.faint)
            }
            if !imageURL.isEmpty, let url = URL(string: imageURL) {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() }
                    placeholder: { Ink.paperDeep }
                    .frame(height: 150).frame(maxWidth: .infinity).clipped()
            }
        }
    }
    private func fetch() async {
        fetching = true; fetchNote = ""
        do {
            let p = try await PriceService.fetch(urlString: link)
            if name.isEmpty, !p.title.isEmpty { name = String(p.title.prefix(60)) }
            if !p.imageURL.isEmpty { imageURL = p.imageURL }
            if let price = p.price {
                priceText = String(format: "%.2f", price).replacingOccurrences(of: ".", with: ",")
                fetchNote = "Preço lido da loja: \(Fmt.eur(price)). Confirma antes de guardar."
            } else {
                fetchNote = "A loja não expôs o preço — escreve-o à mão, o link fica guardado."
            }
        } catch {
            fetchNote = "Não consegui ler essa página (a loja pode bloquear). Preço manual funciona igual."
        }
        fetching = false
    }
    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Categoria")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(DreamCategory.allCases) { c in
                        Button { category = c } label: {
                            Label(c.rawValue, systemImage: c.symbol)
                                .font(.system(size: 13, weight: category == c ? .semibold : .regular))
                                .foregroundStyle(category == c ? Ink.paper : Ink.ink)
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .background(category == c ? Ink.forest : .clear, in: Capsule())
                                .overlay(Capsule().stroke(Ink.hair, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }
    private var roundingPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: "Arredondamento da meta")
            Picker("Arredondamento", selection: $rounding) {
                ForEach(Rounding.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu).tint(Ink.forest)
        }
    }
    private var photoPicker: some View {
        PhotosPicker(selection: $photo, matching: .images) {
            Label(imageData == nil ? "Adicionar imagem" : "Imagem escolhida ✓",
                  systemImage: "photo").font(.system(size: 14)).foregroundStyle(Ink.forest)
        }
    }
    private func prefill() {
        guard let d = editing else { return }
        name = d.name; priceText = String(format: "%.2f", d.price)
            .replacingOccurrences(of: ".", with: ",")
        link = d.link; imageURL = d.imageURL; imageData = d.imageData
        category = d.category; rounding = d.rounding
        weeklyText = d.weeklyGoal > 0 ? String(format: "%.0f", d.weeklyGoal) : ""
    }
    private func save() {
        var d = editing ?? Dream(name: name, price: price)
        d.name = name; d.price = price; d.link = link; d.imageURL = imageURL
        d.imageData = imageData; d.category = category; d.rounding = rounding
        d.weeklyGoal = MagicParser.number(weeklyText) ?? 0
        if editing == nil { store.addDream(d) } else { store.updateDream(d); store.show("Sonho atualizado") }
        dismiss()
    }
}

// MARK: - Ajustes

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var budgetText = ""
    @State private var weeklyText = ""
    @State private var importText = ""
    @State private var syncing = false
    @State private var syncNote = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Eyebrow(text: "Ajustes").padding(.top, 18)
                Text("O teu ritmo,\nas tuas regras.").font(.serif(34, .semibold)).foregroundStyle(Ink.ink)
                moneyField("Orçamento mensal €", $budgetText) {
                    store.state.monthlyBudget = MagicParser.number(budgetText) ?? 0
                }
                moneyField("Meta semanal de poupança €", $weeklyText) {
                    store.state.weeklyGoal = MagicParser.number(weeklyText) ?? 0
                }
                toggles
                recurringList
                syncBox
                backupBox
                about
                Spacer(minLength: 120)
            }.padding(.horizontal, 22)
        }
        .onAppear {
            budgetText = store.state.monthlyBudget > 0 ? String(format: "%.0f", store.state.monthlyBudget) : ""
            weeklyText = store.state.weeklyGoal > 0 ? String(format: "%.0f", store.state.weeklyGoal) : ""
        }
    }

    private func moneyField(_ label: String, _ binding: Binding<String>,
                            commit: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: label)
            HStack {
                TextField("0", text: binding).font(.serif(20)).keyboardType(.decimalPad)
                Button("Guardar", action: commit).foregroundStyle(Ink.forest)
                    .font(.system(size: 14, weight: .semibold))
            }.padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
        }
    }
    private var toggles: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "Automático")
            Toggle("Troco das despesas para o sonho prioritário", isOn: Binding(get: { store.state.roundUpEnabled }, set: { store.state.roundUpEnabled = $0 }))
            Toggle("Avisar quando o preço descer", isOn: Binding(get: { store.state.priceAlertsEnabled }, set: { store.state.priceAlertsEnabled = $0 }))
            HStack {
                Text("Notificações de progresso")
                Spacer()
                Button(store.state.notificationsEnabled ? "Ativas ✓" : "Ativar") {
                    store.requestNotifications()
                }.foregroundStyle(Ink.forest).font(.system(size: 14, weight: .semibold))
            }
        }.font(.system(size: 15)).foregroundStyle(Ink.ink).tint(Ink.forest)
    }
    private var recurringList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Contribuições recorrentes")
            if store.state.recurring.isEmpty {
                Text("Diz na Entrada mágica: “Quero economizar 20 euros por semana.”")
                    .font(.serif(15)).foregroundStyle(Ink.faint)
            }
            ForEach(store.state.recurring) { r in
                HStack {
                    Text("\(Fmt.eur(r.amount)) / \(r.everyDays) dias → \(store.dream(r.dreamID)?.name ?? "sonho")")
                        .font(.system(size: 14)).foregroundStyle(Ink.ink)
                    Spacer()
                    Button("Parar", role: .destructive) {
                        store.state.recurring.removeAll { $0.id == r.id }
                    }.font(.system(size: 13))
                }.padding(.vertical, 6)
                    .overlay(alignment: .bottom) { Rectangle().fill(Ink.hair).frame(height: 1) }
            }
        }
    }
    private var syncBox: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Sync Cloudflare")
            Text(store.state.syncID.isEmpty
                 ? "Cria a tua chave de sync: o backup fica no servidor, só tu tens a chave."
                 : "ID \(store.state.syncID.prefix(8))… · \(store.state.lastSync.map { "último sync " + Fmt.date($0) } ?? "nunca sincronizado")")
                .font(.system(size: 13)).foregroundStyle(Ink.faint)
            HStack(spacing: 18) {
                if store.state.syncID.isEmpty {
                    Button("Criar chave") {
                        store.state.syncID = UUID().uuidString.lowercased()
                        store.state.syncKey = UUID().uuidString + UUID().uuidString
                        syncNote = "Guarda a chave do backup exportado — sem ela não há restauro."
                    }
                } else {
                    Button(syncing ? "A sincronizar…" : "Enviar agora") { Task { await push() } }
                        .disabled(syncing)
                    Button("Receber") { Task { await pull() } }.disabled(syncing)
                }
            }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.forest)
            if !syncNote.isEmpty { Text(syncNote).font(.system(size: 12)).foregroundStyle(Ink.faint) }
        }
    }
    private func push() async {
        syncing = true
        do { try await SyncService.push(state: store.state)
             store.state.lastSync = Date(); syncNote = "Backup enviado ✓" }
        catch { syncNote = "Sync falhou — verifica a ligação e tenta outra vez." }
        syncing = false
    }
    private func pull() async {
        syncing = true
        do { let s = try await SyncService.pull(id: store.state.syncID, key: store.state.syncKey)
             store.state = s; syncNote = "Estado recebido ✓" }
        catch { syncNote = "Nada recebido — ID/chave ou servidor." }
        syncing = false
    }
    private var backupBox: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Backup manual")
            HStack(spacing: 18) {
                ShareLink(item: store.exportJSON()) { Text("Exportar JSON") }
                ShareLink(item: store.exportCSV()) { Text("Exportar CSV") }
            }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.forest)
            TextField("Cola um backup JSON para restaurar…", text: $importText, axis: .vertical)
                .font(.system(size: 12)).lineLimit(2...4)
                .padding(10).overlay(Rectangle().stroke(Ink.hair, lineWidth: 1))
            Button("Restaurar backup") {
                syncNote = store.importJSON(importText) ? "Restaurado ✓" : "Backup inválido."
            }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.forest)
        }
    }
    private var about: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: "Sonha 2.0")
            Text("Preços são lidos das lojas em tempo real — nunca inventados. A entrada mágica interpreta no teu iPhone, sem enviar o texto para lado nenhum.")
                .font(.system(size: 13)).foregroundStyle(Ink.faint)
        }
    }
}
