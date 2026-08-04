import Foundation

enum PublicTravelDateFormatter {
    static func string(from date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year,
              let month = components.month,
              let day = components.day else {
            return ""
        }

        return String(
            format: "%04d-%02d-%02d",
            locale: Locale(identifier: "en_US_POSIX"),
            year,
            month,
            day
        )
    }
}

actor PublicTravelAPI {
    static let shared = PublicTravelAPI()

    typealias FlightTransport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let session: URLSession
    private let travellerEndpoint: URL?
    private let travellerAPIKey: String
    private let flightTransport: FlightTransport
    private let retryDelays: [Duration]
    private var cachedFlightSearches: [FlightSearchKey: [PublicFlight]] = [:]
    private var inFlightSearches: [FlightSearchKey: Task<[PublicFlight], Error>] = [:]

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration)
        self.session = session
        travellerEndpoint = (Bundle.main.object(forInfoDictionaryKey: "TRAVELLER_URL") as? String)
            .flatMap(URL.init(string:))
        travellerAPIKey = Bundle.main.object(forInfoDictionaryKey: "TRAVELLER_KEY") as? String ?? ""
        retryDelays = [.milliseconds(250), .milliseconds(700)]
        flightTransport = { request in
            try await session.data(for: request)
        }
    }

    init(
        travellerEndpoint: URL,
        travellerAPIKey: String,
        retryDelays: [Duration] = [.milliseconds(250), .milliseconds(700)],
        flightTransport: @escaping FlightTransport
    ) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        session = URLSession(configuration: configuration)
        self.travellerEndpoint = travellerEndpoint
        self.travellerAPIKey = travellerAPIKey
        self.retryDelays = retryDelays
        self.flightTransport = flightTransport
    }

    func searchFlights(
        origin: String,
        destination: String? = nil,
        departureDate: Date
    ) async throws -> [PublicFlight] {
#if DEBUG
        if ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_PINYATA_PARIS"
        ] == "1" {
            return [
                origin.uppercased() == "CDG"
                    ? .uiTestParisReturnFixture(
                        destination: destination ?? "LGW",
                        departureDate: departureDate
                    )
                    : .uiTestParisOutboundFixture(
                        origin: origin,
                        departureDate: departureDate
                    )
            ]
        }
        if ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_PINYATA_ICELAND"
        ] == "1" {
            return [
                origin.uppercased() == "KEF"
                    ? .uiTestIcelandReturnFixture(
                        destination: destination ?? "LGW",
                        departureDate: departureDate
                    )
                    : .uiTestIcelandOutboundFixture(
                        origin: origin,
                        departureDate: departureDate
                    )
            ]
        }
        if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_PINYATA_MAGIC"] == "1" {
            return [
                origin.uppercased() == "BCN"
                    ? .uiTestBarcelonaReturnFixture(
                        destination: destination ?? "LGW",
                        departureDate: departureDate
                    )
                    : .uiTestBarcelonaOutboundFixture(
                        origin: origin,
                        departureDate: departureDate
                    )
            ]
        }
        if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_FLIGHTS"] == "1" {
            return [
                destination == nil
                    ? .uiTestOutboundFixture(origin: origin, departureDate: departureDate)
                    : .uiTestReturnFixture(
                        origin: origin,
                        destination: destination ?? "LHR",
                        departureDate: departureDate
                    )
            ]
        }
