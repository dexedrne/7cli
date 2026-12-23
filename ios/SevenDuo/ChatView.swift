import SwiftUI

struct ChatView: View {
    @Environment(\.ink) private var ink
    @Bindable var session: Session
    let edge: StatusEdge?
    @AppStorage("layout") private var preference = Mode.auto
    @AppStorage("chatStyle") private var style = ChatStyle.standard
    @AppStorage("showTimestamps") private var timestamps = true
    @State private var bottom = true
    @State private var lastSeenID: String?
    @State private var openingSearch = false
    @FocusState private var searching: Bool
    @State private var terminalControlsHeight: CGFloat = 57
    @State private var focusedMessage: String?
    @FocusState private var typing: Bool

    var body: some View {
        GeometryReader { proxy in
            let panes = proxy.panels(preference: preference)
            let terminal = panes.mode == .terminal
            let matches = session.displayedMessages
            let controls = terminal ? panes.first : panes.second
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Group {
                        if openingSearch || searching || !session.query.isEmpty {
                            searchBar(count: matches.count)
                        } else {
                            toolbar(panes.mode, width: panes.first.width)
                        }
                    }
                    .padding(edge?.leading == true ? .leading : .trailing, edge?.width ?? 0)
                    .background(ink.bar)
                    history(matches, wide: panes.first.width >= 545, status: terminal ? edge : nil)
                    if terminal { Color.clear.frame(height: terminalControlsHeight) }
                }
                .frame(width: panes.first.width, height: panes.first.height)
                .clipped()
                .offset(x: panes.first.minX, y: panes.first.minY)

                // Keep the same TextField and focus as the keyboard covers a fold.
                VStack(spacing: 0) {
                    if panes.mode == .book && controls.height >= 188 {
                        TitleBar(label: "/who")
                        roster
                        if panes.second.height > 430, let target = session.reply ?? matches.last {
                            VStack(alignment: .leading, spacing: 9) {
                                Text(session.reply == nil ? "latest" : "replying to").foregroundStyle(ink.dim)
                                speaker(target.handle) + Text(": ") + Text(verbatim: target.text)
                                HStack(spacing: 0) {
                                    ForEach(Reaction.choices, id: \.self) { emoji in
                                        Button(emoji) { Task { await session.react(emoji, to: target) } }
                                            .font(.title2).frame(maxWidth: .infinity, minHeight: 44)
                                    }
                                }
                            }.lineLimit(2).font(.footnote.monospaced()).padding(12).background(ink.bar)
                        }
                    }
                    if terminal ? controls.width > 535 && controls.height > 430 : controls.height >= 188 {
                        shortcuts
                    }
                    composer
                    if panes.mode == .flex && controls.height > 292 && !typing && !searching {
                        Keypad(session: session).padding(.horizontal, 7).padding(.vertical, 5)
                    }
                }
                .frame(width: controls.width)
                .onGeometryChange(for: CGFloat.self) { terminal ? $0.size.height : 0 } action: { height in
                    if height > 0 { terminalControlsHeight = height }
                }
                .frame(height: controls.height, alignment: terminal ? .bottom : .top)
                .clipped()
                .offset(x: controls.minX, y: controls.minY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .bottom) {
                if panes.mode == .terminal && panes.first.maxY == proxy.size.height {
                    ink.bar.frame(height: proxy.safeAreaInsets.bottom)
                        .offset(y: proxy.safeAreaInsets.bottom)
                }
            }
        }
        .fullScreenCover(item: $session.room) { room in Browser(url: room.id).ignoresSafeArea() }
        .fullScreenCover(item: $session.arcade) { game in
            ArcadeView(game: game, offline: session.demo)
        }
        .sheet(isPresented: $session.showBeetle) { BeetleView(session: session) }
        .sheet(isPresented: $session.showTheme) {
            StylePicker(session: session, style: $style, timestamps: $timestamps)
        }
        .sheet(isPresented: $session.showHelp) { commands }
        .sheet(isPresented: $session.showWho) {
            VStack { TitleBar(label: "/who · recent speakers"); roster }
                .padding(.top).background(ink.bg).presentationDetents([.medium, .large])
        }
        .confirmationDialog("Sign out of 777 on this phone?", isPresented: $session.confirmLogout) {
            Button("Sign out", role: .destructive) { Task { await session.logout() } }
        }
    }

    private func toolbar(_ mode: Mode, width: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text("7CLI").bold()
            if width > 370 { Text("/global").foregroundStyle(ink.dim) }
            Spacer()
            Text(session.demo ? "[preview]" : (session.status == nil ? "[\(mode.rawValue.lowercased())]" : "[retrying]"))
                .foregroundStyle(session.demo || session.status != nil ? ink.alert : ink.accent)
            Button { choose("/play") } label: {
                Image(systemName: "gamecontroller.fill").foregroundStyle(ink.link).frame(width: 44, height: 44)
            }.accessibilityLabel("Play games")
            Button { openingSearch = true } label: {
                Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
            }.accessibilityLabel("Search loaded chat")
            Menu {
                Button("Themes & chat style", systemImage: "paintpalette") { session.showTheme = true }
                Button("Commands", systemImage: "terminal") { session.showHelp = true }
                Button("BeetleGame", systemImage: "ant.fill") { Task { await session.beetle() } }
                Button("Recent speakers", systemImage: "person.2") { session.showWho = true }
                Picker("Layout", selection: $preference) {
                    ForEach(Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                }.pickerStyle(.menu)
                if session.demo {
                    Button("Exit preview", systemImage: "arrow.left") { Task { await session.logout() } }
                } else {
                    Toggle("Show 7CLI tag on 777", isOn: $session.sharing)
                    Button("Sign out", role: .destructive) { session.confirmLogout = true }
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("Commands and layout")
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .font(.system(.subheadline, design: .monospaced))
        .padding(.leading, 14).padding(.trailing, 3).background(ink.bar)
    }

    private func searchBar(count: Int) -> some View {
        HStack(spacing: 8) {
            Text("/find").foregroundStyle(ink.accent)
            TextField("text or ~user", text: $session.query)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .focused($searching).submitLabel(.search)
                .onSubmit { searching = false }
                .onAppear {
                    if openingSearch { searching = true; openingSearch = false }
                }
            Text("\(count)").foregroundStyle(ink.dim).accessibilityLabel("\(count) matches")
            Button { searching = false; session.query = "" } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.accessibilityLabel("Close search")
        }
        .font(.system(.subheadline, design: .monospaced))
        .padding(.leading, 14).padding(.trailing, 3)
    }

    private func history(_ filtered: [Message], wide: Bool, status: StatusEdge?) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if session.cursor != nil {
                        Button(session.query.isEmpty ? "↑ /older" : "↑ Search older") { Task { await session.refresh(older: true) } }.padding(12)
                    }
                    if filtered.isEmpty {
                        Text(session.query.isEmpty ? "waiting for chat…" : "no matches in loaded chat")
                            .foregroundStyle(ink.dim).padding()
                    }
                    ForEach(filtered) { message in
                        row(message, wide: wide, status: status)
                    }
                    Color.clear.frame(height: 4).id("end")
                }.padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .alignment)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.visibleRect.maxY >= geometry.contentSize.height - 12
            } action: { _, atEnd in
                if bottom && !atEnd { lastSeenID = session.messages.last?.id }
                bottom = atEnd
            }
            .onScrollGeometryChange(for: CGSize.self) { $0.containerSize } action: { _, _ in
                if bottom && focusedMessage == nil { scroll.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: filtered.last?.id) { old, _ in
                if focusedMessage == nil && (bottom || old == nil) { scroll.scrollTo("end", anchor: .bottom) }
            }
            .task(id: focusedMessage) {
                guard let id = focusedMessage else { return }
                scroll.scrollTo(id, anchor: .center)
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled { focusedMessage = nil }
            }
            .overlay(alignment: .bottomTrailing) {
                if !bottom {
                    let count = Message.newCount(in: filtered, after: lastSeenID)
                    Button(count > 0 ? "↓ \(count) new" : "↓ latest") { scroll.scrollTo("end", anchor: .bottom) }
                        .font(.system(.caption, design: .monospaced)).padding(10).background(ink.bar).padding(6)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func reveal(_ id: String) {
        searching = false
        session.query = ""
        focusedMessage = id
    }

    private func speaker(_ handle: String) -> Text {
        let own = handle == session.handle
        var prefix = Text("")
        for tag in session.tags[handle, default: []].prefix(2) {
            if let name = tag.tag {
                prefix = prefix + Text("[\(String(name.prefix(8)))] ").foregroundColor(Color(hex: tag.colour ?? "64df83"))
            }
        }
        return prefix + Text("~\(handle)").foregroundColor(own ? ink.accent : ink.name(handle))
    }

    private func row(_ message: Message, wide: Bool, status: StatusEdge?) -> some View {
        let parent = message.reply.flatMap { session.visibleMessage($0) }
        return HStack(alignment: .top, spacing: 9) {
            if timestamps && status == nil && (wide || message.date != nil) {
                Text(timestamp(message)).font(.system(.caption, design: .monospaced))
                    .foregroundStyle(ink.dim).padding(.top, 2)
            }
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    speaker(message.handle).bold() + Text(": ") + Text(verbatim: message.text)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let id = message.reply {
                    Button(parent.map { "↩ ~\($0.handle)  \($0.text)" } ?? "↩ #\(id)") {
                        reveal(id)
                    }.disabled(parent == nil).lineLimit(1).foregroundStyle(ink.dim).font(.caption.monospaced())
                }
                ForEach(message.media.compactMap(\.link), id: \.self) { url in
                    Link("[file] \(url.host() ?? "") ↗", destination: url).lineLimit(1).foregroundStyle(ink.link)
                }
                if !message.reactions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(message.reactions, id: \.emoji) { reaction in
                                Button("\(reaction.emoji) \(reaction.count)") {
                                    Task { await session.react(reaction.emoji, to: message) }
                                }
                                .font(.footnote.monospaced()).padding(.vertical, 5).padding(.horizontal, 6)
                                .foregroundStyle(session.reacted(reaction.emoji, to: message) ? ink.accent : ink.text)
                                .background(ink.bar)
                            }
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(status?.leading == true ? .leading : .trailing, status?.width ?? 0)
        .overlay(alignment: status?.leading == true ? .topLeading : .topTrailing) {
            if timestamps, let status {
                Text(timestamp(message)).font(.system(.caption, design: .monospaced))
                    .foregroundStyle(ink.dim).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: status.width).padding(.top, 2)
                    .visualEffect { view, geometry in
                        view.opacity(geometry.frame(in: .named("terminal")).minY < status.bottom ? 0 : 1)
                    }
            }
        }
        .padding(.vertical, style.spacing(wide: wide))
        .font(style.font)
        .background(focusedMessage == message.id ? ink.accent.opacity(0.18) : session.reply?.id == message.id ? ink.bar : ink.bg)
        .contentShape(Rectangle())
        .onTapGesture { session.reply = message }
        .contextMenu {
            if status != nil { Text(timestamp(message)) }
            if !session.query.isEmpty {
                Button("Show in chat", systemImage: "text.alignleft") { reveal(message.id) }
            }
            invites(message.handle)
            Button("Reply", systemImage: "arrowshape.turn.up.left") { session.reply = message }
            if message.handle != session.handle?.lowercased() {
                Button("Mute ~\(message.handle)", systemImage: "speaker.slash") { session.setMuted(message.handle, true) }
            }
            Button("Trophy shelf", systemImage: "trophy") { session.showShelf(message.handle) }
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
            ForEach(Reaction.choices, id: \.self) { emoji in
                Button(emoji) { Task { await session.react(emoji, to: message) } }
            }
        }
    }

    private func timestamp(_ message: Message) -> String {
        if let date = message.date {
            return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute())
        }
        return session.demo ? "10:\(40 + (Int(message.id) ?? 0) / 3)" : "--:--"
    }

    private var composer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(ink.rule).frame(height: 1)
            if let warning = session.error ?? session.status {
                Button {
                    if session.error != nil { session.error = nil } else { Task { await session.refresh() } }
                } label: {
                    Text(warning + (session.error == nil ? " ↻" : " ×"))
                        .foregroundStyle(ink.alert).font(.footnote.monospaced()).lineLimit(2).padding(7)
                }
            }
            if session.hasParkedDraft {
                Button("↩ Return to draft") { session.draft = "" }
                    .font(.footnote.monospaced()).padding(7).disabled(session.working)
            } else if let target = session.reply {
                Button("↩ ~\(target.handle)  \(target.text)  ×") { session.reply = nil }
                    .lineLimit(1).font(.footnote.monospaced()).padding(7)
            }
            HStack(spacing: 8) {
                Button { session.showHelp = true } label: {
                    Text("~\(session.handle ?? "")>").bold().foregroundStyle(ink.accent)
                        .lineLimit(1).truncationMode(.middle).frame(minHeight: 44)
                }.accessibilityLabel("Show slash commands")
                TextField("message or /help", text: $session.draft)
                    .frame(minWidth: 74, maxWidth: .infinity)
                    .autocorrectionDisabled().textInputAutocapitalization(.never).focused($typing)
                    .submitLabel(.send).onSubmit { typing = true; Task { await session.submit() } }
                Button { Task { await session.submit() } } label: {
                    Image(systemName: session.working ? "ellipsis" : "return")
                        .font(.headline.bold()).foregroundStyle(ink.bg)
                        .frame(width: 44, height: 40).background(ink.accent)
                }.accessibilityLabel("Send").disabled(session.working)
            }.padding(.leading, 13).padding(.trailing, 8).padding(.vertical, 6)
        }.background(ink.bar)
    }

    private var shortcuts: some View {
        let keys = ["/play", "/r", "/help", "/react", "/cd", "/daily", "/draw", "/who", "/find", "/roll", "/flip", "/older", "/claim", "/hunt", "/ubc", "/junk", "/trophy", "/theme"]
        return ViewThatFits(in: .horizontal) {
            shortcutRow(keys, count: 8)
            shortcutRow(keys, count: 4)
            shortcutRow(keys, count: 2)
            shortcutRow(keys, count: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 9).padding(.vertical, 6)
        .font(.system(.subheadline, design: .monospaced))
    }

    private func shortcutRow(_ keys: [String], count: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(keys.prefix(count), id: \.self) { cmd in
                Button(cmd) { choose(cmd) }.foregroundStyle(ink.link)
                    .padding(.horizontal, 11).frame(minHeight: 40).background(ink.bar)
            }
            if count < keys.count {
                Menu {
                    ForEach(keys.dropFirst(count), id: \.self) { cmd in
                        Button(cmd) { choose(cmd) }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 40).background(ink.bar)
                }.accessibilityLabel("More shortcuts")
            }
        }.fixedSize(horizontal: true, vertical: false)
    }

    private func choose(_ command: String) {
        session.showHelp = false
        switch command {
        case "/play", "/glow", "/daily", "/draw":
            typing = false
            session.arcade = Arcade(rawValue: String(command.dropFirst())) ?? .games
        case "/find":
            if session.query.isEmpty { openingSearch = true } else { searching = true }
        case "/cd", "/inventory": Task { await session.beetle() }
        case "/theme": session.showTheme = true
        case "/who": session.showWho = true
        case "/help": session.showHelp = true
        case "/older": Task { await session.refresh(older: true) }
        case "/logout": session.confirmLogout = true
        default:
            session.insertCommand(command)
        }
    }

    private func invites(_ handle: String) -> some View {
        ForEach(session.invites(handle), id: \.self) { game in
            if let url = game.joinURL {
                Link("Join \(game.tag ?? url.host ?? "game")", destination: url)
                    .frame(minHeight: 44)
                    .accessibilityHint("Opens \(url.host ?? "the game") for \(handle)")
            }
        }
    }

    private var roster: some View {
        let speakers = Set(session.visibleMessages.map(\.handle)).sorted()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(session.muted.sorted(), id: \.self) { handle in
                    Button("Unmute ~\(handle)") { session.setMuted(handle, false) }
                        .frame(minHeight: 44).foregroundStyle(ink.dim)
                }
                ForEach(speakers, id: \.self) { handle in
                    Button {
                        session.reply = session.messages.last { $0.handle == handle }
                        session.showWho = false
                    } label: {
                        HStack {
                            speaker(handle).bold()
                            Spacer()
                            Image(systemName: "arrowshape.turn.up.left").foregroundStyle(ink.dim)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityLabel("Reply to \(handle)")
                    invites(handle)
                }
            }.font(.system(.subheadline, design: .monospaced)).padding(.horizontal, 14)
        }
    }

    private var commands: some View {
        let rows = [
            ("/theme", "colors & chat style"),
            ("/play", "arcade · /play game [code]"), ("/draw", "Seven Draw · offline"), ("/glow", "Glowbug · offline"), ("/daily", "Daily Glow · streak"),
            ("/r", "[~user] message"), ("/react", "[~user] 1–5   😹 🤍 👍 😮 🔥"),
            ("/who", "recent speakers"), ("/find", "search loaded chat"), ("/older", "earlier messages"),
            ("/cd", "BeetleGame · /cooldowns"), ("/inventory", "items · /inv"),
            ("/claim", "catch a beetle"), ("/hunt", "Beetle Hunt"),
            ("/ubc", "claim cheese · /cheese"), ("/junk", "Junk Faucet · /faucet"),
            ("/trophy", "[~user] shelf · /beetle"),
            ("/roll", "[maximum]"), ("/flip", "flip a coin"), ("/shrug", "[message]"),
            ("/mute", "~user"), ("/unmute", "~user"), ("//", "literal slash"),
            ("/presence", "on / off · public tag"), ("/logout", "sign out")
        ]
        return ScrollView {
            VStack(spacing: 0) {
                TitleBar(label: "7cli /help")
                ForEach(rows, id: \.0) { item in
                    Button { choose(item.0) } label: {
                        HStack {
                            Text(item.0).bold()
                            Spacer()
                            Text(item.1).foregroundStyle(ink.text)
                        }.padding(.horizontal).frame(minHeight: 46).contentShape(Rectangle())
                    }
                }
                Text("Tap a line to reply. Hold to react or copy.")
                    .foregroundStyle(ink.dim).padding()
                Credits().padding(.vertical, 20)
            }
        }.padding(.top).font(.system(.subheadline, design: .monospaced)).background(ink.bg)
    }
}

