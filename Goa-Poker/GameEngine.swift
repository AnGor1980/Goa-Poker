//
//  GameEngine.swift
//  Goa-Poker
//
//  Tournament Texas Hold'em engine (No-Limit).
//

import SwiftUI
import Observation

enum Street: Int, Codable {
    case preflop, flop, turn, river, showdown

    var title: String {
        ["Pre-flop", "Flop", "Turn", "River", "Showdown"][rawValue]
    }
}

enum Phase: String, Codable { case playing, handOver, gameOver }

struct GameSettings: Codable {
    var playerName = "You"
    var aiCount = 3
    var difficulty = 5
}

struct Player: Codable, Identifiable {
    var id: Int
    var name: String
    var isHuman: Bool
    var personality: Personality
    var chips: Int
    var hole: [Card] = []
    var bet = 0
    var total = 0
    var folded = false
    var allIn = false
    var acted = false
    var out = false
    var lastAction = ""
}

struct GameState: Codable {
    var settings: GameSettings
    var players: [Player]
    var community: [Card] = []
    var deck: [Card] = []
    var dealer = -1
    var current = 0
    var street: Street = .preflop
    var phase: Phase = .playing
    var currentBet = 0
    var minRaise = 10
    var handNumber = 0
    var smallBlind = 0
    var bigBlind = 0
    var revealed = false
    var resultText = ""
    var winnerIDs: [Int] = []
    var humanStart = 0

    var pot: Int { players.reduce(0) { $0 + $1.total } }
    var minBet: Int { bigBlind > 0 ? bigBlind : 10 }

    static let empty = GameState(settings: GameSettings(), players: [])
}

struct Advice {
    struct Recommendation {
        var title: String
        var explanation: String
        var kind: Kind
        enum Kind { case fold, call, raise }
    }

    var handName: String
    var strength: String
    var equity: Double
    var fairShare: Double
    var opponents: Int
    var potOdds: Double?
    var outs: Int?
    var recommendation: Recommendation?
}

@MainActor @Observable
final class GameEngine {
    static let startingChips = 1000
    static let noBlindHands = 3
    static var speed = 1.0

    var s = GameState.empty
    var inGame = false
    var advice: Advice?
    var history: [HandRecord] = Store.load([HandRecord].self, key: "history") ?? []
    var stats: Stats = Store.load(Stats.self, key: "stats") ?? Stats()
    var hasSavedGame: Bool = Store.load(GameState.self, key: "game") != nil

    @ObservationIgnored private var task: Task<Void, Never>?

    // MARK: - Game lifecycle

    func newGame(_ settings: GameSettings) {
        task?.cancel()
        let name = settings.playerName.trimmingCharacters(in: .whitespaces)
        var players = [Player(id: 0, name: name.isEmpty ? "You" : name, isHuman: true,
                              personality: .tight, chips: Self.startingChips)]
        let names = ["Alex", "Bella", "Carlos", "Dana", "Eli", "Fiona", "Gus", "Hana"].shuffled()
        for i in 0..<settings.aiCount {
            players.append(Player(id: i + 1, name: names[i], isHuman: false,
                                  personality: Personality.allCases.randomElement()!,
                                  chips: Self.startingChips))
        }
        s = GameState(settings: settings, players: players)
        stats.gamesPlayed += 1
        Store.save(stats, key: "stats")
        inGame = true
        startHand()
    }

    func resume() {
        guard let saved = Store.load(GameState.self, key: "game") else { return }
        s = saved
        inGame = true
        proceed()
    }

    func quitToMenu() {
        task?.cancel()
        persist()
        inGame = false
    }

    private func persist() {
        if s.phase == .gameOver {
            Store.remove("game")
            hasSavedGame = false
        } else {
            Store.save(s, key: "game")
            hasSavedGame = true
        }
    }

    // MARK: - Helpers

    private func canAct(_ i: Int) -> Bool {
        let p = s.players[i]
        return !p.out && !p.folded && !p.allIn && p.chips > 0
    }

    private func next(after i: Int, _ pred: (Int) -> Bool) -> Int? {
        let n = s.players.count
        for off in 1...n {
            let j = (((i + off) % n) + n) % n
            if pred(j) { return j }
        }
        return nil
    }

