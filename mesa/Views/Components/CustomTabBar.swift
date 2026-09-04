import SwiftUI

enum AppTab: CaseIterable {
    case recipes
    case favorites
    case lists
    case settings

    var icon: String {
        switch self {
        case .recipes: "fork.knife"
        case .favorites: "heart"
        case .lists: "folder"
        case .settings: "gearshape"
        }
    }

    var selectedIcon: String {
        switch self {
        case .recipes: "fork.knife"
        case .favorites: "heart.fill"
        case .lists: "folder.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct CustomTabBar: View {
    @Binding var selectedTab: AppTab
    var onAddTapped: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    tabButton(tab: tab)
                }
            }
            .padding(8)
            .background(
                Capsule()
                    .fill(Color.appSurface)
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
            )

            Button(action: onAddTapped) {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.appOnAccent)
                    .frame(width: 60, height: 60)
                    .background(
                        Circle()
                            .fill(Color.appAccent)
                            .shadow(color: .black.opacity(0.16), radius: 12, y: 6)
                    )
            }
        }
        .padding(.horizontal, 20)
    }

    private func tabButton(tab: AppTab) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedTab = tab
            }
        } label: {
            Image(systemName: selectedTab == tab ? tab.selectedIcon : tab.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(selectedTab == tab ? Color.appOnAccent : Color.appTextSecondary)
                .frame(width: 44, height: 44)
                .background {
                    if selectedTab == tab {
                        Capsule().fill(Color.appAccent)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle(for: tab))
    }

    private func accessibilityTitle(for tab: AppTab) -> String {
        switch tab {
        case .recipes: AppLocalization.string("tab.recipes", defaultValue: "Recipes")
        case .favorites: AppLocalization.string("tab.favorites", defaultValue: "Favorites")
        case .lists: AppLocalization.string("tab.lists", defaultValue: "Lists")
        case .settings: AppLocalization.string("tab.settings", defaultValue: "Settings")
        }
    }
}

#Preview {
    CustomTabBar(selectedTab: .constant(.recipes), onAddTapped: {})
        .padding()
        .background(Color.appBackground)
}
