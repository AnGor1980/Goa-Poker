//
//  Poker.swift
//  Goa-Poker
//
//  Cards, hand evaluation and equity simulation.
//

import Foundation

enum Suit: Int, Codable, CaseIterable {
    case clubs, diamonds, hearts, spades

    var symbol: String { ["♣", "♦", "♥", "♠"][rawValue] }
    var isRed: Bool { self == .diamonds || self == .hearts }
}

struct Card: Codable, Hashable, Identifiable {
    let rank: Int // 2...14 (14 = Ace)
    let suit: Suit

    var id: Int { suit.rawValue * 15 + rank }

    var rankText: String {
        switch rank {
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        case 14: return "A"
        default: return "\(rank)"
        }
    }

    static let fullDeck: [Card] = Suit.allCases.flatMap { suit in
        (2...14).map { Card(rank: $0, suit: suit) }
    }
}

enum Poker {
    static let names = ["High Card", "Pair", "Two Pair", "Three of a Kind", "Straight",
                        "Flush", "Full House", "Four of a Kind", "Straight Flush"]

    static func category(_ score: Int) -> Int { score >> 20 }
    static func name(_ score: Int) -> String { names[score >> 20] }

    private static func pack(_ cat: Int, _ ranks: [Int]) -> Int {
        var v = 0
        for i in 0..<5 {
            v = (v << 4) | (i < ranks.count ? ranks[i] : 0)
        }
        return (cat << 20) | v
    }

    private static func straightHigh(_ maskIn: Int) -> Int? {
        var mask = maskIn
        if mask & (1 << 14) != 0 { mask |= 1 << 1 }
        for high in stride(from: 14, through: 5, by: -1) {
            let need = 0b11111 << (high - 4)
            if mask & need == need { return high }
        }
        return nil
    }

    /// Scores 2...7 cards. Higher score = better hand.
    static func evaluate(_ cards: [Card]) -> Int {
        var counts = [Int](repeating: 0, count: 15)
        var suitCounts = [Int](repeating: 0, count: 4)
        var suitMasks = [Int](repeating: 0, count: 4)
        var mask = 0
        for c in cards {
            counts[c.rank] += 1
            suitCounts[c.suit.rawValue] += 1
            suitMasks[c.suit.rawValue] |= 1 << c.rank
            mask |= 1 << c.rank
        }

        let flushSuit = suitCounts.firstIndex(where: { $0 >= 5 })
        if let fs = flushSuit, let h = straightHigh(suitMasks[fs]) {
            return pack(8, [h])
        }

        var quads: [Int] = [], trips: [Int] = [], pairs: [Int] = []
        var all: [Int] = []
        for r in stride(from: 14, through: 2, by: -1) {
            if counts[r] > 0 { all.append(r) }
            switch counts[r] {
            case 4: quads.append(r)
            case 3: trips.append(r)
            case 2: pairs.append(r)
            default: break
            }
        }

        if let q = quads.first {
            let k = all.first(where: { $0 != q }) ?? 0
            return pack(7, [q, k])
        }
        if let t = trips.first, let p = (Array(trips.dropFirst()) + pairs).max() {
            return pack(6, [t, p])
        }
        if let fs = flushSuit {
            let fr = stride(from: 14, through: 2, by: -1).filter { suitMasks[fs] & (1 << $0) != 0 }
            return pack(5, fr)
        }
        if let h = straightHigh(mask) { return pack(4, [h]) }
        if let t = trips.first {
            let k = all.filter { $0 != t }.prefix(2)
            return pack(3, [t] + k)
        }
        if pairs.count >= 2 {
            let k = all.first(where: { $0 != pairs[0] && $0 != pairs[1] }) ?? 0
            return pack(2, [pairs[0], pairs[1], k])
        }
        if let p = pairs.first {
            let k = all.filter { $0 != p }.prefix(3)
            return pack(1, [p] + k)
        }
        return pack(0, all)
    }

    /// Probability of winning (ties count as split) against `opponents` random hands.
    static func equity(hole: [Card], board: [Card], opponents: Int, sims: Int) -> Double {
        guard opponents > 0, hole.count == 2 else { return 1 }
        let known = Set(hole + board)
        let remaining = Card.fullDeck.filter { !known.contains($0) }
        let boardNeeded = 5 - board.count
        let need = boardNeeded + 2 * opponents
        var total = 0.0
        for _ in 0..<sims {
            var deck = remaining
            for i in 0..<need {
                deck.swapAt(i, Int.random(in: i..<deck.count))
            }
            let fullBoard = board + deck[0..<boardNeeded]
            let mine = evaluate(hole + fullBoard)
            var ties = 1
            var lost = false
            for o in 0..<opponents {
                let start = boardNeeded + 2 * o
                let s = evaluate([deck[start], deck[start + 1]] + fullBoard)
                if s > mine { lost = true; break }
                if s == mine { ties += 1 }
            }
            if !lost { total += 1.0 / Double(ties) }
        }
        return total / Double(sims)
    }

    /// Number of unseen cards that would improve the hand category.
    static func outs(hole: [Card], board: [Card]) -> Int {
        guard board.count == 3 || board.count == 4 else { return 0 }
        let current = category(evaluate(hole + board))
        let known = Set(hole + board)
        return Card.fullDeck.filter { c in
            !known.contains(c) && category(evaluate(hole + board + [c])) > current
        }.count
    }

    static func describePreflop(_ hole: [Card]) -> String {
        guard hole.count == 2 else { return "" }
        let a = hole[0], b = hole[1]
        let hi = max(a.rank, b.rank), lo = min(a.rank, b.rank)
        func nm(_ r: Int) -> String { Card(rank: r, suit: .spades).rankText }
        if a.rank == b.rank { return "Pocket pair (\(nm(hi))s)" }
        let suited = a.suit == b.suit
        let gap = hi - lo
        var text = "\(nm(hi)) \(nm(lo))"
        if suited { text += " suited" }
        if gap == 1 { text += ", connected" } else if gap == 2 { text += ", one-gap" }
        return text
    }
}
