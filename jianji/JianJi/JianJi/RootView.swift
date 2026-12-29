import SwiftUI

/// 底部导航的四个页面（中间「记一笔」为快捷按钮）。
enum AppTab: Hashable {
    case home
    case stats
    case categories
    case profile
}

/// 应用根视图：页面切换、底部导航与快捷记账弹层。
struct RootView: View {
    @EnvironmentObject private var store: LedgerStore
    @State private var tab: AppTab = .home
    @State private var showRecord = false

    var body: some View {
        Group {
            switch tab {
            case .home:
                HomeView(onAdd: { showRecord = true })
            case .stats:
                StatsView()
            case .categories:
                NavigationStack {
                    CategoryManagerView()
                }
            case .profile:
                ProfileView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AppTabBar(selection: $tab, onAdd: { showRecord = true })
        }
        .sheet(isPresented: $showRecord) {
            RecordView()
                .environmentObject(store)
        }
        .tint(Theme.accent)
    }
}

/// 自定义底部导航栏。
struct AppTabBar: View {
    @Binding var selection: AppTab
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home, title: "明细", icon: "list.bullet.rectangle", activeIcon: "list.bullet.rectangle.fill")
            tabButton(.stats, title: "统计", icon: "chart.pie", activeIcon: "chart.pie.fill")
            addButton
            tabButton(.categories, title: "分类", icon: "square.grid.2x2", activeIcon: "square.grid.2x2.fill")
            tabButton(.profile, title: "我的", icon: "person", activeIcon: "person.fill")
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.separator.opacity(0.35))
                .frame(height: 0.5)
        }
    }

    private func tabButton(_ tab: AppTab, title: String, icon: String, activeIcon: String) -> some View {
        let isActive = selection == tab
        return Button {
            if selection != tab {
                Haptic.tap()
                selection = tab
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: isActive ? activeIcon : icon)
                    .font(.system(size: 19, weight: isActive ? .semibold : .regular))
                    .frame(height: 23)
                Text(title)
                    .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? Theme.accent : Theme.secondaryText)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var addButton: some View {
        Button {
            Haptic.tap()
            onAdd()
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 44, height: 44)
                        .shadow(color: Theme.accent.opacity(0.35), radius: 8, x: 0, y: 4)
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text("记一笔")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("记一笔")
    }
}
