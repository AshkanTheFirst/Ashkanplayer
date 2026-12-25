import SwiftUI
import AshkanplayerCore
import PluginEngine

struct SettingsView: View {
    @Environment(AppCoordinator.self) private var coordinator

    @State private var newInstanceURL: String = ""
    @State private var healthResults: [String: InstanceHealthResult] = [:]
    @State private var isCheckingHealth: Bool = false

    var body: some View {
        @Bindable var bindable = coordinator

        Form {
            Section("Media Quality") {
                qualityPicker("Wi-Fi Streaming", selection: $bindable.settings.wifiQuality)
                qualityPicker("Cellular Streaming", selection: $bindable.settings.cellularQuality)
                qualityPicker("Offline Downloads", selection: $bindable.settings.downloadQuality)
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Playback") {
                VStack(alignment: .leading) {
                    HStack {
                        Text("Crossfade")
                        Spacer()
                        Text("\(Int(coordinator.settings.crossfadeSeconds))s")
                            .foregroundStyle(SpotifyTheme.textSecondary)
                    }
                    Slider(value: $bindable.settings.crossfadeSeconds, in: 0...12, step: 1)
                        .tint(SpotifyTheme.accentGreen)
                }
                Toggle("AutoMix (Smart Dual-Deck Overlap)", isOn: $bindable.settings.autoMixEnabled)
                Toggle("Gapless Album Playback", isOn: $bindable.settings.gaplessEnabled)
                Toggle("Volume Normalization", isOn: $bindable.settings.normalizeVolume)
                Toggle("Autoplay Radio", isOn: $bindable.settings.autoplayEnabled)
                Toggle("Fewer Repeats in Shuffle", isOn: $bindable.settings.fewerRepeatsEnabled)
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Audio & Tools") {
                NavigationLink("Equalizer (10-Band)") { EqualizerView() }
                NavigationLink("Storage & Cache") { StorageCacheView() }
                NavigationLink("Import Spotify Library") { ImporterView(initialFileURL: nil) }
                NavigationLink("Personal Listening Stats") { PersonalStatsView() }
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Lyrics Translation") {
                Picker("Target Language", selection: $bindable.settings.preferredLyricLanguage) {
                    Text("Persian (فارسی)").tag("fa")
                    Text("English").tag("en")
                    Text("German").tag("de")
                    Text("French").tag("fr")
                    Text("Spanish").tag("es")
                    Text("Turkish").tag("tr")
                }
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Piped / Invidious Instances") {
                ForEach(coordinator.settings.pipedInstances, id: \.self) { instance in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(instance)
                                .font(.caption)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let check = healthResults[instance] {
                                Text(check.isHealthy ? "Healthy · \(check.latencyMs ?? 0)ms" : (check.errorMessage ?? "Unreachable"))
                                    .font(.caption2)
                                    .foregroundStyle(check.isHealthy ? SpotifyTheme.accentGreen : SpotifyTheme.danger)
                            }
                        }
                        Spacer()
                    }
                }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) where coordinator.settings.pipedInstances.indices.contains(idx) {
                        coordinator.settings.pipedInstances.remove(at: idx)
                    }
                }

                HStack {
                    TextField("https://pipedapi.example.com", text: $newInstanceURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Add") {
                        let trimmed = newInstanceURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard URL(string: trimmed) != nil, !trimmed.isEmpty else { return }
                        coordinator.settings.pipedInstances.append(trimmed)
                        newInstanceURL = ""
                    }
                    .foregroundStyle(SpotifyTheme.accentGreen)
                }

                Button {
                    Task { await checkAllInstances() }
                } label: {
                    if isCheckingHealth {
                        ProgressView()
                    } else {
                        Label("Test Instance Health", systemImage: "antenna.radiowaves.left.and.right")
                    }
                }
            }
            .listRowBackground(SpotifyTheme.bgElevated)

            Section("Custom Plugin Resolver URL (Optional)") {
                TextField("https://your-resolver.example", text: $bindable.settings.customResolverEndpoint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .listRowBackground(SpotifyTheme.bgElevated)
        }
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Settings")
    }

    private func qualityPicker(_ title: String, selection: Binding<MediaQualityTier>) -> some View {
        Picker(title, selection: selection) {
            ForEach(MediaQualityTier.allCases) { tier in
                Text(tier.title).tag(tier)
            }
        }
    }

    private func checkAllInstances() async {
        isCheckingHealth = true
        defer { isCheckingHealth = false }
        var map: [String: InstanceHealthResult] = [:]
        for raw in coordinator.settings.pipedInstances {
            guard let url = URL(string: raw) else { continue }
            let result = await coordinator.registry.pipedPlugin.healthCheck(baseURL: url)
            map[raw] = result
        }
        healthResults = map
    }
}
