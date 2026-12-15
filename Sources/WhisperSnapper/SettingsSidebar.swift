import SnapperCore
import SwiftUI

struct SettingsSidebar: View {
    @ObservedObject var model: TranscriptionViewModel

    var body: some View {
        Form {
            modelSection
            languageSection
            outputSection
            advancedSection
        }
        .formStyle(.grouped)
        .disabled(model.isBusy)
    }

    // MARK: Model

    private var modelSection: some View {
        Section("Model") {
            Picker("Source", selection: $model.sourceKind) {
                ForEach(ModelSourceKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch model.sourceKind {
            case .builtIn:
                Picker("Model", selection: $model.builtInModel) {
                    ForEach(BuiltInModels.all, id: \.self) { alias in
                        Text(model.isCached(alias) ? "\(alias)  ✓ downloaded" : alias).tag(alias)
                    }
                }
                Text(BuiltInModels.summary(model.builtInModel))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Models download once (about 1.5–3 GB) and are cached in ~/Library/Caches/MetalWhisper. Smaller sizes (tiny–medium) are hidden: MetalWhisper 0.2.2 returns empty transcripts for them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

            case .huggingFace:
                HStack {
                    TextField("Hugging Face URL", text: $model.huggingFaceInput,
                              prompt: Text("https://huggingface.co/owner/model"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .onSubmit { model.huggingFaceInput = model.huggingFaceInput.trimmingCharacters(in: .whitespacesAndNewlines) }
                    Button {
                        if let text = NSPasteboard.general.string(forType: .string) {
                            model.huggingFaceInput = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                    }
                    .help("Paste a URL from the clipboard")
                }
                huggingFaceStatus
            }
        }
    }

    @ViewBuilder
    private var huggingFaceStatus: some View {
        switch model.huggingFaceRepo {
        case .success(let repo):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Repo: \(repo.id)").font(.callout.monospaced())
                Spacer()
                Link("Open", destination: repo.url).font(.callout)
            }
            .accessibilityElement(children: .combine)
            if model.isCached(repo.id) {
                Text("Already downloaded.").font(.caption).foregroundStyle(.secondary)
            }
            Text("The repo must hold a CTranslate2 (faster-whisper) conversion of a large-v1/v2/v3 or turbo-sized model: model.bin, config.json and a tokenizer.")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failure(let error):
            if error != .empty {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            } else {
                Text("Paste a model page URL or type owner/name.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Language

    private var languageSection: some View {
        Section("Language") {
            Picker("Spoken language", selection: $model.settings.languageCode) {
                Text("Auto-detect").tag(String?.none)
                Divider()
                ForEach(WhisperLanguages.all) { language in
                    Text(language.name).tag(Optional(language.code))
                }
            }
            if let warning = model.englishOnlyWarning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
    }

    // MARK: Output

    private var outputSection: some View {
        Section("Output") {
            Picker("Format", selection: $model.settings.outputFormat) {
                ForEach(OutputFormat.allCases) { Text($0.displayName).tag($0) }
            }
            Toggle(isOn: $model.settings.wordTimestamps) {
                Text("Word timestamps")
                Text("Times each word. Slower: adds roughly 80% to the run.")
            }
            if model.settings.wordTimestamps {
                Label("MetalWhisper 0.2.2 often returns wrong segment and word times when this is on (later segments restart at 0:00). Turn it off for accurate subtitles.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            if model.wordLevelCuesAvailable {
                Toggle(isOn: $model.wordLevelCues) {
                    Text("One cue per word")
                    Text("Subtitles show each word on its own instead of whole segments.")
                }
            }
        }
    }

    // MARK: Advanced

    private var advancedSection: some View {
        Section {
            DisclosureGroup(isExpanded: $model.advancedExpanded) {
                Picker("Compute type", selection: $model.settings.computeType) {
                    ForEach(ComputeTypeOption.allCases) { Text($0.displayName).tag($0) }
                }
                .help("int8 variants use less memory but may fail on some models with the Metal backend.")

                Stepper(value: $model.settings.beamSize, in: 1...20) {
                    LabeledContent("Beam size", value: "\(model.settings.beamSize)")
                }
                .help("Higher values search more candidates: slower, sometimes more accurate. 1 = greedy.")

                VStack(alignment: .leading, spacing: 4) {
                    Text("Temperature")
                    TextField("Temperature", text: $model.settings.temperatures, prompt: Text("0.0, 0.6"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                    if let error = model.temperatureError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    } else {
                        Text("One value, or a comma-separated fallback list tried in order when decoding fails.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Initial prompt")
                    TextField("Initial prompt", text: $model.settings.initialPrompt,
                              prompt: Text("e.g. A podcast about Swift and Metal."), axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...5)
                        .labelsHidden()
                    Text("Context for the first window: style, topic, spelling of names.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Hot words (glossary)")
                    TextField("Hot words", text: $model.settings.hotwords,
                              prompt: Text("One term per line"), axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(3...8)
                        .labelsHidden()
                    Text("Names and jargon the model should favour. One per line or comma-separated.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Button("Restore Defaults") {
                    let keep = model.settings
                    var fresh = TranscriptionSettings()
                    fresh.languageCode = keep.languageCode
                    fresh.outputFormat = keep.outputFormat
                    fresh.wordTimestamps = keep.wordTimestamps
                    model.settings = fresh
                }
            } label: {
                // The whole row toggles, not just the small chevron.
                Button {
                    withAnimation(.snappy) { model.advancedExpanded.toggle() }
                } label: {
                    Text("Advanced options")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(model.advancedExpanded ? "Collapses the advanced options" : "Shows the advanced options")
            }
        }
    }
}
