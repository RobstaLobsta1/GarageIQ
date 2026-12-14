import Foundation

struct ChatStreamEvent: Decodable {
    var proposal: VehicleProposal?
    var delta: String?
    var done: Bool?
    var error: String?
    var requestID: String?
}

struct ChatService {
    @MainActor func stream(payload: Data, onDelta: (String) -> Void, onProposal: (VehicleProposal) -> Void) async throws {
        guard payload.count <= 64000 else { throw GarageIQAPIError.payloadTooLarge }
        let token = try await AnonymousSession.shared.token()
        try Task.checkCancellation()
        var request = URLRequest(url: try APIConfig.endpoint("chat"))
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.httpBody = payload
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 401 { await AnonymousSession.shared.invalidate() }
        try GarageIQAPIError.status(response)
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard !line.isEmpty else { continue }
            let event = try JSONDecoder().decode(ChatStreamEvent.self, from: Data(line.utf8))
            if event.error != nil { throw GarageIQAPIError.unavailable }
            if let delta = event.delta { onDelta(delta) }
            if let proposal = event.proposal { onProposal(proposal) }
            if event.done == true { return }
        }
        throw GarageIQAPIError.interrupted
    }
}
