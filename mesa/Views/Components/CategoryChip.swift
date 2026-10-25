import SwiftUI

struct CategoryChip: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        Text(LocalizedStringKey(title))
            .font(MesaTypography.title)
            .foregroundStyle(isSelected ? Color.appOnAccent : Color.appTextPrimary)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(isSelected ? Color.appAccent : Color.appChip)
            )
    }
}

/// Tag pequena usada dentro dos cards de receita (ex: "Japanese", "Meat")
struct TagChip: View {
    let title: String
    var isProminent = false

    var body: some View {
        Text(title)
            .font(
                isProminent
                    ? MesaTypography.title
                    : MesaTypography.caption.weight(.semibold)
            )
            .foregroundStyle(Color.appOnAccent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, isProminent ? 16 : 12)
            .padding(.vertical, isProminent ? 8 : 5)
            .background(Capsule().fill(Color.appAccent))
    }
}

/// Badge pequeno neutro (fundo cinza) usado para info como tempo/porções na Home.
struct MetaBadge: View {
    var icon: String? = nil
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
            }
            Text(text)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .font(MesaTypography.caption.weight(.semibold))
        .foregroundStyle(Color.appTextSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.appChip))
    }
}

#Preview {
    VStack(spacing: 12) {
        HStack {
            CategoryChip(title: "See All", isSelected: true)
            CategoryChip(title: "Japanese", isSelected: false)
            TagChip(title: "Meat")
        }
        HStack {
            MetaBadge(icon: "clock", text: "30m")
            MetaBadge(icon: "fork.knife", text: "1 serving")
        }
    }
    .padding()
}
