//
//  CardView.swift
//  Goa-Poker
//

import SwiftUI

struct CardView: View {
    var card: Card?
    var faceUp: Bool = true
    var width: CGFloat = 50

    private var height: CGFloat { width * 1.4 }

    var body: some View {
        ZStack {
            front
                .rotation3DEffect(.degrees(faceUp ? 0 : -180), axis: (0, 1, 0))
                .opacity(faceUp ? 1 : 0)
            back
                .rotation3DEffect(.degrees(faceUp ? 180 : 0), axis: (0, 1, 0))
                .opacity(faceUp ? 0 : 1)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.35), radius: 2, x: 1, y: 2)
        .animation(.easeInOut(duration: 0.45), value: faceUp)
    }

    private var front: some View {
        let color: Color = (card?.suit.isRed ?? false) ? .red : .black
        return ZStack {
            RoundedRectangle(cornerRadius: width * 0.12).fill(.white)
            if let card {
                VStack(spacing: -width * 0.05) {
                    Text(card.rankText).font(.system(size: width * 0.46, weight: .bold, design: .rounded))
                    Text(card.suit.symbol).font(.system(size: width * 0.5))
                }
                .foregroundStyle(color)
            }
        }
    }

    private var back: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.12).fill(Color(red: 0.6, green: 0.1, blue: 0.15))
            RoundedRectangle(cornerRadius: width * 0.08)
                .strokeBorder(.white.opacity(0.8), lineWidth: 1.5)
                .padding(width * 0.07)
            Image(systemName: "suit.diamond.fill")
                .font(.system(size: width * 0.3))
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

struct EmptyCardSlot: View {
    var width: CGFloat = 50
    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.12)
            .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [4]))
            .frame(width: width, height: width * 1.4)
    }
}

struct Chip: View {
    var amount: Int
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(.yellow).frame(width: 12, height: 12)
                .overlay(Circle().strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [2])))
            Text("\(amount)").font(.caption.bold().monospacedDigit())
        }
    }
}
