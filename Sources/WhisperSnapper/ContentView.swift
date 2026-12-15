import SnapperCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: TranscriptionViewModel
    @State private var isDropTargeted = false

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 460)
        } detail: {
            VStack(spacing: 0) {
                fileHeader
                Divider()
                transcriptArea
                Divider()
                footer
            }
            .navigationTitle("Whisper Snapper")
            .navigationSubtitle(model.inputFile?.lastPathComponent ?? "")
            .toolbar { toolbar }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { model.handleDrop($0) }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog("Discard the current transcript?", isPresented: Binding(
            get: { model.pendingDiscardAction != nil },
            set: { if !$0 { model.pendingDiscardAction = nil } }
        ), presenting: model.pendingDiscardAction) { action in
            Button(action == .transcribe ? "Discard and Transcribe" : "Discard and Start Over", role: .destructive) {
                model.confirmPendingAction()
            }
            Button("Export First…") {
                model.pendingDiscardAction = nil
                model.export()
            }
            Button("Cancel", role: .cancel) { model.pendingDiscardAction = nil }
        } message: { _ in
            Text("The last result hasn't been exported. Continuing deletes it.")
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.requestNewTranscription() } label: {
                Label("New Transcription", systemImage: "plus")
            }
            .disabled(!model.canStartOver)
            .labelStyle(.titleAndIcon)
            .help("Clear this file and transcript and start a new one (⌘N)")

            if model.isBusy {
                Button(role: .cancel) { model.cancel() } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(model.phase == .cancelling)
                .labelStyle(.titleAndIcon)
                .help("Stop transcribing (⌘.)")
            } else {
                Button { model.requestStart() } label: {
                    Label("Transcribe", systemImage: "waveform")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!model.canStart)
                .labelStyle(.titleAndIcon)
                .help("Transcribe (⌘R)")
            }
        }
    }

    // MARK: File header

    private var fileHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: model.inputFile == nil ? "waveform.badge.plus" : "waveform")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.inputFile?.lastPathComponent ?? "No file selected")
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(fileSubtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(model.inputFile == nil ? "Choose File…" : "Change…") { model.chooseFile() }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(model.isBusy)
        }
        .padding()
    }

    private var fileSubtitle: String {
        guard model.inputFile != nil else { return "Drop an audio or video file anywhere in this window." }
        guard let duration = model.inputDuration else { return "Reading length…" }
        return "Length \(Self.clock(duration))"
    }

    // MARK: Transcript

    @ViewBuilder
    private var transcriptArea: some View {
        ZStack {
            if model.liveSegments.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    List(model.liveSegments) { segment in
                        SegmentRow(segment: segment)
                            .id(segment.id)
                    }
                    .listStyle(.inset)
                    .textSelection(.enabled)
                    .onChange(of: model.liveSegments.count) {
                        if model.isBusy, let last = model.liveSegments.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .padding(12)
                    .overlay(Text("Drop to select").font(.title3.bold()))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.inputFile == nil {
            ContentUnavailableView {
                Label("Drop a recording here", systemImage: "arrow.down.doc")
            } description: {
                Text("WAV, MP3, M4A, FLAC, AIFF, CAF, or a video with an audio track.")
            } actions: {
                Button("Choose File…") { model.chooseFile() }
            }
        } else if model.isBusy {
            ContentUnavailableView("Waiting for the first segment…", systemImage: "hourglass")
        } else {
            ContentUnavailableView {
                Label("Ready", systemImage: "waveform")
            } description: {
                Text("Press Transcribe (⌘R) to start.")
            } actions: {
                Button("Transcribe") { model.requestStart() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canStart)
            }
        }
    }

    // MARK: Footer (progress + export)

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.isBusy || model.progress != nil {
                progressBlock
            } else {
                Text(model.statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let result = model.result {
                resultBar(result)
            } else if model.canStartOver && !model.liveSegments.isEmpty {
                HStack {
                    Spacer()
                    newTranscriptionButton
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var progressBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.statusText)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if let progress = model.progress {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Group {
                if let progress = model.progress {
                    ProgressView(value: progress)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                }
            }
            .accessibilityLabel(model.statusText)
        }
    }

    private func resultBar(_ result: FinishedResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(result.tempURL.lastPathComponent).font(.callout.bold())
                Text("Held in a temporary file until you export it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            newTranscriptionButton
            Button("Copy Text") { model.copyText() }
            Button("Discard", role: .destructive) { model.discardResult() }
            Button("Export…") { model.export() }
                .keyboardShortcut("e", modifiers: .command)
                .buttonStyle(.borderedProminent)
        }
    }

    private var newTranscriptionButton: some View {
        Button { model.requestNewTranscription() } label: {
            Label("New Transcription", systemImage: "plus")
        }
        .help("Clear this file and transcript and start a new one (⌘N)")
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

private struct SegmentRow: View {
    let segment: TranscriptSegment

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(ContentView.clock(segment.start))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 52, alignment: .trailing)
                .accessibilityLabel("At \(ContentView.clock(segment.start))")
            Text(segment.text.trimmingCharacters(in: .whitespaces))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }
}
