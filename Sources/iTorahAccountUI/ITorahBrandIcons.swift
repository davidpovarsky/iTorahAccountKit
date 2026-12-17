import SwiftUI

/// Authentic, recognizable brand squircle icons for external OAuth providers
/// (Apple, Google, Gmail, Google Calendar, Google Drive, GitHub, Asana, Microsoft 365, Notion).
public struct ITorahExternalBrandIcon: View {
    public let providerID: String
    public var size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public init(_ providerID: String, size: CGFloat = 34) {
        self.providerID = providerID
        self.size = size
    }

    private var cornerRadius: CGFloat { size * 0.24 }

    public var body: some View {
        Group {
            switch providerID {
            case "apple": appleIcon
            case "google": googleIcon
            case "google_gmail": gmailIcon
            case "google_calendar": googleCalendarIcon
            case "google_drive": googleDriveIcon
            case "github": githubIcon
            case "asana": asanaIcon
            case "microsoft": microsoftIcon
            case "notion": notionIcon
            default: fallbackIcon
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.primary.opacity(needsBorder ? 0.14 : 0.06), lineWidth: 0.5)
        )
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var needsBorder: Bool {
        switch providerID {
        case "google", "google_gmail", "google_calendar", "google_drive", "asana", "microsoft", "notion":
            return true
        default:
            return false
        }
    }

    // Apple monochrome badge
    private var appleIcon: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(white: 0.96), Color(white: 0.86)]
                    : [Color(white: 0.18), Color(white: 0.06)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "apple.logo")
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                .offset(y: -size * 0.02)
        }
    }

    // 4-color Google "G" on crisp white squircle
    private var googleIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, canvasSize in
                let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let r = canvasSize.width * 0.29
                let lw = canvasSize.width * 0.125
                let style = StrokeStyle(lineWidth: lw, lineCap: .butt)

                func arc(_ start: Double, _ end: Double, _ color: Color) {
                    var p = Path()
                    p.addArc(center: c, radius: r, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
                    ctx.stroke(p, with: .color(color), style: style)
                }

                // Red (top-left to top-right), Yellow (left), Green (bottom), Blue (right + bar)
                arc(215, 320, Color(red: 0.92, green: 0.26, blue: 0.21))
                arc(145, 220, Color(red: 0.98, green: 0.74, blue: 0.02))
                arc(40, 150, Color(red: 0.20, green: 0.66, blue: 0.33))
                arc(-8, 45, Color(red: 0.26, green: 0.52, blue: 0.96))

                var bar = Path()
                bar.move(to: CGPoint(x: c.x - lw * 0.05, y: c.y))
                bar.addLine(to: CGPoint(x: c.x + r + lw * 0.45, y: c.y))
                ctx.stroke(bar, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: lw * 0.92, lineCap: .butt))
            }
        }
    }

    // 4-color Gmail "M" envelope on crisp white squircle
    private var gmailIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                let lx = w * 0.20
                let rx = w * 0.80
                let ty = h * 0.30
                let by = h * 0.73
                let mx = w * 0.50
                let my = h * 0.56
                let lw = w * 0.125

                // Left Blue pillar
                var left = Path()
                left.move(to: CGPoint(x: lx, y: by))
                left.addLine(to: CGPoint(x: lx, y: ty))
                ctx.stroke(left, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                // Right Green pillar
                var right = Path()
                right.move(to: CGPoint(x: rx, y: by))
                right.addLine(to: CGPoint(x: rx, y: ty))
                ctx.stroke(right, with: .color(Color(red: 0.20, green: 0.66, blue: 0.33)), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                // Left Red diagonal
                var diagL = Path()
                diagL.move(to: CGPoint(x: lx, y: ty))
                diagL.addLine(to: CGPoint(x: mx, y: my))
                ctx.stroke(diagL, with: .color(Color(red: 0.92, green: 0.26, blue: 0.21)), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                // Right Yellow-Red diagonal
                var diagR = Path()
                diagR.move(to: CGPoint(x: rx, y: ty))
                diagR.addLine(to: CGPoint(x: mx, y: my))
                ctx.stroke(diagR, with: .color(Color(red: 0.98, green: 0.74, blue: 0.02)), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                // Center Red V accent
                var cap = Path()
                cap.move(to: CGPoint(x: lx + lw * 0.35, y: ty + lw * 0.3))
                cap.addLine(to: CGPoint(x: mx, y: my))
                cap.addLine(to: CGPoint(x: rx - lw * 0.35, y: ty + lw * 0.3))
                ctx.stroke(cap, with: .color(Color(red: 0.92, green: 0.26, blue: 0.21)), style: StrokeStyle(lineWidth: lw * 0.75, lineCap: .round, lineJoin: .round))
            }
        }
    }

    // 4-color Google Calendar icon with live day-of-month
    private var googleCalendarIcon: some View {
        let day = Calendar.current.component(.day, from: Date())
        let bw = size * 0.14
        return ZStack {
            Color.white
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Color(red: 0.26, green: 0.52, blue: 0.96)
                    Color(red: 0.16, green: 0.36, blue: 0.76).frame(width: bw)
                }
                .frame(height: bw)
                HStack(spacing: 0) {
                    Color(red: 0.26, green: 0.52, blue: 0.96).frame(width: bw)
                    ZStack {
                        Color.white
                        Text("\(day)")
                            .font(.system(size: size * 0.40, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.20, green: 0.45, blue: 0.90))
                    }
                    Color(red: 0.98, green: 0.74, blue: 0.02).frame(width: bw)
                }
                HStack(spacing: 0) {
                    Color(red: 0.20, green: 0.66, blue: 0.33)
                    Color(red: 0.92, green: 0.26, blue: 0.21).frame(width: bw)
                }
                .frame(height: bw)
            }
            .padding(size * 0.14)
        }
    }

    // 3-color Google Drive triangle on crisp white squircle
    private var googleDriveIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                let lw = w * 0.155
                let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)

                // Green left leg
                var green = Path()
                green.move(to: CGPoint(x: w * 0.48, y: h * 0.24))
                green.addLine(to: CGPoint(x: w * 0.23, y: h * 0.69))
                ctx.stroke(green, with: .color(Color(red: 0.06, green: 0.62, blue: 0.35)), style: style)

                // Yellow right leg
                var yellow = Path()
                yellow.move(to: CGPoint(x: w * 0.52, y: h * 0.24))
                yellow.addLine(to: CGPoint(x: w * 0.77, y: h * 0.69))
                ctx.stroke(yellow, with: .color(Color(red: 0.98, green: 0.74, blue: 0.02)), style: style)

                // Blue bottom leg
                var blue = Path()
                blue.move(to: CGPoint(x: w * 0.28, y: h * 0.74))
                blue.addLine(to: CGPoint(x: w * 0.72, y: h * 0.74))
                ctx.stroke(blue, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: style)
            }
        }
    }

    // GitHub Octocat-inspired mark on GitHub charcoal squircle
    private var githubIcon: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(white: 0.22), Color(white: 0.12)]
                    : [Color(red: 0.16, green: 0.18, blue: 0.21), Color(red: 0.09, green: 0.10, blue: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                let white = GraphicsContext.Shading.color(.white)
                // Head
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.24, y: h * 0.27, width: w * 0.52, height: h * 0.42)), with: white)
                // Left ear
                var lEar = Path()
                lEar.move(to: CGPoint(x: w * 0.28, y: h * 0.42))
                lEar.addLine(to: CGPoint(x: w * 0.25, y: h * 0.20))
                lEar.addLine(to: CGPoint(x: w * 0.43, y: h * 0.30))
                lEar.closeSubpath()
                ctx.fill(lEar, with: white)
                // Right ear
                var rEar = Path()
                rEar.move(to: CGPoint(x: w * 0.72, y: h * 0.42))
                rEar.addLine(to: CGPoint(x: w * 0.75, y: h * 0.20))
                rEar.addLine(to: CGPoint(x: w * 0.57, y: h * 0.30))
                rEar.closeSubpath()
                ctx.fill(rEar, with: white)
                // Body base
                ctx.fill(Path(roundedRect: CGRect(x: w * 0.36, y: h * 0.62, width: w * 0.28, height: h * 0.26), cornerRadius: w * 0.10), with: white)
                // Tail curve
                var tail = Path()
                tail.move(to: CGPoint(x: w * 0.38, y: h * 0.76))
                tail.addQuadCurve(to: CGPoint(x: w * 0.20, y: h * 0.68), control: CGPoint(x: w * 0.27, y: h * 0.80))
                ctx.stroke(tail, with: white, style: StrokeStyle(lineWidth: w * 0.075, lineCap: .round))
            }
        }
    }

    // Asana 3 coral-pink circles in iconic triangle
    private var asanaIcon: some View {
        let coral = LinearGradient(
            colors: [Color(red: 0.98, green: 0.46, blue: 0.41), Color(red: 0.94, green: 0.34, blue: 0.42)],
            startPoint: .top,
            endPoint: .bottom
        )
        let d = size * 0.26
        return ZStack {
            Color.white
            Circle().fill(coral).frame(width: d, height: d).offset(y: -size * 0.17)
            Circle().fill(coral).frame(width: d, height: d).offset(x: -size * 0.18, y: size * 0.15)
            Circle().fill(coral).frame(width: d, height: d).offset(x: size * 0.18, y: size * 0.15)
        }
    }

    // Microsoft 4-color window grid
    private var microsoftIcon: some View {
        let q = size * 0.27
        let gap = size * 0.06
        return ZStack {
            Color.white
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    Rectangle().fill(Color(red: 0.95, green: 0.31, blue: 0.13)).frame(width: q, height: q)
                    Rectangle().fill(Color(red: 0.50, green: 0.73, blue: 0.00)).frame(width: q, height: q)
                }
                HStack(spacing: gap) {
                    Rectangle().fill(Color(red: 0.00, green: 0.64, blue: 0.94)).frame(width: q, height: q)
                    Rectangle().fill(Color(red: 1.00, green: 0.73, blue: 0.00)).frame(width: q, height: q)
                }
            }
        }
    }

    // Notion bold serif N in crisp black-bordered square
    private var notionIcon: some View {
        ZStack {
            Color.white
            RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                .stroke(Color(white: 0.12), lineWidth: size * 0.065)
                .padding(size * 0.16)
            Text("N")
                .font(.system(size: size * 0.46, weight: .black, design: .serif))
                .foregroundStyle(Color(white: 0.10))
        }
    }

    private var fallbackIcon: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "link")
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

