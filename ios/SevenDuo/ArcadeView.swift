import SwiftUI

private extension Arcade {
    var tile: (icon: String, detail: String, tint: Color) {
        switch self {
        case .games: ("gamecontroller.fill", "", Ink.white)
        case .glow: ("ladybug.fill", "Collect the lights in 24 puzzles", Ink.green)
        case .saloon: ("suit.spade.fill", "Play-money poker · 1–6", Ink.palette[2])
        case .radtap: ("waveform", "Rhythm · solo or duel", Ink.pink)
        case .radzombies: ("scope", "Wave survival · solo or co-op", Ink.green)
        case .radpayne: ("bolt.fill", "Bullet time · solo", Ink.palette[3])
        case .shitbox: ("car.fill", "Drive · solo or online", Ink.cyan)
        case .spidertag: ("figure.run", "Rooftop chase · 1v1", Ink.palette[4])
        }
    }
}

struct ArcadeView: View {
    let game: Arcade
    let offline: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Arcade?

    var body: some View {
        Group {
            if game == .glow {
                GlowView()
            } else if let url = game.url, !offline {
                Browser(url: url).ignoresSafeArea()
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Label("7CLI /play", systemImage: "gamecontroller.fill").bold().foregroundStyle(Ink.green)
                        Spacer()
                        Button("Done") { dismiss() }.frame(minHeight: 48)
                    }.padding(.horizontal).background(Ink.bar)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ON DEVICE").tracking(2)
                            row(.glow)
                            Text(offline ? "WEB GAMES · OFFLINE" : "WEB GAMES").tracking(2).padding(.top, 12)
                            ForEach(Arcade.allCases.filter { $0.url != nil }) { item in
                                row(item).disabled(offline)
                            }
                            Text(offline ? "Web games are off in the offline preview." : "Opens in Safari inside 7CLI. Your chat draft stays here.")
                                .padding(.top, 6)
                        }.foregroundStyle(Ink.dim).font(.caption.monospaced())
                            .frame(maxWidth: 540).padding()
                    }
                }
                .fullScreenCover(item: $selected) { ArcadeView(game: $0, offline: offline) }
            }
        }
        .font(.subheadline.monospaced()).foregroundStyle(Ink.white)
        .tint(Ink.green).background(Ink.bg.ignoresSafeArea()).preferredColorScheme(.dark)
    }

    private func row(_ item: Arcade) -> some View {
        let tile = item.tile
        return Button {
            selected = item
        } label: {
            HStack(spacing: 12) {
                Image(systemName: tile.icon).font(.title2).frame(width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.headline.monospaced()).foregroundStyle(Ink.white)
                    Text(tile.detail).foregroundStyle(Ink.dim)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
            }
            .foregroundStyle(tile.tint).padding(.horizontal, 14).padding(.vertical, 10).background(Ink.bar, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }
}

private struct GlowView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("layout") private var preference = Mode.auto
    @State private var run = GlowRun(saved: UserDefaults.standard.string(forKey: "glow.save") ?? "")
    @State private var scores = UserDefaults.standard.dictionary(forKey: "glow.best") as? [String: Int] ?? [:]
    @State private var hint: GlowRun.Direction?
    private let gold = Ink.palette[2]
    private static let targets = GlowRun.boards.indices.map { GlowRun(level: $0).solution().count }
    private var par: Int { Self.targets[run.level] }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Glowbug", systemImage: "ladybug.fill").bold().foregroundStyle(Ink.green)
                Spacer()
                Menu {
                    ForEach(GlowRun.boards.indices, id: \.self) { i in
                        Button("Board \(i + 1)" + (scores[String(i)].map { "  ·  \($0) moves" } ?? "")) {
                            if i != run.level { run = GlowRun(level: i) }
                        }
                    }
                } label: {
                    Text("\(run.level + 1)/\(GlowRun.boards.count) ▾").frame(minHeight: 46)
                }.accessibilityLabel("Choose board")
                Button("Done") { dismiss() }.frame(minHeight: 46).padding(.leading, 12)
            }.padding(.horizontal).background(Ink.bar)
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
            UserDefaults.standard.set(run.save, forKey: "glow.save")
            if run.cleared {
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
                        .fill(rock ? Ink.rule : Ink.bar)
                        .overlay {
                            if rock {
                                Text("///").font(.system(size: unit * 0.25, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Ink.dim.opacity(0.65))
                            } else if run.position.lights.contains(i) {
                                Image(systemName: "sparkle").font(.system(size: unit * 0.46))
                                    .foregroundStyle(gold).shadow(color: gold.opacity(0.65), radius: 7)
                            } else {
                                Circle().fill(Ink.rule).frame(width: 4, height: 4)
                            }
                        }
                        .padding(2).frame(width: unit, height: unit)
                        .offset(x: CGFloat(i % 6) * unit, y: CGFloat(i / 6) * unit)
                }
                Image(systemName: "ladybug.fill")
                    .font(.system(size: unit * 0.63)).foregroundStyle(Ink.green)
                    .shadow(color: Ink.green.opacity(0.35), radius: 6)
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
                    Text("par \(par)").foregroundStyle(Ink.cyan)
                }.bold()
                if run.cleared {
                    Text(run.moves == par ? "✦ Perfect route" : "All lights collected!").bold().foregroundStyle(Ink.green)
                    Button(run.level + 1 == GlowRun.boards.count ? "Back to board 1" : "Next board →") {
                        run = GlowRun(level: (run.level + 1) % GlowRun.boards.count)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                } else {
                    Text("Swipe to slide until you hit a wall. Collect every light.")
                        .multilineTextAlignment(.center).foregroundStyle(Ink.dim)
                    HStack(spacing: 8) {
                        ForEach(GlowRun.Direction.allCases, id: \.self) { dir in
                            let label = String(describing: dir)
                            Button { run.slide(dir) } label: {
                                Image(systemName: "arrow." + label).font(.title2.bold())
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(hint == dir ? gold : Ink.bar, in: RoundedRectangle(cornerRadius: 8))
                                    .foregroundStyle(hint == dir ? Ink.bg : Ink.green)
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
                    Button("Retry") { run = GlowRun(level: run.level); hint = nil }.disabled(run.moves == 0)
                }.frame(minHeight: 44)
            }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: 440)
        }.scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.center, for: .alignment)
    }
}
