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
    /// What was left of the month that morning, divided by the days left.
    var limit: Int
    /// Goal money that came back on this day.
    var returned: Int
    /// What the extra pot paid because the day went over.
    var fromExtra: Int
    var spent: Int
    /// The leftover you moved to a goal afterwards.
    var movedOut: Int
    /// What is in the extra pot at the end of the day.
    var extraLeft: Int
    /// On the last day of a month: what is left of it and becomes extra money at midnight.
    var monthRest: Int

    var available: Int { limit + returned + fromExtra }
    var left: Int { available - spent }
}

struct MonthSummary: Equatable, Sendable {
    var month: Month
    var limit: Int
    /// All parts that fall in this month, including the ones still to come.
    var spent: Int
    /// What you moved to goals, minus what came back from them.
    var saved: Int

    var left: Int { limit - spent - saved }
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

    /// The earliest day a purchase can have: the 1st of the month in which you started.
    var firstDay: Day { startDay.month.firstDay }

    /// What you entered at the start as already spent, minus the purchases you added for those days since.
    var unlistedBeforeStart: Int {
        var listed = 0
        for purchase in purchases where purchase.day < startDay {
            for (offset, part) in equalParts(purchase.charged, over: purchase.splitDays).enumerated()
            where purchase.day + offset < startDay {
                listed += part
            }
        }
        return max(spentBeforeStart - listed, 0)
    }

    /// The days to show. A day before the start only counts when you added something to it.
    func knownDays(through end: Day) -> [DaySummary] {
        days(through: end).filter { day in
            day.day >= startDay || day.spent > 0 || addedMoney.contains { $0.day == day.day }
        }
    }

    /// Works out every day from the first one to `end`. Each morning, what is left of the month is divided
    /// by the days left. Days after today assume that you buy nothing more.
    func days(through end: Day) -> [DaySummary] {
        guard end >= firstDay else { return [] }
        let count = end - firstDay + 1
        var spent = Array(repeating: 0, count: count)
        var returned = spent
        var movedOut = spent
        var extraIn = spent

        func add(_ amount: Int, on day: Day, to list: inout [Int]) {
            let index = day - firstDay
            if index < count { list[max(index, 0)] += amount }
        }

        for purchase in purchases {
            for (offset, part) in equalParts(purchase.charged, over: purchase.splitDays).enumerated() {
                add(part, on: purchase.day + offset, to: &spent)
            }
        }
        for decision in decisions { add(decision.moved, on: decision.day, to: &movedOut) }
        for item in goalReturns { add(item.amount, on: item.day, to: &returned) }
        for item in addedMoney { add(item.amount, on: item.day, to: &extraIn) }

        var used = unlistedBeforeStart
        var extra = 0
        var lastDay = firstDay.month.lastDay
        return (0..<count).map { index in
            let day = firstDay + index
            if day > lastDay {
                lastDay = day.month.lastDay
                used = 0
            }
            let monthly = limits(on: day).monthly
            let limit = max(monthly - used, 0) / (lastDay - day + 1)

            extra += extraIn[index]
            let fromExtra = min(max(spent[index] - limit - returned[index], 0), extra)
            extra -= fromExtra
            used += spent[index] + movedOut[index] - returned[index]
            let rest = day == lastDay ? max(monthly - used, 0) : 0

            let summary = DaySummary(
                day: day, limit: limit, returned: returned[index], fromExtra: fromExtra, spent: spent[index],
                movedOut: movedOut[index], extraLeft: extra, monthRest: rest)
            extra += rest
            return summary
        }
    }

    func summary(of day: Day) -> DaySummary {
        days(through: day).last ?? DaySummary(
            day: day, limit: limits(on: day).monthly / day.month.dayCount, returned: 0, fromExtra: 0, spent: 0,
            movedOut: 0, extraLeft: 0, monthRest: 0)
    }

    func summary(of month: Month, today: Day) -> MonthSummary {
        var spent = month == startDay.month ? unlistedBeforeStart : 0
        for purchase in purchases {
            for (offset, part) in equalParts(purchase.charged, over: purchase.splitDays).enumerated() {
                let day = purchase.day + offset
                guard day.month == month else { continue }
                spent += part
            }
        }
        let limit = limits(on: min(today, month.lastDay)).monthly
        let moved = decisions.reduce(0) { $1.day.month == month ? $0 + $1.moved : $0 }
        let back = goalReturns.reduce(0) { $1.day.month == month ? $0 + $1.amount : $0 }
        return MonthSummary(month: month, limit: limit, spent: spent, saved: moved - back)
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

    /// What to offer for splitting when you are over: the biggest purchase of today that isn't split yet.
    func purchaseToSplit(today: Day) -> Purchase? {
        guard summary(of: today).left < 0 else { return nil }
        return purchases
            .filter { $0.splitDays == 1 && $0.charged > 0 && $0.day == today }
            .max { $0.charged < $1.charged }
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

    /// A warning that is due now and has not been sent yet. There is one, at 70% of the monthly limit.
    func dueWarning(today: Day) -> SentWarning.Kind? {
        let month = summary(of: today.month, today: today)
        guard month.limit > 0, month.spent * 10 >= month.limit * 7 else { return nil }
        let alreadySent = sentWarnings.contains {
            $0.kind == .seventyPercent && $0.day.month == month.month && $0.limit == month.limit
        }
        return alreadySent ? nil : .seventyPercent
    }
}

// MARK: - Changing

extension Ledger {
    mutating func setLimit(monthly: Int, from day: Day) {
        limits.removeAll { $0.from >= day }
        limits.append(Limits(from: limits.isEmpty ? min(day, startDay) : day, monthly: monthly))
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
        guard choice != .keep else { return }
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
