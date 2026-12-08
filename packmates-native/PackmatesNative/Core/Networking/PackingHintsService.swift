import Foundation

/// AI packing hints — the native half of web's loadAiHints()/refineWithAi()
/// in packing-list.js.
///
/// The packing engine sets quantities from trip length and headcount alone,
/// which is all it can know: not the climate, not whether there's laundry,
/// not that a business trip needs a fresh shirt a day. `/api/packing-hints`
/// asks a model to adjust the ones that are genuinely wrong and to name a
/// few things this specific destination needs that a fixed catalogue can't
/// contain (socket type, dress codes, cash customs).
///
/// Two very different operations, deliberately:
///
/// - `load` is a plain RLS-guarded SELECT on `trip_packing_hints`. Opening a
///   packing list costs no serverless invocation and no model call.
/// - `refine` is the generating call, and only ever runs when the user taps
///   the button.
///
/// Hints live in their own table rather than in `trips.data` because `Trip`
/// is a strict Codable struct with no catch-all and `TripRepository.saveTrip`
/// re-encodes the entire blob from it — `HomeViewModel.backfillMissingTripImage()`
/// alone would silently erase a server-written key on dashboard load. One row
/// per trip also means every member reads identical quantities, which is the
/// point: two people on a shared trip must never see different numbers.
///
/// Everything here returns an optional and throws nothing. No hints, a failed
/// request, an expired session and no network are all the same answer —
/// `nil` — and the caller renders the deterministic list unchanged.
actor PackingHintsService {

    /// What the server stored, plus the hash of the trip inputs it was
    /// generated from. Field names match the web payload exactly; both
    /// clients read the same row.
    struct Hints: Codable, Sendable, Equatable {
        struct QtyHint: Codable, Sendable, Equatable {
            let qty: Int
            let why: String?
        }
        struct AddedItem: Codable, Sendable, Equatable {
            let name: String
            let icon: String
            let qty: Int
            let shared: Bool?
            let why: String?
        }
        /// Shape version of the stored payload. Absent on rows written
        /// before versioning, which decode as nil and count as outdated.
        var v: Int?
        var qty: [String: QtyHint] = [:]
        var added: [AddedItem] = []
        /// "Just in case" — optional, rendered in its own section below
        /// everything the trip actually requires.
        var maybe: [AddedItem] = []
    }

    /// Must match HINTS_PAYLOAD_VERSION in lib/packing-items.js. Bumped
    /// whenever the payload gains or changes a field, or whenever the
    /// prompt changes what the payload should contain — see that constant's
    /// comment for why a reworded prompt alone never reaches existing trips.
    static let payloadVersion = 12

    struct Result: Sendable, Equatable {
        let hints: Hints
        /// True when the trip was edited after these hints were generated —
        /// they describe a trip that no longer exists. Still shown (stale
        /// numbers beat none), but the UI offers a refresh.
        let isStale: Bool
    }

    enum RefineError: Error, Sendable {
        /// The server's own message, already user-facing (rate limit, not a
        /// member, AI unavailable).
        case server(String)
        case offline
    }

    private struct HintRow: Decodable {
        let payload: Hints
        let inputs_hash: String?
    }

    // MARK: Read

    func load(tripId: String, currentInputsHash: String) async -> Result? {
        do {
            let rows: [HintRow] = try await supabase
                .from("trip_packing_hints")
                .select("payload,inputs_hash")
                .eq("trip_id", value: tripId)
                .limit(1)
                .execute()
                .value
            guard let row = rows.first else { return nil }
            /* Stale for either reason: the trip changed since these were
               generated, OR the payload predates the current shape. The
               second case is why a trip that already had hints never grew
               a Just in case section — its inputs_hash still matched. */
            let inputsChanged = (row.inputs_hash.map { $0 != currentInputsHash }) ?? false
            let outdatedShape = (row.payload.v ?? 1) < Self.payloadVersion
            return Result(hints: row.payload, isStale: inputsChanged || outdatedShape)
        } catch {
            // No row, no network, no session — all "render the list as-is".
            return nil
        }
    }

    // MARK: Generate

    func refine(trip: Trip) async throws -> Hints {
        guard let session = try? await supabase.auth.session else {
            throw RefineError.offline
        }

        var request = URLRequest(url: URL(string: "https://packmatesai.com/api/packing-hints")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        // The web client aborts at 20s for the same reason: without a cap the
        // button can spin forever on a connection that never answers.
        request.timeoutInterval = 20

        struct Body: Encodable {
            let tripId: String
            let destination: String
            let country: String
            let fromDate: String
            let toDate: String
            let travelers: Int
            let activityCategories: [String]
            let weatherTags: [String]
            let travelMode: String
        }
        request.httpBody = try? JSONEncoder().encode(Body(
            tripId: trip.id,
            destination: trip.destination,
            country: trip.destinationCountry ?? "",
            fromDate: trip.fromDate ?? "",
            toDate: trip.toDate ?? "",
            travelers: trip.travelers,
            activityCategories: trip.activityCategories,
            weatherTags: trip.weatherTags,
            travelMode: trip.travelMode ?? ""
        ))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw RefineError.offline
        }

        guard let http = response as? HTTPURLResponse else { throw RefineError.offline }

        guard (200..<300).contains(http.statusCode) else {
            // The endpoint's error strings are written to be shown as-is
            // (rate limit with a retry time, "Not your trip.", and so on).
            struct ErrorBody: Decodable { let error: String? }
            let msg = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
            throw RefineError.server(msg ?? "")
        }

        struct RefineResponse: Decodable { let payload: Hints }
        guard let decoded = try? JSONDecoder().decode(RefineResponse.self, from: data) else {
            throw RefineError.server("")
        }
        return decoded.payload
    }
}
