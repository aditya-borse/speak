import SpeakCore
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case languages = "Languages"
    case vocabulary = "Vocabulary"
    case history = "History"
    case system = "System"

    var id: String { rawValue }
    var title: String { rawValue }

    var symbol: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .appearance: return "macwindow.on.rectangle"
        case .languages: return "globe"
        case .vocabulary: return "text.book.closed"
        case .history: return "clock.arrow.circlepath"
        case .system: return "checkmark.shield"
        }
    }

    var tint: Color {
        switch self {
        case .general: return SpeakTheme.blue
        case .appearance: return SpeakTheme.indigo
        case .languages: return SpeakTheme.teal
        case .vocabulary: return SpeakTheme.purple
        case .history: return .orange
        case .system: return .green
        }
    }
}

struct SettingsView: View {
    let appState: AppState
    @State private var selection: SettingsSection?

    init(appState: AppState, initialSection: SettingsSection = .general) {
        self.appState = appState
        _selection = State(initialValue: initialSection)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: $selection) {
                ForEach(SettingsSection.allCases) { section in
                    Label {
                        Text(section.title)
                            .foregroundStyle(selection == section ? Color.white : .primary)
                    } icon: {
                        SettingsBadge(symbol: section.symbol, tint: section.tint)
                    }
                    .tag(section)
                    .listRowBackground(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selection == section ? SpeakTheme.blue : .clear)
                            .padding(.horizontal, 10)
                    )
                }
            }
            .listStyle(.sidebar)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 180, ideal: 196, max: 230)
        } detail: {
            pane
                .clipped()
                .navigationTitle((selection ?? .general).title)
        }
    }

    @ViewBuilder
    private var pane: some View {
        switch selection ?? .general {
        case .general: GeneralSettingsPane(appState: appState)
        case .appearance: AppearanceSettingsPane(appState: appState)
        case .languages: LanguagesSettingsPane(appState: appState)
        case .vocabulary: VocabularySettingsPane(settings: appState.settings)
        case .history: HistorySettingsPane(appState: appState)
        case .system: SystemSettingsPane(appState: appState)
        }
    }
}

struct SettingsBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(tint.gradient)
            )
            .accessibilityHidden(true)
    }
}

struct SettingsToggle: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
            if let caption {
                Text(caption)
            }
        }
        .tint(SpeakTheme.blue)
    }
}

struct SettingsSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .labelsHidden()
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

struct StatusCapsule: View {
    let text: String
    let isGood: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(isGood ? .green : .orange)
            .background(Capsule().fill((isGood ? Color.green : .orange).opacity(0.15)))
            .fixedSize()
    }
}

extension View {
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent).tint(SpeakTheme.blue)
            } else {
                buttonStyle(.glass).tint(nil)
            }
        } else if prominent {
            buttonStyle(.borderedProminent).tint(SpeakTheme.blue)
        } else {
            buttonStyle(.bordered).tint(nil)
        }
    }
}
