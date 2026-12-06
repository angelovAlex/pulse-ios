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
            PulseView()
        }
    }
}