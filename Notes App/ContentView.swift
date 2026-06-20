import SwiftUI
import SwiftData
import FoundationModels
import PDFKit
import UniformTypeIdentifiers

// MARK: - Theme
extension Color {
    static let appAccent = Color(red: 0.34, green: 0.27, blue: 0.84)
}

// MARK: - App Background
struct AppBackground: View {
    @State private var animate = false
    
    var body: some View {
        ZStack {
            Color(white: 0.97)
            
            // Coral / orange-red — top right
            Ellipse()
                .fill(Color(red: 1.00, green: 0.42, blue: 0.30))
                .frame(width: 380, height: 380)
                .blur(radius: 80)
                .opacity(0.42)
                .offset(x: animate ? 145 : 130, y: animate ? -395 : -380)
                .animation(.easeInOut(duration: 7).repeatForever(autoreverses: true), value: animate)
            
            // Blue — bottom left
            Ellipse()
                .fill(Color(red: 0.20, green: 0.42, blue: 1.00))
                .frame(width: 360, height: 360)
                .blur(radius: 80)
                .opacity(0.40)
                .offset(x: animate ? -160 : -145, y: animate ? 345 : 360)
                .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: animate)
            
            // Purple / violet — bottom center-right
            Ellipse()
                .fill(Color(red: 0.55, green: 0.40, blue: 0.95))
                .frame(width: 400, height: 400)
                .blur(radius: 80)
                .opacity(0.43)
                .offset(x: animate ? 75 : 60, y: animate ? 405 : 390)
                .animation(.easeInOut(duration: 6).repeatForever(autoreverses: true), value: animate)
        }
        .ignoresSafeArea()
        .onAppear { animate = true }
    }
}

// MARK: - Root Tabs
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                TempusListView()
            }
            Tab("Plan", systemImage: "sparkles") {
                PlanView()
            }
            Tab("Focus", systemImage: "timer") {
                FocusView()
            }
            Tab("Coach", systemImage: "bubble.left.and.text.bubble.right.fill") {
                CoachView()
            }
        }
        .tint(.appAccent)
        .preferredColorScheme(.light)
    }
}

// MARK: - Main List View
struct TempusListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exam.date) private var exams: [Exam]
    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]
    @Query private var focusSessions: [FocusSession]
    
    @State private var countdownSheet: CountdownSheetRoute?
    @State private var isPresentingPDFPicker = false
    @State private var importedSyllabus: ImportedSyllabus?
    @State private var importError: String?
    @FocusState private var focusedReminderID: UUID?
    
    private var sessionsToday: Int {
        focusSessions.filter { Calendar.current.isDateInToday($0.completedAt) }.count
    }
    
    private var nextExamDays: Int? {
        exams.map(\.daysRemaining).filter { $0 >= 0 }.min()
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24, pinnedViews: []) {
                    GreetingHeader(name: "Emil")
                    
                    StatsStrip(
                        sessionsCompleted: sessionsToday,
                        daysUntilNextExam: nextExamDays
                    )
                    
                    if !exams.isEmpty {
                        SectionHeader("Exam Countdowns")
                        VStack(spacing: 12) {
                            ForEach(exams) { exam in
                                Button {
                                    countdownSheet = .edit(exam)
                                } label: {
                                    CountdownCardView(exam: exam)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    
                    if !reminders.isEmpty {
                        SectionHeader("Reminders")
                        VStack(spacing: 8) {
                            ForEach(reminders) { reminder in
                                ReminderRow(
                                    reminder: reminder,
                                    isFocused: $focusedReminderID,
                                    onDelete: { modelContext.delete(reminder) }
                                )
                            }
                        }
                    }
                    
                    if exams.isEmpty && reminders.isEmpty {
                        EmptyStateView()
                            .padding(.top, 24)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(AppBackground())
            .scrollContentBackground(.hidden)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text("") }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            let new = Reminder()
                            modelContext.insert(new)
                            focusedReminderID = new.id
                        } label: {
                            Label("New Reminder", systemImage: "checkmark.circle")
                        }
                        Button {
                            countdownSheet = .new
                        } label: {
                            Label("New Exam Countdown", systemImage: "calendar.badge.clock")
                        }
                        Button {
                            isPresentingPDFPicker = true
                        } label: {
                            Label("Import Syllabus PDF", systemImage: "doc.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.appAccent)
                    }
                }
            }
            .sheet(item: $countdownSheet) { route in
                CountdownEditorView(mode: route)
            }
            .sheet(item: $importedSyllabus) { imported in
                SyllabusAssignSheet(imported: imported)
            }
            .fileImporter(
                isPresented: $isPresentingPDFPicker,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { handlePDF(at: url) }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
            .alert("Import Failed", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            ), presenting: importError) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
        }
    }
    
    private func handlePDF(at url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        
        guard let pdf = PDFDocument(url: url) else {
            importError = "Could not open this PDF."
            return
        }
        let raw = pdf.string ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            importError = "No readable text was found in this PDF. It may be a scanned image."
            return
        }
        importedSyllabus = ImportedSyllabus(extractedText: trimmed, fileName: url.lastPathComponent)
    }
}