#endif

        guard let travellerEndpoint, !travellerAPIKey.isEmpty else {
            throw PublicTravelAPIError.missingConfiguration
        }

        let departureIata = origin
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let arrivalIata = destination?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let departureDate = PublicTravelDateFormatter.string(from: departureDate)
        let searchKey = FlightSearchKey(
            departureIata: departureIata,
            arrivalIata: arrivalIata,
            departureDate: departureDate
        )

        if let cached = cachedFlightSearches[searchKey] {
            return cached
        }
        if let inFlight = inFlightSearches[searchKey] {
            return try await inFlight.value
        }

        var request = URLRequest(url: travellerEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(travellerAPIKey, forHTTPHeaderField: "X-Apikey")
        request.httpBody = try JSONEncoder().encode(FlightSearchGraphQLRequest(
            query: Self.searchFlightsQuery,
            variables: FlightSearchVariables(
                departureIata: departureIata,
                arrivalIata: arrivalIata,
                departureDate: departureDate
            )
        ))

        let transport = flightTransport
        let retryDelays = retryDelays
        let search = Task<[PublicFlight], Error> {
            try await Self.performFlightSearch(
                request: request,
                retryDelays: retryDelays,
                transport: transport
            )
        }
        inFlightSearches[searchKey] = search

        do {
            let flights = try await search.value
            inFlightSearches[searchKey] = nil
            cachedFlightSearches[searchKey] = flights
            return flights
        } catch {
            inFlightSearches[searchKey] = nil
            throw error
        }
    }

    func searchDestinations(airport: String, query: String) async -> [PublicDestination] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = trimmed.count < 3 ? "popular" : "search"
        var components = URLComponents(
            string: "https://www.holidayextras.com/transfers-wizard/api/destination-picker/\(endpoint)"
        )!
        var queryItems = [URLQueryItem(name: "airport", value: airport.uppercased())]
        if trimmed.count >= 3 {
            queryItems.append(contentsOf: [
                URLQueryItem(name: "q", value: trimmed),
                URLQueryItem(name: "agent", value: "WEB1"),
                URLQueryItem(name: "limit", value: "8")
            ])
        }
        components.queryItems = queryItems
        guard let url = components.url else { return [] }

        do {
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else { return [] }
            return try JSONDecoder().decode(DestinationResponse.self, from: data).results
        } catch {
            return []
        }
    }

    private static let searchFlightsQuery = """
    query SearchFlights(
      $departureIata: IATALocationCode,
      $arrivalIata: IATALocationCode,
      $departureDate: DateStringInput
    ) {
      flights(
        departureIata: $departureIata,
        arrivalIata: $arrivalIata,
        departureDate: $departureDate
      ) {
        reference
        code
        carrier {
          iata
          name
          tailfinImage
        }
        alternativeCodes {
          code
          carrier {
            name
          }
        }
        departureSchedule {
          date
          time
        }
        departureTerminal
        departureLocation {
          iata
          name
          cityName
        }
        arrivalSchedule {
          date
          time
        }
        arrivalTerminal
        arrivalLocation {
          iata
          name
          cityName
        }
        meta {
          durationMins
        }
      }
    }
    """

    private nonisolated static func performFlightSearch(
        request: URLRequest,
        retryDelays: [Duration],
        transport: FlightTransport
    ) async throws -> [PublicFlight] {
        for attempt in 0...retryDelays.count {
            do {
                let (data, response) = try await transport(request)
                guard let http = response as? HTTPURLResponse else {
                    throw PublicTravelAPIError.invalidResponse
                }
                guard (200...299).contains(http.statusCode) else {
                    throw PublicTravelAPIError.httpError(http.statusCode)
                }

                let graphQL = try JSONDecoder().decode(
                    FlightSearchGraphQLResponse.self,
                    from: data
                )
                if let message = graphQL.errors?.first?.message {
                    throw PublicTravelAPIError.graphQLError(message)
                }
                return (graphQL.data?.flights ?? []).map(PublicFlight.init)
            } catch {
                guard attempt < retryDelays.count, isRetryable(error) else {
                    throw error
                }
                try await Task.sleep(for: retryDelays[attempt])
            }
        }

        throw PublicTravelAPIError.invalidResponse
    }

    private nonisolated static func isRetryable(_ error: Error) -> Bool {
        if error is CancellationError {
            return false
        }
        if let urlError = error as? URLError {
            return urlError.code != .cancelled
        }
        guard let travelError = error as? PublicTravelAPIError else {
            return false
        }

        switch travelError {
        case .invalidResponse, .graphQLError:
            return true
        case .httpError(let status):
            return status == 408 || status == 429 || (500...599).contains(status)
        case .invalidURL, .missingConfiguration:
            return false
        }
    }
}

private struct FlightSearchKey: Hashable, Sendable {
    let departureIata: String
    let arrivalIata: String?
    let departureDate: String
}

struct PublicFlight: Decodable, Identifiable, Hashable, Sendable {
    let flight: FlightInfo
    let departure: AirportSchedule
    let arrival: AirportSchedule
    let info: FlightMeta

    var id: String { flight.reference }

    var displayNumber: String {
        flight.code.isEmpty ? flight.number : flight.code
    }

    var departureDateValue: Date? {
        Self.date(date: departure.date, time: departure.time)
    }

    private static func date(date: String, time: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(String(date.prefix(10))) \(String(time.prefix(5)))")
    }

    struct FlightInfo: Decodable, Hashable, Sendable {
        let reference: String
        let code: String
        let number: String
        let carrier: Carrier
        let codeshares: [Codeshare]?

        init(
            reference: String,
            code: String,
            number: String,
            carrier: Carrier,
            codeshares: [Codeshare]? = nil
        ) {
            self.reference = reference
            self.code = code
            self.number = number
            self.carrier = carrier
            self.codeshares = codeshares
        }
    }

    struct Carrier: Decodable, Hashable, Sendable {
        let code: String
        let name: String
        let tailfinImage: String?
    }

    struct Codeshare: Decodable, Hashable, Sendable {
        let code: String
        let airlineName: String
    }

    struct AirportSchedule: Decodable, Hashable, Sendable {
        let airportIATA: String
        let airportName: String?
        let city: String
        let country: String?
        let date: String
        let time: String
        let terminal: String?

