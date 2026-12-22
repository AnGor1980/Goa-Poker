//
//  SetupView.swift
//  Goa-Poker
//

import SwiftUI

struct SetupView: View {
    @Environment(GameEngine.self) private var engine
    @State private var settings = GameSettings()
    @State private var showHistory = false
    @State private var showStats = false
    @AppStorage("soundOn") private var soundOn = true
    @AppStorage("hapticsOn") private var hapticsOn = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Player") {
                    TextField("Your name", text: $settings.playerName)
                }
                Section("Opponents") {
                    Stepper("AI players: \(settings.aiCount)", value: $settings.aiCount, in: 1...8)
                    Stepper("AI difficulty: \(settings.difficulty) / 10", value: $settings.difficulty, in: 1...10)
                }
                Section("Rules") {
                    Text("No-Limit Texas Hold'em tournament. Everyone starts with \(GameEngine.startingChips) chips. No blinds for the first \(GameEngine.noBlindHands) hands, then 5/10, rising by 1 every hand. AI styles (tight, loose, aggressive) are random each game.")
                        .font(.footnote)
                }
                Section("Feedback") {
                    Toggle("Sound", isOn: $soundOn)
                    Toggle("Haptics", isOn: $hapticsOn)
                }
                Section {
                    Button("Start New Game") { engine.newGame(settings) }
                        .font(.headline)
                    if engine.hasSavedGame {
                        Button("Continue Saved Game") { engine.resume() }
                    }
                }
                Section {
                    Button("Hand History") { showHistory = true }
                    Button("Statistics") { showStats = true }
                }
            }
            .navigationTitle("Hold'em")
            .sheet(isPresented: $showHistory) { HistoryView() }
            .sheet(isPresented: $showStats) { StatsView() }
        }
    }
}

struct StatsView: View {
    @Environment(GameEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let st = engine.stats
        NavigationStack {
            List {
                row("Games played", "\(st.gamesPlayed)")
                row("Games won", "\(st.gamesWon)")
                row("Hands played", "\(st.handsPlayed)")
                row("Hands won", "\(st.handsWon)")
                row("Hand win rate", st.handsPlayed == 0 ? "–" : "\(Int(Double(st.handsWon) / Double(st.handsPlayed) * 100))%")
                row("Biggest pot won", "\(st.biggestPot)")
                row("Best hand", st.bestHandCategory < 0 ? "–" : Poker.names[st.bestHandCategory])
            }
            .navigationTitle("Statistics")
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func row(_ t: String, _ v: String) -> some View {
        HStack { Text(t); Spacer(); Text(v).foregroundStyle(.secondary) }
    }
}

struct HistoryView: View {
    @Environment(GameEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    private func text(_ cards: [Card]) -> String {
        var parts: [String] = []
        for c in cards {
            let suit: String = c.suit.symbol
            parts.append(c.rankText + suit)
        }
        return parts.joined(separator: " ")
    }

    private func cardsLine(_ h: HandRecord) -> String {
        let board = h.board.isEmpty ? "–" : text(h.board)
        return "You: \(text(h.hole))   Board: \(board)"
    }

    var body: some View {
        NavigationStack {
            List(engine.history) { h in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Hand #\(h.handNumber)").font(.headline)
                        Spacer()
                        Text(h.delta >= 0 ? "+\(h.delta)" : "\(h.delta)")
                            .bold().foregroundStyle(h.delta >= 0 ? .green : .red)
                    }
                    Text(cardsLine(h)).font(.subheadline)
                    Text("\(h.handName) · Pot \(h.pot)").font(.caption)
                    Text(h.summary).font(.caption).foregroundStyle(.secondary)
                }
            }
            .overlay { if engine.history.isEmpty { Text("No hands played yet").foregroundStyle(.secondary) } }
            .navigationTitle("Hand History")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