// MARK: - Greeting Header
struct GreetingHeader: View {
    let name: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting)
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(.primary)
            Text(today)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let prefix: String
        switch hour {
        case 5..<12: prefix = "Good morning"
        case 12..<17: prefix = "Good afternoon"
        case 17..<22: prefix = "Good evening"
        default: prefix = "Good night"
        }
        return "\(prefix), \(name)"
    }
    
    private var today: String {
        Date().formatted(.dateTime.weekday(.wide).month(.wide).day())
    }
}

// MARK: - Stats Strip
struct StatsStrip: View {
    let sessionsCompleted: Int
    let daysUntilNextExam: Int?
    
    var body: some View {
        HStack(spacing: 12) {
            StatCard(
                icon: "checkmark.seal.fill",
                value: "\(sessionsCompleted)",
                label: sessionsCompleted == 1 ? "session today" : "sessions today"
            )
            StatCard(
                icon: "calendar.badge.clock",
                value: daysUntilNextExam.map { "\($0)" } ?? "—",
                label: daysUntilNextExam == nil ? "no exams set" : (daysUntilNextExam == 1 ? "day to next exam" : "days to next exam")
            )
        }
    }
}

struct StatCard: View {
    let icon: String
    let value: String
    let label: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.callout.weight(.semibold))
                .foregroundColor(.appAccent)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.appAccent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.title3.weight(.bold))
                    .foregroundColor(.primary)
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

// MARK: - Section Header
struct SectionHeader: View {
    let title: String
    
    init(_ title: String) { self.title = title }
    
    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.2)
            .foregroundColor(.secondary)
            .padding(.top, 4)
            .padding(.leading, 4)
    }
}

// MARK: - Reminder Row
struct ReminderRow: View {
    @Bindable var reminder: Reminder
    var isFocused: FocusState<UUID?>.Binding
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Button {
                reminder.isCompleted.toggle()
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(reminder.isCompleted ? .appAccent : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            
            TextField("New Reminder", text: $reminder.title)
                .focused(isFocused, equals: reminder.id)
                .strikethrough(reminder.isCompleted, color: .secondary)
                .foregroundColor(reminder.isCompleted ? .secondary : .primary)
            
            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }
}

// MARK: - Empty State
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title)
                .foregroundColor(.appAccent.opacity(0.7))
            Text("Tap + to add your first exam or reminder")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

