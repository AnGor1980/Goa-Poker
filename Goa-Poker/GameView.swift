//
//  GameView.swift
//  Goa-Poker
//

import SwiftUI

struct SeatView: View {
    let player: Player
    let isCurrent: Bool
    let isDealer: Bool
    let revealed: Bool
    let isWinner: Bool

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 3) {
                if isDealer {
                    Text("D").font(.system(size: 9, weight: .black))
                        .frame(width: 14, height: 14)
                        .background(Circle().fill(.white))
                        .foregroundStyle(.black)
                }
                Text(player.name).font(.caption.bold()).lineLimit(1)
            }
            HStack(spacing: -12) {
                if player.hole.isEmpty {
                    EmptyCardSlot(width: 24).opacity(player.out ? 0 : 1)
                } else {
                    ForEach(Array(player.hole.enumerated()), id: \.offset) { _, c in
                        CardView(card: c, faceUp: revealed && !player.folded, width: 26)
                    }
                }
            }
            .opacity(player.folded ? 0.35 : 1)
            Chip(amount: player.chips)
            Text(player.lastAction.isEmpty ? " " : player.lastAction)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isWinner ? .yellow : .white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.35)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isWinner ? Color.yellow : (isCurrent ? Color.green : .clear), lineWidth: 2.5)
        )
        .opacity(player.out ? 0.4 : 1)
        .animation(.easeInOut(duration: 0.25), value: isCurrent)
    }
}

struct GameView: View {
    @Environment(GameEngine.self) private var engine
    @State private var showRaise = false
    @State private var raiseTo: Double = 0
    @State private var humanFaceUp = false
    @State private var showHistory = false
    @State private var showStats = false
    @AppStorage("soundOn") private var soundOn = true
    @AppStorage("hapticsOn") private var hapticsOn = true

    var body: some View {
        let s = engine.s
        VStack(spacing: 8) {
            topBar(s)
            seats(s)
            tableCenter(s)
            if let me = s.players.first { humanSeat(me, s) }
            AssistantView(advice: engine.advice, myTurn: engine.isHumanTurn, folded: s.players.first?.folded ?? false)
            controls(s)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RadialGradient(colors: [Color(red: 0.05, green: 0.38, blue: 0.2), Color(red: 0.02, green: 0.15, blue: 0.08)],
                           center: .center, startRadius: 40, endRadius: 600)
                .ignoresSafeArea()
        )
        .sheet(isPresented: $showHistory) { HistoryView() }
        .sheet(isPresented: $showStats) { StatsView() }
        .task(id: s.handNumber) {
            humanFaceUp = false
            try? await Task.sleep(for: .seconds(0.5))
            humanFaceUp = true
        }
        .onChange(of: engine.isHumanTurn) { _, mine in if !mine { showRaise = false } }
    }

    // MARK: Pieces

