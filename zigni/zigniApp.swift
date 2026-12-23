//
//  zigniApp.swift
//  zigni
//
//  Created by Irakli Tavberidze on 18/2/26.
//

import SwiftUI

@main
struct zigniApp: App {
    #if DEBUG
    init() {
        _ = RoseStudy.testingGemini
    }
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