    private func schedule(_ delay: Double, _ block: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay * Self.speed))
            if Task.isCancelled { return }
            block()
        }
    }

    private func pay(_ p: inout Player, _ amount: Int) {
        let a = max(0, min(amount, p.chips))
        p.chips -= a
        p.bet += a
        p.total += a
        if p.chips == 0 { p.allIn = true }
    }

    private func deal(_ n: Int) {
        for _ in 0..<n { s.community.append(s.deck.removeLast()) }
    }

    var isHumanTurn: Bool {
        inGame && s.phase == .playing && s.players.indices.contains(s.current)
            && s.players[s.current].isHuman && !s.players[s.current].folded
    }

    var humanContext: Strategy.Context {
        context(for: 0)
    }

    private func context(for i: Int) -> Strategy.Context {
        let p = s.players[i]
        let opp = s.players.indices.filter { $0 != i && !s.players[$0].folded }.count
        return .init(toCall: min(max(0, s.currentBet - p.bet), p.chips), pot: s.pot, chips: p.chips,
                     bet: p.bet, currentBet: s.currentBet, minRaise: s.minRaise, opponents: opp)
    }

    // MARK: - Hand flow

    func startHand() {
        task?.cancel()
        s.handNumber += 1
        for i in s.players.indices {
            var p = s.players[i]
            if p.chips <= 0 { p.out = true }
            p.hole = []
            p.bet = 0
            p.total = 0
            p.folded = p.out
            p.allIn = false
            p.acted = false
            p.lastAction = p.out ? "Out" : ""
            s.players[i] = p
        }
        let alive = s.players.indices.filter { !s.players[$0].out }
        if s.players[0].out || alive.count < 2 {
            finishGame()
            return
        }

        s.community = []
        s.street = .preflop
        s.revealed = false
        s.resultText = ""
        s.winnerIDs = []
        s.humanStart = s.players[0].chips
        s.dealer = next(after: s.dealer) { !s.players[$0].out }!
        s.deck = Card.fullDeck.shuffled()
        for _ in 0..<2 {
            for i in alive { s.players[i].hole.append(s.deck.removeLast()) }
        }

        let k = s.handNumber - Self.noBlindHands
        let sb = k >= 1 ? 4 + k : 0
        let bb = k >= 1 ? sb + 5 : 0
        s.smallBlind = sb
        s.bigBlind = bb
        s.minRaise = s.minBet
        s.currentBet = 0

        if bb > 0 {
            let sbi = alive.count == 2 ? s.dealer : next(after: s.dealer) { !s.players[$0].out }!
            let bbi = next(after: sbi) { !s.players[$0].out }!
            pay(&s.players[sbi], sb)
            s.players[sbi].lastAction = "SB \(s.players[sbi].bet)"
            pay(&s.players[bbi], bb)
            s.players[bbi].lastAction = "BB \(s.players[bbi].bet)"
            s.currentBet = max(s.players[sbi].bet, s.players[bbi].bet)
            s.current = next(after: bbi) { canAct($0) } ?? bbi
        } else {
            s.current = next(after: s.dealer) { canAct($0) } ?? s.dealer
        }
        s.phase = .playing
        Feedback.deal()
        proceed()
    }

    func proceed() {
        task?.cancel()
        guard inGame, s.phase == .playing else {
            persist()
            refreshAdvice()
            return
        }
        let live = s.players.indices.filter { !s.players[$0].folded }
        if live.count == 1 {
            finishHand(showdown: false)
            return
        }
        let actors = s.players.indices.filter { canAct($0) }
        let need = actors.filter {
            s.players[$0].bet != s.currentBet || (!s.players[$0].acted && actors.count > 1)
        }
        if need.isEmpty {
            advanceStreet()
            return
        }
        let n = s.players.count
        for off in 0..<n {
            let j = (s.current + off) % n
            if need.contains(j) { s.current = j; break }
        }
        persist()
        refreshAdvice()
        if s.players[s.current].isHuman {
            Feedback.yourTurn()
        } else {
            schedule(Double.random(in: 0.8...1.4)) { [weak self] in self?.aiAct() }
        }
    }

    private func advanceStreet() {
        for i in s.players.indices {
            s.players[i].bet = 0
            s.players[i].acted = false
            if !s.players[i].folded && !s.players[i].allIn { s.players[i].lastAction = "" }
        }
        s.currentBet = 0
        s.minRaise = s.minBet
        switch s.street {
        case .preflop: deal(3); s.street = .flop
        case .flop: deal(1); s.street = .turn
        case .turn: deal(1); s.street = .river
        default:
            s.street = .showdown
            s.revealed = true
            finishHand(showdown: true)
            return
        }
        Feedback.deal()
        s.current = next(after: s.dealer) { canAct($0) } ?? s.dealer
        refreshAdvice()
        persist()
        schedule(0.9) { [weak self] in self?.proceed() }
    }

    private func finishHand(showdown: Bool) {
        let live = s.players.indices.filter { !s.players[$0].folded }
        var scores: [Int: Int] = [:]
        if showdown {
            for i in live { scores[i] = Poker.evaluate(s.players[i].hole + s.community) }
        }
        let potTotal = s.pot
        var winnings: [Int: Int] = [:]
        var prev = 0
        for level in Set(s.players.map { $0.total }.filter { $0 > 0 }).sorted() {
            let contributors = s.players.indices.filter { s.players[$0].total > prev }
            let amount = contributors.reduce(0) { $0 + min(s.players[$1].total, level) - prev }
            var eligible = contributors.filter { !s.players[$0].folded }
            if eligible.isEmpty { eligible = live }
            prev = level
            var winners = eligible
            if showdown {
                let best = eligible.compactMap { scores[$0] }.max() ?? 0
                winners = eligible.filter { scores[$0] == best }
            }
            let share = amount / winners.count
            let rem = amount - share * winners.count
            for (k, w) in winners.enumerated() {
                winnings[w, default: 0] += share + (k < rem ? 1 : 0)
            }
        }

        var parts: [String] = []
        for (w, amount) in winnings.sorted(by: { $0.key < $1.key }) where amount > 0 {
            s.players[w].chips += amount
            s.players[w].lastAction = "Wins \(amount)"
            let hand = showdown ? " (\(Poker.name(scores[w] ?? 0)))" : ""
            parts.append("\(s.players[w].name) wins \(amount)\(hand)")
        }
        s.winnerIDs = winnings.filter { $0.value > 0 }.map { $0.key }
        s.resultText = parts.joined(separator: "\n")
        s.phase = .handOver

        // Stats & history
        let me = s.players[0]
        let humanWon = (winnings[0] ?? 0) > 0
        stats.handsPlayed += 1
        if humanWon {
            stats.handsWon += 1
            stats.biggestPot = max(stats.biggestPot, potTotal)
        }
        var myName = "Folded"
        if !me.folded && showdown, let sc = scores[0] {
            myName = Poker.name(sc)
            stats.bestHandCategory = max(stats.bestHandCategory, Poker.category(sc))
        } else if !me.folded {
            myName = "Won uncontested"
        }
        history.insert(HandRecord(handNumber: s.handNumber, hole: me.hole, board: s.community,
                                  summary: s.resultText.replacingOccurrences(of: "\n", with: "; "),
                                  handName: myName, pot: potTotal, delta: me.chips - s.humanStart), at: 0)
        if history.count > 200 { history.removeLast(history.count - 200) }
        Store.save(history, key: "history")
        Store.save(stats, key: "stats")

        humanWon ? Feedback.win() : Feedback.lose()
        persist()
        refreshAdvice()
    }

    private func finishGame() {
        let alive = s.players.filter { !$0.out }
        let won = !s.players[0].out && alive.count == 1
        s.phase = .gameOver
        s.resultText = won ? "You won the tournament!" : "You're out of chips. Game over."
        if won { stats.gamesWon += 1 }
        Store.save(stats, key: "stats")
        won ? Feedback.win() : Feedback.lose()
        persist()
        refreshAdvice()
    }

    // MARK: - Actions

    enum Action { case fold, call, raise(to: Int) }

    func humanFold() { if isHumanTurn { apply(.fold) } }
    func humanCall() { if isHumanTurn { apply(.call) } }
    func humanRaise(to: Int) { if isHumanTurn { apply(.raise(to: to)) } }

    private func aiAct() {
        guard inGame, s.phase == .playing, !s.players[s.current].isHuman else { return }
        let i = s.current
        let ctx = context(for: i)
        let d = s.settings.difficulty
        var e = Poker.equity(hole: s.players[i].hole, board: s.community,
                             opponents: ctx.opponents, sims: 80 + d * 50)
        e += Double.random(in: -1...1) * Double(10 - d) * 0.03
        switch Strategy.decide(equity: e, ctx: ctx, style: s.players[i].personality.style) {
        case .fold: apply(.fold)
        case .call: apply(.call)
        case .raise(let to): apply(.raise(to: to))
        }
    }

    private func apply(_ action: Action) {
        let i = s.current
        var p = s.players[i]
        var reopen = false
        var action = action
        if case .raise(let to) = action, min(to, p.bet + p.chips) <= s.currentBet { action = .call }

        switch action {
        case .fold:
            p.folded = true
            p.lastAction = "Fold"
            Feedback.fold()
        case .call:
            let amt = min(max(0, s.currentBet - p.bet), p.chips)
            pay(&p, amt)
            p.lastAction = amt == 0 ? "Check" : (p.allIn ? "All-in \(p.bet)" : "Call \(amt)")
            if amt > 0 { Feedback.chips() }
        case .raise(let to):
            let target = min(to, p.bet + p.chips)
            let before = s.currentBet
            pay(&p, target - p.bet)
            let size = p.bet - s.currentBet
            if size >= s.minRaise {
                s.minRaise = size
                reopen = true
            }
            s.currentBet = p.bet
            p.lastAction = p.allIn ? "All-in \(p.bet)" : (before == 0 ? "Bet \(p.bet)" : "Raise to \(p.bet)")
            Feedback.chips()
        }
        p.acted = true
        s.players[i] = p
        if reopen {
            for j in s.players.indices where j != i && canAct(j) { s.players[j].acted = false }
        }
        s.current = (i + 1) % s.players.count
        proceed()
    }

    // MARK: - Assistant

    func refreshAdvice() {
        guard inGame, s.phase != .gameOver, let me = s.players.first, !me.out, me.hole.count == 2 else {
            advice = nil
            return
        }
        let opp = s.players.indices.filter { $0 != 0 && !s.players[$0].folded }.count
        let eq = Poker.equity(hole: me.hole, board: s.community, opponents: max(opp, 1), sims: 1000)
        let name = s.community.isEmpty
            ? Poker.describePreflop(me.hole)
            : Poker.name(Poker.evaluate(me.hole + s.community))
        let ratio = eq / (1.0 / Double(opp + 1))
        let strength = ratio > 2.2 ? "Monster" : ratio > 1.6 ? "Strong" : ratio > 1.15 ? "Decent" : ratio > 0.8 ? "Marginal" : "Weak"
        let ctx = context(for: 0)
        var a = Advice(handName: name, strength: strength, equity: eq, fairShare: ctx.fairShare,
                       opponents: opp, potOdds: ctx.toCall > 0 ? ctx.potOdds : nil,
                       outs: (s.community.count == 3 || s.community.count == 4) ? Poker.outs(hole: me.hole, board: s.community) : nil)

        if isHumanTurn {
            let pct = Int((eq * 100).rounded())
            let fair = Int((ctx.fairShare * 100).rounded())
            switch Strategy.decide(equity: eq, ctx: ctx, style: Strategy.advisorStyle, roll: 1) {
            case .raise(let to):
                let verb = s.currentBet == 0 ? "Bet" : "Raise to"
                a.recommendation = .init(
                    title: "\(verb) \(to)",
                    explanation: "Win chance \(pct)% is well above the \(fair)% fair share against \(opp) opponent(s). Bet for value.",
                    kind: .raise)
            case .call:
                if ctx.toCall == 0 {
                    a.recommendation = .init(
                        title: "Check",
                        explanation: "Nothing to call and \(pct)% win chance is not strong enough to bet. Take the free card.",
                        kind: .call)
                } else {
                    a.recommendation = .init(
                        title: "Call \(ctx.toCall)",
                        explanation: "Win chance \(pct)% beats the \(Int((ctx.potOdds * 100).rounded()))% pot odds needed to call \(ctx.toCall).",
                        kind: .call)
                }
            case .fold:
                a.recommendation = .init(
                    title: "Fold",
                    explanation: "Win chance \(pct)% is below the \(Int((ctx.potOdds * 100).rounded()))% needed to call \(ctx.toCall). Save your chips.",
                    kind: .fold)
            }
        }
        advice = a
    }
}
