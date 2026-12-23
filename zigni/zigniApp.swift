//
//  zigniApp.swift
//  zigni
//
//  Created by Irakli Tavberidze on 18/2/26.
//

import SwiftUI

@main
struct zigniApp: App {
    init() {
        BookService.shared.summaries = SynopsisService(token: RoseStudy.personalToken)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
