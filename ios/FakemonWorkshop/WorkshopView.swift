import PhotosUI
import SwiftUI

struct WorkshopView: View {
    private enum Panel: String, Identifiable {
        case connect, wallet, parent, portrait, idea, history, edition, publication, voice, colours
        var id: String { rawValue }
    }

    @State private var draft = Creature()
    @State private var dex = [Creature]()
    @State private var editions = [StudioEdition]()
    @State private var activeEdition: UUID?
    @State private var editionTitle = ""
    @State private var editionStyle = ArtStyle.field
    @State private var regionTitle = ""
    @State private var publicationDex = ""
    @State private var publicationStyle: ArtStyle?
    @State private var voiceUndo: (creature: UUID, previous: Design, applied: Design)?
    @State private var tab = Part.body
    @State private var mode = StudioMode.sculpt
    @State private var artSource = StudioMode.sculpt
    @State private var sketch = StudioSketch()
    @State private var ink = StudioInk.charcoal
    @State private var thickInk = false
    @State private var photoItem: PhotosPickerItem?
    @State private var colourChannel = 0
    @State private var includeSculpture = false
    @State private var renderReferences = false
    @State private var illustrations: [WorkshopService.Illustration] = []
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
        .background(StudioPalette.shell.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(StudioPalette.mint)
        .task {
            key = WorkshopService.key()
            if let data = UserDefaults.standard.data(forKey: "fakemon.editions"),
               let stored = try? JSONDecoder().decode([StudioEdition].self, from: data) {
                editions = stored
            }
            if let data = UserDefaults.standard.data(forKey: "fakemon.dex"),
               let creatures = try? JSONDecoder().decode([Creature].self, from: data) { dex = creatures.filter { $0.design.isValid } }
            if let data = UserDefaults.standard.data(forKey: "fakemon.draft"),
               let creature = try? JSONDecoder().decode(Creature.self, from: data), creature.design.isValid { draft = creature }
            sketch = StudioSketch.load(for: draft.id)
            async let capabilities: WorkshopService.Capabilities? = try? WorkshopService.get("health", key: key ?? "")
            await refreshWallet()
            renderReferences = await capabilities?.renderReferences == true
        }
        .onChange(of: draft) { _, updated in
            if let data = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(data, forKey: "fakemon.draft") }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            let creature = draft.id
            Task {
                defer { if photoItem == item { photoItem = nil } }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let photo = StudioSketch.importPhoto(data) else {
                        throw WorkshopError("This photo could not be opened.")
                    }
                    guard draft.id == creature, photoItem == item else { return }
                    var next = sketch
                    next.photo = photo
                    updateSketch(next)
                } catch {
                    if draft.id == creature, photoItem == item { notice = error.localizedDescription }
                }
            }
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
        HStack(spacing: 14) {
            Image(systemName: "leaf.fill")
                .foregroundStyle(StudioPalette.shell)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(StudioPalette.mint, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            Text("Fakemon Workshop")
                .font(.system(.title2, design: .serif, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if !viewingDex {
                Button("Voice", systemImage: "mic.fill") { present(.voice) }
                    .buttonStyle(.glass)
            }
            Button(viewingDex ? "Workshop" : "My Dex", systemImage: viewingDex ? "paintpalette" : "books.vertical") {
                viewingDex.toggle()
                notice = ""
            }
            .buttonStyle(.glass)
            Button("\(credits) credits", systemImage: "seal") { present(.wallet) }
                .buttonStyle(.glass)
        }
        .controlSize(.large)
    }

    private var workbench: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 865
            let canvasHeight = wide ? max(380, geometry.size.height - 124) : min(570, geometry.size.width - 48)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    modePicker
                    if wide {
                        HStack(alignment: .top, spacing: 24) {
                            studioStage(height: canvasHeight)
                            ScrollView {
                                inspector
                                    .padding(.bottom, 2)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                            .frame(width: min(350, geometry.size.width * 0.34))
                            .frame(maxHeight: canvasHeight + 54)
                        }
                    } else {
                        studioStage(height: canvasHeight)
                        inspector
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .frame(maxWidth: 1540)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            ForEach(StudioMode.allCases) { item in
                Button {
                    if item == .portrait, mode != .portrait {
                        artSource = mode == .draw && sketch.hasContent ? .draw : .sculpt
                    }
                    mode = item
                    notice = ""
                } label: {
                    Label(item.rawValue, systemImage: item.symbol)
                        .lineLimit(1)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(mode == item ? StudioPalette.shell : .white)
                        .background(mode == item ? StudioPalette.mint : StudioPalette.control, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == item ? .isSelected : [])
            }
        }
        .frame(maxWidth: 466)
    }

    private func studioStage(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 28).fill(StudioPalette.inspector)
                if mode == .draw {
                    SketchSurface(sketch: sketch, ink: ink, thick: thickInk) { stroke in
                        var next = sketch
                        next.strokes.append(stroke)
                        updateSketch(next)
                    }
                    .id(draft.id)
                    .accessibilityIdentifier("drawing-surface")
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 10))
                    .padding(24)
                } else if mode == .portrait, draft.portrait != nil {
                    CreatureCard(creature: draft, key: key, usePortrait: true)
                        .padding(18)
                } else {
                    StudioGrid()
                        .clipShape(.rect(cornerRadius: 28))
                    Circle().strokeBorder(StudioPalette.label.opacity(0.28), style: StrokeStyle(dash: [4, 8]))
                        .aspectRatio(1, contentMode: .fit).padding(42)
                        .accessibilityHidden(true)
                    if mode == .portrait, artSource == .draw {
                        SketchPaper(sketch: sketch)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 10))
                            .padding(35)
                    } else {
                        CreatureArt(design: draft.design, stage: draft.stage)
                            .aspectRatio(1, contentMode: .fit).padding(36)
                            .shadow(color: .black.opacity(0.26), radius: 30, y: 18)
                    }
                    VStack {
                        HStack(spacing: 8) {
                            Label(draft.design.type.rawValue, systemImage: draft.design.type.symbol)
                            Spacer()
                            Text(draft.stage.title)
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(StudioPalette.label)
                        Spacer()
                        HStack {
                            Text(draft.cleanName.isEmpty ? "Unnamed creature" : draft.cleanName)
                                .font(.system(.largeTitle, design: .serif, weight: .bold))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(24)
                    .allowsHitTesting(false)
                }
            }
            .frame(height: height)
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.11), lineWidth: 1) }
            ViewThatFits(in: .horizontal) {
                HStack { saveButton; evolveButton; publicAction }
                VStack(alignment: .leading) { HStack { saveButton; evolveButton }; publicAction }
            }
            .controlSize(.large)
            if !notice.isEmpty {
                Text(notice).font(.callout).foregroundStyle(StudioPalette.label)
                    .accessibilityIdentifier("studio-notice")
            }
        }
    }

    private var selectedEdition: StudioEdition? {
        editions.first { $0.id == activeEdition }
    }

    private var artStyles: [ArtStyle] {
        renderReferences ? ArtStyle.allCases : [.animated, .field, .card]
    }

    @ViewBuilder
    private var publicAction: some View {
        if let url = draft.presentation {
            ShareLink(item: url) { Label("Share field card", systemImage: "square.and.arrow.up") }
                .buttonStyle(.glass)
        } else if draft.portrait != nil {
            Button("Publish", systemImage: "arrow.up.right.square") {
                if renderReferences {
                    openPublication()
                } else {
                    confirmPublication = true
                }
            }
                .buttonStyle(.glass)
                .disabled(activity)
        }
    }

    private var saveButton: some View {
        Button("Save to Dex", systemImage: "checkmark") { saveDraft() }
            .buttonStyle(.glass)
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

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch mode {
            case .sculpt: sculptControls
            case .draw: drawControls
            case .portrait: illustrationControls
            }
        }
        .padding(17)
        .background(StudioPalette.inspector, in: RoundedRectangle(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.09)) }
        .tint(StudioPalette.mint)
    }

    private var sculptControls: some View {
        Group {
            HStack {
                Text("Form").font(.system(.title, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Ask AI", systemImage: "sparkles") { present(.idea) }.buttonStyle(.glass)
            }
            nameField
            Button { present(.colours) } label: {
                HStack {
                    Label("Colours", systemImage: "paintpalette")
                    Spacer()
                    ForEach(0..<draft.design.colours.count, id: \.self) { index in
                        Circle().fill(draft.design.colours[index].paint)
                            .frame(width: 19, height: 19)
                            .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
                    }
                }
                .frame(minHeight: 34)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Colours")
            .accessibilityValue("Body \(draft.design.colours[0].rawValue), accent \(draft.design.colours[1].rawValue)")
            Text("Element").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 83), spacing: 7)], spacing: 7) {
                ForEach(Element.allCases, id: \.self) { element in
                    option(element.rawValue, icon: element.symbol, selected: draft.design.type == element) {
                        var design = draft.design
                        design.type = element
                        draft.updateDesign(design)
                    }
                }
            }
            Picker("Part", selection: $tab) {
                ForEach(Part.allCases, id: \.self) { part in Text(part.label).tag(part) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .accessibilityLabel("Design part")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 7)], spacing: 7) {
                ForEach(tab.options, id: \.self) { value in
                    let part = tab
                    option(part.label(for: value), selected: draft.design.parts[part.rawValue] == value) {
                        var design = draft.design
                        design.parts[part.rawValue] = value
                        draft.updateDesign(design)
                    }
                }
            }
            switch tab {
            case .body:
                proportion("Width", keyPath: \.width)
                proportion("Height", keyPath: \.height)
                proportion("Cheeks", keyPath: \.cheek)
            case .eyes:
                proportion("Eye spacing", keyPath: \.eyeSpread)
            case .mouth:
                proportion("Jaw", keyPath: \.jaw)
            case .pattern:
                Button("Shuffle markings", systemImage: "shuffle") {
                    var design = draft.design
                    var sculpt = design.sculpt ?? Sculpt()
                    sculpt.seed = Int.random(in: 1...999_999)
                    design.sculpt = sculpt
                    draft.updateDesign(design)
                }
                .buttonStyle(.glass)
            case .head, .tail: EmptyView()
            }
        }
    }

    private var nameField: some View {
        TextField("Creature name", text: $draft.name)
            .font(.title3.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(StudioPalette.control, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityLabel("Creature name")
    }

    private var drawControls: some View {
        Group {
            Text("Sketch").font(.system(.title, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
            nameField
            Text("Draw on the page or import a photo of your drawing.")
                .font(.subheadline).foregroundStyle(StudioPalette.label)
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label(sketch.photo == nil ? "Import photo" : "Replace photo", systemImage: "photo")
                    .frame(minHeight: 34)
            }
            .buttonStyle(.glass)
            HStack(spacing: 8) {
                ForEach(StudioInk.allCases, id: \.self) { choice in
                    Button { ink = choice } label: {
                        Circle().fill(choice.paint)
                            .overlay { Circle().strokeBorder(ink == choice ? StudioPalette.mint : .white.opacity(0.25), lineWidth: 2) }
                            .overlay {
                                if ink == choice { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) }
                            }
                            .padding(3)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.rawValue.capitalized + " ink")
                    .accessibilityAddTraits(ink == choice ? .isSelected : [])
                }
            }
            Toggle("Thick lines", isOn: $thickInk)
            HStack {
                Button("Undo stroke", systemImage: "arrow.uturn.backward") {
                    var next = sketch
                    _ = next.strokes.popLast()
                    updateSketch(next)
                }
                .buttonStyle(.glass).disabled(sketch.strokes.isEmpty)
                if sketch.photo != nil {
                    Button("Remove photo", systemImage: "xmark") {
                        var next = sketch
                        next.photo = nil
                        updateSketch(next)
                    }
                    .buttonStyle(.glass)
                }
            }
            Button("Illustrate my sketch", systemImage: "sparkles") {
                artSource = .draw
                mode = .portrait
                notice = ""
            }
            .buttonStyle(.glassProminent)
            .disabled(!sketch.hasContent)
        }
    }

    private var illustrationControls: some View {
        Group {
            Text("Illustrate").font(.system(.title, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
            Picker("Reference", selection: $artSource) {
                Text("Sculpture").tag(StudioMode.sculpt)
                if sketch.hasContent { Text(sketch.strokes.isEmpty ? "Photo" : "Sketch").tag(StudioMode.draw) }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Illustration reference")
            if artSource == .draw && renderReferences {
                Toggle("Include sculpture as reference", isOn: $includeSculpture)
            }
            if !editions.isEmpty {
                editionPicker(label: "Dex", allLabel: "Standalone")
            }
            if let edition = selectedEdition {
                LabeledContent("Art style", value: edition.style.title)
            } else {
                Text("Art style").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 7)], spacing: 7) {
                    ForEach(artStyles) { style in
                        option(style.title, selected: artStyle == style) { artStyle = style }
                    }
                }
            }
            Button(draft.portrait == nil ? "Make illustration" : "Make another", systemImage: "sparkles") {
                present(key == nil ? .connect : .portrait)
            }
            .buttonStyle(.glassProminent)
            .disabled(activity || !artStyles.contains(artStyle))
            if !artStyles.contains(artStyle) {
                Text("This Dex’s art style needs the upgraded illustration service.")
                    .font(.footnote).foregroundStyle(StudioPalette.label)
            }
            if renderReferences && key != nil {
                Button("Past illustrations", systemImage: "clock.arrow.circlepath") {
                    illustrations = []
                    present(.history)
                    run {
                        guard let key else { return }
                        illustrations = try await WorkshopService.illustrationHistory(for: draft.id, key: key)
                            .portraits.filter { $0.state == "ready" }
                    }
                }
                .buttonStyle(.glass)
                .disabled(activity)
            }
            if draft.portrait != nil {
                Text("Your illustration stays in the Workshop until you publish it.")
                    .font(.footnote).foregroundStyle(StudioPalette.label)
            }
        }
    }

    private func proportion(_ title: String, keyPath: WritableKeyPath<Sculpt, Double>) -> some View {
        let position = Binding(
            get: { (draft.design.sculpt ?? Sculpt())[keyPath: keyPath] },
            set: { value in
                var design = draft.design
                var sculpt = design.sculpt ?? Sculpt()
                sculpt[keyPath: keyPath] = value
                design.sculpt = sculpt
                draft.updateDesign(design)
            })
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(position.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
                    .font(.caption.monospacedDigit()).foregroundStyle(StudioPalette.label)
            }
            Slider(value: position, in: 0...1, step: 0.05)
                .accessibilityLabel(title)
        }
    }

    private func option(_ title: String, icon: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(selected ? StudioPalette.shell : .white)
            .background(selected ? StudioPalette.mint : StudioPalette.control, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func colourControls(_ colours: [CreatureColour], title: String) -> some View {
        let index = colourChannel
        return VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 5)], spacing: 6) {
                ForEach(colours, id: \.self) { colour in
                    let selected = draft.design.colours[index] == colour
                    Button {
                        var design = draft.design
                        design.colours[index] = colour
                        draft.updateDesign(design)
                    } label: {
                        RoundedRectangle(cornerRadius: 9).fill(colour.paint)
                            .frame(minWidth: 44, maxWidth: .infinity)
                            .frame(height: 49)
                            .overlay {
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(selected ? Color.primary : .secondary.opacity(0.25), lineWidth: selected ? 3 : 1)
                            }
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 22, height: 22)
                                        .background(.black.opacity(0.76), in: Circle())
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(colour.rawValue)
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
                    Button("New Dex", systemImage: "books.vertical") {
                        editionTitle = ""
                        editionStyle = .field
                        present(.edition)
                    }
                    .buttonStyle(.glass)
                    Button("New creature", systemImage: "plus") {
                        edit(Creature(name: "New creature"))
                    }
                    .buttonStyle(.glassProminent)
                }
                if !editions.isEmpty { editionPicker(label: "Collection") }
                let visibleCreatures = dex.filter { creature in
                    guard let activeEdition else { return true }
                    return creature.editions?.contains(activeEdition) == true
                }
                if visibleCreatures.isEmpty { Text("Save a creature from the Workshop to fill this Dex.") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 255), spacing: 16)], spacing: 18) {
                    ForEach(visibleCreatures) { creature in
                        VStack(alignment: .leading, spacing: 9) {
                            CreatureCard(creature: creature, key: key, usePortrait: true)
                            HStack {
                                Button("Edit", systemImage: "square.and.pencil") {
                                    edit(creature)
                                }
                                .buttonStyle(.glass)
                                if let link = creature.presentation { ShareLink(item: link).buttonStyle(.glass) }
                            }
                        }
                        .padding(12)
                        .background(StudioPalette.inspector, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
            }
            .padding(24)
        }
    }

    private func editionPicker(label: String, allLabel: String = "All creatures") -> some View {
        Picker(label, selection: $activeEdition) {
            Text(allLabel).tag(nil as UUID?)
            ForEach(editions) { edition in
                Text(edition.name).tag(Optional(edition.id))
            }
        }
        .pickerStyle(.menu)
        .onChange(of: activeEdition) { _, _ in
            if let edition = selectedEdition { artStyle = edition.style }
            else if !artStyles.contains(artStyle) { artStyle = .animated }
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
                    LabeledContent("Style", value: artStyle.title)
                    LabeledContent("Reference", value: artSource == .draw
                                   ? (sketch.strokes.isEmpty ? "Imported photo" : "Your sketch") : "Your sculpture")
                    Button(portraitRequest == nil ? "Generate portrait" : "Check portrait", systemImage: "sparkles") {
                        run { try await generate() }
                    }
                    .buttonStyle(.glassProminent).disabled(activity)
                case .colours:
                    Picker("Colour to change", selection: $colourChannel) {
                        Text("Body").tag(0)
                        Text("Accent").tag(1)
                    }
                    .pickerStyle(.segmented)
                    Text(draft.design.colours[colourChannel].rawValue)
                        .font(.headline)
                    colourControls(CreatureColour.warm, title: "Warm")
                    colourControls(CreatureColour.cool, title: "Cool")
                    colourControls(CreatureColour.neutral, title: "Neutrals")
                case .voice:
                    StudioVoiceCommands(apply: applyVoiceCommand)
                case .edition:
                    TextField("Dex name", text: $editionTitle)
                        .textFieldStyle(.roundedBorder)
                    Picker("Art style", selection: $editionStyle) {
                        ForEach(artStyles) { style in Text(style.title).tag(style) }
                    }
                    .pickerStyle(.inline)
                    Button("Create Dex", systemImage: "plus") { createEdition() }
                        .buttonStyle(.glassProminent)
                        .disabled(cleanedLabel(editionTitle, limit: 28) == nil)
                case .publication:
                    if let publicationStyle {
                        LabeledContent("Art style", value: publicationStyle.title)
                    }
                    TextField("Dex name", text: $publicationDex)
                        .textFieldStyle(.roundedBorder)
                    if let matchingEdition, let publicationStyle, matchingEdition.style != publicationStyle {
                        Text("That Dex uses \(matchingEdition.style.title). Choose a Dex for \(publicationStyle.title).")
                            .font(.callout).foregroundStyle(.orange)
                    }
                    let compatibleDexes = editions.filter { $0.style == publicationStyle }
                    if !compatibleDexes.isEmpty {
                        Menu("Choose an existing Dex", systemImage: "books.vertical") {
                            ForEach(compatibleDexes) { edition in
                                Button(edition.name) { publicationDex = edition.name }
                            }
                        }
                        .buttonStyle(.glass)
                    }
                    TextField("Region (optional)", text: $regionTitle)
                        .textFieldStyle(.roundedBorder)
                    Button("Publish field card", systemImage: "arrow.up.right.square") {
                        draft.region = cleanedLabel(regionTitle, limit: 28)
                        draft.portraitEdition = cleanedLabel(publicationDex, limit: 28)
                        draft.portraitStyle = publicationStyle
                        run { try await publish() }
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(activity || cleanedLabel(publicationDex, limit: 28) == nil ||
                              (!regionTitle.isEmpty && cleanedLabel(regionTitle, limit: 28) == nil) ||
                              (matchingEdition != nil && publicationStyle != nil && matchingEdition?.style != publicationStyle))
                    Text("The creature’s name, Dex, region and finished illustration will be public.")
                        .font(.footnote).foregroundStyle(.secondary)
                case .history:
                    if illustrations.isEmpty && !activity {
                        Text("Illustrations you make for this creature appear here.")
                    }
                    ForEach(illustrations) { entry in
                        Button {
                            draft.portrait = entry.id
                            draft.portraitEdition = entry.edition
                            draft.portraitStyle = ArtStyle(rawValue: entry.style)
                            draft.region = entry.region ?? draft.region
                            draft.presentation = entry.published ? WorkshopService.fieldCard(entry.id) : nil
                            saveDraft(addToCurrentEdition: false)
                            panel = nil
                        } label: {
                            LabeledContent(entry.styleTitle) {
                                Text(Date(timeIntervalSince1970: entry.created), format: .dateTime.day().month())
                            }
                            .frame(minHeight: 40)
                        }
                        .buttonStyle(.glass)
                    }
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
                            var design = suggested
                            design.sculpt = draft.design.sculpt
                            draft.updateDesign(design)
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
        case .history: "Past illustrations"
        case .edition: "New Dex"
        case .publication: "Publish on the web"
        case .voice: "Control with voice"
        case .colours: "Colours"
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

    private func applyVoiceCommand(_ input: String) -> String? {
        let words = input.lowercased().split { !$0.isLetter }.joined(separator: " ")
        let command = words.hasPrefix("make it ") ? String(words.dropFirst(8)) : words
        if let destination = StudioMode.allCases.first(where: { $0.rawValue.lowercased() == command }) {
            if destination == .portrait { artSource = mode == .draw && sketch.hasContent ? .draw : .sculpt }
            mode = destination
            panel = nil
            return nil
        }

        if command == "undo" {
            guard let undo = voiceUndo, undo.creature == draft.id, undo.applied == draft.design else {
                return "There’s no voice change to undo."
            }
            draft.updateDesign(undo.previous)
            voiceUndo = nil
            panel = nil
            return nil
        }

        let previous = draft.design
        var design = previous
        var sculpt = design.sculpt ?? Sculpt()
        switch command {
        case "wider": sculpt.width = min(1, sculpt.width + 0.2)
        case "narrower": sculpt.width = max(0, sculpt.width - 0.2)
        case "taller": sculpt.height = min(1, sculpt.height + 0.2)
        case "shorter": sculpt.height = max(0, sculpt.height - 0.2)
        case "eyes closer": sculpt.eyeSpread = max(0, sculpt.eyeSpread - 0.2)
        case "eyes further apart": sculpt.eyeSpread = min(1, sculpt.eyeSpread + 0.2)
        case "bigger eyes": design.parts[Part.eyes.rawValue] = "big"
        default:
            let alias: [String: CreatureColour] = ["blue": .tide, "green": .fern, "yellow": .gold,
                                                   "orange": .ember, "pink": .coral, "purple": .iris]
            guard let colour = alias[command] ?? CreatureColour.allCases.first(where: {
                $0.rawValue.lowercased() == command
            }) else { return "Try “wider”, “blue”, “draw”, or “undo”." }
            design.colours[0] = colour
        }
        if sculpt != (previous.sculpt ?? Sculpt()) { design.sculpt = sculpt }
        guard design != previous else { return "Your creature is already set that way." }
        draft.updateDesign(design)
        voiceUndo = (draft.id, previous, design)
        mode = .sculpt
        panel = nil
        return nil
    }

    private var matchingEdition: StudioEdition? {
        guard let title = cleanedLabel(publicationDex, limit: 28) else { return nil }
        return editions.first { $0.name.caseInsensitiveCompare(title) == .orderedSame }
    }

    private func openPublication() {
        regionTitle = draft.region ?? ""
        publicationStyle = draft.portraitStyle
        publicationDex = draft.portraitEdition ?? draft.portraitStyle?.title ?? ""
        present(.publication)
        guard publicationStyle == nil, let key, let portrait = draft.portrait else { return }
        Task {
            guard let detail: WorkshopService.Portrait = try? await WorkshopService.get("portraits/" + portrait, key: key),
                  let rawStyle = detail.provenance?.style,
                  let verifiedStyle = ArtStyle(rawValue: rawStyle),
                  panel == .publication, draft.portrait == portrait else { return }
            publicationStyle = verifiedStyle
            if publicationDex.isEmpty { publicationDex = verifiedStyle.title }
        }
    }

    private func cleanedLabel(_ entered: String, limit: Int) -> String? {
        let title = entered.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard (2...limit).contains(title.count),
              title.range(of: #"^[\p{L}\p{N}][\p{L}\p{M}\p{N} ’'-]*$"#,
                          options: .regularExpression) != nil else { return nil }
        return title
    }

    private func createEdition() {
        guard let title = cleanedLabel(editionTitle, limit: 28) else { return }
        guard !editions.contains(where: { $0.name.caseInsensitiveCompare(title) == .orderedSame }) else {
            notice = "A Dex already has that name."
            return
        }
        let edition = StudioEdition(name: title, style: editionStyle)
        editions.append(edition)
        storeEditions()
        activeEdition = edition.id
        artStyle = edition.style
        panel = nil
    }

    private func storeEditions() {
        if let data = try? JSONEncoder().encode(editions) {
            UserDefaults.standard.set(data, forKey: "fakemon.editions")
        }
    }

    private func fileInDex(named name: String, style: ArtStyle) {
        let edition: StudioEdition
        if let existing = editions.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            guard existing.style == style else { return }
            edition = existing
        } else {
            edition = StudioEdition(name: name, style: style)
            editions.append(edition)
            storeEditions()
        }
        var membership = draft.editions ?? []
        membership.insert(edition.id)
        draft.editions = membership
    }

    private func edit(_ creature: Creature) {
        draft = creature
        sketch = StudioSketch.load(for: creature.id)
        photoItem = nil
        artSource = .sculpt
        mode = .sculpt
        viewingDex = false
        notice = ""
    }

    private func updateSketch(_ next: StudioSketch) {
        do {
            try next.save(for: draft.id)
            sketch = next
            draft.portrait = nil
            draft.portraitEdition = nil
            draft.portraitStyle = nil
            draft.presentation = nil
        } catch {
            notice = "The sketch could not be saved on this iPad."
        }
    }

    private func referencePNG(_ content: some View) throws -> String {
        let renderer = ImageRenderer(content: content.frame(width: 384, height: 384))
        let maximum = renderReferences ? 825_000 : 180_000
        for scale in [1.0, 0.5, 1.0 / 3.0, 0.25] {
            renderer.scale = scale
            guard let image = renderer.uiImage else { continue }
            let fullSize: UIImage?
            if scale == 1 {
                fullSize = image
            } else {
                let upscaled = ImageRenderer(content: Image(uiImage: image).resizable()
                    .interpolation(.none).frame(width: 384, height: 384))
                upscaled.scale = 1
                fullSize = upscaled.uiImage
            }
            if let encoded = fullSize?.pngData()?.base64EncodedString(), encoded.utf8.count <= maximum {
                return encoded
            }
        }
        throw WorkshopError("The artwork could not be prepared.")
    }

    private func saveDraft(addToCurrentEdition: Bool = true) {
        guard draft.hasValidName else {
            notice = "Enter a name with 2 to 24 letters or numbers."
            return
        }
        draft.name = draft.cleanName
        if addToCurrentEdition, let activeEdition {
            var membership = draft.editions ?? []
            membership.insert(activeEdition)
            draft.editions = membership
        }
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
        draft.portraitEdition = nil
        draft.portraitStyle = nil
        draft.presentation = nil
        saveDraft()
        notice = "\(draft.name) evolved into a \(next.title)."
    }

    private func generate() async throws {
        guard let key else { return }
        guard draft.hasValidName else { throw WorkshopError("Give your creature a name before making its portrait.") }
        let snapshot = draft
        let editionName = selectedEdition?.name
        let sculpt = CreatureArt(design: snapshot.design, stage: snapshot.stage).background(StudioPalette.paper)
        let reference: String
        let kind: String
        var extras = [WorkshopService.PortraitReference]()
        if artSource == .draw, sketch.hasContent {
            reference = try referencePNG(SketchPaper(sketch: sketch))
            kind = sketch.strokes.isEmpty ? "photo" : "sketch"
            if renderReferences && includeSculpture {
                extras.append(.init(role: "sculpt", reference: try referencePNG(sculpt)))
            }
        } else {
            reference = try referencePNG(sculpt)
            kind = "sculpt"
        }
        let signature = [snapshot.id.uuidString, artStyle.rawValue, snapshot.design.type.rawValue,
                         editionName ?? "", kind, reference] + extras.map(\.reference)
        let fingerprint = signature.joined(separator: "|")
        if requestSignature != fingerprint { portraitRequest = nil }
        let id = portraitRequest ?? UUID()
        portraitRequest = id
        requestSignature = fingerprint
        let input = WorkshopService.PortraitInput(request: id.uuidString, reference: reference,
                                                  element: snapshot.design.type.rawValue, style: artStyle.rawValue,
                                                  referenceKind: kind, creature: snapshot.id.uuidString,
                                                  edition: renderReferences ? editionName : nil,
                                                  additionalReferences: extras.isEmpty ? nil : extras)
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
        draft.portraitEdition = editionName
        draft.portraitStyle = artStyle
        draft.presentation = nil
        saveDraft()
        panel = nil
        mode = .portrait
        notice = "Your illustration is ready."
    }

    private func publish() async throws {
        guard let key, let portrait = draft.portrait, draft.hasValidName else {
            throw WorkshopError("Give the creature a name and generate a portrait before publishing.")
        }
        let input = WorkshopService.Publication(name: draft.cleanName, element: draft.design.type.rawValue,
                                                 stage: draft.stage.rawValue,
                                                 edition: renderReferences ? draft.portraitEdition : nil,
                                                 region: renderReferences ? (draft.region ?? "") : nil)
        let result: WorkshopService.Published = try await WorkshopService.post("portraits/" + portrait + "/publish", key: key, input: input)
        draft.presentation = WorkshopService.fieldCard(result.id)
        if let name = draft.portraitEdition, let style = draft.portraitStyle {
            fileInDex(named: name, style: style)
        }
        saveDraft(addToCurrentEdition: false)
        panel = nil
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
