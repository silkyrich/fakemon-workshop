import SwiftUI

struct WorkshopView: View {
    private enum Panel: String, Identifiable {
        case connect, wallet, parent, portrait, idea
        var id: String { rawValue }
    }

    @State private var draft = Creature()
    @State private var dex = [Creature]()
    @State private var tab = Part.body
    @State private var viewingDex = false
    @State private var panel: Panel?
    @State private var key: String?
    @State private var credits = 0
    @State private var notice = ""
    @State private var artStyle = ArtStyle.animated
    @State private var goal = IdeaGoal.dragon
    @State private var suggested: Design?
    @State private var activity = false
    @State private var portraitRequest: UUID?
    @State private var requestSignature = ""
    @State private var codeInput = ""
    @State private var parentKey = ""
    @State private var rewardSource = "Gift"
    @State private var rewardAmount = 15
    @State private var receiptInput = ""
    @State private var outgoing: URL?
    @State private var confirmPublication = false
    private let sources = ["Gift", "Maths", "Tutor", "Chores", "Other"]

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .padding(.horizontal, 24).padding(.vertical, 12)
            if viewingDex { collection } else { workbench }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .task {
            key = WorkshopService.key()
            if let data = UserDefaults.standard.data(forKey: "fakemon.dex"),
               let creatures = try? JSONDecoder().decode([Creature].self, from: data) { dex = creatures.filter { $0.design.isValid } }
            if let data = UserDefaults.standard.data(forKey: "fakemon.draft"),
               let creature = try? JSONDecoder().decode(Creature.self, from: data), creature.design.isValid { draft = creature }
            await refreshWallet()
        }
        .onChange(of: draft) { _, updated in
            if let data = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(data, forKey: "fakemon.draft") }
        }
        .onOpenURL(perform: open)
        .confirmationDialog("Publish this creature?", isPresented: $confirmPublication, titleVisibility: .visible) {
            Button("Publish to the public field guide") { run { try await publish() } }
        } message: {
            Text("This adds the named creature and its portrait to the public website.")
        }
        .sheet(item: $panel) { selection in
            panelView(selection)
                .presentationSizing(.form)
                .interactiveDismissDisabled(activity)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 13) {
            Label("Fakemon Workshop", systemImage: "sparkles")
                .font(.system(.title2, design: .rounded, weight: .black)).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(viewingDex ? "Workshop" : "My Dex", systemImage: viewingDex ? "paintpalette" : "books.vertical") {
                viewingDex.toggle()
                notice = ""
            }
            .buttonStyle(.glass)
            Button("\(credits) credits", systemImage: "seal.fill") { present(.wallet) }
                .buttonStyle(.glass)
        }
    }

    private var workbench: some View {
        GeometryReader { geometry in
            ScrollView {
                Group {
                    if geometry.size.width >= 755 {
                        HStack(alignment: .top, spacing: 18) {
                            specimen.frame(width: (geometry.size.width - 66) * 0.53)
                            controls
                        }
                    } else {
                        VStack(spacing: 18) { specimen; controls }
                    }
                }
                .padding(24)
                .frame(maxWidth: 1280)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var specimen: some View {
        VStack(alignment: .leading, spacing: 12) {
            CreatureCard(creature: draft, key: key, usePortrait: true)
            ViewThatFits(in: .horizontal) {
                HStack { saveButton; evolveButton; portraitButton }
                VStack { HStack { saveButton; evolveButton }; portraitButton }
            }
            if let url = draft.presentation {
                ShareLink(item: url) { Label("Share field card", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.glass)
            } else if draft.portrait != nil {
                Button("Publish to the field guide", systemImage: "arrow.up.right.square") { confirmPublication = true }
                    .buttonStyle(.glass)
                    .disabled(activity)
            }
            if !notice.isEmpty { Text(notice).font(.callout).foregroundStyle(.secondary) }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
    }

    private var saveButton: some View {
        Button("Save to Dex", systemImage: "checkmark") { saveDraft() }
            .buttonStyle(.glassProminent)
            .disabled(activity)
    }

    private var evolveButton: some View {
        Button(draft.stage.cost.map { "Evolve · \($0)" } ?? "Fully evolved", systemImage: "bolt.fill") {
            if key == nil { present(.connect) }
            else { run { try await evolve() } }
        }
        .buttonStyle(.glass)
        .disabled(activity || draft.stage.next == nil)
    }

    private var portraitButton: some View {
        Button("Generate portrait", systemImage: "sparkle") { present(key == nil ? .connect : .portrait) }
            .buttonStyle(.glass)
            .disabled(activity)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                Text("Design bench").font(.system(.title2, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Ask AI", systemImage: "sparkles") { present(.idea) }.buttonStyle(.glass)
            }
            TextField("Creature name", text: $draft.name)
                .textFieldStyle(.roundedBorder).font(.title3.weight(.semibold))
                .accessibilityLabel("Creature name")
            Text("Element").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 91), spacing: 8)], spacing: 8) {
                ForEach(Element.allCases, id: \.self) { element in
                    option(element.rawValue, icon: element.symbol, selected: draft.design.type == element) {
                        var design = draft.design
                        design.type = element
                        draft.updateDesign(design)
                    }
                }
            }
            Divider()
            Picker("Design part", selection: $tab) {
                ForEach(Part.allCases, id: \.self) { part in Text(part.label).tag(part) }
            }
            .pickerStyle(.menu)
            .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                ForEach(tab.options, id: \.self) { value in
                    let part = tab
                    option(part.label(for: value), selected: draft.design.parts[part.rawValue] == value) {
                        var design = draft.design
                        design.parts[part.rawValue] = value
                        draft.updateDesign(design)
                    }
                }
            }
            Divider()
            colourControls(0, title: "Body colour")
            colourControls(1, title: "Accent colour")
        }
        .padding(20)
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
    }

    private func option(_ title: String, icon: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Color.teal.opacity(0.19) : Color(uiColor: .tertiarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 11).strokeBorder(.teal, lineWidth: 2) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func colourControls(_ index: Int, title: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 5)], spacing: 6) {
                ForEach(CreatureColour.allCases, id: \.self) { colour in
                    let selected = draft.design.colours[index] == colour
                    Button {
                        var design = draft.design
                        design.colours[index] = colour
                        draft.updateDesign(design)
                    } label: {
                        RoundedRectangle(cornerRadius: 9).fill(colour.paint)
                            .frame(width: 44, height: 44)
                            .overlay {
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(selected ? Color.primary : .secondary.opacity(0.25), lineWidth: selected ? 3 : 1)
                            }
                            .overlay {
                                if selected { Image(systemName: "checkmark").font(.headline).foregroundStyle(.black) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title), \(colour.rawValue)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var collection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("My Dex").font(.system(.largeTitle, design: .rounded, weight: .black))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("New creature", systemImage: "plus") {
                        draft = Creature(name: "New creature")
                        viewingDex = false
                        notice = ""
                    }
                    .buttonStyle(.glassProminent)
                }
                if dex.isEmpty { Text("Save a creature in the workshop to add it to your Dex.") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 255), spacing: 16)], spacing: 18) {
                    ForEach(dex) { creature in
                        VStack(alignment: .leading, spacing: 9) {
                            CreatureCard(creature: creature, key: key, usePortrait: true)
                            HStack {
                                Button("Edit", systemImage: "square.and.pencil") {
                                    draft = creature
                                    viewingDex = false
                                    notice = ""
                                }
                                .buttonStyle(.glass)
                                if let link = creature.presentation { ShareLink(item: link).buttonStyle(.glass) }
                            }
                        }
                        .padding(12)
                        .background(.background, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private func panelView(_ selection: Panel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(title(selection)).font(.system(.title, design: .rounded, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { panel = nil }
                        .buttonStyle(.glass)
                        .disabled(activity)
                }
                switch selection {
                case .connect:
                    Text("Open the private setup link on this iPad or paste it below.")
                    TextField("Workshop setup link", text: $codeInput).textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Enable workshop", systemImage: "link") { run { try await connect(codeInput) } }
                        .buttonStyle(.glassProminent).disabled(activity)
                case .wallet:
                    Text("\(credits) credits").font(.title2.bold())
                    Text("Use credits to evolve creatures. Your parent can give you a reward link.")
                    TextField("Reward link", text: $codeInput).textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Redeem reward", systemImage: "gift") { run { try await redeem(codeInput) } }
                        .buttonStyle(.glassProminent).disabled(activity)
                    if key == nil {
                        Button("Set up this iPad") { switchPanel(to: .connect) }.buttonStyle(.glass)
                    }
                    Button("Parent credits", systemImage: "person.crop.circle.badge.checkmark") {
                        switchPanel(to: .parent)
                    }
                    .buttonStyle(.glass)
                    .disabled(activity)
                case .parent:
                    parentControls
                case .portrait:
                    Text("The image model uses your current creature as its reference.")
                    Picker("Illustration style", selection: $artStyle) {
                        ForEach(ArtStyle.allCases) { style in Text(style.title).tag(style) }
                    }
                    .pickerStyle(.inline)
                    Button(portraitRequest == nil ? "Generate portrait" : "Check portrait", systemImage: "sparkles") {
                        run { try await generate() }
                    }
                    .buttonStyle(.glassProminent).disabled(activity)
                case .idea:
                    Picker("What should we try?", selection: $goal) {
                        ForEach(IdeaGoal.allCases) { goal in Text(goal.title).tag(goal) }
                    }
                    .pickerStyle(.inline)
                    Button("Get an idea", systemImage: "sparkle") {
                        suggested = nil
                        run {
                            suggested = try await WorkshopService.ask(goal, design: draft.design, key: key)
                            notice = "Preview the new design below."
                        }
                    }
                    .buttonStyle(.glassProminent).disabled(activity)
                    if let suggested {
                        CreatureArt(design: suggested, stage: draft.stage).frame(maxWidth: .infinity).frame(height: 170)
                        Button("Apply this idea", systemImage: "checkmark") {
                            draft.updateDesign(suggested)
                            panel = nil
                            notice = "The design idea was applied."
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                if activity { ProgressView() }
                if !notice.isEmpty { Text(notice).foregroundStyle(.secondary) }
            }
            .padding(24)
        }
    }

    private var parentControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            SecureField("Parent setup key", text: $parentKey).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Create iPad setup link", systemImage: "link") { run { try await createDevice() } }
                .buttonStyle(.glass).disabled(activity || parentKey.isEmpty)
            Divider()
            TextField("Math Steps receipt (optional)", text: $receiptInput)
                .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
            if let receipt = WorkshopService.MathReceipt.parse(receiptInput) {
                Label(receipt.equation, systemImage: "checkmark.circle").font(.headline)
            }
            Picker("Reward source", selection: $rewardSource) {
                ForEach(sources, id: \.self) { Text($0).tag($0) }
            }
            .disabled(!receiptInput.isEmpty)
            Stepper("Credits · \(rewardAmount)", value: $rewardAmount, in: 1...500)
            Button("Create reward link", systemImage: "gift") { run { try await createReward() } }
                .buttonStyle(.glassProminent).disabled(activity || parentKey.isEmpty)
            if let outgoing { ShareLink(item: outgoing) { Label("Share link", systemImage: "square.and.arrow.up") }.buttonStyle(.glass) }
        }
    }

    private func title(_ panel: Panel) -> String {
        switch panel {
        case .connect: "Set up this iPad"
        case .wallet: "Rewards"
        case .parent: "Parent credits"
        case .portrait: "Generate a portrait"
        case .idea: "Get a design idea"
        }
    }

    private func present(_ selection: Panel) {
        notice = ""
        codeInput = ""
        suggested = nil
        outgoing = nil
        panel = selection
    }

    private func switchPanel(to selection: Panel) {
        panel = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            present(selection)
        }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !activity else { return }
        activity = true
        notice = ""
        Task { @MainActor in
            defer { activity = false }
            do { try await operation() } catch { notice = error.localizedDescription }
        }
    }

    private func open(_ url: URL) {
        guard url.scheme == "fakemonworkshop" else { return }
        switch url.host {
        case "setup":
            present(.connect)
            codeInput = url.absoluteString
            run { try await connect(url.absoluteString) }
        case "reward":
            present(.wallet)
            codeInput = url.absoluteString
            run { try await redeem(url.absoluteString) }
        default: break
        }
    }

    private func connect(_ text: String) async throws {
        guard let value = WorkshopService.code(text, route: "setup", prefix: "FP1") else {
            throw WorkshopError("Enter the complete workshop setup link.")
        }
        if let current = key, current != value { throw WorkshopError("This iPad already has a workshop connected.") }
        let result: WorkshopService.Active = try await WorkshopService.get("pass", key: value)
        guard result.active else { throw WorkshopError("The workshop key is inactive.") }
        try WorkshopService.saveKey(value)
        key = value
        await refreshWallet()
        panel = nil
        notice = "Workshop enabled on this iPad."
    }

    private func createDevice() async throws {
        let result: WorkshopService.Device = try await WorkshopService.post(
            "passes", key: parentKey.trimmingCharacters(in: .whitespacesAndNewlines), input: WorkshopService.Empty())
        outgoing = WorkshopService.url("setup", result.pass)
        notice = "Setup link ready. Open it on the iPad that will build the creatures."
    }

    private func createReward() async throws {
        let receipt = WorkshopService.MathReceipt.parse(receiptInput)
        if !receiptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && receipt == nil {
            throw WorkshopError("Paste a complete receipt shared by Math Steps.")
        }
        let input = WorkshopService.GrantInput(amount: rewardAmount, source: receipt == nil ? rewardSource : "Maths",
                                               receipt: receipt?.id)
        let result: WorkshopService.Grant = try await WorkshopService.post(
            "grants", key: parentKey.trimmingCharacters(in: .whitespacesAndNewlines), input: input)
        outgoing = WorkshopService.url("reward", result.code)
        receiptInput = ""
        notice = "Reward link ready."
    }

    private func redeem(_ text: String) async throws {
        guard let key else { throw WorkshopError("Set up this iPad first, then open the reward link again.") }
        guard let code = WorkshopService.code(text, route: "reward", prefix: "FR1") else {
            throw WorkshopError("Enter a complete reward link.")
        }
        let wallet: WorkshopService.Wallet = try await WorkshopService.post("redeem", key: key, input: WorkshopService.Reward(code: code))
        credits = wallet.credits
        codeInput = ""
        notice = "Reward redeemed. You have \(credits) credits."
    }

    private func refreshWallet() async {
        guard let key, let wallet: WorkshopService.Wallet = try? await WorkshopService.get("wallet", key: key) else { return }
        credits = wallet.credits
    }

    private func saveDraft() {
        guard draft.hasValidName else {
            notice = "Enter a name with 2 to 24 letters or numbers."
            return
        }
        draft.name = draft.cleanName
        if let position = dex.firstIndex(where: { $0.id == draft.id }) { dex[position] = draft }
        else { dex.insert(draft, at: 0) }
        if let data = try? JSONEncoder().encode(dex) { UserDefaults.standard.set(data, forKey: "fakemon.dex") }
        notice = "\(draft.name) saved to your Dex."
    }

    private func evolve() async throws {
        guard let key, let next = draft.stage.next else { return }
        guard draft.hasValidName else { throw WorkshopError("Name your creature before evolving it.") }
        let input = WorkshopService.Evolution(creature: draft.id.uuidString, stage: next.rawValue)
        let wallet: WorkshopService.Wallet = try await WorkshopService.post("evolve", key: key, input: input)
        credits = wallet.credits
        draft.stage = next
        draft.portrait = nil
        draft.presentation = nil
        saveDraft()
        notice = "\(draft.name) evolved into a \(next.title)."
    }

    private func generate() async throws {
        guard let key else { return }
        guard draft.hasValidName else { throw WorkshopError("Give your creature a name before making its portrait.") }
        let snapshot = draft
        let renderer = ImageRenderer(content: CreatureArt(design: snapshot.design, stage: snapshot.stage)
            .frame(width: 384, height: 384).background(Color(red: 0.93, green: 0.9, blue: 0.85)))
        renderer.scale = 1
        guard let png = renderer.uiImage?.pngData() else { throw WorkshopError("The creature preview could not be prepared.") }
        let signature = snapshot.id.uuidString + artStyle.rawValue + png.base64EncodedString()
        if requestSignature != signature { portraitRequest = nil }
        let id = portraitRequest ?? UUID()
        portraitRequest = id
        requestSignature = signature
        let input = WorkshopService.PortraitInput(request: id.uuidString, reference: png.base64EncodedString(),
                                                  element: snapshot.design.type.rawValue, style: artStyle.rawValue)
        notice = "Painting your creature…"
        var portrait: WorkshopService.Portrait = try await WorkshopService.post("portraits", key: key, input: input)
        for _ in 0..<45 where portrait.state == "pending" {
            try await Task.sleep(for: .seconds(2))
            portrait = try await WorkshopService.get("portraits/" + portrait.id, key: key)
        }
        if portrait.state == "pending" { throw WorkshopError("It’s still painting. Tap Check portrait to look again.") }
        portraitRequest = nil
        guard portrait.state == "ready" else { throw WorkshopError("The portrait service couldn’t finish this one. Try again.") }
        draft.portrait = portrait.id
        draft.presentation = nil
        saveDraft()
        panel = nil
        notice = "Portrait ready. You can publish it from this card."
    }

    private func publish() async throws {
        guard let key, let portrait = draft.portrait, draft.hasValidName else {
            throw WorkshopError("Give the creature a name and generate a portrait before publishing.")
        }
        let input = WorkshopService.Publication(name: draft.cleanName, element: draft.design.type.rawValue, stage: draft.stage.rawValue)
        let result: WorkshopService.Published = try await WorkshopService.post("portraits/" + portrait + "/publish", key: key, input: input)
        draft.presentation = WorkshopService.fieldCard(result.id)
        saveDraft()
        notice = "Published to the field guide."
    }
}

private struct CreatureCard: View {
    let creature: Creature
    let key: String?
    let usePortrait: Bool
    @State private var painted: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: creature.design.type.atmosphere, startPoint: .topLeading, endPoint: .bottomTrailing)
            if let painted {
                GeometryReader { geometry in
                    Image(uiImage: painted).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }
            } else {
                Circle().strokeBorder(.white.opacity(0.20), style: StrokeStyle(lineWidth: 1, dash: [4, 7])).padding(44)
                CreatureArt(design: creature.design, stage: creature.stage).padding(20)
            }
            LinearGradient(colors: [.black.opacity(0.42), .clear, .clear, .black.opacity(0.72)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading) {
                HStack {
                    Label(creature.design.type.rawValue, systemImage: creature.design.type.symbol)
                    Spacer()
                    Text(creature.stage.title)
                }
                .font(.caption.weight(.heavy))
                Spacer()
                Text(creature.cleanName.isEmpty ? "Unnamed creature" : creature.cleanName)
                    .font(.system(.title, design: .rounded, weight: .black)).lineLimit(2)
            }
            .padding(16).foregroundStyle(.white)
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .task(id: creature.portrait) {
            painted = nil
            guard usePortrait, let id = creature.portrait, let key,
                  let data = try? await WorkshopService.request("portraits/" + id + "/image", key: key),
                  !Task.isCancelled else { return }
            painted = UIImage(data: data)
        }
    }
}
