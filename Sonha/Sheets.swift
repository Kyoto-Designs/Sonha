import SwiftUI
import PhotosUI

// Criar / editar sonho — formulário nativo, uma coisa de cada vez.
// Link busca foto+preço reais (só com evidência); tudo corrigível à mão.
struct DreamFormView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var existing: Dream? = nil

    @State private var name = ""
    @State private var priceText = ""
    @State private var savedText = ""
    @State private var link = ""
    @State private var imageURL = ""
    @State private var imageData: Data? = nil
    @State private var category: DreamCategory = .outro
    @State private var rounding: Rounding = .none
    @State private var weeklyText = ""
    @State private var fetching = false
    @State private var fetchNote: String? = nil
    @State private var priceSource: String? = nil
    @State private var priceEvidence: String? = nil
    @State private var priceRulePattern: String? = nil
    @State private var priceRuleFlags: String? = nil
    @State private var verifiedPrice: Double? = nil
    @State private var verifiedLink: String? = nil
    @State private var photo: PhotosPickerItem? = nil
    @State private var loaded = false
    @AppStorage("sonha-theme") private var themeRaw = ThemeMode.system.rawValue
    @FocusState private var focus: Field?
    enum Field: Hashable { case link, name, price, saved, weekly }

    private var price: Double { Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var saved: Double { Double(savedText.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && price > 0 }
    private var linkTrimmed: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var evidenceApplies: Bool {
        guard let verifiedPrice, verifiedLink == linkTrimmed,
              !(priceEvidence?.isEmpty ?? true) else { return false }
        return abs(price - verifiedPrice) < 0.005
    }
    private var ruleApplies: Bool {
        verifiedLink == linkTrimmed && !(priceRulePattern?.isEmpty ?? true)
    }
    private var draft: Dream {
        Dream(name: name.isEmpty ? "O teu sonho" : name, price: max(price, 1),
              saved: saved, category: category, imageURL: imageURL,
              imageData: imageData, rounding: rounding)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DreamRow(dream: draft)
                        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: name)
                        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: priceText)
                        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: savedText)
                } header: {
                    Text(L("Pré-visualização"))
                } footer: {
                    Text(valid ? "É assim que o sonho aparece na lista."
                               : "Dá um nome e um preço para guardar.")
                }

                Section(L("Link do produto (opcional)")) {
                    TextField(L("Cola o link…"), text: $link)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($focus, equals: .link)
                    Button {
                        Task { await fetch() }
                    } label: {
                        HStack {
                            if fetching {
                                ProgressView()
                                Text(L("A ler a página…"))
                            } else {
                                Label(L("Buscar nome, foto e preço"), systemImage: "magnifyingglass")
                            }
                            Spacer()
                        }
                    }
                    .disabled(linkTrimmed.isEmpty || fetching)
                    if evidenceApplies {
                        PriceEvidenceChip(source: priceSource, hasRule: ruleApplies)
                        if let evidence = priceEvidence {
                            Text(evidence).font(.mono(11)).foregroundStyle(Ink.faint).lineLimit(2)
                        }
                    } else if verifiedPrice != nil, price > 0 {
                        Text(L("Preço ou link alterado à mão — fica manual, sem evidência."))
                            .font(.system(size: 13)).foregroundStyle(Ink.dim)
                    }
                    if let note = fetchNote {
                        Text(note).font(.system(size: 13)).foregroundStyle(Ink.dim)
                    }
                }

                Section(L("Sonho")) {
                    TextField(L("Nome — ex.: iPad Air"), text: $name)
                        .focused($focus, equals: .name)
                    HStack {
                        Text(L("Preço"))
                        Spacer()
                        TextField(L("0"), text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(width: 110)
                            .focused($focus, equals: .price)
                        Text(L("€")).foregroundStyle(Ink.dim)
                    }
                    HStack {
                        Text(L("Já guardado"))
                        Spacer()
                        TextField(L("0"), text: $savedText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(width: 110)
                            .focused($focus, equals: .saved)
                        Text(L("€")).foregroundStyle(Ink.dim)
                    }
                    Picker(L("Categoria"), selection: $category) {
                        ForEach(DreamCategory.allCases) { c in
                            Label(L(c.rawValue), systemImage: c.symbol).tag(c)
                        }
                    }
                }

                Section(L("Foto")) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(imageData == nil && imageURL.isEmpty ? "Escolher foto" : "Trocar foto",
                              systemImage: "photo")
                    }
                    if imageData != nil || !imageURL.isEmpty {
                        Button(L("Remover foto"), role: .destructive) {
                            withAnimation { imageData = nil; imageURL = "" }
                        }
                    }
                }

                Section(L("Opções")) {
                    Picker(L("Arredondar objetivo"), selection: $rounding) {
                        ForEach(Rounding.allCases) { r in Text(L(r.rawValue)).tag(r) }
                    }
                    if price > 0, rounding != .none {
                        HStack {
                            Text(L("Objetivo fica")).foregroundStyle(Ink.dim)
                            Spacer()
                            Text(Fmt.eur(rounding.apply(price)))
                                .font(.mono(15, .semibold)).foregroundStyle(Ink.blue)
                                .contentTransition(.numericText())
                        }
                    }
                    HStack {
                        Text(L("Meta semanal"))
                        Spacer()
                        TextField(L("0"), text: $weeklyText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(width: 80)
                            .focused($focus, equals: .weekly)
                        Text(L("€")).foregroundStyle(Ink.dim)
                    }
                }
            }
            .plainList()
            .background(Ink.bg)
            .navigationTitle(existing == nil ? "Novo sonho" : "Editar sonho")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancelar")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Guardar")) { save() }
                        .fontWeight(.semibold)
                        .disabled(!valid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Feito")) { focus = nil }.fontWeight(.semibold)
                }
            }
            .onAppear { load() }
            .onChange(of: photo) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) {
                            imageData = data
                        }
                    }
                }
            }
        }
        .preferredColorScheme(ThemeMode(rawValue: themeRaw)?.scheme)
        .tint(Ink.blue)
    }

    private func load() {
        guard !loaded, let d = existing else { loaded = true; return }
        loaded = true
        name = d.name
        priceText = String(format: "%.2f", d.price).replacingOccurrences(of: ".", with: ",")
        savedText = String(format: "%.2f", d.saved).replacingOccurrences(of: ".", with: ",")
        link = d.link; imageURL = d.imageURL; imageData = d.imageData
        category = d.category; rounding = d.rounding
        weeklyText = d.weeklyGoal > 0 ? String(format: "%.0f", d.weeklyGoal) : ""
        priceSource = d.priceSource; priceEvidence = d.priceEvidence
        priceRulePattern = d.priceRulePattern; priceRuleFlags = d.priceRuleFlags
        if d.hasPriceEvidence { verifiedPrice = d.price }
        if d.hasPriceEvidence || d.hasPriceRule {
            verifiedLink = d.link.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func fetch() async {
        fetching = true; fetchNote = nil
        defer { fetching = false }
        let url = linkTrimmed
        do {
            let p = try await PriceService.fetch(urlString: url)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
                if !p.title.isEmpty { name = String(p.title.prefix(60)) }
                if !p.imageURL.isEmpty { imageURL = p.imageURL; imageData = nil }
            }
            if p.hasVerifiedPrice, let v = p.price {
                priceText = String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
                priceSource = p.source; priceEvidence = p.evidence
                priceRulePattern = p.rulePattern; priceRuleFlags = p.ruleFlags
                verifiedPrice = v; verifiedLink = url
                fetchNote = "Preço verificado com evidência da página. Confere se é o produto certo — podes corrigir à mão."
            } else {
                priceText = ""
                priceSource = nil; priceEvidence = nil
                priceRulePattern = nil; priceRuleFlags = nil
                verifiedPrice = nil; verifiedLink = nil
                if p.aiAttempted {
                    fetchNote = "Nem a leitura estrita nem a IA :free encontraram evidência do preço. Escreve-o à mão — nunca invento preços."
                } else if XkiroKeychain.hasKey {
                    fetchNote = "A loja não mostrou evidência do preço. Escreve-o à mão — nunca invento preços."
                } else {
                    fetchNote = "A loja não mostrou evidência do preço, por isso fica vazio. Escreve-o à mão, ou cola a tua key Xkiro em Ajustes para tentar com IA :free."
                }
            }
        } catch {
            fetchNote = "Não consegui ler essa página agora. Mantive o que estava — podes escrever o preço à mão."
        }
    }

    private func save() {
        var d = existing ?? Dream(name: "", price: 0)
        d.name = name.trimmingCharacters(in: .whitespaces)
        d.price = price
        d.saved = saved
        d.link = linkTrimmed
        d.imageURL = imageURL; d.imageData = imageData
        d.category = category; d.rounding = rounding
        d.weeklyGoal = Double(weeklyText.replacingOccurrences(of: ",", with: ".")) ?? 0
        if evidenceApplies {
            d.priceSource = priceSource; d.priceEvidence = priceEvidence
        } else {
            d.priceSource = nil; d.priceEvidence = nil
        }
        if ruleApplies {
            d.priceRulePattern = priceRulePattern; d.priceRuleFlags = priceRuleFlags
        } else {
            d.priceRulePattern = nil; d.priceRuleFlags = nil
        }
        if existing == nil {
            d.priority = store.activeDreams.count
            store.addDream(d)
        } else {
            if d.priceHistory.last?.price != d.price {
                d.priceHistory.append(PricePoint(date: Date(), price: d.price))
            }
            store.updateDream(d)
            store.show("Sonho atualizado — \(d.name)")
        }
        dismiss()
    }
}

