//
//  Persistence.swift
//  Goa-Poker
//
//  Saved game, statistics, hand history, sound and haptics.
//

import Foundation
import UIKit
import AudioToolbox

struct HandRecord: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var handNumber: Int
    var hole: [Card]
    var board: [Card]
    var summary: String
    var handName: String
    var pot: Int
    var delta: Int
}

struct Stats: Codable {
    var gamesPlayed = 0
    var gamesWon = 0
    var handsPlayed = 0
    var handsWon = 0
    var biggestPot = 0
    var bestHandCategory = -1
}

enum Store {
    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func remove(_ key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

enum Feedback {
    private static var soundOn: Bool { UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true }
    private static var hapticsOn: Bool { UserDefaults.standard.object(forKey: "hapticsOn") as? Bool ?? true }

    private static func sound(_ id: SystemSoundID) { if soundOn { AudioServicesPlaySystemSound(id) } }

    static func deal() {
        sound(1104)
        if hapticsOn { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }

    static func chips() {
        sound(1306)
        if hapticsOn { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    }

    static func fold() {
        sound(1105)
        if hapticsOn { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    }

    static func yourTurn() {
        if hapticsOn { UISelectionFeedbackGenerator().selectionChanged() }
    }

    static func win() {
        sound(1025)
        if hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    static func lose() {
        if hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }
}