        init(
            airportIATA: String,
            airportName: String? = nil,
            city: String,
            country: String?,
            date: String,
            time: String,
            terminal: String?
        ) {
            self.airportIATA = airportIATA
            self.airportName = airportName
            self.city = city
            self.country = country
            self.date = date
            self.time = time
            self.terminal = terminal
        }

        private enum CodingKeys: String, CodingKey {
            case airportIATA = "airport_iata"
            case airportName = "airport_name"
            case city, country, date, time, terminal
        }
    }

    struct FlightMeta: Decodable, Hashable, Sendable {
        let elapsed: Int
    }
}

private extension PublicFlight {
    init(_ flight: TravellerFlightResult) {
        self.init(
            flight: FlightInfo(
                reference: flight.reference,
                code: flight.code,
                number: flight.code,
                carrier: Carrier(
                    code: flight.carrier.iata,
                    name: flight.carrier.name,
                    tailfinImage: flight.carrier.tailfinImage
                ),
                codeshares: (flight.alternativeCodes ?? []).map {
                    Codeshare(code: $0.code, airlineName: $0.carrier.name)
                }
            ),
            departure: AirportSchedule(
                airportIATA: flight.departureLocation.iata,
                airportName: flight.departureLocation.name,
                city: flight.departureLocation.cityName,
                country: nil,
                date: flight.departureSchedule.date,
                time: flight.departureSchedule.time,
                terminal: flight.departureTerminal
            ),
            arrival: AirportSchedule(
                airportIATA: flight.arrivalLocation.iata,
                airportName: flight.arrivalLocation.name,
                city: flight.arrivalLocation.cityName,
                country: nil,
                date: flight.arrivalSchedule.date,
                time: flight.arrivalSchedule.time,
                terminal: flight.arrivalTerminal
            ),
            info: FlightMeta(elapsed: flight.meta.durationMins ?? 0)
        )
    }
}

private struct FlightSearchGraphQLRequest: Encodable {
    let query: String
    let variables: FlightSearchVariables
}

private struct FlightSearchVariables: Encodable {
    let departureIata: String
    let arrivalIata: String?
    let departureDate: String
}

private struct FlightSearchGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [GraphQLError]?

    struct DataPayload: Decodable {
        let flights: [TravellerFlightResult]
    }

    struct GraphQLError: Decodable {
        let message: String
    }
}

private struct TravellerFlightResult: Decodable {
    let reference: String
    let code: String
    let carrier: Carrier
    let alternativeCodes: [AlternativeCode]?
    let departureSchedule: Schedule
    let departureTerminal: String?
    let departureLocation: Location
    let arrivalSchedule: Schedule
    let arrivalTerminal: String?
    let arrivalLocation: Location
    let meta: Meta

    struct Carrier: Decodable {
        let iata: String
        let name: String
        let tailfinImage: String?
    }

    struct AlternativeCode: Decodable {
        let code: String
        let carrier: AlternativeCarrier
    }

    struct AlternativeCarrier: Decodable {
        let name: String
    }

    struct Schedule: Decodable {
        let date: String
        let time: String
    }

    struct Location: Decodable {
        let iata: String
        let name: String
        let cityName: String
    }

    struct Meta: Decodable {
        let durationMins: Int?
    }
}

