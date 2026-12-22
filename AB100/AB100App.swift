//
//  AB100App.swift
//  AB100
//
//  Created by Andriy Gorshkov on 22.12.26.
//

import SwiftUI

@main
struct AB100App: App {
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
