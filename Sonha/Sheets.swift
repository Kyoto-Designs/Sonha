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

    private var price: Double { Fmt.parseAmount(priceText) }
    private var saved: Double { Fmt.parseAmount(savedText) }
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
        Dream(name: name.isEmpty ? L("O teu sonho") : name, price: max(price, 1),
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
                    Text(valid ? L("É assim que o sonho aparece na lista.")
                               : L("Dá um nome e um preço para guardar."))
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
                        Text(L("Preço alterado por ti."))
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
                        TextField("0", text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(minWidth: 64, idealWidth: 110, maxWidth: 110)
                            .focused($focus, equals: .price)
                        Text("€").foregroundStyle(Ink.dim)
                    }
                    HStack {
                        Text(L("Já guardado"))
                        Spacer()
                        TextField("0", text: $savedText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(minWidth: 64, idealWidth: 110, maxWidth: 110)
                            .focused($focus, equals: .saved)
                        Text("€").foregroundStyle(Ink.dim)
                    }
                    Picker(L("Categoria"), selection: $category) {
                        ForEach(DreamCategory.allCases) { c in
                            Label(L(c.rawValue), systemImage: c.symbol).tag(c)
                        }
                    }
                }

                Section(L("Foto")) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(imageData == nil && imageURL.isEmpty ? L("Escolher foto") : L("Trocar foto"),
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
                        TextField("0", text: $weeklyText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.mono(16))
                            .frame(minWidth: 56, idealWidth: 80, maxWidth: 80)
                            .focused($focus, equals: .weekly)
                        Text("€").foregroundStyle(Ink.dim)
                    }
                }
            }
            .plainList()
            .navigationTitle(existing == nil ? L("Novo sonho") : L("Editar sonho"))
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
        priceText = Fmt.amountText(d.price)
        savedText = Fmt.amountText(d.saved)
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
                priceText = Fmt.amountText(v)
                priceSource = p.source; priceEvidence = p.evidence
                priceRulePattern = p.rulePattern; priceRuleFlags = p.ruleFlags
                verifiedPrice = v; verifiedLink = url
                fetchNote = L("Preço encontrado na página. Confere se é o produto certo — podes corrigir.")
            } else {
                priceText = ""
                priceSource = nil; priceEvidence = nil
                priceRulePattern = nil; priceRuleFlags = nil
                verifiedPrice = nil; verifiedLink = nil
                fetchNote = L("A página não mostrou o preço, por isso fica vazio. Escreve-o tu — nunca invento preços.")
            }
        } catch {
            fetchNote = L("Não consegui ler essa página agora. Mantive o que estava — podes escrever o preço.")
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
        d.weeklyGoal = Fmt.parseAmount(weeklyText)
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
            store.show(Lf("Sonho atualizado — %@", d.name))
        }
        dismiss()
    }
}

struct CreateDreamView: View { var body: some View { DreamFormView() } }
struct EditDreamView: View {
    var dream: Dream
    var body: some View { DreamFormView(existing: dream) }
}

// MARK: - Ajustes (5.2: categorias tipo Ajustes do iPhone)
// À vista só as portas: Estilo, Avisos, Arquivados, Avançado, Sobre.
// Cada categoria é a sua tela; nada fica tudo numa tela só.

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        StyleSettingsView()
                    } label: {
                        SettingsDoor(title: L("Estilo"), symbol: "paintpalette.fill",
                                     tint: Color(red: 0.55, green: 0.36, blue: 1))
                    }
                    NavigationLink {
                        AlertsSettingsView()
                    } label: {
                        SettingsDoor(title: L("Avisos"), symbol: "bell.fill",
                                     tint: Color(red: 1, green: 0.42, blue: 0.21))
                    }
                }
                Section {
                    NavigationLink {
                        ArchivedSettingsView()
                    } label: {
                        SettingsDoor(title: L("Arquivados"), symbol: "archivebox.fill",
                                     tint: Color(red: 0.45, green: 0.52, blue: 0.68))
                    }
                    NavigationLink {
                        AdvancedSettingsView()
                    } label: {
                        SettingsDoor(title: L("Avançado"), symbol: "gearshape.fill",
                                     tint: Color(red: 0.35, green: 0.42, blue: 0.58))
                    }
                }
                Section {
                    NavigationLink {
                        AboutSettingsView()
                    } label: {
                        SettingsDoor(title: L("Sobre"), symbol: "info.circle.fill", tint: Ink.blue)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .plainList()
            .navigationTitle(L("Ajustes"))
        }
    }
}

/// Porta de categoria dos Ajustes (5.3): ícone branco em quadrado
/// colorido, como nos Ajustes do iPhone — sério, mas com vida.
struct SettingsDoor: View {
    var title: String
    var symbol: String
    var tint: Color
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint.gradient,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title).fitLine(0.8)
        }
        .accessibilityElement()
        .accessibilityLabel(title)
    }
}

