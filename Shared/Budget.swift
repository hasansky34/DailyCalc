import Foundation

/// Divides an amount into equal parts. Cents that don't divide go to the first days.
func equalParts(_ amount: Int, over days: Int) -> [Int] {
    guard days > 1 else { return [amount] }
    let base = amount / days
    let extra = amount % days
    return (0..<days).map { base + ($0 < extra ? 1 : 0) }
}

/// One day's sums.
struct DaySummary: Equatable, Sendable {
    var day: Day
    var limit: Int
    /// The plus or minus from the day before.
    var carriedIn: Int
    /// Earlier leftovers that you spread onto this day.
    var spreadIn: Int
    /// Goal money that came back on this day.
    var returned: Int
    /// What the extra pot paid because the day went over.
    var fromExtra: Int
    var spent: Int
    /// The leftover you spread or saved afterwards.
    var movedOut: Int
    /// What is still in the extra pot at the end of the day.
    var extraLeft: Int

    var available: Int { limit + carriedIn + spreadIn + returned + fromExtra }
    var left: Int { available - spent }
    var carriedOut: Int { left - movedOut }
}

struct MonthSummary: Equatable, Sendable {
    var month: Month
    var limit: Int
    /// All parts that fall in this month, including the ones still to come.
    var spent: Int
    /// Only the parts up to today.
    var spentToDate: Int

    var left: Int { limit - spent }
    var fraction: Double { limit > 0 ? Double(spent) / Double(limit) : 0 }
}

/// A purchase, or one day's part of a split purchase.
struct Part: Equatable, Identifiable, Sendable {
    var purchase: Purchase
    var number: Int
    var amount: Int

    var id: UUID { purchase.id }
}

// MARK: - Reading

extension Ledger {
    static let longestSplit = 365

    func limits(on day: Day) -> Limits {
        limits.last { $0.from <= day } ?? limits[0]
    }

    func dailyLimit(on day: Day) -> Int {
        limits(on: day).daily[day.weekday]
    }

    /// Adds the days up one after another, from the first day to `end`.
    /// Days after today assume that you buy nothing more.
    func days(through end: Day) -> [DaySummary] {
        guard end >= startDay else { return [] }
        let count = end - startDay + 1
        var spent = Array(repeating: 0, count: count)
        var spreadIn = spent
        var returned = spent
        var movedOut = spent
        var extraIn = spent

        func add(_ amount: Int, on day: Day, to list: inout [Int]) {
            let index = day - startDay
            if index < count { list[max(index, 0)] += amount }
        }

        for purchase in purchases {
            for (offset, part) in equalParts(purchase.charged, over: purchase.splitDays).enumerated() {
                add(part, on: purchase.day + offset, to: &spent)
            }
        }
        for decision in decisions {
            add(decision.moved, on: decision.day, to: &movedOut)
            if case .spread(let days) = decision.choice {
                for (offset, part) in equalParts(decision.amount, over: days).enumerated() {
                    add(part, on: decision.day + 1 + offset, to: &spreadIn)
                }
            }
            if decision.choice == .extra { add(decision.amount, on: decision.day + 1, to: &extraIn) }
        }
        for item in goalReturns {
            add(item.amount, on: item.day, to: &returned)
        }
        for item in addedMoney {
            add(item.amount, on: item.day, to: &extraIn)
        }

        var carried = 0
        var extra = 0
        return (0..<count).map { index in
            let day = startDay + index
            let limit = dailyLimit(on: day)
            extra += extraIn[index]
            let short = spent[index] - (limit + carried + spreadIn[index] + returned[index])
            let fromExtra = min(max(short, 0), extra)
            extra -= fromExtra
            let summary = DaySummary(
                day: day, limit: limit, carriedIn: carried, spreadIn: spreadIn[index], returned: returned[index],
                fromExtra: fromExtra, spent: spent[index], movedOut: movedOut[index], extraLeft: extra)
            carried = summary.carriedOut
            return summary
        }
    }

    func summary(of day: Day) -> DaySummary {
        days(through: day).last ?? DaySummary(
            day: day, limit: dailyLimit(on: day), carriedIn: 0, spreadIn: 0, returned: 0,
            fromExtra: 0, spent: 0, movedOut: 0, extraLeft: 0)
    }

    func summary(of month: Month, today: Day) -> MonthSummary {
        var spent = month == startDay.month ? spentBeforeStart : 0
        var toDate = spent
        for purchase in purchases {
            for (offset, part) in equalParts(purchase.charged, over: purchase.splitDays).enumerated() {
                let day = purchase.day + offset
                guard day.month == month else { continue }
                spent += part
                if day <= today { toDate += part }
            }
        }
        let limit = limits(on: min(today, month.lastDay)).monthly
        return MonthSummary(month: month, limit: limit, spent: spent, spentToDate: toDate)
    }

