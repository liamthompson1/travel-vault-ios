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

    private let session: URLSession
    private let travellerEndpoint: URL?
    private let travellerAPIKey: String

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        session = URLSession(configuration: configuration)
        travellerEndpoint = (Bundle.main.object(forInfoDictionaryKey: "TRAVELLER_URL") as? String)
            .flatMap(URL.init(string:))
        travellerAPIKey = Bundle.main.object(forInfoDictionaryKey: "TRAVELLER_KEY") as? String ?? ""
    }

    func searchFlights(
        origin: String,
        destination: String? = nil,
        departureDate: Date
    ) async throws -> [PublicFlight] {
#if DEBUG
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

        var request = URLRequest(url: travellerEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(travellerAPIKey, forHTTPHeaderField: "X-Apikey")
        request.httpBody = try JSONEncoder().encode(FlightSearchGraphQLRequest(
            query: Self.searchFlightsQuery,
            variables: FlightSearchVariables(
                departureIata: origin.uppercased(),
                arrivalIata: destination?.uppercased(),
                departureDate: PublicTravelDateFormatter.string(from: departureDate)
            )
        ))

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw PublicTravelAPIError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw PublicTravelAPIError.httpError(http.statusCode)
        }

        let graphQL = try JSONDecoder().decode(FlightSearchGraphQLResponse.self, from: data)
        if let message = graphQL.errors?.first?.message {
            throw PublicTravelAPIError.graphQLError(message)
        }
        return (graphQL.data?.flights ?? []).map(PublicFlight.init)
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
