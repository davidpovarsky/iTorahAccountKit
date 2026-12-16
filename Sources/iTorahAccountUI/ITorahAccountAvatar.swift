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

    private var gradientColors: [Color] {
        guard let key = account?.subject else {
            return [.indigo, .blue]
        }
        let palettes: [[Color]] = [
            [.indigo, .blue],
            [.blue, .cyan],
            [.purple, .indigo],
            [.teal, .blue],
            [.indigo, .mint],
        ]
        let hash = key.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return palettes[abs(hash) % palettes.count]
    }

    public var body: some View {
        ZStack {
            if showStatusRing, account != nil {
                Circle()
                    .strokeBorder(
                        AngularGradient(
                            colors: [.indigo, .blue, .mint, .indigo],
                            center: .center
                        ),
                        lineWidth: max(1.8, size * 0.055)
                    )
                    .frame(width: size, height: size)
            }

            Circle()
                .fill(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(
                    width: showStatusRing && account != nil ? size - max(5, size * 0.14) : size,
                    height: showStatusRing && account != nil ? size - max(5, size * 0.14) : size
                )
                .overlay {
                    if let account {
                        Text(account.initials)
                            .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: size * 0.44, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
        }
        .accessibilityHidden(true)
    }
}
