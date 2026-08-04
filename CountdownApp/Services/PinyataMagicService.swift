import Foundation
import FoundationModels

enum PinyataMagicAvailability: Equatable, Sendable {
    case available
    case unavailable(String)
}

enum PinyataMagicPurpose: String, Sendable {
    case quickCreate = "quick-create"
    case bookingImport = "booking-import"
    case edit
}

enum PinyataMagicInputSource: Equatable, Sendable {
    case text
    case screenshot
}

enum PinyataFlightSource: Equatable, Sendable {
    case none
    case predicted
    case screenshot
    case confirmed
}

struct PinyataMagicDraft: Equatable, Sendable {
    var title: String
    var category: EventCategory
    var startDate: String
    var startTime: String
    var endDate: String
    var repeatsYearly: Bool
    var theme: EventTheme
    var note: String
    var departureAirport: String
    var arrivalAirport: String
    var airline: String
    var outboundFlight: String
    var outboundFlightReference: String?
    var returnAirline: String
    var returnFlight: String
    var returnFlightReference: String?
    var destination: String
    var requiresDestinationMatch: Bool
    var notificationSettings: EventNotificationSettings
    var explanation: String
    var flightVerification: FlightVerification
    var outboundFlightOptions: [PublicFlight]
    var returnFlightOptions: [PublicFlight]
    var explicitFlightNumbers: [String]
    var bookingEvidenceText: String
    var bookingWasScreenshot: Bool
    var outboundFlightSource: PinyataFlightSource
    var returnFlightSource: PinyataFlightSource

    enum FlightVerification: Equatable, Sendable {
        case notNeeded
        case needsTravelDates
        case needsDepartureAirport
        case selectionRequired
        case predicted
        case verified
        case unverified
        case noFlights
        case lookupFailed

        var analyticsValue: String {
            switch self {
            case .notNeeded: "not-needed"
            case .needsTravelDates: "needs-travel-dates"
            case .needsDepartureAirport: "needs-departure-airport"
            case .selectionRequired: "selection-required"
            case .predicted: "predicted"
            case .verified: "verified"
            case .unverified: "unverified"
            case .noFlights: "no-flights"
            case .lookupFailed: "lookup-failed"
            }
        }
    }

    init(
        title: String,
        category: EventCategory,
        startDate: String,
        startTime: String = "",
        endDate: String = "",
        repeatsYearly: Bool = false,
        theme: EventTheme,
        note: String = "",
        departureAirport: String = "",
        arrivalAirport: String = "",
        airline: String = "",
        outboundFlight: String = "",
        outboundFlightReference: String? = nil,
        returnAirline: String = "",
        returnFlight: String = "",
        returnFlightReference: String? = nil,
        destination: String = "",
        requiresDestinationMatch: Bool = false,
        notificationSettings: EventNotificationSettings = .off,
        explanation: String = "",
        flightVerification: FlightVerification = .notNeeded,
        outboundFlightOptions: [PublicFlight] = [],
        returnFlightOptions: [PublicFlight] = [],
        explicitFlightNumbers: [String] = [],
        bookingEvidenceText: String = "",
        bookingWasScreenshot: Bool = false,
        outboundFlightSource: PinyataFlightSource = .none,
        returnFlightSource: PinyataFlightSource = .none
    ) {
        self.title = title
        self.category = category
        self.startDate = startDate
        self.startTime = startTime
        self.endDate = endDate
        self.repeatsYearly = repeatsYearly
        self.theme = theme
        self.note = note
        self.departureAirport = departureAirport
        self.arrivalAirport = arrivalAirport
        self.airline = airline
        self.outboundFlight = outboundFlight
        self.outboundFlightReference = outboundFlightReference
        self.returnAirline = returnAirline
        self.returnFlight = returnFlight
        self.returnFlightReference = returnFlightReference
        self.destination = destination
        self.requiresDestinationMatch = requiresDestinationMatch
        self.notificationSettings = notificationSettings
        self.explanation = explanation
        self.flightVerification = flightVerification
        self.outboundFlightOptions = outboundFlightOptions
        self.returnFlightOptions = returnFlightOptions
        self.explicitFlightNumbers = explicitFlightNumbers
        self.bookingEvidenceText = bookingEvidenceText
        self.bookingWasScreenshot = bookingWasScreenshot
        self.outboundFlightSource = outboundFlightSource
        self.returnFlightSource = returnFlightSource
    }

    init(event: CountdownEvent, calendar: Calendar = .current) {
        let dateFormatter = Self.dateFormatter(calendar: calendar)
        let timeFormatter = Self.timeFormatter(calendar: calendar)
        let travel = event.travelDetails

        self.init(
            title: event.title,
            category: event.category,
            startDate: dateFormatter.string(from: event.targetDate),
            startTime: event.includesTime ? timeFormatter.string(from: event.targetDate) : "",
            endDate: event.endDate.map(dateFormatter.string(from:)) ?? "",
            repeatsYearly: event.repeatsYearly,
            theme: event.theme,
            note: event.note,
            departureAirport: travel?.departureAirport ?? "",
            arrivalAirport: travel?.arrivalAirport ?? "",
            airline: travel?.airline ?? "",
            outboundFlight: travel?.flightNumber ?? "",
            outboundFlightReference: travel?.flightReference,
            returnAirline: travel?.returnAirline ?? "",
            returnFlight: travel?.returnFlightNumber ?? "",
            returnFlightReference: travel?.inboundFlightReference,
            destination: travel?.finalDestination ?? "",
            notificationSettings: event.notificationSettings ?? .off,
            flightVerification: travel?.flightsArePredicted == true
                ? .predicted
                : .notNeeded,
            outboundFlightSource: travel?.flightNumber.trimmed.isEmpty == false
                ? (travel?.flightsArePredicted == true ? .predicted : .confirmed)
                : .none,
            returnFlightSource: travel?.returnFlightNumber?.trimmed.isEmpty == false
                ? (travel?.flightsArePredicted == true ? .predicted : .confirmed)
                : .none
        )
    }

    func event(
        preserving original: CountdownEvent? = nil,
        calendar: Calendar = .current
    ) throws -> CountdownEvent {
        guard let parsedStartDate = Self.parseDate(
            startDate,
            time: category == .birthday ? "" : startTime,
            calendar: calendar
        ) else {
            throw PinyataMagicError.invalidDate
        }

        let includesTime = category != .birthday && !startTime.isEmpty
        let targetDate = includesTime
            ? parsedStartDate
            : calendar.startOfDay(for: parsedStartDate)
        var parsedEndDate = Self.parseDate(endDate, time: "", calendar: calendar)
            .map { calendar.startOfDay(for: $0) }
        if category != .holiday || (parsedEndDate.map { $0 < targetDate } ?? false) {
            parsedEndDate = nil
        }

        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let travelDetails: TravelDetails?
        if category == .holiday, hasTravelDetails {
            travelDetails = TravelDetails(
                departureAirport: Self.normalizedAirport(departureAirport),
                arrivalAirport: Self.normalizedAirport(arrivalAirport),
                airline: airline.trimmed,
                flightNumber: Self.normalizedFlight(outboundFlight),
                finalDestination: destination.trimmed.nilIfEmpty,
                flightReference: outboundFlightReference
                    ?? original?.travelDetails?.flightReference,
                returnAirline: returnAirline.trimmed.nilIfEmpty,
                returnFlightNumber: Self.normalizedFlight(returnFlight).nilIfEmpty,
                inboundFlightReference: returnFlightReference
                    ?? original?.travelDetails?.inboundFlightReference,
                flightsArePredicted: flightVerification == .predicted
                    || outboundFlightSource == .predicted
                    || returnFlightSource == .predicted
            )
        } else {
            travelDetails = nil
        }

        let resolvedTitle: String
        if normalizedTitle.isEmpty, category == .holiday {
            resolvedTitle = TripNameSuggester.title(
                destination: destination,
                arrivalAirport: arrivalAirport,
                startDate: targetDate,
                endDate: parsedEndDate,
                calendar: calendar
            )
        } else {
            resolvedTitle = normalizedTitle.isEmpty ? defaultTitle : normalizedTitle
        }

        return CountdownEvent(
            id: original?.id ?? UUID(),
            title: resolvedTitle,
            targetDate: targetDate,
            endDate: parsedEndDate,
            includesTime: includesTime,
            category: category,
            theme: theme,
            note: note.trimmed,
            imageFilename: original?.imageFilename,
            countdownImageCrop: original?.countdownImageCrop,
            widgetImageCrop: original?.widgetImageCrop,
            isFeatured: original?.isFeatured ?? false,
            createdAt: original?.createdAt ?? .now,
            recurrence: category == .birthday
                ? .yearly
                : (category == .holiday ? nil : (repeatsYearly ? .yearly : nil)),
            travelDetails: travelDetails,
            notificationSettings: normalizedNotifications,
            holidayExtrasTripID: category == .holiday ? original?.holidayExtrasTripID : nil,
            holidayExtrasAccountEmail: category == .holiday ? original?.holidayExtrasAccountEmail : nil,
            holidayExtrasLinkedAt: category == .holiday ? original?.holidayExtrasLinkedAt : nil
        )
    }

