//
//  PulseApp.swift
//  The app itself is thin on purpose: its real job is to BE the home of the
//  widget. Everything it shows, the widget shows too.
//

import SwiftUI

@main
struct PulseApp: App {
    var body: some Scene {
        WindowGroup {
            // A NavigationStack only so the + that adds a timed test has a
            // place to live; the content is still the mosaic.
            NavigationStack {
                PulseView()
                    .navigationTitle("Pulse")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}