private struct Keypad: View {
    @Environment(\.ink) private var ink
    let session: Session
    @State private var caps = false
    @State private var symbols = false

    var body: some View {
        let rows = symbols ? ["1234567890", "-_+=:;()@", "!?.,#&*'\""] : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        VStack(spacing: 6) {
            ForEach(rows, id: \.self) { line in
                HStack(spacing: 5) {
                    if line == rows.last { key("⇧", label: "Shift") { caps.toggle() } }
                    ForEach(line.map(String.init), id: \.self) { letter in
                        let input = caps ? letter.uppercased() : letter
                        key(input) { session.draft += input; caps = false }
                    }
                    if line == rows.last {
                        key("⌫", label: "Delete") { if !session.draft.isEmpty { session.draft.removeLast() } }
                    }
                }.padding(.horizontal, line == rows[1] ? 18 : 0)
            }
            HStack(spacing: 5) {
                key(symbols ? "abc" : "123") { symbols.toggle() }
                key("/") { session.draft += "/" }
                key("~") { session.draft += "~" }
                key("space") { session.draft += " " }.frame(minWidth: 115)
                key(".") { session.draft += "." }
                key("↵", label: "Send") { Task { await session.submit() } }
            }
        }
    }

    private func key(_ value: String, label: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(value).lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(ink.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 5).fill(ink.bar))
        }.accessibilityLabel(label ?? value)
    }
}