    func changes(
        from original: CountdownEvent,
        calendar: Calendar = .current
    ) throws -> [PinyataMagicChange] {
        let updated = try event(preserving: original, calendar: calendar)
        var changes: [PinyataMagicChange] = []

        func append(_ label: String, _ old: String, _ new: String) {
            guard old != new else { return }
            changes.append(PinyataMagicChange(label: label, before: old, after: new))
        }

        append("Name", original.title, updated.title)
        append("Type", original.category.title, updated.category.title)
        append(
            "Date",
            original.targetDate.formatted(date: .abbreviated, time: original.includesTime ? .shortened : .omitted),
            updated.targetDate.formatted(date: .abbreviated, time: updated.includesTime ? .shortened : .omitted)
        )
        append(
            "Return",
            original.endDate?.formatted(date: .abbreviated, time: .omitted) ?? "None",
            updated.endDate?.formatted(date: .abbreviated, time: .omitted) ?? "None"
        )
        append("Repeats", original.repeatsYearly ? "Every year" : "Never", updated.repeatsYearly ? "Every year" : "Never")
        append("Colour", original.theme.title, updated.theme.title)
        append("Notes", original.note.nilIfEmpty ?? "None", updated.note.nilIfEmpty ?? "None")
        append("Flight", original.travelDetails?.flightText ?? "None", updated.travelDetails?.flightText ?? "None")
        append("Route", original.travelDetails?.routeText ?? "None", updated.travelDetails?.routeText ?? "None")
        append("Staying", original.travelDetails?.destinationText ?? "None", updated.travelDetails?.destinationText ?? "None")
        append(
            "Reminders",
            (original.notificationSettings ?? .off).cadence.title,
            (updated.notificationSettings ?? .off).cadence.title
        )
        return changes
    }

    private var defaultTitle: String {
        if category == .holiday {
            if !destination.trimmed.isEmpty {
                return "\(destination.trimmed) holiday"
            }
            if !arrivalAirport.trimmed.isEmpty {
                return "\(Self.normalizedAirport(arrivalAirport)) holiday"
            }
            return "My holiday"
        }
        return "My \(category.title.lowercased())"
    }

    private var hasTravelDetails: Bool {
        ![
            departureAirport,
            arrivalAirport,
            airline,
            outboundFlight,
            returnAirline,
            returnFlight,
            destination
        ].allSatisfy { $0.trimmed.isEmpty }
    }

    private var normalizedNotifications: EventNotificationSettings {
        EventNotificationSettings(
            cadence: notificationSettings.cadence,
            hour: min(max(notificationSettings.hour, 0), 23),
            minute: min(max(notificationSettings.minute, 0), 59),
            customIntervalDays: min(max(notificationSettings.customIntervalDays, 1), 30)
        )
    }

    private static func normalizedAirport(_ value: String) -> String {
        String(
            value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
                .filter(\.isLetter)
                .prefix(3)
        )
    }

    private static func normalizedFlight(_ value: String) -> String {
        value
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func parseDate(
        _ date: String,
        time: String,
        calendar: Calendar
    ) -> Date? {
        guard !date.trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = time.isEmpty ? "yyyy-MM-dd" : "yyyy-MM-dd HH:mm"
        formatter.isLenient = false
        return formatter.date(from: time.isEmpty ? date : "\(date) \(time)")
    }

    fileprivate static func dateFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    fileprivate static func timeFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "HH:mm"
        return formatter
    }

    mutating func selectOutboundFlight(
        _ flight: PublicFlight,
        calendar: Calendar = .current
    ) {
        departureAirport = flight.departure.airportIATA
        arrivalAirport = flight.arrival.airportIATA
        airline = flight.flight.carrier.name
        outboundFlight = flight.displayNumber
        outboundFlightReference = flight.flight.reference
        outboundFlightOptions = []
        if let departure = flight.departureDateValue {
            // The search was made for the date the person stated. Traveller can
            // enrich that date with a departure time, but must never move the
            // trip onto a different local day because of supplier timestamps.
            if startDate.trimmed.isEmpty {
                startDate = Self.dateFormatter(calendar: calendar)
                    .string(from: departure)
            }
            startTime = Self.timeFormatter(calendar: calendar).string(from: departure)
        }
    }

    mutating func selectReturnFlight(_ flight: PublicFlight) {
        returnAirline = flight.flight.carrier.name
        returnFlight = flight.displayNumber
        returnFlightReference = flight.flight.reference
        returnFlightOptions = []
    }
}

struct PinyataResolvedTripDates: Equatable, Sendable {
    let outbound: Date
    let inbound: Date
}

enum PinyataFlightPredictor {
    static func outbound(from flights: [PublicFlight]) -> PublicFlight? {
        bestFlight(in: flights) { flight in
            guard let departureMinutes = departureMinutes(for: flight) else {
                return 100_000
            }

            // A useful first holiday flight, without defaulting to a 5am alarm.
            let preferredDeparture = 9 * 60 + 30
            var score = abs(departureMinutes - preferredDeparture)
            if departureMinutes < 6 * 60 {
                score += 1_500
            } else if departureMinutes < 7 * 60 + 30 {
                score += 500
            } else if departureMinutes > 19 * 60 {
                score += 500
            }
            return score
        }
    }

    static func returning(
        from flights: [PublicFlight],
        outboundAirline: String
    ) -> PublicFlight? {
        let outboundAirline = normalizedAirline(outboundAirline)
        return bestFlight(in: flights) { flight in
            guard let departureMinutes = departureMinutes(for: flight) else {
                return 100_000
            }

            // Keep the last day of the holiday: aim for late afternoon, heavily
            // penalise dawn flights, and only then use airline continuity.
            let preferredDeparture = 17 * 60
            var score = abs(departureMinutes - preferredDeparture)
            if departureMinutes < 12 * 60 {
                score += 1_500
            } else if departureMinutes < 14 * 60 {
                score += 450
            } else if departureMinutes > 22 * 60 {
                score += 500
            }

            let candidateAirline = normalizedAirline(
                flight.flight.carrier.name
            )
            if !outboundAirline.isEmpty,
               candidateAirline == outboundAirline {
                score -= 360
            }
            return score
        }
    }

    private static func bestFlight(
        in flights: [PublicFlight],
        score: (PublicFlight) -> Int
    ) -> PublicFlight? {
        flights.enumerated().min { left, right in
            let leftScore = score(left.element)
            let rightScore = score(right.element)
            if leftScore == rightScore {
                return left.offset < right.offset
            }
            return leftScore < rightScore
        }?.element
    }

    private static func departureMinutes(for flight: PublicFlight) -> Int? {
        let values = flight.departure.time.prefix(5).split(separator: ":")
        guard values.count == 2,
              let hour = Int(values[0]),
              let minute = Int(values[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }

    private static func normalizedAirline(_ value: String) -> String {
        value.lowercased().filter(\.isLetter)
    }
}

enum PinyataBookingResolver {
    static func flightNumbers(in text: String) -> [String] {
        let uppercased = text.uppercased()
        guard let expression = try? NSRegularExpression(
            pattern: #"\b([A-Z0-9]{2,3})[\s-]?(\d{2,4}[A-Z]?)\b"#
        ) else {
            return []
        }

        var seen: Set<String> = []
        return expression.matches(
            in: uppercased,
            range: NSRange(uppercased.startIndex..., in: uppercased)
        ).compactMap { match in
            guard let range = Range(match.range, in: uppercased),
                  let prefixRange = Range(match.range(at: 1), in: uppercased) else {
                return nil
            }
            let prefix = String(uppercased[prefixRange])
            guard prefix.contains(where: \.isLetter),
                  !nonFlightPrefixes.contains(prefix),
                  !hasBookingReferenceContext(
                    before: range.lowerBound,
                    in: uppercased
                  ) else {
                return nil
            }
            let candidate = normalizedFlight(String(uppercased[range]))
            guard seen.insert(candidate).inserted else { return nil }
            return candidate
        }
    }

    private static let nonFlightPrefixes: Set<String> = [
        "JAN", "FEB", "MAR", "APR", "MAY", "JUN",
        "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"
    ]

    private static func hasBookingReferenceContext(
        before index: String.Index,
        in text: String
    ) -> Bool {
        let contextStart = text.index(
            index,
            offsetBy: -min(40, text.distance(from: text.startIndex, to: index))
        )
        let context = String(text[contextStart..<index])
        return context.range(
            of: #"(?:BOOKING|CONFIRMATION|RESERVATION|REFERENCE|REF|PNR)(?:\s+(?:NUMBER|NO|CODE))?\s*[:#-]?\s*$"#,
            options: .regularExpression
        ) != nil
    }

    static func airportCodes(in text: String) -> [String] {
        let uppercased = text.uppercased()
        let patterns = [
            #"\b([A-Z]{3})\s*(?:→|->|TO)\s*([A-Z]{3})\b"#,
            #"\(([A-Z]{3})\)"#
        ]
        var values: [String] = []
        var seen: Set<String> = []

        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else {
                continue
            }
            for match in expression.matches(
                in: uppercased,
                range: NSRange(uppercased.startIndex..., in: uppercased)
            ) {
                for index in 1..<match.numberOfRanges {
                    guard let range = Range(match.range(at: index), in: uppercased) else {
                        continue
                    }
                    let code = String(uppercased[range])
                    if seen.insert(code).inserted {
                        values.append(code)
                    }
                }
            }
        }

        for airport in TravelAirport.all {
            let code = airport.code.uppercased()
            guard uppercased.range(
                of: #"\b\#(code)\b"#,
                options: .regularExpression
            ) != nil else {
                continue
            }
            if seen.insert(code).inserted {
                values.append(code)
            }
        }
        return values
    }

    static func matchingFlight(
        numbers: [String],
        in flights: [PublicFlight]
    ) -> PublicFlight? {
        let numbers = numbers.map(normalizedFlight).filter { !$0.isEmpty }
        for number in numbers {
            if let match = flights.first(where: { flight in
                let availableNumbers = [flight.displayNumber]
                    + (flight.flight.codeshares ?? []).map(\.code)
                return availableNumbers.contains {
                    normalizedFlight($0) == number
                }
            }) {
                return match
            }
        }
        return nil
    }

    static func matchingFlight(
        bookingText: String,
        in flights: [PublicFlight]
    ) -> PublicFlight? {
        let statedTimes = times(in: bookingText)
        guard !statedTimes.isEmpty else { return nil }

        let matches = flights.compactMap { flight -> EvidenceMatch? in
            let departureMatches = time(
                flight.departure.time
            ).map(statedTimes.contains) ?? false
            let arrivalMatches = time(
                flight.arrival.time
            ).map(statedTimes.contains) ?? false
            let airlineMatches = airlineAppears(
                for: flight,
                in: bookingText
            )

            // A single time is only trustworthy alongside the airline. Two
            // matching times are strong enough on their own for this route/date.
            guard (departureMatches && arrivalMatches)
                    || (airlineMatches && (departureMatches || arrivalMatches)) else {
                return nil
            }

            return EvidenceMatch(
                flight: flight,
                score: (departureMatches ? 4 : 0)
                    + (arrivalMatches ? 3 : 0)
                    + (airlineMatches ? 2 : 0)
            )
        }
        .sorted { $0.score > $1.score }

        guard let best = matches.first else { return nil }
        if matches.count > 1, matches[1].score == best.score {
            return nil
        }
        return best.flight
    }

    static func times(in text: String) -> Set<Int> {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?i)\b(\d{1,2})[\.:](\d{2})\s*(AM|PM)?\b"#
        ) else {
            return []
        }

