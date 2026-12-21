import iTorahAccountKit
import SwiftUI

public struct ITorahAccountAvatar: View {
    public let account: ITorahAccount?
    public var size: CGFloat
    public var showStatusRing: Bool

    public init(account: ITorahAccount?, size: CGFloat = 38, showStatusRing: Bool = true) {
        self.account = account
        self.size = size
        self.showStatusRing = showStatusRing
    }

    private var avatarColor: Color {
        guard let key = account?.subject else {
            return Color(uiColor: .systemBlue)
        }
        let palette: [Color] = [
            Color(uiColor: .systemBlue),
            Color(uiColor: .systemIndigo),
            Color(uiColor: .systemTeal),
            Color(uiColor: .systemPurple),
            Color(uiColor: .systemCyan),
        ]
        let hash = key.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return palette[abs(hash) % palette.count]
    }

    public var body: some View {
        ZStack {
            if showStatusRing, account != nil {
                Circle()
                    .strokeBorder(
                        avatarColor.opacity(0.32),
                        lineWidth: max(1.5, size * 0.05)
                    )
                    .frame(width: size, height: size)
            }

            Circle()
                .fill(avatarColor)
                .frame(
                    width: showStatusRing && account != nil ? size - max(5, size * 0.14) : size,
                    height: showStatusRing && account != nil ? size - max(5, size * 0.14) : size
                )
                .overlay {
                    if let account {
                        Text(account.initials)
                            .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: size * 0.44, weight: .medium))
                            .foregroundStyle(.white)
                            .symbolRenderingMode(.monochrome)
                    }
                }
        }
        .accessibilityHidden(true)
    }
}
