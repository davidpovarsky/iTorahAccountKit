import SwiftUI

/// Damped horizontal spring shake identical to Apple iOS/macOS authentication failure feedback.
struct ITorahShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var amplitude: CGFloat = 10

    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amplitude * sin(shakes * .pi * 2)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

/// Vector checkmark shape drawn smoothly with `.trim(from: 0, to: progress)` like Apple Pay / Face ID.
struct ITorahCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.43, y: rect.minY + rect.height * 0.72))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.minY + rect.height * 0.30))
        return path
    }
}

/// Full-screen translucent Apple Pay / Face ID-style confirmation animation.
struct ITorahAuthSuccessOverlay: View {
    let title: LocalizedStringKey
    let subtitle: String

    @State private var ringScale: CGFloat = 0.65
    @State private var ringOpacity: Double = 0
    @State private var circleTrim: CGFloat = 0
    @State private var checkTrim: CGFloat = 0
    @State private var haloScale: CGFloat = 0.8
    @State private var haloOpacity: Double = 0.55

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color.green.opacity(0.32), lineWidth: 3)
                        .frame(width: 96, height: 96)
                        .scaleEffect(haloScale)
                        .opacity(haloOpacity)

                    Circle()
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 88, height: 88)

                    Circle()
                        .trim(from: 0, to: circleTrim)
                        .stroke(
                            AngularGradient(
                                colors: [.green, .mint, .green],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 88, height: 88)

                    ITorahCheckmarkShape()
                        .trim(from: 0, to: checkTrim)
                        .stroke(
                            Color.green,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: 50, height: 50)
                }
                .environment(\.layoutDirection, .leftToRight)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)

                VStack(spacing: 6) {
                    Text(title, bundle: .module)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .opacity(ringOpacity)
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.14), radius: 28, y: 12)
            )
            .padding(.horizontal, 32)
        }
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                ringScale = 1.0
                ringOpacity = 1.0
            }
            withAnimation(.easeOut(duration: 0.42)) {
                circleTrim = 1.0
            }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74).delay(0.18)) {
                checkTrim = 1.0
            }
            withAnimation(.easeOut(duration: 0.75).delay(0.15)) {
                haloScale = 1.45
                haloOpacity = 0
            }
        }
    }
}


/// Crisp inline animated green checkmark badge for connected service / account rows
/// (spring scale + stroke-trim draw-in + halo pulse, always LTR so never mirrored in Hebrew RTL).
public struct ITorahInlineCheckmarkBadge: View {
    public var animateOnAppear: Bool
    public var size: CGFloat

    @State private var circleScale: CGFloat = 1.0
    @State private var checkTrim: CGFloat = 1.0
    @State private var haloScale: CGFloat = 1.0
    @State private var haloOpacity: Double = 0.0

    public init(animateOnAppear: Bool = false, size: CGFloat = 20) {
        self.animateOnAppear = animateOnAppear
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(Color.green.opacity(0.45), lineWidth: 1.8)
                .frame(width: size, height: size)
                .scaleEffect(haloScale)
                .opacity(haloOpacity)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.22, green: 0.84, blue: 0.44),
                            Color(red: 0.14, green: 0.72, blue: 0.34),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: size, height: size)
                .scaleEffect(circleScale)

            ITorahCheckmarkShape()
                .trim(from: 0, to: checkTrim)
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: max(2.0, size * 0.11), lineCap: .round, lineJoin: .round)
                )
                .frame(width: size * 0.78, height: size * 0.78)
                .scaleEffect(circleScale)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            guard animateOnAppear else { return }
            circleScale = 0.45
            checkTrim = 0
            haloScale = 0.85
            haloOpacity = 0.7
            withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) {
                circleScale = 1.0
            }
            withAnimation(.easeOut(duration: 0.32).delay(0.08)) {
                checkTrim = 1.0
            }
            withAnimation(.easeOut(duration: 0.62).delay(0.06)) {
                haloScale = 1.65
                haloOpacity = 0
            }
        }
        .accessibilityHidden(true)
    }
}
