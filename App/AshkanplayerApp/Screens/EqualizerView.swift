import SwiftUI
import AudioEngine

struct EqualizerView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Presets") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EqualizerPresets.all) { preset in
                            Button(preset.name) {
                                coordinator.settings.equalizerPresetName = preset.name
                                coordinator.settings.equalizerBandsDB = preset.bandsDB
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(coordinator.settings.equalizerPresetName == preset.name ? .black : .white)
                            .background(
                                coordinator.settings.equalizerPresetName == preset.name ? SpotifyTheme.accentGreen : SpotifyTheme.bgHighlight,
                                in: Capsule()
                            )
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(SpotifyTheme.bgElevated)
            }

            Section("10-Band Equalizer (-12dB to +12dB)") {
                ForEach(Array(EqualizerPresets.frequenciesHz.enumerated()), id: \.offset) { idx, freq in
                    HStack(spacing: 12) {
                        Text(freq >= 1000 ? "\(Int(freq / 1000))kHz" : "\(Int(freq))Hz")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(SpotifyTheme.textSecondary)
                            .frame(width: 52, alignment: .leading)

                        Slider(
                            value: Binding(
                                get: { coordinator.settings.equalizerBandsDB.indices.contains(idx) ? coordinator.settings.equalizerBandsDB[idx] : 0 },
                                set: { newValue in
                                    if coordinator.settings.equalizerBandsDB.indices.contains(idx) {
                                        coordinator.settings.equalizerBandsDB[idx] = newValue
                                        coordinator.settings.equalizerPresetName = "Custom"
                                    }
                                }
                            ),
                            in: -12...12,
                            step: 0.5
                        )
                        .tint(SpotifyTheme.accentGreen)

                        Text(String(format: "%+.1f", coordinator.settings.equalizerBandsDB.indices.contains(idx) ? coordinator.settings.equalizerBandsDB[idx] : 0))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 40, alignment: .trailing)
                    }
                    .listRowBackground(SpotifyTheme.bgElevated)
                }
            }

            Section("Dynamics") {
                Toggle("Volume Normalization (loudnorm)", isOn: Binding(
                    get: { coordinator.settings.normalizeVolume },
                    set: { coordinator.settings.normalizeVolume = $0 }
                ))
                .listRowBackground(SpotifyTheme.bgElevated)
            }
        }
        .scrollContentBackground(.hidden)
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .navigationTitle("Equalizer")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