    /// What counts on `day`, newest first.
    func parts(on day: Day) -> [Part] {
        purchases.compactMap { purchase in
            let offset = day - purchase.day
            guard (0..<purchase.splitDays).contains(offset) else { return nil }
            let amount = equalParts(purchase.charged, over: purchase.splitDays)[offset]
            return Part(purchase: purchase, number: offset + 1, amount: amount)
        }
        .sorted { $0.purchase.addedAt > $1.purchase.addedAt }
    }

    /// Money added on `day`, newest first.
    func moneyAdded(on day: Day) -> [AddedMoney] {
        addedMoney.filter { $0.day == day }.sorted { $0.addedAt > $1.addedAt }
    }

    func decision(for day: Day) -> LeftoverDecision? {
        decisions.first { $0.day == day }
    }

    /// The leftover to ask about this morning, if there is one.
    func openQuestion(today: Day) -> DaySummary? {
        let yesterday = today - 1
        guard yesterday >= startDay, decision(for: yesterday) == nil else { return nil }
        let summary = summary(of: yesterday)
        return summary.left > 0 ? summary : nil
    }

    /// What to offer for splitting when you are over: the biggest unsplit purchase of the last seven days.
    /// It looks back because the minus often comes from yesterday.
    func purchaseToSplit(today: Day) -> Purchase? {
        guard summary(of: today).left < 0 else { return nil }
        return purchases
            .filter { $0.splitDays == 1 && $0.charged > 0 && $0.day <= today && today - $0.day < 7 }
            .max { ($0.charged, $0.day) < ($1.charged, $1.day) }
    }

    /// The smallest number of days that keeps every day at zero or above, counting the extra pot.
    /// `ignoring` leaves out the saved version of a purchase that is being edited.
    func fewestDays(for amount: Int, on day: Day, ignoring id: UUID? = nil) -> Int? {
        guard amount > 0 else { return nil }
        var other = self
        other.purchases.removeAll { $0.id == id }

        func fits(_ count: Int) -> Bool {
            var test = other
            test.purchases.append(Purchase(day: day, amount: amount, shop: "", splitDays: count))
            return test.days(through: day + Ledger.longestSplit - 1).allSatisfy { $0.day < day || $0.left >= 0 }
        }

        guard fits(Ledger.longestSplit) else { return nil }
        // More days never make it harder, so halve the range each time.
        var low = 1
        var high = Ledger.longestSplit
        while low < high {
            let middle = (low + high) / 2
            if fits(middle) { high = middle } else { low = middle + 1 }
        }
        return low
    }

    func saved(in goalID: UUID) -> Int {
        let added = decisions.reduce(0) { $1.choice == .goal(goalID) ? $0 + $1.amount : $0 }
        let used = purchases.reduce(0) { $1.goalID == goalID ? $0 + $1.paidFromGoal : $0 }
        let back = goalReturns.reduce(0) { $1.goalID == goalID ? $0 + $1.amount : $0 }
        return added - used - back
    }

    /// Money that a finished or deleted goal has already used can't be moved again.
    func canChangeDecision(for day: Day) -> Bool {
        guard let decision = decision(for: day), case .goal(let id) = decision.choice else { return true }
        guard let goal = goals.first(where: { $0.id == id }), goal.finishedOn == nil else { return false }
        return saved(in: id) >= decision.amount
    }

    /// A warning that is due now and has not been sent yet.
    func dueWarning(today: Day) -> SentWarning.Kind? {
        let month = today.month
        let summary = summary(of: month, today: today)
        guard summary.limit > 0 else { return nil }
        let sent = sentWarnings.filter { $0.day.month == month }

        if summary.spent >= summary.limit {
            let alreadySent = sent.contains { $0.kind == .limitReached && $0.limit == summary.limit }
            return alreadySent ? nil : .limitReached
        }
        // Ahead of pace: 10 points more of the money gone than of the month, once a quarter is spent.
        let spent = Double(summary.spentToDate) / Double(summary.limit)
        let passed = Double(today.components.day) / Double(month.dayCount)
        guard spent >= 0.25, spent >= passed + 0.10 else { return nil }
        let recent = sent.contains { $0.kind == .aheadOfPace && today - $0.day < 7 }
        return recent ? nil : .aheadOfPace
    }
}

// MARK: - Changing

extension Ledger {
    mutating func setLimits(daily: [Int], monthly: Int, from day: Day) {
        limits.removeAll { $0.from >= day }
        limits.append(Limits(from: limits.isEmpty ? min(day, startDay) : day, daily: daily, monthly: monthly))
    }

