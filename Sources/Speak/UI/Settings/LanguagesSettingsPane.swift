import SpeakCore
import SwiftUI

struct LanguagesSettingsPane: View {
    let appState: AppState
    @State private var search = ""

    var body: some View {
        @Bindable var settings = appState.settings
        let packs = filteredPacks

        Form {
            Section("Active Language") {
                if appState.loadedLanguages.isEmpty {
                    LabeledContent(
                        "Language",
                        value: ModelCatalog.friendlyLanguageName(for: settings.selectedLanguage)
                    )
                } else {
                    Picker(selection: $settings.selectedLanguage) {
                        ForEach(appState.loadedLanguages, id: \.self) { code in
                            Text(ModelCatalog.friendlyLanguageName(for: code)).tag(code)
                        }
                    } label: {
                        Text("Language")
                        Text("Pack: \(activePackName)")
                    }
                }

                SettingsToggle(
                    title: "Detect spoken language automatically",
                    caption: "Chooses among the languages in the active pack using TinyLID (~4 MB).",
                    isOn: Binding(
                        get: { settings.autoDetectLanguage },
                        set: { newValue in
                            settings.autoDetectLanguage = newValue
                            Task { await appState.updateAutoDetectSetting() }
                        }
                    )
                )

                if let download = appState.activeDownload {
                    ProgressView(value: max(0.02, min(1, download.fractionCompleted))) {
                        Text(download.label)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .tint(SpeakTheme.blue)
                }
            }

            Section {
                SettingsSearchField(prompt: "Search packs or languages", text: $search)
                if packs.isEmpty {
                    Text("No packs match “\(search)”.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                ForEach(packs) { pack in
                    packRow(pack)
                }
            } header: {
                Text("Language Packs")
            } footer: {
                Text("\(ModelCatalog.packs.count) packs. Everything runs on this Mac.")
            }
        }
        .formStyle(.grouped)
    }

    private func packRow(_ pack: ModelPack) -> some View {
        let isActive = pack.id == appState.settings.selectedPackID

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pack.displayName)
                    .fontWeight(isActive ? .semibold : .regular)
                Text("\(pack.id) · \(String(format: "%.1f", pack.approxSizeMiB)) MB")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if appState.downloadingPackIDs.contains(pack.id) || (isActive && appState.isModelLoading) {
                ProgressView()
                    .controlSize(.small)
            } else if isActive {
                Label("Active", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SpeakTheme.labelBlue)
            } else if appState.installedPackIDs.contains(pack.id) {
                Button {
                    appState.deletePack(pack.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete downloaded pack")
                .accessibilityLabel("Delete \(pack.displayName)")

                Button("Use") { switchTo(pack) }
                    .glassButton()
                    .controlSize(.small)
                    .disabled(appState.isModelLoading)
            } else {
                Button("Download & Use") { switchTo(pack) }
                    .glassButton()
                    .controlSize(.small)
                    .disabled(appState.isModelLoading)
            }
        }
    }

    private func switchTo(_ pack: ModelPack) {
        Task { await appState.switchPack(to: pack.id) }
    }

    private var activePackName: String {
        ModelCatalog.pack(id: appState.settings.selectedPackID)?.displayName ?? appState.settings.selectedPackID
    }

    private var filteredPacks: [ModelPack] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return ModelCatalog.packs }
        return ModelCatalog.packs.filter { pack in
            pack.displayName.localizedCaseInsensitiveContains(query)
                || pack.id.localizedCaseInsensitiveContains(query)
                || pack.languages.contains {
                    $0.name.localizedCaseInsensitiveContains(query) || $0.code.localizedCaseInsensitiveContains(query)
                }
        }
    }
}
