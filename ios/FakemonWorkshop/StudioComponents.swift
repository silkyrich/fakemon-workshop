import AVFoundation
import ImageIO
import Speech
import SwiftUI

enum StudioMode: String, CaseIterable, Identifiable {
    case sculpt = "Sculpt"
    case draw = "Draw"
    case portrait = "Illustrate"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .sculpt: "slider.horizontal.3"
        case .draw: "pencil.tip"
        case .portrait: "sparkles"
        }
    }
}

enum StudioInk: String, CaseIterable, Codable {
    case charcoal, fern, ember, ocean, violet
    var paint: Color {
        switch self {
        case .charcoal: Color(red: 0.13, green: 0.19, blue: 0.16)
        case .fern: Color(red: 0.15, green: 0.43, blue: 0.29)
        case .ember: Color(red: 0.76, green: 0.24, blue: 0.15)
        case .ocean: Color(red: 0.14, green: 0.35, blue: 0.62)
        case .violet: Color(red: 0.43, green: 0.26, blue: 0.66)
        }
    }
}

enum StudioPalette {
    static let shell = Color(red: 0.054, green: 0.11, blue: 0.09)
    static let inspector = Color(red: 0.095, green: 0.165, blue: 0.137)
    static let control = Color(red: 0.14, green: 0.23, blue: 0.19)
    static let mint = Color(red: 0.78, green: 0.94, blue: 0.63)
    static let paper = Color(red: 0.96, green: 0.93, blue: 0.85)
    static let label = Color(red: 0.73, green: 0.83, blue: 0.77)
}

struct StudioSketch: Codable, Equatable {
    struct Stroke: Codable, Equatable {
        var points: [CGPoint]
        let ink: StudioInk
        let weight: Double
    }

    var strokes: [Stroke] = []
    var photo: Data?
    var hasContent: Bool { photo != nil || !strokes.isEmpty }

    static func load(for creature: UUID) -> Self {
        guard let url = try? location(for: creature), let data = try? Data(contentsOf: url),
              let sketch = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return sketch
    }

    func save(for creature: UUID) throws {
        let url = try Self.location(for: creature)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }

    static func importPhoto(_ data: Data) -> Data? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 768
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.82)
    }

    private static func location(for creature: UUID) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: false)
        return root.appending(path: "Creature Sketches", directoryHint: .isDirectory)
            .appending(path: creature.uuidString + ".json")
    }
}