// MARK: - Countdown Card
struct CountdownCardView: View {
    let exam: Exam
    
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(exam.name.isEmpty ? "Untitled Exam" : exam.name)
                    .font(.title3.weight(.bold))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(exam.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Text(daysLabel.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(1)
                    .foregroundColor(exam.daysRemaining < 0 ? .red : .appAccent)
            }
            Spacer(minLength: 8)
            ZStack {
                Circle()
                    .stroke(Color.appAccent.opacity(0.15), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: exam.progressFraction)
                    .stroke(Color.appAccent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(abs(exam.daysRemaining))")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(exam.daysRemaining < 0 ? .red : .primary)
                    Text(exam.daysRemaining == 1 || exam.daysRemaining == -1 ? "day" : "days")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 76, height: 76)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .contentShape(Rectangle())
    }
    
    private var daysLabel: String {
        let d = exam.daysRemaining
        if d == 0 { return "today" }
        if d < 0 { return d == -1 ? "1 day ago" : "\(abs(d)) days ago" }
        return d == 1 ? "1 day left" : "\(d) days left"
    }
}

// MARK: - Countdown Sheet Route
enum CountdownSheetRoute: Identifiable {
    case new
    case edit(Exam)
    
    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let exam): return exam.id.uuidString
        }
    }
}

// MARK: - Countdown Editor
struct CountdownEditorView: View {
    let mode: CountdownSheetRoute
    
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    
    @State private var name: String
    @State private var date: Date
    @State private var syllabusTopics: String
    @State private var dateCreated: Date
    
    private let editingExam: Exam?
    
    init(mode: CountdownSheetRoute) {
        self.mode = mode
        switch mode {
        case .new:
            _name = State(initialValue: "")
            _date = State(initialValue: Calendar.current.startOfDay(for: Date().addingTimeInterval(60 * 60 * 24 * 7)))
            _syllabusTopics = State(initialValue: "")
            _dateCreated = State(initialValue: Calendar.current.startOfDay(for: Date()))
            self.editingExam = nil
        case .edit(let exam):
            _name = State(initialValue: exam.name)
            _date = State(initialValue: exam.date)
            _syllabusTopics = State(initialValue: exam.syllabusTopics)
            _dateCreated = State(initialValue: exam.dateCreated)
            self.editingExam = exam
        }
    }
    
    private var titleText: String {
        switch mode {
        case .new: return "New Exam"
        case .edit: return "Edit Exam"
        }
    }
    
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }
    
    private var daysRemaining: Int {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let startOfTarget = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfTarget).day ?? 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Subject") {
                    TextField("e.g. Math Final", text: $name)
                }
                Section("Exam Date") {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
                Section("Syllabus Topics") {
                    TextField(
                        "Paste your syllabus topics here (optional)",
                        text: $syllabusTopics,
                        axis: .vertical
                    )
                    .lineLimit(6...20)
                }
                Section {
                    HStack {
                        Text("Days Remaining")
                        Spacer()
                        Text("\(abs(daysRemaining))")
                            .font(.headline)
                            .foregroundColor(daysRemaining < 0 ? .red : .appAccent)
                    }
                }
            }
            .navigationTitle(titleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
    
    private func save() {
        if let exam = editingExam {
            exam.name = name
            exam.date = date
            exam.syllabusTopics = syllabusTopics
        } else {
            let new = Exam(name: name, date: date, syllabusTopics: syllabusTopics)
            modelContext.insert(new)
        }
    }
}

// MARK: - Syllabus Import
struct ImportedSyllabus: Identifiable {
    let id = UUID()
    let extractedText: String
    let fileName: String
}