    private func topBar(_ s: GameState) -> some View {
        HStack {
            Menu {
                Button("Main Menu", systemImage: "house") { engine.quitToMenu() }
                Button("Hand History", systemImage: "clock") { showHistory = true }
                Button("Statistics", systemImage: "chart.bar") { showStats = true }
                Toggle("Sound", isOn: $soundOn)
                Toggle("Haptics", isOn: $hapticsOn)
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2)
            }
            Spacer()
            VStack(spacing: 0) {
                Text("Hand #\(s.handNumber) · \(s.street.title)").font(.caption.bold())
                Text(s.bigBlind > 0 ? "Blinds \(s.smallBlind)/\(s.bigBlind)"
                     : "No blinds (start in \(max(1, GameEngine.noBlindHands - s.handNumber + 1)) hand(s))")
                    .font(.caption2).opacity(0.8)
            }
            Spacer()
            Text("AI Lv \(s.settings.difficulty)").font(.caption.bold())
        }
        .foregroundStyle(.white)
    }

    private func seats(_ s: GameState) -> some View {
        let ai = Array(s.players.dropFirst())
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: min(max(ai.count, 1), 4))
        return LazyVGrid(columns: cols, spacing: 6) {
            ForEach(ai) { p in
                SeatView(player: p, isCurrent: s.phase == .playing && s.players[s.current].id == p.id,
                         isDealer: s.players.indices.contains(s.dealer) && s.players[s.dealer].id == p.id,
                         revealed: s.revealed, isWinner: s.winnerIDs.contains(p.id))
            }
        }
    }

    private func tableCenter(_ s: GameState) -> some View {
        VStack(spacing: 8) {
            Chip(amount: s.pot).font(.headline).foregroundStyle(.white)
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { i in
                    ZStack {
                        EmptyCardSlot(width: 46)
                        if i < s.community.count {
                            CardView(card: s.community[i], faceUp: true, width: 46)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .top).combined(with: .scale(scale: 0.6)).combined(with: .opacity),
                                    removal: .opacity))
                        }
                    }
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.75), value: s.community.count)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 70)
                .fill(RadialGradient(colors: [Color(red: 0.1, green: 0.5, blue: 0.28), Color(red: 0.04, green: 0.3, blue: 0.15)],
                                     center: .center, startRadius: 10, endRadius: 220))
                .overlay(RoundedRectangle(cornerRadius: 70).strokeBorder(Color(red: 0.36, green: 0.2, blue: 0.08), lineWidth: 8))
        )
    }

    private func humanSeat(_ me: Player, _ s: GameState) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: -8) {
                ForEach(Array(me.hole.enumerated()), id: \.offset) { _, c in
                    CardView(card: c, faceUp: humanFaceUp, width: 54)
                        .opacity(me.folded ? 0.4 : 1)
                }
                if me.hole.isEmpty { EmptyCardSlot(width: 54) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(me.name + (s.dealer >= 0 && s.players[s.dealer].id == 0 ? "  (D)" : ""))
                    .font(.subheadline.bold())
                Chip(amount: me.chips)
                if !me.lastAction.isEmpty {
                    Text(me.lastAction).font(.caption.weight(.semibold))
                        .foregroundStyle(s.winnerIDs.contains(0) ? .yellow : .white.opacity(0.9))
                }
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.3)))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .strokeBorder(engine.isHumanTurn ? Color.green : (s.winnerIDs.contains(0) ? .yellow : .clear), lineWidth: 2.5))
    }

    @ViewBuilder
    private func controls(_ s: GameState) -> some View {
        switch s.phase {
        case .handOver:
            VStack(spacing: 8) {
                Text(s.resultText).font(.footnote.bold()).multilineTextAlignment(.center).foregroundStyle(.white)
                bigButton("Next Hand", .blue) { engine.startHand() }
            }
        case .gameOver:
            VStack(spacing: 8) {
                Text(s.resultText).font(.headline).foregroundStyle(.yellow)
                HStack {
                    bigButton("New Game", .blue) { engine.newGame(s.settings) }
                    bigButton("Menu", .gray) { engine.quitToMenu() }
                }
            }
        case .playing:
            if engine.isHumanTurn {
                humanControls()
            } else {
                Text(s.players.indices.contains(s.current) ? "\(s.players[s.current].name) is thinking…" : "")
                    .font(.footnote).foregroundStyle(.white.opacity(0.8)).frame(height: 44)
            }
        }
    }

    private func humanControls() -> some View {
        let ctx = engine.humanContext
        return VStack(spacing: 8) {
            if showRaise && ctx.canRaise {
                raisePanel(ctx)
            }
            HStack(spacing: 8) {
                bigButton("Fold", .red) { engine.humanFold() }
                bigButton(ctx.toCall == 0 ? "Check" : (ctx.toCall >= ctx.chips ? "Call All-in \(ctx.toCall)" : "Call \(ctx.toCall)"), .blue) {
                    engine.humanCall()
                }
                if ctx.canRaise {
                    bigButton(showRaise ? "Cancel" : (ctx.currentBet == 0 ? "Bet" : "Raise"), .orange) {
                        raiseTo = Double(ctx.minTo)
                        withAnimation { showRaise.toggle() }
                    }
                }
            }
        }
    }

    private func raisePanel(_ ctx: Strategy.Context) -> some View {
        let lo = ctx.minTo, hi = ctx.maxTo
        return VStack(spacing: 6) {
            Text("To \(Int(raiseTo))\(Int(raiseTo) >= hi ? " (All-in)" : "")")
                .font(.headline.monospacedDigit()).foregroundStyle(.white)
            if lo < hi {
                Slider(value: $raiseTo, in: Double(lo)...Double(hi), step: 1).tint(.orange)
            }
            HStack(spacing: 6) {
                quick("Min") { raiseTo = Double(lo) }
                quick("½ Pot") { raiseTo = Double(min(max(ctx.currentBet + ctx.pot / 2, lo), hi)) }
                quick("Pot") { raiseTo = Double(min(max(ctx.currentBet + ctx.pot, lo), hi)) }
                quick("All-in") { raiseTo = Double(hi) }
                Button("Confirm") {
                    showRaise = false
                    engine.humanRaise(to: Int(raiseTo))
                }
                .buttonStyle(.borderedProminent).tint(.green)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.4)))
    }

    private func quick(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.bordered).tint(.white).font(.caption)
    }

    private func bigButton(_ title: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).frame(height: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
    }
}
