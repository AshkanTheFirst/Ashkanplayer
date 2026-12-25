import SwiftUI

struct MainTabView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Namespace private var playerNamespace
    @State private var selectedTab: Int = 0

    var body: some View {
        @Bindable var bindable = coordinator

        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView()
                }
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

                NavigationStack {
                    SearchView()
                }
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .tag(1)

                NavigationStack {
                    LibraryView()
                }
                .tabItem {
                    Label("Your Library", systemImage: "books.vertical.fill")
                }
                .tag(2)
            }
            .tint(.white)

            if coordinator.playback.currentTrack != nil && !coordinator.isFullPlayerPresented {
                FloatingMiniPlayer(namespace: playerNamespace) {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                        coordinator.isFullPlayerPresented = true
                    }
                }
                .padding(.bottom, 54)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .fullScreenCover(isPresented: $bindable.isFullPlayerPresented) {
            FullPlayerView(namespace: playerNamespace)
                .environment(coordinator)
        }
        .sheet(isPresented: $bindable.isImporterPresented) {
            NavigationStack {
                ImporterView(initialFileURL: coordinator.pendingImportFileURL)
            }
            .environment(coordinator)
        }
        .task {
            await coordinator.refreshHomeShelves()
        }
    }
}
