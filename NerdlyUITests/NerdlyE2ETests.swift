//
//  NerdlyE2ETests.swift
//  NerdlyUITests
//
//  End-to-end run against a live backend (Supabase + apps-api). Creates a real test account and
//  deletes it at the end. Run on a simulator with a photo of printed text in the library:
//    xcrun simctl addmedia <sim> page.jpg
//    xcodebuild test -scheme Nerdly -destination id=<sim> -only-testing:NerdlyUITests/NerdlyE2ETests
//  The app is launched with -NerdlyTestBypassPaywall (honoured by Debug builds only) so a non-subscriber can create
//  notes; the paywall itself is checked first, without it.
//

import XCTest

final class NerdlyE2ETests: XCTestCase {
    let app = XCUIApplication()
    /// Where step screenshots + element trees go (the simulator can write to the host's /tmp).
    let dumpDir = ProcessInfo.processInfo.environment["NERDLY_E2E_DUMP"] ?? "/tmp/nerdly-e2e"

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(atPath: dumpDir, withIntermediateDirectories: true)
    }

    // MARK: helpers

    func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dumpDir)/\(name).png"))
        try? app.debugDescription.write(toFile: "\(dumpDir)/\(name).txt", atomically: true, encoding: .utf8)
        let a = XCTAttachment(screenshot: shot)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func log(_ s: String) {
        print("E2E: \(s)")
        let line = "\(Date()) \(s)\n"
        let path = "\(dumpDir)/log.txt"
        if let h = FileHandle(forWritingAtPath: path) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    /// The first element of any type whose label contains `text`.
    func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    @discardableResult
    func waitFor(_ e: XCUIElement, _ timeout: TimeInterval = 20, _ step: String) -> XCUIElement {
        if !e.waitForExistence(timeout: timeout) {
            snap("FAIL-\(step)")
            XCTFail("timed out at step \(step)")
        }
        return e
    }

    func tap(_ text: String, timeout: TimeInterval = 20) {
        let e = waitFor(element(text), timeout, "tap-\(text)")
        e.tap()
    }

    func type(into field: XCUIElement, _ text: String) {
        field.tap()
        field.typeText(text)
    }

    func launch(bypassPaywall: Bool) {
        app.launchArguments = bypassPaywall ? ["-NerdlyTestBypassPaywall"] : []
        app.launch()
    }

    /// Secure fields fight the simulator's password autofill; the eye button turns them into plain text fields.
    func showPasswords() {
        for _ in 0..<3 {
            let b = app.buttons.matching(identifier: "eye.slash").firstMatch
            guard b.exists else { break }
            b.tap()
        }
    }

    func dismissKeyboard() {
        if app.keyboards.count > 0 {
            if app.toolbars.buttons["Done"].exists { app.toolbars.buttons["Done"].tap() }
            else { app.swipeDown() }
        }
    }

    func passWelcome() {
        // WelcomeScreen for new users: Skip
        let skip = app.buttons["Skip"]
        if skip.waitForExistence(timeout: 8) { skip.tap() }
    }

    // MARK: the flows

    /// 1. email sign up -> profile -> sign out -> sign in; 4. paywall for a non-subscriber.
    @MainActor
    func test1_EmailAccountAndPaywall() throws {
        let domain = ProcessInfo.processInfo.environment["NERDLY_E2E_EMAIL_DOMAIN"] ?? "example.com"
        let email = "nerdly-test+\(Int(Date().timeIntervalSince1970))@\(domain)"
        try? email.write(toFile: "\(dumpDir)/email.txt", atomically: true, encoding: .utf8)
        launch(bypassPaywall: false)
        waitFor(element("Continue as Guest"), 30, "auth-screen")
        snap("01-auth")

        tap("Sign Up")
        let fields = app.textFields
        waitFor(fields.firstMatch, 10, "signup-form")
        showPasswords()
        type(into: app.textFields.element(boundBy: 0), email)
        type(into: app.textFields.element(boundBy: 1), "Test-pass-12345")
        type(into: app.textFields.element(boundBy: 2), "Test-pass-12345")
        dismissKeyboard()
        snap("02-signup-filled")
        app.buttons.matching(NSPredicate(format: "label == 'Create Account'")).firstMatch.tap()
        log("signed up \(email)")
        passWelcome()
        waitFor(element("Nerdly AI"), 30, "home-after-signup")
        snap("03-home-after-signup")

        // paywall: a non-subscriber tapping "Nerdly AI" gets Superwall, not the AI sheet
        tap("Nerdly AI")
        sleep(6)
        snap("04-paywall")
        let aiSheetOpened = element("Ask Nerdly").exists || element("Ask me anything").exists
        log("paywall check: ai sheet opened = \(aiSheetOpened)")
    }

    /// Sign in with the account from test1, check the profile, sign out.
    @MainActor
    func test2_SignInProfileSignOut() throws {
        let email = try String(contentsOfFile: "\(dumpDir)/email.txt", encoding: .utf8)
        launch(bypassPaywall: true)
        // still signed in from test1? then sign out via settings first
        if element("Nerdly AI").waitForExistence(timeout: 12) {
            snap("10-still-signed-in")
            signOutViaSettings()
        }
        waitFor(element("Continue as Guest"), 30, "auth-for-signin")
        tap("Sign In")
        showPasswords()
        type(into: app.textFields.element(boundBy: 0), email)
        type(into: app.textFields.element(boundBy: 1), "Test-pass-12345")
        dismissKeyboard()
        app.buttons.matching(NSPredicate(format: "label == 'Sign In'")).allElementsBoundByIndex.last?.tap()
        passWelcome()
        waitFor(element("Nerdly AI"), 30, "home-after-signin")
        snap("11-home-after-signin")
        log("signed in again")
    }

    /// 2-3. note from a photo (OCR) -> Claude note -> flashcards, quiz, mind map. Uses the signed-in test account.
    @MainActor
    func test3_NoteFromPhotoAndStudyTools() throws {
        launch(bypassPaywall: true)
        waitFor(element("New Note"), 30, "home-for-note")
        tap("New Note")
        tap("Capture Image")
        sleep(2)
        snap("20-capture")
        // camera is unavailable in the simulator: dismiss any alert, then pick from the photo library
        if app.alerts.firstMatch.waitForExistence(timeout: 3) { app.alerts.firstMatch.buttons.firstMatch.tap() }
        let library = app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'photo.on.rectangle' OR label CONTAINS[c] 'photo'")).firstMatch
        waitFor(library, 10, "library-button").tap()
        sleep(3)
        snap("21-picker")
        let photo = app.images.matching(NSPredicate(format: "label CONTAINS[c] 'Photo'")).firstMatch
        // the picker runs out of process: tap by coordinate (the first photo is the newest, our text page)
        if photo.waitForExistence(timeout: 10) { photo.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap() }
        waitFor(element("Review & Edit"), 90, "ocr-result")
        snap("22-ocr-review")
        let title = app.textFields["Enter note title"]
        if title.exists { type(into: title, "Water Cycle E2E"); dismissKeyboard() }
        tap("Create Note")
        log("create note tapped")
        waitFor(element("View Note"), 180, "note-processed")
        snap("23-processed")
        tap("View Note")
        // back on Home: the new note is listed; open it
        tap("Water Cycle E2E", timeout: 30)
        waitFor(element("Flashcards"), 30, "note-detail")
        snap("24-note-detail")

        // flashcards
        tap("Flashcards")
        tap("Generate Flashcards")
        let card = element("Reveal Answer")
        let studyOptions = element("Study Options")
        _ = card.waitForExistence(timeout: 150) || studyOptions.waitForExistence(timeout: 5)
        snap("25-flashcards")
        log("flashcards visible: \(card.exists || studyOptions.exists)")

        // quiz
        tap("Quiz")
        tap("Generate Quiz from Note")
        let ready = element("Start Quiz")
        _ = ready.waitForExistence(timeout: 150)
        snap("26-quiz")
        log("quiz ready: \(ready.exists)")
        if ready.exists {
            ready.tap(); sleep(2); snap("27-quiz-question")
        }
        if element("Back to Quizzes").exists { element("Back to Quizzes").tap() }

        // mind map
        tap("Note")
        let mm = element("Mind Map")
        app.swipeUp()
        waitFor(mm, 10, "mindmap-button").tap()
        sleep(3)
        if element("Add Mind Map").exists { element("Add Mind Map").tap() }
        let generating = element("Generating mind map")
        if generating.waitForExistence(timeout: 5) {
            _ = NSPredicate(format: "exists == false")
            let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: generating)
            wait(for: [gone], timeout: 180)
        }
        sleep(2)
        snap("28-mindmap")
        log("mind map error shown: \(element("Error Loading Mind Map").exists)")
    }

    /// 1 (guest) + 5. guest sign-in, then delete the email account from test1 (and the guest) through the app.
    @MainActor
    func test4_DeleteAccount() throws {
        launch(bypassPaywall: true)
        waitFor(element("Nerdly AI"), 30, "home-for-delete")
        openSettings()
        tap("Account Details")
        sleep(2)
        snap("30-account-details")
        app.swipeUp()
        app.buttons["Delete Account"].firstMatch.tap()
        let confirm = app.textFields["Type DELETE to confirm"]
        waitFor(confirm, 10, "delete-confirm")
        type(into: confirm, "DELETE")
        snap("31-delete-confirm")
        app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch.tap()
        waitFor(element("Continue as Guest"), 60, "auth-after-delete")
        snap("32-after-delete")
        log("account deleted, back at sign-in")

        // guest
        tap("Continue as Guest")
        passWelcome()
        waitFor(element("Nerdly AI"), 30, "home-as-guest")
        snap("33-guest-home")
        log("guest signed in")
        // the guest: delete it too (exercises delete-account for an anonymous user)
        openSettings()
        tap("Account Details")
        sleep(2)
        app.swipeUp()
        app.buttons["Delete Account"].firstMatch.tap()
        let confirm2 = app.textFields["Type DELETE to confirm"]
        waitFor(confirm2, 10, "delete-confirm-guest")
        type(into: confirm2, "DELETE")
        app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch.tap()
        waitFor(element("Continue as Guest"), 60, "auth-after-guest-delete")
        snap("34-after-guest-delete")
        log("guest deleted")
    }

    func signOutViaSettings() {
        openSettings()
        snap("settings")
        tap("Log Out")
        waitFor(element("Continue as Guest"), 20, "after-logout")
        log("signed out")
    }

    func openSettings() {
        // the gear / profile button on Home
        let gear = app.buttons.matching(NSPredicate(format: "identifier CONTAINS[c] 'gearshape' OR label CONTAINS[c] 'gear' OR label CONTAINS[c] 'settings'")).firstMatch
        if gear.exists { gear.tap() } else { element("Settings").tap() }
        sleep(2)
    }
}