struct StyleSettingsView: View {
    @AppStorage("sonha-theme") private var themeRaw = ThemeMode.system.rawValue
    @AppStorage("sonha-glass-style") private var glassRaw = GlassStyle.liquid.rawValue
    @AppStorage("sonha-user-accent-hex") private var userAccent = ""
    @AppStorage("sonha-tutorial-done") private var tutorialDone = false
    @AppStorage("sonha-intro-done") private var introDone = false
    @State private var customAccent = Ink.blue

    var body: some View {
        Form {
            Section {
                Picker(L("Tema"), selection: $themeRaw) {
                    ForEach(ThemeMode.allCases) { t in Text(t.label).tag(t.rawValue) }
                }
                .pickerStyle(.segmented)
                Toggle("Liquid Glass", isOn: Binding(
                    get: { glassRaw == GlassStyle.liquid.rawValue },
                    set: { glassRaw = $0 ? GlassStyle.liquid.rawValue : GlassStyle.frosty.rawValue }))
                HStack(spacing: 12) {
                    Image(systemName: "sparkles").foregroundStyle(Ink.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(glassRaw == GlassStyle.liquid.rawValue ? "Liquid Glass" : "Frosty Glass")
                            .font(.system(size: 15, weight: .semibold))
                            .fitLine(0.75)
                        Text(glassRaw == GlassStyle.liquid.rawValue
                             ? L("Vidro que reage ao toque.")
                             : L("Vidro calmo, só desfocado."))
                            .font(.system(size: 13)).foregroundStyle(Ink.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 12)
                    Text("Aa").font(.system(size: 17, weight: .bold))
                        .frame(width: 52, height: 52)
                        .glassSurface(radius: 999, tinted: true)
                }
                .animation(.spring(response: 0.45, dampingFraction: 0.88), value: glassRaw)
            }
            Section(L("Cor de destaque")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 56),
                                             spacing: 12)],
                          alignment: .leading, spacing: 12) {
                    ForEach(["#2979FF", "#7C4DFF", "#FF4081", "#00C853", "#FF9100", "#00B8D4",
                             "#5856D6", "#FF2D55", "#64D2FF", "#00C7A5", "#FF3B30", "#B8860B"], id: \.self) { hex in
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                userAccent = hex
                                if let c = Color(hex: hex) { customAccent = c }
                            }
                        } label: {
                            Circle().fill(Color(hex: hex) ?? .blue)
                                .frame(width: 34, height: 34)
                                .frame(width: 44, height: 44)
                                .overlay {
                                    if userAccent == hex {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .overlay {
                                    if userAccent == hex {
                                        Circle().stroke(Color.white.opacity(0.9), lineWidth: 2)
                                            .frame(width: 30, height: 30)
                                    }
                                }
                                .scaleEffect(userAccent == hex ? 1.12 : 1)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(L("Cor de destaque"))
                    }
                    ColorPicker("", selection: $customAccent, supportsOpacity: false)
                        .labelsHidden()
                        .onChange(of: customAccent) { _, c in userAccent = c.hexString }
                        .accessibilityLabel(L("Cor personalizada"))
                }
                .padding(.vertical, 4)
            }
            Section(L("Ícone do app")) {
                AppIconPicker()
                    .padding(.vertical, 4)
            }
            Section {
                Button(L("Ver introdução outra vez")) { introDone = false; tutorialDone = false }
                Button(L("Ver tutorial outra vez")) { tutorialDone = false }
            }
        }
        .plainList()
        .navigationTitle(L("Estilo"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AlertsSettingsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Form {
            Section {
                Toggle(L("Notificações de progresso"), isOn: Binding(
                    get: { store.state.notificationsEnabled },
                    set: { on in
                        if on { store.requestNotifications() }
                        else { store.state.notificationsEnabled = false }
                    }))
                Toggle(L("Alerta de queda de preço"), isOn: $store.state.priceAlertsEnabled)
            }
        }
        .plainList()
        .navigationTitle(L("Avisos"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ArchivedSettingsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            let archived = store.state.dreams.filter { $0.archived }
            if archived.isEmpty {
                Text(L("Nenhum sonho arquivado.")).foregroundStyle(Ink.dim)
            } else {
                ForEach(archived) { d in
                    HStack(spacing: 12) {
                        Text(d.name).fitLine(0.75).layoutPriority(1)
                        Spacer(minLength: 8)
                        Button(L("Restaurar")) {
                            var x = d; x.archived = false; store.updateDream(x)
                            store.show(Lf("Restaurado — %@", d.name))
                        }
                        .foregroundStyle(Ink.blue)
                        .fitLine(0.8)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { store.deleteDream(d.id) } label: {
                            Label(L("Apagar"), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .plainList()
        .navigationTitle(L("Arquivados"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// Avançado escondido: linguagem simples, só quem procura encontra.
struct AdvancedSettingsView: View {
    @EnvironmentObject var store: Store
    @State private var syncing = false
    @State private var importText = ""
    @State private var showImport = false
    @State private var xkiroField = ""
    @State private var hasXkiroKey = XkiroKeychain.hasKey

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Ajuda extra para preços"))
                        .font(.system(size: 15, weight: .semibold))
                    HStack(spacing: 8) {
                        Circle().fill(hasXkiroKey ? Ink.blue : Ink.faint)
                            .frame(width: 8, height: 8)
                        Text(hasXkiroKey ? L("Ligada") : L("Não ligada"))
                            .font(.system(size: 15, weight: .medium))
                    }
                    SecureField(L("Cola a tua chave…"), text: $xkiroField)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .font(.mono(14))
                    Button(hasXkiroKey ? L("Substituir chave") : L("Guardar chave")) {
                        if XkiroKeychain.save(xkiroField) {
                            xkiroField = ""; hasXkiroKey = true
                            store.show(L("Chave guardada ✓"))
                        } else {
                            store.show(L("Não consegui guardar a chave"))
                        }
                    }
                    .disabled(xkiroField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasXkiroKey {
                        Button(L("Apagar chave"), role: .destructive) {
                            XkiroKeychain.delete()
                            xkiroField = ""; hasXkiroKey = false
                            store.show(L("Chave apagada"))
                        }
                    }
                    Text(L("Ajuda a encontrar o preço quando a página o esconde. A chave fica só neste iPhone."))
                        .font(.system(size: 13)).foregroundStyle(Ink.dim)
                }
                .padding(.vertical, 4)
            }
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Guardar noutro aparelho"))
                        .font(.system(size: 15, weight: .semibold))
                    if store.state.syncID.isEmpty {
                        Button(L("Criar chave")) {
                            store.state.syncID = "sonha-" + String(UUID().uuidString.prefix(8)).lowercased()
                            store.state.syncKey = UUID().uuidString + UUID().uuidString
                            store.show(L("Chave criada"))
                        }
                    } else {
                        HStack(spacing: 8) {
                            Circle().fill(Ink.blue).frame(width: 8, height: 8)
                            Text(store.state.lastSync.map {
                                Lf("Ligado · %@", Fmt.date($0))
                            } ?? L("Ligado"))
                                .font(.system(size: 15, weight: .medium))
                        }
                        Button(syncing ? L("A guardar…") : L("Enviar cópia")) {
                            Task { await push() }
                        }
                        .disabled(syncing)
                        Button(L("Trazer de volta")) {
                            Task { await pull() }
                        }
                        .disabled(syncing)
                    }
                    Text(L("Uma cópia dos teus sonhos, protegida pela tua chave."))
                        .font(.system(size: 13)).foregroundStyle(Ink.dim)
                }
                .padding(.vertical, 4)
            }
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Os teus dados"))
                        .font(.system(size: 15, weight: .semibold))
                    ShareLink(item: store.exportJSON()) {
                        Label(L("Exportar cópia"), systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImport = true
                    } label: {
                        Label(L("Trazer cópia"), systemImage: "square.and.arrow.down")
                    }
                    ShareLink(item: store.exportCSV()) {
                        Label(L("Exportar movimentos"), systemImage: "tablecells")
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .plainList()
        .navigationTitle(L("Avançado"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { hasXkiroKey = XkiroKeychain.hasKey }
        .alert(L("Trazer cópia"), isPresented: $showImport) {
            TextField(L("Cola a cópia…"), text: $importText)
            Button(L("Cancelar"), role: .cancel) {}
            Button(L("Importar")) {
                if !store.importJSON(importText) { store.show(L("Cópia inválida")) }
                importText = ""
            }
        }
    }

    private func push() async {
        guard !store.state.syncID.isEmpty else { store.show(L("Cria primeiro a chave")); return }
        syncing = true; defer { syncing = false }
        do {
            try await SyncService.push(state: store.state)
            store.state.lastSync = Date()
            store.show(L("Cópia guardada ✓"))
        } catch { store.show(L("Não deu — tenta outra vez")) }
    }
    private func pull() async {
        guard !store.state.syncID.isEmpty else { store.show(L("Cria primeiro a chave")); return }
        syncing = true; defer { syncing = false }
        do {
            let remote = try await SyncService.pull(id: store.state.syncID, key: store.state.syncKey)
            store.state = remote
            store.migrateToMovements()
            store.show(L("Os teus sonhos voltaram ✓"))
        } catch { store.show(L("Nada encontrado")) }
    }
}

struct AboutSettingsView: View {
    var body: some View {
        List {
            Section {
                Text("[Dream] \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "5.4")")
                    .font(.system(size: 16, weight: .semibold))
                Text(L("Só sonhos, no teu estilo."))
                    .font(.system(size: 14)).foregroundStyle(Ink.dim)
            }
        }
        .listStyle(.insetGrouped)
        .plainList()
        .navigationTitle(L("Sobre"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
