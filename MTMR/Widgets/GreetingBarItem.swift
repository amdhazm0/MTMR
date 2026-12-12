//
//  GreetingBarItem.swift
//  MTMR
//
//  "greeting": "Good morning, <name>" by time of day. The name defaults to the first name of the
//  macOS account; "language" picks English or Arabic, "emoji" adds ☀️ 🌤 🌆 🌙.
//  The title changes only at 5:00, 12:00, 17:00 and 22:00, so one timer fires at the next of those.
//

import Cocoa

class GreetingBarItem: CustomButtonTouchBarItem {
    enum Language: String {
        case en, ar
    }

    private enum Period: CaseIterable {
        case morning, afternoon, evening, night

        /// Hour the period starts at.
        var start: Int {
            switch self {
            case .morning: return 5
            case .afternoon: return 12
            case .evening: return 17
            case .night: return 22
            }
        }

        static func at(hour: Int) -> Period {
            if hour >= 22 || hour < 5 { return .night }
            if hour >= 17 { return .evening }
            if hour >= 12 { return .afternoon }
            return .morning
        }

        var emoji: String {
            switch self {
            case .morning: return "☀️"
            case .afternoon: return "🌤"
            case .evening: return "🌆"
            case .night: return "🌙"
            }
        }

        func words(_ language: Language) -> String {
            switch (self, language) {
            case (.morning, .en): return "Good morning"
            case (.afternoon, .en): return "Good afternoon"
            case (.evening, .en): return "Good evening"
            case (.night, .en): return "Good night"
            case (.morning, .ar): return "صباح الخير"
            case (.afternoon, .ar): return "نهارك سعيد"
            case (.evening, .ar): return "مساء الخير"
            case (.night, .ar): return "تصبح على خير"
            }
        }
    }

    private let name: String
    private let language: Language
    private let emoji: Bool
    private var timer: Timer?

    init(identifier: NSTouchBarItem.Identifier, name: String?, language: Language, emoji: Bool) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = trimmed.isEmpty ? Self.accountFirstName : trimmed
        self.language = language
        self.emoji = emoji
        super.init(identifier: identifier, title: " ")
        isBordered = false
        update()
    }

    deinit { timer?.invalidate() }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// First word of the account's full name, else the short user name.
    static var accountFirstName: String {
        let full = NSFullUserName().trimmingCharacters(in: .whitespaces)
        return full.split(separator: " ").first.map(String.init) ?? NSUserName()
    }

    static func text(for date: Date, name: String, language: Language, emoji: Bool, calendar: Calendar = .current) -> String {
        let period = Period.at(hour: calendar.component(.hour, from: date))
        var text = period.words(language)
        if !name.isEmpty { text += language == .ar ? " يا \(name)" : ", \(name)" }
        return emoji ? "\(period.emoji) \(text)" : text
    }

    private func update() {
        let now = Date()
        let text = Self.text(for: now, name: name, language: language, emoji: emoji)
        if title != text { title = text }
        scheduleNext(after: now)
    }

    private func scheduleNext(after now: Date) {
        timer?.invalidate()
        let calendar = Calendar.current
        let next = Period.allCases
            .compactMap { calendar.nextDate(after: now, matching: DateComponents(hour: $0.start, minute: 0, second: 0), matchingPolicy: .nextTime) }
            .min() ?? now.addingTimeInterval(3600)
        // A run-loop timer whose date passed during sleep fires right after wake, so this stays correct.
        let timer = Timer(fire: next.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        timer.tolerance = 30
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
