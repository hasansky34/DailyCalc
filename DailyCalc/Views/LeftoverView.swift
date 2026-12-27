import SwiftUI

/// Asks where the money left at the end of a day goes.
struct LeftoverView: View {
    private enum Pick: Hashable { case keep, spread, extra, goal(UUID) }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ledger: Ledger
    let day: Day
    @State private var pick: Pick
    @State private var spreadDays: Int
    @State private var addsGoal = false

    init(ledger: Ledger, day: Day) {
        self.ledger = ledger
        self.day = day
        var pick = Pick.keep
        var days = 5
        switch ledger.decision(for: day)?.choice {
        case .spread(let count):
            pick = .spread
            days = count
        case .goal(let id):
            pick = .goal(id)
        case .extra:
            pick = .extra
        case .keep, nil:
            break
        }
        _pick = State(initialValue: pick)
        _spreadDays = State(initialValue: days)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let problem {
                    Section { Text(problem) }
                } else {
                    choices
                }
            }
            .navigationTitle("Leftover money")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                if problem == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm, action: save)
                    }
                }
            }
            .sheet(isPresented: $addsGoal) {
                GoalForm(currency: currency, goal: nil) { pick = .goal($0) }
            }
        }
    }

    /// Why there is nothing to choose, for example after tapping an old notification.
    private var problem: String? {
        if !ledger.canChangeDecision(for: day) {
            return "This money has already been used for a goal, so it can’t be moved."
        }
        if amount <= 0 { return "Nothing is left from \(day.nameInSentence(today: model.today).droppingOn) any more." }
        return nil
    }

    @ViewBuilder
    private var choices: some View {
        Section {
            LabeledContent("Left from \(day.nameInSentence(today: model.today).droppingOn)") {
                Text(currency.string(amount)).monospacedDigit()
            }
        }
        Section {
            row(day + 1 == model.today ? "Keep it for today" : "Add it to the next day", .keep)
            row("Spread it over some days", .spread)
            if pick == .spread {
                Stepper(value: $spreadDays, in: 2...60) {
                    Text("\(dayCount(spreadDays)), \(currency.string(amount / spreadDays, signed: true)) a day")
                        .monospacedDigit()
                }
            }
            row("Add it to extra money", .extra, detail: "Waits until you go over your limit")
        }
        Section("Put it into a goal") {
            ForEach(openGoals) { goal in
                row(goal.name, .goal(goal.id),
                    detail: "\(currency.string(ledger.saved(in: goal.id))) of \(currency.string(goal.price)) saved")
            }
            Button("New goal", systemImage: "plus") { addsGoal = true }
        }
        Section {
            LabeledContent("Left today after this") {
                Text(currency.string(leftToday))
                    .monospacedDigit()
                    .foregroundStyle(leftToday < 0 ? Color.overLimit : Color.primary)
            }
        }
    }

    private func row(_ title: String, _ value: Pick, detail: String? = nil) -> some View {
        Button {
            pick = value
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.primary)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if pick == value {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(pick == value ? .isSelected : [])
    }

    private var choice: LeftoverDecision.Choice {
        switch pick {
        case .keep: .keep
        case .spread: .spread(days: spreadDays)
        case .extra: .extra
        case .goal(let id): .goal(id)
        }
    }

    private var amount: Int { ledger.summary(of: day).left }
    private var currency: Currency { ledger.currency }
    private var openGoals: [Goal] { ledger.goals.filter { $0.finishedOn == nil } }

    private var leftToday: Int {
        var copy = ledger
        copy.decide(choice, for: day)
        return copy.summary(of: model.today).left
    }

    private func save() {
        let choice = choice
        dismiss()
        model.change { ledger, _ in ledger.decide(choice, for: day) }
    }
}

private extension String {
    /// "left from Mon 7 Dec", not "left from on Mon 7 Dec".
    var droppingOn: String { hasPrefix("on ") ? String(dropFirst(3)) : self }
}
