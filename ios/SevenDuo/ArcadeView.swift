import SwiftUI

private extension Arcade {
    func tile(_ ink: Ink) -> (icon: String, detail: String, tint: Color) {
        switch self {
        case .games: ("gamecontroller.fill", "", ink.text)
        case .glow: ("ladybug.fill", "Collect the lights in 24 puzzles", ink.accent)
        case .daily: ("sun.max.fill", "One puzzle a day · resets at 00:00 UTC", ink.palette[2])
        case .saloon: ("suit.spade.fill", "Play-money poker · 1–6", ink.palette[2])
        case .radtap: ("waveform", "Rhythm · solo or duel", ink.alert)
        case .radzombies: ("scope", "Wave survival · solo or co-op", ink.accent)
        case .radpayne: ("bolt.fill", "Bullet time · solo", ink.palette[3])
        case .shitbox: ("car.fill", "Drive · solo or online", ink.link)
        case .spidertag: ("figure.run", "Rooftop chase · 1v1", ink.palette[4])
        }
    }
}

struct ArcadeView: View {
    @Environment(\.ink) private var ink
    let game: Arcade
    let offline: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Arcade?

    var body: some View {
        Group {
            if game == .glow || game == .daily {
                GlowView(daily: game == .daily)
            } else if let url = game.url, !offline {
                Browser(url: url).ignoresSafeArea()
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Label("7CLI /play", systemImage: "gamecontroller.fill").bold().foregroundStyle(ink.accent)
                        Spacer()
                        Button("Done") { dismiss() }.frame(minHeight: 48)
                    }.padding(.horizontal).background(ink.bar)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ON DEVICE").tracking(2)
                            row(.glow)
                            row(.daily)
                            Text(offline ? "WEB GAMES · OFFLINE" : "WEB GAMES").tracking(2).padding(.top, 12)
                            ForEach(Arcade.allCases.filter { $0.url != nil }) { item in
                                row(item).disabled(offline)
                            }
                            Text(offline ? "Web games are off in the offline preview." : "Opens in Safari inside 7CLI. Your chat draft stays here.")
                                .padding(.top, 6)
                        }.foregroundStyle(ink.dim).font(.caption.monospaced())
                            .frame(maxWidth: 540).padding()
                    }
                }
                .fullScreenCover(item: $selected) { ArcadeView(game: $0, offline: offline) }
            }
        }
        .font(.subheadline.monospaced()).foregroundStyle(ink.text)
        .tint(ink.accent).background(ink.bg.ignoresSafeArea()).preferredColorScheme(.dark)
    }

    private func row(_ item: Arcade) -> some View {
        let tile = item.tile(ink)
        return Button {
            selected = item
        } label: {
            HStack(spacing: 12) {
                Image(systemName: tile.icon).font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.headline.monospaced()).foregroundStyle(ink.text)
                    Text(tile.detail).foregroundStyle(ink.dim)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
            }
            .foregroundStyle(tile.tint).padding(.horizontal, 14).padding(.vertical, 10).background(ink.bar, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }
}

private struct GlowView: View {
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("layout") private var preference = Mode.auto
    @State private var run: GlowRun
    @State private var streak = (try? JSONDecoder().decode(GlowStreak.self, from: UserDefaults.standard.data(forKey: "glow.streak") ?? Data())) ?? GlowStreak()

    init(daily: Bool) {
        let saved = UserDefaults.standard.string(forKey: daily ? "glow.daily" : "glow.save") ?? ""
        _run = State(initialValue: GlowRun(saved: saved, day: daily ? GlowRun.today : nil))
    }