struct StudioGrid: View {
    var spacing: CGFloat = 30
    var opacity = 0.12
    var body: some View {
        Canvas { context, size in
            var lattice = Path()
            for x in stride(from: size.width / 2 - floor(size.width / 2 / spacing) * spacing,
                            through: size.width, by: spacing) {
                lattice.move(to: CGPoint(x: x, y: 0))
                lattice.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: size.height / 2 - floor(size.height / 2 / spacing) * spacing,
                            through: size.height, by: spacing) {
                lattice.move(to: CGPoint(x: 0, y: y))
                lattice.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lattice, with: .color(StudioPalette.label.opacity(opacity)), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct SketchPaper: View {
    let sketch: StudioSketch
    var active: StudioSketch.Stroke?
    var grid = false

    var body: some View {
        ZStack {
            StudioPalette.paper
            if grid { StudioGrid(spacing: 26, opacity: 0.65) }
            if let data = sketch.photo, let photo = UIImage(data: data) {
                Image(uiImage: photo).resizable().scaledToFit()
                    .padding(12)
                    .accessibilityHidden(true)
            }
            Canvas { context, bounds in
                for stroke in sketch.strokes { draw(stroke, in: context, bounds: bounds) }
                if let active { draw(active, in: context, bounds: bounds) }
            }
            .accessibilityHidden(true)
        }
        .clipped()
    }

    private func draw(_ stroke: StudioSketch.Stroke, in canvas: GraphicsContext, bounds: CGSize) {
        guard let first = stroke.points.first else { return }
        let scale = min(bounds.width, bounds.height)
        let width = stroke.weight * scale
        func position(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x * bounds.width, y: point.y * bounds.height)
        }
        let start = position(first)
        if stroke.points.count == 1 {
            let dot = Path(ellipseIn: CGRect(x: start.x - width / 2, y: start.y - width / 2, width: width, height: width))
            canvas.fill(dot, with: .color(stroke.ink.paint))
            return
        }
        var line = Path()
        line.move(to: start)
        var previous = start
        for point in stroke.points.dropFirst() {
            let current = position(point)
            line.addQuadCurve(to: CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2),
                              control: previous)
            previous = current
        }
        line.addLine(to: previous)
        canvas.stroke(line, with: .color(stroke.ink.paint),
                      style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

struct SketchSurface: View {
    let sketch: StudioSketch
    let ink: StudioInk
    let thick: Bool
    let commit: (StudioSketch.Stroke) -> Void
    @State private var stroke: StudioSketch.Stroke?

    var body: some View {
        GeometryReader { geometry in
            SketchPaper(sketch: sketch, active: stroke, grid: true)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { sample in
                        let size = geometry.size
                        guard size.width > 0, size.height > 0 else { return }
                        let point = CGPoint(x: (sample.location.x / size.width).clampedToUnit,
                                            y: (sample.location.y / size.height).clampedToUnit)
                        if stroke == nil {
                            stroke = StudioSketch.Stroke(points: [point], ink: ink, weight: thick ? 0.022 : 0.009)
                        } else if let last = stroke?.points.last, hypot(last.x - point.x, last.y - point.y) >= 0.002 {
                            stroke?.points.append(point)
                        }
                    }
                    .onEnded { _ in
                        if let stroke { commit(stroke) }
                        stroke = nil
                    })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drawing canvas")
        .accessibilityHint("Draw with touch or a Pencil, or use Import photo.")
    }
}

private extension CGFloat {
    var clampedToUnit: CGFloat { Swift.min(1, Swift.max(0, self)) }
}


struct StudioVoiceCommands: View {
    let apply: (String) -> String?
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var voice = StudioSpeechInput()
    @State private var command = ""
    @State private var feedback = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Say or type a short command. Try “wider”, “bigger eyes”, “blue”, or “draw”.")
                .foregroundStyle(.secondary)
            TextField("Your command", text: $command)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .submitLabel(.go)
                .onSubmit(submit)
            HStack {
                Button(voice.isListening ? "Finish speaking" : "Speak",
                       systemImage: voice.isListening ? "stop.circle.fill" : "mic.fill") {
                    feedback = ""
                    if voice.isListening { voice.finish() }
                    else { voice.begin() }
                }
                .buttonStyle(.glass)
                .disabled(voice.isPreparing)

                Button("Apply", systemImage: "checkmark", action: submit)
                    .buttonStyle(.glassProminent)
                    .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .controlSize(.large)
            if !feedback.isEmpty || !voice.message.isEmpty {
                Text(feedback.isEmpty ? voice.message : feedback)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .onChange(of: voice.transcription) { _, heard in
            if !heard.isEmpty { command = heard }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { voice.stop() }
        }
        .onDisappear { voice.stop() }
    }

    private func submit() {
        voice.stop()
        feedback = apply(command) ?? ""
        if !feedback.isEmpty { AccessibilityNotification.Announcement(feedback).post() }
    }
}

@MainActor
private final class StudioSpeechInput: ObservableObject {
    @Published private(set) var transcription = ""
    @Published private(set) var message = ""
    @Published private(set) var isListening = false
    @Published private(set) var isPreparing = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_GB"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var timeLimit: Task<Void, Never>?
    private var generation = 0
    private var installedTap = false
    private var audioSessionActive = false

    func begin() {
        stop()
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            message = "On-device speech is unavailable. You can type the command instead."
            return
        }
        isPreparing = true
        let attempt = generation

        Task { [weak self] in
            let allowed = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
            guard let self, self.generation == attempt else { return }
            guard allowed else {
                self.permissionUnavailable("Allow Speech Recognition in Settings to speak a command.")
                return
            }
            guard recognizer.isAvailable else {
                self.permissionUnavailable("On-device speech is unavailable. You can type the command instead.")
                return
            }
            let microphoneAllowed = await AVAudioApplication.requestRecordPermission()
            guard self.generation == attempt else { return }
            guard microphoneAllowed else {
                self.permissionUnavailable("Allow the microphone in Settings to speak a command.")
                return
            }
            self.listen(using: recognizer, attempt: attempt)
        }
    }

    private func listen(using recognizer: SFSpeechRecognizer, attempt: Int) {
        let input = SFSpeechAudioBufferRecognitionRequest()
        input.requiresOnDeviceRecognition = true
        input.shouldReportPartialResults = true
        input.contextualStrings = ["wider", "narrower", "taller", "shorter", "bigger eyes", "blue", "draw", "sculpt", "illustrate", "undo"]

        let audio = AVAudioSession.sharedInstance()
        do {
            try audio.setCategory(.record, mode: .measurement)
            try audio.setActive(true)
            audioSessionActive = true
            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                permissionUnavailable("No microphone is available. You can type the command instead.")
                return
            }
            let tapFrames = AVAudioFrameCount(format.sampleRate * 0.12)
            try node.installAudioTap(onBus: 0, bufferSize: tapFrames, format: format) { buffer, _ in
                input.append(AVAudioPCMBuffer(copying: buffer))
            }
            installedTap = true
            request = input
            engine.prepare()
            try engine.start()
        } catch {
            permissionUnavailable("Couldn’t start the microphone. You can type the command instead.")
            return
        }

        isPreparing = false
        isListening = true
        transcription = ""
        message = "Listening…"
        recognition = recognizer.recognitionTask(with: input) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let didFail = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.generation == attempt else { return }
                if let text { self.transcription = text }
                if isFinal || didFail { self.complete() }
            }
        }
        timeLimit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    func finish() {
        guard isListening else { return }
        isListening = false
        isPreparing = true
        message = "Finishing…"
        stopAudio()
        request?.endAudio()
        timeLimit?.cancel()
        timeLimit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.complete()
        }
    }

    func stop() {
        generation += 1
        timeLimit?.cancel()
        timeLimit = nil
        stopAudio()
        recognition?.cancel()
        recognition = nil
        request = nil
        isListening = false
        isPreparing = false
        message = ""
    }

    private func stopAudio() {
        engine.stop()
        if installedTap {
            engine.inputNode.removeTap(onBus: 0)
            installedTap = false
        }
        if audioSessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            audioSessionActive = false
        }
    }

    private func complete() {
        let heard = !transcription.isEmpty
        stop()
        message = heard ? "Check what was heard, then apply it." : "I didn’t catch that. Try again or type the command."
    }

    private func permissionUnavailable(_ reason: String) {
        stop()
        message = reason
    }
}
