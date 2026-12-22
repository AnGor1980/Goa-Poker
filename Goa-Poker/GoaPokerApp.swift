//
//  GoaPokerApp.swift
//  Goa-Poker
//
//  Created by Andriy Gorshkov on 22.12.26.
//

import SwiftUI

@main
struct GoaPokerApp: App {
    @State private var engine = GameEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(engine)
                .preferredColorScheme(.dark)
                .task {
                    if ProcessInfo.processInfo.arguments.contains("-selftest") {
                        await SelfTest.run(engine: engine)
                    }
                }
        }
    }
}
