import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKeys.onboardingDone) private var onboardingDone = false
    @StateObject private var lock = AppLock()

    var body: some View {
        ZStack {
            if onboardingDone {
                MainTabView()
            } else {
                OnboardingView()
            }
            if lock.isLocked {
                LockView(lock: lock)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: lock.isLocked)
        .onAppear {
            lock.lockIfNeeded()
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: lock.lockIfNeeded()
            case .active: refresh()
            default: break
            }
        }
    }

    private func refresh() {
        guard onboardingDone else { return }
        RecurringEngine.process(context: context)
        Notifier.reschedule(context: context)
    }
}

struct LockView: View {
    @ObservedObject var lock: AppLock

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Tasca è bloccata")
                    .font(.title2.weight(.bold))
                Button {
                    lock.unlock()
                } label: {
                    Label("Sblocca", systemImage: "faceid")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .clipShape(Capsule())
            }
        }
        .onAppear { lock.unlock() }
    }
}

struct MainTabView: View {
    @State private var tab = 0
    @State private var showNewEntry = false

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            EntriesView()
                .tabItem { Label("Movimenti", systemImage: "list.bullet.rectangle.fill") }
                .tag(1)
            StatsView()
                .tabItem { Label("Statistiche", systemImage: "chart.pie.fill") }
                .tag(2)
            MoreView()
                .tabItem { Label("Altro", systemImage: "square.grid.2x2.fill") }
                .tag(3)
        }
        .overlay(alignment: .bottomTrailing) {
            if tab < 2 {
                AddButton { showNewEntry = true }
                    .padding(.trailing, 20)
                    .padding(.bottom, 64)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: tab)
        .sheet(isPresented: $showNewEntry) {
            EntryEditorView()
        }
    }
}