/// Vivid Apple-style service icons for MCP Hub endpoints (Shortcuts diamonds, Location Conduit, Push Red Bell, Transit Maps).
public struct ITorahMCPServiceIcon: View {
    public let slug: String
    public var size: CGFloat

    public init(_ slug: String, size: CGFloat = 32) {
        self.slug = slug
        self.size = size
    }

    private var cornerRadius: CGFloat { size * 0.24 }

    public var body: some View {
        Group {
            switch slug {
            case "smcp": shortcutsIcon
            case "conduit": conduitIcon
            case "push", "notify": pushIcon
            case "transit", "lykta": transitIcon
            case "lumen": lumenIcon
            case "gsd": gsdIcon
            default: genericIcon
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    // Apple Shortcuts style layered gradient rounded diamonds on deep navy
    private var shortcutsIcon: some View {
        let d = size * 0.44
        return ZStack {
            LinearGradient(
                colors: [Color(red: 0.13, green: 0.14, blue: 0.30), Color(red: 0.08, green: 0.09, blue: 0.21)],
                startPoint: .top,
                endPoint: .bottom
            )
            RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.18, green: 0.78, blue: 0.96), Color(red: 0.24, green: 0.46, blue: 0.96)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: d, height: d)
                .rotationEffect(.degrees(45))
                .offset(y: size * 0.11)
            RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1.00, green: 0.38, blue: 0.56), Color(red: 0.62, green: 0.36, blue: 0.96)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: d, height: d)
                .rotationEffect(.degrees(45))
                .offset(y: -size * 0.10)
        }
    }

    private var conduitIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.58, blue: 1.00), Color(red: 0.00, green: 0.40, blue: 0.94)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "location.fill")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var pushIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 1.00, green: 0.31, blue: 0.26), Color(red: 0.92, green: 0.16, blue: 0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "bell.badge.fill")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var transitIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.20, green: 0.80, blue: 0.42), Color(red: 0.08, green: 0.64, blue: 0.52)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "tram.fill")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var lumenIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 1.00, green: 0.72, blue: 0.12), Color(red: 0.98, green: 0.46, blue: 0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "sun.max.fill")
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var gsdIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.76, blue: 0.82), Color(red: 0.08, green: 0.52, blue: 0.84)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var genericIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.45, green: 0.36, blue: 0.96), Color(red: 0.30, green: 0.24, blue: 0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "sparkles")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}