struct SyllabusAssignSheet: View {
    let imported: ImportedSyllabus
    
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exam.date) private var exams: [Exam]
    
    @State private var selectedExamID: UUID?
    @State private var replaceExisting = false
    
    var body: some View {
        NavigationStack {
            Form {
                Section("File") {
                    HStack {
                        Image(systemName: "doc.fill")
                            .foregroundColor(.appAccent)
                        Text(imported.fileName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                
                Section("Attach to Exam") {
                    if exams.isEmpty {
                        Text("No exams yet. Add an exam first, then import a syllabus.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    } else {
                        Picker("Exam", selection: $selectedExamID) {
                            Text("Choose…").tag(UUID?.none)
                            ForEach(exams) { exam in
                                Text(exam.name.isEmpty ? "Untitled Exam" : exam.name)
                                    .tag(Optional(exam.id))
                            }
                        }
                        if let id = selectedExamID,
                           let exam = exams.first(where: { $0.id == id }),
                           !exam.syllabusTopics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Toggle("Replace existing syllabus", isOn: $replaceExisting)
                        }
                    }
                }
                
                Section("Extracted Text Preview") {
                    Text(previewText)
                        .font(.footnote.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(20)
                }
            }
            .navigationTitle("Import Syllabus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Attach") {
                        attach()
                        dismiss()
                    }
                    .disabled(selectedExamID == nil)
                }
            }
        }
    }
    
    private var previewText: String {
        let limit = 600
        if imported.extractedText.count <= limit { return imported.extractedText }
        return String(imported.extractedText.prefix(limit)) + "…"
    }
    
    private func attach() {
        guard let id = selectedExamID,
              let exam = exams.first(where: { $0.id == id }) else { return }
        let existing = exam.syllabusTopics.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.isEmpty || replaceExisting {
            exam.syllabusTopics = imported.extractedText
        } else {
            exam.syllabusTopics = existing + "\n\n" + imported.extractedText
        }
    }
}

// MARK: - Pomodoro Timer
@Observable
class PomodoroTimer {
    enum Mode {
        case focus, rest
        
        var title: String {
            switch self {
            case .focus: return "Focus"
            case .rest: return "Break"
            }
        }
        
        var tint: Color {
            switch self {
            case .focus: return .appAccent
            case .rest: return .green
            }
        }
    }
    
    static let minMinutes: Int = 1
    static let maxMinutes: Int = 120
    
    var focusMinutes: Int = 25
    var restMinutes: Int = 5
    
    var mode: Mode = .focus
    var remainingSeconds: Int = 25 * 60
    var isRunning: Bool = false
    
    private var task: Task<Void, Never>?
    
    var focusDuration: Int { focusMinutes * 60 }
    var restDuration: Int { restMinutes * 60 }
    
    var totalDuration: Int {
        switch mode {
        case .focus: return focusDuration
        case .rest: return restDuration
        }
    }
    
    func setFocusMinutes(_ value: Int) {
        let clamped = max(Self.minMinutes, min(Self.maxMinutes, value))
        focusMinutes = clamped
        if !isRunning && mode == .focus {
            remainingSeconds = focusDuration
        }
    }
    
    func setRestMinutes(_ value: Int) {
        let clamped = max(Self.minMinutes, min(Self.maxMinutes, value))
        restMinutes = clamped
        if !isRunning && mode == .rest {
            remainingSeconds = restDuration
        }
    }
    
    var progress: Double {
        guard totalDuration > 0 else { return 0 }
        return 1.0 - Double(remainingSeconds) / Double(totalDuration)
    }
    
    var formattedTime: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    func start() {
        guard !isRunning else { return }
        isRunning = true
        task?.cancel()
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self?.tick()
            }
        }
    }
    
    func pause() {
        isRunning = false
        task?.cancel()
        task = nil
    }
    
    func reset() {
        pause()
        mode = .focus
        remainingSeconds = focusDuration
    }
    
    @MainActor
    private func tick() {
        if remainingSeconds > 1 {
            remainingSeconds -= 1
        } else {
            switch mode {
            case .focus:
                mode = .rest
                remainingSeconds = restDuration
            case .rest:
                mode = .focus
                remainingSeconds = focusDuration
            }
        }
    }
}

