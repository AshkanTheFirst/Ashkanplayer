import SwiftUI
import WebKit

struct SpotifyWebImporterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let onFileDownloaded: (URL) -> Void

    private let exportifyURL = URL(string: "https://exportify.net")!

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(SpotifyTheme.accentGreen)
                    Text("Using Google or Apple login? Open Exportify in Safari & share the CSV back to Ashkanplayer.")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Safari") {
                        openURL(exportifyURL)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(SpotifyTheme.accentGreen)
                }
                .padding(10)
                .background(SpotifyTheme.bgElevated)

                ExportifyWebView(url: exportifyURL) { fileURL in
                    onFileDownloaded(fileURL)
                    dismiss()
                }
            }
            .navigationTitle("Exportify Importer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

private struct ExportifyWebView: UIViewRepresentable {
    let url: URL
    let onDownloaded: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onDownloaded: onDownloaded)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKDownloadDelegate {
        let onDownloaded: (URL) -> Void
        private var currentDestination: URL?

        init(onDownloaded: @escaping (URL) -> Void) {
            self.onDownloaded = onDownloaded
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if !navigationResponse.canShowMIMEType || (navigationResponse.response.mimeType?.contains("csv") == true) {
                decisionHandler(.download)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)-\(suggestedFilename)")
            currentDestination = dest
            completionHandler(dest)
        }

        func downloadDidFinish(_ download: WKDownload) {
            if let dest = currentDestination {
                DispatchQueue.main.async {
                    self.onDownloaded(dest)
                }
            }
        }
    }
}