    @State private var scores = UserDefaults.standard.dictionary(forKey: "glow.best") as? [String: Int] ?? [:]
    @State private var hint: GlowRun.Direction?
    private var gold: Color { ink.palette[2] }
    private static let targets = GlowRun.boards.indices.map { GlowRun(level: $0).solution().count }
    private var par: Int { Self.targets[run.level] }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(run.day == nil ? "Glowbug" : "Daily Glow", systemImage: "ladybug.fill").bold().foregroundStyle(ink.accent)
                Spacer()
                if let day = run.day {
                    Label("\(streak.current(on: day))", systemImage: "flame.fill").foregroundStyle(gold)
                        .accessibilityLabel("\(streak.current(on: day)) day streak")
                } else {
                    Menu {
                        ForEach(GlowRun.boards.indices, id: \.self) { i in
                            Button("Board \(i + 1)" + (scores[String(i)].map { "  ·  \($0) moves" } ?? "")) {
                                if i != run.level { run = GlowRun(level: i) }
                            }
                        }
                    } label: {
                        Text("\(run.level + 1)/\(GlowRun.boards.count) ▾").frame(minHeight: 46)
                    }.accessibilityLabel("Choose board")
                }
                Button("Done") { dismiss() }.frame(minHeight: 46).padding(.leading, 12)
            }.padding(.horizontal).background(ink.bar)
            GeometryReader { proxy in
                let layout = proxy.panels(preference: preference)
                if layout.mode != .terminal {
                    ZStack(alignment: .topLeading) {
                        board.frame(width: layout.first.width, height: layout.first.height)
                            .offset(x: layout.first.minX, y: layout.first.minY)
                        panel.frame(width: layout.second.width, height: layout.second.height)
                            .offset(x: layout.second.minX, y: layout.second.minY)
                    }
                } else if proxy.size.width > proxy.size.height {
                    HStack(spacing: 0) { board; panel }
                } else {
                    VStack(spacing: 0) {
                        board
                        panel.frame(height: min(278, proxy.size.height * 0.44))
                    }
                }
            }
        }
        .onChange(of: run.save) {
            hint = nil
            UserDefaults.standard.set(run.save, forKey: run.day == nil ? "glow.save" : "glow.daily")
            guard run.cleared else { return }
            if let day = run.day {
                streak.finish(day: day, moves: run.moves)
                UserDefaults.standard.set(try? JSONEncoder().encode(streak), forKey: "glow.streak")
            } else {
                let key = String(run.level)
                scores[key] = min(scores[key] ?? Int.max, run.moves)
                UserDefaults.standard.set(scores, forKey: "glow.best")
            }
        }
        .sensoryFeedback(.success, trigger: run.cleared) { _, cleared in cleared }
        .sensoryFeedback(.selection, trigger: run.position.lights.count) { old, new in new < old && new > 0 }
    }

    private var board: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height, 510)
            let unit = side / 6
            ZStack(alignment: .topLeading) {
                ForEach(0..<36, id: \.self) { i in
                    let rock = run.walls.contains(i)
                    RoundedRectangle(cornerRadius: unit * 0.12)
                        .fill(rock ? ink.rule : ink.bar)
                        .overlay {
                            if rock {
                                Text("///").font(.system(size: unit * 0.25, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ink.dim.opacity(0.65))
                            } else if run.position.lights.contains(i) {
                                Image(systemName: "sparkle").font(.system(size: unit * 0.46))
                                    .foregroundStyle(gold).shadow(color: gold.opacity(0.65), radius: 7)
                            } else {
                                Circle().fill(ink.rule).frame(width: 4, height: 4)
                            }
                        }
                        .padding(2).frame(width: unit, height: unit)
                        .offset(x: CGFloat(i % 6) * unit, y: CGFloat(i / 6) * unit)
                }
                Image(systemName: "ladybug.fill")
                    .font(.system(size: unit * 0.63)).foregroundStyle(ink.accent)
                    .shadow(color: ink.accent.opacity(0.35), radius: 6)
                    .frame(width: unit, height: unit)
                    .offset(x: CGFloat(run.position.bug % 6) * unit, y: CGFloat(run.position.bug / 6) * unit)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: run.position.bug)
            }
            .frame(width: side, height: side, alignment: .topLeading).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 15).onEnded { swipe in
                let delta = swipe.translation
                if abs(delta.width) > abs(delta.height) { run.slide(delta.width > 0 ? .right : .left) }
                else { run.slide(delta.height > 0 ? .down : .up) }
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Board \(run.level + 1), beetle at row \(run.position.bug / 6 + 1), column \(run.position.bug % 6 + 1), \(run.position.lights.count) lights left")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(12)
    }

    private var panel: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Label("\(run.total - run.position.lights.count)/\(run.total)", systemImage: "sparkle").foregroundStyle(gold)
                    Spacer()
                    Text("\(run.moves) moves")
                    Spacer()
                    Text("par \(par)").foregroundStyle(ink.link)
                }.bold()
                if run.cleared {
                    Text(run.moves == par ? "✦ Perfect route" : "All lights collected!").bold().foregroundStyle(ink.accent)
                    if run.day != nil {
                        Text("Best \(streak.best) moves · \(streak.count) day streak").foregroundStyle(gold)
                        Text("Next puzzle at 00:00 UTC").foregroundStyle(ink.dim)
                    } else {
                        Button(run.level + 1 == GlowRun.boards.count ? "Back to board 1" : "Next board →") {
                            run = GlowRun(level: (run.level + 1) % GlowRun.boards.count)
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                    }
                } else {
                    Text("Swipe to slide until you hit a wall. Collect every light.")
                        .multilineTextAlignment(.center).foregroundStyle(ink.dim)
                    HStack(spacing: 8) {
                        ForEach(GlowRun.Direction.allCases, id: \.self) { dir in
                            let label = String(describing: dir)
                            Button { run.slide(dir) } label: {
                                Image(systemName: "arrow." + label).font(.title2.bold())
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(hint == dir ? gold : ink.bar, in: RoundedRectangle(cornerRadius: 8))
                                    .foregroundStyle(hint == dir ? ink.bg : ink.accent)
                            }.accessibilityLabel("Slide " + label)
                        }
                    }
                }
                HStack {
                    Button("Undo") { run.undo() }.disabled(run.moves == 0)
                    Spacer()
                    if !run.cleared {
                        Button("Hint") { hint = run.solution().first }
                            .accessibilityValue(hint.map { String(describing: $0) } ?? "")
                    }
                    Spacer()
                    Button("Retry") { run = GlowRun(level: run.level, day: run.day); hint = nil }.disabled(run.moves == 0)
                }.frame(minHeight: 44)
            }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: 440)
        }.scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.center, for: .alignment)
    }
}