// MARK: - Focus View
struct FocusView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exam.date) private var exams: [Exam]
    
    @State private var timer = PomodoroTimer()
    @State private var selectedSubjectID: UUID?
    @State private var currentSessionStart: Date?
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                subjectPicker
                
                durationSettings
                
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 16)
                    
                    Circle()
                        .trim(from: 0, to: timer.progress)
                        .stroke(timer.mode.tint, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.5), value: timer.progress)
                    
                    VStack(spacing: 8) {
                        Text(timer.mode.title.uppercased())
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(timer.mode.tint)
                            .tracking(2)
                        Text(timer.formattedTime)
                            .font(.system(size: 56, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.primary)
                    }
                }
                .frame(width: 260, height: 260)
                .padding(.vertical, 8)
                
                controls
                
                Spacer()
            }
            .padding()
            .background(AppBackground())
            .navigationTitle("Focus")
            .onChange(of: timer.isRunning) { _, isRunning in
                if isRunning && currentSessionStart == nil {
                    currentSessionStart = Date()
                }
            }
            .onChange(of: timer.mode) { oldValue, newValue in
                if oldValue == .focus && newValue == .rest {
                    let session = FocusSession(
                        startedAt: currentSessionStart ?? Date(),
                        completedAt: Date(),
                        focusMinutes: timer.focusMinutes,
                        subjectName: selectedSubjectStoredName
                    )
                    modelContext.insert(session)
                    currentSessionStart = nil
                }
            }
        }
    }
    
    private var durationSettings: some View {
        HStack(spacing: 12) {
            DurationStepper(
                label: "Focus",
                minutes: timer.focusMinutes,
                tint: .appAccent,
                isDisabled: timer.isRunning,
                onDecrement: { timer.setFocusMinutes(timer.focusMinutes - 5) },
                onIncrement: { timer.setFocusMinutes(timer.focusMinutes + 5) }
            )
            DurationStepper(
                label: "Break",
                minutes: timer.restMinutes,
                tint: .green,
                isDisabled: timer.isRunning,
                onDecrement: { timer.setRestMinutes(timer.restMinutes - 1) },
                onIncrement: { timer.setRestMinutes(timer.restMinutes + 1) }
            )
        }
    }
    
    @ViewBuilder
    private var subjectPicker: some View {
        if exams.isEmpty {
            Text("Add an exam in Tempus to study for a subject")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        } else {
            Menu {
                Button("None") { selectedSubjectID = nil }
                ForEach(exams) { exam in
                    Button(exam.name.isEmpty ? "Untitled Exam" : exam.name) {
                        selectedSubjectID = exam.id
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "book.closed")
                    Text(selectedSubjectName)
                        .fontWeight(.medium)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
        }
    }
    
    private var selectedSubjectName: String {
        guard let id = selectedSubjectID,
              let exam = exams.first(where: { $0.id == id }) else {
            return "Choose Subject"
        }
        return exam.name.isEmpty ? "Untitled Exam" : exam.name
    }
    
    private var selectedSubjectStoredName: String? {
        guard let id = selectedSubjectID,
              let exam = exams.first(where: { $0.id == id }),
              !exam.name.isEmpty else {
            return nil
        }
        return exam.name
    }
    
    private var controls: some View {
        HStack(spacing: 24) {
            Button {
                timer.reset()
                currentSessionStart = nil
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.title2)
                    .foregroundColor(.primary)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Color.secondary.opacity(0.15)))
            }
            
            Button {
                if timer.isRunning {
                    timer.pause()
                } else {
                    timer.start()
                }
            } label: {
                Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                    .font(.largeTitle)
                    .foregroundColor(.white)
                    .frame(width: 80, height: 80)
                    .background(Circle().fill(timer.mode.tint))
            }
        }
    }
}

// MARK: - Duration Stepper
struct DurationStepper: View {
    let label: String
    let minutes: Int
    let tint: Color
    let isDisabled: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void
    