struct CreateDreamView: View { var body: some View { DreamFormView() } }
struct EditDreamView: View {
    var dream: Dream
    var body: some View { DreamFormView(existing: dream) }
}

// MARK: - Ajustes (formulário nativo)

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var syncing = false
    @State private var importText = ""
    @State private var showImport = false
    @State private var xkiroField = ""
    @State private var hasXkiroKey = XkiroKeychain.hasKey
    @AppStorage("sonha-theme") private var themeRaw = ThemeMode.system.rawValue
    @AppStorage("sonha-glass-style") private var glassRaw = GlassStyle.liquid.rawValue
    @AppStorage("sonha-user-accent-hex") private var userAccent = ""
    @AppStorage("sonha-tutorial-done") private var tutorialDone = false
    @AppStorage("sonha-intro-done") private var introDone = false
    @State private var customAccent = Ink.blue

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(L("Tema"), selection: $themeRaw) {
                        ForEach(ThemeMode.allCases) { t in Text(t.label).tag(t.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Toggle(L("Liquid Glass"), isOn: Binding(
                        get: { glassRaw == GlassStyle.liquid.rawValue },
                        set: { glassRaw = $0 ? GlassStyle.liquid.rawValue : GlassStyle.frosty.rawValue }))
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").foregroundStyle(Ink.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(glassRaw == GlassStyle.liquid.rawValue ? "Liquid Glass" : "Frosty Glass")
                                .font(.system(size: 15, weight: .semibold))
                            Text(glassRaw == GlassStyle.liquid.rawValue
                                 ? "Vidro nativo que refrata o fundo e reage ao toque."
                                 : "Só blur, sem refração. Calmo e bonito também.")
                                .font(.system(size: 13)).foregroundStyle(Ink.dim)
                        }
                        Spacer()
                        Text(L("Aa")).font(.system(size: 17, weight: .bold))
                            .frame(width: 52, height: 52)
                            .glassSurface(radius: 999, tinted: true)
                    }
                    .animation(.spring(response: 0.45, dampingFraction: 0.88), value: glassRaw)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Cor de destaque")).font(.system(size: 15))
                        HStack(spacing: 12) {
                            ForEach(["#2979FF", "#7C4DFF", "#FF4081", "#00C853", "#FF9100", "#00B8D4"], id: \.self) { hex in
                                Button {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                        userAccent = hex
                                        if let c = Color(hex: hex) { customAccent = c }
                                    }
                                } label: {
                                    Circle().fill(Color(hex: hex) ?? .blue)
                                        .frame(width: 34, height: 34)
                                        .overlay {
                                            if userAccent == hex {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                        .scaleEffect(userAccent == hex ? 1.12 : 1)
                                }
                                .buttonStyle(PressScaleStyle())
                                .accessibilityLabel("Destaque \(hex)")
                            }
                            Spacer()
                            ColorPicker("", selection: $customAccent, supportsOpacity: false)
                                .labelsHidden()
                                .onChange(of: customAccent) { _, c in userAccent = c.hexString }
                                .accessibilityLabel(L("Cor personalizada"))
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Ícone do app")).font(.system(size: 15))
                        AppIconPicker()
                    }
                    Button(L("Ver introdução outra vez")) { introDone = false; tutorialDone = false }
                    Button(L("Ver tutorial outra vez")) { tutorialDone = false }
                } header: {
                    Text(L("Estilo"))
                } footer: {
                    Text(L("Em iOS anterior ao 26, Liquid Glass cai para blur."))
                }

                Section(L("Avisos")) {
                    Toggle(L("Notificações de progresso"), isOn: Binding(
                        get: { store.state.notificationsEnabled },
                        set: { on in
                            if on { store.requestNotifications() }
                            else { store.state.notificationsEnabled = false }
                        }))
                    Toggle(L("Alerta de queda de preço"), isOn: $store.state.priceAlertsEnabled)
                }

                Section {
                    HStack(spacing: 8) {
                        Circle().fill(hasXkiroKey ? Ink.blue : Ink.faint)
                            .frame(width: 8, height: 8)
                        Text(hasXkiroKey ? "Ligada" : "Não ligada")
                            .font(.system(size: 15, weight: .medium))
                    }
                    SecureField(L("Cola a key Xkiro…"), text: $xkiroField)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .font(.mono(14))
                    Button(hasXkiroKey ? "Substituir key" : "Guardar key") {
                        if XkiroKeychain.save(xkiroField) {
                            xkiroField = ""; hasXkiroKey = true
                            store.show("Key Xkiro guardada ✓")
                        } else {
                            store.show("Não consegui guardar a key")
                        }
                    }
                    .disabled(xkiroField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasXkiroKey {
                        Button(L("Apagar key"), role: .destructive) {
                            XkiroKeychain.delete()
                            xkiroField = ""; hasXkiroKey = false
                            store.show("Key Xkiro apagada")
                        }
                    }
                } header: {
                    Text(L("IA Xkiro · modelos :free"))
                } footer: {
                    Text(L("Só entra quando a leitura do link não encontra evidência do preço, e só aceita preço com evidência. A key fica só no Keychain deste iPhone — nunca no IPA, repo, backup ou sync."))
                }

                Section {
                    if store.state.syncID.isEmpty {
                        Button(L("Criar chave de sincronização")) {
                            store.state.syncID = "sonha-" + String(UUID().uuidString.prefix(8)).lowercased()
                            store.state.syncKey = UUID().uuidString + UUID().uuidString
                            store.show("Chave criada")
                        }
                    } else {
                        HStack(spacing: 8) {
                            Circle().fill(Ink.blue).frame(width: 8, height: 8)
                            Text("Sincronização ativa\(store.state.lastSync.map { " · " + Fmt.date($0) } ?? "")")
                                .font(.system(size: 15, weight: .medium))
                        }
                        DisclosureGroup(L("Detalhes")) {
                            Text(store.state.syncID)
                                .font(.mono(11)).foregroundStyle(Ink.faint)
                                .textSelection(.enabled)
                        }
                        Button(syncing ? "A sincronizar…" : "Enviar backup") {
                            Task { await push() }
                        }
                        .disabled(syncing)
                        Button(L("Restaurar da nuvem")) {
                            Task { await pull() }
                        }
                        .disabled(syncing)
                    }
                } header: {
                    Text(L("Sincronização Cloudflare"))
                } footer: {
                    Text(L("Backup dos sonhos na nuvem, protegido pela tua chave. Configurações simples chegam por OTA, sem instalar IPA novo."))
                }

                Section(L("Dados")) {
                    ShareLink(item: store.exportJSON()) {
                        Label(L("Exportar backup"), systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImport = true
                    } label: {
                        Label(L("Importar backup"), systemImage: "square.and.arrow.down")
                    }
                    ShareLink(item: store.exportCSV()) {
                        Label(L("Exportar contribuições (CSV)"), systemImage: "tablecells")
                    }
                }

                Section(L("Arquivados")) {
                    let archived = store.state.dreams.filter { $0.archived }
                    if archived.isEmpty {
                        Text(L("Nenhum sonho arquivado.")).foregroundStyle(Ink.dim)
                    } else {
                        ForEach(archived) { d in
                            HStack {
                                Text(d.name).lineLimit(1)
                                Spacer()
                                Button(L("Restaurar")) {
                                    var x = d; x.archived = false; store.updateDream(x)
                                    store.show("Restaurado — \(d.name)")
                                }
                                .foregroundStyle(Ink.blue)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { store.deleteDream(d.id) } label: {
                                    Label(L("Apagar"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section {
                    Text(L("[ Sonha ] 4.1"))
                        .font(.system(size: 14, weight: .semibold))
                    Text(L("Só sonhos, no teu estilo."))
                        .font(.system(size: 13)).foregroundStyle(Ink.dim)
                }
            }
            .plainList()
            .background(Ink.bg)
            .navigationTitle(L("Ajustes"))
            .onAppear { hasXkiroKey = XkiroKeychain.hasKey }
            .alert("Importar backup", isPresented: $showImport) {
                TextField(L("Cola o backup…"), text: $importText)
                Button(L("Cancelar"), role: .cancel) {}
                Button(L("Importar")) {
                    if !store.importJSON(importText) { store.show("Backup inválido") }
                    importText = ""
                }
            }
        }
    }

    private func push() async {
        guard !store.state.syncID.isEmpty else { store.show("Cria primeiro a chave"); return }
        syncing = true; defer { syncing = false }
        do {
            try await SyncService.push(state: store.state)
            store.state.lastSync = Date()
            store.show("Backup na nuvem ✓")
        } catch { store.show("Sync falhou — tenta outra vez") }
    }
    private func pull() async {
        guard !store.state.syncID.isEmpty else { store.show("Cria primeiro a chave"); return }
        syncing = true; defer { syncing = false }
        do {
            let remote = try await SyncService.pull(id: store.state.syncID, key: store.state.syncKey)
            store.state = remote
            store.show("Sonhos restaurados da nuvem ✓")
        } catch { store.show("Nada encontrado na nuvem") }
    }
}
