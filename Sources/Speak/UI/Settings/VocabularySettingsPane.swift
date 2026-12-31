import SpeakCore
import SwiftUI

struct VocabularySettingsPane: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                TextEditor(text: $settings.customVocabulary)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 170)
                    .overlay(alignment: .topLeading) {
                        if settings.customVocabulary.isEmpty {
                            Text("Kubernetes, PostgreSQL, SwiftUI, GraphQL…")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Custom vocabulary")
            } header: {
                Text("Custom Vocabulary")
                Text("Speak leans toward these words when it hears something similar. Separate them with commas or new lines.")
            }

            Section("What to Add") {
                LabeledContent("Names", value: "Siobhán, Nguyen, Takahashi")
                LabeledContent("Products", value: "SwiftUI, Figma, Linear")
                LabeledContent("Technical terms", value: "Kubernetes, PostgreSQL, OAuth")
            }
        }
        .formStyle(.grouped)
    }
}