    var body: some View {
        VStack(spacing: 6) {
            Text(label.uppercased())
                .font(.caption2)
                .fontWeight(.semibold)
                .tracking(1.5)
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button(action: onDecrement) {
                    Image(systemName: "minus")
                        .font(.callout.weight(.semibold))
                        .foregroundColor(tint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tint.opacity(0.15)))
                }
                .buttonStyle(.plain)
                
                VStack(spacing: 0) {
                    Text("\(minutes)")
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                    Text("min")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .frame(minWidth: 44)
                
                Button(action: onIncrement) {
                    Image(systemName: "plus")
                        .font(.callout.weight(.semibold))
                        .foregroundColor(tint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tint.opacity(0.15)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.secondary.opacity(0.08)))
        .opacity(isDisabled ? 0.4 : 1.0)
        .disabled(isDisabled)
    }
}

// MARK: - Coach
struct CoachView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \CheckIn.timestamp) private var checkIns: [CheckIn]
    
    @State private var session: LanguageModelSession = LanguageModelSession(instructions: CoachView.instructions)
    @State private var isResponding: Bool = false
    @State private var errorMessage: String?
    @State private var inputText = ""
    @State private var didAutoGreet = false
    @FocusState private var inputFocused: Bool
    
    private static let instructions = """
    You are a concise study coach for an IGCSE student. \
    Keep replies short, supportive, and specific. \
    Ask one focused question at a time when helpful.
    """
    
    var body: some View {
        NavigationStack {
            Group {
                switch SystemLanguageModel.default.availability {
                case .available:
                    chatBody
                case .unavailable(let reason):
                    unavailableView(reason: reason)
                }
            }
            .background(AppBackground())
            .navigationTitle("Coach")
            .toolbar {
                if inputFocused {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { inputFocused = false }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }
    
    private var chatBody: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(checkIns) { message in
                            CoachMessageBubble(checkIn: message)
                                .id(message.persistentModelID)
                        }
                        if isResponding {
                            HStack {
                                TypingIndicator()
                                Spacer(minLength: 40)
                            }
                            .padding(.horizontal)
                            .id("typing")
                        }
                        if let error = errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
                .onChange(of: checkIns.count) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: isResponding) { _, _ in
                    scrollToBottom(proxy: proxy)
                }
            }
            
            Divider()
            inputBar
        }
        .task {
            await startConversationIfNeeded()
        }
    }
    
    private func startConversationIfNeeded() async {
        guard !didAutoGreet else { return }
        didAutoGreet = true
        guard checkIns.isEmpty, !isResponding else { return }
        await respond(to: "Greet the student warmly in one sentence and ask what they plan to study today.")
    }
    
    private func respond(to prompt: String) async {
        guard !isResponding else { return }
        isResponding = true
        errorMessage = nil
        do {
            let response = try await session.respond(to: prompt)
            let coachMessage = CheckIn(role: .coach, text: response.content)
            modelContext.insert(coachMessage)
        } catch {
            errorMessage = error.localizedDescription
        }
        isResponding = false
    }
    
    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if isResponding {
                proxy.scrollTo("typing", anchor: .bottom)
            } else if let last = checkIns.last {
                proxy.scrollTo(last.persistentModelID, anchor: .bottom)
            }
        }
    }
    
    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Message", text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.secondary.opacity(0.15)))
                .focused($inputFocused)
                .lineLimit(1...4)
            Button {
                send()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title)
                    .foregroundColor(canSend ? .accentColor : .secondary)
            }
            .disabled(!canSend)
        }
        .padding()
    }
    
    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isResponding
    }
    
    private func send() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        inputText = ""
        let userMessage = CheckIn(role: .user, text: trimmed)
        modelContext.insert(userMessage)
        Task { await respond(to: trimmed) }
    }
    
    @ViewBuilder
    private func unavailableView(reason: SystemLanguageModel.Availability.UnavailableReason) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.slash")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text(unavailableMessage(for: reason))
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private func unavailableMessage(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "This device doesn't support Apple Intelligence."
        case .appleIntelligenceNotEnabled:
            return "Turn on Apple Intelligence in Settings to use Coach."
        case .modelNotReady:
            return "The on-device model is still preparing. Try again shortly."
        @unknown default:
            return "The on-device model is currently unavailable."
        }
    }
}

