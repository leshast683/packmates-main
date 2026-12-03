import Foundation

/// Ported verbatim from airlines.js (PACKMATES_AIRLINES) — baggage rules
/// shown in New Trip's airline picker, keyed by IATA code for the logo
/// fetch (https://www.gstatic.com/flights/airline_logos/70px/{iata}.png).
struct AirlineInfo: Identifiable, Hashable {
    struct Allowance: Hashable {
        let dims: String
        let weight: String
    }
    struct Checked: Hashable {
        let weight: String
        let fee: String
    }

    let name: String
    let iata: String
    let carry: Allowance
    let checked: Checked

    var id: String { iata }

    var logoURL: URL? {
        URL(string: "https://www.gstatic.com/flights/airline_logos/70px/\(iata).png")
    }

    /// Port of airlineRulesText(): "Carry-on: 56×36×23 cm · Checked: 23 kg / 50 lbs · $30"
    var rulesText: String {
        let carryWeight = carry.weight == "No limit" ? "" : " · \(carry.weight)"
        return "Carry-on: \(carry.dims)\(carryWeight) · Checked: \(checked.weight) · \(checked.fee)"
    }
}

enum AirlineData {
    static let all: [AirlineInfo] = [
        AirlineInfo(name: "American Airlines", iata: "AA", carry: .init(dims: "56×36×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$30")),
        AirlineInfo(name: "Delta Air Lines", iata: "DL", carry: .init(dims: "56×36×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$45")),
        AirlineInfo(name: "United Airlines", iata: "UA", carry: .init(dims: "56×35×22 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$35")),
        AirlineInfo(name: "Southwest Airlines", iata: "WN", carry: .init(dims: "61×41×25 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "Free ×2")),
        AirlineInfo(name: "JetBlue", iata: "B6", carry: .init(dims: "56×36×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$35")),
        AirlineInfo(name: "Alaska Airlines", iata: "AS", carry: .init(dims: "56×36×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$30")),
        AirlineInfo(name: "Frontier Airlines", iata: "F9", carry: .init(dims: "61×41×25 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "$45+")),
        AirlineInfo(name: "Air Canada", iata: "AC", carry: .init(dims: "55×40×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "CA$30")),
        AirlineInfo(name: "WestJet", iata: "WS", carry: .init(dims: "53×38×23 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "CA$30")),
        AirlineInfo(name: "British Airways", iata: "BA", carry: .init(dims: "56×45×25 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        // Free small bag is 40×30×20 cm with no stated weight limit — the
        // 10 kg allowance is for the paid Priority & 2 Cabin Bags upgrade,
        // not the free one (same correction made to the website's data).
        AirlineInfo(name: "Ryanair", iata: "FR", carry: .init(dims: "40×30×20 cm", weight: "No limit"), checked: .init(weight: "20 kg / 44 lbs", fee: "€25+")),
        AirlineInfo(name: "EasyJet", iata: "U2", carry: .init(dims: "56×45×25 cm", weight: "No limit"), checked: .init(weight: "23 kg / 50 lbs", fee: "£26+")),
        AirlineInfo(name: "Wizz Air", iata: "W6", carry: .init(dims: "40×30×20 cm", weight: "No limit"), checked: .init(weight: "20 kg / 44 lbs", fee: "€24+")),
        AirlineInfo(name: "Lufthansa", iata: "LH", carry: .init(dims: "55×40×23 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Air France", iata: "AF", carry: .init(dims: "55×35×25 cm", weight: "12 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "KLM", iata: "KL", carry: .init(dims: "55×35×25 cm", weight: "12 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Turkish Airlines", iata: "TK", carry: .init(dims: "55×40×23 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Iberia", iata: "IB", carry: .init(dims: "56×40×24 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Swiss International Air Lines", iata: "LX", carry: .init(dims: "55×40×23 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Finnair", iata: "AY", carry: .init(dims: "55×40×20 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Virgin Atlantic", iata: "VS", carry: .init(dims: "56×36×23 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Aer Lingus", iata: "EI", carry: .init(dims: "55×40×24 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Norwegian Air Shuttle", iata: "DY", carry: .init(dims: "55×40×20 cm", weight: "10 kg"), checked: .init(weight: "20 kg / 44 lbs", fee: "€35+")),
        AirlineInfo(name: "Emirates", iata: "EK", carry: .init(dims: "55×38×20 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Qatar Airways", iata: "QR", carry: .init(dims: "50×37×25 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Etihad Airways", iata: "EY", carry: .init(dims: "56×36×23 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Saudia", iata: "SV", carry: .init(dims: "55×40×20 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Singapore Airlines", iata: "SQ", carry: .init(dims: "55×45×25 cm", weight: "7 kg"), checked: .init(weight: "30 kg / 66 lbs", fee: "Included")),
        AirlineInfo(name: "Cathay Pacific", iata: "CX", carry: .init(dims: "56×36×23 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "ANA", iata: "NH", carry: .init(dims: "55×40×25 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Japan Airlines", iata: "JL", carry: .init(dims: "55×40×25 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Korean Air", iata: "KE", carry: .init(dims: "55×40×20 cm", weight: "12 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "China Southern Airlines", iata: "CZ", carry: .init(dims: "55×40×20 cm", weight: "5 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "China Eastern Airlines", iata: "MU", carry: .init(dims: "55×40×20 cm", weight: "5 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Air India", iata: "AI", carry: .init(dims: "55×35×25 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "IndiGo", iata: "6E", carry: .init(dims: "55×35×25 cm", weight: "7 kg"), checked: .init(weight: "15 kg / 33 lbs", fee: "From ₹600")),
        AirlineInfo(name: "AirAsia", iata: "AK", carry: .init(dims: "56×36×23 cm", weight: "7 kg"), checked: .init(weight: "20 kg / 44 lbs", fee: "From $25")),
        AirlineInfo(name: "Qantas", iata: "QF", carry: .init(dims: "56×36×23 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "LATAM Airlines", iata: "LA", carry: .init(dims: "55×35×25 cm", weight: "8 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "$30")),
        AirlineInfo(name: "Copa Airlines", iata: "CM", carry: .init(dims: "56×36×23 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Avianca", iata: "AV", carry: .init(dims: "55×35×25 cm", weight: "10 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Ethiopian Airlines", iata: "ET", carry: .init(dims: "55×40×20 cm", weight: "7 kg"), checked: .init(weight: "23 kg / 50 lbs", fee: "Included")),
        AirlineInfo(name: "Aeromexico", iata: "AM", carry: .init(dims: "55×40×25 cm", weight: "10 kg"), checked: .init(weight: "25 kg / 55 lbs", fee: "Included")),
    ]

    static func search(_ query: String) -> [AirlineInfo] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return all.filter { $0.name.lowercased().contains(q) || $0.iata.lowercased().contains(q) }
            .prefix(15)
            .map { $0 }
    }
}
