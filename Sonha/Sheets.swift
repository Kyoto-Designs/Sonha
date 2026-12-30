import SwiftUI
import PhotosUI

// Criar / editar sonho — link busca foto+preço reais, tudo corrigível à mão.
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
    // Evidência do preço (3.2): só vale para o link e valor verificados.
    // Mexer no preço ou no link à mão desliga o chip — nada de meia-verdade.
    @State private var priceSource: String? = nil
    @State private var priceEvidence: String? = nil
    @State private var priceRulePattern: String? = nil
    @State private var priceRuleFlags: String? = nil
    @State private var verifiedPrice: Double? = nil
    @State private var verifiedLink: String? = nil
    @State private var photo: PhotosPickerItem? = nil
    @State private var loaded = false
    @State private var imageTick = 0
    @FocusState private var focus: Field?
    enum Field: Hashable { case link, name, price, saved, weekly }

    private var price: Double { Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && price > 0 }
    private var linkTrimmed: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Chip só quando preço+link atuais são exatamente os verificados.
    private var evidenceApplies: Bool {
        guard let verifiedPrice, verifiedLink == linkTrimmed,
              !(priceEvidence?.isEmpty ?? true) else { return false }
        return abs(price - verifiedPrice) < 0.005
    }
    private var ruleApplies: Bool {
        verifiedLink == linkTrimmed && !(priceRulePattern?.isEmpty ?? true)
    }

    var body: some View {
        ZStack {
            SonhaBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(existing == nil ? "novo" : "editar").font(.hand(38)).foregroundStyle(Ink.text)
                        Text("[").font(.system(size: 30, weight: .light)).foregroundStyle(Ink.blue)
                        Text("sonho").font(.hand(38)).foregroundStyle(Ink.text)
                        Text("]").font(.system(size: 30, weight: .light)).foregroundStyle(Ink.blue)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Ink.text)
                                .frame(width: 38, height: 38)
                                .liquidGlass(in: Circle())
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel("Fechar")
                    }

                    previewCard

                    field("01 · Link do produto (opcional)") {
                        HStack(spacing: 10) {
                            input("Cola o link…", text: $link, keyboard: .URL, focusField: .link)
                            Button { Task { await fetch() } } label: {
                                Group {
                                    if fetching { ProgressView().tint(Ink.text) }
                                    else {
                                        Text("Buscar").font(.system(size: 15, weight: .bold))
                                            .foregroundStyle(Ink.text)
                                    }
                                }
                                .frame(width: 74, height: 48)
                                .liquidGlassCapsule(tint: Ink.blue)
                            }
                            .buttonStyle(PressScaleStyle())
                            .disabled(link.isEmpty || fetching)
                            .opacity(link.isEmpty ? 0.45 : 1)
                        }
                    }
                    if evidenceApplies {
                        VStack(alignment: .leading, spacing: 6) {
                            PriceEvidenceChip(source: priceSource, hasRule: ruleApplies)
                            if let evidence = priceEvidence {
                                Text(evidence).font(.mono(11)).foregroundStyle(Ink.faint)
                                    .lineLimit(2)
                            }
                        }
                        .transition(.scale(scale: 0.85, anchor: .leading).combined(with: .opacity))
                    } else if verifiedPrice != nil, price > 0 {
                        Text("Preço ou link alterado à mão — a evidência já não cobre este valor, fica manual.")
                            .font(.system(size: 13)).foregroundStyle(Ink.dim)
                    }
                    if let note = fetchNote {
                        Text(note).font(.system(size: 13)).foregroundStyle(Ink.dim)
                    }

                    field("02 · Nome") { input("Ex.: iPad Air", text: $name, focusField: .name) }
                    HStack(spacing: 12) {
                        field("Preço €") { input("0", text: $priceText, keyboard: .decimalPad, mono: true, focusField: .price) }
                        field("Já guardado €") { input("0", text: $savedText, keyboard: .decimalPad, mono: true, focusField: .saved) }
                    }
                    field("Foto") {
                        HStack(spacing: 10) {
                            PhotosPicker(selection: $photo, matching: .images) {
                                HStack(spacing: 8) {
                                    Image(systemName: "photo")
                                    Text(imageData == nil ? "Escolher foto" : "Trocar foto")
                                }
                                .font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                                .padding(.horizontal, 18).padding(.vertical, 13)
                                .liquidGlassCapsule()
                            }
                            .buttonStyle(PressScaleStyle())
                            if imageData != nil || !imageURL.isEmpty {
                                HStack(spacing: 5) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Ink.blue)
                                    Text("Foto pronta").font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Ink.text)
                                }
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                                Button("Remover") {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                        imageData = nil; imageURL = ""
                                    }
                                }
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.dim)
                            }
                        }
                    }
                    field("Categoria") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LiquidGlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                ForEach(DreamCategory.allCases) { c in
                                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { category = c } } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: c.symbol).font(.system(size: 12))
                                            Text(c.rawValue).font(.system(size: 14, weight: .semibold))
                                        }
                                        .foregroundStyle(category == c ? Ink.text : Ink.dim)
                                        .padding(.horizontal, 14).padding(.vertical, 10)
                                        .liquidGlassCapsule(tint: category == c ? Ink.blue : nil)
                                    }
                                    .buttonStyle(PressScaleStyle())
                                    .accessibilityAddTraits(category == c ? .isSelected : [])
                                }
                            }
                            }
                            .sensoryFeedback(.selection, trigger: category)
                        }
                    }
                    field("03 · Arredondar objetivo") {
                        Menu {
                            ForEach(Rounding.allCases) { r in
                                Button(r.rawValue) { rounding = r }
                            }
                        } label: {
                            HStack {
                                Text(rounding.rawValue).font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Ink.text)
                                Spacer()
                                if price > 0 {
                                    Text("→ \(Fmt.eur(rounding.apply(price)))")
                                        .font(.mono(14, .semibold)).foregroundStyle(Ink.blue)
                                }
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 12)).foregroundStyle(Ink.dim)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .glassCard(radius: 16)
                        }
                    }
                    field("Meta semanal € (opcional)") {
                        input("Ex.: 20", text: $weeklyText, keyboard: .decimalPad, mono: true, focusField: .weekly)
                    }

                    Button { save() } label: {
                        Text(existing == nil ? "Guardar sonho" : "Guardar alterações")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(valid ? Ink.text : Ink.dim)
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                            .liquidGlassCapsule(tint: valid ? Ink.blue : nil)
                    }
                    .buttonStyle(PressScaleStyle())
                    .disabled(!valid)
                    if !valid {
                        Text(name.trimmingCharacters(in: .whitespaces).isEmpty
                             ? "Dá um nome ao sonho para guardar."
                             : "Falta o preço — cola um link ou escreve-o.")
                            .font(.system(size: 13)).foregroundStyle(Ink.dim)
                            .transition(.opacity)
                    }
                    Spacer(minLength: 30)
                }
                .padding(22)
                .readableWidth()
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: imageTick)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Feito") { focus = nil }.fontWeight(.semibold)
            }
        }
        .onAppear { load() }
        .onChange(of: photo) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                        imageData = data; imageTick += 1
                    }
                }
            }
        }
    }

    private var previewCard: some View {
        let draft = Dream(name: name.isEmpty ? "O teu sonho" : name, price: max(price, 1),
                          saved: Double(savedText.replacingOccurrences(of: ",", with: ".")) ?? 0,
                          category: category, imageURL: imageURL, imageData: imageData,
                          rounding: rounding)
        return DreamCard(dream: draft) {}
            .allowsHitTesting(false)
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: name)
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: priceText)
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: category)
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: imageURL)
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
            withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) {
                if !p.title.isEmpty { name = String(p.title.prefix(60)) }
                if !p.imageURL.isEmpty { imageURL = p.imageURL; imageData = nil; imageTick += 1 }
            }
            if p.hasVerifiedPrice, let v = p.price {
                priceText = String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
                priceSource = p.source; priceEvidence = p.evidence
                priceRulePattern = p.rulePattern; priceRuleFlags = p.ruleFlags
                verifiedPrice = v; verifiedLink = url
                fetchNote = "Preço verificado com evidência da página — confere se é mesmo o produto certo. Podes corrigir à mão."
            } else {
                // Sem evidência: preço fica VAZIO. Nunca inventar.
                priceText = ""
                priceSource = nil; priceEvidence = nil
                priceRulePattern = nil; priceRuleFlags = nil
                verifiedPrice = nil; verifiedLink = nil
                if p.aiAttempted {
                    fetchNote = "Nem a leitura estrita nem a IA :free encontraram evidência do preço nesta página. Escreve-o à mão — nunca invento preços."
                } else if XkiroKeychain.hasKey {
                    fetchNote = "A loja não mostrou evidência do preço. Escreve-o à mão — nunca invento preços."
                } else {
                    fetchNote = "A loja não mostrou evidência do preço, por isso fica vazio. Escreve-o à mão — ou cola a tua key Xkiro em Ajustes → IA Xkiro para tentar com IA :free. Nunca invento preços."
                }
            }
        } catch {
            // Erro de rede/servidor: não apaga o que já estava (manual ou
            // verificado antes) — só não inventa nada novo.
            fetchNote = "Não consegui ler essa página agora. Mantive o que estava — podes escrever o preço à mão. Nunca invento preços."
        }
    }

    private func save() {
        var d = existing ?? Dream(name: "", price: 0)
        d.name = name.trimmingCharacters(in: .whitespaces)
        d.price = price
        d.saved = Double(savedText.replacingOccurrences(of: ",", with: ".")) ?? d.saved
        d.link = link.trimmingCharacters(in: .whitespaces)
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

    @ViewBuilder private func field<Content: View>(_ label: String,
                                                   @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label.uppercased()).font(.mono(10, .semibold)).kerning(1.8).foregroundStyle(Ink.faint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func input(_ placeholder: String, text: Binding<String>,
                       keyboard: UIKeyboardType = .default, mono: Bool = false,
                       focusField: Field? = nil) -> some View {
        let active = focusField != nil && focus == focusField
        return TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .focused($focus, equals: focusField)
            .autocorrectionDisabled(keyboard == .URL)
            .textInputAutocapitalization(keyboard == .URL ? .never : .sentences)
            .font(mono ? .mono(16) : .system(size: 16))
            .foregroundStyle(Ink.text)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .glassCard(radius: 16, focused: active)
    }
}

struct CreateDreamView: View { var body: some View { DreamFormView() } }
struct EditDreamView: View {
    var dream: Dream
    var body: some View { DreamFormView(existing: dream) }
}

// MARK: - Ajustes

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var syncing = false
    @State private var importText = ""
    @State private var showImport = false
    @State private var xkiroField = ""
    @State private var hasXkiroKey = XkiroKeychain.hasKey

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("[").font(.system(size: 30, weight: .light)).foregroundStyle(Ink.blue)
                    Text("ajustes").font(.hand(40)).foregroundStyle(Ink.text)
                    Text("]").font(.system(size: 30, weight: .light)).foregroundStyle(Ink.blue)
                }

                section("Avisos") {
                    toggleRow("Notificações de progresso", "25%, 50%, 75%, conquistado",
                              isOn: Binding(get: { store.state.notificationsEnabled },
                                            set: { on in
                                                if on { store.requestNotifications() }
                                                else { store.state.notificationsEnabled = false }
                                            }))
                    toggleRow("Alerta de queda de preço", "Quando um link ficar mais barato",
                              isOn: $store.state.priceAlertsEnabled)
                }

                section("IA Xkiro · modelos :free") {
                    HStack(spacing: 8) {
                        Circle().fill(hasXkiroKey ? Ink.blue : Ink.faint)
                            .frame(width: 8, height: 8)
                        Text(hasXkiroKey
                             ? "Ligada — key guardada no Keychain deste iPhone"
                             : "Não ligada — sem key, preço sem evidência fica manual")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
                    }
                    Text("Quando a leitura estrita do link não encontra evidência do preço, a IA tenta ler a página (só modelos :free) e só aceita preço com evidência. Cola a key uma vez: fica só no Keychain deste iPhone, nunca vai no IPA, no repo, no backup nem no sync. Só é enviada por HTTPS ao backend do Sonha no momento de chamar o xkiro.")
                        .font(.system(size: 13)).foregroundStyle(Ink.dim)
                    SecureField("Cola a key Xkiro…", text: $xkiroField)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .font(.mono(14)).foregroundStyle(Ink.text)
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        .glassCard(radius: 26)
                    LiquidGlassGroup(spacing: 10) {
                        HStack(spacing: 10) {
                            Button {
                                if XkiroKeychain.save(xkiroField) {
                                    xkiroField = ""
                                    hasXkiroKey = true
                                    store.show("Key Xkiro guardada no Keychain ✓")
                                } else {
                                    store.show("Não consegui guardar a key")
                                }
                            } label: {
                                Text(hasXkiroKey ? "Substituir key" : "Guardar key")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(xkiroField.isEmpty ? Ink.dim : Ink.text)
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .liquidGlassCapsule(tint: xkiroField.isEmpty ? nil : Ink.blue)
                            }
                            .buttonStyle(PressScaleStyle())
                            .disabled(xkiroField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            if hasXkiroKey {
                                Button {
                                    XkiroKeychain.delete()
                                    xkiroField = ""
                                    hasXkiroKey = false
                                    store.show("Key Xkiro apagada")
                                } label: {
                                    Text("Apagar key")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.red)
                                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                                        .liquidGlassCapsule(tint: Color.red.opacity(0.22), glow: false)
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                    }
                }

                section("Sincronização Cloudflare") {
                    if store.state.syncID.isEmpty {
                        Text("Backup dos sonhos na nuvem, protegido pela tua chave.")
                            .font(.system(size: 14)).foregroundStyle(Ink.dim)
                    } else {
                        HStack(spacing: 8) {
                            Circle().fill(Ink.blue).frame(width: 8, height: 8)
                            Text("Sincronização ativa\(store.state.lastSync.map { " · " + Fmt.date($0) } ?? "")")
                                .font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
                        }
                        DisclosureGroup {
                            Text(store.state.syncID)
                                .font(.mono(11)).foregroundStyle(Ink.faint)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 4)
                        } label: {
                            Text("Detalhes").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Ink.dim)
                        }
                        .tint(Ink.dim)
                    }
                    HStack(spacing: 10) {
                        settingsButton(syncing ? "A sincronizar…" : "Enviar backup", icon: "icloud.and.arrow.up") {
                            Task { await push() }
                        }
                        settingsButton("Restaurar", icon: "icloud.and.arrow.down") {
                            Task { await pull() }
                        }
                    }
                    if store.state.syncID.isEmpty {
                        settingsButton("Criar chave de sincronização", icon: "key") {
                            store.state.syncID = "sonha-" + String(UUID().uuidString.prefix(8)).lowercased()
                            store.state.syncKey = UUID().uuidString + UUID().uuidString
                            store.show("Chave criada — guarda-a no backup")
                        }
                    }
                }

                section("Dados") {
                    ShareLink(item: store.exportJSON()) {
                        settingsLabel("Exportar backup", icon: "square.and.arrow.up")
                    }
                    settingsButton("Importar backup", icon: "square.and.arrow.down") { showImport = true }
                    ShareLink(item: store.exportCSV()) {
                        settingsLabel("Exportar contribuições (CSV)", icon: "tablecells")
                    }
                }

                section("Arquivados") {
                    let archived = store.state.dreams.filter { $0.archived }
                    if archived.isEmpty {
                        Text("Nenhum sonho arquivado.").font(.system(size: 14)).foregroundStyle(Ink.dim)
                    } else {
                        ForEach(archived) { d in
                            HStack {
                                Text(d.name).font(.system(size: 15)).foregroundStyle(Ink.text).lineLimit(1)
                                Spacer()
                                Button("Restaurar") {
                                    var x = d; x.archived = false; store.updateDream(x)
                                }
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.blue)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Make your dreams tangible.")
                        .font(.system(size: 16, weight: .semibold, design: .serif).italic())
                        .foregroundStyle(Ink.text)
                    Text("[ Sonha ] 3.2 · preto, branco e azul · só sonhos 🖤")
                        .font(.mono(12)).foregroundStyle(Ink.faint)
                }
                Spacer(minLength: 148)
            }
            .padding(.horizontal, 22).padding(.top, 18)
            .readableWidth()
        }
        .onAppear { hasXkiroKey = XkiroKeychain.hasKey }
        .alert("Importar backup", isPresented: $showImport) {
            TextField("Cola o backup…", text: $importText)
            Button("Cancelar", role: .cancel) {}
            Button("Importar") {
                if !store.importJSON(importText) { store.show("Backup inválido") }
                importText = ""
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

    @ViewBuilder private func section<Content: View>(_ title: String,
                                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased()).font(.mono(10, .semibold)).kerning(1.8).foregroundStyle(Ink.faint)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .glassCard(radius: 20)
    }

    private func toggleRow(_ title: String, _ subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                Text(subtitle).font(.system(size: 13)).foregroundStyle(Ink.dim)
            }
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().tint(Ink.blue)
        }
        .accessibilityElement(children: .combine)
    }

    private func settingsLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Ink.blue)
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Ink.faint)
        }
        .padding(.vertical, 6)
    }

    private func settingsButton(_ title: String, icon: String, act: @escaping () -> Void) -> some View {
        Button(action: act) { settingsLabel(title, icon: icon) }
    }
}