        var values: Set<Int> = []
        for match in expression.matches(
            in: text,
            range: NSRange(text.startIndex..., in: text)
        ) {
            func capture(_ index: Int) -> String {
                let range = match.range(at: index)
                guard range.location != NSNotFound,
                      let swiftRange = Range(range, in: text) else {
                    return ""
                }
                return String(text[swiftRange])
            }

            guard var hour = Int(capture(1)),
                  let minute = Int(capture(2)),
                  (0...59).contains(minute) else {
                continue
            }
            let meridiem = capture(3).uppercased()
            if meridiem.isEmpty {
                guard (0...23).contains(hour) else { continue }
            } else {
                guard (1...12).contains(hour) else { continue }
                if hour == 12 { hour = 0 }
                if meridiem == "PM" { hour += 12 }
            }
            values.insert(hour * 60 + minute)
        }
        return values
    }

    private struct EvidenceMatch {
        let flight: PublicFlight
        let score: Int
    }

    private static func airlineAppears(
        for flight: PublicFlight,
        in text: String
    ) -> Bool {
        let searchableText = searchable(text)
        let names = [flight.flight.carrier.name]
            + (flight.flight.codeshares ?? []).map(\.airlineName)
        if names.contains(where: {
            let name = searchable($0)
            return name.count >= 3 && searchableText.contains(name)
        }) {
            return true
        }

        let ignoredWords: Set<String> = [
            "air", "airline", "airlines", "airway", "airways",
            "aviation", "international", "limited", "the"
        ]
        let textWords = words(in: text)
        let hasDistinctiveAirlineWord = names
            .flatMap { words(in: $0) }
            .contains {
                $0.count >= 3
                    && !ignoredWords.contains($0)
                    && textWords.contains($0)
            }
        if hasDistinctiveAirlineWord {
            return true
        }

        let codes = [flight.flight.carrier.code]
            + (flight.flight.codeshares ?? []).compactMap { codeshare in
                let code = String(codeshare.code.prefix { $0.isLetter })
                return code.isEmpty ? nil : code
            }
        let uppercased = text.uppercased()
        return codes.contains { code in
            guard code.count >= 2 else { return false }
            return uppercased.range(
                of: #"\b\#(NSRegularExpression.escapedPattern(for: code.uppercased()))\b"#,
                options: .regularExpression
            ) != nil
        }
    }

    private static func time(_ value: String) -> Int? {
        let parts = value.prefix(5).split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }

    private static func searchable(_ value: String) -> String {
        value
            .folding(
                options: [.diacriticInsensitive, .caseInsensitive],
                locale: .current
            )
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    private static func words(in value: String) -> Set<String> {
        let characters = value
            .folding(
                options: [.diacriticInsensitive, .caseInsensitive],
                locale: .current
            )
            .lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }
        return Set(String(characters).split(separator: " ").map(String.init))
    }

    private static func normalizedFlight(_ value: String) -> String {
        value.uppercased().filter { $0.isLetter || $0.isNumber }
    }
}

enum PinyataTripDateResolver {
    private static let monthPattern =
        #"jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"#
    private static let weekdayPattern =
        #"sun(?:day)?|mon(?:day)?|tue(?:sday)?|wed(?:nesday)?|thu(?:rsday)?|fri(?:day)?|sat(?:urday)?"#

    static func explicitRange(
        in input: String,
        now: Date,
        calendar: Calendar
    ) -> PinyataResolvedTripDates? {
        let normalized = input
            .lowercased()
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
        let statedYear = statedYear(
            in: normalized,
            now: now,
            calendar: calendar
        )

        if let dates = weekdayRange(
            in: normalized,
            now: now,
            calendar: calendar
        ) {
            return dates
        }

        if let values = capture(
            #"(?i)\b(\d{1,2})(?:st|nd|rd|th)?\s+(\#(monthPattern))\s*(\d{4})?\s*(?:-|to|until|through)\s*(\d{1,2})(?:st|nd|rd|th)?\s+(\#(monthPattern))\s*(\d{4})?\b"#,
            in: normalized
        ), values.count == 6,
           let outboundDay = Int(values[0]),
           let outboundMonth = month(values[1]),
           let inboundDay = Int(values[3]),
           let inboundMonth = month(values[4]) {
            return makeRange(
                outboundDay: outboundDay,
                outboundMonth: outboundMonth,
                outboundYear: Int(values[2]) ?? statedYear,
                inboundDay: inboundDay,
                inboundMonth: inboundMonth,
                inboundYear: Int(values[5]),
                now: now,
                calendar: calendar
            )
        }

        if let values = capture(
            #"(?i)\b(\d{1,2})(?:st|nd|rd|th)?\s*(?:-|to|until|through)\s*(\d{1,2})(?:st|nd|rd|th)?\s+(\#(monthPattern))(?:\s+(\d{4}))?\b"#,
            in: normalized
        ), values.count == 4,
           let outboundDay = Int(values[0]),
           let inboundDay = Int(values[1]),
           let month = month(values[2]) {
            return makeRange(
                outboundDay: outboundDay,
                outboundMonth: month,
                outboundYear: Int(values[3]) ?? statedYear,
                inboundDay: inboundDay,
                inboundMonth: month,
                inboundYear: nil,
                now: now,
                calendar: calendar
            )
        }

        if let values = capture(
            #"(?i)\b(\#(monthPattern))\s+(\d{1,2})(?:st|nd|rd|th)?\s*(?:-|to|until|through)\s*(\d{1,2})(?:st|nd|rd|th)?(?:\s+(\d{4}))?\b"#,
            in: normalized
        ), values.count == 4,
           let month = month(values[0]),
           let outboundDay = Int(values[1]),
           let inboundDay = Int(values[2]) {
            return makeRange(
                outboundDay: outboundDay,
                outboundMonth: month,
                outboundYear: Int(values[3]) ?? statedYear,
                inboundDay: inboundDay,
                inboundMonth: month,
                inboundYear: nil,
                now: now,
                calendar: calendar
            )
        }

        if let values = capture(
            #"(?i)\b(\d{1,2})(?:st|nd|rd|th)?\s+(\#(monthPattern))\s*(?:-|to|until|through)\s*(\d{1,2})(?:st|nd|rd|th)?(?:\s+(\d{4}))?\b"#,
            in: normalized
        ), values.count == 4,
           let outboundDay = Int(values[0]),
           let month = month(values[1]),
           let inboundDay = Int(values[2]) {
            return makeRange(
                outboundDay: outboundDay,
                outboundMonth: month,
                outboundYear: Int(values[3]) ?? statedYear,
                inboundDay: inboundDay,
                inboundMonth: month,
                inboundYear: nil,
                now: now,
                calendar: calendar
            )
        }

        if let values = capture(
            #"(?i)\b(\#(monthPattern))\s+(\d{1,2})(?:st|nd|rd|th)?\s*(?:-|to|until|through)\s*(\#(monthPattern))\s+(\d{1,2})(?:st|nd|rd|th)?(?:\s+(\d{4}))?\b"#,
            in: normalized
        ), values.count == 5,
           let outboundMonth = month(values[0]),
           let outboundDay = Int(values[1]),
           let inboundMonth = month(values[2]),
           let inboundDay = Int(values[3]) {
            return makeRange(
                outboundDay: outboundDay,
                outboundMonth: outboundMonth,
                outboundYear: Int(values[4]) ?? statedYear,
                inboundDay: inboundDay,
                inboundMonth: inboundMonth,
                inboundYear: nil,
                now: now,
                calendar: calendar
            )
        }

        return nil
    }

