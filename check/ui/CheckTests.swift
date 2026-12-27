import Vision
import XCTest

final class CheckTests: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "com.dailycalc.k7m3x9")

    override func setUp() {
        continueAfterFailure = true
        app.launchArguments = ["-AppleLocale", "it_IT", "-AppleLanguages", "(en)"]
    }

    func say(_ text: String) { print("CHK " + text) }

    func has(_ name: String, _ element: XCUIElement, wait: Double = 6) {
        let ok = element.waitForExistence(timeout: wait)
        say("\(ok ? "PASS" : "FAIL") \(name)")
        XCTAssert(ok, name)
    }

    /// Reads the screen like a person would: the words, where they are, and some background colors.
    func look(_ name: String) {
        sleep(2)
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return }
        let size = app.frame.size
        say("== \(name) \(Int(size.width))x\(Int(size.height))")
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        for line in request.results ?? [] {
            let b = line.boundingBox
            say(String(format: "  y%4.0f x%4.0f w%4.0f h%3.0f ", (1 - b.maxY) * size.height, b.minX * size.width, b.width * size.width, b.height * size.height)
                + (line.topCandidates(1).first?.string ?? ""))
        }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let colors = stride(from: 0.02, through: 0.98, by: 0.08).map { f -> String in
            let i = (Int(Double(image.height) * f) * image.width + 6) * 4
            return String(format: "%02X%02X%02X", pixels[i], pixels[i + 1], pixels[i + 2])
        }
        say("  left edge top to bottom: " + colors.joined(separator: " "))
    }

    func audit(_ name: String) {
        try? app.performAccessibilityAudit(for: [.contrast, .textClipped, .hitRegion, .sufficientElementDescription, .dynamicType]) { issue in
            self.say("AUDIT \(name): \(issue.compactDescription) | \(issue.element?.label.prefix(70) ?? "-") | \(issue.element.map { "\($0.frame)" } ?? "")")
            return true
        }
    }

    func test1Welcome() {
        addUIInterruptionMonitor(withDescription: "notifications") { alert in
            alert.buttons["Allow"].tap()
            return true
        }
        app.launch()
        has("welcome opens", app.staticTexts["Set your limit"])
        look("welcome")
        audit("welcome")
        let field = app.textFields.firstMatch
        field.tap(); field.typeText("600")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        app.buttons["Start"].tap()
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if board.buttons["Allow"].waitForExistence(timeout: 8) { board.buttons["Allow"].tap() }
        has("Apple Pay steps open after the start", app.staticTexts["Log Apple Pay taps"], wait: 10)
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        sleep(1)
        look("first day, no purchases")
    }

    func test2Walk() {
        app.launch()
        let hero = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Left today' AND label CONTAINS 'Left this month' AND label CONTAINS 'Tomorrow'")).firstMatch
        let anyHero = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'today' AND label CONTAINS 'this month' AND label CONTAINS 'Tomorrow'")).firstMatch
        has("Today has both amounts and tomorrow", anyHero)
        _ = hero
        say("VoiceOver reads: \(anyHero.label)")
        look("today")
        audit("today")
        app.swipeUp(velocity: .slow)
        look("today, scrolled")
        app.swipeDown(); app.swipeDown()

        // A tap on the third bar of the week opens that day.
        let week = app.staticTexts["Last 7 days"]
        has("week graph", week)
        let point = week.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.5, dy: point.maxY + 110)).tap()
        has("tapping a bar opens the day", app.staticTexts["Spent"])
        look("a day"); audit("a day")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["History"].firstMatch.tap()
        has("history", app.buttons["Earlier month"])
        look("history"); audit("history")
        app.buttons["Earlier month"].tap()
        look("history, earlier month")
        has("later month is on", app.buttons["Later month"])
        app.buttons["Later month"].tap(); sleep(1)
        let hint = app.staticTexts["Tap a day to open it"]
        has("hint", hint)
        let middle = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.3, dy: hint.frame.minY - 100))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: app.frame.width * 0.6, dy: 0)))
        look("history, after a swipe to the earlier month")
        if app.buttons["Later month"].isEnabled { app.buttons["Later month"].tap(); sleep(1) }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.3, dy: hint.frame.minY - 70)).tap()
        has("tapping a bar in History opens the day", app.staticTexts["Spent"])
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Search"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        has("search field", search)
        search.typeText("pizza")
        look("search")
        for name in ["Close", "Cancel"] where app.buttons[name].exists && app.buttons[name].isHittable { app.buttons[name].firstMatch.tap(); break }
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Goals"].firstMatch.tap()
        look("goals"); audit("goals")
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Weekend in Rome'")).firstMatch.tap()
        has("goal page", app.buttons["I bought it"])
        look("goal page"); audit("goal page")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Today"].firstMatch.tap()

        app.buttons["Add"].firstMatch.tap()
        let amount = app.textFields.firstMatch
        has("add sheet", amount)
        amount.typeText("150")
        look("add sheet")
        app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'Done', 'Confirm', 'Save'}")).firstMatch.tap()
        let over = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Over today'")).firstMatch
        has("a big purchase puts today over", over)
        look("today, over the limit"); audit("over")
        has("offers to split", app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Split'")).firstMatch)
    }

    func test3Dark() {
        XCUIDevice.shared.appearance = .dark
        app.launch(); look("dark over"); audit("dark over")
        app.buttons["History"].firstMatch.tap(); look("dark history"); audit("dark history")
        app.buttons["Goals"].firstMatch.tap(); look("dark goals"); audit("dark goals")
        XCUIDevice.shared.appearance = .light
    }

    func test4LargeText() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch(); look("large text today")
        app.buttons["History"].firstMatch.tap(); look("large text history")
        app.buttons["Goals"].firstMatch.tap(); look("large text goals")
    }
}
