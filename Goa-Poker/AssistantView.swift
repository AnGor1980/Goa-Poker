//
//  AssistantView.swift
//  Goa-Poker
//

import SwiftUI

struct AssistantView: View {
    let advice: Advice?
    let myTurn: Bool
    let folded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("Assistant", systemImage: "sparkles").font(.caption.bold()).foregroundStyle(.yellow)
                Spacer()
                if let a = advice {
                    Text("\(a.handName) · \(a.strength)").font(.caption.bold())
                }
            }
            if let a = advice {
                HStack(spacing: 8) {
                    ProgressView(value: a.equity).tint(color(a))
                    Text("Win \(Int((a.equity * 100).rounded()))%").font(.caption.bold().monospacedDigit())
                }
                HStack(spacing: 12) {
                    Text("vs \(a.opponents) opp. (fair \(Int((a.fairShare * 100).rounded()))%)")
                    if let po = a.potOdds { Text("Pot odds \(Int((po * 100).rounded()))%") }
                    if let o = a.outs { Text("Outs \(o)") }
                }
                .font(.caption2).opacity(0.85)

                if folded {
                    Text("You folded this hand.").font(.caption)
                } else if let r = a.recommendation, myTurn {
                    HStack(alignment: .top, spacing: 8) {
                        Text(r.title).font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(badge(r.kind)))
                        Text(r.explanation).font(.caption2).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Recommendation appears on your turn.").font(.caption2).opacity(0.7)
                }
            } else {
                Text("Waiting for the next hand…").font(.caption2).opacity(0.7)
            }
        }
        .foregroundStyle(.white)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.45)))
    }

    private func color(_ a: Advice) -> Color {
        let r = a.equity / a.fairShare
        return r > 1.6 ? .green : r > 1.0 ? .yellow : .red
    }

    private func badge(_ k: Advice.Recommendation.Kind) -> Color {
        switch k {
        case .fold: return .red
        case .call: return .blue
        case .raise: return .orange
        }
    }
}