#if DEBUG
private extension PublicFlight {
    static func uiTestParisOutboundFixture(
        origin: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-af1381",
                code: "AF1381",
                number: "1381",
                carrier: Carrier(code: "AF", name: "Air France", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: origin.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "06:15",
                terminal: "S"
            ),
            arrival: AirportSchedule(
                airportIATA: "CDG",
                airportName: "Charles de Gaulle",
                city: "Paris",
                country: "France",
                date: date,
                time: "08:35",
                terminal: "2E"
            ),
            info: FlightMeta(elapsed: 80)
        )
    }

    static func uiTestParisReturnFixture(
        destination: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-af1180",
                code: "AF1180",
                number: "1180",
                carrier: Carrier(code: "AF", name: "Air France", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: "CDG",
                airportName: "Charles de Gaulle",
                city: "Paris",
                country: "France",
                date: date,
                time: "18:10",
                terminal: "2E"
            ),
            arrival: AirportSchedule(
                airportIATA: destination.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "18:25",
                terminal: "S"
            ),
            info: FlightMeta(elapsed: 75)
        )
    }

    static func uiTestIcelandOutboundFixture(
        origin: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-fi471",
                code: "FI471",
                number: "471",
                carrier: Carrier(code: "FI", name: "Icelandair", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: origin.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "13:05",
                terminal: "N"
            ),
            arrival: AirportSchedule(
                airportIATA: "KEF",
                airportName: "Keflavík International",
                city: "Reykjavík",
                country: "Iceland",
                date: date,
                time: "15:20",
                terminal: nil
            ),
            info: FlightMeta(elapsed: 195)
        )
    }

    static func uiTestIcelandReturnFixture(
        destination: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-fi470",
                code: "FI470",
                number: "470",
                carrier: Carrier(code: "FI", name: "Icelandair", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: "KEF",
                airportName: "Keflavík International",
                city: "Reykjavík",
                country: "Iceland",
                date: date,
                time: "07:35",
                terminal: nil
            ),
            arrival: AirportSchedule(
                airportIATA: destination.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "11:45",
                terminal: "N"
            ),
            info: FlightMeta(elapsed: 190)
        )
    }

    static func uiTestBarcelonaOutboundFixture(
        origin: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-vy7821",
                code: "VY7821",
                number: "7821",
                carrier: Carrier(code: "VY", name: "Vueling", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: origin.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "09:10",
                terminal: "S"
            ),
            arrival: AirportSchedule(
                airportIATA: "BCN",
                airportName: "Barcelona–El Prat",
                city: "Barcelona",
                country: "Spain",
                date: date,
                time: "12:20",
                terminal: "1"
            ),
            info: FlightMeta(elapsed: 130)
        )
    }

    static func uiTestBarcelonaReturnFixture(
        destination: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-vy7820",
                code: "VY7820",
                number: "7820",
                carrier: Carrier(code: "VY", name: "Vueling", tailfinImage: nil)
            ),
            departure: AirportSchedule(
                airportIATA: "BCN",
                airportName: "Barcelona–El Prat",
                city: "Barcelona",
                country: "Spain",
                date: date,
                time: "18:25",
                terminal: "1"
            ),
            arrival: AirportSchedule(
                airportIATA: destination.uppercased(),
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "19:45",
                terminal: "S"
            ),
            info: FlightMeta(elapsed: 140)
        )
    }

    static func uiTestOutboundFixture(origin: String, departureDate: Date) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-ba1234",
                code: "BA1234",
                number: "1234",
                carrier: Carrier(code: "BA", name: "British Airways", tailfinImage: nil),
                codeshares: [
                    Codeshare(code: "IB7000", airlineName: "Iberia")
                ]
            ),
            departure: AirportSchedule(
                airportIATA: origin.uppercased(),
                airportName: "Heathrow",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "09:15",
                terminal: "5"
            ),
            arrival: AirportSchedule(
                airportIATA: "PMI",
                airportName: "Palma de Mallorca",
                city: "Palma",
                country: "Spain",
                date: date,
                time: "12:40",
                terminal: nil
            ),
            info: FlightMeta(elapsed: 145)
        )
    }

    static func uiTestReturnFixture(
        origin: String,
        destination: String,
        departureDate: Date
    ) -> PublicFlight {
        let date = PublicTravelDateFormatter.string(from: departureDate)
        return PublicFlight(
            flight: FlightInfo(
                reference: "ui-test-ba4321",
                code: "BA4321",
                number: "4321",
                carrier: Carrier(code: "BA", name: "British Airways", tailfinImage: nil),
                codeshares: [
                    Codeshare(code: "IB7001", airlineName: "Iberia")
                ]
            ),
            departure: AirportSchedule(
                airportIATA: origin.uppercased(),
                airportName: "Palma de Mallorca",
                city: "Palma",
                country: "Spain",
                date: date,
                time: "18:10",
                terminal: nil
            ),
            arrival: AirportSchedule(
                airportIATA: destination.uppercased(),
                airportName: "Heathrow",
                city: "London",
                country: "United Kingdom",
                date: date,
                time: "19:35",
                terminal: "5"
            ),
            info: FlightMeta(elapsed: 145)
        )
    }
}
#endif

struct PublicDestination: Decodable, Identifiable, Hashable, Sendable {
    let id: String?
    let code: String?
    let name: String?
    let airport: String?
    let driveMinutes: Int?
    let locationType: String?
    let source: String?
    let lat: Double?
    let lng: Double?

    var stableID: String { id ?? code ?? name ?? UUID().uuidString }
    var displayName: String { name ?? code ?? "Destination" }

    private enum CodingKeys: String, CodingKey {
        case id, code, name, airport, source, lat, lng
        case driveMinutes
        case locationType
    }
}

struct DestinationResponse: Decodable, Sendable {
    let results: [PublicDestination]
}

enum PublicTravelAPIError: LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case missingConfiguration
    case graphQLError(String)
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "The travel service URL is invalid."
        case .invalidResponse: "The travel service returned an invalid response."
        case .missingConfiguration: "The travel service is not configured."
        case .graphQLError(let message): message
        case .httpError(let code): "The travel service returned HTTP \(code)."
        }
    }
}
