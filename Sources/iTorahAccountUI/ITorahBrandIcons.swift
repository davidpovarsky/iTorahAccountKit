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
            case "icloud", "icloud_mail": icloudMailIcon
            case "icloud_calendar": icloudCalendarIcon
            case "icloud_contacts": icloudContactsIcon
            case "icloud_reminders": icloudRemindersIcon
            case "google_gmail": gmailIcon
            case "google_calendar": googleCalendarIcon
            case "google_drive": googleDriveIcon
            case "google_docs": googleDocsIcon
            case "google_sheets": googleSheetsIcon
            case "google_slides": googleSlidesIcon
            case "google_contacts": googleContactsIcon
            case "google_tasks": googleTasksIcon
            case "google_forms": googleFormsIcon
            case "google_meet": googleMeetIcon
            case "google_youtube": youtubeIcon
            case "google_photos": googlePhotosIcon
            case "github": githubIcon
            case "cloudflare": cloudflareIcon
            case "vercel": vercelIcon
            case "gitlab": gitlabIcon
            case "linear": linearIcon
            case "figma": figmaIcon
            case "asana": asanaIcon
            case "todoist": todoistIcon
            case "microsoft": microsoftIcon
            case "notion": notionIcon
            case "dropbox": dropboxIcon
            case "telegram": telegramIcon
            case "slack": slackIcon
            case "discord": discordIcon
            case "spotify": spotifyIcon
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
        case "google", "google_gmail", "google_calendar", "google_drive",
             "google_docs", "google_sheets", "google_slides", "google_contacts",
             "google_tasks", "google_forms", "google_meet", "google_photos",
             "icloud_calendar", "icloud_reminders",
             "asana", "microsoft", "notion", "cloudflare", "gitlab", "figma", "dropbox", "slack":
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


    // MARK: - Apple iCloud Suite

    private var icloudMailIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.14, green: 0.62, blue: 1.00), Color(red: 0.04, green: 0.42, blue: 0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: providerID == "icloud" ? "icloud.fill" : "envelope.fill")
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var icloudCalendarIcon: some View {
        let day = Calendar.current.component(.day, from: Date())
        return ZStack {
            Color.white
            VStack(spacing: 0) {
                Color(red: 0.96, green: 0.24, blue: 0.22)
                    .frame(height: size * 0.28)
                ZStack {
                    Color.white
                    Text("\(day)")
                        .font(.system(size: size * 0.44, weight: .light, design: .default))
                        .foregroundStyle(Color(white: 0.12))
                }
            }
        }
    }

    private var icloudContactsIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.56, green: 0.57, blue: 0.60), Color(red: 0.42, green: 0.43, blue: 0.47)],
                startPoint: .top,
                endPoint: .bottom
            )
            HStack(spacing: 0) {
                ZStack {
                    Color.clear
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: size * 0.52))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 0) {
                    Color(red: 0.22, green: 0.58, blue: 0.98)
                    Color(red: 0.98, green: 0.56, blue: 0.18)
                    Color(red: 0.24, green: 0.78, blue: 0.42)
                    Color(red: 0.96, green: 0.28, blue: 0.34)
                }
                .frame(width: size * 0.14)
            }
        }
    }

    private var icloudRemindersIcon: some View {
        ZStack {
            Color.white
            VStack(spacing: size * 0.11) {
                ForEach(
                    [(Color(red: 0.08, green: 0.50, blue: 1.0), 0),
                     (Color(red: 0.98, green: 0.26, blue: 0.22), 1),
                     (Color(red: 1.0, green: 0.60, blue: 0.05), 2)],
                    id: \.1
                ) { dotColor, _ in
                    HStack(spacing: size * 0.09) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: size * 0.14, height: size * 0.14)
                        Capsule()
                            .fill(Color(white: 0.78))
                            .frame(width: size * 0.44, height: size * 0.07)
                    }
                }
            }
        }
    }

    // MARK: - Google Workspace & Services Suite

    private func googleDocBase(color: Color, foldColor: Color, @ViewBuilder inner: () -> some View) -> some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                let x0 = w * 0.22
                let x1 = w * 0.78
                let y0 = h * 0.14
                let y1 = h * 0.86
                let fold = w * 0.18
                var page = Path()
                page.move(to: CGPoint(x: x0, y: y0))
                page.addLine(to: CGPoint(x: x1 - fold, y: y0))
                page.addLine(to: CGPoint(x: x1, y: y0 + fold))
                page.addLine(to: CGPoint(x: x1, y: y1))
                page.addLine(to: CGPoint(x: x0, y: y1))
                page.closeSubpath()
                ctx.fill(page, with: .color(color))

                var corner = Path()
                corner.move(to: CGPoint(x: x1 - fold, y: y0))
                corner.addLine(to: CGPoint(x: x1, y: y0 + fold))
                corner.addLine(to: CGPoint(x: x1 - fold, y: y0 + fold))
                corner.closeSubpath()
                ctx.fill(corner, with: .color(foldColor))
            }
            inner()
                .offset(y: size * 0.08)
        }
    }

    private var googleDocsIcon: some View {
        googleDocBase(
            color: Color(red: 0.26, green: 0.52, blue: 0.96),
            foldColor: Color(red: 0.14, green: 0.35, blue: 0.78)
        ) {
            VStack(alignment: .leading, spacing: size * 0.065) {
                Capsule().fill(.white).frame(width: size * 0.34, height: size * 0.055)
                Capsule().fill(.white).frame(width: size * 0.34, height: size * 0.055)
                Capsule().fill(.white).frame(width: size * 0.22, height: size * 0.055)
            }
        }
    }

    private var googleSheetsIcon: some View {
        googleDocBase(
            color: Color(red: 0.06, green: 0.62, blue: 0.35),
            foldColor: Color(red: 0.04, green: 0.44, blue: 0.24)
        ) {
            VStack(spacing: size * 0.03) {
                HStack(spacing: size * 0.03) {
                    Rectangle().fill(.white).frame(width: size * 0.14, height: size * 0.08)
                    Rectangle().fill(.white).frame(width: size * 0.18, height: size * 0.08)
                }
                HStack(spacing: size * 0.03) {
                    Rectangle().fill(.white).frame(width: size * 0.14, height: size * 0.08)
                    Rectangle().fill(.white).frame(width: size * 0.18, height: size * 0.08)
                }
                HStack(spacing: size * 0.03) {
                    Rectangle().fill(.white).frame(width: size * 0.14, height: size * 0.08)
                    Rectangle().fill(.white).frame(width: size * 0.18, height: size * 0.08)
                }
            }
        }
    }

    private var googleSlidesIcon: some View {
        googleDocBase(
            color: Color(red: 0.96, green: 0.71, blue: 0.00),
            foldColor: Color(red: 0.78, green: 0.52, blue: 0.00)
        ) {
            RoundedRectangle(cornerRadius: size * 0.04)
                .stroke(.white, lineWidth: size * 0.065)
                .frame(width: size * 0.34, height: size * 0.22)
        }
    }

    private var googleFormsIcon: some View {
        googleDocBase(
            color: Color(red: 0.45, green: 0.28, blue: 0.73),
            foldColor: Color(red: 0.32, green: 0.18, blue: 0.56)
        ) {
            VStack(spacing: size * 0.06) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: size * 0.05) {
                        Circle().fill(.white).frame(width: size * 0.065, height: size * 0.065)
                        Capsule().fill(.white).frame(width: size * 0.22, height: size * 0.05)
                    }
                }
            }
        }
    }

    private var googleContactsIcon: some View {
        ZStack {
            Color.white
            Circle()
                .fill(Color(red: 0.10, green: 0.45, blue: 0.91))
                .padding(size * 0.12)
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var googleTasksIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let c = CGPoint(x: s.width / 2, y: s.height / 2)
                let r = s.width * 0.31
                let lw = s.width * 0.115
                var ring = Path()
                ring.addArc(center: c, radius: r, startAngle: .degrees(35), endAngle: .degrees(315), clockwise: false)
                ctx.stroke(ring, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: lw, lineCap: .round))

                var check = Path()
                check.move(to: CGPoint(x: s.width * 0.34, y: s.height * 0.50))
                check.addLine(to: CGPoint(x: s.width * 0.47, y: s.height * 0.63))
                check.addLine(to: CGPoint(x: s.width * 0.78, y: s.height * 0.31))
                ctx.stroke(check, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))

                var tip = Path()
                tip.move(to: CGPoint(x: s.width * 0.65, y: s.height * 0.44))
                tip.addLine(to: CGPoint(x: s.width * 0.78, y: s.height * 0.31))
                ctx.stroke(tip, with: .color(Color(red: 0.98, green: 0.74, blue: 0.02)), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
        }
    }

    private var googleMeetIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                // Main green camera body
                let body = Path(roundedRect: CGRect(x: w * 0.16, y: h * 0.28, width: w * 0.46, height: h * 0.44), cornerRadius: w * 0.09)
                ctx.fill(body, with: .color(Color(red: 0.00, green: 0.67, blue: 0.28)))
                // Top-left blue corner
                let tl = Path(roundedRect: CGRect(x: w * 0.16, y: h * 0.28, width: w * 0.18, height: h * 0.18), cornerRadius: w * 0.04)
                ctx.fill(tl, with: .color(Color(red: 0.00, green: 0.40, blue: 0.85)))
                // Top-right yellow corner
                let tr = Path(roundedRect: CGRect(x: w * 0.44, y: h * 0.28, width: w * 0.18, height: h * 0.18), cornerRadius: w * 0.04)
                ctx.fill(tr, with: .color(Color(red: 1.00, green: 0.73, blue: 0.00)))
                // Bottom-left red accent
                let bl = Path(roundedRect: CGRect(x: w * 0.16, y: h * 0.56, width: w * 0.18, height: h * 0.16), cornerRadius: w * 0.04)
                ctx.fill(bl, with: .color(Color(red: 0.92, green: 0.26, blue: 0.21)))
                // Right green lens triangle
                var lens = Path()
                lens.move(to: CGPoint(x: w * 0.62, y: h * 0.42))
                lens.addLine(to: CGPoint(x: w * 0.84, y: h * 0.26))
                lens.addLine(to: CGPoint(x: w * 0.84, y: h * 0.74))
                lens.addLine(to: CGPoint(x: w * 0.62, y: h * 0.58))
                lens.closeSubpath()
                ctx.fill(lens, with: .color(Color(red: 0.00, green: 0.51, blue: 0.18)))
            }
        }
    }

    private var youtubeIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 1.00, green: 0.06, blue: 0.06), Color(red: 0.86, green: 0.00, blue: 0.00)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
                .offset(x: size * 0.03)
        }
    }

    private var googlePhotosIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let cx = s.width / 2
                let cy = s.height / 2
                let r = s.width * 0.18
                func petal(center: CGPoint, start: Double, end: Double, color: Color) {
                    var p = Path()
                    p.move(to: center)
                    p.addArc(center: center, radius: r, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
                    p.closeSubpath()
                    ctx.fill(p, with: .color(color))
                }
                // Top-left Yellow, Top-right Red, Bottom-right Blue, Bottom-left Green
                petal(center: CGPoint(x: cx - r, y: cy), start: 180, end: 360, color: Color(red: 0.98, green: 0.74, blue: 0.02))
                petal(center: CGPoint(x: cx, y: cy - r), start: 270, end: 90, color: Color(red: 0.92, green: 0.26, blue: 0.21))
                petal(center: CGPoint(x: cx + r, y: cy), start: 0, end: 180, color: Color(red: 0.26, green: 0.52, blue: 0.96))
                petal(center: CGPoint(x: cx, y: cy + r), start: 90, end: 270, color: Color(red: 0.20, green: 0.66, blue: 0.33))
            }
        }
    }

    // MARK: - Developer, Productivity & Communication Brands

    private var cloudflareIcon: some View {
        ZStack {
            Color.white
            Image(systemName: "cloud.fill")
                .font(.system(size: size * 0.54, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.97, green: 0.50, blue: 0.12), Color(red: 0.98, green: 0.68, blue: 0.25)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        }
    }

    private var vercelIcon: some View {
        ZStack {
            Color.black
            Canvas { ctx, s in
                var tri = Path()
                tri.move(to: CGPoint(x: s.width * 0.50, y: s.height * 0.24))
                tri.addLine(to: CGPoint(x: s.width * 0.78, y: s.height * 0.74))
                tri.addLine(to: CGPoint(x: s.width * 0.22, y: s.height * 0.74))
                tri.closeSubpath()
                ctx.fill(tri, with: .color(.white))
            }
        }
    }

    private var gitlabIcon: some View {
        ZStack {
            Color.white
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                var center = Path()
                center.move(to: CGPoint(x: w * 0.50, y: h * 0.78))
                center.addLine(to: CGPoint(x: w * 0.34, y: h * 0.44))
                center.addLine(to: CGPoint(x: w * 0.66, y: h * 0.44))
                center.closeSubpath()
                ctx.fill(center, with: .color(Color(red: 0.89, green: 0.26, blue: 0.16)))

                var lWing = Path()
                lWing.move(to: CGPoint(x: w * 0.50, y: h * 0.78))
                lWing.addLine(to: CGPoint(x: w * 0.18, y: h * 0.46))
                lWing.addLine(to: CGPoint(x: w * 0.28, y: h * 0.22))
                lWing.addLine(to: CGPoint(x: w * 0.36, y: h * 0.44))
                lWing.closeSubpath()
                ctx.fill(lWing, with: .color(Color(red: 0.99, green: 0.43, blue: 0.15)))

                var rWing = Path()
                rWing.move(to: CGPoint(x: w * 0.50, y: h * 0.78))
                rWing.addLine(to: CGPoint(x: w * 0.82, y: h * 0.46))
                rWing.addLine(to: CGPoint(x: w * 0.72, y: h * 0.22))
                rWing.addLine(to: CGPoint(x: w * 0.64, y: h * 0.44))
                rWing.closeSubpath()
                ctx.fill(rWing, with: .color(Color(red: 0.99, green: 0.66, blue: 0.15)))
            }
        }
    }

    private var linearIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.37, green: 0.42, blue: 0.82), Color(red: 0.24, green: 0.27, blue: 0.64)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .stroke(.white.opacity(0.92), lineWidth: size * 0.08)
                .padding(size * 0.20)
            Rectangle()
                .fill(.white.opacity(0.92))
                .frame(width: size * 0.42, height: size * 0.07)
                .rotationEffect(.degrees(-45))
                .offset(x: -size * 0.06, y: size * 0.06)
        }
    }

    private var figmaIcon: some View {
        let u = size * 0.22
        return ZStack {
            Color.white
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: u / 2).fill(Color(red: 0.95, green: 0.31, blue: 0.12)).frame(width: u, height: u)
                    RoundedRectangle(cornerRadius: u / 2).fill(Color(red: 1.00, green: 0.45, blue: 0.38)).frame(width: u, height: u)
                }
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: u / 2).fill(Color(red: 0.64, green: 0.35, blue: 1.00)).frame(width: u, height: u)
                    Circle().fill(Color(red: 0.10, green: 0.74, blue: 1.00)).frame(width: u, height: u)
                }
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: u / 2).fill(Color(red: 0.04, green: 0.81, blue: 0.51)).frame(width: u, height: u)
                    Color.clear.frame(width: u, height: u)
                }
            }
        }
    }

    private var todoistIcon: some View {
        ZStack {
            Color(red: 0.89, green: 0.26, blue: 0.20)
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                let lw = w * 0.085
                for offset in [0.0, 0.17, 0.34] {
                    var p = Path()
                    p.move(to: CGPoint(x: w * 0.18, y: h * (0.28 + offset)))
                    p.addLine(to: CGPoint(x: w * 0.44, y: h * (0.41 + offset)))
                    p.addLine(to: CGPoint(x: w * 0.80, y: h * (0.22 + offset)))
                    ctx.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private var dropboxIcon: some View {
        ZStack {
            Color.white
            Image(systemName: "shippingbox.fill")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(Color(red: 0.00, green: 0.38, blue: 1.00))
        }
    }

    private var telegramIcon: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.22, green: 0.69, blue: 0.94), Color(red: 0.11, green: 0.57, blue: 0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "paperplane.fill")
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(.white)
                .offset(x: -size * 0.02, y: size * 0.02)
        }
    }

    private var slackIcon: some View {
        let barW = size * 0.14
        let barL = size * 0.28
        return ZStack {
            Color.white
            Capsule().fill(Color(red: 0.21, green: 0.77, blue: 0.94)).frame(width: barL, height: barW).offset(x: -size * 0.14, y: -size * 0.10)
            Capsule().fill(Color(red: 0.18, green: 0.71, blue: 0.49)).frame(width: barW, height: barL).offset(x: size * 0.10, y: -size * 0.14)
            Capsule().fill(Color(red: 0.93, green: 0.70, blue: 0.18)).frame(width: barL, height: barW).offset(x: size * 0.14, y: size * 0.10)
            Capsule().fill(Color(red: 0.88, green: 0.12, blue: 0.35)).frame(width: barW, height: barL).offset(x: -size * 0.10, y: size * 0.14)
        }
    }

    private var discordIcon: some View {
        ZStack {
            Color(red: 0.35, green: 0.40, blue: 0.95)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private var spotifyIcon: some View {
        ZStack {
            Color(red: 0.11, green: 0.73, blue: 0.33)
            Canvas { ctx, s in
                let w = s.width
                let h = s.height
                for (y, span, lw) in [(0.36, 0.30, 0.09), (0.52, 0.25, 0.08), (0.67, 0.19, 0.07)] {
                    var arc = Path()
                    arc.move(to: CGPoint(x: w * (0.50 - span), y: h * y))
                    arc.addQuadCurve(to: CGPoint(x: w * (0.50 + span), y: h * (y + 0.03)), control: CGPoint(x: w * 0.52, y: h * (y - 0.09)))
                    ctx.stroke(arc, with: .color(.black), style: StrokeStyle(lineWidth: w * lw, lineCap: .round))
                }
            }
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
            case "maayanot": appIcon("book.fill")
            case "asufot", "vreader": appIcon("books.vertical.fill")
            case "ktavim", "pinkha": appIcon("doc.text.fill")
            case "tachlit", "lorvex": appIcon("checkmark.circle.fill")
            case "machberet", "notebook": appIcon("pencil.and.scribble")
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

    private var genericIcon: some View { appIcon("sparkles") }

    private func appIcon(_ symbol: String) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.45, green: 0.36, blue: 0.96), Color(red: 0.30, green: 0.24, blue: 0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: symbol)
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}


/// Authentic Apple Shortcuts app squircle icon: deep navy backdrop with the iconic
/// overlapping coral-pink and cyan-blue rotated rounded diamond layers.
public struct ITorahShortcutsAppIcon: View {
    public var size: CGFloat

    public init(size: CGFloat = 34) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.14, blue: 0.34),
                    Color(red: 0.07, green: 0.09, blue: 0.23),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Bottom cyan-blue rounded diamond
            RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.22, green: 0.84, blue: 1.00),
                            Color(red: 0.17, green: 0.44, blue: 0.96),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.44, height: size * 0.44)
                .rotationEffect(.degrees(45))
                .scaleEffect(x: 1.18, y: 0.78)
                .offset(y: size * 0.10)

            // Top coral-magenta rounded diamond
            RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.00, green: 0.32, blue: 0.56),
                            Color(red: 1.00, green: 0.46, blue: 0.36),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .opacity(0.92)
                .frame(width: size * 0.44, height: size * 0.44)
                .rotationEffect(.degrees(45))
                .scaleEffect(x: 1.18, y: 0.78)
                .offset(y: -size * 0.10)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
        )
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
