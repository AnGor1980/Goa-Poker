//
//  Strategy.swift
//  Goa-Poker
//
//  Rule-based decision making shared by AI players and the assistant.
//

import Foundation

enum Personality: String, Codable, CaseIterable {
    case tight, loose, aggressive

    /// k: how far between "fair share" and 100% equity is needed to raise.
    var style: Strategy.Style {
        switch self {
        case .tight: return .init(k: 0.55, callMargin: 0.04, bluff: 0.02)
        case .loose: return .init(k: 0.38, callMargin: -0.04, bluff: 0.05)
        case .aggressive: return .init(k: 0.30, callMargin: 0.0, bluff: 0.12)
        }
    }
}

enum Decision {
    case fold, call, raise(to: Int)
}

enum Strategy {
    struct Style {
        var k: Double
        var callMargin: Double
        var bluff: Double
    }

    static let advisorStyle = Style(k: 0.42, callMargin: 0.0, bluff: 0)

    struct Context {
        var toCall: Int
        var pot: Int
        var chips: Int
        var bet: Int
        var currentBet: Int
        var minRaise: Int
        var opponents: Int

        var minTo: Int { min(currentBet + minRaise, maxTo) }
        var maxTo: Int { bet + chips }
        var canRaise: Bool { maxTo > currentBet && chips > toCall }
        var potOdds: Double { toCall > 0 ? Double(toCall) / Double(pot + toCall) : 0 }
        var fairShare: Double { 1.0 / Double(opponents + 1) }
    }

    static func raiseThreshold(_ ctx: Context, _ style: Style) -> Double {
        let base = ctx.fairShare
        return base + (1 - base) * style.k
    }

    static func decide(equity e: Double, ctx: Context, style: Style, roll: Double = Double.random(in: 0..<1)) -> Decision {
        let raiseT = raiseThreshold(ctx, style)

        func raise(strong: Bool) -> Decision {
            guard ctx.canRaise else { return .call }
            let size = Int(Double(ctx.pot + ctx.toCall) * (strong ? 0.9 : 0.55))
            var to = ctx.currentBet + max(ctx.minRaise, size)
            to = min(max(to, ctx.minTo), ctx.maxTo)
            return .raise(to: to)
        }

        if ctx.toCall == 0 {
            if e > raiseT { return raise(strong: e > raiseT + 0.2) }
            if roll < style.bluff { return raise(strong: false) }
            return .call
        }
        if e > raiseT + 0.12 { return raise(strong: e > raiseT + 0.3) }
        if e > ctx.potOdds + style.callMargin { return .call }
        if roll < style.bluff * 0.4 { return raise(strong: false) }
        return .fold
    }
}
