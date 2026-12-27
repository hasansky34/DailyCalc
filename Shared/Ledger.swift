import Foundation

/// Everything the app remembers. It is saved as one file that the widget reads too.
struct Ledger: Codable, Equatable, Sendable {
    var version = 1
    var currency: Currency
    var startDay: Day
    /// What you had already spent in the first month before you installed the app.
    var spentBeforeStart = 0
    var limits: [Limits]
    var purchases: [Purchase] = []
    var decisions: [LeftoverDecision] = []
    var goals: [Goal] = []
    var goalReturns: [GoalReturn] = []
    var addedMoney: [AddedMoney] = []
    var sentWarnings: [SentWarning] = []
    var asksEachMorning = true
    var morningHour = 9
    var morningMinute = 0
}

extension Ledger {
    /// Files saved by version 1.0 have no added money yet.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        currency = try values.decode(Currency.self, forKey: .currency)
        startDay = try values.decode(Day.self, forKey: .startDay)
        spentBeforeStart = try values.decode(Int.self, forKey: .spentBeforeStart)
        limits = try values.decode([Limits].self, forKey: .limits)
        purchases = try values.decode([Purchase].self, forKey: .purchases)
        decisions = try values.decode([LeftoverDecision].self, forKey: .decisions)
        goals = try values.decode([Goal].self, forKey: .goals)
        goalReturns = try values.decode([GoalReturn].self, forKey: .goalReturns)
        addedMoney = try values.decodeIfPresent([AddedMoney].self, forKey: .addedMoney) ?? []
        sentWarnings = try values.decode([SentWarning].self, forKey: .sentWarnings)
        asksEachMorning = try values.decode(Bool.self, forKey: .asksEachMorning)
        morningHour = try values.decode(Int.self, forKey: .morningHour)
        morningMinute = try values.decode(Int.self, forKey: .morningMinute)
    }
}

/// Money you put into the extra pot. It waits there until a day goes over its limit.
struct AddedMoney: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var day: Day
    var addedAt = Date()
    var amount: Int
    var note: String
}

/// A new entry is added when you change your limits, so past days keep the limit they had.
struct Limits: Codable, Equatable, Sendable {
    var from: Day
    /// Seven amounts, Sunday first.
    var daily: [Int]
    var monthly: Int
}

struct Purchase: Codable, Equatable, Identifiable, Sendable {
    enum Source: String, Codable, Sendable { case manual, applePay }

    var id = UUID()
    var day: Day
    var addedAt = Date()
    var amount: Int
    var shop: String
    var source: Source = .manual
    /// 1 means not split.
    var splitDays = 1
    /// The part paid with money saved in a goal. It never touches the daily or monthly numbers.
    var goalID: UUID?
    var paidFromGoal = 0

    var charged: Int { amount - paidFromGoal }
}

/// Where the money left at the end of `day` went.
struct LeftoverDecision: Codable, Equatable, Sendable {
    enum Choice: Codable, Equatable, Sendable {
        case keep
        case spread(days: Int)
        case goal(UUID)
        case extra
    }

    var day: Day
    var amount: Int
    var choice: Choice

    /// What leaves the running balance.
    var moved: Int { choice == .keep ? 0 : amount }
}

struct Goal: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var price: Int
    var finishedOn: Day?
}

/// Goal money that came back to the daily balance.
struct GoalReturn: Codable, Equatable, Sendable {
    var goalID: UUID
    var day: Day
    var amount: Int
}

struct SentWarning: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case aheadOfPace, limitReached }

    var kind: Kind
    var day: Day
    var limit: Int
}
