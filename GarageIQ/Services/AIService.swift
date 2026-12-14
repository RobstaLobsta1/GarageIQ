import Foundation
import Security

// Supply GarageIQBackendURL in the target's Info properties to override Render.
enum APIConfig {
    static let defaultBaseURL = "https://garageiq-api.onrender.com"

    static func baseURL() throws -> URL {
        var value = Bundle.main.object(forInfoDictionaryKey: "GarageIQBackendURL") as? String
        #if DEBUG
        if let development = ProcessInfo.processInfo.environment["GARAGEIQ_BACKEND_URL"], !development.isEmpty {
            value = development
        }
        #endif
        return try validateBaseURL(value ?? defaultBaseURL)
    }

    static func validateBaseURL(_ value: String) throws -> URL {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(), let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              let url = components.url else { throw GarageIQAPIError.configuration }
        var allowed = scheme == "https"
        #if DEBUG
        allowed = allowed || (scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host.lowercased()))
        #endif
        guard allowed else { throw GarageIQAPIError.configuration }
        return url
    }

    static func endpoint(_ path: String) throws -> URL {
        try baseURL().appendingPathComponent(path)
    }
}

enum GarageIQAPIError: Error, LocalizedError {
    case configuration, expiredSession, rateLimited, unavailable, timeout, offline
    case invalidResponse, secureSession, payloadTooLarge, interrupted

    var errorDescription: String? {
        switch self {
        case .configuration: return "GarageIQ's backend address is not configured correctly."
        case .expiredSession: return "Your assistant session expired. Please try again."
        case .rateLimited: return "The assistant is receiving too many requests. Please try again later."
        case .unavailable: return "GarageIQ Assistant is temporarily unavailable. Please try again."
        case .timeout: return "The assistant took too long to respond. Please try again."
        case .offline: return "Unable to connect. Check your internet connection and try again."
        case .invalidResponse: return "The assistant returned an unexpected response. Please try again."
        case .secureSession: return "Unable to save your assistant session securely. Please try again."
        case .payloadTooLarge: return "This conversation is too large. Start a new chat."
        case .interrupted: return "The reply ended early. Please try again."
        }
    }

    static func status(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw invalidResponse }
        switch http.statusCode {
        case 200: return
        case 401: throw expiredSession
        case 429: throw rateLimited
        default: throw unavailable
        }
    }

    static func message(for error: Error) -> String {
        if let error = error as? GarageIQAPIError { return error.localizedDescription }
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return GarageIQAPIError.timeout.localizedDescription
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return GarageIQAPIError.offline.localizedDescription
            default: break
            }
        }
        if error is DecodingError { return GarageIQAPIError.invalidResponse.localizedDescription }
        return GarageIQAPIError.unavailable.localizedDescription
    }
}

struct VehicleAnalysis: Decodable {
    let assessment: String
    let explanation: String
    let recommendedSoon: [String]
    let considerations: [String]
    let observations: [String]
    let missingInformation: [String]
    let drivingAssumptions: [String]
    let weeklyMilesLow: Int?
    let weeklyMilesHigh: Int?
}

protocol AIService {
    func analyze(payload: Data) async throws -> VehicleAnalysis
}

struct BackendAIService: AIService {
    func analyze(payload: Data) async throws -> VehicleAnalysis {
        let accessToken = try await AnonymousSession.shared.token()
        try Task.checkCancellation()
        var request = URLRequest(url: try APIConfig.endpoint("analyze"))
        request.httpMethod = "POST"
        request.timeoutInterval = 75
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = payload
        let (data, response) = try await URLSession.shared.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 401 { await AnonymousSession.shared.invalidate() }
        try GarageIQAPIError.status(response)
        return try JSONDecoder().decode(VehicleAnalysis.self, from: data)
    }
}

// Session tokens are stored separately for each backend, never in the app bundle.
actor AnonymousSession {
    static let shared = AnonymousSession()
    private struct Session: Codable { let token: String; let expiresAt: Double }
    private var pending: [String: Task<String, Error>] = [:]

    private func keychainQuery(for base: URL) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "GarageIQ.Session", kSecAttrAccount as String: base.absoluteString]
    }

    func invalidate() {
        guard let base = try? APIConfig.baseURL() else { return }
        SecItemDelete(keychainQuery(for: base) as CFDictionary)
    }

    func token() async throws -> String {
        let base = try APIConfig.baseURL()
        let key = base.absoluteString
        if let task = pending[key] { return try await task.value }
        let query = keychainQuery(for: base)
        var read = query
        read[kSecReturnData as String] = true
        var item: CFTypeRef?
        if SecItemCopyMatching(read as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data, let session = try? JSONDecoder().decode(Session.self, from: data),
           !session.token.isEmpty, session.expiresAt > Date().timeIntervalSince1970 * 1000 + 60000 { return session.token }
        let task = Task<String, Error> {
            var request = URLRequest(url: base.appendingPathComponent("session"))
            request.httpMethod = "POST"
            request.timeoutInterval = 90
            let (data, response) = try await URLSession.shared.data(for: request)
            try GarageIQAPIError.status(response)
            let session = try JSONDecoder().decode(Session.self, from: data)
            guard !session.token.isEmpty, session.expiresAt > Date().timeIntervalSince1970 * 1000 else {
                throw GarageIQAPIError.invalidResponse
            }
            var save = query
            save[kSecValueData as String] = data
            save[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemDelete(query as CFDictionary)
            guard SecItemAdd(save as CFDictionary, nil) == errSecSuccess else { throw GarageIQAPIError.secureSession }
            return session.token
        }
        pending[key] = task
        defer { pending[key] = nil }
        return try await task.value
    }
}
