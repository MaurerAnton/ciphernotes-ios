// SPDX-License-Identifier: AGPL-3.0-only

import XCTest

final class CipherNotesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launchApp(arguments: [String] = [], environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-unlocked"] + arguments
        for (key, value) in environment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        return app
    }

    func testSeededListFilterAndSearchFlow() {
        let app = launchApp(
            arguments: ["--ui-testing-reset"],
            environment: [
                "UI_TEST_SEED_NOTES": "1",
                "UI_TEST_LOCK_ENABLED": "0"
            ]
        )

        let title = app.staticTexts["list_screen_title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))

        let welcomeCard = app.buttons["note_card_seed-welcome-note"]
        let checklistCard = app.buttons["note_card_seed-checklist-note"]
        XCTAssertTrue(welcomeCard.waitForExistence(timeout: 5))
        XCTAssertTrue(checklistCard.waitForExistence(timeout: 5))

        // Filter to Checklists only
        app.buttons["filter_todo"].tap()
        XCTAssertTrue(checklistCard.waitForExistence(timeout: 3))
        XCTAssertFalse(welcomeCard.exists)

        // Filter to Text Notes only
        app.buttons["filter_note"].tap()
        XCTAssertTrue(welcomeCard.waitForExistence(timeout: 3))
        XCTAssertFalse(checklistCard.exists)

        // Back to All and search
        app.buttons["filter_all"].tap()
        let searchField = app.textFields["search_notes_field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 3))
        searchField.tap()
        searchField.typeText("Security")
        XCTAssertTrue(checklistCard.waitForExistence(timeout: 3))
        XCTAssertFalse(welcomeCard.exists)

        // Clear search restores both
        app.buttons["clear_search_button"].tap()
        XCTAssertTrue(welcomeCard.waitForExistence(timeout: 3))
    }

    func testCreateTextNoteEditEncryptAndUnlockFlow() {
        let app = launchApp(
            arguments: ["--ui-testing-reset"],
            environment: [
                "UI_TEST_SEED_NOTES": "0",
                "UI_TEST_LOCK_ENABLED": "0"
            ]
        )

        let addButton = app.buttons["add_note_fab"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 10))
        addButton.tap()

        let createTextButton = app.buttons["create_text_note_button"]
        XCTAssertTrue(createTextButton.waitForExistence(timeout: 5))
        createTextButton.tap()

        let titleField = app.textFields["editor_title_field"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 10))
        titleField.tap()
        titleField.typeText("Vault Entry")

        let contentField = app.textViews["editor_content_field"]
        XCTAssertTrue(contentField.waitForExistence(timeout: 5))
        contentField.tap()
        contentField.typeText("Encrypted secret payload")

        // Toggle preview mode
        app.buttons["editor_preview_button"].tap()
        XCTAssertTrue(app.staticTexts["Vault Entry"].waitForExistence(timeout: 5))
        app.buttons["editor_preview_button"].tap()

        // Encrypt note
        app.buttons["editor_encrypt_button"].tap()
        let passwordField = app.secureTextFields["encrypt_password_field"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5))
        passwordField.tap()
        passwordField.typeText("secret99")

        let confirmField = app.secureTextFields["encrypt_confirm_field"]
        confirmField.tap()
        confirmField.typeText("secret99")

        app.buttons["encrypt_confirm_button"].tap()

        let lockedHeader = app.staticTexts["locked_note_title"]
        XCTAssertTrue(lockedHeader.waitForExistence(timeout: 10))

        // Unlock with wrong password first
        let unlockField = app.secureTextFields["unlock_password_field"]
        XCTAssertTrue(unlockField.waitForExistence(timeout: 5))
        unlockField.tap()
        unlockField.typeText("wrong")
        app.buttons["unlock_note_button"].tap()

        XCTAssertTrue(app.staticTexts["unlock_error_label"].waitForExistence(timeout: 5))

        // Unlock with correct password
        unlockField.tap()
        unlockField.typeText("secret99")
        app.buttons["unlock_note_button"].tap()

        XCTAssertTrue(app.textFields["editor_title_field"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["editor_title_field"].value as? String, "Vault Entry")
    }

    func testCreateChecklistAndToggleTaskFlow() {
        let app = launchApp(
            arguments: ["--ui-testing-reset"],
            environment: [
                "UI_TEST_SEED_NOTES": "0",
                "UI_TEST_LOCK_ENABLED": "0"
            ]
        )

        let addButton = app.buttons["add_note_fab"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 10))
        addButton.tap()

        let createChecklistButton = app.buttons["create_checklist_button"]
        XCTAssertTrue(createChecklistButton.waitForExistence(timeout: 5))
        createChecklistButton.tap()

        let todoTitle = app.textFields["todo_title_field"]
        XCTAssertTrue(todoTitle.waitForExistence(timeout: 10))
        todoTitle.tap()
        todoTitle.typeText("Daily Tasks")

        // Add an item and verify progress updates
        app.buttons["todo_add_item_button"].tap()
        let progressLabel = app.staticTexts["todo_progress_label"]
        XCTAssertTrue(progressLabel.waitForExistence(timeout: 5))
        XCTAssertTrue(progressLabel.label.contains("/2 tasks done"))
    }

    func testSettingsScreenNavigationAndLicenses() {
        let app = launchApp(
            arguments: ["--ui-testing-reset"],
            environment: [
                "UI_TEST_SEED_NOTES": "1",
                "UI_TEST_LOCK_ENABLED": "0"
            ]
        )

        let settingsButton = app.buttons["open_settings_button"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10))
        settingsButton.tap()

        let exportButton = app.buttons["settings_export_backup_button"]
        XCTAssertTrue(exportButton.waitForExistence(timeout: 5))

        app.swipeUp()
        app.swipeUp()
        let licensesButton = app.buttons["settings_licenses_button"]
        XCTAssertTrue(licensesButton.waitForExistence(timeout: 5))
        licensesButton.tap()
        XCTAssertTrue(app.buttons["licenses_close_button"].waitForExistence(timeout: 5))
        app.buttons["licenses_close_button"].tap()
    }

    func testAppLockPinUnlockFlow() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-reset"]
        app.launchEnvironment["UI_TEST_LOCK_ENABLED"] = "1"
        app.launchEnvironment["UI_TEST_LOCK_PIN"] = "2468"
        app.launchEnvironment["UI_TEST_SEED_NOTES"] = "0"
        app.launch()

        let lockTitle = app.staticTexts["app_lock_title"]
        XCTAssertTrue(lockTitle.waitForExistence(timeout: 10))

        // Enter wrong PIN -> stays locked
        for digit in ["1", "1", "1", "1"] {
            app.buttons["pin_key_\(digit)"].tap()
        }
        XCTAssertTrue(lockTitle.exists)

        // Enter correct PIN -> unlocks
        for digit in ["2", "4", "6", "8"] {
            app.buttons["pin_key_\(digit)"].tap()
        }
        XCTAssertTrue(app.staticTexts["list_screen_title"].waitForExistence(timeout: 10))
    }
}
