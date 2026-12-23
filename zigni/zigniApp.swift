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
        // Mostrar el texto original de Open Library sin activar el proveedor de traducción.
        _ = RoseStudy.testingAstra
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
