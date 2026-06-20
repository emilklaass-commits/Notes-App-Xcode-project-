import Foundation
import SwiftData

@Model
final class Exam {
    var id: UUID = UUID()
    var name: String = ""
    var date: Date = Date()
    var syllabusTopics: String = ""
    var dateCreated: Date = Date()

    init(
        name: String = "",
        date: Date = Calendar.current.startOfDay(for: Date().addingTimeInterval(60 * 60 * 24 * 7)),
        syllabusTopics: String = ""
    ) {
        self.id = UUID()
        self.name = name
        self.date = date
        self.syllabusTopics = syllabusTopics
        self.dateCreated = Calendar.current.startOfDay(for: Date())
    }

    var daysRemaining: Int {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let startOfTarget = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfTarget).day ?? 0
    }

    var progressFraction: Double {
        let totalDays = max(1, Calendar.current.dateComponents([.day], from: dateCreated, to: date).day ?? 1)
        let elapsedDays = totalDays - daysRemaining
        return min(1, max(0, Double(elapsedDays) / Double(totalDays)))
    }
}

@Model
final class StudyBlock {
    var dayNumber: Int = 1
    var daySummary: String = ""
    var subject: String = ""
    var focus: String = ""
    var durationMinutes: Int = 0
    var orderIndex: Int = 0
    var generatedAt: Date = Date()

    init(
        dayNumber: Int,
        daySummary: String,
        subject: String,
        focus: String,
        durationMinutes: Int,
        orderIndex: Int,
        generatedAt: Date = Date()
    ) {
        self.dayNumber = dayNumber
        self.daySummary = daySummary
        self.subject = subject
        self.focus = focus
        self.durationMinutes = durationMinutes
        self.orderIndex = orderIndex
        self.generatedAt = generatedAt
    }
}

@Model
final class FocusSession {
    var startedAt: Date = Date()
    var completedAt: Date = Date()
    var focusMinutes: Int = 25
    var subjectName: String?

    init(
        startedAt: Date,
        completedAt: Date,
        focusMinutes: Int,
        subjectName: String? = nil
    ) {
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.focusMinutes = focusMinutes
        self.subjectName = subjectName
    }
}

@Model
final class CheckIn {
    var roleRaw: String = "user"
    var text: String = ""
    var timestamp: Date = Date()

    init(role: Role, text: String, timestamp: Date = Date()) {
        self.roleRaw = role.rawValue
        self.text = text
        self.timestamp = timestamp
    }

    enum Role: String {
        case user
        case coach
    }

    var role: Role {
        get { Role(rawValue: roleRaw) ?? .user }
        set { roleRaw = newValue.rawValue }
    }
}

@Model
final class Reminder {
    var id: UUID = UUID()
    var title: String = ""
    var isCompleted: Bool = false
    var createdAt: Date = Date()

    init(title: String = "", isCompleted: Bool = false) {
        self.id = UUID()
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = Date()
    }
}
