import XCTest

@MainActor
final class CountdownTripFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["COUNTDOWN_UI_TEST_HX_ACCOUNT"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_UNAVAILABLE"] = "1"
        app.launchArguments.append("-countdown-ui-test-hx-account")
    }

    func testHomeGridCardOpensCountdownDetail() {
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["pinyata-toolbar-logo"].waitForExistence(timeout: 3))
        let cards = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
        XCTAssertTrue(card.label.localizedCaseInsensitiveContains("View countdown"))

        let navigationTitle = app.staticTexts["home-page-title"]
        let supportingCopy = app.staticTexts["Everything worth looking forward to."]
        XCTAssertTrue(navigationTitle.exists)
        XCTAssertTrue(supportingCopy.exists)
        XCTAssertEqual(
            supportingCopy.frame.minX,
            navigationTitle.frame.minX,
            accuracy: 1,
            "Home supporting copy must align with the navigation title"
        )
        XCTAssertEqual(
            card.frame.minX,
            navigationTitle.frame.minX,
            accuracy: 1,
            "Home cards must align with the navigation title"
        )

        let windowFrame = app.windows.firstMatch.frame
        for index in 0..<cards.count {
            let frame = cards.element(boundBy: index).frame
            XCTAssertGreaterThan(frame.width, 0)
            XCTAssertEqual(frame.height, 280, accuracy: 1)
            XCTAssertGreaterThanOrEqual(frame.minX, windowFrame.minX)
            XCTAssertLessThanOrEqual(
                frame.maxX,
                windowFrame.maxX + 1,
                "Home card \(index) overflowed its fixed grid column"
            )
        }

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Glass countdown home grid"
        attachment.lifetime = .keepAlways
        add(attachment)

        card.tap()
        XCTAssertTrue(app.navigationBars["Countdown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Countdown"].isSelected)
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
    }

    func testHomeCreateTileOpensNewCountdownFlow() {
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let createTile = app.buttons["create-countdown-card"]

        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }

        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        XCTAssertTrue(createTile.isHittable)
        XCTAssertEqual(createTile.frame.height, 280, accuracy: 1)

        let windowFrame = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(createTile.frame.minX, windowFrame.minX)
        XCTAssertLessThanOrEqual(createTile.frame.maxX, windowFrame.maxX + 1)

        createTile.tap()
        XCTAssertTrue(app.navigationBars["New countdown"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Make a countdown"].exists)
        XCTAssertFalse(app.buttons["pinyata-route-manual"].exists)
    }

    func testPinyataMagicQuickCreateReviewsAndCreatesCountdown() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let magicRoute = app.buttons["pinyata-route-quickCreate"]
        XCTAssertTrue(magicRoute.waitForExistence(timeout: 3))
        XCTAssertTrue(magicRoute.isHittable)
        magicRoute.tap()

        XCTAssertTrue(app.navigationBars["Pinyata Magic"].waitForExistence(timeout: 3))
        let input = app.textViews["pinyata-magic-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText("Barcelona in six weeks")

        let generate = app.buttons["pinyata-magic-generate"]
        XCTAssertTrue(generate.isHittable)
        generate.tap()

        XCTAssertTrue(app.staticTexts["Ready to count down"].waitForExistence(timeout: 5))
        assertPinyataTitle(prefix: "Barcelona", emoji: "🇪🇸")
        verifyPinyataDatesAreOptionalToEdit()

        let changeDetails = app.buttons["pinyata-change-details"]
        let changeReminders = app.buttons["pinyata-change-reminders"]
        XCTAssertTrue(changeReminders.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(
            changeReminders.frame.minY,
            changeDetails.frame.maxY,
            "Change reminders should sit directly below Change details"
        )
        changeReminders.tap()
        XCTAssertTrue(app.navigationBars["Reminders"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["pinyata-reminders-save"].exists)
        app.navigationBars["Reminders"].buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Ready to count down"].waitForExistence(timeout: 3))

        app.buttons["pinyata-change-details"].tap()
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        let backToSummary = app.navigationBars["Pinyata Magic"]
            .buttons["Back to summary"]
        XCTAssertTrue(backToSummary.waitForExistence(timeout: 3))
        backToSummary.tap()
        XCTAssertTrue(
            app.staticTexts["Ready to count down"].waitForExistence(timeout: 3)
        )
        assertPinyataTitle(prefix: "Barcelona", emoji: "🇪🇸")

        let outboundCard = app.buttons["pinyata-flight-card-outbound"]
        scrollToHittable(outboundCard)
        XCTAssertTrue(outboundCard.isHittable)
        outboundCard.tap()
        XCTAssertTrue(
            app.navigationBars["Change outbound flight"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.staticTexts["pinyata-flight-stage-outbound"].exists)
        app.navigationBars["Change outbound flight"].buttons["Cancel"].tap()

        let returnCard = app.buttons["pinyata-flight-card-return"]
        scrollToHittable(returnCard)
        XCTAssertTrue(returnCard.isHittable)
        returnCard.tap()
        XCTAssertTrue(
            app.navigationBars["Change return flight"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.staticTexts["pinyata-flight-stage-return"].exists)
        app.navigationBars["Change return flight"].buttons["Cancel"].tap()

        let chooseFlights = app.buttons["pinyata-choose-flights"]
        XCTAssertTrue(chooseFlights.waitForExistence(timeout: 5))
        scrollToHittable(chooseFlights)
        XCTAssertTrue(chooseFlights.isHittable)
        chooseFlights.tap()
        XCTAssertTrue(app.navigationBars["Update flights"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.staticTexts["pinyata-flight-stage-outbound"]
                .waitForExistence(timeout: 3)
        )
        let outboundResult = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "pinyata-flight-result-")
        ).firstMatch
        XCTAssertTrue(outboundResult.waitForExistence(timeout: 3))
        XCTAssertTrue(
            outboundResult.label.localizedCaseInsensitiveContains("Predicted"),
            "The flight Pinyata predicted should be marked in the outbound list"
        )
        outboundResult.tap()

        XCTAssertTrue(
            app.staticTexts["pinyata-flight-stage-return"]
                .waitForExistence(timeout: 5)
        )
        let returnResult = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "pinyata-flight-result-")
        ).firstMatch
        XCTAssertTrue(returnResult.waitForExistence(timeout: 3))
        XCTAssertTrue(
            returnResult.label.localizedCaseInsensitiveContains("Predicted"),
            "The flight Pinyata predicted should be marked in the return list"
        )
        returnResult.tap()

        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Confirmed")
            ).firstMatch.waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-flight-card-outbound"].exists
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-flight-card-return"].exists
        )
        XCTAssertGreaterThanOrEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Confirmed")
            ).count,
            2
        )
        let create = app.buttons["pinyata-magic-create"]
        for _ in 0..<5 where !create.exists || !create.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(create.isHittable)
        capture("Pinyata Magic proposal")
        create.tap()

        assertCountdownTitle(prefix: "Barcelona", emoji: "🇪🇸")
        XCTAssertTrue(app.buttons["Countdown"].isSelected)
    }

    func testPinyataMagicStartsWithScreenshotAndCreatesCountdown() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_BOOKING_TEXT"] =
            "Flight to Barcelona, returning seven days later"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let importRoute = app.buttons["pinyata-route-bookingImport"]
        XCTAssertTrue(importRoute.waitForExistence(timeout: 3))
        XCTAssertTrue(importRoute.isHittable)
        importRoute.tap()

        XCTAssertTrue(app.navigationBars["Start with screenshot"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.textViews["pinyata-magic-input"].exists)
        let upload = app.buttons["pinyata-booking-screenshot"]
        XCTAssertTrue(upload.waitForExistence(timeout: 3))
        XCTAssertTrue(upload.isHittable)
        upload.tap()

        XCTAssertTrue(app.staticTexts["Ready to count down"].waitForExistence(timeout: 5))
        assertPinyataTitle(prefix: "Barcelona", emoji: "🇪🇸")
        XCTAssertTrue(app.staticTexts["LGW → BCN"].exists)
        verifyPinyataDatesAreOptionalToEdit()
        XCTAssertTrue(app.buttons["pinyata-choose-flights"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Predicted")
            ).firstMatch
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-flight-card-outbound"].exists
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-flight-card-return"].exists
        )
        XCTAssertTrue(
            staticText(containing: "Smart reminders · Milestones")
                .waitForExistence(timeout: 3)
        )
        scrollToHittable(app.buttons["pinyata-choose-flights"])
        capture("Pinyata booking import proposal")

        let create = app.buttons["pinyata-magic-create"]
        for _ in 0..<5 where !create.exists || !create.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(create.isHittable)
        create.tap()

        assertCountdownTitle(prefix: "Barcelona", emoji: "🇪🇸")
        XCTAssertTrue(app.buttons["Countdown"].isSelected)
        XCTAssertTrue(
            staticText(containing: "Predicted flight details")
                .waitForExistence(timeout: 3)
        )

        tapButton("Edit")
        XCTAssertTrue(
            app.navigationBars["Edit countdown"].waitForExistence(timeout: 3)
        )
        let departureSelector = app.buttons["editor-departure-airport-selector"]
        scrollToHittable(departureSelector)
        XCTAssertTrue(departureSelector.waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.staticTexts["Pinyata predicted these flights"].exists
        )
        departureSelector.tap()
        XCTAssertTrue(app.navigationBars["Flying from"].waitForExistence(timeout: 3))
        let gatwick = app.buttons["editor-airport-LGW"]
        XCTAssertTrue(gatwick.waitForExistence(timeout: 3))
        gatwick.tap()

        let outboundSelector = app.buttons["editor-outbound-flight-selector"]
        XCTAssertTrue(outboundSelector.waitForExistence(timeout: 3))
        outboundSelector.tap()
        XCTAssertTrue(
            app.navigationBars["Choose outbound flight"].waitForExistence(timeout: 3)
        )
        let outboundFlight = app.buttons["editor-flight-result-VY7821"]
        XCTAssertTrue(outboundFlight.waitForExistence(timeout: 5))
        outboundFlight.tap()

        XCTAssertTrue(
            app.buttons["editor-return-flight-selector"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.buttons["editor-trip-staying-selector"].exists)
        XCTAssertFalse(app.switches["Add trip details"].exists)
        capture("Pinyata predicted trip editor")
    }

    func testPinyataMagicImportsAirlineAndTimesAndVerifiesBothFlights() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_BOOKING_TEXT"] =
            "Booking reference QW1234\nLGW -> BCN\nVueling\n12 AUG 2026\nOutbound 09:10 - 12:20\nReturn 18:25 - 19:45"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let importRoute = app.buttons["pinyata-route-bookingImport"]
        XCTAssertTrue(importRoute.waitForExistence(timeout: 3))
        importRoute.tap()

        XCTAssertTrue(app.navigationBars["Start with screenshot"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.textViews["pinyata-magic-input"].exists)
        let upload = app.buttons["pinyata-booking-screenshot"]
        XCTAssertTrue(upload.waitForExistence(timeout: 3))
        upload.tap()

        XCTAssertTrue(app.staticTexts["Ready to count down"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["VY7821"].exists)
        XCTAssertTrue(app.staticTexts["VY7820"].exists)
        XCTAssertTrue(app.staticTexts["18:25"].exists)
        XCTAssertFalse(app.staticTexts["19:45"].exists)
        XCTAssertGreaterThanOrEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Potential Match")
            ).count,
            2
        )
        XCTAssertEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Confirmed")
            ).count,
            0
        )
        XCTAssertEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Predicted")
            ).count,
            0
        )
        capture("Pinyata OCR flights verified")
    }

    func testPinyataMagicTripWithoutAirportCollectsItAndFindsFlights() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MISSING_AIRPORT"] = "1"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let magicRoute = app.buttons["pinyata-route-quickCreate"]
        XCTAssertTrue(magicRoute.waitForExistence(timeout: 3))
        magicRoute.tap()

        let input = app.textViews["pinyata-magic-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText("A trip to Barcelona in six weeks")
        app.buttons["pinyata-magic-generate"].tap()

        XCTAssertTrue(app.staticTexts["Ready to count down"].waitForExistence(timeout: 5))
        verifyPinyataDatesAreOptionalToEdit()
        XCTAssertTrue(
            staticText(containing: "Smart reminders · Milestones").exists
        )
        let chooseAirport = app.buttons["pinyata-choose-departure-airport"]
        XCTAssertTrue(chooseAirport.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["pinyata-magic-create"].isEnabled)
        chooseAirport.tap()

        XCTAssertTrue(app.navigationBars["Flying from"].waitForExistence(timeout: 3))
        let heathrow = app.buttons["pinyata-airport-LHR"]
        XCTAssertTrue(heathrow.waitForExistence(timeout: 3))
        XCTAssertTrue(heathrow.isHittable)
        heathrow.tap()

        XCTAssertTrue(
            app.buttons["pinyata-choose-flights"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Predicted")
            ).firstMatch.exists
        )
        XCTAssertTrue(app.staticTexts["LHR → BCN"].exists)
        capture("Pinyata collects departure airport before flight lookup")
    }

    func testPinyataMagicIcelandUsesKeflavikNotIcheon() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_ICELAND"] = "1"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let magicRoute = app.buttons["pinyata-route-quickCreate"]
        XCTAssertTrue(magicRoute.waitForExistence(timeout: 3))
        magicRoute.tap()

        let input = app.textViews["pinyata-magic-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText("I am flying to Iceland 1-4 Dec")
        app.buttons["pinyata-magic-generate"].tap()

        assertPinyataTitle(prefix: "Iceland", emoji: "🇮🇸")
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-outbound-summary"]
                .label
                .contains("1 December 2026")
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-return-summary"]
                .label
                .contains("4 December 2026")
        )
        verifyPinyataDatesAreOptionalToEdit()
        XCTAssertEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] %@", "ICN")
            ).count,
            0
        )

        let chooseFlights = app.buttons["pinyata-choose-flights"]
        XCTAssertTrue(chooseFlights.waitForExistence(timeout: 5))
        chooseFlights.tap()
        XCTAssertTrue(app.navigationBars["Update flights"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["pinyata-flight-stage-outbound"].exists)

        let keflavik = app.buttons["pinyata-flight-result-FI471"]
        XCTAssertTrue(keflavik.waitForExistence(timeout: 3))
        XCTAssertTrue(
            keflavik.label.localizedCaseInsensitiveContains("KEF")
        )
        capture("Pinyata outbound flight selection")
        keflavik.tap()

        XCTAssertTrue(
            app.staticTexts["pinyata-flight-stage-return"]
                .waitForExistence(timeout: 5)
        )
        let returnFlight = app.buttons["pinyata-flight-result-FI470"]
        XCTAssertTrue(returnFlight.waitForExistence(timeout: 3))
        capture("Pinyata return flight selection")
        returnFlight.tap()

        XCTAssertTrue(app.staticTexts["LGW → KEF"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] %@", "ICN")
            ).count,
            0
        )
        capture("Pinyata Iceland resolves through Traveller")
    }

    func testPinyataMagicGatwickToParisNeverSubstitutesBarcelona() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_PARIS"] = "1"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let magicRoute = app.buttons["pinyata-route-quickCreate"]
        XCTAssertTrue(magicRoute.waitForExistence(timeout: 3))
        magicRoute.tap()

        let input = app.textViews["pinyata-magic-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText("Gatwick to Paris 1-4 Dec")
        app.buttons["pinyata-magic-generate"].tap()

        assertPinyataTitle(prefix: "Paris", emoji: "🇫🇷")
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-outbound-summary"]
                .label
                .contains("1 December 2026")
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-return-summary"]
                .label
                .contains("4 December 2026")
        )
        verifyPinyataDatesAreOptionalToEdit()
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@", "Predicted")
            ).firstMatch.exists
        )
        XCTAssertTrue(
            staticText(containing: "Smart reminders · Milestones").exists
        )
        let proposal = app.scrollViews["pinyata-magic-proposal"]
        XCTAssertTrue(proposal.exists)
        XCTAssertEqual(
            proposal.descendants(matching: .staticText).matching(
                NSPredicate(format: "label CONTAINS[c] %@", "Barcelona")
            ).count,
            0
        )
        capture("Pinyata Paris proposal uses dates immediately")

        app.buttons["pinyata-trip-dates-edit"].tap()
        let dateNavigation = app.navigationBars["Trip dates"]
        XCTAssertTrue(dateNavigation.waitForExistence(timeout: 3))
        XCTAssertTrue(app.datePickers["pinyata-trip-outbound-date"].exists)
        XCTAssertTrue(app.datePickers["pinyata-trip-return-date"].exists)
        let cancelDateChange = dateNavigation.buttons["Cancel"]
        XCTAssertTrue(cancelDateChange.isHittable)
        cancelDateChange.tap()
        XCTAssertTrue(proposal.waitForExistence(timeout: 3))

        let chooseFlights = app.buttons["pinyata-choose-flights"]
        XCTAssertTrue(chooseFlights.waitForExistence(timeout: 5))
        scrollToHittable(chooseFlights)
        chooseFlights.tap()

        XCTAssertTrue(app.navigationBars["Update flights"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["pinyata-flight-stage-outbound"].exists)
        let outbound = app.buttons["pinyata-flight-result-AF1381"]
        XCTAssertTrue(outbound.waitForExistence(timeout: 3))
        XCTAssertTrue(outbound.label.localizedCaseInsensitiveContains("CDG"))
        XCTAssertFalse(outbound.label.localizedCaseInsensitiveContains("BCN"))
        outbound.tap()

        XCTAssertTrue(
            app.staticTexts["pinyata-flight-stage-return"]
                .waitForExistence(timeout: 5)
        )
        let inbound = app.buttons["pinyata-flight-result-AF1180"]
        XCTAssertTrue(inbound.waitForExistence(timeout: 3))
        XCTAssertTrue(inbound.label.localizedCaseInsensitiveContains("CDG"))
        inbound.tap()

        XCTAssertTrue(app.staticTexts["LGW → CDG"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            proposal.descendants(matching: .staticText).matching(
                NSPredicate(format: "label CONTAINS[c] %@", "Barcelona")
            ).count,
            0
        )
        capture("Pinyata Paris flights selected")
    }

    func testPinyataMagicDictatedMondayToFridayKeepsTheStatedDays() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_PARIS"] = "1"
        app.launch()

        let createTile = app.buttons["create-countdown-card"]
        for _ in 0..<12 where !createTile.exists || !createTile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(createTile.waitForExistence(timeout: 3))
        createTile.tap()

        let magicRoute = app.buttons["pinyata-route-quickCreate"]
        XCTAssertTrue(magicRoute.waitForExistence(timeout: 3))
        magicRoute.tap()

        let input = app.textViews["pinyata-magic-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText(
            "I'm going to Paris on Monday, and I'm coming back on Friday."
        )
        app.buttons["pinyata-magic-generate"].tap()

        assertPinyataTitle(prefix: "Paris", emoji: "🇫🇷")

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let todayWeekday = calendar.component(.weekday, from: today)
        let mondayOffset = (2 - todayWeekday + 7) % 7
        let monday = calendar.date(
            byAdding: .day,
            value: mondayOffset,
            to: today
        )!
        let friday = calendar.date(byAdding: .day, value: 4, to: monday)!
        let expectedMonday = monday.formatted(
            .dateTime.day().month(.wide).year()
        )
        let expectedFriday = friday.formatted(
            .dateTime.day().month(.wide).year()
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-outbound-summary"]
                .label.contains(expectedMonday)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["pinyata-trip-return-summary"]
                .label.contains(expectedFriday)
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["pinyata-trip-outbound-summary"]
                .label.localizedCaseInsensitiveContains("Sunday")
        )
        capture("Pinyata dictated Monday to Friday")
    }

    func testPinyataMagicNaturalEditReviewsOnlyChangesBeforeApplying() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launch()

        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        tapButton("Edit")
        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))

        let magicEdit = app.buttons["pinyata-magic-edit"]
        XCTAssertTrue(magicEdit.waitForExistence(timeout: 3))
        XCTAssertTrue(magicEdit.isHittable)
        magicEdit.tap()

        let input = app.textViews["pinyata-magic-edit-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.tap()
        input.typeText("Make it violet and remind me weekly")

        let preview = app.buttons["pinyata-magic-edit-generate"]
        XCTAssertTrue(preview.isHittable)
        preview.tap()

        XCTAssertTrue(app.staticTexts["Here’s what will change"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["COLOUR"].exists)
        XCTAssertTrue(app.staticTexts["REMINDERS"].exists)
        XCTAssertFalse(app.staticTexts["NAME"].exists)
        capture("Pinyata natural edit review")

        let apply = app.buttons["pinyata-magic-edit-apply"]
        XCTAssertTrue(apply.isHittable)
        apply.tap()

        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Violet"].exists)
        app.buttons["editor-cancel-button"].tap()
    }

    func testPinyataMagicReminderSuggestionRequiresExplicitApply() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] = "1"
        app.launch()

        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        tapButton("Edit")
        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))

        let suggest = app.buttons["pinyata-reminder-suggest"]
        for _ in 0..<8 where !suggest.exists || !suggest.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(suggest.waitForExistence(timeout: 3))
        XCTAssertTrue(suggest.isHittable)
        suggest.tap()

        let apply = app.buttons["pinyata-reminder-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Milestones build excitement without sending too many reminders."].exists)
        capture("Pinyata reminder suggestion")

        apply.tap()
        XCTAssertFalse(app.buttons["pinyata-reminder-apply"].exists)
        XCTAssertTrue(app.staticTexts["Milestones"].exists)
        app.buttons["editor-cancel-button"].tap()
    }

    func testWidgetPromotionShowsRealPreviewAndThreeStepGuide() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_WIDGET_STATUS"] = "missing"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let card = app.buttons["widget-promotion-card"]

        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(card.isHittable)
        card.tap()

        XCTAssertTrue(app.staticTexts["Keep it on your Home Screen"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["widget-promotion-preview"].exists
        )
        let showHow = app.buttons["widget-promotion-show-how"]
        XCTAssertTrue(showHow.isHittable)
        showHow.tap()

        XCTAssertTrue(app.staticTexts["Add it in three taps"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Touch and hold"].exists)
        XCTAssertTrue(app.staticTexts["Add a widget"].exists)
        XCTAssertTrue(app.staticTexts["Find Countdown"].exists)
        XCTAssertTrue(app.buttons["widget-promotion-complete"].isHittable)
        capture("Widget installation guide")
    }

    func testHolidayCountdownShowsLinkedHolidayExtrasAction() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_HX_LINKED"] = "1"
        app.launch()

        let cards = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()

        let openTrip = app.buttons["holiday-extras-open-trip"]
        XCTAssertTrue(openTrip.waitForExistence(timeout: 5))
        XCTAssertTrue(openTrip.isHittable)
        XCTAssertFalse(app.buttons["holiday-extras-add-trip"].exists)
        capture("Linked Holiday Extras trip")
    }

    func testExistingHolidayCanStartHolidayExtrasLinkFlow() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_HX_UNLINKED"] = "1"
        app.launch()

        let cards = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()

        let addTrip = app.buttons["holiday-extras-add-trip"]
        XCTAssertTrue(addTrip.waitForExistence(timeout: 5))
        XCTAssertTrue(addTrip.isHittable)
        XCTAssertFalse(app.buttons["holiday-extras-open-trip"].exists)
        addTrip.tap()

        XCTAssertTrue(app.navigationBars["Add to Holiday Extras"].waitForExistence(timeout: 3))
        let email = app.textFields["holiday-extras-email"]
        XCTAssertTrue(email.exists)
        XCTAssertTrue(email.isHittable)
        capture("Link an existing holiday")

        let submit = app.buttons["holiday-extras-account-submit"]
        XCTAssertTrue(submit.exists)
        XCTAssertTrue(submit.isEnabled)
        XCTAssertTrue(submit.isHittable)
        submit.tap()

        let openTrip = app.buttons["holiday-extras-open-trip"]
        XCTAssertTrue(openTrip.waitForExistence(timeout: 5))
        XCTAssertTrue(openTrip.isHittable)
        XCTAssertFalse(app.buttons["holiday-extras-add-trip"].exists)
        capture("Existing holiday linked")
    }

    func testCountdownActionsUseEqualHeights() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_ACTION_BUTTONS"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdown"].waitForExistence(timeout: 5))
        verifyCountdownActionButtonHeights()
        capture("Equal-height countdown actions")
    }

    func testPhotoCanBePositionedSeparatelyForCountdownAndWidget() {
        app.launchArguments.append("-countdown-ui-test-photo-crop")
        app.launch()

        let countdownScreen = app.descendants(matching: .any)[
            "photo-crop-countdown-screen"
        ]
        let canvas = app.descendants(matching: .any)["photo-crop-canvas"]
        let zoom = app.sliders["photo-crop-zoom"]
        let continueButton = app.buttons["photo-crop-continue"]

        XCTAssertTrue(countdownScreen.waitForExistence(timeout: 5))
        XCTAssertTrue(canvas.waitForExistence(timeout: 3))
        XCTAssertTrue(canvas.isHittable)
        XCTAssertTrue(zoom.exists)
        XCTAssertTrue(continueButton.exists)
        XCTAssertTrue(continueButton.isHittable)

        canvas.pinch(withScale: 1.45, velocity: 1)
        let countdownStart = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let countdownEnd = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.38))
        countdownStart.press(forDuration: 0.15, thenDragTo: countdownEnd)
        capture("Countdown photo crop")

        continueButton.tap()

        let widgetScreen = app.descendants(matching: .any)["photo-crop-widget-screen"]
        let saveButton = app.buttons["photo-crop-save"]
        XCTAssertTrue(widgetScreen.waitForExistence(timeout: 3))
        XCTAssertTrue(canvas.exists)
        XCTAssertTrue(canvas.isHittable)
        XCTAssertTrue(saveButton.exists)
        XCTAssertTrue(saveButton.isHittable)

        canvas.pinch(withScale: 1.25, velocity: 1)
        let widgetStart = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let widgetEnd = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.58))
        widgetStart.press(forDuration: 0.15, thenDragTo: widgetEnd)
        capture("Widget photo crop")

        saveButton.tap()
        XCTAssertTrue(app.navigationBars["Countdown"].waitForExistence(timeout: 5))
        XCTAssertFalse(widgetScreen.exists)
    }

    func testHomeRoutesToSwipeableCountdownsAndPast() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_NAVIGATION"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))

        tapButton("Past")
        XCTAssertTrue(app.navigationBars["Past"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["past-page-title"].exists)
        XCTAssertTrue(app.staticTexts["Past navigation countdown"].exists)
        capture("Past tab")

        let pastRow = app.buttons["past-countdown-row-00000000-0000-0000-0000-000000000103"]
        XCTAssertTrue(pastRow.waitForExistence(timeout: 3))
        pastRow.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Past navigation countdown"].exists)

        tapButton("Home")
        let futureCard = app.buttons[
            "countdown-card-00000000-0000-0000-0000-000000000101"
        ]
        for _ in 0..<12 where !futureCard.exists || !futureCard.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(futureCard.waitForExistence(timeout: 3))
        XCTAssertTrue(futureCard.isHittable)
        futureCard.tap()

        XCTAssertTrue(app.navigationBars["Countdown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Countdown"].isSelected)
        XCTAssertTrue(app.staticTexts["Navigation beach trip"].waitForExistence(timeout: 3))
        capture("Countdown tab selected from Home")

        let position = app.staticTexts["countdown-page-position"]
        XCTAssertTrue(position.waitForExistence(timeout: 3))
        let firstPosition = position.label
        let pager = app.descendants(matching: .any)["countdown-pager"]
        XCTAssertTrue(pager.exists)
        pager.swipeLeft()
        let movedPage = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", firstPosition),
            object: position
        )
        XCTAssertEqual(XCTWaiter.wait(for: [movedPage], timeout: 4), .completed)
        capture("Countdown tab after horizontal swipe")
    }

    func testHolidayLifecycleCelebratesAndShowsWelcomeHome() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_LIFECYCLE"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))

        let activeCard = app.buttons[
            "countdown-card-00000000-0000-0000-0000-000000000104"
        ]
        for _ in 0..<10 where !activeCard.exists || !activeCard.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(activeCard.waitForExistence(timeout: 3))
        XCTAssertTrue(
            activeCard.label.localizedCaseInsensitiveContains("On holiday now")
        )
        activeCard.tap()

        XCTAssertTrue(
            app.staticTexts["countdown-celebration"]
                .waitForExistence(timeout: 2)
        )
        let onHoliday = app.descendants(matching: .any)[
            "countdown-lifecycle-on-holiday"
        ]
        XCTAssertTrue(onHoliday.waitForExistence(timeout: 5))
        capture("On holiday celebration")

        tapButton("Past")
        let welcomeHomeRow = app.buttons[
            "past-countdown-row-00000000-0000-0000-0000-000000000105"
        ]
        XCTAssertTrue(welcomeHomeRow.waitForExistence(timeout: 3))
        XCTAssertTrue(
            welcomeHomeRow.label.localizedCaseInsensitiveContains("Welcome home")
        )
        welcomeHomeRow.tap()

        let welcomeHome = app.descendants(matching: .any)[
            "countdown-lifecycle-welcome-home"
        ]
        XCTAssertTrue(welcomeHome.waitForExistence(timeout: 5))
        capture("Welcome home countdown")
    }

    func testBirthdayAtZeroSmashesPinyataBeforeCelebrating() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_BIRTHDAY_SMASH"] = "1"
        app.launchEnvironment["COUNTDOWN_UI_TEST_PORTRAIT_IMAGE"] = "1"
        app.launch()

        XCTAssertTrue(
            app.descendants(matching: .any)["birthday-pinata-smash"]
                .waitForExistence(timeout: 5)
        )

        let pinyata = app.buttons["birthday-pinata-button"]
        XCTAssertTrue(pinyata.waitForExistence(timeout: 3))
        XCTAssertTrue(pinyata.isHittable)
        XCTAssertFalse(app.staticTexts["countdown-celebration"].exists)
        let close = app.buttons["birthday-pinata-close"]
        XCTAssertTrue(close.exists)
        XCTAssertTrue(close.isHittable)
        XCTAssertGreaterThan(
            close.frame.minY,
            44,
            "The close button must clear the status bar"
        )
        let windowFrame = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(pinyata.frame.minX, windowFrame.minX)
        XCTAssertLessThanOrEqual(pinyata.frame.maxX, windowFrame.maxX)
        XCTAssertGreaterThanOrEqual(pinyata.frame.minY, windowFrame.minY)
        XCTAssertLessThanOrEqual(pinyata.frame.maxY, windowFrame.maxY)
        capture("Birthday Pinyata before the smash")

        for _ in 0..<3 {
            pinyata.tap()
        }

        Thread.sleep(forTimeInterval: 0.24)
        let crackedAttachment = XCTAttachment(screenshot: app.screenshot())
        crackedAttachment.name = "Birthday Pinyata cracked after three hits"
        crackedAttachment.lifetime = .keepAlways
        add(crackedAttachment)

        pinyata.tap()
        Thread.sleep(forTimeInterval: 0.24)
        let burstAttachment = XCTAttachment(screenshot: app.screenshot())
        burstAttachment.name = "Birthday Pinyata physically smashed open"
        burstAttachment.lifetime = .keepAlways
        add(burstAttachment)

        Thread.sleep(forTimeInterval: 0.42)
        let sweetsAttachment = XCTAttachment(screenshot: app.screenshot())
        sweetsAttachment.name = "Birthday sweets falling from the emptying Pinyata"
        sweetsAttachment.lifetime = .keepAlways
        add(sweetsAttachment)

        XCTAssertTrue(
            app.staticTexts["birthday-pinata-reveal-title"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertEqual(
            app.staticTexts["birthday-pinata-reveal-title"].label,
            "Jamie"
        )
        XCTAssertTrue(
            app.staticTexts["countdown-celebration"]
                .waitForExistence(timeout: 3)
        )
        let continueButton = app.buttons["birthday-pinata-continue"]
        XCTAssertTrue(continueButton.exists)
        XCTAssertTrue(continueButton.isHittable)
        capture("Birthday Pinyata reveal")

        continueButton.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["birthday-pinata-smash"]
                .waitForNonExistence(timeout: 3)
        )
    }

    func testHolidayExtrasAccountStepFitsAndCompletes() {
        app.launchArguments.append("-countdown-ui-test-account-screen")
        app.launch()

        tapButton("New countdown")
        XCTAssertTrue(app.staticTexts["Save with Holiday Extras"].waitForExistence(timeout: 3))

        let emailField = app.textFields["holiday-extras-email"]
        let createButton = app.buttons["create-holiday-countdown"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 3))
        XCTAssertTrue(createButton.exists)

        emailField.typeText("countdown-ui@holidayextras.test")
        XCTAssertTrue(createButton.isEnabled)
        XCTAssertTrue(createButton.isHittable)

        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(emailField.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(emailField.frame.maxX, window.maxX)
        XCTAssertGreaterThanOrEqual(createButton.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(createButton.frame.maxX, window.maxX)
        XCTAssertLessThanOrEqual(createButton.frame.maxY, window.maxY)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Holiday Extras account step with keyboard"
        attachment.lifetime = .keepAlways
        add(attachment)

        createButton.tap()
        XCTAssertTrue(app.staticTexts["UI account trip"].waitForExistence(timeout: 5))
    }

    func testHolidayExtrasAccountStepCanBeSkipped() {
        app.launchArguments.append("-countdown-ui-test-account-screen")
        app.launch()

        tapButton("New countdown")
        XCTAssertTrue(
            app.staticTexts["Save with Holiday Extras"]
                .waitForExistence(timeout: 3)
        )

        let createButton = app.buttons["create-holiday-countdown"]
        let skipButton = app.buttons["skip-holiday-extras-account"]
        XCTAssertTrue(createButton.waitForExistence(timeout: 3))
        XCTAssertTrue(skipButton.waitForExistence(timeout: 3))
        XCTAssertTrue(skipButton.isEnabled)
        XCTAssertTrue(skipButton.isHittable)
        XCTAssertGreaterThanOrEqual(
            skipButton.frame.minY,
            createButton.frame.maxY,
            "Skip should sit below the primary action"
        )

        skipButton.tap()
        XCTAssertTrue(
            app.staticTexts["UI account trip"].waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.textFields["holiday-extras-email"].exists)
    }

    func testHolidayExtrasTripInfoUsesBottomSheet() {
        app.launchArguments.append("-countdown-ui-test-account-screen")
        app.launch()

        tapButton("New countdown")
        XCTAssertTrue(
            app.staticTexts["Save with Holiday Extras"]
                .waitForExistence(timeout: 3)
        )

        let infoButton = app.buttons["holiday-extras-trip-info"]
        XCTAssertTrue(infoButton.waitForExistence(timeout: 3))
        XCTAssertTrue(infoButton.isHittable)
        infoButton.tap()

        let infoSheet = app.descendants(matching: .any)[
            "holiday-extras-trip-info-sheet"
        ]
        XCTAssertTrue(infoSheet.waitForExistence(timeout: 3))
        XCTAssertEqual(
            infoSheet.descendants(matching: .scrollView).count,
            0,
            "Trip information must fit without scrolling"
        )
        XCTAssertTrue(app.staticTexts["Add your trip"].exists)
        let logo = app.images["holiday-extras-trip-info-logo"]
        XCTAssertTrue(logo.exists)
        XCTAssertTrue(app.staticTexts["No retyping"].exists)
        XCTAssertTrue(app.staticTexts["Everything together"].exists)
        XCTAssertTrue(app.staticTexts["Ready in the app"].exists)
        XCTAssertTrue(
            app.staticTexts[
                "Your dates and flight details come with you."
            ].exists
        )
        XCTAssertTrue(
            app.staticTexts[
                "Add parking, hotels, lounges and more to your trip with a 10% discount."
            ].exists
        )
        XCTAssertTrue(
            app.staticTexts[
                "No login required — your trip magically appears in the Holiday Extras app."
            ].exists
        )
        XCTAssertFalse(
            app.staticTexts[
                "Your email creates or connects a free Holiday Extras account."
            ].exists
        )

        let windowFrame = app.windows.firstMatch.frame
        XCTAssertLessThan(infoSheet.frame.height, windowFrame.height * 0.72)
        XCTAssertGreaterThan(infoSheet.frame.height, windowFrame.height * 0.35)
        XCTAssertGreaterThan(infoSheet.frame.minY, windowFrame.minY)
        XCTAssertGreaterThan(
            infoSheet.frame.minX,
            windowFrame.minX,
            "The glass panel should float in from the leading screen edge"
        )
        XCTAssertLessThan(
            infoSheet.frame.maxX,
            windowFrame.maxX,
            "The glass panel should float in from the trailing screen edge"
        )
        XCTAssertGreaterThan(
            windowFrame.maxY - infoSheet.frame.maxY,
            6,
            "The glass panel should float above the bottom screen edge"
        )
        XCTAssertLessThan(
            windowFrame.maxY - infoSheet.frame.maxY,
            20,
            "The panel should still read as a bottom sheet"
        )

        let dismissButton = app.buttons[
            "holiday-extras-trip-info-dismiss"
        ]
        let closeButton = app.buttons[
            "holiday-extras-trip-info-close"
        ]
        XCTAssertTrue(dismissButton.exists)
        XCTAssertTrue(dismissButton.isHittable)
        XCTAssertGreaterThan(
            dismissButton.frame.width,
            infoSheet.frame.width * 0.75,
            "The primary dismissal action should be full width"
        )
        XCTAssertTrue(closeButton.exists)
        XCTAssertTrue(closeButton.isHittable)
        let closeTopInset = closeButton.frame.minY - infoSheet.frame.minY
        let closeTrailingInset = infoSheet.frame.maxX - closeButton.frame.maxX
        XCTAssertEqual(
            closeTopInset,
            closeTrailingInset,
            accuracy: 1,
            "The close button should have equal top and trailing spacing"
        )
        XCTAssertGreaterThanOrEqual(
            logo.frame.minY,
            infoSheet.frame.minY,
            "The Pinyata logo must stay inside the glass panel"
        )
        XCTAssertGreaterThanOrEqual(
            closeButton.frame.minY,
            infoSheet.frame.minY,
            "The close button must stay inside the glass panel"
        )
        XCTAssertLessThanOrEqual(
            dismissButton.frame.maxY,
            infoSheet.frame.maxY,
            "The primary dismissal action must stay inside the glass panel"
        )
        capture("Why add a trip to Holiday Extras")

        closeButton.tap()
        XCTAssertFalse(infoSheet.waitForExistence(timeout: 2))
        XCTAssertTrue(
            app.textFields["holiday-extras-email"].isHittable
        )

        infoButton.tap()
        XCTAssertTrue(infoSheet.waitForExistence(timeout: 2))
        infoSheet.swipeDown()
        XCTAssertFalse(
            infoSheet.waitForExistence(timeout: 2),
            "Trip information should dismiss with a downward swipe"
        )
    }

    func testExistingHolidayExtrasAccountVerifiesAndCreatesTrip() {
        app.launchArguments.append("-countdown-ui-test-account-screen")
        app.launchEnvironment["COUNTDOWN_UI_TEST_HX_EXISTING"] = "1"
        app.launch()

        tapButton("New countdown")
        let emailField = app.textFields["holiday-extras-email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 3))
        emailField.typeText("returning@holidayextras.test")
        tapHolidayExtrasSubmit()

        XCTAssertTrue(app.staticTexts["Check your inbox"].waitForExistence(timeout: 3))
        let codeField = app.textFields["holiday-extras-code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 3))
        codeField.typeText("12345")

        let verifyButton = app.buttons["create-holiday-countdown"]
        XCTAssertFalse(verifyButton.isEnabled)
        XCTAssertTrue(verifyButton.isHittable)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(codeField.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(codeField.frame.maxX, window.maxX)
        XCTAssertLessThanOrEqual(verifyButton.frame.maxY, window.maxY)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Returning Holiday Extras account verification"
        attachment.lifetime = .keepAlways
        add(attachment)

        codeField.typeText("6")
        XCTAssertTrue(app.staticTexts["UI account trip"].waitForExistence(timeout: 5))
    }

    func testRealStagingCreatesAccountAndTravellerTrip() throws {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_REAL_STAGING"] == "1" else {
            throw XCTSkip("Opt-in staging integration test")
        }

        app.launchEnvironment.removeValue(forKey: "COUNTDOWN_UI_TEST_HX_ACCOUNT")
        app.launchArguments.removeAll { $0 == "-countdown-ui-test-hx-account" }
        app.launchArguments.append("-countdown-ui-test-account-screen")
        app.launch()

        tapButton("New countdown")
        let emailField = app.textFields["holiday-extras-email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 3))
        let unique = UUID().uuidString.lowercased()
        emailField.typeText("countdown-\(unique)@holidayextras.test")

        tapHolidayExtrasSubmit()
        XCTAssertTrue(
            app.staticTexts["UI account trip"].waitForExistence(timeout: 30),
            "The app did not complete staging account authentication and Traveller trip creation"
        )
    }

    func testPortraitCustomImageCannotWidenCountdownDetail() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PORTRAIT_IMAGE"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))

        verifyCountdownTiles()

        let share = app.buttons["countdown-share-button"]
        XCTAssertTrue(share.exists)
        XCTAssertTrue(share.isHittable)
        let windowFrame = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(share.frame.minX, windowFrame.minX)
        XCTAssertLessThanOrEqual(share.frame.maxX, windowFrame.maxX)
        XCTAssertLessThan(share.frame.minY, windowFrame.maxY)
    }

    func testEditorSaveAndCancelUseFullWorkingTapTargets() {
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.isHittable)
        card.tap()

        let edit = app.buttons["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertTrue(edit.isHittable)
        XCTAssertGreaterThanOrEqual(edit.frame.width, 43.5)
        XCTAssertGreaterThanOrEqual(edit.frame.height, 43.5)
        edit.tap()

        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))
        let cancel = app.buttons["editor-cancel-button"]
        let save = app.buttons["editor-save-button"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        XCTAssertTrue(cancel.isHittable)
        XCTAssertTrue(save.isHittable)
        XCTAssertGreaterThanOrEqual(cancel.frame.width, 43.5)
        XCTAssertGreaterThanOrEqual(cancel.frame.height, 43.5)
        XCTAssertGreaterThanOrEqual(save.frame.width, 43.5)
        XCTAssertGreaterThanOrEqual(save.frame.height, 43.5)

        let name = app.textFields["editor-name-field"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        name.typeText("Edited countdown")
        save.tap()

        let eventTitle = app.staticTexts["countdown-event-title"]
        XCTAssertTrue(eventTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(eventTitle.label, "Edited countdown")
        XCTAssertFalse(app.navigationBars["Edit countdown"].exists)

        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(eventTitle.waitForExistence(timeout: 3))
        XCTAssertFalse(app.navigationBars["Edit countdown"].exists)
    }

    func testStandardSocialShareFitsEveryFormat() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_PORTRAIT_IMAGE"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))

        verifyShareFormats()
    }

    func testDeletesCountdownFromEditorWithConfirmation() {
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "countdown-card-"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()

        tapButton("Edit")
        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))

        let delete = app.buttons["delete-countdown-button"]
        for _ in 0..<6 where !delete.exists || !delete.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        XCTAssertTrue(delete.isHittable)
        delete.tap()

        let deleteChoices = app.buttons.matching(
            NSPredicate(format: "label == %@", "Delete countdown")
        ).allElementsBoundByIndex
        let confirmation = deleteChoices.first { $0.isHittable }
        XCTAssertNotNil(confirmation)
        let prompt = app.staticTexts["Delete this countdown?"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 3))
        XCTAssertLessThan(
            delete.frame.minY - prompt.frame.maxY,
            420,
            "The delete confirmation should be anchored above the delete row"
        )

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Delete confirmation anchored to destructive row"
        attachment.lifetime = .keepAlways
        add(attachment)

        confirmation?.tap()

        XCTAssertTrue(app.navigationBars["Countdown"].waitForExistence(timeout: 5))
    }

    func testCreatesBirthdayFromNameAndDateWithAnnualDefault() {
        app.launch()

        tapButton("New countdown")
        tapButton("Birthday")

        XCTAssertTrue(app.staticTexts["Whose birthday is it?"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["occasion-date-picker"].exists)
        XCTAssertTrue(app.staticTexts["Repeats every year · counts down to midday"].exists)
        XCTAssertFalse(app.switches["Repeat every year"].exists)
        XCTAssertFalse(app.switches["Count down to a specific time"].exists)

        let nameField = app.textFields["occasion-name-field"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Jamie")

        tapButton("Continue")
        XCTAssertTrue(app.staticTexts["How often would you like reminders?"].waitForExistence(timeout: 3))
        tapButton("Continue")
        XCTAssertTrue(app.navigationBars["New countdown"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Jamie"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["My holiday"].exists)
        capture("Birthday final preview")
        tapButton("Start countdown")
        XCTAssertTrue(app.staticTexts["Jamie"].waitForExistence(timeout: 5))

        if app.buttons["birthday-pinata-button"].waitForExistence(timeout: 1) {
            for _ in 0..<4 {
                app.buttons["birthday-pinata-button"].tap()
            }
            XCTAssertTrue(
                app.buttons["birthday-pinata-continue"]
                    .waitForExistence(timeout: 3)
            )
            XCTAssertTrue(
                app.staticTexts["countdown-celebration"]
                    .waitForExistence(timeout: 3)
            )
            app.buttons["birthday-pinata-continue"].tap()
        } else {
            XCTAssertTrue(
                app.staticTexts["countdown-celebration"]
                    .waitForExistence(timeout: 3)
            )
        }

        XCTAssertTrue(app.buttons["Countdown"].isSelected)
        let createdCountdownTitle = app.staticTexts["countdown-event-title"]
        XCTAssertTrue(createdCountdownTitle.waitForExistence(timeout: 3))
        XCTAssertEqual(
            createdCountdownTitle.label,
            "Jamie",
            "Creating a countdown must select its page in the Countdown tab"
        )
        XCTAssertTrue(app.buttons["countdown-add-photo-button"].isHittable)
        verifyCountdownTiles()

        tapButton("Edit")
        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["birthday-time-default"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["birthday-recurrence-default"].exists)
        XCTAssertFalse(app.switches["Repeat every year"].exists)
    }

    func testEachOccasionShowsOnlyItsRelevantOptions() {
        app.launch()

        let occasions: [(name: String, title: String, recurrence: String?)] = [
            ("Birthday", "Whose birthday is it?", nil),
            ("Wedding", "Whose big day is it?", "Repeat every year as an anniversary"),
            ("Festival", "Which festival?", "Repeat every year"),
            ("Milestone", "What are you working towards?", nil),
            ("Something else", "What are you counting down to?", "Repeat every year")
        ]

        for occasion in occasions {
            tapButton("New countdown")
            tapButton(occasion.name)

            XCTAssertTrue(app.staticTexts[occasion.title].waitForExistence(timeout: 3))
            // `waitForExistence` can succeed while the navigation push is still animating.
            // Let the visual state settle before recording the layout attachment.
            Thread.sleep(forTimeInterval: 0.6)
            XCTAssertTrue(app.textFields["occasion-name-field"].exists)
            XCTAssertTrue(app.descendants(matching: .any)["occasion-date-picker"].exists)

            if occasion.name == "Birthday" {
                XCTAssertTrue(app.staticTexts["Repeats every year · counts down to midday"].exists)
                XCTAssertFalse(app.switches["Count down to a specific time"].exists)
            } else {
                XCTAssertTrue(app.switches["Count down to a specific time"].exists)
            }

            if let recurrence = occasion.recurrence {
                XCTAssertTrue(app.switches[recurrence].exists)
            } else {
                XCTAssertFalse(app.switches["Repeat every year"].exists)
                XCTAssertFalse(app.switches["Repeat every year as an anniversary"].exists)
            }

            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "\(occasion.name) creation defaults"
            attachment.lifetime = .keepAlways
            add(attachment)

            tapButton("Close")
            XCTAssertTrue(
                app.buttons["Close"].waitForNonExistence(timeout: 3),
                "The creation sheet did not finish dismissing"
            )
            XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 3))
        }
    }

    func testOnDeviceNotificationDeliversAndOpensCountdown() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_LOCAL_NOTIFICATION"] = "1"
        app.launch()

        let permissionAlert = app.alerts.firstMatch
        if permissionAlert.waitForExistence(timeout: 5) {
            let allow = permissionAlert.buttons["Allow"]
            XCTAssertTrue(allow.exists, "The notification permission alert did not offer Allow")
            allow.tap()
        }

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let notificationBody = springboard.staticTexts["On-device reminder delivery test"]
        XCTAssertTrue(notificationBody.waitForExistence(timeout: 20), "The local notification was not delivered")

        let attachment = XCTAttachment(screenshot: springboard.screenshot())
        attachment.name = "Delivered on-device countdown reminder"
        attachment.lifetime = .keepAlways
        add(attachment)

        notificationBody.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 6), "Tapping the reminder did not open its countdown")

        let openedAttachment = XCTAttachment(screenshot: app.screenshot())
        openedAttachment.name = "Reminder opened its countdown"
        openedAttachment.lifetime = .keepAlways
        add(openedAttachment)
    }

    func testCompletesTripWithoutFlights() {
        app.launch()
        startHoliday()
        tapButton("I’m not flying")
        chooseDates(returnDateKnown: false)
        continueThroughReminders()
        tapSummaryRow("trip-summary-staying")
        let destination = app.textFields.firstMatch
        XCTAssertTrue(destination.waitForExistence(timeout: 3))
        destination.tap()
        destination.typeText("Lake District")
        tapButton("Continue")
        finishDetailsAndPreferences(title: "UI road trip")
        XCTAssertTrue(app.staticTexts["Lake District"].waitForExistence(timeout: 3))
        saveAndVerify(title: "UI road trip")
        verifyCountdownTiles()
    }

    func testCompletesTripWithAirportAndWithoutFlightSelection() {
        app.launch()
        startHoliday()
        chooseHeathrow()
        chooseDepartureDate()
        tapButton("Skip outbound flight", timeout: 8)
        chooseReturnDate(returnDateKnown: true)
        continueThroughReminders()
        finishDetailsAndPreferences(title: "UI flying trip")
        saveAndVerify(title: "UI flying trip")
    }

    func testManualHolidayCalendarsSelectDepartureAndReturnDates() {
        app.launch()
        startHoliday()
        chooseHeathrow()

        selectEnabledDate(in: "trip-departure-calendar")
        XCTAssertTrue(
            app.buttons["Skip outbound flight"].waitForExistence(timeout: 8),
            "Selecting a departure date should advance to flight lookup"
        )
        tapButton("Skip outbound flight", timeout: 3)

        XCTAssertTrue(
            app.staticTexts["When are you coming back?"]
                .waitForExistence(timeout: 3)
        )
        selectEnabledDate(in: "trip-return-calendar")
        XCTAssertTrue(
            app.staticTexts["How often would you like reminders?"]
                .waitForExistence(timeout: 5),
            "Selecting a return date should continue the manual trip flow"
        )
    }

    func testReturnFlightCardsShowDepartureTime() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_FLIGHTS"] = "1"
        app.launch()

        startHoliday()
        chooseHeathrow()
        chooseDepartureDate()

        let outboundFlight = app.buttons["flight-result-BA1234"]
        XCTAssertTrue(outboundFlight.waitForExistence(timeout: 8))
        outboundFlight.tap()

        chooseReturnDate(returnDateKnown: true)

        let returnFlight = app.buttons["flight-result-BA4321"]
        XCTAssertTrue(returnFlight.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["18:10"].exists)
        XCTAssertFalse(app.staticTexts["19:35"].exists)
    }

    func testCompletesTripWithFlightAndArrivalCity() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_FLIGHTS"] = "1"
        app.launch()

        startHoliday()
        chooseHeathrow()
        chooseDepartureDate()

        let flight = app.buttons["flight-result-BA1234"]
        XCTAssertTrue(flight.waitForExistence(timeout: 8))
        XCTAssertTrue(flight.isHittable)
        flight.tap()

        chooseReturnDate(returnDateKnown: true)

        let returnFlight = app.buttons["flight-result-BA4321"]
        XCTAssertTrue(returnFlight.waitForExistence(timeout: 5))
        XCTAssertTrue(returnFlight.isHittable)
        returnFlight.tap()

        continueThroughReminders()
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH[c] %@", "Your Palma holiday")
        ).firstMatch.waitForExistence(timeout: 5))
        tapSummaryRow("trip-summary-staying")

        let palma = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Palma")
        ).firstMatch
        XCTAssertTrue(palma.waitForExistence(timeout: 3))
        XCTAssertTrue(palma.isHittable)
        palma.tap()
        tapButton("Continue")

        let title = "Our wonderfully long Mallorca family summer escape"
        finishDetailsAndPreferences(title: title)
        XCTAssertTrue(app.staticTexts["British Airways BA1234"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["British Airways BA4321"].exists)
        XCTAssertTrue(app.staticTexts["Palma"].exists)
        let expectedReturn = Calendar.current.date(
            byAdding: .day,
            value: 14,
            to: Calendar.current.startOfDay(for: .now)
        ) ?? .now
        XCTAssertTrue(app.staticTexts[expectedReturn.formatted(date: .long, time: .omitted)].exists)
        saveAndVerify(title: title)
        verifyCountdownTiles()
        verifyShareFormats()
    }

    func testVisualAuditOfCompleteTripJourney() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_FLIGHTS"] = "1"
        app.launch()

        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["pinyata-toolbar-logo"].waitForExistence(timeout: 3))
        capture("01 Home grid")

        tapButton("New countdown")
        XCTAssertTrue(app.staticTexts["What are you looking forward to?"].waitForExistence(timeout: 3))
        capture("02 Occasion picker")

        tapButton("Holiday")
        XCTAssertTrue(app.staticTexts["Where are you flying from?"].waitForExistence(timeout: 3))
        capture("03 Departure airport")

        chooseHeathrow()
        XCTAssertTrue(app.buttons["1 week"].waitForExistence(timeout: 3))
        capture("04 Departure date")

        tapButton("1 week")
        let flight = app.buttons["flight-result-BA1234"]
        XCTAssertTrue(flight.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["09:15"].exists)
        XCTAssertTrue(app.staticTexts["Palma de Mallorca (PMI)"].exists)
        XCTAssertTrue(app.staticTexts["Terminal 5 · British Airways"].exists)
        capture("05 Outbound flight")
        flight.tap()

        XCTAssertTrue(app.staticTexts["When are you coming back?"].waitForExistence(timeout: 3))
        capture("06 Return date")
        tapButton("7 nights")

        let returnFlight = app.buttons["flight-result-BA4321"]
        XCTAssertTrue(returnFlight.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["18:10"].exists)
        XCTAssertFalse(app.staticTexts["19:35"].exists)
        XCTAssertTrue(app.staticTexts["Palma de Mallorca (PMI)"].exists)
        XCTAssertTrue(app.staticTexts["Terminal 5 · British Airways"].exists)
        XCTAssertTrue(
            app.staticTexts["YOUR AIRLINE"].exists
                || app.staticTexts["RECENTLY SELECTED"].exists
        )
        capture("07 Return flight")
        returnFlight.tap()

        XCTAssertTrue(app.staticTexts["How often would you like reminders?"].waitForExistence(timeout: 5))
        capture("08 Reminders")
        tapButton("Continue")

        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH[c] %@", "Your Palma holiday")
        ).firstMatch.waitForExistence(timeout: 5))
        capture("09 Trip review")

        tapSummaryRow("trip-summary-staying")
        XCTAssertTrue(app.staticTexts["Where are you staying?"].waitForExistence(timeout: 3))
        capture("10 Staying")
        let palma = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Palma")
        ).firstMatch
        XCTAssertTrue(palma.waitForExistence(timeout: 3))
        palma.tap()
        tapButton("Continue")

        tapSummaryRow("trip-summary-name")
        XCTAssertTrue(app.staticTexts["What shall we call this trip?"].waitForExistence(timeout: 3))
        capture("11 Name and note")
        let nameField = app.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.press(forDuration: 1.1)
        if app.menuItems["Select All"].waitForExistence(timeout: 1) {
            app.menuItems["Select All"].tap()
        }
        nameField.typeText("Mallorca family holiday")
        tapButton("Continue")

        tapSummaryRow("trip-summary-reminders")
        XCTAssertTrue(app.staticTexts["How often would you like reminders?"].waitForExistence(timeout: 3))
        capture("12 Reminders")
        tapButton("Continue")

        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH[c] %@", "Your Mallorca family holiday")
        ).firstMatch.waitForExistence(timeout: 3))
        capture("13 Final trip review")
        tapButton("Continue")

        XCTAssertTrue(app.staticTexts["Save with Holiday Extras"].waitForExistence(timeout: 3))
        capture("14 Holiday Extras account")
        enterHolidayExtrasEmail()
        tapHolidayExtrasSubmit()

        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["countdown-add-photo-button"].isHittable)
        capture("15 Countdown detail")
        tapButton("Share")
        XCTAssertTrue(app.navigationBars["Share countdown"].waitForExistence(timeout: 3))
        capture("16 Share story")
        tapButton("Feed")
        capture("17 Share feed")
        tapButton("Square")
        capture("18 Share square")
    }

    func testVisualAuditOfEventsAndEditor() {
        app.launchEnvironment["COUNTDOWN_UI_TEST_NAVIGATION"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["Countdowns"].waitForExistence(timeout: 5))

        tapButton("Past")
        XCTAssertTrue(app.navigationBars["Past"].waitForExistence(timeout: 3))
        capture("16 Past countdowns")

        let firstEvent = app.buttons["past-countdown-row-00000000-0000-0000-0000-000000000103"]
        XCTAssertTrue(firstEvent.waitForExistence(timeout: 3))
        XCTAssertTrue(firstEvent.isHittable)
        firstEvent.tap()

        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 5))
        capture("17 Event detail")
        tapButton("Edit")

        XCTAssertTrue(app.navigationBars["Edit countdown"].waitForExistence(timeout: 3))
        capture("18 Editor top")
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        capture("19 Editor reminders")
    }

    private func startHoliday() {
        tapButton("New countdown")
        tapButton("Holiday")
    }

    private func chooseHeathrow() {
        let heathrow = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Heathrow")
        ).firstMatch
        XCTAssertTrue(heathrow.waitForExistence(timeout: 3))
        XCTAssertTrue(heathrow.isHittable)
        heathrow.tap()
    }

    private func chooseDates(returnDateKnown: Bool) {
        chooseDepartureDate()
        chooseReturnDate(returnDateKnown: returnDateKnown)
    }

    private func chooseDepartureDate() {
        tapButton("1 week")
    }

    private func chooseReturnDate(returnDateKnown: Bool) {
        XCTAssertTrue(app.staticTexts["When are you coming back?"].waitForExistence(timeout: 3))
        if returnDateKnown {
            tapButton("7 nights")
        } else {
            tapButton("I don’t know yet")
        }
    }

    private func selectEnabledDate(in identifier: String) {
        XCTAssertTrue(
            app.staticTexts[identifier].firstMatch.waitForExistence(timeout: 3)
        )

        let dateButton = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "trip-calendar-day-"
            )
        ).allElementsBoundByIndex.first {
            $0.isEnabled && $0.isHittable
        }
        XCTAssertNotNil(dateButton, "No enabled date was exposed by \(identifier)")
        dateButton?.tap()
    }

    private func finishDetailsAndPreferences(title: String) {
        tapSummaryRow("trip-summary-name")
        let nameField = app.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.press(forDuration: 1.1)
        if app.menuItems["Select All"].waitForExistence(timeout: 1) {
            app.menuItems["Select All"].tap()
        }
        nameField.typeText(title)

        tapButton("Continue")
    }

    private func continueThroughReminders() {
        XCTAssertTrue(app.staticTexts["How often would you like reminders?"].waitForExistence(timeout: 5))
        tapButton("Continue")
        XCTAssertTrue(app.buttons["trip-summary-continue"].waitForExistence(timeout: 3))
    }

    private func tapSummaryRow(_ identifier: String) {
        let row = app.buttons[identifier]
        let footer = app.buttons["trip-summary-continue"]
        XCTAssertTrue(row.waitForExistence(timeout: 3), "Missing summary row \(identifier)")
        XCTAssertTrue(footer.waitForExistence(timeout: 3), "Missing trip summary footer")
        let window = app.windows.firstMatch.frame
        for _ in 0..<8 where !row.isHittable || row.frame.maxY > footer.frame.minY - 8 {
            if row.frame.midY < window.midY, row.frame.maxY <= footer.frame.minY {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(row.isHittable, "Summary row \(identifier) was not hittable")
        row.tap()
    }

    private func saveAndVerify(title: String) {
        tapButton("Continue")
        XCTAssertTrue(app.staticTexts["Save with Holiday Extras"].waitForExistence(timeout: 3))
        enterHolidayExtrasEmail()
        tapHolidayExtrasSubmit()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        let addPhoto = app.buttons["countdown-add-photo-button"]
        XCTAssertTrue(addPhoto.waitForExistence(timeout: 3))
        XCTAssertTrue(addPhoto.isHittable)
    }

    private func enterHolidayExtrasEmail() {
        let emailField = app.textFields["holiday-extras-email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 3))
        let currentValue = emailField.value as? String ?? ""
        if currentValue != "you@example.com",
           currentValue.contains("@"),
           currentValue.contains(".") {
            return
        }
        emailField.tap()
        emailField.typeText("countdown-ui@holidayextras.test")
    }

    private func verifyPinyataDatesAreOptionalToEdit() {
        let edit = app.buttons["pinyata-trip-dates-edit"]
        XCTAssertTrue(
            edit.waitForExistence(timeout: 5),
            "Trip dates should be visible and editable from the proposal"
        )
        XCTAssertTrue(edit.isHittable)
        XCTAssertFalse(app.buttons["pinyata-trip-dates-review"].exists)

        let changeDetails = app.buttons["pinyata-change-details"]
        XCTAssertTrue(
            changeDetails.waitForExistence(timeout: 3),
            "Change details should live in the main proposal summary"
        )
        XCTAssertLessThan(
            changeDetails.frame.maxY,
            edit.frame.minY,
            "Change details should appear above the dedicated trip dates section"
        )
    }

    private func verifyShareFormats() {
        tapButton("Share")
        XCTAssertTrue(app.navigationBars["Share countdown"].waitForExistence(timeout: 3))

        for (title, rawValue) in [
            ("Story", "story"),
            ("Feed", "post"),
            ("Square", "square")
        ] {
            tapButton(title)

            let identifier = "share-card-\(rawValue)"
            let card = app.descendants(matching: .any)[identifier]
            XCTAssertTrue(
                card.waitForExistence(timeout: 3),
                "Missing \(title) share preview"
            )

            let windowFrame = app.windows.firstMatch.frame
            let cardFrame = card.frame
            XCTAssertGreaterThan(cardFrame.width, 0)
            XCTAssertGreaterThan(cardFrame.height, 0)
            XCTAssertGreaterThanOrEqual(cardFrame.minX, windowFrame.minX - 1)
            XCTAssertLessThanOrEqual(cardFrame.maxX, windowFrame.maxX + 1)
            XCTAssertGreaterThanOrEqual(cardFrame.minY, windowFrame.minY - 1)
            XCTAssertLessThanOrEqual(cardFrame.maxY, windowFrame.maxY + 1)

            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "\(title) share preview"
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        XCTAssertFalse(app.buttons["share-template-postcard"].exists)
        XCTAssertFalse(app.buttons["share-template-bigDays"].exists)
    }

    private func verifyCountdownTiles() {
        let identifiers = ["days", "hours", "minutes", "seconds"]
        let tiles = identifiers.map {
            app.descendants(matching: .any)["countdown-unit-\($0)"]
        }

        for tile in tiles {
            XCTAssertTrue(tile.waitForExistence(timeout: 3))
            XCTAssertGreaterThan(tile.frame.width, 0)
            XCTAssertGreaterThan(tile.frame.height, 0)
        }

        let windowFrame = app.windows.firstMatch.frame
        for pair in zip(tiles, tiles.dropFirst()) {
            XCTAssertLessThan(pair.0.frame.maxX, pair.1.frame.minX)
        }
        for tile in tiles {
            XCTAssertGreaterThanOrEqual(tile.frame.minX, windowFrame.minX)
            XCTAssertLessThanOrEqual(tile.frame.maxX, windowFrame.maxX)
        }

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Four-unit animated countdown layout"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func verifyCountdownActionButtonHeights() {
        let holidayExtras = app.buttons["holiday-extras-open-trip"]
        let addPhoto = app.buttons["countdown-add-photo-button"]
        let share = app.buttons["countdown-share-button"]
        let countdownTab = app.buttons["Countdown"]
        let travelDetails = app.staticTexts["countdown-travel-details"]

        XCTAssertTrue(holidayExtras.waitForExistence(timeout: 3))
        XCTAssertTrue(addPhoto.waitForExistence(timeout: 3))
        XCTAssertTrue(share.waitForExistence(timeout: 3))
        XCTAssertTrue(countdownTab.waitForExistence(timeout: 3))
        XCTAssertTrue(travelDetails.waitForExistence(timeout: 3))
        XCTAssertTrue(holidayExtras.isHittable)
        XCTAssertTrue(addPhoto.isHittable)
        XCTAssertTrue(share.isHittable)
        XCTAssertEqual(holidayExtras.frame.height, addPhoto.frame.height, accuracy: 1)
        XCTAssertEqual(addPhoto.frame.height, share.frame.height, accuracy: 1)
        XCTAssertEqual(share.frame.height, countdownTab.frame.height, accuracy: 2)
        XCTAssertLessThan(
            travelDetails.frame.maxY + 8,
            holidayExtras.frame.minY,
            "Countdown details must clear the bottom action stack"
        )
    }

    private func tapButton(_ label: String, timeout: TimeInterval = 3) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: timeout), "Missing button: \(label)")
        XCTAssertTrue(button.isHittable, "Button is not hittable: \(label)")
        button.tap()
        if label == "New countdown" {
            XCTAssertTrue(
                app.navigationBars["New countdown"].waitForExistence(timeout: timeout),
                "The manual countdown flow did not open directly"
            )
        }
    }

    private func scrollToHittable(
        _ element: XCUIElement,
        maximumSwipes: Int = 6
    ) {
        let window = app.windows.firstMatch.frame
        let safeViewport = window.insetBy(dx: 0, dy: 110)

        for _ in 0..<maximumSwipes {
            if element.exists {
                let frame = element.frame
                if frame.width > 0,
                   frame.height > 0,
                   safeViewport.intersects(frame) {
                    return
                }
            }
            app.swipeUp()
        }
    }

    private func tapHolidayExtrasSubmit(timeout: TimeInterval = 3) {
        let button = app.buttons["create-holiday-countdown"]
        XCTAssertTrue(
            button.waitForExistence(timeout: timeout),
            "Missing Holiday Extras account submit button"
        )
        XCTAssertTrue(
            button.isHittable,
            "Holiday Extras account submit button is not hittable"
        )
        button.tap()
    }

    private func assertPinyataTitle(prefix: String, emoji: String) {
        let title = app.staticTexts["pinyata-draft-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.label.hasPrefix(prefix), "Unexpected title: \(title.label)")
        XCTAssertTrue(title.label.contains(emoji), "Title has no destination emoji: \(title.label)")
    }

    private func assertCountdownTitle(prefix: String, emoji: String) {
        let title = app.staticTexts["countdown-event-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.label.hasPrefix(prefix), "Unexpected title: \(title.label)")
        XCTAssertTrue(title.label.contains(emoji), "Title has no destination emoji: \(title.label)")
    }

    private func staticText(containing value: String) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", value)
        ).firstMatch
    }

    private func capture(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