    private static func weekdayRange(
        in input: String,
        now: Date,
        calendar: Calendar
    ) -> PinyataResolvedTripDates? {
        let connector =
            #"(?:-|to|until|through|and\s+(?:(?:coming|flying)\s+back|return(?:ing)?|back)(?:\s+on)?)"#
        let pattern =
            #"(?i)\b(?:(this|next)\s+)?(\#(weekdayPattern))\b\s*\#(connector)\s*(?:(this|next)\s+)?(\#(weekdayPattern))\b"#
        if let values = capture(pattern, in: input),
           values.count == 4,
           let outboundWeekday = weekday(values[1]),
           let inboundWeekday = weekday(values[3]) {
            return makeWeekdayRange(
                outboundWeekday: outboundWeekday,
                outboundModifier: values[0],
                inboundWeekday: inboundWeekday,
                now: now,
                calendar: calendar
            )
        }

        // Voice dictation commonly inserts punctuation and pronouns, for
        // example “Monday, and I’m coming back on Friday”. When there is one
        // clear departure intent, one return intent and exactly two weekday
        // mentions, those words are more authoritative than a model guess.
        let mentions = weekdayMentions(in: input)
        let hasDepartureIntent = input.range(
            of: #"\b(?:going|flying|leaving|departing|travelling|traveling)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
        let hasReturnIntent = input.range(
            of: #"\b(?:back|return|returning|coming\s+home)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
        guard hasDepartureIntent,
              hasReturnIntent,
              mentions.count == 2 else {
            return nil
        }

        return makeWeekdayRange(
            outboundWeekday: mentions[0].weekday,
            outboundModifier: mentions[0].modifier,
            inboundWeekday: mentions[1].weekday,
            now: now,
            calendar: calendar
        )
    }

    private static func makeWeekdayRange(
        outboundWeekday: Int,
        outboundModifier: String,
        inboundWeekday: Int,
        now: Date,
        calendar: Calendar
    ) -> PinyataResolvedTripDates? {
        let today = calendar.startOfDay(for: now)
        let currentWeekday = calendar.component(.weekday, from: today)
        var outboundOffset = (outboundWeekday - currentWeekday + 7) % 7
        if outboundModifier.lowercased() == "next", outboundOffset == 0 {
            outboundOffset = 7
        }

        guard let outbound = calendar.date(
            byAdding: .day,
            value: outboundOffset,
            to: today
        ) else {
            return nil
        }

        var inboundOffset = (inboundWeekday - outboundWeekday + 7) % 7
        if inboundOffset == 0 {
            inboundOffset = 7
        }
        guard let inbound = calendar.date(
            byAdding: .day,
            value: inboundOffset,
            to: outbound
        ) else {
            return nil
        }

        return PinyataResolvedTripDates(
            outbound: calendar.startOfDay(for: outbound),
            inbound: calendar.startOfDay(for: inbound)
        )
    }

    private struct WeekdayMention {
        let modifier: String
        let weekday: Int
    }

    private static func weekdayMentions(in input: String) -> [WeekdayMention] {
        let pattern =
            #"(?i)\b(?:(this|next)\s+)?(\#(weekdayPattern))\b"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let matches = expression.matches(
            in: input,
            range: NSRange(input.startIndex..., in: input)
        )
        return matches.compactMap { match in
            func value(at index: Int) -> String {
                let range = match.range(at: index)
                guard range.location != NSNotFound,
                      let swiftRange = Range(range, in: input) else {
                    return ""
                }
                return String(input[swiftRange])
            }

            guard let weekday = weekday(value(at: 2)) else { return nil }
            return WeekdayMention(
                modifier: value(at: 1),
                weekday: weekday
            )
        }
    }

    private static func makeRange(
        outboundDay: Int,
        outboundMonth: Int,
        outboundYear: Int?,
        inboundDay: Int,
        inboundMonth: Int,
        inboundYear: Int?,
        now: Date,
        calendar: Calendar
    ) -> PinyataResolvedTripDates? {
        let today = calendar.startOfDay(for: now)
        let inferredOutboundYear = outboundYear
            ?? nearestFutureYear(
                month: outboundMonth,
                day: outboundDay,
                today: today,
                calendar: calendar
            )
        guard let outbound = exactDate(
            year: inferredOutboundYear,
            month: outboundMonth,
            day: outboundDay,
            calendar: calendar
        ) else {
            return nil
        }

        let inferredInboundYear: Int
        if let inboundYear {
            inferredInboundYear = inboundYear
        } else if let outboundYear {
            inferredInboundYear = outboundYear
                + (monthAndDay(inboundMonth, inboundDay)
                    < monthAndDay(outboundMonth, outboundDay) ? 1 : 0)
        } else {
            inferredInboundYear = inferredOutboundYear
                + (monthAndDay(inboundMonth, inboundDay)
                    < monthAndDay(outboundMonth, outboundDay) ? 1 : 0)
        }

        guard let inbound = exactDate(
            year: inferredInboundYear,
            month: inboundMonth,
            day: inboundDay,
            calendar: calendar
        ), inbound >= outbound else {
            return nil
        }

        return PinyataResolvedTripDates(
            outbound: calendar.startOfDay(for: outbound),
            inbound: calendar.startOfDay(for: inbound)
        )
    }

    private static func nearestFutureYear(
        month: Int,
        day: Int,
        today: Date,
        calendar: Calendar
    ) -> Int {
        let currentYear = calendar.component(.year, from: today)
        guard let thisYear = calendar.date(
            from: DateComponents(year: currentYear, month: month, day: day)
        ) else {
            return currentYear
        }
        return thisYear >= today ? currentYear : currentYear + 1
    }

    private static func exactDate(
        year: Int,
        month: Int,
        day: Int,
        calendar: Calendar
    ) -> Date? {
        guard let date = calendar.date(
            from: DateComponents(year: year, month: month, day: day)
        ) else {
            return nil
        }
        let components = calendar.dateComponents(
            [.year, .month, .day],
            from: date
        )
        guard components.year == year,
              components.month == month,
              components.day == day else {
            return nil
        }
        return date
    }

    private static func monthAndDay(_ month: Int, _ day: Int) -> Int {
        month * 100 + day
    }

    private static func month(_ value: String) -> Int? {
        let key = String(value.lowercased().prefix(3))
        return [
            "jan": 1, "feb": 2, "mar": 3, "apr": 4,
            "may": 5, "jun": 6, "jul": 7, "aug": 8,
            "sep": 9, "oct": 10, "nov": 11, "dec": 12
        ][key]
    }

    private static func weekday(_ value: String) -> Int? {
        let key = String(value.lowercased().prefix(3))
        return [
            "sun": 1, "mon": 2, "tue": 3, "wed": 4,
            "thu": 5, "fri": 6, "sat": 7
        ][key]
    }

    private static func statedYear(
        in input: String,
        now: Date,
        calendar: Calendar
    ) -> Int? {
        if let value = capture(#"\b(20\d{2})\b"#, in: input)?.first,
           let year = Int(value) {
            return year
        }
        let currentYear = calendar.component(.year, from: now)
        if input.range(
            of: #"\bnext year\b"#,
            options: .regularExpression
        ) != nil {
            return currentYear + 1
        }
        if input.range(
            of: #"\bthis year\b"#,
            options: .regularExpression
        ) != nil {
            return currentYear
        }
        return nil
    }

    private static func capture(
        _ pattern: String,
        in input: String
    ) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(
                in: input,
                range: NSRange(input.startIndex..., in: input)
              ) else {
            return nil
        }

        return (1..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: input) else {
                return ""
            }
            return String(input[swiftRange])
        }
    }
}

struct PinyataMagicChange: Identifiable, Equatable, Sendable {
    var id: String { label }
    let label: String
    let before: String
    let after: String
}

struct PinyataReminderSuggestion: Equatable, Sendable {
    let settings: EventNotificationSettings
    let reason: String
}

enum PinyataReminderResolver {
    static func schedule(
        generated: EventNotificationSettings,
        input: String,
        eventDate: Date,
        now: Date,
        calendar: Calendar
    ) -> EventNotificationSettings {
        if input.range(
            of: #"\b(?:no|without|disable|turn\s+off|do\s+not|don't)\s+(?:any\s+)?(?:reminders?|notifications?)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return .off
        }

        if generated.isEnabled {
            return EventNotificationSettings(
                cadence: generated.cadence,
                hour: min(max(generated.hour, 0), 23),
                minute: min(max(generated.minute, 0), 59),
                customIntervalDays: min(max(generated.customIntervalDays, 1), 30)
            )
        }

        let today = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: eventDate)
        let days = max(
            calendar.dateComponents([.day], from: today, to: target).day ?? 0,
            0
        )
        let cadence: NotificationCadence
        if days > 30 {
            cadence = .milestones
        } else if days > 7 {
            cadence = .weekly
        } else {
            cadence = .daily
        }
        return EventNotificationSettings(
            cadence: cadence,
            hour: 9,
            minute: 0,
            customIntervalDays: 3
        )
    }
}

enum PinyataMagicError: LocalizedError, Equatable {
    case unavailable(String)
    case emptyInput
    case invalidDate
    case couldNotReadImage
    case generationFailed

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            reason
        case .emptyInput:
            "Add a few details first."
        case .invalidDate:
            "I couldn’t confidently understand the date. Add it manually and try again."
        case .couldNotReadImage:
            "I couldn’t read that image. Try a clearer screenshot or paste the booking text."
        case .generationFailed:
            "Pinyata Magic couldn’t finish that. Your existing countdown hasn’t changed."
        }
    }
}

@Generable
private struct GeneratedCountdownDraft {
    @Guide(description: "A short human countdown title")
    var title: String

    @Guide(
        description: "The countdown type",
        .anyOf(["holiday", "birthday", "wedding", "festival", "milestone", "other"])
    )
    var category: String

    @Guide(description: "Start date in yyyy-MM-dd")
    var startDate: String

    @Guide(description: "Start time in 24-hour HH:mm, or an empty string when no exact time was supplied")
    var startTime: String

    @Guide(description: "End or return date in yyyy-MM-dd, or an empty string")
    var endDate: String

    @Guide(description: "Whether this repeats every year")
    var repeatsYearly: Bool

    @Guide(
        description: "A fitting visual theme",
        .anyOf(["ocean", "sunset", "lagoon", "violet", "forest", "celebration"])
    )
    var theme: String

    @Guide(description: "A brief optional note, or an empty string")
    var note: String

    @Guide(description: "Three-letter departure airport IATA code only when the user explicitly wrote that exact code, otherwise empty")
    var departureAirport: String

    @Guide(description: "Three-letter arrival airport IATA code only when the user explicitly wrote that exact code, otherwise empty")
    var arrivalAirport: String

    @Guide(description: "Airline name as explicitly provided, or empty")
    var airline: String

    @Guide(description: "Outbound flight number as explicitly provided, or empty")
    var outboundFlight: String

    @Guide(description: "Return airline name as explicitly provided, or empty")
    var returnAirline: String

    @Guide(description: "Return flight number as explicitly provided, or empty")
    var returnFlight: String

    @Guide(description: "The city, island or country the user is visiting; never replace it with a guessed airport code")
    var destination: String

    @Guide(
        description: "A thoughtful enabled reminder cadence for new countdowns. Use off only when the user asks for no reminders.",
        .anyOf(["off", "milestones", "weekly", "daily", "custom"])
    )
    var reminderCadence: String

    @Guide(description: "Reminder hour in local time", .range(0...23))
    var reminderHour: Int

    @Guide(description: "Reminder minute", .range(0...59))
    var reminderMinute: Int