struct CoachMessageBubble: View {
    let checkIn: CheckIn
    
    var body: some View {
        HStack {
            if checkIn.role == .user { Spacer(minLength: 40) }
            Group {
                if checkIn.role == .user {
                    Text(checkIn.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .foregroundColor(.white)
                        .glassEffect(.regular.tint(.appAccent), in: .rect(cornerRadius: 18))
                } else {
                    Text(checkIn.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .foregroundColor(.primary)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                }
            }
            if checkIn.role == .coach { Spacer(minLength: 40) }
        }
        .padding(.horizontal)
    }
}

struct TypingIndicator: View {
    @State private var animating = false
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle()
                    .frame(width: 7, height: 7)
                    .foregroundColor(.secondary)
                    .opacity(animating ? 1.0 : 0.3)
                    .animation(
                        .easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2),
                        value: animating
                    )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .onAppear { animating = true }
    }
}

// MARK: - Study Plan Generation Schema
@Generable
struct StudyPlan {
    @Guide(description: "Day-by-day study schedule for the next 7 days")
    let days: [StudyDay]
}

@Generable
struct StudyDay {
    @Guide(description: "The day number, from 1 to 7")
    let dayNumber: Int
    @Guide(description: "Short one-line summary of the day's overall focus")
    let summary: String
    @Guide(description: "Tasks for this day, each covering one subject")
    let tasks: [StudyTask]
}

@Generable
struct StudyTask {
    @Guide(description: "Subject name from the student's exam list")
    let subject: String
    @Guide(description: "What specifically to focus on for this subject today")
    let focus: String
    @Guide(description: "Recommended study time in minutes")
    let durationMinutes: Int
}

@Observable
class PlanGenerator {
    private static let instructions = """
    You are a study planner for an IGCSE student. Generate a 7-day revision schedule using only the subjects and syllabus topics provided. Assign specific topics to each day, prioritising subjects with fewer days remaining. Never add subjects or topics that aren't in the provided list.
    """
    
    var isGenerating: Bool = false
    var errorMessage: String?
    
    @MainActor
    func generate(exams: [Exam], existingBlocks: [StudyBlock], context: ModelContext) async {
        guard !isGenerating else { return }
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }
        
