//
//  PulseApp.swift
//  The app itself is thin on purpose: its real job is to BE the home of the
//  widget. Everything it shows, the widget shows too.
//

import SwiftUI
import WidgetKit

@main
struct PulseApp: App {
    // The widget's own timeline is minutes away, so the moment the app comes
    // forward is the one place worth spending a reload on: that is when Alex
    // looks at the phone and expects the widget to agree with the screen.
    @Environment(\.scenePhase) private var phase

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
        .onChange(of: phase) { _, now in
            if now == .active { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}