private enum ChatStyle: String, CaseIterable {
    case compact, standard, large

    var font: Font {
        switch self {
        case .compact: .footnote.monospaced()
        case .standard: .subheadline.monospaced()
        case .large: .body.monospaced()
        }
    }

    func spacing(wide: Bool) -> CGFloat {
        switch self {
        case .compact: 3
        case .standard: wide ? 9 : 7
        case .large: 11
        }
    }
}

private struct StylePicker: View {
    @Bindable var session: Session
    @Binding var style: ChatStyle
    @Binding var timestamps: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let ink = session.theme.ink
        VStack(spacing: 0) {
            HStack {
                Text("7CLI /theme").bold()
                Spacer()
                Button("Done") { dismiss() }.frame(minHeight: 48)
            }.padding(.horizontal).background(ink.bar)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: style.spacing(wide: false) * 2) {
                        HStack(spacing: 8) {
                            if timestamps { Text("12:07").foregroundStyle(ink.dim) }
                            Text("~iris").foregroundStyle(ink.link).bold()
                            Text("one more game?")
                        }
                        Text("~you> /play ▉").foregroundStyle(ink.accent)
                    }
                    .font(style.font).frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
                    .padding(.horizontal, 12).background(ink.bar, in: RoundedRectangle(cornerRadius: 9))
                    Text("COLOR").font(.caption).tracking(2).foregroundStyle(ink.dim)
                    ForEach(TerminalTheme.allCases, id: \.self) { choice in
                        let sample = choice.ink
                        Button {
                            session.theme = choice
                        } label: {
                            HStack(spacing: 10) {
                                Text("~>").bold().foregroundStyle(sample.accent)
                                Text(choice.title).foregroundStyle(sample.text)
                                Spacer()
                                ForEach([sample.accent, sample.link, sample.alert], id: \.self) { color in
                                    Circle().fill(color).frame(width: 12, height: 12)
                                }
                                Image(systemName: session.theme == choice ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(session.theme == choice ? sample.accent : sample.dim)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 46).background(sample.bar)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain).accessibilityLabel(choice.title)
                            .accessibilityAddTraits(session.theme == choice ? .isSelected : [])
                    }
                    Text("CHAT SIZE").font(.caption).tracking(2).foregroundStyle(ink.dim)
                    Picker("Chat size", selection: $style) {
                        ForEach(ChatStyle.allCases, id: \.self) { value in
                            Text(value.rawValue.capitalized).tag(value)
                        }
                    }.pickerStyle(.segmented)
                    Toggle("Timestamps", isOn: $timestamps).frame(minHeight: 44)
                }.frame(maxWidth: 510).padding()
            }
        }.font(.subheadline.monospaced()).foregroundStyle(ink.text).tint(ink.accent)
            .background(ink.bg.ignoresSafeArea()).preferredColorScheme(.dark)
    }
}
