//
//  SelfTest.swift
//  Goa-Poker
//
//  Launch with "-selftest" to run automated checks and exit.
//

import Foundation

@MainActor
enum SelfTest {
    private static func c(_ s: String) -> [Card] {
        s.split(separator: " ").map { t in
            let r: Int
            switch t.first! {
            case "T": r = 10
            case "J": r = 11
            case "Q": r = 12
            case "K": r = 13
            case "A": r = 14
            default: r = Int(String(t.first!))!
            }
            let suit: Suit = ["c": .clubs, "d": .diamonds, "h": .hearts, "s": .spades][t.last!]!
            return Card(rank: r, suit: suit)
        }
    }

    static func run(engine: GameEngine) async {
        var fails = 0
        func check(_ ok: Bool, _ msg: String) {
            if !ok { fails += 1; print("FAIL: \(msg)") }
        }

        // Evaluator
        let ev = { (s: String) in Poker.evaluate(c(s)) }
        check(Poker.category(ev("As Ks Qs Js Ts 2d 3c")) == 8, "royal/straight flush")
        check(Poker.category(ev("Ah 2d 3c 4s 5h 9d Kc")) == 4, "wheel straight")
        check(Poker.category(ev("9h 9d 9c 9s 5h 2d Kc")) == 7, "quads")
        check(Poker.category(ev("9h 9d 9c 5s 5h 2d Kc")) == 6, "full house")
        check(Poker.category(ev("9h 9d 9c 5s 5h 5d Kc")) == 6, "two trips = full house")
        check(Poker.category(ev("2h 7h 9h Jh Kh 3c 4d")) == 5, "flush")
        check(Poker.category(ev("2h 2d 9c 9s Kh 3c 3d")) == 2, "three pairs = two pair")
        check(Poker.category(ev("2h 4d 9c Js Kh 3c 7d")) == 0, "high card")
        check(ev("Ah Ad 9c 5s 4h 2d Kc") > ev("Kh Kd 9c 5s 4h 2d Ac"), "AA > KK")
        check(ev("Ah Kd 9c 5s 4h 2d 7c") > ev("Ah Qd 9c 5s 4h 2d 7c"), "kicker")
        check(ev("Ah 2d 3c 4s 5h 9d Kc") < ev("2h 3d 4c 5s 6h 9d Kc"), "wheel < 6-high straight")
        let aa = Poker.equity(hole: c("As Ah"), board: [], opponents: 1, sims: 4000)
        check(aa > 0.8 && aa < 0.88, "AA vs 1 equity ~0.85, got \(aa)")
        let seven = Poker.equity(hole: c("7c 2d"), board: [], opponents: 1, sims: 4000)
        check(seven > 0.3 && seven < 0.42, "72o equity ~0.35, got \(seven)")
        print("Evaluator checks done")

        // Full games
        GameEngine.speed = 0.005
        var totalHands = 0
        for (ai, diff) in [(1, 1), (3, 5), (8, 10), (5, 3)] {
            var settings = GameSettings()
            settings.aiCount = ai
            settings.difficulty = diff
            engine.newGame(settings)
            let expected = (ai + 1) * GameEngine.startingChips
            var hands = 0
            var ticks = 0
            while engine.s.phase != .gameOver && hands < 400 && ticks < 200_000 {
                ticks += 1
                try? await Task.sleep(for: .milliseconds(2))
                let s = engine.s
                let sum = s.players.reduce(0) { $0 + $1.chips + $1.total }
                // chips + pot must be conserved (total is the pot, chips already net of it)
                let conserved = s.phase == .handOver ? s.players.reduce(0) { $0 + $1.chips } : sum
                if conserved != expected { check(false, "chips not conserved: \(conserved) vs \(expected) (ai \(ai))"); break }
                switch s.phase {
                case .handOver:
                    hands += 1
                    engine.startHand()
                case .playing:
                    if engine.isHumanTurn {
                        let r = Int.random(in: 0..<40)
                        let ctx = engine.humanContext
                        if r == 0 { engine.humanFold() }
                        else if r < 3 && ctx.canRaise { engine.humanRaise(to: ctx.minTo + Int.random(in: 0...min(30, ctx.maxTo - ctx.minTo))) }
                        else { engine.humanCall() }
                    }
                default: break
                }
            }
            totalHands += hands
            check(engine.s.phase == .gameOver || hands >= 400, "game \(ai)/\(diff) stalled after \(hands) hands, ticks \(ticks), phase \(engine.s.phase)")
            print("Game ai=\(ai) diff=\(diff): hands=\(hands) phase=\(engine.s.phase) result=\(engine.s.resultText)")
        }
        print(fails == 0 ? "ALL TESTS PASSED (\(totalHands) hands)" : "\(fails) FAILURES")
        exit(fails == 0 ? 0 : 1)
    }
}
