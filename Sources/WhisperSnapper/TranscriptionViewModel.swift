import AppKit
import Foundation
import SnapperCore
import UniformTypeIdentifiers

enum ModelSourceKind: String, CaseIterable, Identifiable {
    case builtIn = "Built-in"
    case huggingFace = "Hugging Face"
    var id: String { rawValue }
}

enum PendingAction: Equatable {
    case transcribe
    case newTranscription
}

enum JobPhase: Equatable {
    case idle
    case downloading
    case loading
    case decoding
    case transcribing
    case cancelling
}

struct FinishedResult: Equatable {
    let tempURL: URL
    let transcript: Transcript
    let format: OutputFormat
    let wasCancelled: Bool
}

@MainActor
final class TranscriptionViewModel: ObservableObject {
    // MARK: Model choice
    @Published var sourceKind: ModelSourceKind = .builtIn
    @Published var builtInModel: String = BuiltInModels.defaultModel
    @Published var huggingFaceInput: String = ""

    // MARK: Options
    @Published var settings = TranscriptionSettings()
    @Published var wordLevelCues = false
    @Published var advancedExpanded = false

    // MARK: Input
    @Published var inputFile: URL?
    @Published var inputDuration: Double?

    // MARK: Job state
    @Published private(set) var phase: JobPhase = .idle
    static let idleStatus = "Choose an audio or video file to begin."
    @Published private(set) var statusText = TranscriptionViewModel.idleStatus
    /// nil = indeterminate.
    @Published private(set) var progress: Double?
    @Published private(set) var liveSegments: [TranscriptSegment] = []
    @Published private(set) var result: FinishedResult?
    @Published var errorMessage: String?
    /// Set when an action would delete an unexported result; the view asks before running it.
    @Published var pendingDiscardAction: PendingAction?

    private let engine = WhisperEngine()
    let store = TempOutputStore()
    private var job: Task<Void, Never>?
    private let cancelFlag = CancelFlag()

    nonisolated static let supportedTypes: [UTType] = [.audio, .movie]

    // MARK: Derived

    var isBusy: Bool { phase != .idle }

    var huggingFaceRepo: Result<HuggingFaceRepo, HuggingFaceRepo.ParseError> {
        do { return .success(try HuggingFaceRepo.parse(huggingFaceInput)) }
        catch let error as HuggingFaceRepo.ParseError { return .failure(error) }
        catch { return .failure(.empty) }
    }

    /// What we pass to MWModelManager: an alias or "owner/name".
    var modelIdentifier: String? {
        switch sourceKind {
        case .builtIn: return builtInModel
        case .huggingFace: return try? huggingFaceRepo.get().id
        }
    }

    var temperatureError: String? {
        do { _ = try parseTemperatures(settings.temperatures); return nil }
        catch { return error.localizedDescription }
    }

    var englishOnlyWarning: String? {
        guard sourceKind == .builtIn, BuiltInModels.isEnglishOnly(builtInModel),
              let code = settings.languageCode, code != "en" else { return nil }
        return "\(builtInModel) only understands English. Pick a multilingual model for this language."
    }

    var canStart: Bool {
        !isBusy && inputFile != nil && modelIdentifier != nil && temperatureError == nil
    }

    var wordLevelCuesAvailable: Bool {
        settings.wordTimestamps && [.srt, .vtt, .tsv].contains(settings.outputFormat)
    }

    func isCached(_ alias: String) -> Bool { engine.isCached(alias) }

    // MARK: Input

