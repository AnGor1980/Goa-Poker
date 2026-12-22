//
//  ContentView.swift
//  AB100
//
//  Created by Andriy Gorshkov on 22.12.26.
//

import SwiftUI

struct ContentView: View {
    @Environment(GameEngine.self) private var engine

    var body: some View {
        if engine.inGame {
            GameView()
        } else {
            SetupView()
        }
    }
}

#Preview {
    ContentView().environment(GameEngine())
}
