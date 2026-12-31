import SpeakCore
import SwiftUI

struct HistorySettingsPane: View {
    let appState: AppState
    @State private var search = ""
    @State private var confirmsClear = false

    var body: some View {
        let records = filteredRecords

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                SettingsSearchField(prompt: "Search dictations", text: $search)
                Button("Clear All…", role: .destructive) { confirmsClear = true }
                    .glassButton()
                    .disabled(appState.history.items.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            if records.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(records) { record in
                            HistoryCard(
                                record: record,
                                onCopy: { appState.textInserter.copyToClipboard(record.text) },
                                onDelete: { appState.history.delete(id: record.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                }
            }
        }
        .confirmationDialog("Delete all dictations?", isPresented: $confirmsClear) {
            Button("Delete All", role: .destructive) { appState.history.clear() }
        } message: {
            Text("This can’t be undone.")
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if appState.history.items.isEmpty {
            ContentUnavailableView(
                "No Dictations Yet",
                systemImage: "waveform",
                description: Text("Hold fn, or double-tap it, anywhere on your Mac to start.")
            )
        } else {
            ContentUnavailableView.search(text: search)
        }
    }

    private var filteredRecords: [TranscriptionRecord] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return appState.history.items }
        return appState.history.items.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }
}

private struct HistoryCard: View {
    let record: TranscriptionRecord
    let onCopy: () -> Void
    let onDelete: () -> Void
    @State private var justCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(record.text)
                .font(.system(size: 13))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 12) {
                Text(metadata)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button {
                    onCopy()
                    justCopied = true
                } label: {
                    Label(justCopied ? "Copied" : "Copy", systemImage: justCopied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(SpeakTheme.labelBlue)
                }
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
                .help("Delete")
                .accessibilityLabel("Delete dictation")
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.borderless)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .task(id: justCopied) {
            guard justCopied else { return }
            try? await Task.sleep(for: .seconds(1.4))
            justCopied = false
        }
    }

    private var metadata: String {
        let words = record.wordCount
        return [
            record.createdAt.formatted(date: .abbreviated, time: .shortened),
            "\(words) \(words == 1 ? "word" : "words")",
            String(format: "%.1f s", record.durationSeconds),
            ModelCatalog.friendlyLanguageName(for: record.language),
            record.mode.label,
        ].joined(separator: " · ")
    }
}