    func setInput(_ url: URL) {
        guard !isBusy else { return }
        inputFile = url
        inputDuration = nil
        statusText = "Ready to transcribe \(url.lastPathComponent)."
        Task {
            let duration = await WhisperEngine.duration(of: url)
            if inputFile == url { inputDuration = duration }
        }
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.supportedTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose an audio or video file to transcribe"
        if panel.runModal() == .OK, let url = panel.url {
            setInput(url)
        }
    }

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !isBusy, let provider = providers.first(where: { $0.canLoadObject(ofClass: URL.self) }) else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url, url.isFileURL else { return }
            let type = UTType(filenameExtension: url.pathExtension)
            guard type.map({ t in Self.supportedTypes.contains { t.conforms(to: $0) } }) ?? false else {
                Task { @MainActor in self.errorMessage = "“\(url.lastPathComponent)” is not an audio or video file." }
                return
            }
            Task { @MainActor in self.setInput(url) }
        }
        return true
    }

    // MARK: Run

    /// Entry point for the Transcribe button: asks before throwing away an unexported result.
    func requestStart() {
        guard canStart else { return }
        if hasUnexportedResult {
            pendingDiscardAction = .transcribe
        } else {
            start()
        }
    }

    /// A finished (or stopped) run is on screen, so "New Transcription" has something to clear.
    var canStartOver: Bool { !isBusy && (inputFile != nil || result != nil || !liveSegments.isEmpty) }

    /// Entry point for the New Transcription button: asks before throwing away an unexported result.
    func requestNewTranscription() {
        guard canStartOver else { return }
        if hasUnexportedResult {
            pendingDiscardAction = .newTranscription
        } else {
            startOver()
        }
    }

    /// Runs the action the user confirmed in the discard dialog.
    func confirmPendingAction() {
        guard let action = pendingDiscardAction else { return }
        pendingDiscardAction = nil
        switch action {
        case .transcribe: start()
        case .newTranscription: startOver()
        }
    }

    /// Back to the empty window. Model, language, format and advanced options are kept.
    func startOver() {
        guard !isBusy else { return }
        discardResult()
        inputFile = nil
        inputDuration = nil
        liveSegments = []
        progress = nil
        errorMessage = nil
        statusText = Self.idleStatus
    }

    func start() {
        guard canStart, let file = inputFile, let identifier = modelIdentifier else { return }
        discardResult()
        liveSegments = []
        errorMessage = nil
        cancelFlag.reset()

        let settings = self.settings
        let wordLevel = wordLevelCues && wordLevelCuesAvailable
        let engine = self.engine
        let store = self.store
        let flag = cancelFlag

        phase = engine.isCached(identifier) ? .loading : .downloading
        statusText = phase == .downloading ? "Downloading \(identifier)…" : "Loading \(identifier)…"
        progress = nil

        job = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                // 1. Resolve (and maybe download) the model.
                let path = try engine.resolveModel(identifier) { fileName, bytes, total in
                    let status = downloadStatus(fileName: fileName, bytesDownloaded: bytes, totalBytes: total)
                    Task { @MainActor [weak self] in
                        guard let self, self.phase == .downloading else { return }
                        self.statusText = status.text
                        self.progress = status.fraction
                    }
                }
                try flag.check()

                // 2. Load it onto the GPU.
                await self?.update(phase: .loading, status: "Loading \(identifier) (\(settings.computeType.rawValue))…", progress: nil)
                try engine.loadModel(at: path, computeType: settings.computeType)
                try flag.check()

                // 3. Decode to 16 kHz mono. Its exact length drives the progress bar.
                await self?.update(phase: .decoding, status: "Reading audio from \(file.lastPathComponent)…", progress: nil)
                let audio = try await AudioDecoder.decode(url: file, isCancelled: { flag.isCancelled })
                try flag.check()

                // 4. Transcribe, streaming segments.
                var estimator = ProgressEstimator(duration: audio.duration)
                await self?.update(phase: .transcribing, status: "Transcribing \(file.lastPathComponent)…",
                                   progress: estimator.isDeterminate ? 0 : nil)

                let transcript = try engine.transcribe(audio: audio, settings: settings) { segment in
                    let fraction = estimator.update(segmentEnd: segment.end)
                    let determinate = estimator.isDeterminate
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.liveSegments.append(segment)
                        if determinate, self.phase == .transcribing { self.progress = fraction }
                    }
                    return !flag.isCancelled
                }

                // 5. Write the chosen format to a temp file, ready for export.
                let cancelled = flag.isCancelled
                let rendered = settings.outputFormat.render(transcript, wordLevel: wordLevel)
                let baseName = file.deletingPathExtension().lastPathComponent
                let tempURL = try store.write(rendered, baseName: baseName, fileExtension: settings.outputFormat.fileExtension)
                await self?.finish(FinishedResult(tempURL: tempURL, transcript: transcript,
                                                  format: settings.outputFormat, wasCancelled: cancelled))
            } catch is CancellationError {
                await self?.reset(status: "Cancelled.")
            } catch {
                await self?.fail(error)
            }
        }
    }

    func cancel() {
        guard isBusy else { return }
        cancelFlag.cancel()
        if phase == .downloading || phase == .loading || phase == .decoding {
            statusText = "Will stop once the model is ready…"
        } else {
            statusText = "Stopping after the current segment…"
        }
        phase = .cancelling
    }

    // MARK: Result

    func export() {
        guard let result else { return }
        let panel = NSSavePanel()
        panel.title = "Export Transcript"
        panel.nameFieldStringValue = result.tempURL.lastPathComponent
        panel.allowedContentTypes = [UTType(filenameExtension: result.format.fileExtension) ?? .plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try store.export(result.tempURL, to: destination)
            self.result = nil
            statusText = "Exported to \(destination.path(percentEncoded: false))."
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        } catch {
            errorMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    func discardResult() {
        guard let result else { return }
        store.discard(result.tempURL)
        self.result = nil
    }

    func copyText() {
        guard let result else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result.transcript.plainText, forType: .string)
    }

    var hasUnexportedResult: Bool { result != nil }

    // MARK: Private

    private func update(phase: JobPhase, status: String, progress: Double?) {
        guard self.phase != .cancelling else { return }
        self.phase = phase
        self.statusText = status
        self.progress = progress
    }

    private func finish(_ finished: FinishedResult) {
        result = finished
        liveSegments = finished.transcript.segments
        phase = .idle
        progress = finished.wasCancelled ? progress : 1
        let count = finished.transcript.segments.count
        var status = finished.wasCancelled ? "Stopped early — \(count) segments kept." : "Done — \(count) segments."
        if let lang = finished.transcript.language, !lang.isEmpty {
            let name = WhisperLanguages.all.first { $0.code == lang }?.name ?? lang
            status += " Language: \(name)."
        }
        statusText = status
        job = nil
    }

    private func reset(status: String) {
        phase = .idle
        progress = nil
        statusText = status
        job = nil
    }

    private func fail(_ error: Error) {
        reset(status: "Failed.")
        errorMessage = error.localizedDescription
    }
}

/// Cancellation shared with the background job and MetalWhisper's segment callback.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isCancelled: Bool { lock.withLock { value } }
    func cancel() { lock.withLock { value = true } }
    func reset() { lock.withLock { value = false } }
    func check() throws { if isCancelled { throw CancellationError() } }
}
