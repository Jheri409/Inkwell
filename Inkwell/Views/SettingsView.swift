import SwiftUI

struct SettingsView: View {
    @AppStorage(Prefs.languageKey) private var language = "en"
    @AppStorage(Prefs.dataSaverKey) private var dataSaver = false
    @AppStorage(Prefs.readerModeKey) private var readerMode: ReaderMode = .vertical
    @AppStorage(Prefs.suggestiveKey) private var suggestive = true
    @AppStorage(Prefs.eroticaKey) private var erotica = false
    @AppStorage(Prefs.pornographicKey) private var pornographic = false

    @State private var cacheCleared = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Chapter language", selection: $language) {
                        ForEach(Prefs.languages) { Text($0.name).tag($0.code) }
                    }
                } footer: {
                    Text("Browse and chapter lists only show titles translated into this language.")
                }

                Section("Reader") {
                    Picker("Default mode", selection: $readerMode) {
                        ForEach(ReaderMode.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Data saver", isOn: $dataSaver)
                }

                Section {
                    Toggle("Suggestive", isOn: $suggestive)
                    Toggle("Erotica", isOn: $erotica)
                    Toggle("Pornographic", isOn: $pornographic)
                } header: {
                    Text("Content ratings")
                } footer: {
                    Text("Safe titles are always shown.")
                }

                Section {
                    Button(cacheCleared ? "Image cache cleared" : "Clear image cache") {
                        Task {
                            await ImagePipeline.shared.clear()
                            cacheCleared = true
                        }
                    }
                    .disabled(cacheCleared)
                }

                Section {
                    Link("MangaDex", destination: URL(string: "https://mangadex.org")!)
                } footer: {
                    Text("Inkwell reads content from the public MangaDex API. It isn't affiliated with MangaDex. Please support the scanlation groups and official releases.")
                }
            }
            .navigationTitle("Settings")
        }
    }
}