    @Guide(description: "Days between custom reminders", .range(1...30))
    var customReminderDays: Int

    @Guide(description: "One short sentence explaining the result")
    var explanation: String
}

@Generable
private struct GeneratedReminderSuggestion {
    @Guide(
        description: "Recommended cadence",
        .anyOf(["off", "milestones", "weekly", "daily", "custom"])
    )
    var cadence: String

    @Guide(description: "Reminder hour in local time", .range(0...23))
    var hour: Int

    @Guide(description: "Reminder minute", .range(0...59))
    var minute: Int

    @Guide(description: "Days between custom reminders", .range(1...30))
    var customDays: Int

    @Guide(description: "One friendly sentence explaining why this schedule fits")
    var reason: String
}

enum PinyataTravelResolver {
    static func destination(
        generatedDestination: String,
        input: String
    ) -> String {
        guard let explicit = explicitDestination(in: input) else {
            return generatedDestination.trimmed
        }
        let generated = generatedDestination.trimmed
        if searchable(generated) == searchable(explicit) {
            return generated
        }
        return explicit == explicit.lowercased()
            ? explicit.capitalized
            : explicit
    }

    static func explicitDestination(in input: String) -> String? {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?i)\bto\s+"#
        ) else {
            return nil
        }
        let matches = expression.matches(
            in: input,
            range: NSRange(input.startIndex..., in: input)
        )
        guard let match = matches.last,
              let routeRange = Range(match.range, in: input) else {
            return nil
        }

        var candidate = String(input[routeRange.upperBound...])
        let punctuation = candidate.firstIndex {
            $0 == "," || $0 == ";" || $0 == "\n"
        }
        if let punctuation {
            candidate = String(candidate[..<punctuation])
        }

        let temporalBoundary = #"""
        (?ix)
        \s+
        (?:
            on|from|between|departing|leaving|returning|back|
            next|this|tomorrow|tonight|for|with|
            and\s+(?:back|staying|returning|flying|coming)
        )
        \b
        |
        \s+\d{1,2}(?:st|nd|rd|th)?\b
        |
        \s+(?:
            jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|
            jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|
            oct(?:ober)?|nov(?:ember)?|dec(?:ember)?
        )\b
        """#
        if let boundary = candidate.range(
            of: temporalBoundary,
            options: .regularExpression
        ) {
            candidate = String(candidate[..<boundary.lowerBound])
        }

        candidate = candidate.replacingOccurrences(
            of: #"(?i)\s+(?:holiday|trip|vacation)$"#,
            with: "",
            options: .regularExpression
        )
        let result = candidate.trimmed
        return result.isEmpty ? nil : result
    }

    static func title(
        _ title: String,
        matchesDestination destination: String
    ) -> Bool {
        containsPhrase(destination, in: title)
    }

    static func explicitAirportCode(
        _ generatedCode: String,
        in input: String
    ) -> String {
        let code = normalizedAirportCode(generatedCode)
        guard code.count == 3, containsPhrase(code, in: input) else {
            return ""
        }
        return code
    }

    static func departureAirport(
        generatedCode: String,
        input: String
    ) -> String {
        let explicit = explicitAirportCode(generatedCode, in: input)
        if !explicit.isEmpty {
            return explicit
        }

        let namedMatches = TravelAirport.all.filter {
            containsPhrase($0.name, in: input)
        }
        if namedMatches.count == 1 {
            return namedMatches[0].code
        }

        let cityMatches = TravelAirport.all.filter {
            containsPhrase($0.city, in: input)
        }
        let uniqueCityCodes = Set(cityMatches.map(\.code))
        return uniqueCityCodes.count == 1 ? cityMatches[0].code : ""
    }

    static func flight(
        _ flight: PublicFlight,
        matchesDestination destination: String
    ) -> Bool {
        let query = searchable(destination)
        guard !query.isEmpty else { return true }

        let arrival = searchable(
            [
                flight.arrival.airportIATA,
                flight.arrival.airportName ?? "",
                flight.arrival.city,
                flight.arrival.country ?? ""
            ].joined(separator: " ")
        )
        guard !arrival.isEmpty else { return false }
        if arrival.contains(query) || query.contains(arrival) {
            return true
        }
        if let aliases = destinationAliases[query],
           aliases.contains(where: { containsPhrase($0, in: arrival) }) {
            return true
        }

        let ignored = Set(["the", "trip", "holiday", "vacation", "to"])
        let tokens = query
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count >= 3 && !ignored.contains($0) }
        return !tokens.isEmpty && tokens.allSatisfy {
            arrival.split(separator: " ").contains(Substring($0))
        }
    }

    private static func normalizedAirportCode(_ value: String) -> String {
        String(
            value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
                .filter(\.isLetter)
                .prefix(3)
        )
    }

    private static func containsPhrase(_ phrase: String, in input: String) -> Bool {
        let haystack = " \(searchable(input)) "
        let needle = " \(searchable(phrase)) "
        return needle.count > 2 && haystack.contains(needle)
    }

    private static func searchable(_ value: String) -> String {
        let normalizedCharacters = value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(normalizedCharacters)
            .split(separator: " ")
            .joined(separator: " ")
    }

    private static let destinationAliases: [String: [String]] = [
        "iceland": ["KEF", "Keflavík", "Reykjavík", "RKV", "AEY"]
    ]
}

enum TripNameSuggester {
    static func title(
        destination: String,
        arrivalCity: String = "",
        arrivalAirport: String = "",
        startDate: Date,
        endDate: Date? = nil,
        calendar: Calendar = .current
    ) -> String {
        let place = resolvedPlace(
            destination: destination,
            arrivalCity: arrivalCity,
            arrivalAirport: arrivalAirport
        )
        let emoji = destinationEmoji(
            place: place,
            arrivalAirport: arrivalAirport,
            month: calendar.component(.month, from: startDate)
        )

        guard !place.isEmpty else {
            return "\(monthName(for: startDate, calendar: calendar)) escape \(emoji)"
        }
        if includesNewYear(startDate, endDate, calendar: calendar) {
            return "New Year in \(place) 🎆"
        }
        if includesChristmas(startDate, endDate, calendar: calendar) {
            return "Christmas in \(place) 🎄"
        }
        if isWeekendBreak(startDate, endDate, calendar: calendar) {
            return "\(place) weekend \(emoji)"
        }

        let month = calendar.component(.month, from: startDate)
        if (6...8).contains(month),
           let endDate,
           calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: startDate),
            to: calendar.startOfDay(for: endDate)
           ).day ?? 0 >= 5 {
            return "\(place) summer \(emoji)"
        }
        return "\(place) in \(monthName(for: startDate, calendar: calendar)) \(emoji)"
    }

    private static func resolvedPlace(
        destination: String,
        arrivalCity: String,
        arrivalAirport: String
    ) -> String {
        let destination = cleanedPlace(destination)
        let arrivalCity = cleanedPlace(arrivalCity)
        if looksLikeAccommodation(destination), !arrivalCity.isEmpty {
            return arrivalCity
        }
        if !destination.isEmpty { return destination }
        if !arrivalCity.isEmpty { return arrivalCity }
        return airportCities[arrivalAirport.uppercased()] ?? ""
    }

    private static func cleanedPlace(_ rawValue: String) -> String {
        var value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.replacingOccurrences(
            of: #"(?i)\s+(?:holiday|trip|vacation|countdown)$"#,
            with: "",
            options: .regularExpression
        )
        if let comma = value.firstIndex(of: ",") {
            value = String(value[..<comma])
        }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count > 28 else { return value }
        let prefix = value.prefix(28)
        if let space = prefix.lastIndex(of: " ") {
            return String(prefix[..<space])
        }
        return String(prefix)
    }

    private static func looksLikeAccommodation(_ value: String) -> Bool {
        let value = value.lowercased()
        return [
            "hotel", "resort", "hostel", "apartments", "apartment",
            "villa", "holiday inn", "airbnb", "lodge"
        ].contains { value.contains($0) }
    }

    private static func monthName(for date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMMM"
        return formatter.string(from: date)
    }

    private static func isWeekendBreak(
        _ startDate: Date,
        _ endDate: Date?,
        calendar: Calendar
    ) -> Bool {
        guard let endDate else { return false }
        let start = calendar.startOfDay(for: startDate)
        let end = calendar.startOfDay(for: endDate)
        guard end >= start,
              let duration = calendar.dateComponents([.day], from: start, to: end).day,
              duration <= 4 else { return false }

        return dates(from: start, through: end, calendar: calendar).contains {
            calendar.isDateInWeekend($0)
        }
    }

    private static func includesChristmas(
        _ startDate: Date,
        _ endDate: Date?,
        calendar: Calendar
    ) -> Bool {
        dates(from: startDate, through: endDate ?? startDate, calendar: calendar)
            .contains {
                calendar.component(.month, from: $0) == 12
                    && calendar.component(.day, from: $0) == 25
            }
    }

    private static func includesNewYear(
        _ startDate: Date,
        _ endDate: Date?,
        calendar: Calendar
    ) -> Bool {
        dates(from: startDate, through: endDate ?? startDate, calendar: calendar)
            .contains {
                let month = calendar.component(.month, from: $0)
                let day = calendar.component(.day, from: $0)
                return (month == 12 && day == 31) || (month == 1 && day == 1)
            }
    }

    private static func dates(
        from startDate: Date,
        through endDate: Date,
        calendar: Calendar
    ) -> [Date] {
        let start = calendar.startOfDay(for: startDate)
        let end = max(start, calendar.startOfDay(for: endDate))
        let count = min(
            max(calendar.dateComponents([.day], from: start, to: end).day ?? 0, 0),
            370
        )
        return (0...count).compactMap {
            calendar.date(byAdding: .day, value: $0, to: start)
        }
    }

    private static func destinationEmoji(
        place: String,
        arrivalAirport: String,
        month: Int
    ) -> String {
        let place = place
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
        for (keywords, emoji) in placeEmojis where keywords.contains(where: place.contains) {
            return emoji
        }
        if let emoji = airportEmojis[arrivalAirport.uppercased()] { return emoji }
        switch month {
        case 12, 1, 2: return "❄️"
        case 3...5: return "🌸"
        case 6...8: return "☀️"
        case 9...11: return "🍂"
        default: return "✈️"
        }
    }

    private static let airportCities: [String: String] = [
        "CDG": "Paris", "ORY": "Paris", "BVA": "Paris",
        "BCN": "Barcelona", "PMI": "Mallorca", "KEF": "Iceland",
        "RKV": "Iceland", "MUC": "Munich", "ZRH": "Zurich",
        "FCO": "Rome", "CIA": "Rome", "AMS": "Amsterdam",
        "JFK": "New York", "EWR": "New York", "LGA": "New York"
    ]

    private static let airportEmojis: [String: String] = [
        "CDG": "🇫🇷", "ORY": "🇫🇷", "BVA": "🇫🇷",
        "BCN": "🇪🇸", "PMI": "🇪🇸", "IBZ": "🇪🇸", "AGP": "🇪🇸",
        "ALC": "🇪🇸", "TFS": "🇪🇸", "ACE": "🇪🇸", "LPA": "🇪🇸",
        "KEF": "🇮🇸", "RKV": "🇮🇸", "MUC": "🇩🇪", "BER": "🇩🇪",
        "ZRH": "🇨🇭", "GVA": "🇨🇭", "FCO": "🇮🇹", "CIA": "🇮🇹",
        "MXP": "🇮🇹", "VCE": "🇮🇹", "AMS": "🇳🇱", "LIS": "🇵🇹",
        "FAO": "🇵🇹", "ATH": "🇬🇷", "HER": "🇬🇷", "RHO": "🇬🇷",
        "JTR": "🇬🇷", "DUB": "🇮🇪", "JFK": "🇺🇸", "EWR": "🇺🇸",
        "LGA": "🇺🇸", "DXB": "🇦🇪", "HND": "🇯🇵", "NRT": "🇯🇵"
    ]

    private static let placeEmojis: [([String], String)] = [
        (["paris", "france", "nice", "lyon"], "🇫🇷"),
        (["barcelona", "mallorca", "majorca", "palma", "ibiza", "madrid", "tenerife", "lanzarote", "gran canaria", "malaga", "alicante", "spain"], "🇪🇸"),
        (["iceland", "reykjavik", "keflavik"], "🇮🇸"),
        (["munich", "berlin", "hamburg", "germany"], "🇩🇪"),
        (["zurich", "geneva", "switzerland"], "🇨🇭"),
        (["rome", "milan", "venice", "italy", "florence", "naples"], "🇮🇹"),
        (["amsterdam", "netherlands"], "🇳🇱"),
        (["lisbon", "algarve", "faro", "portugal"], "🇵🇹"),
        (["athens", "crete", "rhodes", "santorini", "corfu", "greece"], "🇬🇷"),
        (["dublin", "ireland"], "🇮🇪"),
        (["new york", "los angeles", "miami", "orlando", "usa", "united states"], "🇺🇸"),
        (["dubai", "abu dhabi"], "🇦🇪"),
        (["tokyo", "osaka", "japan"], "🇯🇵"),
        (["sydney", "melbourne", "australia"], "🇦🇺"),
        (["bangkok", "phuket", "thailand"], "🇹🇭"),
        (["maldives"], "🏝️"),
        (["disney", "universal"], "🎢"),
        (["ski", "alps"], "⛷️")
    ]
}

actor PinyataMagicService {
    static let shared = PinyataMagicService()

    nonisolated var availability: PinyataMagicAvailability {
#if DEBUG
        if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] == "1" {
            return .available
        }
        if ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_PINYATA_UNAVAILABLE"
        ] == "1" {
            return .unavailable("Pinyata Magic isn’t available on this device.")
        }
#endif
        switch SystemLanguageModel.default.availability {
        case .available:
            return .available
        case .unavailable(.deviceNotEligible):
            return .unavailable("Pinyata Magic needs an Apple Intelligence-compatible device.")
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable("Turn on Apple Intelligence in Settings to use Pinyata Magic.")
        case .unavailable(.modelNotReady):
            return .unavailable("Pinyata Magic is still getting ready. You can build this countdown manually for now.")
        case .unavailable:
            return .unavailable("Pinyata Magic isn’t available right now. You can build this countdown manually.")
        @unknown default:
            return .unavailable("Pinyata Magic isn’t available right now. You can build this countdown manually.")
        }
    }

    func draft(
        from input: String,
        purpose: PinyataMagicPurpose,
        inputSource: PinyataMagicInputSource = .text,
        existingEvent: CountdownEvent? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) async throws -> PinyataMagicDraft {
        let input = input.trimmed
        guard !input.isEmpty else { throw PinyataMagicError.emptyInput }
        guard case .available = availability else {
            if case .unavailable(let reason) = availability {
                throw PinyataMagicError.unavailable(reason)
            }
            throw PinyataMagicError.generationFailed
        }

#if DEBUG
        if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] == "1" {
            var fixture = Self.fixtureDraft(
                purpose: purpose,
                existingEvent: existingEvent,
                now: now,
                calendar: calendar
            )
            fixture = Self.applyingExplicitTripDates(
                to: fixture,
                from: input,
                now: now,
                calendar: calendar
            )
            fixture = Self.applyingExplicitTripRoute(
                to: fixture,
                from: input
            )
            fixture = Self.applyingBookingDetails(
                to: fixture,
                from: input,
                purpose: purpose,
                inputSource: inputSource
            )
            fixture = Self.applyingSmartReminderSchedule(
                to: fixture,
                from: input,
                purpose: purpose,
                now: now,
                calendar: calendar
            )
            let verified = try await verifyFlights(in: fixture, calendar: calendar)
            return Self.applyingEngagingTripName(
                to: verified,
                input: input,
                purpose: purpose,
                calendar: calendar
            )
        }
#endif

        let context = existingEvent.map {
            Self.eventContext(PinyataMagicDraft(event: $0, calendar: calendar))
        } ?? "There is no existing countdown."
        let session = LanguageModelSession(instructions: """
            You turn the user's own words into a countdown draft for an iPhone app.
            Extract facts; never invent a flight, airport, hotel, booking detail, date or time.
            Resolve relative dates using the supplied current local date.
            Keep both dates in a range such as "1-4 Dec" in the same inferred
            year. Only cross into another year when the range crosses December
            into January or the user explicitly supplies different years.
            If no exact time is supplied, return an empty startTime. The app will use midday.
            Birthdays always use category birthday, repeat yearly, and have no start time.
            A trip, holiday, vacation, flight, or travelling plan always uses category holiday.
            Trips and holidays are one-off, so repeatsYearly must always be false.
            Give holidays a short, lively destination-led name with one fitting emoji.
            Use the dates for useful context, such as "Paris weekend 🇫🇷" or
            "Iceland in December 🇮🇸".
            Never use generic titles such as "Travel countdown" or "Trip countdown".
            Put a named destination in destination even when no hotel was supplied.
            Only return an airport code when the user explicitly wrote that exact
            three-letter code. Never infer an IATA code from a city, island or country.
            Keep destinations such as Iceland as the literal place name; the app matches
            that place against live flight results.
            Only return flight numbers the user explicitly supplied.
            Missing flight details are fine because the app performs a live flight lookup.
            For every new countdown, choose a useful enabled reminder schedule
            based on how far away and important the event is. Use off only when
            the user explicitly asks for no reminders or notifications.
            Preserve every existing value during an edit unless the user explicitly changes it.
            Use an empty string for missing optional text.
            Keep titles short, natural and engaging.
            Do not include personal data in the explanation.
            """)
        let response = try await session.respond(
            to: """
                Task: \(purpose.rawValue)
                Current local date and time: \(Self.contextDate(now, calendar: calendar))
                Existing countdown:
                \(context)

                User input:
                \(input)
                """,
            generating: GeneratedCountdownDraft.self,
            options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 1_024)
        )

        var draft = Self.normalized(
            response.content,
            input: input,
            purpose: purpose
        )
        draft = Self.applyingExplicitTripDates(
            to: draft,
            from: input,
            now: now,
            calendar: calendar
        )
        draft = Self.applyingExplicitTripRoute(
            to: draft,
            from: input
        )
        draft = Self.applyingBookingDetails(
            to: draft,
            from: input,
            purpose: purpose,
            inputSource: inputSource
        )
        draft = Self.applyingSmartReminderSchedule(
            to: draft,
            from: input,
            purpose: purpose,
            now: now,
            calendar: calendar
        )
        _ = try draft.event(preserving: existingEvent, calendar: calendar)
        let verified = try await verifyFlights(in: draft, calendar: calendar)
        return Self.applyingEngagingTripName(
            to: verified,
            input: input,
            purpose: purpose,
            calendar: calendar
        )
    }

    func refreshFlightLookup(
        in draft: PinyataMagicDraft,
        automaticallyPredict: Bool = true,
        calendar: Calendar = .current
    ) async throws -> PinyataMagicDraft {
        try await verifyFlights(
            in: draft,
            calendar: calendar,
            automaticallyPredict: automaticallyPredict
        )
    }

    func reminderSuggestion(
        for event: CountdownEvent,
        now: Date = .now,
        calendar: Calendar = .current
    ) async throws -> PinyataReminderSuggestion {
        guard case .available = availability else {
            if case .unavailable(let reason) = availability {
                throw PinyataMagicError.unavailable(reason)
            }
            throw PinyataMagicError.generationFailed
        }

#if DEBUG
        if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] == "1" {
            return PinyataReminderSuggestion(
                settings: EventNotificationSettings(
                    cadence: .milestones,
                    hour: 9,
                    minute: 0,
                    customIntervalDays: 3
                ),
                reason: "Milestones build excitement without sending too many reminders."
            )
        }
#endif

        let session = LanguageModelSession(instructions: """
            Recommend a restrained reminder schedule for one countdown.
            Prefer milestones for events far away, weekly when closer, and daily only when very close.
            Respect the event type. Keep the reason useful and under 18 words.
            """)
        let response = try await session.respond(
            to: """
                Current local date and time: \(Self.contextDate(now, calendar: calendar))
                Countdown:
                \(Self.eventContext(PinyataMagicDraft(event: event, calendar: calendar)))
                """,
            generating: GeneratedReminderSuggestion.self,
            options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 256)
        )
        return PinyataReminderSuggestion(
            settings: EventNotificationSettings(
                cadence: Self.cadence(response.content.cadence),
                hour: response.content.hour,
                minute: response.content.minute,
                customIntervalDays: response.content.customDays
            ),
            reason: response.content.reason.trimmed
        )
    }

    private func verifyFlights(
        in draft: PinyataMagicDraft,
        calendar: Calendar,
        automaticallyPredict: Bool = true
    ) async throws -> PinyataMagicDraft {
        var draft = draft
        let wasPredicted = draft.flightVerification == .predicted
        draft.outboundFlightOptions = []
        draft.returnFlightOptions = []

        guard draft.category == .holiday else {
            draft.flightVerification = .notNeeded
            return draft
        }

        // AI-created trips are always one-off. Recurrence is useful for birthdays,
        // but silently repeating a real booking next year is actively misleading.
        draft.repeatsYearly = false

        guard let event = try? draft.event(calendar: calendar),
              draft.departureAirport.trimmed.count == 3 else {
            draft.flightVerification = .needsDepartureAirport
            return draft
        }

        let outboundNumber = Self.normalizedFlight(draft.outboundFlight)
        let returnNumber = Self.normalizedFlight(draft.returnFlight)
        let explicitNumbers = draft.explicitFlightNumbers.map(
            Self.normalizedFlight
        )
        let suppliedOutboundNumbers = Self.uniqueFlightNumbers(
            [outboundNumber] + explicitNumbers
        )
        var needsSelection = false
        var hasUnverifiedNumber = false
        var lookupFailed = false
        var outboundLookupWasEmpty = false
        var madePrediction = false

        do {
            let allFlights = try await PublicTravelAPI.shared.searchFlights(
                origin: draft.departureAirport,
                destination: draft.arrivalAirport.trimmed.nilIfEmpty,
                departureDate: event.targetDate
            )
            let flights = Self.outboundCandidates(
                from: allFlights,
                for: draft
            )
            if let match = PinyataBookingResolver.matchingFlight(
                numbers: suppliedOutboundNumbers,
                in: flights
            ) {
                let existingSource = draft.outboundFlightSource
                draft.selectOutboundFlight(match, calendar: calendar)
                draft.outboundFlightSource = Self.matchedFlightSource(
                    existing: existingSource,
                    cameFromScreenshot: draft.bookingWasScreenshot
                )
                draft.outboundFlightOptions = flights
            } else if let match = PinyataBookingResolver.matchingFlight(
                bookingText: draft.bookingEvidenceText,
                in: flights
            ) {
                let existingSource = draft.outboundFlightSource
                draft.selectOutboundFlight(match, calendar: calendar)
                draft.outboundFlightSource = Self.matchedFlightSource(
                    existing: existingSource,
                    cameFromScreenshot: draft.bookingWasScreenshot
                )
                draft.outboundFlightOptions = flights
            } else if suppliedOutboundNumbers.isEmpty {
                if automaticallyPredict,
                   let predicted = PinyataFlightPredictor.outbound(
                    from: flights
                   ) {
                    draft.selectOutboundFlight(predicted, calendar: calendar)
                    draft.outboundFlightSource = .predicted
                    draft.outboundFlightOptions = flights
                    madePrediction = true
                } else {
                    draft.outboundFlightOptions = flights
                    needsSelection = !flights.isEmpty
                }
                outboundLookupWasEmpty = flights.isEmpty
            } else {
                draft.outboundFlightOptions = flights
                hasUnverifiedNumber = true
                outboundLookupWasEmpty = flights.isEmpty
            }
        } catch {
            lookupFailed = true
        }

        if let refreshedEvent = try? draft.event(calendar: calendar),
           let returnDate = refreshedEvent.endDate,
           draft.arrivalAirport.trimmed.count == 3 {
            do {
                let flights = try await PublicTravelAPI.shared.searchFlights(
                    origin: draft.arrivalAirport,
                    destination: draft.departureAirport,
                    departureDate: returnDate
                )
                let selectedOutboundNumber = Self.normalizedFlight(
                    draft.outboundFlight
                )
                let suppliedReturnNumbers = Self.uniqueFlightNumbers(
                    [returnNumber] + explicitNumbers.filter {
                        $0 != selectedOutboundNumber
                    }
                )
                if let match = PinyataBookingResolver.matchingFlight(
                    numbers: suppliedReturnNumbers,
                    in: flights
                ) {
                    let existingSource = draft.returnFlightSource
                    draft.selectReturnFlight(match)
                    draft.returnFlightSource = Self.matchedFlightSource(
                        existing: existingSource,
                        cameFromScreenshot: draft.bookingWasScreenshot
                    )
                    draft.returnFlightOptions = flights
                } else if let match = PinyataBookingResolver.matchingFlight(
                    bookingText: draft.bookingEvidenceText,
                    in: flights
                ) {
                    let existingSource = draft.returnFlightSource
                    draft.selectReturnFlight(match)
                    draft.returnFlightSource = Self.matchedFlightSource(
                        existing: existingSource,
                        cameFromScreenshot: draft.bookingWasScreenshot
                    )
                    draft.returnFlightOptions = flights
                } else if suppliedReturnNumbers.isEmpty {
                    if automaticallyPredict,
                       let predicted = PinyataFlightPredictor.returning(
                        from: flights,
                        outboundAirline: draft.airline
                       ) {
                        draft.selectReturnFlight(predicted)
                        draft.returnFlightSource = .predicted
                        draft.returnFlightOptions = flights
                        madePrediction = true
                    } else {
                        draft.returnFlightOptions = flights
                        needsSelection = needsSelection || !flights.isEmpty
                    }
                } else {
                    draft.returnFlightOptions = flights
                    hasUnverifiedNumber = true
                }
            } catch {
                lookupFailed = true
            }
        }

        let outboundWasResolved = draft.outboundFlightSource != .none
            && draft.outboundFlightReference != nil
        let returnIsRequired = event.endDate != nil
            && draft.arrivalAirport.trimmed.count == 3
        let returnWasResolved = !returnIsRequired
            || (
                draft.returnFlightSource != .none
                    && draft.returnFlightReference != nil
            )
        let allRequiredFlightsWereResolved = outboundWasResolved
            && returnWasResolved

        if hasUnverifiedNumber && !allRequiredFlightsWereResolved {
            draft.flightVerification = .unverified
        } else if madePrediction || (wasPredicted && automaticallyPredict) {
            draft.flightVerification = .predicted
        } else if needsSelection {
            draft.flightVerification = .selectionRequired
        } else if lookupFailed {
            draft.flightVerification = .lookupFailed
        } else if outboundLookupWasEmpty && suppliedOutboundNumbers.isEmpty {
            draft.flightVerification = .noFlights
        } else {
            draft.flightVerification = .verified
        }
        return draft
    }

    private static func matchedFlightSource(
        existing: PinyataFlightSource,
        cameFromScreenshot: Bool
    ) -> PinyataFlightSource {
        switch existing {
        case .predicted, .confirmed:
            return existing
        case .none, .screenshot:
            return cameFromScreenshot ? .screenshot : .confirmed
        }
    }

    private static func normalized(
        _ generated: GeneratedCountdownDraft,
        input: String,
        purpose: PinyataMagicPurpose
    ) -> PinyataMagicDraft {
        let generatedCategory = EventCategory(rawValue: generated.category) ?? .other
        let category = purpose != .edit && containsTripLanguage(input)
            ? EventCategory.holiday
            : generatedCategory
        let generatedDestination = generated.destination.trimmed
        let destination = purpose == .edit
            ? generatedDestination
            : PinyataTravelResolver.destination(
                generatedDestination: generatedDestination,
                input: input
            )
        let departureAirport = purpose == .edit
            ? generated.departureAirport.trimmed
            : PinyataTravelResolver.departureAirport(
                generatedCode: generated.departureAirport,
                input: input
            )
        let arrivalAirport = purpose == .edit
            ? generated.arrivalAirport.trimmed
            : PinyataTravelResolver.explicitAirportCode(
                generated.arrivalAirport,
                in: input
            )
        let rawTitle = generated.title.trimmed
        let explicitDestination = PinyataTravelResolver.explicitDestination(
            in: input
        )
        let titleNeedsCorrection = category == .holiday
            && (
                isGenericTripTitle(rawTitle)
                    || (
                        explicitDestination != nil
                            && !PinyataTravelResolver.title(
                                rawTitle,
                                matchesDestination: destination
                            )
                    )
            )
        let title = titleNeedsCorrection
            ? holidayTitle(destination: destination, arrivalAirport: arrivalAirport)
            : rawTitle

        return PinyataMagicDraft(
            title: title,
            category: category,
            startDate: generated.startDate.trimmed,
            startTime: generated.startTime.trimmed,
            endDate: generated.endDate.trimmed,
            repeatsYearly: category == .birthday
                ? true
                : (category == .holiday ? false : generated.repeatsYearly),
            theme: EventTheme(rawValue: generated.theme) ?? .ocean,
            note: generated.note.trimmed,
            departureAirport: departureAirport,
            arrivalAirport: arrivalAirport,
            airline: generated.airline,
            outboundFlight: generated.outboundFlight,
            returnAirline: generated.returnAirline,
            returnFlight: generated.returnFlight,
            destination: destination,
            requiresDestinationMatch: explicitDestination != nil,
            notificationSettings: EventNotificationSettings(
                cadence: cadence(generated.reminderCadence),
                hour: generated.reminderHour,
                minute: generated.reminderMinute,
                customIntervalDays: generated.customReminderDays
            ),
            explanation: generated.explanation.trimmed
        )
    }

    private static func applyingExplicitTripDates(
        to draft: PinyataMagicDraft,
        from input: String,
        now: Date,
        calendar: Calendar
    ) -> PinyataMagicDraft {
        guard draft.category == .holiday,
              let dates = PinyataTripDateResolver.explicitRange(
                in: input,
                now: now,
                calendar: calendar
              ) else {
            return draft
        }

        var corrected = draft
        let formatter = PinyataMagicDraft.dateFormatter(calendar: calendar)
        corrected.startDate = formatter.string(from: dates.outbound)
        corrected.endDate = formatter.string(from: dates.inbound)
        corrected.repeatsYearly = false
        return corrected
    }

    private static func applyingExplicitTripRoute(
        to draft: PinyataMagicDraft,
        from input: String
    ) -> PinyataMagicDraft {
        guard draft.category == .holiday else { return draft }
        var corrected = draft

        if let departureAirport = PinyataTravelResolver.departureAirport(
            generatedCode: draft.departureAirport,
            input: input
        ).nilIfEmpty {
            corrected.departureAirport = departureAirport
        }

        guard PinyataTravelResolver.explicitDestination(in: input) != nil else {
            return corrected
        }
        corrected.requiresDestinationMatch = true
        corrected.destination = PinyataTravelResolver.destination(
            generatedDestination: draft.destination,
            input: input
        )
        corrected.arrivalAirport = PinyataTravelResolver.explicitAirportCode(
            draft.arrivalAirport,
            in: input
        )
        if !PinyataTravelResolver.title(
            corrected.title,
            matchesDestination: corrected.destination
        ) {
            corrected.title = holidayTitle(
                destination: corrected.destination,
                arrivalAirport: corrected.arrivalAirport
            )
        }
        return corrected
    }

    private static func applyingBookingDetails(
        to draft: PinyataMagicDraft,
        from input: String,
        purpose: PinyataMagicPurpose,
        inputSource: PinyataMagicInputSource
    ) -> PinyataMagicDraft {
        let flightNumbers = PinyataBookingResolver.flightNumbers(in: input)
        guard purpose == .bookingImport || !flightNumbers.isEmpty else {
            return draft
        }

        var corrected = draft
        corrected.explicitFlightNumbers = flightNumbers
        corrected.bookingEvidenceText = input
        corrected.bookingWasScreenshot = inputSource == .screenshot
        if !flightNumbers.isEmpty {
            corrected.category = .holiday
            corrected.repeatsYearly = false
        }

        let airportCodes = PinyataBookingResolver.airportCodes(in: input)
        if corrected.departureAirport.trimmed.isEmpty,
           let departure = airportCodes.first {
            corrected.departureAirport = departure
        }
        if corrected.arrivalAirport.trimmed.isEmpty,
           airportCodes.count > 1 {
            corrected.arrivalAirport = airportCodes[1]
        }
        return corrected
    }

    private static func applyingEngagingTripName(
        to draft: PinyataMagicDraft,
        input: String,
        purpose: PinyataMagicPurpose,
        calendar: Calendar
    ) -> PinyataMagicDraft {
        guard draft.category == .holiday,
              purpose != .edit,
              !inputSuppliesCustomTitle(input),
              let event = try? draft.event(calendar: calendar) else {
            return draft
        }

        var corrected = draft
        corrected.title = TripNameSuggester.title(
            destination: draft.destination,
            arrivalAirport: draft.arrivalAirport,
            startDate: event.targetDate,
            endDate: event.endDate,
            calendar: calendar
        )
        return corrected
    }

    private static func inputSuppliesCustomTitle(_ input: String) -> Bool {
        input.range(
            of: #"\b(?:called|named|name it|call it|title it)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil
    }

    private static func applyingSmartReminderSchedule(
        to draft: PinyataMagicDraft,
        from input: String,
        purpose: PinyataMagicPurpose,
        now: Date,
        calendar: Calendar
    ) -> PinyataMagicDraft {
        guard purpose != .edit,
              let event = try? draft.event(calendar: calendar) else {
            return draft
        }
        var corrected = draft
        corrected.notificationSettings = PinyataReminderResolver.schedule(
            generated: draft.notificationSettings,
            input: input,
            eventDate: event.targetDate,
            now: now,
            calendar: calendar
        )
        return corrected
    }

    private static func containsTripLanguage(_ input: String) -> Bool {
        if input.range(
            of: #"\b(trip|holiday|vacation|flight|fly|flying|travel|travelling|traveling)\b"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return true
        }
        return PinyataTravelResolver.explicitDestination(in: input) != nil
            && !PinyataTravelResolver.departureAirport(
                generatedCode: "",
                input: input
            ).isEmpty
    }

    private static func isGenericTripTitle(_ title: String) -> Bool {
        let title = title.lowercased().trimmed
        return title.isEmpty
            || title == "travel"
            || title == "trip"
            || title == "holiday"
            || title == "my trip"
            || title == "my holiday"
            || title.contains("travel countdown")
            || title.contains("trip countdown")
            || title.contains("holiday countdown")
    }

    private static func holidayTitle(
        destination: String,
        arrivalAirport: String
    ) -> String {
        if !destination.isEmpty {
            return "\(destination) holiday"
        }
        if !arrivalAirport.isEmpty {
            return "\(arrivalAirport.uppercased()) holiday"
        }
        return "My holiday"
    }

    private static func cadence(_ rawValue: String) -> NotificationCadence {
        NotificationCadence(rawValue: rawValue) ?? .off
    }

    private static func normalizedFlight(_ value: String) -> String {
        value.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func uniqueFlightNumbers(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        return values.filter {
            !$0.isEmpty && seen.insert($0).inserted
        }
    }

    private static func outboundCandidates(
        from flights: [PublicFlight],
        for draft: PinyataMagicDraft
    ) -> [PublicFlight] {
        guard draft.arrivalAirport.trimmed.isEmpty,
              !draft.destination.trimmed.isEmpty else {
            return flights
        }

        let matches = flights.filter {
            PinyataTravelResolver.flight(
                $0,
                matchesDestination: draft.destination
            )
        }
        // An explicit route must never degrade into an unrelated destination.
        // Inferred hotel or colloquial place names can still fall back to real
        // departures so the person has a useful manual choice.
        if draft.requiresDestinationMatch {
            return matches
        }
        return matches.isEmpty ? flights : matches
    }

    private static func contextDate(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE, yyyy-MM-dd HH:mm zzz"
        return formatter.string(from: date)
    }

    private static func eventContext(_ draft: PinyataMagicDraft) -> String {
        """
        name: \(draft.title)
        category: \(draft.category.rawValue)
        start date: \(draft.startDate)
        start time: \(draft.startTime)
        end date: \(draft.endDate)
        repeats yearly: \(draft.repeatsYearly)
        theme: \(draft.theme.rawValue)
        note: \(draft.note)
        departure airport: \(draft.departureAirport)
        arrival airport: \(draft.arrivalAirport)
        airline: \(draft.airline)
        outbound flight: \(draft.outboundFlight)
        return airline: \(draft.returnAirline)
        return flight: \(draft.returnFlight)
        destination or hotel: \(draft.destination)
        reminder cadence: \(draft.notificationSettings.cadence.rawValue)
        reminder time: \(draft.notificationSettings.hour):\(draft.notificationSettings.minute)
        custom reminder days: \(draft.notificationSettings.customIntervalDays)
        """
    }

#if DEBUG
    private static func fixtureDraft(
        purpose: PinyataMagicPurpose,
        existingEvent: CountdownEvent?,
        now: Date,
        calendar: Calendar
    ) -> PinyataMagicDraft {
        if purpose == .edit, let existingEvent {
            var draft = PinyataMagicDraft(event: existingEvent, calendar: calendar)
            draft.theme = .violet
            draft.notificationSettings = EventNotificationSettings(
                cadence: .weekly,
                hour: 9,
                minute: 0,
                customIntervalDays: 3
            )
            draft.explanation = "I updated the colour and reminders and kept everything else."
            return draft
        }

        let target = calendar.date(byAdding: .day, value: 42, to: now) ?? now
        if ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_PINYATA_ICELAND"
        ] == "1" {
            return PinyataMagicDraft(
                title: "Iceland holiday",
                category: .holiday,
                startDate: PinyataMagicDraft.dateFormatter(calendar: calendar)
                    .string(from: target),
                endDate: PinyataMagicDraft.dateFormatter(calendar: calendar)
                    .string(
                        from: calendar.date(
                            byAdding: .day,
                            value: 7,
                            to: target
                        ) ?? target
                    ),
                theme: .lagoon,
                departureAirport: "LGW",
                arrivalAirport: "",
                destination: "Iceland",
                notificationSettings: EventNotificationSettings(
                    cadence: .milestones,
                    hour: 9,
                    minute: 0,
                    customIntervalDays: 3
                ),
                explanation: "I found your Iceland trip and checked live flights."
            )
        }
        let isMissingAirportJourney =
            ProcessInfo.processInfo.environment[
                "COUNTDOWN_UI_TEST_PINYATA_MISSING_AIRPORT"
            ] == "1"
        return PinyataMagicDraft(
            title: purpose == .bookingImport ? "Barcelona holiday" : "Summer in Barcelona",
            category: .holiday,
            startDate: PinyataMagicDraft.dateFormatter(calendar: calendar).string(from: target),
            endDate: PinyataMagicDraft.dateFormatter(calendar: calendar)
                .string(from: calendar.date(byAdding: .day, value: 7, to: target) ?? target),
            theme: .ocean,
            departureAirport: isMissingAirportJourney ? "" : "LGW",
            arrivalAirport: "BCN",
            destination: "Barcelona",
            notificationSettings: EventNotificationSettings(
                cadence: .milestones,
                hour: 9,
                minute: 0,
                customIntervalDays: 3
            ),
            explanation: "I found the trip dates and made a relaxed reminder schedule."
        )
    }
#endif
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