        let prompt = buildPrompt(exams: exams)
        let session = LanguageModelSession(instructions: Self.instructions)
        do {
            let response = try await session.respond(to: prompt, generating: StudyPlan.self)
            for block in existingBlocks {
                context.delete(block)
            }
            let generatedAt = Date()
            for day in response.content.days {
                for (idx, task) in day.tasks.enumerated() {
                    let block = StudyBlock(
                        dayNumber: day.dayNumber,
                        daySummary: day.summary,
                        subject: task.subject,
                        focus: task.focus,
                        durationMinutes: task.durationMinutes,
                        orderIndex: idx,
                        generatedAt: generatedAt
                    )
                    context.insert(block)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    private func buildPrompt(exams: [Exam]) -> String {
        let blocks = exams.map { exam -> String in
            let name = exam.name.isEmpty ? "Untitled" : exam.name
            let topics = exam.syllabusTopics.trimmingCharacters(in: .whitespacesAndNewlines)
            if topics.isEmpty {
                return """
                Subject: \(name)
                Days until exam: \(exam.daysRemaining)
                Syllabus topics: NONE PROVIDED
                """
            } else {
                return """
                Subject: \(name)
                Days until exam: \(exam.daysRemaining)
                Syllabus topics:
                \(topics)
                """
            }
        }.joined(separator: "\n\n")
        
        return """
        Here are the student's exams. Use ONLY these subjects and topics — do not invent anything.
        
        \(blocks.isEmpty ? "(no exams)" : blocks)
        
        Build a 7-day revision plan starting today as day 1. Distribute the provided syllabus topics across the days, giving more days to subjects with fewer days remaining. For any subject marked "Syllabus topics: NONE PROVIDED", do NOT invent topics — instead include a single task for that subject with the focus set to: "Add syllabus topics to get a detailed plan for \\(subject name)" and durationMinutes set to 0.
        """
    }
}

// MARK: - Plan View
struct PlanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exam.date) private var exams: [Exam]
    @Query(sort: [SortDescriptor(\StudyBlock.dayNumber), SortDescriptor(\StudyBlock.orderIndex)])
    private var blocks: [StudyBlock]
    
    @State private var generator = PlanGenerator()
    
    var body: some View {
        NavigationStack {
            Group {
                switch SystemLanguageModel.default.availability {
                case .available:
                    planContent
                case .unavailable:
                    unavailableState
                }
            }
            .background(AppBackground())
            .navigationTitle("Study Plan")
        }
    }
    
    private var groupedDays: [(dayNumber: Int, summary: String, tasks: [StudyBlock])] {
        let grouped = Dictionary(grouping: blocks, by: \.dayNumber)
        return grouped.keys.sorted().map { day in
            let dayBlocks = (grouped[day] ?? []).sorted { $0.orderIndex < $1.orderIndex }
            return (dayNumber: day, summary: dayBlocks.first?.daySummary ?? "", tasks: dayBlocks)
        }
    }
    
    private var planContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                generateButton
                
                if let error = generator.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal, 4)
                }
                
                if generator.isGenerating {
                    loadingState
                } else if !blocks.isEmpty {
                    ForEach(groupedDays, id: \.dayNumber) { day in
                        DayCard(dayNumber: day.dayNumber, summary: day.summary, tasks: day.tasks)
                    }
                } else if exams.isEmpty {
                    emptyExamsState
                } else {
                    idleState
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
    }
    
    private var generateButton: some View {
        Button {
            Task { await generator.generate(exams: exams, existingBlocks: blocks, context: modelContext) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                Text(blocks.isEmpty ? "Generate Plan" : "Regenerate Plan")
                    .fontWeight(.semibold)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .glassEffect(.regular.tint(.appAccent).interactive(), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(generator.isGenerating || exams.isEmpty)
        .opacity((generator.isGenerating || exams.isEmpty) ? 0.5 : 1.0)
    }
    
    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(.appAccent)
                .scaleEffect(1.3)
            Text("Building your plan…")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
    
    private var emptyExamsState: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(.title)
                .foregroundColor(.appAccent.opacity(0.7))
            Text("Add an exam in Home before generating a plan")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
    
    private var idleState: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.title)
                .foregroundColor(.appAccent.opacity(0.7))
            Text("Tap Generate Plan to build a 7-day schedule from your exams")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    private var unavailableState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.slash")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text("Apple Intelligence is required to generate plans.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Plan Day Card
struct DayCard: View {
    let dayNumber: Int
    let summary: String
    let tasks: [StudyBlock]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Day \(dayNumber)")
                    .font(.title3.weight(.bold))
                    .foregroundColor(.appAccent)
                Spacer()
            }
            if !summary.isEmpty {
                Text(summary)
                    .font(.subheadline)
                    .foregroundColor(.primary)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(tasks) { task in
                    PlanTaskRow(task: task)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}

struct PlanTaskRow: View {
    let task: StudyBlock
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(Color.appAccent)
                .frame(width: 6, height: 6)
                .padding(.top, 7)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(task.subject)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)
                    Spacer(minLength: 8)
                    Text("\(task.durationMinutes) min")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.appAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.appAccent.opacity(0.12)))
                }
                Text(task.focus)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [
            Exam.self,
            StudyBlock.self,
            FocusSession.self,
            CheckIn.self,
            Reminder.self
        ], inMemory: true)
}
