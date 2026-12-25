import SwiftUI
import AshkanplayerCore
import PluginEngine

#if canImport(Translation)
import Translation
#endif

struct LyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    let track: Track

    @State private var document: LyricDocument?
    @State private var isLoading: Bool = true
    @State private var translatedLines: [String]?
    @State private var showTranslation: Bool = false
    @State private var selectedLineForShare: String?

    #if canImport(Translation)
    @State private var translationConfig: TranslationSession.Configuration?
    #endif

    var body: some View {
        ZStack {
            coordinator.currentArtworkTint.ignoresSafeArea()

            VStack(spacing: 12) {
                header

                if isLoading {
                    Spacer()
                    ProgressView("Loading synced lyrics…")
                        .tint(.white)
                    Spacer()
                } else if let doc = document, !doc.lines.isEmpty {
                    lyricsScrollContent(doc: doc)
                } else {
                    Spacer()
                    ContentUnavailableView(
                        "No Lyrics Found",
                        systemImage: "music.mic",
                        description: Text("LRCLIB did not return lyrics for this track.")
                    )
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .task(id: track.id) {
            await loadLyrics()
        }
        #if canImport(Translation)
        .modifier(LyricsTranslationModifier(
            configuration: $translationConfig,
            document: document,
            targetLanguage: coordinator.settings.preferredLyricLanguage,
            service: coordinator.translationService,
            onTranslated: { lines in
                translatedLines = lines
                showTranslation = true
            }
        ))
        #endif
        .sheet(isPresented: Binding(
            get: { selectedLineForShare != nil },
            set: { if !$0 { selectedLineForShare = nil } }
        )) {
            if let line = selectedLineForShare {
                LyricShareCardSheet(
                    track: track,
                    lyricText: line,
                    tintColor: coordinator.currentArtworkTint
                )
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }

            Spacer()

            if document != nil {
                Button {
                    triggerTranslationToggle()
                } label: {
                    Label(showTranslation ? "Original" : "Translate", systemImage: "translate")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.28), in: Capsule())
                        .foregroundStyle(.white)
                }
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    private func lyricsScrollContent(doc: LyricDocument) -> some View {
        let activeIndex = doc.activeLineIndex(at: coordinator.playback.currentTime)
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                        let isActive = (idx == activeIndex)
                        let translatedText = (showTranslation && translatedLines?.indices.contains(idx) == true)
                            ? translatedLines?[idx]
                            : nil
                        VStack(alignment: .leading, spacing: 4) {
                            Text(line.text)
                                .font(.title2.bold())
                                .foregroundStyle(isActive || !doc.isSynced ? .white : .white.opacity(0.45))
                                .scaleEffect(isActive ? 1.02 : 1.0, anchor: .leading)
                                .animation(.easeOut(duration: 0.2), value: isActive)

                            if let translatedText {
                                Text(translatedText)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white.opacity(isActive ? 0.92 : 0.6))
                            }
                        }
                        .id(idx)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if doc.isSynced {
                                coordinator.playback.seek(to: line.startTime)
                            }
                        }
                        .onLongPressGesture {
                            selectedLineForShare = line.text
                        }
                    }
                }
                .padding(.vertical, 28)
            }
            .onChange(of: activeIndex) { _, newIndex in
                guard let newIndex else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
    }

    private func loadLyrics() async {
        isLoading = true
        defer { isLoading = false }
        document = try? await coordinator.lyricsPlugin.fetchLyrics(
            title: track.title,
            artist: track.artist,
            album: track.album,
            duration: track.duration
        )
    }

    private func triggerTranslationToggle() {
        if showTranslation {
            showTranslation = false
            return
        }
        if translatedLines != nil {
            showTranslation = true
            return
        }
        #if canImport(Translation)
        let target = Locale.Language(identifier: coordinator.settings.preferredLyricLanguage)
        if translationConfig == nil {
            translationConfig = TranslationSession.Configuration(target: target)
        } else {
            translationConfig?.invalidate()
        }
        #endif
    }
}

#if canImport(Translation)
private struct LyricsTranslationModifier: ViewModifier {
    @Binding var configuration: TranslationSession.Configuration?
    let document: LyricDocument?
    let targetLanguage: String
    let service: LyricsTranslationService
    let onTranslated: ([String]) -> Void

    func body(content: Content) -> some View {
        content
            .translationTask(configuration) { session in
                guard let document else { return }
                if let lines = try? await service.translate(document: document, targetLanguage: targetLanguage, using: session) {
                    await MainActor.run {
                        onTranslated(lines)
                    }
                }
            }
    }
}
#endif

private struct LyricShareCardSheet: View {
    let track: Track
    let lyricText: String
    let tintColor: Color
    @State private var renderedImage: UIImage?

    var body: some View {
        VStack(spacing: 20) {
            cardContent
                .padding(24)

            if let renderedImage {
                ShareLink(
                    item: Image(uiImage: renderedImage),
                    preview: SharePreview("\(track.title) — Lyrics", image: Image(uiImage: renderedImage))
                ) {
                    Label("Share Lyric Card", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(SpotifyTheme.accentGreen, in: Capsule())
                }
                .padding(.horizontal, 24)
            }
        }
        .background(SpotifyTheme.bgPrimary.ignoresSafeArea())
        .task {
            let renderer = ImageRenderer(content: cardContent.frame(width: 340))
            renderer.scale = 3.0
            renderedImage = renderer.uiImage
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Circle().fill(SpotifyTheme.accentGreen).frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.subheadline.bold()).foregroundStyle(.white)
                    Text(track.artist).font(.caption).foregroundStyle(.white.opacity(0.75))
                }
            }
            Text("\"\(lyricText)\"")
                .font(.title2.bold())
                .foregroundStyle(.white)
            Text("Ashkanplayer")
                .font(.caption2.bold())
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tintColor.gradient, in: RoundedRectangle(cornerRadius: 18))
    }
}
