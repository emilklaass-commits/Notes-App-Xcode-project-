//
//  Notes_AppApp.swift
//  Notes App
//
//  Created by Emil  on 08/05/2026.
//

import SwiftUI
import SwiftData

@main
struct Notes_AppApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [
            Exam.self,
            StudyBlock.self,
            FocusSession.self,
            CheckIn.self,
            Reminder.self
        ])
    }
}
