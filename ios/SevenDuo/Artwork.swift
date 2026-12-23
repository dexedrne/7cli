import SwiftUI

enum Ink {
    static let bg = Color(hex: "141620")
    static let bar = Color(hex: "1f2231")
    static let rule = Color(hex: "363c51")
    static let white = Color(hex: "eff1f7")
    static let dim = Color(hex: "9da6bf")
    static let green = Color(hex: "64df83")
    static let pink = Color(hex: "ffa6b7")
    static let cyan = Color(hex: "65dbd6")
    static let palette = [cyan, pink, Color(hex: "ffc960"), Color(hex: "a7baff"), Color(hex: "d999ff")]

    static func name(_ handle: String) -> Color {
        palette[handle.utf8.reduce(0) { ($0 * 31 + Int($1)) % palette.count }]
    }
}

extension Color {
    init(hex: String) {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let n = s.count == 6 ? UInt32(s, radix: 16) ?? 0x9da6bf : 0x9da6bf
        self.init(red: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}

struct PixelTitle: View {
    var body: some View {
        Canvas { context, size in
            let rows = [
                "11111  01111  11000  11111",
                "00011  11000  11000  00100",
                "00110  11000  11000  00100",
                "01100  11000  11000  00100",
                "01100  01111  11111  11111"
            ]
            let u = size.width / 26
            for (y, row) in rows.enumerated() {
                for (x, bit) in row.enumerated() where bit == "1" {
                    let r = CGRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: u + 0.2, height: u + 0.2)
                    context.fill(Path(r), with: .color(x < 5 ? Ink.green : Ink.white))
                }
            }
        }
        .aspectRatio(26 / 5.0, contentMode: .fit)
        .accessibilityLabel("7CLI")
    }
}

struct TitleBar: View {
    var label: String
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3) { i in
                Circle().fill(i == 0 ? Ink.green : Ink.rule).frame(width: 9, height: 9)
            }
            Spacer()
            Text(label).font(.system(.caption, design: .monospaced)).lineLimit(1)
            Spacer()
            Text("✿").foregroundStyle(Ink.pink).font(.title3).frame(width: 39, alignment: .trailing)
        }.foregroundStyle(Ink.dim).padding(.horizontal, 15).frame(minHeight: 38).background(Ink.bar)
    }
}

struct Credits: View {
    var body: some View {
        VStack(spacing: 6) {
            Link(destination: URL(string: "https://github.com/sneedragon/7cli")!) {
                Text("Original 7CLI by Sneed (~777) ↗").foregroundStyle(Ink.cyan)
            }
            Text("Unofficial mobile port · MIT").foregroundStyle(Ink.dim)
        }.multilineTextAlignment(.center).font(.system(.footnote, design: .monospaced))
    }
}

extension GeometryProxy {
    func panels(preference: Mode) -> Panels {
        #if DEBUG && targetEnvironment(simulator)
        for mode in Mode.allCases where CommandLine.arguments.contains("-" + mode.rawValue.lowercased()) {
            return Panels(size, division: nil, preference: mode)
        }
        #endif
        return Panels(size, division: activeFold, preference: preference)
    }

    var statusEdge: StatusEdge? {
        if #available(iOS 27.1, *), activeFold == nil {
            return StatusEdge.edge(in: size, regions: reservedRegions(kind: .occlusion).map(\.frame))
        }
        return nil
    }

    var activeFold: CGRect? {
        if #available(iOS 27.1, *) { return reservedRegions(kind: .division).first?.frame }
        return nil
    }
}

struct LoginScreen: View {
    let session: Session
    @Binding var browser: Login?
    let edge: StatusEdge?

    var body: some View {
        GeometryReader { proxy in
            let panes = Panels(proxy.size, division: proxy.activeFold, preference: .terminal)
            if panes.second.isEmpty {
                centered {
                    VStack(spacing: 26) {
                        banner
                            .padding(edge?.leading == true ? .leading : .trailing, edge?.width ?? 0)
                        actions
                    }
                }.frame(width: panes.first.width, height: panes.first.height)
                    .offset(x: panes.first.minX, y: panes.first.minY)
            } else {
                ZStack(alignment: .topLeading) {
                    centered { banner }.frame(width: panes.first.width, height: panes.first.height)
                    centered { actions }.frame(width: panes.second.width, height: panes.second.height)
                        .offset(x: panes.second.minX, y: panes.second.minY)
                }
            }
        }
    }

    private func centered<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content().frame(maxWidth: .infinity).padding(22)
        }.defaultScrollAnchor(.center, for: .alignment)
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 0) {
            TitleBar(label: "7cli — remilia.net")
            VStack(alignment: .leading, spacing: 20) {
                Text("~guest> ").foregroundStyle(Ink.green) + Text("7cli")
                PixelTitle().frame(maxWidth: 276)
                VStack(alignment: .leading, spacing: 7) {
                    Text("[global] ").foregroundStyle(Ink.green) + Text("remilia.net")
                    Text("[auth]   ").foregroundStyle(Ink.cyan) + Text("777.network")
                    Text("[tag]    ").foregroundStyle(Ink.pink) + Text("off · /presence on")
                }.font(.system(.subheadline, design: .monospaced))
                Text("~guest> ▉").foregroundStyle(Ink.green)
            }.padding(23)
        }.overlay(Rectangle().strokeBorder(Ink.rule))
    }

    private var actions: some View {
        VStack(spacing: 14) {
            if let ticket = session.login {
                Button("Continue sign-in · \(ticket.code)") { browser = ticket }
                Button("Cancel") { session.login = nil }.frame(minHeight: 44)
            } else {
                Button { Task { await session.start() } } label: {
                    HStack {
                        Text(session.starting ? "Connecting…" : "Sign in with 777")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }.bold().foregroundStyle(Ink.bg).padding(16).background(Ink.green)
                }.disabled(session.starting)
                Button("[ Try offline preview ]") { session.preview() }
                    .frame(minHeight: 44).disabled(session.starting)
            }
            if let error = session.error { Text(error).foregroundStyle(Ink.pink) }
            Credits().padding(.top, 6)
        }
    }
}
