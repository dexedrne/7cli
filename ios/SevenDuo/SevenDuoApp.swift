import SwiftUI
import SafariServices

@main struct SevenDuoApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var browser: Login?
    @State private var session: Session = {
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("-demo") {
            let preview = Session(restore: false)
            preview.preview()
            return preview
        }
        #endif
        return Session()
    }()

    var body: some Scene {
        WindowGroup {
            Group {
                if session.handle != nil {
                    ChatView(session: session)
                } else {
                    LoginScreen(session: session, browser: $browser)
                }
            }
            .font(.system(.body, design: .monospaced))
            .foregroundStyle(Ink.white)
            .tint(Ink.green)
            .background(Ink.bg.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .onChange(of: session.login?.id) { browser = session.login }
            .sheet(item: $browser) { ticket in
                VStack(spacing: 8) {
                    HStack {
                        Text(ticket.code).font(.system(.headline, design: .monospaced))
                        Spacer()
                        Button("Cancel") { session.login = nil }
                    }.padding(.horizontal).padding(.top, 12)
                    Browser(url: ticket.browserURL)
                }
            }
            .task(id: session.login?.id) {
                if let ticket = session.login { await session.poll(ticket) }
            }
            .task(id: phase == .active ? session.handle : nil) {
                if phase == .active { await session.follow() }
            }
            .task(id: phase == .active && session.sharing) {
                guard phase == .active && session.sharing else { return }
                while !Task.isCancelled {
                    await session.presence(true)
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            .onChange(of: phase == .active && session.sharing) { wasOn, isOn in
                if wasOn && !isOn { Task { await session.presence(false) } }
            }
        }
    }
}

private struct Browser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
