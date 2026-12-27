import SwiftUI

struct FrenchAccentBar: View {
    let onInsert: (String) -> Void
    private let accents = ["é", "è", "ê", "ë", "à", "â", "ç", "ù", "û", "ô", "î", "œ", "'", "-"]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(accents, id: \.self) { char in
                    Button {
                        onInsert(char)
                    } label: {
                        Text(char)
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(AppTheme.subtleBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Insert \(char)")
                }
            }
            .padding(.vertical, 1)
        }
    }
}