    /// Adds the purchase, or replaces the one with the same id.
    mutating func save(_ purchase: Purchase, today: Day) {
        var purchase = purchase
        purchase.splitDays = min(max(purchase.splitDays, 1), Ledger.longestSplit)
        purchase.paidFromGoal = min(purchase.paidFromGoal, purchase.amount)
        if let index = purchases.firstIndex(where: { $0.id == purchase.id }) {
            let freed = purchases[index].paidFromGoal - purchase.paidFromGoal
            if freed > 0, let goalID = purchase.goalID, !goals.contains(where: { $0.id == goalID }) {
                goalReturns.append(GoalReturn(goalID: goalID, day: today, amount: freed))
            }
            purchases[index] = purchase
        } else {
            purchases.append(purchase)
        }
        returnUnusedGoalMoney(today: today)
    }

    mutating func deletePurchase(_ id: UUID, today: Day) {
        guard let index = purchases.firstIndex(where: { $0.id == id }) else { return }
        let purchase = purchases.remove(at: index)
        guard let goalID = purchase.goalID, purchase.paidFromGoal > 0 else { return }
        if let goal = goals.firstIndex(where: { $0.id == goalID }) {
            goals[goal].finishedOn = nil
        } else {
            goalReturns.append(GoalReturn(goalID: goalID, day: today, amount: purchase.paidFromGoal))
        }
    }

    /// Adds money to the extra pot, or replaces the entry with the same id.
    mutating func save(_ money: AddedMoney) {
        if let index = addedMoney.firstIndex(where: { $0.id == money.id }) {
            addedMoney[index] = money
        } else {
            addedMoney.append(money)
        }
    }

    mutating func deleteMoney(_ id: UUID) {
        addedMoney.removeAll { $0.id == id }
    }

    mutating func decide(_ choice: LeftoverDecision.Choice, for day: Day) {
        guard canChangeDecision(for: day) else { return }
        if case .goal(let id) = choice {
            guard goals.contains(where: { $0.id == id && $0.finishedOn == nil }) else { return }
        }
        let amount = summary(of: day).left
        guard amount > 0 else { return }
        decisions.removeAll { $0.day == day }
        decisions.append(LeftoverDecision(day: day, amount: amount, choice: choice))
    }

    /// Finishes a goal. Its savings pay first, and any money left over comes back today.
    /// Pass `purchaseID` when the purchase is already in the list. Returns the purchase.
    @discardableResult
    mutating func buy(_ goalID: UUID, price: Int, purchaseID: UUID?, today: Day) -> Purchase? {
        guard let index = goals.firstIndex(where: { $0.id == goalID }) else { return nil }
        let savings = max(saved(in: goalID), 0)
        var purchase = purchases.first { $0.id == purchaseID }
            ?? Purchase(day: today, amount: price, shop: goals[index].name)
        purchase.goalID = goalID
        purchase.paidFromGoal = min(savings, purchase.amount)
        goals[index].finishedOn = today
        save(purchase, today: today)
        return purchase
    }

    mutating func deleteGoal(_ id: UUID, today: Day) {
        let savings = saved(in: id)
        if savings > 0 { goalReturns.append(GoalReturn(goalID: id, day: today, amount: savings)) }
        goals.removeAll { $0.id == id }
    }

    mutating func changeCurrency(to new: Currency) {
        let from = currency.unit
        let to = new.unit
        currency = new
        guard from != to else { return }
        func scale(_ amount: Int) -> Int { Int((Double(amount) * Double(to) / Double(from)).rounded()) }
        spentBeforeStart = scale(spentBeforeStart)
        for i in limits.indices {
            limits[i].daily = limits[i].daily.map(scale)
            limits[i].monthly = scale(limits[i].monthly)
        }
        for i in purchases.indices {
            purchases[i].amount = scale(purchases[i].amount)
            purchases[i].paidFromGoal = scale(purchases[i].paidFromGoal)
        }
        for i in decisions.indices { decisions[i].amount = scale(decisions[i].amount) }
        for i in goals.indices { goals[i].price = scale(goals[i].price) }
        for i in addedMoney.indices { addedMoney[i].amount = scale(addedMoney[i].amount) }
        for i in goalReturns.indices { goalReturns[i].amount = scale(goalReturns[i].amount) }
    }

    private mutating func returnUnusedGoalMoney(today: Day) {
        for goal in goals where goal.finishedOn != nil {
            let savings = saved(in: goal.id)
            if savings > 0 { goalReturns.append(GoalReturn(goalID: goal.id, day: today, amount: savings)) }
        }
    }
}
